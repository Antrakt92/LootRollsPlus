local _, ns = ...

local display = {}
ns.RollDisplay = display

display.ControlColors = {
    normal = { 0.09, 0.12, 0.16, 0.95 },
    hover = { 0.18, 0.22, 0.27, 0.95 },
    active = { 0.16, 0.29, 0.42, 0.95 },
    edge = { 0.27, 0.34, 0.41, 0.90 },
    gold = { 1, 0.85, 0.52 },
    white = { 1, 1, 1 },
}

local CLASS_TEXTURE = "Interface\\Glues\\CharacterCreate\\UI-CharacterCreate-Classes"
local backdrops = {}
for size = 1, 2 do
    backdrops[size] = {
        bgFile = "Interface\\Buttons\\WHITE8X8",
        edgeFile = "Interface\\Buttons\\WHITE8X8",
        edgeSize = size,
    }
end

function display.SetPanelBorder(frame, size)
    if frame.panelBorderSize ~= size then
        frame:SetBackdrop(backdrops[size])
        frame.panelBorderSize = size
    end
end

display.Label = ns.Locale.Text

function display.MeasureText(region, text)
    local width = ns.ReadAPI(region.GetUnboundedStringWidthForText, region, text)
    if ns.IsFiniteNumber(width) and width >= 0 then return width end
end

function display.LabelWidth(region)
    local width = ns.ReadAPI(region.GetStringWidth, region)
    if ns.IsFiniteNumber(width) and width > 0 then
        region.lastLabelWidth = width
    end
    return region.lastLabelWidth or 48
end

local months = {
    enUS = { "JAN", "FEB", "MAR", "APR", "MAY", "JUN", "JUL", "AUG", "SEP", "OCT", "NOV", "DEC" },
    ruRU = { "ЯНВ", "ФЕВ", "МАР", "АПР", "МАЙ", "ИЮН", "ИЮЛ", "АВГ", "СЕН", "ОКТ", "НОЯ", "ДЕК" },
    esES = { "ENE", "FEB", "MAR", "ABR", "MAY", "JUN", "JUL", "AGO", "SEP", "OCT", "NOV", "DIC" },
    deDE = { "JAN", "FEB", "MÄR", "APR", "MAI", "JUN", "JUL", "AUG", "SEP", "OKT", "NOV", "DEZ" },
    frFR = { "JAN", "FÉV", "MAR", "AVR", "MAI", "JUIN", "JUIL", "AOÛ", "SEP", "OCT", "NOV", "DÉC" },
    ptBR = { "JAN", "FEV", "MAR", "ABR", "MAI", "JUN", "JUL", "AGO", "SET", "OUT", "NOV", "DEZ" },
    itIT = { "GEN", "FEB", "MAR", "APR", "MAG", "GIU", "LUG", "AGO", "SET", "OTT", "NOV", "DIC" },
}
months.esMX = months.esES
months.koKR = { "1월", "2월", "3월", "4월", "5월", "6월", "7월", "8월", "9월", "10월", "11월", "12월" }
months.zhCN = { "一月", "二月", "三月", "四月", "五月", "六月", "七月", "八月", "九月", "十月", "十一月", "十二月" }
months.zhTW = months.zhCN
months.jaJP = { "1月", "2月", "3月", "4月", "5月", "6月", "7月", "8月", "9月", "10月", "11月", "12月" }

function display.FormatDate(year, month, day)
    local names = months[ns.Locale.Current()] or months.enUS
    return ("%02d-%s-%04d"):format(day, names[month], year)
end

display.Choices = {
    need = { text = "Need", ru = "Нужда", native = _G.NEED, color = "ffff5050", order = 1, atlas = "lootroll-icon-need" },
    greed = { text = "Greed", ru = "Алчность", native = _G.GREED, color = "ff50ff50", order = 2, atlas = "lootroll-icon-greed" },
    disenchant = { text = "Disenchant", ru = "Распыление", native = _G.ROLL_DISENCHANT, color = "ff9d6bff", order = 3 },
    transmog = { text = "Transmog", ru = "Облик", native = _G.TRANSMOGRIFY, color = "ff7dbbff", order = 4, atlas = "lootroll-icon-transmog" },
    pass = { text = "Pass", ru = "Отказ", native = _G.PASS, color = "ff909090", order = 5, atlas = "lootroll-icon-pass" },
    offspec = { text = "Off spec", ru = "Доп. роль", color = "ffffae63", atlas = "lootroll-icon-need" },
    waiting = { text = "Waiting", ru = "Ожидает", color = "ffadadad" },
}

function display.Escape(text)
    return (text:gsub("|", "||"))
end

function display.Tint(text, color)
    return "|c" .. color .. text .. "|r"
end

function display.ShortName(name, players)
    local short = ns.LootFirstName(name) or name
    if players and short ~= name then
        for _, other in ipairs(players) do
            if other.name and other.name ~= name and ns.LootFirstName(other.name) == short then return name end
        end
    end
    return short
