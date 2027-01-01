local _, ns = ...
local display = ns.RollDisplay
local Label = display.Label
local finite = ns.IsFiniteNumber

local HOVER_OPACITY = 96

local function text(parent, font)
    return ns.Appearance.Text(parent, nil, "OVERLAY", font or "GameFontHighlightSmall")
end
local function texture(parent, path, size)
    local icon = parent:CreateTexture(nil, "OVERLAY")
    icon:SetSize(size, size)
    icon:SetTexture(path)
    return icon
end
local items = {
    {"INV_Sword_04", "0070dd", "Sword", "Меч", "need", 87, "Mira", "MAGE"},
    {"INV_Misc_Cape_18", "1eff00", "Cloak", "Плащ", "greed", 61, "Tor", "WARRIOR"},
    {"INV_Jewelry_Ring_04", "a335ee"},
}
local function CreateSampleRows(panel, count)
    panel.rows = {}
    for j = 1, count do
        local item = items[j]
        local row = CreateFrame("Frame", nil, panel)
        panel.rows[j] = row
        row.rim = row:CreateTexture(nil, "ARTWORK")
        row.rim:SetAllPoints()
        local color = item[2]
        row.rim:SetColorTexture(tonumber(color:sub(1,2),16)/255, tonumber(color:sub(3,4),16)/255, tonumber(color:sub(5),16)/255, 1)
        row.icon = texture(row, "Interface\\Icons\\" .. item[1], 15)
        row.icon:SetPoint("CENTER")
        if j < 3 then
            row.label = text(row)
            row.label:SetPoint("LEFT", row, "RIGHT", 5, 0)
            row.label:SetJustifyH("LEFT")
            row.label:SetWordWrap(false)
            row.player = text(row)
            row.class = row:CreateTexture(nil, "OVERLAY")
            row.class:SetSize(13, 13)
            row.unknown = text(row)
            row.unknown:SetText("?")
            row.unknown:SetPoint("CENTER", row.class, "CENTER")
            row.score = text(row)
            row.score:SetPoint("RIGHT", row.class, "LEFT", -4, 0)
            row.label:SetPoint("RIGHT", row.score, "LEFT", -4, 0)
        end
    end
end

local function FillSampleRow(ui, panel, j, dy, compact, quality, fresh, lock)
    local row, item = panel.rows[j], items[j]
    if row.label then
        local name = fresh and (j == 1 and Label("New group", "Новая группа") or Label("Previous group", "Прошлая группа"))
            or Label(item[3], item[4])
        row.label:SetText((compact or quality) and "" or display.Tint(name, "ff" .. (fresh and (j == 1 and "ffda84" or "929ba6") or item[2])))
        local playerInset = lock and 51 or 41
        row.class:SetPoint("RIGHT", panel, "RIGHT", -playerInset, dy)
        row.player:SetPoint("LEFT", row.class, "RIGHT", 3, 0)
        row.player:SetText(display.ColoredName(item[7], item[8]))
        row.player:SetShown(not quality)
        display.SetClassIcon(row.class, row.unknown, not quality and item[7] or nil, not quality and item[8] or nil)
        row.score:SetText(quality and "" or ui.RollText(item[5], item[6]))
    end
end

