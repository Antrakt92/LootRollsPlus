local _, ns = ...
local isSecret = issecretvalue or function() return false end
local MAX_PENDING_ITEMS = 100
local ItemRequests = {}
ItemRequests.__index = ItemRequests

-- Rows and live cards belong to the view. Read their current visibility only
-- when completing a load or resuming a deferred warning.
function ns.NewItemRequests(view)
    return setmetatable({
        view = view,
        requests = {}, active = 0, count = 0,
        deferred = {}, deferredCount = 0,
    }, ItemRequests)
end

function ItemRequests:Get(link)
    return self.requests[link]
end

function ItemRequests:SetHistoryRow(row, index)
    if row and not self.metadataOnly then row.waitingClass = nil end
    self.historyRow, self.historyIndex = row, index
end

function ItemRequests:EndHistory()
    self.overflowSeen = nil
end

function ItemRequests:WaitingForLive()
    return self.liveWaiting ~= nil
end

function ItemRequests:BeginLive()
    local waiting = self.liveWaiting
    self.liveWaiting = nil
    return waiting
end

function ItemRequests:Clear(link)
    local request = self.requests[link]
    if not request then return end
    self.requests[link] = nil
    self.count = self.count - 1
    if not request.loaded then self.active = self.active - 1 end
end

function ItemRequests:HasRoom()
    return self.active < MAX_PENDING_ITEMS and self.count < 2 * MAX_PENDING_ITEMS
end

function ItemRequests:DeferWarning(link, class)
    if self.deferred[link] then return end
    if self.deferredCount < MAX_PENDING_ITEMS then
        self.deferred[link] = class
        self.deferredCount = self.deferredCount + 1
    elseif self.historyRow then
        -- Reuse the displayed rows for overflow instead of growing the request queue.
        self.overflowSeen = self.overflowSeen or {}
        if self.overflowSeen[link] then return end
        self.overflowSeen[link] = true
        self.historyRow.waitingClass = class
        self.nextRow = self.nextRow or self.historyIndex
    end
end

local function takeDeferred(self)
    if self.deferredCount == 0 then return end
    local deferred = self.deferred
    self.deferred, self.deferredCount = {}, 0
    return deferred
end

function ItemRequests:KeepLiveWarnings()
    -- A metadata-only redraw cannot rebuild the queue below.
    if self.metadataOnly then return end
    self.nextRow = nil
    local deferred = takeDeferred(self)
    if not deferred then return end
    -- Recent and History rows will queue their own warnings during this redraw.
    for _, roll in ipairs(self.view.liveRolls()) do
        local class = deferred[roll.link]
        if class and self.view.liveVisible(roll) then self:DeferWarning(roll.link, class) end
    end
end

function ItemRequests:NeedsForegroundRefresh(link, request)
    return self.liveWaiting
        or self.view.comparisonNeedsItem(link, request) or self.view.comparisonNeedsItem()
end

function ItemRequests:ResumeWaitingRequests(link, request)
    if self:NeedsForegroundRefresh(link, request) then
        self.view.refresh()
    elseif (self.deferredCount > 0 or self.nextRow) and not self.warningRetryQueued then
        self.warningRetryQueued = true
        C_Timer.After(0, function()
            self.warningRetryQueued = nil
            if self:NeedsForegroundRefresh() then self.view.refresh()
            else self:RetryWarnings() end
        end)
    end
end

-- The item callback can precede the slot and armor metadata. Check the
-- existing load only, without queuing a new one or polling hidden rows.
function ItemRequests:CheckMetadata(link, request)
    -- The 15s deadline frees capacity. A late callback still gets its two
    -- read-only checks, unless a newer load has taken over the same link.
    if (self.requests[link] and self.requests[link] ~= request) or not request.loaded or not self.view.worldReady()
        or not (request.retryClass or request.retrySlot)
        or not (self.view.isShown(link) or self.view.comparisonNeedsItem(link, request)) then return end
    local ready = false
    if request.retrySlot and not select(2, ns.HasInspectSlot(link)) then
        request.retrySlot, ready = nil, true
    end
    if request.retryClass and not select(2, ns.Gear.Classify(link, request.retryClass, "need")) then
        request.retryClass, ready = nil, true
    end
    if ready then self.view.refresh(true) end
end

function ItemRequests:WatchMetadata(link, request, field, value)
    if not request or (self.requests[link] and self.requests[link] ~= request) then return end
    if field then request[field] = value end
    if not request.loaded or request.rechecks then return end
    request.rechecks = true
    local function check() self:CheckMetadata(link, request) end
    C_Timer.After(0.5, check)
    C_Timer.After(3, check)
