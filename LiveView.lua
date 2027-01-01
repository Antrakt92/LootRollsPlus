local _, ns = ...

local view = {}
ns.LiveView = view
local display = ns.RollDisplay

local ROW_HEIGHT, MAX_ROWS, PARTY_ROWS = 15, 8, 5
local PADDING, GAP, WIDTH, MIN_WIDTH = 5, 5, 205, 174
local DETAIL_HEADER = 24
local ITEM_INSET = 21
local isSecret = issecretvalue or function() return false end
local cards, demoAnchors = {}, {}
local layoutObstacles = {}
local details
local showDetails
local geometryWatch = CreateFrame("Frame", "LootRollsPlusLiveGeometry", UIParent)
geometryWatch:Hide()

local tint = display.Tint
local shortChoices = ns.Locale.Labels({
    need = {"Need", "Нужда"}, greed = {"Greed", "Алчн."}, pass = {"Pass", "Отказ"},
    offspec = {"Off", "Доп."}, disenchant = {"DE", "Расп."}, transmog = {"TM", "Обл."},
    waiting = {"Wait", "Ждут"},
})
local countOrder = { "need", "greed", "pass", "offspec", "disenchant", "transmog", "waiting" }
local messages = ns.Locale.Labels({
    noResponses = {"No responses yet", "Пока нет ответов"},
    waitingForData = {"Waiting for roll data", "Ожидание данных"},
    allPassed = {"Everyone passed", "Все отказались"},
    overlapping = {"Overlapping rolls", "Совпавшие розыгрыши"},
    winnerLabel = {"Winner", "Победитель"},
    playersLabel = {"Players", "Игроки"},
    demoLabel = {"Demo", "Демо"},
    noMatchingRolls = {"No matching rolls", "Нет подходящих роллов"},
})
local noPlayers = {}

