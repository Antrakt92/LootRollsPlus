-- Based on Loot Rolls Inspector by Carlos (mr_mirror), MIT. See LICENSE.
local ADDON, ns = ...
local display = ns.RollDisplay

local DEFAULT_MAX_DAYS = 365
local MAX_RETENTION_DAYS = 3650
local ROW_H = 17
local db    -- LootRollsPlusDB: ajustes de la cuenta (posicion, opciones)
local days  -- LootRollsPlusCharDB.days: historial de este personaje
local charDB, visits, capture
local inspector = ns.NewInspect()
local refresh, queueRefresh, UpdateVisibility
local RenderLiveRolls
local ui = {}
local details, isItemShown
local activeEntries = {}
local nextActiveOrder = 0
local isSecret = issecretvalue or function() return false end
local mainRows, histRows = {}, {}
local function LiveItemVisible(roll)
    local card = ns.LiveView:FindCard(roll.id, roll.link)
    return card and card:IsVisible()
end
local pendingItems = ns.NewItemRequests({
    historyRows = histRows,
    isShown = function(link) return isItemShown(link) end,
    worldReady = function() return ui.worldReady end,
    comparisonNeedsItem = function(link, request) return details and details.NeedsItem(link, request) end,
    refresh = function(withLive) queueRefresh(nil, withLive, true) end,
    liveRolls = function() return ns.LiveSource:GetRolls() end,
    liveVisible = LiveItemVisible,
})
local Label = display.Label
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

---------------------------------------------------------------------------
-- Datos
---------------------------------------------------------------------------
-- days["YYYY-MM-DD"] = { entradas cronologicas }; dayKeys = claves ordenadas (antigua -> reciente)
local dayKeys = {}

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

local function ParticipantGUID(entry, name)
    return capture:GetParticipantGUID(entry, name)
end

ns.CreateRollRows(ui, pendingItems, L, ROW_H, ParticipantGUID, IsActive, ContextText)

local main = ns.CreateRollWindow(ui, mainRows, pendingItems, activeEntries, Latest, L, ROW_H)
local function PlayerClass()
    local ok, _, class = pcall(UnitClass, "player")
    if ok then return ns.CleanValue(class, "string") end
end

local function PlayerIdentity()
    local fullName, firstName = ns.GetLootPlayerNames("player")
    return fullName, firstName, PlayerClass(), ns.CleanValue(ns.ReadAPI(UnitGUID, "player"), "string")
end

-- Check every row against the same snapshot. A filtered search also
-- needs the identity before deciding whether its last page is reusable.
function ui.NewWinCheck(withKey)
    local read, fullName, firstName, class, playerGUID, key
    if withKey then
        fullName, firstName, class, playerGUID = PlayerIdentity()
        key = table.concat({fullName or "", firstName or "", class or "", playerGUID or ""}, "\0")
        read = true
    end
    return function(entry)
        if not entry.done or not entry.winner then return false end
        if not read then
            fullName, firstName, class, playerGUID = PlayerIdentity()
            read = true
        end
        return ns.History.IsPlayerWin(entry, fullName, firstName, class, playerGUID, ParticipantGUID)
    end, key
end

function main:PlayWinSound()
    if type(PlaySound) == "function" then
        pcall(PlaySound, SOUNDKIT and SOUNDKIT.LOOT_WINDOW_COIN_SOUND or 120, "SFX")
    end
end

local inspections = ns.CreateDropInspections(ui, inspector, pendingItems, HasRoll)

