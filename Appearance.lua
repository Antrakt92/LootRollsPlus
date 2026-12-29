local _, ns = ...
local appearance, locale = {}, ns.Locale
ns.Appearance = appearance

local scripts = {
    ruRU = "cyrillic", koKR = "hangul", zhCN = "hans", zhTW = "hant", jaJP = "japanese",
}
-- Blizzard choices and glyph coverage used by StatsPro. Locale-specific
-- assets are offered only when the client can actually load them.
local gameFonts = {
    { id = "blizzard-friz", name = "Friz Quadrata", path = "Fonts\\FRIZQT__.TTF", latin = true },
    { id = "blizzard-arial", name = "Arial Narrow", path = "Fonts\\ARIALN.TTF", latin = true, cyrillic = true,
        fallback = "ruRU" },
    { id = "blizzard-skurri", name = "Skurri", path = "Fonts\\SKURRI.TTF", latin = true },
    { id = "blizzard-morpheus", name = "Morpheus", path = "Fonts\\MORPHEUS.TTF", latin = true },
    { id = "blizzard-korean", name = "2002", path = "Fonts\\2002.ttf", latin = true, cyrillic = true, hangul = true,
        fallback = "koKR" },
    { id = "blizzard-simplified", name = "AR Kai", path = "Fonts\\ARKai_T.ttf", latin = true, cyrillic = true,
        hans = true, region = "zhCN", fallback = "zhCN" },
    { id = "blizzard-traditional", name = "bHEI", path = "Fonts\\bHEI00M.ttf", hant = true, region = "zhTW",
        fallback = "zhTW" },
}
local prefix = "Interface\\AddOns\\AntraktFonts\\fonts\\"
local textRegions = setmetatable({}, { __mode = "k" })
local tooltipFonts = setmetatable({}, { __mode = "k" })
local bindings = {}
local catalog, byID, usablePaths = {}, {}, {}
local provider
local db, changed, effectivePath, effectiveFace, probe, probeFont, activePicker
local isSecret = issecretvalue or function() return false end
local fontForText

local function supports(font, code)
    if font.region and (code == "zhCN" or code == "zhTW") and font.region ~= code then return false end
    -- The Traditional Chinese faces include kana but omit kanji used by this UI.
    if code == "jaJP" and font.region == "zhTW" then return false end
    local script = scripts[code]
    return font[script or "latin"] == true
        or code == "ruRU" and locale.Client() == code and font.id == "blizzard-friz"
        or not script and type(font.latinLocales) == "table" and font.latinLocales[code] == true
end