local function buildCounts(entry, first, last, compact)
    local counts = {}
    for i = first, last do
        local choice = countOrder[i]
        local count = entry.counts[choice] or 0
        if i <= 3 or count > 0 then
            local icon = display.ChoiceIcon(choice)
            local text = compact and icon ~= "" and tostring(count) or shortChoices[choice] .. " " .. count
            counts[#counts + 1] = icon .. tint(text, display.Choices[choice].color)
        end
    end
    return table.concat(counts, ns.Locale.Separator())
end

local function font(parent, justification)
    local text = ns.Appearance.Text(parent, nil, "OVERLAY", "GameFontHighlightSmall")
    text:SetJustifyH(justification or "LEFT")
    text:SetWordWrap(false)
    text:SetMaxLines(1)
    return text
end

local function newPanel(name)
    local frame = display.NewPanel(name, nil, nil, nil, 0.86)
    frame:SetFrameStrata("DIALOG")
    frame:Hide()
    return frame
end

local function playerFields(row)
    row.classIcon = row:CreateTexture(nil, "ARTWORK")
    row.classIcon:SetSize(13, 13)
    row.classIcon:SetPoint("LEFT", 1, 0)
    row.classUnknown = ns.Appearance.Text(row, nil, "OVERLAY", "GameFontDisableSmall")
    row.classUnknown:SetPoint("CENTER", row.classIcon, "CENTER")
    row.classUnknown:SetText("?")
    row.result = font(row, "RIGHT")
    row.result:SetPoint("RIGHT", -1, 0)
    row.name = font(row)
    row.name:SetPoint("LEFT", row.classIcon, "RIGHT", 4, 0)
    row.name:SetPoint("RIGHT", row.result, "LEFT", -4, 0)
end

local function drawPlayer(row, player, short, hideIcon)
    display.SetClassIcon(row.classIcon, row.classUnknown, not hideIcon and player and player.name or nil, player and player.class)
    if hideIcon ~= row.hideIcon then
        row.hideIcon = hideIcon
        row.name:SetPoint("LEFT", hideIcon and row or row.classIcon, hideIcon and "LEFT" or "RIGHT", hideIcon and 1 or 4, 0)
    end
    if player then
        local name = short and display.ShortName(player.name, row.liveCard.entry.players) or player.name
        ns.Appearance.SetText(row.name, display.ColoredName(name, player.class))
    else
        ns.Appearance.SetText(row.name, "")
    end
end

local function fits(fontString, text, width)
    local measured = display.MeasureText(fontString, text)
    return not measured or measured <= width
end

local function rowResult(text, player, width)
    local choice = player.choice
    local full = display.ChoiceText(choice, player.roll, true)
    local warning = display.WarningDot(player.warning)
    if not full then return "" end
    full = warning .. full
    if fits(text, full, width) then return full end
    local icon = display.ChoiceIcon(choice)
    local number = player.roll and " " .. player.roll or ""
    local color = display.Choices[choice].color
    local abbreviated = warning .. icon .. tint(shortChoices[choice] .. number, color)
    if fits(text, abbreviated, width) then return abbreviated end
    local shortText = warning .. tint(shortChoices[choice] .. number, color)
    if fits(text, shortText, width) then return shortText end
    local value = player.roll and tint(tostring(player.roll), color) or ""
    if icon ~= "" and fits(text, warning .. icon .. value, width) then return warning .. icon .. value end
    return player.roll and warning .. value or shortText
end

local function sameRoll(left, right)
    return left and right and left.id == right.id and left.generation == right.generation
        and left.link == right.link and left.demo == right.demo
end

local function releaseTooltip(self)
    if GameTooltip:IsOwned(self) then GameTooltip:Hide() end
end

local function leavePlayer(self)
    if view.hoveredRow == self then view.hoveredRow = nil end
    releaseTooltip(self)
end

local function showPlayer(self)
    local card, player = self.liveCard, self.livePlayer
    local entry = card and card.entry
    if not player or not entry or entry.ambiguous then return end
    local stats, visit
    if not entry.demo and view.PlayerStats then stats, visit = view.PlayerStats(player) end
    if not stats and not player.warning then return end
    view.hoveredRow = self
    GameTooltip:SetOwner(self, card.onRight and "ANCHOR_RIGHT" or "ANCHOR_LEFT")
    GameTooltip:AddLine(display.PlayerText(player.name, player.class or (stats and stats.class)))
    display.ExplainWarning(GameTooltip, player.warning)
    if stats then
        GameTooltip:AddLine(display.Escape(visit.name), 1, 0.84, 0.32)
        for _, key in ipairs({"need", "greed", "pass"}) do
            local count = tostring(stats[key])
            if key ~= "pass" and stats[key] > 0 then
                count = count .. ns.Locale.Separator() .. display.Label("Won", "Побед") .. " " .. stats[key .. "Won"]
            end
            GameTooltip:AddDoubleLine(display.ChoiceText(key), count, 1, 1, 1, 1, 1, 1)
        end
    end
    ns.Appearance.StyleTooltip(GameTooltip, 1)
    GameTooltip:Show()
end

function view:RefreshStats()
    local row = self.hoveredRow
    if not row then return end
    self.hoveredRow = nil
    if not GameTooltip:IsOwned(row) then return end
    if row:IsVisible() then showPlayer(row) end
    if not self.hoveredRow then releaseTooltip(row) end
end

local function playerButton(row)
    row:RegisterForClicks("LeftButtonUp")
    row:SetHighlightTexture("Interface\\Buttons\\WHITE8X8")
    row:GetHighlightTexture():SetVertexColor(1, 1, 1, 0.08)
    row:SetScript("OnEnter", showPlayer)
    row:SetScript("OnLeave", leavePlayer)
    row:SetScript("OnHide", leavePlayer)
    display.TrackLeftPress(row, function(self)
        local entry = self.liveCard and self.liveCard.entry
        local player = self.livePlayer
        if not entry or not entry.canInspect or not player then return end
        return {id = entry.id, link = entry.link, generation = entry.generation, demo = entry.demo,
            memberGUID = not entry.demo and ns.InspectMemberGUID(player.name, player.class, player.guid),
            name = player.name, class = player.class, guid = player.guid}
    end)
    row:SetScript("OnClick", function(self, button)
        local press = display.TakeLeftPress(self, button)
        local card, player = self.liveCard, self.livePlayer
        if card and card.entry and card.entry.canInspect and player and view.OnPlayerClick then
            local entry, target = card.entry, press and press.target
            if press and (press.cancelled or not sameRoll(target, entry) or target.name ~= player.name
                or target.class ~= player.class or target.guid ~= player.guid
                or not entry.demo and ns.InspectMemberGUID(player.name, player.class, player.guid) ~= target.memberGUID) then return end
            leavePlayer(self)
            view.OnPlayerClick(card, entry, player, self)
        end
    end)
end

local function bindPlayer(row, card, player, panel)
    local previous = row.livePlayer
    row.liveCard, row.livePlayer, row.livePanel = card, player, panel or card
    local clickable = player ~= nil and card.entry.canInspect == true
    row:EnableMouse(clickable)
    if player and not clickable and not card.entry.demo then row:SetMouseMotionEnabled(true) end
    row:SetShown(player ~= nil)
    if view.hoveredRow == row and (not previous or not player or previous.name ~= player.name
        or previous.class ~= player.class or previous.guid ~= player.guid
        or previous.namesake ~= player.namesake or previous.warning ~= player.warning) then view:RefreshStats() end
end

local function newRows(parent, count, top)
    local rows = {}
    for i = 1, count do
        local row = CreateFrame("Button", nil, parent)
        row:SetPoint("TOPLEFT", PADDING, -top - (i - 1) * ROW_HEIGHT)
        row:SetPoint("TOPRIGHT", -PADDING, -top - (i - 1) * ROW_HEIGHT)
        row:SetHeight(ROW_HEIGHT)
        row.highlight = row:CreateTexture(nil, "BACKGROUND")
        row.highlight:SetAllPoints()
        row.highlight:SetColorTexture(0.18, 0.25, 0.38, 0.65)
        playerFields(row)
        playerButton(row)
        rows[i] = row
    end
    return rows
end

local function drawRows(rows, players, offset, inset, width, card, short, panel, visibleRows)
    local resultWidth = math.floor((width - 2 * PADDING - inset) * 0.49)
    for i, row in ipairs(rows) do
        local player = (not visibleRows or i <= visibleRows) and players[i + offset] or nil
        bindPlayer(row, card, player, panel)
        if player then
            row.result:SetPoint("RIGHT", -1 - inset, 0)
            local result = rowResult(row.result, player, resultWidth)
            local measured = display.MeasureText(row.result, result)
            row.result:SetWidth(measured and math.min(resultWidth, math.max(24, math.ceil(measured) + 2)) or resultWidth)
            row.result:SetText(result)
            drawPlayer(row, player, short)
            row.highlight:SetShown(player.isSelf == true)
        end
    end
end

local finite = ns.IsFiniteNumber
local read = ns.ReadAPI

local function asFrame(frame)
    if not isSecret(frame) and (type(frame) == "table" or type(frame) == "userdata") then return frame end
end

local function scalePosition(frame, method)
    if not asFrame(frame) then return end
    local value = read(frame[method], frame)
    local scale, parentScale = read(frame.GetEffectiveScale, frame), read(UIParent.GetEffectiveScale, UIParent)
    if not finite(value) or not finite(scale) or scale <= 0 or not finite(parentScale) or parentScale <= 0 then return end
    local coordinate = value * scale / parentScale
    if finite(coordinate) then return coordinate end
end
view.ScreenCoordinate = scalePosition

local function frameRect(frame, reserveUnknownHeight)
    local left, right = scalePosition(frame, "GetLeft"), scalePosition(frame, "GetRight")
    if not left or not right or left >= right then return end
    local bottom, top = scalePosition(frame, "GetBottom"), scalePosition(frame, "GetTop")
    local estimated = not bottom or not top or bottom >= top
    if estimated then
        if not reserveUnknownHeight then return end
        local screenHeight = read(UIParent.GetHeight, UIParent)
        if not finite(screenHeight) or screenHeight <= 0 then return end
        if bottom and not top and bottom < screenHeight then
            bottom, top = math.max(0, bottom), screenHeight
        elseif top and not bottom and top > 0 then
            bottom, top = 0, math.min(screenHeight, top)
        else
            bottom, top = 0, screenHeight
        end
    end
    return { left = left, right = right, bottom = bottom, top = top, estimated = estimated }
end

local function addVisibleRect(rectangles, frame, seen)
    if not asFrame(frame) or (seen and seen[frame]) then return end
    if seen then seen[frame] = true end
    if read(frame.IsVisible, frame) ~= true then return end
    local bounds = frameRect(frame, true)
    if bounds then
        bounds.anchor = frame
        rectangles[#rectangles + 1] = bounds
    end
    return true
end

function view.VisiblePawnRects()
    local rectangles = {}
    for i = 1, 4 do
        local advisor = _G["PawnUI_LootUpgradeAdvisor" .. i]
        if addVisibleRect(rectangles, advisor) then addVisibleRect(rectangles, advisor.arrow) end
    end
    return rectangles
end

function view.VisiblePromptRects()
    local rectangles, seen = {}, {}

    -- The source omits rolls whose item cannot be read. Their buttons still need space.
    local container = _G.GroupLootContainer
    if not isSecret(container) and type(container) == "table" then
        local frames = container.rollFrames
        if not isSecret(frames) and type(frames) == "table" then
            for _, anchor in pairs(frames) do addVisibleRect(rectangles, anchor, seen) end
        end
    end
    for _, entry in ipairs(geometryWatch.entries or {}) do
        addVisibleRect(rectangles, entry.anchor, seen)
    end
    return rectangles
end

local function overlaps(rect, obstacle, owner)
    if owner and obstacle.reservedFor == owner then return false end
    return rect.left < obstacle.right and obstacle.left < rect.right
        and rect.bottom < obstacle.top and obstacle.bottom < rect.top
end

function view.RectOverlaps(rect, obstacles, owner)
    for _, obstacle in ipairs(obstacles) do
        if overlaps(rect, obstacle, owner) then return true end
    end
    return false
end

local function rectAt(left, bottom, width, height)
    return { left = left, right = left + width, bottom = bottom, top = bottom + height }
end

local function clampedBounds(left, bottom, width, height, screenHeight)
    if not bottom then return rectAt(left, 0, width, screenHeight) end
    return rectAt(left, math.max(0, math.min(bottom, screenHeight - height)), width, height)
end

local function verticalRect(anchor, width, height, screenWidth, screenHeight, owner)
    if not finite(screenHeight) or screenHeight < height + 2 * GAP then return end
    local left = math.max(GAP, math.min(anchor.left, screenWidth - width - GAP))
    local function find(above)
        local start = above and anchor.top + GAP or anchor.bottom - height - GAP
        local bottom = start
        while bottom >= GAP and bottom + height <= screenHeight - GAP do
            local rect = rectAt(left, bottom, width, height)
            local previous = bottom
            for _, obstacle in ipairs(layoutObstacles) do
                if overlaps(rect, obstacle, owner) then
                    bottom = above and math.max(bottom, obstacle.top + GAP)
                        or math.min(bottom, obstacle.bottom - height - GAP)
                end
            end
            if bottom == previous then return rect, math.abs(bottom - start) end
        end
    end
    local above, aboveGap = find(true)
    local below, belowGap = find(false)
    if not below or (above and aboveGap <= belowGap) then return above end
    return below
end

local function fitCard(card, anchor, entry, raid, height, rect)
    local left, right = rect.left, rect.right
    local screenWidth, screenHeight = read(UIParent.GetWidth, UIParent), read(UIParent.GetHeight, UIParent)
    if not finite(screenWidth) or screenWidth <= 0
        or not finite(screenHeight) or screenHeight < height then return false end
    local preferred, minimum = WIDTH, MIN_WIDTH
    if not raid and #entry.players <= PARTY_ROWS then
        minimum = 108
        local names, choices = 0, 0
        for _, player in ipairs(entry.winner and { entry.winner } or entry.players) do
            local name = display.ShortName(player.name, entry.players)
            local result = display.WarningDot(player.warning) .. (display.ChoiceText(player.choice, player.roll, true) or "")
            names = math.max(names, math.min(86, display.MeasureText(card.summary, name) or 50))
            choices = math.max(choices, math.min(90, display.MeasureText(card.summary, result) or 75))
        end
        preferred = math.min(182, math.max(minimum, math.ceil(names + choices + 36)))
    end
    if entry.detached then preferred, minimum = preferred + ITEM_INSET, minimum + ITEM_INSET end
    local anchorRect = not rect.estimated and rect
    local bottom = anchorRect and (anchorRect.top + anchorRect.bottom - height) / 2
    local rightWidth = math.floor(math.min(preferred, screenWidth - right - 2 * GAP))
    local leftWidth = math.floor(math.min(preferred, left - 2 * GAP))
    local placement, width, bounds
    if leftWidth >= minimum then
        local edge = left - GAP - leftWidth
        local candidate = clampedBounds(edge, bottom, leftWidth, height, screenHeight)
        if not view.RectOverlaps(candidate, layoutObstacles) then
            placement, width, bounds = "left", leftWidth, candidate
        end
    end
    if not placement and rightWidth >= minimum then
        local edge = right + GAP
        local candidate = clampedBounds(edge, bottom, rightWidth, height, screenHeight)
        if not view.RectOverlaps(candidate, layoutObstacles) then
            placement, width, bounds = "right", rightWidth, candidate
        end
    end
    if not placement and anchorRect then
        width = math.floor(math.min(preferred, screenWidth - 2 * GAP))
        if width >= minimum then
            bounds = verticalRect(anchorRect, width, height, screenWidth, screenHeight)
            if bounds then placement = "vertical" end
        end
    end
    if not placement or not bounds then return false end
    -- Reserve the whole lane for other rolls until Y recovers. Only the card's
    -- own roster can still attach to it without knowing the absolute position.
    if not anchorRect then bounds.reservedFor = card end
    layoutObstacles[#layoutObstacles + 1] = bounds
    if card.anchor ~= anchor or card.placement ~= placement or card:GetWidth() ~= width
        or (placement == "vertical" and (not card.bounds or card.bounds.left ~= bounds.left or card.bounds.bottom ~= bounds.bottom)) then
        card.placement = placement
        card.onRight = placement == "right"
        card.anchor = anchor
        card:SetWidth(width)
        card:ClearAllPoints()
        if placement == "vertical" then
            card:SetPoint("BOTTOMLEFT", UIParent, "BOTTOMLEFT", bounds.left, bounds.bottom)
        elseif card.onRight then
            card:SetPoint("LEFT", anchor, "RIGHT", GAP, 0)
        else
            card:SetPoint("RIGHT", anchor, "LEFT", -GAP, 0)
        end
    end
    card.bounds = anchorRect and bounds
    return true
end

local function selectionMark(frame)
    local mark = frame:CreateTexture(nil, "OVERLAY")
    mark:SetPoint("TOPLEFT", 1, -2)
    mark:SetPoint("BOTTOMLEFT", 1, 2)
    mark:SetWidth(2)
    mark:SetColorTexture(0.35, 0.78, 0.94, 1)
    return mark
end

local function hideDetails()
    if details then
        if details.card then details.card.selection:Hide() end
        details:Hide()
        details.card, details.entry, details.players = nil, nil, nil
        details.filter, details.reading = nil, nil
    end
end

local function isExpanded(entry)
    local current = details and details:IsShown() and details.entry
    return sameRoll(current, entry)
end

local function hideCard(card)
    card:Hide()
    card.entry, card.anchor, card.bounds = nil, nil, nil
end

local function drawDetailsRows(frame)
    local count, first = #frame.players, frame.offset + 1
    local range = count > frame.visibleRows and ("%d-%d / %d"):format(first, first + frame.visibleRows - 1, count) or ""
    frame.range:SetText(range)
    local width = range ~= "" and math.ceil(display.MeasureText(frame.range, range) or display.LabelWidth(frame.range)) or 0
    local show = width > 0 and width + 88 <= frame:GetWidth()
    frame.range:SetWidth(show and width + 1 or 1)
    frame.range:SetShown(show)
    drawRows(frame.rows, frame.players, frame.offset, frame.slider:IsShown() and 12 or 0, frame:GetWidth(),
        frame.card, false, frame, frame.visibleRows)
end

local function closeOnOutsideClick(frame, _, button)
    if button ~= "LeftButton" and button ~= "RightButton" and button ~= "MiddleButton" then return end
    local toggle = frame.card and frame.card.toggle
    if not display.MouseFocusMatches(function(focus)
        return focus == frame or focus == toggle or (view.KeepRosterOpen and view.KeepRosterOpen(frame, focus))
    end) then hideDetails() end
end

local function newDetails()
    local frame = newPanel("LootRollsPlusLiveDetails")
    frame:SetWidth(WIDTH)
    frame:SetClampedToScreen(true)
    frame:EnableMouse(true)
    selectionMark(frame)
    frame.range = font(frame, "RIGHT")
    frame.range:SetTextColor(0.65, 0.79, 0.86)
    frame.range:SetPoint("TOPRIGHT", -PADDING, -PADDING - 1)
    frame.title = font(frame)
    frame.title:SetPoint("TOPLEFT", PADDING + 2, -PADDING - 1)
    frame.title:SetPoint("TOPRIGHT", frame.range, "TOPLEFT", -4, 0)
    frame.filters = {}
    local filterNames = { "Need", "Greed", "Pass" }
    for i = 1, 3 do
        local button = CreateFrame("Button", "LootRollsPlusRaidFilter" .. filterNames[i], frame)
        button.choice = countOrder[i]
        button:SetHeight(ROW_HEIGHT)
        button:RegisterForClicks("LeftButtonUp")
        button:SetHighlightTexture("Interface\\Buttons\\WHITE8X8")
        button:GetHighlightTexture():SetVertexColor(1, 1, 1, 0.12)
        button.background = button:CreateTexture(nil, "BACKGROUND")
        button.background:SetAllPoints()
        button.text = font(button, "CENTER")
        button.text:SetPoint("LEFT", 2, 0)
        button.text:SetPoint("RIGHT", -2, 0)
        button:SetScript("OnClick", function(self)
            if not frame.card then return end
            if frame.filter == self.choice then
                frame.filter = nil
            else
                frame.filter = self.choice
            end
            frame.offset, frame.reading = 0, nil
            showDetails(frame.card, false)
            if view.OnPlacementChanged then view.OnPlacementChanged() end
        end)
        frame.filters[i] = button
    end
    frame.counts = {}
    for i = 2, 3 do
        local line = font(frame)
        line:SetPoint("TOPLEFT", PADDING + 2, -DETAIL_HEADER - (i - 1) * ROW_HEIGHT)
        line:SetPoint("TOPRIGHT", -PADDING, -DETAIL_HEADER - (i - 1) * ROW_HEIGHT)
        frame.counts[i] = line
    end
    frame.body = CreateFrame("Frame", nil, frame)
    frame.body:SetPoint("BOTTOMLEFT")
    frame.body:SetPoint("BOTTOMRIGHT")
    frame.rows = newRows(frame.body, MAX_ROWS, 0)
    frame.empty = font(frame.body)
    frame.empty:SetPoint("TOPLEFT", PADDING + 2, -1)
    frame.empty:SetPoint("TOPRIGHT", -PADDING, -1)

    local slider = CreateFrame("Slider", nil, frame.body)
    slider:SetOrientation("VERTICAL")
    slider:SetWidth(9)
    slider:SetValueStep(1)
    slider:SetObeyStepOnDrag(true)
    slider:EnableMouse(true)
    local track = slider:CreateTexture(nil, "BACKGROUND")
    track:SetAllPoints()
    track:SetColorTexture(0.35, 0.37, 0.43, 0.32)
    slider:SetThumbTexture("Interface\\Buttons\\UI-ScrollBar-Knob")
    frame.slider = slider
    slider:SetScript("OnValueChanged", function(_, value)
        if frame.syncingSlider then return end
        local offset = math.floor(value + 0.5)
        if frame.players and offset ~= frame.offset then
            frame.reading = nil
            frame.offset = offset
            drawDetailsRows(frame)
        end
    end)
    frame:SetScript("OnMouseWheel", function(self, delta)
        if self.slider:IsShown() then self.slider:SetValue(self.offset - delta * 3) end
    end)
    frame:SetScript("OnShow", function(self) self:RegisterEvent("GLOBAL_MOUSE_DOWN") end)
    frame:SetScript("OnHide", function(self) self:UnregisterEvent("GLOBAL_MOUSE_DOWN") end)
    frame:SetScript("OnEvent", closeOnOutsideClick)
    return frame
end

local function attachVertically(frame, anchor, onRight, above)
    local side = onRight and "LEFT" or "RIGHT"
    if above then
        frame:SetPoint("BOTTOM" .. side, anchor, "TOP" .. side, 0, GAP)
    else
        frame:SetPoint("TOP" .. side, anchor, "BOTTOM" .. side, 0, -GAP)
    end
end

local function positionDetails(frame, card)
    local left = scalePosition(card, "GetLeft")
    local right = scalePosition(card, "GetRight")
    local screenWidth = read(UIParent.GetWidth, UIParent)
    if not finite(screenWidth) or screenWidth <= 0 then return end
    local popupLeft = card.onRight and scalePosition(card.anchor, "GetLeft")
    frame:ClearAllPoints()
    local width = frame:GetWidth()
    local cardRect = card.placement == "vertical" and card.bounds or frameRect(card) or card.bounds
    local screenHeight, height = read(UIParent.GetHeight, UIParent), frame:GetHeight()
    if not finite(screenHeight) or screenHeight < height then return false end
    local function canAlign(leftEdge, top)
        if not leftEdge then return #layoutObstacles == 0 end
        -- The roster clamps on both axes, including when it anchors to a narrower card.
        local clampedLeft = math.max(0, math.min(leftEdge, screenWidth - width))
        local bounds = clampedBounds(clampedLeft, top and top - height, width, height, screenHeight)
        return not view.RectOverlaps(bounds, layoutObstacles, card), top and bounds.top - top or 0
    end
    local function trySide(anchor, leftEdge, top, onRight)
        local fits, offset = canAlign(leftEdge, top)
        if not fits then return false end
        -- Use the same position we checked, even before the client clamps the frame.
        if onRight then
            frame:SetPoint("TOPLEFT", anchor, "TOPRIGHT", GAP, offset)
        else
            frame:SetPoint("TOPRIGHT", anchor, "TOPLEFT", -GAP, offset)
        end
        return true
    end
    local function tryVertical(anchor, above)
        local bounds = frameRect(anchor) or anchor.bounds
        if bounds then
            local leftEdge = card.onRight and bounds.left or bounds.right - width
            local bottom = above and bounds.top + GAP or bounds.bottom - height - GAP
            if bottom < 0 or bottom + height > screenHeight or not canAlign(leftEdge, bottom + height) then return false end
        else
            local edge = scalePosition(anchor, card.onRight and "GetLeft" or "GetRight")
            local leftEdge = edge and (card.onRight and edge or edge - width)
            if not canAlign(leftEdge) then return false end
        end
        attachVertically(frame, anchor, card.onRight, above)
        return true
    end
    if card.placement == "vertical" and cardRect then
        local bounds = verticalRect(cardRect, width, height, screenWidth, screenHeight, card)
        if bounds then
            frame:SetPoint("BOTTOMLEFT", UIParent, "BOTTOMLEFT", bounds.left, bounds.bottom)
            return true
        end
    end
    if card.onRight and right and screenWidth - right >= width + 2 * GAP
        and trySide(card, right + GAP, cardRect and cardRect.top, true) then
        return true
    elseif not card.onRight and left and left >= width + 2 * GAP
        and trySide(card, left - width - GAP, cardRect and cardRect.top) then
        return true
    elseif popupLeft and popupLeft >= width + 2 * GAP
        and trySide(card.anchor, popupLeft - width - GAP, scalePosition(card.anchor, "GetTop")) then
        return true
    else
        -- Keep the disclosure clear of the native buttons when both horizontal options are full.
        local below = scalePosition(card, "GetBottom")
        local top = scalePosition(card, "GetTop")
        local above = top and screenHeight - top
        local cardBottom = below
        local requiredHeight = height + GAP
        local lowest, highest = card, card
        for _, neighbor in pairs(cards) do
            if neighbor ~= card and neighbor:IsShown() and neighbor.onRight == card.onRight then
                local bottom, ceiling = scalePosition(neighbor, "GetBottom"), scalePosition(neighbor, "GetTop")
                if bottom and (not below or bottom < below) then lowest, below = neighbor, bottom end
                if ceiling and (not top or ceiling > top) then highest, top = neighbor, ceiling end
            end
        end
        local aboveStack = top and screenHeight - top
        if aboveStack and aboveStack >= requiredHeight and tryVertical(highest, true) then return true end
        if below and below >= requiredHeight and tryVertical(lowest, false) then return true end
        if not cardRect then
            local fitsAbove = above and above > (cardBottom or 0) and (not cardBottom or cardBottom < requiredHeight)
            return tryVertical(card, fitsAbove)
        end
        local bounds = verticalRect(cardRect, width, height, screenWidth, screenHeight, card)
        if not bounds then return false end
        frame:SetPoint("BOTTOMLEFT", UIParent, "BOTTOMLEFT", bounds.left, bounds.bottom)
    end
    return true
end

local function readingOffset(frame, players, extra)
    local offset = frame.reading and frame.reading.offset or frame.offset
    if extra == 0 or offset == 0 then return 0 end
    -- Keep a stable row in place, without following a voter into a new rank.
    for rowIndex, row in ipairs(frame.rows) do
        local old = frame.reading and frame.reading[rowIndex] or row.livePlayer
        if not old then break end
        if old.guid or (old.name and not old.namesake and old.guid ~= false) then
            for index, player in ipairs(players) do
                if player.guid == old.guid and player.name == old.name and (old.guid or not player.namesake)
                    and player.choice == old.choice and player.roll == old.roll then
                    return math.max(0, math.min(index - rowIndex, extra))
                end
            end
        end
    end
    return math.min(offset, extra)
end

showDetails = function(card, reset)
    details = details or newDetails()
    local entry = card.entry
    if reset then
        details.reading = nil
    elseif not details.reading and details.offset > 0 and #entry.players < details.rosterSize then
        -- Only keep anchors for positioning. Never render missing votes.
        details.reading = {offset = details.offset, size = details.rosterSize}
        for i, row in ipairs(details.rows) do details.reading[i] = row.livePlayer end
    end
    details.rosterSize = #entry.players
    if details.card and details.card ~= card then details.card.selection:Hide() end
    card.selection:Show()
    details.card, details.entry = card, entry
    if reset then details.filter = nil end
    local players = entry.players
    if details.filter then
        players = {}
        for _, player in ipairs(entry.players) do
            if player.choice == details.filter then players[#players + 1] = player end
        end
    end
    details.players = players
    ns.Appearance.SetText(details.title, entry.link or display.Escape(entry.name or ""))
    details:SetWidth(card:GetWidth())
    local available = details:GetWidth() - 2 * PADDING - 2
    local filterGap = 2
    local filterWidth = math.floor((available - 2 * filterGap) / 3)
    for i, button in ipairs(details.filters) do
        local choice = button.choice
        button:SetPoint("TOPLEFT", PADDING + 2 + (i - 1) * (filterWidth + filterGap), -DETAIL_HEADER)
        button:SetWidth(filterWidth)
        local count = entry.counts[choice] or 0
        local color = display.Choices[choice].color
        local text = display.ChoiceText(choice, count)
        local icon = display.ChoiceIcon(choice)
        if not fits(button.text, text, filterWidth - 4) then
            text = tint(shortChoices[choice] .. " " .. count, color)
            if icon ~= "" and not fits(button.text, text, filterWidth - 4) then
                text = icon .. tint(tostring(count), color)
            end
        end
        button.text:SetText(text)
        if details.filter == choice then
            button.background:SetColorTexture(0.23, 0.37, 0.57, 0.88)
        else
            button.background:SetColorTexture(1, 1, 1, 0.07)
        end
    end
    local extras, rest = buildCounts(entry, 4, #countOrder), ""
    if not fits(details.counts[2], extras, available) then
        extras, rest = buildCounts(entry, 4, 5), buildCounts(entry, 6, #countOrder)
        if extras == "" then extras, rest = rest, "" end
    end
    local header = DETAIL_HEADER + ROW_HEIGHT
    for i = 2, 3 do
        local text = i == 2 and extras or rest
        details.counts[i]:SetText(text)
        details.counts[i]:SetShown(text ~= "")
        if text ~= "" then header = header + ROW_HEIGHT end
    end
    details.body:SetPoint("TOPLEFT", 0, -header)
    details.body:SetPoint("TOPRIGHT", 0, -header)
    local visibleRows = math.max(1, math.min(#players, MAX_ROWS))
    while visibleRows > 0 do
        details:SetHeight(header + visibleRows * ROW_HEIGHT + PADDING)
        if positionDetails(details, card) then break end
        visibleRows = visibleRows - 1
    end
    if visibleRows == 0 then
        hideDetails()
        return
    end
    local extra = math.max(0, #players - visibleRows)
    local emptyRoster = #entry.players == 0
    -- A transient unreadable snapshot must not reset the reading position.
    local offset = reset and 0 or (emptyRoster and details.offset or readingOffset(details, players, extra))
    if details.reading and details.rosterSize >= details.reading.size then details.reading = nil end
    if details.visibleRows ~= visibleRows then
        local inset = visibleRows == 1 and 2 or 8
        local slider = details.slider
        slider:ClearAllPoints()
        slider:SetPoint("TOPRIGHT", -PADDING, -inset)
        slider:SetPoint("BOTTOMRIGHT", -PADDING, PADDING + inset)
        slider:GetThumbTexture():SetSize(9, math.min(19, visibleRows * ROW_HEIGHT - 2 * inset))
    end
    details.offset, details.visibleRows = offset, visibleRows
    details.slider:SetShown(extra > 0)
    details:EnableMouseWheel(extra > 0)
    if extra > 0 then
        details.syncingSlider = true
        details.slider:SetMinMaxValues(0, extra)
        details.slider:SetValue(offset)
        details.syncingSlider = nil
    end
    if #players == 0 then
        details.empty:SetText(emptyRoster and (entry.hasHistory and messages.noResponses or messages.waitingForData) or messages.noMatchingRolls)
    end
    details.empty:SetShown(#players == 0)
    drawDetailsRows(details)
    details:Show()
end

local function itemHover(parent, icon)
    local item = CreateFrame("Frame", nil, parent)
    item:SetAllPoints(icon)
    item:EnableMouse(true)
    item:SetScript("OnEnter", function(self)
        if not self.link then return end
        GameTooltip:SetOwner(self, "ANCHOR_TOPLEFT")
        GameTooltip:SetHyperlink(self.link)
        GameTooltip:Show()
    end)
    item:SetScript("OnLeave", releaseTooltip)
    item:SetScript("OnHide", releaseTooltip)
    return item
end

local function newCard(index)
    local card = newPanel("LootRollsPlusLiveRoll" .. index)
    card.selection = selectionMark(card)
    card.selection:Hide()
    card:SetClampedToScreen(true)
    -- Stay inside the unused bottom padding; textures never take mouse focus.
    card.timeBar = card:CreateTexture(nil, "OVERLAY")
    card.timeBar:SetPoint("BOTTOMLEFT", PADDING, 2)
    card.timeBar:SetHeight(2)
    card.timeBar:Hide()
    card.icon = card:CreateTexture(nil, "ARTWORK")
    card.icon:SetSize(17, 17)
    card.icon:SetPoint("LEFT", PADDING, 0)
    card.icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
    card.item = itemHover(card, card.icon)
    local body = CreateFrame("Frame", nil, card)
    card.body = body
    body:SetPoint("BOTTOMRIGHT")
    card.rows = newRows(body, PARTY_ROWS, PADDING)
    card.winnerRows = newRows(body, 1, PADDING + ROW_HEIGHT)
    card.summary = font(body)
    card.summary:SetPoint("TOPLEFT", PADDING, -PADDING)
    card.summary:SetPoint("TOPRIGHT", -PADDING, -PADDING)
    card.toggle = CreateFrame("Button", nil, body)
    card.toggle:SetAllPoints()
    card.toggle:RegisterForClicks("LeftButtonUp")
    local hover = card.toggle:CreateTexture(nil, "HIGHLIGHT")
    hover:SetPoint("BOTTOMLEFT", 3, 3)
    hover:SetPoint("BOTTOMRIGHT", -3, 3)
    hover:SetHeight(18)
    hover:SetColorTexture(1, 1, 1, 0.08)
    card.toggleText = font(card.toggle, "RIGHT")
    card.toggleText:SetPoint("BOTTOMRIGHT", -PADDING, PADDING)
    local mid = CreateFrame("Frame", nil, card.toggle)
    mid:SetPoint("BOTTOMLEFT", PADDING, 3)
    mid:SetPoint("BOTTOMRIGHT", card.toggleText, "BOTTOMLEFT", -5, -3)
    mid:SetHeight(18)
    card.leaders = {}
    for i = 1, 2 do
        local leader = CreateFrame("Button", nil, mid)
        leader:SetPoint("LEFT", mid, i == 1 and "LEFT" or "CENTER", i == 1 and 0 or 3, 0)
        leader:SetPoint("RIGHT", mid, i == 1 and "CENTER" or "RIGHT", i == 1 and -3 or 0, 0)
        leader:SetHeight(18)
        playerFields(leader)
        playerButton(leader)
        card.leaders[i] = leader
    end
    display.TrackLeftPress(card.toggle, function()
        local entry = card.entry
        if entry then
            return {id = entry.id, link = entry.link, generation = entry.generation, demo = entry.demo}
        end
    end)
    card.toggle:SetScript("OnClick", function(_, button)
        if not card.entry then return end
        local press = display.TakeLeftPress(card.toggle, button)
        if press and (press.cancelled or not sameRoll(press.target, card.entry)) then return end
        if isExpanded(card.entry) then
            hideDetails()
        else
            showDetails(card, true)
        end
    end)
    return card
end

local function fitCounts(card, entry)
    local text = buildCounts(entry, 1, 3)
    local available = card:GetWidth() - card.inset - 2 * PADDING
    if not fits(card.summary, text, available) then
        return buildCounts(entry, 1, 3, true)
    end
    for i = 4, #countOrder do
        local extra = buildCounts(entry, i, i)
        if extra ~= "" then
            local extendedText = text .. ns.Locale.Separator() .. extra
            if fits(card.summary, extendedText, available) then text = extendedText end
        end
    end
    return text
end

local function cardPresentation(entry, raid)
    local winner = not entry.ambiguous and entry.winner
    local status
    if entry.ambiguous then
        status = messages.overlapping
    elseif winner then
        status = tint(messages.winnerLabel, "ffffd100")
    elseif entry.allPassed then
        status = messages.allPassed
    elseif #entry.players == 0 then
        status = entry.hasHistory and messages.noResponses or messages.waitingForData
    end

    local party = not status and not raid and #entry.players <= PARTY_ROWS
    local canExpand = not status and not party
    local height = party and (#entry.players * ROW_HEIGHT + 2 * PADDING) or 2 * PADDING + ROW_HEIGHT
    if canExpand or winner then height = 2 * PADDING + 2 * ROW_HEIGHT end
    return { winner = winner, status = status, party = party, canExpand = canExpand, height = height }
end

local needFlashes = setmetatable({}, { __mode = "k" })
local function updateAccents(card, now)
    local entry = card.entry
    local fraction = ns.LiveTimeFraction(entry, now)
    card.timeBar:SetShown(fraction ~= nil)
    if fraction then
        card.timeBar:SetWidth(math.max(1, (card:GetWidth() - PADDING * 2) * fraction))
        if fraction <= 0.2 then card.timeBar:SetColorTexture(1, 0.64, 0.2, 0.92)
        else card.timeBar:SetColorTexture(0.35, 0.78, 0.94, 0.85) end
    end
    if card.flashStart then
        local age = finite(now) and now - card.flashStart or 1
        if age >= 0.6 or age < 0 then
            card.flashStart = nil
            card:SetBackdropColor(0.21, 0.04, 0.03, 0.92)
        else
            card:SetBackdropColor(0.21 + 0.16 * (1 - age / 0.6), 0.04, 0.03, 0.92)
        end
    end
end

local function drawNeeds(card, entry)
    local pair = #entry.leaders == 2
    local disclosure = entry.more > 0 and "+" .. entry.more or (pair and ">" or messages.playersLabel)
    card.toggleText:SetText(tint(disclosure, "ffffd477"))
    local width = card:GetWidth() - card.inset - 2 * PADDING - 5 - (display.MeasureText(card.toggleText, disclosure) or 24)
    if pair then width = width / 2 - 3 end
    for i, leader in ipairs(card.leaders) do
        local player = entry.leaders[i]
        bindPlayer(leader, card, player)
        if player then
            if i == 1 then
                leader:SetPoint("RIGHT", leader:GetParent(), pair and "CENTER" or "RIGHT", pair and -3 or 0, 0)
            end
            local dot = display.WarningDot(player.warning)
            local score = player.roll and tint(tostring(player.roll), display.Choices.need.color) or display.ChoiceIcon("need")
            local result = dot .. (score ~= "" and score or tint("…", display.Choices.need.color))
            local measured = display.MeasureText(leader.result, result)
            local size = measured and math.ceil(measured) + 2 or (dot ~= "" and 34 or 22)
            leader.result:SetWidth(size)
            leader.result:SetText(result)
            -- Save the space for the name when a warning and a three-digit score
            -- leave less than 18 units beyond the icon, gaps and result.
            drawPlayer(leader, player, true, width - size < 23 + 18)
        end
    end
end

local function drawCard(card, entry, presentation)
    card.entry = entry
    local detached = entry.detached ~= nil
    card.inset = detached and ITEM_INSET or 0
    card.body:SetPoint("TOPLEFT", card.inset, 0)
    if card.item.link ~= entry.link then releaseTooltip(card.item) end
    card.item.link = entry.link
    card.item:SetShown(detached)
    card.icon:SetShown(detached)
    if detached then
        local icon = entry.icon or (view.ItemIcon and view.ItemIcon(entry.link))
        card.icon:SetTexture(icon or 134400)
    end
    local now = read(_G.GetTime)
    card.flashStart = nil
    if view.highlightNeed and entry.pendingNeed then
        if entry.generation and not entry.demo and finite(now) then
            local start = needFlashes[entry.generation] or now
            needFlashes[entry.generation] = start
            if now - start < 0.6 then card.flashStart = start end
        end
        card:SetBackdropBorderColor(1, 0.28, 0.18, 1)
        card:SetBackdropColor(0.21, 0.04, 0.03, 0.92)
    else
        card:SetBackdropBorderColor(0, 0, 0, 1)
        card:SetBackdropColor(0, 0, 0, 0.86)
    end
    local winner, status, party, canExpand = presentation.winner, presentation.status, presentation.party, presentation.canExpand
    card.summary:SetShown(not party)
    card.summary:SetText(status or (canExpand and fitCounts(card, entry)) or "")
    card.toggle:SetShown(canExpand)
    if canExpand then drawNeeds(card, entry) end
    local width = card:GetWidth() - card.inset
    drawRows(card.rows, party and entry.players or noPlayers, 0, 0, width, card, true)
    drawRows(card.winnerRows, winner and { winner } or noPlayers, 0, 0, width, card, true)
    card:SetHeight(presentation.height)
    updateAccents(card, now)
    card:Show()
    return canExpand
end

local function demoAnchor(index, entry)
    local anchor = demoAnchors[index]
    if not anchor then
        anchor = newPanel("LootRollsPlusLiveDemo" .. index)
        anchor:SetSize(208, 54)
        anchor:SetPoint("CENTER", UIParent, "BOTTOM", 0, 155 + (index - 1) * 100)
        anchor.tag = font(anchor, "RIGHT")
        anchor.tag:SetPoint("TOPRIGHT", -PADDING, -PADDING)
        anchor.icon = anchor:CreateTexture(nil, "ARTWORK")
        anchor.icon:SetSize(27, 27)
        anchor.icon:SetPoint("LEFT", 9, 0)
        anchor.item = itemHover(anchor, anchor.icon)
        anchor.title = font(anchor)
        anchor.title:SetPoint("LEFT", anchor.icon, "RIGHT", 8, 0)
        anchor.title:SetPoint("RIGHT", -PADDING, 0)
        demoAnchors[index] = anchor
    end
    anchor.item.link = entry.link
    anchor.tag:SetText(tint(messages.demoLabel, "ffadadad"))
    anchor.icon:SetTexture(entry.icon or 134400)
    ns.Appearance.SetText(anchor.title, display.Escape(entry.name))
    anchor:Show()
    return anchor
end

local detachedAnchors = {}
local function detachedAnchor(index, bounds)
    local scale = geometryWatch.parentScale
    if not scale or bounds.right <= bounds.left or bounds.top <= bounds.bottom then return end
    local frame = detachedAnchors[index]
    if not frame then
        frame = CreateFrame("Frame", nil, UIParent)
        detachedAnchors[index] = frame
    end
    if frame.savedBounds ~= bounds or frame.parentScale ~= scale then
        local ratio = bounds.scale / scale
        frame:ClearAllPoints()
        frame:SetPoint("BOTTOMLEFT", UIParent, "BOTTOMLEFT", bounds.left * ratio, bounds.bottom * ratio)
        frame:SetSize((bounds.right - bounds.left) * ratio, (bounds.top - bounds.bottom) * ratio)
        frame.savedBounds, frame.parentScale = bounds, scale
    end
    return frame
end

local function render(entries, raid, demo, pawnRects, promptRects)
    local anchors = {}
    layoutObstacles = {}
    for _, obstacle in ipairs(pawnRects) do layoutObstacles[#layoutObstacles + 1] = obstacle end
    -- Place cards against the same snapshot used to reserve native prompt space.
    local byAnchor = {}
    for _, obstacle in ipairs(promptRects) do
        layoutObstacles[#layoutObstacles + 1] = obstacle
        byAnchor[obstacle.anchor] = obstacle
    end
    for i, entry in ipairs(entries) do
        local anchor = asFrame(demo and demoAnchor(i, entry) or entry.anchor or (entry.detached and detachedAnchor(i, entry.detached)))
        if anchor then
            if (demo or not entry.anchor) and read(anchor.IsVisible, anchor) == true then
                local bounds = frameRect(anchor, true)
                byAnchor[anchor] = bounds
                if demo and bounds then layoutObstacles[#layoutObstacles + 1] = bounds end
            end
            if byAnchor[anchor] then anchors[i] = anchor end
        end
    end

    local expanded
    for i, entry in ipairs(entries) do
        local anchor = anchors[i]
        local card = cards[i]
        if anchor then
            card = card or newCard(i)
            cards[i] = card
            local presentation = cardPresentation(entry, raid)
            if fitCard(card, anchor, entry, raid, presentation.height, byAnchor[anchor]) then
                local canExpand = drawCard(card, entry, presentation)
                local waitingForVotes = raid and #entry.players == 0 and not entry.ambiguous
                    and not presentation.winner and not entry.allPassed
                if (canExpand or waitingForVotes) and isExpanded(entry) then expanded = card end
            else
                hideCard(card)
            end
        elseif card then
            hideCard(card)
        end
    end
    for i, card in pairs(cards) do
        if i > #entries then hideCard(card) end
    end
    for i = demo and #entries + 1 or 1, #demoAnchors do demoAnchors[i]:Hide() end
    if expanded then
        showDetails(expanded, false)
    else
        hideDetails()
    end
end

local function viewport()
    local width = read(UIParent.GetWidth, UIParent)
    local height = read(UIParent.GetHeight, UIParent)
    local scale = read(UIParent.GetEffectiveScale, UIParent)
    return finite(width) and width or nil, finite(height) and height or nil,
        finite(scale) and scale > 0 and scale or nil
end

function view:Render(entries, raid, demo)
    local watch = not demo and #entries > 0
    if watch and not geometryWatch:IsShown() then geometryWatch.elapsed = 0 end
    geometryWatch.entries = watch and entries or nil
    geometryWatch.raid = watch and raid or nil
    if watch then
        geometryWatch.width, geometryWatch.height, geometryWatch.parentScale = viewport()
    end
    geometryWatch:SetShown(watch)
    local pawnRects = watch and view.VisiblePawnRects() or {}
    local promptRects = watch and view.VisiblePromptRects() or {}
    geometryWatch.pawnRects, geometryWatch.promptRects = pawnRects, promptRects
    render(entries, raid, demo, pawnRects, promptRects)
end

local function sameRectangles(before, after)
    if #before ~= #after then return false end
    for i, a in ipairs(before) do
        local b = after[i]
        if a.left ~= b.left or a.right ~= b.right or a.bottom ~= b.bottom or a.top ~= b.top
            or a.anchor ~= b.anchor or a.estimated ~= b.estimated then return false end
    end
    return true
end

geometryWatch:SetScript("OnUpdate", function(self, elapsed)
    if not self.entries or not finite(elapsed) or elapsed < 0 then return end
    self.elapsed = self.elapsed + elapsed
    if self.elapsed < 0.2 then return end
    self.elapsed = 0
    local now = read(_G.GetTime)
    for _, card in pairs(cards) do
        if card.entry and (card.entry.timerEnd or card.flashStart) then updateAccents(card, now) end
    end
    local width, height, scale = viewport()
    if not width or not height or not scale then return end
    local pawnRects = view.VisiblePawnRects()
    local promptRects = view.VisiblePromptRects()
    if self.width == width and self.height == height and self.parentScale == scale
        and sameRectangles(self.pawnRects, pawnRects) and sameRectangles(self.promptRects, promptRects) then return end
    self.width, self.height, self.parentScale = width, height, scale
    self.pawnRects, self.promptRects = pawnRects, promptRects
    render(self.entries, self.raid, false, pawnRects, promptRects)
    if view.OnPlacementChanged then view.OnPlacementChanged() end
end)

function view:Hide()
    self:Render({}, false, false)
end

function view:FindCard(id, link)
    for _, card in pairs(cards) do
        if card.entry and card.entry.id == id and card.entry.link == link then return card end
    end
end

function view:EquippedAnchor(card, roster)
    local panel = roster and roster:IsShown() and roster.card == card and roster or card
    local popupRight = card.anchor and scalePosition(card.anchor, "GetRight")
    local panelRight = scalePosition(panel, "GetRight")
    if popupRight and panelRight and popupRight > panelRight then return card.anchor end
    return panel
end
