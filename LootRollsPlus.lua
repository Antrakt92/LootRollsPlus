-- Based on Loot Rolls Inspector by Carlos (mr_mirror), MIT. See LICENSE.
local ADDON, ns = ...
local display = ns.RollDisplay

local DEFAULT_VISIBLE, MAX_VISIBLE = 10, 25
local DEFAULT_MAX_DAYS = 365
local MAX_RETENTION_DAYS = 3650
local ROW_H = 17
local WINDOW_PADDING = 34
local MIN_WINDOW_HEIGHT, MAX_WINDOW_HEIGHT = WINDOW_PADDING + ROW_H, WINDOW_PADDING + MAX_VISIBLE * ROW_H

local db    -- LootRollsPlusDB: ajustes de la cuenta (posicion, opciones)
local days  -- LootRollsPlusCharDB.days: historial de este personaje
local charDB, visits, capture
local QueueDropInspections, ResetDropInspections
local refresh, queueRefresh, toggleDetails, UpdateVisibility, HideAttachedDetails
local RenderLiveRolls, PlaceComparison
local hoverRow
local worldReady
local comparisonNeedsItem, liveItemRequestStarved
local activeEntries = {}
local nextActiveOrder = 0
local isSecret = issecretvalue or function() return false end
local pendingItems = { active = 0, count = 0, deferred = {}, deferredCount = 0 }
local MAIN_WIDTH, HISTORY_WIDTH = 305, 430
local STATUS_WIDTH = 137
local ALERT = { size = 8, itemGap = 3, rollGap = 5, mask = "Interface\\CharacterFrame\\TempPortraitAlphaMask" }
local MAX_PENDING_ITEMS = 100
local Label = display.Label
local SHORT_CHOICES = ns.Locale.Labels({
    greed = {"Greed", "Алчность"}, pass = {"Pass", "Отказ"},
    disenchant = {"DE", "Расп."}, transmog = {"TM", "Обл."},
})
local OTHER_CHOICES = { "greed", "pass", "disenchant", "transmog" }
local MarkupText = display.Escape

local finite = ns.IsFiniteNumber

---------------------------------------------------------------------------
-- Localizacion (se adapta al idioma del cliente; por defecto ingles)
---------------------------------------------------------------------------
local L = ns.Locale.Labels({
    history = {"History", "История"},
    rolling = {"Rolling...", "Идёт розыгрыш"},
    allPassed = {"Everyone passed", "Все отказались"},
    noRolls = {"No rolls recorded", "Голосов пока нет"},
    winner = {"winner", "победитель"},
    options = {"Options", "Настройки"},
    windowDisplay = {"Roll window display", "Показ окна роллов"},
    always = {"Always", "Всегда"},
    inGroup = {"In a group", "В группе"},
    activeOnly = {"Active rolls only", "Активные роллы"},
    showMinimap = {"Show minimap button", "Показывать кнопку на миникарте"},
    soloHidden = {"The window is hidden because you are not in a group (see /lrplus config).", "Окно скрыто вне группы. Настройки открываются командой /lrplus config."},
    daysSet = {"History limit (days with rolls) — %d", "Лимит истории (дни с розыгрышами) — %d"},
})

local TYPE_INFO = display.Choices
local UNDECIDED_ORDER = 6
local needPriority = { incompatible = 1, atypical = 2 }

---------------------------------------------------------------------------
-- Datos
---------------------------------------------------------------------------
-- days["YYYY-MM-DD"] = { entradas cronologicas }; dayKeys = claves ordenadas (antigua -> reciente)
local dayKeys = {}
local BuildDayList -- definido en la UI

local function DayKey(t) return date("%Y-%m-%d", t) end

local function DayLabel(key)
    local year, month, day = key:match("^(%d%d%d%d)%-(%d%d)%-(%d%d)$")
    return display.FormatDate(tonumber(year), tonumber(month), tonumber(day))
end

