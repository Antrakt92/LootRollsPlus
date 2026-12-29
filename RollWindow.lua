local _, ns = ...
local display = ns.RollDisplay
local Label = display.Label
local finite = ns.IsFiniteNumber

function ns.CreateRollWindow(ui, mainRows, pendingItems, activeEntries, Latest, L, ROW_H)
    local DEFAULT_VISIBLE, MAX_VISIBLE = 10, 25
    local MAIN_WIDTH = 305
    local SYMBOL_WIDTH = 23
    local WINDOW_PADDING = 34
    local MIN_WINDOW_HEIGHT, MAX_WINDOW_HEIGHT = WINDOW_PADDING + ROW_H, WINDOW_PADDING + MAX_VISIBLE * ROW_H

    local main = display.NewPanel("LootRollsPlusFrame", nil, MAIN_WIDTH, WINDOW_PADDING + ROW_H)
    main:SetMovable(true)
    -- Only the list anchor belongs in saved layout. The client can otherwise
    -- restore the expanded History rectangle over our position on reload.
    main:SetDontSavePosition(true)
    main:SetResizable(true)
    main:SetResizeBounds(MAIN_WIDTH, MIN_WINDOW_HEIGHT, MAIN_WIDTH, MAX_WINDOW_HEIGHT)
    main:EnableMouse(true)
    main:RegisterForDrag("LeftButton")
    main:SetClampedToScreen(true)
    function main:ResetPosition()
        self.listAnchor = nil
        local width = ns.ReadAPI(UIParent.GetWidth, UIParent)
        local listWidth = self.listWidth or MAIN_WIDTH
        local offset = finite(width) and math.min(400, math.max(0, (width - listWidth) / 2 - 8)) or 0
        self:ClearAllPoints()
        if self.auxWidth then
            local right = offset + listWidth / 2
            if finite(width) then right = math.max(right, self.auxWidth - width / 2) end
            self:SetPoint("TOPRIGHT", UIParent, "CENTER", right, self:GetHeight() / 2)
        else
            self:SetPoint("CENTER", UIParent, "CENTER", offset, 0)
        end
        if self.options and self.options.appearancePicker then self.options.appearancePicker:Relayout() end
    end
    main:ResetPosition()
    main:SetScript("OnDragStart", function(self)
        if ui.db and not ui.db.lockList then self:StartMoving() end
    end)
    local function SaveMainPosition()
        local p, _, rp, x, y = main:GetPoint()
        if ui.db and p and rp and finite(x) and finite(y) then ui.db.pos = { p, rp, x, y } end
    end

    local anchorPoints = {
        TOPLEFT = true, TOP = true, TOPRIGHT = true, LEFT = true, CENTER = true,
        RIGHT = true, BOTTOMLEFT = true, BOTTOM = true, BOTTOMRIGHT = true,
    }

    local function RestoreMainPosition()
        local pos = ui.db.pos
        if type(pos) ~= "table" or not anchorPoints[pos[1]] or not anchorPoints[pos[2]]
            or not finite(pos[3]) or not finite(pos[4]) then
            ui.db.pos = nil
            return
        end
        main:ClearAllPoints()
        main:SetPoint(pos[1], UIParent, pos[2], pos[3], pos[4])
        main:SetUserPlaced(true)
    end

    local function KeepMainTopRight(targetWidth, onlyIfOutside, targetHeight)
        local right, top = ns.ReadAPI(main.GetRight, main), ns.ReadAPI(main.GetTop, main)
        if not finite(right) or not finite(top) then return end
        local width, height = ns.ReadAPI(UIParent.GetWidth, UIParent), ns.ReadAPI(UIParent.GetHeight, UIParent)
        if not finite(width) or not finite(height) or width <= 0 or height <= 0 then return end
        local x = math.min(width, math.max(targetWidth or main:GetWidth(), right))
        local y = math.min(height, math.max(targetHeight or main:GetHeight(), top))
        if onlyIfOutside and x == right and y == top then return end
        main:ClearAllPoints()
        if targetWidth and right < targetWidth and width >= targetWidth then
            -- Near the left edge, expand from the left so closing History restores the list.
            local left = math.max(0, math.min(right - main:GetWidth(), width - targetWidth))
            main:SetPoint("TOPLEFT", UIParent, "BOTTOMLEFT", left, y)
        else
            main:SetPoint("TOPRIGHT", UIParent, "BOTTOMLEFT", x, y)
        end
    end

    main:SetScript("OnDragStop", function(self)
        if ui.db and ui.db.lockList then return end
        self:StopMovingOrSizing()
        self.listAnchor = nil
        if self.history:IsShown() or self.options:IsShown() then KeepMainTopRight() end
        if self.options:IsShown() then self.options.appearancePicker:Relayout() end
        SaveMainPosition()
    end)

    do
        local title = ns.Appearance.Text(main, nil, "OVERLAY", "GameFontNormalSmall")
        main.title = title
        main.context = ns.Appearance.Text(main, nil, "OVERLAY", "GameFontDisableSmall")
        main.context:SetPoint("BOTTOMLEFT", 6, 1)
        main.context:SetPoint("BOTTOMRIGHT", -20, 1)
        main.context:SetJustifyH("LEFT")
        main.context:SetWordWrap(false)
        title:SetPoint("TOPLEFT", 25, -5)
        title:SetText("|cffe5edf3Loot Rolls Plus|r")
        local quick = CreateFrame("Button", "LootRollsPlusQuickCompact", main)
        quick:SetSize(18, 18)
        quick:SetPoint("TOPLEFT", 4, -2)
        quick:SetNormalTexture("Interface\\AddOns\\LootRollsPlus\\media\\addon-icon.png")
        quick:SetScript("OnClick", function()
            ui.db.compactItems = not ui.db.compactItems
            main:RefreshListLayout()
        end)
        quick:SetScript("OnEnter", function(self)
            GameTooltip:SetOwner(self, "ANCHOR_TOP")
            GameTooltip:AddLine(Label("Compact list", "Компактный список"))
            ns.Appearance.StyleTooltip(GameTooltip, 1)
            GameTooltip:Show()
        end)
        quick:SetScript("OnLeave", ui.ReleaseTooltip)
        quick:SetScript("OnHide", ui.ReleaseTooltip)
        main.quick = quick
    end

    local function PaintButton(button)
        local colors = display.ControlColors
        if button.nav then
            button.bg:SetColorTexture(0.35, 0.46, 0.56, button.active and 0.36 or button.hovered and 0.25 or 0)
            if button.active then button.text:SetTextColor(1, 0.83, 0.54)
            elseif button.hovered then button.text:SetTextColor(1, 1, 1)
            else button.text:SetTextColor(0.76, 0.83, 0.89) end
            return
        end
        button.bg:SetColorTexture(unpack(button.active and colors.active or button.hovered and colors.hover or colors.normal))
        if button.active or button.hovered then
            button.text:SetTextColor(unpack(colors.white))
        elseif button.destructive then
            button.text:SetTextColor(1, 0.57, 0.52)
        else
            button.text:SetTextColor(unpack(colors.gold))
        end
    end

    local function TextButton(label, parent, name, destructive)
        local b = CreateFrame("Button", name, parent)
        b:SetHeight(17)
        b.destructive = destructive
        local edge = b:CreateTexture(nil, "BACKGROUND")
        b.edge = edge
        edge:SetAllPoints()
        edge:SetColorTexture(unpack(display.ControlColors.edge))
        b.bg = b:CreateTexture(nil, "BORDER")
        b.bg:SetPoint("TOPLEFT", 1, -1)
        b.bg:SetPoint("BOTTOMRIGHT", -1, 1)
        b.text = ns.Appearance.Text(b, nil, "OVERLAY", "GameFontNormalSmall")
        b.text:SetPoint("CENTER")
        function b.RefreshLabel()
            b.text:SetText(label())
            b.labelWidth = display.LabelWidth(b.text) + (b.nav and 8 or 14)
            b:SetWidth(b.symbolOnly and SYMBOL_WIDTH or b.labelWidth)
        end
        ns.Appearance.Bind(b.RefreshLabel)
        b:SetScript("OnEnter", function(self)
            self.hovered = true
            PaintButton(self)
            if self.symbolOnly then
                GameTooltip:SetOwner(self, "ANCHOR_TOP")
                GameTooltip:AddLine(label())
                ns.Appearance.StyleTooltip(GameTooltip, 1)
                GameTooltip:Show()
            end
        end)
        b:SetScript("OnLeave", function(self)
            self.hovered = nil
            PaintButton(self)
            if self.symbol then ui.ReleaseTooltip(self) end
        end)
        PaintButton(b)
        return b
    end

    local histBtn = TextButton(function() return L.history end, main, "LootRollsPlusHistoryTab")
    histBtn:SetPoint("TOPRIGHT", -4, -3)

    local optBtn = TextButton(function() return L.options end, main, "LootRollsPlusOptionsTab")
    optBtn:SetPoint("RIGHT", histBtn, "LEFT", -4, 0)

    do
        main.summaryButton = TextButton(function() return Label("Summary", "Итоги") end, main, "LootRollsPlusSummaryTab")
        main.summaryButton:SetPoint("RIGHT", optBtn, "LEFT", -3, 0)
        main.more = TextButton(function() return main.moreLabel or "" end, main, "LootRollsPlusMoreRolls")
        main.more:SetPoint("LEFT", main.quick, "RIGHT", 3, 0)
        main.more:Hide()
        local arrow = {}
        for i, side in ipairs({-1, 1}) do
            local stroke = main.more:CreateTexture(nil, "ARTWORK")
            stroke:SetSize(7, 1.5)
            stroke:SetPoint("CENTER", side * 2.2, 0)
            stroke:SetRotation(-side * math.pi / 4)
            stroke:SetColorTexture(unpack(display.ControlColors.gold))
            arrow[i] = stroke
        end
        function main:UpdateShortcut(missing)
            self.missing = missing
            self.moreLabel = self.expanded and "-" or missing > 0 and "+" .. missing or nil
            self.more.RefreshLabel()
            for _, stroke in ipairs(arrow) do stroke:SetShown(not self.moreLabel) end
            self.more:SetShown(self.moreLabel ~= nil or self.skip > 0)
            if self.more:IsShown() and GameTooltip:IsOwned(self.more) then
                self.more:GetScript("OnEnter")(self.more)
            end
        end
        main.more:SetScript("OnClick", function()
            main.expanded = not main.expanded and main.missing > 0 and 1 or nil
            main.skip = 0
            main:RefreshListLayout()
        end)
        main.more:SetScript("OnEnter", function(self)
            GameTooltip:SetOwner(self, "ANCHOR_TOP")
            if main.expanded then
                GameTooltip:AddLine(Label("Collapse", "Свернуть"))
            elseif main.missing == 0 then
                GameTooltip:AddLine(Label("Latest rolls", "Последние роллы"))
            else
                GameTooltip:AddLine(Label("Active rolls", "Активные роллы"))
                for _, entry in ipairs(Latest(MAX_VISIBLE)) do
                    if activeEntries[entry] then GameTooltip:AddLine(entry.link) end
                end
            end
            ns.Appearance.StyleTooltip(GameTooltip, 1)
            GameTooltip:Show()
        end)
        main.more:SetScript("OnLeave", ui.ReleaseTooltip)
        main.more:SetScript("OnHide", ui.ReleaseTooltip)
        for _, button in ipairs({histBtn, optBtn, main.summaryButton}) do
            button.nav = true
            button.edge:Hide()
            button.RefreshLabel()
            PaintButton(button)
        end
        main.rule = main:CreateTexture(nil, "BORDER")
        main.rule:SetPoint("TOPLEFT", 5, -20)
        main.rule:SetPoint("TOPRIGHT", -5, -20)
        main.rule:SetHeight(1)
        main.rule:SetColorTexture(0.60, 0.72, 0.85, 0.18)
        function main:HeaderVisibility(over)
            local visible = self.auxWidth or not ui.db or not ui.db.autoHeader or over or self.more:IsShown()
            local alpha = visible and 1 or 0
            for _, item in ipairs({self.title, self.quick, self.rule, histBtn, optBtn, self.summaryButton}) do
                item:SetAlpha(alpha)
            end
        end
        function main:SyncHover(force)
            local over = ns.CleanValue(ns.ReadAPI(self.IsMouseOver, self), "boolean") == true
            if force or self.lastHover ~= over then
                self.lastHover = over
                self:HeaderVisibility(over)
                if ui.db.hoverShade then self:ApplyListStyle() end
            end
        end
        function main:WatchHeader(elapsed)
            self.hoverElapsed = (self.hoverElapsed or 0) + elapsed
            if self.hoverElapsed < 0.08 then return end
            self.hoverElapsed = 0
            self:SyncHover()
        end
    end

    -- Draw a bar chart and sliders without depending on client-specific atlases.
    local function HeaderSymbol(button, strokes)
        local symbol = CreateFrame("Frame", nil, button)
        symbol:SetAllPoints()
        for _, line in ipairs(strokes) do
            local part = symbol:CreateTexture(nil, "ARTWORK")
            part:SetColorTexture(0.82, 0.88, 0.95, 1)
            part:SetSize(line[3], line[4])
            part:SetPoint("CENTER", line[1], line[2])
        end
        symbol:Hide()
        button.symbol = symbol
        button:SetScript("OnHide", ui.ReleaseTooltip)
    end
    HeaderSymbol(main.summaryButton, {{-4,-3,2,4}, {0,0,2,10}, {4,-1,2,8}})
    HeaderSymbol(optBtn, {{0,3,13,2}, {0,-3,13,2}, {-3,3,3,5}, {3,-3,3,5}})

    local function SetNarrowHeader(narrow)
        if main.narrowHeader == narrow then return end
        main.narrowHeader = narrow
        for _, b in ipairs({main.summaryButton, optBtn}) do
            b.symbolOnly = narrow
            b.symbol:SetShown(narrow)
            b.text:SetShown(not narrow)
            b:SetWidth(narrow and SYMBOL_WIDTH or b.labelWidth)
            ui.ReleaseTooltip(b)
        end
    end

    function main:MinimumNavigationWidth()
        return histBtn:GetWidth() + 2 * SYMBOL_WIDTH
    end

    function main:FitNavigation(width, reserved)
        local narrow = width < reserved + histBtn:GetWidth() + optBtn.labelWidth + self.summaryButton.labelWidth
        -- Keep compact tabs under the pointer when the panel expands.
        if not self.auxWidth then self.listNarrow = narrow end
        SetNarrowHeader(narrow or self.listNarrow == true)
    end

    local function FitRows(height)
        return math.max(1, math.min(MAX_VISIBLE, math.floor((height - WINDOW_PADDING + 0.01) / ROW_H)))
    end

    local function WindowHeightLimit()
        local screen = UIParent:GetHeight()
        return finite(screen) and math.max(main.auxMin or MIN_WINDOW_HEIGHT, math.min(screen - 16, MAX_WINDOW_HEIGHT)) or MAX_WINDOW_HEIGHT
    end

    local function WidthLimit(minimum)
        local screen = ns.ReadAPI(UIParent.GetWidth, UIParent)
        return math.max(minimum, math.min(600, finite(screen) and screen - 16 or 600))
    end

    local function ApplyWindowHeight()
        local height = main.auxResizable and ui.db.summaryHeight or ui.db.windowHeight
        if not height then
            height = WINDOW_PADDING + math.max(1, #Latest(DEFAULT_VISIBLE)) * ROW_H
        end
        if main.expanded and not main.auxWidth then
            local expanded = math.min(WindowHeightLimit(), WINDOW_PADDING + main.expanded * ROW_H)
            if expanded > height then height = expanded else main.expanded = nil end
        end
        main:SetHeight(math.min(WindowHeightLimit(), math.max(main.auxMin or MIN_WINDOW_HEIGHT, height)))
    end

    function main:EnterAuxiliary(width, minHeight, minWidth)
        local maximum = minWidth and WidthLimit(minWidth) or width
        if minWidth then width = math.max(minWidth, math.min(width, maximum)) end
        if not self.auxWidth then
            local right, top = ns.ReadAPI(self.GetRight, self), ns.ReadAPI(self.GetTop, self)
            if finite(right) and finite(top) then self.listAnchor = {right, top} end
            KeepMainTopRight(width, false, math.max(minHeight, self:GetHeight()))
        end
        self.auxWidth, self.auxMin, self.auxResizable = width, minHeight, minWidth ~= nil
        self.minWidth, self.maxWidth = minWidth, maximum
        self:SetScript("OnUpdate", nil)
        self:HeaderVisibility(true)
        self.summaryButton:Show()
        self.context:Hide()
        self.quick:Hide()
        self.more:Hide()
        self.rule:Hide()
        self:ApplyListStyle()
        self:SetResizeBounds(minWidth or width, minHeight, maximum, WindowHeightLimit())
        self:SetWidth(width)
        ApplyWindowHeight()
        self.title:SetShown(false)
    end

    function main:LeaveAuxiliary()
        self.auxWidth, self.auxMin, self.auxResizable, self.minWidth = nil, nil, nil, nil
        self:ApplyListStyle()
        self:RefreshListLayout()
        if self.listAnchor then
            self:ClearAllPoints()
            self:SetPoint("TOPRIGHT", UIParent, "BOTTOMLEFT", unpack(self.listAnchor))
            self.listAnchor = nil
        end
    end

    function main:SaveListPosition()
        if self.listAnchor then
            ui.db.pos = {"TOPRIGHT", "BOTTOMLEFT", unpack(self.listAnchor)}
        else
            SaveMainPosition()
        end
    end

    function main:FitListWidth(visible)
        local buttons = histBtn:GetWidth() + 38
        local minimum = self:MinimumNavigationWidth() + 38
        local shortcut = 0
        if self.more:IsShown() or self.hasMore then
            -- Reserve the same space before and after scrolling. The shortcut
            -- changes between a chevron, an active count and collapse.
            local width = math.ceil(display.MeasureText(self.more.text, "+99") or 20) + 8
            if self.moreLabel then width = math.max(width, display.LabelWidth(self.more.text) + 8) end
            self.more:SetWidth(width)
            shortcut = width + 4
            minimum = minimum + shortcut
        end
        minimum = math.max(minimum, ui.db.compactItems and 190 or 245)
        local withPlayer, extendNames = 0, ui.db.compactItems
        for i = 1, visible do
            local row = mainRows[i]
            minimum = math.max(minimum, row.requiredWidth)
            if row.displayedPlayer then
                withPlayer = math.max(withPlayer, row.requiredWidth)
                extendNames = extendNames or row.extendedName
            end
        end
        local maximum = WidthLimit(buttons)
        minimum = math.min(minimum, maximum)
        local preferred = ui.db.compactItems and (ui.db.compactWidth or 190) or ui.db.windowWidth or MAIN_WIDTH
        local width = math.max(minimum, math.min(maximum, self.dragRows and self:GetWidth() or preferred))
        self:FitNavigation(width, 38 + shortcut)
        buttons = buttons + optBtn:GetWidth() + self.summaryButton:GetWidth()
        local limit = WindowHeightLimit()
        if self.minWidth ~= minimum or self.maxWidth ~= maximum or self.heightLimit ~= limit then
            self.minWidth, self.maxWidth, self.heightLimit = minimum, maximum, limit
            self:SetResizeBounds(minimum, MIN_WINDOW_HEIGHT, maximum, limit)
        end
        if math.abs(self:GetWidth() - width) > 0.01 then self:SetWidth(width) end
        self.listWidth = width
        self.title:SetShown(not self.more:IsShown() and width >= buttons + display.LabelWidth(self.title) + 4)
        -- Share a single name column so warnings and long rolls still fit.
        local extra = extendNames and math.max(0, width - withPlayer) or 0
        for i = 1, visible do
            mainRows[i].player:SetWidth(60 + math.min(extra, 52))
            mainRows[i]:SetWidth(width - 8)
        end
    end

    local function DrawMain(scrolling)
        if main.auxWidth or main.options and main.options:IsShown() or main.history and main.history:IsShown() then return end
        if main.expanded then
            local _, active = Latest(1)
            main.expanded = active > 0 and math.min(active, MAX_VISIBLE) or nil
        end
        if not main.dragRows then ApplyWindowHeight() end
        if not main:IsShown() then main:FitListWidth(0) return end
        pendingItems:KeepLiveWarnings()
        local limit = main.dragRows or FitRows(main:GetHeight())
        local filteredGroup = ui.db.freshGroup == true and ns.groups.id
        if main.filteredGroup ~= filteredGroup then main.skip = 0 end
        main.filteredGroup = filteredGroup
        local skip = main.skip or 0
        local anchor = not scrolling and skip > 0 and mainRows[1] and mainRows[1].entry
        local latest, active, offset = Latest(limit + 1, skip, anchor)
        main.skip, main.hasMore = offset, #latest > limit
        main:UpdateShortcut(active - math.min(limit, math.max(0, active - offset)))
        main.quick:Show()
        main.summaryButton:Show()
        main.rule:Show()
        main:SyncHover(true)
        main:SetScript("OnUpdate", (ui.db.autoHeader or ui.db.hoverShade) and main.WatchHeader or nil)
        if main.resize then main.resize:SetShown(not ui.db.lockList) end
        local visible = math.min(limit, #latest)
        local visit = latest[1] and latest[1].visit
        main.context:SetShown(not ui.db.compactItems and visit and visit.name ~= nil or false)
        if main.context:IsShown() then ns.Appearance.SetText(main.context, visit.name) end
        for i = 1, visible do
            local entry = latest[i]
            local row = mainRows[i]
            if not row then
                row = ui.MakeRow(main, main:GetWidth() - 8, true)
                row:SetPoint("TOPLEFT", 4, -22 - (i - 1) * ROW_H)
                mainRows[i] = row
            end
            local changed = row == ui.hoverRow and row.entry ~= entry
            ui.FillRow(row, entry)
            if changed and GameTooltip:IsOwned(row) then ui.ShowTooltip(row, entry) end
        end
        ui.ReleaseRows(mainRows, visible + 1)
        main:FitListWidth(visible)
    end

    function main:RefreshListLayout()
        if ui.db and not self.auxWidth then DrawMain() end
    end

    main:EnableMouseWheel(true)
    main:SetScript("OnMouseWheel", function(self, delta)
        if not ui.db or self.auxWidth or self.dragRows or not finite(delta) or delta == 0 then return end
        if delta < 0 and not self.hasMore then return end
        if delta > 0 and (self.skip or 0) == 0 then return end
        self.expanded = nil
        local steps = math.max(1, math.floor(math.abs(delta)))
        self.skip = math.max(0, (self.skip or 0) + (delta < 0 and steps or -steps))
        DrawMain(true)
    end)

    -- Both tabs resize the same window and share its saved height.
    local function Cursor()
        local ok, x, y = pcall(GetCursorPosition)
        if ok and finite(x) and finite(y) then return x, y end
    end

    -- Keep the top left fixed while dragging, then restore the right edge
    -- anchor used by compact mode and the auxiliary panels.
    local function ResizeWindow(handle)
        if not main.minWidth or handle.summaryDrag ~= main.auxResizable then return end
        local x, y = Cursor()
        if not x then return end
        local width = math.max(main.minWidth, math.min(main.maxWidth, handle.startWidth + (x - handle.x) / handle.scale))
        local height = math.max(main.auxMin or MIN_WINDOW_HEIGHT, math.min(WindowHeightLimit(), handle.startHeight + (handle.y - y) / handle.scale))
        if math.abs(width - main:GetWidth()) < 0.01 and math.abs(height - main:GetHeight()) < 0.01 then return end
        if not handle.moved then
            main:ClearAllPoints()
            main:SetPoint("TOPLEFT", UIParent, "BOTTOMLEFT", handle.left, handle.top)
            handle.moved = true
        end
        main:SetSize(width, height)
    end

    local function CreateResizeGrip(panel, name, fitHistory)
        local handle = CreateFrame("Button", name, panel)
        handle:SetPoint("BOTTOMRIGHT", -2, 2)
        handle:SetSize(15, 15)
        handle:SetNormalTexture("Interface\\ChatFrame\\UI-ChatIM-SizeGrabber-Up")
        handle:SetHighlightTexture("Interface\\ChatFrame\\UI-ChatIM-SizeGrabber-Highlight")
        handle:EnableMouse(true)
        handle:SetScript("OnMouseDown", function(self, button)
            if button ~= "LeftButton" or not ui.db or ui.db.lockList then return end
            self.dragging = true
            self.startHeight, self.startWidth = main:GetHeight(), main:GetWidth()
            self.listDrag = not main.auxWidth and not fitHistory
            self.summaryDrag = main.auxResizable
            if self.listDrag then
                main.expanded = nil
                main.dragRows = FitRows(self.startHeight)
            end
            if self.listDrag or self.summaryDrag then
                local x, y = Cursor()
                local scale = ns.ReadAPI(main.GetEffectiveScale, main)
                local left, top = ns.ReadAPI(main.GetLeft, main), ns.ReadAPI(main.GetTop, main)
                if x and finite(scale) and scale > 0 and finite(left) and finite(top) then
                    self.x, self.y, self.scale = x, y, scale
                    self.left, self.top = left, top
                    self:SetScript("OnUpdate", ResizeWindow)
                    return
                end
            end
            main:StartSizing((self.listDrag or self.summaryDrag) and "BOTTOMRIGHT" or "BOTTOM")
        end)
        function handle:StopHeightDrag()
            if not self.dragging then return end
            self.dragging = nil
            if self.x then
                self:SetScript("OnUpdate", nil)
                ResizeWindow(self)
                self.x, self.y, self.scale = nil, nil, nil
                if self.moved and not main.auxWidth then KeepMainTopRight() end
                self.moved = nil
            else
                main:StopMovingOrSizing()
            end
            if fitHistory and panel:IsVisible() then KeepMainTopRight() end
            if math.abs(main:GetHeight() - self.startHeight) > 0.5 then
                ui.db[self.summaryDrag and "summaryHeight" or "windowHeight"] = math.floor(main:GetHeight() + 0.5)
            end
            if (self.listDrag or self.summaryDrag) and math.abs(main:GetWidth() - self.startWidth) > 0.5 then
                local key = self.summaryDrag and "summaryWidth" or ui.db.compactItems and "compactWidth" or "windowWidth"
                ui.db[key] = math.floor(main:GetWidth() + 0.5)
            end
            if self.listDrag then
                main.dragRows = nil
                ui.refresh()
            end
            main:SaveListPosition()
        end
        handle:SetScript("OnMouseUp", function(self, button)
            if button == "LeftButton" then
                self:StopHeightDrag()
            elseif button == "RightButton" and ui.db and not ui.db.lockList and not self.dragging then
                ui.db[main.auxResizable and "summaryHeight" or "windowHeight"] = nil
                ApplyWindowHeight()
                if fitHistory then fitHistory() else ui.refresh() end
            end
        end)
        handle:SetScript("OnHide", function(self)
            self:StopHeightDrag()
            ui.ReleaseTooltip(self)
        end)
        handle:SetScript("OnEnter", function(self)
            GameTooltip:SetOwner(self, "ANCHOR_TOP")
            GameTooltip:AddLine(main.auxWidth and not main.auxResizable and Label("Drag to change height", "Перетащи, чтобы изменить высоту")
                or Label("Drag to resize", "Перетащи, чтобы изменить размер"))
            GameTooltip:AddLine(Label("Right-click for automatic height", "ПКМ возвращает автоматическую высоту"))
            ns.Appearance.StyleTooltip(GameTooltip, 1)
            GameTooltip:Show()
        end)
        handle:SetScript("OnLeave", ui.ReleaseTooltip)
        return handle
    end

    local grip = CreateResizeGrip(main, "LootRollsPlusResizeGrip")
    main.resize = grip
    local function HideMainList()
        grip:Hide()
        for _, row in ipairs(mainRows) do row:Hide() end
    end

    local function DismissOutside(panel, keepOpen)
        if not display.MouseFocusMatches(function(focus)
            return focus == main or focus == main.minimapButton or keepOpen and keepOpen(focus)
        end) then panel:Hide() end
    end

    main:SetScript("OnSizeChanged", function(_, width, height)
        if main.history and main.history:IsShown() then
            if main.auxResizable then main.auxWidth = width end
            main.history:SetSize(width, height)
            return
        end
        local picker = main.options and main.options.appearancePicker
        if picker then picker:Relayout() end
        if ui.details then ui.details.Place(main) end
        if not main.dragRows then return end
        local rows = FitRows(height)
        if rows == main.dragRows then
            local visible = 0
            while mainRows[visible + 1] and mainRows[visible + 1]:IsShown() do visible = visible + 1 end
            main:FitListWidth(visible)
            return
        end
        main.dragRows = rows
        DrawMain()
    end)


    function main:NormalizeDimensions(db)
        db.compactItems = db.compactItems == true
        for _, key in ipairs({"windowWidth", "compactWidth", "summaryWidth"}) do
            if not finite(db[key]) or db[key] < 190 or db[key] > 600 then db[key] = nil end
        end
        if not finite(db.summaryHeight) or db.summaryHeight < MIN_WINDOW_HEIGHT or db.summaryHeight > MAX_WINDOW_HEIGHT then
            db.summaryHeight = nil
        end
        if not finite(db.windowHeight) or db.windowHeight < MIN_WINDOW_HEIGHT or db.windowHeight > MAX_WINDOW_HEIGHT then
            local rows = db.visibleRows
            db.windowHeight = finite(rows) and rows >= 1 and rows <= MAX_VISIBLE
                and math.max(MIN_WINDOW_HEIGHT, WINDOW_PADDING + math.floor(rows) * ROW_H) or nil
        end
        db.visibleRows, db.historyHeight = nil, nil
    end

    ui.CreateResizeGrip, ui.PaintButton, ui.TextButton = CreateResizeGrip, PaintButton, TextButton
    ui.HideMainList, ui.DismissOutside = HideMainList, DismissOutside
    ui.histBtn, ui.optBtn, ui.grip = histBtn, optBtn, grip
    ui.ApplyWindowHeight, ui.KeepMainTopRight = ApplyWindowHeight, KeepMainTopRight
    ui.mainWidth = MAIN_WIDTH
    main.DrawList = DrawMain
    main.RestorePosition = RestoreMainPosition
    return main
end
