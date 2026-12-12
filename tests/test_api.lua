local root = arg[1] or "."
local restricted = {}
function issecretvalue(value) return value == restricted end

local ns = {}
assert(loadfile(root .. "/API.lua"))("LootRollsPlus", ns)

assert(ns.CleanValue(false, "boolean") == false)
assert(ns.CleanValue(0, "number") == 0)
assert(ns.CleanValue("6", "number") == nil)
assert(ns.CleanValue(restricted, "table") == nil)
assert(ns.IsFiniteNumber(0) == true)
assert(ns.IsFiniteNumber("6") == false and ns.IsFiniteNumber(restricted) == false)
for _, number in ipairs({ 0 / 0, math.huge, -math.huge }) do
    assert(ns.CleanValue(number, "number") == nil)
    assert(ns.IsFiniteNumber(number) == false)
end

local function lookup(value) return value, "extra result" end
local readable, value = ns.TryReadAPI(lookup, nil)
assert(readable == true and value == nil)
readable, value = ns.TryReadAPI(lookup, false)
assert(readable == true and value == false)
assert(select("#", ns.TryReadAPI(lookup, false)) == 2)

local function failed() error("unavailable") end
assert(ns.TryReadAPI(nil) == false)
assert(ns.TryReadAPI(failed) == false)
assert(ns.TryReadAPI(lookup, restricted) == false)
assert(ns.ReadAPI(lookup, false) == false)
assert(type(ns.ReadAPI(nil)) == "nil")
assert(type(ns.ReadAPI(failed)) == "nil")
assert(type(ns.ReadAPI(lookup, restricted)) == "nil")

local count, raid = 40, true
function GetNumGroupMembers() return count end
function IsInRaid() return raid end
local size, inRaid = ns.ReadGroupRoster()
assert(size == 40 and inRaid == true)
for _, invalid in ipairs({restricted, false, "2", 0 / 0, math.huge, -1, 1.5, 41}) do
    count = invalid
    assert(ns.ReadGroupRoster() == nil)
end
count, raid = 2, restricted
assert(ns.ReadGroupRoster() == nil)
for solo = 0, 1 do
    count = solo
    size, inRaid = ns.ReadGroupRoster()
    assert(size == solo and inRaid == false)
end

print("WoW API response tests passed")
