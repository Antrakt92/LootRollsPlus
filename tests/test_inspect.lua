local root = arg[1] or "."
local ns = {}
local drop = "|cff00ff00|Hitem:123::::::::|h[Drop]|h|r"
local weapon = "|cff00ff00|Hitem:456::::::::|h[Weapon]|h|r"
local offhand = "|cff00ff00|Hitem:457::::::::|h[Off hand]|h|r"
local restricted = {}
function issecretvalue(value) return value == restricted end
local members = { player = {"Self", "P", "MAGE"}, party1 = {"Other Mage", "A", "MAGE"} }
local location, combat, requests, clock = "INVTYPE_WEAPON", false, 0, 10
local timers, reads = {}, {}
function UnitGUID(unit) return members[unit] and members[unit][2] end
function UnitName(unit) return members[unit] and members[unit][1]:match("^%S+") end
function UnitClass(unit) return "", members[unit] and members[unit][3] end
function GetNumGroupMembers() return 2 end
function IsInRaid() return false end
function InCombatLockdown() return combat end
function CanInspect(unit, ...)
    return members[unit] ~= nil and select("#", ...) == 0
end
function NotifyInspect(unit) assert(unit == "party1"); requests = requests + 1 end
function GetTime() return clock end
function time() return 3000 end
function GetInventorySlotInfo(name)
    return ({ MainHandSlot = 16, SecondaryHandSlot = 17, Finger0Slot = 11, Finger1Slot = 12 })[name]