local function RebuildDayKeys()
    wipe(dayKeys)
    for key, entries in pairs(days) do
        if type(key) == "string" and key:match("^%d%d%d%d%-%d%d%-%d%d$") and type(entries) == "table" then
            dayKeys[#dayKeys + 1] = key
        end
    end
    table.sort(dayKeys)
end

local function PruneDays()
    if #dayKeys > db.maxDays then ns.groups:Prune(dayKeys[#dayKeys - db.maxDays + 1], DayKey) end
    while #dayKeys > db.maxDays do
        local key = dayKeys[1]
        for _, entry in ipairs(days[key]) do activeEntries[entry] = nil end
        days[key] = nil
        table.remove(dayKeys, 1)
    end
end

local function EnsureDay(key)
    local d = days[key]
    if type(d) ~= "table" then
        d = {}
        days[key] = d
        dayKeys[#dayKeys + 1] = key
        table.sort(dayKeys)
        PruneDays()
    end
    return d
end

local function IsActive(e)
    return not (e.done or e.closed or e.stale or e.legacy or e.ambiguous)
end

local function Latest(n, skip, anchor)
    local rolls = {}
    skip = skip or 0
    local group = db and db.freshGroup == true and ns.groups and ns.groups.id
    for entry in pairs(activeEntries) do
        if not group or entry.groupID == group then rolls[#rolls + 1] = entry end
    end
    table.sort(rolls, function(a, b)
        if a.t ~= b.t then return a.t > b.t end
        return activeEntries[a] > activeEntries[b]
    end)
    local active, out, position = #rolls, {}, 0
    -- Keep the first visible item in place while browsing older rolls. If
    -- pruning removed it, fall back to the requested offset.
    local function take(entry)
        if entry == anchor then
            anchor, skip, out = nil, position, {}
        end
        if position >= skip and #out < n then out[#out + 1] = entry end
        position = position + 1
        return not anchor and #out == n
    end
    for _, entry in ipairs(rolls) do
        if take(entry) then return out, active, skip end
    end
    for k = group and 1 or #dayKeys, 1, -1 do
        local list = group and ns.groups.rows or days[dayKeys[k]]
        for i = #list, 1, -1 do
            local entry = list[i]
            if not activeEntries[entry] and take(entry) then return out, active, skip end
        end
    end
    -- Scrolling requests one lookahead row. Clamp a large wheel movement
    -- to the last full page, including when the window was just enlarged.
    if skip > 0 and #out < n - 1 then return Latest(n, math.max(0, position - n + 1)) end
    return out, active, skip
end

local function ItemLine(e)
    local source = e.sourceName
    return source and (not e.visit or source ~= e.visit.name) and source or nil
end

local function ContextText(e)
    local visit = e.visit and e.visit.name
    local source = ItemLine(e)
    if visit and source then return MarkupText(visit) .. ns.Locale.Separator() .. MarkupText(source) end
    if visit or source then return MarkupText(visit or source) end
end

local function HasRoll(entry)
    local list = days[DayKey(entry.t)]
    if not list then return false end
    for i = #list, 1, -1 do
        if list[i] == entry then return true end
    end
    return false
end

function pendingItems:Clear(link)
    local request = self[link]
    if not request then return end
    self[link] = nil
    self.count = self.count - 1
    if not request.loaded then self.active = self.active - 1 end
end

function pendingItems:HasRoom()
    return self.active < MAX_PENDING_ITEMS and self.count < 2 * MAX_PENDING_ITEMS
end

function pendingItems:DeferWarning(link, class)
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

function pendingItems:KeepLiveWarnings()
    -- A metadata-only redraw cannot rebuild the queue below.
    if self.metadataOnly then return end
    self.nextRow = nil
    if self.deferredCount == 0 then return end
    local deferred = self.deferred
    self.deferred, self.deferredCount = {}, 0
    -- Recent and History rows will queue their own warnings during this redraw.
    for _, roll in ipairs(ns.LiveSource:GetRolls()) do
        local class = deferred[roll.link]
        if class then
            local card = ns.LiveView:FindCard(roll.id, roll.link)
            if card and card:IsVisible() then self:DeferWarning(roll.link, class) end
        end
    end
end

function pendingItems:NeedsForegroundRefresh(link, request)
    return liveItemRequestStarved
        or comparisonNeedsItem and (comparisonNeedsItem(link, request) or comparisonNeedsItem())
end

function pendingItems:ResumeWaitingRequests(link, request)
    if self:NeedsForegroundRefresh(link, request) then
        queueRefresh(nil, nil, true)
    elseif (self.deferredCount > 0 or self.nextRow) and not self.warningRetryQueued then
        self.warningRetryQueued = true
        C_Timer.After(0, function()
            self.warningRetryQueued = nil
            if self:NeedsForegroundRefresh() then queueRefresh(nil, nil, true)
            else self:RetryWarnings() end
        end)
    end
end

-- The item callback can precede the slot and armor metadata. Check the
-- existing load only, without queuing a new one or polling hidden rows.
function pendingItems:CheckMetadata(link, request)
    -- The 15s deadline frees capacity. A late callback still gets its two
    -- read-only checks, unless a newer load has taken over the same link.
    if (self[link] and self[link] ~= request) or not request.loaded or not worldReady
        or not (request.retryClass or request.retrySlot) or not self.isShown(link) then return end
    local ready = false
    if request.retrySlot and not select(2, ns.HasInspectSlot(link)) then
        request.retrySlot, ready = nil, true
    end
    if request.retryClass and not select(2, ns.Gear.Classify(link, request.retryClass, "need")) then
        request.retryClass, ready = nil, true
    end
    if ready then queueRefresh(nil, true, true) end
end

function pendingItems:WatchMetadata(link, request, field, value)
    if not request or (self[link] and self[link] ~= request) then return end
    if field then request[field] = value end
    if not request.loaded or request.rechecks then return end
    request.rechecks = true
    local function check() self:CheckMetadata(link, request) end
    C_Timer.After(0.5, check)
    C_Timer.After(3, check)
end

local function RequestItemData(link, warningClass)
    local existing = pendingItems[link]
    if existing then
        if not warningClass then existing.warningClass = nil end
        return existing
    end
    -- Redrawing a Need warning after a comparison timeout must not rearm the same request.
    if warningClass and comparisonNeedsItem and comparisonNeedsItem(link) then return end
    if not pendingItems:HasRoom() then return nil, true end
    if Item and type(Item.CreateFromItemLink) == "function" then
        local created, item = pcall(Item.CreateFromItemLink, Item, link)
        if created and not isSecret(item) and type(item) == "table" and type(item.ContinueOnItemLoad) == "function" then
            local request = { warningClass = warningClass }
            pendingItems[link] = request
            pendingItems.active = pendingItems.active + 1
            pendingItems.count = pendingItems.count + 1
            local ok = pcall(item.ContinueOnItemLoad, item, function()
                local current = pendingItems[link] == request
                local lateVisible = not current and not request.loaded and worldReady and pendingItems.isShown(link)
                if current or lateVisible or (comparisonNeedsItem and comparisonNeedsItem(link, request)) then
                    if current and not request.loaded then pendingItems.active = pendingItems.active - 1 end
                    request.loaded = true
                    -- Deduplicate until the existing timeout even when instant metadata remains incomplete.
                    local class = request.warningClass or request.retryClass
                    request.retryClass = class and select(2, ns.Gear.Classify(link, class, "need")) and class
                    request.retrySlot = request.retrySlot and select(2, ns.HasInspectSlot(link))
                    if request.retryClass or request.retrySlot then
                        pendingItems:WatchMetadata(link, request)
                    end
                    if request.warningClass and request.retryClass then
                        if current then pendingItems:ResumeWaitingRequests(link, request) end
                    else
                        queueRefresh(nil, true, true)
                    end
                end
            end)
            if not ok then
                pendingItems:Clear(link)
            else
                C_Timer.After(15, function()
                    if pendingItems[link] ~= request then return end
                    pendingItems:CheckMetadata(link, request)
                    pendingItems:Clear(link)
                    pendingItems:ResumeWaitingRequests(link, request)
                end)
            end
        end
    end
    return pendingItems[link]
end

function pendingItems:RetryWarnings()
    if not worldReady or not self:HasRoom() then return end
    if self.nextRow then self:RefillHistory() end
    if self.deferredCount == 0 then return end
    local deferred = self.deferred
    self.deferred, self.deferredCount = {}, 0
    -- Request deferred visible links without redrawing all the timed-out rows.
    for link, class in pairs(deferred) do
        if self.isShown(link) then
            local _, full = RequestItemData(link, class)
            if full then self:DeferWarning(link, class) end
        end
    end
    -- If every registration failed, no callback will wake the next batch.
    if self.nextRow and self:HasRoom() then self:ResumeWaitingRequests() end
end

local function ClassifyGear(link, class, rollType, level)
    local kind, pending = ns.Gear.Classify(link, class, rollType, level)
    if pending and (not pendingItems.metadataOnly or pendingItems[link]) then
        local request, full = RequestItemData(link, class)
        pendingItems:WatchMetadata(link, request, "retryClass", class)
        if full then pendingItems:DeferWarning(link, class) end
    end
    return kind
end

local function CheckGear(e, r, class, rollType)
    class = class or r.class
    rollType = rollType or r.type
    if e.ambiguous or rollType ~= "need" or not class then return end
    if e.legacy and (r.name ~= e.winner or e.winnerType ~= "need" or class ~= e.verifiedWinnerClass) then return end
    return ClassifyGear(e.link, class, rollType, r.level)
end

local function RollText(rollType, value)
    return display.ChoiceText(rollType, value) or Label("Result unavailable", "Результат неизвестен")
end

local function ParticipantGUID(entry, name)
    return capture:GetParticipantGUID(entry, name)
end

local function ParticipantLines(e)
    local sorted = {}
    for _, r in ipairs(e.rolls) do
        if ns.History.IsCurrentVote(e, r) then sorted[#sorted + 1] = r end
    end
    local winnerRoll
    if e.winner then
        local index
        for i, r in ipairs(sorted) do
            if r.isWinner or (e.legacy and e.winner == r.name) then
                if index or (e.legacy and r.type == "pass") then
                    index = nil
                    break
                end
                index = i
            end
        end
        -- Sort the corrected result shown in the tooltip without changing the saved vote.
        if not index then
            local _, aliasIndex = ns.History.WinnerAlias(e, ParticipantGUID)
            index = aliasIndex
        end
        local vote = sorted[index] or {}
        local choice = e.winnerType or (vote.type ~= "pass" and vote.type or nil)
        local score = e.winnerValue
        if not score and e.capture ~= "history" and choice == vote.type then score = vote.value end
        winnerRoll = {name = e.winner, class = e.winnerClass or vote.class,
            type = choice, value = score, level = vote.level}
        sorted[index or #sorted + 1] = winnerRoll
    end
    table.sort(sorted, function(a, b)
        local oa = TYPE_INFO[a.type] and TYPE_INFO[a.type].order or UNDECIDED_ORDER
        local ob = TYPE_INFO[b.type] and TYPE_INFO[b.type].order or UNDECIDED_ORDER
        if oa ~= ob then return oa < ob end
        if (a.value or 0) ~= (b.value or 0) then return (a.value or 0) > (b.value or 0) end
        return a.name < b.name
    end)
    local lines = {}
    for _, r in ipairs(sorted) do
        local winner = r == winnerRoll
        local left = display.PlayerText(r.name, r.class)
        if winner then left = left .. "  |cffffd100(" .. L.winner .. ")|r" end
        local right = RollText(r.type, r.value)
        if r.type == "undecided" and IsActive(e) then right = Label("Waiting", "Ожидание") end
        local kind = CheckGear(e, r)
        lines[#lines + 1] = { player = left, choice = right, warning = kind }
    end
    return lines
end

local function EmptyResult(e)
    if e.ambiguous then return Label("Overlapping rolls", "Совпавшие розыгрыши") end
    if e.allpassed then return L.allPassed end
    if IsActive(e) then return L.noRolls end
    return Label("Result unavailable", "Результат неизвестен")
end

local function ShowTooltip(owner, e)
    GameTooltip:SetOwner(owner, "ANCHOR_RIGHT")
    GameTooltip:SetHyperlink(e.link)
    local firstLine = GameTooltip:NumLines() + 1
    GameTooltip:AddLine(" ")
    local context = ContextText(e)
    if context then GameTooltip:AddLine(context, 0.8, 0.8, 0.8, true) end
    local lines = ParticipantLines(e)
    if #lines == 0 then GameTooltip:AddLine(EmptyResult(e), 0.6, 0.6, 0.6) end
    for _, line in ipairs(lines) do
        GameTooltip:AddDoubleLine(display.WarningDot(line.warning) .. line.player, line.choice, 1, 1, 1)
    end
    ns.Appearance.StyleTooltip(GameTooltip, firstLine)
    GameTooltip:Show()
end

local function ReleaseTooltip(owner)
    if GameTooltip:IsOwned(owner) then GameTooltip:Hide() end
end

local function MakeRow(parent, width, fromMain)
    local b = CreateFrame("Button", nil, parent)
    b.fromMain = fromMain
    b.stripe = b:CreateTexture(nil, "BACKGROUND")
    b.stripe:SetAllPoints()
    b.mark = b:CreateTexture(nil, "BORDER")
    b.mark:SetPoint("TOPLEFT")
    b.mark:SetPoint("BOTTOMLEFT")
    b.mark:SetWidth(2)
    b:SetSize(width, ROW_H)
    b.icon = b:CreateTexture(nil, "ARTWORK")
    b.icon:SetSize(ROW_H - 4, ROW_H - 4)
    b.icon:SetPoint("LEFT", 2, 0)
    b.icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
    b.rim = b:CreateTexture(nil, "BORDER")
    b.rim:SetPoint("TOPLEFT", b.icon, "TOPLEFT", -1, 1)
    b.rim:SetPoint("BOTTOMRIGHT", b.icon, "BOTTOMRIGHT", 1, -1)
    b.right = ns.Appearance.Text(b, nil, "OVERLAY", "GameFontNormalSmall")
    b.right:SetPoint("RIGHT", -2, 0)
    b.right:SetJustifyH("RIGHT")
    b.right:SetWidth(STATUS_WIDTH)
    b.right:SetWordWrap(false)
    b.player = ns.Appearance.Text(b, nil, "OVERLAY", "GameFontNormalSmall")
    b.player:SetPoint("RIGHT", -2, 0)
    b.player:SetWidth(60)
    b.player:SetJustifyH("LEFT")
    b.player:SetWordWrap(false)
    b.classIcon = b:CreateTexture(nil, "ARTWORK")
    b.classIcon:SetSize(14, 14)
    b.classIcon:SetPoint("RIGHT", b.player, "LEFT", -3, 0)
    b.classUnknown = ns.Appearance.Text(b, nil, "OVERLAY", "GameFontDisableSmall")
    b.classUnknown:SetPoint("CENTER", b.classIcon, "CENTER")
    b.classUnknown:SetText("?")
    b.player:Hide()
    b.classIcon:Hide()
    b.classUnknown:Hide()
    b.alert = b:CreateTexture(nil, "ARTWORK")
    b.alert:SetSize(ALERT.size, ALERT.size)
    b.alert:SetTexture("Interface\\Buttons\\WHITE8X8")
    local mask = b:CreateMaskTexture()
    mask:SetTexture(ALERT.mask, "CLAMPTOBLACKADDITIVE", "CLAMPTOBLACKADDITIVE")
    mask:SetAllPoints(b.alert)
    b.alert:AddMaskTexture(mask)
    b.alert:Hide()
    b.left = ns.Appearance.Text(b, nil, "OVERLAY", "GameFontNormalSmall")
    b.left:SetJustifyH("LEFT")
    b.left:SetWordWrap(false)
    b:SetHighlightTexture("Interface\\Buttons\\WHITE8X8")
    b:GetHighlightTexture():SetVertexColor(1, 1, 1, 0.08)
    b:SetScript("OnEnter", function(self)
        hoverRow = self
        if self.entry then ShowTooltip(self, self.entry) end
    end)
    local function leaveRow(self)
        if hoverRow == self then hoverRow = nil end
        ReleaseTooltip(self)
    end
    b:SetScript("OnLeave", leaveRow)
    b:SetScript("OnHide", leaveRow)
    display.TrackLeftPress(b, function(self)
        return {entry = self.entry, link = self.entry and self.entry.link,
            memberGUID = ns.InspectMemberGUID(self.displayedPlayer, self.displayedClass, self.displayedGUID),
            player = self.displayedPlayer, class = self.displayedClass, guid = self.displayedGUID}
    end)
    b:SetScript("OnClick", function(self, button)
        local press = display.TakeLeftPress(self, button)
        if not self.entry then return end
        local target = press and press.target
        if press and (press.cancelled or self.entry ~= target.entry or self.entry.link ~= target.link) then return end
        if IsShiftKeyDown() then
            ChatEdit_InsertLink(self.entry.link)
        else
            if target and (self.displayedPlayer ~= target.player or self.displayedClass ~= target.class) then return end
            toggleDetails(self.entry, self.fromMain, self, target)
        end
    end)
    return b
end

local function StatusText(e)
    if e.ambiguous then return Label("Overlapping rolls", "Совпавшие розыгрыши") end
    if e.allpassed and not e.winner then return "|cff909090" .. L.allPassed .. "|r" end
    local counts, needCount = {}, 0
    local firstNeed, firstRank, warning, winnerWarning
    local winnerClass = e.winnerClass
    local winnerInRolls
    for _, r in ipairs(e.rolls) do
        if r.isWinner then
            winnerClass = winnerClass or r.class
            winnerInRolls = true
        end
        local rollType = r.isWinner and e.winnerType or r.type
        if rollType then counts[rollType] = (counts[rollType] or 0) + 1 end
        if rollType == "need" then
            local kind = CheckGear(e, r, r.isWinner and winnerClass or nil, rollType)
            if r.isWinner then winnerWarning = kind end
            needCount = needCount + 1
            local rank = needPriority[kind] or 3
            if not firstNeed or rank < firstRank or (rank == firstRank and r.name < firstNeed.name) then
                firstNeed, firstRank, warning = r, rank, kind
            end
        end
    end
    if e.winner or e.winnerType then
        local alias = not winnerInRolls and ns.History.WinnerAlias(e, ParticipantGUID)
        if alias then
            local choice = e.winnerType or alias.type
            winnerClass = winnerClass or alias.class
            local score = e.winnerValue or (e.capture ~= "history" and choice == alias.type and alias.value or nil)
            return RollText(choice, score), CheckGear(e, alias, winnerClass, choice), e.winner, winnerClass
        end
        if not winnerInRolls and e.winnerType == "need" then
            winnerWarning = CheckGear(e, { name = e.winner, type = "need", class = winnerClass })
        end
        return RollText(e.winnerType, e.winnerValue), winnerWarning, e.winner, winnerClass
    end
    if not IsActive(e) then return Label("Result unavailable", "Результат неизвестен"), warning end
    if firstNeed then
        local more = needCount > 1 and (" +" .. (needCount - 1)) or ""
        return "|c" .. TYPE_INFO.need.color .. Label("Need", "Нужда") .. more .. "|r", warning, firstNeed.name, firstNeed.class
    end

    local parts = {}
    for _, rollType in ipairs(OTHER_CHOICES) do
        local count = counts[rollType]
        if count then
            local info = TYPE_INFO[rollType]
            parts[#parts + 1] = "|c" .. info.color .. SHORT_CHOICES[rollType] .. " " .. count .. "|r"
        end
    end
    return #parts > 0 and table.concat(parts, "  ") or L.rolling
end

local function SetResult(row, name, class, measuredWidth)
    local width, itemInset = STATUS_WIDTH, STATUS_WIDTH + 5
    row.right:ClearAllPoints()
    if name then
        row.right:SetPoint("RIGHT", row.classIcon, "LEFT", -4, 0)
        local minimum = STATUS_WIDTH - 81
        width = finite(measuredWidth) and math.max(minimum, math.ceil(measuredWidth)) or minimum
        if not row.fromMain then width = math.min(STATUS_WIDTH, width) end
        itemInset = itemInset + width - minimum
        ns.Appearance.SetText(row.player, display.ColoredName(display.ShortName(name), class))
    else
        row.right:SetPoint("RIGHT", -2, 0)
        if row.fromMain and finite(measuredWidth) and measuredWidth > 0 then
            width = math.ceil(measuredWidth)
            itemInset = width + 5
        end
    end
    row.right:SetWidth(width)
    display.SetClassIcon(row.classIcon, row.classUnknown, name, class)
    row.player:SetShown(name ~= nil)
    return itemInset
end

local function ItemIcon(link)
    local id = ns.GetLootItemID(link)
    if id and C_Item and C_Item.GetItemIconByID then
        local ok, icon = pcall(C_Item.GetItemIconByID, id)
        if ok and not isSecret(icon) and type(icon) == "number" and icon > 0 then return icon end
    end
end
ns.LiveView.ItemIcon = ItemIcon

local function ResultFor(entry, participant)
    if not participant then return StatusText(entry) end
    for _, roll in ipairs(entry.rolls) do
        if roll == participant and entry.done and not entry.ambiguous then
            return RollText(roll.type, roll.value), CheckGear(entry, roll), roll.name, roll.class
        end
    end
end

local function FillRow(row, e, caption, participant)
    local changed = row.entry ~= e
    row.entry = e
    row.participant = participant
    local icon = ItemIcon(e.link)
    row.icon:SetTexture(icon or "Interface\\Icons\\INV_Misc_QuestionMark")
    row.icon:Show()
    local r, g, b
    if db.tintItems then r, g, b = e.link:match("|c%x%x(%x%x)(%x%x)(%x%x)") end
    if r then
        row.rim:SetColorTexture(tonumber(r, 16)/255, tonumber(g, 16)/255, tonumber(b, 16)/255, 0.85)
    end
    row.rim:SetShown(r ~= nil)
    local live = IsActive(e)
    local won = e.done and e.winner and ns.IsMyWin(e)
    if won then
        row.stripe:SetColorTexture(0.98, 0.75, 0.32, 0.10)
        row.mark:SetColorTexture(1, 0.80, 0.43)
    elseif live then
        row.stripe:SetColorTexture(0.20, 0.55, 0.78, 0.12)
        row.mark:SetColorTexture(0.41, 0.78, 0.96)
    end
    row.mark:SetShown(not not (live or won))
    row.stripe:SetShown(row.mark:IsShown())
    if changed and live and row.fromMain and row.CreateAnimationGroup then
        if not row.arrival then
            row.arrival = row:CreateAnimationGroup()
            local fade = row.arrival:CreateAnimation("Alpha")
            fade:SetFromAlpha(0.35)
            fade:SetToAlpha(1)
            fade:SetDuration(0.18)
        end
        row.arrival:Play()
    elseif changed and row.arrival then
        row.arrival:Stop()
    end
    local iconsOnly = row.fromMain and db.compactItems
    row.left:SetShown(not iconsOnly)
    if not iconsOnly then ns.Appearance.SetText(row.left, caption or e.link) end
    local status, warning, name, class = ResultFor(e, participant)
    row.displayedPlayer, row.displayedClass = name, class
    row.displayedGUID = name and capture:GetParticipantGUID(e, name)
    local alertColor = display.WarningColors[warning]
    row.right:SetText(status)
    local measuredWidth
    if row.fromMain or name or alertColor then
        measuredWidth = display.MeasureText(row.right, status) or ns.ReadAPI(row.right.GetStringWidth, row.right)
    end
    local itemInset = SetResult(row, name, class, measuredWidth)
    if row.fromMain then
        -- Frame padding, item icon and gap, then optional warning, result and class/name.
        row.requiredWidth = 8 + 19 + (iconsOnly and 0 or 60) + itemInset
            + (alertColor and (ALERT.rollGap + ALERT.size + ALERT.itemGap) or 0)
    end
    if alertColor then
        local available = row.right:GetWidth()
        local offset = (finite(measuredWidth) and measuredWidth > 0 and math.min(math.ceil(measuredWidth), available) or available)
            + ALERT.rollGap
        if row.alertOffset ~= offset then
            row.alertOffset = offset
            row.alert:ClearAllPoints()
            row.alert:SetPoint("RIGHT", row.right, "RIGHT", -offset, 0)
        end
        row.alert:SetVertexColor(unpack(alertColor))
    end
    if alertColor then itemInset = false end
    if row.itemInset ~= itemInset then
        row.itemInset = itemInset
        row.left:ClearAllPoints()
        row.left:SetPoint("LEFT", row.icon, "RIGHT", 4, 0)
        if itemInset then
            row.left:SetPoint("RIGHT", row, "RIGHT", -itemInset, 0)
        else
            row.left:SetPoint("RIGHT", row.alert, "LEFT", -ALERT.itemGap, 0)
        end
        row.alert:SetShown(alertColor ~= nil)
    end
    row:Show()
end

-- Ventana principal --------------------------------------------------------
local main = display.NewPanel("LootRollsPlusFrame", nil, MAIN_WIDTH, WINDOW_PADDING + ROW_H)
main:SetMovable(true)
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
    if db and not db.lockList then self:StartMoving() end
end)
local function SaveMainPosition()
    local p, _, rp, x, y = main:GetPoint()
    if db and p and rp and finite(x) and finite(y) then db.pos = { p, rp, x, y } end
end

local anchorPoints = {
    TOPLEFT = true, TOP = true, TOPRIGHT = true, LEFT = true, CENTER = true,
    RIGHT = true, BOTTOMLEFT = true, BOTTOM = true, BOTTOMRIGHT = true,
}

local function RestoreMainPosition()
    local pos = db.pos
    if type(pos) ~= "table" or not anchorPoints[pos[1]] or not anchorPoints[pos[2]]
        or not finite(pos[3]) or not finite(pos[4]) then
        db.pos = nil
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
    if db and db.lockList then return end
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
        db.compactItems = not db.compactItems
        main:RefreshListLayout()
    end)
    quick:SetScript("OnEnter", function(self)
        GameTooltip:SetOwner(self, "ANCHOR_TOP")
        GameTooltip:AddLine(Label("Compact list", "Компактный список"))
        GameTooltip:Show()
    end)
    quick:SetScript("OnLeave", ReleaseTooltip)
    quick:SetScript("OnHide", ReleaseTooltip)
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
        b:SetWidth(display.LabelWidth(b.text) + (b.nav and 8 or 14))
    end
    ns.Appearance.Bind(b.RefreshLabel)
    b:SetScript("OnEnter", function(self)
        self.hovered = true
        PaintButton(self)
    end)
    b:SetScript("OnLeave", function(self)
        self.hovered = nil
        PaintButton(self)
    end)
    PaintButton(b)
    return b
end

local histBtn = TextButton(function()
    return main.history and main.history.totals and Label("Back", "Назад") or L.history
end, main, "LootRollsPlusHistoryTab")
histBtn:SetPoint("TOPRIGHT", -4, -3)

local optBtn = TextButton(function() return L.options end, main, "LootRollsPlusOptionsTab")
optBtn:SetPoint("RIGHT", histBtn, "LEFT", -4, 0)

local mainRows, histRows = {}, {}

function pendingItems:RefillHistory()
    while self.deferredCount < MAX_PENDING_ITEMS do
        local row = histRows[self.nextRow]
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
        GameTooltip:Show()
    end)
    main.more:SetScript("OnLeave", ReleaseTooltip)
    main.more:SetScript("OnHide", ReleaseTooltip)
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
        local visible = self.auxWidth or not db or not db.autoHeader or over or self.more:IsShown()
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
            if db.hoverShade then self:ApplyListStyle() end
        end
    end
    function main:WatchHeader(elapsed)
        self.hoverElapsed = (self.hoverElapsed or 0) + elapsed
        if self.hoverElapsed < 0.08 then return end
        self.hoverElapsed = 0
        self:SyncHover()
    end
end

local function ReleaseRows(rows, first)
    for i = first, #rows do
        local row = rows[i]
        row.entry, row.participant, row.displayedGUID = nil, nil, nil
        if row.leftPress then row.leftPress.cancelled, row.leftPress.target = true, nil end
        row:Hide()
    end
end

local function FitRows(height)
    return math.max(1, math.min(MAX_VISIBLE, math.floor((height - WINDOW_PADDING) / ROW_H)))
end

local function WindowHeightLimit()
    local screen = UIParent:GetHeight()
    return finite(screen) and math.max(main.auxMin or MIN_WINDOW_HEIGHT, math.min(screen - 16, MAX_WINDOW_HEIGHT)) or MAX_WINDOW_HEIGHT
end

local function ApplyWindowHeight()
    local latest = not db.windowHeight and Latest(DEFAULT_VISIBLE)
    local height = db.windowHeight or WINDOW_PADDING + math.max(1, #latest) * ROW_H
    if main.expanded and not main.auxWidth then
        local expanded = math.min(WindowHeightLimit(), WINDOW_PADDING + main.expanded * ROW_H)
        if expanded > height then height = expanded else main.expanded = nil end
    end
    main:SetHeight(math.min(WindowHeightLimit(), math.max(main.auxMin or MIN_WINDOW_HEIGHT, height)))
end

function main:EnterAuxiliary(width, minHeight)
    if not self.auxWidth then
        local right, top = ns.ReadAPI(self.GetRight, self), ns.ReadAPI(self.GetTop, self)
        if finite(right) and finite(top) then self.listAnchor = {right, top} end
        KeepMainTopRight(width, false, math.max(minHeight, self:GetHeight()))
    end
    self.auxWidth, self.auxMin, self.minWidth = width, minHeight, nil
    self:SetScript("OnUpdate", nil)
    self:HeaderVisibility(true)
    self.summaryButton:Hide()
    self.context:Hide()
    self.quick:Hide()
    self.more:Hide()
    self.rule:Hide()
    self:ApplyListStyle()
    self:SetResizeBounds(width, minHeight, width, WindowHeightLimit())
    self:SetWidth(width)
    ApplyWindowHeight()
    self.title:SetShown(false)
end

function main:LeaveAuxiliary()
    self.auxWidth, self.auxMin = nil, nil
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
        db.pos = {"TOPRIGHT", "BOTTOMLEFT", unpack(self.listAnchor)}
    else
        SaveMainPosition()
    end
end

function main:FitListWidth(visible)
    local buttons = histBtn:GetWidth() + optBtn:GetWidth() + self.summaryButton:GetWidth() + 38
    local minimum = buttons
    if self.more:IsShown() or self.hasMore then
        -- Reserve the same space before and after scrolling. The shortcut
        -- changes between a chevron, an active count and collapse.
        local width = math.ceil(display.MeasureText(self.more.text, "+99") or 20) + 8
        if self.moreLabel then width = math.max(width, display.LabelWidth(self.more.text) + 8) end
        self.more:SetWidth(width)
        minimum = minimum + width + 4
    end
    minimum = math.max(minimum, db.compactItems and 190 or 245)
    local withPlayer = 0
    for i = 1, visible do
        local row = mainRows[i]
        minimum = math.max(minimum, row.requiredWidth)
        if row.displayedPlayer then withPlayer = math.max(withPlayer, row.requiredWidth) end
    end
    local screen = ns.ReadAPI(UIParent.GetWidth, UIParent)
    local maximum = math.max(buttons, math.min(600, finite(screen) and screen - 16 or 600))
    minimum = math.min(minimum, maximum)
    local preferred = db.compactItems and (db.compactWidth or 190) or db.windowWidth or MAIN_WIDTH
    local width = math.max(minimum, math.min(maximum, self.dragRows and self:GetWidth() or preferred))
    local limit = WindowHeightLimit()
    if self.minWidth ~= minimum or self.maxWidth ~= maximum or self.heightLimit ~= limit then
        self.minWidth, self.maxWidth, self.heightLimit = minimum, maximum, limit
        self:SetResizeBounds(minimum, MIN_WINDOW_HEIGHT, maximum, limit)
    end
    if math.abs(self:GetWidth() - width) > 0.01 then self:SetWidth(width) end
    self.listWidth = width
    self.title:SetShown(not self.more:IsShown() and width >= buttons + display.LabelWidth(self.title) + 4)
    -- Share a single name column so warnings and long rolls still fit.
    local extra = db.compactItems and math.max(0, width - withPlayer) or 0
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
    if main.lastGroup ~= ns.groups.id or main.filtered ~= db.freshGroup then main.skip = 0 end
    main.lastGroup, main.filtered = ns.groups.id, db.freshGroup
    local skip = main.skip or 0
    local anchor = not scrolling and skip > 0 and mainRows[1] and mainRows[1].entry
    local latest, active, offset = Latest(limit + 1, skip, anchor)
    main.skip, main.hasMore = offset, #latest > limit
    main:UpdateShortcut(active - math.min(limit, math.max(0, active - offset)))
    main.quick:Show()
    main.summaryButton:Show()
    main.rule:Show()
    main:SyncHover(true)
    main:SetScript("OnUpdate", (db.autoHeader or db.hoverShade) and main.WatchHeader or nil)
    if main.resize then main.resize:SetShown(not db.lockList) end
    local visible = math.min(limit, #latest)
    local visit = latest[1] and latest[1].visit
    main.context:SetShown(not db.compactItems and visit and visit.name ~= nil or false)
    if main.context:IsShown() then ns.Appearance.SetText(main.context, visit.name) end
    for i = 1, visible do
        local entry = latest[i]
        local row = mainRows[i]
        if not row then
            row = MakeRow(main, main:GetWidth() - 8, true)
            row:SetPoint("TOPLEFT", 4, -22 - (i - 1) * ROW_H)
            mainRows[i] = row
        end
        local changed = row == hoverRow and row.entry ~= entry
        FillRow(row, entry)
        if changed and GameTooltip:IsOwned(row) then ShowTooltip(row, entry) end
    end
    ReleaseRows(mainRows, visible + 1)
    main:FitListWidth(visible)
end

function main:RefreshListLayout()
    if db and not self.auxWidth then DrawMain() end
end

main:EnableMouseWheel(true)
main:SetScript("OnMouseWheel", function(self, delta)
    if not db or self.auxWidth or self.dragRows or not finite(delta) or delta == 0 then return end
    if delta < 0 and not self.hasMore then return end
    if delta > 0 and (self.skip or 0) == 0 then return end
    self.expanded = nil
    local steps = math.max(1, math.floor(math.abs(delta)))
    self.skip = math.max(0, (self.skip or 0) + (delta < 0 and steps or -steps))
    DrawMain(true)
end)

-- Both tabs resize the same window and share its saved height.
local function CreateResizeGrip(panel, name, fitHistory)
    local handle = CreateFrame("Button", name, panel)
    handle:SetPoint("BOTTOMRIGHT", -2, 2)
    handle:SetSize(15, 15)
    handle:SetNormalTexture("Interface\\ChatFrame\\UI-ChatIM-SizeGrabber-Up")
    handle:SetHighlightTexture("Interface\\ChatFrame\\UI-ChatIM-SizeGrabber-Highlight")
    handle:EnableMouse(true)
    handle:SetScript("OnMouseDown", function(self, button)
        if button ~= "LeftButton" or not db or db.lockList then return end
        self.dragging = true
        self.startHeight, self.startWidth = main:GetHeight(), main:GetWidth()
        self.listDrag = not main.auxWidth and not fitHistory
        if self.listDrag then main.expanded = nil; main.dragRows = FitRows(self.startHeight) end
        main:StartSizing(self.listDrag and "BOTTOMRIGHT" or "BOTTOM")
    end)
    function handle:StopHeightDrag()
        if not self.dragging then return end
        self.dragging = nil
        main:StopMovingOrSizing()
        if fitHistory and panel:IsVisible() then KeepMainTopRight() end
        if math.abs(main:GetHeight() - self.startHeight) > 0.5 then db.windowHeight = main:GetHeight() end
        if self.listDrag then
            if math.abs(main:GetWidth() - self.startWidth) > 0.5 then
                db[db.compactItems and "compactWidth" or "windowWidth"] = main:GetWidth()
            end
            main.dragRows = nil
            refresh()
        end
        main:SaveListPosition()
    end
    handle:SetScript("OnMouseUp", function(self, button)
        if button == "LeftButton" then
            self:StopHeightDrag()
        elseif button == "RightButton" and db and not db.lockList and not self.dragging then
            db.windowHeight = nil
            ApplyWindowHeight()
            if fitHistory then fitHistory() else refresh() end
        end
    end)
    handle:SetScript("OnHide", function(self)
        self:StopHeightDrag()
        ReleaseTooltip(self)
    end)
    handle:SetScript("OnEnter", function(self)
        GameTooltip:SetOwner(self, "ANCHOR_TOP")
        GameTooltip:AddLine(main.auxWidth and Label("Drag to change height", "Перетащи, чтобы изменить высоту")
            or Label("Drag to resize", "Перетащи, чтобы изменить размер"))
        GameTooltip:AddLine(Label("Right-click for automatic height", "ПКМ возвращает автоматическую высоту"))
        ns.Appearance.StyleTooltip(GameTooltip, 1)
        GameTooltip:Show()
    end)
    handle:SetScript("OnLeave", ReleaseTooltip)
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

main:SetScript("OnSizeChanged", function(_, _, height)
    if main.history and main.history:IsShown() then
        main.history:SetHeight(height)
        return
    end
    local picker = main.options and main.options.appearancePicker
    if picker then picker:Relayout() end
    if PlaceComparison then PlaceComparison(main) end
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

local HISTORY_TOP, HISTORY_BOTTOM, HISTORY_SEARCH_HEIGHT = 22, 18, 23
local SEARCH_PAGE_SIZE = 60
local hist = CreateFrame("Frame", "LootRollsPlusHistory", main)
main.history = hist
hist:SetPoint("TOPLEFT")
hist:SetSize(HISTORY_WIDTH, 153)
hist:Hide()
tinsert(UISpecialFrames, "LootRollsPlusHistory")

StaticPopupDialogs["LOOTROLLSPLUS_CLEAR"] = {
    OnAccept = function()
        wipe(days)
        wipe(dayKeys)
        wipe(activeEntries)
        ReleaseRows(mainRows, 1)
        ReleaseRows(histRows, 1)
        ResetDropInspections()
        if capture then capture:Reset() end
        charDB.importedInspector = true
        refresh()
    end,
    timeout = 0, whileDead = true, hideOnEscape = true,
}
ns.Appearance.Bind(function()
    local dialog = StaticPopupDialogs["LOOTROLLSPLUS_CLEAR"]
    local code = ns.Appearance.NativeLocale()
    dialog.text = Label("Clear all recorded rolls for this character? This cannot be undone.",
        "Удалить все записанные розыгрыши этого персонажа? Отменить удаление нельзя.", code)
    dialog.button1 = Label("Clear", "Очистить", code)
    dialog.button2 = Label("Cancel", "Отмена", code)
end)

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

local selectedDay
local dayButtons, visitHeaders = {}, {}
do
    local function rowsShowItem(rows, link)
        for _, row in ipairs(rows) do
            if row.entry and row.entry.link == link and row:IsVisible() then return true end
        end
    end
    pendingItems.isShown = function(link)
        if rowsShowItem(mainRows, link) or rowsShowItem(histRows, link) then return true end
        for _, roll in ipairs(ns.LiveSource:GetRolls()) do
            if roll.link == link then
                local card = ns.LiveView:FindCard(roll.id, link)
                if card and card:IsVisible() then return true end
            end
        end
    end
end
local historyEmpty = ns.Appearance.Text(content, nil, "OVERLAY", "GameFontHighlightSmall")
hist.breakdown = ns.Appearance.Text(hist, nil, "OVERLAY", "GameFontNormalSmall")
hist.breakdown:SetPoint("TOPLEFT", 9, -5)
hist.breakdown:SetPoint("RIGHT", optBtn, "LEFT", -5, 0)
hist.breakdown:SetJustifyH("LEFT")
hist.breakdown:SetWordWrap(false)
historyEmpty:SetPoint("TOPLEFT", 3, -3)
historyEmpty:SetText(L.noRolls)

local function LayoutHistory()
    local top = HISTORY_TOP + (hist.searchBox:IsShown() and HISTORY_SEARCH_HEIGHT or 0)
    local bottom = hist.searchPageText:IsShown() and HISTORY_BOTTOM + 3 or HISTORY_BOTTOM
    local viewport = math.max(1, hist:GetHeight() - top - bottom)
    local showDates = not hist.totals and not hist.searchTerms and #dayKeys > 0
    local datesOverflow = showDates and math.floor(dayContent:GetHeight() - viewport) > 0
    local itemOverflow = math.floor(content:GetHeight() - viewport) > 0
    local dateWidth = showDates and dayContent:GetWidth() or 0
    local itemsLeft = 8 + dateWidth + (datesOverflow and SCROLL_GUTTER or 0) + (dateWidth > 0 and 4 or 0)
    local itemWidth = hist:GetWidth() - itemsLeft - 10 - (itemOverflow and SCROLL_GUTTER or 0)
    dayScroll:SetSize(math.max(1, dateWidth), viewport)
    dayScroll:ClearAllPoints()
    dayScroll:SetPoint("TOPLEFT", 8, -top)
    dayScroll:SetShown(showDates)
    scroll:ClearAllPoints()
    scroll:SetPoint("TOPLEFT", itemsLeft, -top)
    scroll:SetSize(itemWidth, viewport)
    content:SetWidth(itemWidth)
    if dayScroll.ScrollBar then dayScroll.ScrollBar:SetShown(datesOverflow) end
    if scroll.ScrollBar then scroll.ScrollBar:SetShown(itemOverflow) end
    if showDates and not datesOverflow then dayScroll:SetVerticalScroll(0) end
    if not itemOverflow then scroll:SetVerticalScroll(0) end
    for _, header in ipairs(visitHeaders) do
        if header:IsShown() then header:SetWidth(itemWidth - 4) end
    end
    for _, row in ipairs(histRows) do
        if row:IsShown() then row:SetWidth(itemWidth) end
    end
end

local function FitHistory()
    hist:SetHeight(main:GetHeight())
    LayoutHistory()
end

do
    local function step(frame, delta)
        local target = math.max(0, frame:GetVerticalScroll() - delta * ROW_H * 2)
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
    main:EnterAuxiliary(HISTORY_WIDTH, 153)
    hist:SetWidth(HISTORY_WIDTH)
end
local historyGrip = CreateResizeGrip(hist, "LootRollsPlusHistoryResizeGrip", FitHistory)

local function DayText(key, color)
    return DayLabel(key) .. (color and " |cff808080(" or " (") .. #days[key] .. (color and ")|r" or ")")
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
    if not (selectedDay and days[selectedDay]) then
        local nextDay = dayKeys[#dayKeys]
        if nextDay ~= selectedDay then
            selectedDay = nextDay
            scroll:SetVerticalScroll(0)
            return true
        end
    end
end

local function PlayerClass()
    local ok, _, class = pcall(UnitClass, "player")
    if ok then return ns.CleanValue(class, "string") end
end

function ns.IsMyWin(entry)
    local fullName, firstName = ns.GetLootPlayerNames("player")
    local playerGUID = ns.CleanValue(ns.ReadAPI(UnitGUID, "player"), "string")
    return ns.History.IsPlayerWin(entry, fullName, firstName, PlayerClass(), playerGUID, ParticipantGUID)
end

function main:PlayWinSound()
    if type(PlaySound) == "function" then
        pcall(PlaySound, SOUNDKIT and SOUNDKIT.LOOT_WINDOW_COIN_SOUND or 120, "SFX")
    end
end

function hist:VisitStats(visit)
    return ns.History.VisitStats(days, dayKeys, visit, DayKey(visit.startedAt), ParticipantGUID)
end

ns.LiveView.PlayerStats = function(player)
    local visit = visits and visits:Get()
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
        line:SetPoint("TOPLEFT", 0, -(index - 1) * ROW_H)
        line:SetPoint("TOPRIGHT", 0, -(index - 1) * ROW_H)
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
    function summary:Draw(visit, offset, winners)
        local rows = winners or hist:VisitStats(visit)
        self:ClearAllPoints()
        self:SetPoint("TOPLEFT", 1, -offset)
        self:SetPoint("TOPRIGHT", -1, -offset)
        local title = lineAt(1)
        title.player:SetText(winners and (not ns.groups.id and dayKeys[#dayKeys] and DayLabel(dayKeys[#dayKeys])
            or Label("Summary", "Итоги")) or (#rows == 0 and L.noRolls or Label("This run", "Заход")))
        title.pass:SetWidth(winners and 1 or 43)
        for _, key in ipairs(columns) do
            title[key]:SetShown(not winners or key ~= "pass")
            local icon = display.ChoiceIcon(key)
            local label = key == "won" and Label("Won", "Побед") or icon ~= "" and icon or display.ChoiceText(key)
            title[key]:SetText(label)
        end
        for i, player in ipairs(rows) do
            local line = lineAt(i + 1)
            line.pass:SetWidth(winners and 1 or 43)
            display.SetClassIcon(line.icon, line.unknown, player.name, player.class)
            ns.Appearance.SetText(line.player, display.ColoredName(player.name, player.class))
            for _, key in ipairs(columns) do
                local color = key == "won" and "ffffd100" or TYPE_INFO[key].color
                local value = player[winners and key ~= "won" and (key .. "Won") or key] or 0
                line[key]:SetShown(not winners or key ~= "pass")
                line[key]:SetText(display.Tint(tostring(value), value == 0 and "ff888888" or color))
            end
            line:Show()
        end
        for i = #rows + 2, #self.lines do self.lines[i]:Hide() end
        local height = (#rows + 1) * ROW_H
        self:SetHeight(height)
        self:Show()
        return height + 4
    end
end

local function BuildEntries(presentationOnly, keepPosition)
    if hist.totals then
        ReleaseRows(histRows, 1)
        for _, header in ipairs(visitHeaders) do header:Hide() end
        local entries = ns.groups.id and ns.groups.rows or days[dayKeys[#dayKeys]] or {}
        local winners = ns.History.GroupWins(entries, ParticipantGUID)
        local finished, own = 0, 0
        local full, first = ns.GetLootPlayerNames("player")
        local guid, class = ns.CleanValue(ns.ReadAPI(UnitGUID, "player"), "string"), PlayerClass()
        for _, entry in ipairs(entries) do
            if entry.done and not entry.ambiguous and not entry.stale then
                finished = finished + 1
                if entry.winner and ns.History.IsPlayerWin(entry, full, first, class, guid, ParticipantGUID) then
                    own = own + 1
                end
            end
        end
        hist.breakdown:SetText(Label("My wins", "Мои выигрыши") .. "  " .. own .. " / " .. finished)
        local height = hist.summary:Draw(nil, 0, winners)
        historyEmpty:SetShown(#winners == 0)
        historyEmpty:SetText(#entries > 0 and Label("No winners yet", "Победителей пока нет") or L.noRolls)
        if #winners == 0 then hist.summary:Hide() end
        content:SetHeight(height)
        return
    end
    local groups, byVisit = {}, {}
    local participants = {}
    local include
    if hist.myWins.active then
        local fullName, firstName = ns.GetLootPlayerNames("player")
        local playerClass = PlayerClass()
        local playerGUID = ns.CleanValue(ns.ReadAPI(UnitGUID, "player"), "string")
        include = function(entry)
            return ns.History.IsPlayerWin(entry, fullName, firstName, playerClass, playerGUID, ParticipantGUID)
        end
    end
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
        local first = (page - 1) * SEARCH_PAGE_SIZE + 1
        local results = presentationOnly and hist.searchResults
        if results then
            more = hist.searchMore
        else
            local function search(start)
                return ns.History.SearchPage(days, dayKeys, hist.searchTerms, start, SEARCH_PAGE_SIZE,
                    include, hist.searchMemo, hist.needOnly.active, ParticipantGUID)
            end
            results, more = search(first)
            if #results == 0 and page > 1 then
                hist.searchPage, page = 1, 1
                scroll:SetVerticalScroll(0)
                results, more = search(1)
            end
            hist.searchResults, hist.searchMore = results, more
        end
        for _, result in ipairs(results) do
            addEntry(result.entry, result.day)
            participants[result.entry] = result.participant
        end
    else
        local entries = selectedDay and days[selectedDay]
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
    -- Save the entry before reusing its row. New visit headers can also
    -- change the distance from the top, even for a single incoming drop.
    local anchor, inset, target
    local top = scroll:GetVerticalScroll()
    if keepPosition and top > 0 then
        for _, row in ipairs(histRows) do
            if row.entry and row.offset + ROW_H > top then
                anchor, inset = row.entry, top - row.offset
                break
            end
        end
    end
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
                    HideAttachedDetails(hist)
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
            local prefix = group.day and DayLabel(group.day) or nil
            local separator = ns.Locale.Separator()
            local context = group.visit and (MarkupText(group.visit.name) .. separator .. date("%H:%M", group.visit.startedAt))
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
            rowIndex = rowIndex + 1
            local row = histRows[rowIndex]
            if not row then
                row = MakeRow(content, content:GetWidth())
                histRows[rowIndex] = row
            end
            row:ClearAllPoints()
            row:SetPoint("TOPLEFT", 0, -offset)
            row.offset = offset
            if e == anchor then target = offset + inset end
            local participant = participants[e]
            if row == hoverRow and (row.entry ~= e or row.participant ~= participant) then
                ReleaseTooltip(row)
                hoverRow = nil
            end
            local prefix = date("%H:%M", e.t)
            if participant and e.winner and participant.type ~= "pass" and participant.type ~= "undecided" then
                prefix = prefix .. ns.Locale.Separator() .. Label("Lost", "Проигрыш")
            end
            local item = "|cff9a9a9a" .. prefix .. "|r " .. e.link
            local source = ItemLine(e)
            if source then item = item .. "|cff9a9a9a" .. ns.Locale.Separator() .. MarkupText(source) .. "|r" end
            if not pendingItems.metadataOnly then row.waitingClass = nil end
            pendingItems.historyRow, pendingItems.historyIndex = row, rowIndex
            FillRow(row, e, item, participant)
            pendingItems.historyRow, pendingItems.historyIndex = nil, nil
            offset = offset + ROW_H
        end
    end
    pendingItems.overflowSeen = nil
    ReleaseRows(histRows, rowIndex + 1)
    if not hist.summary:IsShown() then hist.expandedVisit = nil end
    for index = headerIndex + 1, #visitHeaders do visitHeaders[index]:Hide() end
    local empty = hist.searchTerms and Label("No matching rolls", "Ничего не найдено")
        or hist.myWins.active and Label("No wins on this date", "В этот день выигрышей нет") or L.noRolls
    historyEmpty:SetText(empty)
    historyEmpty:SetShown(rowIndex == 0)
    content:SetHeight(math.max(offset, ROW_H))
    if target and target ~= top then
        scroll:SetVerticalScroll(math.max(0, math.min(target, scroll:GetVerticalScrollRange())))
    end
end

hist.myWins = TextButton(function() return Label("My wins", "Мои выигрыши") end, hist, "LootRollsPlusMyWins")
hist.myWins:SetPoint("RIGHT", optBtn, "LEFT", -4, 0)
hist.myWins:SetScript("OnClick", function(self)
    self.active = not self.active
    PaintButton(self)
    hist.searchPage = 1
    hist.searchDateOffset = nil
    HideAttachedDetails(hist)
    scroll:SetVerticalScroll(0)
    BuildEntries()
    FitHistory()
end)

hist.searchPage = 1
hist.searchPrev = TextButton(function() return Label("Previous", "Назад") end, hist, "LootRollsPlusHistorySearchPrevious")
hist.searchPrev:SetPoint("BOTTOMLEFT", 8, 3)
hist.searchNext = TextButton(function() return Label("Next", "Далее") end, hist, "LootRollsPlusHistorySearchNext")
hist.searchNext:SetPoint("BOTTOMRIGHT", -25, 3)
hist.searchPageText = ns.Appearance.Text(hist, nil, "OVERLAY", "GameFontHighlightSmall")
hist.searchPageText:SetPoint("BOTTOM", 0, 5)
hist.searchPrev:Hide()
hist.searchNext:Hide()
hist.searchPageText:Hide()

do
    local button = TextButton(function() return Label("Search", "Поиск") end, hist, "LootRollsPlusHistorySearchButton")
    hist.searchButton = button
    button:SetPoint("RIGHT", hist.myWins, "LEFT", -4, 0)
    local box = CreateFrame("EditBox", "LootRollsPlusHistorySearchBox", hist, "SearchBoxTemplate")
    ns.Appearance.Track(box)
    if box.Instructions then
        ns.Appearance.Track(box.Instructions)
        ns.Appearance.Bind(function() box.Instructions:SetText(Label("Search", "Поиск")) end)
    end
    hist.searchBox = box
    local needOnly = TextButton(function() return Label("Need only", "Только Need") end, hist, "LootRollsPlusHistoryNeedOnly")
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

    local revision, pending = 0, false
    local function changePage(page)
        hist.searchPage = page
        HideAttachedDetails(hist)
        BuildEntries()
        FitHistory()
        scroll:SetVerticalScroll(0)
    end
    hist.searchPrev:SetScript("OnClick", function() changePage(hist.searchPage - 1) end)
    hist.searchNext:SetScript("OnClick", function() changePage(hist.searchPage + 1) end)

    local function currentTerms()
        local terms = box:IsShown() and ns.History.SearchTerms(box:GetText())
        return terms or (needOnly.active and {}) or nil
    end
    local function applySearch()
        pending = false
        local terms = currentTerms()
        if not terms and not hist.searchTerms then
            FitHistory()
            return
        end
        if terms and not hist.searchTerms then
            hist.searchDateOffset = scroll:GetVerticalScroll()
            hist.searchDate = selectedDay
        end
        hist.searchTerms = terms or nil
        changePage(1)
        if not terms then
            if selectedDay == hist.searchDate and hist.searchDateOffset then
                scroll:SetVerticalScroll(math.min(hist.searchDateOffset, scroll:GetVerticalScrollRange()))
            end
            hist.searchDateOffset, hist.searchDate = nil, nil
            hist.searchResults, hist.searchMore = nil, nil
        end
    end

    needOnly:SetScript("OnClick", function(self)
        self.active = not self.active
        PaintButton(self)
        revision = revision + 1
        applySearch()
    end)

    local function closeSearch()
        pending = false
        revision = revision + 1
        button.active = nil
        PaintButton(button)
        needOnly.active = nil
        needOnly:Hide()
        PaintButton(needOnly)
        box:ClearFocus()
        box:Hide()
        box:SetText("")
    end
    hist.closeSearch = function()
        closeSearch()
        hist.searchTerms, hist.searchPage = nil, 1
        hist.searchMemo, hist.searchResults, hist.searchMore = nil, nil, nil
        hist.searchPrev:Hide()
        hist.searchNext:Hide()
        hist.searchPageText:Hide()
    end
    function hist:SaveSearch()
        if not box:IsShown() then return end
        -- A navigation click can arrive before the text-change timer.
        if pending then
            revision = revision + 1
            applySearch()
        end
        return {text = box:GetText(), page = self.searchPage, need = needOnly.active,
            offset = scroll:GetVerticalScroll()}
    end
    function hist:OpenSearch(saved)
        if saved then
            box:SetText(saved.text)
            needOnly.active = saved.need
            PaintButton(needOnly)
        end
        button.active = true
        PaintButton(button)
        self.searchMemo = setmetatable({}, { __mode = "k" })
        needOnly:Show()
        box:Show()
        if saved then
            self.searchTerms = currentTerms()
            self.searchPage = saved.page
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
        ns.Appearance.StyleText(box, box:GetText())
        if not box:IsShown() or not hist:IsShown() then return end
        pending = true
        revision = revision + 1
        local requested = revision
        C_Timer.After(0.12, function()
            if revision == requested and box:IsVisible() then applySearch() end
        end)
    end)
    box:SetScript("OnEnterPressed", function()
        revision = revision + 1
        applySearch()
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
        HideAttachedDetails(hist)
    end
    selectedDay = key
    BuildDayList()
    BuildEntries()
    FitHistory()
    scroll:SetVerticalScroll(0)
end

BuildDayList = function()
    if not hist:IsShown() then return end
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

-- Al llegar una tirada solo se actualiza el contador de ese dia
local function UpdateDayCount(key)
    for _, b in ipairs(dayButtons) do
        if b:IsShown() and b.key == key then
            b.text:SetText(DayText(key, true))
            FitDates()
            return
        end
    end
end

function hist.Toggle(totals)
    totals = totals == true
    local saved = not totals and main.options.savedSearch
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
        BuildEntries()
        FitHistory()
        if totals then
            scroll:SetVerticalScroll(0)
        elseif saved then
            scroll:SetVerticalScroll(math.min(saved.offset, scroll:GetVerticalScrollRange()))
        elseif selectedDay == hist.searchDate and hist.searchDateOffset then
            scroll:SetVerticalScroll(math.min(hist.searchDateOffset, scroll:GetVerticalScrollRange()))
        elseif selectedDay == hist.savedDay and hist.savedOffset then
            scroll:SetVerticalScroll(math.min(hist.savedOffset, scroll:GetVerticalScrollRange()))
        end
        if not totals and not hist.searchTerms then hist.searchDateOffset, hist.searchDate = nil, nil end
    end
end
histBtn:SetScript("OnClick", function() hist.Toggle(hist.totals) end)
main.summaryButton:SetScript("OnClick", function() hist.Toggle(true) end)

local details = CreateFrame("Frame", "LootRollsPlusDetails", UIParent)
local detailAnchor
details:Hide()
tinsert(UISpecialFrames, "LootRollsPlusDetails")

local function TooltipText(fontString)
    local value = fontString and fontString:GetText()
    if not isSecret(value) and type(value) == "string" then return value end
end

local function ComparisonTooltip(name)
    local tooltip = CreateFrame("GameTooltip", name, details, "GameTooltipTemplate")
    tooltip:SetClampedToScreen(true)
    tooltip:EnableMouse(true)
    local addLine = tooltip.AddLine
    local suppressRewardLocation
    tooltip.AddLine = function(self, text, ...)
        if not isSecret(text) and type(text) == "string" then
            local label = text:gsub("^|T[^|]+|t ", ""):gsub("^|A[^|]+|a ", "")
            -- Dungeon Assistant appends a spacer, the reward, and sometimes a dungeon name.
            if label:match("^Reward from .") then
                local count = self:NumLines()
                local previous = finite(count) and count > 0 and self:GetLeftLine(count)
                if previous and TooltipText(previous) == " " then previous:SetText("") end
                suppressRewardLocation = label ~= text
                return
            end
            if suppressRewardLocation and text:match("^     %S") then
                suppressRewardLocation = nil
                return
            end
        end
        suppressRewardLocation = nil
        return addLine(self, text, ...)
    end
    tooltip:Hide()
    return tooltip
end

local droppedTooltip = ComparisonTooltip("LootRollsPlusDroppedTooltip")
local equippedTooltip = ComparisonTooltip("LootRollsPlusEquippedTooltip")

local disenchantLabels = {
    -- Mastercraft uses different Italian labels for full and partial estimates.
    ["Disincantare"] = true, ["Disincanto"] = true,
    ["Disenchant"] = true, ["Распыление"] = true, ["Désenchanter"] = true,
    ["Desencantar"] = true, ["Entzaubern"] = true, ["마력 추출"] = true, ["分解"] = true,
}

local function ReadMastercraftDisenchant(owner, link)
    local isLoaded = C_AddOns and C_AddOns.IsAddOnLoaded
    if type(isLoaded) ~= "function" then return end
    local ok, _, loaded = pcall(isLoaded, "Mastercraft")
    if not ok or isSecret(loaded) or loaded ~= true then return end
    local identity = ns.GetItemLinkIdentity(link)
    if not identity then return end
    local _, displayed = GameTooltip:GetItem()
    if not GameTooltip:IsOwned(owner) or ns.GetItemLinkIdentity(displayed) ~= identity then
        GameTooltip:SetOwner(owner, "ANCHOR_NONE")
        GameTooltip:SetHyperlink(link)
        _, displayed = GameTooltip:GetItem()
        if ns.GetItemLinkIdentity(displayed) ~= identity then return nil, "uncached" end
    end

    -- Mastercraft can reorder its sections. Its item block starts at the title
    -- and runs until the next standalone spacer. A two-column continuation
    -- with a blank left label is still part of the block.
    local inSection
    local lineCount = GameTooltip:NumLines()
    if not finite(lineCount) then return end
    for i = 1, lineCount do
        local left = _G["GameTooltipTextLeft" .. i]
        local label = TooltipText(left)
        if label == "|cff4da6ffMastercraft|r" then
            inSection = true
        elseif inSection then
            if not label then break end
            local right = _G["GameTooltipTextRight" .. i]
            local value = right and (not right.IsShown or right:IsShown()) and TooltipText(right)
            if label:match("^%s*$") and (not value or value:match("^%s*$")) then break end
            local base = label:match("^(.-) %([^()]+%)$") or label:match("^(.-)（.+）$") or label
            if disenchantLabels[base] then
                local r, g, b = left:GetTextColor()
                if not (isSecret(r) or isSecret(g) or isSecret(b)) and type(r) == "number"
                    and type(g) == "number" and type(b) == "number" and math.abs(r - 0.60) < 0.015
                    and math.abs(g - 0.63) < 0.015 and math.abs(b - 0.70) < 0.015
                    and value and value:match("^~%s*%d") and #value <= 256 and not value:find("[%c]")
                    and not value:find("|H", 1, true) then
                    return { value = value, partial = label ~= base }
                end
            end
        end
    end
    return nil, "unpriced"
end

local function CoinPrice(copper)
    if isSecret(copper) or type(copper) ~= "number" or not (copper >= 1 and copper < math.huge) then return end
    local formatCoins = C_CurrencyInfo and C_CurrencyInfo.GetCoinTextureString
    if not formatCoins then return end
    local ok, coins = pcall(formatCoins, math.floor(copper))
    if ok and not isSecret(coins) and type(coins) == "string" and coins ~= "" then
        return coins
    end
end

local function AddSalePrices(tooltip, link, vendor)
    if vendor then tooltip:AddDoubleLine(Label("Vendor", "Торговец"), vendor) end
    local provider = ns.CleanValue(Auctionator, "table")
    local versions = provider and ns.CleanValue(provider.API, "table")
    local api = versions and ns.CleanValue(versions.v1, "table")
    local getPrice = api and api.GetAuctionPriceByItemLink
    if type(getPrice) ~= "function" then return end
    local ok, copper = pcall(getPrice, ADDON, link)
    local auction = ok and CoinPrice(copper)
    if auction then tooltip:AddDoubleLine(Label("Auction", "Аукцион"), auction) end
end

local function ShowComparisonTooltip(tooltip, link, status, disenchant)
    if tooltip:IsShown() and tooltip.shownLink == link and tooltip.shownStatus == status
        and tooltip.shownDisenchant == disenchant and tooltip.shownLocale == ns.Locale.Current() then
        ns.Appearance.StyleTooltip(tooltip, 1)
        return
    end
    tooltip.shownLocale = ns.Locale.Current()
    tooltip.shownLink, tooltip.shownStatus, tooltip.shownDisenchant = link, status, disenchant
    tooltip:SetOwner(details, "ANCHOR_NONE")
    tooltip:ClearLines()
    local loaded, vendorPending
    if link and (status or tooltip == droppedTooltip) then
        local vendor
        if tooltip == droppedTooltip and C_Item and C_Item.GetItemInfo then
            local ok, _, _, _, _, _, _, _, _, _, _, sellPrice = pcall(C_Item.GetItemInfo, link)
            if ok and not isSecret(sellPrice) then
                vendorPending = sellPrice == nil
                vendor = CoinPrice(sellPrice)
            end
        end
        local sellPrice = Enum and Enum.TooltipDataLineType and Enum.TooltipDataLineType.SellPrice
        loaded = tooltip:ProcessInfo({
            getterName = "GetHyperlink",
            getterArgs = { link },
            excludeLines = vendor and sellPrice and { sellPrice } or nil,
            tooltipPostCall = function(self)
                if self == droppedTooltip then AddSalePrices(self, link, vendor) end
                if disenchant then
                    local label = disenchant.partial and Label("Disenchant (partial)", "Распыление (частично)")
                        or Label("Disenchant", "Распыление")
                    self:AddDoubleLine(label, disenchant.value)
                end
                if status then
                    if self == droppedTooltip then
                        self:AddLine(Label("Item differences", "Разница характеристик"), 1, 0.82, 0)
                    end
                    self:AddLine(status, 0.72, 0.72, 0.72, true)
                end
            end,
        })
    elseif link then
        loaded = tooltip:SetHyperlink(link)
    else
        tooltip:SetText(status, 1, 1, 1, 1, true)
    end
    if loaded == false then
        tooltip.shownLink = nil
        if tooltip.requestedLink ~= link or tooltip.waitingForCapacity then
            tooltip.requestedLink = link
            local _, full = RequestItemData(link)
            tooltip.waitingForCapacity = full
        end
        tooltip:SetOwner(details, "ANCHOR_NONE")
        local message = (pendingItems[link] or tooltip.waitingForCapacity) and Label("Loading item…", "Загрузка предмета…")
            or Label("Item data unavailable", "Данные предмета недоступны")
        tooltip:SetText(message, 1, 1, 1, 1, true)
    else
        tooltip.requestedLink, tooltip.waitingForCapacity = nil, nil
    end
    ns.Appearance.StyleTooltip(tooltip, 1)
    tooltip:Show()
    return vendorPending
end

local detailEntry, detailDisenchant, detailPriceRetry, liveComparison
local function RequestPrices(link)
    local request, full = RequestItemData(link)
    detailPriceRetry = full and "uncached" or request
    if request and request.loaded then queueRefresh(nil, nil, true) end
end

local inspector = ns.NewInspect()
local selectedPlayer, selectedClass, inspectionState, inspectionAttempt
comparisonNeedsItem = function(link, request)
    if not details:IsShown() then return false end
    if not link then
        return droppedTooltip.waitingForCapacity or equippedTooltip.waitingForCapacity
            or detailPriceRetry == "uncached"
            or (inspectionAttempt and inspectionAttempt.waitingForCapacity)
    end
    return (request and detailPriceRetry == request)
        or (not request and type(detailPriceRetry) == "table" and not detailPriceRetry.loaded
            and detailEntry and detailEntry.link == link)
        or droppedTooltip.requestedLink == link or equippedTooltip.requestedLink == link
        or (inspectionState == "itemPending" and detailEntry and detailEntry.link == link)
end
local inspectionObservations = setmetatable({}, { __mode = "k" })
local nextInspectionOrder = 0
local inspectionReplacements = setmetatable({}, {__mode = "k"})
local StageInspectionTransfer
details:SetScript("OnShow", function(self)
    self:RegisterEvent("GLOBAL_MOUSE_DOWN")
end)
details:SetScript("OnHide", function(self)
    self:UnregisterEvent("GLOBAL_MOUSE_DOWN")
    detailEntry, selectedPlayer, selectedClass, inspectionState = nil, nil, nil, nil
    inspectionAttempt = nil
    self.participant = nil
    detailDisenchant, detailPriceRetry = nil, nil
    liveComparison = nil
    droppedTooltip:Hide()
    equippedTooltip:Hide()
    droppedTooltip.requestedLink, equippedTooltip.requestedLink = nil, nil
    droppedTooltip.waitingForCapacity, equippedTooltip.waitingForCapacity = nil, nil
    equippedTooltip.snapshot, equippedTooltip.slot, equippedTooltip.canSwitchSlot = nil, nil, nil
end)

local inspectionMessages = ns.Locale.Labels({
    loading = {"Inspecting…", "Осмотр…"},
    itemPending = {"Loading item…", "Загрузка предмета…"},
    absent = {"Player is unavailable in your group", "Игрок недоступен в текущей группе"},
    unsupported = {"No equipment slot for this drop", "Для предмета нет подходящего слота"},
    unavailable = {"Cannot inspect this player right now", "Игрок сейчас недоступен для осмотра"},
    combat = {"Try again after combat", "Повтори после боя"},
    timeout = {"No inspect response. Click to try again.", "Игра не ответила на осмотр. Нажми ещё раз."},
    busy = {"Inspection in progress. Try again shortly.", "Идёт осмотр. Повтори через несколько секунд."},
    inspectOpen = {"Close the WoW Inspect window first", "Сначала закрой стандартное окно осмотра"},
    noData = {"No item data for these slots", "Нет данных о предметах в этих слотах"},
    notRecorded = {"Gear not recorded for this roll", "Экипировка при розыгрыше не записана"},
    ambiguous = {"Several participants have this name", "У нескольких участников одинаковое имя"},
})
local function PlayerListPosition()
    local position = db and db.playerListPosition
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

PlaceComparison = function(anchor)
    if not detailAnchor or (anchor and detailAnchor ~= anchor) or not details:IsShown() then return end
    if liveComparison then
        local screenCoordinate = ns.LiveView.ScreenCoordinate
        local right = screenCoordinate(detailAnchor, "GetRight")
        local bottom = screenCoordinate(detailAnchor, "GetBottom")
        local screenWidth, width = UIParent:GetWidth(), equippedTooltip:GetWidth()
        local height = equippedTooltip:GetHeight()
        equippedTooltip:ClearAllPoints()
        local placement = not liveComparison.demo and equippedTooltip:PlaceLive(detailAnchor, liveComparison.card, liveComparison.roster)
        equippedTooltip:SetPlacementBlocked(placement == "blocked")
        if placement then return end
        local below = LiveFallbackBelow(right, bottom, width, height, screenWidth)
        if below then
            equippedTooltip:SetPoint("TOPRIGHT", UIParent, "BOTTOMRIGHT", -7, below)
        else
            equippedTooltip:SetPoint("TOPLEFT", detailAnchor, "TOPRIGHT", 7, 0)
        end
        return
    end
    equippedTooltip:SetPlacementBlocked(false)
    local offset = detailAnchor:GetWidth() / 2
    local left, screenWidth = detailAnchor:GetLeft(), UIParent:GetWidth()
    local leftWidth, rightWidth = droppedTooltip:GetWidth(), equippedTooltip:GetWidth()
    leftWidth, rightWidth = finite(leftWidth) and leftWidth or 0, finite(rightWidth) and rightWidth or 0
    local position = PlayerListPosition()
    local below, top, screenHeight = detailAnchor:GetBottom(), detailAnchor:GetTop(), UIParent:GetHeight()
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
    droppedTooltip:SetPoint(above and "BOTTOMRIGHT" or "TOPRIGHT", detailAnchor, edge, offset - 4, gap)
    equippedTooltip:SetPoint(above and "BOTTOMLEFT" or "TOPLEFT", detailAnchor, edge, offset + 4, gap)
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

hist:SetScript("OnSizeChanged", function(self)
    if not self:IsShown() then return end
    LayoutHistory()
    if detailAnchor == hist then PlaceComparison() end
end)
local function ComparisonParticipant(entry, name)
    if entry.ambiguous then return false, "ambiguous" end
    local found, class
    for _, roll in ipairs(entry.rolls) do
        if roll.name == name then
            if found or (entry.winner == name and ns.History.ConflictsWithWinner(entry, roll)) then return false, "ambiguous" end
            found, class = true, roll.class
        end
    end
    if entry.winner == name then
        return true, class or entry.winnerClass
    end
    return found == true, class
end

function equippedTooltip:SelectItem(snapshot)
    local links = snapshot and snapshot.links
    local empty = snapshot and snapshot.empty
    local firstKnown = (links and links[1]) or (empty and empty[1])
    local secondKnown = (links and links[2]) or (empty and empty[2])
    if self.snapshot ~= snapshot then
        self.snapshot = snapshot
        self.slot = ((links and not links[1] and links[2]) or (not firstKnown and secondKnown)) and 2 or 1
    end
    self.canSwitchSlot = firstKnown and secondKnown and snapshot.count == 2
    return links and links[self.slot]
end

local function DrawEquipped(equipped, status, state, historical)
    local snapshot, slot = equippedTooltip.snapshot, equippedTooltip.slot
    local empty = snapshot and snapshot.empty
    local equippedStatus = status
    if equipped or (empty and empty[slot]) then
        equippedStatus = nil
        if snapshot.atDrop or (historical and equipped) or state ~= "ready" then
            if snapshot.atDrop then
                equippedStatus = Label("Inspected near the roll", "Осмотрено около времени розыгрыша")
            elseif state == "ready" then
                equippedStatus = Label("Equipped now", "Надето сейчас")
            else
                equippedStatus = Label("Last inspected gear", "Экипировка при последнем осмотре")
            end
            local at = snapshot.at
            if type(at) == "number" and at > 0 and at < math.huge then
                local ok, stamp = pcall(date, "*t", at)
                if ok and stamp then
                    local day = display.FormatDate(stamp.year, stamp.month, stamp.day)
                    equippedStatus = ("%s%s%s %02d:%02d"):format(equippedStatus, ns.Locale.Separator(), day, stamp.hour, stamp.min)
                end
            end
        end
        if not equipped then
            local message = Label("Equipment slot is empty", "Слот экипировки пуст")
            equippedStatus = equippedStatus and (message .. "\n" .. equippedStatus) or message
        end
    elseif not equippedStatus then
        equippedStatus = inspectionMessages.noData
    end
    if equippedTooltip.canSwitchSlot then
        local changeSlot = Label("Slot %d/2 · Click to switch", "Слот %d/2 · Нажми, чтобы сменить"):format(slot)
        equippedStatus = equippedStatus and (equippedStatus .. "\n" .. changeSlot) or changeSlot
    end
    ShowComparisonTooltip(equippedTooltip, equipped, equippedStatus)
end

local function InspectedGUID(snapshot)
    local observation = snapshot and inspectionObservations[snapshot]
    return observation and observation.guid or snapshot and snapshot.guid
end

-- A chat vote or an early roster can omit a surname. Follow a changed
-- spelling only after the native roster proves a single matching identity.
local function InspectionName(entry, name, class, guid)
    if not guid or not class or entry.ambiguous or entry.winner == name
        or capture:GetParticipantGUID(entry, name) ~= nil then return name end
    local candidate
    for _, roll in ipairs(entry.rolls) do
        if roll.name == name then return name end
        if capture:GetParticipantGUID(entry, roll.name) == guid then
            if candidate or roll.class ~= class then return name end
            candidate = roll.name
        end
    end
    if entry.winner and capture:GetParticipantGUID(entry, entry.winner) == guid then
        if (candidate and candidate ~= entry.winner) or (entry.winnerClass and entry.winnerClass ~= class) then return name end
        if entry.winnerClass == class then candidate = entry.winner end
    end
    if candidate and (ns.LootFirstName(candidate) == name or ns.LootFirstName(name) == candidate)
        and ComparisonParticipant(entry, candidate) then return candidate end
    return name
end

local function SavedInspection(entry, name, class, guid)
    local snapshot = entry.inspections and entry.inspections[name]
    local inspectedGUID = InspectedGUID(snapshot)
    if snapshot and snapshot.class == class and guid ~= false
        and (not guid or guid == inspectedGUID) then return snapshot, inspectedGUID end
end

local function SnapshotSlot(snapshot, slot)
    local link = snapshot.links and snapshot.links[slot]
    if link then return ns.GetItemLinkIdentity(link) end
    if snapshot.empty and snapshot.empty[slot] then return false end
end

local function CompleteDropInspection(snapshot)
    return snapshot and snapshot.atDrop
        and (snapshot.count ~= 2 or (SnapshotSlot(snapshot, 1) ~= nil and SnapshotSlot(snapshot, 2) ~= nil))
end

local function CompletesDropInspection(previous, current)
    if CompleteDropInspection(previous) or not CompleteDropInspection(current) or current.count ~= previous.count then
        return false
    end
    -- Keep the earlier observation if the player changed any known slot.
    for slot = 1, previous.count do
        local before = SnapshotSlot(previous, slot)
        if before ~= nil and before ~= SnapshotSlot(current, slot) then return false end
    end
    return true
end

local function SaveInspection(entry, name, class, expectedGUID, snapshot, inspectedGUID, atDrop)
    local unique, actualClass = ComparisonParticipant(entry, name)
    local currentGUID = capture:GetParticipantGUID(entry, name)
    local matches = unique and actualClass == class and currentGUID ~= false
        and (not expectedGUID or currentGUID == expectedGUID)
        and (not snapshot or not currentGUID or inspectedGUID == currentGUID)
    if snapshot and matches then
        snapshot.class, snapshot.atDrop = class, atDrop
        snapshot.guid = atDrop and inspectedGUID or nil
        nextInspectionOrder = nextInspectionOrder + 1
        inspectionObservations[snapshot] = {guid = inspectedGUID, order = nextInspectionOrder}
        if HasRoll(entry) then
            local existing = SavedInspection(entry, name, class, currentGUID)
            if not existing or not existing.atDrop or CompletesDropInspection(existing, snapshot) then
                entry.inspections = entry.inspections or {}
                entry.inspections[name] = snapshot
            end
        elseif snapshot.guid then
            local replacement = inspectionReplacements[entry]
            if replacement and HasRoll(replacement) then StageInspectionTransfer(replacement, name, snapshot) end
        end
    end
    return matches
end

local function BindInspectionIdentity(attempt, guid, fromInspection)
    if guid == false then return false end
    if not attempt then return true end
    if attempt.identityChanged then return false end
    local previous = attempt.guid or attempt.inspectedGUID
    if not guid then return not previous or (not fromInspection and not attempt.guid) end
    if previous and guid ~= previous then
        attempt.identityChanged = true
        return false
    end
    if fromInspection then attempt.inspectedGUID = guid else attempt.guid = guid end
    return true
end

local function DrawComparison()
    if not details:IsShown() then return end
    if liveComparison then
        local result = liveComparison
        DrawEquipped(equippedTooltip:SelectItem(result.snapshot), inspectionMessages[result.state], result.state)
        PlaceComparison()
        return
    end
    if not detailEntry then return end
    if not HasRoll(detailEntry) then
        details:Hide()
        return
    end
    local _, _, displayedPlayer, displayedClass = ResultFor(detailEntry, details.participant)
    if displayedPlayer ~= selectedPlayer or displayedClass ~= selectedClass then
        details:Hide()
        return
    end
    local snapshot
    local status = Label("No player to compare", "Нет игрока для сравнения")
    if selectedPlayer then
        local unique, class = ComparisonParticipant(detailEntry, selectedPlayer)
        local expectedGUID = capture:GetParticipantGUID(detailEntry, selectedPlayer)
        local identityChanged = not BindInspectionIdentity(inspectionAttempt, expectedGUID)
        if not identityChanged and unique and class == selectedClass then
            local inspectedGUID
            snapshot, inspectedGUID = SavedInspection(detailEntry, selectedPlayer, class, expectedGUID)
            if details.participant and snapshot and not snapshot.atDrop then snapshot = nil end
            if snapshot and not BindInspectionIdentity(inspectionAttempt, inspectedGUID, true) then
                snapshot, identityChanged = nil, true
            end
        end
        status = inspectionMessages[inspectionState]
        if inspectionState == "itemPending" and not pendingItems[detailEntry.link]
            and not (inspectionAttempt and inspectionAttempt.waitingForCapacity) then
            status = Label("Item data unavailable", "Данные предмета недоступны")
        end
        if identityChanged then
            inspectionState, status = "unavailable", inspectionMessages.unavailable
        elseif not unique or class ~= selectedClass then
            status = inspectionMessages[class == "ambiguous" and "ambiguous" or "unavailable"]
        end
    end
    if type(detailPriceRetry) == "table" and detailPriceRetry.loaded then
        -- Vendor and auction prices need no access to the shared tooltip.
        droppedTooltip.shownLink = nil
        detailPriceRetry = not detailDisenchant and "tooltip" or nil
    end
    if detailPriceRetry == "tooltip" and not GameTooltip:IsShown() then
        detailPriceRetry = nil
        detailDisenchant = ReadMastercraftDisenchant(details, detailEntry.link)
        ReleaseTooltip(details)
    end
    -- Use the same slot for both cards. The footer is part of the tooltip cache key.
    local equipped = equippedTooltip:SelectItem(snapshot)
    local changes = ns.Gear.StatChanges(detailEntry.link, equipped)
    local vendorPending = ShowComparisonTooltip(droppedTooltip, detailEntry.link, changes, detailDisenchant)
    -- Check once per click, even when a saved inspection made the right card
    -- ready before the drop's item metadata loaded. Zero is a valid price.
    if detailPriceRetry == "initial" or detailPriceRetry == "unpriced" then
        if vendorPending or (detailPriceRetry == "unpriced" and (inspectionState == "itemPending"
            or droppedTooltip.requestedLink or pendingItems[detailEntry.link])) then
            RequestPrices(detailEntry.link)
        else
            detailPriceRetry = nil
        end
    end
    DrawEquipped(equipped, status, inspectionState, true)
    PlaceComparison()
end

GameTooltip:HookScript("OnHide", function()
    if detailPriceRetry == "tooltip" then queueRefresh(nil, nil, true) end
end)

equippedTooltip:SetScript("OnMouseUp", function(self, button)
    if button ~= "LeftButton" then return end
    local press = display.TakeLeftPress(self, button)
    local target = press and not press.cancelled and press.target
    if not self.canSwitchSlot or not target or target.snapshot ~= self.snapshot or target.slot ~= self.slot
        or target.comparison ~= (liveComparison or detailEntry) then return end
    self.slot = 3 - self.slot
    DrawComparison()
end)
display.TrackLeftPress(equippedTooltip, function(self)
    if self.canSwitchSlot then
        return {snapshot = self.snapshot, slot = self.slot, comparison = liveComparison or detailEntry}
    end
end)

local function ComparePlayer(name, class, attempt)
    if not detailEntry or not name then return end
    local entry = detailEntry
    local expectedGUID = capture:GetParticipantGUID(entry, name)
    attempt = attempt or {expires = GetTime() + 6}
    inspectionAttempt = attempt
    selectedPlayer, selectedClass = name, class
    local unique, currentClass = ComparisonParticipant(entry, name)
    local saved = SavedInspection(entry, name, class, expectedGUID)
    if not BindInspectionIdentity(attempt, expectedGUID) then
        inspectionState = "unavailable"
    elseif not unique or currentClass ~= class then
        inspectionState = currentClass == "ambiguous" and "ambiguous" or "unavailable"
    elseif saved and saved.atDrop then
        inspectionState = "ready"
    else
        local slot, pending = ns.HasInspectSlot(entry.link)
        if pending then
            if not details.participant and not expectedGUID and attempt.inspectedGUID == nil then
                attempt.inspectedGUID = ns.InspectMemberGUID(name, class)
            end
            inspectionState = "itemPending"
            local _, full = RequestItemData(entry.link)
            attempt.waitingForCapacity = full
            DrawComparison()
            return
        elseif details.participant then
            -- A past vote can wait for item data, but must never trigger a new inspection.
            inspectionState = slot and "notRecorded" or "unsupported"
            DrawComparison()
            return
        end
        inspectionState = nil
        local requestState, memberGUID = inspector:Request(entry.link, name, class, function(status, snapshot, inspectedGUID)
            local active = inspectionAttempt == attempt
            local currentName = InspectionName(entry, name, class, inspectedGUID or expectedGUID)
            if not BindInspectionIdentity(attempt, capture:GetParticipantGUID(entry, currentName))
                or (snapshot and not BindInspectionIdentity(attempt, inspectedGUID, true)) then
                if active then
                    inspectionState = "unavailable"
                    DrawComparison()
                end
                return
            end
            local matches = SaveInspection(entry, currentName, class, expectedGUID, snapshot, inspectedGUID)
            if active then
                if matches then selectedPlayer = currentName end
                inspectionState = matches and status or "unavailable"
                DrawComparison()
            end
        end, expectedGUID or attempt.inspectedGUID)
        if not requestState then return end
        if memberGUID then attempt.inspectedGUID = memberGUID end
        inspectionState = requestState
        if requestState == "busy" and GetTime() + 0.5 <= attempt.expires then
            C_Timer.After(0.5, function()
                if inspectionAttempt ~= attempt or GetTime() > attempt.expires then return end
                DrawComparison()
                if inspectionAttempt == attempt then ComparePlayer(selectedPlayer, selectedClass, attempt) end
            end)
        end
    end
    DrawComparison()
end

toggleDetails = function(entry, fromMain, owner, target)
    local _, _, name, class = ResultFor(entry, owner.participant)
    if owner.participant and not name then return end
    if target and (name ~= target.player or class ~= target.class
        or (name and capture:GetParticipantGUID(entry, name)) ~= target.guid
        or ns.InspectMemberGUID(name, class, target.guid) ~= target.memberGUID) then return end
    local anchor = fromMain and main or hist
    if details:IsShown() and detailEntry == entry and detailAnchor == anchor and selectedPlayer == name then
        details:Hide()
    else
        if liveComparison then details:Hide() end
        details.participant = owner.participant
        detailAnchor = anchor
        detailEntry, selectedPlayer, selectedClass, inspectionState = entry, nil, nil, nil
        droppedTooltip.shownLink = nil
        inspectionAttempt = nil
        local priceState
        detailDisenchant, priceState = ReadMastercraftDisenchant(owner, entry.link)
        if priceState == "uncached" then
            RequestPrices(entry.link)
        else
            detailPriceRetry = priceState or "initial"
        end
        ReleaseTooltip(owner)
        details:Show()
        if hoverRow then ReleaseTooltip(hoverRow) end
        if name then ComparePlayer(name, class) else DrawComparison() end
    end
end

local function LiveComparisonCard(comparison)
    local card = ns.LiveView:FindCard(comparison.id, comparison.link)
    if not card or not card.entry.canInspect or card.entry.demo ~= comparison.demo
        or card.entry.generation ~= comparison.generation then return end
    local entry = card.entry
    if entry.allPassed then return end
    local matches = 0
    for _, player in ipairs(entry.winner and {entry.winner} or entry.players) do
        if player.name == comparison.name and (not comparison.guid or player.guid == comparison.guid) then
            if player.class ~= comparison.class or player.guid ~= comparison.guid then return end
            matches = matches + 1
        end
    end
    if matches == 1 then return card end
end

local function InspectLivePlayer(comparison, player, retryUntil)
    if liveComparison ~= comparison then return end
    if not LiveComparisonCard(comparison) then details:Hide() return end
    if player.guid == false then
        comparison.state = "unavailable"
        DrawComparison()
        return
    end
    if GetTime() > retryUntil then
        comparison.state = "busy"
        DrawComparison()
        return
    end
    local state, memberGUID = inspector:Request(comparison.link, player.name, player.class, function(result, snapshot)
        if liveComparison ~= comparison then return end
        if not LiveComparisonCard(comparison) then details:Hide() return end
        comparison.state, comparison.snapshot = result, snapshot
        DrawComparison()
    end, player.guid or comparison.memberGUID)
    if not state then return end
    if memberGUID then comparison.memberGUID = memberGUID end
    if state == "busy" and GetTime() + 0.5 <= retryUntil then
        comparison.state = "loading"
        C_Timer.After(0.5, function() InspectLivePlayer(comparison, player, retryUntil) end)
    else
        comparison.state = state
    end
    DrawComparison()
end

ns.LiveView.OnPlayerClick = function(card, entry, player, owner)
    if not entry.canInspect then return end
    local previous = liveComparison
    details:Hide()
    if previous and previous.id == entry.id and previous.link == entry.link
        and previous.demo == entry.demo and previous.generation == entry.generation
        and previous.name == player.name and previous.guid == player.guid and previous.class == player.class then return end

    local panel = owner.livePanel
    local comparison = { id = entry.id, link = entry.link, generation = entry.generation, demo = entry.demo,
        name = player.name, guid = player.guid, class = player.class,
        card = card, roster = panel ~= card and panel or nil }
    liveComparison = comparison
    detailAnchor = ns.LiveView:EquippedAnchor(card, comparison.roster)
    details:Show()
    if entry.demo then
        if player.demoEquipped then
            comparison.snapshot = { links = { player.demoEquipped } }
            comparison.state = "ready"
        else
            comparison.snapshot = { empty = { true }, count = 1 }
            comparison.state = "ready"
        end
    else
        if not player.guid then
            local count = 0
            for _, candidate in ipairs(entry.players) do
                if candidate.name == player.name then count = count + 1 end
            end
            if count > 1 then
                comparison.state = "ambiguous"
                DrawComparison()
                return
            end
        end
        InspectLivePlayer(comparison, player, GetTime() + 7)
        return
    end
    DrawComparison()
end

details:SetScript("OnEvent", function(self, _, button)
    if button ~= "LeftButton" and button ~= "RightButton" and button ~= "MiddleButton" then return end
    local rollClick = button == "LeftButton" and not IsShiftKeyDown()
    local keepOpen = display.MouseFocusMatches(function(focus)
        if focus == self then return true end
        if not rollClick then return false end
        -- Roll rows handle switching or closing on mouse-up.
        local parent = focus:GetParent()
        if (parent == main or parent == content) and focus.entry then return true end
        return focus.livePlayer and focus.liveCard and focus.liveCard.entry and focus.liveCard.entry.canInspect
    end)
    if not keepOpen then self:Hide() end
end)

HideAttachedDetails = function(anchor)
    if detailAnchor == anchor then details:Hide() end
end
main:SetScript("OnHide", function(self)
    self.options:Hide()
    hist:Hide()
    HideAttachedDetails(self)
end)
hist:SetScript("OnShow", function(self)
    historyGrip:SetShown(not db.lockList)
    histBtn.RefreshLabel()
    self:RegisterEvent("GLOBAL_MOUSE_DOWN")
    histBtn.active = true
    PaintButton(histBtn)
    HideAttachedDetails(main)
    HideMainList()
end)
hist:SetScript("OnHide", function(self)
    if self:IsShown() then self:Hide() end
    self:UnregisterEvent("GLOBAL_MOUSE_DOWN")
    historyGrip:StopHeightDrag()
    HideAttachedDetails(self)
    if not self.totals and not self.searchTerms then
        self.savedDay, self.savedOffset = selectedDay, scroll:GetVerticalScroll()
    end
    self.totals = nil
    histBtn.RefreshLabel()
    self.closeSearch()
    self.expandedVisit = nil
    histBtn.active = nil
    PaintButton(histBtn)
    main:LeaveAuxiliary()
    grip:SetShown(not db.lockList)
    if main:IsShown() then UpdateVisibility() end
end)
hist:SetScript("OnEvent", function(self)
    DismissOutside(self, function(focus) return detailAnchor == self and focus == details end)
end)

refresh = function(key, presentationOnly)
    -- Give a pinned tooltip first use of a freed request slot before redrawing the history rows.
    if comparisonNeedsItem() then
        if inspectionAttempt and inspectionAttempt.waitingForCapacity then
            local _, full = RequestItemData(detailEntry.link)
            inspectionAttempt.waitingForCapacity = full
        end
        if detailPriceRetry == "uncached" then RequestPrices(detailEntry.link) end
        if droppedTooltip.waitingForCapacity then RequestItemData(droppedTooltip.requestedLink) end
        if equippedTooltip.waitingForCapacity then RequestItemData(equippedTooltip.requestedLink) end
    end
    if liveItemRequestStarved then RenderLiveRolls() end
    ns.LiveView:RefreshStats()
    pendingItems:RetryWarnings()
    DrawMain()
    if hist:IsShown() then
        local changedDay = EnsureSelected()
        if key and not changedDay then
            if hist.totals or hist.searchTerms or key == selectedDay or hist.expandedVisit then BuildEntries(false, true) end
            UpdateDayCount(key)
        else
            BuildDayList()
            BuildEntries(presentationOnly and not changedDay, not changedDay)
        end
        FitHistory()
    end
    if hoverRow then
        if hoverRow:IsVisible() and hoverRow.entry and GameTooltip:IsOwned(hoverRow) then
            ShowTooltip(hoverRow, hoverRow.entry)
        else
            ReleaseTooltip(hoverRow)
            hoverRow = nil
        end
    end
    DrawComparison()
    if inspectionState == "itemPending" and detailEntry then
        local _, pending = ns.HasInspectSlot(detailEntry.link)
        if not pending then
            droppedTooltip.shownLink = nil
            if inspectionAttempt then inspectionAttempt.expires = GetTime() + 6 end
            ComparePlayer(selectedPlayer, selectedClass, inspectionAttempt)
        end
    end
end

do
    local refreshQueued, dirtyDay, dirtyLive, dirtyHistory
    queueRefresh = function(key, withLive, presentationOnly)
        dirtyLive = dirtyLive or withLive
        dirtyHistory = dirtyHistory or not presentationOnly
        if refreshQueued then
            if dirtyDay ~= key then dirtyDay = nil end
            return
        end
        dirtyDay, refreshQueued = key, true
        C_Timer.After(0, function()
            local day, live, historyChanged = dirtyDay, dirtyLive, dirtyHistory
            dirtyDay, dirtyLive, dirtyHistory, refreshQueued = nil, nil, nil, false
            -- A metadata recheck can coincide with expiry of an entire batch.
            -- Repaint the visible rows without restarting exhausted loads.
            pendingItems.metadataOnly = not historyChanged
            refresh(day, not historyChanged)
            if live and RenderLiveRolls then RenderLiveRolls() end
            pendingItems.metadataOnly = nil
        end)
    end
end

-- Visibilidad ---------------------------------------------------------------
local lastGrouped
local function SoloHidden()
    return db.windowMode == "group" and not lastGrouped
end

UpdateVisibility = function()
    local grouped = ns.CleanValue(ns.ReadAPI(IsInGroup), "boolean")
    if grouped ~= nil then lastGrouped = grouped end
    local wasShown = main:IsShown()
    main:SetShown(main.options:IsShown() or hist:IsShown()
        or (not db.hidden and db.windowMode ~= "active" and not SoloHidden()))
    if not wasShown and main:IsShown() then DrawMain() end
end

function main:ShowsLiveRolls()
    return db.windowMode == "active" or db.liveRolls ~= false
end

local liveDemo
local function LiveItemHasSlot(link, waiting)
    local hasSlot, pending = ns.HasInspectSlot(link)
    if pending and (not pendingItems.metadataOnly or pendingItems[link] or (waiting and waiting[link])) then
        local request, atCapacity = RequestItemData(link)
        pendingItems:WatchMetadata(link, request, "retrySlot", true)
        if atCapacity then
            liveItemRequestStarved = liveItemRequestStarved or {}
            liveItemRequestStarved[link] = true
        end
    end
    return hasSlot
end

local function RefreshLiveComparisonAnchor()
    if not liveComparison then return end
    local card = LiveComparisonCard(liveComparison)
    if not card then details:Hide() return end
    liveComparison.card = card
    detailAnchor = ns.LiveView:EquippedAnchor(card, liveComparison.roster)
    QueueComparisonPlacement()
end
ns.LiveView.OnPlacementChanged = RefreshLiveComparisonAnchor
ns.LiveView.KeepRosterOpen = function(roster, focus)
    return liveComparison and liveComparison.roster == roster and focus == equippedTooltip
end

RenderLiveRolls = function()
    local waiting = liveItemRequestStarved
    liveItemRequestStarved = nil
    ns.LiveView.highlightNeed = db.highlightNeed == true
    local rolls = ns.LiveSource:GetRolls()
    if #rolls > 0 then liveDemo = nil end
    if db.windowMode == "active" then
        local pending = {}
        for _, roll in ipairs(rolls) do
            if not roll.finished then pending[#pending + 1] = roll end
        end
        rolls = pending
    end
    local warnings = {}
    local function warning(link, player)
        if not link or not player.class or (player.choice ~= "need" and player.choice ~= "offspec") then return end
        local byClass = warnings[link]
        if not byClass then
            byClass = {}
            warnings[link] = byClass
        end
        local byLevel = byClass[player.class]
        if not byLevel then
            byLevel = {}
            byClass[player.class] = byLevel
        end
        local level = player.level or 0
        if byLevel[level] == nil then
            byLevel[level] = ClassifyGear(link, player.class, "need", player.level) or false
        end
        return byLevel[level] or nil
    end
    if liveDemo then
        local demo = liveDemo
        ns.LiveView:Render(ns.BuildLiveRolls(ns.LiveRollDemo(demo.raid, demo.step), warning), demo.raid, true)
    elseif main:ShowsLiveRolls() and #rolls > 0 then
        local raid = IsInRaid()
        local function hasSlot(link) return LiveItemHasSlot(link, waiting) end
        ns.LiveView:Render(ns.BuildLiveRolls(rolls, warning, hasSlot), not isSecret(raid) and raid == true, false)
    else
        ns.LiveView:Hide()
    end
    RefreshLiveComparisonAnchor()
end

local function AdvanceLiveDemo(demo)
    if liveDemo ~= demo then return end
    RenderLiveRolls()
    if liveDemo == demo and demo.step < (demo.raid and 34 or 4) then
        C_Timer.After(0.65, function()
            demo.step = demo.step + (demo.raid and 2 or 1)
            AdvanceLiveDemo(demo)
        end)
    end
end

local function ToggleOptions()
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
    if not db then return end
    for _, controls in ipairs(self.displayControls) do
        for mode, button in pairs(controls.modes) do button:SetChecked(mode == db.windowMode) end
        controls.minimap:SetChecked(db.showMinimapButton == true)
        controls.alert:SetChecked(db.highlightNeed == true)
        if self:ShowsLiveRolls() then controls.alert:Enable() else controls.alert:Disable() end
        if controls.live then
            controls.live:SetChecked(self:ShowsLiveRolls())
            if db.windowMode == "active" then controls.live:Disable() else controls.live:Enable() end
        end
    end
end

function main:SetWindowMode(mode)
    if not db then return end
    local previous, wasLive = db.windowMode, self:ShowsLiveRolls()
    db.windowMode, db.hidden = mode, false
    local live = self:ShowsLiveRolls()
    if live ~= wasLive then
        liveDemo = nil
        ns.LiveSource:SetEnabled(live)
    end
    if worldReady and mode ~= previous then RenderLiveRolls() end
    self:RefreshDisplayControls()
    UpdateVisibility()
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
        if not db then return end
        db.showMinimapButton = not not button:GetChecked()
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
    alert:SetScript("OnLeave", ReleaseTooltip)
    alert:SetScript("OnHide", ReleaseTooltip)
    alert:SetScript("OnClick", function(button)
        if not db or not self:ShowsLiveRolls() then return end
        db.highlightNeed = button:GetChecked() == true
        self:RefreshDisplayControls()
        if worldReady then RenderLiveRolls() end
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
        font:SetPoint("TOPRIGHT", parent, "TOPRIGHT", -6, -106)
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
        {name = "Midnight", listBackground = 9, listBorder = 1, listOpacity = 96, listEdge = 10},
        {name = "Minimal", listBackground = 9, listBorder = 0, listOpacity = 62, listEdge = 9},
        {name = "Blizzard", listBackground = 11, listBorder = 2, listOpacity = 98, listEdge = 13},
    }
    local function applyPreset(p)
        db.listBackground, db.listEdge = p.listBackground, p.listEdge
        db.listOpacity, db.listBorder = p.listOpacity, p.listBorder
    end
    local borders = { [0] = {"None", "Нет"}, {"Thin", "Тонкая"}, {"Thick", "Толстая"} }

    local function paint(panel, auxiliary, hovered)
        local bg = palette[not auxiliary and db.listBackground] or palette[1]
        local edge = palette[not auxiliary and db.listEdge] or palette[1]
        local size = not auxiliary and db.listBorder or 1
        display.SetPanelBorder(panel, size == 2 and 2 or 1)
        local opacity = hovered and math.max(96, db.listOpacity) or db.listOpacity
        panel:SetBackdropColor(bg[1], bg[2], bg[3], auxiliary and 0.7 or opacity / 100)
        panel:SetBackdropBorderColor(edge[1], edge[2], edge[3], size == 0 and 0 or 1)
    end

    function main:ApplyListStyle()
        if db then paint(self, self.auxWidth ~= nil, db.hoverShade and not self.auxWidth and self.lastHover) end
    end

    function main:InitListStyle()
        for _, key in ipairs({"freshGroup", "autoHeader", "lockList", "hoverShade", "winSound"}) do
            db[key] = db[key] == true
        end
        db.tintItems = db.tintItems ~= false
        if not palette[db.listBackground] and not palette[db.listEdge]
            and not borders[db.listBorder] and not finite(db.listOpacity) then applyPreset(presets[1]) end
        if not borders[db.listBorder] then db.listBorder = 1 end
        if not palette[db.listBackground] then db.listBackground = 1 end
        if not palette[db.listEdge] then db.listEdge = 1 end
        db.listOpacity = finite(db.listOpacity) and math.max(0, math.min(100, math.floor(db.listOpacity))) or 70
        self:ApplyListStyle()
    end

    function main:CreateListSettings(opts, general)
        local settings = CreateFrame("Frame", nil, opts)
        settings:SetAllPoints()
        settings:Hide()
        local controls = CreateFrame("Frame", nil, settings)
        controls:SetAllPoints()
        local page = CreateFrame("Frame", nil, settings)
        page:SetAllPoints()
        page:Hide()
        local back = TextButton(function()
            return settings:IsShown() and Label("Back", "Назад") or Label("List settings", "Вид списка")
        end, opts, "LootRollsPlusListSettings")
        back:SetPoint("TOPLEFT", main, "TOPLEFT", 4, -3)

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
                db[key] = self:GetChecked() == true
                if key == "lockList" then grip:SetShown(not db.lockList) end
            end)
            return button
        end
        local fresh = check("FreshGroup", "freshGroup", "Start fresh with each group", "Новый список для каждой группы", 0)
        check("CompactItems", "compactItems", "Hide item names", "Скрывать названия предметов", -20)
        check("AutoHeader", "autoHeader", "Header on hover", "Шапка при наведении", -40)
        check("HoverShade", "hoverShade", "Darken on hover", "Затемнять при наведении", -60)
        check("TintItems", "tintItems", "Quality color", "Цвет качества", -60)
        check("LockList", "lockList", "Lock window", "Закрепить окно", -40)
        check("WinSound", "winSound", "Win sound", "Звук победы", -80)
        local listen = TextButton(function() return Label("Listen", "Послушать") end, controls, "LootRollsPlusListen")
        listen:SetPoint("TOPLEFT", checks.tintItems, "BOTTOMLEFT", 3, -2)
        listen:SetScript("OnClick", function() main:PlayWinSound() end)
        local style = TextButton(function() return Label("Style", "Оформление") end, controls, "LootRollsPlusListStyle")
        style:SetPoint("TOPLEFT", 8, -104)
        style:SetScript("OnClick", function()
            controls:Hide()
            page:Show()
            page:Refresh()
        end)
        local size = TextButton(function() return Label("Reset size", "Сбросить размер") end, controls, "LootRollsPlusResetSize")
        size:SetPoint("TOPRIGHT", -12, -104)
        size:SetScript("OnClick", function()
            db.windowWidth, db.compactWidth, db.windowHeight = nil, nil, nil
            ApplyWindowHeight()
        end)
        fresh:SetScript("OnEnter", function(self)
            GameTooltip:SetOwner(self, "ANCHOR_TOP")
            GameTooltip:AddLine(Label("Previous rolls stay in History.", "Прошлые броски остаются в истории."))
            ns.Appearance.StyleTooltip(GameTooltip, 1)
            GameTooltip:Show()
        end)
        fresh:SetScript("OnLeave", ReleaseTooltip)
        fresh:SetScript("OnHide", ReleaseTooltip)

        local choices = {}
        for i, preset in ipairs(presets) do
            local button = TextButton(function() return preset.name end, page, "LootRollsPlusPreset" .. preset.name)
            button:SetScript("OnClick", function()
                applyPreset(preset)
                page:Refresh()
            end)
            choices[i] = button
        end
        local function label(en, ru, y)
            local text = ns.Appearance.Text(page, nil, "OVERLAY", "GameFontNormalSmall")
            text:SetPoint("LEFT", page, "TOPLEFT", 9, y)
            ns.Appearance.Bind(function() text:SetText(Label(en, ru)) end)
            return text
        end
        local backgroundLabel = label("Background", "Фон", -32)
        local opacityLabel = label("Opacity", "Непрозрачность", -52)
        local borderLabel = label("Border", "Рамка", -72)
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
                b:SetScript("OnClick", function()
                    db[key] = i
                    if key == "listEdge" and db.listBorder == 0 then db.listBorder = 1 end
                    page:Refresh()
                end)
            end
        end
        swatches("listBackground", -25)
        swatches("listEdge", -65)
        local border = TextButton(function() return Label(unpack(borders[db and db.listBorder or 1] or borders[1])) end,
            page, "LootRollsPlusBorder")
        border:SetPoint("RIGHT", page, "TOPRIGHT", -194, -72)
        border:SetScript("OnClick", function()
            db.listBorder = (db.listBorder + 1) % 3
            page:Refresh()
        end)
        local slider = CreateFrame("Slider", "LootRollsPlusOpacity", page)
        slider:SetOrientation("HORIZONTAL")
        slider:SetSize(135, 14)
        slider:SetPoint("TOPRIGHT", -11, -45)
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
        local preview = display.NewPanel(nil, page, 278, 19)
        preview:SetPoint("TOPLEFT", 8, -82)
        local rim = preview:CreateTexture(nil, "ARTWORK")
        rim:SetSize(15, 15)
        rim:SetPoint("LEFT", 5, 0)
        rim:SetColorTexture(0.64, 0.21, 0.93, 0.85)
        local icon = preview:CreateTexture(nil, "OVERLAY")
        icon:SetSize(13, 13)
        icon:SetPoint("LEFT", 6, 0)
        icon:SetTexture("Interface\\Icons\\INV_Sword_04")
        local sample = ns.Appearance.Text(preview, nil, "OVERLAY", "GameFontHighlightSmall")
        sample:SetPoint("LEFT", 24, 0)
        sample:SetText("|cffa335eeLoot Rolls Plus|r")
        local result = ns.Appearance.Text(preview, nil, "OVERLAY", "GameFontNormalSmall")
        result:SetPoint("RIGHT", -8, 0)
        sample:SetPoint("RIGHT", result, "LEFT", -5, 0)
        sample:SetJustifyH("LEFT")
        sample:SetWordWrap(false)
        ns.Appearance.Bind(function() result:SetText(RollText("need", 100) .. "    " .. Label("You", "Вы")) end)
        local function highlightPreset()
            for i, preset in ipairs(presets) do
                local button = choices[i]
                button.active = db.listBackground == preset.listBackground and db.listBorder == preset.listBorder
                    and db.listOpacity == preset.listOpacity and db.listEdge == preset.listEdge
                PaintButton(button)
            end
        end
        slider:SetScript("OnValueChanged", function(_, value)
            if db and finite(value) then
                db.listOpacity = math.floor(value + 0.5)
                percent:SetText(db.listOpacity .. "%")
                highlightPreset()
                paint(preview)
            end
        end)
        local reset = TextButton(function() return Label("Reset appearance", "Сбросить вид") end, page, "LootRollsPlusResetList")
        reset:SetPoint("TOPLEFT", 8, -104)
        reset:SetScript("OnClick", function()
            applyPreset(presets[1])
            db.tintItems, db.hoverShade = true, false
            page:Refresh()
        end)
        function page:Refresh()
            highlightPreset()
            rim:SetShown(db.tintItems)
            sample:SetShown(not db.compactItems)
            slider:SetValue(db.listOpacity)
            percent:SetText(db.listOpacity .. "%")
            border.RefreshLabel()
            for key, buttons in pairs(marks) do
                for i, rim in ipairs(buttons) do
                    rim:SetColorTexture(unpack(i == db[key] and display.ControlColors.gold or display.ControlColors.edge))
                end
            end
            paint(preview)
        end
        function opts:FitControls()
            local function measure(region, value)
                return math.ceil(display.MeasureText(region, value or region:GetText()) or display.LabelWidth(region))
            end
            local divider = math.max(174, 36 + math.max(measure(checks.autoHeader.caption),
                measure(checks.hoverShade.caption), measure(checks.winSound.caption)))
            for _, key in ipairs({"tintItems", "lockList"}) do
                local button = checks[key]
                button:ClearAllPoints()
                button:SetPoint("TOPLEFT", divider, key == "lockList" and -40 or -60)
            end
            local edge = 0
            for _, words in pairs(borders) do edge = math.max(edge, measure(border.text, Label(unpack(words)))) end
            self.language:SetWidth(math.max(84, measure(self.language.label)))
            self.fontField:SetWidth(math.max(84, measure(self.fontField.label)))
            local width = math.max(MAIN_WIDTH, self.generalWidth(), 137 + self.language:GetWidth() + self.fontField:GetWidth(),
                divider + 40 + math.max(measure(checks.tintItems.caption), measure(checks.lockList.caption), listen:GetWidth()),
                44 + math.max(measure(fresh.caption), measure(checks.compactItems.caption)),
                36 + measure(back.text, Label("List settings", "Вид списка")) + optBtn:GetWidth() + histBtn:GetWidth(),
                215 + measure(backgroundLabel), 174 + measure(opacityLabel) + measure(percent, "100%"),
                232 + measure(borderLabel) + edge, 36 + style:GetWidth() + size:GetWidth())
            preview:SetWidth(width - 27)
            local step = (width - 17) / 3
            for i, button in ipairs(choices) do
                button:ClearAllPoints()
                button:SetPoint("TOP", page, "TOPLEFT", 3 + step * (i - 0.5), -2)
                button:SetWidth(step - 6)
            end
            if main.auxWidth and width > main.auxWidth then KeepMainTopRight(width, true) end
            main:EnterAuxiliary(width, 164)
        end
        function opts:ShowListSettings(show)
            self.appearancePicker:Hide()
            general:SetShown(not show)
            page:Hide()
            controls:Show()
            settings:SetShown(show)
            if show then
                for key, button in pairs(checks) do button:SetChecked(db[key]) end
            end
            back.RefreshLabel()
        end
        back:SetScript("OnClick", function() opts:ShowListSettings(page:IsShown() or not settings:IsShown()) end)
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
        if db.windowMode == "active" then return end
        db.liveRolls = self:GetChecked() and true or false
        liveDemo = nil
        ns.LiveSource:SetEnabled(main:ShowsLiveRolls())
        main:RefreshDisplayControls()
        RenderLiveRolls()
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
        local position = PlayerListPosition()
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
            db.playerListPosition = self.position
            UpdatePositionOptions()
            if details:IsShown() then DrawComparison() end
        end)
        choice.button = button
        choice.caption = label
        previousPosition = label
    end

    local clearHistory = TextButton(function() return Label("Clear History...", "Очистить историю...") end,
        general, "LootRollsPlusClearHistory", true)
    clearHistory:SetPoint("TOPLEFT", 5, -106)
    clearHistory.text:ClearAllPoints()
    clearHistory.text:SetPoint("LEFT", 5, 0)
    clearHistory.text:SetPoint("RIGHT", -5, 0)
    clearHistory.text:SetWordWrap(false)
    ns.Appearance.Bind(function() clearHistory:SetWidth(math.min(108, clearHistory:GetWidth())) end)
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
        PaintButton(optBtn)
        HideMainList()
        grip:SetShown(not db.lockList)
        self:FitControls()
        self:ShowListSettings(false)
        main:RefreshDisplayControls()
        UpdatePositionOptions()
    end)

    opts:SetScript("OnHide", function(self)
        self.returnTo = nil
        self.savedSearch = nil
        -- A hidden parent can trigger OnHide without clearing the child's shown flag.
        if self:IsShown() then self:Hide() end
        self.appearancePicker:Hide()
        self:UnregisterEvent("GLOBAL_MOUSE_DOWN")
        optBtn.active = nil
        PaintButton(optBtn)
        main:LeaveAuxiliary()
        grip:SetShown(not db.lockList)
        if main:IsShown() then UpdateVisibility() end
    end)

    opts:SetScript("OnEvent", function(self) DismissOutside(self) end)
end
optBtn:SetScript("OnClick", ToggleOptions)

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
        elseif mouseButton == "RightButton" then ToggleOptions() end
    end)
    button:SetScript("OnEnter", function(self)
        GameTooltip:SetOwner(self, "ANCHOR_BOTTOMLEFT")
        GameTooltip:AddLine("Loot Rolls Plus")
        GameTooltip:AddLine(Label("Left-click to open History", "ЛКМ — открыть историю"), 1, 1, 1)
        GameTooltip:AddLine(Label("Right-click to open Options", "ПКМ — открыть настройки"), 1, 1, 1)
        ns.Appearance.StyleTooltip(GameTooltip, 1)
        GameTooltip:Show()
    end)
    button:SetScript("OnLeave", ReleaseTooltip)
    button:SetScript("OnHide", ReleaseTooltip)
    button:Hide()
end

function main:UpdateMinimapButton()
    if self.minimapButton then self.minimapButton:SetShown(db.showMinimapButton == true) end
end

local function RestoreRollWindow()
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
        if not db then return end
        CloseSettings()
        if not hist:IsShown() or hist.totals then hist.Toggle() end
    end)

    local restore = CreateFrame("Button", nil, page, "UIPanelButtonTemplate")
    restore:SetSize(180, 26)
    restore:SetPoint("TOPLEFT", historyButton, "BOTTOMLEFT", 0, -6)
    ns.Appearance.Track(restore:GetFontString())
    ns.Appearance.Bind(function() restore:SetText(Label("Show Roll Window", "Показать окно роллов")) end)
    restore:SetScript("OnClick", function()
        if not db then return end
        RestoreRollWindow()
        CloseSettings()
    end)

    local listButton = CreateFrame("Button", "LootRollsPlusOpenListSettings", page, "UIPanelButtonTemplate")
    listButton:SetSize(180, 26)
    listButton:SetPoint("TOPLEFT", restore, "BOTTOMLEFT", 0, -6)
    ns.Appearance.Track(listButton:GetFontString())
    ns.Appearance.Bind(function() listButton:SetText(Label("List settings", "Вид списка")) end)
    listButton:SetScript("OnClick", function()
        if not db then return end
        CloseSettings()
        if not main.options:IsShown() then ToggleOptions() end
        main.options:ShowListSettings(true)
    end)
    main:CreateAppearanceControls(page, listButton, false)
    page:SetScript("OnShow", function() main:RefreshDisplayControls() end)
    page:SetScript("OnHide", function(self) self.appearancePicker:Hide() end)
    Settings.RegisterAddOnCategory(Settings.RegisterCanvasLayoutCategory(page, "Loot Rolls Plus"))
end

---------------------------------------------------------------------------
-- Eventos
---------------------------------------------------------------------------
local pendingVisitStart
local function UpdateVisit(isReload, startedAt)
    local ok, name, instanceType, _, _, _, _, _, instanceID = pcall(GetInstanceInfo)
    instanceType = ok and ns.CleanValue(instanceType, "string")
    pendingVisitStart = nil
    if instanceType == "party" or instanceType == "raid" then
        if visits:Update(instanceID, name, startedAt or time(), isReload) then return end
    else
        visits:Update(nil, nil, time(), isReload)
        if instanceType and instanceType ~= "" then return end
    end
    -- Retry only when a new drop arrives. Never reuse the previous zone in the meantime.
    pendingVisitStart = startedAt or time()
end

local function TryImport()
    if not db then return end
    local imported = ns.History.Import(charDB, LootRollsInspectorCharDB, DayKey)
    if imported then
        RebuildDayKeys()
        PruneDays()
    end
    local playerClass = PlayerClass()
    local fullName, playerName = ns.GetLootPlayerNames("player")
    local recovered = ns.History.RecoverClasses(days, DungeonQuestAtlasCharDB,
        ns.GetItemLinkIdentity, RAID_CLASS_COLORS, playerName, playerClass, fullName)
    if imported or recovered > 0 then refresh() end
end

do
    local jobs, seen, timer = {}, setmetatable({}, { __mode = "k" }), nil
    local function IsStillEligible(job, name)
        local entry = job.entry
        local current = seen[entry] and seen[entry][job.name]
        if not current or (current.requireGUID and not capture:GetParticipantGUID(entry, name)) then return false end
        if entry.done and entry.winner == name then return true end
        if job.phase == "need" then
            for _, roll in ipairs(entry.rolls) do
                if roll.name == name and roll.type == "need" then return true end
            end
        end
        return false
    end
    local function ForgetJob(job)
        local current = seen[job.entry] and seen[job.entry][job.name]
        if current and current[job.phase] == job.token then current[job.phase] = nil end
    end
    local function Requeue(job)
        if job.phase == "need" then
            jobs[#jobs + 1] = job
            return
        end
        -- Allow one Need between winner attempts without spending the whole
        -- inspection window waiting behind a raid. Keep other winners in order.
        local position, lastNeed = 1, nil
        for index, queued in ipairs(jobs) do
            if queued.phase == "need" then
                if not lastNeed then position = index + 1 end
                lastNeed = index
            else
                position = index + 1
            end
        end
        -- An asynchronous response can arrive after new requests filled the queue.
        if #jobs >= 40 then
            if not lastNeed then return end
            ForgetJob(table.remove(jobs, lastNeed))
            if lastNeed < position then position = position - 1 end
        end
        table.insert(jobs, position, job)
    end
    local function Schedule()
        if timer or #jobs == 0 then return end
        local token = {}
        timer = token
        C_Timer.After(0.5, function()
            if timer ~= token then return end
            timer = nil
            local job = table.remove(jobs, 1)
            local entry, name, class = job.entry, job.name, job.class
            local unique, currentClass = ComparisonParticipant(entry, name)
            local saved = SavedInspection(entry, name, class, job.guid)
            if not IsStillEligible(job, name) or not unique or currentClass ~= class
                or capture:GetParticipantGUID(entry, name) ~= job.guid then
                ForgetJob(job)
            elseif worldReady and not entry.closed and GetTime() < job.expires and HasRoll(entry)
                and not CompleteDropInspection(saved) then
                local hasSlot, pending = ns.HasInspectSlot(entry.link)
                if pending then
                    RequestItemData(entry.link)
                    Requeue(job)
                elseif hasSlot then
                    local function RetryWinner(incomplete)
                        local current = seen[entry] and seen[entry][name]
                        if worldReady and entry.done and entry.winner == name
                            and current and current.winner == job.token
                            and (not incomplete or not job.retriedIncomplete)
                            and GetTime() < job.expires then
                            if incomplete then job.retriedIncomplete = true end
                            Requeue(job)
                            Schedule()
                        end
                    end
                    local status = inspector:Request(entry.link, name, class, function(result, snapshot, guid)
                        -- A later loot-history update can correct a vote or replace the winner.
                        local currentName = InspectionName(entry, name, class, guid or job.guid)
                        if not IsStillEligible(job, currentName) then
                            ForgetJob(job)
                            return
                        end
                        local matches = snapshot and SaveInspection(entry, currentName, class, job.guid, snapshot, guid, true)
                        if snapshot and not matches then ForgetJob(job) end
                        if matches and detailEntry == entry then DrawComparison() end
                        if result == "unavailable" or result == "timeout" or result == "noData"
                            or (matches and not CompleteDropInspection(snapshot)) then
                            RetryWinner(result ~= "unavailable")
                        end
                    end, job.memberGUID)
                    if status == "busy" or status == "combat" or status == "inspectOpen" then
                        -- Local equipment reads can still run while remote inspection is blocked.
                        Requeue(job)
                    elseif status == "unavailable" or (status == "absent" and job.memberGUID) then
                        RetryWinner()
                    end
                end
            end
            Schedule()
        end)
    end

    QueueDropInspections = function(entry)
        if entry.legacy or entry.ambiguous or entry.stale or entry.closed or time() - entry.t > 180 then return end
        local tried = seen[entry] or {}
        seen[entry] = tried
        -- A late reply for an earlier name-only request must not be accepted
        -- if a subsequent binding appeared and then went missing again.
        for name, previous in pairs(tried) do
            if not previous.requireGUID and capture:GetParticipantGUID(entry, name, "invalidate") then
                previous.requireGUID = true
            end
        end
        local function Add(name, class, phase)
            if not name or not class then return end
            local guid = capture:GetParticipantGUID(entry, name)
            local unique, currentClass = ComparisonParticipant(entry, name)
            local saved = SavedInspection(entry, name, class, guid)
            if not unique or currentClass ~= class or guid == false
                or (saved and saved.atDrop and (phase ~= "winner" or CompleteDropInspection(saved))) then return end
            local previous = tried[name]
            if not guid and previous and previous.requireGUID then return end
            if previous and (previous.class ~= class or (previous.guid and guid and previous.guid ~= guid)) then
                -- Remove contradicted requests. A missing GUID alone is not a correction.
                for index = #jobs, 1, -1 do
                    local job = jobs[index]
                    if job.entry == entry and job.name == name then table.remove(jobs, index) end
                end
                previous = nil
            end
            if not previous or previous.guid ~= guid then
                previous = {guid = guid, class = class, requireGUID = guid ~= nil}
                tried[name] = previous
            end
            if previous[phase] then return end
            if phase == "winner" then
                local queuedNeed, lastNeed
                for index, job in ipairs(jobs) do
                    if job.phase == "need" then
                        lastNeed = index
                        if job.entry == entry and job.name == name and job.guid == guid then queuedNeed = index end
                    end
                end
                local replaceIndex = queuedNeed or (#jobs >= 40 and lastNeed)
                if replaceIndex then ForgetJob(table.remove(jobs, replaceIndex)) end
            end
            if #jobs >= 40 then return end
            -- Keep the same group member across Need and winner jobs even
            -- when loot history only provided a name.
            if previous.memberGUID == nil then
                previous.memberGUID = ns.InspectMemberGUID(name, class, guid)
            end
            local job = { entry = entry, name = name, class = class, guid = guid, phase = phase, memberGUID = previous.memberGUID,
                expires = GetTime() + 20, token = {} }
            previous[phase] = job.token
            if phase == "winner" then table.insert(jobs, 1, job) else jobs[#jobs + 1] = job end
        end
        if entry.done then
            Add(entry.winner, entry.winnerClass, "winner")
        else
            for _, roll in ipairs(entry.rolls) do
                if roll.type == "need" then Add(roll.name, roll.class, "need") end
            end
        end
        Schedule()
    end

    ResetDropInspections = function()
        wipe(jobs)
        wipe(seen)
        timer = nil
    end
end

local TransferConfirmedInspections
do
    local pendingInspectionTransfers = setmetatable({}, {__mode = "k"})

    local function PreferDropInspection(existing, snapshot)
        if not existing or not existing.atDrop then return snapshot end
        local oldObservation, newObservation = inspectionObservations[existing], inspectionObservations[snapshot]
        local earlier, later = existing, snapshot
        -- Saved timestamps resolve to whole seconds. Break ties only for observations from this session.
        if existing.at and snapshot.at and (snapshot.at < existing.at
            or (snapshot.at == existing.at and oldObservation and newObservation and newObservation.order < oldObservation.order)) then
            earlier, later = snapshot, existing
        end
        if earlier.guid == later.guid and earlier.class == later.class and CompletesDropInspection(earlier, later) then
            return later
        end
        return earlier
    end

    TransferConfirmedInspections = function(entry)
        local candidates = pendingInspectionTransfers[entry]
        if not candidates then return end
        for original, snapshot in pairs(candidates) do
            local name = InspectionName(entry, original, snapshot.class, snapshot.guid)
            local guid = capture:GetParticipantGUID(entry, name)
            if type(guid) == "string" then
                local unique, class = ComparisonParticipant(entry, name)
                if guid == snapshot.guid and unique and class == snapshot.class then
                    local existing = SavedInspection(entry, name, class, guid)
                    local preferred = PreferDropInspection(existing, snapshot)
                    if preferred ~= existing then
                        entry.inspections = entry.inspections or {}
                        entry.inspections[name] = preferred
                    end
                end
                if guid ~= snapshot.guid or (unique and class) then candidates[original] = nil end
            end
        end
        if not next(candidates) then pendingInspectionTransfers[entry] = nil end
    end

    StageInspectionTransfer = function(entry, name, snapshot)
        if not snapshot.atDrop or not snapshot.guid then return end
        local pending = pendingInspectionTransfers[entry]
        local candidates = pending or {}
        candidates[name] = PreferDropInspection(candidates[name], snapshot)
        pendingInspectionTransfers[entry] = candidates
        TransferConfirmedInspections(entry)
        if not pending and pendingInspectionTransfers[entry] then
            C_Timer.After(180, function()
                if pendingInspectionTransfers[entry] == candidates then pendingInspectionTransfers[entry] = nil end
            end)
        end
    end
end

local function RecordDrop(entry, isNew, skipInspection)
    local key = DayKey(entry.t)
    local newDay
    if isNew then
        if pendingVisitStart then UpdateVisit(false, pendingVisitStart) end
        local visit = visits:Get()
        if visit and entry.t >= visit.startedAt then entry.visit = visit end
        newDay = type(days[key]) ~= "table"
        local list = EnsureDay(key)
        if days[key] ~= list then return end
        local index = #list + 1
        while index > 1 and list[index - 1].t > entry.t do
            list[index] = list[index - 1]
            index = index - 1
        end
        list[index] = entry
        ns.groups:Add(entry)
    end
    if db.winSound and worldReady and entry.done and not skipInspection and activeEntries[entry]
        and not entry.ambiguous and entry.winner and ns.IsMyWin(entry) then
        main:PlayWinSound()
    end
    if IsActive(entry) and (isNew or HasRoll(entry)) then
        if not activeEntries[entry] then
            nextActiveOrder = nextActiveOrder + 1
            activeEntries[entry] = nextActiveOrder
        end
    else
        activeEntries[entry] = nil
    end
    -- Capture's GUID bindings expire on reload. Retire contradicted gear while
    -- both identities are known, retaining it during masked or ambiguous reads.
    if entry.inspections then
        local moves
        for name, snapshot in pairs(entry.inspections) do
            local guid, inspected = capture:GetParticipantGUID(entry, name, "invalidate"), InspectedGUID(snapshot)
            if guid and inspected and guid ~= inspected then
                entry.inspections[name] = nil
            elseif not guid and inspected then
                local target = InspectionName(entry, name, snapshot.class, inspected)
                if target ~= name then
                    moves = moves or {}
                    moves[target], entry.inspections[name] = snapshot, nil
                end
            end
        end
        if moves then
            for name, snapshot in pairs(moves) do
                if snapshot.atDrop then
                    StageInspectionTransfer(entry, name, snapshot)
                elseif not entry.inspections[name] then
                    entry.inspections[name] = snapshot
                end
            end
        end
        if not next(entry.inspections) then entry.inspections = nil end
    end
    if detailEntry == entry and selectedPlayer and inspectionAttempt then
        selectedPlayer = InspectionName(entry, selectedPlayer, selectedClass,
            inspectionAttempt.guid or inspectionAttempt.inspectedGUID)
    end
    TransferConfirmedInspections(entry)
    if worldReady and not skipInspection then QueueDropInspections(entry) end
    if newDay then queueRefresh() else queueRefresh(key) end
end

local function RemoveDrop(entry, replacement)
    activeEntries[entry] = nil
    ns.groups:Remove(entry)
    local key = DayKey(entry.t)
    local list = days[key]
    if not list then return end
    for i, candidate in ipairs(list) do
        if candidate == entry then
            if replacement and not replacement.ambiguous then
                inspectionReplacements[entry] = replacement
                for name, snapshot in pairs(entry.inspections or {}) do
                    StageInspectionTransfer(replacement, name, snapshot)
                end
            end
            table.remove(list, i)
            if #list == 0 then
                days[key] = nil
                RebuildDayKeys()
                queueRefresh()
            else
                queueRefresh(key)
            end
            return
        end
    end
end

local function FindSavedDrop(encounterID, lootListKey, startTime, link, startedAt)
    local itemIdentity = ns.GetItemLinkIdentity(link)
    if not itemIdentity and (not startTime or isSecret(link) or link ~= nil) then return end
    local now = time()
    local awaitingClock, archivedStart, matched
    for i = #dayKeys, math.max(#dayKeys - 1, 1), -1 do
        local list = days[dayKeys[i]]
        for j = #list, 1, -1 do
            local entry = list[j]
            if entry.capture == "history" and entry.encounterID == encounterID
                and entry.lootListKey == lootListKey and (not startTime or entry.startTime == startTime)
                and (not itemIdentity or ns.GetItemLinkIdentity(entry.link) == itemIdentity)
                and math.abs(now - entry.t) < 600 then
                -- A missing field only probes whether a retry is worth scheduling.
                if not startTime then
                    if archivedStart ~= nil or not finite(entry.startTime) then return end
                    archivedStart = entry.startTime
                elseif not itemIdentity then
                    return nil, true
                elseif startedAt and math.abs(startedAt - entry.t) <= 2 then
                    -- A game history key and relative start can be reused after a clock reset.
                    if matched then return end
                    matched = entry
                else
                    awaitingClock = not startedAt
                end
            end
        end
    end
    if matched then
        matched.stale = nil
        RecordDrop(matched, false, true)
        return matched
    end
    return nil, awaitingClock, archivedStart
end

local function MarkPendingHistoryStale()
    for _, key in ipairs(dayKeys) do
        for _, entry in ipairs(days[key]) do
            ns.groups:Add(entry)
            if not entry.done then entry.stale = true end
        end
    end
end

local ev = CreateFrame("Frame")
function ev:ConfirmGroup()
    local request = ns.groups.pending
    if not request or not worldReady then return end
    local categories = ns.ReadAPI(C_PartyInfo and C_PartyInfo.GetActiveCategories)
    local clock = request.clock or ns.ReadAPI(C_LootHistory and C_LootHistory.GetLootHistoryTime)
    if ns.groups:Join(request.category, request.guid, categories, clock) then
        request.confirmed = ns.groups.id
        for _, entry in ipairs(request.entries or {}) do
            if HasRoll(entry) then
                entry.groupID = request.confirmed
                ns.groups:Add(entry)
            end
        end
        request.entries = nil
        if db.freshGroup or hist.totals then refresh() end
    end
    -- GROUP_JOINED can precede a readable roster. Never treat a later unrelated
    -- roster update as confirmation of an old join.
    if ns.groups.pending == request and not request.scheduled then
        request.scheduled = true
        C_Timer.After(1, function()
            if ns.groups.pending ~= request then return end
            self:ConfirmGroup()
            ns.groups.pending = nil
        end)
    end
end
ev:RegisterEvent("ADDON_LOADED")
ev:RegisterEvent("GROUP_ROSTER_UPDATE")
ev:RegisterEvent("GROUP_JOINED")
ev:RegisterEvent("GROUP_LEFT")
ev:RegisterEvent("PLAYER_ENTERING_WORLD")
ev:RegisterEvent("PLAYER_LEAVING_WORLD")
ev:RegisterEvent("PLAYER_LOGOUT")
ev:RegisterEvent("DISPLAY_SIZE_CHANGED")
ev:RegisterEvent("UI_SCALE_CHANGED")
ev:RegisterEvent("ZONE_CHANGED_NEW_AREA")
ev:RegisterEvent("INSPECT_READY")
for _, event in ipairs(ns.CaptureEvents) do ev:RegisterEvent(event) end

ev:SetScript("OnEvent", function(_, event, a1, a2, ...)
    if event == "ADDON_LOADED" then
        if a1 == "AntraktFonts" then
            ns.Appearance.Refresh()
        elseif a1 == "LootRollsInspector" or a1 == "DungeonQuestAtlas" then
            C_Timer.After(0, TryImport)
        elseif a1 == ADDON then
            if type(LootRollsPlusDB) ~= "table" then LootRollsPlusDB = {} end
            if type(LootRollsPlusCharDB) ~= "table" then LootRollsPlusCharDB = {} end
            db, charDB = LootRollsPlusDB, LootRollsPlusCharDB
            if db.windowMode ~= "always" and db.windowMode ~= "group" and db.windowMode ~= "active" then
                db.windowMode = db.hideSolo == true and "group" or "always"
            end
            db.hideSolo = nil
            db.hidden = db.hidden == true
            local maxDays = db.maxDays
            if type(maxDays) ~= "number" or not (maxDays >= 1 and maxDays <= MAX_RETENTION_DAYS and maxDays % 1 == 0) then
                db.maxDays = DEFAULT_MAX_DAYS
            end
            db.compactItems = db.compactItems == true
            for _, key in ipairs({"windowWidth", "compactWidth"}) do
                if not finite(db[key]) or db[key] < 190 or db[key] > 600 then db[key] = nil end
            end
            if not finite(db.windowHeight) or db.windowHeight < MIN_WINDOW_HEIGHT or db.windowHeight > MAX_WINDOW_HEIGHT then
                local rows = db.visibleRows
                db.windowHeight = finite(rows) and rows >= 1 and rows <= MAX_VISIBLE
                    and math.max(MIN_WINDOW_HEIGHT, WINDOW_PADDING + math.floor(rows) * ROW_H) or nil
            end
            db.visibleRows, db.historyHeight = nil, nil
            if type(charDB.days) ~= "table" then charDB.days = {} end
            days = charDB.days
            local maxVisit, maxGroup = ns.History.NormalizeDays(days, DayKey)
            visits = ns.History.NewVisits(charDB, maxVisit)
            ns.groups = ns.History.NewGroups(charDB, maxGroup)
            capture = ns.NewCapture({ onDrop = RecordDrop, onRemove = RemoveDrop, getExisting = FindSavedDrop,
                groups = ns.groups })
            ns.Appearance.Init(db, function()
                if worldReady then
                    refresh(nil, true)
                    RenderLiveRolls()
                end
            end)
            main:InitListStyle()
            RebuildDayKeys()
            TryImport()
            PruneDays()
            MarkPendingHistoryStale()
            RestoreMainPosition()
            UpdateVisibility()
            main:UpdateMinimapButton()
            refresh()
            KeepMainTopRight(nil, true)
        end
    elseif db then
        if event == "PLAYER_ENTERING_WORLD" then
            UpdateVisit(not worldReady and a2)
            if not worldReady then
                ns.LiveSource:Start(RenderLiveRolls, main:ShowsLiveRolls())
            end
            worldReady = true
            ev:ConfirmGroup()
            capture:Start()
            UpdateVisibility()
            refresh()
        elseif event == "PLAYER_LEAVING_WORLD" then
            worldReady = false
            capture:CancelPendingReads()
            liveDemo = nil
            ns.LiveView:Hide()
            inspector:CancelPending()
            ResetDropInspections()
            details:Hide()
        elseif event == "PLAYER_LOGOUT" then
            main:SaveListPosition()
        elseif event == "DISPLAY_SIZE_CHANGED" or event == "UI_SCALE_CHANGED" then
            if liveDemo then C_Timer.After(0, RenderLiveRolls) end
            if hist:IsShown() then
                historyGrip:StopHeightDrag()
                ApplyHistorySize()
                FitHistory()
                KeepMainTopRight(nil, true)
                if detailAnchor == hist then PlaceComparison() end
            else
                grip:StopHeightDrag()
                if main.auxWidth then main:EnterAuxiliary(main.auxWidth, main.auxMin) else DrawMain() end
                KeepMainTopRight(nil, true)
                PlaceComparison(main)
            end
        elseif event == "ZONE_CHANGED_NEW_AREA" then
            if worldReady then UpdateVisit(false) end
        elseif event == "GROUP_JOINED" then
            local clock = worldReady and ns.ReadAPI(C_LootHistory and C_LootHistory.GetLootHistoryTime)
            if ns.groups:Request(a1, a2, clock) then ev:ConfirmGroup() end
        elseif event == "GROUP_LEFT" then
            ns.groups:Leave(a1, a2)
        elseif event == "GROUP_ROSTER_UPDATE" then
            ev:ConfirmGroup()
            UpdateVisibility()
        elseif event == "INSPECT_READY" then
            inspector:Ready(a1)
        elseif worldReady then
            if event == "START_LOOT_ROLL" and liveDemo then
                liveDemo = nil
                RenderLiveRolls()
            end
            capture:HandleEvent(event, a1, a2, ...)
        end
    end
end)

---------------------------------------------------------------------------
-- Comandos: /lrplus, /lrplus historial, /lrplus config, /lrplus reset, /lrplus days N, /lrplus pos
---------------------------------------------------------------------------
SLASH_LOOTROLLSPLUS1 = "/lrplus"
SLASH_LOOTROLLSPLUS2 = "/lootrollsplus"
SlashCmdList.LOOTROLLSPLUS = function(msg)
    if not db then return end
    msg = (msg or ""):lower():match("^%s*(.-)%s*$")
    if msg == "demo raid" or msg == "demo party" then
        if not ns.LiveSource:HasActiveRolls() then
            if liveComparison then details:Hide() end
            ns.LiveView:Hide()
            liveDemo = { raid = msg == "demo raid", step = 0 }
            AdvanceLiveDemo(liveDemo)
        else
            print(Label("Loot Rolls Plus: close the active loot rolls before starting the preview.",
                "Loot Rolls Plus: завершите активные розыгрыши перед запуском предпросмотра."))
        end
    elseif msg == "demo off" then
        liveDemo = nil
        RenderLiveRolls()
    elseif msg == "import" then
        TryImport()
    elseif msg == "historial" or msg == "history" or msg == "h" then
        hist.Toggle()
    elseif msg == "config" or msg == "options" or msg == "opciones" then
        ToggleOptions()
    elseif msg == "show" then
        RestoreRollWindow()
    elseif msg == "reset" then
        StaticPopup_Show("LOOTROLLSPLUS_CLEAR")
    elseif msg == "days" or msg:match("^days%s") then
        local n = tonumber(msg:match("^days%s+(%d+)$"))
        if n and n >= 1 and n <= MAX_RETENTION_DAYS then
            db.maxDays = n
            PruneDays()
            refresh()
        end
        print("|cff80c0ffLoot Rolls Plus|r: " .. L.daysSet:format(db.maxDays))
    elseif msg == "pos" then
        db.pos = nil
        main:ResetPosition()
        if details:IsShown() and (detailAnchor == main or detailAnchor == hist) then
            QueueComparisonPlacement()
        end
    elseif msg == "" then
        db.hidden = not db.hidden
        if db.hidden then
            main.options:Hide()
            hist:Hide()
        end
        UpdateVisibility()
        if not db.hidden then
            if db.windowMode == "active" then
                print(Label("Loot Rolls Plus: /lrplus history opens History. /lrplus show restores the roll window.",
                    "Loot Rolls Plus: /lrplus history открывает историю, /lrplus show возвращает окно роллов."))
            elseif SoloHidden() then
                print("|cff80c0ffLoot Rolls Plus|r: " .. L.soloHidden)
            end
        end
    end
end
