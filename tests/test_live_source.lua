local addonPath = arg[1] or "."
local secret = {}
function issecretvalue(value) return value == secret end

local link = "|cff0070dd|Hitem:42:0|h[One]|h|r"
local equivalent = "|cnIQ3:|Hitem:42:0|h[Other display name]|h|r"
local different = "|cff0070dd|Hitem:42:1|h[Other suffix]|h|r"
local separate = "|cff1eff00|Hitem:43:0|h[Two]|h|r"

local frames, timers, rolls, encounters, drops, historyFailure, clock
local function schedule(delay, callback)
    local timer = { at = clock + delay, callback = callback }
    function timer:Cancel() self.cancelled = true end
    timers[#timers + 1] = timer
    return timer
end
C_Timer = { After = schedule, NewTimer = schedule }
function GetTime() return clock end
function IsInRaid() return false end
function IsInGroup() return true end
function GetNumGroupMembers() return 5 end
function GetActiveLootRollIDs()
    local list = {}
    for id in pairs(rolls) do list[#list + 1] = id end
    return list
end
function GetLootRollItemLink(id)
    local roll = rolls[id]
    return roll and roll.link
end
function GetLootRollItemInfo(id)
    if rolls[id] then return 134943, "Test drop" end
end
function GetLootRollTimeLeft(id)
    local roll = rolls[id]
    return roll and math.max(0, 1000 * (roll.finish - clock)) or 0
end
C_Loot = { GetLootRollDuration = function(id) return rolls[id] and 60000 end }
Enum = { EncounterLootDropRollState = {
    NeedMainSpec = 0, NeedOffSpec = 1, Transmog = 2, Greed = 3, NoRoll = 4, Pass = 5,
} }
C_LootHistory = {
    GetLootHistoryTime = function() return clock end,
    GetAllEncounterInfos = function()
        if historyFailure then error("history unavailable") end
        return encounters
    end,
    GetSortedDropsForEncounter = function(id)
        if historyFailure then error("history unavailable") end
        return drops[id]
    end,
    GetSortedInfoForDrop = function(encounterID, lootListKey)
        if historyFailure then error("history unavailable") end
        for _, raw in ipairs(drops[encounterID] or {}) do
            if type(raw) == "table" and raw.lootListKey == lootListKey then return raw end
        end
    end,
}

local function newFrame()
    local frame = { events = {}, scripts = {}, shown = true }
    function frame:RegisterEvent(event) self.events[event] = true end
    function frame:UnregisterEvent(event) self.events[event] = nil end
    function frame:UnregisterAllEvents() self.events = {} end
    function frame:SetScript(script, callback) self.scripts[script] = callback end
    function frame:HookScript(script, callback)
        local previous = self.scripts[script]
        self.scripts[script] = function(...)
            if previous then previous(...) end
            callback(...)
        end
    end
    function frame:IsVisible() return self.shown end
    function frame:IsShown() return self.shown end
    function frame:Show() self.shown = true end
    function frame:Hide() self.shown = false end
    return frame
end
function CreateFrame()
    local frame = newFrame()
    frames[#frames + 1] = frame
    return frame
end

local function emit(event, ...)
    for _, frame in ipairs(frames) do
        if frame.events[event] and frame.scripts.OnEvent then
            frame.scripts.OnEvent(frame, event, ...)
        end
    end
end

local function advance(seconds)
    local stop = clock + (seconds or 0.3)
    local executed = 0
    while true do
        local earliest, index
        for i, timer in ipairs(timers) do
            if timer.at <= stop and (not earliest or timer.at < earliest.at) then
                earliest, index = timer, i
            end
        end
        if not earliest then break end
        clock = earliest.at
        table.remove(timers, index)
        if not earliest.cancelled then earliest.callback() end
        executed = executed + 1
        assert(executed < 500, "timer work did not settle")
    end
    local elapsed = stop - clock
    clock = stop
    for _, frame in ipairs(frames) do
        if frame.shown and frame.scripts.OnUpdate then frame.scripts.OnUpdate(frame, elapsed) end
    end
end

local function reset()
    frames, timers, rolls, drops = {}, {}, {}, {}
    encounters = { { encounterID = 0 }, { encounterID = 77 } }
    historyFailure, clock = false, 500
    GroupLootContainer = newFrame()
    GroupLootContainer.rollFrames, GroupLootContainer.waitingRolls = {}, {}
end

local function popup(id, slot, item, started)
    rolls[id] = { link = item, finish = (started or clock) + 60 }
    if not slot then
        table.insert(GroupLootContainer.waitingRolls, { rollID = id, rollTime = 60000 })
        return
    end
    local frame = newFrame()
    frame.rollID, frame.rollTime = id, 60000
    GroupLootContainer.rollFrames[slot] = frame
    return frame
end

local function player(name, class, state, roll, isSelf)
    return {
        playerName = name, playerGUID = type(name) == "string" and "Player-" .. name or secret,
        playerClass = class, state = state, roll = roll, isSelf = isSelf or false,
    }
end

local function drop(key, start, item, players, winner, allPassed)
    return {
        lootListKey = key, startTime = start, duration = 60, itemHyperlink = item,
        rollInfos = players, winner = winner, allPassed = allPassed or false,
    }
end

local choiceHooks = {}
function RollOnLoot() end
function ConfirmLootRoll() end
function hooksecurefunc(name, callback)
    choiceHooks[name] = callback
end

local function newSource()
    local ns = {}
    assert(loadfile(addonPath .. "/API.lua"))("LootRollsPlus", ns)
    assert(loadfile(addonPath .. "/LootLink.lua"))("LootRollsPlus", ns)
    assert(loadfile(addonPath .. "/Capture.lua"))("LootRollsPlus", ns)
    assert(loadfile(addonPath .. "/LiveSource.lua"))("LootRollsPlus", ns)
    assert(ns.LiveSource, "expected a separate live source")
    local notices = { count = 0 }
    ns.LiveSource:Start(function() notices.count = notices.count + 1 end)
    ns.LiveSource:SetEnabled(true)
    advance()
    return ns.LiveSource, notices
end

local function lookup(source, id)
    for _, row in ipairs(source:GetRolls()) do
        if row.id == id then return row end
    end
end

local function expect(source, id)
    local row = lookup(source, id)
    assert(row, "missing popup " .. id)
    return row
end

local need = player("Mage", "MAGE", 0)
local offspec = player("Paladin", "PALADIN", 1, 94)
local waiting = player("Waiting", "DRUID", 4)

-- A roll can already be active on entry, before Blizzard installs its frame.
-- No duplicate START or history update is guaranteed after that first redraw.
for _, mode in ipairs({"enter", "enable", "roster", "drop", "encounter", "queue", "replaced", "masked once"}) do
    reset()
    local live, notices = newSource()
    if mode == "enter" then emit("PLAYER_LEAVING_WORLD") end
    if mode == "enable" then live:SetEnabled(false) end
    local frame = popup(6030, 1, link)
    GroupLootContainer.rollFrames = {}
    drops[77] = {drop(6031, clock, link, {need})}
    if mode == "enter" then emit("PLAYER_ENTERING_WORLD")
    elseif mode == "enable" then live:SetEnabled(true)
    elseif mode == "drop" then emit("LOOT_HISTORY_UPDATE_DROP", 77, 6031)
    elseif mode == "encounter" then emit("LOOT_HISTORY_UPDATE_ENCOUNTER", 77)
    else emit("GROUP_ROSTER_UPDATE") end
    advance()
    assert(not lookup(live, 6030))
    if mode == "queue" then
        GroupLootContainer.waitingRolls = {{rollID = 6030, rollTime = 60000}}
        advance()
        advance(3)
        assert(not lookup(live, 6030))
        GroupLootContainer.waitingRolls = {}
    elseif mode == "replaced" then
        rolls[6030] = {link = separate, finish = clock + 60}
        drops[77][2] = drop(6032, clock, separate, {offspec})
    elseif mode == "masked once" then
        local getIDs = GetActiveLootRollIDs
        GetActiveLootRollIDs = function() return secret end
        advance()
        GetActiveLootRollIDs = getIDs
    else
        advance(1.75)
    end
    local before = notices.count
    GroupLootContainer.rollFrames[1] = frame
    advance(0.25)
    advance()
    local row = expect(live, 6030)
    assert(row.anchor == frame and #row.rolls == 1 and row.rolls[1].name == (mode == "replaced" and "Paladin" or "Mage"), mode)
    assert(notices.count == before + 1 and #live:GetRolls() == 1, "publish the recovered roll exactly once")
end

for _, mode in ipairs({"timeout", "gone", "cancel", "cancel twin", "all", "leave", "disable", "masked", "mixed", "empty"}) do
    reset()
    local live = newSource()
    local getIDs, reads = GetActiveLootRollIDs, 0
    GetActiveLootRollIDs = function()
        reads = reads + 1
        if mode == "masked" then return secret end
        if mode == "mixed" then return {6033, secret} end
        if mode == "cancel twin" then return {6033, 6034} end
        if mode == "empty" or (mode == "gone" and reads > 1) then return {} end
        return {6033}
    end
    emit("GROUP_ROSTER_UPDATE")
    advance()
    if mode == "timeout" or mode == "cancel twin" then
        if mode == "cancel twin" then emit("CANCEL_LOOT_ROLL", 6033) end
        for _ = 1, 4 do
            emit("GROUP_ROSTER_UPDATE")
            advance(0.5)
        end
    elseif mode == "leave" then emit("PLAYER_LEAVING_WORLD")
    elseif mode == "disable" then live:SetEnabled(false)
    elseif mode == "cancel" then emit("CANCEL_LOOT_ROLL", 6033)
    elseif mode == "all" then emit("CANCEL_ALL_LOOT_ROLLS")
    elseif mode == "masked" or mode == "mixed" or mode == "empty" then
        assert(not live.frame:IsShown(), "no wait without a clean active ID")
    end
    advance()
    local before = reads
    for _ = 1, 10 do advance(0.2) end
    assert(not live.frame:IsShown() and reads == before and not next(live.observations), mode)
    GetActiveLootRollIDs = getIDs
end

-- The new roll can be advertised just as another roll's frame wait expires.
for _, replace in ipairs({false, true}) do
    reset()
    local live = newSource()
    rolls[6035] = {link = link, finish = clock + 60}
    emit("GROUP_ROSTER_UPDATE")
    advance()
    advance(1.8)
    if replace then rolls[6035] = nil end
    local frame = popup(6036, 1, separate)
    GroupLootContainer.rollFrames = {}
    drops[77] = {drop(6037, clock, separate, {offspec})}
    emit("LOOT_HISTORY_UPDATE_DROP", 77, 6037)
    advance(0.25)
    assert(live.frame:IsShown() and not next(live.observations), "give a fresh ID its own frame wait")
    GroupLootContainer.rollFrames[1] = frame
    advance()
    assert(expect(live, 6036).rolls[1].name == "Paladin" and not lookup(live, 6035))
end

-- An ID announced beside a real popup has the same limited time to get
-- its own frame, even when the first popup disappears in the meantime.
for _, mode in ipairs({"visible", "masked", "timeout", "single", "all", "disabled",
    "queue", "start", "twin", "replacement", "masked link", "masked start"}) do
    reset()
    local live = newSource()
    popup(6040, 1, link)
    local second = popup(6041, 2, mode == "twin" and equivalent or separate)
    GroupLootContainer.rollFrames[2] = nil
    drops[77] = {drop(6042, clock, link, {need}), drop(6043, clock, separate, {offspec})}
    emit("LOOT_HISTORY_UPDATE_ENCOUNTER", 77)
    advance()
    local first = expect(live, 6040)
    assert((mode == "twin") == first.ambiguous, "an unanchored copy must still prevent guessing")
    GroupLootContainer.rollFrames[1], rolls[6040] = nil, nil
    local getIDs, reads = GetActiveLootRollIDs, 0
    local masked = mode == "masked" or mode == "single" or mode == "all" or mode == "disabled"
    GetActiveLootRollIDs = function()
        reads = reads + 1
        if masked then return secret end
        return getIDs()
    end
    if mode == "disabled" then live:SetEnabled(false) end
    if mode == "single" then emit("CANCEL_LOOT_ROLL", 6041)
    elseif mode == "all" or mode == "disabled" then emit("CANCEL_ALL_LOOT_ROLLS") end
    if mode == "disabled" then live:SetEnabled(true) end
    local changed = mode == "replacement" or mode == "masked link" or mode == "masked start"
    if changed then
        rolls[6041].link = mode == "replacement" and different or secret
        drops[77][3] = drop(6044, clock, different, {need})
    end
    local started = mode == "start" or mode == "masked start"
    if started then emit("START_LOOT_ROLL", 6041, 60000) end
    if mode == "queue" then GroupLootContainer.waitingRolls = {{rollID = 6041, rollTime = 60000}} end
    advance()
    masked = false
    if mode == "timeout" then
        for _ = 1, 20 do advance(0.15) end
        assert(not live.frame:IsShown() and not next(live.observations), "an ID alone cannot keep the ticker running")
        local before = reads
        advance()
        assert(reads == before)
    else
        if started or mode == "queue" then advance(3); GroupLootContainer.waitingRolls = {} end
        GroupLootContainer.rollFrames[1] = second
        local cancelled = mode == "single" or mode == "all" or mode == "disabled"
        if cancelled then emit("GROUP_ROSTER_UPDATE") end
        advance()
        if mode == "masked link" or mode == "masked start" then
            assert(not lookup(live, 6041), "the preliminary item must not survive an unreadable first prompt")
            rolls[6041].link = different
            advance()
        end
        if cancelled then
            assert(not lookup(live, 6041) and not live.frame:IsShown(), "cancelled next popup: " .. mode)
            emit("START_LOOT_ROLL", 6041, 60000)
            advance()
        end
        local row = expect(live, 6041)
        assert(row.anchor == second and not lookup(live, 6040))
        if mode == "twin" then assert(row.ambiguous and #row.rolls == 0)
        elseif changed then assert(row.link == different and row.rolls[1].name == "Mage", mode)
        elseif not cancelled then assert(row.rolls[1].name == "Paladin", mode) end
    end
    GetActiveLootRollIDs = getIDs
end

-- A cancellation can precede both the frame and the next readable active-ID list.
for _, mode in ipairs({"masked", "mixed", "empty", "single", "disabled"}) do
    reset()
    local live = newSource()
    local frame = popup(6038, 1, link)
    GroupLootContainer.rollFrames = {}
    emit("GROUP_ROSTER_UPDATE")
    advance()
    local getIDs = GetActiveLootRollIDs
    GetActiveLootRollIDs = function()
        if mode == "masked" or mode == "disabled" then return secret end
        if mode == "mixed" then return {6038, secret} end
        return {}
    end
    if mode == "disabled" then live:SetEnabled(false) end
    if mode == "single" then emit("CANCEL_LOOT_ROLL", 6038) else emit("CANCEL_ALL_LOOT_ROLLS") end
    advance()
    GetActiveLootRollIDs = getIDs
    if mode == "disabled" then live:SetEnabled(true) end
    emit("GROUP_ROSTER_UPDATE")
    advance()
    GroupLootContainer.rollFrames[1] = frame
    advance()
    assert(not lookup(live, 6038) and not live.frame:IsShown(), "cancelled late frame: " .. mode)
    emit("START_LOOT_ROLL", 6038, 60000)
    advance()
    assert(expect(live, 6038).anchor == frame, "a new START can reuse a cancelled waiting ID")
end

for _, mode in ipairs({"same", "alternating", "churn"}) do
    reset()
    local live = newSource()
    local getIDs, reads = GetActiveLootRollIDs, 0
    GetActiveLootRollIDs = function()
        reads = reads + 1
        if mode == "alternating" then return {reads % 2} end
        return {mode == "churn" and reads or 6039}
    end
    emit("GROUP_ROSTER_UPDATE")
    for _ = 1, 100 do advance(0.15) end
    assert(not live.frame:IsShown() and not next(live.observations), mode)
    assert(reads <= (mode == "churn" and 42 or 18), "bound polling despite ID churn")
    if mode ~= "churn" then
        for _ = 1, 4 do
            emit("GROUP_ROSTER_UPDATE")
            advance()
            assert(not live.frame:IsShown(), "a wake for the same IDs cannot renew their elapsed waits")
        end
    end
    GetActiveLootRollIDs = getIDs
end

for _, winnerShort in ipairs({true, false}) do
    for _, evidence in ipairs({"matched", "masked", "duplicate", "mismatch"}) do
        reset()
        popup(602, 1, link)
        local full, short = "Mag Frost", "Mag"
        local winnerName, voteName = winnerShort and short or full, winnerShort and full or short
        local vote = player(voteName, "MAGE", 0, 98, winnerShort)
        local winner = player(winnerName, nil, nil, nil, not winnerShort)
        local prior = drop(17, clock, link, {vote})
        drops[77] = {prior}
        local live = newSource()
        assert(expect(live, 602).rolls[1].name == voteName)
        winner.playerGUID = vote.playerGUID
        if evidence == "masked" then winner.playerGUID = secret end
        if evidence == "mismatch" then winner.playerGUID = "Player-Other" end
        if evidence == "duplicate" then
            local twin = player("Another", "MAGE", 0, 16)
            twin.playerGUID = vote.playerGUID
            prior.rollInfos[2] = twin
        end
        prior.winner = winner
        emit("LOOT_HISTORY_UPDATE_DROP", 77, 17)
        advance()
        local row = expect(live, 602)
        local result, participant = row.winner, row.rolls[1]
        if evidence == "matched" then
            assert(result.name == full and participant.name == full, "both displays must keep the proven full name")
            assert(result.isSelf and participant.isSelf and result.roll == 98 and result.class == "MAGE")
        else
            assert(result.name == winnerName and participant.name == voteName and not result.roll,
                "abbreviated names alone cannot authorize a merge")
            if evidence == "masked" then assert(result.guid == false) end
        end
        assert(winner.playerName == winnerName and vote.playerName == voteName
            and winner.isSelf ~= vote.isSelf and not winner.roll, "the native rows must remain untouched")
    end
end

for _, timing in ipairs({"disabled", "just enabled", "replacement"}) do
    reset()
    popup(601, 1, link)
    local vote = player("Mage", "MAGE", 0, 98)
    vote.playerGUID = secret
    drops[77] = {drop(17, clock, link, {vote})}
    local live = newSource()
    advance(3)
    assert(expect(live, 601).rolls[1].guid == false)
    live:SetEnabled(false)
    vote.playerGUID = nil
    if timing == "replacement" then
        popup(601, 1, link)
        drops[77] = {drop(18, clock, link, {vote})}
    elseif timing == "just enabled" then live:SetEnabled(true) end
    emit("START_LOOT_ROLL", 601, 60000)
    live:SetEnabled(true)
    advance(0.55)
    local guid = expect(live, 601).rolls[1].guid
    if timing == "replacement" then
        assert(guid == nil, "a different occurrence cannot inherit an old mask")
    else
        assert(guid == false, "a duplicate START cannot unlock name-only inspection: " .. timing)
    end
end

for _, event in ipairs({"LOOT_HISTORY_UPDATE_ENCOUNTER", "LOOT_HISTORY_UPDATE_DROP", "warmup", "missing encounter"}) do
    reset()
    popup(601, 1, link)
    local current = drop(17, clock, link, {need, offspec, waiting})
    drops[77] = {current}
    local live = newSource()
    local warmup = event == "warmup" or event == "missing encounter"
    if warmup then
        for i = 1, 3 do advance(0.5) end
        if event == "warmup" then
            historyFailure = true
        else
            encounters, drops[77] = {}, {}
            emit("LOOT_HISTORY_UPDATE_DROP", 77, 99)
        end
    else
        advance(3)
        current.rollInfos = {need}
        emit(event, 77, 17)
    end
    advance(0.5)
    assert(#expect(live, 601).rolls == (warmup and 0 or 1), "do not replay stale votes")
    advance(0.55)
    historyFailure, encounters, drops[77] = false, {{encounterID = 77}}, {current}
    current.rollInfos = {offspec, waiting, need}
    advance(0.55)
    local votes = expect(live, 601).rolls
    assert(#votes == 3 and votes[1].name == "Paladin", "recover missing votes after " .. event)
    current.rollInfos = {need}
    emit("LOOT_HISTORY_UPDATE_DROP", 77, 17)
    for i = 1, 6 do advance(0.55) end
    current.rollInfos = {offspec, waiting, need}
    advance(0.55)
    assert(#expect(live, 601).rolls == 1, "a permanently smaller roster must stop polling")
end

for _, scenario in ipairs({"masked", "toggle", "visible namesakes"}) do
    reset()
    popup(601, 1, link)
    local first, second = player("Mage", "MAGE", 0, 91), player("Mage", "MAGE", 0, 88)
    local toggle = scenario == "toggle"
    first.playerGUID, second.playerGUID = scenario == "visible namesakes" and "A" or secret, "B"
    local current = drop(17, clock, link, {first, second})
    drops[77] = {current}
    local live = newSource()
    advance(3)
    if toggle then live:SetEnabled(false) end
    current.rollInfos = {second}
    if toggle then live:SetEnabled(true) end
    emit("LOOT_HISTORY_UPDATE_DROP", 77, 17)
    advance()
    assert(expect(live, 601).rolls[1].guid == "B")
    assert(expect(live, 601).rolls[1].namesake, "a partial roster must not authorize statistics by name")
    first.playerGUID, current.rollInfos = nil, {first}
    emit("LOOT_HISTORY_UPDATE_DROP", 77, 17)
    advance()
    assert(expect(live, 601).rolls[1].guid == false, "a partial roster cannot clear a namesake's hidden identity")
end

for _, missing in ipairs({"drop", "votes"}) do
    reset()
    popup(601, 1, link)
    local current = drop(17, clock, link, {need})
    drops[77] = {current}
    local live = newSource()
    advance(3)
    assert(#expect(live, 601).rolls == 1)
    if missing == "drop" then drops[77] = {} else current.rollInfos = {} end
    emit("LOOT_HISTORY_UPDATE_ENCOUNTER", 77)
    advance()
    assert(#expect(live, 601).rolls == 0)
    current.rollInfos, drops[77] = {offspec}, {current}
    advance(0.55)
    assert(#expect(live, 601).rolls == 1, "retry a temporarily missing " .. missing)
    assert(expect(live, 601).rolls[1].name == "Paladin")
end

do
    reset()
    local live = newSource()
    live:SetEnabled(false)
    popup(910, 1, link)
    drops[77] = {drop(35, clock, link, {need})}
    emit("START_LOOT_ROLL", 910, 60000)
    emit("CANCEL_LOOT_ROLL", 910)
    for id = 1, 41 do emit("CANCEL_LOOT_ROLL", id) end
    live:SetEnabled(true)
    advance()
    assert(not lookup(live, 910), "keep cancellations for frames still reported by the game")
    for cycle = 1, 5 do
        live:SetEnabled(false)
        for id = cycle * 40, cycle * 40 + 39 do
            emit("START_LOOT_ROLL", id, 60000)
            emit("CANCEL_LOOT_ROLL", id)
        end
        live:SetEnabled(true)
    end
    local count = 0
    for _ in pairs(live.cancelled) do count = count + 1 end
    assert(count <= 40 and live.cancelled[910], "rapid toggles must not accumulate obsolete cancellations")
end

for _, cancel in ipairs({"CANCEL_LOOT_ROLL", "CANCEL_ALL_LOOT_ROLLS"}) do
    reset()
    local live = newSource()
    live:SetEnabled(false)
    for id = 1, 200 do
        emit("START_LOOT_ROLL", id, 60000)
        emit(cancel, id)
    end
    local count = #(live.disabledCancels or {})
    for _ in pairs(live.cancelled) do count = count + 1 end
    assert(count <= 40, "disabled START/cancel churn must be bounded")
end

local function positionedPopup(id, started)
    local prompt = popup(id, 1, link, started)
    function prompt:GetLeft() return 300 end
    function prompt:GetRight() return 510 end
    function prompt:GetTop() return 450 end
    function prompt:GetBottom() return 400 end
    function prompt:GetEffectiveScale() return 1 end
    return prompt
end

-- A click (or a key binding) can consume a visible prompt before the next OnUpdate.
for _, scenario in ipairs({"vote", "early cancel", "cancel", "hidden", "masked", "different",
    "queued", "duplicate", "missing geometry", "masked timer", "expired"}) do
    reset()
    local live = newSource()
    local id = 6009
    local prompt = positionedPopup(id, scenario == "expired" and clock - 61)
    if scenario == "missing geometry" then function prompt:GetLeft() return secret end end
    if scenario == "hidden" then prompt:Hide() end
    if scenario == "masked" then prompt.rollID = secret end
    if scenario == "different" then prompt.rollID = id + 1 end
    if scenario == "queued" then
        GroupLootContainer.rollFrames = {}
        popup(id, nil, link)
    end
    if scenario == "duplicate" then popup(id, 2, link) end
    local current = drop(6011, clock, link, {need, player("Self", "DRUID", 3, nil, true)})
    drops[77] = {current}
    local countdown = GetLootRollTimeLeft
    if scenario == "masked timer" then GetLootRollTimeLeft = function() return secret end end
    emit("START_LOOT_ROLL", id, 60000)
    GetLootRollTimeLeft = countdown
    GroupLootContainer.rollFrames, GroupLootContainer.waitingRolls, rolls[id] = {}, {}, nil
    if scenario == "early cancel" or scenario == "cancel" then emit("CANCEL_LOOT_ROLL", id) end
    if scenario ~= "cancel" then choiceHooks.RollOnLoot(id, 2) end
    advance(0.1)
    if scenario == "vote" or scenario == "early cancel" then
        local row = expect(live, id)
        assert(row.detached and row.detached.left == 300 and #row.rolls == 2, scenario)
        assert(row.timerEnd and row.timerEnd > clock + 59 and row.timerDuration == 60,
            "a fast vote must retain the validated deadline after the prompt disappears")
        current.winner = need
        emit("LOOT_HISTORY_UPDATE_DROP", 77, 6011)
        advance()
        assert(not lookup(live, id), "the fast choice must close on award")
    else
        assert(not lookup(live, id), "must not invent a retained card for " .. scenario)
    end
end

-- The final vote can settle the drop before we ever read an open history row.
-- Only dismiss the selected card, never publish an unbound terminal roster.
for _, scenario in ipairs({"winner", "all passed", "marker", "pass marker", "waiting marker", "pass winner", "waiting winner",
    "empty read", "masked result", "masked IDs",
    "still listed", "older start", "older masked result", "preexisting", "different suffix", "no result", "reused ID"}) do
    reset()
    local live = newSource()
    local id = 6015
    local me = player("Self", "DRUID", 3, 74, true)
    local current = drop(6016, clock, link, {me})
    positionedPopup(id)
    emit("START_LOOT_ROLL", id, 60000)
    if scenario == "reused ID" then
        drops[77] = {current}
        advance(0) -- The same timestamp leaves only the retired key to rule out this result.
        assert(#expect(live, id).rolls == 1)
        emit("CANCEL_LOOT_ROLL", id)
        positionedPopup(id)
        emit("START_LOOT_ROLL", id, 60000)
    elseif scenario == "preexisting" then
        current.winner = me
        drops[77] = {current}
        advance(0.1)
        assert(#expect(live, id).rolls == 0)
    end
    GroupLootContainer.rollFrames, rolls[id] = {}, nil
    choiceHooks.RollOnLoot(id, scenario == "all passed" and 0 or 2)
    emit("CANCEL_LOOT_ROLL", id)
    if scenario == "empty read" then advance(0.15) end
    local ids = GetActiveLootRollIDs
    if scenario == "masked IDs" then GetActiveLootRollIDs = function() return secret end end
    if scenario == "still listed" then GetActiveLootRollIDs = function() return {id} end end
    local older = scenario == "older start" or scenario == "older masked result"
    local masked = scenario == "masked result" or scenario == "older masked result"
    if older then current.startTime = current.startTime - 0.1 end
    if scenario == "different suffix" then current.itemHyperlink = different end
    if scenario == "all passed" then
        current.allPassed, current.rollInfos = true, {player("Self", "DRUID", 5, nil, true)}
    elseif scenario == "marker" then me.isWinner = true
    elseif scenario == "pass marker" or scenario == "waiting marker" then
        me.state, me.isWinner, me.roll = scenario == "pass marker" and 5 or 4, true, nil
    elseif scenario == "pass winner" or scenario == "waiting winner" then
        me.state, me.isWinner, me.roll = scenario == "pass winner" and 5 or 4, true, nil
        current.winner = player("Self", "DRUID", me.state, nil, true)
    elseif masked then current.winner, current.allPassed = secret, secret
    elseif scenario ~= "no result" then current.winner = me end
    drops[77] = {current}
    emit("LOOT_HISTORY_UPDATE_DROP", 77, 6016)
    advance(0.15)
    if scenario == "pass marker" or scenario == "waiting marker" then
        assert(expect(live, id).detached, "a stale marker hid the live roll")
        me.state, me.roll = 3, 74
        emit("LOOT_HISTORY_UPDATE_DROP", 77, 6016)
        advance(0.15)
    end
    if scenario == "pass winner" or scenario == "waiting winner" then
        local pending = expect(live, id)
        assert(pending.detached and not pending.finished and not pending.winner,
            "an impossible winner must not close the live card")
        current.winner.state, current.winner.roll = 0, 92
        advance(0.55)
    end
    if masked or scenario == "masked IDs" or scenario == "still listed" then
        assert(expect(live, id).detached, "cannot prove completion yet: " .. scenario)
        if older then assert(#expect(live, id).rolls == 0, "a masked older result cannot supply votes") end
        GetActiveLootRollIDs, current.winner = ids, me
        current.allPassed = false
        advance(0.55)
    end
    if older or scenario == "preexisting" or scenario == "different suffix"
        or scenario == "reused ID" or scenario == "no result" then
        advance(3)
        local pending = expect(live, id)
        assert(pending.detached and not pending.finished and not pending.winner, "unrelated result: " .. scenario)
    else
        assert(not lookup(live, id) and not live:HasActiveRolls(), "a fast result left an empty card: " .. scenario)
        if scenario == "winner" then
            positionedPopup(id)
            emit("START_LOOT_ROLL", id, 60000)
            drops[77][2] = drop(6017, clock, link, {need})
            emit("LOOT_HISTORY_UPDATE_DROP", 77, 6017)
            advance(0.15)
            local replacement = expect(live, id)
            assert(not replacement.finished and #replacement.rolls == 1 and replacement.rolls[1].name == "Mage",
                "a fast result cannot keep the next same-item roll from binding its own votes")
        end
    end
end

-- Two identical items may be reported in the same frame but only the
-- first result may be readable. Do not spend the other popup's vote on it.
for _, scenario in ipairs({"missing", "hidden start", "hidden link", "hidden key", "hidden row",
    "list only", "different item", "never returns", "masked score"}) do
    reset()
    local live = newSource()
    local id = 6015
    positionedPopup(id)
    emit("START_LOOT_ROLL", id, 60000)
    GroupLootContainer.rollFrames, rolls[id] = {}, nil
    choiceHooks.RollOnLoot(id, 2)
    emit("CANCEL_LOOT_ROLL", id)
    local other = player("Other", "MAGE", 0, 95)
    local finished = drop(6017, clock, link, {other, player("Self", "DRUID", 5, nil, true)}, other)
    local current = drop(6016, clock, link, {need, player("Self", "DRUID", 3, nil, true)})
    drops[77] = {finished}
    if scenario == "missing" or scenario == "different item" or scenario == "never returns" then
        emit("LOOT_HISTORY_UPDATE_DROP", 77, 6017)
        emit("LOOT_HISTORY_UPDATE_DROP", 77, 6016)
    elseif scenario == "masked score" then
        other.roll = secret
        emit("LOOT_HISTORY_UPDATE_DROP", 77, 6017)
    else
        drops[77][2] = (scenario == "hidden row" or scenario == "list only") and secret or current
        if scenario == "hidden start" then current.startTime = secret end
        if scenario == "hidden link" then current.itemHyperlink = secret end
        if scenario == "hidden key" then current.lootListKey = secret end
        if scenario == "list only" then
            emit("LOOT_HISTORY_UPDATE_DROP", 77, 6017)
        else
            emit("LOOT_HISTORY_UPDATE_ENCOUNTER", 77)
        end
    end
    advance(0.15)
    if scenario == "masked score" then
        assert(not lookup(live, id), "a missing score cannot block an identified result")
    else
        local pending = expect(live, id)
        assert(pending.detached and not pending.winner and #pending.rolls == 0, scenario)
        if scenario == "never returns" then
            advance(2.5)
            assert(not lookup(live, id), "a missing record must not extend the retry window")
        else
            drops[77][2] = current
            current.startTime, current.lootListKey = finished.startTime, 6016
            current.itemHyperlink = scenario == "different item" and different or link
            advance(0.55)
            if scenario == "different item" then
                assert(not lookup(live, id), "a different item cannot block a known result")
            else
                assert(expect(live, id).ambiguous, "the second copy must survive the first result: " .. scenario)
            end
        end
    end
end

-- Before the click, a restricted outcome can masquerade as an open roll.
-- Partial player details alone must not hide a readable choice or the timer.
for _, scenario in ipairs({"outcome", "winner", "all passed", "marker", "masked score", "masked choice",
    "exact start", "already bound", "open on retry"}) do
    reset()
    local live = newSource()
    local id = 6018
    positionedPopup(id)
    emit("START_LOOT_ROLL", id, 60000)
    local vote = player("Other", "DRUID", 3, 74)
    local previous = drop(6019, scenario == "exact start" and clock or clock - 0.1, link, {vote})
    drops[77] = {previous}
    if scenario == "already bound" then
        advance(0.15)
        assert(#expect(live, id).rolls == 1)
    end
    if scenario == "masked score" then vote.roll = secret
    elseif scenario == "masked choice" then previous.rollInfos[2] = player("Hidden", "MAGE", secret)
    elseif scenario == "marker" then
        table.insert(previous.rollInfos, 1, player("Hidden", "MAGE", secret))
        vote.isWinner = secret
    elseif scenario == "winner" then previous.winner = secret
    elseif scenario == "all passed" then previous.allPassed = secret
    else previous.winner, previous.allPassed = secret, secret end
    emit("LOOT_HISTORY_UPDATE_DROP", 77, 6019)
    advance(0.15)
    local visible = expect(live, id)
    local allowed = scenario == "masked score" or scenario == "masked choice"
        or scenario == "exact start" or scenario == "already bound"
    assert(visible.timerEnd and visible.timerEnd > clock + 59 and not visible.finished, scenario)
    assert(#visible.rolls == (allowed and 1 or 0), "incorrect pre-vote attribution: " .. scenario)
    GroupLootContainer.rollFrames, rolls[id] = {}, nil
    choiceHooks.RollOnLoot(id, 2)
    emit("CANCEL_LOOT_ROLL", id)
    advance(0.15)
    local selected = expect(live, id)
    assert(selected.detached and selected.timerEnd == visible.timerEnd and #selected.rolls == #visible.rolls, scenario)
    if scenario == "open on retry" then
        previous.winner, previous.allPassed = nil, false
        advance(0.55)
        local recovered = expect(live, id)
        assert(#recovered.rolls == 1 and recovered.timerEnd == visible.timerEnd, "recover an open roll without a new event")
        allowed = true
    end
    previous.winner, previous.allPassed, vote.isWinner = vote, false, true
    emit("LOOT_HISTORY_UPDATE_DROP", 77, 6019)
    advance(0.15)
    if allowed then
        assert(not lookup(live, id), "confirmed result did not close the selected card: " .. scenario)
    else
        local pending = expect(live, id)
        assert(not pending.finished and #pending.rolls == 0 and pending.timerEnd == visible.timerEnd, scenario)
    end
end

-- Two truly concurrent copies have no individual history binding. When the
-- last prompt goes, their placeholder must not block the next roll or demo.
for _, scenario in ipairs({"none", "masked", "pending", "listed", "hidden"}) do
    reset()
    local live = newSource()
    positionedPopup(6020)
    popup(6021, 2, link)
    local first, second = drop(62, clock, link, {waiting}), drop(63, clock, link, {waiting})
    drops[77] = {first, second}
    emit("START_LOOT_ROLL", 6020, 60000)
    emit("START_LOOT_ROLL", 6021, 60000)
    advance()
    assert(expect(live, 6020).ambiguous and expect(live, 6021).ambiguous)
    choiceHooks.RollOnLoot(6020, 0)
    if scenario == "hidden" then GroupLootContainer.rollFrames[1]:Hide()
    else GroupLootContainer.rollFrames[1] = nil end
    rolls[6020] = nil
    first.allPassed = true
    emit("LOOT_HISTORY_UPDATE_DROP", 77, 62)
    emit("CANCEL_LOOT_ROLL", 6020)
    advance()
    assert(expect(live, 6020).detached)
    if scenario == "hidden" then GroupLootContainer.rollFrames[2]:Hide()
    else GroupLootContainer.rollFrames[2] = nil end
    rolls[6021] = nil
    emit("CANCEL_LOOT_ROLL", 6021)
    local ids = GetActiveLootRollIDs
    if scenario == "masked" then GetActiveLootRollIDs = function() return secret end end
    if scenario == "listed" then GetActiveLootRollIDs = function() return {6020} end end
    if scenario == "pending" then GroupLootContainer.waitingRolls = {{rollID = 6022}} end
    advance(3)
    if scenario ~= "none" and scenario ~= "hidden" then assert(expect(live, 6020).ambiguous, scenario) end
    GetActiveLootRollIDs = ids
    GroupLootContainer.waitingRolls = {}
    advance()
    assert(not live:HasActiveRolls(), "an unbound overlap should retire after all prompts disappear: " .. scenario)
    popup(6023, 1, separate)
    emit("START_LOOT_ROLL", 6023, 60000)
    advance()
    assert(not lookup(live, 6020) and expect(live, 6023).anchor)
end

-- History updates and a second prompt can arrive in either order before the same redraw.
local function checkSelectedReplacement(scenario, cancel, delayed, interruption)
    reset()
    local live = newSource()
    local prompt = positionedPopup(6010)
    local prior = drop(6011, clock, link, {need})
    drops[77] = {prior}
    emit("START_LOOT_ROLL", 6010, 60000)
    advance()
    assert(#expect(live, 6010).rolls == 1)
    prompt:Hide()
    GroupLootContainer.rollFrames[1], rolls[6010] = nil, nil
    choiceHooks.RollOnLoot(6010, 1)
    if cancel == "before" or cancel == "after masked" then emit("CANCEL_LOOT_ROLL", 6010) end
    if scenario ~= "before detachment" then
        advance(0.15)
        if scenario == "late start" or cancel == "after" then advance(3) end
        assert(expect(live, 6010).detached)
    end
    local nextLink = scenario == "different item" and separate or link
    local function nextPrompt()
        if delayed == "disabled" then live:SetEnabled(false) end
        if cancel == "before" then emit("CANCEL_LOOT_ROLL", 6010) end
        local timer, historyClock = GetLootRollTimeLeft, C_LootHistory.GetLootHistoryTime
        if delayed == "hidden first" then GroupLootContainer.rollFrames[1] = prompt end
        if delayed == "hidden last" then GroupLootContainer.rollFrames[2] = prompt end
        local maskedLink = delayed == "item" or delayed == "toggle"
        if delayed == "quick vote" then
            positionedPopup(6013)
        else
            popup(6013, delayed == "hidden first" and 2 or 1, maskedLink and secret or nextLink)
        end
        if delayed == "timer" then GetLootRollTimeLeft = function() return secret end end
        if delayed == "clock" or delayed == "toggle clock" then C_LootHistory.GetLootHistoryTime = function() return secret end end
        emit("START_LOOT_ROLL", 6013, 60000)
        if cancel == "after" or cancel == "after masked" then emit("CANCEL_LOOT_ROLL", 6010) end
        if delayed == "toggle" or delayed == "toggle clock" then live:SetEnabled(false) end
        if not live.enabled then live:SetEnabled(true) end
        if delayed == "timer" then advance() end
        rolls[6013].link = nextLink
        GetLootRollTimeLeft, C_LootHistory.GetLootHistoryTime = timer, historyClock
    end
    local activeIDs = GetActiveLootRollIDs
    if scenario == "masked IDs" then GetActiveLootRollIDs = function() return secret end end
    if scenario == "both active" then GetActiveLootRollIDs = function() return {6010, 6013} end end
    if scenario == "unlisted new" then GetActiveLootRollIDs = function() return {} end end
    if scenario == "start first" then nextPrompt() end
    if scenario == "wrong key" then prior.lootListKey = 6014 end
    if scenario == "wrong start" then prior.startTime = prior.startTime + 0.25 end
    if scenario == "wrong item" then prior.itemHyperlink = different end
    if scenario == "winner flag" then
        prior.rollInfos[1] = player("Mage", "MAGE", 0, 98)
        prior.rollInfos[1].isWinner = true
    elseif scenario == "all passed" then prior.allPassed = true
    elseif scenario ~= "overlap" and scenario ~= "old votes only" and scenario ~= "different item" then prior.winner = need end
    emit("LOOT_HISTORY_UPDATE_DROP", 77, 6011)
    if scenario ~= "start first" then nextPrompt() end
    if scenario == "old votes only" then
        advance()
        assert(#expect(live, 6013).rolls == 0, "old votes leaked after " .. delayed .. " / " .. cancel)
        return
    end
    drops[77][2] = drop(6012, rolls[6013].finish - 60, nextLink, {offspec})
    emit("LOOT_HISTORY_UPDATE_DROP", 77, 6012)
    if delayed == "quick vote" then
        GroupLootContainer.rollFrames, rolls[6013] = {}, nil
        choiceHooks.RollOnLoot(6013, 0)
        emit("CANCEL_LOOT_ROLL", 6013)
    end
    advance()
    if interruption == "wait" then
        advance(3)
    elseif interruption == "brief toggles" then
        for _ = 1, 5 do
            live:SetEnabled(false)
            live:SetEnabled(true)
            advance(0.2)
        end
    elseif interruption == "toggle repeatedly" then
        for _ = 1, 7 do
            advance(0.8)
            live:SetEnabled(false)
            live:SetEnabled(true)
        end
        advance()
    elseif interruption == "both listed" or interruption == "none listed" then
        GetActiveLootRollIDs = function() return interruption == "both listed" and {6010, 6013} or {} end
        advance(0.2)
    end
    GetActiveLootRollIDs = activeIDs
    local nextRoll = expect(live, 6013)
    if scenario == "winner" or scenario == "start first" or scenario == "all passed" or scenario == "different item"
        or scenario == "winner flag" or scenario == "late start" or scenario == "before detachment" then
        assert(not lookup(live, 6010) and not nextRoll.ambiguous and #nextRoll.rolls == 1
            and nextRoll.rolls[1].name == "Paladin", "a settled selected roll must not suppress the next popup: "
                .. scenario .. " / " .. tostring(delayed))
    else
        assert(nextRoll.ambiguous and #nextRoll.rolls == 0, "an unproven overlap must remain unresolved: " .. scenario)
        if scenario == "masked IDs" then
            advance(interruption == "frame gap" and 3 or 0.5)
            nextRoll = expect(live, 6013)
            if interruption and interruption ~= "brief toggles" then
                assert(nextRoll.ambiguous and #nextRoll.rolls == 0,
                    "do not reopen an expired or contradicted roll: " .. interruption .. " / " .. tostring(cancel))
                return
            end
            assert(not nextRoll.ambiguous and #nextRoll.rolls == 1 and nextRoll.rolls[1].name == "Paladin",
                "recheck transiently masked IDs after the previous result is confirmed")
        elseif not delayed and (scenario == "both active" or scenario == "unlisted new") then
            advance(0.5)
            assert(expect(live, 6013).ambiguous, "an explicit conflict is stronger than a later snapshot")
        end
    end
end

for _, scenario in ipairs({"winner", "all passed", "winner flag", "overlap", "both active", "unlisted new",
    "wrong item", "wrong key", "wrong start"}) do
    checkSelectedReplacement(scenario, "before", "quick vote")
    checkSelectedReplacement(scenario, nil, "quick vote")
end
for _, order in ipairs({"hidden first", "hidden last", "timer", "toggle", "toggle clock"}) do
    checkSelectedReplacement("winner", nil, order)
    checkSelectedReplacement("all passed", nil, order)
    checkSelectedReplacement("winner flag", nil, order)
    checkSelectedReplacement("start first", nil, order)
    checkSelectedReplacement("overlap", nil, order)
    checkSelectedReplacement("both active", nil, order)
end
for _, delayed in ipairs({"item", "timer", "clock", "toggle", "toggle clock", "disabled"}) do
    for _, cancel in ipairs({"before", "after masked"}) do
        checkSelectedReplacement("old votes only", cancel, delayed)
        checkSelectedReplacement("winner", cancel, delayed)
        checkSelectedReplacement("different item", cancel, delayed)
    end
end
checkSelectedReplacement("masked IDs", "after masked", "clock")
for _, interruption in ipairs({"wait", "frame gap", "toggle repeatedly", "both listed", "none listed", "brief toggles"}) do
    checkSelectedReplacement("masked IDs", nil, nil, interruption)
    checkSelectedReplacement("masked IDs", "after", nil, interruption)
    checkSelectedReplacement("masked IDs", "before", nil, interruption)
    checkSelectedReplacement("masked IDs", "after masked", "clock", interruption)
end

for _, scenario in ipairs({"winner", "start first", "all passed", "winner flag", "late start", "before detachment",
    "overlap", "wrong key", "wrong start", "wrong item", "masked IDs", "both active", "unlisted new"}) do
    checkSelectedReplacement(scenario)
    checkSelectedReplacement(scenario, "after")
    checkSelectedReplacement(scenario, "before")
end

do
    reset()
    local live, notices = newSource()
    local prompt = positionedPopup(898)
    emit("START_LOOT_ROLL", 898, 60000)
    advance()
    local before = notices.count
    function prompt:GetLeft() return 320 end
    emit("START_LOOT_ROLL", 898, 60000)
    advance()
    assert(notices.count == before + 1, "an early measurement must still notify the view when a prompt moves")
end

-- Two visible prompts may recycle the same ID and item before the first update.
for _, scenario in ipairs({"cancel", "replaced", "remount", "rendered", "same frame", "no second vote"}) do
    reset()
    local live = newSource()
    local id = 987
    local first = positionedPopup(id)
    drops[77] = {drop(23, clock, link, {need})}
    emit("START_LOOT_ROLL", id, 60000)
    if scenario == "rendered" then advance() end
    if scenario == "cancel" or scenario == "no second vote" then
        choiceHooks.RollOnLoot(id, 2)
        emit("CANCEL_LOOT_ROLL", id)
    end
    if scenario ~= "remount" then clock = clock + 0.016 end
    local second = positionedPopup(id)
    if scenario == "same frame" then second, GroupLootContainer.rollFrames[1] = first, first end
    function second:GetLeft() return 450 end
    function second:GetRight() return 660 end
    emit("START_LOOT_ROLL", id, 60000)
    GroupLootContainer.rollFrames, rolls[id] = {}, nil
    if scenario ~= "no second vote" then choiceHooks.RollOnLoot(id, 2) end
    advance(0.1)
    if scenario == "no second vote" then
        assert(not lookup(live, id), "must not carry the first vote into a new prompt")
    else
        local row = expect(live, id)
        assert(row.detached and row.detached.left == 450 and #row.rolls == 0,
            "must not carry old votes or positions into a fast replacement: " .. scenario)
    end
end

for _, options in ipairs({
    {hook = "RollOnLoot", cancel = "before", finish = "winner"},
    {hook = "RollOnLoot", firstFrame = true, finish = "winner"},
    {hook = "ConfirmLootRoll", firstFrame = true, cancel = "before", finish = "allPassed"},
    {hook = "RollOnLoot", cancel = "after", finish = "allPassed"},
    {hook = "RollOnLoot", finish = "expiry", hideOwnChoice = true, losesGeometry = true},
    {hook = "ConfirmLootRoll", cancel = "before", finish = "cancel"},
    {hook = "RollOnLoot", finish = "overlap"},
    {hook = "RollOnLoot", cancel = "global"},
    {hook = "RollOnLoot", finish = "duplicateStart"},
    {hook = "RollOnLoot", cancel = "before", finish = "duplicateStart", fastDuplicate = true},
    {hook = "RollOnLoot", finish = "recycledStart"},
    {hook = "RollOnLoot", disable = "reenable"},
    {hook = "RollOnLoot", disable = "winner"},
    {hook = "RollOnLoot", disable = "cancel"},
    {hook = "RollOnLoot", disable = "cancelAll"},
    {hook = "RollOnLoot", disable = "expiry"},
    {hook = "RollOnLoot", disable = "reuse"},
    {hook = "RollOnLoot", disable = "duplicate"},
    {hook = "RollOnLoot", disable = "immediate"},
    {hook = "RollOnLoot", disable = "immediateCancel"},
    {hook = "RollOnLoot", disable = "immediateReuse"},
    {hook = "RollOnLoot", disable = "nextID"},
    {hook = "RollOnLoot", disable = "nextID", markedResult = true},
    {hook = "RollOnLoot", disable = "nextID", maskedResume = "ids"},
    {hook = "RollOnLoot", disable = "nextID", maskedResume = "result"},
    {hook = "RollOnLoot", disable = "nextID", maskedResume = "ids", persistentMask = true},
    {hook = "RollOnLoot", disable = "nextID", maskedResume = "result", startAfterEnable = true},
    {hook = "RollOnLoot", disable = "nextID", maskedResume = "ids", lateEvidence = true},
}) do
    reset()
    local id = 6010
    local liveSource = options.firstFrame and newSource()
    local prompt = positionedPopup(id)
    local current = drop(6011, clock, link, {waiting})
    drops[77] = {current}
    if options.firstFrame then
        emit("START_LOOT_ROLL", id, 60000)
        advance(1 / 60)
    else
        liveSource = newSource()
    end
    local generation = expect(liveSource, id).generation
    if options.losesGeometry then
        function prompt:GetLeft() return nil end
        advance()
    end
    if options.cancel == "before" or options.cancel == "global" then emit("CANCEL_LOOT_ROLL", id) end
    prompt:Hide()
    GroupLootContainer.rollFrames[1] = nil
    if options.finish ~= "duplicateStart" and options.disable ~= "duplicate" then rolls[id] = nil end
    if options.cancel == "global" then emit("CANCEL_ALL_LOOT_ROLLS") end
    assert(choiceHooks[options.hook], "observe Need without changing Blizzard's roll button")
    choiceHooks[options.hook](id, 1)
    if options.cancel == "after" then emit("CANCEL_LOOT_ROLL", id) end
    if options.disable == "immediate" or options.disable == "immediateCancel" or options.disable == "immediateReuse" then
        liveSource:SetEnabled(false)
        local replacement
        if options.disable == "immediateCancel" then
            emit("CANCEL_LOOT_ROLL", id)
        elseif options.disable == "immediateReuse" then
            replacement = popup(id, 1, link, current.startTime + 0.1)
            emit("START_LOOT_ROLL", id, 60000)
        end
        liveSource:SetEnabled(true)
        if replacement then
            advance()
            local resumed = expect(liveSource, id)
            assert(resumed.anchor == replacement and resumed.generation ~= generation and #resumed.rolls == 0,
                "reusing an ID before its selected card detaches must not retain old votes")
            emit("CANCEL_LOOT_ROLL", id)
        end
    end
    advance()
    if options.cancel == "global" then
        assert(not lookup(liveSource, id), "a post-hook must not undo global cancellation")
    elseif options.disable == "immediateReuse" then
        assert(not lookup(liveSource, id), "a canceled replacement must not restore the earlier card")
    else
        local retained = expect(liveSource, id)
        assert(retained.detached and retained.generation == generation and retained.anchor == nil)
        assert(liveSource:HasActiveRolls(), "a retained card must block starting the demo")
        assert(retained.detached.left == 300 and retained.detached.right == 510,
            "detachment uses the last complete native rectangle")
        local own = player("Me", "WARRIOR", 0, 72, true)
        current.rollInfos = options.hideOwnChoice and {need} or {own, need}
        emit("LOOT_HISTORY_UPDATE_DROP", 77, 6011)
        advance()
        if not options.fastDuplicate then advance(3) end
        local votes = expect(liveSource, id).rolls
        assert(votes[#votes].name == "Mage", "other choices still update after Need")
        if options.finish == "expiry" then
            advance(57)
        elseif options.finish == "cancel" then
            emit("CANCEL_LOOT_ROLL", id)
        elseif options.disable and options.disable ~= "immediate" and options.disable ~= "immediateCancel" then
            liveSource:SetEnabled(false)
            assert(not lookup(liveSource, id), "turning off the live panel hides the retained card")
            local replacement
            if options.disable == "winner" then
                current.winner = own
                emit("LOOT_HISTORY_UPDATE_DROP", 77, 6011)
            elseif options.disable == "cancel" then
                emit("CANCEL_LOOT_ROLL", id)
            elseif options.disable == "cancelAll" then
                emit("CANCEL_ALL_LOOT_ROLLS")
            elseif options.disable == "expiry" then
                advance(60)
            elseif options.disable == "reuse" then
                replacement = popup(id, 1, link, current.startTime + 1)
                emit("START_LOOT_ROLL", id, 60000)
            elseif options.disable == "duplicate" then
                emit("START_LOOT_ROLL", id, 60000)
            elseif options.disable == "nextID" then
                if options.markedResult then own.isWinner = true else current.winner = own end
                local other = drop(6012, current.startTime + (options.lateEvidence and 3 or 1), link, {offspec})
                drops[77] = {current, other}
                popup(6013, 1, link, other.startTime)
                if not options.startAfterEnable then emit("START_LOOT_ROLL", 6013, 60000) end
            end
            local readIDs, readDrop = GetActiveLootRollIDs, C_LootHistory.GetSortedInfoForDrop
            if options.maskedResume == "ids" then
                function GetActiveLootRollIDs() return secret end
            elseif options.maskedResume == "result" then
                function C_LootHistory.GetSortedInfoForDrop() return secret end
            end
            liveSource:SetEnabled(true)
            if options.startAfterEnable then emit("START_LOOT_ROLL", 6013, 60000) end
            advance()
            if options.maskedResume then
                local masked = expect(liveSource, 6013)
                assert(masked.ambiguous and #masked.rolls == 0,
                    "unavailable resume evidence must not expose votes for identical items")
                assert(not lookup(liveSource, id), "the confirmed old result must remain closed")
                if options.maskedResume == "ids" and not options.lateEvidence then
                    popup(id, 2, link, current.startTime)
                    advance()
                    assert(not lookup(liveSource, id), "a stale Blizzard popup must not reopen a proven completed roll")
                    GroupLootContainer.rollFrames[2], rolls[id] = nil, nil
                end
                if options.persistentMask then advance(3) end
                if options.lateEvidence then
                    for _ = 1, 3 do advance(0.5) end
                end
                GetActiveLootRollIDs, C_LootHistory.GetSortedInfoForDrop = readIDs, readDrop
                advance(options.lateEvidence and 0.15 or 0.65)
            end
            if options.disable == "reenable" or options.disable == "duplicate" then
                local resumed = expect(liveSource, id)
                assert(resumed.detached and resumed.generation == generation and #resumed.rolls == 2,
                    "reenabling live choices restores a selected roll still in progress")
                current.winner = own
                emit("LOOT_HISTORY_UPDATE_DROP", 77, 6011)
            elseif replacement then
                local resumed = expect(liveSource, id)
                assert(resumed.anchor == replacement and resumed.generation ~= generation and #resumed.rolls == 0,
                    "reusing an ID while disabled must not restore the retired roll's votes")
                emit("CANCEL_LOOT_ROLL", id)
            elseif options.disable == "nextID" then
                local nextRoll = expect(liveSource, 6013)
                if options.persistentMask then
                    assert(nextRoll.ambiguous and #nextRoll.rolls == 0,
                        "an unproven overlap remains unresolved after the bounded retry")
                else
                    assert(not nextRoll.ambiguous and #nextRoll.rolls == 1 and nextRoll.rolls[1].name == "Paladin",
                        "a finished detached roll must not make a new active ID overlap")
                end
            end
        elseif options.finish == "duplicateStart" then
            emit("START_LOOT_ROLL", id, 60000)
            advance()
            local repeated = expect(liveSource, id)
            assert(repeated.detached and repeated.generation == generation
                and repeated.rolls[2] and repeated.rolls[2].name == "Mage",
                "a duplicate START with the same item and countdown must preserve the detached card")
            current.winner = own
            emit("LOOT_HISTORY_UPDATE_DROP", 77, 6011)
        elseif options.finish == "recycledStart" then
            local replacement = popup(id, 1, link, current.startTime + 1)
            emit("START_LOOT_ROLL", id, 60000)
            advance()
            local nextRoll = expect(liveSource, id)
            assert(not nextRoll.detached and nextRoll.anchor == replacement and nextRoll.generation ~= generation
                and #nextRoll.rolls == 0, "a new countdown must replace the detached card without its votes")
            emit("CANCEL_LOOT_ROLL", id)
        elseif options.finish == "overlap" then
            local otherID = 6013
            popup(otherID, 1, link)
            emit("START_LOOT_ROLL", otherID, 60000)
            local other = drop(6012, clock, link, {waiting})
            drops[77] = {current, other}
            emit("LOOT_HISTORY_UPDATE_DROP", 77, 6012)
            advance()
            assert(expect(liveSource, id).ambiguous and expect(liveSource, otherID).ambiguous)
            other.winner = need
            emit("LOOT_HISTORY_UPDATE_DROP", 77, 6012)
            advance()
            assert(expect(liveSource, id).detached, "a sibling result must not close a different retained roll")
            current.winner = own
            local boundStart = current.startTime
            current.startTime = boundStart + 0.25
            emit("LOOT_HISTORY_UPDATE_DROP", 77, 6011)
            advance()
            assert(expect(liveSource, id).detached, "a reused history key must also match the bound start")
            current.startTime = boundStart
            emit("LOOT_HISTORY_UPDATE_DROP", 77, 6011)
            advance()
            assert(expect(liveSource, otherID).anchor, "a retained roll's result must not close a sibling prompt")
        else
            if options.finish == "winner" then current.winner = own else current.allPassed = true end
            emit("LOOT_HISTORY_UPDATE_DROP", 77, 6011)
        end
        advance()
        assert(not lookup(liveSource, id), "a retained card closes on " .. (options.finish or options.disable))
    end
end

-- Start a real roll with no history yet; the event can beat Blizzard creating its popup.
reset()
local source, notices = newSource()
emit("START_LOOT_ROLL", 123, 60000)
local started = clock
local first = popup(123, 3, link)
advance()
local pending = expect(source, 123)
assert(pending.anchor == first and #pending.rolls == 0, "no history must not invent responses")
assert(notices.count > 0)

local current = drop(19, started, equivalent, { need, offspec, waiting })
local old = drop(20, started - 120, equivalent, { player("Old", "ROGUE", 0, 100) })
local wrong = drop(21, started, different, { player("WrongSuffix", "SHAMAN", 3, 100) })
drops[77] = { old, wrong, current }
emit("LOOT_HISTORY_UPDATE_DROP", 77, 19)
advance()
local live = expect(source, 123)
assert(#live.rolls == 3, "the current exact-item history should match despite old and wrong-suffix rows")
assert(live.rolls[1].name == "Mage" and live.rolls[1].state == "need" and live.rolls[1].roll == nil)
assert(live.rolls[2].state == "offspec" and live.rolls[2].roll == 94)
assert(live.rolls[3].state == "waiting" and live.winner == nil)

current.rollInfos = secret
emit("LOOT_HISTORY_UPDATE_DROP", 77, 19)
advance()
local restricted = expect(source, 123)
assert(not restricted.hasHistory and #restricted.rolls == 0,
    "an unreadable response list must not be presented as a verified empty list")

local winner = player("Mage", "MAGE", 0, 96)
local protectedGUID = player("ProtectedGUID", "HUNTER", 3, 75)
protectedGUID.playerGUID = secret
current.rollInfos = { winner, offspec, waiting, player(secret, secret, 0, 100),
    player("BadState", "HUNTER", secret, 100), player("BadRoll", secret, 3, secret), protectedGUID }
current.winner = winner
emit("LOOT_HISTORY_UPDATE_DROP", 77, 19)
advance()
local final = expect(source, 123)
assert(final.winner and final.winner.name == "Mage" and final.winner.roll == 96)
local protectedNumberSeen
local protectedGUIDSeen
for _, participant in ipairs(final.rolls) do
    assert(participant.name ~= secret and participant.class ~= secret and participant.roll ~= secret)
    if participant.name == "BadRoll" then
        protectedNumberSeen = participant.roll == nil and participant.state == "greed"
    elseif participant.name == "ProtectedGUID" then
        protectedGUIDSeen = participant.guid == false and participant.state == "greed"
    end
end
assert(protectedNumberSeen, "a known choice should survive a secret roll number")
assert(protectedGUIDSeen, "restricted identities must block name-only inspection without losing the vote")

current.rollInfos = {winner, offspec}
current.winner = player("Mage", "MAGE", 1)
emit("LOOT_HISTORY_UPDATE_DROP", 77, 19)
advance()
local offspecWinner = expect(source, 123).winner
assert(offspecWinner and offspecWinner.state == "offspec" and not offspecWinner.roll,
    "the winner must not inherit a main-spec score for an off-spec choice")
current.winner = player("Mage", "MAGE")
emit("LOOT_HISTORY_UPDATE_DROP", 77, 19)
advance()
assert(expect(source, 123).winner.state == "need" and expect(source, 123).winner.roll == 96,
    "a uniquely matched native vote can fill both fields when the winner omits the choice")
current.winner = {playerName = "Mage", playerGUID = secret}
emit("LOOT_HISTORY_UPDATE_DROP", 77, 19)
advance()
local protectedWinner = expect(source, 123).winner
assert(protectedWinner and protectedWinner.guid == false and not protectedWinner.roll and not protectedWinner.state,
    "an unmarked same-name participant cannot enrich a winner whose identity is explicitly restricted")

-- A different popup can immediately reuse the same Blizzard frame object.
emit("CANCEL_LOOT_ROLL", 123)
rolls[123] = nil
rolls[124] = { link = separate, finish = clock + 60 }
first.rollID = 124
emit("START_LOOT_ROLL", 124, 60000)
advance()
assert(not lookup(source, 123) and expect(source, 124).anchor == first)
assert(#expect(source, 124).rolls == 0, "frame reuse leaked another item's data")

-- Ambiguous identical copies, including one on Blizzard's waiting queue, never steal another copy's response.
reset()
local anchor = popup(201, 1, link)
popup(202, nil, equivalent)
local twinsStart = clock
drops[77] = { drop(30, twinsStart, link, { need }) }
source = newSource()
assert(not lookup(source, 202), "queued item has no visible anchor")
local twin = expect(source, 201)
assert(twin.anchor == anchor and twin.ambiguous and #twin.rolls == 0)
local shownTwin = popup(202, 2, equivalent, twinsStart)
GroupLootContainer.waitingRolls = {}
emit("START_LOOT_ROLL", 202, 60000)
advance()
assert(expect(source, 202).anchor == shownTwin and expect(source, 202).ambiguous
    and #expect(source, 202).rolls == 0)
emit("CANCEL_LOOT_ROLL", 202)
rolls[202], GroupLootContainer.rollFrames[2] = nil, nil
advance()
assert(expect(source, 201).ambiguous and #expect(source, 201).rolls == 0,
    "canceling a twin must not authorize its history on the survivor")
emit("START_LOOT_ROLL", 201, 60000)
advance()
assert(expect(source, 201).ambiguous and #expect(source, 201).rolls == 0,
    "a duplicate START must preserve a known twin ambiguity")
source:SetEnabled(false)
source:SetEnabled(true)
advance()
assert(expect(source, 201).ambiguous and #expect(source, 201).rolls == 0,
    "toggling the view must preserve a known twin ambiguity")

-- Reload with visible rolls and history already available, including trash under encounter 0.
reset()
popup(301, 4, separate, clock - 4)
local existing = drop(12, clock - 4, separate, { player("Me", "WARRIOR", 3, 88, true) })
drops[0] = { existing }
source = newSource()
assert(expect(source, 301).rolls[1].isSelf and expect(source, 301).rolls[1].roll == 88)

historyFailure = true
drops[0] = {}
emit("LOOT_HISTORY_CLEAR_HISTORY")
advance()
assert(#expect(source, 301).rolls == 0, "cleared or unreadable history leaked a stale response")
historyFailure = false
local nextStart = clock
local newAnchor = popup(302, 4, separate)
rolls[301] = nil
emit("CANCEL_LOOT_ROLL", 301)
emit("START_LOOT_ROLL", 302, 60000)
local everyonePassed = drop(12, nextStart, separate, { player("Pass", "ROGUE", 5) })
local terminalOnly = drop(13, nextStart, separate, { player("Ghost", "MAGE", 5) }, nil, true)
drops[0] = { terminalOnly }
emit("LOOT_HISTORY_UPDATE_ENCOUNTER", 0)
advance()
assert(#expect(source, 302).rolls == 0, "a terminal-only history entry can belong to a previous item")
local flagOnly = player("Flagged", "MAGE", 0, 100)
flagOnly.isWinner = true
drops[0] = { drop(14, nextStart, separate, { flagOnly }) }
emit("LOOT_HISTORY_UPDATE_ENCOUNTER", 0)
advance()
assert(#expect(source, 302).rolls == 0, "a winner flag alone also makes a terminal-only entry unsafe")
drops[0] = { everyonePassed }
emit("LOOT_HISTORY_UPDATE_ENCOUNTER", 0)
advance()
everyonePassed.allPassed = true
emit("LOOT_HISTORY_UPDATE_DROP", 0, 12)
advance()
local nextRoll = expect(source, 302)
assert(nextRoll.anchor == newAnchor and nextRoll.allPassed and nextRoll.winner == nil)
assert(nextRoll.rolls[1].state == "pass")

source:SetEnabled(false)
advance()
assert(#source:GetRolls() == 0, "disabled source should release live rows")
source:SetEnabled(true)
advance()
assert(lookup(source, 302), "reenabling should adopt an already-visible popup")
emit("CANCEL_ALL_LOOT_ROLLS")
GroupLootContainer.rollFrames, rolls = {}, {}
advance()
assert(#source:GetRolls() == 0, "cancel-all must stop showing live rows")

reset()
local initial = drop(15, clock, link, { need, offspec })
drops[77] = { initial }
popup(401, 1, link)
source = newSource()
assert(#expect(source, 401).rolls == 2)
initial.rollInfos = { flagOnly }
emit("LOOT_HISTORY_UPDATE_DROP", 77, 15)
advance()
assert(expect(source, 401).winner.name == "Flagged", "a unique native winner flag resolves a bound roll")
local conflicting = player("Conflicting", "MAGE", 0, 99)
conflicting.isWinner = true
initial.rollInfos = { flagOnly, conflicting }
emit("LOOT_HISTORY_UPDATE_DROP", 77, 15)
advance()
assert(not expect(source, 401).winner, "conflicting native winner flags do not authorize a winner")
initial.winner = { playerName = flagOnly.playerName, playerGUID = flagOnly.playerGUID }
initial.rollInfos = { flagOnly }
emit("LOOT_HISTORY_UPDATE_DROP", 77, 15)
advance()
local enrichedWinner = expect(source, 401).winner
assert(enrichedWinner.state == "need" and enrichedWinner.roll == 100 and enrichedWinner.class == "MAGE",
    "the exact participant can fill missing winner metadata")

reset()
GroupLootContainer.rollFrames[1] = newFrame()
source = newSource()
assert(not source.frame.shown and #source:GetRolls() == 0, "a bonus-roll panel must not keep the loot ticker awake")

reset()
popup(501, 1, link)
local hiddenSibling = popup(502, 2, equivalent)
hiddenSibling:Hide()
local activeIDs = GetActiveLootRollIDs
function GetActiveLootRollIDs() return secret end
drops[77] = { drop(16, clock, link, {need}) }
source = newSource()
GetActiveLootRollIDs = activeIDs
assert(expect(source, 501).ambiguous and #expect(source, 501).rolls == 0,
    "a registered but hidden twin must remain a competitor while the active ID list is restricted")

reset()
popup(601, 1, link)
drops[77] = { drop(17, clock, link, {need}) }
source = newSource()
assert(#expect(source, 601).rolls == 1)
advance(3)
historyFailure = true
emit("LOOT_HISTORY_UPDATE_DROP", 77, 17)
advance()
assert(#expect(source, 601).rolls == 0, "an unreadable update must hide previously published votes")
historyFailure = false
encounters = {} -- The recovery can use the specific encounter/key from the event.
advance(1)
assert(#expect(source, 601).rolls == 1, "a late transient read failure must recover without another event")
historyFailure = true
emit("LOOT_HISTORY_UPDATE_DROP", 77, 17)
for _ = 1, 7 do advance(0.55) end
historyFailure = false
advance(1)
assert(#expect(source, 601).rolls == 0, "persistent failures must exhaust the bounded retry window")
emit("LOOT_HISTORY_UPDATE_DROP", 77, 17)
advance()
assert(#expect(source, 601).rolls == 1, "a later event can recover after the retry window")

for _, result in ipairs({"winner", "marker", "allPassed"}) do
    reset()
    popup(610, 1, link)
    popup(611, 2, separate)
    local maskedName = player(secret, "MAGE", 0, 98)
    local firstDrop = drop(17, clock, link, {maskedName})
    drops[77] = {firstDrop, drop(18, clock, separate, {offspec})}
    local notices
    source, notices = newSource()
    assert(not expect(source, 610).finished and not expect(source, 611).finished)
    local before = notices.count
    if result == "winner" then
        firstDrop.winner = maskedName
    elseif result == "marker" then
        maskedName.isWinner = true
    else
        firstDrop.allPassed = true
    end
    emit("LOOT_HISTORY_UPDATE_DROP", 77, 17)
    advance()
    local row = expect(source, 610)
    assert(row.finished and not row.winner and notices.count == before + 1,
        "publish a proven result even if the winning player's name is unavailable")
    assert(not expect(source, 611).finished, "completion applies only to its own popup")
    if result == "winner" then
        firstDrop.winner = secret
    elseif result == "marker" then
        maskedName.isWinner = secret
    else
        firstDrop.allPassed = secret
    end
    emit("LOOT_HISTORY_UPDATE_DROP", 77, 17)
    advance()
    assert(expect(source, 610).finished, "a temporarily masked result must not reopen a settled popup")
    local prior = expect(source, 610)
    advance(3)
    rolls[610].finish = clock + 60
    drops[77][3] = drop(19, clock, link, {need})
    emit("START_LOOT_ROLL", 610, 60000)
    advance()
    local replacement = expect(source, 610)
    assert(replacement.generation ~= prior.generation and not replacement.finished,
        "a fresh roll reusing the same ID and item must start open")
end

do
    reset()
    popup(610, 1, link)
    popup(611, 2, link)
    local firstDrop = drop(17, clock, link, {need})
    drops[77] = {firstDrop, drop(18, clock, link, {offspec})}
    source = newSource()
    firstDrop.winner = need
    emit("LOOT_HISTORY_UPDATE_DROP", 77, 17)
    advance()
    for _, id in ipairs({610, 611}) do
        local row = expect(source, id)
        assert(row.ambiguous and not row.finished, "an ambiguous result must not close either popup")
    end
end

for _, scenario in ipairs({"replaced frame", "reused frame", "masked countdown", "masked START",
    "rounding +1", "rounding -1"}) do
    reset()
    local id = 649
    local oldFrame = popup(id, 1, link)
    local past = drop(17, clock, link, {need})
    drops[77] = {past}
    source = newSource()
    past.winner = need
    emit("LOOT_HISTORY_UPDATE_DROP", 77, 17)
    advance()
    local before = expect(source, id)
    assert(before.finished and before.winner)

    local originalTimeLeft, originalHistoryTime = GetLootRollTimeLeft, C_LootHistory.GetLootHistoryTime
    local readLink = GetLootRollItemLink
    local rounding = tonumber(scenario:match("^rounding ([+-]%d)$"))
    local newFrame, newStart = oldFrame, clock
    if rounding then
        C_LootHistory.GetLootHistoryTime = function() return past.startTime + rounding / 1000 end
        GetLootRollTimeLeft = function() return 60000 end
    elseif scenario == "replaced frame" then
        newFrame = popup(id, 1, link, newStart)
    else
        rolls[id].finish = newStart + 60
        if scenario == "masked countdown" or scenario == "masked START" then
            GetLootRollTimeLeft = function() return secret end
        end
        if scenario == "masked START" then GetLootRollItemLink = function() return secret end end
    end
    emit("START_LOOT_ROLL", id, 60000)
    if scenario == "masked START" then
        GetLootRollTimeLeft, GetLootRollItemLink = originalTimeLeft, readLink
        emit("START_LOOT_ROLL", id, 60000)
    end
    advance()
    local current = expect(source, id)
    assert(current.anchor == newFrame)
    if rounding then
        assert(current.generation == before.generation and current.finished,
            "a 1 ms repeat START must keep the original completed occurrence: " .. scenario)
    elseif scenario == "masked countdown" then
        assert(not current.finished and not current.winner and #current.rolls == 0,
            "a masked replacement countdown must withhold the old completion")
    else
        assert(current.generation ~= before.generation and not current.finished and not current.winner
            and #current.rolls == 0, "a rapid reuse must not inherit the old completion: " .. scenario)
    end
    GetLootRollTimeLeft, C_LootHistory.GetLootHistoryTime = originalTimeLeft, originalHistoryTime

    if not rounding then
        drops[77][2] = drop(18, newStart, link, {offspec})
        emit("LOOT_HISTORY_UPDATE_DROP", 77, 18)
        advance()
        current = expect(source, id)
        assert(current.anchor == newFrame and current.generation ~= before.generation and not current.finished
            and #current.rolls == 1 and current.rolls[1].name == "Paladin",
            "a close same-item replacement can bind its own history once its countdown is proven: " .. scenario)
    end
end

for _, result in ipairs({"same", "masked result", "masked countdown", "replaced", "cleared history", "started while disabled",
    "started just after enabling", "different item", "countdown shift +1", "countdown shift -1",
    "countdown shift +2", "countdown shift -2"}) do
    reset()
    popup(650, 1, link)
    local past = drop(17, clock, link, {need})
    drops[77] = {past}
    source = newSource()
    past.winner = need
    emit("LOOT_HISTORY_UPDATE_DROP", 77, 17)
    advance()
    assert(expect(source, 650).finished)
    source:SetEnabled(false)
    local originalTimeLeft, originalHistoryTime = GetLootRollTimeLeft, C_LootHistory.GetLootHistoryTime
    local rounding = tonumber(result:match("^countdown shift ([+-]%d)$"))
    if result == "masked result" then
        past.winner = secret
    elseif result == "masked countdown" then
        GetLootRollTimeLeft = function() return secret end
    elseif result == "replaced" then
        popup(650, 1, link, clock)
    elseif result == "cleared history" then
        local readHistoryTime = C_LootHistory.GetLootHistoryTime
        local readLink = GetLootRollItemLink
        local reads = 0
        C_LootHistory.GetLootHistoryTime = function() reads = reads + 1; return readHistoryTime() end
        GetLootRollItemLink = function(...) reads = reads + 1; return readLink(...) end
        emit("LOOT_HISTORY_CLEAR_HISTORY")
        advance()
        assert(reads == 0, "native history clear while disabled must not query roll data")
        C_LootHistory.GetLootHistoryTime, GetLootRollItemLink = readHistoryTime, readLink
        drops[77] = {drop(past.lootListKey, past.startTime, link, {offspec})}
    elseif result == "started while disabled" then
        emit("START_LOOT_ROLL", 650, 60000)
    elseif result == "different item" then
        popup(650, 1, separate, past.startTime)
    elseif rounding then
        GetLootRollTimeLeft = function() return 60000 end
        C_LootHistory.GetLootHistoryTime = function() return past.startTime + rounding / 1000 end
    end
    source:SetEnabled(true)
    if result == "started just after enabling" then emit("START_LOOT_ROLL", 650, 60000) end
    advance()
    local same = result == "same" or result == "masked result" or rounding == 1 or rounding == -1
    assert(expect(source, 650).finished == same,
        "completion must survive a toggle only for a proven same occurrence: " .. result)
    GetLootRollTimeLeft, C_LootHistory.GetLootHistoryTime = originalTimeLeft, originalHistoryTime
    if result == "masked countdown" then
        advance()
        assert(expect(source, 650).finished, "restore a known completion once the countdown confirms its identity")
    end
end

for _, event in ipairs({"LOOT_HISTORY_UPDATE_DROP", "LOOT_HISTORY_UPDATE_ENCOUNTER"}) do
    for _, first in ipairs({true, false}) do
        reset()
        popup(606, 1, link)
        local vote, twin = player("Mage", "MAGE", 0, 98), player("Mage", "MAGE", secret)
        vote.playerGUID, twin.playerGUID = nil, "Player-Twin"
        local currentDrop = drop(17, clock, link, first and {vote, twin} or {twin, vote})
        drops[77] = {currentDrop}
        source = newSource()
        advance()
        local partial = expect(source, 606)
        assert(#partial.rolls == 1 and partial.rolls[1].guid == false,
            "a hidden namesake must prevent inspection by name alone")
        currentDrop.winner = {playerName = "Mage"}
        emit(event, 77, 17)
        advance()
        assert(expect(source, 606).winner.guid == false, "an ambiguous winner cannot be inspected by name")
        vote.playerGUID, currentDrop.winner.playerGUID = "Player-Mage", "Player-Mage"
        emit(event, 77, 17)
        advance()
        assert(expect(source, 606).winner.guid == "Player-Mage")
        assert(expect(source, 606).winner.namesake and expect(source, 606).rolls[1].namesake,
            "a hidden vote must still disambiguate both the winner and the player")
    end
    for _, target in ipairs({"participant", "winner"}) do
        reset()
        popup(606, 1, link)
        local vote = player("Mage", "MAGE", 0, 98)
        local currentDrop = drop(17, clock, link, {vote})
        drops[77] = {currentDrop}
        source = newSource()
        advance(3)
        if target == "winner" then currentDrop.winner = {playerName = "Mage"} end
        local masked = currentDrop.winner or vote
        masked.playerGUID = secret
        emit(event, 77, 17)
        advance()
        local function shown()
            local row = expect(source, 606)
            if target == "winner" then return assert(row.winner) end
            return assert(row.rolls[#row.rolls])
        end
        assert(shown().guid == false)
        if target == "participant" and event == "LOOT_HISTORY_UPDATE_ENCOUNTER" then
            local twin = player("Mage", "PRIEST", 3, 60)
            twin.playerGUID = "Player-Twin"
            currentDrop.rollInfos = {twin, vote}
            vote.state = secret
            emit(event, 77, 17)
            advance()
            assert(#expect(source, 606).rolls == 1, "the restricted choice must not become a visible vote")
            vote.state = 0
        end
        if target == "winner" then
            currentDrop.winner, vote.playerGUID = nil, nil
            advance(0.6)
            local partial = expect(source, 606)
            assert(not partial.winner and partial.rolls[1].guid == false,
                "a temporarily missing winner cannot authorize name-only inspection through a vote")
            currentDrop.winner, vote.playerGUID = masked, "Player-Mage"
        end
        masked.playerGUID = nil
        if target == "participant" and event == "LOOT_HISTORY_UPDATE_DROP" then
            currentDrop.winner = {playerName = "Mage"}
        end
        if event == "LOOT_HISTORY_UPDATE_ENCOUNTER" then
            source:SetEnabled(false)
            source:SetEnabled(true)
        end
        advance(0.6)
        assert(shown().guid == false, "a missing " .. target .. " GUID cannot restore name-only inspection")
        if currentDrop.winner then
            local result = assert(expect(source, 606).winner)
            assert(result.guid == false and not result.roll, "an unresolved name cannot supply the winner's identity or score")
            currentDrop.winner.playerGUID = "Player-Mage"
        end
        currentDrop.rollInfos = {vote}
        masked.playerGUID = "Player-Mage"
        advance(0.6)
        assert(shown().guid == "Player-Mage" and shown().roll == 98, "retry through missing " .. target .. " GUID")
    end

    local masks = {
        {field = "itemHyperlink", value = secret},
        {field = "startTime", value = secret},
        {field = "rollInfos", value = secret},
        {field = "rollInfos", value = {secret}, label = "masked participant"},
        {field = "rollInfos", value = {player(secret, "MAGE", 0)}, label = "masked participant name"},
        {field = "rollInfos", value = {player("Mage", "MAGE", secret)}, label = "masked participant choice"},
        {field = "rollInfos", value = {}, label = "empty first roster"},
        {field = "rollInfos", value = {{state = 0}}, label = "missing participant name"},
        {field = "rollInfos", value = {player("", "MAGE", 0)}, label = "empty participant name"},
        {field = "rollInfos", value = {player("Mage", "MAGE", nil)}, label = "missing participant choice"},
    }
    for _, mask in ipairs(masks) do
        reset()
        popup(606, 1, link)
        local currentDrop = drop(17, clock, link, {need})
        local field = mask.field
        local fullValue = currentDrop[field]
        source = newSource()
        advance(3)
        currentDrop[field] = mask.value
        drops[77] = {currentDrop}
        emit(event, 77, 17)
        advance()
        assert(#expect(source, 606).rolls == 0, "a partial first snapshot must not invent votes")
        currentDrop[field] = fullValue
        advance(0.6)
        local recovered = expect(source, 606)
        assert(#recovered.rolls == 1 and recovered.rolls[1].name == "Mage",
            "a partial first snapshot must retry " .. (mask.label or field) .. " after " .. event)
    end
    do
        reset()
        popup(606, 1, link)
        local current = drop(17, clock, link, {need, waiting})
        drops[77] = {current}
        source = newSource()
        advance(3)
        current.rollInfos = {{playerName = "Mage"}, waiting}
        emit(event, 77, 17)
        advance()
        assert(#expect(source, 606).rolls == 1, "an unreadable choice must not hide a valid vote")
        current.rollInfos = {{playerName = "Mage", state = 0}, waiting}
        advance(0.65)
        assert(#expect(source, 606).rolls == 2, "recover a choice without a roster size change")
        assert(not next(source.historyRetries), "optional class, GUID and score must not keep retries alive")
    end
    for _, partial in ipairs({secret, {}, {playerName = ""}}) do
        reset()
        popup(606, 1, link)
        local winner = player("Mage", "MAGE", 0, 98)
        local currentDrop = drop(17, clock, link, {need})
        drops[77] = {currentDrop}
        source = newSource()
        advance(3)
        currentDrop.winner = partial
        emit(event, 77, 17)
        advance()
        assert(not expect(source, 606).winner, "an unreadable winner must not be inferred")
        currentDrop.winner = winner
        advance(0.6)
        assert(expect(source, 606).winner and expect(source, 606).winner.name == "Mage",
            "a late winner must become visible without a second event")
    end

    for _, field in ipairs({
        {raw = "roll", visible = "roll", value = 98},
        {raw = "playerClass", visible = "class", value = "MAGE"},
        {raw = "playerGUID", visible = "guid", value = "Player-Mage", masked = false},
        {raw = "isSelf", visible = "isSelf", value = true, masked = false},
    }) do
        for _, target in ipairs({"participant", "winner"}) do
            reset()
            popup(606, 1, link)
            local raw = player("Mage", "MAGE", 0, 98)
            local currentDrop = drop(17, clock, link, target == "winner" and {offspec} or {raw})
            drops[77] = {currentDrop}
            source = newSource()
            advance(3)
            raw[field.raw] = secret
            if target == "winner" then currentDrop.winner = raw end
            emit(event, 77, 17)
            advance()
            local function shown()
                local row = expect(source, 606)
                local participant = target == "winner" and row.winner or row.rolls[1]
                return participant[field.visible]
            end
            assert(shown() == field.masked, "a temporarily masked " .. field.raw .. " must stay undisclosed")
            raw[field.raw] = field.value
            advance(0.6)
            assert(shown() == field.value, "the live panel must retry a masked " .. target .. " " .. field.raw)
        end
    end

    reset()
    popup(606, 1, link)
    local marked = player("Mage", "MAGE", 0, 98)
    drops[77] = {drop(17, clock, link, {marked})}
    source = newSource()
    advance(3)
    marked.isWinner = secret
    emit(event, 77, 17)
    advance()
    assert(not expect(source, 606).winner, "a masked winner marker must not declare a winner")
    marked.isWinner = true
    advance(0.6)
    assert(expect(source, 606).winner and expect(source, 606).winner.name == "Mage",
        "the live panel must recover a newly readable winner marker")
end

for _, event in ipairs({"LOOT_HISTORY_UPDATE_DROP", "LOOT_HISTORY_UPDATE_ENCOUNTER"}) do
    reset()
    local startedAt = clock
    local originalAnchor = popup(607, 1, link)
    popup(608, 2, separate)
    local currentDrop = drop(17, startedAt, link, {need})
    local otherDrop = drop(18, startedAt, separate, {offspec})
    drops[77] = {currentDrop, otherDrop}
    source = newSource()
    assert(#expect(source, 607).rolls == 1)
    advance(3)
    drops[77] = {drop(17, startedAt - 1, link, {offspec}), otherDrop}
    emit(event, 77, 17)
    advance()
    local stale = expect(source, 607)
    assert(not stale.ambiguous and #stale.rolls == 0, "an older generation must not change the live binding")
    drops[77] = {currentDrop, otherDrop}
    advance(0.6)
    assert(expect(source, 607).rolls[1].name == "Mage", "a stale history update must recover on retry")

    for _, field in ipairs({"itemHyperlink", "startTime"}) do
        local restrictedDrop = drop(17, startedAt, link, {offspec})
        restrictedDrop[field] = secret
        drops[77] = {restrictedDrop, otherDrop}
        emit(event, 77, 17)
        advance()
        local restricted = expect(source, 607)
        assert(not restricted.ambiguous and #restricted.rolls == 0, "hide votes from an unreadable bound drop")
        drops[77] = {currentDrop, otherDrop}
        advance(0.6)
        local recovered = expect(source, 607)
        assert(#recovered.rolls == 1 and recovered.rolls[1].name == "Mage", "retry a bound drop with unreadable " .. field)
    end

    if event == "LOOT_HISTORY_UPDATE_ENCOUNTER" then originalAnchor:Hide() end
    drops[77] = {drop(17, startedAt, separate, {need}), otherDrop}
    emit(event, 77, 17)
    advance()
    local unaffected = expect(source, 608)
    assert(not unaffected.ambiguous and #unaffected.rolls == 1 and unaffected.rolls[1].name == "Paladin",
        "a mismatched read of a bound key must not interfere with a different active item")
    drops[77] = {currentDrop, otherDrop}
    originalAnchor:Show()
    advance(0.6)
    assert(expect(source, 607).rolls[1].name == "Mage", "retry a bound key when its item changes without a new start")

    drops[77] = {drop(17, startedAt + 1, link, {offspec}), otherDrop}
    emit(event, 77, 17)
    advance()
    drops[77] = {currentDrop, otherDrop}
    emit(event, 77, 17)
    advance()
    local conflict = expect(source, 607)
    assert(conflict.ambiguous and #conflict.rolls == 0, "a newer conflicting generation must stay quarantined")
end

reset()
popup(701, 1, link)
popup(702, 2, separate)
local firstDrop = drop(18, clock, link, {need})
local secondDrop = drop(19, clock, separate, {offspec})
drops[77] = { firstDrop, secondDrop }
source = newSource()
advance(3)
local readDrop = C_LootHistory.GetSortedInfoForDrop
local failedReads = 0
C_LootHistory.GetSortedInfoForDrop = function(encounterID, lootListKey)
    if lootListKey == 18 then
        failedReads = failedReads + 1
        error("first drop history unavailable")
    end
    return readDrop(encounterID, lootListKey)
end
emit("LOOT_HISTORY_UPDATE_DROP", 77, 18)
advance()
assert(failedReads == 1 and #expect(source, 701).rolls == 0)
for i = 1, 20 do
    secondDrop.rollInfos = {player("Paladin", "PALADIN", 1, 60 + i)}
    emit("LOOT_HISTORY_UPDATE_DROP", 77, 19)
    advance(0.25)
    if i == 1 then assert(failedReads == 1, "a different key cannot accelerate a pending read") end
    assert(expect(source, 702).rolls[1].roll == 60 + i, "unaffected drops must keep updating")
end
assert(failedReads > 1 and failedReads <= 5, "unrelated updates must not extend another key's retry deadline")
assert(#expect(source, 701).rolls == 0)
C_LootHistory.GetSortedInfoForDrop = readDrop
emit("LOOT_HISTORY_UPDATE_DROP", 77, 18)
advance()
assert(#expect(source, 701).rolls == 1)

reset()
source = newSource()
local delayedStart = clock
advance(4)
popup(901, 1, link, delayedStart)
drops[77] = { drop(24, delayedStart, link, {need}) }
emit("START_LOOT_ROLL", 901, 56000)
emit("LOOT_HISTORY_UPDATE_DROP", 77, 24)
advance()
assert(#expect(source, 901).rolls == 1, "a delayed START must use the popup timer to bind the correct native drop")

reset()
source = newSource()
delayedStart = clock
advance(4)
popup(902, 1, link, delayedStart)
drops[77] = { drop(25, delayedStart, link, {need}), drop(26, clock, link, {offspec}) }
local readTimeLeft = GetLootRollTimeLeft
GetLootRollTimeLeft = function() return secret end
emit("START_LOOT_ROLL", 902, 60000)
emit("LOOT_HISTORY_UPDATE_DROP", 77, 26)
advance()
assert(#expect(source, 902).rolls == 0, "delivery-time fallback must not bind votes from another same-item drop")
GetLootRollTimeLeft = readTimeLeft
advance()
assert(expect(source, 902).rolls[1].name == "Mage", "a readable timer must bind the actual earlier drop")

for _, ordering in ipairs({
    "start", "cancel", "prune", "restricted", "restrictedCancel",
    "maskedResult", "maskedResultPrune", "maskedResultRestricted",
    "crossIDMaskedCancel", "crossIDMaskedRestricted",
    "crossIDMaskedRestrictedAtResolve", "crossIDMaskedConcurrentAtResolve",
    "sameIDMasked", "sameIDCancelAllMasked", "sameIDMaskedRepeated",
    "sameIDMaskedOtherItem", "sameIDMaskedHistoryClear", "sameIDMaskedRestricted",
    "sameID", "sameIDCancelAll",
}) do
    reset()
    local recycled = popup(903, 1, link)
    local oldDrop = drop(27, clock, link, {need})
    drops[77] = {oldDrop}
    source = newSource()
    assert(#expect(source, 903).rolls == 1)
    oldDrop.winner = player("Old winner", "MAGE", 0, 96)
    emit("LOOT_HISTORY_UPDATE_DROP", 77, 27)
    advance()
    assert(expect(source, 903).winner and expect(source, 903).winner.name == "Old winner")
    if ordering:find("^maskedResult") then
        oldDrop.winner = secret
        emit("LOOT_HISTORY_UPDATE_DROP", 77, 27)
        advance()
        local masked = expect(source, 903)
        assert(masked.finished and not masked.winner)
    end
    rolls[903] = nil
    local reusedID = ordering:find("^sameID") ~= nil
    if ordering == "cancel" or ordering == "restrictedCancel" or ordering:find("^crossID") or reusedID then
        emit(ordering:find("CancelAll", 1, true) and "CANCEL_ALL_LOOT_ROLLS" or "CANCEL_LOOT_ROLL", 903)
        recycled:Hide()
        advance()
    elseif ordering == "prune" or ordering == "maskedResultPrune" then
        GroupLootContainer.rollFrames[1] = nil
        advance()
    end
    local nextID = reusedID and 903 or 904
    recycled.rollID = nextID
    recycled:Show()
    GroupLootContainer.rollFrames[1] = recycled
    local otherItem = ordering == "sameIDMaskedOtherItem"
    local historyClear = ordering == "sameIDMaskedHistoryClear"
    local newLink = otherItem and different or link
    local reuseHistoryKey = otherItem or historyClear
    local newKey = reuseHistoryKey and oldDrop.lootListKey or 28
    rolls[nextID] = {link = newLink, finish = clock + 60}
    local getActive = GetActiveLootRollIDs
    local restricted = ordering:find("[Rr]estricted") ~= nil
    local restrictedAtResolve = ordering == "crossIDMaskedRestrictedAtResolve"
    local concurrentAtResolve = ordering == "crossIDMaskedConcurrentAtResolve"
    if restricted and not restrictedAtResolve then GetActiveLootRollIDs = function() return secret end end
    if ordering:find("Masked", 1, true) then rolls[nextID].link = secret end
    emit("START_LOOT_ROLL", nextID, 60000)
    if restrictedAtResolve then GetActiveLootRollIDs = function() return secret end end
    if concurrentAtResolve then rolls[903] = {link = link, finish = clock + 60} end
    if historyClear then
        drops[77] = {}
        emit("LOOT_HISTORY_CLEAR_HISTORY")
    end
    if reuseHistoryKey then
        drops[77][1] = drop(newKey, oldDrop.startTime, newLink, {offspec})
    else
        drops[77][2] = drop(newKey, clock, newLink, {offspec})
    end
    rolls[nextID].link = newLink
    if ordering == "sameIDMaskedRepeated" then emit("START_LOOT_ROLL", nextID, 60000) end
    emit("LOOT_HISTORY_UPDATE_DROP", 77, newKey)
    advance()
    GetActiveLootRollIDs = getActive
    local latest = expect(source, nextID)
    assert(latest.link == newLink, "the replacement popup must use its own item link")
    if not reusedID then assert(not lookup(source, 903)) end
    if not restricted and not concurrentAtResolve then
        assert(not latest.ambiguous and not latest.winner and #latest.rolls == 1 and latest.rolls[1].name == "Paladin",
            "the finished popup must not taint or supply the next same-item roll")
    else
        assert(latest.ambiguous and #latest.rolls == 0,
            "the old popup must not be retired without a clean active roll set showing its absence")
    end
end

for _, restrictedWhen in ipairs({"START", "link becomes readable", "replacement ID missing"}) do
    reset()
    local reusedID = 4960
    popup(reusedID, 1, link)
    local old = drop(4961, clock, link, {need})
    drops[77] = {old}
    source = newSource()
    assert(expect(source, reusedID).rolls[1].name == "Mage")
    emit("CANCEL_LOOT_ROLL", reusedID)
    local getActive = GetActiveLootRollIDs
    local maskedAtStart = restrictedWhen == "START"
    local newStart = clock
    popup(reusedID, 1, maskedAtStart and link or secret)
    if maskedAtStart then GetActiveLootRollIDs = function() return secret end end
    emit("START_LOOT_ROLL", reusedID, 60000)
    if not maskedAtStart then
        GetActiveLootRollIDs = function() return restrictedWhen == "replacement ID missing" and {} or secret end
        rolls[reusedID].link = link
    end
    advance()
    assert(#expect(source, reusedID).rolls == 0, "a known cancelled vote must stay withheld without replacement ID proof")
    source:SetEnabled(false)
    source:SetEnabled(true)
    advance()
    assert(#expect(source, reusedID).rolls == 0, "toggling the panel must preserve unresolved same-ID evidence")
    drops[77][2] = drop(4962, newStart, link, {offspec})
    emit("LOOT_HISTORY_UPDATE_DROP", 77, 4962)
    advance()
    assert(#expect(source, reusedID).rolls == 0, "new history cannot bypass unresolved retirement evidence")
    GetActiveLootRollIDs = getActive
    advance()
    local latest = expect(source, reusedID)
    assert(not latest.ambiguous and #latest.rolls == 1 and latest.rolls[1].name == "Paladin",
        "restored active ID proof must release only the replacement's votes")
end

for _, cancelEvent in ipairs({"CANCEL_LOOT_ROLL", "CANCEL_ALL_LOOT_ROLLS"}) do
    for _, finished in ipairs({false, true}) do
        reset()
        local reusedID = 4950
        popup(reusedID, 1, link)
        local old = drop(4951, clock, link, {need})
        drops[77] = {old}
        source = newSource()
        assert(expect(source, reusedID).rolls[1].name == "Mage")
        if finished then
            old.winner = need
            emit("LOOT_HISTORY_UPDATE_DROP", 77, old.lootListKey)
            advance()
            assert(expect(source, reusedID).winner)
        end
        emit(cancelEvent, reusedID)
        popup(reusedID, 1, link)
        drops[77][2] = drop(4952, clock, separate, {offspec})
        emit("START_LOOT_ROLL", reusedID, 60000)
        emit("LOOT_HISTORY_UPDATE_DROP", 77, 4952)
        advance()
        local firstRead = expect(source, reusedID)
        assert(not firstRead.winner and #firstRead.rolls == 0, "a cached link cannot show the old votes")
        rolls[reusedID].link = separate
        advance()
        local resolved = expect(source, reusedID)
        assert(resolved.link == separate and resolved.rolls[1].name == "Paladin",
            "the same popup ID must reread its cached link after cancellation")
    end
end

for _, cancel in ipairs({"CANCEL_LOOT_ROLL", "CANCEL_ALL_LOOT_ROLLS"}) do
    for _, ordering in ipairs({"cancel-disabled-start", "disabled-cancel-start", "disabled-cancel-enable-start",
        "cancel-disabled-start-late", "disabled-cancel-start-late", "disabled-cancel-start-masked-clock"}) do
        reset()
        local id = 4955
        popup(id, 1, link)
        drops[77] = {drop(4956, clock, link, {need})}
        source = newSource()
        assert(expect(source, id).rolls[1].name == "Mage")
        local getLink, getHistoryTime = GetLootRollItemLink, C_LootHistory.GetLootHistoryTime
        local readsWhileDisabled = 0
        GetLootRollItemLink = function(...)
            if not source.enabled then readsWhileDisabled = readsWhileDisabled + 1 end
            return getLink(...)
        end
        C_LootHistory.GetLootHistoryTime = function(...)
            if not source.enabled then readsWhileDisabled = readsWhileDisabled + 1 end
            return getHistoryTime(...)
        end
        if ordering:find("^cancel%-disabled%-start") then
            emit(cancel, id)
            source:SetEnabled(false)
        else
            source:SetEnabled(false)
            emit(cancel, id)
        end
        popup(id, 1, link)
        drops[77][2] = drop(4957, clock, separate, {offspec})
        if ordering == "disabled-cancel-enable-start" then source:SetEnabled(true) end
        local getTime = GetTime
        if ordering:find("masked-clock", 1, true) then GetTime = function() return secret end end
        emit("START_LOOT_ROLL", id, 60000, 8675309)
        GetTime = getTime
        if ordering:find("late", 1, true) or ordering:find("masked-clock", 1, true) then advance(2.25) end
        if not source.enabled then source:SetEnabled(true) end
        assert(readsWhileDisabled == 0, "disabled lifecycle handling must not read item or history data")
        GetLootRollItemLink, C_LootHistory.GetLootHistoryTime = getLink, getHistoryTime
        emit("LOOT_HISTORY_UPDATE_DROP", 77, 4957)
        advance()
        assert(#expect(source, id).rolls == 0, ordering .. " must not display votes from before cancellation")
        rolls[id].link = separate
        advance()
        local resolved = expect(source, id)
        assert(resolved.link == separate and resolved.rolls[1].name == "Paladin")
    end
    for _, firstMasked in ipairs({false, true}) do
        reset()
        local id = 4958
        source = newSource()
        source:SetEnabled(false)
        popup(id, 1, link)
        drops[77] = {drop(4956, clock, link, {need})}
        emit("START_LOOT_ROLL", id, 60000)
        emit(cancel, id)
        popup(id, 1, firstMasked and secret or link)
        drops[77][2] = drop(4957, clock, separate, {offspec})
        emit("START_LOOT_ROLL", id, 60000)
        source:SetEnabled(true)
        if firstMasked then
            advance()
            assert(not lookup(source, id), "the first masked link cannot produce a sidecar")
            rolls[id].link = link
        end
        advance()
        assert(#expect(source, id).rolls == 0, "the first readable link is provisional after a wholly disabled reuse")
        rolls[id].link = separate
        advance()
        assert(expect(source, id).rolls[1].name == "Paladin")
    end
end

do
    reset()
    local id, laterID = 4955, 4958
    popup(id, 1, link)
    popup(laterID, 2, different)
    drops[77] = {drop(4956, clock, link, {need}), drop(4958, clock, different, {need})}
    source = newSource()
    assert(expect(source, id).rolls[1].name == "Mage")
    source:SetEnabled(false)
    emit("CANCEL_LOOT_ROLL", id)
    popup(id, 1, link)
    drops[77][3] = drop(4957, clock, separate, {offspec})
    emit("START_LOOT_ROLL", id, 60000)
    advance(2.25)
    emit("CANCEL_LOOT_ROLL", laterID)
    source:SetEnabled(true)
    advance()
    assert(#expect(source, id).rolls == 0, "another cancellation must not prune a pending restart's proof")
    rolls[id].link = separate
    advance()
    assert(expect(source, id).rolls[1].name == "Paladin")
end

do
    reset()
    local id = 4960
    local oldStart = clock
    popup(id, 1, link)
    source = newSource()
    assert(#expect(source, id).rolls == 0, "the old roll was never bound to native history")
    emit("CANCEL_LOOT_ROLL", id)
    popup(id, 1, link)
    drops[77] = {drop(4961, oldStart, link, {need}), drop(4962, clock, separate, {offspec})}
    emit("START_LOOT_ROLL", id, 60000)
    emit("LOOT_HISTORY_UPDATE_DROP", 77, 4962)
    advance()
    assert(#expect(source, id).rolls == 0, "a delayed old vote can only belong to the cancelled popup")
    source:SetEnabled(false)
    source:SetEnabled(true)
    advance(2.3)
    assert(#expect(source, id).rolls == 0, "an unresolved old vote remains withheld after re-enabling and waiting")
    rolls[id].link = separate
    emit("LOOT_HISTORY_UPDATE_DROP", 77, 4962)
    advance()
    assert(expect(source, id).rolls[1].name == "Paladin", "a history update can resolve a late distinct link")

    reset()
    oldStart = clock
    popup(id, 1, link)
    source = newSource()
    advance(8)
    emit("CANCEL_LOOT_ROLL", id)
    popup(id, 1, link)
    drops[77] = {drop(4961, oldStart, link, {need}), drop(4962, clock, link, {offspec})}
    emit("START_LOOT_ROLL", id, 60000)
    advance()
    assert(#expect(source, id).rolls == 0, "an unbound old link must settle before displaying a same-item roll")
    advance(2)
    assert(expect(source, id).rolls[1].name == "Paladin", "a confirmed later start resolves after the bounded wait")

    reset()
    oldStart = clock
    popup(id, 1, link)
    source = newSource()
    emit("CANCEL_LOOT_ROLL", id)
    popup(id, 1, separate)
    emit("START_LOOT_ROLL", id, 60000)
    advance()
    emit("CANCEL_LOOT_ROLL", id)
    popup(id, 1, link)
    drops[77] = {drop(4963, oldStart, link, {need})}
    emit("START_LOOT_ROLL", id, 60000)
    emit("LOOT_HISTORY_UPDATE_DROP", 77, 4963)
    advance()
    assert(#expect(source, id).rolls == 0, "an intervening different roll cannot restore an older unbound vote")

    reset()
    popup(id, 1, link)
    drops[77] = {drop(4963, clock, link, {need})}
    source = newSource()
    assert(expect(source, id).rolls[1].name == "Mage")
    emit("CANCEL_LOOT_ROLL", id)
    popup(id, 1, separate)
    emit("START_LOOT_ROLL", id, 60000)
    advance()
    emit("CANCEL_LOOT_ROLL", id)
    local newStart = clock
    popup(id, 1, separate)
    emit("START_LOOT_ROLL", id, 60000)
    advance()
    rolls[id].link = link
    emit("LOOT_HISTORY_UPDATE_DROP", 77, 4963)
    advance()
    assert(#expect(source, id).rolls == 0, "a recently retired exact binding should survive a cached link change")
    drops[77][2] = drop(4964, newStart, link, {offspec})
    emit("LOOT_HISTORY_UPDATE_DROP", 77, 4964)
    advance()
    assert(expect(source, id).rolls[1].name == "Paladin", "the new exact binding still accepts new votes")
end

do
    reset()
    local rapidID = 3911
    local contenders = {need, offspec, player("Third bidder", "MAGE", 0, 88)}
    popup(rapidID, 1, link)
    drops[77] = {drop(411, clock, link, {contenders[1]})}
    source = newSource()
    for n = 1, 3 do
        local current = drops[77][n]
        local row = expect(source, rapidID)
        assert(not row.ambiguous and #row.rolls == 1 and row.rolls[1].name == contenders[n].playerName,
            "a recycled popup must exclude every confirmed prior generation: " .. n)
        if n == 3 then break end
        current.winner = contenders[n]
        emit("LOOT_HISTORY_UPDATE_DROP", 77, current.lootListKey)
        advance(0.15)
        assert(expect(source, rapidID).winner)
        rolls[rapidID] = nil
        emit("CANCEL_LOOT_ROLL", rapidID)
        popup(rapidID, 1, link)
        local nextKey = current.lootListKey + 1
        drops[77][n + 1] = drop(nextKey, clock, link, {contenders[n + 1]})
        emit("START_LOOT_ROLL", rapidID, 60000)
        emit("LOOT_HISTORY_UPDATE_DROP", 77, nextKey)
        advance(0.15)
    end
end

reset()
source = newSource()
local cancelledFrame = popup(905, 1, link)
drops[77] = {drop(29, clock, link, {need})}
emit("CANCEL_ALL_LOOT_ROLLS")
advance()
assert(not lookup(source, 905), "cancel-all must cover a popup not yet observed by the refresh loop")
popup(906, 2, link)
rolls[905] = nil
drops[77] = {drop(30, clock, link, {offspec})}
emit("START_LOOT_ROLL", 906, 60000)
emit("LOOT_HISTORY_UPDATE_DROP", 77, 30)
advance()
assert(not lookup(source, 905) and expect(source, 906).rolls[1].name == "Paladin",
    "a later START must neither resurrect a still-visible cancelled frame nor let it spoil the new attribution")
cancelledFrame:Hide()

for _, cancelEvent in ipairs({"CANCEL_LOOT_ROLL", "CANCEL_ALL_LOOT_ROLLS"}) do
    for _, cancelWhileDisabled in ipairs({false, true}) do
        reset()
        popup(907, 1, link)
        drops[77] = {drop(31, clock, link, {need})}
        source = newSource()
        assert(lookup(source, 907))
        if cancelWhileDisabled then source:SetEnabled(false) end
        emit(cancelEvent, 907)
        advance()
        assert(not lookup(source, 907))
        if not cancelWhileDisabled then source:SetEnabled(false) end
        source:SetEnabled(true)
        advance()
        assert(not lookup(source, 907), "settings must not resurrect a known canceled popup")

        source:SetEnabled(false)
        emit("START_LOOT_ROLL", secret, 60000)
        popup(907, 1, separate)
        drops[77] = {drop(32, clock, separate, {offspec})}
        emit("START_LOOT_ROLL", 907, 60000)
        assert(not lookup(source, 907), "fresh START must not display choices while disabled")
        source:SetEnabled(true)
        advance()
        assert(expect(source, 907).rolls[1].name == "Paladin", "fresh START must retire an older cancellation")

        emit(cancelEvent, 907)
        source:SetEnabled(false)
        emit("PLAYER_LEAVING_WORLD")
        emit("PLAYER_ENTERING_WORLD")
        source:SetEnabled(true)
        advance()
        assert(expect(source, 907).rolls[1].name == "Paladin", "cancellation must not cross the world boundary")
    end
end

reset()
local originalStart = clock
popup(908, 1, link)
local originalHistory = drop(33, originalStart + 1.5, link, {need})
drops[77] = {originalHistory}
source = newSource()
assert(expect(source, 908).rolls[1].name == "Mage")
advance(3)
local reusedStart = clock
local reusedFrame = popup(908, 1, link)
emit("START_LOOT_ROLL", 908, 60000)
advance()
local newRoll = expect(source, 908)
assert(newRoll.anchor == reusedFrame and #newRoll.rolls == 0 and not newRoll.ambiguous,
    "a new timed START on a reused ID must not inherit the same item's older responses")
drops[77] = {originalHistory, drop(34, reusedStart, link, {offspec})}
emit("LOOT_HISTORY_UPDATE_DROP", 77, 34)
advance()
assert(expect(source, 908).rolls[1].name == "Paladin", "a reused ID can bind the new, timed roll")

do
    reset()
    local id, oldStart = 9971, clock
    popup(id, 1, link)
    source = newSource()
    assert(#expect(source, id).rolls == 0)
    advance(3)
    local newStart = clock
    popup(id, 1, link)
    emit("START_LOOT_ROLL", id, 60000)
    local delayed = drop(9972, oldStart + 1.5, link, {need})
    drops[77] = {delayed}
    emit("LOOT_HISTORY_UPDATE_DROP", 77, delayed.lootListKey)
    advance()
    assert(#expect(source, id).rolls == 0, "an unbound earlier popup must not provide votes to its replacement")
    local fresh = drop(9973, newStart, link, {offspec})
    drops[77][2] = fresh
    emit("LOOT_HISTORY_UPDATE_DROP", 77, fresh.lootListKey)
    advance(2.1)
    local latest = expect(source, id)
    assert(not latest.ambiguous and #latest.rolls == 1 and latest.rolls[1].name == "Paladin",
        "a distinct confirmed start must remain eligible once the old link is checked")
end

for _, middleLink in ipairs({"immediate", "afterExpiry", "cached"}) do
    reset()
    local id, firstStart = 9974, clock
    popup(id, 1, link)
    source = newSource()
    local rechecked = middleLink == "afterExpiry"
    if rechecked then
        emit("START_LOOT_ROLL", id, 60000)
        advance(2.1)
    end
    local first = drop(9975, firstStart + (rechecked and 1.9 or 0), link, {need})
    drops[77] = {first}
    emit("LOOT_HISTORY_UPDATE_DROP", 77, first.lootListKey)
    advance()
    assert(expect(source, id).rolls[1].name == "Mage")
    advance(0.3)
    popup(id, 1, middleLink == "cached" and link or separate)
    emit("START_LOOT_ROLL", id, 60000)
    rolls[id].link = separate
    -- An old history tuple can be reused for a different item after its popup changes.
    drops[77] = {drop(first.lootListKey, first.startTime, separate, {offspec})}
    emit("LOOT_HISTORY_UPDATE_DROP", 77, first.lootListKey)
    advance()
    assert(expect(source, id).rolls[1].name == "Paladin")
    popup(id, 1, link)
    emit("START_LOOT_ROLL", id, 60000)
    drops[77] = {first}
    emit("LOOT_HISTORY_UPDATE_DROP", 77, first.lootListKey)
    advance()
    assert(#expect(source, id).rolls == 0, "A to B to A without CANCEL must retain the first A's retirement")
    local new = drop(9976, clock, link, {offspec})
    drops[77][2] = new
    emit("LOOT_HISTORY_UPDATE_DROP", 77, new.lootListKey)
    advance()
    assert(expect(source, id).rolls[1].name == "Paladin")
end

for _, timerRecovery in ipairs({"nextUpdate", "afterLinkWindow", "afterToggle"}) do
    reset()
    local id = 9977
    popup(id, 1, link)
    drops[77] = {drop(9978, clock + 1.5, link, {need})}
    source = newSource()
    assert(expect(source, id).rolls[1].name == "Mage")
    advance(3)
    local newStart = clock
    popup(id, 1, link)
    local readCountdown = GetLootRollTimeLeft
    GetLootRollTimeLeft = function() return secret end
    emit("START_LOOT_ROLL", id, 60000)
    drops[77][2] = drop(9979, newStart, link, {offspec})
    emit("LOOT_HISTORY_UPDATE_DROP", 77, 9979)
    advance()
    local withheld = expect(source, id)
    if timerRecovery == "afterToggle" then
        source:SetEnabled(false)
        source:SetEnabled(true)
        advance()
        assert(#expect(source, id).rolls == 0, "reenabling the panel must keep waiting for the timer")
    elseif timerRecovery == "afterLinkWindow" then
        advance(2.5)
    end
    GetLootRollTimeLeft = readCountdown
    advance()
    assert(#withheld.rolls == 0, "a temporarily masked replacement countdown must withhold the old vote")
    local latest = expect(source, id)
    assert(#latest.rolls == 1 and latest.rolls[1].name == "Paladin", "the next clean countdown can prove the new start")
end

reset()
local sharedFrame = popup(909, 1, link)
drops[77] = {drop(35, clock, link, {need})}
source, notices = newSource()
local firstGeneration = expect(source, 909).generation
assert(firstGeneration and expect(source, 909).rolls[1].name == "Mage")
local secondVote = player("Rogue", "ROGUE", 3, 12)
drops[77][1].rollInfos = {need, secondVote}
emit("LOOT_HISTORY_UPDATE_DROP", 77, 35)
advance()
assert(expect(source, 909).generation == firstGeneration, "vote updates preserve the generation")
advance(3)
local noticesBeforeReuse = notices.count
rolls[909].finish = clock + 60
drops[77][2] = drop(36, clock, link, {need, secondVote})
emit("START_LOOT_ROLL", 909, 60000)
advance()
local reused = expect(source, 909)
assert(reused.anchor == sharedFrame and #reused.rolls == 2 and reused.generation ~= firstGeneration,
    "a new occurrence of the same item and ID must change generation even with identical votes")
assert(notices.count == noticesBeforeReuse + 1, "generation-only updates must reach rendering")

for _, event in ipairs({"CANCEL_LOOT_ROLL", "CANCEL_ALL_LOOT_ROLLS"}) do
    reset()
    source = newSource()
    source:SetEnabled(false)
    popup(910, 1, link)
    drops[77] = {drop(35, clock, link, {need})}
    emit("START_LOOT_ROLL", 910, 60000)
    emit(event, 910)
    source:SetEnabled(true)
    advance()
    assert(not lookup(source, 910), "a popup started and canceled with the overlay off must stay hidden")
    popup(910, 1, separate)
    drops[77] = {drop(36, clock, separate, {offspec})}
    emit("START_LOOT_ROLL", 910, 60000)
    advance()
    assert(expect(source, 910).rolls[1].name == "Paladin", "a new START can reuse the canceled ID")
end

for _, scenario in ipairs({
    { event = "CANCEL_LOOT_ROLL" }, { event = "CANCEL_LOOT_ROLL", restartBeforeEnable = true },
    { event = "CANCEL_ALL_LOOT_ROLLS" }, { event = "CANCEL_ALL_LOOT_ROLLS", restartBeforeEnable = true },
}) do
    reset()
    source = newSource()
    source:SetEnabled(false)
    popup(950, 1, link)
    drops[77] = {drop(50, clock, link, {need})}
    for unseenID = 1100, 1200 do emit("CANCEL_LOOT_ROLL", unseenID) end
    local cancelAll = scenario.event == "CANCEL_ALL_LOOT_ROLLS"
    if cancelAll then popup(951, nil, link) end
    local readIDs, readLink = GetActiveLootRollIDs, GetLootRollItemLink
    local reads = 0
    GetActiveLootRollIDs = function()
        reads = reads + 1
        return readIDs()
    end
    GetLootRollItemLink = function(id)
        reads = reads + 1
        return readLink(id)
    end
    -- As after reloading mid-roll, the source never received START for this frame.
    if cancelAll then emit(scenario.event) else emit(scenario.event, 950) end
    GetActiveLootRollIDs, GetLootRollItemLink = readIDs, readLink
    assert(reads == 0, "disabled cancellation must use lifecycle and frame data only")
    assert(#(source.disabledCancels or {}) <= 40, "unseen cancellations cannot accumulate while disabled")
    if cancelAll then
        GroupLootContainer.waitingRolls = {}
        popup(951, 2, link)
    end
    if not scenario.restartBeforeEnable then
        source:SetEnabled(true)
        advance()
        assert(not lookup(source, 950), "a cancelled frame without a seen START must not reappear after re-enable")
    end
    popup(950, 1, scenario.restartBeforeEnable and link or separate)
    drops[77][2] = drop(51, clock, separate, {offspec})
    emit("START_LOOT_ROLL", 950, 60000)
    if scenario.restartBeforeEnable then
        source:SetEnabled(true)
        advance()
        assert(#expect(source, 950).rolls == 0, "an old link must not restore a canceled vote during restart")
        rolls[950].link = separate
        emit("LOOT_HISTORY_UPDATE_DROP", 77, 51)
    end
    advance()
    assert(expect(source, 950).rolls[1].name == "Paladin", "a new START must clear an unseen cancellation")
    assert(not lookup(source, 951), "a previously waiting roll must stay hidden after cancel all")
end

for _, scenario in ipairs({"immediate", "staleStart", "staleLink", "delayed"}) do
    reset()
    local originalFrame = popup(911, 1, link)
    drops[77] = {drop(35, clock, link, {need})}
    source = newSource()
    local prior = expect(source, 911)
    advance(0.8)
    local nextStart = clock
    rolls[911] = {link = scenario == "staleStart" and link or secret, finish = nextStart + 60}
    local itemLinkAPI, reads = GetLootRollItemLink, 0
    function GetLootRollItemLink(id)
        reads = reads + 1
        return itemLinkAPI(id)
    end
    emit("START_LOOT_ROLL", 911, 60000)
    advance()
    if scenario == "staleStart" then
        assert(expect(source, 911).generation == prior.generation)
    else
        assert(not lookup(source, 911), "a masked START must not publish the previous occurrence's votes")
    end
    if scenario == "staleLink" or scenario == "delayed" then
        rolls[911].link = link
        advance()
        assert(expect(source, 911).generation == prior.generation, "a readable original item can provisionally restore votes")
    end
    if scenario == "delayed" then
        advance(2.1)
        local lastRead = reads
        advance(1)
        assert(reads == lastRead, "rechecking a masked replacement link must have a bounded polling window")
    end
    rolls[911].link = separate
    drops[77][2] = drop(36, nextStart, separate, {offspec})
    if scenario == "delayed" or scenario == "staleStart" then emit("LOOT_HISTORY_UPDATE_DROP", 77, 36) end
    advance()
    GetLootRollItemLink = itemLinkAPI
    local recovered = expect(source, 911)
    assert(recovered.anchor == originalFrame and recovered.link == separate and recovered.generation ~= prior.generation
        and recovered.rolls[1].name == "Paladin", "identity recovery binds the same popup to the new occurrence")
end

reset()
popup(912, 1, link)
local sameRoll = drop(37, clock, link, {need})
drops[77] = {sameRoll}
source = newSource()
local sameGeneration = expect(source, 912).generation
rolls[912].link = equivalent
emit("START_LOOT_ROLL", 912, 60000)
advance()
assert(expect(source, 912).generation == sameGeneration and expect(source, 912).link == link,
    "equivalent item markup must not invalidate the current UI")
rolls[912].link = secret
emit("START_LOOT_ROLL", 912, 60000)
advance()
assert(not lookup(source, 912), "a duplicate START with a masked item still needs revalidation")
rolls[912].link = equivalent
sameRoll.winner = need
emit("LOOT_HISTORY_UPDATE_DROP", 77, 37)
advance()
assert(expect(source, 912).generation == sameGeneration and expect(source, 912).link == link
    and expect(source, 912).winner.name == "Mage",
    "restoring the same item preserves its prior binding and accepts its terminal result")

for _, scenario in ipairs({
    { priorSlot = 1, survivorSlot = 2 },
    { priorSlot = 2, survivorSlot = 1, delayed = true },
    { priorSlot = 1, survivorSlot = 2, twinSlot = 3 },
    { priorSlot = 1, survivorSlot = 2, queuedTwin = true },
}) do
    reset()
    popup(920, scenario.priorSlot, link)
    drops[77] = {drop(41, clock, link, {offspec}, offspec)}
    source = newSource()
    advance(3)
    local nextStart = clock
    popup(921, scenario.survivorSlot, link)
    local confirmedTwin = scenario.twinSlot or scenario.queuedTwin
    if confirmedTwin then popup(922, scenario.twinSlot, equivalent) end
    rolls[920] = {link = link, finish = nextStart + 60}
    drops[77][2] = drop(42, nextStart, link, {offspec})
    emit("START_LOOT_ROLL", 920, 60000)
    emit("START_LOOT_ROLL", 921, 60000)
    -- Let Refresh discover the third copy from its frame or the native queue.
    advance()
    assert(expect(source, 920).ambiguous and expect(source, 921).ambiguous
        and #expect(source, 920).rolls == 0 and #expect(source, 921).rolls == 0,
        "a provisional overlap must hide both sets of votes until the item is resolved")

    if scenario.delayed then advance(2.1) end
    if confirmedTwin then
        emit("CANCEL_LOOT_ROLL", 922)
        rolls[922] = nil
        if scenario.twinSlot then
            GroupLootContainer.rollFrames[scenario.twinSlot] = nil
        else
            GroupLootContainer.waitingRolls[1] = nil
        end
    end
    rolls[920].link = separate
    drops[77][3] = drop(43, nextStart, separate, {need})
    emit("LOOT_HISTORY_UPDATE_DROP", 77, 43)
    advance()
    local recovered = expect(source, 920)
    assert(recovered.link == separate and not recovered.ambiguous
        and #recovered.rolls == 1 and recovered.rolls[1].name == "Mage")
    local survivor = expect(source, 921)
    if confirmedTwin then
        assert(survivor.ambiguous and #survivor.rolls == 0,
            "an earlier provisional owner must not mask a confirmed overlap, even with a queued twin")
    else
        assert(not survivor.ambiguous and #survivor.rolls == 1 and survivor.rolls[1].name == "Paladin",
            "an old provisional link must not permanently suppress the other live roll")
    end
end

for _, scenario in ipairs({
    { departing = 923 },
    { departing = 923, cancel = true },
    { departing = 923, cancel = true, masked = true },
    { departing = 924, cancel = true, immediately = true },
    { departing = 924, cancel = true, disabled = true },
    { departing = 924, replacement = true },
    { departing = 924, timedReplacement = true },
}) do
    reset()
    popup(923, 1, link)
    source = newSource()
    advance(3)
    local nextStart = clock
    rolls[923] = {link = link, finish = nextStart + 60}
    popup(924, 2, link)
    drops[77] = {drop(44, nextStart, link, {need})}
    emit("START_LOOT_ROLL", 923, 60000)
    emit("START_LOOT_ROLL", 924, 60000)
    if not scenario.immediately then
        advance()
        assert(expect(source, 924).ambiguous and #expect(source, 924).rolls == 0)
    end
    if scenario.masked then
        rolls[923].link = secret
        emit("START_LOOT_ROLL", 923, 60000)
        advance()
        assert(not lookup(source, 923) and #expect(source, 924).rolls == 0)
    end
    if scenario.disabled then source:SetEnabled(false) end
    if scenario.timedReplacement then
        advance(3)
        local replacementStart = clock
        rolls[scenario.departing] = {link = link, finish = replacementStart + 60}
        emit("START_LOOT_ROLL", scenario.departing, 60000)
        advance()
        rolls[scenario.departing].link = separate
        drops[77][2] = drop(45, replacementStart, separate, {offspec})
        emit("LOOT_HISTORY_UPDATE_DROP", 77, 45)
    elseif scenario.replacement then
        rolls[scenario.departing] = {link = separate, finish = clock + 60}
        emit("START_LOOT_ROLL", scenario.departing, 60000)
    else
        if scenario.cancel then emit("CANCEL_LOOT_ROLL", scenario.departing) end
        rolls[scenario.departing], GroupLootContainer.rollFrames[scenario.departing - 922] = nil, nil
    end
    if scenario.disabled then source:SetEnabled(true) end
    advance(scenario.cancel and 0.3 or 1.2)
    local survivor = expect(source, scenario.departing == 923 and 924 or 923)
    assert(survivor.ambiguous and #survivor.rolls == 0,
        "unresolved overlap must not authorize the departed popup's candidate on the survivor")
end

for _, delayed in ipairs({false, true}) do
    reset()
    popup(930, 1, link)
    source = newSource()
    advance(3)
    local nextStart = clock
    rolls[930] = {link = link, finish = nextStart + 60}
    popup(931, 2, link)
    drops[77] = {drop(48, nextStart, link, {offspec})}
    emit("START_LOOT_ROLL", 930, 60000)
    emit("START_LOOT_ROLL", 931, 60000)
    advance()
    assert(expect(source, 930).ambiguous and expect(source, 931).ambiguous)
    source:SetEnabled(false)
    if delayed then advance(2.1) end
    source:SetEnabled(true)
    advance()
    rolls[930].link = separate
    drops[77][2] = drop(49, nextStart, separate, {need})
    emit("LOOT_HISTORY_UPDATE_DROP", 77, 49)
    advance()
    local replacement = expect(source, 930)
    assert(replacement.link == separate and not replacement.ambiguous and replacement.rolls[1].name == "Mage",
        "re-enabling must retain enough evidence to recheck a pending native link")
    assert(expect(source, 931).ambiguous and #expect(source, 931).rolls == 0,
        "a toggle must not let an unresolved survivor claim a candidate")
end

for _, toggle in ipairs({false, true}) do
    reset()
    popup(925, 1, link)
    drops[77] = {drop(51, clock, link, {need})}
    source = newSource()
    assert(#expect(source, 925).rolls == 1)
    advance(3)
    local nextStart = clock
    rolls[925] = {link = secret, finish = nextStart + 60}
    emit("START_LOOT_ROLL", 925, 60000)
    advance()
    assert(not lookup(source, 925))
    if toggle then
        source:SetEnabled(false)
        source:SetEnabled(true)
        advance()
    end
    rolls[925].link = link
    advance()
    rolls[925].link = separate
    drops[77][2] = drop(52, nextStart, separate, {offspec})
    emit("LOOT_HISTORY_UPDATE_DROP", 77, 52)
    advance()
    local replacement = expect(source, 925)
    assert(replacement.link == separate and replacement.rolls[1].name == "Paladin",
        "a fresh countdown with a masked START must still recheck its first readable link")
end

do
    reset()
    popup(930, 2, link)
    source = newSource()
    advance(3)
    local nextStart = clock
    rolls[930] = {link = link, finish = nextStart + 60}
    emit("START_LOOT_ROLL", 930, 60000)
    advance()
    source:SetEnabled(false)
    popup(931, 1, link)
    drops[77] = {drop(48, clock, link, {offspec})}
    emit("START_LOOT_ROLL", 931, 60000)
    source:SetEnabled(true)
    advance()
    assert(expect(source, 930).ambiguous and expect(source, 931).ambiguous)
    rolls[930].link = separate
    drops[77][2] = drop(49, nextStart, separate, {need})
    emit("LOOT_HISTORY_UPDATE_DROP", 77, 49)
    advance()
    assert(expect(source, 930).link == separate)
    local firstFrame = expect(source, 931)
    assert(not firstFrame.ambiguous and #firstFrame.rolls == 1 and firstFrame.rolls[1].name == "Paladin",
        "a restored recheck hint must precede overlap classification, even if the other frame is observed first")
end

for _, scenario in ipairs({"countdown", "item", "replacement", "expiredHint", "disable", "completion", "cancel", "expiry"}) do
    reset()
    local id = 45010
    local prompt = positionedPopup(id)
    local start = clock
    local current = drop(45011, start, link, {waiting})
    drops[77] = {current}
    local liveSource = newSource()
    local generation = expect(liveSource, id).generation
    choiceHooks.RollOnLoot(id, 1)
    GroupLootContainer.rollFrames[1] = nil
    current.rollInfos = {player("Me", "WARRIOR", 0, 72, true), need}
    emit("LOOT_HISTORY_UPDATE_DROP", 77, 45011)
    advance()
    assert(expect(liveSource, id).detached)
    local cleanRemaining, fullDuration, activeIDs = GetLootRollTimeLeft, C_Loot.GetLootRollDuration, GetActiveLootRollIDs
    if scenario == "item" then
        rolls[id].link = secret
    else
        GetLootRollTimeLeft = function() return secret end
        C_Loot.GetLootRollDuration = nil
    end
    GetActiveLootRollIDs = function() return {} end
    if scenario == "disable" then liveSource:SetEnabled(false) end
    emit("START_LOOT_ROLL", id, 60000)
    if scenario == "disable" then liveSource:SetEnabled(true) end
    advance()
    local unresolved = lookup(liveSource, id)
    assert(not unresolved or #unresolved.rolls == 0, "an uncertain detached START must not retain visible old votes")
    if scenario == "cancel" then
        advance(2)
        emit("CANCEL_LOOT_ROLL", id)
        advance()
    elseif scenario == "expiry" then
        advance(60)
    elseif scenario == "replacement" then
        prompt = popup(id, 1, link, start + 0.6)
    elseif scenario == "expiredHint" then
        clock = start + 60.1
        liveSource:SetEnabled(false)
        prompt = popup(id, 1, link, start + 1.5)
    elseif scenario == "completion" then
        current.winner = current.rollInfos[1]
        emit("LOOT_HISTORY_UPDATE_DROP", 77, 45011)
        advance()
        assert(lookup(liveSource, id), "masked timing must defer completion until the detached item is confirmed")
    end
    GetLootRollTimeLeft, GetActiveLootRollIDs = cleanRemaining, activeIDs
    if scenario ~= "countdown" then C_Loot.GetLootRollDuration = fullDuration end
    if scenario == "item" then rolls[id].link = link end
    if scenario == "expiredHint" then liveSource:SetEnabled(true) end
    advance()
    C_Loot.GetLootRollDuration = fullDuration
    if scenario == "cancel" or scenario == "expiry" then
        assert(not lookup(liveSource, id), "an unresolved detached START must stop on cancel or its original deadline")
    elseif scenario == "replacement" or scenario == "expiredHint" then
        local restarted = expect(liveSource, id)
        assert(restarted.anchor == prompt and restarted.generation ~= generation and #restarted.rolls == 0,
            "a newly readable different countdown must retire the detached generation without transferring its votes")
    elseif scenario == "completion" then
        assert(not lookup(liveSource, id), "a confirmed original detached roll may close with its bound result")
    else
        local resumed = expect(liveSource, id)
        assert(resumed.detached and resumed.generation == generation and #resumed.rolls == 2,
            "an exact detached duplicate must recover when the missing START data becomes readable")
    end
end

for _, scenario in ipairs({"reused countdown", "same countdown", "first anchor"}) do
    reset()
    local id = 65900
    local start = clock
    local slot = scenario ~= "first anchor" and 1 or nil
    popup(id, slot, link)
    local earlier = drop(65901, start, link, {need})
    drops[77] = {earlier}
    local observed = newSource()
    local old = lookup(observed, id)
    if slot then
        assert(old and #old.rolls == 1, "the old anchored occurrence must establish a history binding")
    else
        assert(not old, "an unanchored roll does not draw a card")
        GroupLootContainer.waitingRolls[1] = nil
    end
    advance(0.35)
    local replacementStart = scenario == "reused countdown" and clock or start
    local replacement = popup(id, 1, link, replacementStart)
    emit("START_LOOT_ROLL", id, 60000)
    advance()
    local current = expect(observed, id)
    assert(current.anchor == replacement)
    if scenario == "reused countdown" then
        assert(current.generation ~= old.generation and #current.rolls == 0,
            "an exact forward countdown on a replacement frame cannot inherit the earlier roll")
        local nextDrop = drop(65902, replacementStart, link, {offspec})
        drops[77][2] = nextDrop
        emit("LOOT_HISTORY_UPDATE_DROP", 77, nextDrop.lootListKey)
        advance()
        current = expect(observed, id)
        assert(#current.rolls == 1 and current.rolls[1].name == "Paladin" and not current.ambiguous,
            "the replacement can bind to its own record even when the previous record remains nearby")
    else
        if scenario == "same countdown" then
            assert(current.generation == old.generation and #current.rolls == 0,
                "the first equal countdown on a new frame could still belong to the previous prompt")
            advance(2.1)
            current = expect(observed, id)
        end
        assert((not old or current.generation == old.generation) and #current.rolls == 1
            and current.rolls[1].name == "Mage", "a frame change alone cannot displace the original binding")
    end
end

for _, scenario in ipairs({"remount", "forward refresh", "forward START"}) do
    reset()
    local id = 65910
    local start = clock
    popup(id, 1, link)
    drops[77] = {drop(65911, start, link, {need})}
    local observed = newSource()
    local old = expect(observed, id)
    assert(#old.rolls == 1)
    advance(0.35)
    local nextStart = scenario == "remount" and start or clock
    local replacement = popup(id, 1, link, nextStart)
    local readCountdown = GetLootRollTimeLeft
    GetLootRollTimeLeft = function() return secret end
    for update = 1, 3 do
        advance()
        local masked = expect(observed, id)
        assert(masked.anchor == replacement and #masked.rolls == 0,
            "a newly discovered frame cannot expose old votes while its countdown is masked: " .. update)
    end
    GetLootRollTimeLeft = readCountdown
    if scenario == "forward START" then emit("START_LOOT_ROLL", id, 60000) end
    advance()
    local current = expect(observed, id)
    if scenario == "remount" then
        assert(current.generation == old.generation and #current.rolls == 0,
            "wait for the stale-countdown window even after the first readable result")
        advance(2.1)
        current = expect(observed, id)
        assert(current.generation == old.generation and #current.rolls == 1 and current.rolls[1].name == "Mage",
            "a stable exact countdown can restore the old votes without manufacturing a new generation")
    else
        assert(current.generation ~= old.generation and #current.rolls == 0,
            "a forward countdown must retire the old generation even after several masked reads")
        local nextDrop = drop(65912, nextStart, link, {offspec})
        drops[77][2] = nextDrop
        emit("LOOT_HISTORY_UPDATE_DROP", 77, nextDrop.lootListKey)
        advance()
        current = expect(observed, id)
        assert(#current.rolls == 1 and current.rolls[1].name == "Paladin" and not current.ambiguous)
    end
end

for _, scenario in ipairs({"stale equal", "stale backward", "expired backward"}) do
    reset()
    local id = 65920
    local start = clock
    popup(id, 1, link)
    drops[77] = {drop(65921, start, link, {need})}
    local observed = newSource()
    local old = expect(observed, id)
    assert(#old.rolls == 1)
    advance(0.35)
    -- START can arrive while the old frame and its clean timer are still readable.
    emit("START_LOOT_ROLL", id, 60000)
    local nextStart = clock
    local replacement = popup(id, 1, link, nextStart)
    local readCountdown, reads = GetLootRollTimeLeft, 0
    local staleStart = scenario == "stale equal" and start or start - 0.15
    GetLootRollTimeLeft = function(rollID)
        assert(rollID == id)
        reads = reads + 1
        return (staleStart + 60 - clock) * 1000
    end
    for update = 1, 3 do
        advance()
        local current = expect(observed, id)
        assert(current.anchor == replacement and #current.rolls == 0,
            "a readable stale countdown must not expose old votes: " .. update)
    end
    if scenario == "expired backward" then
        advance(2.1)
        local atExpiry = reads
        advance()
        assert(reads == atExpiry and #expect(observed, id).rolls == 0,
            "expired anchor checks stop polling and keep old votes withheld")
    end
    GetLootRollTimeLeft = readCountdown
    if scenario == "expired backward" then emit("START_LOOT_ROLL", id, 60000) end
    advance()
    local current = expect(observed, id)
    assert(current.generation ~= old.generation and #current.rolls == 0,
        "the fresh forward countdown must retire the stale generation")
    local own = drop(65922, nextStart, link, {offspec})
    drops[77][2] = own
    emit("LOOT_HISTORY_UPDATE_DROP", 77, own.lootListKey)
    advance()
    current = expect(observed, id)
    assert(#current.rolls == 1 and current.rolls[1].name == "Paladin" and not current.ambiguous)
end


for _, scenario in ipairs({"refresh", "START", "second anchor"}) do
    reset()
    local id = 65930
    local start = clock
    popup(id, 1, link)
    local prior = drop(65931, start, link, {need})
    drops[77] = {prior}
    local observed = newSource()
    local old = expect(observed, id)
    assert(#old.rolls == 1)
    advance(0.35)
    emit("START_LOOT_ROLL", id, 60000)
    local nextStart = clock
    local replacement = positionedPopup(id, nextStart)
    local readCountdown = GetLootRollTimeLeft
    GetLootRollTimeLeft = function() return (start + 60 - clock) * 1000 end
    advance()
    local current = expect(observed, id)
    assert(current.anchor == replacement and #current.rolls == 0)

    choiceHooks.RollOnLoot(id, 1)
    if scenario == "second anchor" then
        local later = popup(id, 1, link, nextStart)
        function later:GetLeft() return 540 end
        function later:GetRight() return 750 end
        later.GetTop, later.GetBottom, later.GetEffectiveScale = replacement.GetTop, replacement.GetBottom, replacement.GetEffectiveScale
        advance()
        assert(expect(observed, id).anchor == later)
        GroupLootContainer.rollFrames[1] = nil
        advance()
        GetLootRollTimeLeft = readCountdown
        assert(not lookup(observed, id), "a click on the previous pending anchor cannot retain an unselected new anchor")
    else
        GroupLootContainer.rollFrames[1] = nil
        prior.winner = need
        emit("LOOT_HISTORY_UPDATE_DROP", 77, prior.lootListKey)
        advance()
        current = expect(observed, id)
        assert(current.detached and #current.rolls == 0,
            "an earlier terminal result cannot close a new prompt before its countdown is confirmed")

        emit("START_LOOT_ROLL", id, 60000)
        advance()
        assert(expect(observed, id).detached and #expect(observed, id).rolls == 0,
            "a repeated START must not clear anchor uncertainty using the same stale countdown")

        GetLootRollTimeLeft = readCountdown
        if scenario == "START" then emit("START_LOOT_ROLL", id, 60000) end
        local own = drop(65932, nextStart, link, {offspec})
        drops[77][2] = own
        emit("LOOT_HISTORY_UPDATE_DROP", 77, own.lootListKey)
        advance()
        current = expect(observed, id)
        assert(current.detached and current.detached.left == 300 and current.detached.right == 510
            and current.generation ~= old.generation and #current.rolls == 1 and current.rolls[1].name == "Paladin",
            "confirmed reuse must keep the selection and bounds belonging to the new prompt")
    end
end

do
    reset()
    local prompt = positionedPopup(9091, clock - 15)
    local original = GetLootRollTimeLeft
    GetLootRollTimeLeft = function() return secret end
    local live = newSource()
    assert(not expect(live, 9091).timerEnd)
    GetLootRollTimeLeft = function() return 180001 end
    advance(0.3)
    assert(not expect(live, 9091).timerEnd)
    GetLootRollTimeLeft = original
    advance(0.3)
    local current = expect(live, 9091)
    assert(current.timerEnd == 545 and current.timerDuration == 60, "a late timer must use the actual countdown")
    prompt:Hide()
end
print("Live source timing, attribution, privacy, and lifecycle tests passed")