-- The provider owns the font files and coverage data. Keep only detached display records.
local function readCatalog()
    local source = _G.AntraktFonts
    if type(source) ~= "table" or type(source.GetCatalog) ~= "function" then return end
    local data = source.GetCatalog()
    if type(data) ~= "table" or data.formatMajor ~= 1 or type(data.fonts) ~= "table" or #data.fonts > 256 then return end
    local records, ids = {}, {}
    for _, font in ipairs(data.fonts) do
        if type(font) ~= "table" or type(font.id) ~= "string" or #font.id > 64
            or not font.id:match("^[a-z0-9][a-z0-9%-]*$") or font.id:match("^blizzard%-") or ids[font.id]
            or type(font.name) ~= "string" or #font.name == 0 or #font.name > 128 or font.name:find("[%c|]")
            or type(font.file) ~= "string" or #font.file > 128 or not font.file:match("^[%w_.%-]+%.[to]tf$")
            or font.path ~= prefix .. font.file then
            return
        end
        local copy = { id = font.id, name = font.name, path = font.path, region = font.region, latin = font.latin == true }
        for _, script in pairs(scripts) do copy[script] = font[script] == true end
        if type(font.latinLocales) == "table" then
            copy.latinLocales = {}
            for _, language in ipairs(locale.Languages) do
                local code = language[1]
                copy.latinLocales[code] = font.latinLocales[code] == true
            end
        end
        records[#records + 1], ids[copy.id] = copy, copy
    end
    return records, ids, source
end

local function sharedMethod(name)
    if not provider or not rawequal(provider, rawget(_G, "AntraktFonts")) then return end
    local method = rawget(provider, name)
    if not isSecret(method) and type(method) == "function" then return method end
end

local function nativeCovers(code)
    return not scripts[code] or locale.Client() == code
end

-- Shared Blizzard dialogs keep the client's font even with a custom addon face.
function appearance.NativeLocale()
    local code = locale.Current()
    return nativeCovers(code) and code or locale.Client()
end

local function pathKey(path)
    return path:lower():gsub("/", "\\")
end

local function fontEffects(flags)
    if isSecret(flags) then return end
    if flags == nil or flags == "" then return 0 end
    if type(flags) ~= "string" then return end
    local outline, mono = 0, 0
    for token in (flags:upper() .. ","):gmatch("([^,]*),") do
        token = token:match("^%s*(%a+)%s*$")
        if token == "THICKOUTLINE" then outline = 2
        elseif token == "OUTLINE" then outline = math.max(outline, 1)
        elseif token == "MONOCHROME" then mono = 4
        else return end
    end
    return outline + mono
end

local function readFont(region)
    local ok, path, size, flags = pcall(region.GetFont, region)
    if ok and ns.CleanValue(path, "string") and path ~= "" and ns.IsFiniteNumber(size)
        and size > 0 and fontEffects(flags) then
        return path, size, flags
    end
end

local function setFont(region, path, size, flags)
    local ok, accepted = pcall(region.SetFont, region, path, size, flags)
    if not ok or isSecret(accepted) or accepted == false then return false end
    local actual, actualSize, actualFlags = readFont(region)
    return actual and pathKey(actual) == pathKey(path) and math.abs(actualSize - size) <= 0.01
        and fontEffects(actualFlags) == fontEffects(flags)
end

local function ensureOriginal(region, original)
    if not original[1] then
        original[1], original[2], original[3] = readFont(region)
        original.applied = original[1]
    end
    return original[1]
end

local function applyFont(region, original, path)
    if not ensureOriginal(region, original) then return end
    if path and path ~= original[1] and setFont(region, path, original[2], original[3]) then return path end
    if setFont(region, original[1], original[2], original[3]) then return original[1] end
end

function appearance.Track(region)
    if not region or not region.GetFont or not region.SetFont then return region end
    if not textRegions[region] then
        local original = {}
        textRegions[region] = original
        if ensureOriginal(region, original) and effectivePath then
            original.applied = applyFont(region, original, effectivePath)
        end
    end
    return region
end

function appearance.Text(parent, ...)
    return appearance.Track(parent:CreateFontString(...))
end

local function applyTextFont(region, original)
    if not ensureOriginal(region, original) then return end
    local path = original.unknown and original[1] or fontForText(original[1], original.text)
    if original.applied == path then return end
    local applied = applyFont(region, original, path)
    original.applied = applied == path and applied or nil
end

function appearance.StyleText(region, text)
    local original = textRegions[region]
    if original then
        local unknown = isSecret(text)
        local readable
        if not unknown then readable = text end
        if not original.dynamic or not original.applied or original.unknown ~= unknown or original.text ~= readable then
            original.dynamic, original.unknown, original.text = true, unknown, readable
            applyTextFont(region, original)
        end
    end
end

function appearance.SetText(region, text)
    appearance.StyleText(region, text)
    region:SetText(text)
end

local function restoreTooltip(tooltip)
    local originals = tooltipFonts[tooltip]
    for region, font in pairs(originals) do
        if applyFont(region, font) then originals[region] = nil end
    end
end

function appearance.StyleTooltip(tooltip, firstLine)
    local originals = tooltipFonts[tooltip]
    for i = firstLine, tooltip:NumLines() do
        local left, right = tooltip:GetLeftLine(i), tooltip:GetRightLine(i)
        for _, region in pairs({ left, right }) do
            local original = originals and originals[region]
            local path, size, flags
            if original then path, size, flags = unpack(original)
            else path, size, flags = readFont(region) end
            if path then
                local face = fontForText(path, region:GetText())
                if face ~= path or original then
                    if not originals then
                        originals = {}
                        tooltipFonts[tooltip] = originals
                        tooltip:HookScript("OnHide", restoreTooltip)
                        if hooksecurefunc then
                            hooksecurefunc(tooltip, "ClearLines", restoreTooltip)
                            hooksecurefunc(tooltip, "SetOwner", restoreTooltip)
                        end
                    end
                    original = original or { path, size, flags }
                    originals[region] = original
                    applyFont(region, original, face)
                end
            end
        end
    end
end

function appearance.Bind(update)
    bindings[#bindings + 1] = update
    update()
end

-- A loose font may need an inheriting FontString before direct SetFont works.
-- Keep this holder separate: setting a face on it would break inheritance.
local activator, holder, attached
local function activateFont(path)
    if not activator then
        if type(CreateFont) ~= "function" then return end
        local ok, object = pcall(CreateFont, "LootRollsPlusFontActivator")
        if not ok or not object or type(object.SetFont) ~= "function" then return end
        activator = object
    end
    if not attached then
        holder = holder or UIParent:CreateFontString(nil, "OVERLAY")
        holder:Hide()
        attached = pcall(holder.SetFontObject, holder, activator)
        if not attached then return end
    end
    return pcall(activator.SetFont, activator, path, 12, "")
end

local function canLoad(path)
    if usablePaths[path] then return true end
    if not probe then
        local frame = CreateFrame("Frame", nil, UIParent)
        frame:Hide()
        probe = frame:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
        probeFont = {}
    end
    if not ensureOriginal(probe, probeFont) then return false end
    local loaded = setFont(probe, path, 12, "")
    if not loaded and path:sub(1, #prefix) == prefix and activateFont(path) then
        loaded = setFont(probe, path, 12, "")
    end
    applyFont(probe, probeFont)
    if loaded then usablePaths[path] = true end
    return loaded
end

-- Item and player text follows the data source, so it can have a different
-- script from both the game and the addon UI.
local function textScripts(text)
    if isSecret(text) then return nil, true end
    if type(text) ~= "string" or not text:find("[\128-\255]") then return end
    text = text:gsub("|H[^|]*|h(.-)|h", "%1"):gsub("|T.-|t", ""):gsub("|A.-|a", "")
        :gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|cn[%w_]+:", ""):gsub("|r", "")
    local needs = {}
    local unclassified
    local i = text:find("[\128-\255]")
    while i do
        local lead = text:byte(i)
        local width = lead >= 194 and lead <= 244 and (lead < 224 and 2 or lead < 240 and 3 or 4)
        if not width then return nil, true end
        local code = lead % 2 ^ (7 - width)
        for j = i + 1, i + width - 1 do
            local byte = text:byte(j)
            if not byte or byte < 128 or byte > 191 then return nil, true end
            code = code * 64 + byte - 128
        end
        if width == 3 and code < 0x800 or width == 4 and code < 0x10000
            or code >= 0xD800 and code <= 0xDFFF or code > 0x10FFFF then return nil, true end
        if code >= 0x400 and code <= 0x52F or code >= 0xA640 and code <= 0xA69F then needs.ruRU = true
        elseif code >= 0x1100 and code <= 0x11FF or code >= 0x3130 and code <= 0x318F
            or code >= 0xAC00 and code <= 0xD7FF then needs.koKR = true
        elseif code >= 0x3040 and code <= 0x30FF or code >= 0x31F0 and code <= 0x31FF
            or code >= 0xFF66 and code <= 0xFF9F then needs.jaJP = true
        elseif code >= 0x3105 and code <= 0x312F then needs.zhTW = true
        elseif code == 0x3005 or code >= 0x3400 and code <= 0x9FFF or code >= 0xF900 and code <= 0xFAFF then needs.han = true
        elseif code >= 0xC0 and code <= 0x24F or code >= 0x300 and code <= 0x36F
            or code >= 0x1E00 and code <= 0x1EFF then needs.latin = true
        elseif code >= 0x370 and code <= 0x3FF or code >= 0x530 and code < 0x1100 or code >= 0x10000 then
            unclassified = true
        end
        i = text:find("[\128-\255]", i + width)
    end
    if unclassified then return nil, true, text end
    if needs.han then
        -- Kana or Bopomofo already disambiguates Han. The game language is a
        -- better hint for item names; on non-Han clients use the selected UI.
        if not needs.jaJP and not needs.zhTW then
            local code = locale.Client()
            if code ~= "jaJP" and code ~= "zhTW" and code ~= "zhCN" then code = locale.Current() end
            if code ~= "jaJP" and code ~= "zhTW" then code = "zhCN" end
            needs[code] = true
        end
        needs.han = nil
    end
    if not next(needs) then return nil, false, text end
    if text:find("[A-Za-z0-9]") then needs.enUS = true end
    return needs, false, text
end

local function exactCoverage(font, text)
    if not font or not text or font.id:match("^blizzard%-") then return end
    local supportsText = sharedMethod("SupportsText")
    if supportsText then
        local ok, covered = pcall(supportsText, font.id, text)
        if ok and not isSecret(covered) and type(covered) == "boolean" then return covered end
    end
end

local function coversText(font, needs, text)
    if not font then return false end
    for code in pairs(needs) do
        if code == "latin" then
            if not font.latin then return false end
        elseif not supports(font, code) then
            return false
        end
    end
    local covered = exactCoverage(font, text)
    if covered ~= nil then return covered end
    return not (needs.koKR and font.id == "do-hyeon")
end

local function coveringPath(fonts, needs, visible)
    for _, font in ipairs(fonts) do
        if coversText(font, needs, visible) and canLoad(font.path) then return font.path end
    end
end

fontForText = function(originalPath, text)
    local needs, unknown, visible = textScripts(text)
    if unknown then return exactCoverage(effectiveFace, visible) and effectivePath or originalPath end
    if not needs then
        if exactCoverage(effectiveFace, visible) == false then return originalPath end
        return effectivePath or originalPath
    end
    if coversText(effectiveFace, needs, visible) then return effectivePath or originalPath end

    -- Preserve the client font for text in its own script. Otherwise prefer
    -- a tested Blizzard fallback before loading an optional provider face.
    local native = true
    for code in pairs(needs) do
        if code ~= "latin" and code ~= "enUS" and code ~= locale.Client() then native = false; break end
    end
    if native then return originalPath end
    return coveringPath(gameFonts, needs, visible) or coveringPath(catalog, needs, visible) or originalPath
end

local function usableFont(font, code)
    return font and supports(font, code) and supports(font, locale.Client()) and canLoad(font.path)
end

local function resolve(code, id)
    local font = byID[id]
    if usableFont(font, code) then return true, font.path, font end
    if nativeCovers(code) then return true end
    for _, candidate in ipairs(gameFonts) do
        if candidate.fallback == code and usableFont(candidate, code) then
            return true, candidate.path, candidate
        end
    end
    for _, candidate in ipairs(catalog) do
        if usableFont(candidate, code) then return true, candidate.path, candidate end
    end
    return false
end

local function resolveOrClient(code, id)
    local readable, path, font = resolve(code, id)
    if not readable then
        code = locale.Client()
        readable, path, font = resolve(code, id)
    end
    return code, path, font
end

local function apply(requested, id, updateCaption)
    local code, path, font = resolveOrClient(requested, id)
    -- Faces with only partial Latin coverage omit punctuation such as the middle dot.
    local basic = font and not font.latin and font.latinLocales and font.latinLocales.enUS or nil
    if code == locale.Current() and path == effectivePath and basic == locale.basicPunctuation and not updateCaption then return end
    locale.Set(code, basic)
    local pathChanged = path ~= effectivePath
    if pathChanged then
        for tooltip in pairs(tooltipFonts) do restoreTooltip(tooltip) end
    end
    effectivePath, effectiveFace = path, font
    for region, original in pairs(textRegions) do
        if original.dynamic then
            applyTextFont(region, original)
        elseif pathChanged or (updateCaption and original.applied ~= (path or original[1])) then
            original.applied = applyFont(region, original, path)
        end
    end
    for _, update in ipairs(bindings) do update() end
    changed()
end

local function restore(updateCaption)
    apply(db.uiLocale or locale.Client(), db.fontID, updateCaption)
end

function appearance.Refresh()
    local ok, records, ids, current = pcall(readCatalog)
    catalog, byID = ok and records or {}, ok and ids or {}
    provider = current
    usablePaths = {}
    for _, font in ipairs(gameFonts) do byID[font.id] = font end
    if activePicker then activePicker:Hide() end
    if db then restore(true) end
end

function appearance.Init(settings, onChanged)
    db, changed = settings, onChanged
    if not locale.IsSupported(db.uiLocale) then db.uiLocale = nil end
    if type(db.fontID) ~= "string" then db.fontID = nil end
    if type(db.fontFavorites) ~= "table" then db.fontFavorites = {} end
    appearance.Refresh()
end

local function choices(kind)
    local T = locale.Text
    if kind == "uiLocale" then
        local list = { {
            label = T("Game language", "Язык игры"), labelCode = locale.Current(), code = locale.Client(),
        } }
        for _, language in ipairs(locale.Languages) do
            local code = language[1]
            if resolve(code, db.fontID) then
                list[#list + 1] = { key = code, code = code, label = language[2] }
            end
        end
        return list
    end
    local code = locale.Current()
    local _, autoFont = resolve(code)
    local label = autoFont and T("Auto", "Авто") or T("Game font", "Шрифт игры")
    local list = { { label = label, code = code } }
    local other = {}
    for _, fonts in ipairs({ gameFonts, catalog }) do
        for _, font in ipairs(fonts) do
            if usableFont(font, code) then
                local group = db.fontFavorites[font.id] == true and list or other
                group[#group + 1] = { key = font.id, code = code, label = font.name }
            end
        end
    end
    for _, option in ipairs(other) do list[#list + 1] = option end
    return list
end

local colors = ns.RollDisplay.ControlColors
local media = "Interface\\AddOns\\LootRollsPlus\\media\\"
local fieldHeight, rowHeight, cellWidth, padding = 17, 19, 116, 4
local pickerGap, screenInset = 6, 8
local pickerScrollWidth = 18

local function fill(parent, layer, color)
    local texture = parent:CreateTexture(nil, layer)
    texture:SetAllPoints()
    texture:SetColorTexture(unpack(color))
    return texture
end

local function mark(frame, width, x, angle)
    local stroke = frame:CreateTexture(nil, "ARTWORK")
    stroke:SetSize(width, 1.4)
    stroke:SetPoint("CENTER", x, 0)
    stroke:SetColorTexture(unpack(colors.gold))
    stroke:SetRotation(angle)
    return stroke
end

local function textOverflows(text, width)
    local measured = ns.RollDisplay.MeasureText(text, text:GetText()) or ns.RollDisplay.LabelWidth(text)
    return measured > width
end

local function fieldState(field)
    field.surface:SetColorTexture(unpack(field.expanded and colors.active or field.hovered and colors.hover or colors.normal))
    field.text:SetTextColor(unpack((field.expanded or field.hovered) and colors.white or colors.gold))
    local angle = field.expanded and math.pi / 4 or -math.pi / 4
    field.arrowLeft:SetRotation(angle)
    field.arrowRight:SetRotation(-angle)
end

local function comparisonHint()
    local hint = sharedMethod("PickerHint")
    if hint and sharedMethod("OpenPicker") then
        local ok, text = pcall(hint, locale.Current())
        if ok and not isSecret(text) and type(text) == "string" then return text end
    end
end

local function compareFonts(owner)
    local open = sharedMethod("OpenPicker")
    if not open or not owner:IsVisible() then return false end
    local allowed, items, code = {}, {}, locale.Current()
    for _, font in ipairs(catalog) do
        if usableFont(font, code) then
            items[#items + 1] = { path = font.path, favorite = db.fontFavorites[font.id] == true }
            allowed[font.id] = font
        end
    end
    if #items == 0 then return false end
    local _, size, flags = readFont(owner.text)
    if not size then return false end
    local active
    local ok, opened = pcall(open, {
        owner = owner, locale = code, choices = items, selected = db.fontID, size = size, flags = flags,
        onSelect = function(path, id)
            if not active or not owner:IsVisible() or activePicker or (InCombatLockdown and InCombatLockdown())
                or sharedMethod("OpenPicker") ~= open
                or code ~= locale.Current() or isSecret(id) or isSecret(path) then return false end
            local font = allowed[id]
            if not font or byID[id] ~= font or path ~= font.path then return false end
            usablePaths[path] = nil
            if not canLoad(path) then return false end
            active = false
            db.fontID = id
            restore(true)
            return true
        end,
    })
    active = ok and not isSecret(opened) and opened == true
    return active
end

function appearance.CreateField(parent, field, width)
    local language = field == "uiLocale"
    local button = CreateFrame("Button", (parent.controlPrefix or parent:GetName()) .. (language and "Language" or "Font"), parent)
    button:SetSize(width, fieldHeight)
    button:RegisterForClicks("LeftButtonUp")
    fill(button, "BACKGROUND", colors.edge)
    local surface = fill(button, "BORDER", colors.normal)
    button.surface = surface
    surface:ClearAllPoints()
    surface:SetPoint("TOPLEFT", 1, -1)
    surface:SetPoint("BOTTOMRIGHT", -1, 1)
    local arrow = CreateFrame("Frame", nil, button)
    arrow:SetSize(12, 12)
    arrow:SetPoint("RIGHT", -4, 0)
    button.arrowLeft, button.arrowRight = mark(arrow, 5, -1.5, 0), mark(arrow, 5, 1.5, 0)
    local label = appearance.Text(parent, nil, "OVERLAY", "GameFontHighlightSmall")
    label:SetTextColor(unpack(colors.gold))
    local value = button:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    value:SetPoint("LEFT", 7, 0)
    value:SetPoint("RIGHT", -19, 0)
    value:SetJustifyH("LEFT")
    value:SetWordWrap(false)
    value:SetMaxLines(1)
    button.text, button.label = value, label
    local original = { readFont(value) }
    local function caption()
        local code, path, font = resolveOrClient(db and db.uiLocale or locale.Client(), db and db.fontID)
        if language then
            for _, entry in ipairs(locale.Languages) do
                if entry[1] == code then return entry[2], path end
            end
        end
        return font and font.name or locale.Text("Game font", "Шрифт игры", code), path
    end
    appearance.Bind(function()
        local text, path = caption()
        value:SetText(text)
        applyFont(value, original, path)
        label:SetText(language and locale.Text("Language", "Язык") or locale.Text("Font", "Шрифт"))
    end)
    button:SetScript("OnEnter", function(self)
        self.hovered = true
        fieldState(self)
        local hint = not language and comparisonHint()
        if not self.expanded and (hint or textOverflows(self.text, self:GetWidth() - 26)) then
            GameTooltip:SetOwner(self, "ANCHOR_TOP")
            GameTooltip:AddLine(self.text:GetText())
            if hint then GameTooltip:AddLine(hint, unpack(colors.white)) end
            appearance.StyleTooltip(GameTooltip, 1)
            GameTooltip:Show()
        end
    end)
    local function leave(self)
        self.hovered = nil
        fieldState(self)
        if GameTooltip:IsOwned(self) then GameTooltip:Hide() end
    end
    button:SetScript("OnLeave", leave)
    button:SetScript("OnHide", leave)
    fieldState(button)
    return button
end

function appearance.CreatePicker(parent, resizeGrip)
    local name = parent:GetName() .. "AppearancePicker"
    local display = ns.RollDisplay
    local panel = display.NewPanel(name, parent, nil, nil, 0.98)
    panel:SetBackdropBorderColor(unpack(colors.edge))
    panel:SetFrameStrata("FULLSCREEN_DIALOG")
    panel:SetClampedToScreen(true)
    panel:EnableMouse(true)
    panel:Hide()
    tinsert(UISpecialFrames, name)

    local scroll = CreateFrame("ScrollFrame", name .. "Scroll", panel)
    local content = CreateFrame("Frame", nil, scroll)
    scroll:SetScrollChild(content)
    panel.scroll = scroll
    local rows = {}
    panel.rows = rows
    local kind, list
    local previewed, launcher, drawnWidth, drawnRows

    local slider = CreateFrame("Slider", name .. "Slider", panel)
    panel.slider = slider
    slider:SetWidth(8)
    slider:SetOrientation("VERTICAL")
    slider:SetValueStep(rowHeight)
    slider:SetObeyStepOnDrag(true)
    slider:EnableMouse(true)
    fill(slider, "BACKGROUND", colors.normal)
    slider:SetThumbTexture("Interface\\Buttons\\UI-ScrollBar-Knob")
    slider:GetThumbTexture():SetSize(8, 12)

    local function scrollArrow(suffix, direction)
        local button = CreateFrame("Button", name .. suffix, panel)
        button:SetSize(14, 14)
        button:RegisterForClicks("LeftButtonUp")
        fill(button, "HIGHLIGHT", { 1, 1, 1, 0.10 })
        local angle = -direction * math.pi / 4
        mark(button, 5, -1.5, angle)
        mark(button, 5, 1.5, -angle)
        button:SetScript("OnClick", function()
            slider:SetValue(scroll:GetVerticalScroll() + direction * rowHeight)
        end)
        return button
    end
    local up, down = scrollArrow("Up", -1), scrollArrow("Down", 1)
    up:SetPoint("TOPRIGHT", -2, -2)
    down:SetPoint("BOTTOMRIGHT", -2, 2)
    slider:SetPoint("TOP", up, "BOTTOM", 0, -1)
    slider:SetPoint("BOTTOM", down, "TOP", 0, 1)
    panel:SetScript("OnMouseWheel", function(_, delta)
        if up:IsShown() then slider:SetValue(scroll:GetVerticalScroll() - delta * rowHeight) end
    end)

    local function fontFor(option)
        if kind == "fontID" and option then return option.key end
        return db.fontID
    end

    local function preview(option)
        local cancelled = previewed and not option
        previewed = option
        if cancelled then restore() end
        if option then apply(option.code, fontFor(option)) end
    end

    local function updateScroll(offset)
        if previewed then preview(nil) end
        local moved = offset ~= scroll:GetVerticalScroll()
        scroll:SetVerticalScroll(offset)
        local bottom = offset + scroll:GetHeight()
        -- ScrollFrame clips pixels, but rows outside the viewport must also
        -- stop receiving input above the picker or over the footer.
        for _, row in ipairs(rows) do
            if moved then
                if row.leftPress then row.leftPress.cancelled = true end
                if row.star.leftPress then row.star.leftPress.cancelled = true end
            end
            row:SetShown(row.option ~= nil and row.top >= offset and row.top + rowHeight <= bottom)
        end
    end
    slider:SetScript("OnValueChanged", function(_, value) updateScroll(value) end)

    local function paint(row)
        row.selected:SetShown(row.isSelected)
        row.hover:SetShown(row.option ~= nil and not not (row.hovered or row.starHovered))
        row.check:SetShown(row.isSelected)
        row.text:SetTextColor(unpack(row.isSelected and colors.gold or colors.white))
        if row.option and row.star:IsShown() then
            local favorite = db.fontFavorites[row.option.key] == true
            row.star.icon:SetTexture(media .. (favorite and "font-star-filled.tga" or "font-star-outline.tga"))
            if favorite then row.star.icon:SetVertexColor(1, 0.85, 0.52, 1)
            else row.star.icon:SetVertexColor(0.68, 0.68, 0.68, 0.85) end
        end
    end

    local function handleRelease(button, row, action)
        display.TrackLeftPress(button, function() return row.option end)
        button:RegisterForClicks("LeftButtonUp")
        button:SetScript("OnClick", function(self, click)
            local press = display.TakeLeftPress(self, click)
            if not panel:IsVisible() or not button:IsVisible() or not row.option or click and click ~= "LeftButton"
                or press and (press.cancelled or press.target ~= row.option) then return end
            action(row.option)
        end)
    end

    local function makeRow()
        local row = CreateFrame("Button", nil, content)
        row.selected = fill(row, "BACKGROUND", colors.active)
        row.hover = fill(row, "HIGHLIGHT", { 1, 1, 1, 0.10 })
        row.check = CreateFrame("Frame", nil, row)
        row.check:SetPoint("LEFT", 3, -1)
        row.check:SetSize(14, 14)
        mark(row.check, 4, -2.5, -math.pi / 4)
        mark(row.check, 7, 1, math.pi / 4):SetPoint("CENTER", 1, 1)
        row.text = row:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
        row.text:SetPoint("LEFT", 21, 0)
        row.text:SetJustifyH("LEFT")
        row.text:SetWordWrap(false)
        row.text:SetMaxLines(1)
        row.original = { readFont(row.text) }

        row.star = CreateFrame("Button", nil, row)
        row.star:SetPoint("RIGHT")
        row.star:SetSize(24, rowHeight)
        row.star.icon = row.star:CreateTexture(nil, "ARTWORK")
        row.star.icon:SetPoint("CENTER")
        row.star.icon:SetSize(14, 14)
        row.star:SetHighlightTexture("Interface\\Buttons\\WHITE8X8")
        row.star:GetHighlightTexture():SetVertexColor(1, 0.8, 0.25, 0.18)
        row.star:Hide()

        row:SetScript("OnEnter", function()
            if not row.option then return end
            row.hovered = true
            paint(row)
            preview(row.option)
            if textOverflows(row.text, row.textWidth) then
                GameTooltip:SetOwner(row, "ANCHOR_TOP")
                GameTooltip:AddLine(row.option.label)
                appearance.StyleTooltip(GameTooltip, 1)
                GameTooltip:Show()
            end
        end)
        row:SetScript("OnLeave", function()
            row.hovered = nil
            paint(row)
            if previewed == row.option and not row.starHovered then preview(nil) end
            if GameTooltip:IsOwned(row) then GameTooltip:Hide() end
        end)
        row:SetScript("OnHide", function()
            row.hovered, row.starHovered = nil, nil
            paint(row)
            if GameTooltip:IsOwned(row) then GameTooltip:Hide() end
        end)
        local function starTooltip(self)
            if not row.option then return end
            GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
            local favorite = db.fontFavorites[row.option.key]
            GameTooltip:AddLine(favorite and locale.Text("Remove favorite", "Убрать из избранного")
                or locale.Text("Add favorite", "Добавить в избранное"))
            GameTooltip:AddLine(row.option.label, unpack(colors.white))
            appearance.StyleTooltip(GameTooltip, 1)
            GameTooltip:Show()
        end
        row.star:SetScript("OnEnter", function(self)
            row.starHovered = true
            paint(row)
            preview(row.option)
            starTooltip(self)
        end)
        local function starLeave(self)
            row.starHovered = nil
            paint(row)
            if previewed == row.option and not row.hovered then preview(nil) end
            if GameTooltip:IsOwned(self) then GameTooltip:Hide() end
        end
        row.star:SetScript("OnLeave", starLeave)
        row.star:SetScript("OnHide", starLeave)
        handleRelease(row, row, function(option)
            -- A face that loaded when the menu opened can fail by mouse-up.
            usablePaths = {}
            local readable, _, face = resolve(option.code, fontFor(option))
            if readable and (kind ~= "fontID" or not option.key or (face and face.id == option.key)) then
                db[kind] = option.key
            end
            previewed = nil
            panel:Hide()
            restore(true)
        end)
        handleRelease(row.star, row, function(option)
            if kind ~= "fontID" or not option.key then return end
            db.fontFavorites[option.key] = not db.fontFavorites[option.key] or nil
            paint(row)
            starTooltip(row.star)
        end)
        return row
    end

    local function layout()
        local isFont = kind == "fontID"
        local screenW, screenH = UIParent:GetWidth(), UIParent:GetHeight()
        local anchorPoint, anchor, relativePoint, x, y = "TOPLEFT", parent, "TOPLEFT", 5, -5
        local outerWidth, room
        if resizeGrip then
            local window = parent:GetParent()
            local scale = UIParent:GetEffectiveScale() / window:GetEffectiveScale()
            screenW, screenH = screenW * scale, screenH * scale
            local left, right, top, bottom = window:GetLeft(), window:GetRight(), window:GetTop(), window:GetBottom()
            outerWidth = math.min(isFont and 380 or 234, screenW - 2 * screenInset)
            room = math.min(screenH - 2 * screenInset, isFont and window:GetHeight()
                or math.max(window:GetHeight(), 2 * padding + 9 * rowHeight))
            anchor, relativePoint, x, y = window, "TOPRIGHT", pickerGap, 0
            if left and right and right + pickerGap + outerWidth > screenW - screenInset then
                local leftRoom = left - pickerGap - screenInset
                local rightRoom = screenW - screenInset - right - pickerGap
                if leftRoom >= outerWidth then
                    anchorPoint, relativePoint, x = "TOPRIGHT", "TOPLEFT", -pickerGap
                elseif math.max(leftRoom, rightRoom) >= 175 then
                    outerWidth = math.max(leftRoom, rightRoom)
                    if leftRoom > rightRoom then
                        anchorPoint, relativePoint, x = "TOPRIGHT", "TOPLEFT", -pickerGap
                    end
                elseif top and bottom then
                    local above = screenH - screenInset - top - pickerGap
                    local below = bottom - screenInset - pickerGap
                    if above >= room or above >= below then
                        anchorPoint, relativePoint, x, y = "BOTTOMRIGHT", "TOPRIGHT", 0, pickerGap
                        room = math.min(room, math.max(above, rowHeight + 2 * padding))
                    else
                        anchorPoint, relativePoint, x, y = "TOPRIGHT", "BOTTOMRIGHT", 0, -pickerGap
                        room = math.min(room, math.max(below, rowHeight + 2 * padding))
                    end
                end
            end
        else
            local parentWidth = parent:GetWidth() or screenW
            outerWidth = math.min(parentWidth - 10, screenW - 10, isFont and 290 or 234)
            room = math.min(screenH - 20, 2 * padding + 10 * rowHeight)
            local left, top, bottom = parent:GetLeft(), parent:GetTop(), parent:GetBottom()
            local fieldLeft, fieldTop, fieldBottom = launcher:GetLeft(), launcher:GetTop(), launcher:GetBottom()
            if left and top and bottom and fieldLeft and fieldTop and fieldBottom then
                x = math.max(5, math.min(fieldLeft - left, parentWidth - outerWidth - 5))
                local above, below = top - fieldTop - 4, fieldBottom - bottom - 4
                if below >= room or below >= above and below >= rowHeight + 2 * padding then
                    y, room = fieldBottom - top - 4, math.min(room, below)
                elseif above >= rowHeight + 2 * padding then
                    anchorPoint, y, room = "BOTTOMLEFT", fieldTop - top + 4, math.min(room, above)
                else
                    room = math.min(room, top - bottom - 10)
                end
            else
                anchor, relativePoint, x, y = launcher, "BOTTOMLEFT", 0, -4
            end
        end
        outerWidth = math.max(1, outerWidth)
        local usable = outerWidth - 2 * padding - pickerScrollWidth
        local columns = isFont and usable >= 2 * cellWidth and 2 or 1
        local rowCount = math.ceil(#list / columns)
        local visible = math.min(rowCount, math.max(1, math.floor((room - 2 * padding) / rowHeight)))
        panel:ClearAllPoints()
        panel:SetPoint(anchorPoint, anchor, relativePoint, x, y)
        local sideFont = isFont and resizeGrip and y == 0
        local height = visible * rowHeight + 2 * padding
        panel.windowEdge = resizeGrip and y == 0 and relativePoint or nil
        return outerWidth, columns, rowCount, visible, sideFont and math.max(height, room) or height
    end

    local function draw(keepScroll)
        local isFont = kind == "fontID"
        local outerWidth, columns, rowCount, visible, height = layout()
        panel:SetSize(outerWidth, height)
        local offset = scroll:GetVerticalScroll()
        if keepScroll and outerWidth == drawnWidth and visible == drawnRows then return end
        drawnWidth, drawnRows = outerWidth, visible
        if previewed then preview(nil) end
        local hasScroll = rowCount > visible
        local width = outerWidth - 2 * padding - (hasScroll and pickerScrollWidth or 0)
        scroll:ClearAllPoints()
        scroll:SetPoint("TOPLEFT", padding, -padding)
        scroll:SetSize(width, visible * rowHeight)
        slider:SetShown(hasScroll and visible > 1)
        up:SetShown(hasScroll)
        down:SetShown(hasScroll)
        up:SetHeight(visible == 1 and 10 or 14)
        down:SetHeight(visible == 1 and 10 or 14)
        panel:EnableMouseWheel(hasScroll)
        slider:SetMinMaxValues(0, math.max(0, rowCount - visible) * rowHeight)
        content:SetSize(width, rowCount * rowHeight)

        local selectedIndex = 1
        for index, option in ipairs(list) do
            if option.key == db[kind] then selectedIndex = index; break end
        end
        local rowWidth = width / columns
        for index, option in ipairs(list) do
            local row = rows[index] or makeRow()
            rows[index] = row
            if row.leftPress then row.leftPress.cancelled = true end
            if row.star.leftPress then row.star.leftPress.cancelled = true end
            row.option, row.isSelected = option, index == selectedIndex
            row.hovered, row.starHovered = nil, nil
            row:ClearAllPoints()
            row.top = math.floor((index - 1) / columns) * rowHeight
            row:SetPoint("TOPLEFT", ((index - 1) % columns) * rowWidth, -row.top)
            row:SetSize(rowWidth, rowHeight)
            local hasStar = isFont and option.key ~= nil
            row.textWidth = rowWidth - 21 - (hasStar and 25 or 5)
            row.text:ClearAllPoints()
            row.text:SetPoint("LEFT", 21, 0)
            row.text:SetPoint("RIGHT", hasStar and -25 or -5, 0)
            row.text:SetText(option.label)
            local _, path = resolve(option.labelCode or option.code, fontFor(option))
            applyFont(row.text, row.original, path)
            row.star:SetShown(hasStar)
            paint(row)
        end
        for index = #list + 1, #rows do
            rows[index]:Hide()
            rows[index].option = nil
        end
        local selectedOffset = (math.floor((selectedIndex - 1) / columns) - math.floor(visible / 2)) * rowHeight
        return math.max(0, math.min((rowCount - visible) * rowHeight, keepScroll and offset or selectedOffset))
    end

    panel:SetScript("OnShow", function(self)
        activePicker = self
        self:RegisterEvent("GLOBAL_MOUSE_DOWN")
        self:RegisterEvent("DISPLAY_SIZE_CHANGED")
        self:RegisterEvent("UI_SCALE_CHANGED")
    end)
    panel:SetScript("OnHide", function(self)
        if resizeGrip then parent:GetParent():EndOptionsPreview() end
        if activePicker == self then activePicker = nil end
        self:UnregisterEvent("GLOBAL_MOUSE_DOWN")
        self:UnregisterEvent("DISPLAY_SIZE_CHANGED")
        self:UnregisterEvent("UI_SCALE_CHANGED")
        if launcher then
            launcher.expanded = nil
            fieldState(launcher)
        end
        if previewed then preview(nil) end
        if self:IsShown() then self:Hide() end
    end)
    panel:SetScript("OnEvent", function(self, event)
        if event ~= "GLOBAL_MOUSE_DOWN" then self:Hide(); return end
        if not display.MouseFocusMatches(function(focus)
            return focus == self or focus == launcher or focus == resizeGrip
        end) then self:Hide() end
    end)
    function panel:Relayout()
        if not self:IsShown() then return end
        local position = draw(true)
        if not position then return end
        slider:SetValue(position)
        updateScroll(position)
    end
    function panel:Toggle(fieldButton, field)
        if not db then return end
        local compare = field == "fontID" and IsShiftKeyDown and IsShiftKeyDown() and sharedMethod("OpenPicker")
        if activePicker and activePicker ~= self then activePicker:Hide() end
        if self:IsShown() then
            local same = launcher == fieldButton
            self:Hide()
            if same and not compare then return end
        end
        if GameTooltip:IsOwned(fieldButton) then GameTooltip:Hide() end
        if compare and compareFonts(fieldButton) then return end
        launcher, kind, list = fieldButton, field, choices(field)
        launcher.expanded = true
        fieldState(launcher)
        local position = draw()
        self:Show()
        slider:SetValue(position)
        updateScroll(position)
    end
    return panel
end
