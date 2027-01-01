-- Loot chat format parsing adapted from Loot Rolls Inspector by Carlos (MIT).
local _, ns = ...

ns.CaptureEvents = {
    "LOOT_HISTORY_UPDATE_DROP",
    "LOOT_HISTORY_UPDATE_ENCOUNTER",
    "LOOT_HISTORY_CLEAR_HISTORY",
    "START_LOOT_ROLL",
    "CANCEL_LOOT_ROLL",
    "CANCEL_ALL_LOOT_ROLLS",
    "CHAT_MSG_LOOT",
}

local isSecret = _G.issecretvalue or function() return false end
local START_TOLERANCE = 2
local LATE_CHAT_GRACE = 2
local DROP_RETRY_INTERVAL = 0.5
local DROP_READ_RETRIES = 4
local CHAT_LINK_RETRY_INTERVAL = 0.25
local CHAT_LINK_RETRIES = 4
local CHAT_COUNTDOWN_TOLERANCE = 0.1
local CHAT_COUNTDOWN_ROUNDING = 0.001

local clean, read = ns.CleanValue, ns.ReadAPI

local function nonempty(value)
    local s = clean(value, "string")
    if s and s ~= "" then return s end
end

local function id(value)
    local n = clean(value, "number")
    if n and n >= 0 and n % 1 == 0 then return n end
end

local function rollValue(value)
    local n = id(value)
    if n and n >= 1 and n <= 100 then return n end
end

local itemLink, playerName = ns.ParseLootItemLink, ns.ParseLootPlayerName

local STATE_NAMES = {
    { "NeedMainSpec", "need" },
    { "NeedOffSpec", "need" },
    { "Greed", "greed" },
    { "Disenchant", "disenchant" },
    { "Transmog", "transmog" },
    { "Pass", "pass" },
    { "NoRoll", "undecided" },
}

local groupMember

local function readRoll(raw, stateTypes)
    if not clean(raw, "table") then return nil end
    local state = id(raw.state)
    local rollType = state and stateTypes[state]
    if not rollType then return nil end
    return {
        name = nonempty(raw.playerName),
        class = nonempty(raw.playerClass),
        type = rollType,
        value = rollValue(raw.roll),
    }, state
end

local function missingRollValue(raw)
    return not raw or isSecret(raw.roll) or raw.roll == nil
end

local function missingSavedDetails(previous, roll, raw, sameState)
    if not sameState then return false end
    local rawScoreMissing = missingRollValue(raw)
    local missingScore = not roll.value and rawScoreMissing
    local missingClass = not roll.class and (isSecret(raw.playerClass) or raw.playerClass == nil)
    if not missingScore and not missingClass then return false end
    for _, old in ipairs(previous) do
        if old.name == roll.name and old.type == roll.type
            and ((missingClass and old.class and (rawScoreMissing or old.value == roll.value))
                or (missingScore and old.value and (not old.class or old.class == roll.class))) then
            return true
        end
    end
    return false
end

local function maskParticipant(slot, name)
    if not name then return end
    slot.maskedNames = slot.maskedNames or {}
    slot.maskedNames[name] = true
end