-- One mouse-transparent example for the whole page. It never uses live roll rows.
local function AddSettingPreview(ui, main, controls, checks, listen, reset)
    local box = display.NewPanel("LootRollsPlusSettingPreview", controls, 300, 100, 0.97)
    box:Hide()
    box:SetFrameStrata("TOOLTIP")
    box:SetClampedToScreen(true)
    box:SetBackdropBorderColor(unpack(display.ControlColors.edge))
    local hint = text(box, "GameFontNormalSmall")
    hint:SetPoint("TOPLEFT", 9, -8)
    hint:SetPoint("TOPRIGHT", -9, -8)
    hint:SetJustifyH("LEFT")
    local scenery = box:CreateTexture(nil, "ARTWORK")
    scenery:SetTexture("Interface\\Icons\\INV_Misc_Map_01")
    scenery:SetTexCoord(0.1, 0.9, 0.35, 0.65)
    scenery:SetPoint("BOTTOMLEFT", 9, 8)
    scenery:SetPoint("BOTTOMRIGHT", -9, 8)
    scenery:SetHeight(49)
    box.samples = {}
    for i = 1, 2 do
        local panel = display.NewPanel(nil, box, 200, 21)
        box.samples[i] = panel
        panel:SetBackdropBorderColor(unpack(display.ControlColors.edge))
        panel.state = text(box)
        CreateSampleRows(panel, 3)
        panel.grip = texture(panel, "Interface\\ChatFrame\\UI-ChatIM-SizeGrabber-Up", 12)
        panel.grip:SetPoint("BOTTOMRIGHT")
    end
    local off, on = unpack(box.samples)
    local pointer = CreateFrame("Frame", nil, box)
    pointer:SetSize(20, 20)
    local hand = texture(pointer, "Interface\\CURSOR\\Point", 20)
    hand:SetPoint("CENTER")
    local hints = {
        compactItems = {"Hover over the icon for item details.", "Наведите на значок, чтобы увидеть предмет."},
        hoverShade = {"On hover, opacity rises to at least 96%.", "При наведении фон становится плотнее, до 96%."},
        tintItems = {"The icon border shows item quality.", "Цвет рамки значка показывает качество предмета."},
        lockList = {"Prevents moving and resizing.", "Запрещает перемещение и изменение размера окна."},
        winSound = {"Plays when you win a roll. Click Listen to try it.", "Звучит при вашей победе. Нажмите «Послушать» для проверки."},
        reset = {"Restores both list widths and automatic height.", "Возвращает исходную ширину обоих видов списка и автоматическую высоту."},
    }
    local function hover(active)
        local opacity = active and HOVER_OPACITY or box.opacity
        on:SetBackdropColor(0.025, 0.04, 0.065, opacity / 100)
        local state = active and Label("Mouse over", "Курсор на окне") or Label("Mouse away", "Курсор вне окна")
        on.state:SetText(state .. "   " .. opacity .. "%")
    end
    local function animate(self, elapsed)
        self.time = (self.time + elapsed) % 2.8
        local returning = self.time >= 1.4
        local t = math.min((self.time % 1.4) / 0.52, 1)
        local progress = t * t * (3 - 2 * t)
        if returning == (self.key == "lockList") then progress = 1 - progress end
        local offset = math.floor(progress * 34 + 0.5)
        if self.offset ~= offset then
            self.offset = offset
            if self.key == "lockList" then
                off:SetPoint("BOTTOMLEFT", box, "BOTTOMLEFT", self.inset + offset, 40)
                pointer:SetPoint("CENTER", off, "RIGHT", -15, -6)
            else
                pointer:SetPoint("CENTER", on, "TOPRIGHT", -134, 13 - offset)
            end
        end
        if self.key ~= "lockList" then
            local inside = offset > 13
            if self.inside ~= inside then
                self.inside = inside
                hover(inside)
            end
        end
    end
    local function draw(key)
        local single = key == "hoverShade"
        local quality, lock = key == "tintItems", key == "lockList"
        local fresh = key == "freshGroup"
        local compare = key ~= "winSound" and key ~= "reset"
        scenery:SetShown(key == "hoverShade")
        pointer:SetShown(single or lock)
        local inset = 0
        for i, panel in ipairs(box.samples) do
            local visible = compare and (not single or i == 2)
            panel:SetShown(visible)
            panel.state:SetShown(visible)
            panel.state:SetText(i == 1 and Label("Disabled", "Выкл.") or Label("Enabled", "Вкл."))
            panel.state:SetTextColor(unpack(i == 1 and display.ControlColors.white or display.ControlColors.gold))
            inset = math.max(inset, display.LabelWidth(panel.state) + 18)
        end
        if not compare then return 0 end
        box.inset = single and 9 or inset
        local height = single and 49 or quality and 36 or lock and 27 or 46
        local width = box:GetWidth() - box.inset - 9
        local lowerHeight = fresh and 26 or height
        for i, panel in ipairs(box.samples) do
            local compact = key == "compactItems" and i == 2
            local y = i == 1 and lowerHeight + 13 or 8
            panel:ClearAllPoints()
            panel:SetPoint("BOTTOMLEFT", box, "BOTTOMLEFT", box.inset, y)
            panel:SetSize(width - (compact and 73 or lock and 34 or 0), i == 2 and lowerHeight or height)
            panel:SetBackdropColor(0.04, 0.065, 0.10, 1)
            panel.state:ClearAllPoints()
            panel.state:SetPoint("LEFT", box, "BOTTOMLEFT", 9, single and height + 19 or y + panel:GetHeight() / 2)
            panel.grip:SetShown(lock and i == 1)
            for j, row in ipairs(panel.rows) do
                local visible = quality or j == 1 or (j == 2 and not lock and not (fresh and i == 2))
                row:SetShown(visible)
                row:SetSize(quality and 26 or 17, quality and 26 or 17)
                row.icon:SetSize(quality and 22 or 15, quality and 22 or 15)
                row.rim:SetShown(quality and i == 2)
                local dy = (lock or (fresh and i == 2)) and 0 or j == 1 and 10 or -10
                row:ClearAllPoints()
                if quality then
                    row:SetPoint("CENTER", panel, "CENTER", (j - 2) * 46, 0)
                else
                    row:SetPoint("LEFT", panel, "LEFT", 5, dy)
                end
                FillSampleRow(ui, panel, j, dy, compact, quality, fresh, lock)
            end
        end
        if single or lock then
            box.inside, box.offset, box.time = nil, nil, single and 0.55 or 0
            box:SetScript("OnUpdate", animate)
            animate(box, 0)
        end
        return single and height + 24 or height + lowerHeight + 5
    end
    local function open(button)
        local key = button.previewKey
        box.owner, box.key = button, key
        box:SetScript("OnUpdate", nil)
        box.opacity = ui.db.listOpacity < HOVER_OPACITY and ui.db.listOpacity or 62
        box:SetWidth(math.max(300, main:GetWidth()))
        local message
        if key == "freshGroup" then
            message = Label("On joining a new group", "При вступлении в новую группу") .. "\n"
                .. Label("Previous rolls stay in History.", "Прошлые броски остаются в истории.")
        elseif key == "hoverShade" and ui.db.listOpacity >= HOVER_OPACITY then
            message = Label("Demo", "Пример") .. " 62% - 96%\n" .. Label("Already at 96% or higher. Lower opacity in Style to see the effect.",
                "Уже 96% или выше. Уменьшите непрозрачность в оформлении, чтобы увидеть разницу.")
        else
            message = Label(unpack(hints[key]))
        end
        hint:SetText(message)
        local exampleHeight = draw(key)
        local height = ns.ReadAPI(hint.GetStringHeight, hint)
        box:SetHeight(exampleHeight + (exampleHeight > 0 and 23 or 16) + (finite(height) and height > 0 and height or 28))
        box:ClearAllPoints()
        local bottom = main:GetBottom()
        if finite(bottom) and bottom < box:GetHeight() + 6 then
            box:SetPoint("BOTTOMRIGHT", main, "TOPRIGHT", 0, 5)
        else
            box:SetPoint("TOPRIGHT", main, "BOTTOMRIGHT", 0, -5)
        end
        box:Show()
    end
    local function close(button)
        if box.owner ~= button then return end
        box.owner = nil
        box:SetScript("OnUpdate", nil)
        box:Hide()
    end
    local function attach(button, key)
        button.previewKey = key
        button:HookScript("OnEnter", open)
        button:HookScript("OnLeave", close)
        button:HookScript("OnHide", close)
    end
    for key, button in pairs(checks) do attach(button, key) end
    attach(listen, "winSound")
    attach(reset, "reset")
end

