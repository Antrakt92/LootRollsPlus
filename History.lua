local _, addon = ...
local History = {}
addon.History = History

local clean = addon.CleanValue
local rollTypes = {
    need = true,
    greed = true,
    disenchant = true,
    pass = true,
}

local function positiveInteger(value)
    value = clean(value, "number")
    if value and value > 0 and value == math.floor(value) then return value end
end

local function plainText(value)
    value = clean(value, "string")
    if value and value ~= "" and not value:find("[%c|]") then return value end
end

local function playerName(value)
    local name = addon.ParseLootPlayerName(value)
    if name and name ~= "" then return name end
end

local itemLink = addon.ParseLootItemLink

local function dayLabel(value)
    value = plainText(value)
    if not value then return end
    local year, month, day = value:match("^(%d%d%d%d)%-(%d%d)%-(%d%d)$")
    year, month, day = tonumber(year), tonumber(month), tonumber(day)
    if not year or year == 0 or month < 1 or month > 12 or day < 1 then return end
    local maxDay
    if month == 2 then
        maxDay = year % 4 == 0 and (year % 100 ~= 0 or year % 400 == 0) and 29 or 28
    elseif month == 4 or month == 6 or month == 9 or month == 11 then
        maxDay = 30
    else
        maxDay = 31
    end
    if day <= maxDay then return value end
end

local function validTimestamp(value, dateKey)
    value = positiveInteger(value)
    if not value then return end
    local ok, day = pcall(dateKey, value)
    if ok and dayLabel(day) then return value, day end
end