local function readRolls(rawRolls, stateTypes, previous, resolveLevels, slot, winningRoll, winnerName)
    local playersByGUID, restoredChanges = slot.playersByGUID, slot.restoredChanges
    if not clean(rawRolls, "table") then return nil end
    local uniqueGUIDs = {}
    for _, raw in ipairs(rawRolls) do
        if clean(raw, "table") then
            local guid = nonempty(raw.playerGUID)
            if guid then
                uniqueGUIDs[guid] = uniqueGUIDs[guid] == nil
            elseif isSecret(raw.playerGUID) then
                -- The identity can be masked before the choice is readable.
                local name = rawequal(raw, winningRoll) and winnerName or nonempty(raw.playerName)
                maskParticipant(slot, name)
            end
        end
    end
    local rolls = {}
    local complete = true
    local retryDetails, maskedWinner, missingSaved
    for _, raw in ipairs(rawRolls) do
        local roll, state = readRoll(raw, stateTypes)
        if roll and roll.name then
            roll.isWinner = winningRoll ~= nil and rawequal(raw, winningRoll)
            if roll.isWinner and winnerName then roll.name = winnerName end
            local guid = nonempty(raw.playerGUID)
            local guidRestricted = not guid and slot.maskedNames and slot.maskedNames[roll.name]
            local known = guid and uniqueGUIDs[guid] and playersByGUID[guid]
            if guid then
                if known and (not roll.class or not known.class or known.class == roll.class) then
                    roll.class, roll.level = roll.class or known.class, known.level
                    -- A restricted score cannot replace an earlier score for
                    -- this exact participant and native roll choice.
                    if state == known.state and not roll.value and missingRollValue(raw) then
                        roll.value = known.value
                    end
                end
            elseif not guidRestricted then
                local matched
                for _, old in ipairs(previous) do
                    if old.name == roll.name and old.class == roll.class then
                        if matched then
                            matched = nil
                            break
                        end
                        matched = old
                    end
                end
                roll.level = matched and matched.level
            end
            if not roll.level and resolveLevels and not guidRestricted then
                local class, level = groupMember(roll.name, guid)
                if class and (class == roll.class or (guid and not roll.class)) then
                    roll.class, roll.level = class, level
                end
            end
            if guidRestricted or (not roll.class and isSecret(raw.playerClass)) or (not roll.value and isSecret(raw.roll)) then
                retryDetails = true
            end
            if restoredChanges then
                -- A partial roster may advance the GUID cache without replacing the archive.
                -- Remember a confirmed choice change until the new roster is accepted.
                if known and state ~= known.state then restoredChanges[guid] = true end
                if not missingSaved then
                    missingSaved = missingSavedDetails(previous, roll, raw, not restoredChanges[guid])
                end
            end
            maskedWinner = maskedWinner or isSecret(raw.isWinner)
            if guid and uniqueGUIDs[guid] then
                playersByGUID[guid] = { class = roll.class, level = roll.level, state = state, value = roll.value }
            end
            rolls[#rolls + 1] = roll
        else
            complete = false
        end
    end
    for guid, unique in pairs(uniqueGUIDs) do
        if not unique then playersByGUID[guid] = nil end
    end
    return rolls, complete, retryDetails, maskedWinner, missingSaved
end

local function sameRolls(a, b)
    if #a ~= #b then return false end
    for i, lhs in ipairs(a) do
        local rhs = b[i]
        if lhs.name ~= rhs.name or lhs.class ~= rhs.class or lhs.type ~= rhs.type
            or lhs.value ~= rhs.value or lhs.isWinner ~= rhs.isWinner or lhs.level ~= rhs.level then
            return false
        end
    end
    return true
end

local function coversRoster(newRolls, previous)
    if #newRolls < #previous then return false end
    local names = {}
    for _, roll in ipairs(newRolls) do names[roll.name] = (names[roll.name] or 0) + 1 end
    for _, roll in ipairs(previous) do
        local count = names[roll.name]
        if not count or count == 0 then return false end
        names[roll.name] = count - 1
    end
    return true
end

local function savedWinnerGUID(entry)
    local saved = entry.inspections and entry.inspections[entry.winner]
    return saved and saved.atDrop and nonempty(saved.guid)
end

local function markedAsOther(winner, vote, guid)
    if winner and clean(winner.isSelf, "boolean") == false then return true end
    if not vote or clean(vote.isSelf, "boolean") ~= false then return false end
    -- Matching a short name alone is not enough. Accept the negative flag
    -- from the independently marked winner or a matching GUID.
    return clean(vote.isWinner, "boolean") == true or (guid and nonempty(vote.playerGUID) == guid)
end

local function winnerIdentity(slot, name, guid, winner, vote)
    local entry = slot.entry
    local playerGUID = guid and nonempty(read(_G.UnitGUID, "player"))
    local own
    if playerGUID then
        own = playerGUID == guid
    elseif markedAsOther(winner, vote, guid) then
        own = false
    end
    if not guid then return nil, own end
    local previous = slot.winnerGUID or savedWinnerGUID(entry)
    local identity
    if previous then
        identity = guid == previous and "same" or "changed"
    elseif name and name == entry.winner and entry.wonByPlayer ~= nil then
        -- With no saved gear the per-character verdict may be all that
        -- distinguishes namesakes after a reload. Wait for our own GUID
        -- before overwriting either the score or the ownership decision.
        if not playerGUID then return "pending" end
        if own ~= entry.wonByPlayer then identity = "changed" end
    end
    if identity == "changed" and name == entry.winner and slot.restoredChanges then
        slot.restoredChanges[guid] = true
    end
    return identity, own, playerGUID
end

-- Do not replace a confirmed winner or its votes with a partial all-pass refresh.
local function confirmsAllPassed(raw, states, entry, winnerGUID)
    if isSecret(raw.winner) or raw.winner ~= nil or not clean(raw.rollInfos, "table") then return false end
    local passes, found = {}, not entry.winner
    for _, vote in ipairs(raw.rollInfos) do
        local roll = readRoll(vote, states)
        if not roll or not roll.name or roll.type ~= "pass" or isSecret(vote.isWinner)
            or vote.isWinner == true then return false end
        if roll.name == entry.winner then
            local guid = nonempty(vote.playerGUID)
            if guid and not winnerGUID then
                -- On reload the session binding is gone. Check any remaining identity evidence.
                winnerGUID = savedWinnerGUID(entry)
                local own = clean(entry.wonByPlayer, "boolean")
                if own ~= nil and not winnerGUID then
                    local playerGUID = nonempty(read(UnitGUID, "player"))
                    if not playerGUID or (guid == playerGUID) ~= own then return false end
                end
            end
            if found or isSecret(vote.playerGUID) or isSecret(vote.playerClass)
                or (guid and winnerGUID and guid ~= winnerGUID)
                or (roll.class and entry.winnerClass and roll.class ~= entry.winnerClass) then return false end
            found = true
        end
        passes[#passes + 1] = roll
    end
    return found and #passes > 0 and coversRoster(passes, entry.rolls)
end

-- Only combine names after FindWinningLootRoll has proved they identify one
-- player. Keep the surname in the archive once session GUIDs are gone.
function ns.LootWinnerName(winnerName, rollName)
    if not winnerName or (rollName and #rollName > #winnerName) then return rollName end
    return winnerName
end

-- The separate winner and the roster marker can both be stale. Missing
-- state is different: the winner can arrive before their choice is readable.
function ns.ReadLootWinner(value)
    local raw = clean(value, "table")
    if not raw then return end
    local state = id(raw.state)
    local enum = _G.Enum and _G.Enum.EncounterLootDropRollState
    if state and enum and (state == enum.Pass or state == enum.NoRoll) then return nil, raw end
    return raw
end

function ns.FindWinningLootRoll(rawRolls, winnerName, winnerGUID, winnerClass, prior)
    if prior and winnerName and (not winnerGUID or winnerGUID == "")
        and (prior.maskedWinner == winnerName or prior.maskedNames and prior.maskedNames[winnerName]) then
        winnerGUID = false
    end
    if not clean(rawRolls, "table") then return nil end
    local marked, exactGUID, matchedName
    local duplicateGUID, duplicateName, hiddenName
    for _, raw in ipairs(rawRolls) do
        if clean(raw, "table") then
            local name = nonempty(raw.playerName)
            local guid = nonempty(raw.playerGUID)
            if clean(raw.isWinner, "boolean") == true and ns.ReadLootWinner(raw) then
                if marked then return nil, true end
                marked = raw
            end
            if winnerGUID and guid == winnerGUID then
                duplicateGUID = duplicateGUID or exactGUID ~= nil
                exactGUID = raw
            elseif winnerGUID ~= false and name and name == winnerName and (not winnerGUID or not guid) then
                duplicateName = duplicateName or matchedName ~= nil or isSecret(raw.playerGUID)
                    or (not guid and prior and prior.maskedNames and prior.maskedNames[name])
                matchedName = raw
            elseif not name and (not winnerGUID or not guid) then
                hiddenName = true
            end
        else
            hiddenName = true
        end
    end
    local candidate = marked
    if not candidate and not duplicateGUID then
        candidate = exactGUID or (not duplicateName and not hiddenName and matchedName)
    end
    if not candidate then return nil end
    local name = nonempty(candidate.playerName)
    local class = nonempty(candidate.playerClass)
    local guid = nonempty(candidate.playerGUID)
    if winnerGUID and guid and guid ~= winnerGUID then return nil, marked ~= nil end
    if winnerName and name and winnerName ~= name then
        -- Forever can abbreviate just one of the two names. Only a unique
        -- matching GUID can establish that the roster row belongs to the winner.
        if candidate ~= exactGUID or duplicateGUID
            or (ns.LootFirstName(name) ~= winnerName and ns.LootFirstName(winnerName) ~= name) then
            return nil, marked ~= nil
        end
    end
    if winnerClass and class and winnerClass ~= class then return nil, marked ~= nil end
    return candidate, marked ~= nil
end

-- Evidence from a partial roster may invalidate stale gear, but must never
-- authorize a new inspection or attribute a vote. This key is session-only.
local incompleteRoster = {}
local function bindParticipantGUIDs(rawRolls, winnerName, winnerGUID, winnerHidden, winningRoll, maskedNames)
    local bindings, names = {}, {}
    if winnerHidden or isSecret(rawRolls) then bindings[incompleteRoster] = true end
    for _, raw in ipairs(clean(rawRolls, "table") or {}) do
        local name = clean(raw, "table") and nonempty(raw.playerName)
        if name and rawequal(raw, winningRoll) then name = winnerName or name end
        if not name then
            bindings[incompleteRoster] = true
        elseif names[name] or isSecret(raw.playerGUID)
            or (maskedNames and maskedNames[name] and not nonempty(raw.playerGUID)) then
            bindings[name] = false
        else
            bindings[name] = nonempty(raw.playerGUID)
        end
        if name then names[name] = true end
    end
    if winnerName and winnerGUID ~= nil then
        local current = bindings[winnerName]
        if current == nil then
            bindings[winnerName] = winnerGUID
        elseif current ~= winnerGUID then
            bindings[winnerName] = false
        end
    end
    if maskedNames and winningRoll and winnerName and bindings[winnerName] then
        local rawName = nonempty(winningRoll.playerName)
        if rawName and not names[rawName] then maskedNames[rawName] = nil end
    end
    return next(bindings) and bindings or nil
end

local function sameBindings(a, b)
    if a == b then return true end
    if not a or not b then return false end
    for name, guid in pairs(a) do if b[name] ~= guid then return false end end
    for name in pairs(b) do if a[name] == nil then return false end end
    return true
end

-- Keep a confirmed long/short name pair together across an incomplete
-- refresh. Never infer a new alias or attach its gear from a name alone.
local function maskedAlias(slot, entry, rolls, name, guid, class)
    if not slot.winnerAlias or not entry.winner or not slot.winnerGUID
        or (guid and guid ~= slot.winnerGUID) or (class and entry.winnerClass and class ~= entry.winnerClass)
        or (name and name ~= entry.winner and name ~= ns.LootFirstName(entry.winner)) then return end
    local candidate
    for _, vote in ipairs(clean(rolls, "table") or {}) do
        if clean(vote, "table") and nonempty(vote.playerName) == slot.winnerAlias then
            local voteGUID, token = nonempty(vote.playerGUID), nonempty(vote.playerClass)
            if candidate or (voteGUID and (guid or voteGUID ~= slot.winnerGUID))
                or (token and entry.winnerClass and token ~= entry.winnerClass) then return end
            candidate = vote
        end
    end
    return candidate
end

local CHAT_FORMATS = {
    { "LOOT_ROLL_NEED", "need", { "player", "link" } },
    { "LOOT_ROLL_NEED_SELF", "need", { "link" } },
    { "LOOT_ROLL_GREED", "greed", { "player", "link" } },
    { "LOOT_ROLL_GREED_SELF", "greed", { "link" } },
    { "LOOT_ROLL_DISENCHANT", "disenchant", { "player", "link" } },
    { "LOOT_ROLL_DISENCHANT_SELF", "disenchant", { "link" } },
    { "LOOT_ROLL_PASSED", "pass", { "player", "link" } },
    { "LOOT_ROLL_PASSED_SELF", "pass", { "link" } },
    { "LOOT_ROLL_PASSED_AUTO", "pass", { "player", "link" } },
    { "LOOT_ROLL_PASSED_AUTO_FEMALE", "pass", { "player", "link" } },
    { "LOOT_ROLL_PASSED_SELF_AUTO", "pass", { "link" } },
    { "LOOT_ROLL_ROLLED_NEED", "need", { "value", "link", "player" } },
    { "LOOT_ROLL_ROLLED_GREED", "greed", { "value", "link", "player" } },
    { "LOOT_ROLL_ROLLED_DE", "disenchant", { "value", "link", "player" } },
    { "LOOT_ROLL_WON_NO_SPAM_NEED", "won", { "player", "value", "link" }, "need" },
    { "LOOT_ROLL_WON_NO_SPAM_GREED", "won", { "player", "value", "link" }, "greed" },
    { "LOOT_ROLL_WON_NO_SPAM_DE", "won", { "player", "value", "link" }, "disenchant" },
    { "LOOT_ROLL_YOU_WON_NO_SPAM_NEED", "won", { "value", "link" }, "need" },
    { "LOOT_ROLL_YOU_WON_NO_SPAM_GREED", "won", { "value", "link" }, "greed" },
    { "LOOT_ROLL_YOU_WON_NO_SPAM_DE", "won", { "value", "link" }, "disenchant" },
    { "LOOT_ROLL_WON", "won", { "player", "link" } },
    { "LOOT_ROLL_YOU_WON", "won", { "link" } },
    { "LOOT_ROLL_ALL_PASSED", "allpassed", { "link" } },
}

local function compileChatRules()
    local rules = {}
    for _, spec in ipairs(CHAT_FORMATS) do
        local fmt = nonempty(_G[spec[1]])
        if fmt then
            local pattern, positions = { "^" }, {}
            local offset, nextArgument = 1, 1
            while offset <= #fmt do
                local remaining = fmt:sub(offset)
                local index, kind, after = remaining:match("^%%(%d+)%$([sd])()")
                if not index then
                    kind, after = remaining:match("^%%([sd])()")
                    index = nextArgument
                end
                if kind then
                    positions[#positions + 1] = tonumber(index)
                    nextArgument = nextArgument + 1
                    pattern[#pattern + 1] = kind == "d" and "(%d+)" or "(.-)"
                    offset = offset + after - 1
                else
                    local char = fmt:sub(offset, offset)
                    if remaining:sub(1, 2) == "%%" then offset = offset + 1 end
                    pattern[#pattern + 1] = char:gsub("([%^%$%(%)%%%.%[%]%*%+%-%?])", "%%%1")
                    offset = offset + 1
                end
            end
            pattern[#pattern + 1] = "$"
            rules[#rules + 1] = {
                pattern = table.concat(pattern), positions = positions, fields = spec[3], kind = spec[2],
                winnerType = spec[4],
            }
        end
    end
    return rules
end

local lootSurnameSeparator = ns.LootSurnameSeparator

function ns.MatchesHiddenLootSurname(name, first)
    if not nonempty(name) or not nonempty(first) or name:sub(1, #first) ~= first then return false end
    local rest = name:sub(#first + 1)
    local separator = lootSurnameSeparator()
    return rest == "" or rest:match("^[%s%-]") ~= nil
        or (separator ~= nil and rest:sub(1, #separator) == separator)
end

local function unitNames(unit)
    local nameUtil = _G.NameUtil
    local fullNameMethod = nameUtil and nameUtil.GetUnmodifiedUnitFullName
    local full = playerName(read(fullNameMethod, unit))
    local unitName = _G.UnitNameUnmodified or _G.UnitName
    if type(unitName) ~= "function" then return full end
    local ok, first, suffix = pcall(unitName, unit)
    if not ok then return full end
    local restricted = isSecret(first) or isSecret(suffix)
    first, suffix = playerName(first), playerName(suffix)
    if first and (not full or full == first) then
        local surnameSeparator = lootSurnameSeparator()
        if suffix and surnameSeparator then
            full = first .. surnameSeparator .. suffix
        elseif suffix and type(fullNameMethod) ~= "function" then
            full = first .. "-" .. suffix
        end
    end
    return full, first, restricted, suffix
end

ns.GetLootPlayerNames = unitNames

local function parseChat(rules, message)
    if not nonempty(message) then return end
    for _, rule in ipairs(rules) do
        local matches = { message:match(rule.pattern) }
        if #matches > 0 then
            local result = { kind = rule.kind, winnerType = rule.winnerType }
            local extra = #rule.positions - #rule.fields
            for i, position in ipairs(rule.positions) do
                local field = rule.fields[position - extra]
                if field then result[field] = matches[i] end
            end
            local link, identity = itemLink(result.link)
            if link then
                result.identity = identity
                local name = result.player
                if not name or name == _G.YOU or name == "you" or name == "You" then
                    local full, first = unitNames("player")
                    name = full or first
                    result.isSelf = true
                end
                result.player = playerName(name)
                result.value = rollValue(tonumber(result.value))
                return result
            end
        end
    end
end

groupMember = function(name, guid)
    if not name and not guid then return end
    local size, raid = ns.ReadGroupRoster()
    if not size and not guid then return end
    local seenUnit, seenName, unknownName
    local seenGUID
    local function consider(unit)
        local candidate = nonempty(read(_G.UnitGUID, unit))
        if guid then
            if candidate == guid then
                seenUnit, seenGUID = unit, candidate
                return true
            end
            return
        end
        local fullName, short, restricted = unitNames(unit)
        if restricted and (not fullName or fullName == short)
            and (not short or ns.MatchesHiddenLootSurname(name, short)) then
            unknownName = true
        elseif not fullName and not short and (candidate
            or clean(read(_G.UnitExists, unit), "boolean") == true) then
            unknownName = true
        end
        if name == fullName or (name == short and (not fullName or ns.MatchesHiddenLootSurname(fullName, short))) then
            if seenUnit then
                seenUnit = false
                return true
            end
            seenUnit, seenName, seenGUID = unit, fullName or short, candidate
        end
    end
    local found = not raid and consider("player")
    if not found and size then
        local count = raid and size or math.max(0, size - 1)
        for index = 1, count do
            if consider((raid and "raid" or "party") .. index) then break end
        end
    end
    if seenUnit == false then return nil, nil, nil, true end
    if seenUnit and not unknownName and type(_G.UnitClass) == "function" then
        local ok, _, class = pcall(_G.UnitClass, seenUnit)
        if ok then
            local level = id(read(_G.UnitLevel, seenUnit))
            if nonempty(read(_G.UnitGUID, seenUnit)) ~= seenGUID then return end
            return nonempty(class), level and level > 0 and level or nil, seenName
        end
    end
end

function ns.NewCapture(callbacks)
    local engine = {}
    local groups = callbacks.groups
    local api = _G.C_LootHistory or {}
    local enum = _G.Enum and _G.Enum.EncounterLootDropRollState or {}
    local states = {}
    for _, entry in ipairs(STATE_NAMES) do
        local state = id(enum[entry[1]])
        if state then states[state] = entry[2] end
    end
    local available = next(states) ~= nil
        and type(api.GetSortedInfoForDrop) == "function"
        and type(api.GetSortedDropsForEncounter) == "function"
    local seen = {}
    local readRetries = setmetatable({}, { __mode = "k" })
    local encounterRetry = {}
    local participantGUIDs = setmetatable({}, { __mode = "k" })
    local captureStart
    local historyGeneration = 0
    local started = false
    local chatRules = compileChatRules()
    local chatByID = {}
    local chatByLink = {}
    local nativeActive = {}
    local nativeCompleted = {}
    local nativeCompletionOrder = 0
    local coveredRolls = {}
    local pendingChatLinks = {}
    local cancelledChatLinks = {}
    local canSchedule = type(_G.C_Timer) == "table" and type(_G.C_Timer.After) == "function"
    local fallbackAvailable = type(_G.GetLootRollItemLink) == "function"
        and canSchedule and #chatRules > 0

    local function removeChatSlot(slot)
        if chatByID[slot.id] == slot then chatByID[slot.id] = nil end
        local group = chatByLink[slot.identity]
        if group then
            group[slot] = nil
            if not next(group) then chatByLink[slot.identity] = nil end
        end
    end

    local function closeChatSlot(slot)
        local entry = slot.entry
        if not entry.done and not entry.closed then
            entry.closed = true
            slot.closedAt = time()
            callbacks.onDrop(entry, false)
        end
    end

    local function rememberCancelledChatLink(rollID, slot)
        if not slot then return end
        local hint = { identity = slot.identity }
        cancelledChatLinks[rollID] = hint
        _G.C_Timer.After(LATE_CHAT_GRACE, function()
            if cancelledChatLinks[rollID] == hint then cancelledChatLinks[rollID] = nil end
        end)
    end

    local function suppressChatSlot(slot, replacement)
        removeChatSlot(slot)
        if callbacks.onRemove then
            callbacks.onRemove(slot.entry, replacement)
        else
            local entry = slot.entry
            entry.rolls = {}
            entry.winner, entry.winnerClass, entry.winnerType, entry.winnerValue = nil, nil, nil, nil
            entry.done, entry.allpassed, entry.closed, entry.ambiguous = false, false, true, true
            callbacks.onDrop(entry, false)
        end
    end

    local function markAmbiguous(slot)
        local entry = slot.entry
        if entry.ambiguous then return end
        entry.ambiguous = true
        entry.rolls = {}
        entry.winner, entry.winnerClass, entry.winnerType, entry.winnerValue = nil, nil, nil, nil
        entry.done, entry.allpassed = false, false
        callbacks.onDrop(entry, false)
    end

    local function stopNativeActivity(slot)
        slot.expiry = nil
        local entries = nativeActive[slot.identity]
        if entries then
            entries[slot] = nil
            if not next(entries) then nativeActive[slot.identity] = nil end
        end
    end

    local function closeNativeSlot(slot)
        stopNativeActivity(slot)
        local entry = slot.entry
        if entry and not entry.done and not entry.closed then
            entry.closed = true
            if not slot.unpublished then callbacks.onDrop(entry, false) end
        end
    end

    local function rememberNativeCompletion(slot, observedAt)
        local identity = slot.identity
        local entries = nativeCompleted[identity] or {}
        nativeCompleted[identity] = entries
        nativeCompletionOrder = nativeCompletionOrder + 1
        slot.completionOrder = nativeCompletionOrder
        entries[slot] = observedAt
        _G.C_Timer.After(LATE_CHAT_GRACE + 1, function()
            if nativeCompleted[identity] ~= entries then return end
            entries[slot] = nil
            if not next(entries) then nativeCompleted[identity] = nil end
        end)
    end

    local function observeNativeActivity(slot, raw, terminal)
        if terminal then
            stopNativeActivity(slot)
            return false
        end
        local identity = slot.identity
        if slot.entry.closed or slot.entry.done then return false end

        local duration = clean(raw.duration, "number")
        if duration and duration > 0 then slot.duration = duration end
        local margin = slot.duration or 120
        local historyTime = clean(read(api.GetLootHistoryTime), "number")
        local remaining = margin
        if historyTime and historyTime >= slot.startTime then
            remaining = margin - (historyTime - slot.startTime)
        end
        if remaining <= -2 then
            stopNativeActivity(slot)
            slot.entry.closed = true
            return true
        end
        if not canSchedule then return false end
        local delay = math.min(180, math.max(0, remaining + 2))
        local expires = time() + delay
        if slot.expiry and slot.expires <= expires then return false end
        local entries = nativeActive[identity] or {}
        nativeActive[identity] = entries
        entries[slot] = true
        local expiry = {}
        slot.expiry, slot.expires = expiry, expires
        _G.C_Timer.After(delay, function()
            if slot.expiry ~= expiry or nativeActive[identity] ~= entries then return end
            closeNativeSlot(slot)
        end)
        return false
    end

    local function coverRoll(rollID, nativeSlot, lifetime, deadline, historyStart, observedAt)
        nativeSlot.covered = true
        local token = { identity = nativeSlot.identity, entry = nativeSlot.entry, deadline = deadline, historyStart = historyStart,
            observedAt = observedAt }
        coveredRolls[rollID] = token
        _G.C_Timer.After(lifetime, function()
            if coveredRolls[rollID] == token then coveredRolls[rollID] = nil end
        end)
    end

    local function sameStart(nativeSlot, historyStart, observedAt)
        if historyStart then return math.abs(nativeSlot.startTime - historyStart) <= START_TOLERANCE end
        return nativeSlot.startedAt and math.abs(nativeSlot.startedAt - observedAt) <= START_TOLERANCE
    end

    local function couldBePredecessor(nativeSlot, predecessor)
        return predecessor and nativeSlot.identity == predecessor.identity
            and sameStart(nativeSlot, predecessor.historyStart, predecessor.observedAt)
    end

    -- Require an exact chat match observed before the next drop began.
    -- A partial list first seen after both starts cannot break a tie.
    local function pairedBefore(slot, laterStart)
        return slot and slot.matchedChat and slot.pairedAt and slot.matchedChat.historyStart == slot.startTime
            and slot.startTime <= slot.pairedAt and slot.pairedAt < laterStart
    end

    local function competingStart(slot, historyStart, other, startTime)
        if other and other.startTime ~= startTime then other = nil end
        if other and other.covered then return false end
        return historyStart ~= slot.startTime
            or not (pairedBefore(slot, startTime) or pairedBefore(other, historyStart))
    end

    -- True proves a unique match, false proves a competing roll. A delayed or
    -- incomplete encounter list proves neither, even if the single drop is ready.
    local function uniqueNativeStart(nativeSlot, historyStart, observedAt, encounterDrops, requireRow)
        local entry = nativeSlot.entry
        local identity, encounterID = nativeSlot.identity, entry.encounterID
        local nativeStart = historyStart or nativeSlot.startTime + (observedAt - nativeSlot.startedAt)
        for other in pairs(nativeActive[identity] or {}) do
            if other ~= nativeSlot and sameStart(other, nativeStart, observedAt)
                and competingStart(nativeSlot, historyStart, other, other.startTime) then return false end
        end
        local rows = encounterDrops or clean(read(api.GetSortedDropsForEncounter, encounterID), "table")
        if not rows then return nil end
        local found, incomplete
        for _, raw in pairs(rows) do
            local item = clean(raw, "table")
            local _, otherIdentity = itemLink(item and item.itemHyperlink)
            if not otherIdentity then
                incomplete = true
            elseif otherIdentity == identity then
                local key, startTime = id(raw.lootListKey), clean(raw.startTime, "number")
                if not key or not startTime then
                    incomplete = true
                elseif key == entry.lootListKey then
                    if startTime == nativeSlot.startTime then found = true else incomplete = true end
                elseif math.abs(startTime - nativeStart) <= START_TOLERANCE then
                    local other = seen[encounterID] and seen[encounterID][key]
                    if competingStart(nativeSlot, historyStart, other, startTime) then return false end
                end
            end
        end
        -- A fresh individual event can lead the list. Late matches and retries
        -- need positive confirmation of the native generation.
        if not incomplete and (found or not requireRow) then return true, found end
    end

    local function sameGroup(nativeSlot, groupID)
        return nativeSlot.entry.groupID == groupID
    end

    local function canReplaceVerdict(slot, previous, raw)
        local entry = slot.entry
        if entry.allpassed then
            return previous.allpassed or confirmsAllPassed(raw, states, previous)
        end
        if not entry.winner then return false end
        if slot.maskedWinner and previous.winner then return false end
        if not slot.winnerGUID and previous.winner then
            -- A namesake may have left since the chat award. A short name
            -- on its own cannot resolve a tie or contradict a full name.
            if entry.ambiguousWinner then return previous.ambiguousWinner end
            if entry.winner == previous.winner then return not previous.ambiguousWinner end
            if entry.winner == ns.LootFirstName(previous.winner) then
                local _, _, fullName = groupMember(entry.winner)
                return fullName == previous.winner
            end
        end
        -- An isWinner marker on a Pass or NoRoll cannot reverse all-pass.
        return not previous.allpassed or (slot.winnerGUID and entry.winnerType)
    end

    local function blockChatForNative(identity, nativeSlot, encounterDrops, raw)
        -- A proven pair belongs to this encounter, key and start time. It
        -- can finish after the lookup window without matching any new roll.
        local candidate = nativeSlot.matchedChat
        local slots = not candidate and chatByLink[identity]
        if not slots and not candidate then return end
        local multiple, pending, hold
        local now = time()
        for _, slot in pairs(slots or {}) do
            -- A previous group's popup can be the only timestamped observation
            -- before a late native read. Never use countdown tolerance across groups.
            local exactPrevious = groups and not nativeSlot.entry.groupID and slot.entry.groupID
                and slot.entry.groupID ~= groups.id and nativeSlot.startTime == slot.historyStart
            local recoveredClock = slot.unclockedGroup and slot.unclockedGroup == nativeSlot.entry.groupID
            -- After chat settles, require the exact start on the same history clock.
            local current = not slot.entry.done or (slot.generation == historyGeneration
                and (now <= slot.expires or nativeSlot.startTime == slot.historyStart))
            if not slot.reserved and current and (exactPrevious or ((sameGroup(nativeSlot, slot.entry.groupID) or recoveredClock)
                and sameStart(nativeSlot, slot.historyStart, slot.entry.t))) then
                multiple = multiple or candidate ~= nil
                candidate = slot
            end
        end
        if multiple then
            for _, slot in pairs(slots) do
                if not slot.entry.done and sameStart(nativeSlot, slot.historyStart, slot.entry.t) then
                    markAmbiguous(slot)
                end
            end
        elseif candidate and not nativeSlot.covered and not couldBePredecessor(nativeSlot, candidate.predecessor) then
            local unique, listed = uniqueNativeStart(nativeSlot, candidate.historyStart, candidate.entry.t, encounterDrops,
                nativeSlot.pendingChat or (candidate.entry.done and now > candidate.expires))
            if unique == false then nativeSlot.matchedChat = nil end
            if unique ~= false and candidate.entry.done and ((not unique and nativeSlot.matchedChat)
                or not canReplaceVerdict(nativeSlot, candidate.entry, raw)) then
                -- A matching start identifies the item, not the result. Keep
                -- the chat verdict until the winner or all-pass is readable.
                pending, hold = candidate.entry, true
                if unique and not nativeSlot.matchedChat and (listed or nativeSlot.startTime == candidate.historyStart) then
                    -- Preserve chat replay protection without letting another
                    -- drop claim the same award, even if the key is recycled.
                    candidate.reserved = true
                    nativeSlot.matchedChat = candidate
                    nativeSlot.pairedAt = clean(read(api.GetLootHistoryTime), "number")
                end
                if nativeSlot.matchedChat then
                    -- A proven earlier award cannot compete with the next
                    -- popup for the same item, even if its roster is still hidden.
                    stopNativeActivity(nativeSlot)
                end
            elseif unique then
                nativeSlot.matchedChat = nil
                if chatByID[candidate.id] == candidate then
                    coverRoll(candidate.id, nativeSlot, math.max(2, candidate.expires - now), candidate.deadline,
                        candidate.historyStart, candidate.entry.t)
                else
                    nativeSlot.covered = true
                end
                nativeSlot.entry.groupID = nativeSlot.entry.groupID or candidate.entry.groupID
                suppressChatSlot(candidate, nativeSlot.entry)
            elseif unique == nil and candidate.entry.done and nativeSlot.entry.done then
                -- Retry under the same clock rules as a ready list. Each read
                -- rechecks the grace period before allowing a non-exact start.
                pending = candidate.entry
            elseif unique == false and nativeSlot.pendingChat then
                pending = false -- a separate win may now play its own sound
            end
        end
        if nativeActive[identity] then
            local otherSlots = chatByLink[identity]
            if otherSlots then
                for _, slot in pairs(otherSlots) do
                    if not slot.entry.done then markAmbiguous(slot) end
                end
            end
        end
        return pending, hold
    end

    local function openChatRoll(rollID, duration, link, identity, observedAt, historyStart, deadline, predecessor, groupID, elapsed)
        -- Native history can later disambiguate a restricted clock. In a true
        -- chat-only session the observed START is the only available boundary.
        local unclockedGroup = available and not historyStart and groupID
        if unclockedGroup then groupID = nil end
        local previous = chatByID[rollID]
        local covered = coveredRolls[rollID]
        if (previous and previous.identity == identity) or (covered and covered.identity == identity) then return end
        -- A different item owns the native ID. Keep the old item eligible for late chat.
        if previous then closeChatSlot(previous) end
        chatByID[rollID], coveredRolls[rollID] = nil, nil
        local active = nativeActive[identity]
        local lifetime = math.min(180, math.ceil(duration / 1000) + 5)
        local remainingLifetime = lifetime - (elapsed or 0)
        local nativeMatch, multiple
        for nativeSlot in pairs(active or {}) do
            if (sameGroup(nativeSlot, groupID) or (unclockedGroup and sameGroup(nativeSlot, unclockedGroup)))
                and not nativeSlot.covered and not couldBePredecessor(nativeSlot, predecessor)
                and sameStart(nativeSlot, historyStart, observedAt) then
                multiple = nativeMatch ~= nil
                if multiple then break end
                nativeMatch = nativeSlot
            end
        end
        if nativeMatch and not multiple and uniqueNativeStart(nativeMatch, historyStart, observedAt) then
            coverRoll(rollID, nativeMatch, remainingLifetime, deadline, historyStart, observedAt)
            return
        end
        local entry = { link = link, t = observedAt, rolls = {}, capture = "chat", groupID = groupID }
        if groups then groups:PendingDrop(entry, historyStart) end
        if active then entry.ambiguous = true end
        local slot = { id = rollID, identity = identity, entry = entry, expires = observedAt + lifetime,
            generation = historyGeneration,
            historyStart = historyStart, deadline = deadline, predecessor = predecessor, unclockedGroup = unclockedGroup }
        local group = chatByLink[identity] or {}
        chatByLink[identity] = group
        for _, other in pairs(group) do
            if not other.entry.done and not other.entry.closed and observedAt <= other.expires then
                entry.ambiguous = true
                markAmbiguous(other)
            end
        end
        group[slot], chatByID[rollID] = slot, slot
        callbacks.onDrop(entry, true)
        _G.C_Timer.After(remainingLifetime, function()
            if chatByID[rollID] == slot then closeChatSlot(slot) end
            removeChatSlot(slot)
        end)
        return slot
    end

    local function activeChatRoll(rollID)
        local active = clean(read(_G.GetActiveLootRollIDs), "table")
        if not active then return false end
        local found = false
        for _, rawID in pairs(active) do
            local cleanID = id(rawID)
            if not cleanID then return false end
            if cleanID == rollID then found = true end
        end
        return found
    end

    local function hasActiveChatSibling(rollID, identity, observedAt)
        for slot in pairs(chatByLink[identity] or {}) do
            if slot.id ~= rollID and not slot.entry.done and not slot.entry.closed and observedAt <= slot.expires then
                return true
            end
        end
        return false
    end

    local function startChatRoll(rollID, rollTime)
        if not fallbackAvailable then return end
        rollID = id(rollID)
        if not rollID then return end
        local pending = pendingChatLinks[rollID]
        local duration = clean(rollTime, "number")
        -- An unreadable START cannot displace the countdown from a clean START.
        -- Only millisecond rounding can be accepted as proof of the same roll.
        if not duration or duration <= 0 then
            if pending then pending.maskedStart = true end
            return
        end
        pendingChatLinks[rollID] = nil
        local link, identity = itemLink(read(_G.GetLootRollItemLink, rollID))
        local observedAt = time()
        local historyStart = clean(read(api.GetLootHistoryTime), "number")
        if groups then groups:ObserveClock(historyStart) end
        local loot = clean(_G.C_Loot, "table")
        local fullDuration = loot and clean(read(loot.GetLootRollDuration, rollID), "number")
        local remaining = clean(read(_G.GetLootRollTimeLeft, rollID), "number")
        if historyStart and fullDuration and remaining and remaining > 0 and remaining <= fullDuration
            and fullDuration <= 180000 then
            historyStart = historyStart - (fullDuration - remaining) / 1000
        end
        local now = clean(read(_G.GetTime), "number")
        local deadline = now and remaining and remaining > 0
            and remaining <= math.min(180000, duration + CHAT_COUNTDOWN_TOLERANCE * 1000)
            and type(_G.GetActiveLootRollIDs) == "function" and now + remaining / 1000
        local groupID = groups and groups.id
        if groups and historyStart then groupID = groups:At(historyStart) end
        local join = groups and groups.pending
        local pendingTolerance = pending and pending.maskedStart and CHAT_COUNTDOWN_ROUNDING or CHAT_COUNTDOWN_TOLERANCE
        if pending and (pending.cachedIdentity or not identity) and deadline
            and math.abs(deadline - pending.deadline) <= pendingTolerance then
            -- Repeated START for the same countdown must not abandon a recheck.
            pendingChatLinks[rollID] = pending
            return
        end

        local cancelled = cancelledChatLinks[rollID]
        cancelledChatLinks[rollID] = nil
        local oldChat = chatByID[rollID]
        local previous = oldChat or coveredRolls[rollID]
        local predecessor
        local reuseTolerance = previous and previous.entry.done and CHAT_COUNTDOWN_TOLERANCE or START_TOLERANCE
        if previous and (not identity or identity == previous.identity) and previous.deadline and deadline
            and deadline > previous.deadline + reuseTolerance and activeChatRoll(rollID) then
            -- A settled occurrence can be replaced as soon as its deadline moves beyond countdown rounding.
            predecessor = { identity = previous.identity, historyStart = previous.historyStart,
                observedAt = oldChat and oldChat.entry.t or previous.observedAt }
            chatByID[rollID], coveredRolls[rollID] = nil, nil
            if oldChat then closeChatSlot(oldChat) end
            cancelled = previous
        end
        local canRetry = deadline and not chatByID[rollID] and not coveredRolls[rollID]
        local provisional = canRetry and cancelled and identity == cancelled.identity
        -- A cached link must not erase a known sibling's votes before it is verified.
        local deferOverlap = provisional and hasActiveChatSibling(rollID, identity, observedAt)
        local slot
        if identity then
            if not deferOverlap then
                slot = openChatRoll(rollID, duration, link, identity, observedAt, historyStart, deadline, predecessor, groupID)
            end
            if not provisional then return end
        elseif not canRetry then
            return
        end
        local expires = now + CHAT_LINK_RETRY_INTERVAL * CHAT_LINK_RETRIES + CHAT_COUNTDOWN_TOLERANCE
        local completionOrder = nativeCompletionOrder
        local token, attempts = { cachedIdentity = provisional and identity, deadline = deadline }, 0
        pendingChatLinks[rollID] = token
        local function refreshLink()
            if pendingChatLinks[rollID] ~= token then return end
            attempts = attempts + 1
            local current = clean(read(_G.GetTime), "number")
            local left = clean(read(_G.GetLootRollTimeLeft, rollID), "number")
            local tolerance = token.maskedStart and CHAT_COUNTDOWN_ROUNDING or CHAT_COUNTDOWN_TOLERANCE
            if not current or current <= now or current >= deadline or current > expires or (left and (left <= 0
                or math.abs(current + left / 1000 - deadline) > tolerance)) then
                pendingChatLinks[rollID] = nil
                return
            end
            local canTryAgain = attempts < CHAT_LINK_RETRIES and current + CHAT_LINK_RETRY_INTERVAL < deadline
            if left and left < remaining and activeChatRoll(rollID) then
                local resolvedLink, resolvedIdentity = itemLink(read(_G.GetLootRollItemLink, rollID))
                if resolvedIdentity and (resolvedIdentity ~= identity or (deferOverlap and not canTryAgain)) then
                    pendingChatLinks[rollID] = nil
                    if provisional and resolvedIdentity ~= identity then
                        -- A clean new link and unchanged countdown identify the
                        -- replacement rather than the initially cached item.
                        if slot and chatByID[rollID] == slot then suppressChatSlot(slot) end
                        coveredRolls[rollID] = nil
                    end
                    if join and join.confirmed and historyStart and join.clock and historyStart > join.clock then
                        groupID = join.confirmed
                    end
                    -- A native result may finish while the item link is still unreadable.
                    for completed in pairs(nativeCompleted[resolvedIdentity] or {}) do
                        if (sameGroup(completed, groupID) or (not historyStart and not completed.entry.groupID))
                            and completed.completionOrder > completionOrder
                            and not couldBePredecessor(completed, predecessor)
                            and (not historyStart or sameStart(completed, historyStart, observedAt)) then
                            return
                        end
                    end
                    openChatRoll(rollID, duration, resolvedLink, resolvedIdentity, observedAt, historyStart, deadline,
                        predecessor, groupID, current - now)
                    return
                end
            end
            if canTryAgain then
                _G.C_Timer.After(CHAT_LINK_RETRY_INTERVAL, refreshLink)
            else
                pendingChatLinks[rollID] = nil
            end
        end
        _G.C_Timer.After(CHAT_LINK_RETRY_INTERVAL, refreshLink)
    end

    local function findChatRoll(entry, name)
        for _, roll in ipairs(entry.rolls) do
            if roll.name == name then return roll end
        end
    end

    local function supportsChatChoice(roll, choice, value)
        return roll and roll.type ~= "pass"
            and (not choice or roll.type == choice)
            and (not value or not roll.value or roll.value == value)
    end

    local function matchesPreviousWinner(entry, parsed)
        return entry.winner == parsed.player
            and (not parsed.winnerType or not entry.winnerType or entry.winnerType == parsed.winnerType)
            and (not parsed.value or not entry.winnerValue or entry.winnerValue == parsed.value)
    end

    local function repeatsCompletedChat(slots, message, parsed, observedAt)
        local terminal = parsed.kind == "allpassed" or parsed.kind == "won"
        if not terminal and not parsed.value then return false end
        for _, slot in pairs(slots) do
            -- Only suppress repeated messages for the short chat grace period.
            if slot.entry.done and observedAt <= slot.expires then
                local prior = slot.completionMessage
                if not terminal then prior = slot.scoreMessages and slot.scoreMessages[parsed.player] end
                if prior == message then return true end
            end
        end
        return false
    end

    local function addRecent(entries, entry, closedAt, observedAt)
        if closedAt and observedAt >= closedAt and observedAt - closedAt <= LATE_CHAT_GRACE then
            entries = entries or {}
            entries[#entries + 1] = entry
        end
        return entries
    end

    local function handleLootChat(message)
        local parsed = parseChat(chatRules, message)
        if not parsed then return end
        local slots = chatByLink[parsed.identity]
        if not slots then return end
        local target, closedTarget, multipleClosed, recentlyClosed
        local observedAt = time()
        for _, slot in pairs(slots) do
            if observedAt <= slot.expires and not slot.entry.done then
                if slot.entry.closed then
                    multipleClosed = multipleClosed or closedTarget ~= nil
                    closedTarget = slot
                    recentlyClosed = addRecent(recentlyClosed, slot.entry, slot.closedAt, observedAt)
                else
                    if target or slot.entry.ambiguous then return end
                    target = slot
                end
            end
        end
        -- A lone closed popup can still receive a late result. It must not
        -- shadow a newer live popup for the same item.
        if not target then recentlyClosed = nil end
        target = target or (not multipleClosed and closedTarget)
        if not target or target.entry.ambiguous then return end
        -- A native result may have already replaced its popup's chat row.
        for slot, completedAt in pairs(nativeCompleted[parsed.identity] or {}) do
            recentlyClosed = addRecent(recentlyClosed, slot.entry, completedAt, observedAt)
        end
        local entry = target.entry
        for rollID, pending in pairs(pendingChatLinks) do
            if pending.cachedIdentity == parsed.identity and (rollID ~= target.id or entry.closed) then
                -- A new START can precede its appearance in the active-ID list.
                -- Hold matching chat until the cached item is verified.
                return
            end
        end
        local getActiveRollIDs = _G.GetActiveLootRollIDs
        if type(getActiveRollIDs) == "function" then
            local activeIDs = clean(read(getActiveRollIDs), "table")
            if not activeIDs then return end
            for _, rawID in ipairs(activeIDs) do
                local rollID = id(rawID)
                if not rollID then return end
                if rollID ~= target.id then
                    local _, identity = itemLink(read(_G.GetLootRollItemLink, rollID))
                    if not identity then return end
                    if identity == parsed.identity then
                        markAmbiguous(target)
                        return
                    end
                end
            end
        end
        if parsed.kind == "allpassed" then
            if recentlyClosed or repeatsCompletedChat(slots, message, parsed, observedAt) then return end
            entry.done, entry.allpassed, entry.closed = true, true, nil
        elseif not parsed.player then
            return
        else
            local guid = parsed.isSelf and nonempty(read(_G.UnitGUID, "player"))
            local class, level, fullName, namesakes = groupMember(parsed.player, guid)
            parsed.player = fullName or parsed.player
            if repeatsCompletedChat(slots, message, parsed, observedAt) then return end
            local roll = findChatRoll(entry, parsed.player)
            if parsed.kind == "won" then
                if recentlyClosed then
                    -- A result near cancellation needs evidence from the new
                    -- roll that cannot also describe a recently closed roll.
                    if not supportsChatChoice(roll, parsed.winnerType, parsed.value) then return end
                    for _, predecessor in ipairs(recentlyClosed) do
                        if matchesPreviousWinner(predecessor, parsed)
                            or supportsChatChoice(findChatRoll(predecessor, parsed.player), parsed.winnerType, parsed.value) then
                            return
                        end
                    end
                end
                entry.done, entry.closed = true, nil
                entry.winner = parsed.player
                -- Keep the chat result visible without assigning a short
                -- name shared by two group members to either character.
                if namesakes and not parsed.isSelf then entry.ambiguousWinner = true end
                entry.winnerClass = roll and roll.class or class
                entry.winnerType = parsed.winnerType or (roll and roll.type ~= "pass" and roll.type or nil)
                entry.winnerValue = parsed.value or (entry.winnerType and roll and roll.value or nil)
                if parsed.winnerType and roll and roll.type ~= parsed.winnerType then
                    roll.type, roll.value = parsed.winnerType, parsed.value
                end
                if roll then roll.isWinner = true end
            else
                if recentlyClosed and parsed.value then
                    -- A value-only line can trail cancellation. It cannot be
                    -- the first evidence of ownership for the newer roll.
                    if not supportsChatChoice(roll, parsed.kind, parsed.value) then return end
                    for _, predecessor in ipairs(recentlyClosed) do
                        local prior = findChatRoll(predecessor, parsed.player)
                        if not prior or supportsChatChoice(prior, parsed.kind, parsed.value) then return end
                    end
                end
                if roll then
                    if roll.type == parsed.kind and (not parsed.value or parsed.value == roll.value) then return end
                    if roll.type ~= parsed.kind then roll.value = nil end
                    roll.type = parsed.kind
                    roll.value = parsed.value or roll.value
                else
                    entry.rolls[#entry.rolls + 1] = {
                        name = parsed.player,
                        class = class,
                        level = level,
                        type = parsed.kind,
                        value = parsed.value,
                    }
                end
            end
        end
        if entry.done then
            target.completionMessage = message
            target.expires = math.min(target.expires, observedAt + LATE_CHAT_GRACE)
            _G.C_Timer.After(LATE_CHAT_GRACE + 1, function()
                -- Release the popup ID. The original lifetime timer still bounds
                -- exact reconciliation with delayed native results by item.
                if not available or not target.historyStart then removeChatSlot(target)
                elseif chatByID[target.id] == target then chatByID[target.id] = nil end
            end)
        elseif parsed.value then
            target.scoreMessages = target.scoreMessages or {}
            target.scoreMessages[parsed.player] = message
        end
        callbacks.onDrop(entry, false)
    end

    local function bucket(encounterID)
        if not seen[encounterID] then seen[encounterID] = {} end
        return seen[encounterID]
    end

    local function getSourceName(encounterID)
        local info = clean(read(api.GetInfoForEncounter, encounterID), "table")
        return info and nonempty(info.encounterName)
    end

    local function snapshotDrop(encounterID, lootListKey, raw, sourceName, baseline, encounterDrops, retry)
        if not clean(raw, "table") then return end
        local link, identity = itemLink(raw.itemHyperlink)
        local startTime = clean(raw.startTime, "number")
        -- An encounter/key can be recycled. Without its start we cannot tell
        -- whether a same-item result belongs to the current drop.
        if not link or not startTime then return end

        local drops = bucket(encounterID)
        local retries = readRetries[drops]
        local pending = retries and retries[lootListKey]
        if pending and pending.expectedStart and startTime < pending.expectedStart then return false end
        local slot = drops[lootListKey]
        local originalSlot = slot
        if slot and startTime < slot.startTime then return end
        if slot and (slot.identity ~= identity or slot.startTime ~= startTime) then
            if slot.startTime == startTime then return end
            closeNativeSlot(slot)
            slot = nil
        end
        local newSlot = not slot
        if not slot then
            slot = { startTime = startTime, identity = identity, playersByGUID = {},
                ignoreUnmatched = baseline or (captureStart and startTime < captureStart) }
            drops[lootListKey] = slot
        end
        if slot.ignored then return true end
        local observedAt = time()
        if not slot.startedAt then
            local historyTime = clean(read(api.GetLootHistoryTime), "number")
            if groups and newSlot then
                groups:ObserveClock(historyTime)
                slot.groupID = groups:At(startTime)
                -- A direct refresh may beat the scheduled retry for this exact generation.
                if not slot.groupID and pending and pending.expectedStart == startTime then slot.groupID = pending.groupID end
            end
            if historyTime and historyTime >= startTime then
                local candidate = observedAt - math.floor(historyTime - startTime)
                if candidate > 0 then slot.startedAt = candidate end
            end
        end
        if newSlot or slot.awaitingClock then
            if callbacks.getExisting then
                slot.entry, slot.awaitingClock = callbacks.getExisting(encounterID, lootListKey, startTime, link, slot.startedAt)
            end
            if slot.awaitingClock then return false end
            if slot.entry then
                slot.restoredChanges = {}
                slot.restoredCompleted = slot.entry.done == true
            end
            slot.ignored = not slot.entry and slot.ignoreUnmatched
            slot.ignoreUnmatched = nil
            if slot.ignored then return true end
        end
        local rollInfos = clean(raw.rollInfos, "table")
        local entry = slot.entry
        local isNew = entry == nil
        local wasDone = entry and entry.done
        if isNew then
            entry = {
                encounterID = encounterID,
                lootListKey = lootListKey,
                link = link,
                t = slot.startedAt or observedAt,
                rolls = {},
                capture = "history",
                groupID = slot.groupID,
            }
            if groups then groups:PendingDrop(entry, startTime) end
            slot.entry = entry
        end

        local winnerInfo, rejected = ns.ReadLootWinner(raw.winner)
        local allpassed = clean(raw.allPassed, "boolean") == true
        local winnerName = winnerInfo and nonempty(winnerInfo.playerName)
        local winnerClass = winnerInfo and nonempty(winnerInfo.playerClass)
        local winnerGUID = winnerInfo and nonempty(winnerInfo.playerGUID)
        local restrictedWinner = winnerInfo and isSecret(winnerInfo.playerGUID)
        local winningRoll
        if winnerInfo or not allpassed then
            local candidateGUID = winnerGUID
            if restrictedWinner then candidateGUID = false end
            winningRoll = ns.FindWinningLootRoll(raw.rollInfos, winnerName, candidateGUID, winnerClass, slot)
        end
        local disputedWinner, disputedName, disputedGUID
        if (rejected and not winningRoll) or (allpassed and winnerInfo)
            or (entry.allpassed and (winnerInfo or winningRoll)) then
            -- A masked flag cannot weaken a confirmed all-pass result. Require
            -- the same independent evidence as for a contradictory live flag.
            local vote = readRoll(winningRoll, states)
            if entry.allpassed and winningRoll
                and (restrictedWinner or isSecret(winningRoll.playerGUID)
                    or not (winnerGUID or nonempty(winningRoll.playerGUID))) then
                -- A bare isWinner marker can refer to a namesake, including after reload.
                vote = nil
            end
            if not vote and rollInfos and not next(rollInfos) and winnerName and winnerGUID
                and not (entry.done and (entry.winner or #entry.rolls > 0)) then
                -- The winner can precede the roster. Keep a complete result, retry for
                -- the votes, and never replace a confirmed roster with an empty one.
                local result = readRoll(winnerInfo, states)
                if result and result.value then
                    vote = result
                    disputedWinner = true
                end
            end
            if not vote or vote.type == "pass" or vote.type == "undecided" then
                if entry.done and not entry.allpassed then return false end
                if entry.allpassed or rejected then
                    -- Conflicting identities cannot invalidate a saved item,
                    -- even while there is no confirmed winner.
                    disputedName = winnerName or (winningRoll and nonempty(winningRoll.playerName))
                        or (rejected and nonempty(rejected.playerName))
                    disputedGUID = winnerGUID or (rejected and nonempty(rejected.playerGUID))
                    if rejected then restrictedWinner = isSecret(rejected.playerGUID) end
                    if entry.allpassed or restrictedWinner or disputedGUID then maskParticipant(slot, disputedName) end
                    allpassed = allpassed or entry.allpassed == true
                end
                -- Publish a new drop once even if the winner table is masked.
                winnerInfo, winningRoll, winnerName, winnerGUID = nil, nil, nil, nil
                disputedWinner = true
            end
        elseif allpassed and entry.done and not entry.allpassed
            and not confirmsAllPassed(raw, states, entry, slot.winnerGUID) then
            return false
        end
        local presentationWinner = winningRoll
        if not presentationWinner and not winnerInfo and not allpassed and entry.winner then
            local presentationGUID = slot.winnerGUID
            if slot.maskedWinner == entry.winner then presentationGUID = false end
            presentationWinner = ns.FindWinningLootRoll(raw.rollInfos, entry.winner, presentationGUID, entry.winnerClass, slot)
        end
        local heldAlias
        if winningRoll then
            local voteName = nonempty(winningRoll.playerName)
            if voteName and winnerName and voteName ~= winnerName then
                slot.winnerAlias = voteName
            elseif winnerGUID and winnerGUID ~= slot.winnerGUID then
                slot.winnerAlias = nil
            end
            winnerName = ns.LootWinnerName(winnerName, voteName)
        elseif not presentationWinner and not allpassed then
            heldAlias = maskedAlias(slot, entry, rollInfos, winnerName, winnerGUID, winnerClass)
            if heldAlias then
                presentationWinner, winnerName = heldAlias, entry.winner
                winnerInfo, winnerGUID = nil, nil
            end
        end
        if winnerGUID and winnerGUID == slot.winnerGUID and entry.winner
            and winnerName == ns.LootFirstName(entry.winner) then winnerName = entry.winner end
        if not restrictedWinner and not winnerGUID and winningRoll then
            winnerGUID = nonempty(winningRoll.playerGUID)
            restrictedWinner = isSecret(winningRoll.playerGUID)
        end
        local ownerChange, own, playerGUID
        if winnerInfo or winningRoll then
            ownerChange, own, playerGUID = winnerIdentity(slot, winnerName, winnerGUID, winnerInfo, winningRoll)
        end
        -- An empty follow-up cannot settle an ownership dispute.
        if allpassed or (winnerName and winnerGUID) then
            slot.pendingOwner = ownerChange == "pending" and winnerName or nil
        end
        local wasActive = slot.expiry ~= nil
        local changed = observeNativeActivity(slot, raw, winnerInfo ~= nil or winningRoll ~= nil or allpassed) or isNew
        if sourceName and sourceName ~= entry.sourceName then
            entry.sourceName = sourceName
            changed = true
        end
        if entry.startTime ~= slot.startTime then
            entry.startTime = slot.startTime
            changed = true
        end
        local rolls, rosterComplete, retryDetails, maskedWinner, missingSaved = readRolls(rollInfos, states, entry.rolls,
            not entry.done and not entry.closed and not baseline, slot, presentationWinner, winnerName or entry.winner)
        if heldAlias then
            for _, previous in ipairs(entry.rolls) do
                if previous.isWinner then
                    for i, current in ipairs(rolls) do if current.isWinner then rolls[i] = previous end end
                    break
                end
            end
        end
        -- Preserve the last roster as a unit when a masked refresh would discard known votes.
        local useCurrentRolls = rolls and not (disputedWinner and entry.allpassed)
            and (rosterComplete or coversRoster(rolls, entry.rolls))
        -- Accept a readable correction immediately, but recheck a shorter list
        -- within this drop's existing retry window. The winner can arrive first.
        local expected = math.max(#entry.rolls, pending and slot.expectedVotes or 0)
        slot.expectedVotes = (not rolls or #rolls < expected) and expected or nil
        local complete = rosterComplete and not retryDetails and not slot.expectedVotes and not disputedWinner
        if slot.restoredChanges and (not rosterComplete or not coversRoster(rolls, entry.rolls) or missingSaved) then
            -- A readable subset does not prove that a saved participant should be removed.
            useCurrentRolls, complete = false, false
        end
        if useCurrentRolls and not slot.pendingOwner then
            if slot.restoredChanges and next(slot.restoredChanges) then slot.restoredChanges = {} end
            if not sameRolls(entry.rolls, rolls) then
                entry.rolls = rolls
                changed = true
            end
        end

        local winner, winnerState = readRoll(winnerInfo, states)
        local winnerValue = winnerInfo and rollValue(winnerInfo.roll)
        if slot.pendingOwner then
            complete = false
        elseif winnerInfo or winningRoll then
            local winnerType = winner and winner.type
            local scoreMissing = missingRollValue(winnerInfo)
            local scoreRestricted = winnerInfo and isSecret(winnerInfo.roll)
            if winningRoll then
                local fallback, fallbackState = readRoll(winningRoll, states)
                winnerClass = winnerClass or nonempty(winningRoll.playerClass)
                winnerType = winnerType or (fallback and fallback.type)
                if not winnerState or winnerState == fallbackState then
                    winnerState = winnerState or fallbackState
                    winnerValue = winnerValue or rollValue(winningRoll.roll)
                    scoreMissing = scoreMissing and missingRollValue(winningRoll)
                    scoreRestricted = scoreRestricted or isSecret(winningRoll.roll)
                end
            end
            local known = winnerGUID and slot.playersByGUID[winnerGUID]
            if not winnerValue and known and winnerState == known.state
                and (not winnerClass or not known.class or known.class == winnerClass)
                and scoreMissing then
                winnerValue = known.value
            end
            if (not winnerState and winnerInfo and isSecret(winnerInfo.state))
                or (not winnerValue and scoreMissing and scoreRestricted) then complete = false end
            if winnerGUID and not winnerClass then
                winnerClass = known and known.class
                if not winnerClass and not baseline then winnerClass = groupMember(winnerName, winnerGUID) end
            end
            if not winnerClass and ((winnerInfo and isSecret(winnerInfo.playerClass))
                or (winningRoll and isSecret(winningRoll.playerClass))) then complete = false end
            if winnerType == "undecided" or winnerType == "pass" then winnerType = nil end
            -- A native winner can be just as abbreviated as a chat award.
            -- Check the roster only for a new name in the current group.
            if winnerName and (winnerGUID or winnerName ~= entry.winner) then
                local namesakes
                if not winnerGUID and not slot.restoredCompleted and not baseline
                    and (not groups or entry.groupID == groups.id) then
                    namesakes = select(4, groupMember(winnerName))
                end
                if entry.ambiguousWinner ~= namesakes then
                    entry.ambiguousWinner = namesakes
                    changed = true
                end
            end
            if entry.ambiguousWinner then complete = false end
            if ownerChange == "changed" or (winnerName and winnerName ~= entry.winner) then
                -- A corrected name may arrive before its GUID. Drop the old binding immediately.
                slot.winnerGUID = winnerGUID
                if not useCurrentRolls then
                    for _, confirmedRoll in ipairs(entry.rolls) do confirmedRoll.isWinner = nil end
                end
                slot.winnerState = winnerType and winnerState or nil
                entry.winner = winnerName
                entry.wonByPlayer = nil
                entry.winnerClass = winnerClass
                entry.winnerType = winnerType
                entry.winnerValue = winnerValue
                changed = true
            elseif ownerChange == "same" or not entry.winner or (winnerName and winnerName == entry.winner) then
                if winnerGUID then slot.winnerGUID = winnerGUID end
                local classChanged = winnerClass and entry.winnerClass and winnerClass ~= entry.winnerClass
                if classChanged then entry.wonByPlayer = nil end
                local choiceChanged = winnerType and ((entry.winnerType and winnerType ~= entry.winnerType)
                    or (slot.winnerState and winnerState ~= slot.winnerState))
                if winnerType then slot.winnerState = winnerState end
                if winnerClass and winnerClass ~= entry.winnerClass then
                    entry.winnerClass = winnerClass
                    changed = true
                end
                if winnerType and winnerType ~= entry.winnerType then
                    entry.winnerType = winnerType
                    changed = true
                end
                if (winnerValue or choiceChanged or classChanged or not scoreMissing)
                    and winnerValue ~= entry.winnerValue then
                    entry.winnerValue = winnerValue
                    changed = true
                end
            end
            -- History is per character. Preserve the verdict without saving another player's GUID.
            if winnerName and winnerName == entry.winner then
                if not playerGUID and (winnerGUID or restrictedWinner) then complete = false end
                -- A negative flag alone cannot overturn a previously identified winner.
                if own ~= nil and (playerGUID or entry.wonByPlayer == nil) and entry.wonByPlayer ~= own then
                    entry.wonByPlayer = own
                    changed = true
                end
            end
            if not entry.done or entry.allpassed or entry.closed then changed = true end
            entry.done, entry.allpassed, entry.closed = true, false, nil
        elseif allpassed and not entry.allpassed then
            entry.winner, entry.winnerClass, entry.winnerType, entry.winnerValue, entry.wonByPlayer = nil, nil, nil, nil, nil
            entry.ambiguousWinner = nil
            slot.winnerGUID, slot.winnerState, slot.winnerAlias, slot.maskedWinner = nil, nil, nil, nil
            entry.done, entry.allpassed, entry.closed = true, true, nil
            changed = true
        end
        if (not winnerName and (winnerInfo or isSecret(raw.winner))) or (not entry.done and isSecret(raw.allPassed)) then
            complete = false
        end
        if maskedWinner and not winnerInfo and not winningRoll and not allpassed then complete = false end
        -- Store current player identities on the capture engine, outside SavedVariables.
        local bindings
        if isSecret(raw.winner) then
            bindings = bindParticipantGUIDs(raw.rollInfos, nil, nil, true)
        else
            if restrictedWinner then
                slot.maskedWinner = winnerName or entry.winner
            elseif (winnerGUID and winnerGUID == slot.winnerGUID) or (winnerName and winnerName ~= slot.maskedWinner) then
                slot.maskedWinner = nil
            end
            if slot.maskedWinner then
                bindings = bindParticipantGUIDs(raw.rollInfos, slot.maskedWinner, false)
            else
                bindings = bindParticipantGUIDs(raw.rollInfos, winnerName or entry.winner, winnerGUID,
                    false, presentationWinner, slot.maskedNames)
            end
        end
        if entry.winner and slot.winnerGUID and not winnerGUID and not slot.maskedWinner
            and (heldAlias or not presentationWinner or nonempty(presentationWinner.playerGUID) ~= slot.winnerGUID) then
            bindings = bindings or {}
            bindings[entry.winner] = false
            complete = false
        end
        -- Even a partial roster can invalidate saved gear. Never do so when the
        -- two sources disagree about which player owns the name.
        if slot.pendingOwner then
            bindings = bindings or {}
            bindings[slot.pendingOwner] = false
        elseif disputedName and bindings and (restrictedWinner
            or (disputedGUID and bindings[disputedName] ~= disputedGUID)) then
            bindings[disputedName] = false
        end
        -- Keep a masked participant blocked across partial reads until a unique GUID returns.
        if slot.maskedNames and not (bindings and bindings[incompleteRoster]) then
            bindings = bindings or {}
            for name in pairs(slot.maskedNames) do
                if not bindings[name] then
                    bindings[name] = false
                elseif name ~= disputedName then
                    slot.maskedNames[name] = nil
                end
            end
            if not next(slot.maskedNames) then slot.maskedNames = nil end
        end
        if slot.maskedWinner or slot.maskedNames then complete = false end
        -- Reconciliation can synchronously transfer gear from the chat row.
        -- Validate that transfer against this read, including a newly hidden GUID.
        local bindingsChanged = not sameBindings(participantGUIDs[entry], bindings)
        participantGUIDs[entry] = bindings
        local waiting, pendingChat, hold = slot.pendingChat
        if fallbackAvailable and not baseline and (isNew or wasActive or slot.expiry or waiting) then
            -- A fresh event may complete the exact pending match before its timer fires.
            pendingChat, hold = blockChatForNative(identity, slot, encounterDrops, raw)
            slot.pendingChat = pendingChat and true
            if pendingChat then complete = false end
        end
        if retries then
            if complete or (slot ~= originalSlot and retries[lootListKey] ~= retry) then
                retries[lootListKey] = nil
            end
            -- An individual update supersedes only this row of an older encounter read.
            if not encounterDrops and retries[encounterRetry] then
                retries[encounterRetry].confirmed[lootListKey] = startTime
            end
        end

        -- Avoid publishing a second, empty row while waiting for the verdict.
        -- If the list later proves a different drop, publish that row normally.
        if isNew or slot.unpublished then
            if hold then
                slot.unpublished = true
                return false
            end
            isNew, slot.unpublished = true, nil
        end
        if fallbackAvailable and not baseline and entry.done and (isNew or not wasDone) then
            rememberNativeCompletion(slot, observedAt)
        end
        if isNew or changed or bindingsChanged or (waiting and not pendingChat) then
            callbacks.onDrop(entry, isNew, baseline or slot.restoredCompleted == true, pendingChat)
        end
        return complete
    end

    local function readDropMetadata(drop)
        local startTime = clean(drop.startTime, "number")
        local _, identity = itemLink(drop.itemHyperlink)
        return startTime, identity
    end

    local function retryRead(encounterID, drops, key, readAgain, deadline, marker)
        if not canSchedule then return end
        local now = GetTime()
        local expires = deadline or (now + DROP_RETRY_INTERVAL * DROP_READ_RETRIES)
        if now + DROP_RETRY_INTERVAL > expires then return end
        local retries = readRetries[drops] or {}
        if retries[key] then return end
        readRetries[drops] = retries
        local retry = marker or {}
        local remaining = DROP_READ_RETRIES
        retries[key] = retry
        local function refresh()
            if readRetries[drops] ~= retries or retries[key] ~= retry then return end
            local current = GetTime()
            if seen[encounterID] ~= drops or current > expires or readAgain(retry, expires)
                or remaining == 1 or current + DROP_RETRY_INTERVAL > expires then
                retries[key] = nil
                return
            end
            remaining = remaining - 1
            _G.C_Timer.After(DROP_RETRY_INTERVAL, refresh)
        end
        _G.C_Timer.After(DROP_RETRY_INTERVAL, refresh)
    end

    local function readUpdatedDrop(encounterID, lootListKey)
        local drop = clean(read(api.GetSortedInfoForDrop, encounterID, lootListKey), "table")
        if not drop or id(drop.lootListKey) ~= lootListKey then return end
        local startTime, identity = readDropMetadata(drop)
        return drop, startTime, identity
    end

    local function staleDrop(slot, startTime, identity)
        return slot and (startTime < slot.startTime or (startTime == slot.startTime and identity ~= slot.identity))
    end

    local function retryDropUpdate(encounterID, lootListKey, slot, deadline, reportedStart, baseline, expectedIdentity, eventLimit)
        local expectedStart = reportedStart and (not slot or reportedStart > slot.startTime) and reportedStart
        local drops = bucket(encounterID)
        -- A partial row with a readable start identifies one generation. With
        -- no row, an unreadable first event only authorizes a drop that existed.
        local ignored = slot and slot.ignored
        local startLimit = expectedStart or (slot and not ignored and slot.startTime)
            or eventLimit or clean(read(api.GetLootHistoryTime), "number")
        if not startLimit or (ignored and startLimit <= slot.startTime) then return end
        local retries = readRetries[drops]
        local pending = retries and retries[lootListKey]
        if pending then
            if not baseline then pending.baseline, pending.expectedIdentity = nil, nil end
            -- Fresh events may authorize a later unseen start without extending the retry.
            if expectedStart and (not pending.expectedStart or expectedStart > pending.expectedStart) then
                pending.expectedStart, pending.startLimit = expectedStart, expectedStart
                pending.groupID = groups and groups:At(expectedStart)
            elseif (not slot or ignored) and not deadline and not pending.expectedStart then
                pending.startLimit = math.max(pending.startLimit, startLimit)
            end
            return
        end
        retryRead(encounterID, drops, lootListKey, function(retry)
            if drops[lootListKey] ~= slot then return true end
            local drop, startTime, identity = readUpdatedDrop(encounterID, lootListKey)
            if not drop or not startTime or not identity or staleDrop(slot, startTime, identity)
                or (slot and slot.ignored and startTime == slot.startTime)
                or (retry.expectedStart and startTime < retry.expectedStart)
                or (retry.expectedIdentity and identity ~= retry.expectedIdentity) then return false end
            if startTime <= retry.startLimit then
                local complete = snapshotDrop(encounterID, lootListKey, drop, getSourceName(encounterID), retry.baseline, nil, retry)
                slot = drops[lootListKey]
                return complete
            end
            return true
        end, deadline, {
            startLimit = startLimit, expectedStart = expectedStart, expectedIdentity = expectedIdentity,
            groupID = groups and groups:At(expectedStart),
            baseline = baseline,
        })
    end

    local function scanEncounter(encounterID, baseline, startLimit, confirmed, deadline)
        local rows = clean(read(api.GetSortedDropsForEncounter, encounterID), "table")
        if not rows then return false end
        local sourceName = getSourceName(encounterID)
        local drops = bucket(encounterID)
        local complete = true
        for _, raw in ipairs(rows) do
            local drop = clean(raw, "table")
            local lootListKey = drop and id(drop.lootListKey)
            local startTime, identity
            if lootListKey then startTime, identity = readDropMetadata(drop) end
            local confirmedStart = lootListKey and confirmed and confirmed[lootListKey]
            if not lootListKey or (confirmedStart and not startTime) then
                complete = false
            elseif (not confirmedStart or startTime > confirmedStart)
                and (not startLimit or not startTime or startTime <= startLimit) then
                local slot = drops[lootListKey]
                if not startTime or not identity or staleDrop(slot, startTime, identity) then
                    if baseline then
                        -- A readable key and start can recheck one exact generation without importing old drops.
                        if callbacks.getExisting and startTime and not identity then
                            local _, mayRestore = callbacks.getExisting(encounterID, lootListKey, startTime)
                            if mayRestore then retryDropUpdate(encounterID, lootListKey, slot, deadline, startTime, true) end
                        elseif callbacks.getExisting and identity and not startTime then
                            local _, _, archivedStart = callbacks.getExisting(encounterID, lootListKey, nil, drop.itemHyperlink)
                            if archivedStart then
                                retryDropUpdate(encounterID, lootListKey, slot, deadline, archivedStart, true, identity)
                            end
                        end
                    elseif not startLimit or slot or startTime then
                        retryDropUpdate(encounterID, lootListKey, slot, deadline, not identity and startTime, nil, nil, startLimit)
                    else
                        complete = false
                    end
                else
                    local readable = snapshotDrop(encounterID, lootListKey, drop, sourceName, baseline, rows)
                    if readable then
                        if confirmed then confirmed[lootListKey] = startTime end
                    else
                        slot = drops[lootListKey]
                        -- An existing saved drop can regain its details after the initial read.
                        if not baseline or (slot and (slot.entry or slot.awaitingClock)) then
                            retryDropUpdate(encounterID, lootListKey, slot, deadline, nil, baseline)
                        end
                    end
                end
            end
        end
        return complete
    end

    local function baseline()
        captureStart = clean(read(api.GetLootHistoryTime), "number")
        if groups then groups:ObserveClock(captureStart) end
        -- Group drops without an encounter can be available in bucket zero
        -- even when the encounter listing does not include that bucket.
        local visited = { [0] = true }
        scanEncounter(0, true)
        local encounters = clean(read(api.GetAllEncounterInfos), "table")
        if not encounters then return end
        for _, raw in ipairs(encounters) do
            local encounter = clean(raw, "table")
            local encounterID = encounter and id(encounter.encounterID)
            if encounterID and not visited[encounterID] then
                visited[encounterID] = true
                scanEncounter(encounterID, true)
            end
        end
    end

    function engine:Start()
        if started then return end
        started = true
        if available then baseline() end
    end

    function engine:CancelPendingReads()
        readRetries = setmetatable({}, { __mode = "k" })
        pendingChatLinks, cancelledChatLinks = {}, {}
    end

    function engine:Reset()
        if groups then groups.rows = {} end
        local previous = seen
        seen = {}
        self:CancelPendingReads()
        participantGUIDs = setmetatable({}, { __mode = "k" })
        chatByID, chatByLink, coveredRolls, nativeActive, nativeCompleted = {}, {}, {}, {}, {}
        if available and started then
            -- A cleared generation must stay ignored. A popup already matched
            -- to it cannot compete for the next identical drop.
            for encounterID, entries in pairs(previous) do
                local ignored = bucket(encounterID)
                for key, slot in pairs(entries) do
                    ignored[key] = { startTime = slot.startTime, identity = slot.identity,
                        ignored = true, covered = slot.covered }
                end
            end
            baseline()
        end
    end

    function engine:GetParticipantGUID(entry, name, purpose)
        if not clean(entry, "table") or not nonempty(name) then return nil end
        if entry.ambiguousWinner and entry.winner == name then return false end
        local bindings = participantGUIDs[entry]
        if bindings and bindings[incompleteRoster] and purpose ~= "invalidate" then return false end
        if bindings then return bindings[name] end
        return bindings
    end

    function engine:HandleEvent(event, arg1, arg2)
        if not started then return end
        if event == "START_LOOT_ROLL" then
            startChatRoll(arg1, arg2)
            return
        elseif event == "CHAT_MSG_LOOT" then
            handleLootChat(arg1)
            return
        elseif event == "CANCEL_LOOT_ROLL" then
            local rollID = id(arg1)
            if not rollID then return end
            local slot = chatByID[rollID]
            rememberCancelledChatLink(rollID, slot or coveredRolls[rollID])
            -- Release the popup ID while keeping the item indexed for late chat messages.
            chatByID[rollID], coveredRolls[rollID], pendingChatLinks[rollID] = nil, nil, nil
            if slot then closeChatSlot(slot) end
            return
        elseif event == "CANCEL_ALL_LOOT_ROLLS" then
            local slots, covered = chatByID, coveredRolls
            chatByID, coveredRolls, pendingChatLinks = {}, {}, {}
            for rollID, slot in pairs(slots) do
                rememberCancelledChatLink(rollID, slot)
                closeChatSlot(slot)
            end
            for rollID, token in pairs(covered) do rememberCancelledChatLink(rollID, token) end
            return
        end
        if not available then return end
        if event == "LOOT_HISTORY_CLEAR_HISTORY" then
            historyGeneration = historyGeneration + 1
            local previous = seen
            seen = {}
            coveredRolls, nativeActive, nativeCompleted = {}, {}, {}
            -- Addon history outlives Blizzard's list. Weak keys release the
            -- in-session identities when the archived entries expire.
            captureStart = clean(read(api.GetLootHistoryTime), "number")
            if groups then groups:ResetClock(captureStart) end
            for _, drops in pairs(previous) do
                for _, slot in pairs(drops) do closeNativeSlot(slot) end
            end
            return
        end
        local encounterID = id(arg1)
        if not encounterID then return end
        if event == "LOOT_HISTORY_UPDATE_ENCOUNTER" then
            local drops = bucket(encounterID)
            local confirmed = {}
            if scanEncounter(encounterID, false, nil, confirmed) then
                local retries = readRetries[drops]
                if retries then retries[encounterRetry] = nil end
            else
                local startLimit = clean(read(api.GetLootHistoryTime), "number")
                if startLimit then
                    local retries = readRetries[drops]
                    local older = retries and retries[encounterRetry]
                    if older then
                        -- A fresh event can update a row even when its start is unchanged.
                        older.startLimit = math.max(older.startLimit, startLimit)
                        older.confirmed = confirmed
                    else
                        retryRead(encounterID, drops, encounterRetry, function(retry, deadline)
                            return scanEncounter(encounterID, false, retry.startLimit, retry.confirmed, deadline)
                        end, nil, {startLimit = startLimit, confirmed = confirmed})
                    end
                end
            end
        elseif event == "LOOT_HISTORY_UPDATE_DROP" then
            local lootListKey = id(arg2)
            if not lootListKey then return end
            local drop, startTime, identity = readUpdatedDrop(encounterID, lootListKey)
            local slot = seen[encounterID] and seen[encounterID][lootListKey]
            if not drop or not startTime or not identity or staleDrop(slot, startTime, identity) then
                retryDropUpdate(encounterID, lootListKey, slot, nil, not identity and startTime)
                return
            end
            if not snapshotDrop(encounterID, lootListKey, drop, getSourceName(encounterID), false) then
                retryDropUpdate(encounterID, lootListKey, seen[encounterID][lootListKey])
            end
        end
    end

    return engine
end
