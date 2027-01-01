local _, ns = ...

local Source = {}
ns.LiveSource = Source

local REFRESH_INTERVAL = 0.12
local PROMPT_WAIT_WINDOW = 2
local MAX_PROMPT_WAITS = 40
local START_TOLERANCE = 2
local START_ROUNDING = 0.001
local MAX_RECENT_RETIREMENTS = 40
local MAX_DISABLED_CANCELS = 40
local LINK_RECHECK_WINDOW = 2
local HISTORY_RETRY_INTERVAL = 0.5
local HISTORY_RETRY_WINDOW = 2
local CHOICE_CONFIRM_WINDOW = 2
local LIFECYCLE_EVENTS = {
    "PLAYER_ENTERING_WORLD", "PLAYER_LEAVING_WORLD", "START_LOOT_ROLL", "CANCEL_LOOT_ROLL", "CANCEL_ALL_LOOT_ROLLS",
    "LOOT_HISTORY_CLEAR_HISTORY",
}
local EVENTS = {
    "LOOT_HISTORY_UPDATE_DROP", "LOOT_HISTORY_UPDATE_ENCOUNTER",
    "GROUP_ROSTER_UPDATE", "DISPLAY_SIZE_CHANGED", "UI_SCALE_CHANGED", "GAME_PAD_ACTIVE_CHANGED",
}
local STATE_NAMES = {
    NeedMainSpec = "need",
    NeedOffSpec = "offspec",
    Greed = "greed",
    Pass = "pass",
    Transmog = "transmog",
    Disenchant = "disenchant",
    NoRoll = "waiting",
}

local isSecret = _G.issecretvalue or function() return false end

local clean, read = ns.CleanValue, ns.ReadAPI

local function number(value)
    return clean(value, "number")
end

local function key(value)
    if number(value) and value >= 0 and value % 1 == 0 then return value end
end

local function readActiveRollSet()
    local ids = clean(read(_G.GetActiveLootRollIDs), "table")
    if not ids then return end
    local active = {}
    for _, value in pairs(ids) do
        local id = key(value)
        if not id then return nil, ids end
        active[id] = true
    end
    return active, ids
end

-- Active IDs may precede Blizzard's frames. A new ID gets its own deadline,
-- but repeated wake events and alternating IDs must not renew old waits.
local function waitingForPrompts(source, now, reportedCancelled, advertised, prompted)
    local waits = source.promptWaits or {}
    local count, waiting = 0, false
    for id, deadline in pairs(waits) do
        if prompted[id] then
            waits[id] = nil
        else
            count = count + 1
            if now and now < deadline then
                if source.cancelled[id] then
                    -- A cancelled frame can still arrive after a transient empty list.
                    reportedCancelled[id] = true
                elseif not advertised or advertised[id] then
                    waiting = true
                end
            end
        end
    end
    -- A restricted list cannot start a wait or clear a cancellation.
    for id in pairs(advertised or source.cancelled) do
        if source.cancelled[id] then
            reportedCancelled[id] = true
        elseif now and not waits[id] and not source.observations[id] and count < MAX_PROMPT_WAITS then
            waits[id] = now + PROMPT_WAIT_WINDOW
            count, waiting = count + 1, true
        end
    end
    -- Remember exhausted IDs through alternating reports. Once idle, an
    -- empty list or a full budget lets us release IDs no longer present.
    if not waiting and advertised and (not next(advertised) or count == MAX_PROMPT_WAITS) then
        for id in pairs(waits) do
            if not advertised[id] and not reportedCancelled[id] then waits[id] = nil end
        end
    end
    source.promptWaits = next(waits) and waits or nil
    return waiting
end

local function visitReportedRollIDs(visit)
    local container = clean(_G.GroupLootContainer, "table")
    if not container then return end
    local waiting = clean(container.waitingRolls, "table") or {}
    local frames = clean(container.rollFrames, "table") or {}
    -- If retention is limited, prefer frames that are already on screen.
    for _, rolls in ipairs({waiting, frames}) do
        for _, roll in pairs(rolls) do
            local id = clean(roll, "table") and key(roll.rollID)
            if id then visit(id) end
        end
    end
end

local function updateObservationStart(observation, id, historyTime, duration, allowFallback)
    if not historyTime or observation.start and (not observation.provisionalStart or observation.historyKey) then return end
    local api = clean(_G.C_Loot, "table")
    local fullDuration = (api and number(read(api.GetLootRollDuration, id))) or number(duration)
    local remaining = number(read(_G.GetLootRollTimeLeft, id))
    if fullDuration and remaining and remaining > 0 and remaining <= fullDuration and fullDuration <= 180000 then
        observation.start = historyTime - (fullDuration - remaining) / 1000
        observation.fullDuration = fullDuration
        observation.provisionalStart = nil
        return remaining
    elseif allowFallback and not observation.start then
        -- START can reach us after the popup has already begun counting down.
        observation.start, observation.provisionalStart = historyTime, true
    end
end

-- The native prompt and its APIs may disappear immediately after voting.
-- Retain timing only for this occurrence, independently of roll attribution.
local function rememberTimer(observation, id, clock, remaining, fallback)
    if not clock or not remaining or remaining <= 0 or remaining > 180000 then return end
    local api = clean(_G.C_Loot, "table")
    local duration = observation.fullDuration or (api and number(read(api.GetLootRollDuration, id))) or number(fallback)
    if not duration or remaining > duration or duration > 180000 then return end
    observation.timerEnd = clock + remaining / 1000
    observation.timerDuration = duration / 1000
end

local function confirmedStart(observation)
    -- The START delivery time can overlap a different drop of the same item.
    if not observation.provisionalStart then return observation.start end
end

local function sameStart(start, previous)
    return start >= previous - START_ROUNDING and start <= previous + START_ROUNDING
end

local itemLink = ns.GetItemLinkIdentity

local function playerName(raw)
    local name = clean(raw.playerName, "string")
    if name and name ~= "" and not name:find("[|%c]") then return name end
end

local function player(raw, states)
    local name = clean(raw, "table") and playerName(raw)
    if not name then return end
    local class = clean(raw.playerClass, "string")
    if class and not class:match("^[A-Z]+$") then class = nil end
    local guid = clean(raw.playerGUID, "string")
    if isSecret(raw.playerGUID) then guid = false
    elseif guid == "" then guid = nil end
    local roll = key(raw.roll)
    if roll and (roll < 1 or roll > 100) then roll = nil end
    return {
        name = name,
        class = class,
        guid = guid,
        state = states[key(raw.state)],
        roll = roll,
        isSelf = clean(raw.isSelf, "boolean") == true,
    }
end

local function samePlayer(a, b)
    if not a or not b then return a == b end
    return a.name == b.name and a.class == b.class and a.guid == b.guid and a.state == b.state
        and a.roll == b.roll and a.isSelf == b.isSelf and a.namesake == b.namesake
end

local function sameSnapshot(a, b)
    if #a ~= #b then return false end
    for i, old in ipairs(a) do
        local new = b[i]
        if old.id ~= new.id or old.generation ~= new.generation or old.anchor ~= new.anchor or old.detached ~= new.detached or old.link ~= new.link
            or old.timerEnd ~= new.timerEnd or old.timerDuration ~= new.timerDuration
            or old.ambiguous ~= new.ambiguous or old.allPassed ~= new.allPassed or old.finished ~= new.finished
            or old.hasHistory ~= new.hasHistory or not samePlayer(old.winner, new.winner)
            or #old.rolls ~= #new.rolls then return false end
        for j, roll in ipairs(old.rolls) do
            if not samePlayer(roll, new.rolls[j]) then return false end
        end
    end
    return true
end

local function queueHistoryUpdate(updates, encounter, lootKey, deadline)
    local update = updates[encounter] or { keys = {} }
    -- Fresh events get a retry window on failure. A retry keeps the original deadline.
    if lootKey then update.keys[lootKey] = deadline or true else update.all = deadline or true end
    updates[encounter] = update
end

local function queueDueHistoryRetries(retries, updates, now)
    for token, retry in pairs(retries) do
        local update = updates[retry.encounter]
        local fresh = update and (retry.lootKey and update.keys[retry.lootKey] or not retry.lootKey and update.all)
        if fresh or now > retry.deadline then
            retries[token] = nil
        elseif now >= retry.at then
            queueHistoryUpdate(updates, retry.encounter, retry.lootKey, retry.deadline)
            retries[token] = nil
        end
    end
end

local function deferHistoryRead(retries, encounter, lootKey, previousDeadline, now, unidentified)
    local deadline = previousDeadline == true and now + HISTORY_RETRY_WINDOW or previousDeadline
    local at = now + HISTORY_RETRY_INTERVAL
    if at <= deadline then
        local token = encounter .. ":" .. (lootKey or "")
        retries[token] = { encounter = encounter, lootKey = lootKey, deadline = deadline, at = at, unidentified = unidentified }
    end
end

local function incompletePlayer(raw)
    return not clean(raw, "table") or not playerName(raw) or isSecret(raw.state) or isSecret(raw.roll)
        or isSecret(raw.playerClass) or isSecret(raw.playerGUID) or isSecret(raw.isSelf) or isSecret(raw.isWinner)