end

local function coordinates(class)
    return class and CLASS_ICON_TCOORDS and CLASS_ICON_TCOORDS[class]
end

function display.ColoredName(name, class)
    local color = class and RAID_CLASS_COLORS and RAID_CLASS_COLORS[class]
    return display.Tint(display.Escape(name), color and color.colorStr or "ffffffff")
end

function display.PlayerText(name, class)
    local coords = coordinates(class)
    local colored = display.ColoredName(name, class)
    if not coords then return colored end
    return ("|T%s:13:13:0:0:256:256:%d:%d:%d:%d|t %s"):format(CLASS_TEXTURE,
        coords[1] * 256, coords[2] * 256, coords[3] * 256, coords[4] * 256, colored)
end

function display.SetClassIcon(icon, unknown, name, class)
    local coords = name and coordinates(class)
    if coords then
        icon:SetTexture(CLASS_TEXTURE)
        icon:SetTexCoord(unpack(coords))
    end
    icon:SetShown(coords ~= nil)
    unknown:SetShown(name ~= nil and not coords)
end

local function hasAtlas(atlas)
    return type(CreateAtlasMarkup) == "function"
        and (not C_Texture or not C_Texture.GetAtlasInfo or C_Texture.GetAtlasInfo(atlas))
end

local markers = {}
function display.ChoiceIcon(choice)
    local info = display.Choices[choice]
    local atlas = info and info.atlas
    if not atlas then return "" end
    if markers[atlas] == nil then
        markers[atlas] = hasAtlas(atlas) and CreateAtlasMarkup(atlas, 11, 11) .. " " or ""
    end
    return markers[atlas]
end

function display.ChoiceText(choice, value, withIcon)
    local info = display.Choices[choice]
    if not info then return end
    local icon = withIcon and display.ChoiceIcon(choice) or ""
    local text = ns.Locale.Current() == ns.Locale.Client() and info.native or display.Label(info.text, info.ru)
    return icon .. display.Tint(text .. (value and " " .. value or ""), info.color)
end

local warningColors = { atypical = {1, 0.63, 0.12}, incompatible = {1, 0.22, 0.30} }
display.WarningColors = warningColors
function display.ExplainWarning(tooltip, kind)
    if not warningColors[kind] then return end
    local label = kind == "incompatible" and display.Label("Unusable by this class", "Класс не может носить")
        or display.Label("Lighter armor than usual", "Броня легче обычной для класса")
    tooltip:AddLine(display.WarningDot(kind) .. label, 0.85, 0.85, 0.85, true)
end
local warningMarkers = {}

function display.WarningDot(kind)
    local color = warningColors[kind]
    if not color then return "" end
    if not warningMarkers[kind] then
        local red, green, blue = color[1] * 255, color[2] * 255, color[3] * 255
        local atlas = "common-radiobutton-dot"
        if hasAtlas(atlas) then
            warningMarkers[kind] = CreateAtlasMarkup(atlas, 8, 8, 0, 0, red, green, blue) .. " "
        else
            local fallback = ("ff%02x%02x%02x"):format(math.floor(red + 0.5), math.floor(green + 0.5), math.floor(blue + 0.5))
            warningMarkers[kind] = display.Tint("!", fallback) .. " "
        end
    end
    return warningMarkers[kind]
end

function display.MouseFocusMatches(matches)
    for _, focus in ipairs(GetMouseFoci()) do
        while focus do
            if matches(focus) then return true end
            focus = focus:GetParent()
        end
    end
    return false
end

function display.TrackLeftPress(button, target)
    button:HookScript("OnMouseDown", function(self, click)
        if click == "LeftButton" then self.leftPress = {target = target(self)} end
    end)
    button:HookScript("OnMouseUp", function(self, click)
        local press = self.leftPress
        if click ~= "LeftButton" or not press then return end
        -- Keep it until OnClick has had a chance to consume this release.
        C_Timer.After(0, function()
            if self.leftPress == press then self.leftPress = nil end
        end)
    end)
    button:HookScript("OnHide", function(self)
        if self.leftPress then self.leftPress.cancelled = true end
    end)
end

function display.TakeLeftPress(button, click)
    if click and click ~= "LeftButton" then return end
    local press = button.leftPress
    button.leftPress = nil
    return press
end

function display.NewPanel(name, parent, width, height, opacity)
    local frame = CreateFrame("Frame", name, parent or UIParent, BackdropTemplateMixin and "BackdropTemplate" or nil)
    if width and height then frame:SetSize(width, height) end
    display.SetPanelBorder(frame, 1)
    frame:SetBackdropColor(0, 0, 0, opacity or 0.7)
    frame:SetBackdropBorderColor(0, 0, 0, 1)
    return frame
end