function ns.CreateOptions(ui, main, hist, details)
    local L, MAIN_WIDTH = ui.labels, ui.mainWidth
    local optBtn, grip = ui.optBtn, main.resize

    function main:ToggleOptions()
        if main.options:IsShown() then
            local restore = main.options.returnTo
            if restore then hist.Toggle(restore == "summary") else main.options:Hide() end
        else
            main.options.returnTo = hist:IsShown() and (hist.totals and "summary" or "history") or nil
            if hist:IsShown() then main.options.savedSearch = hist:SaveSearch() end
            hist:Hide()
            main:Show()
            main.options:Show()
        end
    end

    main.displayControls = {}

    function main:RefreshDisplayControls()
        if not ui.db then return end
        for _, controls in ipairs(self.displayControls) do
            for mode, button in pairs(controls.modes) do button:SetChecked(mode == ui.db.windowMode) end
            controls.minimap:SetChecked(ui.db.showMinimapButton == true)
            controls.alert:SetChecked(ui.db.highlightNeed == true)
            if self:ShowsLiveRolls() then controls.alert:Enable() else controls.alert:Disable() end
            if controls.live then
                controls.live:SetChecked(self:ShowsLiveRolls())
                if ui.db.windowMode == "active" then controls.live:Disable() else controls.live:Enable() end
            end
        end
    end

    function main:SetWindowMode(mode)
        if not ui.db then return end
        local previous, wasLive = ui.db.windowMode, self:ShowsLiveRolls()
        ui.db.windowMode, ui.db.hidden = mode, false
        local live = self:ShowsLiveRolls()
        if live ~= wasLive then
            ui.liveDemo = nil
            ns.LiveSource:SetEnabled(live)
        end
        if ui.worldReady and mode ~= previous then ui.RenderLiveRolls() end
        self:RefreshDisplayControls()
        ui.UpdateVisibility()
    end

    function main:CreateDisplayControls(parent, anchor, point, x, y)
        local prefix = parent.controlPrefix or parent:GetName()
        local heading = ns.Appearance.Text(parent, nil, "OVERLAY", "GameFontNormalSmall")
        heading:SetPoint("TOPLEFT", anchor, point, x, y)
        ns.Appearance.Bind(function() heading:SetText(L.windowDisplay) end)
        local controls = { heading = heading, modes = {} }
        local modes = {
            { "always", "always" },
            { "group", "inGroup" },
            { "active", "activeOnly" },
        }
        local previousLabel
        for _, option in ipairs(modes) do
            local mode, text = option[1], option[2]
            local button = CreateFrame("CheckButton", prefix .. "Mode_" .. mode, parent, "UIRadioButtonTemplate")
            button:SetSize(18, 18)
            if previousLabel then
                button:SetPoint("LEFT", previousLabel, "RIGHT", 12, 0)
            else
                button:SetPoint("TOPLEFT", heading, "BOTTOMLEFT", 0, -2)
            end
            local label = ns.Appearance.Text(button, nil, "OVERLAY", "GameFontHighlightSmall")
            label:SetPoint("LEFT", button, "RIGHT", 3, 0)
            label:SetWordWrap(false)
            ns.Appearance.Bind(function()
                label:SetText(L[text])
                button:SetHitRectInsets(0, -display.LabelWidth(label) - 3, 0, 0)
            end)
            button:SetScript("OnClick", function() self:SetWindowMode(mode) end)
            controls.modes[mode] = button
            button.caption = label
            previousLabel = label
        end

        local minimap = CreateFrame("CheckButton", prefix .. "Minimap", parent, "UICheckButtonTemplate")
        minimap:SetSize(20, 20)
        minimap:SetPoint("TOPLEFT", controls.modes.always, "BOTTOMLEFT", -2, -2)
        local label = ns.Appearance.Text(minimap, nil, "OVERLAY", "GameFontHighlightSmall")
        label:SetPoint("LEFT", minimap, "RIGHT", 2, 0)
        minimap:SetScript("OnClick", function(button)
            if not ui.db then return end
            ui.db.showMinimapButton = not not button:GetChecked()
            self:UpdateMinimapButton()
            self:RefreshDisplayControls()
        end)
        controls.minimap = minimap

        local alert = CreateFrame("CheckButton", prefix .. "FirstNeed", parent, "UICheckButtonTemplate")
        controls.alert = alert
        alert:SetSize(20, 20)
        alert:SetPoint("LEFT", minimap, "LEFT", 169, 0)
        local alertLabel = ns.Appearance.Text(alert, nil, "OVERLAY", "GameFontHighlightSmall")
        alertLabel:SetPoint("LEFT", alert, "RIGHT", 2, 0)
        alertLabel:SetWordWrap(false)
        label:SetWordWrap(false)
        ns.Appearance.Bind(function()
            local function fit(button, text, caption, limit, fallback)
                local width = display.MeasureText(text, caption)
                if width and width > limit then
                    caption = fallback
                    width = display.MeasureText(text, caption)
                end
                text:SetText(caption)
                -- Measurements can change as a hidden settings page acquires its final scale.
                -- Give the label its full column, keeping the hit area close to the text.
                text:SetJustifyH("LEFT")
                text:SetWidth(limit)
                width = math.min(limit, (width and width > 0 and width or display.LabelWidth(text)) + 2)
                button:SetHitRectInsets(0, -width - 2, 0, 0)
            end
            fit(alert, alertLabel, Label("First Need", "Первый Need"), 100, "1 " .. Label("Need", "Нужда"))
            fit(minimap, label, L.showMinimap, 141, Label("Minimap", "Миникарта"))
        end)
        alert:SetScript("OnEnter", function(button)
            GameTooltip:SetOwner(button, "ANCHOR_RIGHT")
            GameTooltip:AddLine(Label("Highlight the first Need until you vote.",
                "Подсветить первый Need до твоего выбора."), 1, 1, 1, true)
            ns.Appearance.StyleTooltip(GameTooltip, 1)
            GameTooltip:Show()
        end)
        alert:SetScript("OnLeave", ui.ReleaseTooltip)
        alert:SetScript("OnHide", ui.ReleaseTooltip)
        alert:SetScript("OnClick", function(button)
            if not ui.db or not self:ShowsLiveRolls() then return end
            ui.db.highlightNeed = button:GetChecked() == true
            self:RefreshDisplayControls()
            if ui.worldReady then ui.RenderLiveRolls() end
        end)
        parent.displayControls = controls
        tinsert(self.displayControls, controls)
        return controls
    end

    function main:CreateAppearanceControls(parent, anchor, inline)
        local owner = inline and self.options or parent
        local picker = ns.Appearance.CreatePicker(owner, inline and grip)
        local language = ns.Appearance.CreateField(parent, "uiLocale", inline and 84 or 180)
        local font = ns.Appearance.CreateField(parent, "fontID", inline and 84 or 180)
        if inline then
            owner.language, owner.fontField = language, font
            font:SetPoint("TOPRIGHT", parent, "TOPRIGHT", -10, -106)
            language:SetPoint("RIGHT", font, "LEFT", -5, 0)
            language.label:SetPoint("BOTTOMLEFT", language, "TOPLEFT", 0, 2)
            font.label:SetPoint("BOTTOMLEFT", font, "TOPLEFT", 0, 2)
        else
            language:SetPoint("TOPLEFT", anchor, "BOTTOMLEFT", 96, -14)
            font:SetPoint("TOPLEFT", language, "BOTTOMLEFT", 0, -6)
            language.label:SetPoint("RIGHT", language, "LEFT", -10, 0)
            font.label:SetPoint("RIGHT", font, "LEFT", -10, 0)
        end
        language:SetScript("OnClick", function(button) picker:Toggle(button, "uiLocale") end)
        font:SetScript("OnClick", function(button) picker:Toggle(button, "fontID") end)
        owner.appearancePicker = picker
    end

    do
        local palette = {
            -- Keep the original eight saved color indices stable.
            {0, 0, 0}, {0.11, 0.15, 0.21}, {0.16, 0.24, 0.29}, {0.12, 0.29, 0.25},
            {0.28, 0.18, 0.32}, {0.37, 0.18, 0.14}, {0.68, 0.51, 0.24}, {0.65, 0.72, 0.78},
            {12/255, 19/255, 27/255}, {82/255, 97/255, 112/255}, {23/255, 15/255, 11/255},
            {23/255, 51/255, 47/255}, {161/255, 133/255, 83/255}, {141/255, 88/255, 103/255},
            {9/255, 9/255, 9/255},
        }
        local presets = {
            {name = "Midnight", listBackground = 2, listBorder = 1, listOpacity = 96, listEdge = 8},
            {name = "Minimal", listBackground = 1, listBorder = 0, listOpacity = 62, listEdge = 1},
            {name = "Blizzard", listBackground = 11, listBorder = 2, listOpacity = 98, listEdge = 7},
        }
        local function applyPreset(p)
            ui.db.listBackground, ui.db.listEdge = p.listBackground, p.listEdge
            ui.db.listOpacity, ui.db.listBorder = p.listOpacity, p.listBorder
        end
        local borders = { [0] = {"None", "Нет"}, {"Thin", "Тонкая"}, {"Thick", "Толстая"} }

        local function decorate(panel, ruleLayer)
            panel.rule = panel:CreateTexture(nil, ruleLayer)
            panel.rule:SetPoint("TOPLEFT", 5, -20)
            panel.rule:SetPoint("TOPRIGHT", -5, -20)
            panel.rule:SetHeight(1)
            panel.band = panel:CreateTexture(nil, "BORDER")
            panel.band:SetPoint("TOPLEFT", 2, -2)
            panel.band:SetPoint("TOPRIGHT", -2, -2)
            panel.band:SetHeight(18)
            panel.corners = {}
            for _, corner in ipairs({"TOPLEFT", "TOPRIGHT", "BOTTOMLEFT", "BOTTOMRIGHT"}) do
                for _, horizontal in ipairs({true, false}) do
                    local part = panel:CreateTexture(nil, "ARTWORK")
                    part:SetPoint(corner)
                    part:SetSize(horizontal and 9 or 2, horizontal and 2 or 9)
                    panel.corners[#panel.corners + 1] = part
                end
            end
        end
        decorate(main, "BORDER")

        local function paint(panel, style, auxiliary, hovered)
            local bg = palette[style.listBackground] or palette[1]
            local edge = palette[style.listEdge] or palette[1]
            local size = style.listBorder
            local opacity = hovered and math.max(HOVER_OPACITY, style.listOpacity) or style.listOpacity
            local alpha = auxiliary and 0.96 or opacity / 100
            local shade = auxiliary and 0.42 or 1
            if auxiliary and size == 0 then size, edge = 1, display.ControlColors.edge end
            display.SetPanelBorder(panel, math.max(1, size))
            panel:SetBackdropColor(bg[1] * shade, bg[2] * shade, bg[3] * shade, alpha)
            panel:SetBackdropBorderColor(edge[1], edge[2], edge[3], size == 0 and 0 or 1)
            panel.band:SetColorTexture(edge[1], edge[2], edge[3], size == 0 and 0 or alpha * (size == 2 and 0.23 or 0.12))
            panel.rule:SetColorTexture(edge[1], edge[2], edge[3], size == 0 and 0 or 0.55)
            for _, part in ipairs(panel.corners) do
                part:SetShown(size == 2)
                if size == 2 then
                    part:SetColorTexture(0.35 + edge[1] * 0.65, 0.35 + edge[2] * 0.65, 0.35 + edge[3] * 0.65, 1)
                end
            end
        end

        function main:ApplyListStyle()
            if not ui.db then return end
            paint(self, ui.db, self.auxWidth ~= nil, ui.db.hoverShade and not self.auxWidth and self.lastHover)
        end

        function main:InitListStyle()
            ui.db.autoHeader = nil
            for _, key in ipairs({"freshGroup", "lockList", "hoverShade", "winSound"}) do
                ui.db[key] = ui.db[key] == true
            end
            ui.db.tintItems = ui.db.tintItems ~= false
            if not palette[ui.db.listBackground] and not palette[ui.db.listEdge]
                and not borders[ui.db.listBorder] and not finite(ui.db.listOpacity) then applyPreset(presets[1]) end
            if not borders[ui.db.listBorder] then ui.db.listBorder = 1 end
            if not palette[ui.db.listBackground] then ui.db.listBackground = 1 end
            if not palette[ui.db.listEdge] then ui.db.listEdge = 1 end
            ui.db.listOpacity = finite(ui.db.listOpacity) and math.max(0, math.min(100, math.floor(ui.db.listOpacity))) or 70
            self:ApplyListStyle()
        end

        function main:CreateListSettings(opts, general)
            local controls = CreateFrame("Frame", nil, opts)
            controls:SetAllPoints()
            controls:Hide()
            local page = CreateFrame("Frame", nil, opts)
            page:SetAllPoints()
            page:Hide()
            local back = ui.TextButton(function()
                return general:IsShown() and Label("List settings", "Вид списка") or Label("Back", "Назад")
            end, opts, "LootRollsPlusListSettings")

            local checks = {}
            local function check(name, key, en, ru, y)
                local button = CreateFrame("CheckButton", "LootRollsPlus" .. name, controls, "UICheckButtonTemplate")
                checks[key] = button
                button:SetSize(20, 20)
                button:SetPoint("TOPLEFT", 5, y)
                local caption = ns.Appearance.Text(button, nil, "OVERLAY", "GameFontHighlightSmall")
                button.caption = caption
                caption:SetPoint("LEFT", button, "RIGHT", 3, 0)
                ns.Appearance.Bind(function()
                    caption:SetText(Label(en, ru))
                    button:SetHitRectInsets(0, -display.LabelWidth(caption) - 3, 0, 0)
                end)
                button:SetScript("OnClick", function(self)
                    ui.db[key] = self:GetChecked() == true
                    if key == "lockList" then grip:SetShown(not ui.db.lockList) end
                end)
                return button
            end
            local fresh = check("FreshGroup", "freshGroup", "Start fresh with each group", "Новый список для каждой группы", 0)
            check("CompactItems", "compactItems", "Hide item names", "Скрывать названия предметов", -20)
            check("HoverShade", "hoverShade", "Darken on hover", "Затемнять при наведении", -40)
            check("TintItems", "tintItems", "Quality color", "Цвет качества", -40)
            check("LockList", "lockList", "Lock window", "Закрепить окно", -60)
            check("WinSound", "winSound", "Win sound", "Звук победы", -80)
            local listen = ui.TextButton(function() return Label("Listen", "Послушать") end, controls, "LootRollsPlusListen")
            listen:SetPoint("TOPLEFT", checks.tintItems, "BOTTOMLEFT", 3, -22)
            listen:SetScript("OnClick", function() main:PlayWinSound() end)
            local style = ui.TextButton(function() return Label("Style", "Оформление") end, opts, "LootRollsPlusListStyle")
            local size = ui.TextButton(function() return Label("Reset size", "Сбросить размер") end, controls, "LootRollsPlusResetSize")
            size:SetPoint("TOPLEFT", listen, "BOTTOMLEFT", 0, -5)
            size:SetScript("OnClick", function()
                ui.db.windowWidth, ui.db.compactWidth = nil, nil
                main:ResetHeight()
            end)
            AddSettingPreview(ui, main, controls, checks, listen, size)

            local preview = display.NewPanel("LootRollsPlusStylePreview", page, 278, 58)
            preview:SetPoint("TOP", page, "TOP", 0, -79)
            local function previewOnHover(button, style)
                local function leave(self)
                    if preview.owner == self then
                        preview.owner = nil
                        paint(preview, ui.db)
                    end
                end
                button:HookScript("OnEnter", function(self)
                    preview.owner = self
                    paint(preview, style())
                end)
                button:HookScript("OnLeave", leave)
                button:HookScript("OnHide", leave)
            end
            local choices = {}
            for i, preset in ipairs(presets) do
                local button = ui.TextButton(function() return preset.name end, page, "LootRollsPlusPreset" .. preset.name)
                button.fill = palette[preset.listBackground]
                button.trim = preset.listBorder == 0 and display.ControlColors.edge or palette[preset.listEdge]
                button.marker = button:CreateTexture(nil, "OVERLAY")
                button.marker:SetPoint("BOTTOMLEFT", 2, 0)
                button.marker:SetPoint("BOTTOMRIGHT", -2, 0)
                button.marker:SetHeight(2)
                button.marker:SetColorTexture(unpack(display.ControlColors.gold))
                button:SetScript("OnClick", function()
                    applyPreset(preset)
                    page:Refresh()
                end)
                previewOnHover(button, function() return preset end)
                choices[i] = button
            end
            local function label(en, ru, y)
                local caption = text(page, "GameFontNormalSmall")
                caption:SetPoint("LEFT", page, "TOPLEFT", 9, y)
                ns.Appearance.Bind(function() caption:SetText(Label(en, ru)) end)
                return caption
            end
            local backgroundLabel = label("Background", "Фон", -32)
            local opacityLabel = label("Opacity", "Непрозрачность", -50)
            local borderLabel = label("Border", "Рамка", -68)
            local marks = {}
            local function swatches(key, y)
                local buttons = {}
                marks[key] = buttons
                for i, color in ipairs(palette) do
                    local b = CreateFrame("Button", nil, page)
                    b:SetPoint("TOPLEFT", page, "TOPRIGHT", -190 + 12 * (i - 1), y)
                    b:SetSize(11, 15)
                    local rim = b:CreateTexture(nil, "BACKGROUND")
                    rim:SetAllPoints()
                    buttons[i] = rim
                    local chip = b:CreateTexture(nil, "ARTWORK")
                    chip:SetPoint("TOPLEFT", 2, -2)
                    chip:SetPoint("BOTTOMRIGHT", -2, 2)
                    chip:SetColorTexture(unpack(color))
                    local function selectColor(style)
                        style[key] = i
                        if key == "listEdge" and style.listBorder == 0 then style.listBorder = 1 end
                        return style
                    end
                    previewOnHover(b, function()
                        return selectColor({listBackground = ui.db.listBackground, listEdge = ui.db.listEdge,
                            listBorder = ui.db.listBorder, listOpacity = ui.db.listOpacity})
                    end)
                    b:SetScript("OnClick", function()
                        selectColor(ui.db)
                        page:Refresh()
                    end)
                end
            end
            swatches("listBackground", -25)
            swatches("listEdge", -61)
            local border = ui.TextButton(function() return Label(unpack(borders[ui.db and ui.db.listBorder or 1] or borders[1])) end,
                page, "LootRollsPlusBorder")
            border:SetPoint("RIGHT", page, "TOPRIGHT", -194, -68)
            border:SetScript("OnClick", function()
                ui.db.listBorder = (ui.db.listBorder + 1) % 3
                page:Refresh()
            end)
            local slider = CreateFrame("Slider", "LootRollsPlusOpacity", page)
            slider:SetOrientation("HORIZONTAL")
            slider:SetSize(135, 14)
            slider:SetPoint("TOPRIGHT", -11, -43)
            slider:SetMinMaxValues(0, 100)
            slider:SetValueStep(1)
            slider:SetObeyStepOnDrag(true)
            slider:EnableMouse(true)
            local track = slider:CreateTexture(nil, "BACKGROUND")
            track:SetPoint("LEFT")
            track:SetPoint("RIGHT")
            track:SetHeight(4)
            track:SetColorTexture(unpack(display.ControlColors.edge))
            slider:SetThumbTexture("Interface\\Buttons\\UI-ScrollBar-Knob")
            slider:GetThumbTexture():SetSize(12, 14)
            local percent = ns.Appearance.Text(slider, nil, "OVERLAY", "GameFontHighlightSmall")
            percent:SetPoint("RIGHT", slider, "LEFT", -6, 0)
            local base = page:CreateTexture(nil, "BACKGROUND")
            base:SetAllPoints(preview)
            base:SetColorTexture(0.35, 0.39, 0.43, 1)
            local ground = page:CreateTexture(nil, "BORDER")
            ground:SetAllPoints(preview)
            ground:SetTexture("Interface\\FrameGeneral\\UI-Background-Marble")
            ground:SetTexCoord(0.1, 0.9, 0.4, 0.57)
            ground:SetVertexColor(0.72, 0.80, 0.88, 0.45)
            decorate(preview, "ARTWORK")
            local title = text(preview)
            title:SetTextColor(0.90, 0.93, 0.95)
            local logo = texture(preview, "Interface\\AddOns\\LootRollsPlus\\media\\addon-icon.png", 16)
            logo:SetPoint("TOPLEFT", 4, -2)
            for i, tab in ipairs({ui.histBtn, ui.optBtn, main.summaryButton}) do
                local symbol = CreateFrame("Frame", nil, preview)
                symbol:SetPoint("TOPRIGHT", -4 - (i - 1) * 23, -2)
                symbol:SetSize(17, 17)
                tab.DrawSymbol(symbol)
            end
            CreateSampleRows(preview, 2)
            for i, row in ipairs(preview.rows) do
                row:SetSize(16, 16)
                row:SetPoint("LEFT", preview, "LEFT", 5, (1 - i) * ui.rowHeight)
                row.icon:SetSize(14, 14)
            end
            local function highlightPreset()
                for i, preset in ipairs(presets) do
                    local button = choices[i]
                    button.active = ui.db.listBackground == preset.listBackground and ui.db.listBorder == preset.listBorder
                        and ui.db.listOpacity == preset.listOpacity and ui.db.listEdge == preset.listEdge
                    ui.PaintButton(button)
                end
            end
            slider:SetScript("OnValueChanged", function(_, value)
                if ui.db and finite(value) then
                    ui.db.listOpacity = math.floor(value + 0.5)
                    percent:SetText(ui.db.listOpacity .. "%")
                    highlightPreset()
                    paint(preview, ui.db)
                end
            end)
            local reset = ui.TextButton(function() return Label("Reset appearance", "Сбросить вид") end, page, "LootRollsPlusResetList")
            reset.text:ClearAllPoints()
            reset.text:SetPoint("LEFT", 5, 0)
            reset.text:SetPoint("RIGHT", -5, 0)
            reset.text:SetWordWrap(false)
            reset:SetScript("OnClick", function()
                applyPreset(presets[1])
                ui.db.tintItems, ui.db.hoverShade = true, false
                page:Refresh()
            end)
            local function sizePreview(width)
                local listWidth = ui.db.compactItems and (ui.db.compactWidth or 190) or (ui.db.windowWidth or MAIN_WIDTH)
                preview:SetWidth(math.max(190, math.min(width - 22, listWidth)))
                ui.FitListTitle(title, preview:GetWidth())
            end
            function page:Refresh()
                sizePreview(main:GetWidth())
                highlightPreset()
                preview.owner = nil
                for i, row in ipairs(preview.rows) do
                    row.rim:SetShown(ui.db.tintItems)
                    FillSampleRow(ui, preview, i, (1 - i) * ui.rowHeight, ui.db.compactItems)
                end
                slider:SetValue(ui.db.listOpacity)
                percent:SetText(ui.db.listOpacity .. "%")
                border.RefreshLabel()
                for key, buttons in pairs(marks) do
                    for i, rim in ipairs(buttons) do
                        rim:SetColorTexture(unpack(i == ui.db[key] and display.ControlColors.gold or display.ControlColors.edge))
                    end
                end
                paint(preview, ui.db)
                main:ApplyListStyle()
            end
            local function positionActions()
                if page:IsShown() then
                    local inset = main.tabInset or 0
                    local available = main:GetWidth() - inset - main:MinimumNavigationWidth() - 23 - back:GetWidth()
                    reset:SetWidth(math.min((display.MeasureText(reset.text, reset.text:GetText()) or display.LabelWidth(reset.text)) + 14, math.max(available, inset - 8)))
                    main:PlaceActions(back, reset, true)
                else
                    main:PlaceActions(back, style, true)
                end
            end
            function opts:FitControls()
                local function measure(region, value)
                    return math.ceil(display.MeasureText(region, value or region:GetText()) or display.LabelWidth(region))
                end
                local divider = math.max(174, 36 + math.max(measure(checks.hoverShade.caption), measure(checks.winSound.caption), measure(checks.lockList.caption)))
                checks.tintItems:SetPoint("TOPLEFT", divider, -40)
                local actionWidth = math.max(90, 14 + measure(listen.text), 14 + measure(size.text))
                listen:SetWidth(actionWidth)
                size:SetWidth(actionWidth)
                local edge = 0
                for _, words in pairs(borders) do edge = math.max(edge, measure(border.text, Label(unpack(words)))) end
                self.language:SetWidth(math.max(84, measure(self.language.label)))
                self.fontField:SetWidth(math.max(84, measure(self.fontField.label)))
                local header = 40 + style:GetWidth() + math.max(measure(back.text, Label("List settings", "Вид списка")),
                    measure(back.text, Label("Back", "Назад")))
                local width = math.max(MAIN_WIDTH, self.generalWidth(), 137 + self.language:GetWidth() + self.fontField:GetWidth(),
                    divider + math.max(40 + measure(checks.tintItems.caption), 24 + actionWidth),
                    44 + math.max(measure(fresh.caption), measure(checks.compactItems.caption)),
                    math.max(header, 54 + measure(reset.text) + measure(back.text, Label("Back", "Назад"))) + main:MinimumNavigationWidth(),
                    215 + measure(backgroundLabel), 174 + measure(opacityLabel) + measure(percent, "100%"),
                    232 + measure(borderLabel) + edge)
                sizePreview(width)
                local step = (width - 17) / #choices
                for i, button in ipairs(choices) do
                    button:ClearAllPoints()
                    button:SetPoint("TOP", page, "TOPLEFT", 3 + step * (i - 0.5), -2)
                    button:SetWidth(step - 6)
                end
                if self.appearancePicker:IsShown() then
                    main:PreviewOptionsWidth(width, self.appearancePicker.windowEdge)
                else
                    -- Five units below the last field or the two-row style sample.
                    main:EnterAuxiliary(width, page:IsShown() and 164 or 150)
                end
                positionActions()
            end
            local function showPanel(panel)
                opts.appearancePicker:Hide()
                general:SetShown(panel == general)
                controls:SetShown(panel == controls)
                page:SetShown(panel == page)
                style:SetShown(panel ~= page)
                back.RefreshLabel()
                opts:FitControls()
                if panel == page then
                    page:Refresh()
                elseif panel == controls then
                    for key, button in pairs(checks) do button:SetChecked(ui.db[key]) end
                end
            end
            function opts:ShowListSettings(show)
                showPanel(show and controls or general)
            end
            local styleOrigin
            style:SetScript("OnClick", function()
                styleOrigin = controls:IsShown() and controls or general
                showPanel(page)
            end)
            back:SetScript("OnClick", function()
                if page:IsShown() then showPanel(styleOrigin) else opts:ShowListSettings(general:IsShown()) end
            end)
        end
    end

    do
        local opts = CreateFrame("Frame", "LootRollsPlusOptions", main)
        main.options = opts
        opts:SetPoint("TOPLEFT", 4, -22)
        opts:SetPoint("BOTTOMRIGHT", -4, 6)
        opts:Hide()
        tinsert(UISpecialFrames, "LootRollsPlusOptions")

        local general = CreateFrame("Frame", nil, opts)
        general:SetAllPoints()
        general.controlPrefix = opts:GetName()
        local section = general:CreateTexture(nil, "BACKGROUND")
        section:SetPoint("TOPLEFT", 2, -72)
        section:SetPoint("TOPRIGHT", -2, -72)
        section:SetHeight(20)
        section:SetColorTexture(0.09, 0.13, 0.18, 0.85)

        local controls = main:CreateDisplayControls(general, general, "TOPLEFT", 7, -4)
        opts.displayControls = controls
        local liveCheck = CreateFrame("CheckButton", "LootRollsPlusShowLiveRolls", general, "UICheckButtonTemplate")
        controls.live = liveCheck
        liveCheck:SetSize(20, 20)
        liveCheck:SetPoint("TOPLEFT", controls.minimap, "BOTTOMLEFT", 0, 0)
        liveCheck.label = ns.Appearance.Text(liveCheck, nil, "OVERLAY", "GameFontHighlightSmall")
        liveCheck.label:SetPoint("LEFT", liveCheck, "RIGHT", 2, 0)
        ns.Appearance.Bind(function()
            liveCheck.label:SetText(Label("Show choices next to loot rolls", "Показывать выбор рядом с розыгрышем"))
            liveCheck:SetHitRectInsets(0, -display.LabelWidth(liveCheck.label) - 2, 0, 0)
        end)
        liveCheck:SetScript("OnClick", function(self)
            if ui.db.windowMode == "active" then return end
            ui.db.liveRolls = self:GetChecked() and true or false
            ui.liveDemo = nil
            ns.LiveSource:SetEnabled(main:ShowsLiveRolls())
            main:RefreshDisplayControls()
            ui.RenderLiveRolls()
        end)

        local positionHeading = ns.Appearance.Text(general, nil, "OVERLAY", "GameFontNormalSmall")
        positionHeading:SetPoint("TOPLEFT", liveCheck, "BOTTOMLEFT", 4, -2)
        ns.Appearance.Bind(function()
            positionHeading:SetText(Label("Comparison", "Сравнение"))
        end)
        local positionChoices = {
            { value = "auto", en = "Auto", ru = "Авто" },
            { value = "above", en = "Above", ru = "Сверху" },
            { value = "below", en = "Below", ru = "Снизу" },
        }
        local function UpdatePositionOptions()
            local position = details.PlayerListPosition()
            for _, choice in ipairs(positionChoices) do choice.button:SetChecked(choice.value == position) end
        end
        local previousPosition
        for _, choice in ipairs(positionChoices) do
            local button = CreateFrame("CheckButton", nil, general, "UIRadioButtonTemplate")
            button:SetSize(18, 18)
            button:SetPoint("LEFT", previousPosition or positionHeading, "RIGHT", 7, 0)
            local label = ns.Appearance.Text(button, nil, "OVERLAY", "GameFontHighlightSmall")
            label:SetPoint("LEFT", button, "RIGHT", 3, 0)
            ns.Appearance.Bind(function()
                label:SetText(Label(choice.en, choice.ru))
                button:SetHitRectInsets(0, -display.LabelWidth(label) - 3, 0, 0)
            end)
            button.position = choice.value
            button:SetScript("OnClick", function(self)
                ui.db.playerListPosition = self.position
                UpdatePositionOptions()
                if details:IsShown() then details.Place() end
            end)
            choice.button = button
            choice.caption = label
            previousPosition = label
        end

        local clearHistory = ui.TextButton(function() return Label("Clear History...", "Очистить историю...") end,
            general, "LootRollsPlusClearHistory", true)
        clearHistory:SetPoint("TOPLEFT", 5, -106)
        clearHistory.text:ClearAllPoints()
        clearHistory.text:SetPoint("LEFT", 5, 0)
        clearHistory.text:SetPoint("RIGHT", -5, 0)
        clearHistory.text:SetWordWrap(false)
        ns.Appearance.Bind(function() clearHistory:SetWidth(math.min(104, clearHistory:GetWidth())) end)
        clearHistory:SetScript("OnClick", function()
            StaticPopup_Show("LOOTROLLSPLUS_CLEAR")
        end)
        main:CreateAppearanceControls(general, nil, true)
        main:CreateListSettings(opts, general)
        function opts.generalWidth()
            local modes, positions = 100, display.LabelWidth(positionHeading) + 108
            for _, button in pairs(controls.modes) do modes = modes + display.LabelWidth(button.caption) end
            for _, choice in ipairs(positionChoices) do positions = positions + display.LabelWidth(choice.caption) end
            return math.max(modes, positions, 43 + display.LabelWidth(liveCheck.label))
        end
        ns.Appearance.Bind(function() if opts:IsShown() then opts:FitControls() end end)
        opts:SetScript("OnShow", function(self)
            self:RegisterEvent("GLOBAL_MOUSE_DOWN")
            optBtn.active = true
            ui.PaintButton(optBtn)
            ui.HideMainList()
            grip:SetSize(10, 10)
            grip:SetShown(not ui.db.lockList)
            self:ShowListSettings(false)
            main:RefreshDisplayControls()
            UpdatePositionOptions()
        end)

        opts:SetScript("OnHide", function(self)
            grip:StopHeightDrag()
            self.returnTo = nil
            self.savedSearch = nil
            -- A hidden parent can trigger OnHide without clearing the child's shown flag.
            if self:IsShown() then self:Hide() end
            self.appearancePicker:Hide()
            self:UnregisterEvent("GLOBAL_MOUSE_DOWN")
            optBtn.active = nil
            ui.PaintButton(optBtn)
            main:LeaveAuxiliary()
        end)

        opts:SetScript("OnEvent", function(self) ui.DismissOutside(self) end)
    end
    optBtn:SetScript("OnClick", function() main:ToggleOptions() end)

    if Minimap then
        local button = CreateFrame("Button", "LootRollsPlusMinimapButton", Minimap)
        main.minimapButton = button
        button:SetSize(26, 26)
        button:SetPoint("TOPLEFT", Minimap, "TOPLEFT", 5, -5)
        button:SetNormalTexture("Interface\\AddOns\\LootRollsPlus\\media\\addon-icon.png")
        button:SetHighlightTexture("Interface\\Minimap\\UI-Minimap-ZoomButton-Highlight")
        button:RegisterForClicks("LeftButtonUp", "RightButtonUp")
        button:SetScript("OnClick", function(_, mouseButton)
            if mouseButton == "LeftButton" then hist.Toggle()
            elseif mouseButton == "RightButton" then main:ToggleOptions() end
        end)
        button:SetScript("OnEnter", function(self)
            GameTooltip:SetOwner(self, "ANCHOR_BOTTOMLEFT")
            GameTooltip:AddLine("Loot Rolls Plus")
            GameTooltip:AddLine(Label("Left-click to open History", "ЛКМ — открыть историю"), 1, 1, 1)
            GameTooltip:AddLine(Label("Right-click to open Options", "ПКМ — открыть настройки"), 1, 1, 1)
            ns.Appearance.StyleTooltip(GameTooltip, 1)
            GameTooltip:Show()
        end)
        button:SetScript("OnLeave", ui.ReleaseTooltip)
        button:SetScript("OnHide", ui.ReleaseTooltip)
        button:Hide()
    end

    function main:UpdateMinimapButton()
        if self.minimapButton then self.minimapButton:SetShown(ui.db.showMinimapButton == true) end
    end

    function main:RestoreRollWindow()
        main.options:Hide()
        hist:Hide()
        main:SetWindowMode("always")
    end

    if Settings and type(Settings.RegisterCanvasLayoutCategory) == "function"
        and type(Settings.RegisterAddOnCategory) == "function" then
        local page = CreateFrame("Frame", "LootRollsPlusSettings")
        local logo = page:CreateTexture(nil, "ARTWORK")
        logo:SetSize(36, 36)
        logo:SetPoint("TOPLEFT", 16, -16)
        logo:SetTexture("Interface\\AddOns\\LootRollsPlus\\media\\addon-icon.png")
        local heading = ns.Appearance.Text(page, nil, "OVERLAY", "GameFontNormalLarge")
        heading:SetPoint("LEFT", logo, "RIGHT", 10, 0)
        heading:SetText("Loot Rolls Plus")

        local controls = main:CreateDisplayControls(page, logo, "BOTTOMLEFT", 0, -14)

        local function CloseSettings()
            if SettingsPanel and SettingsPanel:IsShown() and HideUIPanel then HideUIPanel(SettingsPanel) end
        end

        local historyButton = CreateFrame("Button", "LootRollsPlusOpenHistory", page, "UIPanelButtonTemplate")
        historyButton:SetSize(180, 26)
        historyButton:SetPoint("TOPLEFT", controls.minimap, "BOTTOMLEFT", 0, -14)
        ns.Appearance.Track(historyButton:GetFontString())
        ns.Appearance.Bind(function() historyButton:SetText(Label("Open History", "Открыть историю")) end)
        historyButton:SetScript("OnClick", function()
            if not ui.db then return end
            CloseSettings()
            if not hist:IsShown() or hist.totals then hist.Toggle() end
        end)

        local restore = CreateFrame("Button", nil, page, "UIPanelButtonTemplate")
        restore:SetSize(180, 26)
        restore:SetPoint("TOPLEFT", historyButton, "BOTTOMLEFT", 0, -6)
        ns.Appearance.Track(restore:GetFontString())
        ns.Appearance.Bind(function() restore:SetText(Label("Show Roll Window", "Показать окно роллов")) end)
        restore:SetScript("OnClick", function()
            if not ui.db then return end
            main:RestoreRollWindow()
            CloseSettings()
        end)

        local listButton = CreateFrame("Button", "LootRollsPlusOpenListSettings", page, "UIPanelButtonTemplate")
        listButton:SetSize(180, 26)
        listButton:SetPoint("TOPLEFT", restore, "BOTTOMLEFT", 0, -6)
        ns.Appearance.Track(listButton:GetFontString())
        ns.Appearance.Bind(function() listButton:SetText(Label("List settings", "Вид списка")) end)
        listButton:SetScript("OnClick", function()
            if not ui.db then return end
            CloseSettings()
            if not main.options:IsShown() then main:ToggleOptions() end
            main.options:ShowListSettings(true)
        end)
        main:CreateAppearanceControls(page, listButton, false)
        page:SetScript("OnShow", function() main:RefreshDisplayControls() end)
        page:SetScript("OnHide", function(self) self.appearancePicker:Hide() end)
        Settings.RegisterAddOnCategory(Settings.RegisterCanvasLayoutCategory(page, "Loot Rolls Plus"))
    end
end
