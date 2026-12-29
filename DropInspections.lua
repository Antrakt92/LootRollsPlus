local _, ns = ...

function ns.CreateDropInspections(ui, inspector, pendingItems, HasRoll)
    local store = {}
    local inspectionObservations = setmetatable({}, { __mode = "k" })
    local nextInspectionOrder = 0
    local inspectionReplacements = setmetatable({}, {__mode = "k"})
    local StageInspectionTransfer, QueueDropInspections
    function store.ComparisonParticipant(entry, name)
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

    local function InspectedGUID(snapshot)
        local observation = snapshot and inspectionObservations[snapshot]
        return observation and observation.guid or snapshot and snapshot.guid
    end

    -- A chat vote or an early roster can omit a surname. Follow a changed
    -- spelling only after the native roster proves a single matching identity.
    function store.InspectionName(entry, name, class, guid)
        if not guid or not class or entry.ambiguous or entry.winner == name
            or ui.capture:GetParticipantGUID(entry, name) ~= nil then return name end
        local candidate
        for _, roll in ipairs(entry.rolls) do
            if roll.name == name then return name end
            if ui.capture:GetParticipantGUID(entry, roll.name) == guid then
                if candidate or roll.class ~= class then return name end
                candidate = roll.name
            end
        end
        if entry.winner and ui.capture:GetParticipantGUID(entry, entry.winner) == guid then
            if (candidate and candidate ~= entry.winner) or (entry.winnerClass and entry.winnerClass ~= class) then return name end
            if entry.winnerClass == class then candidate = entry.winner end
        end
        if candidate and (ns.LootFirstName(candidate) == name or ns.LootFirstName(name) == candidate)
            and store.ComparisonParticipant(entry, candidate) then return candidate end
        return name
    end

    function store.SavedInspection(entry, name, class, guid)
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

    function store.SaveInspection(entry, name, class, expectedGUID, snapshot, inspectedGUID, atDrop)
        local unique, actualClass = store.ComparisonParticipant(entry, name)
        local currentGUID = ui.capture:GetParticipantGUID(entry, name)
        local matches = unique and actualClass == class and currentGUID ~= false
            and (not expectedGUID or currentGUID == expectedGUID)
            and (not snapshot or not currentGUID or inspectedGUID == currentGUID)
        if snapshot and matches then
            snapshot.class, snapshot.atDrop = class, atDrop
            snapshot.guid = atDrop and inspectedGUID or nil
            nextInspectionOrder = nextInspectionOrder + 1
            inspectionObservations[snapshot] = {guid = inspectedGUID, order = nextInspectionOrder}
            if HasRoll(entry) then
                local existing = store.SavedInspection(entry, name, class, currentGUID)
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

    do
        local jobs, seen, timer = {}, setmetatable({}, { __mode = "k" }), nil
        local function IsStillEligible(job, name)
            local entry = job.entry
            -- The final all-pass update can arrive without a replacement roster.
            if entry.allpassed or entry.groupID ~= ns.groups.id then return false end
            local current = seen[entry] and seen[entry][job.name]
            if not current or (current.requireGUID and not ui.capture:GetParticipantGUID(entry, name)) then return false end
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
                local unique, currentClass = store.ComparisonParticipant(entry, name)
                local saved = store.SavedInspection(entry, name, class, job.guid)
                if not IsStillEligible(job, name) or not unique or currentClass ~= class
                    or ui.capture:GetParticipantGUID(entry, name) ~= job.guid then
                    ForgetJob(job)
                elseif ui.worldReady and not entry.closed and GetTime() < job.expires and HasRoll(entry)
                    and not CompleteDropInspection(saved) then
                    local hasSlot, pending = ns.HasInspectSlot(entry.link)
                    if pending then
                        pendingItems:Request(entry.link)
                        Requeue(job)
                    elseif hasSlot then
                        local function RetryWinner(incomplete)
                            local current = seen[entry] and seen[entry][name]
                            if ui.worldReady and entry.done and entry.winner == name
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
                            local currentName = store.InspectionName(entry, name, class, guid or job.guid)
                            if not IsStillEligible(job, currentName) then
                                ForgetJob(job)
                                return
                            end
                            local matches = snapshot and store.SaveInspection(entry, currentName, class, job.guid, snapshot, guid, true)
                            if snapshot and not matches then ForgetJob(job) end
                            if matches then ui.RefreshComparison(entry) end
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
            if entry.legacy or entry.ambiguous or entry.stale or entry.closed or entry.groupID ~= ns.groups.id
                or time() - entry.t > 180 then return end
            local tried = seen[entry] or {}
            seen[entry] = tried
            -- A late reply for an earlier name-only request must not be accepted
            -- if a subsequent binding appeared and then went missing again.
            for name, previous in pairs(tried) do
                if not previous.requireGUID and ui.capture:GetParticipantGUID(entry, name, "invalidate") then
                    previous.requireGUID = true
                end
            end
            local function Add(name, class, phase)
                if not name or not class then return end
                local guid = ui.capture:GetParticipantGUID(entry, name)
                local unique, currentClass = store.ComparisonParticipant(entry, name)
                local saved = store.SavedInspection(entry, name, class, guid)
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
            local winnerGUID
            if entry.done then
                Add(entry.winner, entry.winnerClass, "winner")
                if entry.winner and not entry.allpassed then
                    winnerGUID = ui.capture:GetParticipantGUID(entry, entry.winner)
                end
            end
            -- The first readable roster can arrive with the award. Only start
            -- new checks for confirmed, distinct Need voters from this group.
            if not entry.done or winnerGUID then
                for _, roll in ipairs(entry.rolls) do
                    if roll.type == "need" and not roll.isWinner and roll.name ~= entry.winner then
                        local guid = winnerGUID and ui.capture:GetParticipantGUID(entry, roll.name)
                        if not entry.done or (guid and guid ~= winnerGUID) then Add(roll.name, roll.class, "need") end
                    end
                end
            end
            Schedule()
        end

        function store.Reset()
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
                local name = store.InspectionName(entry, original, snapshot.class, snapshot.guid)
                local guid = ui.capture:GetParticipantGUID(entry, name)
                if type(guid) == "string" then
                    local unique, class = store.ComparisonParticipant(entry, name)
                    if guid == snapshot.guid and unique and class == snapshot.class then
                        local existing = store.SavedInspection(entry, name, class, guid)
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

    function store.Update(entry, skipInspection)
        -- Capture's GUID bindings expire on reload. Retire contradicted gear while
        -- both identities are known, retaining it during masked or ambiguous reads.
        if entry.inspections then
            local moves
            for name, snapshot in pairs(entry.inspections) do
                local guid, inspected = ui.capture:GetParticipantGUID(entry, name, "invalidate"), InspectedGUID(snapshot)
                if guid and inspected and guid ~= inspected then
                    entry.inspections[name] = nil
                elseif not guid and inspected then
                    local target = store.InspectionName(entry, name, snapshot.class, inspected)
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
        TransferConfirmedInspections(entry)
        if ui.worldReady and not skipInspection then QueueDropInspections(entry) end
    end

    function store.Replace(entry, replacement)
        if replacement and not replacement.ambiguous then
            inspectionReplacements[entry] = replacement
            for name, snapshot in pairs(entry.inspections or {}) do
                StageInspectionTransfer(replacement, name, snapshot)
            end
        end
    end

    return store
end
