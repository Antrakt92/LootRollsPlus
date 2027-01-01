local addonPath = arg[1] or "."
local ns = {}
local wall = 100000
function time() return wall end
function GetTime() return wall end
local clock = 500
local secret = {}
function issecretvalue(v) return v == secret end
local link = "|cnIQ3:|Hitem:42:0|h[Test]|h|r"
local otherLink = "|cff0070dd|Hitem:43:0|h[Other]|h|r"
local row = {}
local notices = {}
local removed = {}
local replacements = {}
local oldEntry
local function new(groups)
    row, notices, removed, replacements = {}, {}, {}, {}
    return ns.NewCapture({
        groups = groups,
        onDrop = function(drop, isNew, skipInspection)
            if isNew then row[#row + 1] = drop end
            notices[#notices + 1] = { entry = drop, new = isNew, skipInspection = skipInspection }
        end,
        onRemove = function(drop, replacement)
            for i, entry in ipairs(row) do
                if entry == drop then table.remove(row, i) break end
            end
            removed[#removed + 1] = drop
            replacements[drop] = replacement and { entry = replacement, winnerValue = replacement.winnerValue }
        end,
        getExisting = function(e, k, t, value)
            if oldEntry and e == oldEntry.encounterID and k == oldEntry.lootListKey then
                if t == nil and value == oldEntry.link then return nil, nil, oldEntry.startTime end
                if t ~= oldEntry.startTime then return end
                if value == nil then return nil, true end
                if value == oldEntry.link then return oldEntry end
            end
        end,
    })
end

local drops = {}
local function setDrops(...)
    drops = { ... }
end
Enum = { EncounterLootDropRollState = {
    NeedMainSpec = 0, NeedOffSpec = 1, Transmog = 2, Greed = 3, NoRoll = 4, Pass = 5,
} }
C_LootHistory = {
    GetLootHistoryTime = function() return clock end,
    GetAllEncounterInfos = function() return { { encounterID = 7 } } end,
    GetInfoForEncounter = function(k)
        assert(k == 7)
        return { encounterName = "Named encounter" }
    end,
    GetSortedDropsForEncounter = function(k)
        assert(k == 7)
        return drops
    end,
    GetSortedInfoForDrop = function(e, k)
        assert(e == 7)
        for _, drop in ipairs(drops) do
            if drop.lootListKey == k then return drop end
        end
    end,
}
local function drop(key, start, rolls, winner)
    return { lootListKey = key, itemHyperlink = link, startTime = start, rollInfos = rolls or {},
        winner = winner, allPassed = false }
end
local function roll(name, class, state, value)
    return { playerName = name, playerClass = class, state = state, roll = value }
end

local timer = {}
C_Timer = { After = function(delay, callback) timer[#timer + 1] = { wall + delay, callback } end }
local function advance(seconds)
    clock, wall = clock + seconds, wall + seconds
    for i = #timer, 1, -1 do
        local pending = timer[i]
        if wall >= pending[1] then
            table.remove(timer, i)
            pending[2]()
        end
    end
end
local links = {}
function GetLootRollItemLink(rollID) return links[rollID] end
local roster = {
    player = { "Myself", "", "WARRIOR", 45, "Player-Self" },
    party1 = { "Somebody", "Realm", "PALADIN", 50, "Player-Member" },
    party2 = { "Priest", "", "PRIEST", 30, "Player-Priest" },
}
function GetNumGroupMembers() return 3 end
function IsInRaid() return false end
function UnitName(unit)
    if roster[unit] then return roster[unit][1], roster[unit][2] end
end
function UnitNameUnmodified(unit)
    if roster[unit] then return roster[unit][1], roster[unit][2] end
end
function UnitClass(unit)
    if roster[unit] then return roster[unit][3], roster[unit][3] end
end
function UnitLevel(unit) return roster[unit] and roster[unit][4] end
function UnitGUID(unit) return roster[unit] and roster[unit][5] end
LOOT_ROLL_NEED = "|HlootHistory:%d|h[Loot]|h: %s need %s"
LOOT_ROLL_NEED_SELF = "You need %s"
LOOT_ROLL_GREED = "%2$s greed by %1$s"
LOOT_ROLL_ROLLED_GREED = "Greed %d on %s by %s"
LOOT_ROLL_WON = "%s won %s"
LOOT_ROLL_YOU_WON = "You won %s"
LOOT_ROLL_WON_NO_SPAM_GREED = "|HlootHistory:%d|h[Loot]|h: %s (Greed %d) won: %s"
LOOT_ROLL_ALL_PASSED = "Everyone passed %s"
YOU = "You"

assert(loadfile(addonPath .. "/API.lua"))("LootRollsPlus", ns)
assert(loadfile(addonPath .. "/LootLink.lua"))("LootRollsPlus", ns)
assert(loadfile(addonPath .. "/Capture.lua"))("LootRollsPlus", ns)
local function emitDrop(engine, key)
    engine:HandleEvent("LOOT_HISTORY_UPDATE_DROP", 7, key)
end

local preexisting = drop(1, 498)
setDrops(preexisting)
local engine = new()
engine:Start()
emitDrop(engine, 1)
assert(#row == 0, "bootstrap and updates must skip preexisting records")

advance(5)
local needs = roll("Somebody", "PALADIN", 0)
needs.playerGUID = "Player-Member"
local left = drop(2, clock - 1, { needs, roll("Priest", "PRIEST", 4), roll("Masked", "MAGE", secret) })
local right = drop(3, clock - 1, { roll("Priest", "PRIEST", 3) })
setDrops(preexisting, left, right)
emitDrop(engine, 2)
emitDrop(engine, 3)
assert(#row == 2 and row[1].t == wall - 1)
assert(row[1].lootListKey ~= row[2].lootListKey and row[1].link == row[2].link)
assert(row[1].sourceName == "Named encounter" and #row[1].rolls == 2)
assert(row[1].rolls[1].type == "need" and row[1].rolls[1].level == 50
    and row[1].rolls[1].playerGUID == nil)
assert(row[1].rolls[2].type == "undecided" and row[2].rolls[1].type == "greed")
local n = #notices
emitDrop(engine, 2)
assert(#notices == n, "repeat snapshots should not refresh unchanged rows")

roster.party1[4] = 51
left.winner = roll("Somebody", "PALADIN", 1, 96)
left.rollInfos[1] = left.winner
emitDrop(engine, 2)
assert(#row == 2 and row[1].winnerValue == 96 and row[1].winnerClass == "PALADIN")
assert(row[1].winnerType == "need" and row[1].done and row[1].rolls[1].level == 50)
assert(not row[2].done)
right.rollInfos = secret
right.allPassed = true
engine:HandleEvent("LOOT_HISTORY_UPDATE_ENCOUNTER", 7)
assert(row[2].allpassed and row[2].done and #row[2].rolls == 1)
right.winner = {playerName = secret, playerGUID = secret}
emitDrop(engine, right.lootListKey)
assert(row[2].allpassed and not row[2].winner, "a masked winner table must not revive an earlier Need")
right.allPassed = secret
emitDrop(engine, right.lootListKey)
assert(row[2].allpassed, "a masked result cannot revoke an earlier all-pass")
right.allPassed = true
right.winner = nil
emitDrop(engine, secret)
emitDrop(engine, 0/0)

local pending = drop(4, clock)
setDrops(preexisting, left, right, pending)
emitDrop(engine, 4)
setDrops()
engine:HandleEvent("LOOT_HISTORY_CLEAR_HISTORY")
assert(row[3].closed and not row[3].done)
setDrops(drop(4, clock, { roll("Priest", "PRIEST", 5) }))
emitDrop(engine, 4)
assert(#row == 4)
engine:Reset()
emitDrop(engine, 4)
assert(#row == 4, "already existing client history is not added after clearing")

oldEntry = row[1]
setDrops(left)
left.winner = roll("Somebody", "PALADIN", 1, 97)
engine = new()
engine:Start()
assert(#row == 0 and #notices == 1 and notices[1].entry == oldEntry and oldEntry.winnerValue == 97)
oldEntry = nil

do
    for _, hidden in ipairs({"link", "start", "list", "clock"}) do
        setDrops()
        local capture = new()
        capture:Start()
        local vote = roll("Somebody", "PALADIN", 0, 94)
        local result = drop(401, clock, {vote}, vote)
        setDrops(result)
        emitDrop(capture, 401)
        assert(#row == 1)
        row = {}
        local readClock = C_LootHistory.GetLootHistoryTime
        if hidden == "link" then result.itemHyperlink = secret
        elseif hidden == "start" then result.startTime = secret
        else setDrops() end
        if hidden == "clock" then
            advance(30)
            C_LootHistory.GetLootHistoryTime = function() return secret end
        end
        capture:Reset()
        C_LootHistory.GetLootHistoryTime = readClock
        if hidden == "start" then result.startTime = clock end
        result.itemHyperlink = link
        setDrops(result)
        emitDrop(capture, 401)
        assert(#row == 0, "a temporarily missing " .. hidden .. " must not revive a cleared roll")
        advance(1)
        result.startTime = clock
        emitDrop(capture, 401)
        assert(#row == 1 and row[1].t == wall, "a later roll can reuse the cleared key")
    end
end

for _, route in ipairs({"missing", "start", "encounter", "future"}) do
    setDrops()
    local capture = new()
    capture:Start()
    local old = drop(403, clock)
    setDrops(old)
    emitDrop(capture, 403)
    setDrops()
    capture:Reset()
    row = {}
    advance(2)
    local fresh = drop(403, secret)
    fresh.itemHyperlink = otherLink
    if route ~= "missing" then setDrops(fresh) end
    if route == "encounter" then capture:HandleEvent("LOOT_HISTORY_UPDATE_ENCOUNTER", 7)
    else emitDrop(capture, 403) end
    fresh.startTime = route == "future" and clock + 1 or clock
    setDrops(old)
    advance(0.5)
    assert(#row == 0)
    setDrops(fresh)
    advance(0.5)
    if route == "future" then
        assert(#row == 0, "a retry cannot authorize a generation that did not yet exist")
    else
        assert(#row == 1 and row[1].link == otherLink, "recover a new roll after clearing via " .. route)
    end
end

do
    local readRows = C_LootHistory.GetSortedDropsForEncounter
    local winner = roll("Priest", "PRIEST", 3, 92)
    local saved = drop(2702, clock - 1, {winner}, winner)
    C_LootHistory.GetSortedDropsForEncounter = function(encounter)
        if encounter == 0 then return {saved, drop(2703, clock - 1, {winner}, winner)} end
        return readRows(encounter)
    end
    oldEntry = { encounterID = 0, lootListKey = saved.lootListKey, startTime = saved.startTime, link = link,
        rolls = {{ name = "Priest", class = "PRIEST", type = "greed" }} }
    setDrops()
    engine = new()
    engine:Start()
    assert(oldEntry.winnerValue == 92 and #notices == 1 and notices[1].skipInspection and #row == 0,
        "baseline must restore saved encounter-zero rolls without importing unrelated history")
    C_LootHistory.GetSortedDropsForEncounter = readRows
    oldEntry = nil
end

for _, result in ipairs({"recovered", "recycled", "fresh update", "cancelled"}) do
    local winner = roll("Priest", "PRIEST", 3, secret)
    winner.playerGUID = "Player-Priest"
    local saved = drop(2700, clock - 1, {winner}, winner)
    oldEntry = { encounterID = 7, lootListKey = saved.lootListKey, startTime = saved.startTime, link = link,
        rolls = {{ name = "Priest", class = "PRIEST", type = "greed" }} }
    local untracked = drop(2701, clock - 1, {winner}, winner)
    setDrops(saved, untracked)
    engine = new()
    engine:Start()
    assert(oldEntry.done and not oldEntry.winnerValue and #notices == 1 and notices[1].skipInspection)
    if result == "fresh update" then
        emitDrop(engine, saved.lootListKey)
    elseif result == "cancelled" then
        engine:CancelPendingReads()
    elseif result == "recycled" then
        setDrops(drop(saved.lootListKey, clock, {winner}, winner), untracked)
    end
    winner.roll = 92
    advance(0.5)
    assert(#row == 0, "a baseline retry must never add an untracked or recycled drop")
    if result == "recovered" or result == "fresh update" then
        assert(oldEntry.winnerValue == 92 and #notices == 2, "reload must recover a temporarily masked result")
        assert(notices[2].skipInspection == (result == "recovered"),
            "only a fresh event may resume automatic inspection")
    else
        assert(not oldEntry.winnerValue and #notices == 1, "an obsolete baseline retry must not update history")
    end
    oldEntry = nil
end

for _, result in ipairs({"same choice", "changed choice"}) do
    local vote = roll("Priest", "PRIEST", 0, secret)
    vote.playerGUID = "Player-Priest"
    local saved = drop(2702, clock - 1, {vote})
    oldEntry = { encounterID = 7, lootListKey = saved.lootListKey, startTime = saved.startTime, link = link,
        rolls = {{ name = "Priest", class = "PRIEST", type = "need", value = 92 }} }
    setDrops(saved)
    engine = new()
    engine:Start()
    assert(oldEntry.rolls[1].value == 92, "a masked reload snapshot must retain the saved pending vote")
    if result == "same choice" then
        vote.roll = 97
        advance(0.5)
        assert(oldEntry.rolls[1].value == 97 and notices[#notices].skipInspection)
    else
        vote.state, vote.roll = 3, 83
        emitDrop(engine, saved.lootListKey)
        assert(oldEntry.rolls[1].type == "greed" and oldEntry.rolls[1].value == 83)
        assert(not notices[#notices].skipInspection, "restored pending rolls must accept inspections after a live update")
    end
    assert(#row == 0, "updates must stay on the original saved drop")
    oldEntry = nil
end

for _, result in ipairs({"same start", "stale first", "recycled key", "no archive"}) do
    local readDrop, reads = C_LootHistory.GetSortedInfoForDrop, 0
    local winner = roll("Priest", "PRIEST", 3, 92)
    local saved = drop(2703, clock - 1, {winner}, winner)
    local archive = { encounterID = 7, lootListKey = saved.lootListKey, startTime = saved.startTime, link = link, rolls = {} }
    if result ~= "no archive" then oldEntry = archive end
    function C_LootHistory.GetSortedInfoForDrop(encounter, key)
        if key == saved.lootListKey then reads = reads + 1 end
        return readDrop(encounter, key)
    end
    saved.itemHyperlink = secret
    setDrops(saved)
    engine = new()
    engine:Start()
    assert(#notices == 0)
    saved.itemHyperlink = link
    if result == "stale first" then
        setDrops(drop(saved.lootListKey, saved.startTime - 1, {winner}, winner))
        advance(0.5)
        assert(#notices == 0, "an older generation must not take the masked drop's place")
        setDrops(saved)
    elseif result == "recycled key" then
        setDrops(drop(saved.lootListKey, clock, {winner}, winner))
    end
    advance(0.5)
    assert(#row == 0, "a metadata retry during reload must never import unrelated drops")
    if result == "no archive" then
        assert(reads == 0, "no native detail reads are needed without a matching saved row")
    end
    if result == "same start" or result == "stale first" then
        assert(archive.winnerValue == 92 and #notices == 1 and notices[1].skipInspection,
            "reload must recover the saved drop once its link becomes readable")
    else
        assert(not archive.done and #notices == 0)
    end
    C_LootHistory.GetSortedInfoForDrop = readDrop
    oldEntry = nil
end

for _, result in ipairs({"same start", "stale start", "wrong item", "recycled key", "no archive", "both masked"}) do
    local readDrop, reads = C_LootHistory.GetSortedInfoForDrop, 0
    local winner = roll("Priest", "PRIEST", 3, 92)
    local matchingStart = clock - 1
    local saved = drop(2704, secret, {winner}, winner)
    if result == "both masked" then saved.itemHyperlink = secret end
    local archive = { encounterID = 7, lootListKey = saved.lootListKey, startTime = matchingStart, link = link, rolls = {} }
    if result ~= "no archive" then oldEntry = archive end
    function C_LootHistory.GetSortedInfoForDrop(encounter, key)
        if key == saved.lootListKey then reads = reads + 1 end
        return readDrop(encounter, key)
    end
    setDrops(saved)
    engine = new()
    engine:Start()
    assert(#notices == 0)
    if result == "stale start" or result == "wrong item" then
        local unrelated = drop(saved.lootListKey, result == "stale start" and matchingStart - 1 or matchingStart,
            {winner}, winner)
        if result == "wrong item" then unrelated.itemHyperlink = otherLink end
        setDrops(unrelated)
        advance(0.5)
        assert(#notices == 0, "a masked-start retry must require both the archived start and initial item")
    end
    saved.startTime = result == "recycled key" and clock or matchingStart
    saved.itemHyperlink = link
    setDrops(saved)
    advance(0.5)
    assert(#row == 0, "a masked-start retry during reload must never import unrelated drops")
    if result == "no archive" or result == "both masked" then
        assert(reads == 0, "insufficient archive evidence must not schedule a native read")
    end
    if result == "same start" or result == "stale start" or result == "wrong item" then
        assert(archive.winnerValue == 92 and #notices == 1 and notices[1].skipInspection,
            "reload must recover the saved drop once its exact start and link become readable")
    else
        assert(not archive.done and #notices == 0)
    end
    C_LootHistory.GetSortedInfoForDrop = readDrop
    oldEntry = nil
end

local function start(which, itemLink)
    links[which] = itemLink or link
    engine:HandleEvent("START_LOOT_ROLL", which, 10000)
end
local function chat(message)
    engine:HandleEvent("CHAT_MSG_LOOT", message)
end

-- A completed chat roll outlives its short duplicate-message guard. After
-- that guard, only an exact, uniquely timed native match can replace it.
for _, case in ipairs({"same", "near", "two native", "cleared", "early reset", "reused", "expired"}) do
    setDrops()
    engine = new()
    engine:Start()
    local first = clock
    start(1921)
    chat("You need " .. link)
    chat("You won " .. link)
    local old = row[1]
    advance(case == "early reset" and 1 or case == "expired" and 16 or 4)
    if case == "cleared" or case == "early reset" then
        local now = clock
        clock = first
        engine:HandleEvent("LOOT_HISTORY_CLEAR_HISTORY")
        clock = now
    elseif case == "reused" then
        start(1921)
        chat("You need " .. link)
        assert(#row == 2 and row[2].rolls[1].type == "need")
    end
    local vote = roll("Myself", "WARRIOR", 0, 98)
    local result = drop(1922, first + (case == "near" and 1 or 0), {vote}, vote)
    if case == "two native" then setDrops(result, drop(1923, first)) else setDrops(result) end
    emitDrop(engine, 1922)
    if case == "same" or case == "reused" then
        assert(removed[1] == old and replacements[old].entry == row[#row], "late result recorded twice: " .. case)
    else
        assert(#removed == 0 and row[1] == old, "an uncertain match replaced an older roll: " .. case)
    end
end

-- A uniquely timed but still unreadable native result must not replace the
-- only confirmed winner with an empty row, even when its retry window ends.
for _, scenario in ipairs({"hidden", "empty", "no name", "closed", "cleared", "all pass", "competitor"}) do
    setDrops()
    engine = new()
    engine:Start()
    local first = clock
    start(1924)
    if scenario == "all pass" then
        chat("Everyone passed " .. link)
    else
        chat("You need " .. link)
        chat("You won " .. link)
    end
    local settled = row[1]
    advance(4)
    local item = drop(1925, first, secret, secret)
    item.allPassed, item.duration = secret, 10
    if scenario == "empty" then item.rollInfos, item.winner, item.allPassed = {}, nil, false end
    if scenario == "no name" then item.winner = {playerName = secret} end
    setDrops(item)
    emitDrop(engine, 1925)
    for i = 1, 5 do advance(0.5) end
    assert(#row == 1 and row[1] == settled and settled.done and #removed == 0,
        "a late placeholder erased the chat verdict: " .. scenario)
    if scenario == "closed" or scenario == "cleared" then
        if scenario == "cleared" then engine:HandleEvent("LOOT_HISTORY_CLEAR_HISTORY") end
        advance(12)
        assert(#row == 1 and settled.winner == "Myself" and notices[#notices].entry == settled)
    elseif scenario == "competitor" then
        setDrops(item, drop(1926, first))
        emitDrop(engine, 1925)
        assert(#row == 2 and row[1] == settled and row[2].capture == "history" and not row[2].done)
    else
        local vote = roll("Myself", "WARRIOR", 0, 98)
        item.rollInfos, item.winner, item.allPassed = {vote}, vote, false
        if scenario == "all pass" then item.rollInfos, item.winner, item.allPassed = {}, nil, true end
        emitDrop(engine, 1925)
        assert(#row == 1 and row[1].capture == "history" and removed[1] == settled
            and (row[1].winnerValue == 98 or row[1].allpassed), "unmask after retries: " .. scenario)
    end
end

do
    setDrops()
    engine = new()
    engine:Start()
    local first = clock
    start(1927)
    chat("Everyone passed " .. link)
    advance(4)
    local item = drop(1928, first, {})
    item.allPassed = true
    setDrops(item)
    local readList = C_LootHistory.GetSortedDropsForEncounter
    C_LootHistory.GetSortedDropsForEncounter = function() end
    emitDrop(engine, 1928)
    assert(#row == 2)
    C_LootHistory.GetSortedDropsForEncounter = readList
    advance(0.5)
    assert(#row == 1 and row[1].capture == "history" and row[1].allpassed,
        "a late all-pass list must reconcile too")
end

for _, lateFirst in ipairs({true, false}) do
    setDrops()
    engine = new()
    engine:Start()
    local first = clock
    start(1929)
    chat("You need " .. link)
    chat("You won " .. link)
    advance(4)
    local placeholder = drop(1930, first, secret, secret)
    placeholder.allPassed, placeholder.duration = secret, 10
    local function readFirst()
        setDrops(placeholder)
        emitDrop(engine, 1930)
    end
    if not lateFirst then readFirst() end
    start(1931)
    chat("You need " .. link)
    local readList = C_LootHistory.GetSortedDropsForEncounter
    C_LootHistory.GetSortedDropsForEncounter = function() end
    advance(0.5)
    C_LootHistory.GetSortedDropsForEncounter = readList
    if lateFirst then readFirst() end
    local second = row[2]
    assert(second and not second.ambiguous and #second.rolls == 1, "a known past win erased a new Need")
    local winner = roll("Myself", "WARRIOR", 0, 98)
    placeholder.rollInfos, placeholder.winner, placeholder.allPassed = {winner}, winner, false
    readFirst()
    advance(3)
    chat("You won " .. link)
    assert(#row == 2 and second.done and second.winner == "Myself" and second.winnerType == "need")
end

-- The original marker's deadline must not invalidate an exact match that is
-- already being retried. A first observation after expiry stays separate.
for _, route in ipairs({"timer", "drop", "encounter"}) do
    setDrops()
    engine = new()
    engine:Start()
    local first = clock
    start(1932)
    chat("You need " .. link)
    chat("You won " .. link)
    advance(14)
    local item = drop(1933, first, secret, secret)
    item.allPassed = secret
    setDrops(item)
    emitDrop(engine, 1933)
    advance(0.5)
    advance(0.5)
    local winner = roll("Myself", "WARRIOR", 0, 98)
    item.rollInfos, item.winner, item.allPassed = {winner}, winner, false
    if route == "drop" then emitDrop(engine, 1933) end
    if route == "encounter" then engine:HandleEvent("LOOT_HISTORY_UPDATE_ENCOUNTER", 7) end
    advance(0.5)
    assert(#row == 1 and row[1].winnerValue == 98, "an in-flight match expired on " .. route)
end

-- A partial encounter list can expose only a second identical item. A chat
-- award already paired with the first must not be handed to the new drop.
for _, reuse in ipairs({true, false}) do
    setDrops()
    engine = new()
    engine:Start()
    local first = clock
    start(1934)
    chat("You won " .. link)
    local award = row[1]
    advance(0.5)
    local firstDrop = drop(1935, first, secret, secret)
    firstDrop.allPassed = secret
    setDrops(firstDrop)
    emitDrop(engine, 1935)
    advance(0.5)
    local other = roll("Priest", "PRIEST", 0, 96)
    local key = reuse and 1935 or 1936
    setDrops(drop(key, first + 1, {other}, other))
    emitDrop(engine, key)
    assert(#removed == 0 and #row == 2 and row[1] == award and row[2].winner == "Priest",
        "a new drop consumed the chat result paired with the first item")
    advance(18)
    local hero = roll("Myself", "WARRIOR", 0, 97)
    setDrops(drop(1935, first, {hero}, hero))
    emitDrop(engine, 1935)
    if reuse then
        assert(#removed == 0 and #row == 2 and row[1] == award and row[2].winnerValue == 96)
    else
        assert(#removed == 1 and removed[1] == award and #row == 2 and replacements[award].winnerValue == 97)
    end
end

-- A partial list first seen after both starts does not prove which of
-- two near-simultaneous copies earned the chat award.
for _, timing in ipairs({"tie", "late", "hidden", "drift"}) do
    setDrops()
    engine = new()
    engine:Start()
    advance(3)
    local first = clock
    start(1941)
    chat("You won " .. link)
    local award = row[1]
    local now = C_LootHistory.GetLootHistoryTime
    if timing == "late" then advance(3) end
    if timing == "hidden" then C_LootHistory.GetLootHistoryTime = function() return secret end end
    local earlier = drop(1942, first - (timing == "drift" and 1 or 0), secret, secret)
    earlier.allPassed = secret
    setDrops(earlier)
    emitDrop(engine, 1942)
    C_LootHistory.GetLootHistoryTime = now
    assert(#row == 1 and row[1] == award)
    advance(1)
    local other = roll("Priest", "PRIEST", 0, 96)
    local later = drop(1943, first + (timing == "tie" and 0 or 1), {other}, other)
    setDrops(earlier, later)
    earlier.winner, earlier.rollInfos, earlier.allPassed = other, {other}, false
    emitDrop(engine, 1942)
    assert(#removed == 0 and row[1] == award, "an ambiguous native result displaced a chat win: " .. timing)
end

-- Two distinct STARTs for the same item. The first chat award is already
-- paired, but its winner is unreadable until after both timers expire.
for _, route in ipairs({"earlier", "later", "forward", "reverse"}) do
    setDrops()
    engine = new()
    engine:Start()
    local first = clock
    start(1937)
    chat("You won " .. link)
    local one = row[1]
    local older = drop(1938, first, secret, secret)
    older.allPassed = secret
    setDrops(older)
    emitDrop(engine, 1938)
    advance(1)
    start(1939)
    chat("Priest won " .. link)
    local two = row[2]
    assert(two and two.winner == "Priest" and not two.ambiguous)
    local other = roll("Priest", "PRIEST", 0, 96)
    local newer = drop(1940, first + 1, {other}, other)
    setDrops(older, newer)
    if route == "forward" or route == "reverse" then
        if route == "reverse" then setDrops(newer, older) end
        engine:HandleEvent("LOOT_HISTORY_UPDATE_ENCOUNTER", 7)
    else
        if route == "earlier" then emitDrop(engine, 1938) end
        emitDrop(engine, 1940)
    end
    advance(18)
    local hero = roll("Myself", "WARRIOR", 0, 97)
    older.winner, older.rollInfos, older.allPassed = hero, {hero}, false
    emitDrop(engine, 1938)
    assert(#row == 2 and #removed == 2, "duplicate exactly timed items on " .. route .. " update")
    assert(replacements[one].winnerValue == 97 and replacements[two].winnerValue == 96)
end

for _, state in ipairs({4, 5}) do
    setDrops()
    engine = new()
    engine:Start()
    local me = roll("Myself", "WARRIOR", state)
    me.playerGUID, me.isWinner = "Player-Self", true
    local item = drop(1938, clock, {me})
    setDrops(item)
    emitDrop(engine, 1938)
    assert(#row == 1 and not row[1].done and not row[1].winner, "Pass or NoRoll cannot win on a marker alone")
    me.state, me.roll = 0, 98
    emitDrop(engine, 1938)
    assert(#row == 1 and row[1].winner == "Myself" and row[1].winnerValue == 98)
end

for _, state in ipairs({4, 5}) do
    for _, prior in ipairs({"new", "no guid", "winner", "passed"}) do
        setDrops()
        engine = new()
        engine:Start()
        local vote = roll("Myself", "WARRIOR", state)
        local reported = roll("Myself", "WARRIOR", state)
        vote.playerGUID, vote.isWinner = "Player-Self", true
        reported.playerGUID, reported.isWinner = "Player-Self", true
        local item = drop(1939, clock, {vote}, reported)
        setDrops(item)
        if prior == "no guid" then
            vote.playerGUID, reported.playerGUID = nil, nil
        elseif prior ~= "new" then
            local old = roll("Other", "MAGE", 3, 55)
            if prior == "passed" then item.allPassed, item.winner, item.rollInfos = true, nil, {roll("Other", "MAGE", 5)}
            else item.winner, item.rollInfos = old, {old} end
            emitDrop(engine, 1939)
            item.allPassed, item.winner, item.rollInfos = false, reported, {vote}
        end
        emitDrop(engine, 1939)
        local saved = row[1]
        assert(#row == 1 and not saved.wonByPlayer, "a rejected choice credited a personal win")
        if prior == "winner" then
            assert(saved.winner == "Other" and saved.winnerValue == 55 and saved.rolls[1].isWinner)
        else
            assert(not saved.winner and not saved.rolls[1].isWinner and (saved.done == true) == (prior == "passed"),
                "an explicit Pass or NoRoll cannot establish a winner")
        end
        reported.state, reported.roll = 0, 92
        if prior == "passed" then vote.state, vote.roll = 0, 92 end
        advance(0.5)
        assert(#row == 1 and saved.winner == "Myself" and saved.winnerType == "need" and saved.winnerValue == 92,
            "a legitimate correction must win even if the roster still says Pass")
        if prior == "no guid" then
            assert(engine:GetParticipantGUID(saved, "Myself") == nil and saved.rolls[1].isWinner,
                "a rejected choice without a GUID is not evidence that the GUID was masked")
        end
    end
end

for _, outcome in ipairs({"pass", "undecided", "unreadable", "unrelated", "contradiction"}) do
    setDrops()
    engine = new()
    engine:Start()
    local first = clock
    start(1934)
    local passed = outcome == "pass" or outcome == "undecided"
    if passed then chat("Everyone passed " .. link) else chat("You need " .. link) chat("You won " .. link) end
    local settled = row[1]
    advance(4)
    local me = roll("Myself", "WARRIOR", outcome == "undecided" and 4 or 5)
    me.playerGUID, me.isWinner = "Player-Self", true
    local item = drop(1935, first, {me}, me)
    if not passed then
        item.winner, item.allPassed = nil, true
        if outcome == "unreadable" then item.rollInfos = secret end
        if outcome == "unrelated" then item.rollInfos = {roll("Other", "MAGE", 5)} end
    end
    setDrops(item)
    emitDrop(engine, 1935)
    assert(#row == 1 and row[1] == settled, "contradictory chat replacement: " .. outcome)
    if passed then me.state, me.roll = 0, 92 else me.isWinner, item.rollInfos = false, {me} end
    advance(0.5)
    assert(#row == 1 and row[1].capture == "history" and (passed and row[1].winnerValue == 92
        or not passed and row[1].allpassed), "missing verified correction: " .. outcome)
end

for _, masked in ipairs({"size", "raid"}) do
    local getSize, inRaid = GetNumGroupMembers, IsInRaid
    if masked == "size" then GetNumGroupMembers = function() return secret end
    else IsInRaid = function() return secret end end
    setDrops()
    engine = new()
    engine:Start()
    start(4050)
    chat(link .. " greed by Myself")
    assert(not row[1].rolls[1].class, "unknown group " .. masked .. " cannot prove a unique name")
    engine = new()
    engine:Start()
    start(4051)
    chat("You need " .. link)
    assert(row[1].rolls[1].class == "WARRIOR", "a first-person announcement still proves identity")
    GetNumGroupMembers, IsInRaid = getSize, inRaid
end

setDrops()
engine = new()
engine:Start()
chat("Greed 99 on " .. link .. " by Priest")
assert(#row == 0, "chat without START does not create a row")
start(10)
chat("|HlootHistory:1|h[Loot]|h: |Hplayer:Somebody-Realm:1|h[Somebody-Realm]|h need " .. link)
chat(link .. " greed by Priest")
chat("Greed 99 on " .. link .. " by Priest")
chat("Priest won " .. link)
assert(#row == 1 and row[1].done and row[1].rolls[1].name == "Somebody-Realm")
assert(row[1].rolls[1].class == "PALADIN" and row[1].rolls[1].level == 51)
assert(row[1].winnerClass == "PRIEST" and row[1].winnerType == "greed" and row[1].winnerValue == 99)
start(18)
chat("You need " .. link)
assert(row[2].rolls[1].type == "need", "a completed chat roll does not block a new same-item roll")
chat("Everyone passed " .. link)
assert(row[2].allpassed, "an earlier winner cannot be the source of a delayed all-pass result")
engine = new()
engine:Start()
advance(3)

setDrops()
engine = new()
engine:Start()
start(181)
chat(link .. " greed by Priest")
chat("Greed 99 on " .. link .. " by Priest")
chat("Priest won " .. link)
advance(1)
start(182)
chat("You need " .. link)
chat("Greed 99 on " .. link .. " by Priest")
assert(#row[2].rolls == 1, "a repeated old roll score must not be assigned to the next drop")
chat("Priest won " .. link)
assert(not row[2].done, "a repeated old winner must not finish the next drop")
chat("You won " .. link)
assert(row[2].done and row[2].winner == "Myself", "a distinct winner can finish the next drop")

setDrops()
engine = new()
engine:Start()
start(183)
chat("Everyone passed " .. link)
advance(1)
start(184)
chat("Everyone passed " .. link)
assert(not row[2].done, "an indistinguishable all-pass report must not finish the next drop")
advance(2)
chat("Everyone passed " .. link)
assert(row[2].allpassed, "a later all-pass report can finish the next drop")

setDrops()
engine = new()
engine:Start()
start(185)
chat("|HlootHistory:7|h[Loot]|h: Priest (Greed 82) won: " .. link)
advance(1)
start(186)
chat("|HlootHistory:8|h[Loot]|h: Priest (Greed 83) won: " .. link)
assert(row[2].done and row[2].winnerValue == 83, "a different score can distinguish the same winner")

setDrops()
engine = new()
engine:Start()
start(187)
chat("|HlootHistory:7|h[Loot]|h: Priest (Greed 82) won: " .. link)
advance(1)
start(188)
chat("|HlootHistory:8|h[Loot]|h: Priest (Greed 82) won: " .. link)
assert(row[2].done and row[2].winnerValue == 82, "a different chat line is not an exact replay")

setDrops()
engine = new()
engine:Start()
start(11)
chat("You need " .. link)
assert(row[1].rolls[1].name == "Myself")
start(12)
assert(row[1].ambiguous and row[2].ambiguous and #row[1].rolls == 0)
chat("You won " .. link)
assert(not row[1].winner and not row[2].winner)
engine:HandleEvent("CANCEL_LOOT_ROLL", 11)
assert(row[1].closed and not row[2].closed)
chat("Everyone passed " .. link)
assert(not row[2].done)
advance(20)

start(13)
local both = drop(5, clock)
setDrops(both)
emitDrop(engine, 5)
assert(#removed == 1 and removed[1].capture == "chat")
assert(row[#row].capture == "history")
advance(3)
start(14)
chat("You need " .. link)
assert(row[#row].capture == "chat" and row[#row].ambiguous and #row[#row].rolls == 0)

both.winner = roll("Priest", "PRIEST", 3, 77)
emitDrop(engine, 5)
assert(row[#row].capture == "chat" and #removed == 1, "late native winner cannot remove new START")
advance(20)
start(17)
chat("You need " .. link)
assert(row[#row].capture == "chat" and row[#row].rolls[1].type == "need",
    "resolved older native drop does not suppress a new chat roll")
engine:Reset()
advance(3)
setDrops(drop(6, clock))
emitDrop(engine, 6)
start(15)
assert(row[#row].capture == "history", "structured event immediately before START is not duplicated")
start(16, otherLink)
chat("You need " .. otherLink)
engine:HandleEvent("CANCEL_ALL_LOOT_ROLLS")
assert(row[#row].closed)

setDrops()
engine = new()
engine:Start()
start(20)
local distinctColor = link:gsub("^|cnIQ3:", "|cff0070dd")
chat("|HlootHistory:5|h[Loot]|h: |cfff58cba|Hplayer:Somebody-Realm:1|h[Somebody-Realm]|h|r need " .. distinctColor)
assert(row[1].rolls[1] and row[1].rolls[1].class == "PALADIN",
    "player and item color encodings do not change identity")
chat("Somebody-Realm won " .. distinctColor)
assert(row[1].done and row[1].winnerType == "need")
setDrops(drop(7, clock, { roll("Somebody-Realm", "PALADIN", 0, 93) }, roll("Somebody-Realm", "PALADIN", 0, 93)))
emitDrop(engine, 7)
assert(#row == 1 and #removed == 1 and row[1].winnerValue == 93,
    "a structured result arriving after a chat winner replaces the provisional row")

setDrops()
engine = new()
engine:Start()
local timed = drop(9, clock, { roll("Priest", "PRIEST", 0) })
timed.duration = 3
setDrops(timed)
emitDrop(engine, 9)
assert(not row[1].closed)
advance(6)
assert(row[1].closed and not row[1].done and #row[1].rolls == 1,
    "an unresolved native roll closes when its timer elapses")
timed.winner = roll("Priest", "PRIEST", 0, 40)
emitDrop(engine, 9)
assert(row[1].done and not row[1].closed and row[1].winnerValue == 40,
    "native result can still update an expired roll")

setDrops()
engine = new()
engine:Start()
start(23)
links[24] = distinctColor
function GetActiveLootRollIDs() return { 23, 24 } end
chat("You need " .. distinctColor)
assert(row[1].ambiguous and #row[1].rolls == 0, "visible concurrent rolls are ambiguous before START delivery")
GetActiveLootRollIDs = nil

setDrops()
engine = new()
engine:Start()
start(30)
chat("|HlootHistory:7|h[Loot]|h: Priest (Greed 82) won: " .. link)
assert(row[1].winner == "Priest" and row[1].winnerType == "greed" and row[1].winnerValue == 82)
start(31)
chat("You need " .. link)
assert(row[2].rolls[1].type == "need", "a terminal provisional row is not a target or competitor")
local variant = link:gsub("42:0", "42:1")
links[32] = secret
function GetActiveLootRollIDs() return { 31, 32 } end
chat(link .. " greed by Priest")
assert(#row[2].rolls == 1 and not row[2].ambiguous,
    "skip a report while another active roll's item is unreadable")
function GetActiveLootRollIDs() return { 31, secret } end
chat(link .. " greed by Priest")
assert(#row[2].rolls == 1 and not row[2].ambiguous,
    "skip a report while another active roll's ID is unreadable")
function GetActiveLootRollIDs() return secret end
chat(link .. " greed by Priest")
assert(#row[2].rolls == 1 and not row[2].ambiguous, "skip a report while the native ID list is unreadable")
links[32] = variant
function GetActiveLootRollIDs() return { 31, 32 } end
chat(link .. " greed by Priest")
assert(row[2].rolls[2].type == "greed", "distinct serialized item variants remain independent")
GetActiveLootRollIDs = nil

local expired = drop(10, clock - 21, { roll("Priest", "PRIEST", 0) })
expired.duration = 4
oldEntry = { encounterID = 7, lootListKey = 10, startTime = expired.startTime, link = link, rolls = {} }
setDrops(expired)
engine = new()
engine:Start()
assert(#row == 0 and oldEntry.closed and not oldEntry.done, "reload closes expired saved native drops")
oldEntry = nil

setDrops()
engine = new()
engine:Start()
local sameNameA = roll("Mirror", "PALADIN", 0)
sameNameA.playerGUID = "Player-Member"
local sameNameB = roll("Mirror", "PALADIN", 3)
sameNameB.playerGUID = "Player-Other"
local sameNameDrop = drop(11, clock, { sameNameA, sameNameB })
setDrops(sameNameDrop)
emitDrop(engine, 11)
assert(row[1].rolls[1].level == 51 and row[1].rolls[2].level == nil)
sameNameDrop.rollInfos = { sameNameB, sameNameA }
emitDrop(engine, 11)
assert(row[1].rolls[1].level == nil and row[1].rolls[2].level == 51,
    "same rendered player identities never borrow a level when structured GUIDs differ")

assert(ns.GetItemLinkIdentity(link) == ns.GetItemLinkIdentity(distinctColor))
assert(ns.GetItemLinkIdentity(link) ~= ns.GetItemLinkIdentity(variant))
assert(ns.GetItemLinkIdentity(secret) == nil)

do
    local winner = roll("Mirror", "MAGE", 0, 98)
    winner.playerGUID = "Player-Winner"
    local rival = roll("Mirror", "PALADIN", 3, 60)
    rival.playerGUID = nil
    for _, roster in ipairs({{rival, winner}, {winner, rival}, {secret, winner}}) do
        assert(ns.FindWinningLootRoll(roster, "Mirror", "Player-Winner", "MAGE") == winner,
            "a unique exact winner GUID must outrank incomplete roster rows")
    end
    local duplicateGUID = roll("Mirror", "MAGE", 0, 99)
    duplicateGUID.playerGUID = winner.playerGUID
    assert(not ns.FindWinningLootRoll({winner, duplicateGUID, rival}, "Mirror", winner.playerGUID, "MAGE"),
        "duplicate exact GUIDs must not fall through to a weaker name match")
    rival.playerGUID = secret
    assert(not ns.FindWinningLootRoll({rival}, "Mirror", winner.playerGUID, "PALADIN"),
        "a restricted participant GUID cannot satisfy a known winner GUID by name")
end

setDrops()
engine = new()
engine:Start()
local partial = drop(12, clock, {roll("Priest", "PRIEST", 3, 83)}, {playerName = "Priest", roll = secret})
local duplicate = drop(13, clock, {roll("Mirror", "MAGE", 0, 40), roll("Mirror", "PALADIN", 3, 60)},
    {playerName = "Mirror"})
local flag = roll("Somebody", "PALADIN", 0, 95)
flag.isWinner = true
flag.playerGUID = "Player-Member"
local flagged = drop(14, clock, {flag}, {playerName = secret, playerGUID = "Player-Member"})
local conflict = drop(15, clock, {flag}, {playerName = "Somebody", playerGUID = "Player-Other"})
local masked = drop(16, clock, {roll("Priest", "PRIEST", 3, 86), roll(secret, "PALADIN", 0, 96)},
    {playerName = "Priest"})
local flagOnly = drop(17, clock, {flag})
flagOnly.winner = secret
setDrops(partial, duplicate, flagged, conflict, masked, flagOnly)
for key = 12, 17 do emitDrop(engine, key) end
assert(row[1].winnerClass == "PRIEST" and row[1].winnerType == "greed" and row[1].winnerValue == 83)
assert(row[1].rolls[1].isWinner, "the identified native winner must not appear twice in details")
assert(row[2].winner == "Mirror" and not row[2].winnerClass and not row[2].winnerType and not row[2].winnerValue)
assert(row[3].winner == "Somebody" and row[3].winnerClass == "PALADIN"
    and row[3].winnerType == "need" and row[3].winnerValue == 95)
assert(not row[4].winnerClass and not row[4].winnerValue, "a marked roll with a conflicting GUID cannot enrich")
assert(not row[4].rolls[1].isWinner, "a contradictory marker must not label another participant the winner")
assert(not row[5].winnerClass and not row[5].winnerValue, "a hidden participant prevents an exact-name inference")
assert(row[6].done and row[6].winner == "Somebody" and row[6].winnerValue == 95)
flagOnly.winner = {playerGUID = "Player-Member", state = 0, roll = 97}
flagOnly.rollInfos = {}
emitDrop(engine, 17)
assert(row[6].winner == "Somebody" and row[6].winnerValue == 97,
    "an exact in-memory winner GUID can receive a late score even while its name is restricted")
flagOnly.winner = {playerGUID = "Player-Other", playerName = "Somebody"}
emitDrop(engine, 17)
assert(row[6].winner == "Somebody" and not row[6].winnerClass and not row[6].winnerValue,
    "a different player with the same rendered name must not inherit prior winner evidence")
local noClass = roll("Mirror", nil, 3, 81)
noClass.playerGUID = "Player-Member"
local inferredClass = drop(18, clock, {noClass}, noClass)
setDrops(inferredClass)
emitDrop(engine, 18)
assert(row[7].winnerClass == "PALADIN" and row[7].rolls[1].class == "PALADIN")

do
    for _, full in ipairs({"Mage Frost", "Mage-Realm", "Mage. Frost"}) do
        Constants = {CharacterNameSeparatorConsts = {CHARACTERNAME_SURNAME_SEPARATOR = ". "}}
        for _, name in ipairs({full, "Mage"}) do
            setDrops()
            local capture = new()
            capture:Start()
            local voter = roll(name, "MAGE", 0, 89)
            voter.playerGUID = "Player-1"
            local winner = {playerGUID = voter.playerGUID, playerName = name == full and "Mage" or full}
            setDrops(drop(402, clock, {voter}, winner))
            emitDrop(capture, 402)
            assert(row[1].winner == full and row[1].rolls[1].name == full
                and row[1].rolls[1].isWinner and row[1].winnerValue == 89,
                "the same GUID with a short name must still identify the winning roster row")
            assert(capture:GetParticipantGUID(row[1], full) == voter.playerGUID)
            assert(voter.playerName == name, "never rename Blizzard's record")
            assert(not ns.FindWinningLootRoll({voter, voter}, winner.playerName, voter.playerGUID))
            assert(not ns.FindWinningLootRoll({voter}, winner.playerName, "Player-2"))
            assert(not ns.FindWinningLootRoll({voter}, winner.playerName, false))
            assert(not ns.FindWinningLootRoll({voter}, winner.playerName, nil))
            assert(not ns.FindWinningLootRoll({voter}, winner.playerName, voter.playerGUID, "PRIEST"))
            if name == full then
                assert(not ns.FindWinningLootRoll({voter}, "Mage Other", voter.playerGUID))
            end
            local second = roll("Pal", "PALADIN", 3, 22)
            drops[1].rollInfos[2] = second
            emitDrop(capture, 402)
            for _, person in ipairs({winner, voter}) do
                second.state, second.roll, second.playerGUID = 0, 67, "Player-New"
                person.playerGUID = secret
                emitDrop(capture, 402)
                assert(row[1].winner == full and row[1].winnerValue == 89 and row[1].rolls[1].isWinner
                    and row[1].rolls[1].name == full and capture:GetParticipantGUID(row[1], full) == false,
                    "a masked refresh cannot split a confirmed winner or authorize inspection")
                assert(row[1].rolls[2].value == 67 and capture:GetParticipantGUID(row[1], "Pal") == "Player-New",
                    "the same update still replaces another player's vote and GUID together")
                person.playerGUID = "Player-1"
                advance(0.5)
                assert(capture:GetParticipantGUID(row[1], full) == "Player-1")
                local read, calls = C_LootHistory.GetSortedInfoForDrop, 0
                C_LootHistory.GetSortedInfoForDrop = function(encounter, key)
                    if key == 402 then calls = calls + 1 end
                    return read(encounter, key)
                end
                emitDrop(capture, 402)
                advance(0.5)
                C_LootHistory.GetSortedInfoForDrop = read
                assert(calls == 1, "a confirmed full winner clears the temporary short-name restriction")
            end
            drops[1].winner = nil
            emitDrop(capture, 402)
            assert(row[1].rolls[1].name == full and row[1].rolls[1].isWinner
                and capture:GetParticipantGUID(row[1], full) == "Player-1",
                "the matching roster GUID remains evidence when the separate winner briefly vanishes")
            drops[1].winner = winner
            winner.playerName, voter.playerName = "Mage", "Mage"
            emitDrop(capture, 402)
            assert(row[1].winner == full and row[1].rolls[1].name == full,
                "short labels on the same GUID do not overwrite a known surname")
        end
        Constants = nil
    end
end

setDrops()
engine = new()
engine:Start()
local currentSlot = drop(22, clock, { roll("Priest", "PRIEST", 0) })
setDrops(currentSlot)
emitDrop(engine, 22)
local unknownGeneration = drop(22, secret, {flag}, flag)
setDrops(unknownGeneration)
emitDrop(engine, 22)
assert(#row == 1 and not row[1].winner, "a restricted start cannot overwrite a retained same-key result")
advance(1)
unknownGeneration.startTime = clock
emitDrop(engine, 22)
assert(#row == 2 and row[2].winner == "Somebody", "a clean start identifies a recycled key")
assert(row[1].closed, "reusing a history key retires the earlier active row immediately")

setDrops()
engine = new()
engine:Start()
roster.player[2] = "Ember"
roster.party1[2] = "Ashwood"
roster.party2 = { "Somebody", "Stone", "PRIEST", 30, "Player-Other" }
NameUtil = {
    GetUnmodifiedUnitFullName = function(unit)
        local first, surname = UnitNameUnmodified(unit)
        if first and surname and surname ~= "" then return first .. " " .. surname end
        return first
    end,
}
start(41)
chat("|HlootHistory:1|h[Loot]|h: Somebody Ashwood need " .. link)
chat("|HlootHistory:1|h[Loot]|h: Somebody need " .. link)
chat("You need " .. link)
chat("Myself won " .. link)
local fullNames = row[1]
assert(fullNames.rolls[1].name == "Somebody Ashwood" and fullNames.rolls[1].class == "PALADIN"
    and fullNames.rolls[1].level == 51, "Forever's surname separator must be recognized")
assert(fullNames.rolls[2].name == "Somebody" and not fullNames.rolls[2].class,
    "a shared short label cannot inherit a class")
assert(fullNames.rolls[3].name == "Myself Ember" and fullNames.winner == "Myself Ember"
    and fullNames.winnerType == "need" and fullNames.winnerClass == "WARRIOR",
    "self and named announcements should use the same canonical identity")

for _, swap in ipairs({"guid level", "name level", "name read"}) do
    setDrops()
    engine = new()
    engine:Start()
    local voter = roll("Somebody Ashwood", "PALADIN", 0)
    if swap == "guid level" then voter.playerGUID = "Player-Member" end
    local level, readName, original = UnitLevel, UnitNameUnmodified, roster.party1
    local function replace(unit)
        if unit == "party1" then roster.party1 = {"Replacement", "", "PALADIN", 39, "Player-New"} end
    end
    if swap == "name read" then
        UnitNameUnmodified = function(unit)
            local first, surname = readName(unit)
            replace(unit)
            return first, surname
        end
    else
        UnitLevel = function(unit)
            replace(unit)
            return level(unit)
        end
    end
    setDrops(drop(4099, clock, {voter}))
    emitDrop(engine, 4099)
    assert(not row[1].rolls[1].level, "a recycled roster token cannot supply another player's level")
    UnitLevel, UnitNameUnmodified, roster.party1 = level, readName, original
    emitDrop(engine, 4099)
    assert(row[1].rolls[1].level == 51, "a stable roster can supply the missing level")
end

do
    local other = roster.party2
    roster.party2 = {secret, secret, "PRIEST", 30, "Player-Other"}
    setDrops()
    engine = new()
    engine:Start()
    start(4100)
    chat("|HlootHistory:1|h[Loot]|h: Somebody Ashwood need " .. link)
    chat("You need " .. link)
    assert(row[1].rolls[1].name == "Somebody Ashwood" and not row[1].rolls[1].class and not row[1].rolls[1].level,
        "a hidden roster member prevents name-only chat enrichment")
    assert(row[1].rolls[2].name == "Myself Ember" and row[1].rolls[2].class == "WARRIOR",
        "a first-person message retains self metadata when another name is hidden")

    local participant = roll("Somebody Ashwood", "PALADIN", 0)
    setDrops(drop(4101, clock, {participant}))
    emitDrop(engine, 4101)
    assert(row[#row].rolls[1].class == "PALADIN" and not row[#row].rolls[1].level,
        "native class remains authoritative while name-only level is unverified")
    participant.playerGUID = "Player-Member"
    emitDrop(engine, 4101)
    assert(row[#row].rolls[1].level == 51, "an exact GUID identifies its roster member")
    roster.party2 = other
    participant.playerGUID = secret
    emitDrop(engine, 4101)
    assert(not row[#row].rolls[1].level,
        "a restricted GUID must not reuse a level or fall back to a visible matching name")
end

do
    local other = roster.party2
    local readFull = NameUtil.GetUnmodifiedUnitFullName
    roster.party2 = { "Somebody", secret, "PRIEST", 30, "Player-Other" }
    NameUtil.GetUnmodifiedUnitFullName = function(unit)
        if unit == "party2" then return secret end
        return readFull(unit)
    end
    setDrops()
    engine = new()
    engine:Start()
    start(4110)
    chat("|HlootHistory:1|h[Loot]|h: Somebody Ashwood need " .. link)
    assert(row[1].rolls[1].name == "Somebody Ashwood" and not row[1].rolls[1].class,
        "a hidden surname can match another member's readable full name")

    local voter = roll("Somebody Ashwood", "PALADIN", 0)
    setDrops(drop(4111, clock, {voter}))
    emitDrop(engine, 4111)
    assert(row[#row].rolls[1].class == "PALADIN" and not row[#row].rolls[1].level,
        "a competing partial name must not authorize name-only level enrichment")
    voter.playerGUID = "Player-Member"
    emitDrop(engine, 4111)
    assert(row[#row].rolls[1].level == 51, "an exact GUID may still identify the right member")

    roster.party2[1] = "Some"
    setDrops(drop(4112, clock, {roll("Somebody Ashwood", "PALADIN", 0)}))
    emitDrop(engine, 4112)
    assert(row[#row].rolls[1].level == 51, "an unrelated first-name prefix must not block enrichment")
    NameUtil.GetUnmodifiedUnitFullName = readFull
    roster.party2 = other
end

local quickWinner = roll("Somebody Ashwood", "PALADIN", 3, 42)
for _, nativeFirst in ipairs({true, false}) do
    setDrops()
    engine = new()
    engine:Start()
    local records = {}
    for i = 1, 3 do
        local key = 7400 + i
        local current = drop(key, clock)
        records[i] = current
        setDrops(unpack(records))
        if nativeFirst then emitDrop(engine, key) end
        start(key)
        if not nativeFirst then emitDrop(engine, key) end
        current.rollInfos, current.winner = {quickWinner}, quickWinner
        emitDrop(engine, key)
        assert(#row == math.max(1, i - 1) and row[#row].capture == "history",
            "cleared, already matched drop duplicated the next identical roll " .. i)
        if i == 1 then
            row = {}
            engine:Reset()
        end
        advance(1)
    end
end
setDrops()
engine = new()
engine:Start()
setDrops(drop(19, clock, {quickWinner}, quickWinner))
emitDrop(engine, 19)
advance(1)
start(42)
chat("You need " .. link)
assert(#row == 2 and row[1].done and row[2].rolls[1].type == "need",
    "a completed native roll must not suppress the next identical-item START")

setDrops()
engine = new()
engine:Start()
local resolvedImmediately = drop(20, clock, {quickWinner})
setDrops(resolvedImmediately)
emitDrop(engine, 20)
resolvedImmediately.winner = quickWinner
emitDrop(engine, 20)
advance(1)
start(43)
assert(#row == 2 and row[1].done and not row[2].ambiguous,
    "a formerly active native marker cannot suppress START after the roll resolves")

setDrops()
engine = new()
engine:Start()
local delayedPrompt = drop(30, clock)
setDrops(delayedPrompt)
emitDrop(engine, 30)
advance(4)
C_Loot = { GetLootRollDuration = function() return 10000 end }
GetLootRollTimeLeft = function() return 6000 end
start(70)
assert(#row == 1 and row[1].capture == "history", "a delayed START for the same popup must not add an overlapping row")
start(70)
assert(#row == 1, "a repeated START must not recreate a suppressed popup")
delayedPrompt.winner = quickWinner
emitDrop(engine, 30)
assert(#row == 1 and row[1].winnerValue == 42)
GetLootRollTimeLeft = function() return 10000 end
start(71)
assert(#row == 2 and row[2].capture == "chat", "a new identical popup after the winner is still a separate roll")

setDrops()
engine = new()
engine:Start()
local historicalStart = clock
advance(4)
GetLootRollTimeLeft = function() return 6000 end
start(72)
setDrops(drop(31, historicalStart))
emitDrop(engine, 31)
assert(#row == 1 and row[1].capture == "history" and #removed == 1,
    "a delayed provisional row must be replaced when the native record arrives later")
C_Loot, GetLootRollTimeLeft = nil, nil

setDrops()
engine = new()
engine:Start()
local firstCopy = drop(32, clock)
setDrops(firstCopy)
emitDrop(engine, 32)
start(73)
advance(1)
start(74)
assert(#row == 2 and row[2].capture == "chat", "one native record cannot cover two overlapping popups")
local secondCopy = drop(33, clock)
setDrops(firstCopy, secondCopy)
emitDrop(engine, 33)
firstCopy.winner, secondCopy.winner = quickWinner, roll("Priest", "PRIEST", 3, 69)
emitDrop(engine, 32)
emitDrop(engine, 33)
assert(#row == 2 and row[1].winnerValue == 42 and row[2].winnerValue == 69,
    "each identical drop retains its own native result")

setDrops()
engine = new()
engine:Start()
local firstStart = clock
start(75)
advance(4)
local secondStart = clock
start(76)
assert(row[1].ambiguous and row[2].ambiguous, "chat alone cannot disambiguate the overlapping item")
local firstChat, secondChat = row[1], row[2]
setDrops(drop(34, firstStart, { quickWinner }, quickWinner), drop(35, secondStart, { quickWinner }, quickWinner))
emitDrop(engine, 34)
emitDrop(engine, 35)
assert(#row == 2 and #removed == 2 and replacements[firstChat].entry == row[1]
    and replacements[secondChat].entry == row[2] and replacements[firstChat].winnerValue == 42,
    "distinct starts can reconcile both provisional rows with populated native results")

setDrops()
engine = new()
engine:Start()
start(77)
setDrops(drop(36, clock, { quickWinner }, quickWinner), drop(37, clock, { quickWinner }, quickWinner))
emitDrop(engine, 36)
emitDrop(engine, 37)
assert(#removed == 0, "a provisional row cannot be linked arbitrarily to either of two simultaneous native drops")

setDrops()
engine = new()
engine:Start()
start(81)
setDrops(drop(38, clock, { quickWinner }, quickWinner), drop(39, secret))
emitDrop(engine, 38)
assert(#removed == 0, "a hidden start time cannot rule out a competing native drop")

setDrops()
engine = new()
engine:Start()
local resolvedStart = clock
start(82)
chat("You won " .. link)
advance(1)
start(83)
setDrops(drop(40, resolvedStart, { quickWinner }, quickWinner))
emitDrop(engine, 40)
assert(row[1].done and not row[1].ambiguous,
    "uncertain native attribution must not erase a completed chat winner")

setDrops()
engine = new()
engine:Start()
start(78)
engine:HandleEvent("CANCEL_LOOT_ROLL", 78)
advance(3)
start(79)
chat("You need " .. link)
chat("You won " .. link)
assert(row[1].closed and not row[1].done and row[2].done and row[2].winnerType == "need",
    "a closed popup must not shadow a new roll for the same item")

setDrops()
engine = new()
engine:Start()
start(80)
engine:HandleEvent("CANCEL_LOOT_ROLL", 80)
chat("You won " .. link)
assert(row[1].done and not row[1].closed, "a lone closed popup can still receive its late winner message")

for _, cancelEvent in ipairs({"CANCEL_LOOT_ROLL", "CANCEL_ALL_LOOT_ROLLS"}) do
    setDrops()
    engine = new()
    engine:Start()
    start(30001)
    start(30001)
    assert(#row == 1, "a duplicate start for an active popup must stay deduplicated")
    engine:HandleEvent(cancelEvent, 30001)
    assert(row[1].closed)
    start(30001)
    assert(#row == 2 and not row[2].ambiguous, cancelEvent .. " must release the popup ID for the same item")
    chat("You need " .. link)
    chat("You won " .. link)
    assert(row[1].closed and not row[1].done and row[2].done and row[2].winnerType == "need")
end

setDrops()
engine = new()
engine:Start()
start(84)
engine:HandleEvent("CANCEL_LOOT_ROLL", 84)
start(84, otherLink)
assert(#row == 2 and row[1].closed and row[2].link == otherLink,
    "a canceled fallback roll must not suppress a new item using the same popup ID")
chat("You need " .. otherLink)
chat("You won " .. link)
assert(row[1].done and not row[2].done, "a late result for the first item must stay with that item")
advance(3)
chat("You won " .. otherLink)
assert(row[2].done and row[2].winnerType == "need", "old cleanup must not clear the replacement popup")

do
    local third = "|cff0070dd|Hitem:44:0|h[Third]|h|r"
    setDrops()
    engine = new()
    engine:Start()
    local originalStart = clock
    start(984)
    engine:HandleEvent("CANCEL_LOOT_ROLL", 984)
    start(984, otherLink)
    chat("You won " .. otherLink)
    setDrops(drop(98, originalStart, {quickWinner}, quickWinner))
    emitDrop(engine, 98)
    start(984, third)
    assert(#row == 3 and row[3].link == third, "late native reconciliation must not reserve the recycled popup ID")

    setDrops()
    engine = new()
    engine:Start()
    start(985)
    setDrops(drop(99, clock, {quickWinner}, quickWinner))
    emitDrop(engine, 99)
    assert(#row == 1 and row[1].capture == "history")
    start(985, otherLink)
    assert(#row == 2 and row[2].link == otherLink, "a different item must supersede a native reservation")

    setDrops()
    engine = new()
    engine:Start()
    start(986)
    engine:HandleEvent("CANCEL_LOOT_ROLL", 986)
    start(986, otherLink)
    local newer = drop(101, clock, {quickWinner}, quickWinner)
    newer.itemHyperlink = otherLink
    setDrops(newer)
    emitDrop(engine, 101)
    assert(#row == 2 and row[2].capture == "history")
    setDrops(drop(102, clock, {quickWinner}, quickWinner), newer)
    emitDrop(engine, 102)
    start(986, otherLink)
    assert(#row == 2, "an older native roll must not overwrite the reservation of the current item")

    setDrops()
    engine = new()
    engine:Start()
    start(987)
    start(987, otherLink)
    assert(#row == 2 and row[1].closed and row[2].link == otherLink,
        "a readable replacement START must close the old item even before cancellation is reported")
    chat("You won " .. link)
    assert(row[1].done and not row[2].done, "the old result must stay separated from the active replacement")
    chat("You need " .. otherLink)
    chat("You won " .. otherLink)
    assert(row[2].done and row[2].winnerType == "need")
end

setDrops()
engine = new()
engine:Start()
start(84)
chat("You need " .. link)
engine:HandleEvent("CANCEL_LOOT_ROLL", 84)
advance(1)
start(85)
chat("You won " .. link)
assert(not row[2].done, "a late unkeyed winner must not complete the new popup")
advance(2)
chat("You need " .. link)
chat("You won " .. link)
assert(row[2].done and row[2].winnerType == "need", "the old popup stops blocking results after a short grace")

setDrops()
engine = new()
engine:Start()
start(86)
chat(link .. " greed by Priest")
engine:HandleEvent("CANCEL_LOOT_ROLL", 86)
advance(1)
start(87)
chat("You need " .. link)
chat("You won " .. link)
assert(row[2].done and row[2].winnerType == "need", "a new vote with distinct ownership can settle during the grace")

setDrops()
engine = new()
engine:Start()
start(89)
engine:HandleEvent("CANCEL_LOOT_ROLL", 89)
advance(1)
start(90)
chat("Greed 99 on " .. link .. " by Priest")
chat("Priest won " .. link)
assert(#row[2].rolls == 0 and not row[2].done,
    "a trailing score and winner cannot establish ownership for the newer identical popup")
advance(2)
chat("Greed 95 on " .. link .. " by Priest")
chat("Priest won " .. link)
assert(row[2].winnerValue == 95, "numbered votes remain available when the grace expires")

setDrops()
engine = new()
engine:Start()
start(91)
chat("You need " .. link)
engine:HandleEvent("CANCEL_LOOT_ROLL", 91)
advance(1)
start(92)
chat(link .. " greed by Myself")
chat("Greed 97 on " .. link .. " by Myself")
chat("|HlootHistory:7|h[Loot]|h: Myself (Greed 97) won: " .. link)
assert(row[2].winnerType == "greed" and row[2].winnerValue == 97,
    "an earlier matching choice and distinct predecessor keep a proven score usable during the grace")

setDrops()
engine = new()
engine:Start()
start(93)
local previousVote = roll("Priest", "PRIEST", 3, 86)
previousVote.playerGUID = "Player-Priest"
local previousNative = drop(243, clock, {previousVote})
previousNative.duration = 60
setDrops(previousNative)
emitDrop(engine, 243)
assert(#row == 1 and row[1].capture == "history" and #removed == 1)
previousNative.winner = previousVote
emitDrop(engine, 243)
engine:HandleEvent("CANCEL_LOOT_ROLL", 93)
advance(1)
start(94)
chat("Greed 86 on " .. link .. " by Priest")
chat("Priest won " .. link)
assert(not row[2].winner and #row[2].rolls == 0,
    "a completed native predecessor still competes after its provisional row was removed")
local nextVote = roll("Another", "ROGUE", 0, 92)
local nextNative = drop(244, clock, {nextVote}, nextVote)
setDrops(previousNative, nextNative)
emitDrop(engine, 244)
assert(#row == 2 and row[1].winner == "Priest" and row[2].winner == "Another",
    "a uniquely matched native result can still resolve the newer drop during the grace")
advance(2)
emitDrop(engine, 243)
emitDrop(engine, 244)
advance(1)
start(95)
chat("Greed 86 on " .. link .. " by Priest")
chat("Priest won " .. link)
assert(row[3].winner == "Priest" and row[3].winnerValue == 86,
    "replaying a terminal native snapshot does not extend the grace into an unrelated later roll")

setDrops()
engine = new()
engine:Start()
local cleanClock = C_LootHistory.GetLootHistoryTime
C_LootHistory.GetLootHistoryTime = function() return secret end
start(88)
local clockRecovery = drop(41, clock)
setDrops(clockRecovery)
emitDrop(engine, 41)
assert(#row == 2 and #removed == 0, "a restricted clock cannot prove that two rows represent the same drop")
advance(1)
C_LootHistory.GetLootHistoryTime = cleanClock
clockRecovery.winner = quickWinner
emitDrop(engine, 41)
assert(#row == 1 and #removed == 1 and row[1].winnerValue == 42,
    "the native winner can reconcile the provisional row once the clock recovers")

setDrops()
engine = new()
engine:Start()
local known = roll("Unique", "MAGE", 0)
known.playerGUID = "Player-Known"
local otherParticipant = roll("Other Person", "PRIEST", 3)
otherParticipant.playerGUID = "Player-Other-Native"
local bound = drop(21, clock, {known, otherParticipant})
setDrops(bound)
emitDrop(engine, 21)
local remembered = row[1]
assert(engine:GetParticipantGUID(remembered, "Unique") == "Player-Known")
assert(engine:GetParticipantGUID(remembered, "Other Person") == "Player-Other-Native")
assert(not remembered.playerGUID and not remembered.rolls[1].playerGUID)
assert(not engine:GetParticipantGUID(remembered, secret))
assert(not engine:GetParticipantGUID({}, "Unique"))
bound.rollInfos = secret
emitDrop(engine, 21)
assert(engine:GetParticipantGUID(remembered, "Unique") == false, "restricted roll arrays must block name-only fallback")
bound.rollInfos = {known, otherParticipant}

otherParticipant.playerName = "Unique"
emitDrop(engine, 21)
assert(engine:GetParticipantGUID(remembered, "Unique") == false, "duplicate names must block name-only fallback")
otherParticipant.playerName = "Other Person"
known.playerGUID = secret
emitDrop(engine, 21)
assert(engine:GetParticipantGUID(remembered, "Unique") == false, "a restricted binding must block name-only fallback")
assert(engine:GetParticipantGUID(remembered, "Other Person") == "Player-Other-Native")

bound.rollInfos = {otherParticipant}
bound.winner = known
known.playerGUID = "Player-Known"
emitDrop(engine, 21)
assert(engine:GetParticipantGUID(remembered, "Unique") == "Player-Known",
    "an authoritative winner with a unique name can be identified even when omitted from participants")
bound.winner = { playerName = "Unique", playerGUID = secret }
emitDrop(engine, 21)
assert(engine:GetParticipantGUID(remembered, "Unique") == false,
    "a winner's restricted GUID must not authorize an inspection by name when the participant array omits them")
bound.rollInfos = {known, otherParticipant}
emitDrop(engine, 21)
assert(engine:GetParticipantGUID(remembered, "Unique") == false,
    "an unmarked same-name participant cannot bypass a winner's restricted GUID")
bound.winner = nil
emitDrop(engine, 21)
assert(engine:GetParticipantGUID(remembered, "Unique") == false,
    "an update that omits the winner cannot restore a restricted binding")
bound.winner = known
emitDrop(engine, 21)
assert(engine:GetParticipantGUID(remembered, "Unique") == "Player-Known",
    "a clean authoritative winner update can restore the participant binding")
otherParticipant.playerName = secret
emitDrop(engine, 21)
assert(not engine:GetParticipantGUID(remembered, "Unique"), "a hidden participant cannot establish unique name ownership")
otherParticipant.playerName = "Other Person"
emitDrop(engine, 21)
assert(engine:GetParticipantGUID(remembered, "Unique") == "Player-Known")
engine:Reset()
assert(not engine:GetParticipantGUID(remembered, "Unique"), "fresh state must not retain old bindings")

setDrops()
engine = new()
engine:Start()
local scored = roll("Visible", "MAGE", 0, 83)
scored.playerGUID = "Player-Visible"
local scoredDrop = drop(42, clock, {scored})
setDrops(scoredDrop)
emitDrop(engine, 42)
local current = roll("Visible", "MAGE", 0, secret)
current.playerGUID = "Player-Visible"
scoredDrop.rollInfos = {current, secret}
emitDrop(engine, 42)
assert(row[1].rolls[1].value == 83, "retain the exact known score while it is unreadable")
current.roll = 89
emitDrop(engine, 42)
assert(row[1].rolls[1].value == 89)
current.state, current.roll = 1, nil
emitDrop(engine, 42)
assert(row[1].rolls[1].value == nil, "another native Need type cannot inherit a score")
current.roll = 92
emitDrop(engine, 42)
current.playerGUID, current.roll = "Player-Replacement", nil
emitDrop(engine, 42)
assert(row[1].rolls[1].value == nil, "the same rendered name cannot inherit another GUID's score")
current.playerGUID = "Player-Visible"
local conflicting = roll("Other", "MAGE", 1, nil)
conflicting.playerGUID = current.playerGUID
scoredDrop.rollInfos = {current, conflicting}
emitDrop(engine, 42)
assert(row[1].rolls[1].value == nil and row[1].rolls[2].value == nil,
    "a duplicated GUID cannot inherit a cached score")

setDrops()
engine = new()
engine:Start()
local finishedVote = roll("Confirmed", "MAGE", 0, 86)
finishedVote.playerGUID = "Player-Confirmed"
local finishedDrop = drop(43, clock, {finishedVote})
setDrops(finishedDrop)
emitDrop(engine, 43)
finishedVote.roll = secret
finishedDrop.winner = {playerName = "Confirmed", playerClass = "MAGE", playerGUID = "Player-Confirmed", state = 0}
emitDrop(engine, 43)
assert(row[1].winnerValue == 86 and row[1].rolls[1].value == 86,
    "the confirmed winner uses the earlier score for the same GUID and native state")

setDrops()
engine = new()
engine:Start()
finishedVote.roll = 87
finishedDrop = drop(44, clock, {finishedVote})
setDrops(finishedDrop)
emitDrop(engine, 44)
finishedVote.roll = secret
finishedDrop.winner = {playerName = "Confirmed", playerClass = "MAGE", playerGUID = "Player-Confirmed", state = 1}
emitDrop(engine, 44)
assert(row[1].done and not row[1].winnerValue, "a different terminal native state cannot borrow an old score")

local function knownWinner(key)
    setDrops()
    engine = new()
    engine:Start()
    local vote = roll("Confirmed", "MAGE", 0, 86)
    vote.playerGUID = "Player-Confirmed"
    local tracked = drop(key, clock, {vote}, vote)
    setDrops(tracked)
    emitDrop(engine, key)
    assert(row[1].winnerType == "need" and row[1].winnerValue == 86)
    return vote
end

for _, hidden in ipairs({false, true}) do
    knownWinner(49)
    local current = drops[1]
    current.rollInfos = {}
    current.winner = roll("Replacement", "PRIEST", 3, 61)
    if hidden then current.winner.playerGUID = secret end
    emitDrop(engine, 49)
    assert(row[1].winner == "Replacement" and row[1].winnerValue == 61)
    current.winner = {playerGUID = "Player-Confirmed", state = 0, playerClass = "MAGE", roll = 98}
    for _ = 1, 2 do
        emitDrop(engine, 49)
        if hidden then
            assert(engine:GetParticipantGUID(row[1], "Replacement") == false,
                "an unrelated GUID must not unblock inspection of a restricted winner")
        end
        assert(row[1].winner == "Replacement" and row[1].winnerType == "greed"
            and row[1].winnerClass == "PRIEST" and row[1].winnerValue == 61,
            "a corrected winner must not inherit late updates for the previous winner's GUID")
    end
    current.winner = {playerName = "Replacement", playerGUID = "Player-New"}
    emitDrop(engine, 49)
    current.winner = {playerGUID = "Player-New", state = 3, roll = 65}
    emitDrop(engine, 49)
    assert(row[1].winner == "Replacement" and row[1].winnerValue == 65,
        "an identified replacement may still receive a late score")
end

local correctedWinner = knownWinner(45)
correctedWinner.state, correctedWinner.roll = secret, secret
emitDrop(engine, 45)
assert(row[1].winnerType == "need" and row[1].winnerValue == 86,
    "a masked winner choice and value do not invalidate previously confirmed data")
correctedWinner.state, correctedWinner.roll = 3, nil
emitDrop(engine, 45)
assert(row[1].winnerType == "greed" and row[1].winnerValue == nil,
    "a confirmed Greed winner cannot inherit a previous Need score")

correctedWinner = knownWinner(46)
correctedWinner.state, correctedWinner.roll = 1, nil
emitDrop(engine, 46)
assert(row[1].winnerType == "need" and row[1].winnerValue == nil,
    "different native Need states cannot share a previously confirmed score")

correctedWinner = knownWinner(47)
correctedWinner.playerClass, correctedWinner.roll = "PRIEST", nil
emitDrop(engine, 47)
assert(row[1].winnerClass == "PRIEST" and row[1].winnerValue == nil,
    "a corrected winner class cannot inherit a previous score")

correctedWinner = knownWinner(48)
correctedWinner.roll = 0
emitDrop(engine, 48)
assert(row[1].winnerValue == nil, "an explicit invalid score is different from a masked score")

setDrops()
engine = new()
engine:Start()
local terminalVote = roll("Priest", "PRIEST", 3, 87)
local terminalDrop = drop(250, clock, {terminalVote})
setDrops(terminalDrop)
emitDrop(engine, 250)
assert(#row == 1 and not row[1].done)
terminalDrop.winner = terminalVote
local readDrop = C_LootHistory.GetSortedInfoForDrop
C_LootHistory.GetSortedInfoForDrop = function() error("history temporarily unavailable") end
emitDrop(engine, 250)
assert(not row[1].done)
C_LootHistory.GetSortedInfoForDrop = readDrop
setDrops(drop(250, clock - 1))
emitDrop(engine, 250)
setDrops(terminalDrop)
advance(1)
assert(row[1].done and row[1].winnerValue == 87,
    "a transient read failure must recover the final result even if an older generation is replayed first")

advance(1)
local previousDrop = drop(251, clock)
setDrops(previousDrop)
emitDrop(engine, 251)
local attempts = 0
C_LootHistory.GetSortedInfoForDrop = function()
    attempts = attempts + 1
    return nil
end
emitDrop(engine, 251)
emitDrop(engine, 251)
for _ = 1, 8 do advance(0.5) end
assert(attempts == 6, "repeated failed events must share a bounded retry")
emitDrop(engine, 251)
local recycledDrop = drop(251, clock, {terminalVote}, terminalVote)
setDrops(recycledDrop)
C_LootHistory.GetSortedInfoForDrop = readDrop
advance(0.5)
assert(#row == 2 and not row[2].done, "an old retry must not ingest a recycled key's new generation")
emitDrop(engine, 251)
assert(#row == 3 and row[3].winnerValue == 87, "a new event can confirm the recycled key")

setDrops()
engine = new()
engine:Start()
local incompleteDrop = drop(252, clock, {terminalVote})
setDrops(incompleteDrop)
emitDrop(engine, 252)
local originalStart = incompleteDrop.startTime
incompleteDrop.winner, incompleteDrop.startTime = terminalVote, nil
emitDrop(engine, 252)
incompleteDrop.startTime = originalStart
setDrops(drop(252, clock - 1))
advance(0.5)
assert(not row[1].done, "a stale native revision cannot finish the current roll")
setDrops(incompleteDrop)
advance(0.5)
assert(row[1].done and row[1].winnerValue == 87, "a partially populated update must retry the same tracked roll")

for _, staleSnapshot in ipairs({"older start", "different item at the same start"}) do
    setDrops()
    engine = new()
    engine:Start()
    local activeDrop = drop(253, clock, {terminalVote})
    setDrops(activeDrop)
    emitDrop(engine, 253)
    local staleDrop = drop(253, clock)
    if staleSnapshot == "older start" then
        staleDrop.startTime = clock - 1
    else
        staleDrop.itemHyperlink = "|cff0070dd|Hitem:456:0|h[Different Item]|h|r"
    end
    activeDrop.winner = terminalVote
    setDrops(staleDrop)
    emitDrop(engine, 253)
    advance(0.5)
    assert(#row == 1 and not row[1].done, "a mismatched snapshot must not replace the active drop")
    setDrops(activeDrop)
    advance(0.5)
    assert(row[1].done and row[1].winnerValue == 87, "an update must recover from a " .. staleSnapshot)
end

setDrops()
engine = new()
engine:Start()
local lateFirstDrop = drop(254, clock, {terminalVote}, terminalVote)
emitDrop(engine, 254)
assert(#row == 0)
advance(0.5)
setDrops(lateFirstDrop)
advance(0.5)
assert(#row == 1 and row[1].winnerValue == 87,
    "a drop missed on its first event must recover without a second event")

for _, boundary in ipairs({"reset", "clear", "future key"}) do
    setDrops()
    engine = new()
    engine:Start()
    local missed = drop(255, clock, {terminalVote}, terminalVote)
    emitDrop(engine, 255)
    if boundary == "reset" then
        engine:Reset()
    elseif boundary == "clear" then
        engine:HandleEvent("LOOT_HISTORY_CLEAR_HISTORY")
    else
        missed.startTime = clock + 0.25
    end
    setDrops(missed)
    advance(0.5)
    assert(#row == 0, "an unbound retry must not cross " .. boundary)
    emitDrop(engine, 255)
    assert(#row == 1 and row[1].winnerValue == 87, "a fresh event can confirm the drop after " .. boundary)
end

setDrops()
engine = new()
engine:Start()
local untrackedReads = 0
C_LootHistory.GetSortedInfoForDrop = function()
    untrackedReads = untrackedReads + 1
end
emitDrop(engine, 256)
emitDrop(engine, 256)
for _ = 1, 8 do advance(0.5) end
C_LootHistory.GetSortedInfoForDrop = readDrop
assert(untrackedReads == 6, "repeated unreadable first reads share a bounded retry")

setDrops()
engine = new()
engine:Start()
local readEncounter = C_LootHistory.GetSortedDropsForEncounter
local encounterReads = 0
C_LootHistory.GetSortedDropsForEncounter = function(...)
    encounterReads = encounterReads + 1
    if encounterReads <= 3 then return secret end
    return readEncounter(...)
end
local missedEncounterDrop = drop(257, clock)
engine:HandleEvent("LOOT_HISTORY_UPDATE_ENCOUNTER", 7)
engine:HandleEvent("LOOT_HISTORY_UPDATE_ENCOUNTER", 7)
advance(0.5)
setDrops(missedEncounterDrop, drop(258, clock))
advance(0.5)
C_LootHistory.GetSortedDropsForEncounter = readEncounter
assert(encounterReads == 4 and #row == 1 and row[1].lootListKey == 257,
    "encounter retries must share a window and ignore drops newer than the failed event")

local olderEncounterRow = drop(257, missedEncounterDrop.startTime - 1)
setDrops(olderEncounterRow)
engine:HandleEvent("LOOT_HISTORY_UPDATE_ENCOUNTER", 7)
assert(not row[1].done)
missedEncounterDrop.winner, missedEncounterDrop.rollInfos = terminalVote, {terminalVote}
setDrops(missedEncounterDrop)
advance(0.5)
assert(row[1].done and row[1].winnerValue == 87 and #row == 1,
    "an older row in an encounter scan must retry only the matching tracked drop")

setDrops()
engine = new()
engine:Start()
local revised = drop(260, clock, {terminalVote}, terminalVote)
local sibling = drop(261, clock)
C_LootHistory.GetSortedDropsForEncounter = function() return nil end
engine:HandleEvent("LOOT_HISTORY_UPDATE_ENCOUNTER", 7)
setDrops(revised)
emitDrop(engine, 260)
C_LootHistory.GetSortedDropsForEncounter = readEncounter
local staleVote = roll("Priest", "PRIEST", 3, 3)
setDrops(drop(260, revised.startTime, {staleVote}, staleVote), sibling)
advance(0.5)
assert(#row == 2 and row[1].winnerValue == 87 and row[2].lootListKey == 261,
    "a direct event supersedes only its own row during the older encounter retry")

for _, revoke in ipairs({"world", "reset", "clear", "expiry", "delayed wake"}) do
    setDrops()
    engine = new()
    engine:Start()
    local nextDrop = drop(259, clock, {terminalVote}, terminalVote)
    local refreshes = 0
    C_LootHistory.GetSortedDropsForEncounter = function() refreshes = refreshes + 1 end
    engine:HandleEvent("LOOT_HISTORY_UPDATE_ENCOUNTER", 7)
    if revoke == "world" then
        engine:CancelPendingReads()
    elseif revoke == "reset" then
        engine:Reset()
    elseif revoke == "clear" then
        engine:HandleEvent("LOOT_HISTORY_CLEAR_HISTORY")
    elseif revoke == "expiry" then
        for _ = 1, 8 do advance(0.5) end
        assert(refreshes == 5, "an unreadable encounter stops after four retries")
    end
    C_LootHistory.GetSortedDropsForEncounter = readEncounter
    setDrops(nextDrop)
    advance(revoke == "delayed wake" and 3 or 0.5)
    assert(#row == 0, "an encounter retry cannot outlive " .. revoke)
    engine:HandleEvent("LOOT_HISTORY_UPDATE_ENCOUNTER", 7)
    assert(#row == 1 and row[1].winnerValue == 87)
end

for _, event in ipairs({"LOOT_HISTORY_UPDATE_DROP", "LOOT_HISTORY_UPDATE_ENCOUNTER"}) do
    setDrops()
    engine = new()
    engine:Start()
    local firstVote = roll("Priest", "PRIEST", 3, 36)
    local partial = drop(262, clock, {firstVote})
    setDrops(partial)
    emitDrop(engine, 262)
    partial.rollInfos, partial.winner = secret, terminalVote
    engine:HandleEvent(event, 7, 262)
    assert(row[1].done and #row[1].rolls == 1 and row[1].rolls[1].value == 36,
        "an unreadable list must preserve known votes and readable winner evidence")
    partial.rollInfos = {terminalVote}
    advance(0.5)
    assert(#row == 1 and row[1].rolls[1].value == 87,
        "an unreadable roll list must retry " .. event)
end

for _, event in ipairs({"LOOT_HISTORY_UPDATE_DROP", "LOOT_HISTORY_UPDATE_ENCOUNTER"}) do
    for _, outcome in ipairs({"empty", "short", "removed", "reused"}) do
        setDrops()
        engine = new()
        engine:Start()
        local voter = roll("Somebody", "PALADIN", 0, 76)
        local result = drop(32610, clock, {terminalVote, voter})
        setDrops(result)
        emitDrop(engine, 32610)
        result.rollInfos = outcome == "empty" and {} or {terminalVote}
        result.winner = terminalVote
        local getDrop, reads = C_LootHistory.GetSortedInfoForDrop, 0
        C_LootHistory.GetSortedInfoForDrop = function(encounter, key)
            if key == 32610 then reads = reads + 1 end
            return getDrop(encounter, key)
        end
        engine:HandleEvent(event, 7, 32610)
        assert(row[1].done and row[1].winnerValue == 87 and #row[1].rolls == #result.rollInfos)
        reads = 0
        advance(0.5)
        if outcome == "reused" then result.startTime = clock end
        if outcome ~= "removed" then result.rollInfos = {terminalVote, voter} end
        for _ = 1, 5 do advance(0.5) end
        C_LootHistory.GetSortedInfoForDrop = getDrop
        assert(#row == 1 and row[1].winnerValue == 87)
        if outcome == "reused" or outcome == "removed" then
            assert(#row[1].rolls == 1 and reads == (outcome == "reused" and 2 or 4),
                "a shorter roster must not extend retries or capture a reused key")
        else
            assert(#row[1].rolls == 2 and row[1].rolls[2].value == 76 and reads == 2,
                "recover votes missing from the final " .. event .. " without another event")
        end
    end
end

for _, event in ipairs({"LOOT_HISTORY_UPDATE_DROP", "LOOT_HISTORY_UPDATE_ENCOUNTER"}) do
    for _, masked in ipairs({secret, roll(secret, "PALADIN", 0), roll("Somebody", "PALADIN", secret)}) do
        setDrops()
        engine = new()
        engine:Start()
        local partial = drop(266, clock, {terminalVote, masked}, terminalVote)
        setDrops(partial)
        engine:HandleEvent(event, 7, 266)
        assert(#row == 1 and row[1].winnerValue == 87 and #row[1].rolls == 1,
            "a partial participant list must still capture its readable result")
        advance(0.5)
        assert(#row[1].rolls == 1)
        partial.rollInfos[2] = roll("Somebody", "PALADIN", 0, 76)
        advance(0.5)
        assert(#row == 1 and #row[1].rolls == 2 and row[1].rolls[2].value == 76,
            "a masked participant must recover without a new event after " .. event)
    end
end

for _, event in ipairs({"LOOT_HISTORY_UPDATE_DROP", "LOOT_HISTORY_UPDATE_ENCOUNTER"}) do
    for field, storedField in pairs({playerClass = "class", roll = "value"}) do
        setDrops()
        engine = new()
        engine:Start()
        local vote = roll("Voter without roster unit", "MAGE", 0, 76)
        local fullValue = vote[field]
        vote[field] = secret
        setDrops(drop(32608, clock, {vote}))
        engine:HandleEvent(event, 7, 32608)
        assert(#row == 1 and #row[1].rolls == 1 and not row[1].rolls[1][storedField])
        vote[field] = fullValue
        advance(0.5)
        assert(row[1].rolls[1][storedField] == fullValue,
            "a restricted participant's " .. field .. " must recover without another " .. event)
    end
end

do
    setDrops()
    engine = new()
    engine:Start()
    local getDrop = C_LootHistory.GetSortedInfoForDrop
    local reads = 0
    C_LootHistory.GetSortedInfoForDrop = function(encounter, key)
        if key == 32609 then reads = reads + 1 end
        return getDrop(encounter, key)
    end
    setDrops(drop(32609, clock, {roll("Voter without metadata", nil, 0)}))
    emitDrop(engine, 32609)
    assert(#row == 1 and #row[1].rolls == 1 and not row[1].rolls[1].value and not row[1].rolls[1].class)
    advance(0.5)
    assert(reads == 1, "an intentionally absent class or score needs no follow-up read")

    local vote = roll("Known voter without roster unit", "MAGE", 0, 76)
    vote.playerGUID = "Player-Offline"
    local recorded = drop(32609, clock, {vote})
    setDrops(recorded)
    emitDrop(engine, 32609)
    vote.playerClass, vote.roll = secret, secret
    emitDrop(engine, 32609)
    assert(#row == 2 and row[2].rolls[1].class == "MAGE" and row[2].rolls[1].value == 76)
    advance(0.5)
    assert(reads == 3, "class and score proven by the exact prior GUID need no redundant retry")
    C_LootHistory.GetSortedInfoForDrop = getDrop
end

for _, maskedField in ipairs({"winner", "winnerName", "allPassed", "isWinner"}) do
    setDrops()
    engine = new()
    engine:Start()
    local partial = drop(267, clock, {terminalVote})
    local contestant
    if maskedField == "winner" then
        partial.winner = secret
    elseif maskedField == "winnerName" then
        partial.winner = {playerName = secret, state = 3, roll = 87}
    elseif maskedField == "isWinner" then
        contestant = roll("Priest", "PRIEST", 3, 87)
        contestant.isWinner = secret
        partial.rollInfos = {contestant}
    else
        partial.allPassed = secret
    end
    setDrops(partial)
    emitDrop(engine, 267)
    assert(#row == 1 and not row[1].winner and not row[1].allpassed)
    if maskedField == "allPassed" then
        partial.allPassed = true
    elseif maskedField == "isWinner" then
        contestant.isWinner = true
    else
        partial.winner = terminalVote
    end
    advance(0.5)
    assert(row[1].done and (row[1].winnerValue == 87 or row[1].allpassed),
        "readable participants must not suppress a retry for an unreadable " .. maskedField)
end

do
    setDrops()
    engine = new()
    engine:Start()
    local vote = roll("Somebody", "PALADIN", secret, 91)
    vote.playerGUID = secret
    setDrops(drop(32604, clock, {vote}))
    emitDrop(engine, 32604)
    assert(engine:GetParticipantGUID(row[1], vote.playerName) == false)
    vote.state, vote.playerGUID = 0, nil
    advance(0.5)
    assert(engine:GetParticipantGUID(row[1], vote.playerName) == false and not row[1].rolls[1].level,
        "an unreadable choice must not discard the restriction on that player's identity")
    vote.playerGUID = "Player-Member"
    advance(0.5)
    assert(engine:GetParticipantGUID(row[1], vote.playerName) == "Player-Member" and row[1].rolls[1].level == 51,
        "recover the level only once the player is identified")
end

for _, target in ipairs({"participant", "winner"}) do
    setDrops()
    engine = new()
    engine:Start()
    local vote = roll("Somebody", "PALADIN", 0, 91)
    vote.playerGUID = "Player-Member"
    local result = target == "winner" and {playerName = vote.playerName} or nil
    local masked = result or vote
    masked.playerGUID = secret
    setDrops(drop(32605, clock, {vote}, result))
    emitDrop(engine, 32605)
    assert(engine:GetParticipantGUID(row[1], vote.playerName) == false and not row[1].winnerValue)
    if result then
        drops[1].winner = nil
        advance(0.5)
        assert(engine:GetParticipantGUID(row[1], vote.playerName) == false and not row[1].winnerValue)
        drops[1].winner = {playerName = vote.playerName}
        advance(0.5)
        assert(engine:GetParticipantGUID(row[1], vote.playerName) == false and not row[1].winnerValue,
            "a name alone cannot clear a previously hidden winner GUID")
        drops[1].winner = result
    else
        vote.playerGUID = nil
        drops[1].winner = {playerName = vote.playerName}
        advance(0.5)
        assert(not row[1].winnerValue, "a masked participant cannot supply a name-only winner score")
        drops[1].winner.playerGUID = "Player-Member"
        advance(0.5)
        assert(engine:GetParticipantGUID(row[1], vote.playerName) == false
            and not row[1].winnerValue and not row[1].rolls[1].isWinner,
            "a missing participant GUID cannot authorize name-only inspection after a restriction")
    end
    masked.playerGUID = "Player-Member"
    advance(0.5)
    assert(engine:GetParticipantGUID(row[1], vote.playerName) == "Player-Member",
        "the " .. target .. " GUID must recover without a new event")
    assert(row[1].winnerValue == 91)
end

do
    setDrops()
    local capture = new()
    capture:Start()
    local vote = roll("Somebody", "PALADIN", 0, 91)
    vote.playerGUID = secret
    local winner = {playerName = vote.playerName}
    setDrops(drop(32650, clock, {vote}, winner))
    emitDrop(capture, 32650)
    assert(not row[1].winnerValue)
    vote.playerGUID, winner.playerGUID = nil, "Player-Member"
    advance(0.5)
    vote.playerGUID = "Player-Other"
    advance(0.5)
    assert(not row[1].winnerValue and not row[1].winnerType and not row[1].rolls[1].isWinner
        and capture:GetParticipantGUID(row[1], "Somebody") == false,
        "a formerly restricted namesake cannot leave a permanent score on a different winner")
end

for maskedField, result in pairs({state = "winnerType", roll = "winnerValue", playerClass = "winnerClass"}) do
    setDrops()
    engine = new()
    engine:Start()
    local winner = roll("Winner without roster row", "MAGE", 0, 91)
    local fullValue = winner[maskedField]
    winner[maskedField] = secret
    setDrops(drop(32606, clock, {terminalVote}, winner))
    emitDrop(engine, 32606)
    local expected = maskedField == "state" and "need" or fullValue
    assert(row[1].done and row[1].winner == winner.playerName and not row[1][result])
    winner[maskedField] = fullValue
    advance(0.5)
    assert(row[1][result] == expected, "the winning " .. maskedField .. " must recover on a bounded retry")
end

do
    setDrops()
    engine = new()
    engine:Start()
    local winner = roll("Somebody", "PALADIN", secret, secret)
    local readable = roll(winner.playerName, winner.playerClass, 0, 94)
    winner.playerGUID, readable.playerGUID = "Player-Member", "Player-Member"
    local getDrop = C_LootHistory.GetSortedInfoForDrop
    local reads = 0
    C_LootHistory.GetSortedInfoForDrop = function(...)
        reads = reads + 1
        return getDrop(...)
    end
    setDrops(drop(32607, clock, {readable}, winner))
    emitDrop(engine, 32607)
    assert(row[1].winnerType == "need" and row[1].winnerValue == 94)
    local before = reads
    advance(0.5)
    assert(reads == before, "proven participant details need no retry of masked winner fields")
    C_LootHistory.GetSortedInfoForDrop = getDrop
end

setDrops()
engine = new()
engine:Start()
local previousWinner = roll("Priest", "PRIEST", 3, 87)
previousWinner.playerGUID = "Player-Priest"
local previousVoter = roll("Somebody", "PALADIN", 3, 76)
previousVoter.playerGUID = "Player-Member"
local rememberedRoster = drop(268, clock, {previousWinner, previousVoter}, previousWinner)
setDrops(rememberedRoster)
emitDrop(engine, 268)
assert(#row == 1 and #row[1].rolls == 2 and row[1].rolls[1].isWinner)
local replacementWinner = roll("Somebody", "PALADIN", 0, 94)
replacementWinner.playerGUID = "Player-Member"
rememberedRoster.rollInfos, rememberedRoster.winner = {secret, replacementWinner}, replacementWinner
emitDrop(engine, 268)
local newVoter = roll("Newcomer", "WARRIOR", 3, 54)
rememberedRoster.rollInfos = {secret, replacementWinner, newVoter}
emitDrop(engine, 268)
for _ = 1, 5 do advance(0.5) end
assert(#row[1].rolls == 2 and row[1].rolls[1].value == 87 and row[1].rolls[2].value == 76,
    "an incomplete refresh must not replace the previously read roster with a subset")
assert(row[1].winner == "Somebody" and not row[1].rolls[1].isWinner,
    "a confirmed replacement winner must invalidate the old roster's winner marker")
assert(engine:GetParticipantGUID(row[1], "Somebody") == false, "retaining the archived roster must not retain bindings")
rememberedRoster.rollInfos = {previousWinner, replacementWinner}
emitDrop(engine, 268)
assert(#row[1].rolls == 2 and row[1].rolls[2].value == 94 and row[1].rolls[2].isWinner)
assert(engine:GetParticipantGUID(row[1], "Somebody") == "Player-Member")
rememberedRoster.rollInfos = {replacementWinner}
emitDrop(engine, 268)
assert(#row[1].rolls == 1 and row[1].rolls[1].isWinner,
    "a fully readable roster may authoritatively remove a former participant")

setDrops()
engine = new()
engine:Start()
local maskedKey = drop(263, clock, {terminalVote}, terminalVote)
maskedKey.lootListKey = secret
setDrops(maskedKey)
engine:HandleEvent("LOOT_HISTORY_UPDATE_ENCOUNTER", 7)
assert(#row == 0)
maskedKey.lootListKey = 263
advance(0.5)
assert(#row == 1 and row[1].lootListKey == 263 and row[1].winnerValue == 87,
    "an encounter with a masked key must recover after the key becomes readable")

setDrops()
engine = new()
engine:Start()
local limited = drop(264, clock, {terminalVote})
setDrops(limited)
emitDrop(engine, 264)
local onlyPartial = drop(264, clock)
onlyPartial.startTime = secret
C_LootHistory.GetSortedDropsForEncounter = function() return nil end
engine:HandleEvent("LOOT_HISTORY_UPDATE_ENCOUNTER", 7)
for _ = 1, 3 do advance(0.5) end
C_LootHistory.GetSortedDropsForEncounter = readEncounter
setDrops(onlyPartial)
advance(0.5)
limited.winner = terminalVote
setDrops(limited)
advance(0.5)
assert(not row[1].done, "a per-key retry spawned by an encounter cannot extend the original deadline")
emitDrop(engine, 264)
assert(row[1].done and row[1].winnerValue == 87)

for _, event in ipairs({"LOOT_HISTORY_UPDATE_DROP", "LOOT_HISTORY_UPDATE_ENCOUNTER"}) do
    for _, expire in ipairs({false, true}) do
        setDrops()
        engine = new()
        engine:Start()
        C_LootHistory.GetSortedDropsForEncounter = function() return nil end
        engine:HandleEvent(event, 7, 265)
        advance(0.25)
        local newer = drop(265, clock, {terminalVote}, terminalVote)
        engine:HandleEvent(event, 7, 265)
        C_LootHistory.GetSortedDropsForEncounter = readEncounter
        setDrops(newer)
        advance(expire and 2 or 0.25)
        if expire then
            assert(#row == 0, "a later event must not renew an existing retry's absolute deadline")
        else
            assert(#row == 1 and row[1].winnerValue == 87,
                "a newer explicit event must allow an unseen row that started before it")
        end
    end
end

for _, scenario in ipairs({"same-generation update", "recycled key", "stale first read"}) do
    setDrops()
    engine = new()
    engine:Start()
    local original = drop(270, clock)
    advance(0.25)
    local sibling = drop(271, clock)
    sibling.lootListKey = secret
    setDrops(original, sibling)
    engine:HandleEvent("LOOT_HISTORY_UPDATE_ENCOUNTER", 7)
    assert(#row == 1 and not row[1].done)
    if scenario ~= "stale first read" then
        advance(0.25)
        C_LootHistory.GetSortedDropsForEncounter = function() return nil end
        engine:HandleEvent("LOOT_HISTORY_UPDATE_ENCOUNTER", 7)
        C_LootHistory.GetSortedDropsForEncounter = readEncounter
    end

    local newStart = scenario == "same-generation update" and original.startTime or clock
    local updated = drop(270, newStart, {terminalVote}, terminalVote)
    sibling.lootListKey = 271
    setDrops(updated, sibling)
    advance(0.5)
    if newStart == original.startTime then
        assert(#row == 2 and row[1].winnerValue == 87, "a new event authorizes a newer result for the same generation")
    else
        assert(#row == 3 and row[1].closed and row[2].winnerValue == 87,
            "a confirmed older generation must not hide a recycled key after " .. scenario)
    end
end

for _, route in ipairs({"drop", "drop while retrying", "encounter", "encounter retry", "ignored previous"}) do
    local original = drop(280, clock)
    if route == "ignored previous" then setDrops(original) else setDrops() end
    engine = new()
    engine:Start()
    setDrops(original)
    emitDrop(engine, 280)
    local oldCount = #row
    advance(1)
    if route == "drop while retrying" then
        setDrops()
        emitDrop(engine, 280)
    end

    local newDrop = drop(280, clock, {terminalVote}, terminalVote)
    local fullLink = newDrop.itemHyperlink
    newDrop.itemHyperlink = secret
    setDrops(newDrop)
    if route == "encounter retry" then
        C_LootHistory.GetSortedDropsForEncounter = function() return secret end
        engine:HandleEvent("LOOT_HISTORY_UPDATE_ENCOUNTER", 7)
        C_LootHistory.GetSortedDropsForEncounter = readEncounter
        advance(0.5)
    elseif route == "encounter" then
        engine:HandleEvent("LOOT_HISTORY_UPDATE_ENCOUNTER", 7)
    else
        emitDrop(engine, 280)
    end
    setDrops(original)
    advance(0.5)
    assert(#row == oldCount and (oldCount == 0 or not row[1].done), "an older generation cannot consume a newer retry")
    newDrop.itemHyperlink = fullLink
    setDrops(newDrop)
    advance(0.5)
    assert(#row == oldCount + 1 and row[#row].winnerValue == 87,
        "recover the readable generation start after a temporarily masked item via " .. route)
end

setDrops()
engine = new()
engine:Start()
local waitingForLink = drop(281, clock)
waitingForLink.itemHyperlink = secret
setDrops(waitingForLink)
emitDrop(engine, 281)
local unrelatedStart = drop(281, clock + 0.25, {terminalVote}, terminalVote)
setDrops(unrelatedStart)
advance(0.5)
assert(#row == 0, "a clean start with a masked link cannot authorize a further generation")
emitDrop(engine, 281)
assert(#row == 1 and row[1].winnerValue == 87, "a fresh event can confirm the further generation")

for _, event in ipairs({"LOOT_HISTORY_UPDATE_DROP", "LOOT_HISTORY_UPDATE_ENCOUNTER"}) do
    setDrops()
    engine = new()
    engine:Start()
    local previous = drop(282, clock)
    setDrops(previous)
    emitDrop(engine, 282)
    advance(1)

    local replacement = drop(282, clock, {terminalVote}, terminalVote)
    local fullLink = replacement.itemHyperlink
    replacement.itemHyperlink = secret
    setDrops(replacement)
    emitDrop(engine, 282)

    previous.winner = terminalVote
    setDrops(previous)
    engine:HandleEvent(event, 7, 282)
    assert(#row == 1 and not row[1].done, "a stale explicit event cannot replace pending newer generation evidence")

    replacement.itemHyperlink = fullLink
    setDrops(replacement)
    advance(0.5)
    assert(#row == 2 and row[1].closed and row[2].winnerValue == 87,
        "a stale explicit event must leave the newer retry pending")
end

setDrops()
engine = new()
engine:Start()
local uncertain = drop(283, clock)
uncertain.itemHyperlink = secret
setDrops(uncertain)
emitDrop(engine, 283)
advance(0.25)
local confirmedNewer = drop(283, clock, {terminalVote}, terminalVote)
setDrops(confirmedNewer)
emitDrop(engine, 283)
advance(0.5)
assert(#row == 1 and row[1].startTime == confirmedNewer.startTime and row[1].winnerValue == 87,
    "a newer fully readable explicit event can supersede pending generation evidence")

do
    local oldEnum, oldTimer, oldLoot, oldActive = Enum, GetLootRollTimeLeft, C_Loot, GetActiveLootRollIDs
    local rollID, duration = 3980, 10000
    local startedAt, active, unreadableCountdown, reads
    local originalLink = GetLootRollItemLink
    local function startCold(initialLink, initialTimerMasked, captureStructured)
        Enum = captureStructured and oldEnum or nil
        setDrops()
        engine = new()
        engine:Start()
        startedAt, active, unreadableCountdown, reads = GetTime(), { rollID }, initialTimerMasked, 0
        links[rollID] = initialLink
        engine:HandleEvent("START_LOOT_ROLL", rollID, duration)
        assert(#row == 0, "an unreadable START must not create a row")
    end
    C_Loot = { GetLootRollDuration = function() return duration end }
    function GetActiveLootRollIDs() return active end
    function GetLootRollTimeLeft()
        if unreadableCountdown then return secret end
        return math.max(0, duration - (GetTime() - startedAt) * 1000)
    end
    function GetLootRollItemLink(which)
        if which == rollID then reads = reads + 1 end
        return originalLink(which)
    end

    for _, unreadable in ipairs({false, secret}) do
        startCold(unreadable or nil)
        chat("You need " .. link)
        advance(0.25)
        links[rollID] = link
        advance(0.25)
        assert(#row == 1 and row[1].link == link and #row[1].rolls == 0,
            "a proven delayed link opens the original roll without replaying unreadable chat")
        chat("You need " .. link)
        chat("You won " .. link)
        assert(row[1].done and row[1].winnerType == "need")
    end

    startCold(nil)
    active, links[rollID] = {}, link
    advance(0.25)
    assert(#row == 0, "a readable item must wait for positive active-ID evidence")
    active = {rollID}
    advance(0.25)
    assert(#row == 1 and not row[1].closed)
    advance(14.5)
    assert(row[1].closed, "recovery must retain the original START expiry")

    local readHistoryTime = C_LootHistory.GetLootHistoryTime
    for _, result in ipairs({"pending", "winner", "all passed", "winner without history time"}) do
        local startTime = clock
        if result == "winner without history time" then C_LootHistory.GetLootHistoryTime = function() return secret end end
        startCold(nil, false, true)
        local vote = roll("Priest", "PRIEST", 3, 81)
        local nativeDrop = drop(3981, startTime, {vote}, result:find("^winner") and vote or nil)
        nativeDrop.allPassed = result == "all passed"
        setDrops(nativeDrop)
        emitDrop(engine, 3981)
        assert(#row == 1 and row[1].capture == "history")
        links[rollID] = link
        advance(0.25)
        assert(#row == 1, "a delayed link must not duplicate the " .. result .. " structured result")
        C_LootHistory.GetLootHistoryTime = readHistoryTime
    end

    do
        local originalTime, sameSecond = time, math.floor(time())
        time = function() return sameSecond end
        Enum = oldEnum
        setDrops()
        engine = new()
        engine:Start()
        local vote = roll("Priest", "PRIEST", 3, 81)
        setDrops(drop(3982, clock, {vote}, vote))
        emitDrop(engine, 3982)
        advance(0.25)
        startedAt, active, unreadableCountdown = GetTime(), {rollID}, false
        links[rollID] = nil
        engine:HandleEvent("START_LOOT_ROLL", rollID, duration)
        links[rollID] = link
        advance(0.25)
        time = originalTime
        assert(#row == 2 and row[1].done and row[2].capture == "chat" and not row[2].done,
            "an earlier native winner in the same wall-clock second must not suppress a later roll")
    end

    for _, abort in ipairs({"CANCEL_LOOT_ROLL", "CANCEL_ALL_LOOT_ROLLS", "reset", "leave", "new START",
        "recycled timer", "masked timer", "masked IDs", "unlisted ID", "elapsed retry window"}) do
        startCold(nil)
        if abort == "reset" then
            engine:Reset()
        elseif abort == "leave" then
            engine:CancelPendingReads()
        elseif abort == "new START" then
            start(rollID, otherLink)
        elseif abort == "recycled timer" then
            startedAt = GetTime() + 1
        elseif abort == "masked timer" then
            unreadableCountdown = true
        elseif abort == "masked IDs" then
            active = { rollID, secret }
        elseif abort == "unlisted ID" then
            active = {}
        elseif abort ~= "elapsed retry window" then
            engine:HandleEvent(abort, rollID)
        end
        links[rollID] = link
        advance(abort == "elapsed retry window" and 2 or 0.5)
        if abort == "new START" then
            assert(#row == 1 and row[1].link == otherLink, "an older retry must never replace a fresh START")
        else
            assert(#row == 0, "a delayed link must not open a roll after " .. abort)
        end
        advance(1.25)
    end

    startCold(nil)
    for _ = 1, 6 do advance(0.25) end
    assert(reads == 5, "a missing link must stop polling after four retries")
    links[rollID] = link
    advance(0.25)
    assert(#row == 0, "a link becoming readable after the retry window must stay unassigned")

    startCold(nil)
    advance(0.75)
    engine:HandleEvent("START_LOOT_ROLL", rollID, duration)
    advance(0.5)
    links[rollID] = link
    advance(0.25)
    assert(#row == 0, "a duplicate START must not extend the original cold-link retry window")

    startCold(nil)
    advance(0.25)
    engine:HandleEvent("START_LOOT_ROLL", rollID, secret)
    links[rollID] = link
    advance(0.25)
    assert(#row == 1 and row[1].link == link,
        "an unreadable repeated START must preserve the initial trusted cold-link retry")

    for _, gap in ipairs({0.05, 0.25}) do
        startCold(nil)
        advance(gap)
        startedAt, links[rollID] = GetTime(), otherLink
        engine:HandleEvent("START_LOOT_ROLL", rollID, secret)
        advance(0.25)
        assert(#row == 0, "an unreadable replacement START must not give an old retry a new countdown")
    end

    startCold(nil, true)
    unreadableCountdown, links[rollID] = false, link
    advance(0.5)
    assert(#row == 0 and reads == 1, "without the original countdown no later link can prove the generation")

    local function startAfterCancel(cancelEvent)
        Enum = nil
        setDrops()
        engine = new()
        engine:Start()
        startedAt, active, unreadableCountdown, reads = GetTime(), {rollID}, false, 0
        start(rollID, link)
        local old = assert(row[1])
        engine:HandleEvent(cancelEvent, rollID)
        startedAt = GetTime()
        start(rollID, link)
        return old, assert(row[2])
    end

    for _, cancelEvent in ipairs({"CANCEL_LOOT_ROLL", "CANCEL_ALL_LOOT_ROLLS"}) do
        local old, provisional = startAfterCancel(cancelEvent)
        advance(0.25)
        links[rollID] = otherLink
        engine:HandleEvent("START_LOOT_ROLL", rollID, duration)
        advance(0.25)
        chat("You need " .. otherLink)
        assert(#row == 2 and row[1] == old and old.closed and row[2].link == otherLink and #row[2].rolls == 1,
            "a readable cached link after cancellation must be corrected without replacing the old real row")
        assert(removed[1] == provisional and not replacements[provisional],
            "a stale link correction must not transfer inspections to another item")

        local _, sameItem = startAfterCancel(cancelEvent)
        chat("You need " .. link)
        assert(#sameItem.rolls == 1, "a fresh same-item roll can receive choices immediately")
        for _ = 1, 4 do advance(0.25) end
        assert(#row == 2 and row[2] == sameItem and #removed == 0, "a stable link keeps its new roll")
    end

    for _, abort in ipairs({"CANCEL_LOOT_ROLL", "CANCEL_ALL_LOOT_ROLLS", "reset", "leave", "different countdown",
        "unlisted ID", "masked active IDs"}) do
        local _, provisional = startAfterCancel("CANCEL_LOOT_ROLL")
        if abort == "reset" then
            engine:Reset()
        elseif abort == "leave" then
            engine:CancelPendingReads()
        elseif abort == "different countdown" then
            startedAt = GetTime() + 1
        elseif abort == "unlisted ID" then
            active = {}
        elseif abort == "masked active IDs" then
            active = secret
        else
            engine:HandleEvent(abort, rollID)
        end
        links[rollID] = otherLink
        for _ = 1, 4 do advance(0.25) end
        assert(#row == 2 and row[2] == provisional and #removed == 0, "no cached-link replacement after " .. abort)
    end

    for _, sameItem in ipairs({false, true}) do
        local siblingID = rollID + 10
        Enum = nil
        setDrops()
        engine = new()
        engine:Start()
        startedAt, active, unreadableCountdown, reads = GetTime(), {rollID}, false, 0
        start(rollID, link)
        engine:HandleEvent("CANCEL_LOOT_ROLL", rollID)
        active = {siblingID}
        start(siblingID, link)
        chat("You need " .. link)
        local sibling = assert(row[2])
        assert(not sibling.ambiguous and #sibling.rolls == 1)

        active, startedAt = {rollID, siblingID}, GetTime()
        start(rollID, link)
        chat(link .. " greed by Priest")
        active = {siblingID}
        chat(link .. " greed by Priest")
        active = {rollID, siblingID}
        assert(#row == 2 and not sibling.ambiguous and #sibling.rolls == 1,
            "a cached link cannot poison a known sibling or reassign votes during verification")
        advance(0.25)
        if not sameItem then links[rollID] = otherLink end
        for _ = 1, 3 do advance(0.25) end
        assert(#row == 3)
        if sameItem then
            assert(row[3].link == link and row[3].ambiguous and sibling.ambiguous,
                "the same stable item in two active popups must remain ambiguous")
        else
            assert(row[3].link == otherLink and not sibling.ambiguous and #sibling.rolls == 1,
                "resolving a distinct item must leave the real sibling's votes intact")
        end
    end

    for _, proof in ipairs({"clean", "restricted timer", "restricted IDs", "unlisted ID", "shorter countdown", "cold link"}) do
        Enum = nil
        setDrops()
        engine = new()
        engine:Start()
        startedAt, active, unreadableCountdown = GetTime(), {rollID}, false
        start(rollID, link)
        chat("You need " .. link)
        local old = assert(row[1])
        advance(0.5)
        start(rollID, link)
        assert(#row == 1 and #old.rolls == 1, "a duplicate START on the same countdown must keep its original row")
        advance(3)
        startedAt = proof == "shorter countdown" and startedAt - 0.25 or GetTime()
        if proof == "restricted IDs" then active = secret end
        if proof == "unlisted ID" then active = {} end
        unreadableCountdown = proof == "restricted timer"
        if proof == "cold link" then
            links[rollID] = nil
            engine:HandleEvent("START_LOOT_ROLL", rollID, duration)
            links[rollID] = link
            advance(0.25)
        else
            start(rollID, link)
        end
        if proof == "clean" or proof == "cold link" then
            assert(#row == 2 and old.closed and #old.rolls == 1 and #row[2].rolls == 0,
                "a verified new countdown separates same-item occurrences even before CANCEL")
        else
            assert(#row == 1 and not old.closed and #old.rolls == 1, "do not split a roll without timing and active-ID proof")
        end
    end

    do
        Enum = oldEnum
        setDrops()
        engine = new()
        engine:Start()
        startedAt, active, unreadableCountdown = GetTime(), {rollID}, false
        local native = drop(3983, clock)
        setDrops(native)
        emitDrop(engine, 3983)
        start(rollID, link)
        assert(#row == 1 and row[1].capture == "history")
        local vote = roll("Priest", "PRIEST", 3, 81)
        native.rollInfos, native.winner = {vote}, vote
        emitDrop(engine, 3983)
        advance(3)
        startedAt = GetTime()
        start(rollID, link)
        assert(#row == 2 and row[1].winnerValue == 81 and row[2].capture == "chat" and #row[2].rolls == 0,
            "a finished native roll cannot reserve the reused ID for the original countdown")
    end

    for _, source in ipairs({"chat", "history"}) do
        local function settle()
            Enum = source == "history" and oldEnum or nil
            setDrops()
            engine = new()
            engine:Start()
            startedAt, active, unreadableCountdown = GetTime(), {rollID}, false
            if source == "history" then
                local native = drop(3985, clock)
                setDrops(native)
                emitDrop(engine, 3985)
                start(rollID, link)
                local vote = roll("Myself", "WARRIOR", 0, 91)
                native.rollInfos, native.winner = {vote}, vote
                emitDrop(engine, 3985)
            else
                start(rollID, link)
                chat("You need " .. link)
                chat("You won " .. link)
            end
            local entry = assert(row[1])
            assert(#row == 1 and entry.done and entry.capture == source)
            return entry
        end

        for _, proof in ipairs({"same countdown", "rounded countdown", "masked countdown", "masked IDs",
            "clean replacement", "cold replacement"}) do
            local settled = settle()
            local winner, value = settled.winner, settled.winnerValue
            advance(0.5)
            if proof == "rounded countdown" then
                startedAt = startedAt + 0.1
            elseif proof ~= "same countdown" then
                startedAt = GetTime()
            end
            unreadableCountdown = proof == "masked countdown"
            if proof == "masked IDs" then active = secret end
            if proof == "cold replacement" then
                links[rollID] = nil
                engine:HandleEvent("START_LOOT_ROLL", rollID, duration)
                links[rollID] = link
                advance(0.25)
            else
                start(rollID, link)
            end
            if proof == "clean replacement" or proof == "cold replacement" then
                local replacement = assert(row[2], "a settled " .. source .. " roll cannot hide a verified rapid replacement")
                assert(#row == 2 and replacement.capture == "chat" and #replacement.rolls == 0)
                chat("You won " .. link)
                assert(not replacement.done, "the previous result must not settle the new occurrence")
                chat(link .. " greed by Priest")
                chat("Priest won " .. link)
                assert(replacement.winner == "Priest" and replacement.winnerType == "greed")
                assert(settled.winner == winner and settled.winnerValue == value)
            else
                assert(#row == 1 and row[1] == settled, "duplicate or unproven countdown: " .. proof)
            end
        end
    end

    for _, late in ipairs({"overlapping predecessor", "clear replacement"}) do
        Enum = oldEnum
        setDrops()
        engine = new()
        engine:Start()
        startedAt, active, unreadableCountdown = GetTime(), {rollID}, false
        local oldStart = clock
        start(rollID, link)
        local predecessor = assert(row[1])
        chat("You need " .. link)
        advance(3)
        startedAt = GetTime()
        local newStart = clock
        start(rollID, link)
        local replacement = assert(row[2])
        advance(12.25) -- Expire the 10-second predecessor's chat slot and grace period.
        local vote = roll("Priest", "PRIEST", 3, 81)
        local startTime = late == "overlapping predecessor" and oldStart + 1.5 or newStart
        setDrops(drop(3984, startTime, {vote}, vote))
        emitDrop(engine, 3984)
        assert(row[1] == predecessor and row[#row].winnerValue == 81)
        if late == "overlapping predecessor" then
            assert(row[2] == replacement and #removed == 0,
                "an indistinguishable late native result must not erase the replacement after predecessor cleanup")
        else
            assert(removed[1] == replacement and #row == 2,
                "a late native result with a clear replacement start must still reconcile")
        end
    end

    GetActiveLootRollIDs = nil
    startCold(nil)
    links[rollID] = link
    advance(0.5)
    assert(#row == 0 and reads == 1, "without the active-ID capability a cold link remains unproven")
    GetLootRollItemLink, C_Loot, GetLootRollTimeLeft, Enum, GetActiveLootRollIDs =
        originalLink, oldLoot, oldTimer, oldEnum, oldActive
end

do
    assert(loadfile(addonPath .. "/History.lua"))("LootRollsPlus", ns)
    local groups = ns.History.NewGroups({})
    setDrops()
    local capture = new(groups)
    capture:Start()
    groups:Join(1, "Party-A", {1}, clock)
    clock = clock + 0.1
    local previous = drop(801, clock)
    previous.itemHyperlink = secret
    setDrops(previous)
    emitDrop(capture, 801)
    groups:Join(1, "Party-B", {1}, clock + 0.1)
    clock = clock + 0.2
    local current = drop(802, clock)
    previous.itemHyperlink = link
    setDrops(previous, current)
    emitDrop(capture, 802)
    advance(0.5)
    assert(#row == 2 and row[1].groupID == 2 and row[2].groupID == 1,
        "a late retry must retain its generation across groups in the same second")
    setDrops(drop(803, previous.startTime))
    emitDrop(capture, 803)
    assert(#row == 3 and not row[3].groupID, "an older drop first seen late is archive only")
    clock = 0
    capture:HandleEvent("LOOT_HISTORY_CLEAR_HISTORY")
    clock = 1
    setDrops(drop(804, clock))
    emitDrop(capture, 804)
    assert(row[4].groupID == 2, "a history clock reset must not block new results")
    setDrops()
    engine = new(groups)
    engine:Start()
    start(805)
    assert(row[1].groupID == 2)
    groups:Join(1, "Party-C", {1}, clock + 0.1)
    local oldStart = clock
    clock = clock + 0.2
    setDrops(drop(805, oldStart))
    emitDrop(engine, 805)
    assert(#row == 1 and row[1].capture == "history" and row[1].groupID == 2,
        "an exact late native replacement must preserve its chat generation")
    setDrops()
    engine = new(groups)
    engine:Start()
    start(806)
    groups:Join(1, "Party-D", {1}, clock + 0.1)
    clock = clock + 0.2
    setDrops(drop(807, clock))
    emitDrop(engine, 807)
    assert(#row == 2 and row[1].groupID == 3 and row[2].groupID == 4,
        "nearby identical items from different groups must not replace each other")
    groups = ns.History.NewGroups({})
    setDrops()
    engine = new(groups)
    engine:Start()
    local t = clock
    groups:Join(1, "Party-Z", {1}, secret)
    clock = secret
    start(991)
    clock = t + 0.1
    setDrops(drop(991, t))
    emitDrop(engine, 991)
    assert(#row == 1 and row[1].capture == "history" and not row[1].groupID,
        "a masked join and chat clock must still allow one archive-only native replacement")
    setDrops()
    engine = new(groups)
    engine:Start()
    clock = secret
    start(993)
    clock = t + 0.3
    setDrops(drop(993, clock))
    emitDrop(engine, 993)
    assert(#row == 1 and row[1].capture == "history" and row[1].groupID == 1,
        "a recovered native clock must classify a matching unclocked chat roll")
    local history = C_LootHistory
    C_LootHistory = nil
    engine = new(groups)
    engine:Start()
    start(992)
    assert(#row == 1 and row[1].capture == "chat" and row[1].groupID == 1,
        "a chat-only client must retain its observed group without a loot history clock")
    C_LootHistory = history
end
do
    local groups = ns.History.NewGroups({})
    setDrops()
    engine = new(groups)
    engine:Start()
    groups:Join(1, "Party-Z", {1}, clock)
    advance(0.25)
    groups:Request(1, "Party-Y", clock)
    local join = groups.pending
    advance(0.25)
    local started = GetTime()
    GetActiveLootRollIDs = function() return {991} end
    GetLootRollTimeLeft = function() return 10000 - (GetTime() - started) * 1000 end
    links[991] = nil
    engine:HandleEvent("START_LOOT_ROLL", 991, 10000)
    assert(groups:Join(1, "Party-Y", {1}, join.clock))
    join.confirmed = groups.id
    local item = drop(991, clock)
    item.allPassed = true
    setDrops(item)
    emitDrop(engine, 991)
    links[991] = link
    advance(0.25)
    assert(#row == 1 and row[1].capture == "history" and row[1].groupID == 2,
        "a late link must not duplicate a completed roll after group confirmation")
end
for _, route in ipairs({"winner", "marker", "separate", "no guid"}) do
    setDrops()
    local capture = new()
    capture:Start()
    local winner = roll("Myself", "WARRIOR", 0, 74)
    winner.playerGUID, winner.isSelf, winner.isWinner = secret, false, true
    if route == "no guid" then winner.playerGUID = nil end
    local reported = route == "winner" and winner or nil
    if route == "separate" or route == "no guid" then reported = roll("Myself", "WARRIOR", 0, 74) end
    local item = drop(995, clock, {winner}, reported)
    setDrops(item)
    emitDrop(capture, 995)
    local saved = row[1]
    assert(saved and saved.done and saved.winner == "Myself")
    local function mine()
        return ns.History.IsPlayerWin(saved, "Myself Ember", "Myself", "WARRIOR", "Player-Self")
    end
    assert(saved.wonByPlayer == false and not mine(), "a missing winner GUID restored a namesake to My wins: " .. route)
    winner.playerGUID = "Player-Self"
    emitDrop(capture, 995)
    assert(mine(), "a corrected GUID must take precedence over a stale self flag")
    winner.playerGUID = secret
    emitDrop(capture, 995)
    assert(mine(), "masked data must not overturn a confirmed identity in the archive")
end
do
    setDrops()
    local capture = new()
    capture:Start()
    wall = math.ceil(wall)
    local winner = roll("Myself", "WARRIOR", 0, 91)
    winner.playerGUID, winner.isSelf = "Player-Other", false
    local item = drop(994, clock, {winner}, winner)
    setDrops(item)
    roster.player[5] = secret
    emitDrop(capture, 994)
    for i = 1, 5 do advance(0.5) end
    roster.player[5] = "Player-Self"
    local saved = row[1]
    local function mineAfterReload()
        local day = "2026-11-14"
        local days = {[day] = {saved}}
        ns.History.NormalizeDays(days, function() return day end)
        assert(days[day][1] == saved)
        return ns.History.IsPlayerWin(saved, "Myself Ember", "Myself", "WARRIOR", "Player-Self")
    end
    assert(not mineAfterReload(), "a namesake's win must not become mine when session GUIDs expire")
    winner.isSelf = secret
    emitDrop(capture, 994)
    assert(not mineAfterReload(), "a masked self flag cannot remove the prior decision")
    winner.isSelf = false
    winner.playerGUID = "Player-Self"
    item.rollInfos[2] = roll("Myself Other", "WARRIOR", 5)
    emitDrop(capture, 994)
    assert(mineAfterReload(), "a corrected winner GUID must override the older self flag")
    winner.isSelf = nil
    item.rollInfos[2] = nil
    emitDrop(capture, 994)
    item.winner, item.allPassed = nil, true
    local pass = roll("Myself", "WARRIOR", 5)
    local other = roll("Myself", "WARRIOR", 5)
    other.playerGUID = "Player-Other"
    for _, partial in ipairs({secret, {}, {pass, secret}, {winner}, {other}, {roll("Myself", secret, 5)}}) do
        item.rollInfos = partial
        emitDrop(capture, 994)
        assert(saved.winnerValue == 91 and saved.rolls[1].isWinner and mineAfterReload(),
            "an incomplete or contradictory correction cannot erase the last confirmed result")
    end
    item.rollInfos = {pass}
    for _, partial in ipairs({secret, {}, {playerName = secret, playerGUID = secret}, {playerName = "Myself"}}) do
        item.winner = partial
        emitDrop(capture, 994)
        assert(saved.rolls[1].isWinner and mineAfterReload() and #ns.History.GroupWins({saved}) == 1,
            "a partial winner table cannot authorize a conflicting all-pass roster")
    end
    item.winner, item.rollInfos = winner, {winner}
    winner.roll = 93
    emitDrop(capture, 994)
    assert(saved.winnerValue == 93, "a complete winner correction takes priority over an old all-pass flag")
    item.rollInfos = {other}
    item.winner = nil
    oldEntry = saved
    capture = new()
    capture:Start()
    oldEntry = nil
    assert(saved.rolls[1].isWinner and mineAfterReload(), "a namesake's Pass cannot erase my win after reload")
    roster.player[5] = secret
    emitDrop(capture, 994)
    roster.player[5] = "Player-Self"
    assert(saved.rolls[1].isWinner, "wait for a readable player identity before discarding a confirmed win")
    pass.playerGUID = "Player-Self"
    item.rollInfos = {pass}
    emitDrop(capture, 994)
    assert(saved.done and saved.allpassed and not saved.winner and not saved.winnerClass
        and not saved.winnerValue and not saved.winnerType and saved.rolls[1].type == "pass"
        and not mineAfterReload() and #ns.History.GroupWins({saved}) == 0,
        "a complete all-pass correction must replace the old winner in both History and Summary")
    for _, flag in ipairs({secret, false}) do
        local disputed = roll("Myself", "WARRIOR", secret, secret)
        disputed.playerGUID = "Player-Self"
        item.winner, item.rollInfos, item.allPassed = disputed, {disputed}, flag
        emitDrop(capture, 994)
        assert(saved.allpassed and not saved.winner and not saved.rolls[1].isWinner and not mineAfterReload(),
            "a masked winner cannot turn a confirmed Pass into a win")
        disputed.state, disputed.isWinner = 5, true
        emitDrop(capture, 994)
        assert(saved.allpassed and not saved.winner and not mineAfterReload(), "a Pass cannot win")
        item.winner = nil
        emitDrop(capture, 994)
        assert(saved.allpassed and not saved.winner and #ns.History.GroupWins({saved}) == 0,
            "a stale winner marker on a Pass cannot overwrite all-pass")
    end
    winner.playerGUID = "Player-Other"
    item.winner, item.rollInfos, item.allPassed = winner, {winner}, false
    emitDrop(capture, 994)
    assert(not saved.allpassed and saved.winnerValue == 93 and not mineAfterReload())
    saved.inspections = {Myself = {guid = "Player-Other", atDrop = true, links = {link}}}
    item.winner, item.allPassed = nil, true
    other.playerGUID = "Player-Third"
    item.rollInfos = {other}
    oldEntry = saved
    capture = new()
    capture:Start()
    oldEntry = nil
    assert(saved.winnerValue == 93, "a restored inspection rules out another namesake's Pass")
    other.playerGUID = "Player-Other"
    emitDrop(capture, 994)
    assert(saved.allpassed and not saved.winner)
    local masked = drop(995, clock, {}, {playerName = secret, playerGUID = secret})
    masked.allPassed = true
    setDrops(masked)
    emitDrop(capture, 995)
    assert(#row == 1 and row[1].allpassed, "a partial winner table must not swallow a new drop")
    masked.winner, masked.rollInfos, masked.allPassed = winner, {winner}, false
    emitDrop(capture, 995)
    assert(#row == 1 and not row[1].allpassed and row[1].winnerValue == 93)
end
-- A conflicting winner and vote cannot invalidate gear for either namesake.
do
    assert(loadfile(addonPath .. "/DropInspections.lua"))("LootRollsPlus", ns)
    setDrops()
    local capture = new()
    capture:Start()
    local vote = roll("Myself", "WARRIOR", 0)
    vote.playerGUID = "Player-Original"
    local item = drop(207, clock, {vote})
    setDrops(item)
    emitDrop(capture, 207)
    local saved = row[1]
    local store = ns.CreateDropInspections({capture = capture}, nil, nil, function() return true end)
    local snapshot = {links = {link}, at = wall, count = 1}
    assert(store.SaveInspection(saved, vote.playerName, vote.playerClass, vote.playerGUID, snapshot, vote.playerGUID, true))
    local function refresh()
        emitDrop(capture, 207)
        store.Update(saved, true)
    end
    for _, state in ipairs({4, 5}) do
        local disputed, alternate = roll("Myself", "WARRIOR", state), roll("Myself", "WARRIOR", state)
        alternate.playerGUID = "Player-Other"
        item.winner, item.rollInfos = disputed, {alternate}
        for _, identity in ipairs({vote.playerGUID, secret}) do
            disputed.playerGUID = identity
            refresh()
            assert(not saved.done and capture:GetParticipantGUID(saved, "Myself", "invalidate") == false)
            assert(saved.inspections and saved.inspections.Myself == snapshot, "conflicting Pass discarded gear")
        end
        item.winner, item.rollInfos = nil, {vote}
        refresh()
        assert(capture:GetParticipantGUID(saved, "Myself") == vote.playerGUID and saved.inspections.Myself == snapshot)
    end
    vote.state, item.allPassed = 5, true
    refresh()
    assert(saved.allpassed and saved.inspections.Myself == snapshot)
    local winner, other = roll("Myself", "WARRIOR", 0, 89), roll("Myself", "WARRIOR", 5)
    winner.playerGUID, other.playerGUID = vote.playerGUID, "Player-Other"
    item.winner, item.allPassed, item.rollInfos = winner, false, {other}
    refresh()
    assert(saved.allpassed and not saved.winner and saved.rolls[1].type == "pass")
    assert(capture:GetParticipantGUID(saved, "Myself") == false
        and capture:GetParticipantGUID(saved, "Myself", "invalidate") == false)
    assert(saved.inspections and saved.inspections.Myself == snapshot)
    item.rollInfos = {winner}
    refresh()
    assert(saved.winnerValue == 89 and saved.inspections.Myself == snapshot)
    winner.playerGUID = other.playerGUID
    refresh()
    assert(not (saved.inspections and saved.inspections.Myself), "a confirmed replacement must invalidate old gear")
end

-- A saved snapshot can still prove a change of winner after session GUIDs disappear.
do
    setDrops()
    local capture = new()
    capture:Start()
    local winner = roll("Myself", "WARRIOR", 0, 99)
    winner.playerGUID, winner.isSelf = "Player-Self", true
    local item = drop(208, clock, {winner}, winner)
    setDrops(item)
    emitDrop(capture, 208)
    local saved = row[1]
    local ui = {capture = capture}
    local store = ns.CreateDropInspections(ui, nil, nil, function() return true end)
    local snapshot = {links = {link}, at = wall, count = 1}
    assert(saved.wonByPlayer and store.SaveInspection(saved, winner.playerName, winner.playerClass,
        winner.playerGUID, snapshot, winner.playerGUID, true))
    oldEntry, roster.player[5] = saved, secret
    winner.playerGUID, winner.isSelf, winner.roll = "Player-Other", false, 97
    ui.capture = new()
    ui.capture:Start()
    oldEntry = nil
    store.Update(saved, true)
    for i = 1, 5 do advance(0.5) end
    roster.player[5] = "Player-Self"
    assert(saved.winnerValue == 97 and not (saved.inspections and saved.inspections.Myself))
    assert(not ns.History.IsPlayerWin(saved, "Myself Ember", "Myself", "WARRIOR", "Player-Self"),
        "a namesake inherited the previous winner's personal result across reloads")
end

-- Reload can replace a winner with a namesake before the score is readable.
-- Only the same player may keep their old score.
for _, case in ipairs({
    {wasMine = false, mine = true, gear = true},
    {wasMine = false, mine = true},
    {wasMine = true, mine = false},
    {wasMine = true, mine = false, masked = true},
    {wasMine = false, mine = true, masked = true},
    {wasMine = false, mine = true, masked = true, unmarked = true},
    {wasMine = true, mine = false, masked = true, unmarked = true},
    {wasMine = true, mine = true, masked = true, stale = true},
    {wasMine = true, mine = true},
    {wasMine = false, mine = false},
}) do
    setDrops()
    local capture = new()
    capture:Start()
    local winner = roll("Myself", "WARRIOR", 0, 98)
    winner.playerGUID, winner.isSelf = case.wasMine and "Player-Self" or "Player-Other", case.wasMine and not case.stale
    local item = drop(209, clock, {winner}, winner)
    setDrops(item)
    emitDrop(capture, 209)
    local saved = row[1]
    assert(saved.wonByPlayer == case.wasMine)
    local ui = {capture = capture}
    local store = ns.CreateDropInspections(ui, nil, nil, function() return true end)
    if case.gear then
        local snapshot = {links = {link}, at = wall, count = 1}
        assert(store.SaveInspection(saved, winner.playerName, winner.playerClass, winner.playerGUID, snapshot, winner.playerGUID, true))
    end
    oldEntry = saved
    if case.masked then roster.player[5] = secret end
    winner.playerGUID, winner.isSelf, winner.roll = case.mine and "Player-Self" or "Player-Other", case.mine, nil
    if case.unmarked then winner.isSelf = nil end
    if case.stale then winner.isSelf = false end
    ui.capture = new()
    ui.capture:Start()
    oldEntry = nil
    store.Update(saved, true)
    roster.player[5] = "Player-Self"
    for i = 1, 5 do advance(0.5) end
    local score = case.mine == case.wasMine and 98 or nil
    assert(saved.wonByPlayer == case.mine and saved.winnerValue == score, "a namesake inherited a personal verdict or score")
    assert(#saved.rolls == 1 and saved.rolls[1].value == score and saved.rolls[1].isWinner,
        "the restored roster must agree with the updated winner before the score arrives")
    assert(ns.History.IsPlayerWin(saved, "Myself Ember", "Myself", "WARRIOR", "Player-Self") == case.mine)
    assert(#ns.History.GroupWins({saved}) == 1)
    winner.roll = 80
    emitDrop(ui.capture, 209)
    assert(saved.winnerValue == 80 and saved.rolls[1].value == 80)
end

-- Neither a delayed player GUID nor an expired retry may splice a new score
-- onto the previous owner's personal verdict in the saved archive.
for _, mine in ipairs({true, false}) do
    setDrops()
    local capture = new()
    capture:Start()
    local hero = roll("Myself", "WARRIOR", 0, 98)
    hero.playerGUID, hero.isSelf = mine and "Player-Other" or "Player-Self", not mine
    local item = drop(210, clock, {hero}, hero)
    setDrops(item)
    emitDrop(capture, 210)
    local saved = row[1]
    hero.playerGUID, hero.isSelf, hero.roll = mine and "Player-Self" or "Player-Other", mine, 97
    oldEntry, roster.player[5] = saved, secret
    capture = new()
    capture:Start()
    oldEntry = nil
    local function verifyPending()
        assert(capture:GetParticipantGUID(saved, "Myself") == false, "pending ownership must block personal attribution")
        assert(saved.winnerValue == 98 and saved.rolls[1].value == 98 and saved.wonByPlayer == (not mine),
            "an unverified score overwrote the last confirmed winner")
    end
    verifyPending()
    local candidate = hero.playerGUID
    hero.playerGUID = nil
    advance(0.5)
    verifyPending()
    hero.playerGUID = secret
    advance(0.5)
    verifyPending()
    item.winner, item.rollInfos = nil, {}
    for i = 1, 4 do advance(0.5) end
    verifyPending()
    item.winner, item.rollInfos, hero.playerGUID = hero, {hero}, candidate
    roster.player[5] = "Player-Self"
    emitDrop(capture, 210)
    assert(saved.winnerValue == 97 and saved.rolls[1].value == 97 and saved.wonByPlayer == mine)
end

-- Reject a disputed victory without discarding changes to participant identity.
for _, mask in ipairs({"both", "winner", "vote", "roster", "changed"}) do
    setDrops()
    local capture = new()
    capture:Start()
    local pass = roll("Myself", "WARRIOR", 5)
    pass.playerGUID = "Player-Other"
    local item = drop(201, clock, {pass})
    item.allPassed = true
    setDrops(item)
    emitDrop(capture, 201)
    local saved = row[1]
    local function guid(_, name) return capture:GetParticipantGUID(saved, name) end
    local function mine()
        return ns.History.IsPlayerWin(saved, "Myself Ember", "Myself", "WARRIOR", "Player-Self", guid)
    end
    local pending = roll("Myself", "WARRIOR", secret, secret)
    local vote = roll("Myself", "WARRIOR", secret, secret)
    if mask == "changed" then
        pending.playerGUID, vote.playerGUID = "Player-Next", "Player-Next"
    else
        if mask == "both" or mask == "winner" then pending.playerGUID = secret end
        if mask == "both" or mask == "vote" then vote.playerGUID = secret end
    end
    local updates = #notices
    item.allPassed, item.winner, item.rollInfos = secret, pending, mask == "roster" and secret or {vote}
    emitDrop(capture, 201)
    assert(saved.allpassed and not saved.winner and saved.rolls[1].type == "pass")
    assert(#notices > updates and not notices[#notices].new, "identity did not refresh: " .. mask)
    if mask == "changed" then
        assert(capture:GetParticipantGUID(saved, "Myself", "invalidate") == "Player-Next")
    else
        assert(guid(nil, "Myself") == false, "hidden identity leaked: " .. mask)
    end
    if mask == "both" or mask == "roster" then
        item.winner, item.allPassed, item.rollInfos = nil, true, {}
        emitDrop(capture, 201)
    end
    local bare = roll("Myself", "WARRIOR", 0, 89)
    item.allPassed, item.winner, item.rollInfos = false, bare, {bare}
    emitDrop(capture, 201)
    assert(guid(nil, "Myself") == false and not mine(), "a name cannot resolve a hidden identity: " .. mask)
    bare.isWinner = true
    emitDrop(capture, 201)
    assert(saved.allpassed and not saved.winner, "a bare marker cannot claim a disputed participant: " .. mask)
    oldEntry = saved
    capture = new()
    capture:Start()
    oldEntry = nil
    assert(saved.allpassed and not mine(), "reload must preserve a disputed result: " .. mask)
    bare.playerGUID = "Player-Self"
    emitDrop(capture, 201)
    assert(mine() and guid(nil, "Myself") == "Player-Self" and saved.winnerValue == 89)
    if mask == "changed" then
        bare.playerGUID, bare.roll = "Player-Next", 97
        oldEntry, roster.player[5] = saved, secret
        capture = new()
        capture:Start()
        oldEntry, roster.player[5] = nil, "Player-Self"
        assert(not ns.History.IsPlayerWin(saved, "Myself Ember", "Myself", "WARRIOR", nil, guid),
            "a stale personal win cannot override a new identity while our GUID is unreadable")
        advance(0.5)
        assert(saved.wonByPlayer == false and not mine(), "the retry must correct the archived verdict")
    end
end

for _, scenario in ipairs({"empty", "confirmed", "matching", "delayed roster", "delayed winner", "pending"}) do
    setDrops()
    local capture = new()
    capture:Start()
    local winner = roll("Somebody", "PALADIN", 0, 91)
    winner.playerGUID = "Player-Member"
    local item = drop(996, clock, {}, winner)
    setDrops(item)
    if scenario == "confirmed" then
        item.rollInfos = {winner}
        emitDrop(capture, 996)
        item.rollInfos = {}
    elseif scenario == "pending" then
        item.rollInfos, item.winner = {roll("Priest", "PRIEST", 4)}, nil
        emitDrop(capture, 996)
        item.rollInfos, item.winner = {}, winner
    elseif scenario == "matching" then
        item.rollInfos = {winner}
    elseif scenario == "delayed winner" then
        item.winner = {playerName = secret, playerGUID = secret}
    end
    item.allPassed = true
    emitDrop(capture, 996)
    if scenario == "delayed roster" then item.rollInfos = {winner} end
    if scenario == "delayed winner" then item.winner = winner end
    for i = 1, 5 do advance(0.5) end
    local saved = row[1]
    assert(#row == 1 and saved.done and not saved.allpassed and saved.winner == "Somebody"
        and saved.winnerType == "need" and saved.winnerValue == 91 and #ns.History.GroupWins(row) == 1,
        "a complete winner must survive a stale all-pass flag: " .. scenario)
    if scenario == "confirmed" or scenario == "matching" or scenario == "delayed roster" then
        assert(saved.rolls[1] and saved.rolls[1].isWinner, "lost a confirmed roster: " .. scenario)
    end
end
do
    setDrops()
    local capture = new()
    capture:Start()
    local weak = roll("Somebody", "PALADIN", 0, 91)
    local item = drop(997, clock, {}, weak)
    item.allPassed = true
    setDrops(item)
    emitDrop(capture, 997)
    assert(row[1].allpassed and not row[1].winner, "a name and score alone do not prove identity")
    weak.playerGUID = "Player-Member"
    for _, state in ipairs({4, 5, secret, 0}) do
        weak.state = state
        if state == 0 then weak.roll = secret end
        emitDrop(capture, 997)
        assert(row[1].allpassed and not row[1].winner, "a partial result cannot override all-pass")
    end
end
print("Capture tests passed")
