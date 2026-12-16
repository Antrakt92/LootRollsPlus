local _, ns = ...
local isSecret = issecretvalue or function() return false end

local function stripColor(value)
    return value:match("^|c%x%x%x%x%x%x%x%x(.*)|r$")
        or value:match("^|cn[%w_]+:(.*)|r$") or value
end

function ns.ParseLootItemLink(value)
    if isSecret(value) or type(value) ~= "string" or value:find("%c") then return end
    local identity, digits, suffix = stripColor(value):match("^|H(item:(%d+)([^|]*))|h%[[^|]+%]|h$")
    if not identity or (suffix ~= "" and suffix:sub(1, 1) ~= ":") then return end
    local id = tonumber(digits)
    if id and id > 0 and id < math.huge then return value, identity, id end
end

function ns.GetItemLinkIdentity(value)
    local _, identity = ns.ParseLootItemLink(value)
    return identity
end

function ns.GetLootItemID(value)
    local _, _, id = ns.ParseLootItemLink(value)
    return id
end

function ns.LootSurnameSeparator()
    local constants = _G.Constants and _G.Constants.CharacterNameSeparatorConsts
    local separator = constants and ns.CleanValue(constants.CHARACTERNAME_SURNAME_SEPARATOR, "string")
    if separator and separator ~= "" then return separator end
end

function ns.LootFirstName(name)
    local separator = ns.LootSurnameSeparator()
    local start = separator and name:find(separator, 1, true)
    if start then name = name:sub(1, start - 1) end
    return name:match("^[^%s%-]+")
end

function ns.ParseLootPlayerName(value)
    if isSecret(value) or type(value) ~= "string" or value == "" then return end
    local plain = stripColor(value)
    local name = plain:match("^|Hplayer:([^:|]+)[^|]*|h%[[^|%]]+%]|h$") or plain
    if not name:find("[%c|]") then return name end
end
