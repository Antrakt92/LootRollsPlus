local _, ns = ...
local isSecret = issecretvalue or function() return false end

local function stripColor(value)
    return value:match("^|c%x%x%x%x%x%x%x%x(.*)|r$")
        or value:match("^|cn[%w_]+:(.*)|r$") or value
end

function ns.ParseLootItemLink(value)
    if isSecret(value) or type(value) ~= "string" or value:find("%c") then return end
    local identity = stripColor(value):match("^|H(item:%d+[^|]*)|h%[[^|]+%]|h$")
    if identity then return value, identity end
end

function ns.GetItemLinkIdentity(value)
    local _, identity = ns.ParseLootItemLink(value)
    return identity
end

function ns.ParseLootPlayerName(value)
    if isSecret(value) or type(value) ~= "string" or value == "" then return end
    local plain = stripColor(value)
    local name = plain:match("^|Hplayer:([^:|]+)[^|]*|h%[[^|%]]+%]|h$") or plain
    if not name:find("[%c|]") then return name end
end
