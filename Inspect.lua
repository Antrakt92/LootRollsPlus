local _, ns = ...
local isSecret = issecretvalue or function() return false end
local INSPECT_TIMEOUT = 5

local slotsByType = {
    INVTYPE_HEAD = {"HeadSlot"}, INVTYPE_NECK = {"NeckSlot"}, INVTYPE_SHOULDER = {"ShoulderSlot"},
    INVTYPE_CLOAK = {"BackSlot"}, INVTYPE_CHEST = {"ChestSlot"}, INVTYPE_ROBE = {"ChestSlot"},
    INVTYPE_WRIST = {"WristSlot"}, INVTYPE_HAND = {"HandsSlot"}, INVTYPE_WAIST = {"WaistSlot"},
    INVTYPE_LEGS = {"LegsSlot"}, INVTYPE_FEET = {"FeetSlot"}, INVTYPE_BODY = {"ShirtSlot"},
    INVTYPE_TABARD = {"TabardSlot"}, INVTYPE_FINGER = {"Finger0Slot", "Finger1Slot"},
    INVTYPE_TRINKET = {"Trinket0Slot", "Trinket1Slot"},
    INVTYPE_WEAPON = {"MainHandSlot", "SecondaryHandSlot"},
    INVTYPE_2HWEAPON = {"MainHandSlot"}, INVTYPE_WEAPONMAINHAND = {"MainHandSlot"},
    INVTYPE_WEAPONOFFHAND = {"SecondaryHandSlot"}, INVTYPE_SHIELD = {"SecondaryHandSlot"},
    INVTYPE_HOLDABLE = {"SecondaryHandSlot"}, INVTYPE_RELIC = {"RangedSlot"},
    INVTYPE_RANGED = {"RangedSlot"}, INVTYPE_RANGEDRIGHT = {"RangedSlot"}, INVTYPE_THROWN = {"RangedSlot"},
}

local tryRead, read = ns.TryReadAPI, ns.ReadAPI

local function slotNames(link)
    local itemID = ns.GetLootItemID(link)
    if not itemID or not C_Item or type(C_Item.GetItemInfoInstant) ~= "function" then return end
    local ok, actualID, _, _, location = pcall(C_Item.GetItemInfoInstant, link)
    if not ok or isSecret(actualID) or isSecret(location) then return end
    if actualID == nil or (actualID == itemID and location == nil) then return nil, true end
    if actualID == itemID and type(location) == "string" then
        return slotsByType[location]
    end
end

function ns.HasInspectSlot(link)
    local slots, pending = slotNames(link)
    return slots ~= nil, pending
end

local function confirmedSeparator(full, surname)
    local separator = full and surname and ns.LootSurnameSeparator()
    if not separator then return end
    local ending = separator .. surname
    if #full > #ending and full:sub(-#ending) == ending then return separator end
end

local function nameMatch(unit, name, expectedGUID)
    local full, short, restricted, surname = ns.GetLootPlayerNames(unit)
    if full == name then
        -- NameUtil may return only the first name when the surname is hidden.
        if not expectedGUID and restricted and (not short or short == name) then
            -- A visible surname can confirm that NameUtil supplied the full name.
            if not confirmedSeparator(full, surname) then return "unverified" end
        end
        if short == name and surname then return "short" end
        return "exact"
    end
    if not short then
        -- A different confirmed full name rules out a full-name match only.
        local separator = confirmedSeparator(full, surname)
        if separator and name:find(separator, 1, true) then return end
        return "unverified"
    end
    if restricted then
        if short == name or ((not full or full == short) and ns.MatchesHiddenLootSurname(name, short)) then
            return "unverified"
        end
        return
    end
    if short ~= name then return end
    if not full and not surname then return "exact" end
    return "short"
end

local function findMember(name, class, expectedGUID)
    if isSecret(name) or type(name) ~= "string" or name == "" then return end
    if isSecret(class) or (class ~= nil and type(class) ~= "string") then return end
    if isSecret(expectedGUID) or (expectedGUID ~= nil
        and (type(expectedGUID) ~= "string" or expectedGUID == "")) then return end
    local result, guid, multiple, selfShortGUID, unverifiedMatch
    local selfGUID = read(UnitGUID, "player")
    local function consider(unit)
        local candidate = unit == "player" and selfGUID or read(UnitGUID, unit)
        if unit ~= "player" and selfGUID and candidate == selfGUID then return end
        if expectedGUID and candidate ~= expectedGUID then return end
        local match = nameMatch(unit, name, expectedGUID)
        if not match then return end
        if class then
            local ok, _, classFile = pcall(UnitClass, unit)
            if not ok or isSecret(classFile) or type(classFile) ~= "string" or classFile == "" then
                unverifiedMatch = true
                return
            end
            if classFile ~= class then return end
        end
        if match == "unverified" or type(candidate) ~= "string" or candidate == "" then
            unverifiedMatch = true
            return
        end
        if match == "short" and not expectedGUID then
            if unit == "player" then
                selfShortGUID = candidate
            else
                unverifiedMatch = true
            end
            return
        end
        if guid and guid ~= candidate then multiple = true end
        result, guid = unit, candidate
    end
    local count, raid = ns.ReadGroupRoster()
    if not count and not expectedGUID then return end
    consider("player")
    if count then
        for i = 1, raid and count or count - 1 do
            consider((raid and "raid" or "party") .. i)
        end
    end
    if multiple or unverifiedMatch or (selfShortGUID and guid) then return end
    if selfShortGUID then return "player", selfShortGUID end
    return result, guid