end

function ItemRequests:Loaded(link, request)
    local current = self.requests[link] == request
    local lateVisible = not current and not request.loaded and self.view.worldReady() and self.view.isShown(link)
    if not current and not lateVisible and not self.view.comparisonNeedsItem(link, request) then return end
    if current and not request.loaded then self.active = self.active - 1 end
    request.loaded = true
    -- Deduplicate until the existing timeout even when instant metadata remains incomplete.
    local class = request.warningClass or request.retryClass
    request.retryClass = class and select(2, ns.Gear.Classify(link, class, "need")) and class
    request.retrySlot = request.retrySlot and select(2, ns.HasInspectSlot(link))
    if request.retryClass or request.retrySlot then self:WatchMetadata(link, request) end
    if request.warningClass and request.retryClass then
        if current then self:ResumeWaitingRequests(link, request) end
    else
        self.view.refresh(true)
    end
end

function ItemRequests:Request(link, warningClass)
    local existing = self.requests[link]
    if existing then
        if not warningClass then existing.warningClass = nil end
        return existing
    end
    -- Redrawing a Need warning after a comparison timeout must not rearm the same request.
    if warningClass and self.view.comparisonNeedsItem(link) then return end
    if not self:HasRoom() then return nil, true end
    if not Item or type(Item.CreateFromItemLink) ~= "function" then return end
    local created, item = pcall(Item.CreateFromItemLink, Item, link)
    if not created or isSecret(item) or type(item) ~= "table" or type(item.ContinueOnItemLoad) ~= "function" then return end

    local request = { warningClass = warningClass }
    self.requests[link] = request
    self.active = self.active + 1
    self.count = self.count + 1
    local ok = pcall(item.ContinueOnItemLoad, item, function() self:Loaded(link, request) end)
    if not ok then
        self:Clear(link)
        return
    end
    C_Timer.After(15, function()
        if self.requests[link] ~= request then return end
        self:CheckMetadata(link, request)
        self:Clear(link)
        self:ResumeWaitingRequests(link, request)
    end)
    return request
end

function ItemRequests:RefillHistory()
    while self.deferredCount < MAX_PENDING_ITEMS do
        local row = self.view.historyRows[self.nextRow]
        if not row or not row.entry or not row:IsVisible() then
            self.nextRow = nil
            break
        end
        self.nextRow = self.nextRow + 1
        if row.waitingClass then
            self:DeferWarning(row.entry.link, row.waitingClass)
            row.waitingClass = nil
        end
    end
end

function ItemRequests:RetryWarnings()
    if not self.view.worldReady() or not self:HasRoom() then return end
    if self.nextRow then self:RefillHistory() end
    local deferred = takeDeferred(self)
    if not deferred then return end
    -- Request deferred visible links without redrawing all the timed-out rows.
    for link, class in pairs(deferred) do
        if self.view.isShown(link) then
            local _, full = self:Request(link, class)
            if full then self:DeferWarning(link, class) end
        end
    end
    -- If every registration failed, no callback will wake the next batch.
    if self.nextRow and self:HasRoom() then self:ResumeWaitingRequests() end
end

function ItemRequests:ClassifyGear(link, class, rollType, level)
    local kind, pending = ns.Gear.Classify(link, class, rollType, level)
    if pending and (not self.metadataOnly or self.requests[link]) then
        local request, full = self:Request(link, class)
        self:WatchMetadata(link, request, "retryClass", class)
        if full then self:DeferWarning(link, class) end
    end
    return kind
end

-- The slot, price and hyperlink can all need the same cold item. Share
-- a rejected load only during this selection, never a full queue.
function ItemRequests:RequestCard(link, card)
    if card and card.rejectedLink == link and not self.requests[link] then return end
    local request, full = self:Request(link)
    if card and not request and not full then card.rejectedLink = link end
    return request, full
end

function ItemRequests:RequestSlot(link, card)
    local request, full = self:RequestCard(link, card)
    self:WatchMetadata(link, request, "retrySlot", true)
    return full
end

function ItemRequests:LiveItemHasSlot(link, waiting)
    local hasSlot, pending = ns.HasInspectSlot(link)
    if pending and (not self.metadataOnly or self.requests[link] or (waiting and waiting[link])) then
        if self:RequestSlot(link) then
            self.liveWaiting = self.liveWaiting or {}
            self.liveWaiting[link] = true
        end
    end
    return hasSlot
end