end

-- A missing field after a restriction is not permission to inspect by name.
-- Keep the restriction on the matched popup until the identity is readable.
local function trackGUIDs(observation, row, rosterComplete, names)
    local masked = observation.maskedNames
    local winner = row.winner
    if winner then
        winner.namesake = names[winner.name] == false or (not rosterComplete and masked and masked[winner.name])
        if not winner.guid and ((masked and masked[winner.name]) or names[winner.name] == false) then
            winner.guid = false
        end
        if winner.guid == false then
            observation.maskedWinner = winner.name
        elseif winner.guid or observation.maskedWinner ~= winner.name then
            observation.maskedWinner = nil
        else
            winner.guid = false
        end
    end
    local seen = masked and {}
    for _, roll in ipairs(row.rolls) do
        local blocked = masked and masked[roll.name]
        roll.namesake = names[roll.name] == false or (not rosterComplete and blocked)
        if not roll.guid and (blocked or observation.maskedWinner == roll.name
            or names[roll.name] == false) then roll.guid = false end
        if blocked then
            seen[roll.name] = seen[roll.name] == nil and roll.guid or false
        end
    end
    -- A hidden choice can remove a namesake from the displayed rows.
    if not masked or not rosterComplete then return end
    for name, guid in pairs(seen) do
        if guid then masked[name] = nil end
    end
    if not next(masked) then observation.maskedNames = nil end
end