end

-- Freeze the identity before yielding to a mouse release, a timer, or
-- item data. An unresolved name must not become a match just by waiting.
function ns.InspectMemberGUID(name, class, guid)
    if guid ~= nil or not name then return guid end
    local _, member = findMember(name, class)
    return member or false
end

local function equipment(unit, names, canProveEmpty)
    local slotInfo = C_PaperDollInfo and C_PaperDollInfo.GetInventorySlotInfo or GetInventorySlotInfo
    local links, empty = {}, {}
    for i, name in ipairs(names) do
        local slot = read(slotInfo, name)
        if type(slot) == "number" and slot > 0 and slot < math.huge and slot % 1 == 0 then
            local known, link = tryRead(GetInventoryItemLink, unit, slot)
            if ns.GetItemLinkIdentity(link) then
                links[i] = link
            elseif known and link == nil and canProveEmpty then
                local idKnown, id = tryRead(GetInventoryItemID, unit, slot)
                if idKnown and (id == nil or id == 0) then empty[i] = true end
            end
        end
    end
    if next(links) or next(empty) then
        return { at = time(), links = links, count = #names, empty = empty }
    end
end

local function blizzardInspectActive()
    if InspectFrame and (read(InspectFrame.IsShown, InspectFrame) == true
        or type(read(InspectFrame.GetInspectUnit, InspectFrame)) == "string") then return true end
    -- The unit popup uses NotifyInspect for talent inspection as well.
    return PlayerSpellsFrame and type(read(PlayerSpellsFrame.GetInspectUnit, PlayerSpellsFrame)) == "string"
end

function ns.NewInspect()
    local pending, lastRequest
    local inspect = {}

    function inspect:Request(item, name, class, onResult, expectedGUID)
        local names = slotNames(item)
        if not names then return "unsupported" end
        local unit, guid = findMember(name, class, expectedGUID)
        if not unit then return "absent" end
        if guid == read(UnitGUID, "player") then
            local result = equipment("player", names, true)
            onResult(result and "ready" or "noData", result, result and guid)
            return
        end
        -- A retry must target this member even when the roll only supplied a name.
        if pending then return "busy", guid end
        if blizzardInspectActive() then return "inspectOpen", guid end
        if read(InCombatLockdown) ~= false then return "combat", guid end
        if read(CanInspect, unit) ~= true then return "unavailable", guid end
        local now = GetTime()
        if lastRequest and now - lastRequest < 2 then return "busy", guid end
        if read(UnitGUID, unit) ~= guid then return "unavailable", guid end
        local request = { unit = unit, guid = guid, name = name, class = class, slots = names, onResult = onResult,
            deadline = now + INSPECT_TIMEOUT }
        pending, lastRequest = request, now
        local sent = pcall(NotifyInspect, unit)
        if pending ~= request then return end
        if not sent then
            pending = nil
            return "unavailable", guid
        end
        C_Timer.After(INSPECT_TIMEOUT, function()
            if pending ~= request then return end
            pending = nil
            if request.onResult then request.onResult("timeout") end
        end)
        return request.onResult and "loading", guid
    end

    function inspect:Ready(guid)
        local request = pending
        if not request or isSecret(guid) or type(guid) ~= "string" or guid ~= request.guid then return end
        pending = nil
        if not request.onResult then return end
        if GetTime() >= request.deadline then
            request.onResult("timeout")
            return
        end
        local unit = request.unit
        if read(UnitGUID, unit) ~= guid then
            unit = findMember(request.name, request.class, guid)
        end
        if not unit or read(UnitGUID, unit) ~= guid or blizzardInspectActive() then
            request.onResult("unavailable")
            return
        end
        local result = equipment(unit, request.slots)
        if read(UnitGUID, unit) ~= guid then
            request.onResult("unavailable")
            return
        end
        request.onResult(result and "ready" or "noData", result, result and guid)
    end

    function inspect:CancelPending()
        -- INSPECT_READY identifies the player, not the request. Drain the
        -- cancelled response (or its timeout) before issuing another request.
        if pending then pending.onResult = nil end
    end

    return inspect
end
