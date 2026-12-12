local _, ns = ...
local isSecret = _G.issecretvalue or function() return false end

local function isFiniteNumber(value)
    return not isSecret(value) and type(value) == "number" and value > -math.huge and value < math.huge
end
ns.IsFiniteNumber = isFiniteNumber

function ns.CleanValue(value, expectedType)
    if expectedType == "number" then
        if isFiniteNumber(value) then return value end
    elseif not isSecret(value) and type(value) == expectedType then
        return value
    end
end

-- A successful nil is meaningful for APIs that report an empty equipment slot.
local function tryRead(method, ...)
    if type(method) ~= "function" then return false end
    local ok, value = pcall(method, ...)
    if not ok or isSecret(value) then return false end
    return true, value
end
ns.TryReadAPI = tryRead

function ns.ReadAPI(method, ...)
    local _, value = tryRead(method, ...)
    return value
end

-- A missing roster cannot rule out another player with the same name.
-- Solo counts identify the player even if the group type is unavailable.
function ns.ReadGroupRoster()
    local count = ns.ReadAPI(GetNumGroupMembers)
    if not isFiniteNumber(count) or count < 0 or count > 40 or count % 1 ~= 0 then return end
    local raid = ns.CleanValue(ns.ReadAPI(IsInRaid), "boolean")
    if count > 1 and raid == nil then return end
    return count, raid == true
end