end
function GetInventoryItemLink(unit, slot)
    reads[#reads + 1] = {unit, slot}
    return slot == 16 and weapon or slot == 17 and offhand or nil
end
NameUtil = {GetUnmodifiedUnitFullName = function(unit) return members[unit] and members[unit][1] end}
C_Item = {GetItemInfoInstant = function() return 123, nil, nil, location end}
C_Timer = {After = function(_, callback) timers[#timers + 1] = callback end}
assert(loadfile(root .. "/API.lua"))("LootRollsPlus", ns)
assert(loadfile(root .. "/LootLink.lua"))("LootRollsPlus", ns)
assert(loadfile(root .. "/Capture.lua"))("LootRollsPlus", ns)
assert(loadfile(root .. "/Inspect.lua"))("LootRollsPlus", ns)
local inspect = ns.NewInspect()
local status, result, resultGUID
local function receive(state, items, guid) status, result, resultGUID = state, items, guid end

assert(ns.HasInspectSlot(drop))
location = ""
assert(not ns.HasInspectSlot(drop), "trade goods must not offer an inspect action")
location = nil
local hasSlot, pendingSlot = ns.HasInspectSlot(drop)
assert(not hasSlot and pendingSlot, "cold metadata can become equippable")
location = "INVTYPE_WEAPON"

assert(inspect:Request(drop, "Other", "MAGE", receive) == "absent")
assert(inspect:Request(drop, "Other Mage", "ROGUE", receive) == "absent")
assert(inspect:Request(drop, "Self", "MAGE", receive) == nil and status == "ready")
assert(result.at == 3000 and result.links[1] == weapon and result.links[2] == offhand and requests == 0)
assert(resultGUID == "P" and not result.guid, "the identity is returned separately from the snapshot")

assert(inspect:Request(drop, "Other Mage", "MAGE", receive) == "loading" and requests == 1)
assert(inspect:Request(drop, "Other Mage", "MAGE", receive) == "busy")
local whilePending
assert(inspect:Request(drop, "Self", "MAGE", function(state, snapshot)
    assert(state == "ready")
    whilePending = snapshot
end) == nil)
assert(whilePending.links[1] == weapon and requests == 1)
inspect:Ready("wrong")
inspect:Ready(restricted)
assert(#reads == 4)
inspect:Ready("A")
assert(#reads == 6 and reads[5][1] == "party1" and status == "ready" and result.count == 2)
assert(resultGUID == "A" and not result.guid)
timers[1]()
assert(status == "ready")

clock = 13
assert(inspect:Request(drop, "Other Mage", "MAGE", receive) == "loading")
members.party1[2] = "B"
inspect:Ready("A")
assert(status == "unavailable" and not result and #reads == 6)
assert(not resultGUID)
clock = 16
assert(inspect:Request(drop, "Other Mage", "MAGE", receive) == "loading")
timers[3]()
assert(status == "timeout" and not result)
inspect:Ready("B")
assert(#reads == 6)

combat = true
assert(inspect:Request(drop, "Other Mage", "MAGE", receive) == "combat")
combat = false
InspectFrame = {IsShown = function() return true end}
assert(inspect:Request(drop, "Other Mage", "MAGE", receive) == "inspectOpen")
location = "INVTYPE_NON_EQUIP"
assert(inspect:Request(drop, "Self", "MAGE", receive) == "unsupported")

InspectFrame = nil
PlayerSpellsFrame = {GetInspectUnit = function() return "target" end}
location = "INVTYPE_WEAPON"
clock = 19
assert(inspect:Request(drop, "Other Mage", "MAGE", receive) == "inspectOpen")
PlayerSpellsFrame = nil
assert(inspect:Request(drop, "Other Mage", "MAGE", receive) == "loading")
PlayerSpellsFrame = {GetInspectUnit = function() return "target" end}
inspect:Ready("B")
assert(status == "unavailable" and not result and #reads == 6)
PlayerSpellsFrame = nil

local priorItemInfo = C_Item.GetItemInfoInstant
C_Item.GetItemInfoInstant = function() return 999, nil, nil, "INVTYPE_WEAPON" end
assert(inspect:Request(drop, "Self", "MAGE", receive) == "unsupported")
C_Item.GetItemInfoInstant = priorItemInfo

-- Camelot's namespace must work without deprecated global slot APIs.
C_PaperDollInfo, GetInventorySlotInfo = {GetInventorySlotInfo = GetInventorySlotInfo}, nil
function GetInventoryItemLink(_, slot) if slot == 16 then return weapon end end
function GetInventoryItemID(_, slot) if slot == 16 then return 456 end end
assert(inspect:Request(drop, "Self", "MAGE", receive) == nil and status == "ready")
assert(result.links[1] == weapon and result.links[2] == nil and result.empty[2] == true)
function GetInventoryItemID() return 456 end
inspect:Request(drop, "Self", "MAGE", receive)
assert(status == "ready" and result.empty[2] == nil, "an equipped item with an uncached link is unknown")
function GetInventoryItemID() error("Inventory ID unavailable") end
inspect:Request(drop, "Self", "MAGE", receive)
assert(status == "ready" and result.empty[2] == nil)
function GetInventoryItemID() return nil end
function GetInventoryItemLink(_, slot) return slot == 16 and weapon or restricted end
inspect:Request(drop, "Self", "MAGE", receive)
assert(status == "ready" and result.empty[2] == nil, "a restricted item link must stay unknown")
function GetInventoryItemLink(_, slot) if slot == 16 then return weapon end end
clock = 22
assert(inspect:Request(drop, "Other Mage", "MAGE", receive) == "loading")
inspect:Ready("B")
assert(status == "ready" and result.empty[2] == nil, "remote nil must remain unknown")

members.player[1] = "Self Player"
assert(inspect:Request(drop, "Self", "MAGE", receive) == nil and status == "ready")
members.party1[1] = "Self Other"
assert(inspect:Request(drop, "Self", "MAGE", receive) == "absent")
assert(inspect:Request(drop, "Self Player", "MAGE", receive) == nil and status == "ready")

-- Known native identities cannot fall back to a different character, even
-- when the replacement has exactly the same name and class.
members.party1[1], members.party1[2] = "Other Mage", "B"
clock = 25
local before = requests
assert(inspect:Request(drop, "Other Mage", "MAGE", receive, "A") == "absent")
assert(inspect:Request(drop, "Other Mage", "MAGE", receive, restricted) == "absent")
assert(inspect:Request(drop, "Other Mage", "MAGE", receive, "") == "absent")
assert(inspect:Request(drop, "Other Mage", "WARRIOR", receive, "B") == "absent")
assert(inspect:Request(drop, "Different Name", "MAGE", receive, "B") == "absent")
assert(inspect:Request(drop, "Self", "MAGE", receive, "B") == "absent")
assert(requests == before)

assert(inspect:Request(drop, "Self", "MAGE", receive, "P") == nil and status == "ready")
assert(inspect:Request(drop, "Other", "MAGE", receive) == "absent")
assert(inspect:Request(drop, "Other", "MAGE", receive, "B") == "loading")
inspect:Ready("A")
assert(status == "ready" and result.empty[2] == true, "a different GUID must not replace the self inspection")
inspect:Ready("B")
assert(status == "ready" and result.links[1] == weapon and result.empty[2] == nil)
assert(requests == before + 1)

clock = 28
local normalCanInspect = CanInspect
function CanInspect()
    members.party1[2] = "B-Replacement"
    return true
end
assert(inspect:Request(drop, "Other Mage", "MAGE", receive, "B") == "unavailable")
assert(requests == before + 1, "a recycled unit token must not reach NotifyInspect")
CanInspect, members.party1[2] = normalCanInspect, "B"
assert(inspect:Request(drop, "Other Mage", "MAGE", receive, "B") == "loading")
inspect:Ready("B")
assert(status == "ready")

clock = 31
local cancelledResults = 0
local function receiveCancelled() cancelledResults = cancelledResults + 1 end
assert(inspect:Request(drop, "Other Mage", "MAGE", receiveCancelled, "B") == "loading")
inspect:CancelPending()
inspect:Ready("B")
timers[#timers]()
assert(cancelledResults == 0, "leaving the world must discard both inspect results and timeouts")
assert(inspect:Request(drop, "Other Mage", "MAGE", receiveCancelled, "B") == "busy",
    "cancellation still respects the global inspect throttle")

clock = 34
local standardNotifyInspect = NotifyInspect
function NotifyInspect(unit)
    standardNotifyInspect(unit)
    inspect:Ready("B")
end
assert(inspect:Request(drop, "Other Mage", "MAGE", receive, "B") == nil and status == "ready",
    "a result delivered by a NotifyInspect hook must not be replaced with a loading status")
NotifyInspect = standardNotifyInspect
-- Forever can still expose the complete name through UnitNameUnmodified
-- and its surname separator when NameUtil has no full name for the unit.
local standardNameUtil = NameUtil
local standardUnitName = UnitName
NameUtil = {GetUnmodifiedUnitFullName = function() return nil end}
UnitNameUnmodified = function(unit)
    if unit == "party1" then return "Other", "Mage" end
    return standardUnitName(unit)
end
Constants = {CharacterNameSeparatorConsts = {CHARACTERNAME_SURNAME_SEPARATOR = " "}}
do
    local original = NameUtil
    NameUtil = {GetUnmodifiedUnitFullName = function(unit) return standardUnitName(unit) end}
    local partial = ns.NewInspect()
    assert(partial:Request(drop, "Other", "MAGE", receive) == "absent",
        "a bare NameUtil result cannot authorize inspection when a surname is available")
    assert(ns.GetLootPlayerNames("party1") == "Other Mage")
    assert(partial:Request(drop, "Other Mage", "MAGE", receive) == "loading")
    partial:Ready("B")
    assert(status == "ready" and resultGUID == "B")
    local separator = Constants
    Constants = nil
    local unknownSeparator = ns.NewInspect()
    assert(unknownSeparator:Request(drop, "Other", "MAGE", receive) == "absent")
    assert(unknownSeparator:Request(drop, "Other", "MAGE", receive, "B") == "loading")
    unknownSeparator:Ready("B")
    assert(status == "ready" and resultGUID == "B")
    Constants = separator
    NameUtil = original
end
clock = 37
assert(ns.GetLootPlayerNames("party1") == "Other Mage")
assert(inspect:Request(drop, "Other Mage", "MAGE", receive, "A") == "absent")
assert(inspect:Request(drop, "Other Mage", "MAGE", receive, "B") == "loading",
    "a verified participant with a reconstructed full name can still be inspected")
inspect:Ready("B")
assert(status == "ready" and resultGUID == "B")
NameUtil, UnitNameUnmodified, Constants = standardNameUtil, nil, nil

do
    local surname = "Mage"
    UnitNameUnmodified = function(unit)
        if unit == "party1" then return restricted, surname end
        return standardUnitName(unit)
    end
    Constants = {CharacterNameSeparatorConsts = {CHARACTERNAME_SURNAME_SEPARATOR = " "}}
    local before = requests
    local partial = ns.NewInspect()
    members.party1[1] = "Other"
    assert(partial:Request(drop, "Other", "MAGE", receive) == "absent")
    members.party1[1] = "Other Mage"
    local separators = Constants.CharacterNameSeparatorConsts
    separators.CHARACTERNAME_SURNAME_SEPARATOR = nil
    assert(partial:Request(drop, "Other Mage", "MAGE", receive) == "absent")
    separators.CHARACTERNAME_SURNAME_SEPARATOR = " "
    for _, hidden in ipairs({restricted, "Other", "age"}) do
        surname = hidden
        assert(partial:Request(drop, "Other Mage", "MAGE", receive) == "absent")
    end
    surname = "Mage"
    members.party2 = {"Other Mage", "C", "MAGE"}
    GetNumGroupMembers = function() return 3 end
    assert(partial:Request(drop, "Other Mage", "MAGE", receive) == "absent")
    members.party2 = nil
    GetNumGroupMembers = function() return 2 end
    assert(requests == before, "ambiguous or incomplete names must not start an inspection")
    assert(partial:Request(drop, "Other Mage", "MAGE", receive) == "loading",
        "a unique full name with a matching visible surname survives a hidden first name")
    partial:Ready("B")
    assert(status == "ready" and resultGUID == "B" and requests == before + 1)
    members.party2 = {"Third Mage", "C", "MAGE"}
    GetNumGroupMembers = function() return 3 end
    UnitNameUnmodified = function(unit)
        if unit == "party1" or unit == "party2" then return restricted, "Mage" end
        return standardUnitName(unit)
    end
    local distinct = ns.NewInspect()
    assert(distinct:Request(drop, "Other Mage", "MAGE", receive) == "loading",
        "another confirmed full name with a hidden first name must not block inspection")
    distinct:Ready("B")
    assert(status == "ready" and resultGUID == "B")
    members.party2[1] = "Other Mage"
    assert(ns.NewInspect():Request(drop, "Other Mage", "MAGE", receive) == "absent")
    members.party2[1] = "Third Other"
    assert(ns.NewInspect():Request(drop, "Other Mage", "MAGE", receive) == "absent",
        "a mismatched surname cannot exclude a competing member")
    members.party2 = nil
    GetNumGroupMembers = function() return 2 end
    separators.CHARACTERNAME_SURNAME_SEPARATOR = ". "
    members.party1[1] = "Other. Mage"
    local custom = ns.NewInspect()
    assert(custom:Request(drop, "Other. Mage", "MAGE", receive) == "loading")
    custom:Ready("B")
    assert(status == "ready" and resultGUID == "B")
    members.party1[1] = "Other Mage"
    UnitNameUnmodified, Constants = nil, nil
end

clock = 40
local readsBeforeLateResult = #reads
local lateResults = 0
assert(inspect:Request(drop, "Other Mage", "MAGE", function(state, items, guid)
    lateResults = lateResults + 1
    receive(state, items, guid)
end, "B") == "loading")
local expiredTimer = timers[#timers]
clock = 46
inspect:Ready("B")
assert(status == "timeout" and not result and not resultGUID and #reads == readsBeforeLateResult,
    "an overdue result must expire even if its timeout callback has not been dispatched")
expiredTimer()
assert(lateResults == 1, "an overdue result and its timeout must complete the request only once")

members.player[1], members.party1[1] = "Self", "Self Other"
assert(inspect:Request(drop, "Self", "MAGE", receive) == "absent",
    "an unverified bare name can refer to either an exact name or another member's first name")
assert(inspect:Request(drop, "Self", "MAGE", receive, "P") == nil and status == "ready" and resultGUID == "P",
    "a verified GUID still identifies the exact player in the same group")
members.party1[3] = restricted
assert(inspect:Request(drop, "Self", "MAGE", receive) == "absent",
    "an unreadable class cannot rule out a same-name candidate")
members.party1[2], members.party1[3] = restricted, "MAGE"
assert(inspect:Request(drop, "Self", "MAGE", receive) == "absent",
    "an unreadable GUID cannot rule out a same-name candidate")
members.party1[2] = "B"
members.party1[3] = "WARRIOR"
assert(inspect:Request(drop, "Self", "MAGE", receive) == nil and status == "ready" and resultGUID == "P",
    "a verified class can exclude the other first name")

members.party1[3] = "MAGE"
NameUtil = {GetUnmodifiedUnitFullName = function(unit)
    if unit == "player" then return "Self" end
end}
UnitNameUnmodified = function(unit)
    return "Self", unit == "party1" and restricted or nil
end
assert(inspect:Request(drop, "Self", "MAGE", receive) == "absent",
    "an unreadable surname cannot rule out a same-name candidate")
assert(inspect:Request(drop, "Self", "MAGE", receive, "P") == nil and status == "ready" and resultGUID == "P",
    "the verified GUID disambiguates the match even when another surname is unreadable")
NameUtil, UnitNameUnmodified = standardNameUtil, nil

do
    local masked = ns.NewInspect()
    members.party1 = {"Other Mage", "B", "MAGE"}
    members.party2 = {restricted, "C", "MAGE"}
    GetNumGroupMembers = function() return 3 end
    UnitNameUnmodified = function(unit)
        if unit == "party2" then return restricted end
        return UnitName(unit)
    end
    local before = requests
    assert(masked:Request(drop, "Other Mage", "MAGE", receive) == "absent" and requests == before,
        "a hidden name cannot rule out a competing group member")
    assert(masked:Request(drop, "Other Mage", "MAGE", receive, "B") == "loading",
        "the expected GUID still disambiguates the visible participant")
    masked:Ready("B")
    assert(status == "ready" and resultGUID == "B")
    members.party2[3] = "WARRIOR"
    local classMatch = ns.NewInspect()
    assert(classMatch:Request(drop, "Other Mage", "MAGE", receive) == "loading",
        "a known different class rules out the member whose name is hidden")
    classMatch:Ready("B")
    UnitNameUnmodified = nil
end

do
    local masked = ns.NewInspect()
    members.party1 = {"Other Mage", "B", "MAGE"}
    members.party2 = {"Other", "C", "MAGE"}
    UnitNameUnmodified = function(unit)
        if unit == "party2" then return "Other", restricted end
        return UnitName(unit)
    end
    local before = requests
    assert(masked:Request(drop, "Other Mage", "MAGE", receive) == "absent" and requests == before,
        "a first-name fallback must not rule out a hidden surname")
    members.party2[1] = nil
    assert(masked:Request(drop, "Other Mage", "MAGE", receive) == "absent" and requests == before,
        "a hidden surname can match an otherwise exact full name")
    assert(masked:Request(drop, "Other Mage", "MAGE", receive, "B") == "loading",
        "the exact GUID resolves an unreadable competing surname")
    masked:Ready("B")
    assert(status == "ready" and resultGUID == "B")
    UnitNameUnmodified = nil
end

do
    local moved = ns.NewInspect()
    members.party1 = {"Other Mage", "B", "MAGE"}
    members.party2 = {"Second Mage", "C", "MAGE"}
    GetNumGroupMembers = function() return 3 end
    local inspectedUnit
    GetInventoryItemLink = function(unit, slot)
        inspectedUnit = unit
        if slot == 16 then return weapon end
    end
    assert(moved:Request(drop, "Other Mage", "MAGE", receive) == "loading")
    members.party1, members.party2 = members.party2, members.party1
    moved:Ready("B")
    assert(status == "ready" and resultGUID == "B" and inspectedUnit == "party2",
        "an in-flight inspect survives a roster reorder of the same player")
end

do
    local changingWorld = ns.NewInspect()
    members.party1, members.party2 = {"Other Mage", "B", "MAGE"}, nil
    GetNumGroupMembers = function() return 2 end
    clock = 50
    local cancelledResults, newResults = 0, 0
    local function onNewResult() newResults = newResults + 1 end
    assert(changingWorld:Request(drop, "Other Mage", "MAGE", function()
        cancelledResults = cancelledResults + 1
    end, "B") == "loading")
    changingWorld:CancelPending()
    clock = 53
    assert(changingWorld:Request(drop, "Other Mage", "MAGE", onNewResult, "B") == "busy",
        "a cancelled request must retain its event slot until the old response arrives or times out")
    changingWorld:Ready("C")
    assert(changingWorld:Request(drop, "Other Mage", "MAGE", onNewResult, "B") == "busy",
        "an unrelated response must not free a cancelled request")
    assert(changingWorld:Request(drop, "Self", "MAGE", receive, "P") == nil and status == "ready",
        "local equipment remains available while a remote request is draining")
    changingWorld:Ready("B")
    assert(cancelledResults == 0 and newResults == 0, "the old response must not complete a new request")
    assert(changingWorld:Request(drop, "Other Mage", "MAGE", onNewResult, "B") == "loading")
    changingWorld:Ready("B")
    assert(cancelledResults == 0 and newResults == 1)

    clock = 56
    assert(changingWorld:Request(drop, "Other Mage", "MAGE", onNewResult, "B") == "loading")
    changingWorld:CancelPending()
    clock = 61
    timers[#timers]()
    assert(newResults == 1 and changingWorld:Request(drop, "Other Mage", "MAGE", onNewResult, "B") == "loading",
        "a cancelled request without a response must expire without dispatching a callback")
end

do
    local recycled = ns.NewInspect()
    members.party1 = {"Other Mage", "B", "MAGE"}
    clock = 65
    function GetInventoryItemLink(unit, slot)
        if slot == 16 then
            members[unit] = {"Different Mage", "C", "MAGE"}
            return weapon
        end
        return offhand
    end
    assert(recycled:Request(drop, "Other Mage", "MAGE", receive, "B") == "loading")
    recycled:Ready("B")
    assert(status == "unavailable" and not result and not resultGUID,
        "equipment read across a recycled party token must not be attributed to either player")
end

do
    local masked = ns.NewInspect()
    members.player, members.party1 = {"Self", "P", "MAGE"}, {"Self Other", "B", "MAGE"}
    GetInventoryItemLink = function() return weapon end
    local before = requests
    GetNumGroupMembers = function() return restricted end
    assert(masked:Request(drop, "Self", "MAGE", receive) == "absent",
        "an unknown group size cannot rule out another player with the same first name")
    assert(masked:Request(drop, "Self", "MAGE", receive, "P") == nil and resultGUID == "P")
    GetNumGroupMembers = function() return 2 end
    IsInRaid = function() return restricted end
    members.party1, members.raid1 = nil, members.party1
    assert(masked:Request(drop, "Self", "MAGE", receive) == "absent",
        "an unreadable raid flag cannot prove the party roster is complete")
    IsInRaid = function() return false end
    members.party1 = {"Other", "B", "MAGE"}
    UnitNameUnmodified = function(unit)
        if unit == "party1" then return "Other", restricted end
        return UnitName(unit)
    end
    assert(masked:Request(drop, "Other", "MAGE", receive) == "absent" and requests == before,
        "a first-name fallback with a restricted surname cannot authorize a name-only inspection")
    assert(masked:Request(drop, "Other", "MAGE", receive, "B") == "loading")
    masked:Ready("B")
    assert(status == "ready" and resultGUID == "B")
end

print("Inspect tests passed")