StaticPopupDialogs["LOOTROLLSPLUS_CLEAR"] = {
    OnAccept = function()
        wipe(days)
        wipe(dayKeys)
        wipe(activeEntries)
        main.history.expandedMatch, main.history.datePosition = nil, nil
        main.options.savedSearch = nil
        ui.ReleaseRows(mainRows, 1)
        ui.ReleaseRows(histRows, 1)
        inspections.Reset()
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

do
    local function rowsShowItem(rows, link)
        for _, row in ipairs(rows) do
            if row.entry and row.entry.link == link and row:IsVisible() then return true end
        end
    end
    isItemShown = function(link)
        if rowsShowItem(mainRows, link) or rowsShowItem(histRows, link) then return true end
        for _, roll in ipairs(ns.LiveSource:GetRolls()) do
            if roll.link == link and LiveItemVisible(roll) then return true end
        end
    end
end

ui.DayKey, ui.DayLabel, ui.ItemLine = DayKey, DayLabel, ItemLine
ui.ParticipantGUID = ParticipantGUID

ui.labels, ui.rowHeight = L, ROW_H
ui.historyRows, ui.dayKeys, ui.items = histRows, dayKeys, pendingItems
local hist = ns.CreateHistoryView(ui, main)

details = ns.CreateComparison(ui, main, hist, pendingItems, inspector, inspections, HasRoll)
ui.details = details

main:SetScript("OnHide", function(self)
    self.options:Hide()
    hist:Hide()
    ui.HideAttachedDetails(self)
end)
refresh = function(key, presentationOnly)
    details:ResumeRequests()
    if pendingItems:WaitingForLive() then RenderLiveRolls() end
    ns.LiveView:RefreshStats()
    pendingItems:RetryWarnings()
    main.DrawList()
    hist:Refresh(key, presentationOnly)
    if ui.hoverRow then
        if ui.hoverRow:IsVisible() and ui.hoverRow.entry and GameTooltip:IsOwned(ui.hoverRow) then
            ui.ShowTooltip(ui.hoverRow, ui.hoverRow.entry)
        else
            ui.ReleaseTooltip(ui.hoverRow)
            ui.hoverRow = nil
        end
    end
    details:Refresh()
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

ui.refresh, ui.queueRefresh = refresh, queueRefresh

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
    if not wasShown and main:IsShown() then main.DrawList() end
end

ui.UpdateVisibility = UpdateVisibility
function main:ShowsLiveRolls()
    return db.windowMode == "active" or db.liveRolls ~= false
end

RenderLiveRolls = function()
    local waiting = pendingItems:BeginLive()
    ns.LiveView.highlightNeed = db.highlightNeed == true
    local rolls = ns.LiveSource:GetRolls()
    if #rolls > 0 then ui.liveDemo = nil end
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
            byLevel[level] = pendingItems:ClassifyGear(link, player.class, "need", player.level) or false
        end
        return byLevel[level] or nil
    end
    if ui.liveDemo then
        local demo = ui.liveDemo
        ns.LiveView:Render(ns.BuildLiveRolls(ns.LiveRollDemo(demo.raid, demo.step), warning), demo.raid, true)
    elseif main:ShowsLiveRolls() and #rolls > 0 then
        local raid = IsInRaid()
        local function hasSlot(link) return pendingItems:LiveItemHasSlot(link, waiting) end
        ns.LiveView:Render(ns.BuildLiveRolls(rolls, warning, hasSlot), not isSecret(raid) and raid == true, false)
    else
        ns.LiveView:Hide()
    end
    ns.LiveView.OnPlacementChanged()
end

local function AdvanceLiveDemo(demo)
    if ui.liveDemo ~= demo then return end
    RenderLiveRolls()
    if ui.liveDemo == demo and demo.step < (demo.raid and 34 or 4) then
        C_Timer.After(0.65, function()
            demo.step = demo.step + (demo.raid and 2 or 1)
            AdvanceLiveDemo(demo)
        end)
    end
end

ui.RenderLiveRolls = RenderLiveRolls
ns.CreateOptions(ui, main, hist, details)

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

-- One drop may finish in chat first, arrive already finished, or reveal its
-- winner only on a later update. Keep sound state out of the saved archive.
local handledWins = setmetatable({}, {__mode = "k"})
local function AnnounceWin(entry, isNew, restored, pendingChat)
    -- Release a held sound only when the encounter proves a second roll.
    if pendingChat == false and handledWins[entry] == "pending" then handledWins[entry] = nil end
    if not entry.done or handledWins[entry] then return end
    if restored or not db.winSound or not ui.worldReady then
        handledWins[entry] = true
    elseif pendingChat and handledWins[pendingChat] then
        handledWins[entry] = "pending"
    elseif entry.winner and not entry.stale and not entry.ambiguous and ui.NewWinCheck()(entry)
        and (isNew or HasRoll(entry)) then
        handledWins[entry] = true
        main:PlayWinSound()
    end
end

local function RecordDrop(entry, isNew, skipInspection, pendingChat)
    local key = DayKey(entry.t)
    local newDay
    if isNew then
        if pendingVisitStart then UpdateVisit(false, pendingVisitStart) end
        local visit = visits:Get()
        if visit and entry.t >= visit.startedAt then entry.visit = visit end
        newDay = type(days[key]) ~= "table"
        local list = EnsureDay(key)
        if days[key] ~= list then return end
        ns.History.InsertChronological(list, entry)
        ns.groups:Add(entry)
    end
    AnnounceWin(entry, isNew, skipInspection, pendingChat)
    if IsActive(entry) and (isNew or HasRoll(entry)) then
        if not activeEntries[entry] then
            nextActiveOrder = nextActiveOrder + 1
            activeEntries[entry] = nextActiveOrder
        end
    else
        activeEntries[entry] = nil
    end
    inspections.Update(entry, skipInspection)
    details:Rebind(entry)
    if newDay then queueRefresh() else queueRefresh(key) end
end

local function RemoveDrop(entry, replacement)
    if replacement and handledWins[entry] then handledWins[replacement] = true end
    handledWins[entry] = nil
    activeEntries[entry] = nil
    ns.groups:Remove(entry)
    local key = DayKey(entry.t)
    local list = days[key]
    if not list then return end
    for i, candidate in ipairs(list) do
        if candidate == entry then
            inspections.Replace(entry, replacement)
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
    if not request or not ui.worldReady then return end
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
            main:NormalizeDimensions(db)
            if type(charDB.days) ~= "table" then charDB.days = {} end
            days = charDB.days
            local maxVisit, maxGroup = ns.History.NormalizeDays(days, DayKey)
            visits = ns.History.NewVisits(charDB, maxVisit)
            ns.groups = ns.History.NewGroups(charDB, maxGroup)
            capture = ns.NewCapture({ onDrop = RecordDrop, onRemove = RemoveDrop, getExisting = FindSavedDrop,
                groups = ns.groups })
            ui.db, ui.capture, ui.days, ui.visits = db, capture, days, visits
            ns.Appearance.Init(db, function()
                if ui.worldReady then
                    refresh(nil, true)
                    RenderLiveRolls()
                end
            end)
            main:InitListStyle()
            RebuildDayKeys()
            TryImport()
            PruneDays()
            MarkPendingHistoryStale()
            main.RestorePosition()
            UpdateVisibility()
            main:UpdateMinimapButton()
            refresh()
            ui.KeepMainTopRight(nil, true)
        end
    elseif db then
        if event == "PLAYER_ENTERING_WORLD" then
            UpdateVisit(not ui.worldReady and a2)
            if not ui.worldReady then
                ns.LiveSource:Start(RenderLiveRolls, main:ShowsLiveRolls())
            end
            ui.worldReady = true
            ev:ConfirmGroup()
            capture:Start()
            UpdateVisibility()
            refresh()
        elseif event == "PLAYER_LEAVING_WORLD" then
            ui.worldReady = false
            capture:CancelPendingReads()
            ui.liveDemo = nil
            ns.LiveView:Hide()
            inspector:CancelPending()
            inspections.Reset()
            details:Hide()
        elseif event == "PLAYER_LOGOUT" then
            main:SaveListPosition()
        elseif event == "DISPLAY_SIZE_CHANGED" or event == "UI_SCALE_CHANGED" then
            if ui.liveDemo then C_Timer.After(0, RenderLiveRolls) end
            if hist:IsShown() then
                hist:Resize()
                ui.KeepMainTopRight(nil, true)
                ui.PlaceHistoryComparison()
            else
                main.resize:StopHeightDrag()
                if main.auxWidth then main:EnterAuxiliary(main.auxWidth, main.auxMin) else main.DrawList() end
                ui.KeepMainTopRight(nil, true)
                details.Place(main)
            end
        elseif event == "ZONE_CHANGED_NEW_AREA" then
            if ui.worldReady then UpdateVisit(false) end
        elseif event == "GROUP_JOINED" then
            local clock = ui.worldReady and ns.ReadAPI(C_LootHistory and C_LootHistory.GetLootHistoryTime)
            if ns.groups:Request(a1, a2, clock) then ev:ConfirmGroup() end
        elseif event == "GROUP_LEFT" then
            ns.groups:Leave(a1, a2)
        elseif event == "GROUP_ROSTER_UPDATE" then
            ev:ConfirmGroup()
            UpdateVisibility()
        elseif event == "INSPECT_READY" then
            inspector:Ready(a1)
        elseif ui.worldReady then
            if event == "START_LOOT_ROLL" and ui.liveDemo then
                ui.liveDemo = nil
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
            if details.liveComparison then details:Hide() end
            ns.LiveView:Hide()
            ui.liveDemo = { raid = msg == "demo raid", step = 0 }
            AdvanceLiveDemo(ui.liveDemo)
        else
            print(Label("Loot Rolls Plus: close the active loot rolls before starting the preview.",
                "Loot Rolls Plus: завершите активные розыгрыши перед запуском предпросмотра."))
        end
    elseif msg == "demo off" then
        ui.liveDemo = nil
        RenderLiveRolls()
    elseif msg == "import" then
        TryImport()
    elseif msg == "historial" or msg == "history" or msg == "h" then
        hist.Toggle()
    elseif msg == "config" or msg == "options" or msg == "opciones" then
        main:ToggleOptions()
    elseif msg == "show" then
        main:RestoreRollWindow()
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
        if details:IsShown() and (details.detailAnchor == main or details.detailAnchor == hist) then
            details.QueuePlacement()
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
