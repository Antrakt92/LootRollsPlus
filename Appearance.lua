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
local db, changed, effectivePath, probe, probeFont, activePicker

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
    local provider = _G.AntraktFonts
    if type(provider) ~= "table" or type(provider.GetCatalog) ~= "function" then return end
    local data = provider.GetCatalog()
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
    return records, ids
end

local function nativeCovers(code)
    return not scripts[code] or locale.Client() == code
end

local function effectiveFont(region, path, size)
    local actual, actualSize = region:GetFont()
    return type(actual) == "string" and actual:lower():gsub("/", "\\") == path:lower():gsub("/", "\\")
        and actualSize == size
end

local function applyFont(region, original, path)
    path = path or original[1]
    local ok = pcall(region.SetFont, region, path, original[2], original[3])
    return ok and effectiveFont(region, path, original[2])
end

function appearance.Track(region)
    if not region or not region.GetFont or not region.SetFont then return region end
    if not textRegions[region] then
        local path, size, flags = region:GetFont()
        if type(path) == "string" and type(size) == "number" then
            local original = { path, size, flags }
            textRegions[region] = original
            if effectivePath then applyFont(region, original, effectivePath) end
        end
    end
    return region
end

function appearance.Text(parent, ...)
    return appearance.Track(parent:CreateFontString(...))
end

local function restoreTooltip(tooltip)
    local originals = tooltipFonts[tooltip]
    for region, font in pairs(originals) do
        applyFont(region, font)
        originals[region] = nil
    end
end

function appearance.StyleTooltip(tooltip, firstLine)
    if not effectivePath then return end
    local originals = tooltipFonts[tooltip]
    if not originals then
        originals = {}
        tooltipFonts[tooltip] = originals
        tooltip:HookScript("OnHide", restoreTooltip)
        if hooksecurefunc then
            hooksecurefunc(tooltip, "ClearLines", restoreTooltip)
            hooksecurefunc(tooltip, "SetOwner", restoreTooltip)
        end
    end
    for i = firstLine, tooltip:NumLines() do
        local left, right = tooltip:GetLeftLine(i), tooltip:GetRightLine(i)
        for _, region in pairs({ left, right }) do
            if not originals[region] then
                local path, size, flags = region:GetFont()
                if type(path) == "string" and type(size) == "number" then originals[region] = { path, size, flags } end
            end
            if originals[region] then applyFont(region, originals[region], effectivePath) end
        end
    end
end

