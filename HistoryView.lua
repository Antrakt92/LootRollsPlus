local _, ns = ...
local display = ns.RollDisplay
local Label = display.Label
local finite = ns.IsFiniteNumber

function ns.CreateHistoryView(ui, main)
    local histBtn, summaryBtn = ui.histBtn, main.summaryButton
    local histRows, dayKeys, pendingItems = ui.historyRows, ui.dayKeys, ui.items
    local L, ROW_H = ui.labels, ui.rowHeight
    local HISTORY_WIDTH, HISTORY_MIN_HEIGHT = 430, 128
    local BuildDayList
    local HISTORY_TOP, HISTORY_PAGER, HISTORY_SEARCH_HEIGHT = 22, 21, 23
    local SEARCH_PAGE_SIZE = 60
    local hist = CreateFrame("Frame", "LootRollsPlusHistory", main)
    main.history = hist
    hist:SetPoint("TOPLEFT")
    hist:SetSize(HISTORY_WIDTH, HISTORY_MIN_HEIGHT)
    hist:Hide()
    tinsert(UISpecialFrames, "LootRollsPlusHistory")

    -- Izquierda: lista de dias. Derecha: loot del dia seleccionado.
    local DAY_W = 88
    local SCROLL_GUTTER = 23

    local dayScroll = CreateFrame("ScrollFrame", "LootRollsPlusDayScroll", hist, "UIPanelScrollFrameTemplate")
    dayScroll:SetPoint("TOPLEFT", 8, -HISTORY_TOP)
    dayScroll.scrollBarHideable = true
    local dayContent = CreateFrame("Frame", nil, dayScroll)
    dayContent:SetSize(DAY_W, 1)
    dayScroll:SetScrollChild(dayContent)

    local scroll = CreateFrame("ScrollFrame", "LootRollsPlusHistoryScroll", hist, "UIPanelScrollFrameTemplate")
    scroll.scrollBarHideable = true
    local content = CreateFrame("Frame", nil, scroll)
    content:SetSize(HISTORY_WIDTH - DAY_W - 24, 1)
    scroll:SetScrollChild(content)
    hist.content = content

    local selectedDay, interruptedWins
    local dayButtons, visitHeaders = {}, {}
    local historyEmpty = ns.Appearance.Text(content, nil, "OVERLAY", "GameFontHighlightSmall")
    hist.breakdown = ns.Appearance.Text(hist, nil, "OVERLAY", "GameFontNormalSmall")
    hist.breakdown:SetPoint("TOPLEFT", 9, -5)
    hist.breakdown:SetPoint("RIGHT", summaryBtn, "LEFT", -5, 0)
    hist.breakdown:SetJustifyH("LEFT")
    hist.breakdown:SetWordWrap(false)
    historyEmpty:SetPoint("TOPLEFT", 3, -3)
    historyEmpty:SetText(L.noRolls)

    local function LayoutHistory()
        local top = HISTORY_TOP + (hist.searchBox:IsShown() and HISTORY_SEARCH_HEIGHT or 0)
        local bottom = not hist.totals and hist.searchPageText:IsShown() and HISTORY_PAGER or 4
        local viewport = math.max(1, hist:GetHeight() - top - bottom)
        if hist.totals then
            viewport = math.max(1, math.floor((viewport + 0.01) / ROW_H)) * ROW_H
            if hist.summary and hist.summary.winners then hist.summary:FitTotals() end
        end
        local showDates = not hist.totals and not hist.searchTerms and #dayKeys > 0
        local datesOverflow = showDates and math.floor(dayContent:GetHeight() - viewport) > 0
        local topOffset = scroll:GetVerticalScroll()
        local limit = math.max(0, math.floor(content:GetHeight() - viewport))
        local itemOverflow = limit > 0
        local showBar = itemOverflow and (not hist.totals or viewport >= 60)
        local dateWidth = showDates and dayContent:GetWidth() or 0
        local itemsLeft = (hist.totals and 4 or 8) + dateWidth + (datesOverflow and SCROLL_GUTTER or 0) + (dateWidth > 0 and 4 or 0)
        local itemWidth = hist:GetWidth() - itemsLeft - 10 - (showBar and SCROLL_GUTTER or 0)
        dayScroll:SetSize(math.max(1, dateWidth), viewport)
        dayScroll:ClearAllPoints()
        dayScroll:SetPoint("TOPLEFT", 8, -top)
        dayScroll:SetShown(showDates)
        scroll:ClearAllPoints()
        scroll:SetPoint("TOPLEFT", itemsLeft, -top)
        scroll:SetSize(itemWidth, viewport)
        content:SetWidth(itemWidth)
        if dayScroll.ScrollBar then dayScroll.ScrollBar:SetShown(datesOverflow) end
        if scroll.ScrollBar then scroll.ScrollBar:SetShown(showBar) end
        if showDates and not datesOverflow then dayScroll:SetVerticalScroll(0) end
        if topOffset > limit then
            scroll:SetVerticalScroll(limit)
            -- A larger viewport can clamp the temporary results without
            -- the player scrolling away from the original position.
            if interruptedWins and interruptedWins.fallbackOffset == topOffset then
                interruptedWins.fallbackOffset = limit
            end
        end
        for _, header in ipairs(visitHeaders) do
            if header:IsShown() then header:SetWidth(itemWidth - 4) end
        end
        for _, row in ipairs(histRows) do
            if row:IsShown() then row:SetWidth(itemWidth) end
        end
    end

    local function HistoryMinimum()
        if #dayKeys > 0 then return HISTORY_MIN_HEIGHT end
        return HISTORY_TOP + ROW_H + 12 + (hist.searchBox:IsShown() and HISTORY_SEARCH_HEIGHT or 0)
    end

    local function FitHistory()
        if not hist.totals and hist:IsShown() and main.auxMin ~= HistoryMinimum() then
            main:EnterAuxiliary(HISTORY_WIDTH, HistoryMinimum())
        end
        hist:SetHeight(main:GetHeight())
        LayoutHistory()
    end

    do
        local function step(frame, delta)
            local rows = hist.totals and 1 or 2
            local target = math.max(0, frame:GetVerticalScroll() - delta * ROW_H * rows)
            frame:SetVerticalScroll(math.min(target, math.max(0, frame:GetVerticalScrollRange())))
        end
        for _, frame in ipairs({scroll, dayScroll}) do
            frame:EnableMouseWheel(true)
            frame:SetScript("OnMouseWheel", step)
        end
        hist:EnableMouseWheel(true)
        hist:SetScript("OnMouseWheel", function(_, delta) step(scroll, delta) end)
    end

    local function ApplyHistorySize()
        if hist.totals then
            main:EnterSummary()
        else
            main:EnterAuxiliary(HISTORY_WIDTH, HistoryMinimum())
            main:PlaceActions(hist.searchButton, hist.myWins)
        end
        hist:SetWidth(main:GetWidth())
    end
    local historyGrip = ui.CreateResizeGrip(hist, "LootRollsPlusHistoryResizeGrip", FitHistory)

    local function DayText(key, color)
        return ui.DayLabel(key) .. (color and " |cff808080(" or " (") .. #ui.days[key] .. (color and ")|r" or ")")
    end

    local function FitDates()
        local maxWidth = 1
        for _, b in ipairs(dayButtons) do
            if b:IsShown() then
                local width = display.MeasureText(b.text, DayText(b.key))
                maxWidth = math.max(maxWidth, finite(width) and math.ceil(width) + 8 or DAY_W)
            end
        end
        maxWidth = math.min(106, maxWidth)
        dayContent:SetWidth(maxWidth)
        for _, b in ipairs(dayButtons) do
            if b:IsShown() then b:SetWidth(maxWidth) end
        end
    end

    local function EnsureSelected()
        if not (selectedDay and ui.days[selectedDay]) then
            local nextDay = dayKeys[#dayKeys]
            if nextDay ~= selectedDay then
                selectedDay = nextDay
                scroll:SetVerticalScroll(0)
                return true
            end
        end
    end

    function hist:VisitStats(visit)
        return ns.History.VisitStats(ui.days, dayKeys, visit, ui.DayKey(visit.startedAt), ui.ParticipantGUID)
    end

    ns.LiveView.PlayerStats = function(player)
        local visit = ui.visits and ui.visits:Get()
        if not visit or player.guid == false then return end
        local _, players = hist:VisitStats(visit)
        local row = players[player.name]
        if row and player.namesake and not (row.guid and player.guid) then return end
        if row and not (row.class and player.class and row.class ~= player.class)
            and not (row.guid and player.guid and row.guid ~= player.guid) then
            return row, visit
        end
    end

    do
        local summary = CreateFrame("Frame", "LootRollsPlusVisitSummary", content)
        hist.summary = summary
        summary:Hide()
        summary.lines = {}
        local columns = {"need", "greed", "pass", "won"}
        local function lineAt(index)
            local line = summary.lines[index]
            if line then return line end
            line = CreateFrame("Frame", nil, summary)
            summary.lines[index] = line
            if index == 1 then
                line:SetPoint("TOPLEFT")
                line:SetPoint("TOPRIGHT")
            end
            line:SetHeight(ROW_H)
            local bg = line:CreateTexture(nil, "BACKGROUND")
            bg:SetAllPoints()
            bg:SetColorTexture(0.16, 0.29, 0.42, index == 1 and 0.55 or index % 2 == 0 and 0.21 or 0.09)
            local right
            for i = #columns, 1, -1 do
                local key = columns[i]
                local label = ns.Appearance.Text(line, nil, "OVERLAY", "GameFontHighlightSmall")
                label:SetWidth(43)
                label:SetJustifyH("CENTER")
                label:SetWordWrap(false)
                if right then label:SetPoint("RIGHT", right, "LEFT", 0, 0) else label:SetPoint("RIGHT", -2, 0) end
                line[key], right = label, label
            end
            line.player = ns.Appearance.Text(line, nil, "OVERLAY", "GameFontHighlightSmall")
            if index == 1 then
                line.player:SetPoint("LEFT", 4, 0)
            else
                line.icon = line:CreateTexture(nil, "ARTWORK")
                line.icon:SetSize(13, 13)
                line.icon:SetPoint("LEFT", 3, 0)
                line.unknown = ns.Appearance.Text(line, nil, "OVERLAY", "GameFontDisableSmall")
                line.unknown:SetPoint("CENTER", line.icon, "CENTER")
                line.unknown:SetText("?")
                line.player:SetPoint("LEFT", line.icon, "RIGHT", 4, 0)
            end
            line.player:SetPoint("RIGHT", right, "LEFT", -3, 0)
            line.player:SetJustifyH("LEFT")
            line.player:SetWordWrap(false)
            return line
        end
        local function inlineIcon(key)
            if key == "won" or key == "pass" then return "" end
            local icon = display.ChoiceIcon(key)
            if icon ~= "" then return icon end
            return key == "need" and "|TInterface\\Buttons\\UI-GroupLoot-Dice:11|t "
                or "|TInterface\\Buttons\\UI-GroupLoot-Coin:11|t "
        end
        local function columnField(key, winners)
            return winners and key ~= "won" and (key .. "Won") or key
        end
        local function columnWidth(label, key, rows, winners, inline)
            if winners and key == "pass" then return 1 end
            if not inline then
                return math.max(43, math.min(72, (display.MeasureText(label, label:GetText()) or 39) + 4))
            end
            -- Allow for the inline die or coin as well as multi-digit counts.
            local field, width, measured = columnField(key, winners), 0, {}
            for _, row in ipairs(rows) do
                local count = row[field] or 0
                if not measured[count] then
                    local value = tostring(count)
                    width = math.max(width, display.MeasureText(label, value) or #value * 7)
                    measured[count] = true
                end
            end
            width = math.ceil(width)
            if key == "won" then return math.max(16, width + 2) end
            return math.max(24, width + 18)
        end
        function summary:FitTotals(winners)
            local inline = hist:GetWidth() < 300 or hist:GetHeight() < HISTORY_TOP + 4 + 3 * ROW_H
            if not winners and self.inline == inline then return end
            winners = winners or self.winners
            self.inline, self.winners = inline, winners
            local height = self:Draw(nil, 0, winners, inline)
            self:SetShown(#winners > 0)
            content:SetHeight(math.max(ROW_H, height))
        end
        function summary:Draw(visit, offset, winners, inline)
            local rows = winners or hist:VisitStats(visit)
            self:ClearAllPoints()
            self:SetPoint("TOPLEFT", 1, -offset)
            self:SetPoint("TOPRIGHT", -1, -offset)
            local title = lineAt(1)
            title:SetShown(not inline)
            title.player:SetText(winners and (not ns.groups.id and dayKeys[#dayKeys] and ui.DayLabel(dayKeys[#dayKeys])
                or Label("Summary", "Итоги")) or (#rows == 0 and L.noRolls or Label("This run", "Заход")))
            for _, key in ipairs(columns) do
                title[key]:SetShown(not winners or key ~= "pass")
                local label = key == "won" and Label("Won", "Побед") or display.ChoiceText(key)
                title[key]:SetText(label)
                title[key]:SetWidth(columnWidth(title[key], key, rows, winners, inline))
            end
            for i, player in ipairs(rows) do
                local line = lineAt(i + 1)
                local y = -(inline and i - 1 or i) * ROW_H
                line:ClearAllPoints()
                line:SetPoint("TOPLEFT", 0, y)
                line:SetPoint("TOPRIGHT", 0, y)
                display.SetClassIcon(line.icon, line.unknown, player.name, player.class)
                ns.Appearance.SetText(line.player, display.ColoredName(player.name, player.class))
                for _, key in ipairs(columns) do
                    local color = key == "won" and "ffffd100" or display.Choices[key].color
                    line[key]:SetWidth(title[key]:GetWidth())
                    local value = player[columnField(key, winners)] or 0
                    line[key]:SetShown(not winners or key ~= "pass")
                    local icon = inline and inlineIcon(key) or ""
                    line[key]:SetText(icon .. display.Tint(tostring(value), value == 0 and "ff888888" or color))
                end
                line:Show()
            end
            for i = #rows + 2, #self.lines do self.lines[i]:Hide() end
            local height = (#rows + (inline and 0 or 1)) * ROW_H
            self:SetHeight(math.max(ROW_H, height))
            self:Show()
            return winners and height or height + 4
        end
    end

    local shownWinsKey

    -- Rows are recycled. Remember the drop and participant under the top
    -- edge, with a pixel fallback if a correction removes them from the list.
    local function ListPosition()
        local top = scroll:GetVerticalScroll()
        -- Scrolling the reduced result set takes precedence over recovery.
        if interruptedWins and interruptedWins.fallbackOffset == top then return interruptedWins end
        local position = {day = selectedDay, visit = hist.expandedVisit, offset = top,
            winsKey = shownWinsKey, page = hist.searchPage, expanded = hist.expandedMatch}
        if top > 0 then
            for _, row in ipairs(histRows) do
                if row.entry and row.offset + ROW_H > top then
                    position.entry, position.inset = row.entry, top - row.offset
                    position.player = row.matchChild and row.displayedPlayer
                    break
                end
            end
        end
        return position
    end

    local function TakeDatePosition()
        local position = hist.datePosition
        hist.datePosition = nil
        if position and position.day == selectedDay then return position end
    end

    local searchCache
    local function BuildEntries(presentationOnly, position)
        local isMyWin, playerKey = ui.NewWinCheck(hist.myWins.active and not hist.totals)
        if hist.totals then
            ui.ReleaseRows(histRows, 1)
            for _, header in ipairs(visitHeaders) do header:Hide() end
            local entries = ns.groups.id and ns.groups.rows or ui.days[dayKeys[#dayKeys]] or {}
            local winners = ns.History.GroupWins(entries, ui.ParticipantGUID)
            local finished, own = 0, 0
            for _, entry in ipairs(entries) do
                if entry.done and not entry.ambiguous and not entry.stale then
                    finished = finished + 1
                    if isMyWin(entry) then own = own + 1 end
                end
            end
            hist.breakdown:SetText(Label("My wins", "Мои выигрыши") .. "  " .. own .. " / " .. finished)
            hist.summary:FitTotals(winners)
            historyEmpty:SetShown(#winners == 0)
            historyEmpty:SetText(#entries > 0 and Label("No winners yet", "Победителей пока нет") or L.noRolls)
            return
        end
        -- The client can temporarily hide the player's identity. Keep just
        -- the bookmark while My wins is incomplete, never the old visible rows.
        interruptedWins = nil
        if position then
            hist.expandedVisit = position.visit
            if playerKey and position.winsKey and position.winsKey ~= playerKey then
                interruptedWins = position
            end
        end
        local groups, byVisit = {}, {}
        local participants, matches = {}, {}
        local include = hist.myWins.active and isMyWin or nil
        local function addEntry(entry, day)
            local key = entry.visit and (entry.visit.id .. ":" .. entry.visit.startedAt)
                or (entry.legacy and "legacy" or "outside")
            if day then key = day .. ":" .. key end
            local group = byVisit[key]
            if not group then
                group = { key = key, visit = entry.visit, imported = entry.legacy, entries = {}, day = day }
                byVisit[key] = group
                groups[#groups + 1] = group
            end
            group.entries[#group.entries + 1] = entry
        end

        local page, more = hist.searchPage, false
        if hist.searchTerms then
            local samePlayer = searchCache and searchCache.playerKey == playerKey
            if position and not samePlayer then
                page, hist.expandedMatch = position.page, position.expanded
            end
            local results
            if presentationOnly and samePlayer then
                results, more = searchCache.results, searchCache.more
            else
                local function search(start)
                    return ns.History.SearchPage(ui.days, dayKeys, hist.searchTerms, start, SEARCH_PAGE_SIZE,
                        include, hist.searchMemo, hist.needOnly.active, ui.ParticipantGUID)
                end
                results, more = search((page - 1) * SEARCH_PAGE_SIZE + 1)
                if #results == 0 and page > 1 then
                    page = 1
                    scroll:SetVerticalScroll(0)
                    results, more = search(1)
                end
                searchCache = { results = results, more = more, playerKey = playerKey }
            end
            -- A cached first page must not inherit the missing page's scroll.
            if position and position.page ~= page then position = nil end
            hist.searchPage = page
            for _, result in ipairs(results) do
                addEntry(result.entry, result.day)
                participants[result.entry] = result.participant
                matches[result.entry] = result.matches
            end
        else
            local entries = selectedDay and ui.days[selectedDay]
            for i = entries and #entries or 0, 1, -1 do
                local entry = entries[i]
                if not include or include(entry) then addEntry(entry) end
            end
        end
        hist.searchPrev:SetShown(page > 1)
        hist.searchNext:SetShown(more)
        hist.searchPageText:SetShown(page > 1 or more)
        hist.searchPageText:SetText(Label("Page %d", "Страница %d"):format(page))

        pendingItems:KeepLiveWarnings()
        hist.summary:Hide()
        local target, expandedOffset
        local rowIndex, headerIndex, offset = 0, 0, 0
        for groupIndex, group in ipairs(groups) do
            if groupIndex > 1 then offset = offset + 4 end
            if group.day or group.visit or not group.imported then
                headerIndex = headerIndex + 1
                local header = visitHeaders[headerIndex]
                if not header then
                    header = CreateFrame("Button", "LootRollsPlusVisit" .. headerIndex, content)
                    header:SetSize(content:GetWidth() - 4, ROW_H)
                    header.text = ns.Appearance.Text(header, nil, "OVERLAY", "GameFontNormal")
                    header.text:SetAllPoints()
                    header.text:SetJustifyH("LEFT")
                    header.text:SetWordWrap(false)
                    header:SetHighlightTexture("Interface\\Buttons\\WHITE8X8")
                    header:GetHighlightTexture():SetVertexColor(1, 1, 1, 0.08)
                    display.TrackLeftPress(header, function(self) return self.visitKey end)
                    header:SetScript("OnClick", function(self, button)
                        local press = display.TakeLeftPress(self, button)
                        if not self.visitKey or (press and (press.cancelled or press.target ~= self.visitKey)) then return end
                        ui.HideAttachedDetails(hist)
                        if hist.expandedVisit == self.visitKey then hist.expandedVisit = nil
                        else hist.expandedVisit = self.visitKey end
                        BuildEntries(true)
                        FitHistory()
                        local top = scroll:GetVerticalScroll()
                        if hist.expandedVisit and (self.offset < top
                            or self.offset + ROW_H + 4 + hist.summary:GetHeight() > top + scroll:GetHeight()) then
                            top = self.offset
                        end
                        scroll:SetVerticalScroll(math.min(top, scroll:GetVerticalScrollRange()))
                    end)
                    visitHeaders[headerIndex] = header
                end
                header:ClearAllPoints()
                header:SetPoint("TOPLEFT", 3, -offset)
                local prefix = group.day and ui.DayLabel(group.day) or nil
                local separator = ns.Locale.Separator()
                local context = group.visit and (display.Escape(group.visit.name) .. separator .. date("%H:%M", group.visit.startedAt))
                    or not group.imported and Label("No dungeon recorded", "Подземелье не записано") or nil
                header.visitKey = group.visit and group.key
                header.offset = offset
                header:EnableMouse(header.visitKey ~= nil)
                local expanded = header.visitKey and header.visitKey == hist.expandedVisit
                local caption = prefix and context and (prefix .. separator .. context) or prefix or context
                local marker = header.visitKey and (expanded and "[-] " or "[+] ") or ""
                ns.Appearance.SetText(header.text, marker .. caption)
                header:Show()
                offset = offset + ROW_H + 4
                if expanded then offset = offset + hist.summary:Draw(group.visit, offset) end
            end
            for _, e in ipairs(group.entries) do
                local people = matches[e]
                local expanded = people and hist.expandedMatch == e
                if expanded then expandedOffset = offset end
                for index = 0, expanded and #people or 0 do
                    rowIndex = rowIndex + 1
                    local row = histRows[rowIndex]
                    if not row then
                        row = ui.MakeRow(content, content:GetWidth())
                        histRows[rowIndex] = row
                    end
                    row:ClearAllPoints()
                    row:SetPoint("TOPLEFT", 0, -offset)
                    row.offset = offset
                    -- Fall back to the drop if a corrected vote no longer matches.
                    if position and e == position.entry and (index == 0 or people[index].name == position.player) then
                        target = offset + position.inset
                    end
                    row.matchChild = index > 0
                    row.grouped = people and index == 0 and ((expanded and "[-] " or "[+] ")
                        .. Label("Players", "Игроки") .. " " .. #people) or nil
                    row.toggleGroup = hist.ToggleMatch
                    local participant = participants[e]
                    if index > 0 and people[index].name ~= e.winner then participant = people[index] end
                    if row == ui.hoverRow and (row.entry ~= e or row.participant ~= participant) then
                        ui.ReleaseTooltip(row)
                        ui.hoverRow = nil
                    end
                    local lost = participant and e.winner and participant.type ~= "pass" and participant.type ~= "undecided"
                    local item
                    if row.matchChild then
                        item = not participant and ("|cffffd100" .. L.winner .. "|r")
                            or lost and display.Tint(Label("Lost", "Проигрыш"), "ff9a9a9a") or ""
                    else
                        local prefix = date("%H:%M", e.t)
                        if lost then prefix = prefix .. ns.Locale.Separator() .. Label("Lost", "Проигрыш") end
                        item = "|cff9a9a9a" .. prefix .. "|r " .. e.link
                        local source = ui.ItemLine(e)
                        if source then item = item .. "|cff9a9a9a" .. ns.Locale.Separator() .. display.Escape(source) .. "|r" end
                    end
                    pendingItems:SetHistoryRow(row, rowIndex)
                    ui.FillRow(row, e, include ~= nil or isMyWin(e), item, participant)
                    pendingItems:SetHistoryRow()
                    offset = offset + ROW_H
                end
            end
        end
        if not expandedOffset then hist.expandedMatch = nil end
        pendingItems:EndHistory()
        ui.ReleaseRows(histRows, rowIndex + 1)
        if not hist.summary:IsShown() then hist.expandedVisit = nil end
        for index = headerIndex + 1, #visitHeaders do visitHeaders[index]:Hide() end
        local empty = hist.searchTerms and Label("No matching rolls", "Ничего не найдено")
            or hist.myWins.active and Label("No wins on this date", "В этот день выигрышей нет") or L.noRolls
        historyEmpty:SetText(empty)
        historyEmpty:SetShown(rowIndex == 0)
        shownWinsKey = rowIndex > 0 and playerKey or nil
        content:SetHeight(math.max(offset, ROW_H))
        return expandedOffset, target or (position and position.offset)
    end

    local function ShowEntries(position, presentationOnly)
        local _, target = BuildEntries(presentationOnly, position)
        FitHistory()
        -- Fit first: the search field and pager change the available range.
        if target then
            target = math.max(0, math.min(target, scroll:GetVerticalScrollRange()))
            if target ~= scroll:GetVerticalScroll() then scroll:SetVerticalScroll(target) end
        end
        if interruptedWins then interruptedWins.fallbackOffset = scroll:GetVerticalScroll() end
    end

    function hist.ToggleMatch(row)
        ui.HideAttachedDetails(hist)
        if hist.expandedMatch == row.entry then hist.expandedMatch = nil else hist.expandedMatch = row.entry end
        -- Rebuilding may recycle the clicked row when the previous group closes.
        local offset = BuildEntries(true)
        FitHistory()
        local top = scroll:GetVerticalScroll()
        if offset and (offset < top or offset + 2 * ROW_H > top + scroll:GetHeight()) then
            scroll:SetVerticalScroll(math.min(offset, scroll:GetVerticalScrollRange()))
        end
    end

    hist.myWins = ui.TextButton(function() return Label("My wins", "Мои выигрыши") end, hist, "LootRollsPlusMyWins")
    hist.myWins:SetScript("OnClick", function(self)
        self.active = not self.active
        ui.PaintButton(self)
        hist.searchPage = 1
        hist.datePosition = nil
        ui.HideAttachedDetails(hist)
        scroll:SetVerticalScroll(0)
        BuildEntries()
        FitHistory()
    end)

    hist.searchPage = 1
    hist.searchPrev = ui.TextButton(function() return Label("Previous", "Назад") end, hist, "LootRollsPlusHistorySearchPrevious")
    hist.searchPrev:SetPoint("BOTTOMLEFT", 8, 3)
    hist.searchNext = ui.TextButton(function() return Label("Next", "Далее") end, hist, "LootRollsPlusHistorySearchNext")
    hist.searchNext:SetPoint("BOTTOMRIGHT", -25, 3)
    hist.searchPageText = ns.Appearance.Text(hist, nil, "OVERLAY", "GameFontHighlightSmall")
    hist.searchPageText:SetPoint("BOTTOM", 0, 5)
    hist.searchPrev:Hide()
    hist.searchNext:Hide()
    hist.searchPageText:Hide()

    do
        local button = ui.TextButton(function() return Label("Search", "Поиск") end, hist, "LootRollsPlusHistorySearchButton")
        hist.searchButton = button
        local box = CreateFrame("EditBox", "LootRollsPlusHistorySearchBox", hist, "SearchBoxTemplate")
        ns.Appearance.Track(box)
        if box.Instructions then
            ns.Appearance.Track(box.Instructions)
            ns.Appearance.Bind(function() box.Instructions:SetText(Label("Search", "Поиск")) end)
        end
        hist.searchBox = box
        local needOnly = ui.TextButton(function() return Label("Need only", "Только Need") end, hist, "LootRollsPlusHistoryNeedOnly")
        hist.needOnly = needOnly
        needOnly:SetPoint("TOPRIGHT", -10, -HISTORY_TOP - 1)
        needOnly:Hide()
        box:SetPoint("TOPLEFT", 12, -HISTORY_TOP)
        box:SetPoint("TOPRIGHT", needOnly, "TOPLEFT", -6, 1)
        box:SetHeight(20)
        local left, right, top, bottom = box:GetTextInsets()
        box:SetTextInsets(math.max(left, 16), math.max(right, 18), top, bottom)
        box:SetAutoFocus(false)
        box:SetMaxLetters(512)
        box:Hide()

        local revision, appliedText = 0, ""
        local function changePage(page, position)
            hist.expandedMatch = nil
            hist.searchPage = page
            ui.HideAttachedDetails(hist)
            scroll:SetVerticalScroll(0)
            ShowEntries(position)
        end
        hist.searchPrev:SetScript("OnClick", function() changePage(hist.searchPage - 1) end)
        hist.searchNext:SetScript("OnClick", function() changePage(hist.searchPage + 1) end)

        local function queryText()
            return ns.CleanValue(box:GetText(), "string") or ""
        end
        local function readTerms()
            appliedText = queryText()
            local terms = box:IsShown() and ns.History.SearchTerms(appliedText)
            return terms or (needOnly.active and {}) or nil
        end
        local function applySearch()
            local terms = readTerms()
            if not terms and not hist.searchTerms then
                FitHistory()
                return
            end
            if terms and not hist.searchTerms then hist.datePosition = ListPosition() end
            hist.searchTerms = terms or nil
            changePage(1, not terms and TakeDatePosition())
            if not terms then searchCache = nil end
        end

        -- A navigation click can arrive before OnTextChanged or its timer.
        local function flushSearch()
            revision = revision + 1
            if queryText() ~= appliedText then applySearch() end
        end

        needOnly:SetScript("OnClick", function(self)
            self.active = not self.active
            ui.PaintButton(self)
            revision = revision + 1
            applySearch()
        end)

        local function closeSearch()
            appliedText = ""
            revision = revision + 1
            button.active = nil
            ui.PaintButton(button)
            needOnly.active = nil
            needOnly:Hide()
            ui.PaintButton(needOnly)
            box:ClearFocus()
            box:Hide()
            box:SetText("")
        end
        hist.closeSearch = function()
            closeSearch()
            hist.searchTerms, hist.searchPage = nil, 1
            hist.searchMemo, searchCache = nil, nil
            hist.searchPrev:Hide()
            hist.searchNext:Hide()
            hist.searchPageText:Hide()
        end
        function hist:SaveSearch()
            if not box:IsShown() then return end
            flushSearch()
            return {text = appliedText, need = needOnly.active, position = ListPosition()}
        end
        function hist:OpenSearch(saved)
            if saved then
                box:SetText(saved.text)
                needOnly.active = saved.need
                ui.PaintButton(needOnly)
            end
            button.active = true
            ui.PaintButton(button)
            self.searchMemo = setmetatable({}, { __mode = "k" })
            needOnly:Show()
            box:Show()
            if saved then
                self.searchTerms = readTerms()
            else
                FitHistory()
                box:SetFocus()
            end
        end
        button:SetScript("OnClick", function()
            if box:IsShown() then
                closeSearch()
                applySearch()
                hist.searchMemo = nil
            else
                hist:OpenSearch()
            end
        end)
        box:HookScript("OnTextChanged", function()
            local text = queryText()
            ns.Appearance.StyleText(box, text)
            if not box:IsShown() or not hist:IsShown() then return end
            revision = revision + 1
            -- Restoring a saved search can notify us after the box is shown.
            if text == appliedText then return end
            local requested = revision
            C_Timer.After(0.12, function()
                if revision == requested and box:IsVisible() then flushSearch() end
            end)
        end)
        box:SetScript("OnEnterPressed", function()
            flushSearch()
            box:ClearFocus()
        end)
        box:SetScript("OnEscapePressed", function()
            closeSearch()
            applySearch()
            hist.searchMemo = nil
        end)
    end

    local function SelectDay(key)
        if key ~= selectedDay then
            hist.expandedVisit = nil
            ui.HideAttachedDetails(hist)
        end
        selectedDay = key
        BuildDayList()
        BuildEntries()
        FitHistory()
        scroll:SetVerticalScroll(0)
    end

    BuildDayList = function()
        if hist.totals or not hist:IsShown() then return end
        for i = #dayKeys, 1, -1 do
            local idx = #dayKeys - i + 1
            local b = dayButtons[idx]
            if not b then
                b = CreateFrame("Button", nil, dayContent)
                b:SetSize(DAY_W, ROW_H)
                b:RegisterForClicks("LeftButtonUp")
                b:SetPoint("TOPLEFT", 0, -(idx - 1) * ROW_H)
                b.text = ns.Appearance.Text(b, nil, "OVERLAY", "GameFontNormalSmall")
                b.text:SetPoint("LEFT", 4, 0)
                b.text:SetPoint("RIGHT", -4, 0)
                b.text:SetJustifyH("LEFT")
                b.text:SetWordWrap(false)
                b.sel = b:CreateTexture(nil, "BACKGROUND")
                b.sel:SetAllPoints()
                b.sel:SetColorTexture(0.2, 0.5, 1, 0.3)
                b:SetHighlightTexture("Interface\\Buttons\\WHITE8X8")
                b:GetHighlightTexture():SetVertexColor(1, 1, 1, 0.08)
                display.TrackLeftPress(b, function(self) return self.key end)
                b:SetScript("OnClick", function(self, button)
                    local press = display.TakeLeftPress(self, button)
                    if self.key and (not press or (not press.cancelled and press.target == self.key)) then
                        SelectDay(self.key)
                    end
                end)
                dayButtons[idx] = b
            end
            b.key = dayKeys[i]
            b.count = #ui.days[b.key]
            b.text:SetText(DayText(b.key, true))
            b.sel:SetShown(b.key == selectedDay)
            b:Show()
        end
        for i = #dayKeys + 1, #dayButtons do
            dayButtons[i].key = nil
            dayButtons[i]:Hide()
        end
        FitDates()
        dayContent:SetHeight(math.max(#dayKeys * ROW_H, 1))
    end

    local function UpdateDayCount(key)
        if hist.totals then return end
        for _, b in ipairs(dayButtons) do
            if b:IsShown() and b.key == key then
                if b.count ~= #ui.days[key] then
                    b.count = #ui.days[key]
                    b.text:SetText(DayText(key, true))
                    FitDates()
                end
                return
            end
        end
    end

    function hist.Toggle(totals, showDates)
        totals = totals == true
        local saved = not showDates and not totals and main.options.savedSearch
        main.options:Hide()
        if hist:IsShown() and hist.totals ~= totals then hist:Hide() end
        if hist:IsShown() then
            hist:Hide()
        else
            hist.totals = totals
            hist.breakdown:SetShown(totals)
            hist.searchButton:SetShown(not totals)
            hist.myWins:SetShown(not totals)
            main:Show()
            hist:Show()
            ApplyHistorySize()
            EnsureSelected()
            if saved then hist:OpenSearch(saved) end
            BuildDayList()
            local position = not totals and (saved and hist.searchTerms and saved.position or TakeDatePosition())
            if not position then scroll:SetVerticalScroll(0) end
            ShowEntries(position)
        end
    end
    histBtn:SetScript("OnClick", function() hist.Toggle(false, true) end)
    summaryBtn:SetScript("OnClick", function() hist.Toggle(true) end)

    local function MarkTab(totals, active)
        local button = totals and summaryBtn or histBtn
        button.active = active
        ui.PaintButton(button)
    end

    hist:SetScript("OnShow", function(self)
        historyGrip:SetSize(10, 10)
        historyGrip:SetShown(not ui.db.lockList)
        self:RegisterEvent("GLOBAL_MOUSE_DOWN")
        MarkTab(self.totals, true)
        ui.HideAttachedDetails(main)
        ui.HideMainList()
    end)
    hist:SetScript("OnHide", function(self)
        if self:IsShown() then self:Hide() end
        self:UnregisterEvent("GLOBAL_MOUSE_DOWN")
        historyGrip:StopHeightDrag()
        ui.HideAttachedDetails(self)
        if not self.totals and not self.searchTerms then
            self.datePosition = ListPosition()
        end
        shownWinsKey, interruptedWins = nil, nil
        MarkTab(self.totals, nil)
        self.totals, self.summary.winners = nil, nil
        self.closeSearch()
        self.expandedVisit, self.expandedMatch = nil, nil
        ui.ReleaseRows(histRows, 1)
        main:LeaveAuxiliary()
    end)
    hist:SetScript("OnEvent", function(self)
        ui.DismissOutside(self, function(focus) return ui.OwnsComparison(self, focus) end)
    end)

    hist:SetScript("OnSizeChanged", function(self)
        if not self:IsShown() then return end
        LayoutHistory()
        ui.PlaceHistoryComparison()
    end)
    function hist:Refresh(key, presentationOnly)
        if hist:IsShown() then
            local changedDay = EnsureSelected()
            if key and not changedDay then
                UpdateDayCount(key)
                if hist.totals or hist.searchTerms or key == selectedDay or hist.expandedVisit then
                    ShowEntries(not hist.totals and ListPosition())
                else
                    FitHistory()
                end
            else
                BuildDayList()
                ShowEntries(not hist.totals and not changedDay and ListPosition(), presentationOnly and not changedDay)
            end
        end
    end

    function hist:Resize()
        historyGrip:StopHeightDrag()
        ApplyHistorySize()
        FitHistory()
    end
    return hist
end