local function readHistory(source, api, interests, bindings, previous, now, states)
    local updates, retries = source.updates, source.historyRetries
    local drops = previous or {}
    for identity in pairs(drops) do
        if not interests[identity] then drops[identity] = nil end
    end
    -- The second result distinguishes an unidentified drop from a known
    -- item with missing player details, which cannot hide another copy.
    local function collect(encounter, raw)
        if not clean(raw, "table") then return false, true end
        local lootKey = key(raw.lootListKey)
        local identity = itemLink(raw.itemHyperlink)
        local start = number(raw.startTime)
        if not lootKey or not identity then return false, true end
        local historyKey = encounter .. ":" .. lootKey
        local binding = bindings[historyKey]
        -- A key's item cannot change within one generation. Retry an
        -- unreadable or older generation as well.
        if binding and (not start or start < binding.historyStart
            or (start == binding.historyStart and identity ~= binding.identity)) then return false end
        local popupStart = interests[identity]
        if not popupStart then return end
        if not start then return false, true end
        if math.abs(start - popupStart) > START_TOLERANCE
            and not (binding and start == binding.historyStart and identity == binding.identity) then return end
        local prior = binding and binding.historyStart == start and binding
        local winner, rejected = ns.ReadLootWinner(raw.winner)
        local rollInfos = clean(raw.rollInfos, "table")
        local allPassed = clean(raw.allPassed, "boolean") == true
        local winningRoll, marked
        if winner or not allPassed then
            local guid = winner and clean(winner.playerGUID, "string")
            local name = winner and clean(winner.playerName, "string")
            if winner and isSecret(winner.playerGUID) then guid = false end
            winningRoll, marked = ns.FindWinningLootRoll(rollInfos, name,
                guid, winner and clean(winner.playerClass, "string"), prior)
        end
        local choices = drops[identity] or {}
        drops[identity] = choices
        choices[historyKey] = {
            key = historyKey,
            encounter = encounter,
            lootKey = lootKey,
            start = start,
            rollInfos = rollInfos,
            winner = winner,
            winningRoll = winningRoll,
            allPassed = allPassed,
            finished = winner ~= nil or allPassed or marked == true,
            maskedResult = rejected ~= nil or isSecret(raw.winner) or isSecret(raw.allPassed) or not rollInfos,
        }
        if prior and (prior.maskedWinner or prior.maskedNames) then return false end
        if choices[historyKey].maskedResult
            or (#rollInfos < (prior and prior.rosterSize or 1) and not choices[historyKey].finished)
            or (winner and incompletePlayer(winner)) then return false end
        -- A hidden score or choice may precede a hidden winner marker in another row.
        local incomplete
        for _, roll in ipairs(rollInfos) do
            if incompletePlayer(roll) or not states[key(roll.state)] then
                if not clean(roll, "table") or isSecret(roll.isWinner) then
                    choices[historyKey].maskedResult = true
                    return false
                end
                incomplete = true
            end
        end
        if incomplete then return false end
    end

    local function scan(encounter, deadline)
        if not deadline and updates[encounter] and updates[encounter].all then return true end
        local rows = clean(read(api.GetSortedDropsForEncounter, encounter), "table")
        if not rows then
            if deadline then deferHistoryRead(retries, encounter, nil, deadline, now, true) end
            return false
        end
        local complete, unidentified = true
        for _, row in ipairs(rows) do
            local result, unknown = collect(encounter, row)
            if result == false then complete = false end
            unidentified = unidentified or unknown
        end
        -- Even a successful encounter read can omit a previously bound drop.
        for historyKey, binding in pairs(bindings) do
            local candidates = drops[binding.identity]
            if binding.historyEncounter == encounter and interests[binding.identity]
                and not (candidates and candidates[historyKey]) then complete = false end
        end
        -- An unknown row can appear in the initial list before its own event.
        -- Reuse the warmup deadline so repeated scans cannot extend the wait.
        if not deadline and unidentified and not retries[encounter .. ":"] then deadline = source.warmupUntil end
        if not complete and deadline then deferHistoryRead(retries, encounter, nil, deadline, now, unidentified) end
        return complete
    end
    if not previous then
        local visited = { [0] = scan(0) }
        local encounters = clean(read(api.GetAllEncounterInfos), "table") or {}
        for _, info in ipairs(encounters) do
            local encounter = clean(info, "table") and key(info.encounterID)
            if encounter and visited[encounter] == nil then
                visited[encounter] = scan(encounter)
            end
        end
        -- The last warmup scan may also miss the encounter itself. Only retry
        -- previously matched drops, leaving any pending retry deadline intact.
        for _, binding in pairs(bindings) do
            local encounter = binding.historyEncounter
            if encounter and interests[binding.identity] and not visited[encounter]
                and not (updates[encounter] and updates[encounter].all) and not retries[encounter .. ":"] then
                deferHistoryRead(retries, encounter, nil, true, now)
            end
        end
    end
    for encounter, update in pairs(updates) do
        for _, candidates in pairs(drops) do
            for historyKey, candidate in pairs(candidates) do
                if candidate.encounter == encounter and (update.all or update.keys[candidate.lootKey]) then
                    candidates[historyKey] = nil
                end
            end
        end
        if update.all then scan(encounter, update.all) end
        for lootKey, deadline in pairs(update.keys) do
            local raw = clean(read(api.GetSortedInfoForDrop, encounter, lootKey), "table")
            local result, unidentified = false, true
            if raw and key(raw.lootListKey) == lootKey then result, unidentified = collect(encounter, raw) end
            if result == false then
                deferHistoryRead(retries, encounter, lootKey, deadline, now, unidentified)
            end
        end
    end
    return drops
end

local function isRetired(history, identity, candidate)
    if not history then return false end
    for _, prior in ipairs(history) do
        if prior.identity == identity and prior.key == candidate.key and prior.start == candidate.start then return true end
    end
    return false
end

local function couldBeUnboundRetirement(observation, start, now)
    if not observation.unboundRetirements then return false end
    for _, prior in ipairs(observation.unboundRetirements) do
        if prior.identity == observation.identity
            and (not prior.popupStart or math.abs(start - prior.popupStart) <= START_TOLERANCE
                or (observation.recheckLinkUntil and now <= observation.recheckLinkUntil)) then return true end
    end
    return false
end

local function addRetirement(list, prior)
    for _, existing in ipairs(list) do
        if existing == prior then return end
    end
    if #list >= MAX_RECENT_RETIREMENTS then table.remove(list, 1) end
    list[#list + 1] = prior
end

local function matchHistory(observation, choices, now, inactiveSelection)
    local start = confirmedStart(observation)
    if not choices or not start or observation.retirementUnconfirmed then return end
    local match
    for _, candidate in pairs(choices) do
        if math.abs(candidate.start - start) <= START_TOLERANCE
            and not couldBeUnboundRetirement(observation, candidate.start, now)
            and not isRetired(observation.retiredHistory, observation.identity, candidate) then
            if match then
                observation.ambiguous = true
                return
            end
            match = candidate
        end
    end
    if match then
        if observation.historyKey and (observation.historyKey ~= match.key or observation.historyStart ~= match.start) then
            observation.ambiguous = true
            return
        end
        -- An older award may already be masked before the vote. Only use the
        -- wider time tolerance for an open roll when its outcome is readable.
        if not observation.historyKey and (match.maskedResult or match.finished and observation.selectionUntil)
            and not sameStart(start, match.start) then return end
        if match.finished and not observation.historyKey then
            -- A result seen before the vote cannot prove its outcome. An exact
            -- result first seen afterwards may only dismiss the missing prompt.
            if not observation.selectionUntil then
                observation.retiredHistory = observation.retiredHistory or {}
                addRetirement(observation.retiredHistory, {
                    identity = observation.identity, key = match.key, start = match.start,
                })
            elseif inactiveSelection and (not observation.recheckLinkUntil or now > observation.recheckLinkUntil) then
                return nil, match
            end
            return
        end
        observation.historyKey, observation.historyStart = match.key, match.start
        observation.historyEncounter = match.encounter
        observation.rosterSize = math.max(observation.rosterSize or 1, match.rollInfos and #match.rollInfos or 0)
        return match
    end
end

local function rememberAmbiguous(observation, other)
    observation.ambiguous, other.ambiguous = true, true
end

local function rememberCancelledChoice(observation, prior)
    if observation.cancelledChoice and observation.cancelledChoice ~= prior then observation.ambiguous = true end
    observation.cancelledChoice = prior
end

local function deferRetirement(observation, prior)
    observation.maskedRetirements = observation.maskedRetirements or {}
    addRetirement(observation.maskedRetirements, prior)
end

local function preserveUnresolvedOverlap(observations, departing, prior)
    local selected = prior and prior.selected
    if not departing or not (departing.provisionalOverlap or selected) then return end
    for _, other in pairs(observations) do
        if other ~= departing then
            if departing.provisionalOverlap and other.provisionalOverlap and other.identity == departing.identity then
                -- A prompt cancellation may precede the final history event in this frame.
                if selected then rememberCancelledChoice(other, prior)
                else other.ambiguous = true end
            elseif selected and not other.historyKey and (not other.identity or other.linkUnconfirmed) then
                -- START can also arrive before the item link identifies the overlap.
                deferRetirement(other, prior)
            end
        end
    end
end

local function pruneRetirements(retired, now)
    for index = #retired, 1, -1 do
        local prior = retired[index]
        if now and now - prior.at > START_TOLERANCE then
            table.remove(retired, index)
        end
    end
end

local function hasProvenCompletion(observation)
    return observation.finished == true
        and not (observation.recheckStart or observation.linkUnconfirmed or observation.retirementUnconfirmed)
end

local function isReplacementStart(observation, start)
    if start - observation.start > START_TOLERANCE then return true end
    -- Check a new frame or a settled occurrence more strictly, including two
    -- STARTs before the first render. Allow millisecond rounding on duplicates.
    return (observation.finished == true or observation.recheckStart == "anchor"
        or (observation.promptFrame and not observation.rendered))
        and start > observation.start and not sameStart(start, observation.start)
end

local function confirmsAnchorStart(observation, start, now)
    return start and sameStart(start, observation.start)
        and (observation.anchorCheckUntil == false
            or observation.anchorCheckUntil and now and now >= observation.anchorCheckUntil)
end

local function restoreHistoryBinding(observation, hint)
    observation.historyKey, observation.historyStart = hint.historyKey, hint.historyStart
    observation.historyEncounter, observation.rosterSize = hint.historyEncounter, hint.rosterSize
    observation.maskedNames, observation.maskedWinner = hint.maskedNames, hint.maskedWinner
end

local function clearHistoryBinding(observation)
    observation.historyKey, observation.historyStart, observation.finished = nil, nil, nil
    observation.historyEncounter, observation.rosterSize = nil, nil
    observation.maskedNames, observation.maskedWinner = nil, nil
    observation.retiredHistory, observation.maskedRetirements, observation.resumeFinished = nil, nil, nil
    observation.maskedStartAt, observation.unboundRetirements, observation.verifyFirstLink = nil, nil, nil
    observation.cancelledChoice, observation.choiceRetryUntil = nil, nil
end

local function popupEvidence(id, observation)
    if not (observation and observation.identity) then return end
    return {
        id = id, identity = observation.identity, finished = hasProvenCompletion(observation),
        key = observation.historyKey, start = observation.historyStart,
        popupStart = confirmedStart(observation),
    }
end

local function carryPreviousPopup(id, previous, replacement, retire)
    replacement.retiredHistory = previous.retiredHistory
    replacement.unboundRetirements = previous.unboundRetirements
    local prior = retire and popupEvidence(id, previous)
    if prior and prior.key then
        replacement.retiredHistory = replacement.retiredHistory or {}
        addRetirement(replacement.retiredHistory, prior)
    elseif prior then
        replacement.unboundRetirements = replacement.unboundRetirements or {}
        addRetirement(replacement.unboundRetirements, prior)
    end
    return replacement
end

local function carryAnchorChoice(previous, replacement, now, remaining)
    if previous.recheckStart ~= "anchor" or not previous.anchorChoice or not now or not remaining then return end
    replacement.promptDeadline = now + remaining / 1000
    if replacement.fullDuration then
        replacement.timerEnd, replacement.timerDuration = replacement.promptDeadline, replacement.fullDuration / 1000
    end
    replacement.selectionUntil = previous.selectionUntil
    replacement.promptCancelConsumed = previous.promptCancelConsumed
    replacement.lastPromptBounds = previous.lastPromptBounds
    replacement.detached = previous.detached
end

local function retirePopup(retired, prior, now, cancelled)
    if not (prior and now and (cancelled or prior.finished)) then return end
    pruneRetirements(retired, now)
    prior.at, prior.retained = now, nil
    addRetirement(retired, prior)
end

local function isRecentRetirement(prior, id, observedAt)
    if observedAt == false then return prior.id == id end
    return observedAt and observedAt >= prior.at and observedAt - prior.at <= START_TOLERANCE
end

local function previousPopup(retirements, id, observedAt)
    for index = #retirements, 1, -1 do
        local prior = retirements[index]
        if prior.id == id and isRecentRetirement(prior, id, observedAt) then
            return prior
        end
    end
end

local function rememberRetiredBinding(source, id, observation, prior)
    local retired = observation.retiredHistory or {}
    observation.retiredHistory = retired
    addRetirement(retired, prior)
    if prior.id ~= id then source.cancelled[prior.id] = true end
end

local function resolveMaskedRetirements(source, id, observation)
    observation.retirementUnconfirmed = nil
    local pending = observation.maskedRetirements
    if not pending then return end
    local active
    for index = #pending, 1, -1 do
        local prior = pending[index]
        if prior.identity == observation.identity then
            if prior.selected and prior.id ~= id then
                local start = confirmedStart(observation)
                if not start or observation.recheckStart then
                    observation.retirementUnconfirmed = true
                else
                    if math.abs(start - prior.start) <= START_TOLERANCE then rememberCancelledChoice(observation, prior) end
                    table.remove(pending, index)
                end
            else
                if active == nil then active = readActiveRollSet() or false end
                if active and active[id] and (prior.id == id or not active[prior.id]) then
                    rememberRetiredBinding(source, id, observation, prior)
                    table.remove(pending, index)
                elseif prior.id == id then
                    -- Withhold votes until the exact cancelled generation can be excluded.
                    observation.retirementUnconfirmed = true
                else
                    table.remove(pending, index)
                end
            end
        end
    end
    if #pending == 0 or (not observation.recheckLinkUntil and not observation.retirementUnconfirmed) then
        observation.maskedRetirements = nil
    end
end

local function frameVisible(frame)
    return clean(frame, "table") and read(frame.IsVisible or frame.IsShown, frame) == true
end

local function geometryChanged(observation, anchor)
    observation.promptFrame = anchor
    local left, right = number(read(anchor.GetLeft, anchor)), number(read(anchor.GetRight, anchor))
    local top, bottom = number(read(anchor.GetTop, anchor)), number(read(anchor.GetBottom, anchor))
    local scale = number(read(anchor.GetEffectiveScale, anchor))
    local changed = observation.left ~= left or observation.right ~= right
        or observation.top ~= top or observation.bottom ~= bottom or observation.scale ~= scale
    observation.left, observation.right, observation.top, observation.bottom, observation.scale = left, right, top, bottom, scale
    if (changed or not observation.lastPromptBounds)
        and left and right and left < right and bottom and top and bottom < top and scale and scale > 0 then
        observation.lastPromptBounds = {left = left, right = right, bottom = bottom, top = top, scale = scale}
    end
    return changed
end

-- START sometimes arrives with the prompt already laid out. Save that position
-- before a same-frame vote can remove it. Queued rolls have no position yet.
local function visiblePrompt(id)
    local container = clean(_G.GroupLootContainer, "table")
    local frames = container and clean(container.rollFrames, "table")
    if not frames then return end
    local prompt
    for slot, frame in pairs(frames) do
        if key(slot) and clean(frame, "table") and key(frame.rollID) == id and frameVisible(frame) then
            if prompt then return end
            prompt = frame
        end
    end
    return prompt
end

local function checkPromptChange(observation, anchor)
    if anchor and observation.promptFrame and anchor ~= observation.promptFrame and confirmedStart(observation) then
        observation.recheckStart = "anchor"
        observation.anchorCheckUntil = nil
        observation.anchorChoice, observation.lastPromptBounds = nil, nil
    end
end

local function keepAfterChoice(observation, now)
    return observation.promptDeadline and now < observation.promptDeadline
        and (observation.recheckStart ~= "anchor" or observation.anchorChoice)
        and (observation.detached or observation.confirmedChoice
            or (observation.selectionUntil and now <= observation.selectionUntil))
end

local function consumeChoiceCancel(observation, now)
    if observation and now and not observation.promptCancelConsumed and observation.selectionUntil
        and now <= observation.selectionUntil and keepAfterChoice(observation, now) then
        observation.promptCancelConsumed = true
        return true
    end
end

local function hasBoundResult(api, prior)
    if not prior.key then return false end
    local encounter, lootKey = prior.key:match("^(%d+):(%d+)$")
    if not encounter or not lootKey then return false end
    lootKey = tonumber(lootKey)
    local raw = clean(read(api.GetSortedInfoForDrop, tonumber(encounter), lootKey), "table")
    if not raw or key(raw.lootListKey) ~= lootKey or number(raw.startTime) ~= prior.start
        or itemLink(raw.itemHyperlink) ~= prior.identity then return false end
    if ns.ReadLootWinner(raw.winner) or clean(raw.allPassed, "boolean") == true then return true end
    local _, marked = ns.FindWinningLootRoll(raw.rollInfos)
    return marked == true
end

local function awaitingResumeProof(observation, now)
    return observation.detached and observation.historyKey and observation.resumeUntil
        and now and now <= observation.resumeUntil
end

local function pendingChoiceResult(observation, now)
    return now and observation.historyKey and not observation.ambiguous and not observation.recheckStart
        and not observation.linkUnconfirmed and not observation.retirementUnconfirmed and keepAfterChoice(observation, now)
end

local function bindCompletedChoice(source, api, id, observation, prior)
    if observation.identity ~= prior.identity or not confirmedStart(observation)
        or observation.linkUnconfirmed or observation.recheckStart then return end
    prior.finished = prior.finished or hasBoundResult(api, prior)
    if not prior.finished then return end
    local active = readActiveRollSet()
    if not active then return "masked" end
    if not active[id] or active[prior.id] then return "conflict" end
    rememberRetiredBinding(source, id, observation, prior)
    return "bound"
end

function Source:GetRolls()
    return self.snapshot or {}
end

function Source:HasActiveRolls()
    if next(self:GetRolls()) then return true end
    local rollIDs = clean(read(_G.GetActiveLootRollIDs), "table")
    if rollIDs and next(rollIDs) then return true end
    local container = clean(_G.GroupLootContainer, "table")
    if not container then return false end
    local queue = clean(container.waitingRolls, "table")
    if queue and next(queue) then return true end
    for _, frame in pairs(clean(container.rollFrames, "table") or {}) do
        if frameVisible(frame) and (isSecret(frame.rollID) or frame.rollID ~= nil) then return true end
    end
    return false
end

function Source:Publish(snapshot, force)
    if force or not sameSnapshot(self:GetRolls(), snapshot) then
        self.snapshot = snapshot
        self.onChange(snapshot)
    end
end

function Source:Refresh(scanHistory)
    local container = clean(_G.GroupLootContainer, "table")
    local frames = container and clean(container.rollFrames, "table") or {}
    local queue = container and clean(container.waitingRolls, "table") or {}
    local api = clean(_G.C_LootHistory, "table") or {}
    local historyTime = number(read(api.GetLootHistoryTime))
    local clock = number(read(_G.GetTime))
    local now = clock or 0
    local recheckLinks = self.recheckLinks
    self.recheckLinks = nil
    local slots, ids, interests, owners, reportedCancelled = {}, {}, {}, {}, {}
    local provisionalOverlaps, resumeOverlaps = {}, {}
    local missingIdentity = false

    local function observe(id, anchor, duration, fromIDs)
        if not id then
            missingIdentity = true
            return
        end
        if self.cancelled[id] then
            reportedCancelled[id] = true
            return
        end
        if ids[id] then return end
        local observation = self.observations[id]
        -- Blizzard can still report the old frame while the completed binding is held as proof.
        if anchor and observation and observation.resumeFinished then return end
        ids[id] = true
        observation = observation or { discoverRetirements = true }
        self.observations[id] = observation
        -- The ID list can precede both the frame and the correct item link.
        -- Keep overlap evidence, but verify the item on its first real prompt.
        if not fromIDs and self.promptWaits and self.promptWaits[id] and observation.identity then
            observation.link, observation.linkUnconfirmed = nil, true
        end
        local recheckUntil = observation.recheckLinkUntil
        local recheckDetached = observation.recheckStart == "detached"
        if not observation.identity or observation.linkUnconfirmed or recheckDetached
            or (recheckUntil and (now <= recheckUntil or recheckLinks)) then
            local link = clean(read(_G.GetLootRollItemLink, id), "string")
            local identity = itemLink(link)
            if identity then
                if observation.identity and identity ~= observation.identity then
                    observation = carryPreviousPopup(id, observation, {
                        seenAt = observation.seenAt,
                        maskedRetirements = observation.maskedRetirements,
                    }, observation.historyKey)
                    self.observations[id] = observation
                end
                -- A readable old link can be the first response after a masked
                -- replacement START. Restore it provisionally and keep checking.
                observation.link = observation.link or link
                observation.identity, observation.linkUnconfirmed = identity, nil
                if observation.verifyFirstLink then
                    observation.verifyFirstLink = nil
                    observation.unboundRetirements = {{identity = identity}}
                    observation.recheckLinkUntil = now + LINK_RECHECK_WINDOW
                end
            elseif recheckDetached then
                observation.linkUnconfirmed = true
            end
        end
        if not observation.linkUnconfirmed then
            local hint = self.disabledRollHints and self.disabledRollHints[id]
            if hint and hint.recheckStart and observation.identity == hint.identity and not observation.start then
                observation.start = hint.start
                restoreHistoryBinding(observation, hint)
                observation.recheckStart, observation.recheckDuration = hint.recheckStart, hint.recheckDuration
                observation.anchorCheckUntil = hint.anchorCheckUntil
                observation.recheckLinkUntil = now + LINK_RECHECK_WINDOW
                recheckDetached = observation.recheckStart == "detached"
                observation.retiredHistory, observation.unboundRetirements = hint.retiredHistory, hint.unboundRetirements
                observation.maskedRetirements = hint.maskedRetirements
                hint.recheckStart = nil
            end
            -- A restricted countdown can outlast the stale-link reread window.
            -- A different visible frame also warrants a fresh countdown read:
            -- the next START can arrive before the first roll's result or cancel.
            if not recheckDetached then checkPromptChange(observation, anchor) end
            local recheckAnchor = observation.recheckStart == "anchor"
            if observation.recheckStart and (not recheckAnchor or observation.anchorCheckUntil ~= false) then
                local timing = {}
                local remaining = updateObservationStart(timing, id, historyTime, duration or observation.recheckDuration)
                if recheckAnchor and timing.start and not observation.anchorCheckUntil then
                    -- The first readable countdown can still belong to the old frame.
                    -- Bound extra checks from that sample without limiting masked reads.
                    observation.anchorCheckUntil = now + LINK_RECHECK_WINDOW
                end
                local replacement = timing.start and (recheckDetached and not sameStart(timing.start, observation.start)
                    or isReplacementStart(observation, timing.start))
                if replacement then
                    preserveUnresolvedOverlap(self.observations, observation)
                    timing.seenAt, timing.link, timing.identity = observation.seenAt, observation.link, observation.identity
                    timing.recheckLinkUntil = observation.recheckLinkUntil
                    timing.maskedRetirements = observation.maskedRetirements
                    carryAnchorChoice(observation, timing, now, remaining)
                    observation = carryPreviousPopup(id, observation, timing, true)
                    self.observations[id] = observation
                elseif not recheckAnchor and timing.start or recheckAnchor and confirmsAnchorStart(observation, timing.start, now) then
                    observation.recheckStart, observation.recheckDuration, observation.anchorCheckUntil = nil, nil, nil
                elseif recheckAnchor and observation.anchorCheckUntil and now >= observation.anchorCheckUntil then
                    -- Keep old votes suppressed but stop polling the unproven frame.
                    -- A later START or another anchor change can supply fresh evidence.
                    observation.anchorCheckUntil = false
                end
            end
            updateObservationStart(observation, id, historyTime, duration)
            if hint and observation.identity == hint.identity
                and (not observation.start or not hint.start
                    or math.abs(observation.start - hint.start) <= START_TOLERANCE) then
                observation.ambiguous = observation.ambiguous or hint.ambiguous
                observation.recheckLinkUntil = observation.recheckLinkUntil or hint.recheckLinkUntil
                observation.retiredHistory = observation.retiredHistory or hint.retiredHistory
                observation.unboundRetirements = observation.unboundRetirements or hint.unboundRetirements
                if hint.maskedRetirements and #hint.maskedRetirements > 0 then
                    observation.maskedRetirements = observation.maskedRetirements or hint.maskedRetirements
                end
                if hint.cancelledChoice then
                    rememberCancelledChoice(observation, hint.cancelledChoice)
                    observation.choiceRetryUntil = hint.choiceRetryUntil or observation.choiceRetryUntil
                    hint.cancelledChoice = nil
                end
            end
            local start = hint and (hint.finished or hint.maskedNames or hint.maskedWinner) and confirmedStart(observation)
            if hint and start and observation.identity and not observation.recheckStart then
                -- A re-enabled panel may still see a finished or restricted roll. Restore
                -- its proof only after reading the same item and exact countdown.
                if observation.identity == hint.identity and sameStart(start, hint.start)
                    and not observation.historyKey then
                    observation.finished = hint.finished
                    restoreHistoryBinding(observation, hint)
                end
                hint.finished, hint.maskedNames, hint.maskedWinner = nil, nil, nil
            end
        end
        if observation.identity then
            -- A prompt discovered on enable may not have had a readable START.
            -- Check cancellation evidence once, after restoring any prior hints.
            if observation.discoverRetirements then
                observation.discoverRetirements = nil
                for _, prior in ipairs(self.retired) do
                    if prior.selected and prior.id ~= id and prior.identity == observation.identity then
                        deferRetirement(observation, prior)
                    end
                end
            end
            if not observation.linkUnconfirmed then resolveMaskedRetirements(self, id, observation) end
            local cancelled = observation.cancelledChoice
            if cancelled and not observation.linkUnconfirmed and not observation.recheckStart and confirmedStart(observation) then
                local result
                if not observation.choiceRetryUntil or now < observation.choiceRetryUntil then
                    result = bindCompletedChoice(self, api, id, observation, cancelled)
                end
                if result == "masked" then
                    observation.choiceRetryUntil = observation.choiceRetryUntil or now + HISTORY_RETRY_WINDOW
                    observation.retirementUnconfirmed = true
                else
                    observation.cancelledChoice, observation.choiceRetryUntil = nil, nil
                    if result ~= "bound" then observation.ambiguous = true end
                end
            end
            local otherID = owners[observation.identity]
            local other = otherID and self.observations[otherID]
            if other then
                -- A selected roll can finish while the panel is off or in the same
                -- frame as the next START. Verify both the old result and active IDs.
                local resuming = not anchor and awaitingResumeProof(observation, now)
                local prior = not anchor and observation.historyKey and not observation.linkUnconfirmed
                    and not observation.recheckStart and (resuming or pendingChoiceResult(observation, now))
                    and popupEvidence(id, observation)
                if prior then
                    prior.finished = prior.finished or observation.resumeFinished
                    local result
                    if not observation.resumeFinished or resuming then
                        result = bindCompletedChoice(self, api, otherID, other, prior)
                    end
                    if result == "conflict" then resuming = false end
                    if result == "bound" then
                        retirePopup(self.retired, prior, now)
                        self.observations[id] = nil
                        -- Refresh the history lookup for the surviving start even if
                        -- this item was already visible under the same identity.
                        other.visible = nil
                        return
                    end
                    if (result == "masked" or not confirmedStart(other)) and not observation.resumeUntil then
                        -- START may precede the new countdown. Give it the same
                        -- bounded proof window as a temporarily disabled panel.
                        observation.resumeUntil = now + HISTORY_RETRY_WINDOW
                        resuming = true
                    end
                    observation.resumeFinished = prior.finished
                end
                if resuming then
                    resumeOverlaps[observation] = true
                    provisionalOverlaps[observation], provisionalOverlaps[other] = true, true
                elseif observation.recheckLinkUntil or other.recheckLinkUntil then
                    -- An old link can match until the replacement becomes readable.
                    provisionalOverlaps[observation], provisionalOverlaps[other] = true, true
                else
                    rememberAmbiguous(observation, other)
                end
            end
            if not other or (other.recheckLinkUntil and not observation.recheckLinkUntil) then
                -- Prefer a confirmed owner so it can detect another confirmed copy.
                owners[observation.identity] = id
            end
        else
            missingIdentity = true
        end
        if observation.linkUnconfirmed then
            -- A masked START may refer to a replacement popup. Keep an old binding
            -- for a duplicate START, but only show it once the link is readable again.
            missingIdentity = true
            return
        end
        if anchor and observation.identity then
            local start = confirmedStart(observation)
            if start then interests[observation.identity] = start end
            return observation
        end
    end

    for slot, anchor in pairs(frames) do
        if key(slot) and clean(anchor, "table") then slots[#slots + 1] = slot end
    end
    table.sort(slots)
    local active, anchored, hasRollFrame = {}, {}, false
    local hidden = {}
    for _, slot in ipairs(slots) do
        local anchor = frames[slot]
        -- Bonus-roll frames also use the container but do not have a rollID.
        local rawID = anchor.rollID
        local id = key(rawID)
        if id and self.cancelled[id] then
            reportedCancelled[id] = true
        elseif isSecret(rawID) or rawID ~= nil then
            hasRollFrame = true
            local observation
            if frameVisible(anchor) then observation = observe(id, anchor, number(anchor.rollTime))
            else hidden[#hidden + 1] = anchor end
            if observation then
                active[#active + 1] = { id = id, anchor = anchor, observation = observation }
                anchored[id] = true
                if not observation.promptDeadline or not observation.timerEnd then
                    local remaining = number(read(_G.GetLootRollTimeLeft, id))
                    if remaining and remaining > 0 and remaining <= 180000 then
                        observation.promptDeadline = observation.promptDeadline or now + remaining / 1000
                        if not observation.timerEnd then rememberTimer(observation, id, clock, remaining, anchor.rollTime) end
                    end
                end
            end
        end
    end
    -- A hidden prompt can linger in a lower slot than its visible successor.
    -- Give visible rolls first claim on their item, just as for queued rolls.
    for _, frame in ipairs(hidden) do observe(key(frame.rollID), nil, number(frame.rollTime)) end
    for _, queued in ipairs(queue) do
        if clean(queued, "table") then observe(key(queued.rollID), nil, number(queued.rollTime)) end
    end
    local advertised, rollIDs = readActiveRollSet()
    local waiting = waitingForPrompts(self, clock, reportedCancelled, advertised, ids)
    local noPrompts = advertised and not next(advertised) and not next(anchored) and not next(queue) and not missingIdentity
    if next(self.observations) then
        -- An advertised sibling can make a real popup ambiguous, but is not
        -- proof of a second prompt until a frame, a queue entry or START.
        for _, raw in ipairs(rollIDs or {}) do
            local id = key(raw)
            if id and not self.cancelled[id] and not self.observations[id]
                and not (self.promptWaits and self.promptWaits[id]) then
                missingIdentity = true
            else
                observe(id, nil, nil, true)
            end
        end
        for id, observation in pairs(self.observations) do
            if not ids[id] then
                if (not advertised and waiting and self.promptWaits[id])
                    or keepAfterChoice(observation, now)
                    or (observation.seenAt and now - observation.seenAt < 1 and not self.cancelled[id]) then
                    observe(id, nil, nil, true)
                else
                    preserveUnresolvedOverlap(self.observations, observation)
                    retirePopup(self.retired, popupEvidence(id, observation), now)
                    self.observations[id] = nil
                end
            end
        end
    end

    local retained = {}
    for id, observation in pairs(self.observations) do
        if not anchored[id] and not self.cancelled[id] and not observation.linkUnconfirmed
            and observation.link and keepAfterChoice(observation, now) and observation.lastPromptBounds then
            -- A vote normally removes its own active ID. Only retire a permanent,
            -- unbound overlap placeholder that can never display a result.
            if noPrompts and observation.ambiguous and not observation.historyKey
                and not observation.recheckStart and not observation.retirementUnconfirmed
                and observation.selectionUntil and now > observation.selectionUntil then
                retirePopup(self.retired, popupEvidence(id, observation), now, true)
                self.observations[id], self.cancelled[id] = nil, true
            else
                retained[#retained + 1] = id
            end
        end
    end
    table.sort(retained)
    for _, id in ipairs(retained) do
        local observation = self.observations[id]
        observation.detached = observation.lastPromptBounds
        active[#active + 1] = {id = id, detached = observation.detached, observation = observation}
        local start = confirmedStart(observation)
        if start then interests[observation.identity] = start end
    end

    local identityChanged, layoutChanged = false, false
    for _, item in ipairs(active) do
        local observation = item.observation
        local start = confirmedStart(observation)
        if not observation.visible or observation.lookupStart ~= start then identityChanged = true end
        if item.anchor and geometryChanged(observation, item.anchor) then layoutChanged = true end
        observation.lookupStart = start
    end
    for _, observation in pairs(self.observations) do
        observation.visible = false
        observation.provisionalOverlap = provisionalOverlaps[observation]
    end
    if identityChanged then
        self.warmupUntil, self.warmupAt = now + HISTORY_RETRY_WINDOW, now + HISTORY_RETRY_INTERVAL
    end
    local warmingUp = self.warmupAt and now >= self.warmupAt and now <= self.warmupUntil
    local enums = clean(_G.Enum, "table") or {}
    local enum = clean(enums.EncounterLootDropRollState, "table") or {}
    local states = {}
    for name, state in pairs(STATE_NAMES) do
        local value = key(enum[name])
        if value then states[value] = state end
    end
    if next(interests) then
        queueDueHistoryRetries(self.historyRetries, self.updates, now)
        if scanHistory or identityChanged or warmingUp or next(self.updates) then
            local previous = not scanHistory and not identityChanged and not warmingUp and self.history or nil
            local bindings = {}
            for _, observation in pairs(self.observations) do
                if observation.historyKey then
                    local prior = bindings[observation.historyKey]
                    if not prior or prior.historyStart < observation.historyStart then
                        bindings[observation.historyKey] = observation
                    end
                end
            end
            self.history = readHistory(self, api, interests, bindings, previous, now, states)
            self.updates = {}
            if warmingUp then self.warmupAt = now + HISTORY_RETRY_INTERVAL end
        end
    end
    if not next(active) then
        self.history, self.historyRetries = {}, {}
    end

    local snapshot = {}
    for _, item in ipairs(active) do
        local observation = item.observation
        observation.visible = true
        local candidate, fastResult
        if not (observation.ambiguous or observation.provisionalOverlap or observation.recheckStart or missingIdentity) then
            local inactiveSelection = item.detached and advertised and not advertised[item.id]
            candidate, fastResult = matchHistory(observation, self.history[observation.identity], now, inactiveSelection)
            if fastResult then
                -- A simultaneous, unreadable drop could be the one we voted on.
                -- Only defer this unbound shortcut for the existing retry window.
                for _, retry in pairs(self.historyRetries) do
                    if retry.unidentified then fastResult = nil break end
                end
            end
        end
        local ambiguous = observation.ambiguous == true or observation.provisionalOverlap == true
            or observation.retirementUnconfirmed == true
        -- A proven result belongs to this popup generation, even if a later read masks it.
        if candidate and candidate.finished then observation.finished = true end
        local finished = hasProvenCompletion(observation)
        local timerEnd = observation.timerEnd
        if observation.recheckStart or observation.linkUnconfirmed or missingIdentity then timerEnd = nil end
        local row = observation.rendered
        if not row or row.anchor ~= item.anchor or row.detached ~= item.detached or row.link ~= observation.link
            or row.timerEnd ~= timerEnd
            or row.ambiguous ~= ambiguous or row.finished ~= finished or observation.renderedFrom ~= candidate then
            -- Keep transient UI tied to this occurrence even when the native ID and item are reused.
            observation.generation = observation.generation or {}
            row = {
                id = item.id, generation = observation.generation, anchor = item.anchor, detached = item.detached, link = observation.link,
                timerEnd = timerEnd, timerDuration = observation.timerDuration,
                rolls = {}, allPassed = false, ambiguous = ambiguous, finished = finished,
            }
            if candidate then
                local winner = player(candidate.winner, states)
                local winningRoll = player(candidate.winningRoll, states)
                if winner and winningRoll then
                    -- FindWinningLootRoll already verified the identity. Normalize
                    -- the two display records only, never the API's roster.
                    winner.name = ns.LootWinnerName(winner.name, winningRoll.name)
                    winningRoll.name = winner.name
                    if winner.guid and winner.guid == winningRoll.guid then
                        winner.isSelf = winner.isSelf or winningRoll.isSelf
                        winningRoll.isSelf = winner.isSelf
                    end
                    winner.class = winner.class or winningRoll.class
                    if winner.guid == nil then winner.guid = winningRoll.guid end
                    winner.state = winner.state or winningRoll.state
                    if winner.state == winningRoll.state then
                        winner.roll = winner.roll or winningRoll.roll
                    end
                end
                row.winner = winner or winningRoll
                local rolls = candidate.rollInfos
                -- A hidden choice still counts when deciding whether a name identifies one player.
                local names = {}
                for _, data in ipairs(rolls or {}) do
                    local roll = winner and winningRoll and rawequal(clean(data, "table"), candidate.winningRoll)
                        and winningRoll or player(data, states)
                    if roll then names[roll.name] = names[roll.name] == nil end
                    -- A later partial update can omit one of two known namesakes.
                    if roll and (roll.guid == false or names[roll.name] == false) then
                        observation.maskedNames = observation.maskedNames or {}
                        observation.maskedNames[roll.name] = true
                    end
                    if roll and roll.state then
                        row.rolls[#row.rolls + 1] = roll
                        if roll.isSelf and roll.state ~= "waiting" then observation.confirmedChoice = true end
                    end
                end
                trackGUIDs(observation, row, #row.rolls == observation.rosterSize, names)
                row.hasHistory = rolls ~= nil and (#rolls == 0 or #row.rolls > 0)
                row.allPassed = not row.winner and candidate.allPassed
            end
            row.confirmedChoice = observation.confirmedChoice
            observation.rendered, observation.renderedFrom = row, candidate
        end
        local choices = self.history[observation.identity]
        local bound = item.detached and observation.historyKey and choices and choices[observation.historyKey]
        -- A proven terminal result can close its card even while overlap prevents showing the votes.
        if item.detached and observation.recheckStart ~= "detached" and observation.recheckStart ~= "anchor"
            and (fastResult or finished or observation.resumeFinished
                or bound and bound.finished and bound.start == observation.historyStart) then
            if resumeOverlaps[observation] then
                -- Keep only the proof until the active-ID check can succeed.
                observation.resumeFinished = true
            else
                local evidence = popupEvidence(item.id, observation)
                if fastResult then evidence.key, evidence.start = fastResult.key, fastResult.start end
                evidence.finished = true
                retirePopup(self.retired, evidence, now)
                self.observations[item.id], self.cancelled[item.id] = nil, true
            end
        else
            snapshot[#snapshot + 1] = row
        end
    end
    local force = self.forceRefresh or layoutChanged
    self.forceRefresh = false
    self:Publish(snapshot, force)
    if not waiting and not hasRollFrame and self.promptWaits then
        for id in pairs(self.promptWaits) do self.observations[id] = nil end
    end
    return waiting or hasRollFrame or next(self.observations) ~= nil, reportedCancelled
end

function Source:Reset()
    self.observations, self.cancelled, self.history, self.updates = {}, {}, {}, {}
    self.forceRefresh, self.warmupUntil, self.warmupAt, self.historyRetries, self.retired = false, nil, nil, {}, {}
    self.recheckLinks, self.promptPending, self.promptWaits = nil, nil, nil
end

function Source:Wake(scanHistory)
    self.dirty = self.dirty or scanHistory
    self.frame:Show()
end

local function forgetDisabledCancel(cancelled, id)
    if not cancelled then return end
    for index, previousID in ipairs(cancelled) do
        if previousID == id then
            table.remove(cancelled, index)
            return true
        end
    end
end

local function rememberDisabledCancel(source, id)
    local cancelled = source.disabledCancels or {}
    forgetDisabledCancel(cancelled, id)
    if #cancelled >= MAX_DISABLED_CANCELS then
        -- A cancelled frame may linger through many unrelated events.
        local reported = {}
        visitReportedRollIDs(function(current) reported[current] = true end)
        local evict = 1
        while reported[cancelled[evict]] do evict = evict + 1 end
        if evict > #cancelled then
            if not reported[id] then return end
            evict = 1
        end
        table.remove(cancelled, evict)
    end
    cancelled[#cancelled + 1] = id
    source.disabledCancels = cancelled
end

function Source:OnEvent(event, first, second, replay)
    if event == "PLAYER_LEAVING_WORLD" then
        self.frame:Hide()
        self.inWorld = false
        self.disabledRollHints, self.disabledKnownRolls, self.disabledCancels = nil, nil, nil
        self:Reset()
        self:Publish({})
        return
    end
    if event == "PLAYER_ENTERING_WORLD" then
        self.disabledRollHints, self.disabledKnownRolls, self.disabledCancels = nil, nil, nil
        self:Reset()
        self.inWorld = true
    end
    if not self.inWorld then return end
    if event == "START_LOOT_ROLL" and self.disabledRollHints then
        local id = key(first)
        local hint = id and self.disabledRollHints[id]
        if hint then
            -- A repeated START invalidates a prior result, but cannot lift a GUID
            -- restriction if the item and exact countdown still match.
            hint.finished = nil
            if not hint.recheckStart then hint.historyKey, hint.historyStart, hint.historyEncounter = nil, nil, nil end
        end
    end
    if event == "LOOT_HISTORY_CLEAR_HISTORY" then
        for _, hint in pairs(self.disabledRollHints or {}) do clearHistoryBinding(hint) end
        if not self.enabled then
            self.retired = {}
            for _, prior in pairs(self.disabledKnownRolls or {}) do
                if type(prior) == "table" then
                    prior.key, prior.start, prior.finished, prior.retirements = nil, nil, nil, nil
                    if prior.retained then clearHistoryBinding(prior.retained) end
                end
            end
            return
        end
    end
    if not self.enabled then
        local id = key(first)
        local known = self.disabledKnownRolls
        -- Keep lifecycle events only. Gathering item and history data stays disabled.
        if event == "START_LOOT_ROLL" and id then
            local cancelled = forgetDisabledCancel(self.disabledCancels, id)
            local earlier = known and known[id]
            if cancelled and self.disabledRollHints then self.disabledRollHints[id] = nil end
            self.disabledKnownRolls = known or {}
            if not cancelled and type(earlier) == "table" and earlier.restart then return end
            local retirements
            local at = number(read(_G.GetTime)) or false
            for _, prior in ipairs(self.retired) do
                if prior.id == id and isRecentRetirement(prior, id, at) then
                    retirements = retirements or {}
                    retirements[#retirements + 1] = prior
                end
            end
            local retained = type(earlier) == "table" and earlier.retained and earlier
            if cancelled or retirements or retained then
                local state = retained or {}
                state.restart, state.duration, state.at = true, number(second), at
                state.cancelled, state.retirements = cancelled, retirements or {}
                self.disabledKnownRolls[id] = state
            else
                self.disabledKnownRolls[id] = true
            end
        elseif event == "CANCEL_LOOT_ROLL" and id then
            local prior = known and known[id]
            if type(prior) == "table" and prior.identity then
                local now = number(read(_G.GetTime))
                if not prior.restart and consumeChoiceCancel(prior.retained, now) then return end
                if not prior.restart and prior.retained and pendingChoiceResult(prior.retained, now) then
                    prior.selected = true
                end
                retirePopup(self.retired, prior, now, true)
            end
            if known then known[id] = nil end
            -- Bound both observed cancellations and frames that predate the listener.
            rememberDisabledCancel(self, id)
        elseif event == "CANCEL_ALL_LOOT_ROLLS" then
            local now = number(read(_G.GetTime))
            for observedID, prior in pairs(known or {}) do
                if type(prior) == "table" and prior.identity then
                    retirePopup(self.retired, prior, now, true)
                end
                rememberDisabledCancel(self, observedID)
            end
            self.disabledKnownRolls = nil
            visitReportedRollIDs(function(reportedID) rememberDisabledCancel(self, reportedID) end)
        end
        return
    end

    if event == "START_LOOT_ROLL" then
        local id = key(first)
        if id then
            -- Capture the prompt on its first frame, before a quick vote can hide it.
            if self.promptWaits then self.promptWaits[id] = nil end
            self.promptPending = true
            local api = clean(_G.C_LootHistory, "table") or {}
            local link = clean(read(_G.GetLootRollItemLink, id), "string")
            local identity = itemLink(link)
            local historyTime = number(read(api.GetLootHistoryTime))
            local now = number(read(_G.GetTime))
            local observedAt = replay and replay.at
            if observedAt == nil then observedAt = now end
            local observation = self.observations[id] or {}
            local start = confirmedStart(observation)
            local retained = observation.detached or (replay and replay.retained == observation)
            local timing, remaining
            if retained or start then
                timing = {}
                remaining = updateObservationStart(timing, id, historyTime, second)
            end
            if retained and observation.recheckStart ~= "anchor" then
                -- A repeated START can refer to the same roll after its buttons disappear.
                -- The remaining countdown reports milliseconds, so allow that rounding only.
                if start and now and keepAfterChoice(observation, now)
                    and (not identity or identity == observation.identity)
                    and (not timing.start or sameStart(timing.start, start)) then
                    if identity and timing.start then
                        observation.recheckStart, observation.recheckDuration, observation.linkUnconfirmed = nil, nil, nil
                    else
                        observation.recheckStart, observation.recheckDuration = "detached", number(second)
                        observation.linkUnconfirmed = not identity or nil
                    end
                    self:Wake(true)
                    return
                end
                preserveUnresolvedOverlap(self.observations, observation)
                local prior = popupEvidence(id, observation)
                retirePopup(self.retired, prior, observedAt or now, true)
                if replay and prior then addRetirement(replay.retirements, prior) end
                observation = timing
            end
            local retirements = replay and replay.retirements or self.retired
            local predecessor = not observation.identity and previousPopup(retirements, id, observedAt)
            local previousIdentity = observation.identity or (predecessor and predecessor.identity)
            local prompt = not replay and visiblePrompt(id)
            checkPromptChange(observation, prompt)
            if identity and previousIdentity and identity ~= previousIdentity then
                if not observation.recheckLinkUntil then
                    preserveUnresolvedOverlap(self.observations, observation)
                end
                -- A bound history record still proves the earlier item while its link is being rechecked.
                observation = carryPreviousPopup(id, observation, {}, observation.historyKey or not observation.recheckLinkUntil)
            elseif confirmedStart(observation) then
                -- A clean countdown can prove ID reuse before a cancel reaches us.
                if timing.start and isReplacementStart(observation, timing.start) then
                    preserveUnresolvedOverlap(self.observations, observation)
                    carryAnchorChoice(observation, timing, now, remaining)
                    observation = carryPreviousPopup(id, observation, timing, true)
                elseif observation.recheckStart == "anchor" then
                    if confirmsAnchorStart(observation, timing.start, now) then
                        observation.recheckStart, observation.recheckDuration, observation.anchorCheckUntil = nil, nil, nil
                    end
                elseif timing.start or not previousIdentity then
                    observation.recheckStart, observation.recheckDuration = nil, nil
                else
                    observation.recheckStart = observation.recheckStart or true
                end
            end
            local initialRemaining = updateObservationStart(observation, id, historyTime, second, true)
            local countdown = initialRemaining or remaining
            if prompt and now and identity and countdown then
                if geometryChanged(observation, prompt) and observation.rendered then self.forceRefresh = true end
                if observation.lastPromptBounds and not observation.promptDeadline then
                    observation.promptDeadline = now + countdown / 1000
                    rememberTimer(observation, id, now, countdown, second)
                end
            end
            observation.seenAt = now
            if not identity and observation.maskedStartAt == nil then observation.maskedStartAt = observedAt end
            if identity then
                observation.link = observation.link or link
                observation.identity, observation.linkUnconfirmed = identity, nil
            end
            if previousIdentity and (not identity or identity == previousIdentity) then
                -- START can arrive before the item API switches away from the previous link.
                observation.identity = observation.identity or previousIdentity
                observation.recheckLinkUntil = (observation.seenAt or 0) + LINK_RECHECK_WINDOW
                observation.linkUnconfirmed = not identity or nil
            elseif replay and replay.cancelled and not predecessor then
                -- A disabled popup had no readable identity. Its first link alone
                -- cannot establish which popup supplied nearby history.
                if identity then
                    observation.unboundRetirements = {{identity = identity}}
                    observation.recheckLinkUntil = (now or 0) + LINK_RECHECK_WINDOW
                else
                    observation.verifyFirstLink = true
                end
            end
            local active
            -- A quick second vote can remove the new ID before OnUpdate.
            -- Exclude a selected predecessor now only when the new prompt
            -- and the old drop's exact terminal record are both verifiable.
            local function canRetire(prior)
                local needsResult = prior.id ~= id and not prior.finished
                if needsResult and (not prompt or not observation.promptDeadline or identity ~= prior.identity
                    or not confirmedStart(observation) or observation.recheckStart or observation.recheckLinkUntil) then
                    return false
                end
                if active == nil then active = readActiveRollSet() or false end
                if not active or not active[id] or (prior.id ~= id and active[prior.id]) then return false end
                if needsResult then prior.finished = hasBoundResult(api, prior) end
                return not needsResult or prior.finished
            end
            if identity then
                for otherID, other in pairs(self.observations) do
                    if otherID ~= id and other.identity == identity then
                        local selected = pendingChoiceResult(other, now)
                        local prior = (hasProvenCompletion(other) or selected) and popupEvidence(otherID, other)
                        if prior and canRetire(prior) then
                            retirePopup(self.retired, prior, now)
                            self.observations[otherID], self.cancelled[otherID] = nil, true
                        elseif observation.recheckLinkUntil or other.recheckLinkUntil or awaitingResumeProof(other, now) or selected then
                            observation.provisionalOverlap, other.provisionalOverlap = true, true
                        else
                            rememberAmbiguous(observation, other)
                        end
                    end
                end
            end
            local retirementAt = observation.maskedStartAt
            if retirementAt == nil then retirementAt = observedAt end
            if not replay then pruneRetirements(retirements, retirementAt) end
            for _, prior in ipairs(retirements) do
                local recent = isRecentRetirement(prior, id, retirementAt)
                if recent and not prior.key and prior.id == id then
                    local unbound = observation.unboundRetirements or {}
                    addRetirement(unbound, prior)
                    observation.unboundRetirements = unbound
                elseif recent and prior.key and (prior.finished or prior.selected or prior.id == id)
                    and (not identity or prior.identity == identity or observation.recheckLinkUntil) then
                    local verified = canRetire(prior)
                    if verified and identity == prior.identity then
                        rememberRetiredBinding(self, id, observation, prior)
                    elseif verified or prior.id == id or (prior.selected and not prior.finished) then
                        -- A known same-ID retirement also needs a retry when active IDs are masked.
                        deferRetirement(observation, prior)
                    end
                end
            end
            self.observations[id] = observation
            self.cancelled[id] = nil
        end
    elseif event == "CANCEL_LOOT_ROLL" then
        local id = key(first)
        if id then
            local observation = self.observations[id]
            local now = number(read(_G.GetTime))
            if not consumeChoiceCancel(observation, now) then
                if observation and observation.promptDeadline and not observation.promptCancelConsumed then
                    observation.cancelledAt = now
                    self.cancelled[id] = observation
                else
                    self.cancelled[id] = true
                end
                local prior = popupEvidence(id, observation)
                if prior and pendingChoiceResult(observation, now) then prior.selected = true end
                preserveUnresolvedOverlap(self.observations, observation, prior)
                retirePopup(self.retired, prior, now, true)
                self.observations[id] = nil
            end
        end
    elseif event == "CANCEL_ALL_LOOT_ROLLS" then
        local previous, cancelled, waits = self.observations, self.cancelled, self.promptWaits
        local retired, now = self.retired, number(read(_G.GetTime))
        self:Reset()
        for id in pairs(cancelled) do cancelled[id] = true end
        for id in pairs(waits or {}) do cancelled[id] = true end
        for id, observation in pairs(previous) do
            cancelled[id] = true
            retirePopup(retired, popupEvidence(id, observation), now, true)
        end
        for id in pairs(readActiveRollSet() or {}) do cancelled[id] = true end
        visitReportedRollIDs(function(id) cancelled[id] = true end)
        self.cancelled, self.retired, self.promptWaits = cancelled, retired, waits
        self:Publish({})
    elseif event == "LOOT_HISTORY_CLEAR_HISTORY" then
        self.history, self.updates, self.historyRetries, self.retired = {}, {}, {}, {}
        for _, observation in pairs(self.observations) do clearHistoryBinding(observation) end
        self:Publish({})
    elseif event == "LOOT_HISTORY_UPDATE_DROP" or event == "LOOT_HISTORY_UPDATE_ENCOUNTER" then
        local encounter = key(first)
        if encounter then
            self.recheckLinks = true
            if event == "LOOT_HISTORY_UPDATE_ENCOUNTER" then
                queueHistoryUpdate(self.updates, encounter)
            else
                local lootKey = key(second)
                if lootKey then queueHistoryUpdate(self.updates, encounter, lootKey) end
            end
        end
    elseif event == "GROUP_ROSTER_UPDATE" or event == "DISPLAY_SIZE_CHANGED" or event == "UI_SCALE_CHANGED" then
        self.forceRefresh = true
    end
    -- Blizzard may install, replace or remove a popup later in the same event dispatch.
    self:Wake(event == "PLAYER_ENTERING_WORLD" or event == "LOOT_HISTORY_CLEAR_HISTORY")
end

function Source:Start(onChange, initiallyEnabled)
    self.onChange = onChange
    if self.frame then return end
    local frame = CreateFrame("Frame")
    self.frame = frame
    self.inWorld = true
    frame:Hide()
    if type(_G.hooksecurefunc) == "function" then
        local function rememberChoice(rollID)
            if not self.enabled or not self.inWorld then return end
            local id, now = key(rollID), number(read(_G.GetTime))
            if not id or not now then return end
            local observation = self.observations[id]
            -- The client can remove the prompt before the post-hook runs.
            local cancelled = self.cancelled[id]
            if type(cancelled) == "table" and cancelled.cancelledAt
                and now >= cancelled.cancelledAt and now - cancelled.cancelledAt <= REFRESH_INTERVAL then
                observation = cancelled
                observation.promptCancelConsumed = true
                self.observations[id], self.cancelled[id] = observation, nil
            end
            if observation and observation.promptDeadline and now < observation.promptDeadline then
                observation.selectionUntil = now + CHOICE_CONFIRM_WINDOW
                if observation.recheckStart == "anchor" then observation.anchorChoice = true end
                self:Wake(true)
            end
        end
        if type(_G.RollOnLoot) == "function" then _G.hooksecurefunc("RollOnLoot", rememberChoice) end
        if type(_G.ConfirmLootRoll) == "function" then _G.hooksecurefunc("ConfirmLootRoll", rememberChoice) end
    end
    for _, event in ipairs(LIFECYCLE_EVENTS) do frame:RegisterEvent(event) end
    local elapsed = 0
    frame:SetScript("OnEvent", function(_, event, first, second) self:OnEvent(event, first, second) end)
    frame:SetScript("OnUpdate", function(_, delta)
        elapsed = elapsed + delta
        if elapsed < REFRESH_INTERVAL and not self.promptPending then return end
        self.promptPending = nil
        elapsed = 0
        local dirty = self.dirty
        self.dirty = false
        local active, reportedCancelled = self:Refresh(dirty)
        if not active then
            -- Blizzard can continue reporting a cancelled popup during a later wake.
            self.cancelled, self.updates = reportedCancelled, {}
            self.disabledRollHints = nil
            frame:Hide()
        end
    end)
    self:SetEnabled(initiallyEnabled ~= false)
end

function Source:SetEnabled(enabled)
    enabled = enabled == true
    if not self.frame or self.enabled == enabled then return end
    self.enabled = enabled
    if not enabled and self.observations then
        -- Repeated toggles can precede the next refresh that prunes cancelled IDs.
        local previous = self.cancelled
        self.cancelled = {}
        for id in pairs(previous) do rememberDisabledCancel(self, id) end
        local hints = self.disabledRollHints or {}
        local known = {}
        for id in pairs(self.promptWaits or {}) do
            if not previous[id] then known[id] = true end
        end
        local now = number(read(_G.GetTime))
        for id, observation in pairs(self.observations) do
            local evidence = popupEvidence(id, observation)
            known[id] = evidence or true
            if evidence and observation.lastPromptBounds and now and keepAfterChoice(observation, now) then
                -- A selected roll may have no native popup to rediscover on enable.
                observation.rendered, observation.renderedFrom, observation.visible = nil, nil, nil
                evidence.retained = observation
            end
            local ambiguous = observation.ambiguous or (observation.provisionalOverlap and not observation.cancelledChoice)
            local finished = hasProvenCompletion(observation) and observation.historyKey ~= nil
                and confirmedStart(observation) ~= nil
            if observation.identity and (finished or ambiguous or observation.cancelledChoice or observation.maskedNames or observation.maskedWinner
                or observation.recheckLinkUntil or observation.recheckStart
                or observation.retiredHistory or observation.unboundRetirements or observation.maskedRetirements) then
                hints[id] = {
                    identity = observation.identity, start = observation.start,
                    ambiguous = ambiguous, recheckLinkUntil = observation.recheckLinkUntil,
                    provisional = observation.provisionalOverlap and not observation.ambiguous or nil,
                    recheckStart = observation.recheckStart, recheckDuration = observation.recheckDuration,
                    anchorCheckUntil = observation.anchorCheckUntil,
                    historyKey = observation.historyKey,
                    historyStart = observation.historyStart,
                    historyEncounter = observation.historyEncounter, rosterSize = observation.rosterSize,
                    maskedNames = observation.maskedNames, maskedWinner = observation.maskedWinner,
                    retiredHistory = observation.retiredHistory, unboundRetirements = observation.unboundRetirements,
                    maskedRetirements = observation.maskedRetirements,
                    cancelledChoice = observation.cancelledChoice,
                    choiceRetryUntil = observation.choiceRetryUntil,
                    finished = finished or nil,
                }
            end
        end
        self.disabledRollHints = next(hints) and hints or nil
        self.disabledKnownRolls = next(known) and known or nil
    end
    local cancelled, retired = self.cancelled, self.retired
    self:Reset()
    self.cancelled, self.retired = cancelled or {}, retired or {}
    if enabled then
        local known = self.disabledKnownRolls
        for _, id in ipairs(self.disabledCancels or {}) do self.cancelled[id] = true end
        self.disabledKnownRolls, self.disabledCancels = nil, nil
        for _, event in ipairs(EVENTS) do self.frame:RegisterEvent(event) end
        if self.inWorld then
            -- Rebuild relevant starts only after reads are enabled. Lifecycle events
            -- received while disabled retained the old clean observation for this handoff.
            local now = number(read(_G.GetTime))
            for id, state in pairs(known or {}) do
                if type(state) == "table" then
                    if state.retained and (state.restart or (now and keepAfterChoice(state.retained, now))) then
                        self.observations[id] = state.retained
                        if not state.retained.resumeFinished then
                            state.retained.resumeUntil = now and now + HISTORY_RETRY_WINDOW
                        end
                        if not state.restart and pendingChoiceResult(state.retained, now) then
                            -- Both sides survived the toggle. Recheck their evidence
                            -- together instead of freezing a tentative overlap.
                            for _, hint in pairs(self.disabledRollHints or {}) do
                                if hint.provisional and hint.identity == state.identity then
                                    hint.ambiguous = nil
                                end
                            end
                        end
                    end
                    if state.restart then self:OnEvent("START_LOOT_ROLL", id, state.duration, state) end
                end
            end
            self:Wake(true)
        end
    else
        for _, event in ipairs(EVENTS) do self.frame:UnregisterEvent(event) end
        self.frame:Hide()
        self:Publish({})
    end
end