function appearance.Bind(update)
    bindings[#bindings + 1] = update
    update()
end

local function canLoad(path)
    if usablePaths[path] then return true end
    if not probe then
        local frame = CreateFrame("Frame", nil, UIParent)
        frame:Hide()
        probe = frame:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
        probeFont = { probe:GetFont() }
    end
    local ok = pcall(probe.SetFont, probe, path, 12, "")
    local loaded = ok and effectiveFont(probe, path, 12)
    if probeFont[1] then applyFont(probe, probeFont) end
    if loaded then usablePaths[path] = true end
    return loaded
end

local function compatible(font, code)
    return font and supports(font, code) and supports(font, locale.Client())
end

local function resolve(code, id)
    local font = byID[id]
    if compatible(font, code) and canLoad(font.path) then return true, font.path, font end
    if nativeCovers(code) then return true end
    for _, candidate in ipairs(gameFonts) do
        if candidate.fallback == code and compatible(candidate, code) and canLoad(candidate.path) then
            return true, candidate.path, candidate
        end
    end
    for _, candidate in ipairs(catalog) do
        if compatible(candidate, code) and canLoad(candidate.path) then return true, candidate.path, candidate end
    end
    return false
end

local function apply(code, id)
    local readable, path, font = resolve(code, id)
    if not readable then
        code = locale.Client()
        readable, path, font = resolve(code, id)
    end
    -- Faces with only partial Latin coverage omit punctuation such as the middle dot.
    local basic = font and not font.latin and font.latinLocales and font.latinLocales.enUS or nil
    if code == locale.Current() and path == effectivePath and basic == locale.basicPunctuation then return end
    locale.Set(code, basic)
    if path ~= effectivePath then
        for tooltip in pairs(tooltipFonts) do restoreTooltip(tooltip) end
        effectivePath = path
        for region, original in pairs(textRegions) do
            if not applyFont(region, original, path) then applyFont(region, original) end
        end
    end
    for _, update in ipairs(bindings) do update() end
    changed()
end

local function restore()
    apply(db.uiLocale or locale.Client(), db.fontID)
end

function appearance.Refresh()
    local ok, records, ids = pcall(readCatalog)
    catalog, byID = ok and records or {}, ok and ids or {}
    usablePaths = {}
    for _, font in ipairs(gameFonts) do byID[font.id] = font end
    if activePicker then activePicker:Hide() end
    if db then restore() end
end

function appearance.Init(settings, onChanged)
    db, changed = settings, onChanged
    if not locale.IsSupported(db.uiLocale) then db.uiLocale = nil end
    if type(db.fontID) ~= "string" then db.fontID = nil end
    appearance.Refresh()
end

local function choices(kind)
    local T = locale.Text
    if kind == "uiLocale" then
        local list = { { label = T("Game language", "Язык игры"), code = locale.Client() } }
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
    for _, fonts in ipairs({ gameFonts, catalog }) do
        for _, font in ipairs(fonts) do
            if compatible(font, code) and canLoad(font.path) then
                list[#list + 1] = { key = font.id, code = code, label = font.name }
            end
        end
    end
    return list
end

-- The sample stays in place on hover, so previewing a wider font cannot move the choice under the pointer.
function appearance.CreatePicker(parent, createButton)
    local name = parent:GetName() .. "AppearancePicker"
    local display = ns.RollDisplay
    local panel = display.NewPanel(name, parent, nil, nil, 0.98)
    panel:SetFrameStrata("FULLSCREEN_DIALOG")
    panel:SetWidth(250)
    panel:SetClampedToScreen(true)
    panel:EnableMouse(true)
    panel:EnableMouseWheel(true)
    panel:Hide()
    tinsert(UISpecialFrames, name)
    local heading = appearance.Text(panel, nil, "OVERLAY", "GameFontNormalSmall")
    heading:SetPoint("TOPLEFT", 8, -8)
    local sample = panel:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    sample:SetPoint("BOTTOMLEFT", 8, 8)
    sample:SetPoint("RIGHT", -8, 0)
    sample:SetJustifyH("LEFT")
    sample:SetWordWrap(false)
    local fallback = { sample:GetFont() }
    local rows, kind, list, offset, selected = {}, nil, {}, 0, nil
    local previewed
    local function optionFont(option)
        if kind == "fontID" and option then return option.key end
        return db.fontID
    end
    local function preview(option)
        local cancelled = previewed and not option
        previewed = option
        if cancelled then restore() end
        local code = option and option.code or locale.Current()
        local id = optionFont(option)
        if option then apply(code, id) end
        local _, path = resolve(code, id)
        if fallback[1] then applyFont(sample, fallback, path) end
        local T = locale.Text
        local separator = locale.Separator(code)
        sample:SetText(T("History", "История", code) .. separator
            .. T("Need", "Нужда", code) .. " 96" .. separator .. T("Greed", "Алчность", code) .. " 64")
    end
    local pageText = appearance.Text(panel, nil, "OVERLAY", "GameFontHighlightSmall")
    pageText:SetPoint("TOPRIGHT", -61, -9)
    local previous = createButton("<", panel)
    previous:SetPoint("TOPRIGHT", -32, -4)
    local nextPage = createButton(">", panel)
    nextPage:SetPoint("TOPRIGHT", -5, -4)
    local function draw()
        preview(nil)
        panel:SetHeight(50 + 19 * math.min(#rows, #list - offset))
        local pages = math.max(1, math.ceil(#list / #rows))
        pageText:SetText(pages > 1 and (offset / #rows + 1) .. "/" .. pages or "")
        previous:SetShown(offset > 0)
        nextPage:SetShown(offset + #rows < #list)
        for i, button in ipairs(rows) do
            local option = list[offset + i]
            button.option = option
            button:SetShown(option ~= nil)
            if option then
                local text = option == selected and "> " .. option.label or option.label
                button.text:SetText(text)
                local _, path = resolve(option.code, optionFont(option))
                if button.originalFont[1] then applyFont(button.text, button.originalFont, path) end
            end
        end
    end
    local function step(direction)
        offset = math.max(0, math.min(math.floor((#list - 1) / #rows) * #rows, offset + direction * #rows))
        draw()
    end
    for i = 1, 8 do
        local button = createButton("", panel)
        button:SetPoint("TOPLEFT", 6, -25 - (i - 1) * 19)
        button:SetWidth(238)
        button.text:ClearAllPoints()
        button.text:SetPoint("LEFT", 5, 0)
        button.text:SetPoint("RIGHT", -5, 0)
        button.text:SetJustifyH("LEFT")
        button.text:SetWordWrap(false)
        button.originalFont = textRegions[button.text] or { button.text:GetFont() }
        textRegions[button.text] = nil
        button:HookScript("OnEnter", function(self) preview(self.option) end)
        button:HookScript("OnLeave", function() preview(nil) end)
        display.TrackLeftPress(button, function(self) return self.option end)
        button:RegisterForClicks("LeftButtonUp")
        button:SetScript("OnClick", function(self, click)
            local press = display.TakeLeftPress(self, click)
            if not panel:IsVisible() or not self.option or click and click ~= "LeftButton"
                or press and (press.cancelled or press.target ~= self.option) then return end
            db[kind] = self.option.key
            previewed = nil
            panel:Hide()
            restore()
        end)
        rows[i] = button
    end
    previous:SetScript("OnClick", function() step(-1) end)
    nextPage:SetScript("OnClick", function() step(1) end)
    panel:SetScript("OnMouseWheel", function(_, delta) step(delta > 0 and -1 or 1) end)
    panel:SetScript("OnShow", function(self)
        activePicker = self
        self:RegisterEvent("GLOBAL_MOUSE_DOWN")
    end)
    panel:SetScript("OnHide", function(self)
        if activePicker == self then activePicker = nil end
        self:UnregisterEvent("GLOBAL_MOUSE_DOWN")
        if previewed then preview(nil) end
        if self:IsShown() then self:Hide() end
    end)
    panel:SetScript("OnEvent", function(self)
        for _, focus in ipairs(GetMouseFoci()) do
            while focus do
                if focus == self or focus == self.launcher then return end
                focus = focus:GetParent()
            end
        end
        self:Hide()
    end)
    function panel:Toggle(launcher, field, title)
        if not db then return end
        if activePicker and activePicker ~= self then activePicker:Hide() end
        if self:IsShown() and self.launcher == launcher then self:Hide(); return end
        if previewed then preview(nil) end
        self.launcher, kind, list, offset = launcher, field, choices(field), 0
        selected = list[1]
        for i, option in ipairs(list) do
            if option.key == db[kind] then
                selected = option
                offset = math.floor((i - 1) / #rows) * #rows
                break
            end
        end
        heading:SetText(title)
        self:ClearAllPoints()
        self:SetPoint("TOPLEFT", launcher, "BOTTOMLEFT", 0, -3)
        draw()
        self:Show()
    end
    return panel
end
