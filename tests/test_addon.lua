-- Drives the actual TOC in order with a minimal WoW event and widget model.
local root = arg[1] or "."
local frames, timers, tooltip = {}, {}, {}
local timerNow = 0
function GetTime() return timerNow end
local noop = function() end
local widget = {}
local methods = {
    "SetBackdrop", "ClearAllPoints", "SetJustifyH", "SetWordWrap", "SetRotation",
    "SetHighlightTexture", "SetMovable", "RegisterForDrag",
    "StartMoving", "StopMovingOrSizing", "SetTextColor", "SetAllPoints",
    "SetFontObject", "SetMaxLines", "SetResizable", "SetNormalTexture", "SetAutoFocus", "SetHitRectInsets",
    "SetOrientation", "SetValueStep", "SetObeyStepOnDrag", "EnableMouseWheel",
}
for _, name in ipairs(methods) do widget[name] = noop end
function widget:SetUserPlaced(placed) self.userPlaced = placed end
function widget:SetDontSavePosition(value) self.skipClientLayout = value end
function widget:SetClampedToScreen(value) self.clamped = value end
function widget:SetFrameStrata(value) self.strata = value end
function widget:GetFrameStrata()
    return self.strata or (self.parent and self.parent:GetFrameStrata()) or "LOW"
end
function widget:SetWidth(w) self.width = w end
function widget:EnableMouse(enabled) self.mouseEnabled = enabled end
function widget:SetMouseMotionEnabled(enabled) self.motionEnabled = enabled end
function widget:SetBackdropBorderColor(...) self.border = {...} end
function widget:SetBackdropColor(...) self.background = {...} end
function widget:SetAlpha(alpha) self.alpha = alpha end
function widget:SetHeight(h) self.height = h end
function widget:SetSize(w, h) self.width, self.height = w, h end
function widget:GetWidth() return self.width end
function widget:GetHeight() return self.height end
function widget:SetTextInsets(left, right, top, bottom) self.textInsets = {left, right, top, bottom} end
function widget:GetTextInsets() return unpack(self.textInsets or {0, 0, 0, 0}) end
function widget:BottomLeftOffset(index)
    local point = self.lastPoint
    if point and point[1] == "BOTTOMLEFT" and point[2] == UIParent and point[3] == "BOTTOMLEFT" then
        return point[index]
    end
    -- Demo prompts have distinct, fixed vertical offsets from the screen bottom.
    if index == 5 and point and point[1] == "CENTER" and point[2] == UIParent and point[3] == "BOTTOM" then
        return point[5] - self.height / 2
    end
end
function widget:GetBottom() return self.mockBottom or self:BottomLeftOffset(5) end
function widget:GetTop()
    local bottom = self:BottomLeftOffset(5)
    return self.mockTop or (bottom and self.height and bottom + self.height)
end
function widget:GetCenter() return self.mockCenter end
function widget:GetLeft()
    return self.mockLeft or self:BottomLeftOffset(4) or ((self:GetName() or ""):match("^LootRollsPlusLive") and 500)
end
function widget:GetRight()
    local left = self:BottomLeftOffset(4)
    return self.mockRight or (left and self.width and left + self.width) or ((self:GetName() or ""):match("^LootRollsPlusLive") and 777)
end
function widget:GetEffectiveScale() return self.mockScale or 1 end
function widget:GetName() return self.name end
function widget:GetParent() return self.parent end
function widget:SetPoint(...) self.lastPoint = {...} end
function widget:RegisterForClicks(...) self.registeredClicks = {...} end
function widget:GetPoint() return "TOPLEFT", UIParent, "TOPLEFT", 10, -10 end
function widget:StartSizing(direction) self.sizingDirection = direction end
function widget:SetResizeBounds(...) self.resizeBounds = {...} end
function widget:GetStringWidth() return #self.value * 6 end
function widget:GetUnboundedStringWidthForText(text)
    local plain = text:gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", ""):gsub("|A.-|a", "XX")
    return #plain * (self.mockGlyphWidth or 6)
end
function widget:SetMaxLetters(limit) self.maxLetters = limit end
function widget:SetText(value)
    if self.maxLetters and type(value) == "string" then value = value:sub(1, self.maxLetters) end
    if self.value == value then return end
    self.value = value
    if self.scripts and self.scripts.OnTextChanged then self.scripts.OnTextChanged(self, false) end
end
function widget:SetFocus() self.focused = true end
function widget:ClearFocus() self.focused = false end
function widget:SetOwner(owner) self.tooltipOwner = owner end
function widget:SetHyperlink(link)
    if self.failNextHyperlink or self.failHyperlink then
        self.failNextHyperlink = nil
        self:Hide()
        return false
    end
    self.tooltipLink = link
    return true
end
function widget:ClearLines()
    self.tooltipLink, self.value, self.footer, self.doubleLines, self.plainLines = nil, nil, nil, {}, {}
end
function widget:AddLine(value)
    self.footer = value
    self.plainLines[#self.plainLines + 1] = setmetatable({value = value}, {__index = widget})
end
function widget:NumLines() return self.plainLines and #self.plainLines or 0 end
function widget:GetLeftLine(index) return self.plainLines and self.plainLines[index] end
function widget:GetRightLine(index) return self.rightLines and self.rightLines[index] end
function widget:AddDoubleLine(label, value) self.doubleLines[#self.doubleLines + 1] = {label, value} end
function widget:ProcessInfo(info)
    assert(info.getterName == "GetHyperlink")
    self.excludedLines = info.excludeLines
    if not self:SetHyperlink(info.getterArgs[1]) then return false end
    info.tooltipPostCall(self)
    self:Show()
    return true
end
function widget:SetTexture(value) self.texture = value end
function widget:SetVertexColor(...) self.vertexColor = {...} end
function widget:AddMaskTexture(mask) self.mask = mask end
function widget:SetTexCoord(...) self.coords = {...} end
function widget:SetColorTexture(...) self.color = {...} end
function widget:SetScript(event, fn) self.scripts[event] = fn end
function widget:HookScript(event, fn)
    local previous = self.scripts[event]
    self.scripts[event] = function(self, ...)
        if previous then previous(self, ...) end
        fn(self, ...)
    end
end
function widget:GetScript(event) return self.scripts[event] end
function widget:RegisterEvent(event) self.events[event] = true end
function widget:UnregisterEvent(event) self.events[event] = nil end
function widget:SetScrollChild(child) self.scrollChild = child end
function widget:SetVerticalScroll(offset) self.verticalScroll = offset end
function widget:GetVerticalScroll() return self.verticalScroll or 0 end
function widget:GetVerticalScrollRange() return math.max(0, self.scrollChild:GetHeight() - self:GetHeight()) end
function widget:IsShown() return self.shown end
function widget:GetText() return self.value end
function widget:GetChecked() return self.checked end
function widget:SetMinMaxValues(minValue, maxValue) self.minValue, self.maxValue = minValue, maxValue end
function widget:SetValue(value)
    self.number = math.min(self.maxValue, math.max(self.minValue, value))
    if self.scripts.OnValueChanged then self.scripts.OnValueChanged(self, self.number) end
end
function widget:SetChecked(value) self.checked = value end
function widget:Enable() self.enabled = true end
function widget:Disable() self.enabled = false end
function widget:IsVisible()
    return self.shown and (not self.parent or self.parent:IsVisible())
end
function widget:SetShown(shown)
    if shown then self:Show() else self:Hide() end
end
function widget:Show()
    if not self.shown then
        self.shown = true
        if self.scripts.OnShow then self.scripts.OnShow(self) end
    end
end
function widget:Hide()
    if self.shown then
        self.shown = false
        if self.scripts.OnHide then self.scripts.OnHide(self) end
    end
end

local function newWidget(kind, parent)
    local result = setmetatable({kind = kind, parent = parent, shown = true, scripts = {}, events = {}, children = {}}, {__index = widget})
    if parent then parent.children[#parent.children + 1] = result end
    return result
end
function widget:CreateTexture() return newWidget("Texture", self) end
function widget:SetThumbTexture(path)
    self.thumb = self:CreateTexture()
    self.thumb:SetTexture(path)
end
function widget:GetThumbTexture() return self.thumb end
function widget:CreateMaskTexture() return newWidget("MaskTexture", self) end
function widget:CreateFontString()
    local text = newWidget("FontString", self)
    text.font, text.fontSize, text.fontFlags = "Fonts\\FRIZQT__.TTF", 12, ""
    return text
end
function widget:GetFont() return self.font, self.fontSize, self.fontFlags end
function widget:GetFontString() return self.fontString end
function widget:SetFont(path, size, flags)
    self.font, self.fontSize, self.fontFlags = path, size, flags
end
function widget:GetHighlightTexture() return newWidget("Texture", self) end
function CreateFrame(kind, name, parent, template)
    local frame = newWidget(kind, parent)
    frame.name = name
    if template == "UIPanelScrollFrameTemplate" then
        frame.ScrollBar = newWidget("Slider", frame)
    elseif template == "UIPanelButtonTemplate" then
        frame.fontString = frame:CreateFontString()
    end
    if kind == "EditBox" then frame:SetFont("Fonts\\FRIZQT__.TTF", 12, "") end
    frames[#frames + 1] = frame
    if name then _G[name] = frame end
    return frame
end

local function dispatch(event, ...)
    for _, frame in ipairs(frames) do
        if frame.events[event] then frame.scripts.OnEvent(frame, event, ...) end
    end
end

local function flushTimers()
    for i = #timers, 1, -1 do
        if timers[i].at <= timerNow then table.remove(timers, i).fn() end
    end
end

local function fire(event, ...)
    dispatch(event, ...)
    flushTimers()
end

local function tickLiveSource()
    for _, frame in ipairs(frames) do
        if frame.events.GAME_PAD_ACTIVE_CHANGED and frame:IsVisible() then
            frame:GetScript("OnUpdate")(frame, 0.2)
        end
    end
end

local function contains(value, fragment)
    assert(type(value) == "string" and value:find(fragment, 1, true),
        ("expected %q in %q"):format(fragment, tostring(value)))
end

local function nextVisibleRow(frame)
    for _, child in ipairs(frame.children) do
        if child.entry and child:IsShown() then return child end
    end
    error("no visible loot row")
end

local function visibleText(frame, out)
    out = out or {}
    if frame:IsVisible() then
        if frame.value then out[#out + 1] = frame.value end
        for _, child in ipairs(frame.children) do visibleText(child, out) end
    end
    return table.concat(out, "\n")
end

UIParent = newWidget("Frame")
UIParent:SetSize(1400, 900)
Minimap = newWidget("Frame", UIParent)
UISpecialFrames, StaticPopupDialogs, SlashCmdList = {}, {}, {}
YES, NO = "Yes", "No"
local popup
function StaticPopup_Show(key)
    assert(StaticPopupDialogs[key], "unknown popup: " .. key)
    popup = key
end
function wipe(tbl) for key in pairs(tbl) do tbl[key] = nil end return tbl end
function GetLocale() return "enUS" end
function UnitName() return "Self" end
function UnitClass() return "Paladin", "PALADIN" end
function UnitSex() return 2 end
function IsInGroup() return true end
function IsInRaid() return false end
function GetNumGroupMembers() return 1 end
local shift, insertedLink
function IsShiftKeyDown() return shift end
function ChatEdit_InsertLink(link) insertedLink = link end
local mouseFoci = {}
function GetMouseFoci() return mouseFoci end
local function mouseDown(button, ...)
    mouseFoci = {...}
    dispatch("GLOBAL_MOUSE_DOWN", button)
    mouseFoci = {}
end
local instanceID = 189
function GetInstanceInfo()
    local name, kind = "Outside", "none"
    if instanceID then name, kind = "Scarlet Monastery", "party" end
    return name, kind, 0, "", 5, 0, false, instanceID, 5
end
date, tinsert = os.date, table.insert
local wallTime, historyTime = os.time({year = 2026, month = 11, day = 14, hour = 12}), 200
function time(value) return value and os.time(value) or wallTime end
C_Timer = {After = function(delay, fn) timers[#timers + 1] = {at = timerNow + delay, fn = fn} end}
RAID_CLASS_COLORS = {PALADIN = {colorStr = "fff58cba"}, MAGE = {colorStr = "ff69ccf0"}}
LOCALIZED_CLASS_NAMES_MALE = {PALADIN = "Paladin", MAGE = "Mage"}
CLASS_ICON_TCOORDS = {PALADIN = {0, 0.25, 0, 0.25}, MAGE = {0.25, 0.5, 0, 0.25}}
local tooltipOwner, tooltipOnHide
function CreateAtlasMarkup(atlas, width, height, _, _, red, green, blue)
    if red then return ("|A:%s:%d:%d:0:0:%d:%d:%d|a"):format(atlas, height, width, red, green, blue) end
    return ("|A:%s:%d:%d:0:0|a"):format(atlas, height, width)
end
GameTooltip = {
    SetOwner = function(_, owner) tooltip, tooltipOwner = {}, owner end,
    IsOwned = function(_, owner) return tooltipOwner == owner end,
    IsShown = function() return tooltipOwner ~= nil end,
    SetHyperlink = function(_, link) tooltip[#tooltip + 1] = link end,
    AddLine = function(_, line) tooltip[#tooltip + 1] = line end,
    AddDoubleLine = function(_, left, right) tooltip[#tooltip + 1] = left .. " " .. right end,
    NumLines = function() return #tooltip end,
    GetLeftLine = function() end,
    GetRightLine = function() end,
    Show = noop,
    HookScript = function(_, event, hook)
        assert(event == "OnHide")
        tooltipOnHide = hook
    end,
    Hide = function()
        tooltipOwner = nil
        if tooltipOnHide then tooltipOnHide(GameTooltip) end
    end,
}
local cloth = "|cnIQ2:|Hitem:123::::::::|h[Cloth Robe]|h|r"
local shield = "|cnIQ2:|Hitem:130::::::::|h[Shield]|h|r"
C_Item = {
    GetItemIconByID = function() return 84 end,
    GetItemInfoInstant = function(link)
        if link == shield then return 130, "Armor", "Shield", "INVTYPE_SHIELD", 84, 4, 6 end
        return 123, "Armor", "Cloth", "INVTYPE_CHEST", 84, 4, 1
    end,
}
Enum = {
    EncounterLootDropRollState = {NeedMainSpec = 0, NeedOffSpec = 1, Transmog = 2, Greed = 3, NoRoll = 4, Pass = 5},
    ItemClass = {Weapon = 2, Armor = 4},
    ItemArmorSubclass = {Cloth = 1, Leather = 2, Mail = 3, Plate = 4, Shield = 6},
    ItemWeaponSubclass = {},
}
local drops = {}
local lootApiReads = 0
local function read(value)
    lootApiReads = lootApiReads + 1
    return value
end
C_LootHistory = {
    GetLootHistoryTime = function() return read(historyTime) end,
    GetAllEncounterInfos = function() return read({{encounterID = 20}}) end,
    GetInfoForEncounter = function() return read({encounterName = "Arcanist Doan"}) end,
    GetSortedInfoForDrop = function(_, key) return read(drops[key]) end,
    GetSortedDropsForEncounter = function() return read(drops) end,
}
function GetLootRollItemLink() return cloth end
LOOT_ROLL_NEED_SELF = "You have selected Need for: %s"
LOOT_ROLL_ROLLED_NEED = "Need Roll - %d for %s by %s"
LOOT_ROLL_YOU_WON = "You won: %s"

local dayKey = date("%Y-%m-%d", wallTime)
LootRollsInspectorDB = {days = {[dayKey] = {{link = cloth, t = wallTime - 20, winner = "AccountWide"}}}}
LootRollsInspectorCharDB = {days = {[dayKey] = {{
    link = cloth, t = wallTime - 10, winner = "LegacyPerson", done = true,
    rolls = {{name = "LegacyPerson", type = "greed", value = "99"}},
}}}}

local latestNS
local settingsCategory
Settings = {
    RegisterCanvasLayoutCategory = function(panel, name) return {panel = panel, name = name} end,
    RegisterAddOnCategory = function(category)
        assert(not settingsCategory, "Settings category registered twice")
        settingsCategory = category
    end,
}
SettingsPanel = newWidget("Frame", UIParent)
SettingsPanel:Hide()
function HideUIPanel(panel) panel:Hide() end

do
    local metadata = {}
    for line in io.lines(root .. "/LootRollsPlus.toc") do
        local key, value = line:match("^## (Category):%s*(.-)%s*$")
        if not key then key, value = line:match("^## (Group):%s*(.-)%s*$") end
        if key then
            assert(metadata[key] == nil, "duplicate TOC " .. key)
            metadata[key] = value
        end
    end
    assert(metadata.Category == "Antrakt92", "the AddOns list must show Loot Rolls Plus under Antrakt92")
    assert(metadata.Group == "LootRollsPlus", "Loot Rolls Plus must have its own AddOns list entry")
end

local function loadAddon(isReload)
    frames, timers = {}, {}
    settingsCategory = nil
    local namespace, count = {}, 0
    latestNS = namespace
    for line in io.lines(root .. "/LootRollsPlus.toc") do
        local file = line:match("^%s*([^#].-%.lua)%s*$")
        if file then
            assert(loadfile(root .. "/" .. file))("LootRollsPlus", namespace)
            count = count + 1
        end
    end
    assert(count >= 4 and LootRollsPlusFrame)
    local before = lootApiReads
    fire("ADDON_LOADED", "LootRollsPlus")
    fire("ZONE_CHANGED_NEW_AREA")
    fire("LOOT_HISTORY_UPDATE_DROP", 20, 1)
    assert(lootApiReads == before, "history APIs were read before PLAYER_ENTERING_WORLD")
    fire("PLAYER_ENTERING_WORLD", not isReload, isReload)
    assert(lootApiReads > before, "loot history was not initialized after entering the world")
end
do
    local originalWidth = widget.GetStringWidth
    function widget:GetStringWidth() return nil end
    loadAddon(false)
    assert(LootRollsPlusHistoryTab:GetWidth() > 14)
    widget.GetStringWidth = originalWidth
    latestNS.Appearance.Refresh()
    local width = LootRollsPlusHistoryTab:GetWidth()
    function widget:GetStringWidth() error("width unavailable") end
    latestNS.Appearance.Refresh()
    assert(LootRollsPlusHistoryTab:GetWidth() == width, "navigation icons keep their width without font metrics")
    widget.GetStringWidth = originalWidth
end

local legacy = nextVisibleRow(LootRollsPlusFrame)
do
    local original = C_Item.GetItemQualityColor
    local function redraw(link, tint)
        legacy.entry.link, LootRollsPlusDB.tintItems = link, tint
        LootRollsPlusFrame:RefreshListLayout()
        return legacy.rim
    end
    function C_Item.GetItemQualityColor(quality)
        if quality == 2 then return 0.1, 1, 0 end
        if quality == 3 then return 0, 0.5, 1 end
        if quality == 4 then return 1, 0/0, 1 end
        if quality == 6 then return 0, 255, 0 end
        error("unknown quality")
    end
    local rim = redraw(cloth, true)
    assert(rim:IsShown() and rim.color[1] == 0.1 and rim.color[2] == 1, "named quality link lost its border")
    SlashCmdList.LOOTROLLSPLUS("history")
    local archived = nextVisibleRow(LootRollsPlusHistoryScroll.scrollChild)
    assert(archived.rim:IsShown() and archived.rim.color[1] == 0.1)
    SlashCmdList.LOOTROLLSPLUS("history")
    assert(redraw(cloth:gsub("IQ2", "IQ3"), true):IsShown() and rim.color[3] == 1)
    assert(not redraw(cloth:gsub("IQ2", "IQ4"), true):IsShown())
    assert(not redraw(cloth:gsub("IQ2", "IQ5"), true):IsShown())
    assert(not redraw(cloth:gsub("IQ2", "IQ6"), true):IsShown())
    assert(not redraw(cloth, false):IsShown())
    C_Item.GetItemQualityColor = nil
    assert(redraw(cloth:gsub("nIQ2:", "ffff8000"), true):IsShown() and rim.color[2] == 128/255)
    assert(not redraw(cloth, true):IsShown(), "a recycled row kept the previous item's quality")
    C_Item.GetItemQualityColor = original
end
do
    local main = LootRollsPlusFrame
    assert(LootRollsPlusDB.compactItems and not legacy.left:IsShown(), "new profiles start with icons")
    assert(main:GetHeight() == 43, "compact row must not reserve a dungeon caption")
    local quick = LootRollsPlusQuickCompact
    quick:GetScript("OnEnter")(quick)
    contains(tooltip[1], "Show item names")
    quick:GetScript("OnClick")(quick)
    contains(tooltip[1], "Hide item names")
    quick:GetScript("OnLeave")(quick)
    assert(not LootRollsPlusDB.compactItems and legacy.left:IsShown())
    main:NormalizeDimensions(LootRollsPlusDB)
    assert(not LootRollsPlusDB.compactItems, "keep an explicit expanded preference")
    for _, tab in ipairs({LootRollsPlusOptionsTab, LootRollsPlusHistoryTab, LootRollsPlusSummaryTab}) do
        assert(tab.symbol:IsVisible() and tab:GetWidth() == 23)
        tab:GetScript("OnEnter")(tab)
        assert(GameTooltip:IsOwned(tab))
        tab:GetScript("OnLeave")(tab)
        assert(not GameTooltip:IsOwned(tab))
    end
end
contains(legacy.right.value, "Greed 99")
contains(legacy.player.value, "LegacyPerson")
do
    local function press(btn) btn:GetScript("OnClick")(btn) end
    local main, db = LootRollsPlusFrame, LootRollsPlusDB
    local normal = main:GetFrameStrata()
    for _, tab in ipairs({LootRollsPlusHistoryTab, LootRollsPlusSummaryTab, LootRollsPlusOptionsTab}) do
        press(tab)
        assert(main:GetFrameStrata() == "DIALOG" and tab:GetFrameStrata() == "DIALOG",
            "the whole window, including the header, must sit above HUD controls")
    end
    assert(LootRollsPlusOptionsFont:GetFrameStrata() == "DIALOG")
    assert(LootRollsPlusOptionsAppearancePicker:GetFrameStrata() == "FULLSCREEN_DIALOG")
    press(LootRollsPlusOptionsTab)
    press(LootRollsPlusSummaryTab)
    assert(main:GetFrameStrata() == normal and legacy:IsVisible(), "closing restores the ordinary list layer")
    for _, height in ipairs({false, 86}) do
        db.windowHeight = height or nil
        main:RefreshListLayout()
        press(LootRollsPlusOptionsTab)
        local handle = main.resize
        handle:GetScript("OnMouseDown")(handle, "LeftButton")
        main.options:Hide()
        handle:GetScript("OnMouseUp")(handle, "LeftButton")
        assert(db.windowHeight == (height or nil), "closing Options saved the height of a different tab")
    end
    db.windowHeight = nil
    main:RefreshListLayout()
    press(LootRollsPlusOptionsTab)
    assert(LootRollsPlusListSettings and LootRollsPlusListSettings:IsVisible(), "missing list settings")
    assert(main.background[4] >= 0.95, "Options must obscure text from underlying windows")
    do
        local style, back = LootRollsPlusListStyle, LootRollsPlusListSettings
        assert(style:IsVisible() and style.lastPoint[2] == back, "Style must be next to List settings in Options")
        press(style)
        assert(LootRollsPlusPresetMinimal:IsVisible() and not style:IsVisible())
        assert(not LootRollsPlusClearHistory:IsVisible() and not LootRollsPlusFreshGroup:IsVisible())
        press(back)
        assert(style:IsVisible() and LootRollsPlusClearHistory:IsVisible() and not LootRollsPlusPresetMinimal:IsVisible())
    end
    do
        local left, right = LootRollsPlusHoverShade.caption, LootRollsPlusTintItems
        local listen, reset = LootRollsPlusListen, LootRollsPlusResetSize
        assert(reset.lastPoint[2] == listen and reset.lastPoint[3] == "BOTTOMLEFT" and reset.lastPoint[4] == 0)
        assert(listen:GetWidth() == reset:GetWidth())
        reset.text.mockGlyphWidth = 19
        main.options:FitControls()
        assert(listen:GetWidth() == reset:GetWidth() and reset:GetWidth() >= 14 + reset.text:GetUnboundedStringWidthForText(reset.text:GetText()))
        assert(main:GetWidth() >= right.lastPoint[2] + reset:GetWidth() + 16)
        reset.text.mockGlyphWidth = nil
        local language, font = LootRollsPlusOptionsLanguage, LootRollsPlusOptionsFont
        left.mockGlyphWidth, language.label.mockGlyphWidth, font.label.mockGlyphWidth = 14, 14, 25
        main.options:FitControls()
        assert(right.lastPoint[2] > 28 + left:GetUnboundedStringWidthForText(left:GetText()))
        assert(language:GetWidth() >= 112 and font:GetWidth() >= 100)
        assert(main:GetWidth() >= right.lastPoint[2] + right.caption:GetStringWidth() + 28)
        left.mockGlyphWidth, language.label.mockGlyphWidth, font.label.mockGlyphWidth = nil, nil, nil
        main.options:FitControls()
        assert(main:GetWidth() == 305 and language:GetWidth() == 84 and font:GetWidth() == 84)
    end
    press(LootRollsPlusListSettings)
    assert(not LootRollsPlusClearHistory:IsVisible())
    do
        local preview = assert(LootRollsPlusSettingPreview, "missing list setting preview")
        local function event(button, name) button:GetScript(name)(button) end
        for _, name in ipairs({"FreshGroup", "CompactItems", "HoverShade", "TintItems", "LockList", "WinSound", "ResetSize", "Listen"}) do
            local button = _G["LootRollsPlus" .. name]
            local old = {}
            for key, value in pairs(db) do old[key] = value end
            event(button, "OnEnter")
            assert(preview:IsVisible() and preview.owner == button)
            local animate = preview:GetScript("OnUpdate")
            local off, on = unpack(preview.samples)
            if name == "CompactItems" then
                assert(on:GetWidth() < off:GetWidth())
                for i = 1, 2 do
                    assert(on.rows[i].label:GetText() == "" and off.rows[i].label:GetText() ~= "")
                    assert(on.rows[i].score:GetText() == off.rows[i].score:GetText())
                end
            elseif name == "TintItems" then
                for i = 1, 3 do
                    assert(on.rows[i].rim:IsShown() and not off.rows[i].rim:IsShown())
                    assert(on.rows[i].icon.texture == off.rows[i].icon.texture)
                end
            elseif name == "FreshGroup" then
                assert(off.rows[2]:IsShown() and not on.rows[2]:IsShown())
                assert(off.rows[1].label:GetText() == on.rows[1].label:GetText())
            elseif name == "HoverShade" then
                assert(not off:IsShown() and on:IsShown())
                local alpha = on.background[4]
                animate(preview, 1.6)
                assert(on.background[4] == 0.96 and alpha < 0.96)
                animate(preview, 1.6)
                assert(on.background[4] == alpha)
            elseif name == "LockList" then
                local x, fixed = off.lastPoint[4], on.lastPoint[4]
                animate(preview, 0.3)
                assert(off.lastPoint[4] ~= x and on.lastPoint[4] == fixed)
                assert(off.grip:IsShown() and not on.grip:IsShown())
            else
                assert(not animate and not off:IsShown() and not on:IsShown())
            end
            event(button, "OnLeave")
            assert(not preview:IsShown() and not preview:GetScript("OnUpdate"))
            for key, value in pairs(db) do assert(old[key] == value) end
            for key, value in pairs(old) do assert(db[key] == value) end
        end
        event(LootRollsPlusLockList, "OnEnter")
        event(LootRollsPlusHoverShade, "OnEnter")
        event(LootRollsPlusLockList, "OnLeave")
        assert(preview.owner == LootRollsPlusHoverShade)
        event(LootRollsPlusHoverShade, "OnHide")
        assert(not preview:IsShown())
    end
    LootRollsPlusFreshGroup:SetChecked(true)
    press(LootRollsPlusFreshGroup)
    LootRollsPlusCompactItems:SetChecked(true)
    press(LootRollsPlusCompactItems)
    press(LootRollsPlusListStyle)
    do
        local preview = assert(LootRollsPlusStylePreview, "Style needs a live list example")
        local minimal, gold = LootRollsPlusPresetMinimal, LootRollsPlusPresetBlizzard
        local bg, edge = db.listBackground, db.listEdge
        assert(preview:IsVisible() and preview.rows[2]:IsVisible())
        minimal:GetScript("OnEnter")(minimal)
        assert(preview.background[4] == 0.62 and preview.border[4] == 0)
        gold:GetScript("OnEnter")(gold)
        minimal:GetScript("OnLeave")(minimal)
        assert(preview.panelBorderSize == 2 and preview.background[4] == 0.98 and preview.corners[1]:IsVisible())
        assert(db.listBackground == bg and db.listEdge == edge and db.listOpacity == 96)
        gold:GetScript("OnLeave")(gold)
        assert(preview.background[4] == 0.96 and preview.panelBorderSize == 1)
    end
    press(LootRollsPlusPresetMinimal)
    assert(db.listBorder == 0 and db.listOpacity == 62)
    local minimal = db.listBackground
    assert(LootRollsPlusPresetMinimal.active and not LootRollsPlusPresetMidnight.active)
    do
        local page = LootRollsPlusBorder:GetParent()
        local counts = {listBackground = 0, listEdge = 0}
        for _, button in ipairs(page.children) do
            if button:GetWidth() == 11 and button:GetHeight() == 15 and button:GetScript("OnClick") then
                local key = button.lastPoint[5] == -25 and "listBackground" or "listEdge"
                counts[key] = counts[key] + 1
                local previous, border = db[key], db.listBorder
                button:GetScript("OnEnter")(button)
                assert(db[key] == previous and db.listBorder == border and LootRollsPlusStylePreview.owner == button)
                button:GetScript("OnLeave")(button)
                assert(not LootRollsPlusStylePreview.owner)
                press(button)
                assert(db[key] == counts[key], "swatch applied the wrong color")
                if key == "listEdge" then assert(db.listBorder == 1, "an invisible border must be restored") end
            end
        end
        assert(counts.listBackground == 15 and counts.listEdge == 15)
        for value = 0, 100 do
            LootRollsPlusOpacity:SetValue(value)
            assert(db.listOpacity == value and LootRollsPlusStylePreview.background[4] == value / 100)
        end
    end
    press(LootRollsPlusPresetBlizzard)
    assert(db.listBorder == 2 and db.listOpacity == 98 and main.corners[1]:IsVisible())
    local blizzard = db.listBackground
    press(LootRollsPlusPresetMidnight)
    assert(db.listBackground ~= minimal and db.listBackground ~= blizzard and minimal ~= blizzard)
    LootRollsPlusOpacity:SetValue(0)
    press(LootRollsPlusBorder)
    press(LootRollsPlusBorder)
    press(LootRollsPlusOptionsTab)
    assert(main.background[4] == 0 and main.border[4] == 0 and db.freshGroup)
    assert(main.band.color[4] == 0 and not main.corners[1]:IsShown())
    assert(legacy.icon:IsVisible() and not legacy.left:IsVisible() and legacy.player:IsVisible())
    press(LootRollsPlusHistoryTab)
    assert(main.background[4] >= 0.95 and main.border[4] == 1)
    press(LootRollsPlusHistoryTab)
    assert(main.background[4] == 0)
    press(LootRollsPlusOpenListSettings)
    press(LootRollsPlusListStyle)
    press(LootRollsPlusResetList)
    assert(db.freshGroup and db.compactItems and LootRollsPlusOpacity.number == 96)
    press(LootRollsPlusListSettings)
    assert(LootRollsPlusFreshGroup:IsVisible() and LootRollsPlusListStyle:IsVisible())
    LootRollsPlusCompactItems:SetChecked(false)
    press(LootRollsPlusCompactItems)
    LootRollsPlusFreshGroup:SetChecked(false)
    press(LootRollsPlusFreshGroup)
    press(LootRollsPlusListSettings)
    assert(LootRollsPlusClearHistory:IsVisible())
    press(LootRollsPlusOptionsTab)
    assert(legacy.left:IsVisible() and main.background[4] == 0.96 and main.border[4] == 1)
end
do
    local main, options = LootRollsPlusFrame, LootRollsPlusOptions
    local grip = LootRollsPlusResizeGrip
    local originalHeight = main:GetHeight()
    local tab = LootRollsPlusOptionsTab
    assert(options:GetParent() == main and tab and not options:IsShown())
    do
        local width, height = UIParent:GetWidth(), UIParent:GetHeight()
        UIParent:SetSize(930, 698)
        main.mockRight, main.mockTop = 1513, 840
        fire("DISPLAY_SIZE_CHANGED")
        local point = main.lastPoint
        assert(point[1] == "TOPRIGHT" and point[4] <= 930 and point[5] <= 698,
            "an old absolute anchor must not strand the window outside a smaller screen")
        main.mockRight, main.mockTop = 309, 90
        SlashCmdList.LOOTROLLSPLUS("history")
        point = main.lastPoint
        assert(point[1] == "TOPLEFT" and point[4] == 4 and point[5] >= main:GetHeight(),
            "at the left edge, expand from the fixed left side and keep the bottom visible")
        local historyTab = LootRollsPlusHistoryTab
        assert(point[4] + main:GetWidth() + (historyTab.lastPoint[4] or historyTab.lastPoint[2]) == 309 - 4,
            "expanding History to the right must leave all three tabs under the cursor")
        assert(not LootRollsPlusHistorySearchBox:IsShown())
        local function press(btn) btn:GetScript("OnClick")(btn) end
        press(LootRollsPlusHistorySearchButton)
        assert(LootRollsPlusHistorySearchBox:IsVisible())
        press(LootRollsPlusOptionsTab)
        press(LootRollsPlusListStyle)
        assert(main.lastPoint[5] >= main:GetHeight(), "Style preview must stay above the screen edge")
        press(historyTab)
        assert(LootRollsPlusHistory:IsVisible() and not LootRollsPlusHistorySearchBox:IsShown(),
            "a direct History click shows dates even after leaving a search for Options")
        SlashCmdList.LOOTROLLSPLUS("pos")
        point = main.lastPoint
        assert(point[1] == "TOPRIGHT" and point[3] == "CENTER" and point[4] == 930 / 2 - 8,
            "reset while in History must use the same right edge as the normal window")
        main.mockRight, main.mockTop = 510, 420
        fire("UI_SCALE_CHANGED")
        SlashCmdList.LOOTROLLSPLUS("history")
        main.mockRight, main.mockTop = nil, nil
        SlashCmdList.LOOTROLLSPLUS("pos")
        assert(main.lastPoint[1] == "CENTER" and 465 + main.lastPoint[4] + main:GetWidth() / 2 <= 930,
            "the reset position must leave Options and History accessible")
        UIParent:SetSize(width, height)
        SlashCmdList.LOOTROLLSPLUS("pos")
        assert(main.lastPoint[4] == 400)
    end
    tab:GetScript("OnClick")(tab)
    assert(options:IsVisible() and options.events.GLOBAL_MOUSE_DOWN)
    SlashCmdList.LOOTROLLSPLUS("histroy")
    assert(options:IsVisible() and not LootRollsPlusDB.hidden, "a typo must not hide the window")
    assert(originalHeight == 51 and not legacy:IsVisible() and grip:IsVisible())
    local function checkFooter(height)
        assert(main:GetHeight() == height and main.resizeBounds[2] == height, "unexpected space under Options")
    end
    checkFooter(150)
    for _, step in ipairs({{LootRollsPlusListSettings, 150}, {LootRollsPlusListStyle, 164},
        {LootRollsPlusListSettings, 150}, {LootRollsPlusListSettings, 150}}) do
        step[1]:GetScript("OnClick")(step[1])
        checkFooter(step[2])
    end
    mouseDown("LeftButton", LootRollsPlusShowLiveRolls)
    fire("PLAYER_ENTERING_WORLD", false, false)
    assert(options:IsVisible() and not legacy:IsVisible(), "a refresh exposed the list under Options")
    mouseDown("LeftButton", tab)
    assert(options:IsShown(), "Options must stay open until its button handles the click")
    tab:GetScript("OnClick")(tab)
    assert(not options:IsShown() and legacy:IsVisible())
    tab:GetScript("OnClick")(tab)
    mouseDown("RightButton", UIParent)
    assert(not options:IsShown() and not options.events.GLOBAL_MOUSE_DOWN)
    assert(legacy:IsVisible() and grip:IsVisible() and main:GetHeight() == originalHeight)
    tab:GetScript("OnClick")(tab)
    SlashCmdList.LOOTROLLSPLUS("")
    assert(not options:IsShown() and not main:IsShown())
    SlashCmdList.LOOTROLLSPLUS("config")
    assert(options:IsVisible(), "options must still be accessible when the list is hidden")
    fire("GROUP_ROSTER_UPDATE")
    assert(options:IsVisible() and LootRollsPlusDB.hidden, "roster updates must preserve explicitly opened Options")
    mouseDown("LeftButton", UIParent)
    assert(not options:IsShown() and not main:IsShown(), "closing options must respect the saved visibility")
    SlashCmdList.LOOTROLLSPLUS("history")
    fire("GROUP_ROSTER_UPDATE")
    fire("PLAYER_ENTERING_WORLD", false, false)
    assert(LootRollsPlusHistory:IsVisible() and LootRollsPlusDB.hidden, "explicit History must survive world updates")
    SlashCmdList.LOOTROLLSPLUS("config")
    assert(options:IsVisible() and not LootRollsPlusHistory:IsShown(), "the hidden list can switch from History to Options")
    SlashCmdList.LOOTROLLSPLUS("history")
    assert(LootRollsPlusHistory:IsVisible() and not options:IsShown(), "the hidden list can switch back to History")
    SlashCmdList.LOOTROLLSPLUS("history")
    assert(not main:IsShown() and LootRollsPlusDB.hidden)
    SlashCmdList.LOOTROLLSPLUS("")
    assert(main:IsVisible() and legacy:IsVisible())
    SlashCmdList.LOOTROLLSPLUS("history")
    SlashCmdList.LOOTROLLSPLUS("")
    assert(not LootRollsPlusHistory:IsShown() and not main:IsShown(), "the hide command must dismiss History")
    SlashCmdList.LOOTROLLSPLUS("")
    assert(main:IsVisible() and legacy:IsVisible())

    local groupState = IsInGroup
    IsInGroup = function() return false end
    tab:GetScript("OnClick")(tab)
    local group = options.displayControls.modes.group
    group:GetScript("OnClick")(group)
    assert(options:IsVisible() and LootRollsPlusDB.windowMode == "group")
    fire("GROUP_ROSTER_UPDATE")
    assert(options:IsVisible(), "a roster event must not close Options while editing Hide Solo")
    mouseDown("LeftButton", UIParent)
    assert(not main:IsVisible() and not options:IsShown())
    IsInGroup = function() return nil end
    fire("GROUP_ROSTER_UPDATE")
    assert(not main:IsVisible(), "missing group state must not reopen a solo player's window")
    IsInGroup = function() return true end
    fire("GROUP_ROSTER_UPDATE")
    assert(main:IsVisible(), "a confirmed group should restore the window")
    IsInGroup = function() error("group status unavailable") end
    fire("GROUP_ROSTER_UPDATE")
    assert(main:IsVisible(), "a failed roster read must preserve confirmed group visibility")
    IsInGroup = function() return false end
    fire("GROUP_ROSTER_UPDATE")
    assert(not main:IsVisible())
    SlashCmdList.LOOTROLLSPLUS("history")
    fire("GROUP_ROSTER_UPDATE")
    assert(LootRollsPlusHistory:IsVisible() and LootRollsPlusDB.windowMode == "group",
        "explicit History must stay open outside a group")
    mouseDown("LeftButton", UIParent)
    assert(not main:IsVisible() and not LootRollsPlusHistory:IsShown(), "closing History must restore Hide Solo")
    assert(settingsCategory and settingsCategory.name == "Loot Rolls Plus")
    local page = settingsCategory.panel
    assert(page:GetParent() ~= main)
    local toc = assert(io.open(root .. "/LootRollsPlus.toc"))
    local iconPath = assert(toc:read("*a"):match("## IconTexture: ([^\r\n]+)"))
    toc:close()
    local settingsIcon
    for _, child in ipairs(page.children) do
        if child.kind == "Texture" then settingsIcon = child end
    end
    assert(settingsIcon and settingsIcon.texture == iconPath)
    SettingsPanel:Show()
    page:Hide()
    page:Show()
    local restore
    for _, child in ipairs(page.children) do
        if child.kind == "Button" and child:GetText() == "Show Roll Window" then restore = child end
    end
    local settingsModes = page.displayControls.modes
    assert(settingsModes.group:GetChecked(), "Blizzard Settings must reflect the selected mode")
    settingsModes.always:GetScript("OnClick")()
    assert(main:IsVisible() and LootRollsPlusDB.windowMode == "always")
    assert(options.displayControls.modes.always:GetChecked(), "both panels must display the same mode")
    settingsModes.group:GetScript("OnClick")()
    assert(not main:IsVisible())
    LootRollsPlusDB.hidden = true
    restore:GetScript("OnClick")(restore)
    assert(main:IsVisible() and not SettingsPanel:IsShown() and settingsModes.always:GetChecked())
    assert(not LootRollsPlusDB.hidden and LootRollsPlusDB.windowMode == "always")
    LootRollsPlusDB.hidden, LootRollsPlusDB.windowMode = true, "group"
    SlashCmdList.LOOTROLLSPLUS("show")
    assert(main:IsVisible() and not LootRollsPlusDB.hidden and LootRollsPlusDB.windowMode == "always")
    IsInGroup = groupState
end
do
    local button = assert(LootRollsPlusMinimapButton)
    local check = LootRollsPlusOptions.displayControls.minimap
    assert(button:GetParent() == Minimap and not button:IsShown() and not check:GetChecked())
    assert(table.concat(button.registeredClicks, ",") == "LeftButtonUp,RightButtonUp")
    SlashCmdList.LOOTROLLSPLUS("config")
    check:SetChecked(true)
    check:GetScript("OnClick")(check)
    assert(LootRollsPlusDB.showMinimapButton == true and button:IsVisible())
    assert(settingsCategory.panel.displayControls.minimap:GetChecked())
    local alert, pageAlert = LootRollsPlusOptions.displayControls.alert, settingsCategory.panel.displayControls.alert
    assert(not alert:GetChecked() and not pageAlert:GetChecked())
    alert:SetChecked(true)
    alert:GetScript("OnClick")(alert)
    assert(LootRollsPlusDB.highlightNeed and pageAlert:GetChecked())
    pageAlert:SetChecked(false)
    pageAlert:GetScript("OnClick")(pageAlert)
    assert(not LootRollsPlusDB.highlightNeed and not alert:GetChecked())
    SlashCmdList.LOOTROLLSPLUS("")
    assert(not LootRollsPlusFrame:IsShown() and button:IsVisible())

    mouseDown("LeftButton", button)
    button:GetScript("OnClick")(button, "LeftButton")
    assert(LootRollsPlusHistory:IsVisible())
    mouseDown("LeftButton", button)
    assert(LootRollsPlusHistory:IsVisible(), "the launcher must not dismiss History before the click toggles it")
    button:GetScript("OnClick")(button, "LeftButton")
    assert(not LootRollsPlusHistory:IsShown() and not LootRollsPlusFrame:IsShown())
    button:GetScript("OnClick")(button, "RightButton")
    assert(LootRollsPlusOptions:IsVisible())
    mouseDown("RightButton", button)
    button:GetScript("OnClick")(button, "RightButton")
    assert(not LootRollsPlusOptions:IsShown() and not LootRollsPlusFrame:IsShown())

    loadAddon(true)
    local page = settingsCategory.panel
    button, check = LootRollsPlusMinimapButton, page.displayControls.minimap
    page:Hide()
    page:Show()
    assert(button:IsVisible() and check:GetChecked())
    button:GetScript("OnEnter")(button)
    assert(GameTooltip:IsShown() and GameTooltip:IsOwned(button))
    check:SetChecked(false)
    check:GetScript("OnClick")(check)
    assert(LootRollsPlusDB.showMinimapButton == false and not button:IsShown())
    assert(not LootRollsPlusOptions.displayControls.minimap:GetChecked())
    assert(not GameTooltip:IsShown(), "hiding the button must dismiss its tooltip")
    SlashCmdList.LOOTROLLSPLUS("show")
    legacy = nextVisibleRow(LootRollsPlusFrame)
end
do
    local originalLocale = GetLocale
    local labels = {
        ruRU = { "В группе", "Активные роллы" },
        deDE = { "In Gruppen", "Nur laufende Würfe" },
        esES = { "En grupo", "Tiradas activas" },
        esMX = { "En grupo", "Tiradas activas" },
        frFR = { "En groupe", "Jets en cours" },
        ptBR = { "Em grupo", "Só rolagens ativas" },
        itIT = { "In gruppo", "Solo tiri attivi" },
        koKR = { "파티 또는 공격대", "진행 중에만" },
        zhCN = { "组队时", "仅在掷骰时" },
        zhTW = { "組隊時", "僅在擲骰時" },
    }
    for locale, expected in pairs(labels) do
        GetLocale = function() return locale end
        loadAddon(true)
        if locale == "ruRU" then
            assert(StaticPopupDialogs.LOOTROLLSPLUS_CLEAR.button1 == "Очистить")
        end
        for _, parent in ipairs({ LootRollsPlusOptions, settingsCategory.panel }) do
            local modes = parent.displayControls.modes
            local alwaysLabel, groupLabel = modes.always.children[1], modes.group.children[1]
            assert(groupLabel:GetText() == expected[1] and modes.active.children[1]:GetText() == expected[2],
                locale .. " must keep the display mode labels translated in both settings panels")
            assert(modes.group.lastPoint[2] == alwaysLabel and modes.group.lastPoint[4] > 0
                and modes.active.lastPoint[2] == groupLabel and modes.active.lastPoint[4] > 0,
                "radio buttons must stay to the right of the localized label instead of overlapping its hit area")
        end
    end
    GetLocale = originalLocale
    loadAddon(true)
    legacy = nextVisibleRow(LootRollsPlusFrame)
end
do
    local originalSetFont = widget.SetFont
    local fontPath = "Interface\\AddOns\\AntraktFonts\\fonts\\Test-JP.ttf"
    local originalIsSecret = issecretvalue
    local secretText = {}
    function issecretvalue(value) return value == secretText or (originalIsSecret and originalIsSecret(value)) or false end
    loadAddon(true)
    local function pickerRow(picker, key)
        for _, row in ipairs(picker.rows) do
            if row.option and row.option.key == key then
                if not row:IsShown() then picker.slider:SetValue(row.top) end
                assert(row:IsShown(), "scrolling must show the requested row")
                return row
            end
        end
    end
    local function useFontProvider(path)
        AntraktFonts = { GetCatalog = function()
            return {formatMajor = 1, fonts = {
                { id = "test-jp", name = "Test JP", file = "Test-JP.ttf", path = path,
                    latinLocales = { enUS = true }, japanese = true },
                { id = "test-tw", name = "Test TW", file = "Test-TW.ttf",
                    path = "Interface\\AddOns\\AntraktFonts\\fonts\\Test-TW.ttf",
                    region = "zhTW", latin = true, hant = true, japanese = true },
            }}
        end }
        fire("ADDON_LOADED", "AntraktFonts")
    end
    local function click(button) button:GetScript("OnClick")(button) end
    local function clickWithoutFont(button)
        widget.SetFont = function(self, path, size, flags)
            if path ~= fontPath then return originalSetFont(self, path, size, flags) end
        end
        click(button)
        widget.SetFont = originalSetFont
    end
    local function options()
        if not LootRollsPlusOptions:IsShown() then SlashCmdList.LOOTROLLSPLUS("config") end
    end

    useFontProvider(fontPath)
    options()
    local language = LootRollsPlusOptionsLanguage
    local picker = LootRollsPlusOptionsAppearancePicker
    local window = LootRollsPlusFrame
    local displayHeight = window:GetHeight()
    window:SetHeight(175)
    window.mockLeft, window.mockRight, window.mockTop, window.mockBottom = 100, 480, 560, 385
    click(language)
    assert(language:GetHeight() == LootRollsPlusClearHistory:GetHeight(), "appearance fields should match the other option buttons")
    assert(picker.lastPoint[2] == window and picker.lastPoint[3] == "TOPRIGHT"
        and picker:GetHeight() > 85 and picker.slider:IsShown(), "the language menu opens alongside Options")
    assert(LootRollsPlusOptions.displayControls.heading:IsShown(), "the side picker leaves the settings visible")
    window.mockLeft, window.mockRight = 990, 1370
    SlashCmdList.LOOTROLLSPLUS("pos")
    assert(picker.lastPoint[1] == "TOPRIGHT", "resetting the position must also reposition an open menu")
    window.mockLeft, window.mockRight = 100, 480
    SlashCmdList.LOOTROLLSPLUS("pos")
    assert(picker.lastPoint[1] == "TOPLEFT")
    local gripChild = CreateFrame("Frame", nil, LootRollsPlusResizeGrip)
    mouseDown("LeftButton", UIParent, gripChild)
    assert(picker:IsShown() and LootRollsPlusOptions:IsShown(),
        "a later mouse focus inside the resize handle preserves the picker and Options")
    local shortHeight = picker:GetHeight()
    window:SetHeight(320)
    window:GetScript("OnSizeChanged")(window, window:GetWidth(), 320)
    assert(picker:GetHeight() > shortHeight and picker.rows[#picker.rows]:IsShown() and not picker.slider:IsShown(),
        "growing the window reveals more choices and drops the unnecessary scroll bar")
    window.mockLeft, window.mockRight = 990, 1370
    window:SetHeight(175)
    window:GetScript("OnSizeChanged")(window, window:GetWidth(), 175)
    assert(picker.lastPoint[1] == "TOPRIGHT" and picker.lastPoint[3] == "TOPLEFT"
        and picker:GetHeight() == shortHeight and picker.slider:IsShown(),
        "the picker flips left when there is no space on the right, and shrinks again")
    local screenWidth = UIParent:GetWidth()
    UIParent:SetWidth(550)
    window.mockLeft, window.mockRight = 85, 465
    window:GetScript("OnSizeChanged")(window, window:GetWidth(), 175)
    assert(picker.lastPoint[1] == "BOTTOMRIGHT" and picker.lastPoint[3] == "TOPRIGHT",
        "on a narrow screen the picker opens above the window")
    UIParent:SetWidth(screenWidth)
    window:SetHeight(displayHeight)
    window.mockLeft, window.mockRight, window.mockTop, window.mockBottom = nil, nil, nil, nil
    LootRollsPlusOptionsAppearancePickerDown:GetScript("OnClick")()
    assert(picker.scroll:GetVerticalScroll() > 0, "the down arrow scrolls one row")
    picker:GetScript("OnMouseWheel")(picker, 1)
    assert(picker.scroll:GetVerticalScroll() == 0, "the mouse wheel scrolls back to the first row")
    local offscreen = picker.rows[#picker.rows]
    assert(not offscreen:IsShown(), "rows below the visible list must be hidden")
    offscreen:GetScript("OnClick")(offscreen, "LeftButton")
    assert(picker:IsShown() and LootRollsPlusDB.uiLocale == nil, "a hidden row must not save a language")
    local shifted = assert(pickerRow(picker, "deDE"))
    shifted:GetScript("OnMouseDown")(shifted, "LeftButton")
    LootRollsPlusOptionsAppearancePickerDown:GetScript("OnClick")()
    assert(shifted:IsVisible(), "the pressed row remains visible after a single scroll step")
    shifted:GetScript("OnClick")(shifted, "LeftButton")
    assert(picker:IsShown() and LootRollsPlusDB.uiLocale == nil, "a scroll step must cancel the press")
    picker.slider:SetValue(picker.slider.maxValue)
    assert(not picker.rows[1]:IsShown(), "rows above the visible list must be hidden")
    mouseDown("LeftButton", LootRollsPlusHistoryTab)
    click(LootRollsPlusHistoryTab)
    assert(LootRollsPlusHistory:IsShown() and not LootRollsPlusOptions:IsShown() and not picker:IsShown(),
        "the History tab must work after scrolling the language picker")
    click(LootRollsPlusOptionsTab)
    do
        local oldCreate, oldAttach = CreateFont, widget.SetFontObject
        local fonts, ready, holder = {}, {}
        local prefix = "Interface\\AddOns\\AntraktFonts\\fonts\\"
        for i = 1, 50 do
            local file = "Cold" .. i .. ".ttf"
            fonts[i] = { id = "cold-" .. i, file = file, name = "Cold " .. i, path = prefix .. file, latin = true }
        end
        local activator = { SetFont = function(_, path)
            if holder and path ~= fonts[49].path then ready[path] = true end
        end }
        CreateFont = function() return activator end
        widget.SetFontObject = function(self, obj)
            if obj == activator then holder = self else return oldAttach(self, obj) end
        end
        widget.SetFont = function(self, path, ...)
            if self == holder then holder = nil end
            if path:sub(1, #prefix) == prefix and not ready[path] then return false end
            return originalSetFont(self, path, ...)
        end
        AntraktFonts = { GetCatalog = function() return {formatMajor = 1, fonts = fonts} end }
        fire("ADDON_LOADED", "AntraktFonts")
        click(LootRollsPlusOptionsFont)
        assert(pickerRow(picker, "cold-1") and pickerRow(picker, "cold-50") and not pickerRow(picker, "cold-49"),
            "activate each cold font independently and skip a missing file")
        for _, height in ipairs({175, 177, 386, 175}) do
            window:SetHeight(height)
            picker:Relayout()
            assert(picker:GetHeight() == height and picker.slider:IsShown(), "font menu should match Options exactly")
            assert(pickerRow(picker, "cold-50"):IsShown())
        end
        picker:Hide()
        window:SetHeight(displayHeight)
        CreateFont, widget.SetFontObject, widget.SetFont = oldCreate, oldAttach, originalSetFont
        useFontProvider(fontPath)
    end
    do
        local width, caption = window:GetWidth(), LootRollsPlusHoverShade.caption
        local setWidth = window.SetWidth
        window.SetWidth = function(self, value)
            local changed = self:GetWidth() ~= value
            setWidth(self, value)
            if changed then self:GetScript("OnSizeChanged")(self, value, self:GetHeight()) end
        end
        local function previewAt(left, side)
            window.mockLeft, window.mockRight = left, left + width
            window.mockTop = 500
            click(LootRollsPlusOptionsFont)
            local row = assert(pickerRow(picker, "test-jp"))
            local offset = picker.scroll:GetVerticalScroll()
            caption.mockGlyphWidth = 16
            row:GetScript("OnEnter")(row)
            assert(caption:GetFont() == fontPath and not LootRollsPlusDB.fontID)
            local edge = side == "TOPLEFT" and "TOPRIGHT" or "TOPLEFT"
            assert(window:GetWidth() > width and window.clamped == false and window.lastPoint[1] == edge
                and window.lastPoint[4] == (edge == "TOPRIGHT" and left + width or left)
                and window.lastPoint[5] == 500 and picker.lastPoint[1] == side and picker.lastPoint[3] == edge
                and picker.scroll:GetVerticalScroll() == offset and row:IsVisible(),
                "wide previews must not move the picker out from under the pointer")
            return row
        end
        local row = previewAt(2, "TOPLEFT")
        caption.mockGlyphWidth = nil
        row:GetScript("OnLeave")(row)
        picker:Hide()
        assert(window.clamped and window:GetWidth() == width and caption:GetFont() ~= fontPath)
        previewAt(2, "TOPLEFT")
        caption.mockGlyphWidth = nil
        picker:Hide()
        assert(window.clamped and window:GetWidth() == width and not LootRollsPlusDB.fontID,
            "closing without a mouse leave must undo the off-screen preview")
        click(previewAt(UIParent:GetWidth() - width - 2, "TOPRIGHT"))
        assert(window.clamped and not picker:IsShown() and LootRollsPlusDB.fontID == "test-jp" and window:GetWidth() > width,
            "fit the selected font once the picker closes")
        caption.mockGlyphWidth = nil
        click(LootRollsPlusOptionsFont)
        click(assert(pickerRow(picker, nil)))
        assert(not LootRollsPlusDB.fontID and window:GetWidth() == width)
        window.mockLeft, window.mockRight, window.mockTop = nil, nil, nil
        window.SetWidth = setWidth
    end
    click(language)
    local german = assert(pickerRow(picker, "deDE"))
    german:GetScript("OnEnter")(german)
    assert(latestNS.Locale.Current() == "deDE" and GetLocale() == "enUS" and LootRollsPlusDB.uiLocale == nil)
    assert(LootRollsPlusListSettings.text:GetText() == "Listenoptionen", "locale preview must preserve the page action")
    assert(StaticPopupDialogs.LOOTROLLSPLUS_CLEAR.button2 == "Abbrechen")
    assert(LootRollsPlusOptions.displayControls.modes.group.children[1]:GetText() == "In Gruppen")
    mouseDown("LeftButton", UIParent)
    assert(not picker:IsShown() and latestNS.Locale.Current() == "enUS", "outside click must cancel a language preview")
    assert(LootRollsPlusOptions.displayControls.heading:IsShown(), "dismissal must restore the overview")
    options()
    click(language)
    picker.slider:SetValue(picker.slider.maxValue)
    mouseDown("LeftButton", LootRollsPlusOptionsTab)
    click(LootRollsPlusOptionsTab)
    assert(not LootRollsPlusOptions:IsShown() and not picker:IsShown(), "the Options tab must close both views")

    options()
    click(language)
    local previousPageRow = assert(pickerRow(picker, "deDE"))
    previousPageRow:GetScript("OnMouseDown")(previousPageRow, "LeftButton")
    click(LootRollsPlusOptionsFont)
    previousPageRow:GetScript("OnMouseUp")(previousPageRow, "LeftButton")
    previousPageRow:GetScript("OnClick")(previousPageRow, "LeftButton")
    assert(picker:IsShown() and LootRollsPlusDB.uiLocale == nil and LootRollsPlusDB.fontID == nil,
        "a press recorded before switching menus must not commit a different row")
    click(language)
    local japanese = assert(pickerRow(picker, "jaJP"))
    clickWithoutFont(japanese)
    assert(not LootRollsPlusDB.uiLocale and latestNS.Locale.Current() == "enUS",
        "a language must still have a loadable font when selected")
    click(language)
    japanese = assert(pickerRow(picker, "jaJP"))
    japanese:GetScript("OnEnter")(japanese)
    assert(latestNS.RollDisplay.FormatDate(2026, 12, 10) == "10-12月-2026")
    assert(language.label:GetFont() == fontPath and language.text:GetText() == "English" and LootRollsPlusDB.uiLocale == nil)
    useFontProvider(fontPath)
    assert(not picker:IsShown() and latestNS.Locale.Current() == "enUS",
        "refreshing the font catalog must close its old choices and cancel an active preview")
    click(language)
    japanese = assert(pickerRow(picker, "jaJP"))
    click(japanese)
    assert(language.text:GetText() == "日本語" and language.label:GetText() == "言語" and LootRollsPlusDB.uiLocale == "jaJP")
    assert(settingsCategory.panel.displayControls.modes.active.children[1]:GetText() == "ロール中のみ")
    loadAddon(true)
    assert(latestNS.Locale.Current() == "jaJP", "the chosen language must survive reload")
    do
        local width, height = UIParent:GetWidth(), UIParent:GetHeight()
        UIParent:SetSize(420, 160)
        options()
        click(LootRollsPlusOptionsLanguage)
        local narrow = LootRollsPlusOptionsAppearancePicker
        assert(narrow.slider:IsShown() and narrow.scroll:GetVerticalScroll() > 0,
            "a short viewport scrolls to the saved language and shows the scrollbar")
        local automatic = assert(pickerRow(narrow, nil))
        assert(automatic.text:GetText() == "ゲームの言語" and automatic.text:GetFont() == fontPath,
            "the game language label must use a font that can display the current translation")
        automatic:GetScript("OnEnter")(automatic)
        assert(latestNS.Locale.Current() == "enUS" and LootRollsPlusDB.uiLocale == "jaJP",
            "hovering the localized label still previews the client language")
        automatic:GetScript("OnLeave")(automatic)
        assert(latestNS.Locale.Current() == "jaJP")
        click(LootRollsPlusOptionsLanguage)
        UIParent:SetSize(width, height)
    end

    options()
    local font = LootRollsPlusOptionsFont
    picker = LootRollsPlusOptionsAppearancePicker
    click(font)
    assert(picker:GetHeight() == LootRollsPlusFrame:GetHeight() and not picker.slider:IsShown()
        and pickerRow(picker, nil).check:IsShown() and pickerRow(picker, nil).text:GetText() == "自動",
        "a short font list matches Options without scrolling and identifies the automatic fallback")
    assert(not pickerRow(picker, "test-tw"), "a Traditional Chinese face with kana is not sufficient for Japanese")
    local owned = assert(pickerRow(picker, "test-jp"))
    click(owned.star)
    assert(LootRollsPlusDB.fontFavorites["test-jp"] and not LootRollsPlusDB.fontID and picker:IsShown(),
        "starring a font must keep the picker open and leave the selected font alone")
    click(owned)
    assert(LootRollsPlusDB.fontID == "test-jp" and font.text:GetFont() == fontPath)
    local playerText = latestNS.Appearance.Text(LootRollsPlusFrame, nil, "OVERLAY", "GameFontHighlightSmall")
    local render = latestNS.Appearance.SetText
    render(playerText, "Привет")
    widget.SetFont = function(self, path, size, flags)
        if self == playerText and path == fontPath then return false end
        return originalSetFont(self, path, size, flags)
    end
    render(playerText, "東京")
    assert(playerText:GetFont() ~= fontPath)
    widget.SetFont = originalSetFont
    render(playerText, "東京")
    assert(playerText:GetFont() == fontPath, "retry a temporarily unavailable dynamic font on the next redraw")
    render(playerText, "|cfff58cbaТрупосвет|r")
    assert(playerText:GetFont() == "Fonts\\ARIALN.TTF" and playerText:GetText():find("Трупосвет", 1, true),
        "Cyrillic names need their own readable font even when the UI font lacks Cyrillic")
    render(playerText, "|cnIQ3:|Hitem:123|h[Рунный клинок]|h|r")
    assert(playerText:GetFont() == "Fonts\\ARIALN.TTF", "extract the displayed name from a colored hyperlink")
    render(playerText, "東京カナ")
    assert(playerText:GetFont() == fontPath, "keep a chosen font that covers the text")
    render(playerText, "東京")
    assert(playerText:GetFont() == fontPath, "Han-only Japanese should keep the selected Japanese font")
    do
        local shared, probes = nil, 0
        AntraktFonts.PickerHint = function(code) return code .. " Shift" end
        AntraktFonts.OpenPicker = function(options) shared = options; return true end
        AntraktFonts.SupportsText = function(id, value)
            probes = probes + 1
            if id == "test-jp" and value == "東京★" then return false end
            if id == "test-jp" and (value == "東京β" or value == "𬣙") then return true end
        end
        font:GetScript("OnEnter")(font)
        assert(tooltipOwner == font and tooltip[2] == "jaJP Shift")
        shift = true
        click(font)
        assert(shared and shared.owner == font and shared.selected == "test-jp" and shared.locale == "jaJP")
        assert(not picker:IsShown() and #shared.choices == 1 and shared.choices[1].favorite)
        assert(not shared.onSelect(fontPath, "test-tw") and not shared.onSelect("other.ttf", "test-jp"))
        local previousCombat = InCombatLockdown
        InCombatLockdown = function() return true end
        assert(not shared.onSelect(fontPath, "test-jp"), "combat must block a pending shared choice")
        InCombatLockdown = previousCombat
        widget.SetFont = function(self, path, size, flags)
            if path ~= fontPath then return originalSetFont(self, path, size, flags) end
        end
        assert(not shared.onSelect(fontPath, "test-jp"), "verify a font still loads before committing")
        widget.SetFont = originalSetFont
        assert(shared.onSelect(fontPath, "test-jp") and LootRollsPlusDB.fontID == "test-jp")
        assert(not shared.onSelect(fontPath, "test-jp"), "a consumed picker action cannot commit twice")
        render(playerText, "|cfff58cba東京★|r")
        assert(playerText:GetFont() ~= fontPath and LootRollsPlusDB.fontID == "test-jp",
            "an exact missing glyph keeps the saved selection and changes only the affected label")
        for _, name in ipairs({ "|cfff58cba東京β|r", "𬣙" }) do
            render(playerText, name)
            assert(playerText:GetFont() == fontPath, "keep a provider face with confirmed mixed or extended glyphs")
        end
        render(playerText, "東京γ")
        assert(playerText:GetFont() == "Fonts\\FRIZQT__.TTF", "unclassified scripts require explicit coverage")
        local before = probes
        render(playerText, "東京β" .. string.char(240, 128))
        render(playerText, secretText)
        assert(probes == before, "protected and malformed labels never enter glyph checks")
        AntraktFonts.OpenPicker = function() error("unavailable") end
        click(font)
        assert(picker:IsShown(), "a failing shared picker falls back to native choices")
        shift = false
        click(font)
        AntraktFonts.OpenPicker, AntraktFonts.PickerHint, AntraktFonts.SupportsText = nil, nil, nil
        font:GetScript("OnLeave")(font)
    end
    render(playerText, "注音ㄓ X")
    assert(playerText:GetFont() == "Interface\\AddOns\\AntraktFonts\\fonts\\Test-TW.ttf",
        "Bopomofo also selects Traditional Chinese coverage for adjacent Han")
    render(playerText, secretText)
    assert(playerText:GetText() == secretText and playerText:GetFont() == "Fonts\\FRIZQT__.TTF",
        "protected text should pass through using the native font")
    render(playerText, nil)
    assert(playerText:GetText() == nil and playerText:GetFont() == fontPath,
        "clearing protected text should release the temporary native font")
    render(playerText, "Arthas")
    assert(playerText:GetFont() == fontPath and LootRollsPlusDB.fontID == "test-jp",
        "reusing a row must clear the fallback without changing the saved font")
    local tooltip = CreateFrame("GameTooltip", nil, UIParent, "GameTooltipTemplate")
    do
        local previousTooltip = GameTooltip
        GameTooltip = CreateFrame("GameTooltip", nil, UIParent, "GameTooltipTemplate")
        function GameTooltip:AddLine(text)
            self.plainLines = { self:CreateFontString() }
            self.plainLines[1]:SetText(text)
        end
        for _, button in ipairs({ LootRollsPlusQuickCompact, LootRollsPlusMoreRolls }) do
            button:GetScript("OnEnter")(button)
            local line = GameTooltip:GetLeftLine(1)
            assert(line:GetFont() == fontPath, "header tooltips must support the selected language")
            GameTooltip:Hide()
            assert(line:GetFont() == "Fonts\\FRIZQT__.TTF", "header tooltips must release the custom font")
        end
        GameTooltip = previousTooltip
    end
    local untouched, styled = tooltip:CreateFontString(), tooltip:CreateFontString()
    tooltip.plainLines = { untouched, styled }
    latestNS.Appearance.StyleTooltip(tooltip, 2)
    assert(styled:GetFont() == fontPath and untouched:GetFont() == "Fonts\\FRIZQT__.TTF")
    styled:SetText("|A:lootroll-icon-need:8:8|a |cfff58cbaТрупосвет|r")
    latestNS.Appearance.StyleTooltip(tooltip, 2)
    assert(styled:GetFont() == "Fonts\\ARIALN.TTF", "the participant tooltip needs the same per-line fallback")
    styled:SetText(secretText)
    latestNS.Appearance.StyleTooltip(tooltip, 2)
    assert(styled:GetText() == secretText and styled:GetFont() == "Fonts\\FRIZQT__.TTF",
        "a protected tooltip line keeps its native font")
    styled:SetText("東京")
    latestNS.Appearance.StyleTooltip(tooltip, 2)
    widget.SetFont = function(self, path, size, flags)
        if self == styled and path == "Fonts\\FRIZQT__.TTF" then return false end
        return originalSetFont(self, path, size, flags)
    end
    tooltip:Hide()
    assert(styled:GetFont() == fontPath)
    widget.SetFont = originalSetFont
    tooltip:Show()
    tooltip:Hide()
    assert(styled:GetFont() == "Fonts\\FRIZQT__.TTF", "retry restoring the native tooltip font after a temporary failure")
    useFontProvider("Interface\\AddOns\\Other\\Test-JP.ttf")
    assert(latestNS.Locale.Current() == "enUS" and font.text:GetFont() == "Fonts\\FRIZQT__.TTF")
    render(playerText, "Лилия")
    assert(playerText:GetFont() == "Fonts\\ARIALN.TTF", "Cyrillic fallback must also work without Antrakt Fonts")
    assert(LootRollsPlusDB.uiLocale == "jaJP" and LootRollsPlusDB.fontID == "test-jp", "fallback must preserve preferences")
    widget.SetFont = function(self, path, size, flags)
        if path ~= fontPath then return originalSetFont(self, path, size, flags) end
    end
    useFontProvider(fontPath)
    assert(latestNS.Locale.Current() == "enUS", "a catalog record is insufficient when the client cannot load its font")
    for _, effect in ipairs({ "MONOCHROME", "HIDDEN", "OUTLINE,,", secretText }) do
        widget.SetFont = function(self, path, size, flags)
            return originalSetFont(self, path, size, path == fontPath and effect or flags)
        end
        useFontProvider(fontPath)
        assert(latestNS.Locale.Current() == "enUS", "reject mismatched or unreadable font effects")
    end
    widget.SetFont = function(self, path, size, flags)
        if self == font.label and path == fontPath then return end
        return originalSetFont(self, path, size + (path == fontPath and .001 or 0), flags)
    end
    useFontProvider(fontPath)
    assert(latestNS.Locale.Current() == "jaJP" and font.label:GetFont() ~= fontPath,
        "minor rounding must not reject the entire face if just one label could not switch")
    widget.SetFont = originalSetFont
    useFontProvider(fontPath)
    assert(font.label:GetFont() == fontPath, "refresh must retry a failed label even when the path did not change")
    assert(latestNS.Locale.Current() == "jaJP" and font.text:GetFont() == fontPath)
    do
        local native = "Fonts\\FRIZQT__.TTF"
        local get = widget.GetFont
        widget.GetFont = function() return nil, 12, "" end
        local delayed = latestNS.Appearance.Text(window, nil, "OVERLAY", "GameFontHighlightSmall")
        widget.GetFont = get
        render(delayed, "Маг")
        assert(delayed:GetFont() == "Fonts\\ARIALN.TTF", "retry an initially unreadable FontString")
        local outlined = window:CreateFontString()
        outlined:SetFont(native, 12, "THICKOUTLINE,MONOCHROME")
        widget.SetFont = function(self, path, size, flags)
            if self == outlined and path == fontPath then flags = "monochrome, OUTLINE , thickoutline" end
            if self == font.label and path == native then return false end
            return originalSetFont(self, path, size, flags)
        end
        latestNS.Appearance.Track(outlined)
        assert(outlined:GetFont() == fontPath, "thick outline includes outline even when token order changes")
        AntraktFonts = nil
        latestNS.Appearance.Refresh()
        assert(font.label:GetFont() == fontPath)
        widget.SetFont = originalSetFont
        latestNS.Appearance.Refresh()
        assert(font.label:GetFont() == native, "retry a failed restore to the game font")
        widget.SetFont = function(self, path, size, flags)
            originalSetFont(self, path, size, flags)
            return path ~= fontPath
        end
        useFontProvider(fontPath)
        assert(latestNS.Locale.Current() == "enUS", "an explicit native rejection overrides a stale readback")
        widget.SetFont = originalSetFont
        useFontProvider(fontPath)
    end
    click(font)
    click(assert(pickerRow(picker, nil)))
    assert(LootRollsPlusDB.fontID == nil and font.text:GetFont() == fontPath,
        "automatic font must resolve a readable font for the chosen language")
    click(LootRollsPlusOptionsLanguage)
    click(assert(pickerRow(picker, nil)))
    assert(latestNS.Locale.Current() == "enUS" and font.text:GetFont() == "Fonts\\FRIZQT__.TTF")
    click(font)
    local limited = assert(pickerRow(picker, "test-jp"))
    assert(picker.rows[2] == limited, "favorites appear directly below the automatic font on reopening")
    assert(limited.lastPoint[2] > picker.rows[1].lastPoint[2] and picker.rows[3].lastPoint[3] < limited.lastPoint[3],
        "fonts use a two-column grid inside the available width")
    limited:GetScript("OnEnter")(limited)
    assert(latestNS.Locale.Separator() == " / " and latestNS.Locale.Text("Inspecting…") == "Inspecting...")
    limited:GetScript("OnLeave")(limited)
    assert(latestNS.Locale.Separator() == " · " and latestNS.Locale.Text("Inspecting…") == "Inspecting…")
    clickWithoutFont(limited)
    assert(not LootRollsPlusDB.fontID and latestNS.Locale.Current() == "enUS",
        "a font that stops loading between preview and click cannot replace the saved face")
    click(font)
    do
        local page = settingsCategory.panel
        page:SetSize(300, 220)
        page.mockLeft, page.mockTop, page.mockBottom = 10, 230, 10
        local field = LootRollsPlusSettingsFont
        field.mockLeft, field.mockTop, field.mockBottom = 250, 44, 27
        click(field)
        local panel = LootRollsPlusSettingsAppearancePicker
        assert(not picker:IsShown() and panel.lastPoint[1] == "BOTTOMLEFT" and panel.lastPoint[2] == page,
            "the Settings picker opens above a field near the bottom")
        local x, y = panel.lastPoint[4], panel.lastPoint[5]
        assert(x >= 0 and x + panel:GetWidth() <= page:GetWidth()
            and y + panel:GetHeight() <= 0 and -y <= page:GetHeight(),
            "the Settings picker must stay within its parent at the edge")
        fire("UI_SCALE_CHANGED")
        assert(not panel:IsShown(), "rescaling must close the old picker geometry")
    end
    AntraktFonts = nil
    issecretvalue = originalIsSecret
    loadAddon(true)
    legacy = nextVisibleRow(LootRollsPlusFrame)
end
do
    LootRollsPlusDB.windowMode, LootRollsPlusDB.hideSolo = nil, true
    loadAddon(true)
    assert(LootRollsPlusDB.windowMode == "group" and LootRollsPlusDB.hideSolo == nil)
    local mode = settingsCategory.panel.displayControls.modes.active
    mode:GetScript("OnClick")()
    assert(not LootRollsPlusFrame:IsShown(), "active mode must hide the recent list in a group")
    loadAddon(true)
    assert(LootRollsPlusDB.windowMode == "active" and not LootRollsPlusFrame:IsShown())
    local getItemIcon = C_Item.GetItemIconByID
    local iconReads = 0
    C_Item.GetItemIconByID = function(...)
        iconReads = iconReads + 1
        return getItemIcon(...)
    end
    fire("PLAYER_ENTERING_WORLD", false, false)
    assert(iconReads == 0, "hidden recent rows must not request item icons when history refreshes")
    SettingsPanel:Show()
    LootRollsPlusOpenHistory:GetScript("OnClick")()
    assert(LootRollsPlusHistory:IsVisible() and not SettingsPanel:IsShown())
    LootRollsPlusOpenHistory:GetScript("OnClick")()
    assert(LootRollsPlusHistory:IsVisible(), "Open History must not toggle an open history closed")
    mouseDown("LeftButton", UIParent)
    assert(not LootRollsPlusFrame:IsShown() and LootRollsPlusDB.windowMode == "active")
    iconReads = 0
    SlashCmdList.LOOTROLLSPLUS("show")
    assert(iconReads > 0, "showing the recent list must draw its rows")
    C_Item.GetItemIconByID = getItemIcon
    legacy = nextVisibleRow(LootRollsPlusFrame)
end
assert(legacy.classUnknown:IsShown() and not legacy.classIcon:IsShown())
SlashCmdList.LOOTROLLSPLUS("history")
local importedHistoryRow = nextVisibleRow(LootRollsPlusHistoryScroll.scrollChild)
assert(importedHistoryRow.entry == legacy.entry and importedHistoryRow.lastPoint[3] == 0,
    "an imported roll should start at the top of History without a heading")
SlashCmdList.LOOTROLLSPLUS("history")
legacy.entry.winnerType, legacy.entry.rolls[1].type = "need", "need"
fire("PLAYER_ENTERING_WORLD", false, false)
assert(not legacy.alert:IsShown(), "unverified imported rolls must not show equipment warnings")
DungeonQuestAtlasCharDB = {runLog = {{
    started = wallTime - 20, last = wallTime,
    loot = {{who = "LegacyPerson", link = cloth}}, party = {LegacyPerson = "PALADIN"},
}}}
fire("ADDON_LOADED", "DungeonQuestAtlas")
assert(legacy.classIcon:IsShown() and not legacy.classUnknown:IsShown())
assert(#LootRollsPlusCharDB.days[dayKey] == 1)
assert(legacy.alert:IsShown() and legacy.alert.vertexColor[2] > 0.5,
    "a verified imported cloth Need by a paladin must show an amber dot")

local fullPaladinName = "PalaOne Longrealm"
local paladin = {playerName = fullPaladinName, playerClass = "PALADIN", state = 0}
wallTime, historyTime = wallTime + 1, historyTime + 1
fire("START_LOOT_ROLL", 100, 30000)
fire("CHAT_MSG_LOOT", "You have selected Need for: " .. cloth)
local provisional = nextVisibleRow(LootRollsPlusFrame)
contains(provisional.player.value, "Self")
assert(#LootRollsPlusCharDB.days[dayKey] == 2)
drops[1] = {lootListKey = 1, itemHyperlink = cloth, startTime = historyTime, rollInfos = {paladin}}
fire("LOOT_HISTORY_UPDATE_DROP", 20, 1)
assert(#LootRollsPlusCharDB.days[dayKey] == 2, "native capture duplicated provisional chat row")
local first = nextVisibleRow(LootRollsPlusFrame)
contains(first.right.value, "Need")
contains(first.player.value, "PalaOne")
contains(first.player.value, "fff58cba")
assert(not first.player.value:find("Longrealm", 1, true))
assert(first.classIcon:IsShown() and not first.classUnknown:IsShown())
contains(first.classIcon.texture, "UI-CharacterCreate-Classes")
assert(first.classIcon.coords[2] == CLASS_ICON_TCOORDS.PALADIN[2])
assert(not first.right.value:find("·", 1, true))
assert(not first.right.value:find("!", 1, true))
assert(LootRollsPlusFrame:GetWidth() <= 320 and first.right:GetWidth() <= 130)
assert(first.alert:IsVisible() and first.alert.mask.texture:find("TempPortraitAlphaMask", 1, true))
assert(first.alert.vertexColor[2] > 0.5)
first:GetScript("OnEnter")(first)
contains(table.concat(tooltip, "\n"), "fff58cba")
assert(not table.concat(tooltip, "\n"):find("Paladin", 1, true))
assert(not table.concat(tooltip, "\n"):find("Class unknown", 1, true))
contains(table.concat(tooltip, "\n"), fullPaladinName)
contains(table.concat(tooltip, "\n"), "common-radiobutton-dot:8:8:0:0:255:160:30")
assert(not table.concat(tooltip, "\n"):find("Lighter armor", 1, true))
assert(first.warningHint:IsVisible() and not first.warningHint.mouseEnabled)
first.warningHint:GetScript("OnEnter")(first.warningHint)
contains(table.concat(tooltip, " "), "Lighter armor than usual")
first.warningHint:GetScript("OnLeave")(first.warningHint)
first:GetScript("OnEnter")(first)
assert(tooltip[1] == cloth)
assert(not table.concat(tooltip, "\n"):find("%d%d/%d%d/%d%d%d%d %d%d:%d%d"))
contains(table.concat(tooltip, "\n"), "Scarlet Monastery")
contains(table.concat(tooltip, "\n"), "Arcanist Doan")
local unrelatedTooltip = newWidget("Frame")
GameTooltip:SetOwner(unrelatedTooltip)
GameTooltip:AddLine("Unrelated tooltip")
fire("PLAYER_ENTERING_WORLD", false, false)
assert(tooltipOwner == unrelatedTooltip)
assert(tooltip[1] == "Unrelated tooltip")
first:GetScript("OnLeave")(first)
assert(tooltipOwner == unrelatedTooltip)
shift = true
first:GetScript("OnClick")(first)
assert(insertedLink == cloth)
shift = false

-- Same item, different keys. A late winner after leaving retains the first visit.
wallTime, historyTime = wallTime + 1, historyTime + 1
drops[2] = {lootListKey = 2, itemHyperlink = cloth, startTime = historyTime, rollInfos = {}}
fire("LOOT_HISTORY_UPDATE_DROP", 20, 2)
assert(#LootRollsPlusCharDB.days[dayKey] == 3)
local active = LootRollsPlusCharDB.days[dayKey][2]
local visit = assert(active.visit)
drops[1].itemHyperlink = cloth:gsub("^|cnIQ2:", "|cff00ff00")
loadAddon(true)
assert(#LootRollsPlusCharDB.days[dayKey] == 3, "reload duplicated saved rows")
assert(LootRollsPlusCharDB.currentVisit == visit)
assert(not active.done and not active.closed and not active.stale)
do
    local done = {link = cloth, t = wallTime, visit = visit, done = true, winner = "Other",
        rolls = {{name = "Mage", type = "need", class = "MAGE"}}}
    local list = LootRollsPlusCharDB.days[dayKey]
    list[#list + 1] = done
    local anchor = newWidget("Frame", UIParent)
    anchor.mockLeft, anchor.mockRight = 360, 610
    local player = {name = "Mage", class = "MAGE", choice = "need"}
    local testRoll = {id = 111, link = cloth, anchor = anchor, players = {player}, leaders = {},
        counts = {need = 1}, more = 0, pendingNeed = true}
    local view = latestNS.LiveView
    view.highlightNeed = true
    view:Render({testRoll}, false, false)
    local card = LootRollsPlusLiveRoll1
    local voter = card.rows[1]
    assert(card.border[1] == 1 and not card.icon:IsVisible())
    assert(voter.motionEnabled and not voter.mouseEnabled, "hovering a material should not inspect the player")
    voter:GetScript("OnEnter")(voter)
    assert(tooltipOwner == voter)
    contains(table.concat(tooltip, " "), "Scarlet Monastery")
    contains(table.concat(tooltip, " "), "Won 0")
    player.guid = false
    view:RefreshStats()
    assert(not tooltipOwner, "a masked player must not retain another player's statistics")
    local one = {name = "Mage", class = "MAGE", guid = "Player-1", state = "need"}
    local two = {name = "Mage", class = "MAGE", guid = "Player-2", state = "greed"}
    local function render(roster, winner)
        view:Render(latestNS.BuildLiveRolls({{id = 111, link = cloth, anchor = anchor,
            rolls = roster, winner = winner, hasHistory = true}}), false, false)
    end
    render({one})
    voter:GetScript("OnEnter")(voter)
    assert(tooltipOwner == voter)
    render({one, two})
    assert(not tooltipOwner, "a new namesake must invalidate an open name-only tooltip")
    for i = 1, 2 do
        card.rows[i]:GetScript("OnEnter")(card.rows[i])
        assert(not tooltipOwner, "both namesakes would get the same visit totals")
    end
    for _, roster in ipairs({{one, two}, {one}}) do
        render(roster, two)
        local winning = card.winnerRows[1]
        winning:GetScript("OnEnter")(winning)
        assert(not tooltipOwner, "a separately supplied winner must keep namesake protection")
    end
    done.inspections = {Mage = {guid = one.guid, atDrop = true, links = {shield}}}
    render({one, two})
    voter:GetScript("OnEnter")(voter)
    assert(tooltipOwner == voter, "an exact GUID still identifies a namesake")
    voter:GetScript("OnLeave")(voter)
    card.rows[2]:GetScript("OnEnter")(card.rows[2])
    assert(not tooltipOwner)
    view.highlightNeed = false
    view:Render({testRoll}, false, false)
    assert(card.border[1] == 0)
    view:Hide()
    table.remove(list)
end
do
    -- Keep yesterday selected while the same dungeon continues past midnight.
    local originalTime, originalHistory = wallTime, historyTime
    local winner = {playerName = "Late", playerClass = "PALADIN", state = 0, isWinner = true}
    for i = 1, 3 do
        local key = 900 + i
        if i == 2 then
            SlashCmdList.LOOTROLLSPLUS("history")
            local header = LootRollsPlusVisit1
            header:GetScript("OnClick")(header)
            wallTime, historyTime = wallTime + 43200, historyTime + 43200
        end
        wallTime, historyTime = wallTime + 1, historyTime + 1
        drops[key] = {lootListKey = key, itemHyperlink = cloth, startTime = historyTime,
            winner = winner, rollInfos = {winner}}
        fire("LOOT_HISTORY_UPDATE_DROP", 20, key)
        if i > 1 then
            local summary = LootRollsPlusVisitSummary
            assert(summary:IsVisible())
            contains(summary.lines[2].won:GetText(), tostring(i))
        end
        drops[key] = nil
    end
    SlashCmdList.LOOTROLLSPLUS("history")
    LootRollsPlusCharDB.days[date("%Y-%m-%d", wallTime)] = nil
    table.remove(LootRollsPlusCharDB.days[dayKey])
    wallTime, historyTime = originalTime, originalHistory
    loadAddon(true)
end
instanceID = nil
fire("ZONE_CHANGED_NEW_AREA")
paladin.roll, paladin.isWinner = 85, true
drops[1].winner = paladin
fire("LOOT_HISTORY_UPDATE_DROP", 20, 1)
assert(active.winnerType == "need" and active.winnerValue == 85 and active.visit == visit)
local resultRow
for _, child in ipairs(LootRollsPlusFrame.children) do
    if child:IsShown() and child.entry == active then resultRow = child end
end
contains(assert(resultRow).right.value, "Need 85")

SlashCmdList.LOOTROLLSPLUS("history")
local content = LootRollsPlusHistoryScroll.scrollChild
local headings = {}
for _, child in ipairs(content.children) do
    if child.kind == "FontString" and child:IsShown() then headings[#headings + 1] = child.value end
    if child.text and child:IsShown() then headings[#headings + 1] = child.text.value end
end
contains(table.concat(headings, "\n"), "Scarlet Monastery")
assert(not table.concat(headings, "\n"):find("Imported history", 1, true))
do
    local header = assert(LootRollsPlusVisit1)
    local summary = LootRollsPlusVisitSummary
    local height = content:GetHeight()
    assert(header.visitKey and not summary:IsShown())
    header:GetScript("OnClick")(header)
    assert(summary:IsVisible() and content:GetHeight() > height)
    contains(visibleText(summary), paladin.playerName)
    contains(summary.lines[1].need:GetText(), "Need")
    contains(summary.lines[1].greed:GetText(), "Greed")
    contains(summary.lines[2].won:GetText(), "1")
    header:GetScript("OnClick")(header)
    assert(not summary:IsShown() and height == content:GetHeight())
end
assert(LootRollsPlusHistory:GetParent() == LootRollsPlusFrame and not resultRow:IsVisible())
mouseDown("LeftButton", LootRollsPlusHistoryScroll)
assert(LootRollsPlusHistory:IsVisible())
mouseDown("LeftButton", UIParent)
assert(not LootRollsPlusHistory:IsShown() and resultRow:IsVisible())

StaticPopupDialogs.LOOTROLLSPLUS_CLEAR.OnAccept()
fire("LOOT_HISTORY_UPDATE_DROP", 20, 1)
assert(next(LootRollsPlusCharDB.days) == nil)

-- Chat-only drops track their own winners when structured loot history omits them.
function GetLootRollItemLink()
    return "|cff00ff00|Hitem:124::::::::|h[Another Robe]|h|r"
end
local another = GetLootRollItemLink()
fire("START_LOOT_ROLL", 101, 30000)
fire("CHAT_MSG_LOOT", "You have selected Need for: " .. another)
fire("CHAT_MSG_LOOT", ("Need Roll - 97 for %s by Self"):format(another))
fire("CHAT_MSG_LOOT", "You won: " .. another)
contains(nextVisibleRow(LootRollsPlusFrame).right.value, "Need 97")
assert(#LootRollsPlusCharDB.days[dayKey] == 1)

-- A saved open record absent from the game's history cannot still be live.
local missing = "|cff00ff00|Hitem:125::::::::|h[Missing Robe]|h|r"
function GetLootRollItemLink() return missing end
wallTime, historyTime = wallTime + 3, historyTime + 3
fire("START_LOOT_ROLL", 102, 30000)
fire("CHAT_MSG_LOOT", "You have selected Need for: " .. missing)
assert(#LootRollsPlusCharDB.days[dayKey] == 2)
loadAddon(true)
local unavailable = nextVisibleRow(LootRollsPlusFrame)
assert(unavailable.entry.link == missing and unavailable.entry.stale)
contains(unavailable.right.value, "Result unavailable")

-- Ten timely results must not push an older active roll off the main list.
wallTime, historyTime = wallTime + 3, historyTime + 3
local pendingPaladin = {playerName = fullPaladinName, playerClass = "PALADIN", state = 0}
local ongoing = {lootListKey = 3, itemHyperlink = cloth, startTime = historyTime, rollInfos = {pendingPaladin}}
drops[3] = ongoing
fire("LOOT_HISTORY_UPDATE_DROP", 20, 3)
for i = 4, 13 do
    wallTime, historyTime = wallTime + 1, historyTime + 1
    drops[i] = {lootListKey = i, itemHyperlink = cloth, startTime = historyTime, rollInfos = {}, allPassed = true}
    dispatch("LOOT_HISTORY_UPDATE_DROP", 20, i)
end
flushTimers()
loadAddon(true)
local shown = nextVisibleRow(LootRollsPlusFrame)
assert(shown.entry.lootListKey == 3)
contains(shown.right.value, "Need")
shown:GetScript("OnClick")(shown)
local detail = assert(LootRollsPlusDetails)
assert(detail:IsVisible(), "selecting a roll opens the details")
assert(LootRollsPlusDroppedTooltip:IsVisible() and LootRollsPlusDroppedTooltip.tooltipLink == cloth,
    "the first click should open the full dropped-item tooltip")
assert(LootRollsPlusDroppedTooltip.lastPoint[2] == LootRollsPlusFrame)
ongoing.winner = paladin
fire("LOOT_HISTORY_UPDATE_DROP", 20, 3)
assert(nextVisibleRow(LootRollsPlusFrame).entry.lootListKey == 13)
assert(detail:IsVisible(), "details stay on the selected roll after the rows reorder")
assert(LootRollsPlusDroppedTooltip.tooltipLink == cloth)
StaticPopupDialogs.LOOTROLLSPLUS_CLEAR.OnAccept()
assert(not detail:IsVisible(), "clearing history closes the pinned detail")

-- Confirmed class restrictions use a red badge; unrelated Greed has no badge.
wallTime, historyTime = wallTime + 3, historyTime + 3
local mage = {playerName = "MageOne Longrealm", playerClass = "MAGE", state = 0}
drops[14] = {lootListKey = 14, itemHyperlink = shield, startTime = historyTime, rollInfos = {mage}}
fire("LOOT_HISTORY_UPDATE_DROP", 20, 14)
local restricted = nextVisibleRow(LootRollsPlusFrame)
contains(restricted.right.value, "Need")
assert(restricted.alert:IsVisible() and restricted.alert.mask.texture == first.alert.mask.texture)
assert(restricted.alert.vertexColor[2] < 0.3)
restricted:GetScript("OnEnter")(restricted)
contains(table.concat(tooltip, "\n"), "common-radiobutton-dot:8:8:0:0:255:56:76")
assert(not table.concat(tooltip, "\n"):find("cannot equip", 1, true))
restricted:GetScript("OnLeave")(restricted)
mage.state, mage.roll = 3, 90
drops[14].winner = mage
fire("LOOT_HISTORY_UPDATE_DROP", 20, 14)
contains(restricted.right.value, "Greed 90")
assert(not restricted.alert:IsVisible())

-- A confirmed druid gets a separate texture slot, even when the winning name is long.
CLASS_ICON_TCOORDS.DRUID = {0.50, 0.75, 0, 0.25}
wallTime, historyTime = wallTime + 3, historyTime + 3
local druid = {playerName = "Трупосвет Полноеимя", playerClass = "DRUID", state = 3, roll = 88}
drops[15] = {lootListKey = 15, itemHyperlink = cloth, startTime = historyTime, rollInfos = {druid}, winner = druid}
fire("LOOT_HISTORY_UPDATE_DROP", 20, 15)
local druidRow = nextVisibleRow(LootRollsPlusFrame)
contains(druidRow.right.value, "Greed 88")
contains(druidRow.player.value, "Трупосвет")
assert(not druidRow.player.value:find("Полноеимя", 1, true))
assert(druidRow.classIcon:IsShown() and druidRow.classIcon.coords[1] == CLASS_ICON_TCOORDS.DRUID[1])
assert(not druidRow.classUnknown:IsShown())

local frame = LootRollsPlusFrame
local grip = LootRollsPlusResizeGrip
do
    local settings = LootRollsPlusDB
    settings.windowHeight = 51
    frame:RefreshListLayout()
    local row = nextVisibleRow(frame)
    row:GetScript("OnEnter")(row)
    local firstLink = row.entry.link
    frame:GetScript("OnMouseWheel")(frame, -1)
    assert(row.entry.link ~= firstLink and GameTooltip:IsOwned(row) and tooltip[1] == row.entry.link)
    row:GetScript("OnLeave")(row)
    frame:GetScript("OnMouseWheel")(frame, 1)
    assert(row.entry.link == firstLink)
    settings.lockList = true
    local tab = LootRollsPlusHistoryTab
    tab:GetScript("OnClick")(tab)
    local handle = LootRollsPlusHistoryResizeGrip
    assert(not handle:IsShown())
    handle:GetScript("OnMouseUp")(handle, "RightButton")
    assert(settings.windowHeight == 51)
    tab:GetScript("OnClick")(tab)
    settings.lockList, settings.windowHeight = false, nil
    frame:RefreshListLayout()
end
local width = frame:GetWidth()
assert(frame.resizeBounds[1] < width and frame.resizeBounds[3] > width and frame.resizeBounds[2] == 51)
do
    local settings = LootRollsPlusDB
    grip:GetScript("OnMouseDown")(grip, "LeftButton")
    frame:SetWidth(390)
    frame:GetScript("OnSizeChanged")(frame, 390, frame:GetHeight())
    grip:GetScript("OnMouseUp")(grip, "LeftButton")
    assert(settings.windowWidth == 390 and not settings.windowHeight and druidRow:GetWidth() == 382)
    settings.compactItems = true
    frame:RefreshListLayout()
    assert(frame:GetWidth() < width and not druidRow.left:IsShown() and druidRow.icon:IsShown())
    do
        local x, y = 500, 300
        GetCursorPosition = function() return x, y end
        frame.mockScale, frame.mockTop = 2, 600
        frame.mockLeft, frame.mockRight = 240, 430
        settings.compactWidth = 340
        frame:RefreshListLayout()
        local anchor = frame.lastPoint
        grip:GetScript("OnMouseDown")(grip, "LeftButton")
        grip:GetScript("OnMouseUp")(grip, "LeftButton")
        assert(anchor == frame.lastPoint, "a click without movement must preserve the window anchor")
        grip:GetScript("OnMouseDown")(grip, "LeftButton")
        x = 340
        grip:GetScript("OnUpdate")(grip)
        assert(frame:GetWidth() == 260)
        x, y = 50, 900
        grip:GetScript("OnMouseUp")(grip, "LeftButton")
        assert(frame:GetWidth() == 190 and frame:GetHeight() == 43 and not grip:GetScript("OnUpdate"))
        assert(frame.lastPoint[1] == "TOPRIGHT")
        assert(frame.summaryButton.symbol:IsShown())
        local preferred = settings.compactWidth
        grip:GetScript("OnMouseDown")(grip, "LeftButton")
        y = y - 70
        grip:GetScript("OnUpdate")(grip)
        druidRow.right.mockGlyphWidth = 19
        frame:GetScript("OnSizeChanged")(frame, frame:GetWidth(), frame:GetHeight())
        assert(frame:GetWidth() > preferred)
        grip:GetScript("OnMouseUp")(grip, "LeftButton")
        assert(settings.compactWidth == preferred, "a vertical drag saved a temporary result width")
        druidRow.right.mockGlyphWidth = nil
        settings.windowHeight = 43
        frame:RefreshListLayout()
        assert(frame:GetWidth() == preferred)
        settings.compactWidth = 220
        frame:RefreshListLayout()
        grip:GetScript("OnMouseDown")(grip, "LeftButton")
        x, y = x - 30, y - 70
        grip:GetScript("OnUpdate")(grip)
        assert(frame:GetWidth() == 205)
        druidRow.right.mockGlyphWidth = 19
        frame:GetScript("OnSizeChanged")(frame, frame:GetWidth(), frame:GetHeight())
        grip:GetScript("OnMouseUp")(grip, "LeftButton")
        assert(frame:GetWidth() > 220 and settings.compactWidth == 205,
            "a newly revealed row replaced the width requested by a diagonal drag")
        druidRow.right.mockGlyphWidth = nil
        settings.windowHeight = 43
        frame:RefreshListLayout()
        assert(frame:GetWidth() == 205)
        settings.compactWidth = preferred
        frame:RefreshListLayout()
        frame.title.mockGlyphWidth = 80 / #"Loot Rolls Plus"
        frame:FitListWidth(0)
        assert(frame.title:IsShown() and frame.title:GetText():find("Loot Rolls Plus", 1, true),
            "an 80-unit title fits between the die and Summary at minimum width")
        frame.title.mockGlyphWidth = 9
        frame:FitListWidth(0)
        assert(frame.title:IsShown() and frame.title:GetText():find("LRP", 1, true))
        frame.title.mockGlyphWidth = 5
        frame:FitListWidth(0)
        assert(frame.title:GetText():find("Loot Rolls Plus", 1, true))
        frame.title.mockGlyphWidth = nil
        frame.summaryButton:GetScript("OnEnter")(frame.summaryButton)
        assert(GameTooltip:IsOwned(frame.summaryButton))
        frame.summaryButton:GetScript("OnLeave")(frame.summaryButton)
        assert(not GameTooltip:IsOwned(frame.summaryButton))
        local tab = frame.summaryButton
        tab:GetScript("OnClick")(tab)
        assert(tab:IsVisible() and tab.active and tab.symbol:IsVisible())
        mouseDown("LeftButton", tab.symbol)
        assert(frame.history:IsVisible())
        mouseDown("LeftButton", UIParent)
        assert(not frame.history:IsShown() and not tab.active)
        frame.mockLeft, frame.mockScale, frame.mockTop, frame.mockRight, GetCursorPosition = nil, nil, nil, nil, nil
        settings.compactWidth, settings.windowHeight = nil, nil
        frame:RefreshListLayout()
    end
    contains(druidRow.right.value, "Greed 88")
    druidRow:GetScript("OnEnter")(druidRow)
    assert(GameTooltip:IsOwned(druidRow) and tooltip[1] == cloth)
    druidRow:GetScript("OnLeave")(druidRow)
    -- Native sizing is used when the client cannot report cursor geometry.
    -- Only a real width change should replace the user's preferred size.
    local originalWidth = frame:GetWidth()
    grip:GetScript("OnMouseDown")(grip, "LeftButton")
    assert(not grip:GetScript("OnUpdate"))
    druidRow.right.mockGlyphWidth = 19
    frame:SetHeight(frame:GetHeight() + 17)
    frame:GetScript("OnSizeChanged")(frame, frame:GetWidth(), frame:GetHeight())
    assert(frame:GetWidth() > originalWidth)
    grip:GetScript("OnMouseUp")(grip, "LeftButton")
    assert(not settings.compactWidth, "native sizing saved an automatically widened result")
    assert(druidRow.right:GetWidth() >= druidRow.right:GetUnboundedStringWidthForText(druidRow.right.value))
    assert(frame:GetWidth() >= druidRow.right:GetWidth() + 8 + 19 + 81 and not settings.compactWidth,
        "a long localized result should enlarge the list without changing the saved width")
    druidRow.right.mockGlyphWidth = nil
    frame:RefreshListLayout()
    assert(frame:GetWidth() == originalWidth)
    grip:GetScript("OnMouseDown")(grip, "LeftButton")
    frame:SetSize(264.99998, 50.99998)
    frame:GetScript("OnSizeChanged")(frame, 265, 51)
    grip:GetScript("OnMouseUp")(grip, "LeftButton")
    assert(settings.compactWidth == 265 and settings.windowHeight == 51)
    assert(druidRow.player:GetWidth() > 60 and druidRow.player:GetWidth() - 60 <= 265 - druidRow.requiredWidth,
        "compact mode should use spare width for player names")
    frame.mockRight, frame.mockTop = 269, 62
    SlashCmdList.LOOTROLLSPLUS("history")
    assert(frame:GetWidth() == 430 and frame:GetHeight() == 128)
    assert(frame.lastPoint[1] == "TOPLEFT" and frame.lastPoint[5] >= 128)
    frame.mockRight, frame.mockTop = 434, 128
    frame:SaveListPosition()
    assert(settings.pos[3] == 269 and settings.pos[4] == 62, "temporary expansion must not move the saved list")
    SlashCmdList.LOOTROLLSPLUS("history")
    assert(frame:GetWidth() == 265 and frame:GetHeight() == 43 and settings.windowHeight == 51)
    assert(frame.lastPoint[4] == 269 and frame.lastPoint[5] == 62)
    frame.mockRight, frame.mockTop = nil, nil
    settings.compactItems = false
    frame:RefreshListLayout()
    assert(frame:GetWidth() == 390 and druidRow.left:IsShown())
    settings.windowWidth, settings.compactWidth, settings.windowHeight = nil, nil, nil
    frame:RefreshListLayout()
end
grip:GetScript("OnMouseDown")(grip, "LeftButton")
assert(frame.sizingDirection == "BOTTOMRIGHT")
do
    local screenWidth, screenHeight = UIParent:GetWidth(), UIParent:GetHeight()
    UIParent:SetSize(1000, 281)
    fire("UI_SCALE_CHANGED")
    grip:GetScript("OnMouseUp")(grip, "LeftButton")
    assert(frame.resizeBounds[4] == 265, "screen changes during a drag must refresh the resize limit")
    UIParent:SetSize(screenWidth, screenHeight)
    fire("DISPLAY_SIZE_CHANGED")
    grip:GetScript("OnMouseDown")(grip, "LeftButton")
end
frame:SetHeight(frame.resizeBounds[4])
frame:GetScript("OnSizeChanged")(frame, width, frame:GetHeight())
grip:GetScript("OnMouseUp")(grip, "LeftButton")
assert(LootRollsPlusDB.windowHeight == frame.resizeBounds[4] and frame:GetHeight() == frame.resizeBounds[4])
loadAddon(true)
frame, grip = LootRollsPlusFrame, LootRollsPlusResizeGrip
assert(frame:GetHeight() == frame.resizeBounds[4] and frame:GetWidth() == width)
grip:GetScript("OnMouseUp")(grip, "RightButton")
assert(not LootRollsPlusDB.windowHeight and frame:GetHeight() < frame.resizeBounds[4])

local equipped = "|cff00ff00|Hitem:4321::::::::|h[Equipped robe]|h|r"
function UnitGUID(unit) if unit == "player" then return "Player-Test" end end
function GetInventorySlotInfo(slot) if slot == "ChestSlot" then return 5 end end
function GetInventoryItemLink(unit, slot)
    assert(unit == "player" and slot == 5)
    return equipped
end
wallTime, historyTime = wallTime + 3, historyTime + 3
local selfRoll = {playerName = "Self", playerClass = "PALADIN", state = 0, roll = 98}
local otherRoll = {playerName = "Other", playerClass = "MAGE", state = 3, roll = 40}
local absentRoll = {playerName = "Absent", playerClass = "MAGE", state = 3, roll = 30}
drops[16] = {lootListKey = 16, itemHyperlink = cloth, startTime = historyTime,
    rollInfos = {selfRoll, otherRoll, absentRoll}, winner = selfRoll}
fire("LOOT_HISTORY_UPDATE_DROP", 20, 16)
local comparisonRow = nextVisibleRow(frame)
UIParent:SetSize(1000, 800)
frame.mockLeft, frame.mockBottom, frame.mockTop = 14, 10, 190
local leftCard, rightCard = LootRollsPlusDroppedTooltip, LootRollsPlusEquippedTooltip
leftCard:SetSize(300, 200)
rightCard:SetSize(280, 180)
C_CurrencyInfo = {GetCoinTextureString = function(copper) return tostring(copper) .. "c" end}
Enum.TooltipDataLineType = { SellPrice = 91 }
local vendorPrice = 1976
C_Item.GetItemInfo = function(link)
    if link == cloth then return nil, nil, nil, nil, nil, nil, nil, nil, nil, nil, vendorPrice end
end
local auctionPrice = 7500
Auctionator = {API = {v1 = {GetAuctionPriceByItemLink = function(caller, link)
    assert(caller == "LootRollsPlus" and link == cloth)
    return auctionPrice
end}}}
local mastercraftEnabled = true
local mastercraftLoadingOnly
C_AddOns = {IsAddOnLoaded = function(name)
    local present = name == "Mastercraft" and mastercraftEnabled
    return present, present and not mastercraftLoadingOnly
end}
local mastercraftLabel, mastercraftValue = "Disenchant", "~14s 97c"
local displayedMastercraftItem
local stockSetHyperlink = GameTooltip.SetHyperlink
function GameTooltip:SetHyperlink(link)
    stockSetHyperlink(self, link)
    self.displayedLink = displayedMastercraftItem or link
    local rows = {
        {"Disenchant", "~99g"},
        {"|cff4da6ffMastercraft|r"},
        {"Auction", "~75s"},
    }
    for _, row in ipairs(self.mastercraftRowsBeforeEstimate or {}) do rows[#rows + 1] = row end
    rows[#rows + 1] = {mastercraftLabel, mastercraftValue}
    self.mastercraftLineCount = #rows
    for i, row in ipairs(rows) do
        _G["GameTooltipTextLeft" .. i] = {
            GetText = function() return row[1] end,
            GetTextColor = function() return 0.60, 0.63, 0.70 end,
        }
        _G["GameTooltipTextRight" .. i] = {
            GetText = function() return row[2] end,
            IsShown = function() return row[3] ~= false end,
        }
    end
end
function GameTooltip:GetItem() return nil, self.displayedLink end
function GameTooltip:NumLines() return self.mastercraftLineCount or 4 end
local loadedItem
Item = {CreateFromItemLink = function(_, link)
    assert(link == cloth)
    return {ContinueOnItemLoad = function(_, onLoad) loadedItem = onLoad end}
end}
displayedMastercraftItem = "|cff1eff00|Hitem:99999::::::::|h[Previous item]|h|r"
leftCard.failNextHyperlink = true
comparisonRow:GetScript("OnClick")(comparisonRow)
assert(leftCard:IsVisible() and not leftCard.tooltipLink)
contains(leftCard.value, "Loading item")
assert(rightCard.tooltipLink == equipped, "cold drop data should not delay the equipped item")
displayedMastercraftItem = nil
local foreignOwner = {}
GameTooltip:SetOwner(foreignOwner, "ANCHOR_RIGHT")
assert(loadedItem, "a cold tooltip must schedule an item-data retry")()
flushTimers()
assert(GameTooltip:IsOwned(foreignOwner), "a delayed price read must not replace another tooltip")
assert(#leftCard.doubleLines == 2, "the comparison should redraw without interrupting the other tooltip")
GameTooltip:Hide()
flushTimers()
Item = nil
assert(leftCard:IsVisible() and leftCard.tooltipLink == cloth)
assert(rightCard:IsVisible() and rightCard.tooltipLink == equipped)
assert(#leftCard.doubleLines == 3 and leftCard.doubleLines[1][1] == "Vendor"
    and leftCard.doubleLines[1][2] == "1976c")
assert(#leftCard.excludedLines == 1 and leftCard.excludedLines[1] == Enum.TooltipDataLineType.SellPrice)
assert(not rightCard.excludedLines)
assert(leftCard.doubleLines[2][1] == "Auction" and leftCard.doubleLines[2][2] == "7500c")
assert(leftCard.doubleLines[3][1] == "Disenchant" and leftCard.doubleLines[3][2] == "~14s 97c")
do
    local saved = LootRollsPlusDB.uiLocale
    LootRollsPlusDB.uiLocale = "ruRU"
    latestNS.Appearance.Refresh()
    assert(latestNS.Locale.Current() == "ruRU")
    local prompt = StaticPopupDialogs.LOOTROLLSPLUS_CLEAR
    assert(prompt.button1 == "Clear" and prompt.button2 == "Cancel" and prompt.text:find("cannot be undone"),
        "the shared popup uses the English client's font, not the addon's Cyrillic font")
    assert(leftCard.doubleLines[1][1] == "Торговец" and leftCard.doubleLines[2][1] == "Аукцион"
        and leftCard.doubleLines[3][1] == "Распыление", "an open comparison should follow language changes")
    LootRollsPlusDB.uiLocale = saved
    latestNS.Appearance.Refresh()
    assert(leftCard.doubleLines[1][1] == "Vendor")
end
assert(#rightCard.doubleLines == 0)
contains(rightCard.footer, "Equipped now")
assert(leftCard.lastPoint[1] == "BOTTOMRIGHT" and rightCard.lastPoint[1] == "BOTTOMLEFT")
assert(leftCard.lastPoint[2] == frame and rightCard.lastPoint[2] == frame)
assert(rightCard.lastPoint[4] - leftCard.lastPoint[4] == 8 and leftCard.lastPoint[5] == rightCard.lastPoint[5])
assert(leftCard.lastPoint[4] >= 286, "the pair should stay on screen near the left edge")
UIParent:SetSize(700, 800)
frame.mockLeft = 470
fire("DISPLAY_SIZE_CHANGED")
assert(frame.mockLeft + rightCard.lastPoint[4] + rightCard:GetWidth() <= 700,
    "an open main comparison must reflow when the viewport shrinks")
UIParent:SetSize(550, 800)
frame.mockLeft = 230
fire("DISPLAY_SIZE_CHANGED")
assert(leftCard.lastPoint[1] == "BOTTOMLEFT" and leftCard.lastPoint[2] == UIParent
    and leftCard.lastPoint[3] == "BOTTOMLEFT", "the comparison must stack when the pair cannot fit side by side")
assert(rightCard.lastPoint[1] == "BOTTOMLEFT" and rightCard.lastPoint[2] == UIParent
    and rightCard.lastPoint[3] == "BOTTOMLEFT" and leftCard.lastPoint[4] == rightCard.lastPoint[4])
assert(rightCard.lastPoint[5] > frame.mockTop
    and leftCard.lastPoint[5] >= rightCard.lastPoint[5] + rightCard:GetHeight()
    and leftCard.lastPoint[5] + leftCard:GetHeight() <= UIParent:GetHeight())
assert(leftCard.lastPoint[4] >= 0 and leftCard.lastPoint[4] + leftCard:GetWidth() <= UIParent:GetWidth())
UIParent:SetSize(1000, 800)
frame.mockLeft = 14
fire("DISPLAY_SIZE_CHANGED")
assert(leftCard.lastPoint[1] == "BOTTOMRIGHT" and rightCard.lastPoint[1] == "BOTTOMLEFT"
    and leftCard.lastPoint[2] == frame and rightCard.lastPoint[2] == frame,
    "return to side-by-side when space is restored")
do
    local previousSetPoint = frame.SetPoint
    frame.SetPoint = function(self, point, relative, relativePoint, x, y)
        previousSetPoint(self, point, relative, relativePoint, x, y)
        if point == "CENTER" and relative == UIParent then
            local screenWidth = UIParent:GetWidth()
            self.mockLeft = math.min(screenWidth - self:GetWidth(), screenWidth / 2 + x - self:GetWidth() / 2)
        end
    end
    SlashCmdList.LOOTROLLSPLUS("pos")
    frame.SetPoint = previousSetPoint
    flushTimers()
    assert(LootRollsPlusDetails:IsShown() and rightCard.lastPoint[4] - leftCard.lastPoint[4] == 8)
    assert(frame.mockLeft + rightCard.lastPoint[4] + rightCard:GetWidth() <= UIParent:GetWidth(),
        "resetting the window position must reflow its open comparison")
    frame.mockLeft = 14
    fire("DISPLAY_SIZE_CHANGED")
end
assert(#LootRollsPlusDetails.children == 2, "the comparison should only have two tooltip frames")
assert(comparisonRow.entry.inspections.Self.links[1] == equipped, "opening the roll should inspect its winner")
comparisonRow:GetScript("OnClick")(comparisonRow)
do
    local saved = comparisonRow.entry.inspections.Self
    saved.atDrop, saved.guid = true, "Player-Test"
    local instant, originalItem = C_Item.GetItemInfoInstant, Item
    for _, scenario in ipairs({"mastercraft", "shared tooltip", "late price", "late stats"}) do
        local withMastercraft = scenario == "mastercraft"
        local late = scenario == "late price" or scenario == "late stats"
        timerNow = timerNow + 16
        flushTimers()
        mastercraftEnabled = withMastercraft
        if scenario ~= "shared tooltip" then C_Item.GetItemInfoInstant = function() return nil end end
        local callback, requests = nil, 0
        Item = {CreateFromItemLink = function(_, link)
            return {ContinueOnItemLoad = function(_, ready)
                if link == cloth then callback, requests = ready, requests + 1 end
            end}
        end}
        vendorPrice, auctionPrice, mastercraftValue = nil, nil, "no price"
        comparisonRow:GetScript("OnClick")(comparisonRow)
        assert(#leftCard.doubleLines == 0 and rightCard.tooltipLink == equipped)
        if scenario == "shared tooltip" then
            local other
            for _, row in ipairs(frame.children) do
                if row.entry and row.entry.link == cloth and row ~= comparisonRow and row:IsVisible() then
                    other = row
                    break
                end
            end
            assert(other and other.entry ~= comparisonRow.entry)
            other:GetScript("OnClick")(other)
        else
            timerNow = timerNow + 16
            flushTimers()
            latestNS.Appearance.Refresh()
            assert(requests == 1, "an inspection at drop must not let a Need warning rearm the price request")
        end
        if not late then C_Item.GetItemInfoInstant = instant end
        vendorPrice, auctionPrice, mastercraftValue = 1976, 7500, "~14s 97c"
        local stats = C_Item.GetItemStats
        if scenario == "late stats" then C_Item.GetItemStats = function() return nil end end
        if scenario == "late price" then auctionPrice = nil end
        if scenario == "shared tooltip" then GameTooltip:SetOwner(foreignOwner, "ANCHOR_RIGHT") end
        assert(callback, "an uncached vendor price needs a single item request even with a saved slot")()
        flushTimers()
        if late then
            auctionPrice = 7500
            timerNow = timerNow + 0.6
            flushTimers()
            assert(requests == 1, "a comparison retry restarted the Need warning item request: " .. scenario)
            C_Item.GetItemInfoInstant, C_Item.GetItemStats = instant, stats
        end
        assert(#leftCard.doubleLines == (withMastercraft and 3 or 2) and leftCard.doubleLines[1][2] == "1976c",
            "saved equipment must not prevent late price updates")
        if scenario == "shared tooltip" then
            assert(GameTooltip:IsOwned(foreignOwner), "vendor and auction prices need no access to the shared tooltip")
            GameTooltip:Hide()
            flushTimers()
        end
        timerNow = timerNow + 16
        flushTimers()
        assert(requests == 1 and (not withMastercraft or rightCard.tooltipLink == equipped))
        mouseDown("LeftButton", UIParent)
    end
    saved.atDrop, saved.guid, Item, mastercraftEnabled = nil, nil, originalItem, true
end
timerNow = timerNow + 16
flushTimers()
mastercraftValue = "|cff5c6373no price|r"
loadedItem = nil
Item = {CreateFromItemLink = function()
    return {ContinueOnItemLoad = function(_, callback) loadedItem = callback end}
end}
leftCard.failNextHyperlink = true
comparisonRow:GetScript("OnClick")(comparisonRow)
leftCard.failHyperlink = true
timerNow = timerNow + 16
flushTimers()
flushTimers()
contains(leftCard.value, "Item data unavailable")
leftCard.failHyperlink = nil
mastercraftValue = "~14s 97c"
assert(loadedItem, "custom card must request cold data even when the stock tooltip has the right item")()
flushTimers()
assert(leftCard.doubleLines[3] and leftCard.doubleLines[3][2] == "~14s 97c",
    "the cold card must re-read Mastercraft even when the stock tooltip recognized the item")
comparisonRow:GetScript("OnClick")(comparisonRow)
timerNow = timerNow + 16
flushTimers()
do
    local attempts = 0
    Item = {CreateFromItemLink = function()
        return {ContinueOnItemLoad = function()
            attempts = attempts + 1
            error("item no longer exists")
        end}
    end}
    leftCard.failNextHyperlink = true
    comparisonRow:GetScript("OnClick")(comparisonRow)
    contains(leftCard.value, "Item data unavailable")
    assert(rightCard.tooltipLink == equipped, "an unavailable drop should still show its saved comparison")
    assert(attempts == 1, "an invalid item must not be requested twice on a single click")
    comparisonRow:GetScript("OnClick")(comparisonRow)
    local instant = C_Item.GetItemInfoInstant
    for _, missing in ipairs({"prices", "slot", "both"}) do
        mastercraftEnabled = missing ~= "slot"
        displayedMastercraftItem = "|cff1eff00|Hitem:99999::::::::|h[Previous item]|h|r"
        if missing ~= "prices" then C_Item.GetItemInfoInstant = function() end end
        attempts = 0
        for click = 1, 2 do
            leftCard.failNextHyperlink = true
            comparisonRow:GetScript("OnClick")(comparisonRow)
            contains(leftCard.value, "Item data unavailable")
            assert(attempts == click, missing .. " tried " .. attempts .. " loads in " .. click .. " clicks")
            comparisonRow:GetScript("OnClick")(comparisonRow)
        end
        C_Item.GetItemInfoInstant = instant
    end
    displayedMastercraftItem, mastercraftEnabled = nil, true
end
do
    local loads, complete = 0
    Item = {CreateFromItemLink = function()
        return {ContinueOnItemLoad = function(_, callback) loads, complete = loads + 1, callback end}
    end}
    for _, lag in ipairs({"auction", "disenchant", "both", "cached vendor", "busy tooltip"}) do
        vendorPrice, auctionPrice, mastercraftValue = nil, nil, "no price"
        if lag == "cached vendor" then
            vendorPrice, mastercraftValue = 1976, "~14s 97c"
            leftCard.failNextHyperlink = true
        end
        comparisonRow:GetScript("OnClick")(comparisonRow)
        vendorPrice = 1976
        if lag == "disenchant" or lag == "busy tooltip" then auctionPrice = 7500 end
        if lag == "auction" then mastercraftValue = "~14s 97c" end
        if lag == "busy tooltip" then GameTooltip:SetOwner(foreignOwner, "ANCHOR_RIGHT") end
        assert(complete)()
        flushTimers()
        if lag == "busy tooltip" then
            assert(GameTooltip:IsOwned(foreignOwner))
            GameTooltip:Hide()
            flushTimers()
        end
        assert(#leftCard.doubleLines == (lag == "both" and 1 or 2))
        auctionPrice, mastercraftValue = 7500, "~14s 97c"
        timerNow = timerNow + 0.6
        flushTimers()
        assert(#leftCard.doubleLines == 3 and leftCard.doubleLines[2][2] == "7500c"
            and leftCard.doubleLines[3][2] == mastercraftValue, "late addon estimate missing: " .. lag)
        comparisonRow:GetScript("OnClick")(comparisonRow)
        timerNow = timerNow + 16
        flushTimers()
        assert(loads == 1 and not leftCard:IsVisible())
        loads, complete = 0, nil
    end
    vendorPrice, auctionPrice, mastercraftValue = nil, nil, "no price"
    comparisonRow:GetScript("OnClick")(comparisonRow)
    assert(complete)()
    flushTimers()
    assert(#leftCard.doubleLines == 0)
    vendorPrice, auctionPrice, mastercraftValue = 1976, 7500, "~14s 97c"
    GameTooltip:SetOwner(foreignOwner, "ANCHOR_RIGHT")
    timerNow = timerNow + 0.5
    flushTimers()
    assert(GameTooltip:IsOwned(foreignOwner) and #leftCard.doubleLines == 2,
        "early item callbacks must not freeze prices or steal the shared tooltip")
    GameTooltip:Hide()
    flushTimers()
    assert(#leftCard.doubleLines == 3 and leftCard.doubleLines[3][2] == mastercraftValue)
    comparisonRow:GetScript("OnClick")(comparisonRow)
    timerNow = timerNow + 16
    flushTimers()
    assert(loads == 1 and not leftCard:IsVisible())
end
local itemMetadata = C_Item.GetItemInfoInstant
C_Item.GetItemInfoInstant = function() return nil end
local coldSlotReady
Item = {CreateFromItemLink = function()
    return {ContinueOnItemLoad = function(_, callback) coldSlotReady = callback end}
end}
comparisonRow.entry.inspections.Self = nil
vendorPrice, auctionPrice, mastercraftValue = nil, nil, "no price"
comparisonRow:GetScript("OnClick")(comparisonRow)
contains(rightCard.value, "Loading item")
assert(leftCard.tooltipLink == cloth and #leftCard.doubleLines == 0)
do
    local request = assert(coldSlotReady)
    for i = 1, 3 do
        timerNow = timerNow + 16
        flushTimers()
        flushTimers()
        contains(rightCard.value, "Item data unavailable")
        assert(coldSlotReady == request, "a Need warning must not restart a timed-out comparison")
    end
end
C_Item.GetItemInfoInstant = itemMetadata
vendorPrice, auctionPrice, mastercraftValue = 1976, 7500, "~14s 97c"
-- The earlier cold tooltip can own the same bounded item request.
local finishColdSlot = assert(coldSlotReady or loadedItem)
finishColdSlot()
flushTimers()
assert(rightCard.tooltipLink == equipped, "loaded slot metadata must resume the selected inspection")
assert(#leftCard.doubleLines == 3 and leftCard.doubleLines[3][2] == mastercraftValue,
    "late slot data must also refresh the prices of an already visible item")
Item = nil
mastercraftLoadingOnly = true
comparisonRow:GetScript("OnClick")(comparisonRow)
comparisonRow:GetScript("OnClick")(comparisonRow)
assert(#leftCard.doubleLines == 2, "a loading-only price provider must not be used")
mastercraftLoadingOnly = nil
mastercraftLabel = "Распыление (не хватает некоторых цен)"
comparisonRow:GetScript("OnClick")(comparisonRow)
comparisonRow:GetScript("OnClick")(comparisonRow)
assert(leftCard.doubleLines[3][1] == "Disenchant (partial)")
for _, estimate in ipairs({
    {"分解", "Disenchant"}, {"分解（部分价格缺失）", "Disenchant (partial)"},
    {"Disincantare", "Disenchant"}, {"Disincanto (mancano alcuni prezzi)", "Disenchant (partial)"},
}) do
    mastercraftLabel = estimate[1]
    comparisonRow:GetScript("OnClick")(comparisonRow)
    comparisonRow:GetScript("OnClick")(comparisonRow)
    assert(leftCard.doubleLines[3] and leftCard.doubleLines[3][1] == estimate[2],
        "Missing Mastercraft estimate for " .. estimate[1])
end
GameTooltip.mastercraftRowsBeforeEstimate = {
    {"Vendor", "12s"},
    {"Owner", "Alts"},
    {"Materials", "First group"},
    {" ", "Continuation with a right column"},
    {"Tracked materials", "4"},
}
mastercraftLabel = "Disenchant"
comparisonRow:GetScript("OnClick")(comparisonRow)
comparisonRow:GetScript("OnClick")(comparisonRow)
assert(leftCard.doubleLines[3] and leftCard.doubleLines[3][2] == "~14s 97c",
    "a reordered Mastercraft estimate must survive preceding sections and continuation lines")
GameTooltip.mastercraftRowsBeforeEstimate = {{" ", "~12s (stale hidden text)", false}, {"Another AddOn"}}
comparisonRow:GetScript("OnClick")(comparisonRow)
comparisonRow:GetScript("OnClick")(comparisonRow)
assert(#leftCard.doubleLines == 2, "a lookalike estimate after the Mastercraft section must be ignored")
GameTooltip.mastercraftRowsBeforeEstimate = nil
displayedMastercraftItem = cloth:gsub("item:123:", "item:123:1")
comparisonRow:GetScript("OnClick")(comparisonRow)
comparisonRow:GetScript("OnClick")(comparisonRow)
assert(#leftCard.doubleLines == 2, "the same item ID with a different link must not reuse another tooltip's estimate")
displayedMastercraftItem = nil
mastercraftValue = "|cff5c6373no price|r"
comparisonRow:GetScript("OnClick")(comparisonRow)
comparisonRow:GetScript("OnClick")(comparisonRow)
assert(#leftCard.doubleLines == 2, "a missing estimate must not reserve a line")
mastercraftEnabled = false
SlashCmdList.LOOTROLLSPLUS("config")
local positionChoices = {}
for _, child in ipairs(LootRollsPlusShowLiveRolls:GetParent().children) do
    if child.position then positionChoices[child.position] = child end
end
assert(positionChoices.auto:GetChecked())
positionChoices.below:GetScript("OnClick")(positionChoices.below)
assert(positionChoices.below:GetChecked() and not positionChoices.auto:GetChecked())
assert(LootRollsPlusDB.playerListPosition == "below" and leftCard.lastPoint[1] == "TOPRIGHT")
positionChoices.above:GetScript("OnClick")(positionChoices.above)
assert(LootRollsPlusDB.playerListPosition == "above" and leftCard.lastPoint[1] == "BOTTOMRIGHT")
positionChoices.auto:GetScript("OnClick")(positionChoices.auto)
assert(LootRollsPlusDB.playerListPosition == "auto" and leftCard.lastPoint[1] == "BOTTOMRIGHT")
SlashCmdList.LOOTROLLSPLUS("config")
local savedEquipment = comparisonRow.entry.inspections.Self
comparisonRow.entry.inspections.Self = {
    class = "PALADIN", guid = "Player-Test", count = 1, links = {}, empty = {[1] = true},
    atDrop = true, at = time(),
}
fire("PLAYER_ENTERING_WORLD", false, false)
assert(leftCard.tooltipLink == cloth and not rightCard.tooltipLink)
contains(rightCard.value, "Equipment slot is empty")
contains(rightCard.value, "Inspected near the roll")
contains(rightCard.value, date("%H:%M", comparisonRow.entry.inspections.Self.at))
local cachedOffHand = "|cff00ff00|Hitem:4322::::::::|h[Equipped offhand]|h|r"
ITEM_MOD_AGILITY_SHORT = "Agility"
function C_Item.GetItemStats(link)
    if link == cloth then return {ITEM_MOD_AGILITY_SHORT = 8} end
    if link == equipped then return {ITEM_MOD_AGILITY_SHORT = 5} end
    if link == cachedOffHand then return {ITEM_MOD_AGILITY_SHORT = 10} end
end
comparisonRow.entry.inspections.Self = {class = "PALADIN", guid = "Player-Test", count = 2, links = {[2] = cachedOffHand}}
fire("PLAYER_ENTERING_WORLD", false, false)
assert(leftCard.tooltipLink == cloth and rightCard.tooltipLink == cachedOffHand)
contains(leftCard.footer, "-2 Agility")
assert(not rightCard.value, "an available item must replace the unavailable message")
comparisonRow.entry.inspections.Self = {class = "PALADIN", guid = "Player-Test", count = 2, links = {equipped, cachedOffHand}}
fire("PLAYER_ENTERING_WORLD", false, false)
assert(rightCard.tooltipLink == equipped)
contains(rightCard.footer, "1/2")
contains(leftCard.footer, "+3 Agility")
contains(leftCard.plainLines[#leftCard.plainLines - 1].value, "Item differences")
assert(#leftCard.doubleLines == 2, "stat changes must preserve vendor and auction prices")
do
    local stats, warm, reads = C_Item.GetItemStats, false, 0
    C_Item.GetItemStats = function(link)
        if link == equipped then
            reads = reads + 1
            if not warm then return end
        end
        return stats(link)
    end
    local function tick(seconds)
        timerNow = timerNow + seconds
        flushTimers()
    end
    local instant = C_Item.GetItemInfoInstant
    C_Item.GetItemInfoInstant = function(link)
        if link == cloth and not warm then return nil end
        return instant(link)
    end
    fire("PLAYER_ENTERING_WORLD", false, false)
    assert(not leftCard.footer and #leftCard.doubleLines == 2)
    warm = true
    tick(0.6)
    contains(leftCard.footer, "+3 Agility")
    assert(#leftCard.doubleLines == 2, "late stats must preserve the prices")
    local before = reads
    tick(3)
    assert(reads == before, "resolved item stats must stop retrying")
    C_Item.GetItemInfoInstant = instant
    warm = false
    fire("PLAYER_ENTERING_WORLD", false, false)
    before = reads
    tick(0.6)
    tick(3)
    assert(reads == before + 2, "unavailable stats need a bounded retry")
    fire("PLAYER_ENTERING_WORLD", false, false)
    before = reads
    tick(4)
    assert(reads == before, "redraws must not restart exhausted stats retries")
    C_Item.GetItemStats = stats
    fire("PLAYER_ENTERING_WORLD", false, false)
end
do
    local down, up = rightCard:GetScript("OnMouseDown"), rightCard:GetScript("OnMouseUp")
    up(rightCard, "LeftButton")
    assert(rightCard.tooltipLink == equipped, "releasing from outside must not switch the slot")
    mouseDown("LeftButton", rightCard)
    down(rightCard, "LeftButton")
    comparisonRow.entry.inspections.Self = {class = "PALADIN", guid = "Player-Test", count = 2,
        links = {equipped, shield}}
    fire("PLAYER_ENTERING_WORLD", false, false)
    up(rightCard, "LeftButton")
    assert(rightCard.tooltipLink == equipped, "held slot click must not retarget a replacement equipment snapshot")
    comparisonRow.entry.inspections.Self = {class = "PALADIN", guid = "Player-Test", count = 2,
        links = {equipped, cachedOffHand}}
    fire("PLAYER_ENTERING_WORLD", false, false)
end
mouseDown("LeftButton", rightCard)
rightCard:GetScript("OnMouseDown")(rightCard, "LeftButton")
fire("PLAYER_ENTERING_WORLD", false, false)
rightCard:GetScript("OnMouseUp")(rightCard, "LeftButton")
assert(leftCard.tooltipLink == cloth and rightCard.tooltipLink == cachedOffHand)
contains(rightCard.footer, "2/2")
contains(leftCard.footer, "-2 Agility")
fire("PLAYER_ENTERING_WORLD", false, false)
assert(rightCard.tooltipLink == cachedOffHand, "refreshing the same comparison must retain the selected slot")
comparisonRow.entry.inspections.Self = {class = "PALADIN", guid = "Player-Test", count = 2,
    links = {[2] = cachedOffHand}, empty = {true}, atDrop = true, at = time()}
fire("PLAYER_ENTERING_WORLD", false, false)
assert(rightCard.tooltipLink == cachedOffHand, "a populated second slot should be the default over an empty first slot")
rightCard:GetScript("OnMouseDown")(rightCard, "LeftButton")
rightCard:GetScript("OnMouseUp")(rightCard, "LeftButton")
contains(rightCard.value, "Equipment slot is empty")
contains(rightCard.value, "Inspected near the roll")
contains(rightCard.value, "1/2")
assert(not leftCard.footer and #leftCard.doubleLines == 2, "empty slots must clear stale differences only")
C_Item.GetItemStats, ITEM_MOD_AGILITY_SHORT = nil, nil
comparisonRow.entry.inspections.Self = savedEquipment
fire("PLAYER_ENTERING_WORLD", false, false)
assert(rightCard.tooltipLink == equipped)
mouseDown("LeftButton", UIParent, CreateFrame("Frame", nil, rightCard))
assert(leftCard:IsShown() and rightCard:IsShown(),
    "a later mouse focus nested under the comparison keeps both tooltips open")
mouseDown("RightButton")
assert(not LootRollsPlusDetails:IsShown(), "clicking the world should dismiss the comparison")
assert(not leftCard:IsShown() and not rightCard:IsShown())
comparisonRow:GetScript("OnClick")(comparisonRow)
shift = true
mouseDown("LeftButton", comparisonRow)
shift = false
assert(not LootRollsPlusDetails:IsShown(), "shift-clicking a roll dismisses the comparison")
comparisonRow:GetScript("OnClick")(comparisonRow)
auctionPrice = 0
mouseDown("LeftButton", comparisonRow)
comparisonRow:GetScript("OnClick")(comparisonRow)
assert(not LootRollsPlusDetails:IsShown(), "clicking the same roll should still toggle it closed")
comparisonRow:GetScript("OnClick")(comparisonRow)
assert(leftCard.tooltipLink == cloth and #leftCard.doubleLines == 1 and leftCard.doubleLines[1][1] == "Vendor")
Auctionator.API.v1.GetAuctionPriceByItemLink = function() error("Auctionator not ready") end
comparisonRow:GetScript("OnClick")(comparisonRow)
comparisonRow:GetScript("OnClick")(comparisonRow)
assert(leftCard.tooltipLink == cloth and #leftCard.doubleLines == 1 and leftCard.doubleLines[1][1] == "Vendor")
for _, provider in ipairs({true, {API = true}, {API = {v1 = true}}}) do
    Auctionator = provider
    comparisonRow:GetScript("OnClick")(comparisonRow)
    comparisonRow:GetScript("OnClick")(comparisonRow)
    assert(leftCard.tooltipLink == cloth and #leftCard.doubleLines == 1 and leftCard.doubleLines[1][1] == "Vendor")
end
do
    local itemInfo = C_Item.GetItemInfo
    C_Item.GetItemInfo = function() error("item data unavailable") end
    comparisonRow:GetScript("OnClick")(comparisonRow)
    comparisonRow:GetScript("OnClick")(comparisonRow)
    assert(leftCard.tooltipLink == cloth and not leftCard.excludedLines and #leftCard.doubleLines == 0,
        "an unavailable vendor price must leave the native tooltip intact")
    C_Item.GetItemInfo = itemInfo
end
Auctionator = nil
vendorPrice = 0
comparisonRow:GetScript("OnClick")(comparisonRow)
comparisonRow:GetScript("OnClick")(comparisonRow)
assert(#leftCard.doubleLines == 0, "an unsellable item should not show a vendor line")
assert(not leftCard.excludedLines, "keep the native sell price when Vendor cannot replace it")

-- A late result can change the displayed player while retaining the old voter.
comparisonRow.entry.winner, comparisonRow.entry.winnerClass = "Other", "MAGE"
fire("PLAYER_ENTERING_WORLD", false, false)
assert(not leftCard:IsShown() and not rightCard:IsShown(), "do not keep the old player's gear after the displayed winner changes")
comparisonRow.entry.winner, comparisonRow.entry.winnerClass = "Self", "PALADIN"
fire("PLAYER_ENTERING_WORLD", false, false)
comparisonRow:GetScript("OnClick")(comparisonRow)

-- Roster updates cannot leave an equipment card attached to an ambiguous identity.
comparisonRow.entry.rolls[#comparisonRow.entry.rolls + 1] = { name = "Self", class = "PALADIN", type = "greed" }
fire("PLAYER_ENTERING_WORLD", false, false)
assert(leftCard.tooltipLink == cloth and not rightCard.tooltipLink)
contains(rightCard.value, "Several participants have this name")
frame:Hide()
assert(not LootRollsPlusDetails:IsShown() and not LootRollsPlusDroppedTooltip:IsShown())
frame:Show()

wallTime, historyTime = wallTime + 3, historyTime + 3
local winnerOnlyClass = {playerName = "MageOne Longrealm", playerClass = "MAGE", state = 0, roll = 93}
drops[17] = {lootListKey = 17, itemHyperlink = shield, startTime = historyTime,
    rollInfos = {{playerName = winnerOnlyClass.playerName, state = 3}}, winner = winnerOnlyClass}
fire("LOOT_HISTORY_UPDATE_DROP", 20, 17)
local winnerRow = nextVisibleRow(frame)
assert(winnerRow.alert:IsVisible(), "the winner's confirmed Need and class should drive the equipment warning")
contains(winnerRow.right.value, "Need 93")
for _, row in ipairs(frame.children) do
    if row:IsShown() and row.entry and row.entry.lootListKey == 16 then
        row:GetScript("OnClick")(row)
        break
    end
end
assert(LootRollsPlusDetails:IsShown())
mouseDown("LeftButton", winnerRow)
winnerRow:GetScript("OnClick")(winnerRow)
assert(leftCard.tooltipLink == shield, "clicking another roll should switch the dropped item")
assert(not rightCard.tooltipLink, "equipment from the previous winner must not carry over")
contains(rightCard.value, "Player is unavailable in your group")
local oldInspection = time({ year = 2026, month = 11, day = 4, hour = 16, min = 35, sec = 0 })
winnerRow.entry.inspections = {[winnerRow.entry.winner] = {at = oldInspection, class = "MAGE", count = 1, links = {equipped}}}
fire("PLAYER_ENTERING_WORLD", false, false)
assert(leftCard.tooltipLink == shield and rightCard.tooltipLink == equipped)
contains(rightCard.footer, "Last inspected gear")
contains(rightCard.footer, "04-NOV-2026 16:35")

local jewel = "|cnIQ2:|Hitem:1529::::::::|h[Jade]|h|r"
local getInfo = C_Item.GetItemInfoInstant
C_Item.GetItemInfoInstant = function(link)
    if link == jewel then return 1529, "Trade Goods", "Jewelcrafting", "", 84, 7, 4 end
    return getInfo(link)
end
wallTime, historyTime = wallTime + 1, historyTime + 1
drops[18] = {lootListKey = 18, itemHyperlink = jewel, startTime = historyTime,
    rollInfos = {winnerOnlyClass}, winner = winnerOnlyClass}
fire("LOOT_HISTORY_UPDATE_DROP", 20, 18)
SlashCmdList.LOOTROLLSPLUS("history")
local jewelRow = nextVisibleRow(LootRollsPlusHistoryScroll.scrollChild)
assert(jewelRow.entry.link == jewel)
jewelRow:GetScript("OnClick")(jewelRow)
assert(leftCard.tooltipLink == jewel and leftCard.lastPoint[2] == LootRollsPlusHistory)
contains(rightCard.value, "No equipment slot for this drop")
leftCard:AddLine(" ")
leftCard:AddLine("Reward from Find Agmond")
assert(leftCard:NumLines() == 1 and leftCard:GetLeftLine(1):GetText() == "")
leftCard:AddLine(" ")
leftCard:AddLine("|TInterface\\Icons\\INV_Misc_QuestionMark:14:14|t Reward from Find Agmond")
leftCard:AddLine("     Badlands")
leftCard:AddLine("Other tooltip information")
assert(leftCard:NumLines() == 3 and leftCard:GetLeftLine(3):GetText() == "Other tooltip information")
GameTooltip:AddLine("Reward from Find Agmond")
assert(tooltip[#tooltip] == "Reward from Find Agmond", "ordinary tooltips should keep quest reward information")
mouseDown("LeftButton", LootRollsPlusHistory)
assert(not LootRollsPlusDetails:IsShown() and LootRollsPlusHistory:IsShown(),
    "clicking outside a History comparison should close only the comparison")
jewelRow:GetScript("OnClick")(jewelRow)
mouseDown("LeftButton", leftCard)
assert(LootRollsPlusDetails:IsShown() and LootRollsPlusHistory:IsShown())
mouseDown("LeftButton", UIParent)
assert(not LootRollsPlusHistory:IsShown() and not LootRollsPlusDetails:IsShown())

wallTime, historyTime = wallTime + 1, historyTime + 1
local nativeSelf = {playerName = "Self", playerClass = "PALADIN", playerGUID = "Player-Test", state = 0, roll = 97}
drops[19] = {lootListKey = 19, itemHyperlink = cloth, startTime = historyTime, rollInfos = {nativeSelf}, winner = nativeSelf}
fire("LOOT_HISTORY_UPDATE_DROP", 20, 19)
local nativeRow = nextVisibleRow(frame)
nativeRow:GetScript("OnClick")(nativeRow)
assert(rightCard.tooltipLink == equipped)
nativeSelf.playerGUID = "Player-Replacement"
fire("LOOT_HISTORY_UPDATE_DROP", 20, 19)
assert(leftCard.tooltipLink == cloth and not rightCard.tooltipLink,
    "replacing a native GUID must invalidate the equipment despite the same name and class")
nativeRow:GetScript("OnClick")(nativeRow)
nativeRow:GetScript("OnClick")(nativeRow)
assert(not rightCard.tooltipLink, "reopening must not inspect a same-name replacement of the native winner")
contains(rightCard.value, "Player is unavailable in your group")
do
    local entry = nativeRow.entry
    SlashCmdList.LOOTROLLSPLUS("history")
    local filter = LootRollsPlusMyWins
    filter:GetScript("OnClick")(filter)
    local function containsWinner()
        for _, child in ipairs(LootRollsPlusHistoryScroll.scrollChild.children) do
            if child:IsVisible() and child.entry == entry then return true end
        end
    end
    assert(not containsWinner(), "a different GUID with the same name and class must not appear in My wins")
    nativeSelf.playerGUID = "Player-Test"
    fire("LOOT_HISTORY_UPDATE_DROP", 20, 19)
    assert(containsWinner(), "a corrected winner must be included without reopening the filter")
    nativeSelf.playerGUID = "Player-Replacement"
    fire("LOOT_HISTORY_UPDATE_DROP", 20, 19)
    assert(not containsWinner())
    nativeSelf.playerGUID = nil
    fire("LOOT_HISTORY_UPDATE_DROP", 20, 19)
    assert(not containsWinner(), "a missing GUID must not make a confirmed namesake my win")
    nativeSelf.playerGUID = "Player-Replacement"
    fire("LOOT_HISTORY_UPDATE_DROP", 20, 19)
    fire("LOOT_HISTORY_CLEAR_HISTORY")
    filter:GetScript("OnClick")(filter)
    filter:GetScript("OnClick")(filter)
    assert(not containsWinner(), "clearing Blizzard history must not forget the saved winner's identity")
    filter:GetScript("OnClick")(filter)
    SlashCmdList.LOOTROLLSPLUS("history")
end

-- A synchronously loaded Item object can still lack instant gear metadata.
local partial = "|cnIQ2:|Hitem:199::::::::|h[Partially cached robe]|h|r"
local beforePartialInfo = C_Item.GetItemInfoInstant
C_Item.GetItemInfoInstant = function(link)
    if link == partial then return 199 end
    return beforePartialInfo(link)
end
local partialRequests = 0
Item = {CreateFromItemLink = function(_, link)
    assert(link == partial)
    return {ContinueOnItemLoad = function(_, callback)
        partialRequests = partialRequests + 1
        callback()
    end}
end}
wallTime, historyTime = wallTime + 1, historyTime + 1
drops[20] = {lootListKey = 20, itemHyperlink = partial, startTime = historyTime,
    rollInfos = {nativeSelf}, winner = nativeSelf}
fire("LOOT_HISTORY_UPDATE_DROP", 20, 20)
for _ = 1, 5 do flushTimers() end
assert(partialRequests == 1, "partial metadata must not loop through synchronous item loads and redraws")
Item = nil
C_Item.GetItemInfoInstant = beforePartialInfo

local function historyEntry(timestamp, visit)
    return {link = cloth, t = timestamp, rolls = {}, done = true, allpassed = true, visit = visit}
end

local shortTimestamp, longTimestamp = wallTime, wallTime - 86400
local shortDate, longDate = date("%Y-%m-%d", shortTimestamp), date("%Y-%m-%d", longTimestamp)
local shortEntries = {historyEntry(shortTimestamp)}
local longEntries = {}
for i = 1, 28 do
    longEntries[i] = historyEntry(longTimestamp + i, {id = i, name = "Library", startedAt = longTimestamp})
end

local function openHistory()
    SlashCmdList.LOOTROLLSPLUS("history")
    assert(LootRollsPlusHistory:IsShown())
    return LootRollsPlusHistory, LootRollsPlusDayScroll, LootRollsPlusHistoryScroll
end

-- Reopen a saved day containing advisory and incompatible Need rolls, plus a
-- Greed winner and an unknown class. The new and imported rows use the same
-- independent result, dot, class and name widgets in both windows.
local function savedResult(link, offset, name, class, choice, imported)
    return {link = link, t = wallTime + offset, done = true, legacy = imported, winner = name,
        winnerClass = class, winnerType = choice, winnerValue = 99,
        rolls = {{name = name, class = class, type = choice, value = 99, isWinner = not imported}}}
end
do
    local cold = "|cff00ff00|Hitem:812345::::::::|h[Cold robe]|h|r"
    LootRollsPlusCharDB.days = {[dayKey] = {savedResult(cold, 0, "Self", "PALADIN", "greed")}}
    local instant, oldItem, ready, loads = C_Item.GetItemInfoInstant, Item, nil, 0
    C_Item.GetItemInfoInstant = function() return nil end
    Item = {CreateFromItemLink = function()
        return {ContinueOnItemLoad = function(_, callback) loads, ready = loads + 1, callback end}
    end}
    loadAddon(true)
    local row = nextVisibleRow(LootRollsPlusFrame)
    row:GetScript("OnClick")(row)
    assert(ready)()
    flushTimers()
    contains(LootRollsPlusEquippedTooltip.value, "Loading item")
    C_Item.GetItemInfoInstant = function() return 812345, "Armor", "Cloth", "INVTYPE_CHEST", 84, 4, 1 end
    timerNow = timerNow + 0.5
    flushTimers()
    flushTimers()
    assert(loads == 1 and LootRollsPlusEquippedTooltip.tooltipLink == equipped,
        "a Greed winner needs slot recovery even without a warning or live card")
    C_Item.GetItemInfoInstant, Item = instant, oldItem
end
local amber = savedResult(cloth, -4, "OldPaladin Surname", "PALADIN", "need", true)
local red = savedResult(shield, -3, "OldMage Surname", "MAGE", "need", true)
local greed = savedResult(shield, -2, "AnotherMage Surname", "MAGE", "greed", true)
local unknown = savedResult(shield, -1, "Unverified Surname", nil, "need", true)
LootRollsPlusCharDB.days = {[dayKey] = {amber, red, greed, unknown}}
DungeonQuestAtlasCharDB = {runLog = {{
    started = wallTime - 4, last = wallTime,
    loot = {{link = cloth, who = amber.winner}, {link = shield, who = red.winner},
        {link = shield, who = greed.winner}},
    party = {OldPaladin = "PALADIN", OldMage = "MAGE", AnotherMage = "MAGE"},
}}}
loadAddon(true)
local _, _, historyResults = openHistory()
local function checkResultColumns(parent)
    local rows = {}
    for _, row in ipairs(parent.children) do
        if row:IsShown() and row.entry then rows[row.entry] = row end
    end
    for _, entry in ipairs({amber, red, greed, unknown}) do
        local row = assert(rows[entry])
        contains(row.right.value, entry.winnerType == "greed" and "Greed 99" or "Need 99")
        assert(not row.right.value:find("·", 1, true) and not row.right.value:find("|T", 1, true))
        assert(row.right.lastPoint[2] == row.classIcon and row.classIcon.lastPoint[2] == row.player)
        assert(row.player:IsShown() and row.player.lastPoint[2] == -2 and row.player:GetWidth() == 60)
        assert(not row.player.value:find("Surname", 1, true))
        local expectedClass = entry.winnerClass
        assert(row.classIcon:IsShown() == (expectedClass ~= nil))
        assert(row.classUnknown:IsShown() == (expectedClass == nil))
        if expectedClass then
            assert(row.classIcon.coords[1] == CLASS_ICON_TCOORDS[expectedClass][1])
        end
    end
    assert(rows[amber].alert:IsShown() and rows[amber].alert.vertexColor[2] > 0.5)
    assert(rows[red].alert:IsShown() and rows[red].alert.vertexColor[2] < 0.3)
    assert(rows[red].alert:GetWidth() == 8 and rows[red].alert:GetHeight() == 8)
    for _, entry in ipairs({amber, red}) do
        local row = rows[entry]
        local point = row.alert.lastPoint
        local resultWidth = row.right:GetUnboundedStringWidthForText(row.right.value)
        assert(point[2] == row.right and point[3] == "RIGHT" and point[4] == -resultWidth - 5,
            "warning dots should sit next to the visible roll text")
        assert(row.left.lastPoint[2] == row.alert and row.left.lastPoint[4] == -3,
            "item text must stop before the warning dot")
    end
    assert(not rows[greed].alert:IsShown() and not rows[unknown].alert:IsShown())
end
checkResultColumns(historyResults.scrollChild)
SlashCmdList.LOOTROLLSPLUS("history")
checkResultColumns(LootRollsPlusFrame)
DungeonQuestAtlasCharDB = nil
loadAddon(true)
local _, _, restoredResults = openHistory()
checkResultColumns(restoredResults.scrollChild)
SlashCmdList.LOOTROLLSPLUS("history")
checkResultColumns(LootRollsPlusFrame)
do
    local previousGreed = GREED
    GREED = "Cupidité"
    local localized = savedResult(shield, -1, "Localized Player", "MAGE", "greed")
    localized.winnerValue = 100
    LootRollsPlusCharDB.days = {[dayKey] = {localized}}
    loadAddon(true)
    local function checkLocalizedStatus(row)
        contains(row.right.value, "Cupidité 100")
        assert(row.right:GetWidth() >= row.right:GetUnboundedStringWidthForText(row.right.value),
            "the localized winner choice and score must fit")
        assert(row.right.lastPoint[2] == row.classIcon and row.player:GetWidth() == 60,
            "a longer choice must keep the winner aligned")
        assert(row.left.lastPoint[2] == row.right and row.left.lastPoint[3] == "LEFT" and row.left.lastPoint[4] == -3,
            "the item label must yield space to the localized choice")
    end
    checkLocalizedStatus(nextVisibleRow(LootRollsPlusFrame))
    local _, _, localizedHistory = openHistory()
    checkLocalizedStatus(nextVisibleRow(localizedHistory.scrollChild))
    GREED = previousGreed
end
LootRollsPlusCharDB.days = {[shortDate] = shortEntries, [longDate] = longEntries}
LootRollsPlusDB.windowHeight = nil
loadAddon(true)

local function selectDate(scroll, dateKey)
    for _, child in ipairs(scroll.scrollChild.children) do
        if child:IsShown() and child.key == dateKey then
            child:GetScript("OnClick")(child)
            return
        end
    end
    error("missing date selection: " .. dateKey)
end

local main = LootRollsPlusFrame
main.mockRight, main.mockTop = 580, 500
local mainListHeight = main:GetHeight()
local history, dateScroll, itemScroll = openHistory()
local shortHeight, shortWidth = history:GetHeight(), itemScroll:GetWidth()
do
    local raid = historyEntry(shortTimestamp, {id = 92, name = "Raid", startedAt = shortTimestamp})
    for i = 1, 40 do raid.rolls[i] = {name = "Player" .. i, type = "pass", class = "MAGE"} end
    local list = LootRollsPlusCharDB.days[shortDate]
    local library = historyEntry(shortTimestamp - 1, {id = 92, name = "Library", startedAt = shortTimestamp - 2})
    list[#list + 1] = library
    list[#list + 1] = raid
    selectDate(dateScroll, shortDate)
    local header, summary = LootRollsPlusVisit1, LootRollsPlusVisitSummary
    assert(LootRollsPlusVisit2 and LootRollsPlusVisit2.visitKey and header.visitKey ~= LootRollsPlusVisit2.visitKey,
        "different start times with a reused visit ID need separate headers")
    table.remove(list, #list - 1)
    selectDate(dateScroll, shortDate)
    header:GetScript("OnClick")(header)
    assert(summary.lines[41]:IsVisible() and itemScroll.ScrollBar:IsShown() and history:GetHeight() == shortHeight)
    itemScroll:SetVerticalScroll(200)
    header:GetScript("OnClick")(header)
    assert(not summary:IsShown() and not itemScroll.ScrollBar:IsShown() and itemScroll:GetVerticalScroll() == 0)
    table.remove(list)
    selectDate(dateScroll, shortDate)
    assert(not header.visitKey and not header.mouseEnabled, "a reused header outside a dungeon has no summary")
end
contains(visibleText(dateScroll.scrollChild), "14-NOV-2026")
local historyRow = nextVisibleRow(itemScroll.scrollChild)
assert(history:GetWidth() < 465 and main:GetWidth() == history:GetWidth())
assert(main.lastPoint[1] == "TOPRIGHT" and main.lastPoint[2] == UIParent
    and main.lastPoint[3] == "BOTTOMLEFT" and main.lastPoint[4] == 580 and main.lastPoint[5] == 500)
assert(main:GetHeight() == shortHeight and shortHeight == mainListHeight)
assert(dateScroll:GetWidth() < 108 and itemScroll.lastPoint[2] == 8 + dateScroll:GetWidth() + 4)
SlashCmdList.LOOTROLLSPLUS("history")
assert(main:GetWidth() == 305 and LootRollsPlusResizeGrip:IsVisible())
assert(main:GetHeight() == mainListHeight and main.lastPoint[4] == 580 and main.lastPoint[5] == 500)
openHistory()
assert(main:GetWidth() == history:GetWidth() and itemScroll:GetWidth() == shortWidth,
    "opening history should restore its fixed compact width")
for _, child in ipairs(history.children) do
    assert(child.value ~= "Clear", "the history header still contains a Clear button")
end
assert(not dateScroll.ScrollBar:IsShown() and not itemScroll.ScrollBar:IsShown())
assert(historyRow:GetWidth() == shortWidth)
do
    local entry = historyRow.entry
    local oldSource = entry.sourceName
    entry.sourceName = "Караульный"
    fire("PLAYER_ENTERING_WORLD", false, false)
    assert(historyRow.left:GetFont() == "Fonts\\ARIALN.TTF")
    local setFont, applications = widget.SetFont, 0
    widget.SetFont = function(self, ...)
        if self == historyRow.left then applications = applications + 1 end
        return setFont(self, ...)
    end
    fire("PLAYER_ENTERING_WORLD", false, false)
    widget.SetFont = setFont
    assert(applications == 0, "redrawing a mixed-script History caption must not switch its font back and forth")
    entry.sourceName = oldSource
    fire("PLAYER_ENTERING_WORLD", false, false)
end
historyRow:GetScript("OnClick")(historyRow)
assert(LootRollsPlusDetails:IsShown() and LootRollsPlusDroppedTooltip:IsShown())
selectDate(dateScroll, shortDate)
assert(LootRollsPlusDetails:IsShown(), "clicking the same date must preserve its comparison")
historyRow:GetScript("OnEnter")(historyRow)
assert(GameTooltip:IsOwned(historyRow))
selectDate(dateScroll, longDate)
assert(history:IsShown() and not LootRollsPlusDetails:IsShown() and not LootRollsPlusDroppedTooltip:IsShown(),
    "changing dates must close the comparison for the previous list")
assert(not GameTooltip:IsOwned(historyRow), "the recycled row must release the previous date's tooltip")
local longHeight = history:GetHeight()
assert(longHeight == shortHeight)
assert(not dateScroll.ScrollBar:IsShown() and itemScroll.ScrollBar:IsShown())
assert(itemScroll:GetWidth() < shortWidth and historyRow:GetWidth() == itemScroll:GetWidth())
itemScroll:SetVerticalScroll(40)
fire("PLAYER_ENTERING_WORLD", false, false)
assert(itemScroll:GetVerticalScroll() == 40, "ordinary history redraw resets the selected day scroll")
selectDate(dateScroll, shortDate)
assert(history:GetHeight() == shortHeight and itemScroll:GetWidth() == shortWidth)
assert(not itemScroll.ScrollBar:IsShown() and itemScroll:GetVerticalScroll() == 0)
assert(historyRow:GetWidth() == shortWidth, "reused history row did not regain the scrollbar gutter")

do
    local searchButton, box = LootRollsPlusHistorySearchButton, LootRollsPlusHistorySearchBox
    local leftInset, rightInset = box:GetTextInsets()
    assert(leftInset >= 16 and rightInset >= 18, "typed search text must clear the magnifier and reset button")
    local prev, nextPage = LootRollsPlusHistorySearchPrevious, LootRollsPlusHistorySearchNext
    local function click(frame) frame:GetScript("OnClick")(frame) end
    local function query(value)
        box:SetText(value)
        box:GetScript("OnEnterPressed")(box)
    end
    local function results()
        local rows, count = {}, 0
        for _, child in ipairs(itemScroll.scrollChild.children) do
            if child.entry and child:IsShown() then
                rows[child.entry] = true
                count = count + 1
            end
        end
        return rows, count
    end

    local archived, recent = LootRollsPlusCharDB.days[longDate], LootRollsPlusCharDB.days[shortDate]
    local archiveSize = #archived
    local own = historyEntry(longTimestamp + 30)
    own.allpassed, own.winner, own.sourceName = nil, "Self", "Needlecase"
    archived[#archived + 1] = own
    for i = 1, 65 do
        local entry = historyEntry(longTimestamp + 30 + i)
        entry.sourceName = "Needlecase"
        archived[#archived + 1] = entry
    end
    local current = historyEntry(shortTimestamp + 1)
    current.sourceName = "Needlecase"
    recent[#recent + 1] = current

    selectDate(dateScroll, longDate)
    itemScroll:SetVerticalScroll(30)
    click(searchButton)
    assert(box:IsVisible() and box.focused and dateScroll:IsShown())
    box:SetText("Лилия")
    assert(box:GetFont() == "Fonts\\ARIALN.TTF", "search input needs Cyrillic glyphs")
    box:SetText("Alpha")
    assert(box:GetFont() == "Fonts\\FRIZQT__.TTF", "search input must restore the selected font")
    query("|cnIQ2:|Hitem:123" .. string.rep(":0", 60) .. "|h[Cloth Robe]|h|r")
    assert(results()[current], "a long item hyperlink must reach the search parser without truncation")
    query(" NEEDLECASE  ")
    local rows, count = results()
    contains(visibleText(itemScroll.scrollChild), "14-NOV-2026")
    assert(rows[current] and count == 60 and not dateScroll:IsShown(), "search must span dates with a bounded first page")
    assert(not prev:IsShown() and nextPage:IsShown() and itemScroll:GetVerticalScroll() == 0)
    click(nextPage)
    itemScroll:SetVerticalScroll(12)
    box:SetFocus()
    box:GetScript("OnEnterPressed")(box)
    assert(history.searchPage == 2 and itemScroll:GetVerticalScroll() == 12,
        "confirming an unchanged query must not reset pagination or scroll")
    click(LootRollsPlusOptionsTab)
    click(LootRollsPlusOptionsTab)
    assert(box:IsVisible() and box:GetText() == " NEEDLECASE  " and history.searchPage == 2,
        "Options must return to the same search and page")
    local restoredOffset = math.min(12, itemScroll:GetVerticalScrollRange())
    assert(itemScroll:GetVerticalScroll() == restoredOffset)
    -- FrameXML can deliver the edit change after opening the restored search.
    box:GetScript("OnTextChanged")(box, false)
    timerNow = timerNow + 0.25
    flushTimers()
    assert(history.searchPage == 2 and itemScroll:GetVerticalScroll() == restoredOffset,
        "a late text event for the restored query moved the player to page one")
    box:SetText("other")
    box:SetText(" NEEDLECASE  ")
    timerNow = timerNow + 0.25
    flushTimers()
    assert(history.searchPage == 2 and itemScroll:GetVerticalScroll() == restoredOffset,
        "undoing an edit before the search timer must keep the original position")
    rows, count = results()
    assert(rows[own] and not rows[current] and count == 7 and prev:IsShown() and not nextPage:IsShown(),
        "older matches must remain accessible through pagination")
    box.value = "missing edit before OnTextChanged"
    click(LootRollsPlusOptionsTab)
    click(LootRollsPlusOptionsTab)
    assert(box:GetText() == "missing edit before OnTextChanged" and history.searchPage == 1 and select(2, results()) == 0,
        "navigation must commit an edit even before the text callback arrives")
    box:SetText("")
    click(LootRollsPlusOptionsTab)
    click(LootRollsPlusOptionsTab)
    timerNow = timerNow + 0.25
    flushTimers()
    assert(dateScroll:IsShown() and not prev:IsShown() and itemScroll:GetVerticalScroll() == 30)
    box:SetText("needlecase")
    local minimap = LootRollsPlusMinimapButton
    minimap:GetScript("OnClick")(minimap, "RightButton")
    minimap:GetScript("OnClick")(minimap, "LeftButton")
    timerNow = timerNow + 0.25
    flushTimers()
    assert(results()[current] and itemScroll:GetVerticalScroll() == 0 and history.datePosition.offset == 30)
    click(nextPage)
    click(prev)
    assert(results()[current], "Previous should return to the newest results")
    query("missing %")
    _, count = results()
    assert(count == 0 and not prev:IsShown() and not nextPage:IsShown())
    contains(visibleText(itemScroll.scrollChild), "No matching rolls")
    local filter = LootRollsPlusMyWins
    click(filter)
    query("needlecase")
    rows, count = results()
    assert(rows[own] and count == 1, "search must compose with My wins across dates")
    click(filter)
    do
        local needOnly = LootRollsPlusHistoryNeedOnly
        do
            local partial = savedResult(cloth, -1, "Spooky Alpha", "MAGE", "need")
            partial.winnerType, partial.winnerValue = nil, nil
            partial.rolls[2] = {name = "Spooky Beta", type = "need", value = 20}
            recent[#recent + 1] = partial
            query("Spooky")
            click(needOnly)
            click(nextVisibleRow(itemScroll.scrollChild))
            local winner
            for _, row in ipairs(itemScroll.scrollChild.children) do
                if row.entry == partial and row.displayedPlayer == partial.winner then winner = row end
            end
            contains(winner.right.value, "Need 99")
            partial.rolls[1].isWinner = nil
            query("Spooky Alpha")
            winner = nextVisibleRow(itemScroll.scrollChild)
            contains(winner.right.value, "Need 99")
            winner:GetScript("OnEnter")(winner)
            local _, count = table.concat(tooltip, " "):gsub("Spooky Alpha", "")
            assert(count == 1, "a unique winner must not appear twice")
            winner:GetScript("OnLeave")(winner)
            click(needOnly)
            table.remove(recent)
        end
        local shared = savedResult(cloth, -3, "Winner", "MAGE", "greed")
        shared.rolls[2] = {name = "Bear Blue", class = "WARRIOR", type = "need", value = 51}
        shared.rolls[3] = {name = "Bear Gold", class = "MAGE", type = "need", value = 35}
        recent[#recent + 1] = shared
        query("Bear")
        click(needOnly)
        local cluster = nextVisibleRow(itemScroll.scrollChild)
        contains(cluster.right.value, "Players 2")
        click(cluster)
        local expanded = visibleText(itemScroll.scrollChild)
        contains(expanded, "Bear Blue")
        contains(expanded, "Bear Gold")
        contains(expanded, "Need 51")
        assert(not expanded:find("Greed", 1, true))
        click(cluster)
        assert(not visibleText(itemScroll.scrollChild):find("Bear Blue", 1, true))
        local large = savedResult(cloth, -1, "Winner", "MAGE", "greed")
        for n = 1, 25 do large.rolls[n + 1] = {name = "Bear " .. n, type = "need"} end
        recent[#recent + 1] = large
        for i = 1, 15 do table.insert(recent, #recent - 1, savedResult(cloth, -5, "Bear Other", "MAGE", "need")) end
        local function groupRow(entry)
            for _, child in ipairs(itemScroll.scrollChild.children) do
                if child.grouped and child.entry == entry and child:IsShown() then return child end
            end
        end
        large.sourceName = "Vault"
        query("Bear Vault")
        click(assert(groupRow(large)))
        local function memberOffset()
            for _, child in ipairs(itemScroll.scrollChild.children) do
                if child.entry == large and child.displayedPlayer == "Bear 15" then return child.offset end
            end
        end
        itemScroll:SetVerticalScroll(memberOffset() + 3)
        click(LootRollsPlusOptionsTab)
        click(LootRollsPlusOptionsTab)
        assert(memberOffset() and itemScroll:GetVerticalScroll() == memberOffset() + 3,
            "returning from Options must keep the expanded search result and participant")
        local fresh = savedResult(cloth, 0, "Bear New", "MAGE", "need")
        fresh.sourceName = large.sourceName
        click(LootRollsPlusOptionsTab)
        recent[#recent + 1] = fresh
        history:Refresh(shortDate)
        click(LootRollsPlusOptionsTab)
        assert(itemScroll:GetVerticalScroll() == memberOffset() + 3,
            "a drop during Options displaced the selected search participant")
        table.remove(recent)
        history:Refresh(shortDate)
        recent[#recent + 1] = fresh
        history:Refresh(shortDate)
        assert(itemScroll:GetVerticalScroll() == memberOffset() + 3, "new drop displaced the visible participant")
        large.rolls[#large.rolls + 1] = {name = "Bear 10a", type = "need"}
        history:Refresh(shortDate)
        assert(itemScroll:GetVerticalScroll() == memberOffset() + 3, "new vote displaced the visible participant")
        table.remove(recent)
        query("Bear")
        click(assert(groupRow(large)))
        assert(groupRow(shared).offset > itemScroll:GetHeight())
        itemScroll:SetVerticalScroll(groupRow(shared).offset - 10)
        click(assert(groupRow(shared)))
        assert(itemScroll:GetVerticalScroll() <= groupRow(shared).offset, "switching groups lost the expanded header")
        click(groupRow(shared))
        table.remove(recent)
        for i = 1, 15 do table.remove(recent, #recent - 1) end
        click(needOnly)
        table.remove(recent)
        local lost = savedResult(cloth, -2, "Winner", "MAGE", "need")
        lost.rolls[2] = {name = "Ёж", class = "PALADIN", type = "need", value = 33}
        lost.inspections = {["Ёж"] = {class = "PALADIN", atDrop = true, links = {shield}}}
        local other = savedResult(cloth, -1, "Winner", "MAGE", "need")
        other.rolls[2] = {name = "Ёж", class = "PALADIN", type = "greed"}
        local waiting = savedResult(cloth, -1, "Winner", "MAGE", "need")
        waiting.rolls[2] = {name = "Undecided", type = "undecided"}
        recent[#recent + 1] = waiting
        query("Undecided")
        local pending = nextVisibleRow(itemScroll.scrollChild)
        assert(pending.entry == waiting and not pending.left.value:find("Lost", 1, true),
            "an unknown vote is not a losing roll")
        table.remove(recent)
        recent[#recent + 1], recent[#recent + 2] = lost, other
        query("ёж")
        rows, count = results()
        assert(rows[lost] and rows[other] and count == 2)
        click(needOnly)
        local separate = savedResult(cloth, -1, "Mage Frost", "MAGE", "need")
        separate.winnerType, separate.winnerValue = nil, nil
        separate.rolls[1].name, separate.rolls[1].isWinner = "Mage", nil
        separate.inspections = {Mage = {guid = "Player-Test", atDrop = true},
            ["Mage Frost"] = {guid = "Player-Test", atDrop = true}}
        recent[#recent + 1] = separate
        query("frost")
        local verified = nextVisibleRow(itemScroll.scrollChild)
        assert(verified.entry == separate and not verified.participant and not verified.left.value:find("Lost", 1, true))
        contains(verified.right.value, "Need 99")
        verified:GetScript("OnEnter")(verified)
        local _, occurrences = table.concat(tooltip, " "):gsub("Mage", "")
        assert(occurrences == 1, "a verified alias is one player in the tooltip")
        verified:GetScript("OnLeave")(verified)
        table.remove(recent)
        query("ёж")
        rows, count = results()
        assert(needOnly.active and rows[lost] and count == 1)
        local match = nextVisibleRow(itemScroll.scrollChild)
        contains(match.player.value, "Ёж")
        contains(match.right.value, "Need 33")
        contains(match.left.value, "Lost")
        click(match)
        assert(LootRollsPlusDroppedTooltip.tooltipLink == cloth and LootRollsPlusEquippedTooltip.tooltipLink == shield)
        click(match)
        lost.inspections["Ёж"].atDrop = nil
        click(match)
        contains(visibleText(LootRollsPlusEquippedTooltip), "Gear not recorded")
        do
            click(match)
            local instant, originalItem, callback = C_Item.GetItemInfoInstant, Item
            C_Item.GetItemInfoInstant = function(link)
                if link ~= jewel then return instant(link) end
            end
            Item = {CreateFromItemLink = function(_, link)
                return {ContinueOnItemLoad = function(_, ready) if link == jewel then callback = ready end end}
            end}
            lost.link = jewel
            query("Ёж")
            click(nextVisibleRow(itemScroll.scrollChild))
            contains(visibleText(LootRollsPlusEquippedTooltip), "Loading item")
            C_Item.GetItemInfoInstant, Item = instant, originalItem
            assert(callback, "an uncached participant result must request item metadata")()
            flushTimers()
            contains(visibleText(LootRollsPlusEquippedTooltip), "No equipment slot for this drop")
            lost.link = cloth
        end
        click(filter)
        assert(not LootRollsPlusDetails:IsShown() and not results()[lost])
        click(filter)
        query("")
        assert(not dateScroll:IsShown() and results()[lost] and results()[other])
        click(needOnly)
        table.remove(recent)
        table.remove(recent)
    end
    query("")
    assert(dateScroll:IsShown() and not results()[current])
    itemScroll:SetVerticalScroll(32)
    query("needlecase")
    query("")
    assert(itemScroll:GetVerticalScroll() == 32, "clearing search must restore the selected day's scroll")
    itemScroll:SetVerticalScroll(35)
    box:GetScript("OnEscapePressed")(box)
    assert(not LootRollsPlusHistoryNeedOnly:IsShown() and not LootRollsPlusHistoryNeedOnly.active)
    assert(not box:IsShown() and not box.focused and itemScroll:GetVerticalScroll() == 35)
    click(searchButton)
    query("needlecase")
    SlashCmdList.LOOTROLLSPLUS("history")
    assert(not box:IsShown() and not box.focused and not box:GetText():find("needlecase"))
    do
        local window, handle, db = LootRollsPlusFrame, LootRollsPlusHistoryResizeGrip, LootRollsPlusDB
        local w, h, saved = window:GetWidth(), window:GetHeight(), db.windowHeight
        click(LootRollsPlusSummaryTab)
        assert(window.summaryButton:IsVisible() and window.summaryButton.active and not LootRollsPlusHistoryTab.active)
        assert(history.breakdown.lastPoint[2] == window.summaryButton)
        assert(history:GetWidth() == w and history:GetHeight() == h, "Summary must fit the current list")
        assert(window.resizeBounds[1] < 430 and window.resizeBounds[3] > 430, "Summary must resize horizontally")
        local x, y = 400, 300
        GetCursorPosition = function() return x, y end
        window.mockTop, window.mockLeft = 600, 60
        handle:GetScript("OnMouseDown")(handle, "LeftButton")
        x, y = x + 360 - w, y + window:GetHeight() - 100
        handle:GetScript("OnUpdate")(handle)
        assert(window:GetWidth() == 360 and window:GetHeight() == 100)
        window:GetScript("OnSizeChanged")(window, 360, 100)
        assert(history:GetWidth() == 360 and history:GetHeight() == 100)
        handle:GetScript("OnMouseUp")(handle, "LeftButton")
        GetCursorPosition, window.mockTop, window.mockLeft = nil, nil, nil
        assert(not handle:GetScript("OnUpdate") and db.windowHeight == 100 and db.windowWidth == 360)
        click(LootRollsPlusSummaryTab)
        assert(window:GetWidth() == 360 and window:GetHeight() == 100)
        click(LootRollsPlusSummaryTab)
        assert(history:GetWidth() == 360 and history:GetHeight() == 100)
        handle:GetScript("OnMouseDown")(handle, "LeftButton")
        assert(window.sizingDirection == "BOTTOMRIGHT")
        window:SetSize(window.resizeBounds[1], window.resizeBounds[2])
        window:GetScript("OnSizeChanged")(window, window:GetWidth(), window:GetHeight())
        fire("UI_SCALE_CHANGED")
        assert(history:GetWidth() == 245 and history:GetHeight() == 51 and db.windowHeight == 51)
        handle:GetScript("OnMouseUp")(handle, "RightButton")
        assert(not db.windowHeight)
        db.windowWidth, db.windowHeight = nil, saved
        click(LootRollsPlusSummaryTab)
        assert(not history:IsShown() and not window.summaryButton.active)
        click(LootRollsPlusOptionsTab)
        assert(window.summaryButton:IsVisible())
        click(window.summaryButton)
        assert(history.totals and not window.options:IsShown())
        click(LootRollsPlusOptionsTab)
        click(LootRollsPlusOptionsTab)
        assert(history.totals and window.summaryButton.active)
        click(window.summaryButton)
    end
    click(LootRollsPlusSummaryTab)
    click(LootRollsPlusHistoryTab)
    assert(history:IsVisible() and not history.totals and LootRollsPlusHistoryTab.active)
    assert(LootRollsPlusSummaryTab:IsVisible() and not LootRollsPlusSummaryTab.active)
    assert(history.myWins.lastPoint[2] == LootRollsPlusSummaryTab)
    click(LootRollsPlusSummaryTab)
    assert(history.totals and not dateScroll:IsShown())
    click(LootRollsPlusHistoryTab)
    assert(dateScroll:IsShown() and itemScroll:GetVerticalScroll() == 35 and not results()[current])
    for _, open in ipairs({function() SlashCmdList.LOOTROLLSPLUS("history") end,
        function() LootRollsPlusMinimapButton:GetScript("OnClick")(LootRollsPlusMinimapButton, "LeftButton") end}) do
        click(LootRollsPlusHistoryTab)
        click(LootRollsPlusSummaryTab)
        assert(history.totals)
        open()
        assert(history:IsVisible() and not history.totals and itemScroll:GetVerticalScroll() == 35)
    end
    table.remove(recent)
    for i = #archived, archiveSize + 1, -1 do archived[i] = nil end
    selectDate(dateScroll, shortDate)
end

do
    local entries = LootRollsPlusCharDB.days[shortDate]
    local own = historyEntry(shortTimestamp)
    own.allpassed, own.winner = nil, "Self"
    local other = historyEntry(shortTimestamp)
    other.allpassed, other.winner = nil, "Self-Other"
    local ambiguous = historyEntry(shortTimestamp)
    ambiguous.allpassed, ambiguous.winner = nil, "Self"
    ambiguous.rolls = {{name = "Self-Other", type = "need", value = 42}}
    local wrongClass = historyEntry(shortTimestamp)
    wrongClass.allpassed, wrongClass.winner, wrongClass.winnerClass = nil, "Self", "MAGE"
    for _, entry in ipairs({own, other, ambiguous, wrongClass}) do entries[#entries + 1] = entry end
    local filter = LootRollsPlusMyWins
    filter:GetScript("OnClick")(filter)
    local rows = {}
    for _, child in ipairs(itemScroll.scrollChild.children) do
        if child.entry and child:IsShown() then rows[#rows + 1] = child.entry end
    end
    assert(#rows == 1 and rows[1] == own, "My wins must display only the confirmed match")
    selectDate(dateScroll, longDate)
    for _, child in ipairs(itemScroll.scrollChild.children) do
        assert(not child.entry or not child:IsShown(), "My wins remains active when changing dates")
    end
    filter:GetScript("OnClick")(filter)
    assert(nextVisibleRow(itemScroll.scrollChild), "turning off My wins restores the selected day's rolls")
    selectDate(dateScroll, shortDate)
    for _ = 1, 4 do table.remove(entries) end
end

for i = 2, 24 do
    local timestamp = shortTimestamp - i * 86400
    LootRollsPlusCharDB.days[date("%Y-%m-%d", timestamp)] = {historyEntry(timestamp)}
end
loadAddon(true)
LootRollsPlusResizeGrip:GetScript("OnEnter")(LootRollsPlusResizeGrip)
assert(GameTooltip:IsOwned(LootRollsPlusResizeGrip))
history, dateScroll, itemScroll = openHistory()
assert(not GameTooltip:IsOwned(LootRollsPlusResizeGrip), "opening History must dismiss the main grip tooltip without OnLeave")
assert(dateScroll.ScrollBar:IsShown() and not itemScroll.ScrollBar:IsShown())
assert(itemScroll.lastPoint[2] == 8 + dateScroll:GetWidth() + 23 + 4,
    "reserve the date scrollbar gutter only when it is visible")
assert(history:GetHeight() == longHeight)

local historyGrip = LootRollsPlusHistoryResizeGrip
local historyWidth = history:GetWidth()
main = LootRollsPlusFrame
historyGrip:GetScript("OnMouseDown")(historyGrip, "LeftButton")
assert(main.sizingDirection == "BOTTOM")
assert(main.resizeBounds[1] == historyWidth and main.resizeBounds[3] == historyWidth)
main:SetHeight(175)
main:GetScript("OnSizeChanged")(main, historyWidth, 175)
fire("UI_SCALE_CHANGED")
assert(main.resizeBounds[1] == historyWidth and main:GetHeight() == 175,
    "a scale change during a History resize must preserve its width and the dragged height")
historyGrip:GetScript("OnMouseUp")(historyGrip, "LeftButton")
assert(LootRollsPlusDB.windowHeight == 175)
loadAddon(true)
history, dateScroll, itemScroll = openHistory()
assert(history:GetWidth() == historyWidth and history:GetHeight() == 175)
selectDate(dateScroll, longDate)
assert(history:GetHeight() == 175 and dateScroll.ScrollBar:IsShown() and itemScroll.ScrollBar:IsShown())
assert(itemScroll:GetWidth() == historyWidth - dateScroll:GetWidth() - 22 - 46 and itemScroll:GetWidth() >= 256,
    "keep room for item names and roll results with both scrollbars visible")
historyGrip = LootRollsPlusHistoryResizeGrip
historyGrip:GetScript("OnMouseUp")(historyGrip, "RightButton")
assert(not LootRollsPlusDB.windowHeight and history:GetHeight() == longHeight)

historyGrip:GetScript("OnEnter")(historyGrip)
assert(GameTooltip:IsOwned(historyGrip))
SlashCmdList.LOOTROLLSPLUS("config")
-- The mock does not propagate a parent's OnHide to its children.
historyGrip:GetScript("OnHide")(historyGrip)
assert(not GameTooltip:IsOwned(historyGrip), "opening Options must dismiss the History grip tooltip without OnLeave")
local clearHistory = assert(LootRollsPlusClearHistory)
assert(clearHistory.parent:GetParent() == LootRollsPlusOptions and clearHistory:IsVisible())
assert(not history:IsShown() and LootRollsPlusFrame:GetWidth() == 305)
assert(LootRollsPlusFrame:GetHeight() == 150 and not LootRollsPlusDB.windowHeight,
    "automatic Options height should not grow with the number of rolls")
clearHistory:GetScript("OnClick")(clearHistory)
assert(popup == "LOOTROLLSPLUS_CLEAR")
assert(next(LootRollsPlusCharDB.days), "opening the confirmation cleared history")
local clearDialog = StaticPopupDialogs[popup]
if clearDialog.OnCancel then clearDialog.OnCancel() end
assert(next(LootRollsPlusCharDB.days), "cancelling confirmation cleared history")
clearHistory:GetScript("OnClick")(clearHistory)
clearDialog.OnAccept()
assert(not next(LootRollsPlusCharDB.days))
for _, parent in ipairs({itemScroll.scrollChild, LootRollsPlusFrame}) do
    for _, child in ipairs(parent.children) do
        assert(not child.entry and not child.participant, "hidden rows must release cleared history")
    end
end
history, dateScroll, itemScroll = openHistory()
assert(not LootRollsPlusOptions:IsShown() and not dateScroll:IsShown() and itemScroll.lastPoint[2] == 8)
assert(not dateScroll.ScrollBar:IsShown() and not itemScroll.ScrollBar:IsShown())
assert(history:GetHeight() == LootRollsPlusFrame:GetHeight())
contains(visibleText(history), "No rolls recorded")
assert(history:GetHeight() == 51 and itemScroll:GetHeight() == 25)
history.searchButton:GetScript("OnClick")(history.searchButton)
assert(history:GetHeight() == 74 and itemScroll:GetHeight() == 25)
history.searchButton:GetScript("OnClick")(history.searchButton)
assert(history:GetHeight() == 51)

do
    local old = wallTime - 40 * 86400
    local oldDate = date("%Y-%m-%d", old)
    LootRollsPlusCharDB.days = {
        [oldDate] = {historyEntry(old)},
        [shortDate] = {historyEntry(shortTimestamp - 1), historyEntry(shortTimestamp)},
    }
    loadAddon(true)
    local previousPrint, message = print
    print = function(text) message = text end
    local command = SlashCmdList.LOOTROLLSPLUS
    local days = LootRollsPlusCharDB.days
    command("days 2")
    assert(days[oldDate] and #days[shortDate] == 2, "days counts dates with rolls, including gaps")
    for _, input in ipairs({"0", "3651", "-1", "1.5", "1x", string.rep("9", 80)}) do
        command("days " .. input)
        assert(days[oldDate] and LootRollsPlusDB.maxDays == 2, "invalid retention must not prune recorded rolls")
    end
    command("days 001")
    assert(not days[oldDate] and #days[shortDate] == 2 and LootRollsPlusDB.maxDays == 1)
    local originalCharacter = LootRollsPlusCharDB
    LootRollsPlusCharDB = {importedInspector = true, days = {
        [oldDate] = {historyEntry(old)}, [shortDate] = {historyEntry(shortTimestamp)},
    }}
    loadAddon(true)
    assert(not LootRollsPlusCharDB.days[oldDate] and #LootRollsPlusCharDB.days[shortDate] == 1,
        "the account history limit applies on the next login of another character")
    assert(#days[shortDate] == 2, "characters must retain independent roll lists")
    LootRollsPlusCharDB = originalCharacter
    loadAddon(true)
    command = SlashCmdList.LOOTROLLSPLUS
    latestNS.Locale.Set("enUS")
    command("days")
    local english = message
    for _, locale in ipairs(latestNS.Locale.Languages) do
        latestNS.Locale.Set(locale[1])
        command("days")
        contains(message, "1")
        assert(locale[1] == "enUS" or message ~= english, "missing retention translation for " .. locale[1])
        assert(not message:find("1 days", 1, true) and not message:find("1 дней", 1, true),
            "retention should read naturally for one recorded day")
    end
    latestNS.Locale.Set(nil)
    command("days 3650")
    assert(LootRollsPlusDB.maxDays == 3650)
    command("days 365")
    print = previousPrint
end

LootRollsPlusDB.autoHeader = true
LootRollsPlusDB.historyHeight = math.huge
LootRollsPlusDB.maxDays = "invalid"
LootRollsPlusDB.pos = {"wrong point", "CENTER", math.huge, 0}
shortEntries[#shortEntries + 1] = {link = "bad link", rolls = {}}
LootRollsPlusCharDB.days = {[shortDate] = shortEntries, [17] = "invalid"}
loadAddon(true)
assert(not LootRollsPlusAutoHeader and not LootRollsPlusDB.autoHeader)
assert(LootRollsPlusHistoryTab.alpha ~= 0 and LootRollsPlusOptionsTab.alpha ~= 0 and LootRollsPlusSummaryTab.alpha ~= 0)
local recoveredHeight = LootRollsPlusFrame:GetHeight()
history = openHistory()
assert(not LootRollsPlusDB.historyHeight and not LootRollsPlusDB.windowHeight and history:GetHeight() == math.max(128, recoveredHeight))
assert(LootRollsPlusDB.maxDays == 365 and LootRollsPlusCharDB.days[shortDate] == shortEntries)
assert(nextVisibleRow(LootRollsPlusHistoryScroll.scrollChild).entry == shortEntries[1])
assert(shortEntries[#shortEntries].link ~= "bad link")
assert(LootRollsPlusDB.pos == nil, "invalid position data must not reach SetPoint")
local printDays = print
print = noop
SlashCmdList.LOOTROLLSPLUS("days 1x")
print = printDays
assert(LootRollsPlusDB.maxDays == 365, "malformed days input must not change retention")
fire("PLAYER_LOGOUT")
assert(LootRollsPlusDB.pos[1] == "TOPLEFT" and LootRollsPlusDB.pos[3] == 10)
loadAddon(true)
assert(LootRollsPlusFrame.skipClientLayout and LootRollsPlusFrame.userPlaced and LootRollsPlusFrame.lastPoint[1] == "TOPLEFT")
history = openHistory()
LootRollsPlusDB.windowHeight = 400
UIParent:SetSize(1000, 281)
fire("DISPLAY_SIZE_CHANGED")
assert(history:GetHeight() == 265 and LootRollsPlusDB.windowHeight == 400)
UIParent:SetSize(1400, 900)
fire("UI_SCALE_CHANGED")
assert(history:GetHeight() == 400, "resizing the screen must preserve the original history height preference")
LootRollsPlusDB.windowHeight = nil
fire("UI_SCALE_CHANGED")
SlashCmdList.LOOTROLLSPLUS("history")

local savedDays = LootRollsPlusCharDB.days
local oldCounts = {}
for day, entries in pairs(savedDays) do oldCounts[day] = #entries end
UIParent:SetSize(1400, 900)
SlashCmdList.LOOTROLLSPLUS("  DEMO RAID  ")
local firstLive, secondLive, thirdLive = LootRollsPlusLiveRoll1, LootRollsPlusLiveRoll2, LootRollsPlusLiveRoll3
assert(firstLive:IsVisible() and secondLive:IsVisible() and thirdLive:IsVisible())
assert(LootRollsPlusLiveDemo1:IsVisible() and LootRollsPlusLiveDemo2.title.value == LootRollsPlusLiveDemo3.title.value)
do
    SlashCmdList.LOOTROLLSPLUS("config")
    local language = LootRollsPlusOptionsLanguage
    language:GetScript("OnClick")(language)
    local french
    for _, row in ipairs(LootRollsPlusOptionsAppearancePicker.rows) do
        if row.option and row.option.key == "frFR" then
            french = row
            LootRollsPlusOptionsAppearancePicker.slider:SetValue(row.top)
            break
        end
    end
    assert(french):GetScript("OnEnter")(french)
    contains(LootRollsPlusLiveDemo1.tag:GetText(), "Démo")
    french:GetScript("OnLeave")(french)
    contains(LootRollsPlusLiveDemo1.tag:GetText(), "Demo")
    SlashCmdList.LOOTROLLSPLUS("config")
end
contains(firstLive.summary.value, "2|r")
contains(firstLive.summary.value, "lootroll-icon-need")
contains(firstLive.summary.value, "lootroll-icon-greed")
contains(firstLive.summary.value, "lootroll-icon-pass")
for _, leader in ipairs(firstLive.leaders) do
    assert(leader:IsVisible() and leader.livePlayer.name and not leader.livePlayer.roll)
    contains(leader.result.value, "lootroll-icon-need")
end
assert(firstLive.toggleText.value == "|cffffd477>|r", "the two known Need players are already visible")
assert(firstLive:GetHeight() < 50 and firstLive.lastPoint[1] == "RIGHT" and firstLive.lastPoint[3] == "LEFT",
    "live summaries should use the left even when both sides have room")
firstLive.toggle:GetScript("OnClick")()
local liveDetails = LootRollsPlusLiveDetails
assert(liveDetails:IsVisible() and liveDetails.slider:IsVisible() and liveDetails.slider.maxValue == 32)
assert(#liveDetails.rows == 8 and liveDetails.offset == 0)
assert(firstLive.selection:IsShown() and not secondLive.selection:IsShown())
assert(liveDetails.range:GetText() == "1-8 / 40")
liveDetails:GetScript("OnMouseWheel")(liveDetails, -1)
assert(liveDetails.offset == 3)
assert(liveDetails.range:GetText() == "4-11 / 40")
for _ = 1, 17 do
    timerNow = timerNow + 1
    flushTimers()
end
assert(liveDetails.offset == 3, "a roll update must keep the open list at its scroll position")
contains(firstLive.summary.value, "9|r")
contains(firstLive.toggleText.value, "+7")
assert(firstLive.leaders[1].result.value == "|cffff505096|r")
assert(firstLive.leaders[1].name.value == "|cfff58cbaTirion|r")
local clientFace = "Fonts\\FRIZQT__.TTF"
assert(firstLive.leaders[1].name.font == clientFace)
assert(firstLive.summary.font == clientFace)
assert(nextVisibleRow(LootRollsPlusFrame).player.font == clientFace)
assert(firstLive.leaders[1].classIcon:IsVisible() and not firstLive.leaders[1].classUnknown:IsVisible())
assert(firstLive.leaders[1].classIcon.coords[2] == CLASS_ICON_TCOORDS.PALADIN[2])
secondLive.toggle:GetScript("OnClick")()
assert(liveDetails:IsVisible() and liveDetails.offset == 0)
assert(not firstLive.selection:IsShown() and secondLive.selection:IsShown())
contains(liveDetails.title.value, "Spellsever Crossbow")
mouseDown("LeftButton", UIParent, liveDetails.slider)
assert(liveDetails:IsVisible(), "a later focus on the scrollbar must keep live roll details open")
mouseDown("LeftButton", UIParent)
assert(not liveDetails:IsVisible())
assert(not secondLive.selection:IsShown())

UIParent:SetSize(650, 720)
local demoCards = { firstLive, secondLive, thirdLive }
local demoPrompts = { LootRollsPlusLiveDemo1, LootRollsPlusLiveDemo2, LootRollsPlusLiveDemo3 }
for i, card in ipairs(demoCards) do
    local prompt = demoPrompts[i]
    prompt.mockLeft, prompt.mockRight = 186, 463
    card.mockLeft, card.mockRight = 5, 181
    card.mockBottom = (prompt:GetBottom() + prompt:GetTop() - card:GetHeight()) / 2
    card.mockTop = card.mockBottom + card:GetHeight()
end
fire("DISPLAY_SIZE_CHANGED")
firstLive.toggle:GetScript("OnClick")()
assert(liveDetails.lastPoint[1] == "BOTTOMRIGHT" and liveDetails.lastPoint[2] == thirdLive,
    "the detail view should fit above the other summaries in a narrow stack")
for i, card in ipairs(demoCards) do
    local prompt = demoPrompts[i]
    prompt.mockLeft, prompt.mockRight = nil, nil
    card.mockLeft, card.mockRight, card.mockBottom, card.mockTop = nil, nil, nil, nil
end
UIParent:SetSize(1400, 900)
local demoInstant = C_Item.GetItemInfoInstant
C_Item.GetItemInfoInstant = function(link)
    if link:find("item:274293:", 1, true) then
        return 274293, "Weapon", "Crossbow", "INVTYPE_RANGEDRIGHT", 84, 2, 18
    end
    return demoInstant(link)
end
SlashCmdList.LOOTROLLSPLUS("demo party")
assert(firstLive:IsVisible() and #firstLive.rows == 5 and firstLive.rows[5]:IsVisible())
assert(not firstLive.toggle:IsVisible() and not liveDetails:IsVisible())
assert(firstLive:GetHeight() < 100, "adjacent party sidecars must fit Blizzard's 100-unit spacing")
assert(firstLive.rows[5].highlight:IsVisible(), "your choice should be easy to find in the party")
assert(firstLive:GetWidth() <= 182, "party rows should not reserve raid-width space")
local demoDropTooltip, demoGearTooltip = LootRollsPlusDroppedTooltip, LootRollsPlusEquippedTooltip
local demoCrossbow = LootRollsPlusLiveRoll2
local bowOwner, shaman
for _, row in ipairs(demoCrossbow.rows) do
    if row.livePlayer and row.livePlayer.class == "ROGUE" then bowOwner = row end
    if row.livePlayer and row.livePlayer.class == "SHAMAN" and row.livePlayer.choice == "need" then
        shaman = row
    end
end
assert(bowOwner and shaman)
contains(shaman.result.value, "common-radiobutton-dot")
shaman:GetScript("OnEnter")(shaman)
contains(table.concat(tooltip, " "), "Unusable by this class")
shaman:GetScript("OnLeave")(shaman)
bowOwner:GetScript("OnClick")(bowOwner)
assert(not demoDropTooltip:IsVisible(), "live click should not pin the drop")
contains(demoGearTooltip.tooltipLink, "Ranger Bow")
assert(demoGearTooltip.lastPoint[1] == "TOPLEFT" and demoGearTooltip.lastPoint[2] == demoCrossbow
    and demoGearTooltip.lastPoint[3] == "TOPRIGHT")
local demoItem = LootRollsPlusLiveDemo2.item
demoItem:GetScript("OnEnter")(demoItem)
contains(GameTooltip.displayedLink, "Spellsever Crossbow")
contains(demoGearTooltip.tooltipLink, "Ranger Bow")
demoItem:GetScript("OnLeave")(demoItem)
shaman:GetScript("OnClick")(shaman)
contains(demoGearTooltip.tooltipLink, "Totem of Rage")
mouseDown("LeftButton", UIParent)
assert(not demoDropTooltip:IsVisible() and not demoGearTooltip:IsVisible())
local jadeVoter = firstLive.rows[1]
assert(not jadeVoter.mouseEnabled)
jadeVoter:GetScript("OnClick")(jadeVoter)
assert(not demoDropTooltip:IsVisible() and not demoGearTooltip:IsVisible())
C_Item.GetItemInfoInstant = demoInstant
assert(LootRollsPlusCharDB.days == savedDays)
for day, entries in pairs(savedDays) do assert(oldCounts[day] == #entries, "demo polluted saved history") end
fire("START_LOOT_ROLL", 4500, 30000)
assert(not firstLive:IsVisible() and not LootRollsPlusLiveDemo1:IsVisible(), "real rolls supersede mock prompts")
timerNow = timerNow + 1
flushTimers()
assert(not firstLive:IsVisible(), "an old demo tick reopened a dismissed preview")

if not LootRollsPlusOptions:IsShown() then SlashCmdList.LOOTROLLSPLUS("config") end
local liveCheck = LootRollsPlusShowLiveRolls
assert(liveCheck:IsVisible() and liveCheck:GetChecked())
do
    local originalLink, originalIDs = GetLootRollItemLink, GetActiveLootRollIDs
    GetLootRollItemLink = function(...) return read(originalLink(...)) end
    GetActiveLootRollIDs = function(...) return read(originalIDs and originalIDs(...)) end
    for _, enabled in ipairs({false, true}) do
        fire("PLAYER_LEAVING_WORLD")
        local before = lootApiReads
        liveCheck:SetChecked(enabled)
        liveCheck:GetScript("OnClick")(liveCheck)
        tickLiveSource()
        assert(lootApiReads == before, "changing live choices between worlds must not read loot data")
        fire("PLAYER_ENTERING_WORLD", false, false)
        assert(latestNS.LiveSource.enabled == enabled, "the live source must use the changed preference on world entry")
    end
    GetLootRollItemLink, GetActiveLootRollIDs = originalLink, originalIDs
end
liveCheck:SetChecked(false)
liveCheck:GetScript("OnClick")(liveCheck)
assert(LootRollsPlusDB.liveRolls == false)
loadAddon(true)
SlashCmdList.LOOTROLLSPLUS("config")
assert(not LootRollsPlusShowLiveRolls:GetChecked(), "live-roll preference was lost on reload")
SlashCmdList.LOOTROLLSPLUS("demo raid")
assert(LootRollsPlusLiveDemo1:IsVisible(), "preview should be available with live sidecars disabled")
SlashCmdList.LOOTROLLSPLUS("demo off")
assert(not LootRollsPlusLiveDemo1:IsVisible() and not LootRollsPlusLiveRoll1:IsVisible())

local rollID, lootKey = 12951, 777
local nativeLootFrame = newWidget("Frame", UIParent)
nativeLootFrame.rollID, nativeLootFrame.rollTime = rollID, 30000
nativeLootFrame.mockLeft, nativeLootFrame.mockRight = 1040, 1317
GroupLootContainer = {rollFrames = {nativeLootFrame}, waitingRolls = {}}
function GetActiveLootRollIDs() return {rollID} end
function GetLootRollItemLink(id) return id == rollID and cloth or nil end
function GetLootRollTimeLeft() return 30000 end
C_Loot = {GetLootRollDuration = function() return 30000 end}
C_LootHistory.GetSortedDropsForEncounter = function(encounter)
    return read(encounter == 20 and {drops[lootKey]} or {})
end
drops[lootKey] = {lootListKey = lootKey, itemHyperlink = cloth, startTime = historyTime, duration = 30, rollInfos = {
    {playerName = "Other Mage", playerClass = "MAGE", state = 0},
    {playerName = "Self", playerClass = "PALADIN", state = 4, isSelf = true},
}}
fire("LOOT_HISTORY_UPDATE_DROP", 20, lootKey)
tickLiveSource()
assert(not LootRollsPlusLiveRoll1:IsVisible(), "the option must suppress the real sidecar")
local printOriginal = print
local previewMessage
print = function(message) previewMessage = message end
SlashCmdList.LOOTROLLSPLUS("demo raid")
print = printOriginal
contains(previewMessage, "active loot rolls")
assert(not LootRollsPlusLiveDemo1:IsVisible(), "a preview cannot cover a real popup with the option off")
do
    local controls = LootRollsPlusOptions.displayControls
    controls.modes.active:GetScript("OnClick")()
    tickLiveSource()
    assert(controls.live:GetChecked() and not controls.live.enabled and LootRollsPlusDB.liveRolls == false)
    SlashCmdList.LOOTROLLSPLUS("config")
    assert(not LootRollsPlusFrame:IsShown() and LootRollsPlusLiveRoll1:IsVisible())
    SlashCmdList.LOOTROLLSPLUS("history")
    drops[lootKey].rollInfos[2].state = 0
    fire("LOOT_HISTORY_UPDATE_DROP", 20, lootKey)
    tickLiveSource()
    assert(LootRollsPlusHistory:IsVisible() and LootRollsPlusLiveRoll1:IsVisible(),
        "voting does not dismiss an ongoing roll or explicitly opened History")
    drops[lootKey].winner = { playerClass = "MAGE", state = 0 }
    fire("LOOT_HISTORY_UPDATE_DROP", 20, lootKey)
    tickLiveSource()
    assert(LootRollsPlusHistory:IsVisible() and not LootRollsPlusLiveRoll1:IsVisible(),
        "active-only mode hides completed sidecars even before the winner's name is available")
    drops[lootKey].winner = drops[lootKey].rollInfos[1]
    fire("LOOT_HISTORY_UPDATE_DROP", 20, lootKey)
    tickLiveSource()
    assert(LootRollsPlusHistory:IsVisible() and not LootRollsPlusLiveRoll1:IsVisible(),
        "the completed sidecar must not reappear once the winner's name arrives")
    controls.modes.always:GetScript("OnClick")()
    assert(controls.live.enabled and not controls.live:GetChecked() and not latestNS.LiveSource.enabled,
        "leaving active mode restores the previous sidecar preference")
    drops[lootKey].rollInfos[2].state, drops[lootKey].winner = 4, nil
    fire("LOOT_HISTORY_UPDATE_DROP", 20, lootKey)
    SlashCmdList.LOOTROLLSPLUS("config")
end
LootRollsPlusShowLiveRolls:SetChecked(true)
LootRollsPlusShowLiveRolls:GetScript("OnClick")(LootRollsPlusShowLiveRolls)
tickLiveSource()
local live = LootRollsPlusLiveRoll1
assert(live:IsVisible() and live.lastPoint[1] == "RIGHT" and live.lastPoint[2] == nativeLootFrame,
    "the sidecar should attach to the native popup and use the left when necessary")
contains(live.rows[1].name.value, "Other")
contains(live.rows[1].classIcon.texture, "UI-CharacterCreate-Classes")
assert(live.rows[1].classIcon:IsVisible() and not live.rows[1].classUnknown:IsVisible())
contains(live.rows[1].result.value, "Need")
contains(live.rows[1].result.value, "lootroll-icon-need")
contains(live.rows[1].result.value, "ffff5050")
assert(not live.rows[1].result.value:find("%s%d"), "unknown numbers must stay absent")
assert(live.rows[2].highlight:IsVisible(), "your pending choice is displayed")
assert(nativeLootFrame.lastPoint == nil and next(nativeLootFrame.scripts) == nil,
    "the view must leave the Blizzard popup's handlers and placement alone")

nativeLootFrame.mockLeft, nativeLootFrame.mockRight = 350, 627
tickLiveSource()
assert(live:IsVisible() and live.lastPoint[1] == "RIGHT" and live.lastPoint[3] == "LEFT",
    "party choices should leave the right of the loot popup open when both sides fit")
nativeLootFrame.mockLeft, nativeLootFrame.mockRight = 40, 317
tickLiveSource()
assert(live:IsVisible() and live.lastPoint[1] == "LEFT", "use the right side only when the left is too narrow")
nativeLootFrame.mockLeft, nativeLootFrame.mockRight = nil, nil
tickLiveSource()
assert(not live:IsVisible(), "native popup bounds can briefly be unavailable")
nativeLootFrame.mockLeft, nativeLootFrame.mockRight = 40, 317
tickLiveSource()
assert(live:IsVisible(), "bounds recovery must render before the next roll event")

drops[lootKey].rollInfos[1].playerClass = nil
fire("LOOT_HISTORY_UPDATE_DROP", 20, lootKey)
tickLiveSource()
assert(not live.rows[1].classIcon:IsVisible() and live.rows[1].classUnknown:IsVisible())
contains(live.rows[1].name.value, "ffffffff")
drops[lootKey].rollInfos[1].playerClass = "MAGE"
fire("LOOT_HISTORY_UPDATE_DROP", 20, lootKey)
tickLiveSource()
assert(live.rows[1].classIcon:IsVisible() and not live.rows[1].classUnknown:IsVisible())

local liveDrop, liveGear = LootRollsPlusDroppedTooltip, LootRollsPlusEquippedTooltip
local memberItem = "|cff1eff00|Hitem:9123::::::::|h[Party robe]|h|r"
local priorInstant = C_Item.GetItemInfoInstant
C_Item.GetItemInfoInstant = function(link)
    if link == cloth then return 123, "Armor", "Cloth", "INVTYPE_CHEST", 84, 4, 1 end
    return priorInstant(link)
end
function IsInRaid() return false end
function GetNumGroupMembers() return 2 end
function UnitGUID(unit) return unit == "player" and "Player-Test" or unit == "party1" and "Player-Mage" or nil end
function UnitClass(unit)
    if unit == "player" then return "Paladin", "PALADIN" end
    if unit == "party1" then return "Mage", "MAGE" end
end
NameUtil = {GetUnmodifiedUnitFullName = function(unit) return unit == "player" and "Self" or "Other Mage" end}
function GetInventoryItemLink(unit, slot)
    if slot == 5 then return unit == "player" and equipped or memberItem end
end
function CanInspect() return true end
function InCombatLockdown() return false end
local inspectedUnit
function NotifyInspect(unit) inspectedUnit = unit end
local liveVotes = drops[lootKey].rollInfos
liveVotes[1].playerGUID, liveVotes[2].playerGUID = "Player-Mage", "Player-Test"
liveVotes[2].state = 0
fire("LOOT_HISTORY_UPDATE_DROP", 20, lootKey)
tickLiveSource()
assert(not live.rows[1].result.value:find("common%-radiobutton%-dot"), "a mage may Need cloth")
contains(live.rows[2].result.value, "common-radiobutton-dot")
live.rows[1]:GetScript("OnClick")(live.rows[1])
assert(inspectedUnit == "party1" and not liveDrop:IsVisible())
contains(liveGear.value, "Inspecting")
timerNow = timerNow + 5.1
flushTimers()
contains(liveGear.value, "No inspect response")
inspectedUnit = nil
mouseDown("LeftButton", liveGear)
liveGear:GetScript("OnMouseDown")(liveGear, "LeftButton")
liveGear:GetScript("OnMouseUp")(liveGear, "LeftButton")
contains(liveGear.value, "Inspecting")
if not inspectedUnit then
    -- A background inspection may have used the free slot.
    fire("INSPECT_READY", "Player-Mage")
    timerNow = timerNow + 2.1
    flushTimers()
end
assert(inspectedUnit == "party1", "the live timeout should retry the selected player")
mouseDown("LeftButton", live.rows[2])
live.rows[2]:GetScript("OnClick")(live.rows[2])
assert(not liveDrop:IsVisible() and liveGear.tooltipLink == equipped)
nativeLootFrame.mockLeft, nativeLootFrame.mockRight = 1040, 1317
tickLiveSource()
flushTimers()
assert(liveGear.lastPoint[2] == nativeLootFrame and liveGear.lastPoint[3] == "TOPRIGHT",
    "left-side roll lists should place the equipment after the native loot prompt")
nativeLootFrame.mockBottom = 300
liveGear:SetSize(200, 150)
tickLiveSource()
flushTimers()
assert(liveGear.lastPoint[1] == "TOPRIGHT" and liveGear.lastPoint[2] == UIParent
    and liveGear.lastPoint[5] == 293, "an edge tooltip must use available space below instead of clamping over loot")
do
    (function()
        local pawn = CreateFrame("Frame", nil, UIParent)
        local watch = LootRollsPlusLiveGeometry
        PawnUI_LootUpgradeAdvisor4 = pawn
        pawn.mockLeft, pawn.mockRight, pawn.mockBottom, pawn.mockTop = 1230, 1390, 500, 700
        pawn.GetLeft = function() error("geometry unavailable") end
        pawn.arrow = CreateFrame("Frame", nil, pawn)
        pawn.arrow.mockLeft, pawn.arrow.mockRight = 1210, 1230
        local obstacles = latestNS.LiveView.VisiblePawnRects()
        assert(#obstacles == 1 and obstacles[1].left == 1210, "keep a visible Pawn arrow when its parent bounds fail")
        pawn.GetLeft, pawn.arrow = nil, nil
        watch:GetScript("OnUpdate")(watch, 0.2)
        flushTimers()
        assert(liveGear.alpha ~= 0 and liveGear.mouseEnabled and liveGear.lastPoint[5] == 293,
            "known space below the prompt remains usable with an unreadable top")
        pawn.mockBottom, pawn.mockTop = nil, 250
        watch:GetScript("OnUpdate")(watch, 0.2)
        flushTimers()
        assert(liveGear.alpha == 0 and not liveGear.mouseEnabled,
            "the below-anchor fallback must not overlap a partially known Pawn frame")
        pawn.mockBottom, pawn.mockTop = 500, nil
        watch:GetScript("OnUpdate")(watch, 0.2)
        flushTimers()
        assert(liveGear.alpha == 1 and liveGear.mouseEnabled and liveGear.lastPoint[5] == 293,
            "a known Pawn bottom can establish usable space beneath it")
        PawnUI_LootUpgradeAdvisor4 = nil

        local screenWidth, screenHeight = UIParent:GetWidth(), UIParent:GetHeight()
        local gearWidth, gearHeight = liveGear:GetWidth(), liveGear:GetHeight()
        local oldPrompts = GroupLootContainer.rollFrames
        local otherPrompt = CreateFrame("Frame", nil, UIParent)
        GroupLootContainer.rollFrames = {nativeLootFrame, otherPrompt}
        UIParent:SetSize(650, 900)
        nativeLootFrame.mockLeft, nativeLootFrame.mockRight = 350, 627
        live.mockLeft, live.mockRight, live.mockBottom, live.mockTop = 180, 345, 395, 505

        for _, case in ipairs({
            {645, 400, 500, 644, 200, 380}, -- The clamped tooltip moves right.
            {640, 1040, 1100, 500, 760, 885}, -- The clamped tooltip moves down.
        }) do
            liveGear:SetSize(case[1], 150)
            nativeLootFrame.mockBottom, nativeLootFrame.mockTop = case[2], case[3]
            otherPrompt.mockLeft, otherPrompt.mockRight = case[4], 650
            otherPrompt.mockBottom, otherPrompt.mockTop = case[5], case[6]
            watch:GetScript("OnUpdate")(watch, 0.2)
            flushTimers()
            assert(live:IsVisible() and liveGear.alpha == 0 and not liveGear.mouseEnabled,
                "an offscreen fallback must not become an overlap after the tooltip is clamped")
        end
        GroupLootContainer.rollFrames = oldPrompts
        UIParent:SetSize(screenWidth, screenHeight)
        liveGear:SetSize(gearWidth, gearHeight)
        nativeLootFrame.mockTop = nil
        live.mockLeft, live.mockRight, live.mockBottom, live.mockTop = nil, nil, nil, nil
    end)()
end
nativeLootFrame.mockBottom = nil
nativeLootFrame.mockLeft, nativeLootFrame.mockRight = 40, 317
tickLiveSource()
fire("INSPECT_READY", "Player-Mage")
assert(liveGear.tooltipLink == equipped, "a delayed inspect must not replace the newly selected player")
mouseDown("LeftButton", UIParent)
assert(not liveDrop:IsVisible() and not liveGear:IsVisible())
inspectedUnit = nil
live.rows[1]:GetScript("OnClick")(live.rows[1])
assert(not inspectedUnit, "the client inspect throttle must still apply")
timerNow = timerNow + 2
flushTimers()
assert(inspectedUnit == "party1", "the current selection should retry after the throttle")
fire("INSPECT_READY", "Player-Mage")
assert(liveGear.tooltipLink == memberItem)
live.rows[1]:GetScript("OnClick")(live.rows[1])
inspectedUnit = nil
live.rows[1]:GetScript("OnClick")(live.rows[1])
assert(not inspectedUnit, "the retry must start while inspection is throttled")
timerNow = timerNow + 8
flushTimers()
contains(liveGear.value, "Inspection in progress")
-- Independently queued history capture can inspect the same player.
if inspectedUnit then fire("INSPECT_READY", "Player-Mage") end
timerNow = timerNow + 2
flushTimers()
inspectedUnit = nil
live.rows[1]:GetScript("OnClick")(live.rows[1])
live.rows[1]:GetScript("OnClick")(live.rows[1])
assert(inspectedUnit == "party1", "a fresh click should still request inspection")
fire("INSPECT_READY", "Player-Mage")
assert(liveGear.tooltipLink == memberItem)
do
    mouseDown("LeftButton", UIParent)
    local originalGUID = UnitGUID
    liveVotes[1].playerGUID = nil
    fire("LOOT_HISTORY_UPDATE_DROP", 20, lootKey)
    tickLiveSource()
    inspectedUnit = nil
    live.rows[1]:GetScript("OnMouseDown")(live.rows[1], "LeftButton")
    function UnitGUID(unit) return unit == "party1" and "Player-Replacement" or originalGUID(unit) end
    live.rows[1]:GetScript("OnClick")(live.rows[1], "LeftButton")
    assert(not inspectedUnit and not liveGear:IsVisible(), "a live press cannot transfer to another member")
    UnitGUID = originalGUID
    live.rows[1]:GetScript("OnClick")(live.rows[1])
    assert(not inspectedUnit)
    function UnitGUID(unit) return unit == "party1" and "Player-Replacement" or originalGUID(unit) end
    fire("GROUP_ROSTER_UPDATE")
    timerNow = timerNow + 2
    flushTimers()
    assert(not inspectedUnit, "a live retry must stay bound to the player present at click time")
    fire("INSPECT_READY", "Player-Replacement")
    assert(not liveGear.tooltipLink)
    mouseDown("LeftButton", UIParent)
    UnitGUID, liveVotes[1].playerGUID = originalGUID, "Player-Mage"
    fire("LOOT_HISTORY_UPDATE_DROP", 20, lootKey)
    tickLiveSource()
    live.rows[1]:GetScript("OnClick")(live.rows[1])
    fire("INSPECT_READY", "Player-Mage")
    assert(liveGear.tooltipLink == memberItem)
end
nativeLootFrame.mockLeft, nativeLootFrame.mockRight = 350, 627
nativeLootFrame.mockBottom, nativeLootFrame.mockTop = 400, 500
live.mockLeft, live.mockRight, live.mockBottom, live.mockTop = 180, 345, 395, 505
tickLiveSource()
flushTimers()
local pawnAdvisor = CreateFrame("Frame", "PawnUI_LootUpgradeAdvisor1")
pawnAdvisor.mockLeft, pawnAdvisor.mockRight = 640, 900
pawnAdvisor.mockBottom, pawnAdvisor.mockTop = 425, 550
local geometry = LootRollsPlusLiveGeometry
geometry:GetScript("OnUpdate")(geometry, 0.2)
flushTimers()
local gearX, gearY = liveGear.lastPoint[4], liveGear.lastPoint[5]
assert(liveGear.lastPoint[2] == UIParent and liveGear.lastPoint[3] == "BOTTOMLEFT")
assert(not latestNS.LiveView.RectOverlaps({left = gearX, right = gearX + liveGear:GetWidth(),
    top = gearY, bottom = gearY - liveGear:GetHeight()}, latestNS.LiveView.VisiblePawnRects()),
    "the already-open equipment must move away when Pawn appears")
do
    UIParent:SetSize(700, 420)
    liveGear:SetSize(280, 200)
    nativeLootFrame.mockLeft, nativeLootFrame.mockRight = 280, 490
    live.mockLeft, live.mockRight = 100, 275
    pawnAdvisor.mockRight = 650
    for _, pawnLeft in ipairs({430, 320}) do
        pawnAdvisor.mockLeft = pawnLeft
        for _, above in ipairs({false, true}) do
            nativeLootFrame.mockBottom, nativeLootFrame.mockTop = above and 20 or 310, above and 110 or 400
            live.mockBottom, live.mockTop = above and 10 or 300, above and 120 or 410
            pawnAdvisor.mockBottom, pawnAdvisor.mockTop = above and 100 or 80, above and 340 or 320
            geometry:GetScript("OnUpdate")(geometry, 0.2)
            flushTimers()
            local point, relative = unpack(liveGear.lastPoint)
            assert(point == "TOPLEFT" and relative == UIParent,
                "the comparison must use free left-side space on a compact display")
            local x, top = liveGear.lastPoint[4], liveGear.lastPoint[5]
            local rect = {left = x, right = x + 280, bottom = top - 200, top = top}
            local view = latestNS.LiveView
            assert(rect.left >= 0 and rect.right <= 700 and rect.bottom >= 0 and rect.top <= 420)
            assert(not view.RectOverlaps(rect, view.VisiblePawnRects()) and not view.RectOverlaps(rect, view.VisiblePromptRects()),
                "the compact comparison must leave Pawn and the native prompt unobstructed")
            assert(nativeLootFrame.lastPoint == nil and pawnAdvisor.lastPoint == nil)
        end
    end
    nativeLootFrame.mockLeft, nativeLootFrame.mockRight, nativeLootFrame.mockBottom, nativeLootFrame.mockTop = 350, 627, 400, 500
    live.mockLeft, live.mockRight, live.mockBottom, live.mockTop = 180, 345, 395, 505
    pawnAdvisor.mockLeft, pawnAdvisor.mockRight, pawnAdvisor.mockBottom, pawnAdvisor.mockTop = 640, 900, 425, 550
end
UIParent:SetSize(1000, 800)
liveGear:SetSize(390, 150)
local secondPrompt = newWidget("Frame", UIParent)
secondPrompt.mockLeft, secondPrompt.mockRight = 350, 627
secondPrompt.mockBottom, secondPrompt.mockTop = 260, 380
local firstRoll, secondRoll = live.entry, {}
for k, v in pairs(firstRoll) do secondRoll[k] = v end
secondRoll.id, secondRoll.anchor = firstRoll.id + 1, secondPrompt
latestNS.LiveView:Render({firstRoll, secondRoll}, false, false)
latestNS.LiveView.OnPlacementChanged()
flushTimers()
gearX, gearY = liveGear.lastPoint[4], liveGear.lastPoint[5]
assert(liveGear.lastPoint[3] == "BOTTOMLEFT" and not latestNS.LiveView.RectOverlaps({left = gearX,
    right = gearX + liveGear:GetWidth(), top = gearY, bottom = gearY - liveGear:GetHeight()},
    latestNS.LiveView.VisiblePromptRects()), "Pawn fallback must leave a second loot prompt clickable")
UIParent:SetSize(1400, 900)
liveGear:SetSize(200, 150)
latestNS.LiveView:Render({firstRoll}, false, false)
pawnAdvisor:Hide()
geometry:GetScript("OnUpdate")(geometry, 0.2)
flushTimers()
assert(liveGear.lastPoint[2] == nativeLootFrame and liveGear.lastPoint[3] == "TOPRIGHT")
secondPrompt.mockLeft, secondPrompt.mockRight = 657, 900
secondPrompt.mockBottom, secondPrompt.mockTop = 425, 550
latestNS.LiveView:Render({firstRoll, secondRoll}, false, false)
latestNS.LiveView.OnPlacementChanged()
flushTimers()
gearX, gearY = liveGear.lastPoint[4], liveGear.lastPoint[5]
assert(liveGear.lastPoint[2] == UIParent and liveGear.lastPoint[3] == "BOTTOMLEFT"
    and not latestNS.LiveView.RectOverlaps({left = gearX, right = gearX + liveGear:GetWidth(),
        top = gearY, bottom = gearY - liveGear:GetHeight()}, latestNS.LiveView.VisiblePromptRects()),
    "equipped gear must avoid another native prompt even without Pawn")
do
    UIParent:SetSize(650, 300)
    liveGear:SetSize(350, 180)
    nativeLootFrame.mockLeft, nativeLootFrame.mockRight, nativeLootFrame.mockBottom, nativeLootFrame.mockTop = 270, 490, 60, 240
    live.mockLeft, live.mockRight, live.mockBottom, live.mockTop = 100, 265, 100, 200
    pawnAdvisor.mockLeft, pawnAdvisor.mockRight, pawnAdvisor.mockBottom, pawnAdvisor.mockTop = 490, 650, nil, nil
    pawnAdvisor:Show()
    latestNS.LiveView:Render({firstRoll}, false, false)
    latestNS.LiveView.OnPlacementChanged()
    flushTimers()
    assert(live:IsVisible() and liveGear.alpha == 0 and not liveGear.mouseEnabled,
        "equipment tooltip must not fall through to covering the blocked Pawn lane")
    local sameItem = liveGear.tooltipLink
    nativeLootFrame.mockTop = nil
    geometry:GetScript("OnUpdate")(geometry, 0.2)
    flushTimers()
    assert(live:IsVisible() and liveGear.alpha == 0 and not liveGear.mouseEnabled,
        "missing anchor height must not expose the tooltip in a known competing lane")
    UIParent:SetSize(1400, 900)
    pawnAdvisor.mockLeft, pawnAdvisor.mockRight = 1100, 1250
    geometry:GetScript("OnUpdate")(geometry, 0.2)
    flushTimers()
    assert(liveGear.alpha == 1 and liveGear.mouseEnabled and liveGear.tooltipLink == sameItem,
        "an existing comparison must become visible and interactive when space returns")
    nativeLootFrame.mockTop = 240
    pawnAdvisor:Hide()
end
latestNS.LiveView:Render({firstRoll}, false, false)
nativeLootFrame.mockLeft, nativeLootFrame.mockRight = 40, 317
nativeLootFrame.mockBottom, nativeLootFrame.mockTop = nil, nil
live.mockLeft, live.mockRight, live.mockBottom, live.mockTop = nil, nil, nil, nil
liveVotes[1].playerGUID = "Player-Replacement"
fire("LOOT_HISTORY_UPDATE_DROP", 20, lootKey)
tickLiveSource()
assert(not liveGear:IsVisible(), "equipment must close when the selected participant's GUID changes")
liveVotes[1].playerGUID = "Player-Mage"
fire("LOOT_HISTORY_UPDATE_DROP", 20, lootKey)
tickLiveSource()
mouseDown("LeftButton", UIParent)
liveVotes[2].state = 4
fire("LOOT_HISTORY_UPDATE_DROP", 20, lootKey)
tickLiveSource()

IsInRaid = function() return true end
fire("GROUP_ROSTER_UPDATE")
tickLiveSource()
assert(live.toggle:IsVisible() and not live.rows[1]:IsVisible())
live.toggle:GetScript("OnClick")()
liveDetails = LootRollsPlusLiveDetails
assert(liveDetails:IsVisible() and not liveDetails.slider:IsVisible())

UIParent:SetSize(650, 400)
nativeLootFrame.mockLeft, nativeLootFrame.mockRight = 186, 463
live.summary.mockGlyphWidth = 7
liveDetails.counts[2].mockGlyphWidth = 10
Enum.EncounterLootDropRollState.Disenchant = 6
local livePlayers = drops[lootKey].rollInfos
livePlayers[1].roll = 100
livePlayers[3] = {playerName = "Tirion Long Realm", playerClass = "PALADIN", state = 0, roll = 96}
livePlayers[4] = {playerName = "Off Spec Player", playerClass = "PALADIN", state = 1, roll = 98}
livePlayers[5] = {playerName = "Disenchant Player", state = 6}
livePlayers[6] = {playerName = "Transmog Player", state = 2}
livePlayers[7] = {playerName = "Greed Player", state = 3, roll = 80}
fire("LOOT_HISTORY_UPDATE_DROP", 20, lootKey)
tickLiveSource()
assert(live:GetWidth() < 185 and live:GetWidth() >= 174)
assert(live.summary:GetUnboundedStringWidthForText(live.summary.value) <= live:GetWidth() - 12)
contains(live.summary.value, "lootroll-icon-need")
contains(live.summary.value, "lootroll-icon-greed")
contains(live.summary.value, "lootroll-icon-pass")
assert(live.toggleText.value == "|cffffd477>|r", "with two visible leaders, keep the disclosure cue narrow")
assert(live.leaders[1].result.value == "|cffff5050100|r")
contains(liveDetails.rows[2].name.value, "Tirion Long Realm")
contains(liveDetails.rows[3].result.value, "Off")
contains(liveDetails.counts[2].value, "Off 1")
contains(liveDetails.counts[2].value, "DE 1")
contains(liveDetails.counts[3].value, "TM 1")
contains(liveDetails.counts[3].value, "Wait 1")
contains(liveDetails.rows[5].result.value, "|cff50ff50Greed 80")
contains(liveDetails.rows[2].result.value, "common-radiobutton-dot")
liveDetails.rows[2]:GetScript("OnClick")(liveDetails.rows[2])
assert(not liveDrop:IsVisible() and liveGear:IsVisible(), "the expanded row should show only equipped gear")
assert(liveGear.lastPoint[2] == liveDetails and liveGear.lastPoint[3] == "TOPRIGHT")
mouseDown("LeftButton", liveGear)
assert(liveDetails:IsVisible() and liveGear:IsVisible(), "clicking the equipment must keep its raid roster open")
mouseDown("LeftButton", UIParent)
assert(not liveGear:IsVisible())

drops[lootKey].rollInfos[1].roll = 87
drops[lootKey].winner = drops[lootKey].rollInfos[1]
fire("LOOT_HISTORY_UPDATE_DROP", 20, lootKey)
tickLiveSource()
assert(not live.toggle:IsVisible() and not liveDetails:IsVisible() and live.winnerRows[1]:IsVisible())
contains(live.summary.value, "Winner")
contains(live.winnerRows[1].result.value, "Need 87")
live.winnerRows[1]:GetScript("OnClick")(live.winnerRows[1])
assert(liveGear:IsVisible() and not liveDrop:IsVisible())
fire("CANCEL_LOOT_ROLL", rollID)
tickLiveSource()
assert(not live:IsVisible() and not liveDrop:IsVisible() and not liveGear:IsVisible())

local auditView = latestNS.LiveView
local auditAnchor = CreateFrame("Frame", nil, UIParent)
auditAnchor.mockLeft, auditAnchor.mockRight = 300, 577
UIParent:SetSize(1400, 800)
local auditPlayer = {name = "Longlongname", choice = "need", roll = 100, warning = "incompatible"}
local function auditEntry(link)
    return {id = 456, link = link, anchor = auditAnchor, players = {auditPlayer}, leaders = {auditPlayer},
        counts = {need = 1}, more = 0, canInspect = true}
end
do
    local entry = auditEntry(cloth)
    local card = LootRollsPlusLiveRoll1
    local first = card.leaders[1]
    local second = {name = "Other", choice = "need", class = "PALADIN"}
    local player = {name = "First", choice = "need", roll = 100, class = "PALADIN", warning = "incompatible"}
    entry.players, entry.leaders, entry.more = {player, second}, {player, second}, 38
    entry.counts.need = 40
    first.result.mockGlyphWidth = 8
    auditView:Render({entry}, true, false)
    contains(card.toggleText.value, "+38")
    contains(first.result.value, "100")
    contains(first.result.value, "common-radiobutton-dot")
    assert(first.result:GetWidth() >= first.result:GetUnboundedStringWidthForText(first.result.value))
    assert(not first.classIcon:IsShown(), "a very wide result must leave room for the name")
    first.result.mockGlyphWidth = nil
    player.warning = nil
    auditView:Render({entry}, true, false)
    assert(first.classIcon:IsShown(), "the normal layout must restore the class icon")
    entry.leaders, entry.more, entry.counts.need = {second}, 0, 1
    auditView:Render({entry}, true, false)
    assert(first.livePlayer == second and not card.leaders[2]:IsVisible())
    contains(first.result.value, "lootroll-icon-need")
end
do
    local entry = auditEntry(cloth)
    entry.anchor = nil
    entry.detached = {left = 300, right = 577, bottom = 400, top = 450, scale = 1}
    auditView:Render({entry}, false, false)
    local card = LootRollsPlusLiveRoll1
    assert(card:IsVisible(), "the live card renders even after the native prompt disappears")
    assert(card.icon:IsVisible() and card.icon.texture == 84 and card.inset > 0)
    card.item:GetScript("OnEnter")(card.item)
    assert(GameTooltip:IsOwned(card.item) and GameTooltip.displayedLink == cloth)
    auditView:Render({auditEntry(shield)}, false, false)
    assert(not GameTooltip:IsOwned(card.item) and not card.icon:IsVisible() and card.inset == 0)
    auditView:Render({entry}, false, false)
    local container = GroupLootContainer
    GroupLootContainer = {}
    for _, method in ipairs({"GetEffectiveScale", "GetWidth", "GetHeight"}) do
        local original = UIParent[method]
        UIParent[method] = function() error("viewport unavailable") end
        auditView:Render({entry}, false, false)
        assert(not card:IsVisible(), "a detached card needs a readable viewport")
        UIParent[method] = original
        local watch = LootRollsPlusLiveGeometry
        watch:GetScript("OnUpdate")(watch, 0.2)
        assert(card:IsVisible(), "restore a detached card after " .. method .. " recovers")
    end
    GroupLootContainer = container
    local anchor = card.lastPoint[2]
    assert(anchor ~= auditAnchor and anchor.lastPoint[2] == UIParent, "the retained card uses its own screen anchor")
    contains(card.rows[1].result.value, "Need 100")
    auditView:Render({}, false, false)
    assert(not card:IsVisible(), "removing the resolved roll hides the retained card")
end
auditView:Render({auditEntry(cloth)}, true, false)
local auditCard = LootRollsPlusLiveRoll1
do
    for _, method in ipairs({"IsVisible", "GetLeft", "GetRight"}) do
        local original, reads = auditAnchor[method], 0
        auditAnchor[method] = function(self)
            reads = reads + 1
            if reads > 1 then error("inconsistent prompt geometry") end
            return original(self)
        end
        auditView:Render({auditEntry(cloth)}, true, false)
        auditAnchor[method] = original
        assert(auditCard:IsVisible(), "use the same prompt bounds for placement and collision checks: " .. method)
    end
    for _, method in ipairs({"IsVisible", "GetLeft", "GetRight", "GetTop", "GetBottom", "GetEffectiveScale"}) do
        local original = auditAnchor[method]
        auditAnchor[method] = function() error("native prompt geometry unavailable") end
        auditView:Render({auditEntry(cloth)}, true, false)
        if method ~= "GetTop" and method ~= "GetBottom" then
            assert(not auditCard:IsVisible(), "hide the card until " .. method .. " recovers")
        end
        auditAnchor[method] = original
        local watch = LootRollsPlusLiveGeometry
        watch:GetScript("OnUpdate")(watch, 0.2)
        assert(auditCard:IsVisible(), "restore the card after " .. method .. " recovers")
    end
end
auditCard.toggle:GetScript("OnClick")()
assert(LootRollsPlusLiveDetails:IsVisible())
auditView:Render({auditEntry(cloth)}, true, false)
assert(LootRollsPlusLiveDetails:IsVisible(), "same drop keeps open disclosure")
do
    local replacement = auditEntry(cloth)
    replacement.generation = {}
    auditView:Render({replacement}, true, false)
    assert(not LootRollsPlusLiveDetails:IsVisible(), "a new generation with the same item and ID closes the old roster")
    auditCard.toggle:GetScript("OnClick")()
    assert(LootRollsPlusLiveDetails:IsVisible())
end
auditView:Render({auditEntry(shield)}, true, false)
assert(not LootRollsPlusLiveDetails:IsVisible(), "reused ID must close previous drop disclosure")
do
    local button = auditCard.toggle
    local function pointer(script)
        local handler = button:GetScript(script)
        if handler then handler(button, "LeftButton") end
    end
    local replacement = auditEntry(shield)
    replacement.generation = {}
    pointer("OnMouseDown")
    auditView:Render({replacement}, true, false)
    pointer("OnMouseUp")
    pointer("OnClick")
    assert(not LootRollsPlusLiveDetails:IsVisible(), "a held roster click must not open another roll")
    pointer("OnMouseDown")
    local redraw = auditEntry(shield)
    redraw.generation = replacement.generation
    auditView:Render({redraw}, true, false)
    pointer("OnMouseUp")
    pointer("OnClick")
    assert(LootRollsPlusLiveDetails:IsVisible(), "redrawing the same roll must preserve a valid roster click")
end
auditPlayer.name, auditPlayer.class, auditPlayer.guid = "Self", "PALADIN", false
auditView:Render({auditEntry(cloth)}, false, false)
auditCard.rows[1]:GetScript("OnClick")(auditCard.rows[1])
assert(not liveGear.tooltipLink, "a restricted GUID must not fall back to inspecting by name")
contains(liveGear.value, "Cannot inspect")
assert(liveGear:IsVisible())
do
    local sameRoll = auditEntry(cloth)
    auditView:Render({sameRoll}, false, false)
    auditView.OnPlacementChanged()
    assert(liveGear:IsVisible(), "refreshing the same generation must keep the live comparison")
    local replacement = auditEntry(cloth)
    replacement.generation = {}
    auditView:Render({replacement}, false, false)
    auditView.OnPlacementChanged()
    assert(not liveGear:IsVisible(), "a reused roll ID with a new generation must close the live comparison")
    auditCard.rows[1]:GetScript("OnClick")(auditCard.rows[1])
    assert(liveGear:IsVisible(), "the same player can be inspected again on the replacement roll")
end
mouseDown("LeftButton", UIParent)
do
    local originalInfo, originalSlots, originalLinks = C_Item.GetItemInfoInstant, GetInventorySlotInfo, GetInventoryItemLink
    local originalGUID = auditPlayer.guid
    auditPlayer.guid = "Player-Test"
    C_Item.GetItemInfoInstant = function(link)
        if link == cloth then return 123, "Weapon", "Sword", "INVTYPE_WEAPON" end
        return originalInfo(link)
    end
    function GetInventorySlotInfo(name)
        return name == "MainHandSlot" and 16 or name == "SecondaryHandSlot" and 17 or originalSlots(name)
    end
    function GetInventoryItemLink(unit, slot)
        if slot == 16 then return equipped end
        if slot == 17 then return shield end
        return originalLinks(unit, slot)
    end
    local old = auditEntry(cloth)
    auditView:Render({old}, false, false)
    auditCard.rows[1]:GetScript("OnClick")(auditCard.rows[1])
    assert(liveGear.tooltipLink == equipped)
    liveGear:GetScript("OnMouseDown")(liveGear, "LeftButton")
    local nextRoll = auditEntry(cloth)
    nextRoll.generation = {}
    auditView:Render({nextRoll}, false, false)
    auditView.OnPlacementChanged()
    auditCard.rows[1]:GetScript("OnClick")(auditCard.rows[1])
    assert(liveGear:IsShown() and liveGear.tooltipLink == equipped)
    liveGear:GetScript("OnMouseUp")(liveGear, "LeftButton")
    assert(liveGear.tooltipLink == equipped, "reopening the tooltip must not transfer a held slot click")
    liveGear:GetScript("OnMouseDown")(liveGear, "LeftButton")
    liveGear:GetScript("OnMouseUp")(liveGear, "LeftButton")
    assert(liveGear.tooltipLink == shield, "a fresh live equipment click can still switch slots")
    mouseDown("LeftButton", UIParent)
    auditPlayer.guid = originalGUID
    C_Item.GetItemInfoInstant, GetInventorySlotInfo, GetInventoryItemLink = originalInfo, originalSlots, originalLinks
end
UIParent:SetSize(535, 800)
auditAnchor.mockLeft, auditAnchor.mockRight = 122, 411
auditView:Render({auditEntry(shield)}, false, false)
do
    local onPlayerClick, clicked = auditView.OnPlayerClick
    auditView.OnPlayerClick = function(_, _, player) clicked = player.name end
    local function freshEntry(link)
        local entry, player = auditEntry(link), {}
        for key, value in pairs(auditPlayer) do player[key] = value end
        entry.players, entry.leaders = {player}, {player}
        return entry
    end
    local function pointer(row, script)
        local handler = row:GetScript(script)
        if handler then handler(row, "LeftButton") end
    end
    for _, changed in ipairs({"name", "class", "guid", "generation", "link"}) do
        local initial = freshEntry(shield)
        initial.generation = {}
        initial.players[1].guid = "Player-Initial"
        auditView:Render({initial}, false, false)
        local pressed = auditCard.rows[1]
        pointer(pressed, "OnMouseDown")
        local updated = freshEntry(changed == "link" and cloth or shield)
        updated.generation = changed == "generation" and {} or initial.generation
        updated.players[1].guid = "Player-Initial"
        if changed == "name" then updated.players[1].name = "Replacement" end
        if changed == "class" then updated.players[1].class = "ROGUE" end
        if changed == "guid" then updated.players[1].guid = "Player-Other" end
        -- Either event order must reject the new target.
        if changed ~= "guid" then pointer(pressed, "OnMouseUp") end
        auditView:Render({updated}, false, false)
        assert(pressed == auditCard.rows[1])
        pointer(pressed, "OnClick")
        assert(not clicked, "a held press must not follow a changed " .. changed)
    end

    local stable = freshEntry(shield)
    auditView:Render({stable}, false, false)
    local row = auditCard.rows[1]
    pointer(row, "OnMouseDown")
    pointer(row, "OnMouseUp") -- A release outside the row has no OnClick.
    pointer(row, "OnMouseDown")
    flushTimers()
    local updated = freshEntry(shield)
    updated.players[1].name = "Replacement"
    auditView:Render({updated}, false, false)
    pointer(row, "OnClick")
    assert(not clicked, "a previous release must not clear a newer press")
    pointer(row, "OnMouseDown")
    pointer(row, "OnMouseUp")
    flushTimers()
    pointer(row, "OnClick")
    assert(clicked == "Replacement", "a canceled release must not block a later click without a press")
    clicked = nil
    pointer(row, "OnMouseDown")
    auditView:Render({updated}, false, false)
    pointer(row, "OnClick")
    assert(clicked == "Replacement", "a stable target still receives its click")
    clicked = nil
    pointer(row, "OnMouseDown")
    row:Hide()
    auditView:Render({updated}, false, false)
    pointer(row, "OnClick")
    assert(not clicked, "a hidden and reused row must not revive a held press")
    auditView.OnPlayerClick = onPlayerClick
    auditView:Render({auditEntry(shield)}, false, false)
end
local auditResult = auditCard.rows[1].result
contains(auditResult.value, "100")
contains(auditResult.value, "common-radiobutton-dot")
assert(auditResult:GetUnboundedStringWidthForText(auditResult.value) <= auditResult:GetWidth(),
    "narrow result must fit")
do
    local originalPrompts = GroupLootContainer.rollFrames
    GroupLootContainer.rollFrames = {auditAnchor}
    UIParent:SetSize(420, 800)
    auditAnchor.mockLeft, auditAnchor.mockRight = 110, 315
    auditAnchor.mockBottom, auditAnchor.mockTop = 360, 415
    auditView:Render({auditEntry(shield)}, false, false)
    assert(auditCard:IsVisible() and auditCard.lastPoint[2] == UIParent and auditCard.lastPoint[3] == "BOTTOMLEFT",
        "a compact roll panel should use vertical space when neither side can fit")
    UIParent:SetSize(650, 800)
    local sizeWatcher = LootRollsPlusLiveGeometry
    sizeWatcher:GetScript("OnUpdate")(sizeWatcher, 0.2)
    assert(auditCard.placement == "right", "widening the screen must let the panel move beside an unchanged prompt")
    auditAnchor.mockScale = math.huge
    auditView:Render({auditEntry(shield)}, false, false)
    assert(not auditCard:IsVisible(), "nonfinite geometry cannot be used as an anchor")
    GroupLootContainer.rollFrames = originalPrompts
end

do
    local originalPrompts = GroupLootContainer.rollFrames
    GroupLootContainer.rollFrames = {}
    local prompt = CreateFrame("Frame", nil, UIParent)
    prompt.mockLeft, prompt.mockRight = 530, 770
    local entry = auditEntry(cloth)
    entry.anchor = prompt
    UIParent:SetSize(1250, 900)
    pawnAdvisor.mockLeft, pawnAdvisor.mockRight, pawnAdvisor.mockBottom, pawnAdvisor.mockTop = 320, 525, 10, 890
    pawnAdvisor:Show()
    auditView:Render({entry}, false, false)
    assert(auditCard:IsVisible() and auditCard.placement == "right",
        "missing vertical bounds must not place a roll card in Pawn's horizontal lane")
    pawnAdvisor.mockBottom, pawnAdvisor.mockTop = nil, nil
    local watcher = LootRollsPlusLiveGeometry
    watcher:GetScript("OnUpdate")(watcher, 0.2)
    assert(auditCard:IsVisible() and auditCard.placement == "right",
        "a visible Pawn frame with unreadable vertical bounds must keep its horizontal lane")
    pawnAdvisor.mockLeft, pawnAdvisor.mockRight = 525, 530
    auditView:Render({entry}, false, false)
    assert(auditCard:IsVisible() and auditCard.placement == "left",
        "a thin divider touching the roll card's edge must not block its lane")
    pawnAdvisor:Hide()
    auditView:Render({entry}, false, false)
    assert(auditCard:IsVisible() and auditCard.placement == "left",
        "missing vertical bounds must still allow an unobstructed side placement")
    -- Blizzard can reuse a prompt position while the previous item is still being rolled.
    local retained = auditEntry(shield)
    retained.id, retained.anchor = entry.id + 1, nil
    retained.detached = {left = 530, right = 770, bottom = 400, top = 450, scale = 1}
    local earlier = auditEntry(another)
    earlier.id, earlier.anchor = entry.id + 2, nil
    earlier.detached = {left = 530, right = 770, bottom = 200, top = 250, scale = 1}
    UIParent:SetSize(1050, 900)
    for _, raid in ipairs({false, true}) do
        prompt.mockBottom, prompt.mockTop = nil, nil
        auditView:Render({entry, retained, earlier}, raid, false)
        local second, third = LootRollsPlusLiveRoll2, LootRollsPlusLiveRoll3
        assert(auditCard:IsVisible() and auditCard.placement == "left" and second:IsVisible()
            and second.placement == "right", "a retained roll cannot share an unreadable card's lane")
        assert(third:IsVisible() and third.placement == "right" and not auditView.RectOverlaps(second.bounds, {third.bounds}),
            "two retained rolls with known positions can still share the free side")
        if raid then
            second.mockLeft, second.mockRight = second.bounds.left, second.bounds.right
            second.mockBottom, second.mockTop = second.bounds.bottom, second.bounds.top
            second.toggle:GetScript("OnClick")()
            local roster = LootRollsPlusLiveDetails
            assert(roster:IsVisible() and roster.lastPoint[2] == second and roster.lastPoint[3] == "TOPLEFT",
                "a neighboring roster must avoid the reserved lane when the screen edge blocks its side")
            second.toggle:GetScript("OnClick")()
            second.mockLeft, second.mockRight, second.mockBottom, second.mockTop = nil, nil, nil, nil
        end
        prompt.mockBottom, prompt.mockTop = 570, 620
        watcher:GetScript("OnUpdate")(watcher, 0.2)
        assert(auditCard:IsVisible() and second:IsVisible() and second.placement == "left" and third.placement == "left"
            and not auditView.RectOverlaps(auditCard.bounds, {second.bounds}),
            "separated rolls should reclaim the preferred side once Y is readable")
    end
    UIParent:SetSize(1250, 900)
    prompt.mockBottom, prompt.mockTop = nil, nil
    prompt.mockLeft, prompt.mockRight = 620, 820
    pawnAdvisor.mockLeft, pawnAdvisor.mockRight, pawnAdvisor.mockBottom, pawnAdvisor.mockTop = 100, 405, 1, 900
    pawnAdvisor:Show()
    auditView:Render({entry}, true, false)
    local cardLeft, cardRight, cardBottom, cardTop =
        auditCard.mockLeft, auditCard.mockRight, auditCard.mockBottom, auditCard.mockTop
    auditCard.mockLeft, auditCard.mockRight, auditCard.mockBottom, auditCard.mockTop = 410, 615, nil, nil
    local function toggleRoster()
        local toggle = auditCard.toggle
        toggle:GetScript("OnMouseDown")(toggle, "LeftButton")
        toggle:GetScript("OnClick")(toggle, "LeftButton")
    end
    toggleRoster()
    local roster = LootRollsPlusLiveDetails
    assert(roster:IsVisible() and roster.lastPoint[2] == auditCard and roster.lastPoint[3] == "BOTTOMRIGHT",
        "the roster must use a clear vertical lane when Pawn blocks its side and the card's Y is unavailable")
    toggleRoster()
    pawnAdvisor:Hide()
    auditView:Render({entry}, true, false)
    toggleRoster()
    assert(roster:IsVisible() and roster.lastPoint[2] == auditCard and roster.lastPoint[3] == "TOPLEFT",
        "a clear horizontal lane must still allow the roster when the card's Y is unavailable")
    toggleRoster()
    auditCard.mockLeft, auditCard.mockRight, auditCard.mockBottom, auditCard.mockTop =
        cardLeft, cardRight, cardBottom, cardTop
    local blocker = CreateFrame("Frame", nil, UIParent)
    blocker.mockLeft, blocker.mockRight, blocker.mockBottom, blocker.mockTop = 300, 390, 350, 425
    blocker:Show()
    GroupLootContainer.rollFrames = {blocker}
    prompt.mockLeft, prompt.mockRight = 80, 280
    auditView:Render({entry}, false, false)
    assert(not auditCard:IsVisible(), "missing vertical bounds must not obstruct another native prompt on the right")
    blocker.mockBottom, blocker.mockTop = nil, nil
    watcher:GetScript("OnUpdate")(watcher, 0.2)
    assert(not auditCard:IsVisible(), "unreadable Y of a visible popup must still reserve its X lane")
    blocker:Hide()
    auditView:Render({entry}, false, false)
    assert(auditCard:IsVisible() and auditCard.placement == "right", "a newly clear right lane must restore the card")
    UIParent:SetSize(1250, 24)
    auditView:Render({entry}, false, false)
    assert(not auditCard:IsVisible(), "a viewport shorter than the roll card cannot fit a side placement")
    auditView:Hide()
    GroupLootContainer.rollFrames = originalPrompts
end

do
    UIParent:SetSize(610, 400)
    local firstPrompt = CreateFrame("Frame", nil, UIParent)
    local secondPrompt = CreateFrame("Frame", nil, UIParent)
    firstPrompt.mockLeft, firstPrompt.mockRight, firstPrompt.mockBottom, firstPrompt.mockTop = 30, 250, 115, 195
    secondPrompt.mockLeft, secondPrompt.mockRight, secondPrompt.mockBottom, secondPrompt.mockTop = 300, 500, 185, 250
    pawnAdvisor.mockLeft, pawnAdvisor.mockRight, pawnAdvisor.mockBottom, pawnAdvisor.mockTop = 255, 560, 110, 200
    pawnAdvisor:Show()
    local function entry(id, anchor)
        return {id = id, link = cloth, anchor = anchor, canInspect = true,
            players = {{name = "LongNameWithMore", choice = "greed", roll = 98}}}
    end
    local rollFrames = GroupLootContainer.rollFrames
    GroupLootContainer.rollFrames = {firstPrompt, secondPrompt}
    auditView:Render({entry(2001, firstPrompt), entry(2002, secondPrompt)}, false, false)
    local first, second = LootRollsPlusLiveRoll1, LootRollsPlusLiveRoll2
    assert(first:IsVisible() and second:IsVisible())
    assert(first.placement == "vertical" and second.placement == "vertical"
        and not auditView.RectOverlaps(first.bounds, {second.bounds}),
        "the second roll card must avoid an earlier card that fell back above its prompt")
    secondPrompt.mockLeft, secondPrompt.mockRight, secondPrompt.mockBottom, secondPrompt.mockTop = 30, 250, 215, 295
    auditView:Render({entry(2001, firstPrompt)}, false, false)
    local prompts = auditView.VisiblePromptRects()
    assert(first:IsVisible() and #prompts == 2 and not auditView.RectOverlaps(first.bounds, prompts),
        "a visible native prompt must keep its space even when its item is unreadable")
    local oldBottom = first.bounds.bottom
    secondPrompt:Hide()
    local watcher = LootRollsPlusLiveGeometry
    watcher:GetScript("OnUpdate")(watcher, 0.2)
    assert(first:IsVisible() and first.bounds.bottom ~= oldBottom, "hiding an unreported prompt must free its space")
    pawnAdvisor:Hide()
    auditView:Hide()

    UIParent:SetSize(1000, 600)
    firstPrompt.mockLeft, firstPrompt.mockRight, firstPrompt.mockBottom, firstPrompt.mockTop = 600, 820, 250, 340
    secondPrompt.mockLeft, secondPrompt.mockRight, secondPrompt.mockBottom, secondPrompt.mockTop = 150, 380, 245, 345
    secondPrompt:Show()
    local raidEntry = entry(2003, firstPrompt)
    raidEntry.counts, raidEntry.leaders, raidEntry.more = {greed = 40}, {}, 0
    for i = 1, 40 do raidEntry.players[i] = {name = "Raider " .. i, choice = "greed", roll = 100 - i} end
    auditView:Render({raidEntry}, true, false)
    first.mockLeft, first.mockRight, first.mockBottom, first.mockTop = 390, 595, 275, 315
    first.toggle:GetScript("OnClick")(first.toggle)
    local roster = LootRollsPlusLiveDetails
    assert(roster:IsVisible() and roster.lastPoint[1] == "BOTTOMRIGHT" and roster.lastPoint[2] == first,
        "the expanded raid list must avoid the neighboring native loot prompt")

    do
        local need, greed, pass = LootRollsPlusRaidFilterNeed, LootRollsPlusRaidFilterGreed, LootRollsPlusRaidFilterPass
        local function click(button)
            mouseDown("LeftButton", button)
            button:GetScript("OnClick")(button)
        end
        raidEntry.players[2].choice, raidEntry.players[5].choice = "need", "pass"
        raidEntry.counts = {need = 1, greed = 38, pass = 1}
        auditView:Render({raidEntry}, true, false)
        contains(need.text.value, "Need 1")
        contains(greed.text.value, "Greed 38")
        contains(pass.text.value, "Pass 1")
        click(need)
        assert(roster:IsVisible() and roster.rows[1].livePlayer == raidEntry.players[2])
        assert(not roster.rows[2]:IsVisible() and not roster.slider:IsVisible())
        assert(need.background.color[4] > greed.background.color[4], "show the active filter")
        click(greed)
        assert(roster.slider:IsVisible() and roster.slider.maxValue == 38 - roster.visibleRows)
        roster.slider:SetValue(6)
        local anchor = roster.rows[1].livePlayer
        local saved = raidEntry.players
        -- Model a slider that reports clamping during a range change.
        local setRange = roster.slider.SetMinMaxValues
        roster.slider.SetMinMaxValues = function(self, low, high)
            setRange(self, low, high)
            if self.number > high then self:SetValue(high) end
        end
        raidEntry.players = {unpack(saved, 9, 21)}
        auditView:Render({raidEntry}, true, false)
        assert(roster.rows[1].livePlayer == anchor and roster.slider.number == 0)
        roster.slider.SetMinMaxValues = setRange
        raidEntry.players = saved
        auditView:Render({raidEntry}, true, false)
        assert(roster.rows[1].livePlayer == anchor and roster.offset == 6, "automatic clamping is not a user scroll")
        raidEntry.players = {}
        for _ = 1, 2 do
            auditView:Render({raidEntry}, true, false)
            assert(not roster.rows[1].livePlayer and not roster.range:IsShown())
        end
        raidEntry.players = {saved[1]}
        auditView:Render({raidEntry}, true, false)
        assert(roster.rows[1].livePlayer == saved[1] and not roster.rows[2].livePlayer)
        raidEntry.players = saved
        local last = table.remove(raidEntry.players)
        table.insert(raidEntry.players, 1, {name = last.name, choice = "greed", roll = 100})
        auditView:Render({raidEntry}, true, false)
        assert(roster.rows[1].livePlayer == anchor and roster.offset == 7 and roster.slider.number == 7,
            "a higher roll must not push the reader down a row")
        table.remove(raidEntry.players, 1)
        table.insert(raidEntry.players, last)
        auditView:Render({raidEntry}, true, false)
        assert(roster.rows[1].livePlayer == anchor and roster.offset == 6)
        local second = roster.rows[2].livePlayer
        local index = 9 -- seventh Greed after one Need and one Pass
        assert(table.remove(raidEntry.players, index) == anchor)
        table.insert(raidEntry.players, 1, {name = anchor.name, choice = "greed", roll = 100})
        auditView:Render({raidEntry}, true, false)
        assert(roster.rows[2].livePlayer == second and roster.offset == 6,
            "when the top visible player moves to the lead, stay with the next stable player")
        table.remove(raidEntry.players, 1)
        table.insert(raidEntry.players, index, anchor)
        auditView:Render({raidEntry}, true, false)
        roster.slider:SetValue(0)
        table.insert(raidEntry.players, 1, table.remove(raidEntry.players))
        auditView:Render({raidEntry}, true, false)
        assert(roster.offset == 0 and roster.rows[1].livePlayer == last, "at the top, follow the leaders")
        table.insert(raidEntry.players, table.remove(raidEntry.players, 1))
        auditView:Render({raidEntry}, true, false)
        roster.slider:SetValue(roster.slider.maxValue)
        assert(roster.range:IsShown() and roster.range:GetText() == (39 - roster.visibleRows) .. "-38 / 38")
        assert(roster.rows[roster.visibleRows].livePlayer == raidEntry.players[40])
        auditView:Render({raidEntry}, true, false)
        assert(roster.rows[roster.visibleRows].livePlayer == raidEntry.players[40],
            "refresh the same roll without losing the active filter or reading position")
        local stablePlayers, stableCounts, stableOffset = raidEntry.players, raidEntry.counts, roster.offset
        raidEntry.players, raidEntry.counts = {}, {}
        auditView:Render({raidEntry}, true, false)
        assert(roster:IsVisible() and roster.empty:IsVisible() and not roster.rows[1]:IsVisible(),
            "an unreadable refresh must keep the roster open without showing stale votes")
        contains(roster.empty.value, "Waiting for roll data")
        assert(roster.filter == "greed" and roster.offset == stableOffset)
        assert(not roster.range:IsShown(), "a masked snapshot cannot display a stale range")
        raidEntry.players, raidEntry.counts = stablePlayers, stableCounts
        auditView:Render({raidEntry}, true, false)
        assert(roster.rows[roster.visibleRows].livePlayer == raidEntry.players[40],
            "retry must restore the filtered roster at its previous position")
        click(pass)
        assert(roster.rows[1].livePlayer == raidEntry.players[5] and roster.offset == 0)
        assert(not roster.range:IsShown(), "hide the range when a filter fits without scrolling")
        raidEntry.players[5].choice = "greed"
        raidEntry.counts = {need = 1, greed = 39}
        auditView:Render({raidEntry}, true, false)
        assert(roster:IsVisible() and roster.empty:IsVisible() and not roster.rows[1]:IsVisible(),
            "keep an active filter open while it has no matching players")
        click(pass)
        assert(not roster.empty:IsVisible() and roster.rows[2].livePlayer == raidEntry.players[2])
        click(need)
        click(first.toggle)
        assert(not roster:IsVisible())
        click(first.toggle)
        assert(roster:IsVisible() and roster.rows[1].livePlayer == raidEntry.players[1],
            "reopening a roster shows all players")
        raidEntry.players[2].choice = "greed"
        raidEntry.counts = {greed = 40}
    end

    -- The lowest popup in a stack can leave the roster partly below the screen.
    secondPrompt:Hide()
    for _, top in ipairs({175, 70, 315}) do
        firstPrompt.mockBottom, firstPrompt.mockTop = top - 65, top + 25
        first.mockBottom, first.mockTop = top - 40, top
        auditView:Render({raidEntry}, true, false)
        assert(roster:IsVisible() and roster.lastPoint[1] == "TOPRIGHT" and roster.lastPoint[2] == first)
        assert(roster.lastPoint[5] == math.max(0, roster:GetHeight() - top),
            "the roster must use the same visible height that passed the overlap check")
    end
    secondPrompt:Show()
    UIParent:SetSize(1000, 280)
    firstPrompt.mockBottom, firstPrompt.mockTop = 107, 197
    secondPrompt.mockBottom, secondPrompt.mockTop = 0, 280
    first.mockBottom, first.mockTop = 133, 171
    auditView:Render({raidEntry}, true, false)
    local shown = 0
    for _, row in ipairs(roster.rows) do if row:IsVisible() then shown = shown + 1 end end
    assert(roster:IsVisible() and shown > 0 and shown < 8 and roster.slider.maxValue == 40 - shown,
        "a shorter roster must remain open and scroll through all raiders when space is tight")
    roster.slider:SetValue(roster.slider.maxValue)
    assert(roster.rows[shown].livePlayer == raidEntry.players[40])

    UIParent:SetSize(1000, 169)
    firstPrompt.mockBottom, firstPrompt.mockTop = 39, 129
    secondPrompt.mockTop = 169
    first.mockBottom, first.mockTop = 65, 103
    auditView:Render({raidEntry}, true, false)
    assert(roster:IsVisible() and roster.visibleRows == 1 and roster.slider.maxValue == 39)
    assert(roster.slider.lastPoint[3] == 7 and roster.slider:GetThumbTexture():GetHeight() <= 11,
        "the scrollbar and thumb must fit a one-row viewport")
    roster.slider:SetValue(39)
    assert(roster.rows[1].livePlayer == raidEntry.players[40])
    first.mockLeft, first.mockRight, first.mockBottom, first.mockTop = nil, nil, nil, nil
    GroupLootContainer.rollFrames = rollFrames
    auditView:Hide()
end

do
    local previousWidth, previousHeight = UIParent:GetWidth(), UIParent:GetHeight()
    UIParent:SetSize(1000, 600)
    local low = CreateFrame("Frame", nil, UIParent)
    local high = CreateFrame("Frame", nil, UIParent)
    low.mockLeft, low.mockRight, low.mockBottom, low.mockTop = 400, 650, 150, 230
    high.mockLeft, high.mockRight, high.mockBottom, high.mockTop = 185, 390, 340, 420
    local oldFrames = GroupLootContainer.rollFrames
    GroupLootContainer.rollFrames = {low, high}
    local players = {}
    for i = 1, 5 do players[i] = {name = "Raider " .. i, choice = "greed"} end
    local function entry(id, anchor)
        return {id = id, link = cloth, anchor = anchor, players = players, leaders = {}, counts = {greed = 5}, more = 0}
    end
    auditView:Render({entry(3001, low), entry(3002, high)}, true, false)
    local lowCard, highCard = LootRollsPlusLiveRoll1, LootRollsPlusLiveRoll2
    assert(lowCard:GetWidth() > highCard:GetWidth())
    lowCard.mockLeft, lowCard.mockRight, lowCard.mockBottom, lowCard.mockTop = 190, 395, 170, 210
    highCard.mockLeft, highCard.mockRight, highCard.mockBottom, highCard.mockTop = 5, 180, 360, 400
    lowCard.toggle:GetScript("OnClick")()
    local roster = LootRollsPlusLiveDetails
    assert(roster:IsVisible() and roster.lastPoint[1] == "TOPRIGHT" and roster.lastPoint[2] == lowCard,
        "after screen clamping, the wide roster must fit below without covering the upper, narrower prompt")
    lowCard.mockLeft, lowCard.mockRight, lowCard.mockBottom, lowCard.mockTop = nil, nil, nil, nil
    highCard.mockLeft, highCard.mockRight, highCard.mockBottom, highCard.mockTop = nil, nil, nil, nil
    GroupLootContainer.rollFrames = oldFrames
    auditView:Hide()
    UIParent:SetSize(previousWidth, previousHeight)
end

do
    -- A warning on a losing vote belongs to that participant, not the winner's row.
    local record = {
        t = wallTime, link = shield, done = true, winner = "Warrior", winnerClass = "WARRIOR",
        winnerType = "greed", winnerValue = 92,
        rolls = {
            {name = "Mage", class = "MAGE", type = "need", value = 34},
            {name = "Warrior", class = "WARRIOR", type = "greed", value = 92, isWinner = true},
        },
    }
    LootRollsPlusCharDB.days = {[date("%Y-%m-%d", wallTime)] = {record}}
    loadAddon(true)
    local winnerRow = nextVisibleRow(LootRollsPlusFrame)
    assert(winnerRow.entry == record and not winnerRow.alert:IsVisible())
    contains(winnerRow.right.value, "Greed 92")
    winnerRow:GetScript("OnEnter")(winnerRow)
    contains(table.concat(tooltip, "\n"), "common-radiobutton-dot")
    winnerRow:GetScript("OnLeave")(winnerRow)
    record.capture, record.winnerType, record.winnerValue = "history", "need", nil
    record.rolls[2].type, record.rolls[2].value = "need", 96
    winnerRow:GetScript("OnEnter")(winnerRow)
    local breakdown = table.concat(tooltip, "\n")
    contains(breakdown, "(winner)")
    assert(not breakdown:find("Need 96", 1, true),
        "a native winner with no verified score must not borrow a conflicting participant roll")
    winnerRow:GetScript("OnLeave")(winnerRow)
    record.rolls[2].type, record.rolls[2].value = "greed", 5
    record.winnerValue = 99
    winnerRow:GetScript("OnEnter")(winnerRow)
    local sorted = table.concat(tooltip, " ")
    assert(sorted:find("Need 99", 1, true) < sorted:find("Need 34", 1, true),
        "sort by the displayed winner result even if the earlier vote was different")
    assert(record.rolls[2].type == "greed" and record.rolls[2].value == 5)
    winnerRow:GetScript("OnLeave")(winnerRow)
    record.rolls[2].type = "pass"
    winnerRow:GetScript("OnEnter")(winnerRow)
    local _, shown = table.concat(tooltip, " "):gsub("Warrior", "")
    assert(shown == 1, "a corrected winner must not also appear as a Pass")
    winnerRow:GetScript("OnLeave")(winnerRow)
    record.rolls[2].type = "need"
    record.rolls[3] = {name = "Warrior", class = "WARRIOR", type = "pass"}
    winnerRow:GetScript("OnEnter")(winnerRow)
    local _, namesakes = table.concat(tooltip, " "):gsub("Warrior", "")
    assert(namesakes == 2, "a marked native winner must not be duplicated beside a namesake")
    winnerRow:GetScript("OnLeave")(winnerRow)
    record.rolls[3], record.rolls[2].name = nil, "Different"
    record.capture, record.winnerType, record.winnerValue = "chat", nil, nil
    winnerRow:GetScript("OnEnter")(winnerRow)
    contains(table.concat(tooltip, " "), "Different")
    contains(table.concat(tooltip, " "), "Result unavailable")
    winnerRow:GetScript("OnLeave")(winnerRow)
    record.legacy, record.capture, record.winnerType = true, nil, nil
    record.rolls = {{name = "Warrior", type = "pass"}, {name = "Warrior", type = "need", value = 99}}
    winnerRow:GetScript("OnEnter")(winnerRow)
    local _, markers = table.concat(tooltip, " "):gsub("%(winner%)", "")
    assert(markers == 1, "two imported namesakes must not both be shown as the winner")
    contains(table.concat(tooltip, " "), "Result unavailable")
    winnerRow:GetScript("OnLeave")(winnerRow)
end
do
    UIParent:SetSize(1400, 900)
    LootRollsPlusCharDB.days = {}
    function IsInRaid() return false end
    loadAddon(true)
    local key = 1001
    wallTime, historyTime = wallTime + 1, historyTime + 1
    local mage = {playerName = "Other Mage", playerClass = "MAGE", playerGUID = "Player-Mage", state = 0}
    drops[key] = {lootListKey = key, itemHyperlink = cloth, startTime = historyTime, rollInfos = {mage}}
    C_LootHistory.GetSortedDropsForEncounter = function() return {drops[key]} end
    local combat = true
    function InCombatLockdown() return combat end
    inspectedUnit = nil
    fire("LOOT_HISTORY_UPDATE_DROP", 20, key)
    local entry = nextVisibleRow(LootRollsPlusFrame).entry
    assert(entry.lootListKey == key and entry.rolls[1].type == "need", "test must capture a fresh Need vote")
    timerNow = timerNow + 0.5
    flushTimers()
    assert(not inspectedUnit and not entry.inspections, "the background inspection must defer in combat")
    combat = false
    timerNow = timerNow + 0.5
    flushTimers()
    assert(inspectedUnit == "party1", "Need should dispatch inspection without clicking a row")
    fire("INSPECT_READY", "Player-Mage")
    local saved = entry.inspections["Other Mage"]
    assert(saved.atDrop and saved.links[1] == memberItem and saved.guid == "Player-Mage")
    mage.roll, mage.isWinner = 96, true
    drops[key].winner = mage
    fire("LOOT_HISTORY_UPDATE_DROP", 20, key)
    function GetNumGroupMembers() return 1 end
    inspectedUnit = nil
    loadAddon(true)
    openHistory()
    local row = nextVisibleRow(LootRollsPlusHistoryScroll.scrollChild)
    assert(row.entry == entry and row.entry.inspections["Other Mage"] == saved)
    row:GetScript("OnClick")(row)
    local card = LootRollsPlusEquippedTooltip
    assert(card.tooltipLink == memberItem and not inspectedUnit)
    contains(card.footer, "Inspected near the roll")
end
do
    local previous = {
        t = wallTime - 10, link = cloth, done = true, winner = "Other Mage",
        winnerClass = "MAGE", winnerType = "greed",
        rolls = {{name = "Other Mage", class = "MAGE", type = "greed"}},
    }
    C_LootHistory.GetSortedDropsForEncounter = function() return {} end
    function GetNumGroupMembers() return 2 end
    local function checkTimeout(scenario)
        previous.inspections = nil
        LootRollsPlusCharDB.days = {[date("%Y-%m-%d", wallTime)] = {previous}}
        loadAddon(true)
        local card = LootRollsPlusEquippedTooltip
        local row = nextVisibleRow(LootRollsPlusFrame)
        inspectedUnit = nil
        row:GetScript("OnClick")(row)
        assert(inspectedUnit == "party1")
        timerNow = timerNow + 5.1
        flushTimers()
        contains(card.value, "No inspect response")
        inspectedUnit = nil
        local down, up = card:GetScript("OnMouseDown"), card:GetScript("OnMouseUp")
        up(card, "LeftButton")
        assert(not inspectedUnit)
        mouseDown("LeftButton", card)
        down(card, "LeftButton")
        local oldGUID = UnitGUID
        if scenario == "namesake" then
            function UnitGUID(unit) return unit == "party1" and "Player-Replacement" or oldGUID(unit) end
        elseif scenario == "close" then
            row:GetScript("OnClick")(row)
        elseif scenario == "hidden" then
            card.placementBlocked = true
        end
        up(card, "LeftButton")
        if scenario == "retry" then
            assert(inspectedUnit == "party1", "click the timeout to inspect the same player again")
            fire("INSPECT_READY", "Player-Mage")
            assert(card.tooltipLink == memberItem)
        else
            assert(not inspectedUnit, "held retry must not transfer: " .. scenario)
        end
        UnitGUID = oldGUID
    end
    for _, action in ipairs({"close", "namesake", "hidden", "retry"}) do checkTimeout(action) end
    for index, scenario in ipairs({"close", "expire", "retry", "namesake"}) do
        previous.inspections = nil
        LootRollsPlusCharDB.days = {[date("%Y-%m-%d", wallTime)] = {previous}}
        loadAddon(true)
        local key = 1100 + index
        historyTime = historyTime + 1
        inspectedUnit = nil
        drops[key] = {lootListKey = key, itemHyperlink = cloth, startTime = historyTime,
            rollInfos = {{playerName = "Other Mage", playerClass = "MAGE", playerGUID = "Player-Mage", state = 0}}}
        fire("LOOT_HISTORY_UPDATE_DROP", 20, key)
        timerNow = timerNow + 0.5
        flushTimers()
        assert(inspectedUnit == "party1", "background inspection must occupy the shared request")
        local oldRow
        for _, candidate in ipairs(LootRollsPlusFrame.children) do
            if candidate.entry == previous then oldRow = candidate end
        end
        assert(oldRow)
        oldRow:GetScript("OnClick")(oldRow)
        fire("INSPECT_READY", "Player-Mage")
        inspectedUnit = nil
        local originalGUID = UnitGUID
        if scenario == "namesake" then
            function UnitGUID(unit) return unit == "party1" and "Player-Replacement" or originalGUID(unit) end
            fire("GROUP_ROSTER_UPDATE")
        end
        if scenario == "close" then oldRow:GetScript("OnClick")(oldRow) end
        timerNow = timerNow + (scenario == "expire" and 7 or 2)
        flushTimers()
        UnitGUID = originalGUID
        if scenario == "namesake" then
            assert(not inspectedUnit and not previous.inspections, "a busy retry must not inspect a replacement namesake")
        elseif scenario ~= "retry" then
            assert(not inspectedUnit, "closing the comparison or expiring its deadline must invalidate the retry")
        else
            assert(inspectedUnit == "party1", "an open comparison must retry when the inspection throttle expires")
            fire("INSPECT_READY", "Player-Mage")
            assert(LootRollsPlusEquippedTooltip.tooltipLink == memberItem)
        end
    end
end
do
    local oldCombat, originalGUID, oldInspect = InCombatLockdown, UnitGUID, InspectFrame
    for i, block in ipairs({"combat", "inspectOpen", "promoted", "same member", "before dispatch", "two namesakes", "temporary"}) do
        LootRollsPlusCharDB.days = {}
        C_LootHistory.GetSortedDropsForEncounter = function() return {} end
        loadAddon(true)
        local key = 115000 + i
        wallTime, historyTime = wallTime + 1, historyTime + 1
        local member = {playerName = "Other Mage", playerClass = "MAGE", state = 0, roll = 98}
        local drop = {lootListKey = key, itemHyperlink = cloth, startTime = historyTime, rollInfos = {member}}
        if block ~= "promoted" then drop.winner = member end
        drops[key], inspectedUnit = drop, nil
        function InCombatLockdown() return block ~= "inspectOpen" end
        if block == "inspectOpen" then InspectFrame = {IsShown = function() return true end} end
        local count, class = GetNumGroupMembers, UnitClass
        if block == "two namesakes" then
            function GetNumGroupMembers() return 3 end
            function UnitClass(unit) return class(unit == "party2" and "party1" or unit) end
            function UnitGUID(unit) return unit == "party2" and "Player-Replacement" or originalGUID(unit) end
        end
        fire("LOOT_HISTORY_UPDATE_DROP", 20, key)
        GetNumGroupMembers, UnitClass = count, class
        local entry = nextVisibleRow(LootRollsPlusFrame).entry
        if block == "before dispatch" or block == "two namesakes" then
            function UnitGUID(unit) return unit == "party1" and "Player-Replacement" or originalGUID(unit) end
        elseif block == "temporary" then
            function UnitGUID(unit) if unit ~= "party1" then return originalGUID(unit) end end
        end
        timerNow = timerNow + 0.5
        flushTimers()
        assert(not inspectedUnit)
        InCombatLockdown, InspectFrame = oldCombat, oldInspect
        if block == "temporary" then
            UnitGUID = originalGUID
        elseif block ~= "same member" then
            function UnitGUID(unit) return unit == "party1" and "Player-Replacement" or originalGUID(unit) end
        end
        fire("GROUP_ROSTER_UPDATE")
        if block == "promoted" then
            drop.winner = member
            fire("LOOT_HISTORY_UPDATE_DROP", 20, key)
        end
        timerNow = timerNow + 0.5
        flushTimers()
        fire("INSPECT_READY", UnitGUID("party1"))
        if block == "same member" or block == "temporary" then
            assert(inspectedUnit == "party1" and entry.inspections[member.playerName].guid == "Player-Mage", block)
        else
            assert(not inspectedUnit and not entry.inspections, "a new namesake must not inherit a blocked inspection: " .. block)
        end
        UnitGUID = originalGUID
    end
end
do
    local oldGUID, oldInstant, oldItem, loaded = UnitGUID, C_Item.GetItemInfoInstant, Item
    local previous = {t = wallTime - 10, link = cloth, done = true, winner = "Other Mage", winnerClass = "MAGE",
        winnerType = "greed", rolls = {{name = "Other Mage", class = "MAGE", type = "greed"}}}
    LootRollsPlusCharDB.days = {[date("%Y-%m-%d", wallTime)] = {previous}}
    loadAddon(true)
    inspectedUnit = nil
    C_Item.GetItemInfoInstant = function(link) if link ~= cloth then return oldInstant(link) end end
    Item = {CreateFromItemLink = function(_, link)
        return {ContinueOnItemLoad = function(_, ready) if link == cloth then loaded = ready end end}
    end}
    local row = nextVisibleRow(LootRollsPlusFrame)
    row:GetScript("OnClick")(row)
    assert(loaded and not inspectedUnit)
    function UnitGUID(unit) return unit == "party1" and "Player-Replacement" or oldGUID(unit) end
    fire("GROUP_ROSTER_UPDATE")
    C_Item.GetItemInfoInstant, Item = oldInstant, oldItem
    loaded()
    flushTimers()
    assert(not inspectedUnit and not previous.inspections, "a late item link must not target a replacement namesake")
    UnitGUID = oldGUID
    mouseDown("LeftButton", UIParent)
    row:GetScript("OnMouseDown")(row, "LeftButton")
    function UnitGUID(unit) return unit == "party1" and "Player-Replacement" or oldGUID(unit) end
    fire("GROUP_ROSTER_UPDATE")
    row:GetScript("OnClick")(row, "LeftButton")
    assert(not inspectedUnit, "a roster change between mouse down and release must not retarget a comparison")
    UnitGUID = oldGUID
end
do
    local oldName = UnitName
    function UnitName(unit) return unit == "party1" and "Other" or "Self" end
    for i, scenario in ipairs({"saved", "inflight", "manual", "busy", "winner only",
        "guid", "class", "unrelated", "ambiguous", "unbound", "duplicate"}) do
        LootRollsPlusCharDB.days = {}
        function GetNumGroupMembers() return 2 end
        loadAddon(true)
        local key = 115032 + i
        wallTime, historyTime = wallTime + 1, historyTime + 1
        local mage = {playerName = "Other", playerClass = "MAGE", playerGUID = "Player-Mage", state = 0, roll = 98}
        local drop = {lootListKey = key, itemHyperlink = cloth, startTime = historyTime, rollInfos = {mage}}
        drops[key], inspectedUnit = drop, nil
        if scenario == "manual" or scenario == "busy" then drop.winner = mage end
        fire("LOOT_HISTORY_UPDATE_DROP", 20, key)
        local row = nextVisibleRow(LootRollsPlusFrame)
        local entry = row.entry
        if scenario == "manual" then
            row:GetScript("OnClick")(row)
        else
            timerNow = timerNow + 0.5
            flushTimers()
        end
        assert(inspectedUnit == "party1")
        local early = scenario == "saved" or scenario == "manual" or scenario == "winner only"
        if early then fire("INSPECT_READY", "Player-Mage") end
        if scenario == "busy" then row:GetScript("OnClick")(row) end
        if scenario == "winner only" then drop.rollInfos = {} end
        local winner = {playerName = "Other Mage", playerClass = "MAGE", playerGUID = "Player-Mage", state = 0, roll = 98}
        if scenario == "guid" then winner.playerGUID = "Player-Replacement" end
        if scenario == "class" then winner.playerClass = "PRIEST" end
        if scenario == "unrelated" then winner.playerName = "Another Mage" end
        if scenario == "ambiguous" or scenario == "duplicate" then
            drop.rollInfos[2] = {playerName = "Other Mage", playerClass = "MAGE", state = 3,
                playerGUID = scenario == "duplicate" and mage.playerGUID or "Player-Second"}
        end
        if scenario == "unbound" then winner.playerGUID = nil end
        drop.winner = winner
        fire("LOOT_HISTORY_UPDATE_DROP", 20, key)
        if not early then fire("INSPECT_READY", "Player-Mage") end
        function GetNumGroupMembers() return 1 end
        if scenario == "manual" or scenario == "busy" then
            timerNow = timerNow + 0.5
            flushTimers()
            assert(LootRollsPlusEquippedTooltip:IsVisible() and LootRollsPlusEquippedTooltip.tooltipLink == memberItem,
                "an open comparison should follow a confirmed surname: " .. scenario)
        else
            row:GetScript("OnClick")(row)
        end
        local saved = entry.inspections and entry.inspections[winner.playerName]
        if scenario == "manual" then
            assert(saved and not saved.atDrop and not saved.guid and saved.links[1] == memberItem)
        elseif early or scenario == "inflight" or scenario == "busy" then
            assert(saved and saved.atDrop and saved.guid == "Player-Mage" and saved.links[1] == memberItem,
                "a verified longer winner name must retain near-roll equipment: " .. scenario)
            assert(not entry.inspections.Other and LootRollsPlusEquippedTooltip.tooltipLink == memberItem)
        else
            assert(not saved and not LootRollsPlusEquippedTooltip.tooltipLink, scenario)
        end
    end
    UnitName = oldName
end
do
    local oldCombat = InCombatLockdown
    function InCombatLockdown() return false end
    for index, scenario in ipairs({"finalOnly", "lateGUID", "unbound", "previousGroup", "old", "switched", "inflight"}) do
        LootRollsPlusCharDB.recentGroup = nil
        LootRollsPlusCharDB.days = {}
        C_LootHistory.GetSortedDropsForEncounter = function() return {} end
        function GetNumGroupMembers() return 2 end
        loadAddon(true)
        local key = 74010 + index
        wallTime, historyTime = wallTime + 1, historyTime + 1
        local mage = {playerName = "Other Mage", playerClass = "MAGE", state = 0, roll = 70}
        local self = {playerName = "Self", playerClass = "PALADIN", playerGUID = "Player-Test", state = 0, roll = 98}
        local drop = {lootListKey = key, itemHyperlink = cloth, startTime = historyTime, rollInfos = {mage, self}}
        drops[key], inspectedUnit = drop, nil
        if scenario == "lateGUID" then fire("LOOT_HISTORY_UPDATE_DROP", 20, key) end
        if scenario == "previousGroup" then latestNS.groups:Join(1, "Party-New", {1}, historyTime) end
        if scenario == "old" then historyTime = historyTime + 181 end
        if scenario ~= "unbound" then mage.playerGUID = "Player-Mage" end
        drop.winner = self
        fire("LOOT_HISTORY_UPDATE_DROP", 20, key)
        local entry = nextVisibleRow(LootRollsPlusFrame).entry
        for i = 1, 4 do
            if (i == 2 and scenario == "switched") or (i == 3 and scenario == "inflight") then
                if scenario == "inflight" then assert(inspectedUnit == "party1") end
                latestNS.groups:Join(1, "Party-New", {1}, historyTime)
                inspectedUnit = nil
            end
            timerNow = timerNow + 0.5
            flushTimers()
            if i == 1 and scenario == "finalOnly" then assert(entry.inspections.Self.atDrop and not inspectedUnit) end
        end
        fire("INSPECT_READY", "Player-Mage")
        local saved = entry.inspections and entry.inspections["Other Mage"]
        if scenario == "finalOnly" or scenario == "lateGUID" then
            assert(saved and saved.atDrop and saved.links[1] == memberItem, "missing final Need gear: " .. scenario)
        else
            assert(not saved and not inspectedUnit, "ineligible final vote inspected: " .. scenario)
        end
    end
    LootRollsPlusCharDB.recentGroup = nil
    for index, scenario in ipairs({"queuedNeed", "pendingNeed", "pendingWinner", "needWins", "queuedPass", "pendingPass"}) do
        local allPassed = scenario == "queuedPass" or scenario == "pendingPass"
        LootRollsPlusCharDB.days = {}
        C_LootHistory.GetSortedDropsForEncounter = function() return {} end
        function GetNumGroupMembers() return 2 end
        loadAddon(true)
        local key = 70500 + index
        wallTime, historyTime = wallTime + 1, historyTime + 1
        local mage = {playerName = "Other Mage", playerClass = "MAGE", playerGUID = "Player-Mage",
            state = scenario == "pendingWinner" and 3 or 0}
        if allPassed then mage.playerGUID = nil end
        local self = {playerName = "Self", playerClass = "PALADIN", playerGUID = "Player-Test", state = 3}
        local drop = {lootListKey = key, itemHyperlink = cloth, startTime = historyTime, rollInfos = {mage, self},
            winner = scenario == "pendingWinner" and mage or nil}
        drops[key] = drop
        inspectedUnit = nil
        fire("LOOT_HISTORY_UPDATE_DROP", 20, key)
        local entry = nextVisibleRow(LootRollsPlusFrame).entry
        if scenario ~= "queuedNeed" and scenario ~= "queuedPass" then
            timerNow = timerNow + 0.5
            flushTimers()
            assert(inspectedUnit == "party1", "the original roll qualifies for inspection")
        end
        if scenario == "pendingWinner" then
            drop.winner = self
        elseif scenario == "needWins" then
            drop.winner = mage
        elseif allPassed then
            drop.allPassed, drop.rollInfos = true, nil
        else
            mage.state = 3
        end
        fire("LOOT_HISTORY_UPDATE_DROP", 20, key)
        if allPassed then
            assert(entry.allpassed and entry.rolls[1].type == "need", "the last readable vote predates the result")
            timerNow = timerNow + 0.5
            flushTimers()
            if scenario == "queuedPass" then
                assert(not inspectedUnit, "an all-pass result must cancel a queued Need inspection")
            end
        elseif scenario == "queuedNeed" then
            timerNow = timerNow + 0.5
            flushTimers()
            assert(not inspectedUnit, "a corrected Greed vote must not trigger the queued Need inspection")
            mage.state = 0
            fire("LOOT_HISTORY_UPDATE_DROP", 20, key)
            timerNow = timerNow + 0.5
            flushTimers()
            assert(inspectedUnit == "party1", "a subsequently confirmed Need vote gets a fresh inspection")
        end
        fire("INSPECT_READY", "Player-Mage")
        local snapshot = entry.inspections and entry.inspections["Other Mage"]
        if scenario == "needWins" or scenario == "queuedNeed" then
            assert(snapshot and snapshot.links[1] == memberItem, "the current Need voter or winner keeps their snapshot")
        else
            assert(not snapshot, "a corrected result must not save an ineligible inspection")
        end
    end
    InCombatLockdown = oldCombat
end
do
    local oldCombat, previousIsSecret = InCombatLockdown, issecretvalue
    local hiddenGUID = {}
    function InCombatLockdown() return false end
    function issecretvalue(value) return value == hiddenGUID or (previousIsSecret and previousIsSecret(value)) end
    for index, scenario in ipairs({"queued", "pending"}) do
        LootRollsPlusCharDB.days = {}
        C_LootHistory.GetSortedDropsForEncounter = function() return {} end
        function GetNumGroupMembers() return 2 end
        loadAddon(true)
        local key = 72505 + index
        wallTime, historyTime = wallTime + 1, historyTime + 1
        local mage = {playerName = "Other Mage", playerClass = "MAGE", playerGUID = "Player-Mage", state = 3, roll = 98}
        drops[key] = {lootListKey = key, itemHyperlink = cloth, startTime = historyTime, rollInfos = {mage}, winner = mage}
        inspectedUnit = nil
        fire("LOOT_HISTORY_UPDATE_DROP", 20, key)
        local entry = nextVisibleRow(LootRollsPlusFrame).entry
        if scenario == "pending" then
            timerNow = timerNow + 0.5
            flushTimers()
            assert(inspectedUnit == "party1")
            inspectedUnit = nil
        end
        mage.playerGUID = hiddenGUID
        fire("LOOT_HISTORY_UPDATE_DROP", 20, key)
        if scenario == "pending" then
            fire("INSPECT_READY", "Player-Mage")
        else
            timerNow = timerNow + 0.5
            flushTimers()
        end
        assert(not inspectedUnit and not entry.inspections, "masked identity must not produce an inspection")
        mage.playerGUID = "Player-Mage"
        fire("LOOT_HISTORY_UPDATE_DROP", 20, key)
        for _ = 1, 4 do
            timerNow = timerNow + 0.5
            flushTimers()
        end
        assert(inspectedUnit == "party1", "same winner regaining exact GUID should be inspected: " .. scenario)
        fire("INSPECT_READY", "Player-Mage")
        assert(entry.inspections["Other Mage"].links[1] == memberItem)
    end
    InCombatLockdown, issecretvalue = oldCombat, previousIsSecret
end
do
    LootRollsPlusCharDB.days = {}
    C_LootHistory.GetSortedDropsForEncounter = function() return {} end
    function GetNumGroupMembers() return 2 end
    loadAddon(true)
    local key = 1003
    wallTime, historyTime = wallTime + 1, historyTime + 1
    local mage = {playerName = "Other Mage", playerClass = "MAGE", playerGUID = "Player-Mage", state = 0}
    drops[key] = {lootListKey = key, itemHyperlink = cloth, startTime = historyTime, rollInfos = {mage}}
    local combat = true
    function InCombatLockdown() return combat end
    inspectedUnit = nil
    fire("LOOT_HISTORY_UPDATE_DROP", 20, key)
    for _ = 1, 41 do
        timerNow = timerNow + 0.5
        flushTimers()
    end
    assert(not inspectedUnit)
    combat = false
    mage.roll, mage.isWinner = 96, true
    drops[key].winner = mage
    fire("LOOT_HISTORY_UPDATE_DROP", 20, key)
    timerNow = timerNow + 0.5
    flushTimers()
    assert(inspectedUnit == "party1", "a confirmed winner gets one attempt after the earlier Need inspection expired")
    fire("INSPECT_READY", "Player-Mage")
    assert(nextVisibleRow(LootRollsPlusFrame).entry.inspections["Other Mage"].links[1] == memberItem)
end
do
    LootRollsPlusCharDB.days = {}
    C_LootHistory.GetSortedDropsForEncounter = function() return {} end
    loadAddon(true)
    local self = {playerName = "Self", playerClass = "PALADIN", playerGUID = "Player-Test", state = 0, roll = 96}
    local other = {playerName = "Other Mage", playerClass = "MAGE", playerGUID = "Player-Mage", state = 0, roll = 98}
    wallTime, historyTime = wallTime + 1, historyTime + 1
    drops[9905] = {lootListKey = 9905, itemHyperlink = cloth, startTime = historyTime, rollInfos = {self}, winner = self}
    drops[9906] = {lootListKey = 9906, itemHyperlink = cloth, startTime = historyTime, rollInfos = {other}, winner = other}
    local previousCombat = InCombatLockdown
    function InCombatLockdown() return true end
    inspectedUnit = nil
    fire("LOOT_HISTORY_UPDATE_DROP", 20, 9905)
    fire("LOOT_HISTORY_UPDATE_DROP", 20, 9906)
    for _ = 1, 4 do timerNow = timerNow + 0.5; flushTimers() end
    local mine, theirs
    for _, row in ipairs(LootRollsPlusFrame.children) do
        local entry = row.entry
        if entry and entry.lootListKey == 9905 then mine = entry end
        if entry and entry.lootListKey == 9906 then theirs = entry end
    end
    assert(mine and mine.inspections and mine.inspections.Self.links[1] == equipped,
        "combat must not block reading the player's equipment behind a remote request")
    assert(theirs and not theirs.inspections and not inspectedUnit, "combat must still block the remote inspection")
    InCombatLockdown = previousCombat
    timerNow = timerNow + 0.5
    flushTimers()
    assert(inspectedUnit == "party1", "the blocked winner remains queued")
    fire("INSPECT_READY", "Player-Mage")
    assert(theirs.inspections["Other Mage"].links[1] == memberItem)
end
do
    local previousIsSecret, hidden = issecretvalue, {}
    function issecretvalue(value) return value == hidden or previousIsSecret and previousIsSecret(value) end
    for i, scenario in ipairs({"queued", "inFlight", "corrected", "hiddenWinner", "hiddenRoster", "bothHidden"}) do
        local inFlight = scenario ~= "queued"
        local corrected = scenario == "corrected" or scenario == "hiddenWinner" or scenario == "hiddenRoster"
        LootRollsPlusCharDB.days = {}
        C_LootHistory.GetSortedDropsForEncounter = function() return {} end
        loadAddon(true)
        local key = 72510 + i
        wallTime, historyTime = wallTime + 1, historyTime + 1
        local mage = {playerName = "Other Mage", playerClass = "MAGE", state = 0, roll = 98}
        local neighbor = {playerName = "Neighbor", playerClass = "HUNTER", playerGUID = "Player-Neighbor", state = 3}
        drops[key], inspectedUnit = {lootListKey = key, itemHyperlink = cloth, startTime = historyTime,
            rollInfos = {mage, neighbor}, winner = mage}, nil
        local function update() fire("LOOT_HISTORY_UPDATE_DROP", 20, key) end
        update()
        local entry = nextVisibleRow(LootRollsPlusFrame).entry
        if inFlight then timerNow = timerNow + 0.5; flushTimers() end
        neighbor.playerName = hidden
        if corrected then mage.playerGUID = "Player-Replacement" end
        if scenario == "hiddenWinner" or scenario == "bothHidden" then drops[key].winner = hidden end
        if scenario == "hiddenRoster" or scenario == "bothHidden" then drops[key].rollInfos = hidden end
        update()
        mage.playerGUID = nil
        neighbor.playerName = "Neighbor"
        drops[key].winner, drops[key].rollInfos = mage, {mage, neighbor}
        update()
        if not inFlight then timerNow = timerNow + 0.5; flushTimers() end
        assert(inspectedUnit == "party1")
        fire("INSPECT_READY", "Player-Mage")
        if corrected then
            assert(not entry.inspections, "an incomplete update must not conceal a contradicted request: " .. scenario)
        else
            assert(entry.inspections and entry.inspections[mage.playerName].links[1] == memberItem,
                "a temporary mask on a neighbor must not permanently block a name-only inspection")
        end
    end
    for index, scenario in ipairs({"winner", "loser", "manual", "conflict"}) do
        LootRollsPlusCharDB.days = {}
        C_LootHistory.GetSortedDropsForEncounter = function() return {} end
        loadAddon(true)
        local key = 72520 + index
        wallTime, historyTime = wallTime + 1, historyTime + 1
        local mage = {playerName = "Other Mage", playerClass = "MAGE", playerGUID = "Player-Mage", state = 0, roll = 98}
        local drop = {lootListKey = key, itemHyperlink = cloth, startTime = historyTime, rollInfos = {mage}}
        if scenario ~= "loser" then drop.winner = mage end
        drops[key], inspectedUnit = drop, nil
        local function update() fire("LOOT_HISTORY_UPDATE_DROP", 20, key) end
        update()
        local row = nextVisibleRow(LootRollsPlusFrame)
        local entry = row.entry
        if scenario == "manual" then
            row:GetScript("OnClick")(row)
        else
            timerNow = timerNow + 0.5
            flushTimers()
        end
        assert(inspectedUnit == "party1")
        fire("INSPECT_READY", "Player-Mage")
        local snapshot = entry.inspections[mage.playerName]
        assert(snapshot.links[1] == memberItem and (snapshot.atDrop == true) == (scenario ~= "manual"))
        if scenario == "loser" then
            drop.winner = {playerName = "Self", playerClass = "PALADIN", playerGUID = "Player-Test", state = 0, roll = 99}
            drop.rollInfos[2] = drop.winner
            update()
        end
        mage.playerGUID = nil
        update()
        assert(entry.inspections[mage.playerName] == snapshot, "missing identity should preserve valid gear")
        mage.playerGUID = hidden
        update()
        assert(entry.inspections[mage.playerName] == snapshot, "a masked GUID cannot contradict a snapshot")
        mage.playerGUID = "Player-Mage"
        drop.rollInfos[#drop.rollInfos + 1] = {playerName = mage.playerName, playerClass = "MAGE", playerGUID = "Player-Other", state = 3}
        update()
        assert(entry.inspections[mage.playerName] == snapshot, "duplicate names do not prove an identity change")
        table.remove(drop.rollInfos)
        update()
        assert(entry.inspections[mage.playerName] == snapshot)
        if scenario == "conflict" then
            drop.winner = {playerName = mage.playerName, playerClass = "MAGE", playerGUID = "Player-Other",
                state = 0, roll = 99}
        else
            mage.playerGUID = "Player-Replacement"
        end
        update()
        if scenario == "conflict" then
            assert(entry.inspections[mage.playerName] == snapshot and entry.rolls[1].isWinner == false)
        else
            assert(not (entry.inspections and entry.inspections[mage.playerName]),
                "a confirmed GUID correction must retire the previous player's gear: " .. scenario)
        end
        if scenario == "winner" or scenario == "conflict" then
            loadAddon(true)
            row = nextVisibleRow(LootRollsPlusFrame)
            row:GetScript("OnClick")(row)
            assert(LootRollsPlusDetails:IsShown() and not LootRollsPlusEquippedTooltip.tooltipLink,
                "reloading without loot history must not restore a contradicted snapshot")
        end
    end
    issecretvalue = previousIsSecret
end
for i, scenario in ipairs({"missing", "loser", "class", "clear"}) do
    LootRollsPlusCharDB.days = {}
    C_LootHistory.GetSortedDropsForEncounter = function() return {} end
    loadAddon(true)
    wallTime, historyTime = wallTime + 1, historyTime + 1
    local mage = {playerName = "Other Mage", playerClass = "MAGE", state = 0, roll = 98}
    local key = 72524 + i
    local drop = {lootListKey = key, itemHyperlink = cloth, startTime = historyTime, rollInfos = {mage}}
    if scenario ~= "loser" then drop.winner = mage end
    drops[key], inspectedUnit = drop, nil
    local function update() fire("LOOT_HISTORY_UPDATE_DROP", 20, key) end
    update()
    timerNow = timerNow + 0.5
    flushTimers()
    assert(inspectedUnit == "party1")
    local entry = nextVisibleRow(LootRollsPlusFrame).entry
    if scenario == "loser" then
        drop.winner = {playerName = "Absent", playerClass = "PRIEST", playerGUID = "Player-Absent", state = 0, roll = 99}
        drop.rollInfos[2] = drop.winner
    end
    mage.playerGUID = "Player-Replacement"
    update()
    if scenario == "clear" then
        fire("LOOT_HISTORY_CLEAR_HISTORY")
    else
        if scenario == "class" then mage.playerClass = "WARRIOR" end
        mage.playerGUID = nil
        update()
    end
    inspectedUnit = nil
    fire("INSPECT_READY", "Player-Mage")
    assert(not entry.inspections, "a missing GUID must not revive a contradicted inspection: " .. scenario)
    for _ = 1, 4 do timerNow = timerNow + 0.5; flushTimers() end
    assert(not inspectedUnit, "a contradicted inspection must not restart by name")
    if scenario == "missing" then
        mage.playerGUID = "Player-Mage"
        update()
        timerNow = timerNow + 0.5
        flushTimers()
        assert(inspectedUnit == "party1", "a confirmed participant may be inspected again")
    end
end
do
    LootRollsPlusCharDB.days = {}
    C_LootHistory.GetSortedDropsForEncounter = function() return {} end
    loadAddon(true)
    local key = 1006
    wallTime, historyTime = wallTime + 1, historyTime + 1
    local winner = {playerName = "Other Mage", playerClass = "MAGE", playerGUID = "Player-Mage", state = 0, roll = 98}
    drops[key] = {lootListKey = key, itemHyperlink = cloth, startTime = historyTime, rollInfos = {winner}, winner = winner}
    local previousCanInspect = CanInspect
    function CanInspect() return false end
    inspectedUnit = nil
    fire("LOOT_HISTORY_UPDATE_DROP", 20, key)
    timerNow = timerNow + 0.5
    flushTimers()
    assert(not inspectedUnit)
    CanInspect = previousCanInspect
    timerNow = timerNow + 0.5
    flushTimers()
    assert(inspectedUnit == "party1", "a recent winner should be inspected when back in range")
    InspectFrame = {IsShown = function() return true end}
    fire("INSPECT_READY", "Player-Mage")
    InspectFrame = nil
    inspectedUnit = nil
    for _ = 1, 4 do timerNow = timerNow + 0.5; flushTimers() end
    assert(inspectedUnit == "party1", "a recent winner should retry after the Blizzard Inspect frame closes")
    fire("INSPECT_READY", "Player-Mage")
    assert(nextVisibleRow(LootRollsPlusFrame).entry.inspections["Other Mage"].links[1] == memberItem)
end
do
    LootRollsPlusCharDB.days = {}
    C_LootHistory.GetSortedDropsForEncounter = function() return {} end
    loadAddon(true)
    wallTime, historyTime = wallTime + 1, historyTime + 1
    local winner = {playerName = "Other Mage", playerClass = "MAGE", playerGUID = "Player-Mage", state = 0, roll = 98}
    local needs = {{playerName = "Self", playerClass = "PALADIN", playerGUID = "Player-Test", state = 0}}
    for i = 2, 39 do
        needs[i] = {playerName = "Raider " .. i, playerClass = "MAGE", playerGUID = "Raid-" .. i, state = 0}
    end
    drops[9910] = {lootListKey = 9910, itemHyperlink = cloth, startTime = historyTime, rollInfos = {winner}, winner = winner}
    drops[9911] = {lootListKey = 9911, itemHyperlink = cloth, startTime = historyTime, rollInfos = needs}
    local previousCanInspect = CanInspect
    function CanInspect() return false end
    inspectedUnit = nil
    fire("LOOT_HISTORY_UPDATE_DROP", 20, 9910)
    fire("LOOT_HISTORY_UPDATE_DROP", 20, 9911)
    for _ = 1, 2 do timerNow = timerNow + 0.5; flushTimers() end
    assert(not inspectedUnit)
    CanInspect = previousCanInspect
    timerNow = timerNow + 0.5
    flushTimers()
    assert(inspectedUnit == "party1", "a winner retry must not expire behind a raid of Need requests")
    fire("INSPECT_READY", "Player-Mage")
    local entries = LootRollsPlusCharDB.days[date("%Y-%m-%d", wallTime)]
    assert(entries[1].inspections["Other Mage"] and entries[2].inspections.Self,
        "blocked winners should still let the next Need inspection run")

    -- An inspection may already be in flight when the queue fills up.
    LootRollsPlusCharDB.days = {}
    loadAddon(true)
    inspectedUnit = nil
    fire("LOOT_HISTORY_UPDATE_DROP", 20, 9910)
    timerNow = timerNow + 0.5
    flushTimers()
    assert(inspectedUnit == "party1")
    inspectedUnit = nil
    needs[40] = {playerName = "Raider 40", playerClass = "MAGE", playerGUID = "Raid-40", state = 0}
    fire("LOOT_HISTORY_UPDATE_DROP", 20, 9911)
    InspectFrame = {IsShown = function() return true end}
    fire("INSPECT_READY", "Player-Mage")
    InspectFrame = nil
    for _ = 1, 4 do timerNow = timerNow + 0.5; flushTimers() end
    assert(inspectedUnit == "party1", "a full queue should reserve the retry after an interrupted inspection")
    fire("INSPECT_READY", "Player-Mage")

    for _, phase in ipairs({"need", "winner", "corrected GUID"}) do
        LootRollsPlusCharDB.days = {}
        loadAddon(true)
        inspectedUnit = nil
        local notify, calls = NotifyInspect, 0
        function NotifyInspect(unit) calls = calls + 1; notify(unit) end
        drops[9910].winner = phase == "winner" and winner or nil
        for _, class in ipairs({"WARRIOR", "MAGE", "WARRIOR", "MAGE"}) do
            if phase == "corrected GUID" then
                winner.playerGUID = class == "MAGE" and "Player-Mage" or "Player-Other"
            else
                winner.playerClass = class
            end
            fire("LOOT_HISTORY_UPDATE_DROP", 20, 9910)
        end
        timerNow = timerNow + 0.5
        flushTimers()
        assert(inspectedUnit == "party1", "corrected identity must replace queued work: " .. phase)
        fire("INSPECT_READY", "Player-Mage")
        for _ = 1, 6 do timerNow = timerNow + 0.5; flushTimers() end
        NotifyInspect = notify
        assert(calls == 1, "repeated identity corrections must not duplicate inspection")
    end
end
do
    local notify, inventoryLink = NotifyInspect, GetInventoryItemLink
    local function tick(count)
        for _ = 1, count do timerNow = timerNow + 0.5; flushTimers() end
    end
    for index, scenario in ipairs({"noData", "timeout", "exhausted"}) do
        LootRollsPlusCharDB.days = {}
        C_LootHistory.GetSortedDropsForEncounter = function() return {} end
        loadAddon(true)
        local key = 1116 + index
        wallTime, historyTime = wallTime + 1, historyTime + 1
        local winner = {playerName = "Other Mage", playerClass = "MAGE", playerGUID = "Player-Mage", state = 0, roll = 98}
        drops[key] = {lootListKey = key, itemHyperlink = cloth, startTime = historyTime, rollInfos = {winner}, winner = winner}
        local requests = 0
        function NotifyInspect(unit)
            assert(unit == "party1")
            requests = requests + 1
        end
        fire("LOOT_HISTORY_UPDATE_DROP", 20, key)
        tick(1)
        assert(requests == 1, "a confirmed winner must get its initial inspection")
        local entry = nextVisibleRow(LootRollsPlusFrame).entry
        if scenario ~= "timeout" then
            function GetInventoryItemLink() return nil end
            fire("INSPECT_READY", "Player-Mage")
        end
        tick(12)
        assert(requests == 2, "a confirmed winner should retry incomplete inspection: " .. scenario)
        if scenario ~= "exhausted" then GetInventoryItemLink = inventoryLink end
        fire("INSPECT_READY", "Player-Mage")
        if scenario == "exhausted" then
            tick(20)
            assert(requests == 2 and not entry.inspections, "incomplete gear must not trigger repeated inspection")
        else
            assert(entry.inspections["Other Mage"].links[1] == memberItem, "retry must save the recovered gear")
        end
        NotifyInspect, GetInventoryItemLink = notify, inventoryLink
    end
end
for _, scenario in ipairs({"Self", "Self New", "corrected", "lost", "other", "active"}) do
    local late = scenario ~= "Self" and scenario ~= "Self New"
    local nativeName = late and "Self" or scenario
    local oldLink = GetInventoryItemLink
    LootRollsPlusCharDB.days = {}
    C_LootHistory.GetSortedDropsForEncounter = function() return {} end
    function GetLootRollItemLink() return cloth end
    function GetActiveLootRollIDs() return {1900} end
    function GetNumGroupMembers() return 1 end
    loadAddon(true)
    local key = 1002
    wallTime, historyTime = wallTime + 1, historyTime + 1
    fire("START_LOOT_ROLL", 1900, 30000)
    fire("CHAT_MSG_LOOT", "You have selected Need for: " .. cloth)
    local provisional = nextVisibleRow(LootRollsPlusFrame).entry
    timerNow = timerNow + 0.5
    flushTimers()
    local earlier = provisional.inspections and provisional.inspections.Self
    assert(earlier and earlier.links[1] == equipped)
    local laterItem = "|cff1eff00|Hitem:9125::::::::|h[New equipment]|h|r"
    function GetInventoryItemLink() return laterItem end
    local self = { playerName = nativeName, playerClass = "PALADIN", playerGUID = "Player-Test", state = 0, roll = 97 }
    drops[key] = { lootListKey = key, itemHyperlink = cloth, startTime = historyTime, rollInfos = {} }
    local function update() fire("LOOT_HISTORY_UPDATE_DROP", 20, key) end
    if late then
        if scenario ~= "active" then fire("CHAT_MSG_LOOT", LOOT_ROLL_YOU_WON:format(cloth)) end
        wallTime, historyTime, timerNow = wallTime + 4, historyTime + 4, timerNow + 4
        flushTimers()
        if scenario == "corrected" or scenario == "active" then self.playerGUID = "Player-Other" end
        drops[key].rollInfos = {self}
        if scenario ~= "active" then drops[key].winner = self end
        C_LootHistory.GetSortedDropsForEncounter = function() end
        update()
        assert(#LootRollsPlusCharDB.days[date("%Y-%m-%d", wallTime)] == 2)
        self.playerGUID = ({corrected = "Player-Test", active = "Player-Test", other = "Player-Other"})[scenario]
        drops[key].winner = self
        C_LootHistory.GetSortedDropsForEncounter = function() return {drops[key]} end
        update()
        C_LootHistory.GetSortedDropsForEncounter = function() return {} end
    else
        update()
        local pending = nextVisibleRow(LootRollsPlusFrame).entry
        assert(pending ~= provisional and not pending.inspections,
            "pending transfer must stay out of saved history until the native identity is known")
        drops[key].rollInfos, drops[key].winner = {self}, self
        update()
        timerNow = timerNow + 0.5
        flushTimers()
        assert(nextVisibleRow(LootRollsPlusFrame).entry == pending)
    end
    local rows = LootRollsPlusCharDB.days[date("%Y-%m-%d", wallTime)]
    assert(#rows == 1 and rows[1] ~= provisional)
    local saved = rows[1].inspections and rows[1].inspections[nativeName]
    if scenario == "lost" or scenario == "other" then
        assert(not saved, "stale identity cannot authorize a transfer: " .. scenario)
    else
        assert(saved == earlier, "the native record must keep earlier matching equipment: " .. scenario)
    end
    GetInventoryItemLink = oldLink
end
for _, nativeName in ipairs({"Other Mage", "Other"}) do
    LootRollsPlusCharDB.days = {}
    LOOT_ROLL_NEED = "%s need %s"
    function GetNumGroupMembers() return 2 end
    function GetActiveLootRollIDs() return {1901} end
    function GetInventoryItemLink() return memberItem end
    loadAddon(true)
    local key = 1004
    wallTime, historyTime = wallTime + 1, historyTime + 1
    fire("START_LOOT_ROLL", 1901, 30000)
    fire("CHAT_MSG_LOOT", "Other Mage need " .. cloth)
    local provisional = nextVisibleRow(LootRollsPlusFrame).entry
    inspectedUnit = nil
    timerNow = timerNow + 0.5
    flushTimers()
    assert(inspectedUnit == "party1" and not provisional.inspections)
    local mage = {playerName = nativeName, playerClass = "MAGE", playerGUID = "Player-Mage", state = 0, roll = 88}
    drops[key] = {lootListKey = key, itemHyperlink = cloth, startTime = historyTime, rollInfos = {mage}, winner = mage}
    fire("LOOT_HISTORY_UPDATE_DROP", 20, key)
    local replacement = nextVisibleRow(LootRollsPlusFrame).entry
    assert(replacement ~= provisional)
    fire("INSPECT_READY", "Player-Mage")
    assert(not provisional.inspections and replacement.inspections[nativeName].links[1] == memberItem,
        "an in-flight inspection must finish on the verified native replacement")
end
do
    local ring = "|cnIQ2:|Hitem:2011::::::::|h[Dropped ring]|h|r"
    local first = "|cnIQ2:|Hitem:2012::::::::|h[Earlier ring]|h|r"
    local second = "|cnIQ2:|Hitem:2013::::::::|h[Second ring]|h|r"
    local changedRing = "|cnIQ2:|Hitem:2014::::::::|h[Changed ring]|h|r"
    local normalInstant, normalSlot = C_Item.GetItemInfoInstant, GetInventorySlotInfo
    local normalLink, inventoryID = GetInventoryItemLink, GetInventoryItemID
    local groupCount, remaining = GetNumGroupMembers, GetLootRollTimeLeft
    local rollLink, rollIDs = GetLootRollItemLink, GetActiveLootRollIDs
    C_LootHistory.GetSortedDropsForEncounter = function() return {} end
    C_Item.GetItemInfoInstant = function(link)
        if link == ring then return 2011, "Armor", "Miscellaneous", "INVTYPE_FINGER", 84, 4, 0 end
        return normalInstant(link)
    end
    function GetLootRollItemLink() return ring end
    function GetActiveLootRollIDs() return {4990} end
    function GetNumGroupMembers() return 1 end
    GetLootRollTimeLeft, GetInventoryItemID = nil, nil
    function GetInventorySlotInfo(name)
        if name == "Finger0Slot" then return 11 end
        if name == "Finger1Slot" then return 12 end
        return normalSlot(name)
    end
    for _, scenario in ipairs({{}, {changed = true}, {sameSecond = true}, {changed = true, sameSecond = true}}) do
        LootRollsPlusCharDB.days = {}
        local currentFirst, currentSecond = first, nil
        function GetInventoryItemLink(_, slot)
            if slot == 11 then return currentFirst end
            if slot == 12 then return currentSecond end
        end
        loadAddon(true)
        wallTime, historyTime = wallTime + 1, historyTime + 1
        fire("START_LOOT_ROLL", 4990, 30000)
        fire("CHAT_MSG_LOOT", "You have selected Need for: " .. ring)
        local provisional = nextVisibleRow(LootRollsPlusFrame).entry
        timerNow = timerNow + 0.5
        flushTimers()
        local partial = provisional.inspections.Self
        assert(partial.links[1] == first and not partial.links[2])

        if not scenario.sameSecond then wallTime = wallTime + 1 end
        currentFirst, currentSecond = scenario.changed and changedRing or first, second
        local self = { playerName = "Self", playerClass = "PALADIN", state = 0, roll = 97 }
        drops[4991] = { lootListKey = 4991, itemHyperlink = ring, startTime = historyTime, rollInfos = {self}, winner = self }
        fire("LOOT_HISTORY_UPDATE_DROP", 20, 4991)
        timerNow = timerNow + 0.5
        flushTimers()
        local replacement = nextVisibleRow(LootRollsPlusFrame).entry
        assert(replacement ~= provisional and replacement.inspections.Self.links[2] == second)

        self.playerGUID = "Player-Test"
        fire("LOOT_HISTORY_UPDATE_DROP", 20, 4991)
        local saved = replacement.inspections.Self
        assert(saved.links[1] == first and saved.links[2] == (not scenario.changed and second or nil),
            "a late transfer must retain a compatible completion but keep the earlier snapshot when gear changed")
    end

    local needText, wonText = LOOT_ROLL_NEED, LOOT_ROLL_WON
    LOOT_ROLL_NEED, LOOT_ROLL_WON = "%s need %s", "%s won %s"
    function GetNumGroupMembers() return 2 end
    local showSecond = false
    function GetInventoryItemLink(_, slot)
        if slot == 11 then return first end
        if slot == 12 and showSecond then return second end
    end
    LootRollsPlusCharDB.days = {}
    loadAddon(true)
    wallTime, historyTime = wallTime + 1, historyTime + 1
    fire("START_LOOT_ROLL", 4990, 30000)
    fire("CHAT_MSG_LOOT", "Other Mage need " .. ring)
    local provisional = nextVisibleRow(LootRollsPlusFrame).entry
    timerNow = timerNow + 0.5
    flushTimers()
    fire("INSPECT_READY", "Player-Mage")
    assert(provisional.inspections["Other Mage"].links[1] == first and not provisional.inspections["Other Mage"].links[2])
    fire("CHAT_MSG_LOOT", "Other Mage won " .. ring)
    inspectedUnit = nil
    for _ = 1, 5 do timerNow = timerNow + 0.5; flushTimers() end
    assert(inspectedUnit == "party1", "the provisional winner must be re-inspected")

    showSecond = true
    local mage = {playerName = "Other Mage", playerClass = "MAGE", state = 0, roll = 97}
    drops[4992] = {lootListKey = 4992, itemHyperlink = ring, startTime = historyTime, rollInfos = {mage}, winner = mage}
    fire("LOOT_HISTORY_UPDATE_DROP", 20, 4992)
    local replacement = nextVisibleRow(LootRollsPlusFrame).entry
    assert(replacement ~= provisional and not replacement.inspections)
    fire("INSPECT_READY", "Player-Mage")
    assert(not replacement.inspections, "a pending pair needs the corresponding native GUID")
    mage.playerGUID = "Player-Mage"
    fire("LOOT_HISTORY_UPDATE_DROP", 20, 4992)
    assert(replacement.inspections["Other Mage"].links[2] == second, "a late callback can complete a pending pair")
    LOOT_ROLL_NEED, LOOT_ROLL_WON = needText, wonText
    C_Item.GetItemInfoInstant, GetInventorySlotInfo = normalInstant, normalSlot
    GetInventoryItemLink, GetInventoryItemID = normalLink, inventoryID
    GetNumGroupMembers, GetLootRollTimeLeft = groupCount, remaining
    GetLootRollItemLink, GetActiveLootRollIDs = rollLink, rollIDs
end
do
    local timestamp = wallTime
    local entries = {}
    for i = 1, 7 do
        entries[i] = historyEntry(timestamp)
        entries[i].legacy = true
    end
    LootRollsPlusCharDB.days = {[date("%Y-%m-%d", timestamp)] = entries}
    LootRollsPlusDB.windowHeight = 145 -- 22px header, 4px footer, seven 17px rows.
    loadAddon(true)
    local _, _, itemScroll = openHistory()
    assert(itemScroll.scrollChild:GetHeight() == itemScroll:GetHeight(), "seven rows should fit exactly")
    assert(not itemScroll.ScrollBar:IsShown(), "History should not scroll through empty bottom space")
end
do
    for _, scenario in ipairs({"matching", "coldClock", "differentEpoch"}) do
        local when, start = wallTime - (scenario == "differentEpoch" and 50 or 20), historyTime - 20
        local closed = {t = when, startTime = start, encounterID = 20, lootListKey = 39,
            link = cloth, capture = "history", closed = true,
            rolls = {{name = "Other Mage", class = "MAGE", type = "need", value = 94}}}
        local finished = {playerName = "Other Mage", playerClass = "MAGE", state = 0, roll = 94}
        local result = {lootListKey = 39, itemHyperlink = cloth, startTime = start, rollInfos = {finished}}
        LootRollsPlusCharDB.days = {[date("%Y-%m-%d", when)] = {closed}}
        drops[39] = result
        local clock = C_LootHistory.GetLootHistoryTime
        if scenario == "coldClock" then C_LootHistory.GetLootHistoryTime = function() return nil end end
        C_LootHistory.GetSortedDropsForEncounter = function() return {result} end
        loadAddon(true)
        C_LootHistory.GetLootHistoryTime = clock
        assert(closed.closed and not closed.done, "reload must not reopen a closed roll without a final result")
        inspectedUnit = nil
        timerNow = timerNow + 0.5
        flushTimers()
        assert(not inspectedUnit, "rebinding a closed roll must not inspect gear before confirmation")
        result.winner = finished
        fire("LOOT_HISTORY_UPDATE_DROP", 20, 39)
        if scenario == "differentEpoch" then
            assert(closed.closed and not closed.done and not closed.winner,
                "a contradictory clock must not assign unrelated loot to an archived closed roll")
        else
            assert(closed.done and closed.winner == "Other Mage" and closed.winnerValue == 94,
                "an exact closed roll should accept a confirmed native result after reload")
        end
        assert(#LootRollsPlusCharDB.days[date("%Y-%m-%d", when)] == 1, "the late result must not duplicate the saved roll")
    end
end
do
    local old = {
        scan = C_LootHistory.GetSortedDropsForEncounter, inspect = NotifyInspect,
        secret = issecretvalue, count = GetNumGroupMembers, canInspect = CanInspect, combat = InCombatLockdown,
    }
    local hiddenScore = {}
    function issecretvalue(value) return value == hiddenScore or (old.secret and old.secret(value)) end
    function GetNumGroupMembers() return 2 end
    function CanInspect() return true end
    function InCombatLockdown() return false end
    local requests = 0
    function NotifyInspect() requests = requests + 1 end
    for _, scenario in ipairs({"ready", "cold", "oldEpoch", "maskedLink", "maskedLinkOldEpoch",
        "maskedStart", "maskedStartOldEpoch"}) do
        local maskedLink = scenario:find("maskedLink", 1, true) == 1
        local maskedStart = scenario:find("maskedStart", 1, true) == 1
        local offset = (scenario == "oldEpoch" or scenario:find("OldEpoch", 1, true)) and 30 or 0
        local when, start = wallTime - 20 - offset, historyTime - 20
        local day, key = date("%Y-%m-%d", when), 3900 + offset
        local saved = {t = when, startTime = start, encounterID = 20, lootListKey = key,
            link = cloth, capture = "history", done = true, winner = "Other Mage", winnerType = "need",
            rolls = {
                {name = "Other Mage", class = "MAGE", type = "need", value = 96},
                {name = "Second Voter", class = "ROGUE", type = "greed", value = 79},
            }}
        local winner = {playerName = "Other Mage", playerClass = "MAGE", playerGUID = "Player-Mage",
            state = 0, roll = hiddenScore}
        local other = {playerName = "Second Voter", playerClass = "ROGUE", playerGUID = "Player-Rogue", state = 3, roll = 79}
        local result = {lootListKey = key, itemHyperlink = maskedLink and hiddenScore or cloth,
            startTime = maskedStart and hiddenScore or start, rollInfos = {winner, other}, winner = winner}
        LootRollsPlusCharDB.days = {[day] = {saved}}
        drops[key] = result
        C_LootHistory.GetSortedDropsForEncounter = function() return {result} end
        local getLootClock = C_LootHistory.GetLootHistoryTime
        if scenario == "cold" or scenario == "oldEpoch" then
            C_LootHistory.GetLootHistoryTime = function() return nil end
        end
        loadAddon(true)
        if scenario ~= "ready" then
            assert(saved.winnerValue == nil and #LootRollsPlusCharDB.days[day] == 1,
                "missing loot metadata must not admit a duplicate or attach an unverified result")
        end
        C_LootHistory.GetLootHistoryTime = getLootClock
        if scenario == "cold" or maskedLink or maskedStart then
            winner.roll, result.itemHyperlink, result.startTime = 96, cloth, start
            timerNow = timerNow + 0.5
            flushTimers()
            assert(saved.winnerValue == (offset == 0 and 96 or nil),
                "recovered loot metadata must restore only an exact saved roll without another event")
        end
        assert(saved.rolls[1].value == 96, "a masked reload snapshot cannot erase a saved score")
        winner.roll = nil
        fire("LOOT_HISTORY_UPDATE_DROP", 20, key)
        assert(saved.rolls[1].value == 96, "an omitted score does not erase the last saved value")
        winner.roll = 97
        fire("LOOT_HISTORY_UPDATE_DROP", 20, key)
        if offset == 0 then
            assert(saved.done and saved.winnerValue == 97 and saved.winnerClass == "MAGE" and saved.rolls[1].value == 97,
                "an exact completed roll should accept late winner details after reload")
            winner.roll = 0
            fire("LOOT_HISTORY_UPDATE_DROP", 20, key)
            assert(saved.winnerValue == nil and saved.rolls[1].value == nil, "an invalid score clears the old score")
            for _, incomplete in ipairs({{}, {hiddenScore}}) do
                winner.state, winner.roll = 0, 98
                fire("LOOT_HISTORY_UPDATE_DROP", 20, key)
                winner.state, winner.roll = 1, nil
                result.rollInfos = {winner, unpack(incomplete)}
                fire("LOOT_HISTORY_UPDATE_DROP", 20, key)
                assert(#saved.rolls == 2, "an omitted or restricted participant must not shrink a restored roster")
                result.rollInfos = {winner, other}
                fire("LOOT_HISTORY_UPDATE_DROP", 20, key)
                assert(saved.winnerValue == nil and saved.rolls[1].value == nil,
                    "a recovered roster cannot retain a score from a different native Need choice")
            end
            winner.roll = 99
            fire("LOOT_HISTORY_UPDATE_DROP", 20, key)
            winner.state, winner.roll = 3, nil
            fire("LOOT_HISTORY_UPDATE_DROP", 20, key)
            assert(saved.winnerType == "greed" and saved.winnerValue == nil
                and saved.rolls[1].type == "greed" and saved.rolls[1].value == nil,
                "a restored Need score cannot leak into Greed")
        else
            assert(saved.winnerValue == nil and saved.rolls[1].value == 96,
                "a native key and start can collide in another loot-history clock epoch")
        end
        assert(#LootRollsPlusCharDB.days[day] == 1, "late winner details must not duplicate the saved roll")
        timerNow = timerNow + 0.5
        flushTimers()
        assert(requests == 0, "a restored completed roll must not inspect current gear automatically")
        drops[key] = nil
    end
    for _, scenario in ipairs({"same epoch", "different epochs", "other item"}) do
        local start, now, key = historyTime - 20, wallTime - 20, 3990
        local winner = {playerName = "Other Mage", playerClass = "MAGE", playerGUID = "Player-Mage",
            state = 0, roll = 96}
        local function savedRow(when, at)
            return {t = when, startTime = at, encounterID = 20, lootListKey = key,
                link = cloth, capture = "history", done = true, winner = "Other Mage", rolls = {}}
        end
        local first = savedRow(now - 14, scenario == "same epoch" and start - 14 or start)
        local second = savedRow(now, start)
        local day = date("%Y-%m-%d", now)
        LootRollsPlusCharDB.days = {[day] = scenario == "other item" and {second} or {first, second}}
        local result = {lootListKey = key, itemHyperlink = scenario == "other item" and shield or cloth,
            startTime = hiddenScore, rollInfos = {winner}, winner = winner}
        drops[key] = result
        C_LootHistory.GetSortedDropsForEncounter = function() return {result} end
        local readDrop, reads = C_LootHistory.GetSortedInfoForDrop, 0
        C_LootHistory.GetSortedInfoForDrop = function(encounter, seenKey)
            if seenKey == key then reads = reads + 1 end
            return readDrop(encounter, seenKey)
        end
        loadAddon(true)
        result.startTime, result.itemHyperlink = start, cloth
        timerNow = timerNow + 0.5
        flushTimers()
        assert(reads == 0 and not first.winnerValue and not second.winnerValue,
            "ambiguous or unrelated archived candidates must not schedule an exact-start retry")
        C_LootHistory.GetSortedInfoForDrop = readDrop
        drops[key] = nil
    end
    for _, offset in ipairs({1, 3}) do
        local start, now, key = historyTime - 20, wallTime - 20, 3991
        local function savedRow(when)
            return {t = when, startTime = start, encounterID = 20, lootListKey = key,
                link = cloth, capture = "history", done = true, winner = "Other Mage", rolls = {}}
        end
        local exact, neighbor = savedRow(now), savedRow(now + offset)
        local day = date("%Y-%m-%d", now)
        LootRollsPlusCharDB.days = {[day] = {exact, neighbor}}
        local winner = {playerName = "Other Mage", playerClass = "MAGE", playerGUID = "Player-Mage",
            state = 0, roll = 96}
        local result = {lootListKey = key, itemHyperlink = cloth, startTime = start,
            rollInfos = {winner}, winner = winner}
        drops[key] = result
        C_LootHistory.GetSortedDropsForEncounter = function() return {result} end
        loadAddon(true)
        assert(not neighbor.winnerValue and exact.winnerValue == (offset == 3 and 96 or nil),
            "a result can only update the unique archive row in its absolute-time window")
        assert(#LootRollsPlusCharDB.days[day] == 2, "ambiguous archive recovery must not import a third drop")
        drops[key] = nil
    end
    C_LootHistory.GetSortedDropsForEncounter, NotifyInspect = old.scan, old.inspect
    issecretvalue, GetNumGroupMembers = old.secret, old.count
    CanInspect, InCombatLockdown = old.canInspect, old.combat
end
do
    local ring = "|cnIQ2:|Hitem:2001::::::::|h[Dropped ring]|h|r"
    local firstRing = "|cnIQ2:|Hitem:2002::::::::|h[Earlier ring]|h|r"
    local secondRing = "|cnIQ2:|Hitem:2003::::::::|h[Second ring]|h|r"
    local replacementRing = "|cnIQ2:|Hitem:2004::::::::|h[Changed ring]|h|r"
    local normalInstant = C_Item.GetItemInfoInstant
    C_Item.GetItemInfoInstant = function(link)
        if link == ring then return 2001, "Armor", "Miscellaneous", "INVTYPE_FINGER", 84, 4, 0 end
        return normalInstant(link)
    end
    function GetInventorySlotInfo(name)
        if name == "Finger0Slot" then return 11 end
        if name == "Finger1Slot" then return 12 end
    end
    local first, second
    function GetInventoryItemLink(_, slot)
        if slot == 11 then return first end
        if slot == 12 then return second end
    end
    C_LootHistory.GetSortedDropsForEncounter = function() return {} end
    function GetNumGroupMembers() return 2 end
    function InCombatLockdown() return false end
    for _, scenario in ipairs({
        { finalized = false, changed = false },
        { finalized = false, changed = true },
        { finalized = true, changed = false },
        { finalized = true, changed = true },
        { finalized = true, alternate = firstRing:gsub("|cnIQ2:", "|cff00ff00") },
        { finalized = false, alternate = firstRing:gsub("Earlier ring", "Localized ring") },
        { finalized = true, alternate = firstRing:gsub("2002:", "2002:1"), changed = true },
        { finalized = true, remainsPartial = true },
    }) do
        LootRollsPlusCharDB.days = {}
        loadAddon(true)
        first, second = firstRing, nil
        local key = 2051
        local player = {playerName = "Other Mage", playerClass = "MAGE", playerGUID = "Player-Mage", state = 0}
        wallTime, historyTime = wallTime + 1, historyTime + 1
        drops[key] = {lootListKey = key, itemHyperlink = ring, startTime = historyTime, rollInfos = {player}, winner = scenario.finalized and player or nil}
        fire("LOOT_HISTORY_UPDATE_DROP", 20, key)
        timerNow = timerNow + 0.5
        flushTimers()
        fire("INSPECT_READY", "Player-Mage")
        local entry = nextVisibleRow(LootRollsPlusFrame).entry
        local snapshot = assert(entry.inspections and entry.inspections["Other Mage"])
        assert(snapshot.atDrop and snapshot.links[1] == firstRing and not snapshot.links[2])
        first = scenario.alternate or (scenario.changed and replacementRing or firstRing)
        second = not scenario.remainsPartial and secondRing or nil
        inspectedUnit = nil
        if not scenario.finalized then
            player.roll, drops[key].winner = 96, player
            fire("LOOT_HISTORY_UPDATE_DROP", 20, key)
        end
        for _ = 1, 5 do timerNow = timerNow + 0.5; flushTimers() end
        assert(inspectedUnit == "party1", "a winner with a partial snapshot should be inspected again")
        fire("INSPECT_READY", "Player-Mage")
        local saved = entry.inspections["Other Mage"]
        assert(saved.links[1] == (scenario.changed and firstRing or first)
            and saved.links[2] == (not scenario.changed and second or nil),
            "fill a partial snapshot only while the previously known equipment still agrees")
        if scenario.finalized then
            inspectedUnit = nil
            for _ = 1, 5 do timerNow = timerNow + 0.5; flushTimers() end
            assert(not inspectedUnit, "a partial winner snapshot gets at most one incomplete retry")
        end
    end
end
for _, scenario in ipairs({"cold", "cold-price", "cached-price", "warm", "warm-fast", "warm-unpriced"}) do
    local warmTooltip = scenario == "warm" or scenario == "warm-fast" or scenario == "warm-unpriced"
    local priceUnlisted = scenario == "cold-price" or scenario == "cached-price" or scenario == "warm-unpriced"
    local when = wallTime
    local entries = {}
    for id = 20001, 20100 do
        local link = ("|cnIQ2:|Hitem:%d::::::::|h[Cold gear]|h|r"):format(id)
        entries[#entries + 1] = {link = link, t = when, done = true, winner = "Self",
            winnerClass = "PALADIN", winnerType = "need", rolls = {}}
    end
    local pinned = "|cnIQ2:|Hitem:30001::::::::|h[Cold comparison]|h|r"
    entries[#entries + 1] = {link = pinned, t = when, done = true, rolls = {},
        winner = warmTooltip and "Self" or nil, winnerClass = warmTooltip and "PALADIN" or nil,
        winnerType = warmTooltip and "greed" or nil}
    LootRollsPlusDB.windowMode = "always"
    LootRollsPlusCharDB.days = {[date("%Y-%m-%d", when)] = entries}
    C_LootHistory.GetSortedDropsForEncounter = function() return {} end
    C_Item.GetItemInfoInstant = function() return nil end
    local callbacks, pinnedRequests = {}, 0
    Item = {CreateFromItemLink = function(_, link)
        return {ContinueOnItemLoad = function(_, callback)
            callbacks[link] = callback
            if link == pinned then pinnedRequests = pinnedRequests + 1 end
            if link == pinned and scenario == "cached-price" then callback() end
        end}
    end}
    loadAddon(true)
    local _, _, itemScroll = openHistory()
    local row = nextVisibleRow(itemScroll.scrollChild)
    assert(row.entry.link == pinned and not callbacks[pinned])
    if warmTooltip then
        (function()
            local liveCold = "|cnIQ2:|Hitem:30002::::::::|h[Cold live item]|h|r"
            local prompt = CreateFrame("Frame", nil, UIParent)
            prompt.mockLeft, prompt.mockRight, prompt.mockBottom, prompt.mockTop = 400, 650, 240, 320
            LootRollsPlusDB.liveRolls = true
            latestNS.LiveSource:Publish({{id = 3010, anchor = prompt, link = liveCold, rolls = {
                {name = "Self", class = "PALADIN", state = "greed", isSelf = true},
            }}})
            assert(not callbacks[liveCold], "the live item must also respect the full request cap")
        end)()
    end
    local card, gear = LootRollsPlusDroppedTooltip, LootRollsPlusEquippedTooltip
    card.failHyperlink = not warmTooltip
    mastercraftEnabled, mastercraftLoadingOnly = true, nil
    mastercraftLabel, mastercraftValue = "Disenchant", priceUnlisted and "no price" or "~21s"
    if not priceUnlisted then displayedMastercraftItem = cloth end
    row:GetScript("OnClick")(row)
    displayedMastercraftItem = nil
    mastercraftValue = "~21s"
    if warmTooltip then assert(card.tooltipLink == pinned) end
    contains((warmTooltip and gear or card).value, "Loading item")
    assert(not callbacks[pinned], "a comparison must respect the item request cap")
    if scenario == "warm-fast" then
        (function()
            local liveCold = "|cnIQ2:|Hitem:30002::::::::|h[Cold live item]|h|r"
            local complete = callbacks[entries[1].link]
            complete()
            complete()
            flushTimers()
            flushTimers()
            assert(callbacks[pinned], "a completed load must free capacity before its timeout")
            assert(not callbacks[liveCold], "duplicate item callback must not free capacity twice")
            assert(callbacks[entries[1].link] == complete, "keep the completed marker when metadata still cannot be read")
            callbacks[entries[2].link]()
            flushTimers()
            flushTimers()
            assert(callbacks[liveCold], "a second completed load must free capacity for the live panel")
        end)()
    end
    if scenario == "cached-price" then card.failHyperlink = nil end
    timerNow = timerNow + 15
    flushTimers()
    flushTimers()
    assert(callbacks[pinned], "a pinned card must retry once the item request cap frees up")
    if warmTooltip then
        assert(callbacks["|cnIQ2:|Hitem:30002::::::::|h[Cold live item]|h|r"],
            "a live item must retry once the item request cap frees up")
        timerNow = timerNow + 15
        flushTimers()
        flushTimers()
        contains(gear.value, "Item data unavailable")
        assert(pinnedRequests == 1, "a stuck slot request must stop retrying after its timeout")
        C_Item.GetItemInfoInstant = function(link)
            if link == pinned then return 30001, "Armor", "Cloth", "INVTYPE_CHEST", 84, 4, 1 end
        end
        function GetInventorySlotInfo(name) if name == "ChestSlot" then return 5 end end
        function GetInventoryItemLink(unit, slot) if unit == "player" and slot == 5 then return equipped end end
    end
    card.failHyperlink = nil
    callbacks[pinned]()
    flushTimers()
    assert(card.tooltipLink == pinned, "the deferred comparison should show the loaded item")
    local prices = {}
    for _, price in ipairs(card.doubleLines) do prices[price[1]] = price[2] end
    assert(prices.Disenchant == "~21s", "the pinned card must recover prices after the request cap frees up")
    if warmTooltip then assert(gear.tooltipLink == equipped, "late slot metadata must resume the selected inspection") end
end
do
    local key = 3009
    LootRollsPlusCharDB.days = {}
    C_LootHistory.GetSortedDropsForEncounter = function() return {} end
    loadAddon(true)
    historyTime = historyTime + 1
    drops[key] = nil
    fire("LOOT_HISTORY_UPDATE_DROP", 20, key)
    fire("PLAYER_LEAVING_WORLD")
    drops[key] = {lootListKey = key, itemHyperlink = cloth, startTime = historyTime, rollInfos = {}}
    for _ = 1, 8 do timerNow = timerNow + 0.5; flushTimers() end
    local function recorded()
        local count = 0
        for _, entries in pairs(LootRollsPlusCharDB.days) do
            for _, entry in ipairs(entries) do
                if entry.lootListKey == key then count = count + 1 end
            end
        end
        return count
    end
    assert(recorded() == 0, "an old delayed read must not record history outside the world")
    fire("PLAYER_ENTERING_WORLD", false, false)
    fire("LOOT_HISTORY_UPDATE_DROP", 20, key)
    assert(recorded() == 1, "a fresh event after entering the world should record the result once")
end
do
    local oldScan, oldInspect, oldInstant = C_LootHistory.GetSortedDropsForEncounter, NotifyInspect, C_Item.GetItemInfoInstant
    local oldCount, oldCanInspect, oldCombat = GetNumGroupMembers, CanInspect, InCombatLockdown
    local requests = 0
    function GetNumGroupMembers() return 2 end
    function CanInspect() return true end
    function InCombatLockdown() return false end
    function NotifyInspect(unit) assert(unit == "party1"); requests = requests + 1 end
    C_Item.GetItemInfoInstant = function() return 123, "Armor", "Cloth", "INVTYPE_CHEST", 84, 4, 1 end
    C_LootHistory.GetSortedDropsForEncounter = function() return {} end
    local saved = savedResult(cloth, 0, "Other Mage", "MAGE", "greed")
    LootRollsPlusCharDB.days = {[date("%Y-%m-%d", wallTime)] = {saved}}
    loadAddon(true)
    local function clickSaved()
        local row = nextVisibleRow(LootRollsPlusFrame)
        assert(row.entry == saved)
        row:GetScript("OnClick")(row)
    end
    clickSaved()
    assert(requests == 1)
    fire("PLAYER_LEAVING_WORLD")
    timerNow = timerNow + 3
    fire("INSPECT_READY", "Player-Mage")
    assert(not saved.inspections, "a cancelled response must not persist inspected gear between worlds")
    fire("PLAYER_ENTERING_WORLD", false, false)
    clickSaved()
    assert(requests == 2, "a cancelled response received between worlds must free the inspect slot")
    fire("INSPECT_READY", "Player-Mage")
    C_LootHistory.GetSortedDropsForEncounter, NotifyInspect, C_Item.GetItemInfoInstant = oldScan, oldInspect, oldInstant
    GetNumGroupMembers, CanInspect, InCombatLockdown = oldCount, oldCanInspect, oldCombat
end
do
    instanceID = 189
    local previousVisit = {id = 52, startedAt = wallTime - 20, name = "Scarlet Monastery", instanceID = instanceID}
    local archived = {t = wallTime - 10, link = cloth, done = true, allpassed = true, visit = previousVisit}
    LootRollsPlusCharDB.days = {[date("%Y-%m-%d", wallTime)] = {archived}}
    LootRollsPlusCharDB.lastVisitID, LootRollsPlusCharDB.currentVisit = nil, nil
    loadAddon(true)
    assert(LootRollsPlusCharDB.currentVisit.id > archived.visit.id,
        "archived visit IDs must seed the allocator during normal addon load")
end
do
    LootRollsPlusCharDB.days = {}
    LootRollsPlusDB.hidden, LootRollsPlusDB.windowMode = false, "always"
    C_LootHistory.GetSortedDropsForEncounter = function() return {} end
    C_Item.GetItemInfoInstant = function() return 123, "Armor", "Cloth", "INVTYPE_CHEST", 84, 4, 1 end
    function GetNumGroupMembers() return 2 end
    function CanInspect() return true end
    function InCombatLockdown() return false end
    function NotifyInspect(unit) inspectedUnit = unit end
    loadAddon(true)
    inspectedUnit = nil
    local mage = {playerName = "Other Mage", playerClass = "MAGE", playerGUID = "Player-Mage", state = 0}
    local function need(key)
        historyTime = historyTime + 1
        drops[key] = {lootListKey = key, itemHyperlink = cloth, startTime = historyTime, rollInfos = {mage}}
        fire("LOOT_HISTORY_UPDATE_DROP", 20, key)
    end
    for key = 4001, 4040 do need(key) end
    StaticPopupDialogs.LOOTROLLSPLUS_CLEAR.OnAccept()
    need(4041)
    timerNow = timerNow + 0.5
    flushTimers()
    assert(inspectedUnit == "party1", "discarded history must free the queue for the next drop")
end

do
    local key = date("%Y-%m-%d", wallTime)
    local saved = {link = cloth, t = wallTime - 1, winner = "Other Mage", done = true, legacy = true,
        rolls = {{name = "Other Mage", type = "greed"}, {name = "Self Surname", type = "need"}}}
    LootRollsPlusCharDB.days = {[key] = {saved}}
    LootRollsInspectorCharDB = nil
    DungeonQuestAtlasCharDB = {runLog = {{started = wallTime - 4, last = wallTime,
        loot = {{who = "Other Mage", link = cloth}}, party = {["Other Mage"] = "MAGE"}}}}
    local nameUtil, constants, nameMethod = NameUtil, Constants, UnitNameUnmodified
    NameUtil = {GetUnmodifiedUnitFullName = function() return nil end}
    Constants = {CharacterNameSeparatorConsts = {CHARACTERNAME_SURNAME_SEPARATOR = " "}}
    function UnitNameUnmodified(unit) if unit == "player" then return "Self", "Surname" end end
    loadAddon(true)
    assert(saved.rolls[2].class == "PALADIN", "imported self class recovery must use the Forever surname fallback")
    NameUtil, Constants, UnitNameUnmodified = nameUtil, constants, nameMethod
end

do
    local originalInventoryLink = GetInventoryItemLink
    local originalItemInfo = C_Item.GetItemInfoInstant
    C_Item.GetItemInfoInstant = function(link)
        return tonumber(link:match("|Hitem:(%d+)")), "Armor", "Cloth", "INVTYPE_CHEST", 84, 4, 1
    end
    function GetInventoryItemLink(unit)
        if unit == "player" then return equipped end
    end
    local function archivedGear(guid)
        return {Self = {atDrop = true, class = "PALADIN", guid = guid,
            at = wallTime, links = {equipped}, count = 1}}
    end
    for _, case in ipairs({"main", "history", "historySaved"}) do
        local fromHistory = case ~= "main"
        LootRollsPlusCharDB.days = {[date("%Y-%m-%d", wallTime)] = {savedResult(cloth, -1, "First", "MAGE", "greed")}}
        C_LootHistory.GetSortedDropsForEncounter = function() return {} end
        loadAddon(true)
        local host = LootRollsPlusFrame
        if fromHistory then
            local _, _, list = openHistory()
            host = list.scrollChild
        end
        local row = nextVisibleRow(host)
        local function pointer(script)
            local handler = row:GetScript(script)
            if handler then handler(row, "LeftButton") end
        end
        shift, insertedLink = true, nil
        pointer("OnMouseDown")
        wallTime, historyTime = wallTime + 1, historyTime + 1
        local first = {playerName = "Other Mage", playerClass = "MAGE", playerGUID = "Player-Mage", state = 0, roll = 98}
        local key = case == "historySaved" and 4303 or (fromHistory and 4301 or 4302)
        local drop = {lootListKey = key, itemHyperlink = shield, startTime = historyTime, rollInfos = {first}}
        drops[key] = drop
        fire("LOOT_HISTORY_UPDATE_DROP", 20, key)
        assert(nextVisibleRow(host) == row and row.entry.link == shield)
        pointer("OnClick")
        assert(not insertedLink, "a recycled loot row must not link the new item under a held press")
        pointer("OnClick")
        assert(insertedLink == shield, "a new click can link the current entry")
        shift = nil
        first.playerGUID = "Player-Replacement"
        dispatch("LOOT_HISTORY_UPDATE_DROP", 20, key)
        assert(row.displayedPlayer == "Other Mage")
        pointer("OnMouseDown")
        pointer("OnClick")
        assert(not LootRollsPlusDetails:IsShown(), "a click before redraw must not use a replacement GUID with the same name")
        first.playerGUID = "Player-Mage"
        fire("LOOT_HISTORY_UPDATE_DROP", 20, key)
        pointer("OnMouseDown")
        local other = {playerName = "Self", playerClass = "PALADIN", playerGUID = "Player-Test", state = 0, roll = 99}
        if fromHistory then other.playerGUID = nil end
        drop.rollInfos, drop.winner = {first, other}, other
        dispatch("LOOT_HISTORY_UPDATE_DROP", 20, key)
        assert(nextVisibleRow(host) == row and row.entry.winner == "Self" and row.displayedPlayer == "Other Mage")
        pointer("OnClick")
        assert(not LootRollsPlusDetails:IsShown(), "a held comparison must not switch to a winner before redraw")
        flushTimers()
        assert(row.displayedPlayer == "Self")
        if case == "historySaved" then row.entry.inspections = archivedGear("Player-Test") end
        pointer("OnMouseDown")
        pointer("OnClick")
        assert(LootRollsPlusDetails:IsShown(), "a press can inspect the displayed winner after redraw")
        assert(LootRollsPlusEquippedTooltip.tooltipLink == equipped, "the current player can be inspected before GUID hydration")
        if case == "historySaved" then
            row.entry.inspections = archivedGear(nil)
            fire("PLAYER_ENTERING_WORLD", false, false)
            assert(not LootRollsPlusEquippedTooltip.tooltipLink,
                "an unverified replacement snapshot must not override a pinned inspected GUID")
            row.entry.inspections = archivedGear("Player-Test")
            fire("PLAYER_ENTERING_WORLD", false, false)
            assert(LootRollsPlusEquippedTooltip.tooltipLink == equipped,
                "a snapshot for the pinned GUID is still usable after a temporary loss of evidence")
        end
        row.entry.inspections = archivedGear("Player-OtherSelf")
        if case == "historySaved" then
            fire("PLAYER_ENTERING_WORLD", false, false)
            assert(row.displayedGUID == nil and not LootRollsPlusEquippedTooltip.tooltipLink,
                "replacing saved gear must not switch an open comparison while the capture GUID is unknown")
        end
        other.playerGUID = "Player-OtherSelf"
        fire("LOOT_HISTORY_UPDATE_DROP", 20, key)
        assert(row.displayedGUID == "Player-OtherSelf" and row.displayedPlayer == "Self")
        assert(LootRollsPlusDetails:IsShown() and LootRollsPlusDroppedTooltip.tooltipLink == shield)
        assert(not LootRollsPlusEquippedTooltip.tooltipLink, "an open comparison must not switch to a different GUID's gear")
        contains(LootRollsPlusEquippedTooltip.value, "Cannot inspect")
        if case == "historySaved" then
            row.entry.inspections = archivedGear("Player-Test")
            other.playerGUID = "Player-Test"
            fire("LOOT_HISTORY_UPDATE_DROP", 20, key)
            assert(not LootRollsPlusEquippedTooltip.tooltipLink, "a contradicted comparison must require a fresh click")
            pointer("OnMouseDown")
            pointer("OnClick")
            pointer("OnMouseDown")
            pointer("OnClick")
            assert(LootRollsPlusEquippedTooltip.tooltipLink == equipped, "a fresh comparison can use the confirmed identity")
        end
    end
    GetInventoryItemLink, C_Item.GetItemInfoInstant = originalInventoryLink, originalItemInfo
end

do
    local older = historyEntry(wallTime - 86400)
    local recent = historyEntry(wallTime)
    local olderDay, recentDay = date("%Y-%m-%d", older.t), date("%Y-%m-%d", recent.t)
    LootRollsPlusCharDB.days = {[olderDay] = {older}, [recentDay] = {recent}}
    C_LootHistory.GetSortedDropsForEncounter = function() return {} end
    loadAddon(true)
    local _, dates, items = openHistory()
    selectDate(dates, olderDay)
    local row = dates.scrollChild.children[1]
    assert(row.key == recentDay)
    local function pointer(script)
        local handler = row:GetScript(script)
        if handler then handler(row, "LeftButton") end
    end
    pointer("OnMouseDown")
    wallTime, historyTime = wallTime + 86400, historyTime + 1
    local key = 4321
    drops[key] = {lootListKey = key, itemHyperlink = shield, startTime = historyTime, allPassed = true}
    fire("LOOT_HISTORY_UPDATE_DROP", 20, key)
    assert(row.key == date("%Y-%m-%d", wallTime) and row.key ~= recentDay)
    pointer("OnMouseUp")
    pointer("OnClick")
    assert(nextVisibleRow(items.scrollChild).entry == older, "a held date click must not select a different day")
    pointer("OnMouseDown")
    fire("PLAYER_ENTERING_WORLD", false, false)
    pointer("OnMouseUp")
    pointer("OnClick")
    assert(nextVisibleRow(items.scrollChild).entry.link == shield, "a redraw of the same date must preserve a valid click")
end

do
    local originalItem, originalInstant = Item, C_Item.GetItemInfoInstant
    local function verifyMetadata(surface, early, callbackDelay)
        local callbacks, requests = {}, {}
        local cold = "|Hitem:500321|h[Cold shield]|h"
        local unrelated = "|Hitem:500322|h[Old shield]|h"
        local current = savedResult(cold, 0, "Mage", "MAGE", "need")
        local old = savedResult(unrelated, -86400, "Mage", "MAGE", "need")
        local loaded, dataReads = {}, 0
        Item = {CreateFromItemLink = function(_, link)
            return {ContinueOnItemLoad = function(_, callback)
                requests[link] = (requests[link] or 0) + 1
                callbacks[link] = callback
            end}
        end}
        C_Item.GetItemInfoInstant = function(link)
            if link == cold or link == unrelated then
                dataReads = dataReads + 1
                if loaded[link] then return tonumber(link:match("item:(%d+)")), "Armor", "Shield", "INVTYPE_SHIELD", 84, 4, 6 end
                return
            end
            return originalInstant(link)
        end
        LootRollsPlusCharDB.days = surface == "live" and {} or {
            [date("%Y-%m-%d", current.t)] = {current},
            [date("%Y-%m-%d", old.t)] = {old},
        }
        C_LootHistory.GetSortedDropsForEncounter = function() return {} end
        loadAddon(true)
        local host = LootRollsPlusFrame
        if surface == "history" then
            local _, dates, history = openHistory()
            selectDate(dates, date("%Y-%m-%d", current.t))
            host = history.scrollChild
        end
        local visible
        if surface == "live" then
            local prompt = CreateFrame("Frame", nil, UIParent)
            prompt.mockLeft, prompt.mockRight, prompt.mockBottom, prompt.mockTop = 400, 650, 240, 320
            latestNS.LiveSource:Publish({{id = 500321, anchor = prompt, link = cold, rolls = {{
                name = "Mage", class = "MAGE", state = "need",
            }}}})
            visible = assert(latestNS.LiveView:FindCard(500321, cold))
            assert(visible:IsVisible() and not visible.entry.canInspect)
        else
            visible = nextVisibleRow(host)
            assert(visible.entry == current and not visible.alert:IsVisible())
        end
        local finish = assert(callbacks[cold])
        if early then
            if callbackDelay then
                timerNow = timerNow + callbackDelay
                flushTimers()
            end
            finish()
            flushTimers()
            if callbackDelay then
                -- Cross the request deadline before the first metadata recheck.
                timerNow = timerNow + 0.2
                flushTimers()
            end
            loaded[cold] = true
            timerNow = timerNow + early
            flushTimers()
            flushTimers()
            assert(requests[cold] == 1, "partial metadata must not rearm the load")
            assert(surface == "live" and visible.entry.canInspect or surface ~= "live" and visible.alert:IsVisible(),
                "missing metadata on " .. surface .. " after callback at " .. (callbackDelay or 0))
            return
        end
        timerNow = timerNow + 16
        flushTimers()
        assert(requests[cold] == 1, "the warning waits for the outstanding item load")
        if surface == "history" then
            loaded[unrelated] = true
            local before = dataReads
            assert(callbacks[unrelated])()
            flushTimers()
            assert(dataReads == before, "an old completion must not refresh another day's history")
        end
        loaded[cold] = true
        finish()
        flushTimers()
        if surface == "live" then
            assert(visible.entry.canInspect, "late item metadata must enable inspecting a live card")
        else
            assert(visible.alert:IsVisible(), "late item metadata must refresh the visible " .. surface .. " warning")
        end
    end
    for _, surface in ipairs({"main", "history", "live"}) do
        verifyMetadata(surface)
        verifyMetadata(surface, 1)
        verifyMetadata(surface, 16)
        verifyMetadata(surface, 1, 14.9)
        verifyMetadata(surface, 1, 16)
    end
    Item, C_Item.GetItemInfoInstant = originalItem, originalInstant
end

do
    local function verifyQueueEviction()
        LootRollsPlusCharDB.days = {}
        LootRollsPlusDB.hidden, LootRollsPlusDB.windowMode = false, "always"
        C_LootHistory.GetSortedDropsForEncounter = function() return {} end
        C_Item.GetItemInfoInstant = function() return 123, "Armor", "Cloth", "INVTYPE_CHEST", 84, 4, 1 end
        C_PaperDollInfo = {GetInventorySlotInfo = function(name) if name == "ChestSlot" then return 5 end end}
        function GetInventoryItemLink(unit) if unit == "player" then return equipped end end
        function UnitGUID(unit) if unit == "player" then return "Player-Test" end end
        function UnitClass() return "Paladin", "PALADIN" end
        function GetNumGroupMembers() return 1 end
        NameUtil = {GetUnmodifiedUnitFullName = function() return "Self" end}
        loadAddon(true)
        local function add(key, won)
            local roll = {playerName = "Self", playerClass = "PALADIN", playerGUID = "Player-Test", state = won and 3 or 0, roll = 94}
            historyTime = historyTime + 1
            drops[key] = {lootListKey = key, itemHyperlink = cloth, startTime = historyTime, rollInfos = {roll}, winner = won and roll or nil}
            fire("LOOT_HISTORY_UPDATE_DROP", 20, key)
            return roll
        end
        local firstKey, lastKey = 91000, 91039
        local lastRoll
        for key = firstKey, lastKey do lastRoll = add(key, false) end
        add(lastKey + 1, true)
        local function advanceInspectionQueue(steps)
            for _ = 1, steps do
                timerNow = timerNow + 0.5
                flushTimers()
            end
        end
        advanceInspectionQueue(4)
        lastRoll.roll = 98
        fire("LOOT_HISTORY_UPDATE_DROP", 20, lastKey)
        advanceInspectionQueue(41)
        local function entry(key)
            for _, day in pairs(LootRollsPlusCharDB.days) do
                for _, e in ipairs(day) do if e.lootListKey == key then return e end end
            end
        end
        assert(entry(firstKey).inspections and entry(lastKey + 1).inspections,
            "both the occupied queue and the prioritized winner must be processed")
        assert(entry(lastKey).inspections, "an evicted Need inspection must be eligible again once queue capacity returns")
    end
    verifyQueueEviction()
end

do
    local function verifyWarningRequests(otherDate, incompleteCallback, saturatedDate, early, withLive, failBatch)
        local recentDay, previousDay = date("%Y-%m-%d", wallTime), date("%Y-%m-%d", wallTime - 86400)
        local recent, requests, total = {}, {}, 0
        local limit = incompleteCallback and 200 or 100
        local shieldLink = "|Hitem:720001|h[Uncached shield]|h"
        local target = savedResult(shieldLink, otherDate and -86400 or 0, "Mage", "MAGE", "need")
        if not otherDate then recent[1] = target end
        local overflow = saturatedDate and not otherDate
        if overflow then
            for id = 1, 202 do
                local link = ("|Hitem:%d|h[Repeated item]|h"):format(730000 + id % 101)
                recent[#recent + 1] = savedResult(link, 0, "Mage", "MAGE", "need")
            end
        end
        for id = 710001, 710000 + (saturatedDate and 201 or limit) do
            local link = ("|Hitem:%d|h[Uncached item]|h"):format(id)
            recent[#recent + 1] = savedResult(link, 0, "Mage", "MAGE", "need")
        end
        LootRollsPlusCharDB.days = {[recentDay] = recent, [previousDay] = otherDate and {target} or nil}
        LootRollsPlusDB.windowMode = "active"
        C_LootHistory.GetSortedDropsForEncounter = function() return {} end
        C_Item.GetItemInfoInstant = function() return nil end
        Item = {CreateFromItemLink = function(_, link)
            return {ContinueOnItemLoad = function(_, callback)
                requests[link], total = callback, total + 1
                if failBatch and total > 100 and total <= 200 then error("item unavailable") end
                if incompleteCallback then callback() end
            end}
        end}
        loadAddon(true)
        local _, dates, history = openHistory()
        if otherDate then selectDate(dates, previousDay) end
        assert(total == limit and not requests[shieldLink], "the warning must respect the request cap")
        local live = "|Hitem:720002|h[Uncached ring]|h"
        if withLive then
            local prompt = CreateFrame("Frame", nil, UIParent)
            prompt.mockLeft, prompt.mockRight, prompt.mockBottom, prompt.mockTop = 400, 650, 240, 320
            latestNS.LiveSource:Publish({{id = 720002, anchor = prompt, link = live, rolls = {{
                name = "Mage", class = "MAGE", state = "greed",
            }}}})
            assert(not requests[live])
        end
        if incompleteCallback then
            if not early then
                timerNow = timerNow + 4
                flushTimers()
            end
            C_Item.GetItemInfoInstant = function(link)
                if link:find("item:710200", 1, true) then
                    return 710200, "Armor", "Shield", "INVTYPE_SHIELD", 84, 4, 6
                end
            end
        end
        if early then
            timerNow = timerNow + 1
            flushTimers()
            flushTimers()
        end
        for _ = 1, overflow and 7 or 3 do
            timerNow = timerNow + 15
            flushTimers()
            flushTimers()
        end
        assert(requests[shieldLink], "visible history warnings must retry when the item load cap frees up")
        if withLive then assert(requests[live], "a metadata refresh must not forget a waiting live item") end
        local expected = overflow and #recent - 101 or limit + 1
        assert(total == expected + (withLive and 1 or 0), "exhausted item metadata must not refill the cap: " .. total)
        if otherDate or saturatedDate then
            local row
            for _, candidate in ipairs(history.scrollChild.children) do
                if candidate.entry == target then row = candidate break end
            end
            assert(row.entry.link == shieldLink and not row.alert:IsShown())
            C_Item.GetItemInfoInstant = function(link)
                if link == shieldLink then return 720001, "Armor", "Shield", "INVTYPE_SHIELD", 84, 4, 6 end
            end
            requests[shieldLink]()
            flushTimers()
            assert(row.alert:IsVisible(), "the deferred warning must appear for the visible row")
        end
    end
    verifyWarningRequests(true, false)
    verifyWarningRequests(true, false, true)
    verifyWarningRequests(false, false, true)
    verifyWarningRequests(false, false, true, false, false, true)
    verifyWarningRequests(false, false)
    verifyWarningRequests(false, true)
    verifyWarningRequests(false, true, false, true)
    verifyWarningRequests(false, true, false, true, true)
end

do
    local originalInstance, originalClass = GetInstanceInfo, UnitClass
    instanceID = 189
    LootRollsPlusCharDB.days = {}
    C_LootHistory.GetSortedDropsForEncounter = function() return {} end
    loadAddon(false)
    local oldVisit = assert(LootRollsPlusCharDB.currentVisit)
    GetInstanceInfo = function() error("instance unavailable") end
    fire("ZONE_CHANGED_NEW_AREA")
    assert(not LootRollsPlusCharDB.currentVisit, "a failed zone read must not retain the last dungeon")
    GetInstanceInfo, instanceID = originalInstance, 190
    drops[9901] = {lootListKey = 9901, itemHyperlink = cloth, startTime = historyTime, rollInfos = {}}
    fire("LOOT_HISTORY_UPDATE_DROP", 20, 9901)
    local visit = assert(LootRollsPlusCharDB.currentVisit)
    assert(visit.instanceID == 190 and visit.id ~= oldVisit.id)
    assert(LootRollsPlusCharDB.days[date("%Y-%m-%d", wallTime)][1].visit == visit)
    UnitClass = function() error("class unavailable") end
    loadAddon(true)
    assert(LootRollsPlusCharDB.currentVisit == visit)
    UnitClass = originalClass
end

do
    local function verifyRecentGroups(checkScroll)
        local categories
        C_PartyInfo = {GetActiveCategories = function() return categories end}
        LootRollsPlusCharDB = {days = {}, importedInspector = true}
        LootRollsPlusDB = {windowMode = "always", maxDays = 2}
        drops = {}
        C_LootHistory.GetSortedDropsForEncounter = function() return {} end
        local function record(key, active)
            historyTime = historyTime + 0.1
            drops[key] = {lootListKey = key, itemHyperlink = cloth, startTime = historyTime,
                rollInfos = {}, allPassed = not active}
            fire("LOOT_HISTORY_UPDATE_DROP", 20, key)
        end
        local function recent(...)
            local keys = {...}
            local count = 0
            for _, child in ipairs(LootRollsPlusFrame.children) do
                if child.entry and child:IsShown() then
                    count = count + 1
                    assert(child.entry.lootListKey == keys[count], "unexpected Recent item " .. child.entry.lootListKey)
                end
            end
            assert(count == #keys, "wrong Recent row count " .. count .. " instead of " .. #keys)
        end
        loadAddon(false)
        local db, char = LootRollsPlusDB, LootRollsPlusCharDB
        local first = date("%Y-%m-%d", wallTime)
        if checkScroll then
            for key = 9800, 9830 do record(key) end
            local _, _, list = openHistory()
            local function position(key)
                for _, row in ipairs(list.scrollChild.children) do
                    if row.entry and row.entry.lootListKey == key then
                        return -row.lastPoint[3] - list:GetVerticalScroll()
                    end
                end
            end
            record(9831)
            assert(list:GetVerticalScroll() == 0, "newest drops remain visible at the top")
            local panel = LootRollsPlusHistory
            for _, surface in ipairs({list, panel}) do
                local wheel = surface:GetScript("OnMouseWheel")
                wheel(surface, -1)
                assert(list:GetVerticalScroll() == 34, "History should scroll by two rows")
                wheel(surface, -100)
                assert(list:GetVerticalScroll() == list:GetVerticalScrollRange())
                wheel(surface, 100)
                assert(list:GetVerticalScroll() == 0)
            end
            list:SetVerticalScroll(21 + 7 * 17 + 5)
            local before = assert(position(9824))
            record(9832)
            assert(position(9824) == before, "History must keep the partially visible row in place")
            local row = nextVisibleRow(list.scrollChild)
            -- A masked final roster can leave an earlier Need in the saved votes.
            row.entry.rolls = {{name = "Mage", class = "MAGE", type = "need"}}
            row:GetScript("OnEnter")(row)
            contains(table.concat(tooltip, " "), "Everyone passed")
            assert(not table.concat(tooltip, " "):find("Need", 1, true))
            row:GetScript("OnLeave")(row)
            SlashCmdList.LOOTROLLSPLUS("history")
            local frame = LootRollsPlusFrame
            db.windowHeight, db.freshGroup = 51, false
            record(9833)
            frame:GetScript("OnMouseWheel")(frame, -8)
            recent(9825)
            categories = {1}
            fire("GROUP_JOINED", 1, "Party-A")
            record(9834)
            recent(9825) -- Keep browsing when the player did not request a fresh list.
            db.freshGroup = true
            record(9835)
            recent(9835)
            frame:GetScript("OnMouseWheel")(frame, -1)
            recent(9834)
            categories = nil
            fire("GROUP_JOINED", 1, "Party-B")
            record(9836)
            record(9837)
            categories = {1}
            fire("GROUP_ROSTER_UPDATE")
            recent(9837) -- Only a filtered list should jump to the new group's latest drop.
            return
        end
        record(9910, true)
        fire("GROUP_JOINED", 1, "Party-A")
        record(9911)
        categories = {1}
        fire("GROUP_ROSTER_UPDATE")
        recent(9910, 9911)
        db.freshGroup = true
        fire("ZONE_CHANGED_NEW_AREA")
        record(9912)
        recent(9912, 9911)
        fire("GROUP_LEFT", 1, "Party-A")
        recent(9912, 9911)
        categories = nil
        fire("GROUP_JOINED", 1, "Party-B")
        record(9913)
        fire("GROUP_JOINED", 1, "Party-B")
        categories = {1}
        fire("GROUP_ROSTER_UPDATE")
        recent(9913)
        fire("GROUP_JOINED", 1, "Party-B")
        recent(9913)
        assert(#char.days[first] == 4, "group filtering must not remove archived records")
        loadAddon(true)
        recent(9913)
        categories = nil
        fire("GROUP_JOINED", 1, "Party-C")
        fire("GROUP_LEFT", 1, "Party-C")
        categories = {1}
        fire("GROUP_ROSTER_UPDATE")
        recent(9913)
        categories = nil
        fire("GROUP_JOINED", 1, "Party-D")
        timerNow = timerNow + 2
        flushTimers()
        categories = {1}
        fire("GROUP_ROSTER_UPDATE")
        recent(9913)
        wallTime, historyTime = wallTime + 86400, historyTime + 86400
        record(9914)
        recent(9914, 9913)
        SlashCmdList.LOOTROLLSPLUS("days 1")
        recent(9914)
        assert(not char.days[first] and #latestNS.groups.rows == 1, "pruning must release indexed entries")
        StaticPopupDialogs.LOOTROLLSPLUS_CLEAR.OnAccept()
        recent()
        record(9915)
        recent(9915)
        fire("GROUP_JOINED", 1, "Party-E")
        recent()
        assert(#char.days[date("%Y-%m-%d", wallTime)] == 1)
        local function press(btn) btn:GetScript("OnClick")(btn) end
        db.windowHeight = 51
        for key = 9920, 9922 do record(key, true) end
        recent(9922)
        assert(LootRollsPlusMoreRolls:IsShown() and LootRollsPlusFrame.moreLabel == "+2")
        press(LootRollsPlusMoreRolls)
        recent(9922, 9921, 9920)
        local window = LootRollsPlusFrame
        local handle = window.resize
        for _, change in ipairs({0, 40}) do
            handle:GetScript("OnMouseDown")(handle, "LeftButton")
            window:SetWidth(window:GetWidth() + change)
            handle:GetScript("OnMouseUp")(handle, "LeftButton")
            assert(window.expanded and db.windowHeight == 51, "a grip click or horizontal resize collapsed active rolls")
            recent(9922, 9921, 9920)
        end
        press(LootRollsPlusMoreRolls)
        recent(9922)
        if db.compactItems then press(LootRollsPlusQuickCompact) end
        assert(not db.compactItems)
        press(LootRollsPlusQuickCompact)
        assert(db.compactItems)
        press(LootRollsPlusQuickCompact)
        local winner = {playerName = "Self", playerClass = "PALADIN", playerGUID = "Player-Test", state = 3, roll = 94}
        drops[9922].rollInfos, drops[9922].winner = {winner}, winner
        local oldPlay, played = PlaySound, 0
        PlaySound = function() played = played + 1 end
        db.winSound = true
        for i = 1, 2 do fire("LOOT_HISTORY_UPDATE_DROP", 20, 9922) end
        PlaySound = oldPlay
        assert(played == 1, "expected one win sound, got " .. played)
        db.freshGroup = false
        press(LootRollsPlusSummaryTab)
        local summary = LootRollsPlusHistory.summary
        assert(summary:IsVisible() and summary.lines[2]:IsShown())
        assert(not summary.lines[1]:IsShown() and summary:GetHeight() == 17, "one-row summary must show a winner, not just headings")
        assert(LootRollsPlusHistoryScroll:GetHeight() == 17, "small Summary should show complete rows")
        do
            local leaders = summary.winners
            summary:FitTotals({{name = "PreviewTank", class = "MAGE", won = 72, needWon = 72}})
            local line = summary.lines[2]
            assert(line.need:GetWidth() + line.greed:GetWidth() + line.won:GetWidth() <= 76,
                "two-digit wins should still leave space for a name in a 190-unit Summary")
            summary:FitTotals({
                {name = "Self", class = "PALADIN", won = 72, needWon = 72},
                {name = "Other", class = "MAGE", won = 1024, greedWon = 1024},
            })
            for _, key in ipairs({"need", "greed", "won"}) do
                local column = summary.lines[2][key]:GetWidth()
                for i = 2, 3 do
                    local label = summary.lines[i][key]
                    assert(label:GetWidth() == column and column >= label:GetUnboundedStringWidthForText(label:GetText()),
                        "compact Summary clipped the " .. key .. " count")
                end
            end
            summary:FitTotals(leaders)
            assert(not summary.lines[3]:IsShown() and summary.lines[2].greed:GetWidth() <= 30,
                "resized totals must return their unused width to the player column")
        end
        do
            local scroll = LootRollsPlusHistoryScroll
            summary:SetHeight(3 * 17)
            scroll.scrollChild:SetHeight(summary:GetHeight())
            local wheel = scroll:GetScript("OnMouseWheel")
            for _, expected in ipairs({17, 34, 34}) do
                wheel(scroll, -1)
                assert(scroll:GetVerticalScroll() == expected, "Summary must scroll one winner per notch")
            end
            LootRollsPlusHistory:GetScript("OnMouseWheel")(LootRollsPlusHistory, 2)
            assert(scroll:GetVerticalScroll() == 0)
        end
        fire("GROUP_JOINED", 1, "Party-F")
        assert(not summary:IsShown(), "new group must clear visible totals")
        assert(LootRollsPlusFrame:GetHeight() == 51, "empty totals should retain the list height")
        press(LootRollsPlusSummaryTab)
        db.freshGroup = true
        local frame, more = LootRollsPlusFrame, LootRollsPlusMoreRolls
        local function wheel(delta) frame:GetScript("OnMouseWheel")(frame, delta) end
        for key = 9930, 9934 do record(key) end
        press(LootRollsPlusQuickCompact)
        db.windowHeight = nil
        LootRollsPlusFrame:RefreshListLayout()
        assert(frame:GetHeight() == 26 + 5 * 17, "compact five-row list must have a four-pixel footer")
        local compactWidth = frame:GetWidth()
        press(LootRollsPlusSummaryTab)
        assert(frame:GetWidth() == compactWidth and frame:GetHeight() == 111)
        press(LootRollsPlusSummaryTab)
        db.windowHeight = 51
        frame:RefreshListLayout()
        local restingWidth = frame:GetWidth()
        wheel(-3)
        recent(9931)
        assert(frame:GetWidth() == restingWidth, "scrolling should not shift the compact list")
        assert(more:IsShown(), "a scrolled list needs a shortcut to the newest roll")
        wheel(-10)
        recent(9930)
        wheel(2)
        recent(9932)
        record(9935, true)
        recent(9932)
        assert(frame.moreLabel == "+1")
        assert(frame:GetWidth() == restingWidth, "the active count should fit the same space")
        press(more)
        recent(9935)
        assert(not more:IsShown() and not frame.expanded, "jumping to a visible roll must not show collapse")
        record(9936, true)
        press(more)
        recent(9936, 9935)
        drops[9936].allPassed = true
        fire("LOOT_HISTORY_UPDATE_DROP", 20, 9936)
        recent(9935)
        assert(not frame.expanded and not more:IsShown(), "collapse disappears once the active rolls fit")
        wheel(-1)
        recent(9936)
        drops[9935].allPassed = true
        fire("LOOT_HISTORY_UPDATE_DROP", 20, 9935)
        wheel(-2)
        record(9937)
        recent(9934)
        press(more)
        recent(9937)
        assert(not more:IsShown())
        for key = 9940, 9951 do record(key, true) end
        press(more)
        assert(frame.expanded and frame:GetHeight() == 26 + 12 * 17)
        handle:GetScript("OnMouseUp")(handle, "RightButton")
        assert(not frame.expanded and not db.windowHeight and frame:GetHeight() == 26 + 10 * 17,
            "automatic height must stop the temporary expansion")
        press(more)
        press(LootRollsPlusOptionsTab)
        press(LootRollsPlusListSettings)
        press(LootRollsPlusResetSize)
        press(LootRollsPlusOptionsTab)
        assert(not frame.expanded and not db.windowHeight and frame:GetHeight() == 26 + 10 * 17)
        press(LootRollsPlusQuickCompact)
    end
    verifyRecentGroups(true)
    verifyRecentGroups()
end

-- A single win may arrive by chat, a complete first read, or a later correction.
do
    local oldPlay, oldDrops, oldActive, oldLink = PlaySound, C_LootHistory.GetSortedDropsForEncounter,
        GetActiveLootRollIDs, GetLootRollItemLink
    function C_LootHistory.GetSortedDropsForEncounter(id) return id == 20 and drops or {} end
    function GetLootRollItemLink() return cloth end
    function GetActiveLootRollIDs() return {7901} end
    for _, scenario in ipairs({"immediate", "masked", "provisional", "chat", "after cancel",
        "muted", "other", "all pass", "namesake", "other marker", "no name", "no guid"}) do
        drops = {}
        LootRollsPlusCharDB = {days = {}, importedInspector = true}
        LootRollsPlusDB = {winSound = scenario ~= "muted"}
        local played = 0
        PlaySound = function() played = played + 1 end
        loadAddon(false)
        historyTime, wallTime = historyTime + 10, wallTime + 10
        local me = {playerName = "Self", playerGUID = "Player-Test", playerClass = "PALADIN", state = 0, roll = 92}
        local other = {playerName = "Other Mage", playerGUID = "Player-Mage", playerClass = "MAGE", state = 3, roll = 55}
        local finished = scenario == "other" and other or me
        local item = {lootListKey = 7902, itemHyperlink = cloth, startTime = historyTime, rollInfos = {finished}}
        if scenario == "provisional" or scenario == "chat" or scenario == "after cancel" then
            fire("START_LOOT_ROLL", 7901, 30000)
            fire("CHAT_MSG_LOOT", LOOT_ROLL_NEED_SELF:format(cloth))
            if scenario == "after cancel" then fire("CANCEL_LOOT_ROLL", 7901) end
            if scenario == "chat" or scenario == "after cancel" then
                fire("CHAT_MSG_LOOT", LOOT_ROLL_YOU_WON:format(cloth))
                assert(played == 1, "a chat-only win needs a sound")
                if scenario == "chat" then
                    timerNow, wallTime, historyTime = timerNow + 4, wallTime + 4, historyTime + 4
                    flushTimers()
                end
            end
        end
        drops[7902] = item
        local function update() fire("LOOT_HISTORY_UPDATE_DROP", 20, 7902) end
        if scenario == "masked" then
            update()
            item.winner, item.rollInfos = {}, {}
            update()
            assert(played == 0, "an unknown winner must stay silent")
        end
        if scenario == "all pass" then item.allPassed, item.rollInfos = true, {}
        else item.winner, item.rollInfos = finished, {finished} end
        local guid, names = UnitGUID, latestNS.GetLootPlayerNames
        if scenario == "namesake" then me.playerGUID = "Player-Other" end
        if scenario == "other marker" then
            item.winner = {playerName = me.playerName, playerClass = me.playerClass, state = 0, roll = me.roll}
            me.playerGUID, me.isSelf, me.isWinner = nil, false, true
        end
        if scenario == "no name" then latestNS.GetLootPlayerNames = function() end end
        if scenario == "namesake" or scenario == "no guid" then UnitGUID = function() end end
        update()
        if scenario == "namesake" or scenario == "no guid" then
            assert(played == 0, "a known winner GUID must not match by name while our GUID is unavailable")
        end
        UnitGUID, latestNS.GetLootPlayerNames = guid, names
        if scenario == "no name" then assert(played == 1, "an exact player GUID identified the winner") end
        LootRollsPlusDB.winSound = true
        finished.roll = 97
        update()
        update()
        local wanted = (scenario == "other" or scenario == "all pass" or scenario == "muted"
            or scenario == "namesake" or scenario == "other marker") and 0 or 1
        assert(played == wanted, scenario .. ": unexpected number of win sounds " .. played)
        local entries = LootRollsPlusCharDB.days[date("%Y-%m-%d", wallTime)]
        assert(#entries == 1 and entries[1].done)
        loadAddon(true)
        finished.roll = 98
        update()
        assert(played == wanted, "a restored roll replayed its sound: " .. scenario)
        historyTime, wallTime = historyTime + 10, wallTime + 10
        me.playerGUID = "Player-Test"
        item.startTime, item.winner, item.rollInfos, item.allPassed = historyTime, me, {me}, false
        update()
        assert(played == wanted + 1, "a new roll of the same item lost its own sound: " .. scenario)
    end
    local function checkNamesakeTransfers()
        local count, guid, names, util, won = GetNumGroupMembers, UnitGUID, UnitNameUnmodified, NameUtil, LOOT_ROLL_WON
        function GetNumGroupMembers() return 2 end
        function UnitGUID(unit) return unit == "player" and "Player-Test" or unit == "party1" and "Player-Other" or nil end
        function UnitNameUnmodified(unit) return "Self", unit == "player" and "One" or "Two" end
        NameUtil = {GetUnmodifiedUnitFullName = function(unit) return unit == "player" and "Self One" or "Self Two" end}
        LOOT_ROLL_WON = "%s won %s"
        for _, name in ipairs({"Self", "Self One", "Self Two", "You"}) do
            drops = {}
            LootRollsPlusCharDB = {days = {}, importedInspector = true}
            LootRollsPlusDB = {winSound = true}
            local played = 0
            PlaySound = function() played = played + 1 end
            loadAddon(false)
            historyTime, wallTime = historyTime + 10, wallTime + 10
            fire("START_LOOT_ROLL", 7901, 30000)
            fire("CHAT_MSG_LOOT", name == "You" and LOOT_ROLL_YOU_WON:format(cloth) or LOOT_ROLL_WON:format(name, cloth))
            local rows = LootRollsPlusCharDB.days[date("%Y-%m-%d", wallTime)]
            local mine = name == "You" or name == "Self One"
            for attempt = 1, 2 do
                assert(#rows == 1 and rows[1].winner and rows[1].done)
                assert(played == (mine and 1 or 0), "ambiguous chat win sound for " .. name)
                assert(latestNS.History.IsPlayerWin(rows[1], "Self One", "Self", "PALADIN", "Player-Test") == mine)
                assert(#latestNS.History.GroupWins(rows) == (name == "Self" and 0 or 1))
                if attempt == 1 then loadAddon(true) end
            end
        end
        -- A native short name can follow a more specific chat award. Do
        -- not ring for the other Self during the gap before the GUID arrives.
        local fullGroup, priorList, priorSecret = GetNumGroupMembers, C_LootHistory.GetSortedDropsForEncounter, issecretvalue
        local hidden = {}
        function issecretvalue(v) return v == hidden or priorSecret and priorSecret(v) end
        for _, case in ipairs({
            {name = "Self"}, {name = "Self Two"}, {name = "Self One"}, {name = "You"}, {},
            {name = "Self", left = true}, {name = "Self Two", left = true},
            {name = "Self Two", left = true, drift = 1, delay = 3},
            {name = "Self Two", left = true, delay = 36},
            {name = "You", left = true, restricted = true},
        }) do
            local name = case.name
            for _, mine in ipairs({false, true}) do
                GetNumGroupMembers = fullGroup
                drops = {}
                C_LootHistory.GetSortedDropsForEncounter = function(id)
                    return id == 20 and {drops[7902]} or {}
                end
                LootRollsPlusCharDB = {days = {}, importedInspector = true}
                LootRollsPlusDB = {winSound = true}
                local played = 0
                PlaySound = function() played = played + 1 end
                loadAddon(false)
                historyTime, wallTime = historyTime + 10, wallTime + 10
                if name then
                    fire("START_LOOT_ROLL", 7901, 30000)
                    fire("CHAT_MSG_LOOT", name == "You" and LOOT_ROLL_YOU_WON:format(cloth) or LOOT_ROLL_WON:format(name, cloth))
                    if case.left then function GetNumGroupMembers() return 1 end end
                end
                local hero = {playerName = "Self", playerClass = "PALADIN", state = 0, roll = 98}
                if case.restricted then hero.playerGUID = hidden end
                drops[7902] = {lootListKey = 7902, itemHyperlink = cloth, startTime = historyTime - (case.drift or 0),
                    rollInfos = {hero}, winner = hero}
                local label = (name or "native winner") .. " after " .. (case.delay or 0)
                local function update(own, count)
                    fire("LOOT_HISTORY_UPDATE_DROP", 20, 7902)
                    local rows = LootRollsPlusCharDB.days[date("%Y-%m-%d", wallTime)]
                    assert(#rows == 1 and rows[1].done and played == count, "duplicate row or sound for " .. label)
                    assert(latestNS.History.IsPlayerWin(rows[1], "Self One", "Self", "PALADIN", "Player-Test") == own,
                        "wrong personal verdict for " .. label)
                end
                local chatWin = name == "You" or name == "Self One"
                update(chatWin, chatWin and 1 or 0)
                if case.delay then
                    for i = 1, case.delay * 2 do
                        timerNow, wallTime, historyTime = timerNow + 0.5, wallTime + 0.5, historyTime + 0.5
                        flushTimers()
                    end
                    update(chatWin, chatWin and 1 or 0)
                end
                hero.playerGUID = mine and "Player-Test" or "Player-Other"
                update(mine, (chatWin or mine) and 1 or 0)
            end
        end
        C_LootHistory.GetSortedDropsForEncounter, issecretvalue = priorList, priorSecret
        GetNumGroupMembers, UnitGUID, UnitNameUnmodified, NameUtil, LOOT_ROLL_WON = count, guid, names, util, won
    end
    checkNamesakeTransfers()
    -- A drop update can beat the encounter list. Wait for evidence that it is
    -- the only native copy before replacing a settled chat win.
    for _, scenario in ipairs({"missing", "partial", "rival", "expired", "clock drift", "late drift"}) do
        local reads, played, ready = 0, 0, false
        PlaySound = function() played = played + 1 end
        drops = {}
        LootRollsPlusCharDB = {days = {}, importedInspector = true}
        LootRollsPlusDB = {winSound = true}
        C_LootHistory.GetSortedDropsForEncounter = function() return {} end
        loadAddon(false)
        historyTime, wallTime = historyTime + 10, wallTime + 10
        local me = {playerName = "Self", playerGUID = "Player-Test", playerClass = "PALADIN", state = 0, roll = 92}
        local item = {lootListKey = 7902, itemHyperlink = cloth, startTime = historyTime, rollInfos = {me}, winner = me}
        local function advance(seconds)
            timerNow, wallTime, historyTime = timerNow + seconds, wallTime + seconds, historyTime + seconds
            flushTimers()
        end
        fire("START_LOOT_ROLL", 7901, 30000)
        fire("CHAT_MSG_LOOT", LOOT_ROLL_NEED_SELF:format(cloth))
        fire("CHAT_MSG_LOOT", LOOT_ROLL_YOU_WON:format(cloth))
        if scenario == "clock drift" or scenario == "late drift" then item.startTime = historyTime - 1 end
        advance(scenario == "clock drift" and 1 or 4)
        drops[7902] = item
        C_LootHistory.GetSortedDropsForEncounter = function(id)
            if id ~= 20 then return {} end
            reads = reads + 1
            if not ready then
                if scenario == "partial" then return {item, {lootListKey = 7903}} end
                if reads == 2 then return {} end
                return nil
            end
            if scenario == "rival" then
                return {item, {}, {lootListKey = 7903, itemHyperlink = cloth, startTime = item.startTime}}
            end
            return {item}
        end
        local function update() fire("LOOT_HISTORY_UPDATE_DROP", 20, 7902) end
        update()
        local rows = LootRollsPlusCharDB.days[date("%Y-%m-%d", wallTime)]
        if scenario ~= "late drift" then
            assert(#rows == 2 and played == 1, scenario .. ": an unreadable list must not replay a chat win")
            advance(0.5)
            assert(#rows == 2 and played == 1 and reads == 2, "an empty list cannot establish uniqueness")
        end
        if scenario == "expired" then
            for i = 1, 9 do advance(0.5) end
            assert(reads == 5 and #rows == 2 and played == 1, "settled chat retries must be bounded")
            advance(37)
            item.winner.roll = 96
            update()
            assert(#rows == 2 and played == 1, "an expired chat marker must not replay its sound")
        elseif scenario == "late drift" then
            ready = true
            advance(1)
            assert(#rows == 2 and played == 2, "the short matching tolerance leaked beyond the chat grace period")
        else
            ready = true
            advance(0.5)
            local expected = scenario == "rival" and 2 or 1
            assert(#rows == expected and played == expected, "wrong award reconciliation: " .. scenario)
            advance(1)
            assert(reads == 3, "a known result must stop retries")
        end
    end
    PlaySound, C_LootHistory.GetSortedDropsForEncounter = oldPlay, oldDrops
    GetActiveLootRollIDs, GetLootRollItemLink = oldActive, oldLink
end

-- An expanded visit is part of the list geometry. A pixel alone can refer to
-- a different roll after switching tabs or clearing the search field.
do
    local function click(button) button:GetScript("OnClick")(button) end
    local rows, visit = {}, {id = 1, name = "Raid", startedAt = wallTime - 150}
    for i = 1, 45 do
        rows[i] = savedResult(cloth, i - 45, "Person" .. i, "MAGE", "need")
        rows[i].visit = visit
    end
    local day = date("%Y-%m-%d", wallTime)
    LootRollsPlusCharDB = {importedInspector = true, days = {[day] = rows}}
    LootRollsPlusDB = {windowHeight = 128}
    drops = {}
    loadAddon(false)
    local history, _, scroll = openHistory()
    click(LootRollsPlusVisit1)
    local function position()
        for _, row in ipairs(scroll.scrollChild.children) do
            if row.entry == rows[45] and row:IsShown() then return row.offset + 3 end
        end
    end
    scroll:SetVerticalScroll(position())
    click(LootRollsPlusOptionsTab)
    rows[46] = savedResult(cloth, 0, "Someone", "MAGE", "need")
    history:Refresh(day)
    click(LootRollsPlusOptionsTab)
    assert(history.summary:IsVisible() and scroll:GetVerticalScroll() == position(), "Options lost an expanded visit")
    click(history.searchButton)
    local box = history.searchBox
    local function search(text)
        box:SetText(text)
        box:GetScript("OnEnterPressed")(box)
    end
    search("Person")
    search("")
    assert(history.summary:IsVisible() and scroll:GetVerticalScroll() == position(), "search lost an expanded visit")
end

-- A redraw must use a consistent player even if a later API read goes missing.
do
    local day = date("%Y-%m-%d", wallTime)
    local own = {}
    for i = 1, 100 do own[i] = savedResult(cloth, -i, "Self", "PALADIN", "need") end
    LootRollsPlusCharDB = {days = {[day] = own}, importedInspector = true}
    LootRollsPlusDB = {windowMode = "always"}
    drops = {}
    loadAddon(false)
    local window, history = LootRollsPlusFrame, LootRollsPlusHistory
    local function click(button) button:GetScript("OnClick")(button) end
    local dates = LootRollsPlusDayScroll.scrollChild
    click(LootRollsPlusSummaryTab)
    history:Refresh(day)
    assert(#dates.children == 0, "Summary created hidden date controls")
    click(LootRollsPlusSummaryTab)
    local names, calls = latestNS.GetLootPlayerNames, 0
    function latestNS.GetLootPlayerNames(unit)
        assert(unit == "player")
        calls = calls + 1
        if calls == 1 then return "Self", "Self" end
    end
    local function check(parent, count)
        local visible = 0
        for _, row in ipairs(parent.children) do
            if row.entry and row:IsVisible() then
                assert(row.mark:IsShown(), "one redraw used conflicting player identities")
                visible = visible + 1
            end
        end
        assert(visible == count and calls == 1, "unexpected row count or repeated player lookup")
        calls = 0
    end
    window:RefreshListLayout()
    check(window, 10)
    local _, _, list = openHistory()
    assert(#dates.children > 0)
    check(list.scrollChild, 100)
    click(history.myWins)
    check(list.scrollChild, 100)
    list:SetVerticalScroll(123)
    function latestNS.GetLootPlayerNames() end
    history:Refresh(day)
    for _, row in ipairs(list.scrollChild.children) do assert(not row.entry) end
    latestNS.GetLootPlayerNames = names
    history:Refresh(day)
    assert(list:GetVerticalScroll() == 123, "My wins lost the date scroll after an unavailable name")
    function latestNS.GetLootPlayerNames() return "Other", "Other" end
    history:Refresh(day)
    for _, row in ipairs(list.scrollChild.children) do assert(not row.entry, "stale My wins result") end
    latestNS.GetLootPlayerNames = names
    click(history.myWins)
    assert(nextVisibleRow(list.scrollChild).entry)
    click(history.searchButton)
    local box = history.searchBox
    box:SetText("Cloth")
    box:GetScript("OnEnterPressed")(box)
    local searchPage, scans = latestNS.History.SearchPage, 0
    function latestNS.History.SearchPage(...)
        scans = scans + 1
        return searchPage(...)
    end
    function latestNS.GetLootPlayerNames() end
    click(history.myWins)
    for _, row in ipairs(list.scrollChild.children) do assert(not row.entry) end
    latestNS.GetLootPlayerNames = names
    history:Refresh(nil, true)
    assert(scans == 2 and nextVisibleRow(list.scrollChild).entry,
        "search kept an empty My wins page after the player name returned")
    history:Refresh(nil, true)
    assert(scans == 2, "stable My wins redrew the entire search")
    click(history.searchNext)
    list:SetVerticalScroll(227)
    assert(list:GetVerticalScroll() == 227 and history.searchPage == 2)
    local oldClass = UnitClass
    click(LootRollsPlusOptionsTab)
    UnitClass = function() end
    click(LootRollsPlusOptionsTab)
    assert(nextVisibleRow(list.scrollChild).entry and history.searchPage == 2 and list:GetVerticalScroll() == 227,
        "a missing class on return from Options should keep page 2 when the wins still match")
    UnitClass = oldClass
    history:Refresh(nil, true)
    function latestNS.GetLootPlayerNames() end
    history:Refresh(nil, true)
    history:Refresh(nil, true)
    for _, row in ipairs(list.scrollChild.children) do assert(not row.entry) end
    assert(history.searchPage == 1 and not history.searchPrev:IsShown())
    latestNS.GetLootPlayerNames = names
    history:Refresh(nil, true)
    assert(history.searchPage == 2 and list:GetVerticalScroll() == 227,
        "My wins lost its position while the player name was unavailable")
    local oldGUID = UnitGUID
    UnitGUID = function() return "Player-Test" end
    local function confirmWin(entry)
        entry.capture, entry.wonByPlayer = "history", true
        entry.inspections = {Self = {guid = "Player-Test", atDrop = true, links = {cloth}}}
    end
    confirmWin(own[100])
    history:Refresh(day)
    function latestNS.GetLootPlayerNames() end
    history:Refresh(nil, true)
    assert(nextVisibleRow(list.scrollChild).entry == own[100] and not history.searchNext:IsShown())
    history:Refresh(day)
    latestNS.GetLootPlayerNames = names
    history:Refresh(nil, true)
    assert(history.searchPage == 2 and list:GetVerticalScroll() == 227,
        "one remaining confirmed win should not discard the missing page")
    for i = 81, 99 do confirmWin(own[i]) end
    function latestNS.GetLootPlayerNames() end
    history:Refresh(day)
    assert(history.searchPage == 1 and list:GetVerticalScrollRange() >= 78)
    for i = 1, 2 do
        assert(list:GetVerticalScroll() == 0, "a missing second page moved the remaining wins")
        history:Refresh(nil, true)
        assert(list:GetVerticalScroll() == 0, "refresh applied the second page offset to the first")
        click(LootRollsPlusOptionsTab)
        click(LootRollsPlusOptionsTab)
    end
    list:SetVerticalScroll(78)
    latestNS.GetLootPlayerNames = names
    history:Refresh(nil, true)
    assert(history.searchPage == 1 and list:GetVerticalScroll() == 78,
        "scrolling the remaining wins should supersede the interrupted position")
    local function resize(h)
        local grip = LootRollsPlusHistoryResizeGrip
        grip:GetScript("OnMouseDown")(grip, "LeftButton")
        window:SetHeight(h)
        window:GetScript("OnSizeChanged")(window, window:GetWidth(), h)
        history:GetScript("OnSizeChanged")(history)
        grip:GetScript("OnMouseUp")(grip, "LeftButton")
    end
    resize(128)
    click(history.searchNext)
    list:SetVerticalScroll(227)
    for i = 23, 80 do confirmWin(own[i]) end
    function latestNS.GetLootPlayerNames() end
    history:Refresh(day)
    assert(history.searchPage == 2 and list:GetVerticalScroll() == 227)
    resize(330)
    assert(list:GetVerticalScrollRange() > 0 and list:GetVerticalScrollRange() < 227)
    assert(list:GetVerticalScroll() == list:GetVerticalScrollRange())
    resize(454)
    assert(list:GetVerticalScrollRange() == 0 and list:GetVerticalScroll() == 0)
    latestNS.GetLootPlayerNames = names
    history:Refresh(nil, true)
    assert(list:GetVerticalScroll() == 227, "a resize while names were hidden was mistaken for a manual scroll")
    UnitGUID = oldGUID
    function latestNS.GetLootPlayerNames() return "Other", "Other" end
    history:Refresh(nil, true)
    for _, row in ipairs(list.scrollChild.children) do assert(not row.entry, "search kept another player's results") end
    click(history.needOnly)
    latestNS.GetLootPlayerNames = names
    history:Refresh(nil, true)
    assert(history.searchPage == 1 and list:GetVerticalScroll() == 0 and nextVisibleRow(list.scrollChild).entry,
        "changing filters did not discard the old My wins position")
    latestNS.History.SearchPage = searchPage
    click(LootRollsPlusHistoryTab)
    for _, row in ipairs(list.scrollChild.children) do assert(not row.entry, "closed History retained archived data") end
end
do
    for _, hidden in ipairs({true, false, "false", "yes", 0, 1, {}, math.huge}) do
        LootRollsPlusDB = {windowMode = "always", hidden = hidden}
        loadAddon(true)
        assert(LootRollsPlusFrame:IsShown() == (hidden ~= true), "only an explicit true may hide Always on reload")
    end
end
print("Addon TOC, event, and UI integration tests passed")