local function numericRowKeys(rows)
    local keys = {}
    for key in pairs(rows) do
        if positiveInteger(key) then keys[#keys + 1] = key end
    end
    table.sort(keys)
    return keys
end

local function compactRows(rows, keep)
    local count = 0
    for _, key in ipairs(numericRowKeys(rows)) do
        local row = rows[key]
        if keep(row) then
            count = count + 1
            rows[count] = row
        end
    end
    for key in pairs(rows) do
        if not positiveInteger(key) or key > count then rows[key] = nil end
    end
end

local function mergeEntries(rows, added)
    local merged = {}
    for _, list in ipairs({rows, added}) do
        for _, entry in ipairs(list) do
            merged[#merged + 1] = {entry = entry, order = #merged + 1}
        end
    end
    table.sort(merged, function(a, b)
        if a.entry.t ~= b.entry.t then return a.entry.t < b.entry.t end
        return a.order < b.order
    end)
    for i, row in ipairs(merged) do rows[i] = row.entry end
    return rows
end

local function resultValue(value)
    value = positiveInteger(value)
    if value and value <= 100 then return value end
end

local function knownRollType(value)
    value = plainText(value)
    if rollTypes[value] or value == "transmog" or value == "undecided" then return value end
end

local function normalizeRoll(roll)
    if not clean(roll, "table") or not plainText(roll.name) then return false end
    roll.type = knownRollType(roll.type)
    if not roll.type then return false end
    roll.class, roll.level = plainText(roll.class), positiveInteger(roll.level)
    roll.value, roll.isWinner = resultValue(roll.value), clean(roll.isWinner, "boolean")
    return true
end

local function normalizeInspections(inspections)
    for name, snapshot in pairs(inspections) do
        if not plainText(name) or not clean(snapshot, "table") then
            inspections[name] = nil
        else
            snapshot.class, snapshot.at = plainText(snapshot.class), positiveInteger(snapshot.at)
            snapshot.atDrop = clean(snapshot.atDrop, "boolean") == true or nil
            snapshot.guid = snapshot.atDrop and plainText(snapshot.guid) or nil
            snapshot.links, snapshot.empty = clean(snapshot.links, "table") or {}, clean(snapshot.empty, "table") or {}
            for slot, link in pairs(snapshot.links) do
                if not positiveInteger(slot) or slot > 2 or not itemLink(link) then snapshot.links[slot] = nil end
            end
            for slot, empty in pairs(snapshot.empty) do
                if not positiveInteger(slot) or slot > 2 or clean(empty, "boolean") ~= true or snapshot.links[slot] then
                    snapshot.empty[slot] = nil
                end
            end
            if not next(snapshot.links) and not next(snapshot.empty) then
                inspections[name] = nil
            elseif snapshot.links[2] or snapshot.empty[2] then
                snapshot.count = 2
            else
                snapshot.count = clean(snapshot.count, "number") == 2 and 2 or 1
            end
        end
    end
end

local entryFlags = {"legacy", "done", "allpassed", "closed", "stale", "ambiguous", "ambiguousWinner", "wonByPlayer"}
local MAX_VISIT_ID = 2 ^ 53 - 1

local function validVisitID(value)
    local id = positiveInteger(value)
    if id and id <= MAX_VISIT_ID then return id end
end

function History.NormalizeDays(days, dateKey)
    local maxVisitID, maxGroupID = 0, 0
    local function normalizeEntry(entry)
        if not clean(entry, "table") or not itemLink(entry.link) then return end
        local timestamp, day = validTimestamp(entry.t, dateKey)
        if not timestamp then return end
        entry.groupID = validVisitID(entry.groupID)
        maxGroupID = math.max(maxGroupID, entry.groupID or 0)
        entry.winner, entry.winnerClass = plainText(entry.winner), plainText(entry.winnerClass)
        entry.verifiedWinnerClass = plainText(entry.verifiedWinnerClass)
        entry.winnerType, entry.winnerValue = knownRollType(entry.winnerType), resultValue(entry.winnerValue)
        if entry.winnerType == "pass" or entry.winnerType == "undecided" then entry.winnerType = nil end
        entry.sourceName = plainText(entry.sourceName)
        for _, field in ipairs(entryFlags) do entry[field] = clean(entry[field], "boolean") end
        local visit = clean(entry.visit, "table")
        local started = visit and validTimestamp(visit.startedAt, dateKey)
        local visitID = visit and validVisitID(visit.id)
        if started and started <= timestamp and visitID and plainText(visit.name) then
            maxVisitID = math.max(maxVisitID, visitID)
        else
            entry.visit = nil
        end
        entry.inspections = clean(entry.inspections, "table")
        if entry.inspections then normalizeInspections(entry.inspections) end
        entry.rolls = clean(entry.rolls, "table") or {}
        compactRows(entry.rolls, normalizeRoll)
        return day
    end
    local moved = {}
    for day, entries in pairs(days) do
        if not dayLabel(day) or not clean(entries, "table") then
            days[day] = nil
        else
            compactRows(entries, function(entry)
                local expectedDay = normalizeEntry(entry)
                if not expectedDay then return false end
                if expectedDay == day then return true end
                local target = moved[expectedDay] or {}
                moved[expectedDay] = target
                target[#target + 1] = entry
                return false
            end)
            if #entries == 0 then
                days[day] = nil
            else
                for index = 2, #entries do
                    if entries[index - 1].t > entries[index].t then
                        mergeEntries(entries, {})
                        break
                    end
                end
            end
        end
    end
    for day, entries in pairs(moved) do
        days[day] = mergeEntries(days[day] or {}, entries)
    end
    return maxVisitID, maxGroupID
end

-- Late observations can precede existing rows. Keep arrival order within a second.
function History.InsertChronological(rows, entry)
    local i = #rows + 1
    while i > 1 and rows[i - 1].t > entry.t do
        rows[i] = rows[i - 1]
        i = i - 1
    end
    rows[i] = entry
end

-- Group membership is independent of dungeon visits and of the display option.
-- Only the current group's rows are indexed. The archive owns the actual entries.
function History.NewGroups(charDB, archivedID)
    local saved = clean(charDB.recentGroup, "table") or {}
    local id = validVisitID(saved.id)
    local last = math.max(id or 0, validVisitID(archivedID) or 0)
    local current = {rows = {}}
    if id and id == last then
        current.id = id
        saved.guid = plainText(saved.guid)
        saved.category = positiveInteger(saved.category)
        saved.cutoff = clean(saved.cutoff, "number")
    else
        charDB.recentGroup = nil
    end

    function current:Request(category, guid, clock)
        category, guid = positiveInteger(category), plainText(guid)
        if not category or not guid then return end
        if self.pending and self.pending.category == category and self.pending.guid == guid then return end
        self.pending = {category = category, guid = guid, clock = clean(clock, "number")}
        return self.pending
    end

    -- Keep only new, timestamped observations from the brief roster-read delay.
    -- Their original ownership remains intact if the join is never confirmed.
    function current:PendingDrop(entry, start)
        local pending = self.pending
        if pending and pending.clock and start and start > pending.clock then
            pending.entries = pending.entries or {}
            pending.entries[#pending.entries + 1] = entry
        end
    end

    function current:Join(category, guid, categories, clock)
        category, guid = positiveInteger(category), plainText(guid)
        if not category or not guid or not clean(categories, "table") then return end
        local active, found
        for _, value in ipairs(categories) do
            value = positiveInteger(value)
            if not value then return end
            if value == category then found = true end
            if active and active ~= value then
                -- With simultaneous home and instance parties only the latter is foreground.
                active = positiveInteger(_G.LE_PARTY_CATEGORY_INSTANCE)
                if not active then return end
            else
                active = value
            end
        end
        if not found or active ~= category then return end
        self.pending = nil
        if self.id and saved.guid == guid then
            saved.category = category
            return
        end
        if last >= MAX_VISIT_ID then return end
        last = last + 1
        saved = {id = last, guid = guid, category = category, cutoff = clean(clock, "number")}
        charDB.recentGroup = saved
        self.id, self.rows = last, {}
        return true
    end

    function current:Leave(category, guid)
        category, guid = positiveInteger(category), plainText(guid)
        if not category or not guid then return end
        if self.pending and self.pending.category == category and self.pending.guid == guid then self.pending = nil end
        if self.id and saved.guid == guid and saved.category == category then saved.guid = nil end
    end

    function current:ResetClock(clock)
        saved.cutoff = clean(clock, "number")
        if self.pending then self.pending.clock, self.pending.entries = saved.cutoff, nil end
    end

    -- If the join clock was restricted, the first clean reading is a conservative
    -- boundary. A lower clock after login cannot be compared to the saved epoch.
    function current:ObserveClock(clock)
        clock = clean(clock, "number")
        if self.id and clock and (not saved.cutoff or clock < saved.cutoff) then saved.cutoff = clock end
    end

    function current:At(start)
        start = clean(start, "number")
        if self.id and saved.cutoff and start and start > saved.cutoff then return self.id end
    end

    function current:Add(entry)
        if not self.id or entry.groupID ~= self.id then return end
        History.InsertChronological(self.rows, entry)
    end

    function current:Remove(entry)
        for i = #self.rows, 1, -1 do
            if self.rows[i] == entry then table.remove(self.rows, i) return end
        end
    end

    function current:Prune(firstDay, dayKey)
        local rows = self.rows
        if not rows[1] or dayKey(rows[1].t) >= firstDay then return end
        self.rows = {}
        for _, entry in ipairs(rows) do
            if dayKey(entry.t) >= firstDay then self.rows[#self.rows + 1] = entry end
        end
    end
    return current
end

local function copyRoll(original)
    if not clean(original, "table") then return end
    local name = playerName(original.name)
    local rollType = clean(original.type, "string")
    if not name or not rollTypes[rollType] then return end
    local value = original.value
    -- Inspector stores numbers matched by its chat parser as digit strings.
    local digits = clean(value, "string")
    if digits and digits:match("^%d%d?%d?$") then value = tonumber(digits) end
    return {name = name, type = rollType, value = resultValue(value)}
end

local function copyEntry(original)
    if not clean(original, "table") then return end
    local link, timestamp = itemLink(original.link), positiveInteger(original.t)
    if not link or not timestamp then return end
    local winner = playerName(original.winner)
    local entry = {link = link, t = timestamp, rolls = {}, winner = winner, legacy = true}
    entry.allpassed = not winner and clean(original.allpassed, "boolean") == true
    entry.done = winner ~= nil or entry.allpassed or clean(original.done, "boolean") == true

    if clean(original.rolls, "table") then
        local winningRoll, ambiguousWinner
        for _, key in ipairs(numericRowKeys(original.rolls)) do
            local roll = copyRoll(original.rolls[key])
            if roll then
                entry.rolls[#entry.rolls + 1] = roll
                if roll.name == winner then
                    ambiguousWinner = ambiguousWinner or winningRoll ~= nil
                    winningRoll = roll
                end
            end
        end
        if winningRoll and winningRoll.type ~= "pass" and not ambiguousWinner then
            entry.winnerType = winningRoll.type
            entry.winnerValue = winningRoll.value
        end
    end
    return entry
end

function History.Import(charDB, upstreamCharDB, dateKey)
    if charDB.importedInspector or not clean(upstreamCharDB, "table") then return false end
    local upstreamDays = clean(upstreamCharDB.days, "table")
    if not upstreamDays then return false end

    -- The old account-wide history had no owner. Only import records the
    -- upstream addon already assigned to this character.
    local pending = {}
    for key, entries in pairs(upstreamDays) do
        if dayLabel(key) and clean(entries, "table") then
            for _, index in ipairs(numericRowKeys(entries)) do
                local entry = copyEntry(entries[index])
                if entry then
                    local _, day = validTimestamp(entry.t, dateKey)
                    if day then
                        pending[day] = pending[day] or {}
                        local list = pending[day]
                        list[#list + 1] = entry
                    end
                end
            end
        end
    end

    if not next(pending) then return false end
    for day, imports in pairs(pending) do
        charDB.days[day] = mergeEntries(clean(charDB.days[day], "table") or {}, imports)
    end
    charDB.importedInspector = true
    return true
end

function History.NewVisits(charDB, archivedVisitID)
    local current
    local initialized = false
    local previous = clean(charDB.currentVisit, "table")
    local previousID = previous and validVisitID(previous.id) or 0
    archivedVisitID = validVisitID(archivedVisitID) or 0
    local lastID = math.max(validVisitID(charDB.lastVisitID) or 0, previousID, archivedVisitID)
    if previousID < lastID then previous = nil end
    charDB.lastVisitID = lastID
    local controller = {}

    function controller:Update(instanceID, name, now, isReload)
        instanceID, name, now = positiveInteger(instanceID), plainText(name), positiveInteger(now)
        local candidate = current
        if not initialized and isReload == true then candidate = previous end
        initialized, previous = true, nil
        if not (instanceID and name and now) then
            current = nil
        elseif candidate and validVisitID(candidate.id) and positiveInteger(candidate.startedAt)
            and candidate.startedAt <= now and clean(candidate.instanceID, "number") == instanceID
            and plainText(candidate.name) == name then
            current = candidate
        elseif lastID < MAX_VISIT_ID then
            lastID = lastID + 1
            charDB.lastVisitID = lastID
            current = {id = lastID, instanceID = instanceID, name = name, startedAt = now}
        else
            current = nil
        end
        charDB.currentVisit = current
        return current
    end

    function controller:Get()
        return current
    end

    return controller
end

local firstName = addon.LootFirstName

-- NameUtil can return a bare name even when the separate first name is unavailable.
local function playerNames(fullName, shortName)
    fullName, shortName = plainText(fullName), plainText(shortName)
    if fullName and (fullName == shortName or (not shortName and firstName(fullName) == fullName)) then
        return nil, fullName
    end
    return fullName, shortName
end

-- Call only for a possible winner. A native non-winner marker still
-- disambiguates namesakes after the in-memory GUIDs expire.
function History.ConflictsWithWinner(entry, roll)
    return (entry.capture == "history" and not roll.isWinner)
        or (entry.winnerClass and roll.class and roll.class ~= entry.winnerClass)
        or (roll.type == "pass" and not roll.isWinner)
end

local function participantIdentity(entry, name, participantGUID)
    if entry.ambiguousWinner and entry.winner == name then return false end
    if participantGUID then
        local guid = participantGUID(entry, name)
        if guid ~= nil then return guid end
    end
    local saved = entry.inspections and entry.inspections[name]
    if saved and saved.atDrop then return plainText(saved.guid) end
end

function History.IsPlayerWin(entry, fullName, shortName, playerClass, playerGUID, participantGUID)
    if not clean(entry, "table") or entry.done ~= true or entry.ambiguous or entry.allpassed then return false end
    local winner = plainText(entry.winner)
    if not winner then return false end
    fullName, shortName = playerNames(fullName, shortName)
    local exact = winner == fullName
    local missingName = not fullName and not shortName
    if not missingName and not exact and winner ~= shortName then return false end

    playerClass = plainText(playerClass)
    local winnerClass = plainText(entry.winnerClass)
    if playerClass and winnerClass and winnerClass ~= playerClass then return false end
    local guid = participantIdentity(entry, winner, participantGUID)
    if guid == false or (playerGUID and guid and guid ~= playerGUID) then return false end
    local confirmed = guid and playerGUID == guid
    if missingName and not (confirmed and entry.capture == "history" and entry.wonByPlayer == true) then return false end
    if not confirmed and entry.capture == "history" then
        -- A temporarily missing player GUID must not turn a known namesake into a win.
        if guid or entry.wonByPlayer == false then return false end
        confirmed = entry.wonByPlayer == true
    end
    local direct, alternate
    for _, roll in ipairs(entry.rolls or {}) do
        local name = plainText(roll.name)
        if name == winner or (not exact and name and name == fullName) then
            if name == winner then
                if direct or History.ConflictsWithWinner(entry, roll) then return false end
                direct = roll
            else
                if alternate then return false end
                alternate = roll
            end
            local class = plainText(roll.class)
            if playerClass and class and class ~= playerClass then return false end
        elseif not exact and name and firstName(name) == shortName and not confirmed then
            return false
        end
    end
    -- A separate native winner can have only the older, unmarked roster row.
    -- Require the same unique GUID pair as when both spellings are present.
    if alternate and (direct or entry.capture == "history") then
        if not confirmed or not guid or (not direct and entry.wonByPlayer == false) then return false end
        local vote, duplicate = History.WinnerVote(entry, participantGUID)
        return (vote == direct and duplicate == alternate) or (vote == alternate and duplicate == direct)
    end
    return not alternate or not History.ConflictsWithWinner(entry, alternate)
end

-- A masked final roster can leave an earlier Need or Greed in the archive.
function History.IsCurrentVote(entry, roll)
    return not entry.allpassed or roll.type == "pass"
end

-- Count only attributable votes. The winner can arrive separately from the roster.
local function votes(entry)
    if not entry.done or entry.ambiguous or entry.stale then return end
    local players = {}
    for _, roll in ipairs(entry.rolls or {}) do
        local name = playerName(roll.name)
        if name then
            if players[name] == nil then players[name] = roll else players[name] = false end
        end
    end
    local winner = not entry.allpassed and playerName(entry.winner)
    if winner then
        local roll = players[winner]
        if roll == nil then
            players[winner] = {name = winner, type = entry.winnerType, class = entry.winnerClass}
        elseif roll and History.ConflictsWithWinner(entry, roll) then
            players[winner] = false
        end
    end
    return players, winner
end

local function voteType(entry, roll, won)
    if won and entry.winnerType then return entry.winnerType end
    if not roll or (won and roll.type == "pass") then return end
    if History.IsCurrentVote(entry, roll) then return roll.type end
end

local function useAlternateChoice(preferred, other)
    return (not preferred or preferred == "undecided") and (other == "need" or other == "greed")
end

-- Resolve identity separately from choice. A stale Pass can belong to
-- the same player, but it can never supply the winning choice.
local function winnerAlias(entry, participantGUID, direct)
    local winner = entry.winner
    local guid = participantIdentity(entry, winner, participantGUID)
    if not guid then return end
    local match
    for _, roll in ipairs(entry.rolls or {}) do
        if roll ~= direct and roll.name and participantIdentity(entry, roll.name, participantGUID) == guid then
            if match or (roll.class and entry.winnerClass and roll.class ~= entry.winnerClass)
                or (roll.class and direct and direct.class and roll.class ~= direct.class)
                or (firstName(roll.name) ~= winner and firstName(winner) ~= roll.name) then return end
            match = roll
        end
    end
    return match
end

-- Return the displayed vote and any second roster row for the same winner.
-- Leave both saved rows intact so later corrections can still supersede them.
function History.WinnerVote(entry, participantGUID)
    local winner = entry.winner
    if not winner or entry.stale or entry.ambiguous or entry.allpassed then return end
    local marked, match, multiple, possibleAlias
    for _, roll in ipairs(entry.rolls or {}) do
        local name = roll.name
        if roll.isWinner then
            if marked or name ~= winner then return end
            marked = roll
        elseif name == winner then
            multiple = match ~= nil
            match = roll
        elseif not possibleAlias and name and (name:find(winner, 1, true) == 1 or winner:find(name, 1, true) == 1) then
            possibleAlias = true
        end
    end
    if not marked and multiple then return end
    local direct = marked or match
    if direct and History.ConflictsWithWinner(entry, direct) then return end
    if not entry.done or not possibleAlias or (marked and match) then return direct end
    local alias = winnerAlias(entry, participantGUID, direct)
    if alias and useAlternateChoice(direct and voteType(entry, direct, true), alias.type) then
        return alias, direct
    end
    -- A verified stale row still belongs to the winner even without a usable vote.
    return direct, alias
end

-- A native roster score can survive a correction to the actual winning roll.
function History.WinnerResult(entry, vote)
    local choice = voteType(entry, vote, true)
    local score = entry.winnerValue
    if not score and vote and choice and entry.capture ~= "history" and choice == vote.type then
        score = vote.value
    end
    return {name = entry.winner, isWinner = true, type = choice, value = score,
        class = entry.winnerClass or (vote and vote.class or nil), level = vote and vote.level or nil}
end

local visitTotals = {"need", "greed", "pass", "won", "needWon", "greedWon"}

local function countChoice(row, choice, won, delta)
    if choice == "need" or choice == "greed" or choice == "pass" then
        row[choice] = (row[choice] or 0) + delta
        if won and choice ~= "pass" then
            local key = choice .. "Won"
            row[key] = (row[key] or 0) + delta
        end
    elseif choice == "disenchant" or choice == "transmog" then
        -- These choices establish participation but have no summary column.
        row.other = (row.other or 0) + delta
    end
end

-- A later drop can disprove a name match. Keep exact totals until the
-- whole run has been checked and apply corrections only for confirmed pairs.
local function noteSpelling(pair, dropIndex, name, choice, won)
    if pair.ambiguous then return end
    if pair.short ~= name and pair.full ~= name then
        local key = firstName(name) == name and "short" or "full"
        if pair[key] then
            pair.ambiguous = true
            return
        end
        pair[key] = name
    end
    if pair.dropIndex == dropIndex and pair.name ~= name then
        local preferred, other = pair.choice, choice
        local keep, discard = pair.name, name
        if won or (not pair.wasWinner and name == pair.full) then
            preferred, other = choice, pair.choice
            keep, discard = name, pair.name
        end
        pair.changes = pair.changes or {[keep] = {}, [discard] = {}}
        countChoice(pair.changes[discard], other, false, -1)
        if (won or pair.wasWinner) and useAlternateChoice(preferred, other) then
            -- The separate winner supplied no choice. Keep the roster vote.
            countChoice(pair.changes[keep], other, true, 1)
        elseif not won and not pair.wasWinner and preferred ~= other then
            countChoice(pair.changes[keep], preferred, false, -1)
        end
    end
    pair.dropIndex, pair.name, pair.choice, pair.wasWinner = dropIndex, name, choice, won
end

local function collectStats(days, keys, visit, firstDay, participantGUID)
    local rows, players = {}, {}
    local pairsByGUID, unconfirmed, dropIndex = {}, {}, 0
    local function record(entry, name, roll, won)
        local choice = voteType(entry, roll, won)
        if not won and not rollTypes[choice] and choice ~= "transmog" then return end
        local class = roll.class or (won and entry.winnerClass or nil)
        local guid = participantIdentity(entry, name, participantGUID)
        -- A temporarily unreadable drop says nothing about earlier votes.
        if guid == false then return end
        -- Even a disputed name is evidence against another alias for this GUID.
        if guid then
            local pair = pairsByGUID[guid]
            if not pair then
                pair = {}
                pairsByGUID[guid] = pair
            end
            noteSpelling(pair, dropIndex, name, choice, won)
        end
        local row = players[name]
        if row == false then return end
        if not row then
            row = {name = name, need = 0, greed = 0, pass = 0, won = 0, needWon = 0, greedWon = 0}
            players[name] = row
        end
        if (row.guid and guid and row.guid ~= guid)
            or (row.class and class and row.class ~= class) then
            players[name] = false
            return
        end
        row.guid, row.class = guid or row.guid, class or row.class
        if not guid then unconfirmed[row] = true end
        countChoice(row, choice, won, 1)
        if won then row.won = row.won + 1 end
    end
    for i = #keys, 1, -1 do
        if keys[i] < firstDay then break end
        for _, entry in ipairs(days[keys[i]]) do
            local run = entry.visit
            if not visit or (run and run.id == visit.id and run.startedAt == visit.startedAt) then
                dropIndex = dropIndex + 1
                local roster, winner = votes(entry)
                for name, roll in pairs(roster or {}) do
                    if roll then record(entry, name, roll, name == winner) end
                end
            end
        end
    end
    for _, pair in pairs(pairsByGUID) do
        local short, full = players[pair.short], players[pair.full]
        if short and full and not pair.ambiguous and firstName(full.name) == short.name
            and not (short.class and full.class and short.class ~= full.class) then
            -- One verified vote stays one even when an unrelated drop has no GUID.
            local merge = not unconfirmed[short] and not unconfirmed[full]
            if pair.changes then
                for name, changes in pairs(pair.changes) do
                    local row = players[name]
                    for key, delta in pairs(changes) do row[key] = row[key] + delta end
                end
            end
            if merge then
                for _, key in ipairs(visitTotals) do full[key] = full[key] + short[key] end
                full.other = (full.other or 0) + (short.other or 0)
                full.class = full.class or short.class
                players[short.name] = full
            end
        end
    end
    for name, row in pairs(players) do
        if row and row.need + row.greed + row.pass + row.won + (row.other or 0) == 0 then
            players[name] = nil
        elseif row and row.name == name then
            rows[#rows + 1] = row
        end
    end
    for _, row in ipairs(rows) do row.other = nil end
    return rows, players
end

function History.VisitStats(days, keys, visit, firstDay, participantGUID)
    if not visit then return {}, {} end
    local rows, players = collectStats(days, keys, visit, firstDay, participantGUID)
    table.sort(rows, function(a, b)
        if a.need ~= b.need then return a.need > b.need end
        if a.won ~= b.won then return a.won > b.won end
        return a.name < b.name
    end)
    return rows, players
end

function History.GroupWins(entries, participantGUID)
    local rows = collectStats({entries}, {1}, nil, 1, participantGUID)
    local winners = {}
    for _, row in ipairs(rows) do
        if row.won > 0 then winners[#winners + 1] = row end
    end
    table.sort(winners, function(a, b)
        if a.won ~= b.won then return a.won > b.won end
        return a.name < b.name
    end)
    return winners
end

local searchLower = {}
do
    local letters = "[\194-\223][\128-\191]"
    -- Latin-1 and Latin Extended-A single-code-point lowercase pairs.
    local lower = ("àáâãäåæçèéêëìíîïðñòóôõöøùúûüýþ" ..
        "āăąćĉċčďđēĕėęěĝğġģĥħĩīĭįĳĵķĺļľŀłńņňŋōŏőœ" ..
        "ŕŗřśŝşšţťŧũūŭůűųŵŷÿźżž"):gmatch(letters)
    for upper in ("ÀÁÂÃÄÅÆÇÈÉÊËÌÍÎÏÐÑÒÓÔÕÖØÙÚÛÜÝÞ" ..
        "ĀĂĄĆĈĊČĎĐĒĔĖĘĚĜĞĠĢĤĦĨĪĬĮĲĴĶĹĻĽĿŁŃŅŇŊŌŎŐŒ" ..
        "ŔŖŘŚŜŞŠŢŤŦŨŪŬŮŰŲŴŶŸŹŻŽ"):gmatch(letters) do
        searchLower[upper] = lower()
    end

    -- Cyrillic and Cyrillic Supplement uppercase pairs, including Ukrainian,
    -- Belarusian, Serbian and Macedonian letters used in character names.
    local function encodeTwoByte(code)
        return string.char(0xC0 + math.floor(code / 64), 0x80 + code % 64)
    end
    local function addRange(first, last, step, offset)
        for upper = first, last, step do
            searchLower[encodeTwoByte(upper)] = encodeTwoByte(upper + offset)
        end
    end
    addRange(0x0400, 0x040F, 1, 0x50)
    addRange(0x0410, 0x042F, 1, 0x20)
    addRange(0x0460, 0x0480, 2, 1)
    addRange(0x048A, 0x04BE, 2, 1)
    addRange(0x04C1, 0x04CD, 2, 1)
    addRange(0x04D0, 0x052E, 2, 1)
    searchLower[encodeTwoByte(0x04C0)] = encodeTwoByte(0x04CF)
end

local function foldSearchText(text)
    text = text:lower()
    -- Capital sharp S is encoded in three bytes, outside the two-byte lookup.
    if text:find("ẞ", 1, true) then text = text:gsub("ẞ", "ß") end
    if text:find("[\194-\223]") then
        return (text:gsub("[\194-\223][\128-\191]", searchLower))
    end
    return text
end

local function searchItemName(link)
    return link and link:match("|h%[([^|]+)%]|h")
end

function History.SearchTerms(query)
    query = clean(query, "string")
    if not query then return end
    -- Lua 5.1's %s misses Unicode spaces from pasted text and CJK input.
    query = query:gsub("\239\187\191", " "):gsub("\194\160", " "):gsub("\225\154\128", " ")
        :gsub("\226\128[\128-\139\168\169\175]", " "):gsub("\226\129\159", " "):gsub("\227\128\128", " ")
    -- Accept complete pasted items alongside other terms. Preserve punctuation
    -- within words and only unwrap links accepted by the shared item parser.
    local function title(value) return searchItemName(itemLink(value)) end
    query = (" " .. query .. " "):gsub("%f[%S]|c[^|]*|Hitem:[^|]*|h%[[^|]+%]|h|r%f[%s]", title)
        :gsub("%f[%S]|Hitem:[^|]*|h%[[^|]+%]|h%f[%s]", title)
        :gsub("%f[%S]%[([^%[%]]+)%]%f[%s]", "%1")
    local terms, seen = {}, {}
    for term in foldSearchText(query):gmatch("%S+") do
        if not seen[term] then
            seen[term] = true
            terms[#terms + 1] = term
        end
    end
    return #terms > 0 and terms or nil
end

local function searchFields(entry, memo)
    local link = clean(entry.link, "string")
    local visit = clean(entry.visit, "table")
    local visitName = clean(visit and visit.name, "string")
    local winner = clean(entry.winner, "string")
    local source = clean(entry.sourceName, "string")
    local saved = memo and memo[entry]
    if saved and saved.link == link and saved.winner == winner and saved.visit == visitName and saved.source == source then
        return saved.fields, saved.context
    end
    local item = searchItemName(link)
    local context = foldSearchText(table.concat({
        item or "", plainText(visitName) or "", plainText(source) or "",
    }, " "))
    local fields = context .. " " .. foldSearchText(playerName(winner) or "")
    if memo then
        memo[entry] = { link = link, winner = winner, visit = visitName, source = source, fields = fields, context = context }
    end
    return fields, context
end

local function matchesSearch(fields, terms)
    for _, term in ipairs(terms) do
        if not fields:find(term, 1, true) then return false, term end
    end
    return true
end

-- Players recur across many drops. Test each spelling once per query before
-- allocating a roster, without caching mutable votes or identities.
local function hasCandidate(entry, term, cache)
    local names = cache[term]
    if not names then names = {}; cache[term] = names end
    for _, roll in ipairs(entry.rolls or {}) do
        local name = clean(roll.name, "string")
        if name and names[name] == nil then
            names[name] = foldSearchText(playerName(name) or ""):find(term, 1, true) ~= nil
        end
        if names[name] then return true end
    end
    return false
end

-- Only collapse a verified pair, keeping the actual winner or the fuller name.
local function mergeSearchNames(entry, roster, winner, participantGUID)
    if not participantGUID and not entry.inspections then return end
    local pairsByShort
    for name, roll in pairs(roster) do
        local short = firstName(name)
        local other = short ~= name and roster[short]
        if roll and other and History.IsCurrentVote(entry, roll) and History.IsCurrentVote(entry, other)
            and not (roll.class and other.class and roll.class ~= other.class) then
            local guid = participantIdentity(entry, name, participantGUID)
            if guid and guid == participantIdentity(entry, short, participantGUID) then
                pairsByShort = pairsByShort or {}
                if pairsByShort[short] == nil then pairsByShort[short] = name else pairsByShort[short] = false end
            end
        end
    end
    if not pairsByShort then return end
    local alternate
    for short, name in pairs(pairsByShort) do
        if name and winner == short then
            roster[name], alternate = nil, name
        elseif name then
            if winner ~= name and roster[name].type ~= roster[short].type then roster[name] = nil end
            roster[short] = nil
        end
    end
    return alternate
end

local function matchEntry(entry, terms, memo, needOnly, cache, participantGUID)
    local fields, context = searchFields(entry, memo)
    local winnerMatches, missing = matchesSearch(fields, terms)
    local contextOnly = winnerMatches and matchesSearch(context, terms)
    if not needOnly and contextOnly then return true end
    if missing and not hasCandidate(entry, missing, cache) then return false end
    local roster, winner = votes(entry)
    if not roster then return not needOnly and winnerMatches end
    local vote, duplicate
    if winner and roster[winner] then vote, duplicate = History.WinnerVote(entry, participantGUID) end
    local alias = vote and vote.name ~= winner and vote or duplicate
    if alias then
        winnerMatches = winnerMatches or matchesSearch(context .. " " .. foldSearchText(alias.name), terms)
        roster[alias.name] = nil
    end
    local alternate = mergeSearchNames(entry, roster, winner, participantGUID)
    if alternate then winnerMatches = winnerMatches or matchesSearch(context .. " " .. foldSearchText(alternate), terms) end
    local choice = roster[winner] and voteType(entry, vote, true)
    local showWinner = winner and winnerMatches and (not needOnly or choice == "need")
    if contextOnly and showWinner then return true end
    local found, group
    for name, roll in pairs(roster) do
        if name ~= winner and roll and History.IsCurrentVote(entry, roll)
            and (not needOnly or roll.type == "need")
            and matchesSearch(context .. " " .. foldSearchText(name), terms) then
            if found then
                group = group or {found}
                group[#group + 1] = roll
            else
                found = roll
            end
        end
    end
    if not found then return showWinner end
    if not showWinner and not group then return true, found end
    group = group or {found}
    table.sort(group, function(a, b) return a.name < b.name end)
    if showWinner then
        table.insert(group, 1, History.WinnerResult(entry, vote))
    end
    return true, nil, group
end

function History.SearchPage(days, dayKeys, terms, first, limit, include, memo, needOnly, participantGUID)
    local matches, seen, cache = {}, 0, {}
    for dayIndex = #dayKeys, 1, -1 do
        local day = dayKeys[dayIndex]
        local entries = days[day]
        for index = #entries, 1, -1 do
            local entry = entries[index]
            local matched, participant, group = matchEntry(entry, terms, memo, needOnly, cache, participantGUID)
            if matched and (not include or include(entry)) then
                seen = seen + 1
                if seen >= first then
                    if #matches == limit then return matches, true end
                    matches[#matches + 1] = { entry = entry, day = day, participant = participant, matches = group }
                end
            end
        end
    end
    return matches, false
end

local function classFromParty(party, name, classColors, unique)
    local short = firstName(name)
    if short == name and not unique then return end
    local class = plainText(party[name])
    -- Older Atlas logs can have short roster labels. Never strip a realm
    -- qualifier when looking for such a label.
    if not class and unique and not name:find("-", 1, true) then
        class = plainText(party[short])
    end
    if class and classColors[class] then return class end
end

local function atlasLootByItem(runs, itemIdentity)
    local byItem = {}
    for runIndex, run in pairs(runs) do
        if positiveInteger(runIndex) and clean(run, "table") then
            local started, last = positiveInteger(run.started), positiveInteger(run.last)
            local loot, party = clean(run.loot, "table"), clean(run.party, "table")
            if started and last and last >= started and loot then
                for slot, drop in pairs(loot) do
                    local winner = positiveInteger(slot) and clean(drop, "table") and playerName(drop.who)
                    local item = winner and itemIdentity(drop.link)
                    if item then
                        local byWinner = byItem[item] or {}
                        byItem[item] = byWinner
                        local matches = byWinner[winner] or {}
                        byWinner[winner] = matches
                        matches[#matches + 1] = {started = started, last = last, party = party, matchedRows = 0}
                    end
                end
            end
        end
    end
    return byItem
end

local function findLegacyMatches(days, byItem, itemIdentity)
    local pairsFound = {}
    for _, entries in pairs(days) do
        for _, entry in ipairs(clean(entries, "table") or {}) do
            local name = entry.legacy and plainText(entry.winner)
            local timestamp = name and positiveInteger(entry.t)
            local item = timestamp and itemIdentity(entry.link)
            local candidates = item and byItem[item] and byItem[item][name]
            if candidates then
                local only, count = nil, 0
                for _, candidate in ipairs(candidates) do
                    if timestamp >= candidate.started and timestamp <= candidate.last + 5 then
                        candidate.matchedRows = candidate.matchedRows + 1
                        only, count = candidate, count + 1
                    end
                end
                if count > 0 then
                    pairsFound[#pairsFound + 1] = {entry = entry, loot = count == 1 and only or nil}
                end
            end
        end
    end
    return pairsFound
end

function History.RecoverClasses(days, atlas, itemIdentity, classColors, selfName, selfClass, selfFullName)
    local runs = clean(atlas, "table") and clean(atlas.runLog, "table")
    if not runs or not classColors then return 0 end
    selfFullName, selfName = playerNames(selfFullName, selfName)
    selfClass = plainText(selfClass)
    if not classColors[selfClass] then selfClass = nil end
    local recovered = 0
    local byItem = atlasLootByItem(runs, itemIdentity)
    for _, match in ipairs(findLegacyMatches(days, byItem, itemIdentity)) do
        local entry, loot = match.entry, match.loot
        local name, party = entry.winner, loot and loot.party
        -- Either side can be ambiguous when more than one copy drops.
        if not loot or loot.matchedRows ~= 1 then
            if entry.verifiedWinnerClass then
                entry.verifiedWinnerClass = nil
                recovered = recovered + 1
            end
        elseif party then
            local counts, changed, winnerInRolls = {}, false, false
            for _, roll in ipairs(entry.rolls or {}) do
                local key = firstName(roll.name)
                if key then counts[key] = (counts[key] or 0) + 1 end
                if roll.name == name then winnerInRolls = true end
            end
            local winnerKey = firstName(name)
            if winnerKey and not winnerInRolls then counts[winnerKey] = (counts[winnerKey] or 0) + 1 end
            -- Atlas records teammates. A short party label may refer to a
            -- namesake even when the imported roll list contains only you.
            local winnerClass = classFromParty(party, name, classColors, name ~= selfFullName and counts[winnerKey] == 1)
            if name == selfFullName and selfClass and entry.winnerClass ~= selfClass then
                entry.winnerClass, changed = selfClass, true
            elseif not entry.winnerClass then
                entry.winnerClass = winnerClass
                changed = entry.winnerClass ~= nil
            end
            -- The matched Atlas loot record identifies the winner. Other party
            -- members can only be matched by name within the run.
            local verifiedClass = winnerClass == entry.winnerClass and winnerClass or nil
            if entry.verifiedWinnerClass ~= verifiedClass then
                entry.verifiedWinnerClass, changed = verifiedClass, true
            end
            for _, roll in ipairs(entry.rolls or {}) do
                if roll.name == selfFullName and selfClass then
                    if roll.class ~= selfClass then roll.class, changed = selfClass, true end
                elseif not roll.class and roll.name ~= selfFullName then
                    local class = classFromParty(party, roll.name, classColors, counts[firstName(roll.name)] == 1)
                    if not class and roll.name == selfName and counts[firstName(roll.name)] == 1 then
                        class = selfClass
                    end
                    if class then roll.class, changed = class, true end
                    if class and roll.name == name and not entry.winnerClass then entry.winnerClass = class end
                end
            end
            if changed then recovered = recovered + 1 end
        end
    end
    return recovered
end
