local _, ns = ...
local finite = ns.IsFiniteNumber

function ns.CreateComparisonLayout(ui, details, droppedTooltip, equippedTooltip)
    local function PlayerListPosition()
        local position = ui.db and ui.db.playerListPosition
        if position == "above" or position == "below" then return position end
        return "auto"
    end

    local function LiveFallbackBelow(right, bottom, width, height, screenWidth)
        if finite(right) and finite(screenWidth) and finite(width) and right + width + 7 > screenWidth
            and finite(bottom) and finite(height) and bottom >= height + 14 then
            return bottom - 7
        end
    end

    function equippedTooltip:PlaceLive(anchor, card, roster)
        local view = ns.LiveView
        local obstacles = view.VisiblePawnRects()
        local pawnVisible = #obstacles > 0
        local competing = pawnVisible
        for _, prompt in ipairs(view.VisiblePromptRects()) do
            competing = competing or not card or prompt.anchor ~= card.anchor
            obstacles[#obstacles + 1] = prompt
        end
        if #obstacles == 0 then return false end
        local screenWidth, screenHeight = UIParent:GetWidth(), UIParent:GetHeight()
        local width, height = self:GetWidth(), self:GetHeight()
        local coordinate = view.ScreenCoordinate
        local right, top = coordinate(anchor, "GetRight"), coordinate(anchor, "GetTop")
        if not (finite(screenWidth) and finite(screenHeight) and finite(width) and finite(height)
            and width > 0 and height > 0) then return competing and "blocked" or false end
        if width > screenWidth or height > screenHeight then return "blocked" end

        local gap = 7
        local bottom = coordinate(anchor, "GetBottom")
        local below = LiveFallbackBelow(right, bottom, width, height, screenWidth)
        local function Rect(x, y)
            return {left = x, right = x + width, bottom = y - height, top = y}
        end
        if not finite(right) or not finite(top) then
            if not competing then return false end
            if below then
                local x = screenWidth - width - gap
                if x >= 0 and below <= screenHeight and not view.RectOverlaps(Rect(x, below), obstacles) then return false end
                return "blocked"
            end
            -- With incomplete vertical coordinates, only an unobstructed
            -- horizontal band can prove the fallback is safe.
            local x = right and right + gap
            if not x or x < 0 or x + width > screenWidth then return "blocked" end
            for _, obstacle in ipairs(obstacles) do
                if x < obstacle.right and obstacle.left < x + width then return "blocked" end
            end
            return false
        end
        local rightTop = math.max(height + gap, math.min(top, screenHeight - gap))
        if not pawnVisible then
            local x = math.max(0, math.min(right + gap, screenWidth - width))
            local y = math.max(height, math.min(top, screenHeight))
            if below then x, y = screenWidth - width - gap, below end
            if x >= 0 and y <= screenHeight and not view.RectOverlaps(Rect(x, y), obstacles) then return false end
        end
        local function Try(x, y)
            if x < gap or x + width > screenWidth - gap or y > screenHeight - gap or y - height < gap then return false end
            if view.RectOverlaps(Rect(x, y), obstacles) then return false end
            self:SetPoint("TOPLEFT", UIParent, "BOTTOMLEFT", x, y)
            return true
        end
        if Try(right + gap, rightTop) then return true end

        local left, highest = coordinate(anchor, "GetLeft"), top
        local function Extend(frame)
            if not frame or not frame:IsShown() then return end
            local x, low, high = coordinate(frame, "GetLeft"), coordinate(frame, "GetBottom"), coordinate(frame, "GetTop")
            if finite(x) then left = left and math.min(left, x) or x end
            if finite(low) then bottom = bottom and math.min(bottom, low) or low end
            if finite(high) then highest = math.max(highest, high) end
        end
        Extend(card and card.anchor)
        Extend(card)
        Extend(roster)
        if left and Try(left - gap - width, rightTop) then return true end
        local x = math.max(gap, math.min(right + gap, screenWidth - width - gap))
        local belowCluster, aboveCluster = bottom and bottom - gap, highest + gap + height
        local function TryClusterColumn(column)
            return (belowCluster and Try(column, belowCluster)) or Try(column, aboveCluster)
        end
        if TryClusterColumn(x) then return true end

        local beyond = right + gap
        for _, obstacle in ipairs(obstacles) do
            if obstacle.top > rightTop - height and obstacle.bottom < rightTop then
                beyond = math.max(beyond, obstacle.right + gap)
            end
        end
        if Try(beyond, rightTop) then return true end
        for _, rect in ipairs(obstacles) do
            if x < rect.right and rect.left < x + width then
                highest = math.max(highest, rect.top)
                bottom = bottom and math.min(bottom, rect.bottom) or rect.bottom
            end
        end
        if Try(x, highest + gap + height) or (bottom and Try(x, bottom - gap)) then return true end

        -- The blocked right column can still leave space above or below the left edge.
        local leftColumn = left and math.max(gap, math.min(left, screenWidth - width - gap))
        if leftColumn and leftColumn ~= x and TryClusterColumn(leftColumn) then return true end
        if x ~= gap and leftColumn ~= gap and TryClusterColumn(gap) then return true end
        return "blocked"
    end

    function equippedTooltip:SetPlacementBlocked(blocked)
        if (self.placementBlocked == true) == blocked then return end
        self.placementBlocked = blocked
        -- Preserve the measured tooltip so geometry updates can place it again.
        self:SetAlpha(blocked and 0 or 1)
        self:EnableMouse(not blocked)
        if blocked and self.leftPress then self.leftPress.cancelled = true end
    end

    local function PlaceComparison(anchor)
        if not details.detailAnchor or (anchor and details.detailAnchor ~= anchor) or not details:IsShown() then return end
        if details.liveComparison then
            local screenCoordinate = ns.LiveView.ScreenCoordinate
            local right = screenCoordinate(details.detailAnchor, "GetRight")
            local bottom = screenCoordinate(details.detailAnchor, "GetBottom")
            local screenWidth, width = UIParent:GetWidth(), equippedTooltip:GetWidth()
            local height = equippedTooltip:GetHeight()
            equippedTooltip:ClearAllPoints()
            local placement = not details.liveComparison.demo and equippedTooltip:PlaceLive(details.detailAnchor, details.liveComparison.card, details.liveComparison.roster)
            equippedTooltip:SetPlacementBlocked(placement == "blocked")
            if placement then return end
            local below = LiveFallbackBelow(right, bottom, width, height, screenWidth)
            if below then
                equippedTooltip:SetPoint("TOPRIGHT", UIParent, "BOTTOMRIGHT", -7, below)
            else
                equippedTooltip:SetPoint("TOPLEFT", details.detailAnchor, "TOPRIGHT", 7, 0)
            end
            return
        end
        equippedTooltip:SetPlacementBlocked(false)
        local offset = details.detailAnchor:GetWidth() / 2
        local left, screenWidth = details.detailAnchor:GetLeft(), UIParent:GetWidth()
        local leftWidth, rightWidth = droppedTooltip:GetWidth(), equippedTooltip:GetWidth()
        leftWidth, rightWidth = finite(leftWidth) and leftWidth or 0, finite(rightWidth) and rightWidth or 0
        local position = PlayerListPosition()
        local below, top, screenHeight = details.detailAnchor:GetBottom(), details.detailAnchor:GetTop(), UIParent:GetHeight()
        local dropHeight, equippedHeight = droppedTooltip:GetHeight(), equippedTooltip:GetHeight()
        if finite(left) and finite(screenWidth) and leftWidth + rightWidth + 16 <= screenWidth then
            offset = math.max(leftWidth + 8 - left, math.min(screenWidth - rightWidth - 8 - left, offset))
        elseif finite(left) and finite(screenWidth) and leftWidth > 0 and rightWidth > 0
            and finite(below) and finite(top) and finite(screenHeight)
            and finite(dropHeight) and dropHeight > 0 and finite(equippedHeight) and equippedHeight > 0 then
            local stackWidth = math.max(leftWidth, rightWidth)
            local stackHeight = dropHeight + equippedHeight + 8
            if stackWidth <= screenWidth and stackHeight <= screenHeight then
                local roomAbove, roomBelow = screenHeight - top - 5, below - 5
                local stackAbove = position == "above"
                    or (position == "auto" and roomBelow < stackHeight and roomAbove > roomBelow)
                if stackAbove and roomAbove < stackHeight and roomBelow >= stackHeight then
                    stackAbove = false
                elseif not stackAbove and roomBelow < stackHeight and roomAbove >= stackHeight then
                    stackAbove = true
                end
                local x = math.max(0, math.min(screenWidth - stackWidth, left + offset - stackWidth / 2))
                local y = stackAbove and top + 5 or below - 5 - stackHeight
                y = math.max(0, math.min(screenHeight - stackHeight, y))
                droppedTooltip:ClearAllPoints()
                equippedTooltip:ClearAllPoints()
                droppedTooltip:SetPoint("BOTTOMLEFT", UIParent, "BOTTOMLEFT", x, y + equippedHeight + 8)
                equippedTooltip:SetPoint("BOTTOMLEFT", UIParent, "BOTTOMLEFT", x, y)
                return
            end
        end
        local above = position == "above"
        if position == "auto" then
            local height = math.max(finite(dropHeight) and dropHeight or 0, finite(equippedHeight) and equippedHeight or 0)
            above = finite(below) and finite(top) and finite(screenHeight) and below < height + 5 and screenHeight - top > below
        end
        local edge, gap = above and "TOPLEFT" or "BOTTOMLEFT", above and 5 or -5
        droppedTooltip:ClearAllPoints()
        equippedTooltip:ClearAllPoints()
        droppedTooltip:SetPoint(above and "BOTTOMRIGHT" or "TOPRIGHT", details.detailAnchor, edge, offset - 4, gap)
        equippedTooltip:SetPoint(above and "BOTTOMLEFT" or "TOPLEFT", details.detailAnchor, edge, offset + 4, gap)
    end

    local placementQueued
    local function QueueComparisonPlacement()
        if placementQueued then return end
        placementQueued = true
        C_Timer.After(0, function()
            placementQueued = nil
            PlaceComparison()
        end)
    end
    droppedTooltip:SetScript("OnSizeChanged", QueueComparisonPlacement)
    equippedTooltip:SetScript("OnSizeChanged", QueueComparisonPlacement)

    return PlaceComparison, QueueComparisonPlacement, PlayerListPosition
end
