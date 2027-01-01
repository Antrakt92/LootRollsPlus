local _, ns = ...
local display = ns.RollDisplay
local Label = display.Label

function ns.CreateComparison(ui, main, hist, pendingItems, inspector, inspections, HasRoll)
    local details = CreateFrame("Frame", "LootRollsPlusDetails", UIParent)
    details:Hide()
    tinsert(UISpecialFrames, "LootRollsPlusDetails")

    local droppedTooltip, equippedTooltip, ReadMastercraftDisenchant, ShowComparisonTooltip =
        ns.CreateItemTooltips(details, pendingItems)

    local detailEntry, detailDisenchant, detailPriceRetry, priceWatch, statWatch
    local function RequestPrices(link)
        local request, full = pendingItems:RequestCard(link, droppedTooltip)
        detailPriceRetry = full and "uncached" or request
        if request and request.loaded then ui.queueRefresh(nil, nil, true) end
    end

    local selectedPlayer, selectedClass, inspectionState, inspectionAttempt, timeoutRetry
    local function comparisonNeedsItem(link, request)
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
    details:SetScript("OnShow", function(self)
        self:RegisterEvent("GLOBAL_MOUSE_DOWN")
    end)
    details:SetScript("OnHide", function(self)
        self:UnregisterEvent("GLOBAL_MOUSE_DOWN")
        detailEntry, selectedPlayer, selectedClass, inspectionState = nil, nil, nil, nil
        inspectionAttempt, timeoutRetry, statWatch = nil, nil, nil
        self.participant = nil
        detailDisenchant, detailPriceRetry, priceWatch = nil, nil, nil
        details.liveComparison = nil
        droppedTooltip:Hide()
        equippedTooltip:Hide()
        droppedTooltip.requestedLink, equippedTooltip.requestedLink = nil, nil
        droppedTooltip.rejectedLink = nil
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
    local PlaceComparison, QueueComparisonPlacement, PlayerListPosition
    PlaceComparison, QueueComparisonPlacement, PlayerListPosition =
        ns.CreateComparisonLayout(ui, details, droppedTooltip, equippedTooltip)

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
        timeoutRetry = not snapshot and state == "timeout" and status == inspectionMessages.timeout
            and (details.liveComparison or inspectionAttempt) or nil
        ShowComparisonTooltip(equippedTooltip, equipped, equippedStatus)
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

    local function retryLoadedData(recheck)
        C_Timer.After(0.5, recheck)
        C_Timer.After(3, recheck)
    end

    local function DrawComparison()
        if not details:IsShown() then return end
        if details.liveComparison then
            local result = details.liveComparison
            DrawEquipped(equippedTooltip:SelectItem(result.snapshot), inspectionMessages[result.state], result.state)
            PlaceComparison()
            return
        end
        if not detailEntry then return end
        if not HasRoll(detailEntry) then
            details:Hide()
            return
        end
        local displayedPlayer, displayedClass = ui.ResultPlayer(detailEntry, details.participant)
        if displayedPlayer ~= selectedPlayer or displayedClass ~= selectedClass then
            details:Hide()
            return
        end
        local snapshot
        local status = Label("No player to compare", "Нет игрока для сравнения")
        if selectedPlayer then
            local unique, class = inspections.ComparisonParticipant(detailEntry, selectedPlayer)
            local expectedGUID = ui.capture:GetParticipantGUID(detailEntry, selectedPlayer)
            local identityChanged = not BindInspectionIdentity(inspectionAttempt, expectedGUID)
            if not identityChanged and unique and class == selectedClass then
                local inspectedGUID
                snapshot, inspectedGUID = inspections.SavedInspection(detailEntry, selectedPlayer, class, expectedGUID)
                if details.participant and snapshot and not snapshot.atDrop then snapshot = nil end
                if snapshot and not BindInspectionIdentity(inspectionAttempt, inspectedGUID, true) then
                    snapshot, identityChanged = nil, true
                end
            end
            status = inspectionMessages[inspectionState]
            if inspectionState == "itemPending" and not pendingItems:Get(detailEntry.link)
                and not (inspectionAttempt and inspectionAttempt.waitingForCapacity) then
                status = Label("Item data unavailable", "Данные предмета недоступны")
            end
            if identityChanged then
                inspectionState, status = "unavailable", inspectionMessages.unavailable
            elseif not unique or class ~= selectedClass then
                status = inspectionMessages[class == "ambiguous" and "ambiguous" or "unavailable"]
            end
        end
        local loadedPrices = type(detailPriceRetry) == "table" and detailPriceRetry.loaded and detailPriceRetry
        if loadedPrices then
            -- Vendor and auction prices need no access to the shared tooltip.
            droppedTooltip.shownLink = nil
            detailPriceRetry = not detailDisenchant and "tooltip" or nil
        end
        local estimateState
        if detailPriceRetry == "tooltip" and not GameTooltip:IsShown() then
            detailPriceRetry = nil
            detailDisenchant, estimateState = ReadMastercraftDisenchant(details, detailEntry.link)
            ui.ReleaseTooltip(details)
        end
        -- Use the same slot for both cards. The footer is part of the tooltip cache key.
        local equipped = equippedTooltip:SelectItem(snapshot)
        local changes, pendingStats = ns.Gear.StatChanges(detailEntry.link, equipped)
        -- Either stat table can lag behind a fully loaded tooltip and vendor price.
        -- Keep the exhausted watch until the selection changes so redraws cannot rearm it.
        if not pendingStats then
            statWatch = nil
        elseif not statWatch or statWatch.snapshot ~= snapshot or statWatch.slot ~= equippedTooltip.slot
            or statWatch.drop ~= detailEntry.link or statWatch.equipped ~= equipped then
            statWatch = nil
            local hasSlot, slotPending = ns.HasInspectSlot(detailEntry.link)
            if hasSlot or slotPending then
                local watch = {drop = detailEntry.link, equipped = equipped, snapshot = snapshot, slot = equippedTooltip.slot}
                statWatch = watch
                local function recheck()
                    if statWatch == watch and detailEntry.link == watch.drop then DrawComparison() end
                end
                retryLoadedData(recheck)
            end
        end
        local vendorPending, auctionPending = ShowComparisonTooltip(droppedTooltip, detailEntry.link, changes, detailDisenchant)
        -- Addon estimates may lag behind the vendor price. Only recheck after
        -- an actual load, without requesting it again or taking a busy tooltip.
        local pricesPending = vendorPending or auctionPending or estimateState or detailPriceRetry == "tooltip"
        if loadedPrices and pricesPending and not priceWatch then
            local token = {}
            priceWatch = token
            local function recheck()
                if priceWatch ~= token then return end
                detailPriceRetry = loadedPrices
                DrawComparison()
            end
            retryLoadedData(recheck)
        elseif loadedPrices and not pricesPending then
            priceWatch = nil
        end
        -- Check once per click, even when a saved inspection made the right card
        -- ready before the drop's item metadata loaded. Zero is a valid price.
        if detailPriceRetry == "initial" or detailPriceRetry == "unpriced" then
            local loading = droppedTooltip.waitingForCapacity or (inspectionAttempt and inspectionAttempt.waitingForCapacity)
                or pendingItems:Get(detailEntry.link)
            -- A failed hyperlink already tried to request this item. Join that
            -- request if it exists, but do not immediately retry a rejected one.
            if (vendorPending and not droppedTooltip.requestedLink)
                or (loading and (droppedTooltip.requestedLink or auctionPending or detailPriceRetry == "unpriced")) then
                RequestPrices(detailEntry.link)
            else
                detailPriceRetry = nil
            end
        end
        if details.detailAnchor == hist and not snapshot and inspectionState == "absent" then
            status = inspectionMessages.notRecorded
        end
        DrawEquipped(equipped, status, inspectionState, true)
        PlaceComparison()
    end

    GameTooltip:HookScript("OnHide", function()
        if detailPriceRetry == "tooltip" then ui.queueRefresh(nil, nil, true) end
    end)

    function ui.RefreshComparison(entry)
        if detailEntry == entry then DrawComparison() end
    end

    local function ComparePlayer(name, class, attempt)
        if not detailEntry or not name then return end
        local entry = detailEntry
        local expectedGUID = ui.capture:GetParticipantGUID(entry, name)
        attempt = attempt or {expires = GetTime() + 6}
        inspectionAttempt = attempt
        selectedPlayer, selectedClass = name, class
        local unique, currentClass = inspections.ComparisonParticipant(entry, name)
        local saved = inspections.SavedInspection(entry, name, class, expectedGUID)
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
                attempt.waitingForCapacity = pendingItems:RequestSlot(entry.link, droppedTooltip)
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
                local currentName = inspections.InspectionName(entry, name, class, inspectedGUID or expectedGUID)
                if not BindInspectionIdentity(attempt, ui.capture:GetParticipantGUID(entry, currentName))
                    or (snapshot and not BindInspectionIdentity(attempt, inspectedGUID, true)) then
                    if active then
                        inspectionState = "unavailable"
                        DrawComparison()
                    end
                    return
                end
                local matches = inspections.SaveInspection(entry, currentName, class, expectedGUID, snapshot, inspectedGUID)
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

    ui.toggleDetails = function(entry, fromMain, owner, target)
        local name, class = ui.ResultPlayer(entry, owner.participant)
        if owner.participant and not name then return end
        if target and (name ~= target.player or class ~= target.class
            or (name and ui.capture:GetParticipantGUID(entry, name)) ~= target.guid
            or ns.InspectMemberGUID(name, class, target.guid) ~= target.memberGUID) then return end
        local anchor = fromMain and main or hist
        if details:IsShown() and detailEntry == entry and details.detailAnchor == anchor and selectedPlayer == name then
            details:Hide()
        else
            if details.liveComparison then details:Hide() end
            details.participant = owner.participant
            priceWatch, statWatch = nil, nil
            details.detailAnchor = anchor
            detailEntry, selectedPlayer, selectedClass, inspectionState = entry, nil, nil, nil
            droppedTooltip.shownLink, droppedTooltip.requestedLink = nil, nil
            droppedTooltip.rejectedLink, droppedTooltip.waitingForCapacity = nil, nil
            inspectionAttempt = nil
            local priceState
            detailDisenchant, priceState = ReadMastercraftDisenchant(owner, entry.link)
            if priceState == "uncached" then
                RequestPrices(entry.link)
            else
                detailPriceRetry = priceState or "initial"
            end
            ui.ReleaseTooltip(owner)
            details:Show()
            if ui.hoverRow then ui.ReleaseTooltip(ui.hoverRow) end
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

    local function InspectLivePlayer(comparison, retryUntil)
        if details.liveComparison ~= comparison then return end
        if not LiveComparisonCard(comparison) then details:Hide() return end
        if comparison.guid == false then
            comparison.state = "unavailable"
            DrawComparison()
            return
        end
        if GetTime() > retryUntil then
            comparison.state = "busy"
            DrawComparison()
            return
        end
        local state, memberGUID = inspector:Request(comparison.link, comparison.name, comparison.class, function(result, snapshot)
            if details.liveComparison ~= comparison then return end
            if not LiveComparisonCard(comparison) then details:Hide() return end
            comparison.state, comparison.snapshot = result, snapshot
            DrawComparison()
        end, comparison.guid or comparison.memberGUID)
        if not state then return end
        if memberGUID then comparison.memberGUID = memberGUID end
        if state == "busy" and GetTime() + 0.5 <= retryUntil then
            comparison.state = "loading"
            C_Timer.After(0.5, function() InspectLivePlayer(comparison, retryUntil) end)
        else
            comparison.state = state
        end
        DrawComparison()
    end

    equippedTooltip:SetScript("OnMouseUp", function(self, button)
        if button ~= "LeftButton" then return end
        local press = display.TakeLeftPress(self, button)
        local target = press and not press.cancelled and press.target
        if not target or self.placementBlocked or not self:IsVisible() then return end
        if target.retry then
            if target.retry ~= timeoutRetry then return end
            local live = details.liveComparison
            if live then
                if target.card == LiveComparisonCard(live) then
                    InspectLivePlayer(live, GetTime() + 7)
                end
            elseif detailEntry and target.link == detailEntry.link and target.player == selectedPlayer then
                -- A winner, GUID or saved snapshot can change during the press.
                DrawComparison()
                if target.retry ~= timeoutRetry then return end
                ComparePlayer(selectedPlayer, selectedClass, {expires = GetTime() + 6,
                    guid = inspectionAttempt.guid, inspectedGUID = inspectionAttempt.inspectedGUID})
            end
            return
        end
        if not self.canSwitchSlot or target.snapshot ~= self.snapshot or target.slot ~= self.slot
            or target.comparison ~= (details.liveComparison or detailEntry) then return end
        self.slot = 3 - self.slot
        DrawComparison()
    end)
    display.TrackLeftPress(equippedTooltip, function(self)
        if timeoutRetry then
            return {retry = timeoutRetry, card = timeoutRetry.card, player = selectedPlayer,
                link = detailEntry and detailEntry.link}
        elseif self.canSwitchSlot then
            return {snapshot = self.snapshot, slot = self.slot, comparison = details.liveComparison or detailEntry}
        end
    end)

    ns.LiveView.OnPlayerClick = function(card, entry, player, owner)
        if not entry.canInspect then return end
        local previous = details.liveComparison
        details:Hide()
        if previous and previous.id == entry.id and previous.link == entry.link
            and previous.demo == entry.demo and previous.generation == entry.generation
            and previous.name == player.name and previous.guid == player.guid and previous.class == player.class then return end

        local panel = owner.livePanel
        local comparison = { id = entry.id, link = entry.link, generation = entry.generation, demo = entry.demo,
            name = player.name, guid = player.guid, class = player.class,
            card = card, roster = panel ~= card and panel or nil }
        details.liveComparison = comparison
        details.detailAnchor = ns.LiveView:EquippedAnchor(card, comparison.roster)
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
            InspectLivePlayer(comparison, GetTime() + 7)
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
            if (parent == main or parent == hist.content) and focus.entry then return true end
            return focus.livePlayer and focus.liveCard and focus.liveCard.entry and focus.liveCard.entry.canInspect
        end)
        if not keepOpen then self:Hide() end
    end)

    function ui.HideAttachedDetails(anchor)
        if details.detailAnchor == anchor then details:Hide() end
    end
    function ui.OwnsComparison(anchor, focus)
        return details.detailAnchor == anchor and focus == details
    end
    function ui.PlaceHistoryComparison()
        if details.detailAnchor == hist then PlaceComparison() end
    end

    local function RefreshLiveComparisonAnchor()
        if not details.liveComparison then return end
        local card = LiveComparisonCard(details.liveComparison)
        if not card then details:Hide() return end
        details.liveComparison.card = card
        details.detailAnchor = ns.LiveView:EquippedAnchor(card, details.liveComparison.roster)
        QueueComparisonPlacement()
    end
    ns.LiveView.OnPlacementChanged = RefreshLiveComparisonAnchor
    ns.LiveView.KeepRosterOpen = function(roster, focus)
        return details.liveComparison and details.liveComparison.roster == roster and focus == equippedTooltip
    end

    function details:ResumeRequests()
        -- Give a pinned tooltip first use of a freed request slot before redrawing the history rows.
        if comparisonNeedsItem() then
            if inspectionAttempt and inspectionAttempt.waitingForCapacity then
                inspectionAttempt.waitingForCapacity = pendingItems:RequestSlot(detailEntry.link, droppedTooltip)
            end
            if detailPriceRetry == "uncached" then RequestPrices(detailEntry.link) end
            if droppedTooltip.waitingForCapacity then pendingItems:RequestCard(droppedTooltip.requestedLink, droppedTooltip) end
            if equippedTooltip.waitingForCapacity then pendingItems:Request(equippedTooltip.requestedLink) end
        end
    end

    function details:Refresh()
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
    function details:Rebind(entry)
        if detailEntry == entry and selectedPlayer and inspectionAttempt then
            selectedPlayer = inspections.InspectionName(entry, selectedPlayer, selectedClass,
                inspectionAttempt.guid or inspectionAttempt.inspectedGUID)
        end
    end

    details.Place = PlaceComparison
    details.QueuePlacement = QueueComparisonPlacement
    details.PlayerListPosition = PlayerListPosition
    details.NeedsItem = comparisonNeedsItem
    return details
end
