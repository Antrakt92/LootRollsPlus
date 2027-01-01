local source = arg[1] or "History.lua"
local addon = {}
local secret = {}
issecretvalue = function(value) return value == secret end
local directory = source:match("^(.*[/\\])") or ""
assert(loadfile(directory .. "API.lua"))("LootRollsPlus", addon)
assert(loadfile(directory .. "LootLink.lua"))("LootRollsPlus", addon)
assert(loadfile(source))("LootRollsPlus", addon)
local History = addon.History
local day = "2026-11-14"
local link = "|cnIQ2:|Hitem:828::::::::|h[Small Blue Pouch]|h|r"
do
    local old = "2026-11-13"
    local run = {id = 3, startedAt = 3, name = "Library"}
    local function drop(id, player, action, won, class)
        local name = won and player or "Tank"
        local roll = {name = player, class = class or "MAGE", type = action, value = 44}
        return {t = 6, visit = {id = id, startedAt = 3, name = "Library"}, link = link,
            done = true, rolls = {roll}, winner = name, winnerType = "need"}
    end
    local first = drop(3, "Ёж", "need", false)
    local second = drop(3, "Ёж", "need", true)
    local pass = drop(3, "Ёж", "pass", false)
    pass.winner, pass.winnerType, pass.allpassed = nil, nil, true
    local pending = drop(3, "Ёж", "need", false)
    pending.done, pending.winner, pending.winnerType = false, nil, nil
    local overlap = drop(3, "Ёж", "need", true)
    overlap.ambiguous = true
    local duplicate = drop(3, "Twin", "need", false)
    duplicate.rolls[2] = {name = "Twin", type = "greed"}
    local keys = {old, day}
    local days = {[old] = {drop(2, "Ёж", "greed"), first},
        [day] = {second, pass, pending, overlap, duplicate, drop(3, "Bear", "greed")}}
    local rows, byName = History.VisitStats(days, keys, run, old)
    local wins = History.GroupWins({first, second, pass, pending, overlap, duplicate})
    assert(#wins == 2 and wins[1].name == "Tank" and wins[1].won == 2 and wins[2].needWon == 1)
    assert(#History.GroupWins({}) == 0)
    assert(#rows == 3 and not byName.Twin and byName.Tank.won == 3)
    local mage = byName["Ёж"]
    assert(mage.need == 2 and mage.won == 1 and mage.needWon == 1 and mage.pass == 1 and mage.greed == 0)
    assert(byName.Bear.greed == 1 and byName.Bear.won == 0)
    local _, identities = History.VisitStats(days, keys, run, old, function(entry, name)
        if name == "Ёж" then return entry == first and "a" or "b" end
    end)
    assert(not identities["Ёж"], "different GUIDs must not be combined")
    local _, partial = History.VisitStats(days, keys, run, old, function(entry)
        if entry == second then return false end
    end)
    assert(partial["Ёж"] and partial["Ёж"].need == 1 and partial["Ёж"].won == 0 and partial["Ёж"].pass == 1,
        "one unreadable roster must not erase a player's confirmed choices from the rest of the run")
    local memo = {}
    local function search(query, needOnly)
        return History.SearchPage(days, keys, History.SearchTerms(query) or {}, 1, 60, nil, memo, needOnly)
    end
    local results = search("ёж pouch", true)
    assert(#results == 2 and results[1].entry == second and results[2].participant == first.rolls[1])
    assert(#search("ёж", false) >= 3 and #search("bear", true) == 0)
    assert(#search("twin", true) == 0, "avoid attributing a duplicate name to one player")
    assert(#search("tank", true) == 4, "search spans both visits and includes winners missing from the roster")
    assert(#search("Bear ёж") == 0)
    pass.rolls[2] = {name = "FormerNeed", type = "need"}
    assert(#search("FormerNeed") == 0, "a stale Need must not resurface through a participant search")
    pass.rolls[2] = {name = "FormerNeed", type = "pass"}
    assert(search("FormerNeed")[1].participant == pass.rolls[2], "confirmed passes remain searchable")
    pass.rolls[2] = nil
    first.rolls[1].type = "greed"
    assert(#search("ёж", true) == 1, "late corrections must not use a stale vote cache")
    first.rolls[1].name = "Changed"
    assert(search("changed")[1].entry == first)
    local win = drop(3, "Bear", "greed", true)
    win.winnerType = "greed"
    table.insert(days[day], win)
    _, byName = History.VisitStats(days, keys, run, old)
    assert(byName.Bear.greed == 2 and byName.Bear.greedWon == 1 and byName.Bear.needWon == 0)
    assert(not search("Bear", true)[1])
    -- The API supplied a separate winner with a conflicting GUID. The GUID
    -- table is session-only. The explicit non-winner flag survives reload.
    local namesake = drop(3, "TwinWin", "need", true)
    namesake.capture, namesake.winnerClass, namesake.winnerType = "history", "MAGE", nil
    namesake.rolls[1].isWinner = false
    assert(not History.IsPlayerWin(namesake, "TwinWin", "TwinWin", "MAGE"),
        "a namesake declared a non-winner cannot claim My wins")
    table.insert(days[day], namesake)
    assert(#search("TwinWin", true) == 0, "a namesake's Need must not be assigned to the winner")
    _, byName = History.VisitStats(days, keys, run, old)
    assert(not byName.TwinWin, "unresolved identities must stay out of per-player totals after reload")
    namesake.rolls[1].isWinner = true
    assert(History.IsPlayerWin(namesake, "TwinWin", "TwinWin", "MAGE"))
    assert(#search("TwinWin", true) == 1)
    _, byName = History.VisitStats(days, keys, run, old)
    assert(byName.TwinWin.needWon == 1)
    namesake.winnerType, namesake.rolls[1].type = "need", "pass"
    _, byName = History.VisitStats(days, keys, run, old)
    assert(byName.TwinWin and byName.TwinWin.needWon == 1 and byName.TwinWin.pass == 0,
        "a confirmed winner's corrected vote supersedes a stale Pass")
end

do
    local run = {id = 4, name = "Library", startedAt = 1}
    local function vote(name, guid, class)
        return {name = name, class = class or "MAGE", type = "need", id = guid}
    end
    local function drop(voter, other)
        return {done = true, visit = run, winner = voter.name, rolls = {voter, other}}
    end
    local function stats(...)
        return History.VisitStats({[day] = {...}}, {day}, run, day, function(entry, name)
            for _, voter in ipairs(entry.rolls) do
                if voter.name == name then return voter.id end
            end
        end)
    end
    local short = drop(vote("Mage", "A"))
    for _, name in ipairs({"Mage Frost", "Mage-Realm"}) do
        local full = drop(vote(name, "A"))
        full.rolls[1].type = "greed"
        local disputed = drop(vote("Bear", "B"), vote("Mage", "A"))
        disputed.rolls[3] = full.rolls[1]
        local remaining, lookup = stats(disputed)
        assert(#remaining == 1 and not lookup.Mage and not lookup[name],
            "conflicting votes under two confirmed spellings must not leave an empty player")
        local special = drop(vote("Bear", "B"), vote("Mage", "A"))
        special.rolls[2].type = "disenchant"
        assert(#stats(disputed, special) == 2, "independent special votes still count as participation")
        for _, order in ipairs({{short, full}, {full, short}}) do
            local rows, index = stats(unpack(order))
            local player = rows[1]
            assert(#rows == 1 and player.name == name and index.Mage == player and index[name] == player,
                "one verified player needs one summary row and both name lookups")
            assert(player.need == 1 and player.greed == 1 and player.won == 2
                and player.needWon == 1 and player.greedWon == 1)
            assert(short.rolls[1].name == "Mage" and short.winner == "Mage" and full.winner == name)
        end
        local rows = stats(drop(vote(name, "A"), vote("Mage", "A")))
        assert(#rows == 1 and rows[1].won == 1 and rows[1].need == 1,
            "two spellings on one drop do not count as two votes")
        for _, order in ipairs({{short, full}, {full, short}}) do
            local both = drop(order[1].rolls[1], order[2].rolls[1])
            rows = stats(both)
            local choice = order[1].rolls[1].type
            assert(rows[1][choice] == 1 and rows[1].need + rows[1].greed == 1 and rows[1][choice .. "Won"] == 1)
            rows = stats(both, both)
            assert(rows[1][choice] == 2 and rows[1].need + rows[1].greed == 2 and rows[1].won == 2,
                "reusing a record must not subtract a vote from a different position in the history")
            local unknown = drop(vote(order[2].winner))
            for _, sequence in ipairs({{both, unknown}, {unknown, both}}) do
                local separate, index = stats(unpack(sequence))
                assert(#separate == 2 and index[both.winner][choice .. "Won"] == 1
                    and index[unknown.winner].need == 1 and index[unknown.winner].greed == 0,
                    "an unconfirmed vote on a different drop must not turn a verified vote into two")
            end
            rows = stats(both, drop(vote(both.winner)))
            assert(#rows == 1 and rows[1].won == 2, "a duplicate spelling alone must not leave an empty row")
            for _, other in ipairs({"disenchant", "transmog"}) do
                local alias = vote(order[2].winner, "A")
                alias.type = other
                local withAlias = drop(order[1].rolls[1], alias)
                local result, index = stats(withAlias, drop(vote(withAlias.winner)))
                assert(#result == 1 and not index[alias.name] and result[1].won == 2,
                    "a discarded special choice must not create a second player with zero votes")
                local separate = vote(alias.name)
                separate.type = other
                local independent = drop(vote("Another"), separate)
                for _, entries in ipairs({{both, independent}, {independent, both}}) do
                    result, index = stats(unpack(entries))
                    assert(#result == 3 and index[alias.name] and index[alias.name].won == 0,
                        "another player's separate special vote must survive an alias correction")
                end
            end
        end
        for _, separate in ipairs({vote("Mage"), vote("Mage", "B"), vote("Mage", "A", "PRIEST")}) do
            assert(#stats(full, drop(separate)) == 2, "never merge without compatible identity evidence")
        end
        assert(#stats(full, drop(vote("Mage", false))) == 1, "masked choices cannot create aliases")
        assert(#stats(full, short, drop(vote("Mage"))) == 2, "one identified vote cannot prove the rest")
        local _, index = stats(full, short, drop(vote("Mage", "B")))
        assert(not index.Mage and index[name].won == 1, "conflicting short identities cannot affect full names")
    end
    assert(#stats(short, drop(vote("Mage Frost", "A")), drop(vote("Mage Fire", "A"))) == 3,
        "two different full names for one GUID do not establish a unique alias")
    local frost, fire, other = drop(vote("Mage Frost", "A")), drop(vote("Mage Fire", "A")), drop(vote("Mage Fire", "B"))
    for _, order in ipairs({{fire, other}, {other, fire}}) do
        local rows, index = stats(short, frost, unpack(order))
        assert(#rows == 2 and not index["Mage Fire"] and index.Mage.won == 1 and index["Mage Frost"].won == 1,
            "a disputed spelling still rules out a unique alias, regardless of which GUID appeared first")
    end
    local rows, index = stats(short, drop(vote("Mage Frost", "A")), drop(vote("Mage Fire", "B")))
    assert(#rows == 2 and index.Mage == index["Mage Frost"] and index["Mage Fire"].won == 1)
    local saved = drop(vote("Mage Frost"))
    saved.inspections = {["Mage Frost"] = {atDrop = true, guid = "A"}}
    assert(#stats(short, saved) == 1, "a saved at-drop inspection can confirm a spelling after reload")
    saved.inspections["Mage Frost"].atDrop = nil
    assert(#stats(short, saved) == 2)
    local separate = drop(vote("Mage", "A"))
    separate.winner = "Mage Frost"
    separate.inspections = {["Mage Frost"] = {atDrop = true, guid = "A"}}
    rows = stats(separate)
    assert(#rows == 1 and rows[1].need == 1 and rows[1].needWon == 1,
        "a separate winner without a choice still has the same player's recorded vote")
    separate.inspections.Mage = {atDrop = true, guid = "A"}
    local function search(query, identity)
        return History.SearchPage({[day] = {separate}}, {day}, History.SearchTerms(query),
            1, 10, nil, nil, true, identity)
    end
    local hits = search("frost")
    assert(#hits == 1 and not hits[1].participant, "verified winner alias must match Need without a loss label")
    assert(#search("frost", function() return false end) == 0)
    separate.inspections.Mage.guid = "B"
    assert(#search("frost") == 0 and search("mage")[1].participant == separate.rolls[1])
    separate.inspections.Mage.guid = "A"
    separate.winnerClass = "PRIEST"
    assert(#search("frost") == 0)
    separate.winnerClass = nil
    separate.rolls[2] = vote("Mage")
    assert(#search("frost") == 0)
end

do
    local z = {name = "Star Z", type = "need", value = 17}
    local a = {name = "Star A", type = "need", value = 22}
    local win = {name = "Star W", type = "need", isWinner = true, value = 73}
    local recent = {link = link, done = true, winner = win.name, winnerType = "greed", winnerValue = 91,
        rolls = {z, win, a, {name = "Star D", type = "pass"}, {name = "Star D", type = "need"}}}
    local old = {link = link, done = true, rolls = {a}}
    local function page(query, need, first)
        return History.SearchPage({[day] = {old, recent}}, {day}, History.SearchTerms(query) or {},
            first or 1, 1, nil, nil, need)
    end
    local hits, more = page("pouch star", true)
    local group = hits[1].matches
    assert(more and group and #group == 2 and group[1] == a and group[2] == z,
        "Need search must show both identified losses instead of the Greed winner")
    hits, more = page("pouch star", true, 2)
    assert(not more and hits[1].entry == old and hits[1].participant == a and not hits[1].matches)
    group = page("star")[1].matches
    assert(#group == 3 and group[1].isWinner and group[1].name == win.name and group[1].type == "greed"
        and group[1].value == 91 and group[2] == a and group[3] == z and win.type == "need")
    assert(not page("pouch")[1].matches and #page("", true)[1].matches == 2)
    recent.winner, recent.winnerType, recent.winnerValue = "Star", nil, nil
    win.isWinner = nil
    recent.inspections = {Star = {atDrop = true, guid = "W"}, ["Star W"] = {atDrop = true, guid = "W"}}
    group = page("star", true)[1].matches
    assert(#group == 3 and group[1].name == "Star" and group[1].type == "need" and group[1].isWinner,
        "a verified alias contributes a single winner, including its known choice")
    recent.rolls[6] = {name = "Star", type = "greed", isWinner = true}
    group = page("star", true)[1].matches
    assert(#group == 2 and group[1] == a and group[2] == z,
        "a winner present in both spellings must not reappear as a losing Need")
    recent.winner, recent.rolls[6].type, recent.rolls[6].isWinner = "Other", "need", nil
    group = page("star", true)[1].matches
    assert(#group == 3 and group[2] == win, "prefer the full spelling of one confirmed losing vote")
    recent.inspections.Star.guid = "Different"
    assert(#page("star", true)[1].matches == 4, "shared first names alone do not prove identity")
end

do
    local run = {id = 6, startedAt = 1}
    local function drop(name, choice, other)
        return {done = true, visit = run, winner = name, rolls = {{name = name, type = choice}, other}}
    end
    local entries = {drop("Zed", "greed", {name = "Bob", type = "need"}), drop("Zed", "greed"),
        drop("Ada", "need"), drop("Bob", "need")}
    local stats = History.VisitStats({[day] = entries}, {day}, run, day)
    local wins = History.GroupWins(entries)
    assert(stats[1].name == "Bob" and stats[2].name == "Ada" and stats[3].name == "Zed",
        "visit totals rank Need before wins")
    assert(wins[1].name == "Zed" and wins[2].name == "Ada" and wins[3].name == "Bob",
        "group totals rank wins then names, regardless of Need")
end

do
    local function saved(guid) return {atDrop = true, guid = guid, links = {link}} end
    for _, winner in ipairs({"Bear", "Bear Frost"}) do
        local other = winner == "Bear" and "Bear Frost" or "Bear"
        local direct = {name = winner, type = "undecided", class = "MAGE", isWinner = true}
        local alias = {name = other, type = "need", class = "MAGE", isWinner = false}
        local entry = {done = true, t = 3, link = link, capture = "history", winner = winner, wonByPlayer = true,
            inspections = {[winner] = saved("A"), [other] = saved("A")}}
        local days = {[day] = {entry}}
        local function search(query, identity)
            return History.SearchPage(days, {day}, History.SearchTerms(query) or {}, 1, 10, nil, nil, true, identity)
        end
        local function mine(identity)
            return History.IsPlayerWin(entry, "Bear Frost", "Bear", "MAGE", "A", identity)
        end
        -- The winner can arrive separately while the archive retains only an earlier vote.
        entry.rolls, entry.winnerType, entry.winnerClass = {alias}, "need", "MAGE"
        History.NormalizeDays(days, function() return day end)
        for _, choice in ipairs({"need", "pass", "undecided"}) do
            alias.type = choice
            local wins, hits = History.GroupWins(days[day]), search("frost")
            assert(#wins == 1 and wins[1].needWon == 1 and #hits == 1 and not hits[1].participant)
            assert(mine(), "My wins lost a verified separate winner with only the other spelling in the roster")
            local vote, duplicate = History.WinnerVote(entry)
            if choice == "need" then
                assert(vote == alias and not duplicate)
            else
                assert(not vote and duplicate == alias, "a stale choice must not create another tooltip participant")
            end
            assert(History.WinnerResult(entry, vote).type == "need" and alias.type == choice)
        end
        entry.winnerType = nil
        assert(not History.WinnerResult(entry, History.WinnerVote(entry)).type and #search("frost") == 0,
            "an undecided participant cannot supply a missing winner choice")
        alias.type = "need"
        if winner == "Bear" then
            for _, identity in ipairs({false, "B"}) do
                assert(not mine(function(_, name) if name == other then return identity end end))
            end
            entry.inspections[other] = nil
            assert(not mine())
            entry.inspections[other] = saved("A")
            entry.wonByPlayer = false
            assert(not mine(), "a disputed separate win cannot be inferred from the roster")
            entry.wonByPlayer = true
            alias.class = "PRIEST"
            assert(not mine() and not History.WinnerVote(entry))
            alias.class = "MAGE"
            entry.rolls[2] = {name = "Bear Fire", type = "need", isWinner = true}
            assert(not mine(), "a conflicting marked winner must not be overridden")
            entry.rolls[2].isWinner = false
            entry.inspections["Bear Fire"] = saved("A")
            assert(not mine(), "two full spellings do not prove a unique identity")
            entry.inspections["Bear Fire"], entry.rolls[2] = nil, nil
        end
        entry.winnerClass = nil
        for _, rolls in ipairs({{direct, alias}, {alias, direct}}) do
            entry.rolls = rolls
            History.NormalizeDays(days, function() return day end)
            local wins = History.GroupWins(days[day])
            assert(#wins == 1 and wins[1].needWon == 1)
            local hits = search("frost")
            assert(#hits == 1 and not hits[1].participant and #search("") == 1,
                "Need search must retain the verified vote when the winner's own row is undecided")
            local vote, duplicate = History.WinnerVote(entry)
            assert(vote == alias and duplicate == direct)
            assert(mine(), "one verified winner in two spellings still counts as My wins")
            direct.type = "greed"
            vote, duplicate = History.WinnerVote(entry)
            assert(vote == direct and duplicate == alias and #search("") == 0 and mine(),
                "a recorded winner choice takes priority over an alias")
            direct.type, entry.winnerType = "undecided", "greed"
            assert(History.WinnerVote(entry) == direct and #search("") == 0 and mine(),
                "a corrected winner choice takes priority over an alias")
            entry.winnerType = nil
            for _, stale in ipairs({"undecided", "pass"}) do
                for _, need in ipairs({direct, alias}) do
                    local extra = need == direct and alias or direct
                    need.type, extra.type = "need", stale
                    vote, duplicate = History.WinnerVote(entry)
                    wins = History.GroupWins(days[day])
                    assert(#wins == 1 and wins[1].needWon == 1 and wins[1].pass == 0)
                    assert(vote == need and duplicate == extra and History.WinnerResult(entry, vote).type == "need"
                        and #search("frost") == 1 and mine(),
                        "a verified stale choice cannot hide the winner's Need or create a second player")
                end
            end
            direct.type, alias.type = "undecided", "need"
        end
        assert(not entry.winnerType and direct.type == "undecided" and alias.type == "need")
        if winner == "Bear" then
            local function disputed(identity)
                local vote, duplicate = History.WinnerVote(entry, identity)
                return not mine(identity) and vote == direct and not duplicate
            end
            for _, identity in ipairs({false, "B"}) do
                local function lookup(_, name) if name == other then return identity end end
                assert(disputed(lookup))
            end
            entry.inspections[other] = nil
            assert(disputed())
            entry.inspections[other] = saved("A")
            alias.class = "PRIEST"
            assert(disputed())
            alias.class = "MAGE"
            alias.isWinner = true
            assert(not mine() and not History.WinnerVote(entry), "two marked winners cannot form a pair")
            alias.isWinner = false
            direct.isWinner = false
            assert(not mine() and not History.WinnerVote(entry), "a native non-winner cannot claim a second vote")
            direct.isWinner = true
            entry.inspections["Bear Fire"] = saved("A")
            entry.rolls[3] = {name = "Bear Fire", type = "need"}
            assert(disputed(), "a second full spelling disputes the pair")
        end
    end
end

local function dateKey(timestamp)
    assert(timestamp < 1000)
    return day
end

do
    local oldDay = "2026-11-13"
    local visit = {id = 1, name = "Алый Монастырь"}
    local localized = {
        link = "|cffa335ee|Hitem:998::::::::|h[Épée % (赤龍)]|h|r",
        winner = "Ёж-Тест",
        visit = visit,
        sourceName = "Mograine",
    }
    local newest = {link = link, winner = "Newest"}
    local oldest = {link = link, winner = secret}
    local days = {[oldDay] = {oldest, localized}, [day] = {newest}}
    local keys = {oldDay, day}
    local memo = setmetatable({}, {__mode = "k"})
    local function search(query, first, limit, include)
        return History.SearchPage(days, keys, assert(History.SearchTerms(query)), first or 1, limit or 60, include, memo)
    end
    assert(not History.SearchTerms("  \t\n") and not History.SearchTerms(secret))
    local results, more = search("éPÉE % 赤龍 ёЖ монастырь MOGRAINE")
    assert(not more and #results == 1 and results[1].entry == localized and results[1].day == oldDay)
    assert(search(" [Épée % (赤龍)] ")[1].entry == localized, "the displayed item label can be pasted with its brackets")
    assert(search(" " .. localized.link .. " ")[1].entry == localized, "a copied hyperlink should use its item title")
    for _, space in ipairs({"\194\160", "\226\128\137", "\226\128\175", "\227\128\128", "\226\128\139", "\239\187\191"}) do
        assert(not History.SearchTerms(space .. " " .. space), "Unicode spaces alone should not start a search")
        assert(search(space .. localized.link .. space)[1].entry == localized)
        assert(search(space .. "赤龍" .. space .. "ЁЖ" .. space)[1].entry == localized)
    end
    for _, pasted in ipairs({localized.link, "|cnIQ2:|Hitem:998|h[Épée % (赤龍)]|h|r",
            "|Hitem:998|h[Épée % (赤龍)]|h", "[Épée % (赤龍)]"}) do
        assert(search("ёж " .. pasted .. " mograine")[1].entry == localized)
        assert(search(pasted .. " ёж")[1].entry == localized and search("ёж " .. pasted)[1].entry == localized)
        assert(#search(pasted .. " nothere") == 0, "pasting an item must preserve other terms")
    end
    assert(#search("|Hitem:0|h[Épée % (赤龍)]|h ёж") == 0, "invalid item links must not match")
    assert(#search("É[pée]") == 0, "brackets inside a word stay literal")
    local repeated = History.SearchTerms(string.rep("Ёж ", 100) .. "ёж Mograine")
    assert(#repeated == 2, "duplicate terms should be evaluated once per entry")
    assert(#search("[Épée") == 0, "do not strip unmatched punctuation from ordinary queries")
    assert(#search("a335ee") == 0 and #search("item:998") == 0 and #search("secret") == 0)
    assert(#search("small pouch", 1, 60, function(entry) return entry == oldest end) == 1)
    results, more = search("POUCH", 1, 1)
    assert(more and #results == 1 and results[1].entry == newest and results[1].day == day)
    results, more = search("pouch", 2, 1)
    assert(not more and #results == 1 and results[1].entry == oldest and results[1].day == oldDay)
    localized.winner = "Updated"
    assert(#search("ёж") == 0 and search("updated")[1].entry == localized)
    localized.sourceName = "Renault"
    localized.visit.name = "Стратхольм"
    assert(#search("mograine") == 0 and #search("монастырь") == 0)
    assert(search("renault СТРАТ")[1].entry == localized)
    localized.link = link
    assert(#search("épée") == 0 and search("pouch updated")[1].entry == localized)
    localized.winner = "Łukasz"
    localized.visit.name = "Góra Żółci"
    localized.link = "|Hitem:998|h[Červený meč]|h"
    local result = search("łukasz gÓra żÓŁCI červený MEČ")
    assert(#result == 1 and result[1].entry == localized, "search folds Latin Extended-A letters across names and items")
    assert(#search("lukasz") == 0 and #search("cerVeny") == 0, "case-insensitive search must preserve accents")
    localized.winner = "ЇЖАК-Ґалич"
    localized.visit.name = "ПІДЗЕМЕЛЛЯ"
    localized.link = "|Hitem:998|h[ЄДНІСТЬ]|h"
    localized.sourceName = "ПАЎЛЮК ЂОРЂЕ Ӏ"
    result = search("їжак-ґалич підземелля єдність паўлюк ђорђе ӏ")
    assert(#result == 1 and result[1].entry == localized,
        "search folds Cyrillic across player, item, dungeon and drop source")
    assert(#search("іжак-галич") == 0, "Cyrillic case folding must preserve distinct letters")
    localized.link = "|Hitem:998|h[Große Axt]|h"
    localized.winner = "WEIẞ"
    assert(#search("GROẞE weiß підземелля") == 1 and #search("große WEIẞ") == 1,
        "German sharp S matches in both directions alongside other alphabets")
    assert(#search("grosse") == 0 and #search("weiss") == 0, "sharp S remains distinct from ss")
end

local live = {link = link, t = 20, rolls = {}, done = false}
local charDB = {days = {[day] = {live}}}
assert(not History.Import(charDB, dateKey))
assert(not charDB.importedInspector)

local first = {
    link = link,
    t = 10,
    done = true,
    winner = "Маг-Реалм",
    rolls = {
        {name = "|cff69ccf0|Hplayer:Маг-Реалм:123|h[Маг-Реалм]|h|r", type = "greed", value = "99"},
        {name = "Другой", type = "pass"},
        {name = "Invalid", type = "bad"},
        {name = secret, type = "need", value = 100},
    },
}
local second = {link = link, t = 10, winner = "NobodyKnown", done = true, rolls = {}}
local unclosed = {link = link, t = 21, rolls = {{name = "ClothDude", type = "need"}}}
local upstream = {
    days = {
        [day] = {
            first,
            second,
            unclosed,
            {link = "pasted fake item", t = 22},
            {link = link, t = 0/0},
            {link = link, t = 1001},
        },
        garbage = {{link = link, t = 14}},
    },
}
assert(History.Import(charDB, upstream, dateKey))
local entries = charDB.days[day]
assert(#entries == 4)
assert(entries[1].legacy and entries[1].done and entries[1].winner == "Маг-Реалм")
assert(entries[1].winnerType == "greed" and entries[1].winnerValue == 99)
assert(#entries[1].rolls == 2)
assert(entries[1].rolls[1].name == "Маг-Реалм")
assert(entries[2].winnerType == nil and entries[2].winnerValue == nil)
assert(entries[3] == live)
assert(entries[4].legacy and not entries[4].done and entries[4].rolls[1].type == "need")
entries[1].rolls[1].value = 42
assert(first.rolls[1].value == "99")
assert(not History.Import(charDB, upstream, dateKey))
assert(#charDB.days[day] == 4)

local emptyDB = {days = {}}
assert(not History.Import(emptyDB, {days = {}}, dateKey))
assert(not emptyDB.importedInspector)
assert(not History.Import(emptyDB, {days = {[day] = {{link = "invalid", t = 12}}}}, dateKey))
assert(History.Import(emptyDB, upstream, dateKey))
assert(#emptyDB.days[day] == 3)
local ambigDB = {days = {}}
assert(History.Import(ambigDB, {days = {[day] = {{
    link = link, t = 22, winner = "Same", rolls = {
        {name = "Same", type = "need", value = 100},
        {name = "|cff69ccf0Same|r", type = "pass"},
    },
}}}}, dateKey))
assert(ambigDB.days[day][1].winnerType == nil)
assert(not History.IsPlayerWin(ambigDB.days[day][1], "Same Surname", "Same"),
    "duplicate imported bare names cannot identify the current character")
local linkedDB = {days = {}}
local winnerLink = "|Hplayer:Same-RealmA:123|h[Same]|h"
local otherLink = "|Hplayer:Same-RealmB:124|h[Same]|h"
assert(History.Import(linkedDB, {days = {[day] = {{
    link = link, t = 23, winner = winnerLink,
    rolls = {
        {name = winnerLink, type = "need", value = "97"},
        {name = otherLink, type = "greed", value = "99"},
    },
}}}}, dateKey))
local linkedWin = linkedDB.days[day][1]
assert(linkedWin.winner == "Same-RealmA" and linkedWin.rolls[2].name == "Same-RealmB",
    "import must preserve different player identities even if chat displays the same label")
assert(linkedWin.winnerType == "need" and linkedWin.winnerValue == 97)
assert(History.IsPlayerWin(linkedWin, "Same-RealmA", "Same"))
assert(not History.IsPlayerWin(linkedWin, "Same-RealmB", "Same"))
assert(History.IsPlayerWin(entries[1], "Маг-Реалм", "Маг"),
    "an unambiguous imported full name should match")
assert(History.IsPlayerWin({done = true, legacy = true, winner = "Self"}, "Self Surname", "Self"),
    "a unique bare name remains usable in older imports")
assert(not History.IsPlayerWin({done = true, ambiguous = true, winner = "Self"}, "Self Surname", "Self"))
assert(not History.IsPlayerWin({done = true, allpassed = true, winner = "Self Surname"}, "Self Surname", "Self"))
assert(not History.IsPlayerWin({done = true, winner = "Self Surname", rolls = {
    {name = "Self Surname"}, {name = "Self Surname"},
}}, "Self Surname", "Self"))
assert(History.IsPlayerWin({done = true, winner = "Self Surname", rolls = {
    {name = "Self Surname"}, {name = "Self Other"},
}}, "Self Surname", "Self"), "a distinct full name resolves a first-name collision")
assert(not History.IsPlayerWin({done = true, winner = "Self", rolls = {
    {name = "Self Other"},
}}, "Self Surname", "Self"))
assert(not History.IsPlayerWin({done = true, winner = "Self", winnerClass = "MAGE"},
    "Self Surname", "Self", "PALADIN"), "a known different class rules out a bare-name match")
assert(not History.IsPlayerWin({done = true, winner = "Self", rolls = {{name = "Self", class = "MAGE"}}},
    "Self Surname", "Self", "PALADIN"))
assert(History.IsPlayerWin({done = true, winner = "Self", winnerClass = "PALADIN"},
    "Self Surname", "Self", "PALADIN"))
do
    local win = {done = true, winner = "Self Surname", winnerClass = "MAGE"}
    local function mine(guid)
        return History.IsPlayerWin(win, "Self Surname", "Self", "PALADIN", "Player-1", function() return guid end)
    end
    assert(not mine(), "a full name cannot override a class conflict")
    win.winnerClass = "PALADIN"
    win.inspections = {["Self Surname"] = {atDrop = true, guid = "Player-2"}}
    assert(not mine(), "a stored inspection can rule out an otherwise identical winner after reload")
    assert(mine("Player-1") and not mine(false), "prefer current bindings and reject explicit ambiguity")
    win.inspections["Self Surname"].atDrop = nil
    assert(mine() and not mine("Player-2"), "only at-drop inspections are evidence of the original winner")
    win.rolls = {{name = "Self Surname", class = "MAGE", type = "need"}}
    assert(not mine())
    win.winner, win.rolls[1].class, win.rolls[1].type = "Self", "PALADIN", "pass"
    assert(not mine(), "a short winner name cannot claim the full participant's Pass")
    win.capture, win.rolls[1].type, win.rolls[1].isWinner = "history", "need", false
    assert(not mine(), "a short name cannot turn a confirmed non-winner into the winner")
    win.rolls = {{name = "Self", isWinner = true}, {name = "Self Other"}}
    assert(mine("Player-1") and not mine() and not mine("Player-2"),
        "a unique matching GUID resolves a short winner name even with another surname")
end

assert(not History.IsPlayerWin({done = true, winner = "Self", winnerClass = "MAGE"},
    "Self", nil, "PALADIN"), "a full-name API returning only a first name cannot override a class mismatch")
assert(not History.IsPlayerWin({done = true, winner = "Self", rolls = {{name = "Self Other"}}},
    "Self", nil, "PALADIN"), "a missing short name cannot turn a bare winner into a confirmed full name")
assert(History.IsPlayerWin({done = true, winner = "Self Surname", rolls = {{name = "Self Other"}}},
    "Self Surname", nil, "PALADIN"), "an actual full name remains distinct when the short name is unavailable")

do
    Constants = {CharacterNameSeparatorConsts = {CHARACTERNAME_SURNAME_SEPARATOR = ". "}}
    assert(not History.IsPlayerWin({done = true, winner = "Self", rolls = {{name = "Self. Another"}}},
        "Self. Surname", "Self"), "a custom separator cannot hide a namesake from My wins")
    assert(History.IsPlayerWin({done = true, winner = "Self", rolls = {{name = "Self. Surname"}}},
        "Self. Surname", "Self"))
    assert(History.IsPlayerWin({done = true, winner = "Self", rolls = {{name = "SelfX Another"}}},
        "Self. Surname", "Self"), "the separator is literal, not a Lua pattern")
    Constants = nil
end
local sparseDB = {days = {}}
local sparseEntry = {
    link = link, t = 22, winner = "Winner",
    rolls = {[1] = {name = "Other", type = "pass"}, [3] = {name = "Winner", type = "need", value = "94"}},
}
local sparseUpstream = {days = {[day] = {[1] = first, [3] = sparseEntry, junk = second}}}
assert(History.Import(sparseDB, sparseUpstream, dateKey))
assert(#sparseDB.days[day] == 2 and #sparseDB.days[day][2].rolls == 2)
assert(sparseDB.days[day][2].winnerValue == 94 and sparseDB.days[day][2].winnerType == "need")
assert(sparseUpstream.days[day][2] == nil and sparseEntry.rolls[2] == nil)
assert(not History.Import(sparseDB, sparseUpstream, dateKey), "sparse import stays one-time")

local visits = History.NewVisits(charDB)
assert(visits:Get() == nil)
assert(visits:Update(nil, nil, 30, false) == nil)
local library = assert(visits:Update(189, "Library", 31))
assert(visits:Get() == library and library.id == 1 and library.startedAt == 31)
assert(visits:Update(189, "Library", 32) == library)
local reload = History.NewVisits(charDB)
assert(reload:Update(189, "Library", 33, true) == library)
assert(reload:Update(nil, nil, 34) == nil and reload:Get() == nil)
local returned = assert(reload:Update(189, "Library", 35))
assert(returned.id == 2 and returned.startedAt == 35)
local login = History.NewVisits(charDB)
local logged = assert(login:Update(189, "Library", 36, false))
assert(logged.id == 3 and logged.startedAt == 36)
local changed = assert(login:Update(189, "Armory", 37))
assert(changed.id == 4 and changed.name == "Armory")
assert(login:Update(secret, "Cathedral", 38) == nil)
assert(library.name == "Library" and library.startedAt == 31)

local oldState = {currentVisit = {id = 14, instanceID = 189, name = "Library", startedAt = 31}}
assert(History.NewVisits(oldState):Update(189, "Library", 32, true).id == 14)
assert(History.NewVisits(oldState):Update(nil, nil, 33, true) == nil)
assert(History.NewVisits(oldState):Update(189, "Library", 34, false).id == 15)

local archivedVisit = {id = 19, name = "Library", startedAt = 15}
local archivedDays = {[day] = {
    {link = link, t = 20, visit = archivedVisit},
    {link = link, t = 21, visit = {id = "200", name = "Armory", startedAt = 16}},
    {link = link, t = 22, visit = {id = math.huge, name = "Armory", startedAt = 17}},
    {link = link, t = 23, visit = {id = 999, name = "Armory", startedAt = 30}},
    {link = link, t = 24, visit = {id = 1e100, name = "Armory", startedAt = 17}},
}}
local maxArchivedVisit = History.NormalizeDays(archivedDays, dateKey)
assert(maxArchivedVisit == archivedVisit.id, "only valid historical visits can advance the visit counter")
for _, lastID in ipairs({false, 2, 30, 1e100}) do
    local restored = {days = archivedDays, lastVisitID = lastID}
    local resumed = History.NewVisits(restored, maxArchivedVisit):Update(189, "Library", 32, true)
    assert(resumed.id == (lastID == 30 and 31 or 20),
        "a restored history must not reuse an archived dungeon visit ID")
end
local staleVisit = {id = 7, instanceID = 189, name = "Library", startedAt = 10}
assert(History.NewVisits({currentVisit = staleVisit}, maxArchivedVisit):Update(189, "Library", 32, true).id == 20,
    "a restored current visit older than the archive cannot be resumed")
local currentVisit = {id = 20, instanceID = 189, name = "Library", startedAt = 30}
assert(History.NewVisits({currentVisit = currentVisit}, maxArchivedVisit):Update(189, "Library", 32, true) == currentVisit,
    "an intact saved current visit still resumes after reloading")
assert(History.NewVisits({currentVisit = currentVisit, lastVisitID = 21}, maxArchivedVisit)
    :Update(189, "Library", 32, true).id == 22, "a visit older than the last assigned ID cannot resume")
local exhausted = History.NewVisits({lastVisitID = 2 ^ 53 - 2}, maxArchivedVisit)
assert(exhausted:Update(189, "Library", 31, false).id == 2 ^ 53 - 1)
assert(not exhausted:Update(189, "Armory", 32, false), "allocating past Lua's exact range must not reuse an ID")

local winner = {link = link, winner = "Bear Dillinger", t = 120, legacy = true, rolls = {
    {name = "Bear Dillinger"}, {name = "Other Player"}, {name = "Self"},
    {name = "Same First"}, {name = "Same Second"}, {name = "Self Surname"}, {name = "Cross-Realm"},
}}
local other = {link = link, winner = "Bear Another", t = 120, legacy = true}
local outside = {link = link, winner = "Bear Dillinger", t = 140, legacy = true}
local loot = {link = link, who = winner.winner}
local run = {
    started = 100, last = 119, loot = {loot},
    party = {Bear = "DRUID", Other = "MAGE", Same = "MAGE", Cross = "DRUID"},
}
local savedDays = {[day] = {winner, other, outside}}
local function identity(value) return value:match("|H(item:[^|]+)|h") end
local colors = {DRUID = true, MAGE = true, PRIEST = true}
do
    local mine = {link = link, winner = "Bear Dillinger", t = 118, legacy = true, rolls = {{name = "Bear Dillinger"}}}
    local function recover()
        return History.RecoverClasses({[day] = {mine}}, {runLog = {run}}, identity, colors,
            "Bear", "MAGE", "Bear Dillinger")
    end
    assert(recover() == 1)
    assert(mine.winnerClass == "MAGE" and mine.rolls[1].class == "MAGE" and not mine.verifiedWinnerClass,
        "a party member's short name must not override your full identity")
    mine.winnerClass, mine.verifiedWinnerClass, mine.rolls[1].class = "DRUID", "DRUID", "DRUID"
    assert(recover() == 1 and mine.winnerClass == "MAGE" and mine.rolls[1].class == "MAGE"
        and not mine.verifiedWinnerClass, "remove past false warnings on your own imported wins")
    assert(recover() == 0)
end
local sparseRun = {started = 100, last = 119, loot = {[1] = loot, [3] = loot}, party = run.party}
assert(History.RecoverClasses(savedDays, {runLog = {[1] = run, [3] = run}}, identity, colors) == 0,
    "a gap in Atlas run history must not hide a second matching run")
assert(History.RecoverClasses(savedDays, {runLog = {sparseRun}}, identity, colors) == 0,
    "a gap in Atlas drops must not hide a second matching item")
sparseRun.loot = {[3] = loot, metadata = loot}
local sparseWinner = {link = link, winner = winner.winner, t = 118, legacy = true}
assert(History.RecoverClasses({[day] = {sparseWinner}}, {runLog = {[3] = sparseRun, metadata = run}}, identity, colors) == 1)
assert(sparseWinner.verifiedWinnerClass == "DRUID", "only numeric Atlas rows should participate in matching")
assert(History.RecoverClasses(savedDays, {runLog = {run, run}}, identity, colors) == 0)
assert(History.RecoverClasses(savedDays, {runLog = {run}}, identity, colors, "Self", "PRIEST", "Self Surname") == 1)
assert(winner.winnerClass == "DRUID" and not other.winnerClass and not outside.winnerClass)
assert(winner.verifiedWinnerClass == "DRUID" and not other.verifiedWinnerClass and not outside.verifiedWinnerClass)
assert(winner.rolls[1].class == "DRUID" and winner.rolls[2].class == "MAGE" and not winner.rolls[3].class)
assert(not winner.rolls[4].class and not winner.rolls[5].class)
assert(winner.rolls[6].class == "PRIEST")
assert(not winner.rolls[7].class)
assert(History.RecoverClasses(savedDays, {runLog = {run}}, identity, colors) == 0)
assert(History.RecoverClasses(savedDays, {runLog = {run, run}}, identity, colors) == 1)
assert(winner.winnerClass == "DRUID" and not winner.verifiedWinnerClass,
    "new positive ambiguity should revoke the warning without erasing the displayed class")

local duplicateA = {link = link, winner = "Bear Dillinger", t = 118, legacy = true}
local duplicateB = {link = link, winner = "Bear Dillinger", t = 119, legacy = true}
assert(History.RecoverClasses({[day] = {duplicateA, duplicateB}}, {runLog = {run}}, identity, colors) == 0)
assert(not duplicateA.winnerClass and not duplicateB.winnerClass)
assert(not duplicateA.verifiedWinnerClass and not duplicateB.verifiedWinnerClass)

local noWinnerRoll = {link = link, winner = "Bear Dillinger", t = 118, legacy = true, rolls = {{name = "Bear Another"}}}
assert(History.RecoverClasses({[day] = {noWinnerRoll}}, {runLog = {run}}, identity, colors) == 0)
assert(not noWinnerRoll.winnerClass and not noWinnerRoll.rolls[1].class)
assert(not noWinnerRoll.verifiedWinnerClass)

local shortWinner = {link = link, winner = "Bear", t = 118, legacy = true,
    rolls = {{name = "Bear"}, {name = "Bear Another"}}}
local shortRun = {started = 100, last = 119, loot = {{link = link, who = "Bear"}}, party = {Bear = "DRUID"}}
assert(History.RecoverClasses({[day] = {shortWinner}}, {runLog = {shortRun}}, identity, colors) == 0)
assert(not shortWinner.verifiedWinnerClass and not shortWinner.rolls[1].class,
    "a bare roster name must be unique even when the roster key matches literally")

assert(History.RecoverClasses({[day] = {shortWinner}}, {runLog = {shortRun}}, identity, colors,
    "Bear", "PRIEST", "Bear") == 0, "a bare full-name result must not assign your class to an ambiguous winner")
assert(not shortWinner.winnerClass and not shortWinner.rolls[1].class)

local linkedAtlasWinner = {link = link, winner = "Same-RealmA", t = 118, legacy = true,
    rolls = {{name = "Same-RealmA"}, {name = "Same-RealmB"}}}
local linkedAtlasRun = {started = 100, last = 119, party = {["Same-RealmA"] = "DRUID", ["Same-RealmB"] = "MAGE"},
    loot = {{link = link, who = "|cff69ccf0" .. winnerLink .. "|r"}, {link = link, who = otherLink}}}
assert(History.RecoverClasses({[day] = {linkedAtlasWinner}}, {runLog = {linkedAtlasRun}}, identity, colors) == 1,
    "Atlas loot captured from chat can store a player hyperlink rather than a bare name")
assert(linkedAtlasWinner.verifiedWinnerClass == "DRUID" and linkedAtlasWinner.rolls[2].class == "MAGE",
    "identical link labels must not create a duplicate match or change either player identity")

local mismatched = {link = link, winner = "Bear Dillinger", t = 118, legacy = true, winnerClass = "MAGE"}
assert(History.RecoverClasses({[day] = {mismatched}}, {runLog = {run}}, identity, colors) == 0)
assert(not mismatched.verifiedWinnerClass)

local validVisit = {id = 8, name = "Library", startedAt = 8}
local validRoll = {name = "Self", class = "PALADIN", type = "transmog", value = 95}
local savedSnapshot = {at = 9, links = {[1] = link, [2] = false}, empty = {[1] = true, [2] = true}}
local damaged = {
    link = link, t = 11, done = "false", winner = 12, winnerValue = 200, sourceName = "|bad",
    rolls = {"corrupt", {name = "Invalid", type = "bad"}, [6] = validRoll},
    visit = {id = 0, name = "Library", startedAt = 9},
    inspections = {Self = savedSnapshot, Other = 12},
}
local intact = {link = link, t = 12, visit = validVisit, rolls = {{name = "Self", type = "undecided"}}}
local damagedRows = {false, damaged, {link = link, t = 1001}, ["bad"] = {}, [9] = intact}
damaged.winnerType, intact.winnerType = "pass", "undecided"
local damagedDays = {[day] = damagedRows, ["wrong-key"] = {}, ["2026-02-30"] = {intact}, [17] = true}
History.NormalizeDays(damagedDays, dateKey)
assert(damagedDays[day] == damagedRows and #damagedRows == 2)
assert(not damaged.winnerType and not intact.winnerType, "a pass or undecided choice cannot win")
assert(damagedRows[1] == damaged and damagedRows[2] == intact and intact.visit == validVisit)
assert(not damagedDays["wrong-key"] and not damagedDays["2026-02-30"] and not damagedDays[17])
assert(not damaged.done and not damaged.winner and not damaged.winnerValue and not damaged.sourceName and not damaged.visit)
assert(#damaged.rolls == 1 and damaged.rolls[1] == validRoll and intact.rolls[1].type == "undecided")
assert(damaged.inspections.Self == savedSnapshot and not damaged.inspections.Other)
assert(savedSnapshot.links[1] == link and not savedSnapshot.links[2])
assert(not savedSnapshot.empty[1] and savedSnapshot.empty[2] and savedSnapshot.count == 2)
History.NormalizeDays(damagedDays, dateKey)
assert(damagedDays[day] == damagedRows and damagedRows[1] == damaged and damaged.rolls[1] == validRoll)

local earlier = "2026-11-13"
local movedFirst = {link = link, t = 51, rolls = {}}
local movedLater = {link = link, t = 53, rolls = {}}
local existing = {link = link, t = 52, rolls = {}}
local destination = {existing}
local timezoneDays = {[earlier] = {movedFirst, movedLater}, [day] = destination}
History.NormalizeDays(timezoneDays, dateKey)
assert(not timezoneDays[earlier] and timezoneDays[day] == destination)
assert(destination[1] == movedFirst and destination[2] == existing and destination[3] == movedLater)
local unsorted = {movedLater, existing, movedFirst}
History.NormalizeDays({[day] = unsorted}, dateKey)
assert(unsorted[1] == movedFirst and unsorted[2] == existing and unsorted[3] == movedLater)
assert(not History.IsPlayerWin({done = true, winner = "Self", rolls = {
    {name = "Self", class = "PALADIN"}, {name = "Self Surname", class = "PALADIN"},
}}, "Self Surname", "Self", "PALADIN"), "two matching records cannot identify a bare-name winner")
do
    local db = {}
    local groups = History.NewGroups(db)
    assert(not groups.id)
    assert(not groups:Join(1, secret, {1}, 10))
    assert(not groups:Join(1, "Party-A", {2}, 10))
    assert(groups:Join(1, "Party-A", {1}, 10))
    assert(not groups:Join(1, "Party-A", {1}, 11))
    assert(groups:At(11) == 1 and not groups:At(10))
    groups = History.NewGroups(db, 1)
    assert(not groups:Join(1, "Party-A", {1}, 12) and groups:At(11) == 1)
    groups:Leave(1, "Party-B")
    assert(not groups:Join(1, "Party-A", {1}, 12))
    groups:Leave(1, "Party-A")
    assert(groups.id == 1 and groups:Join(1, "Party-A", {1}, 12))
    assert(groups.id == 2 and not groups:At(11))
    LE_PARTY_CATEGORY_INSTANCE = 2
    assert(groups:Join(2, "Party-C", {1, 2}, 13))
    assert(not groups:Join(1, "Party-A", {1, 2}, 14))
    assert(groups.id == 3)
    local damaged = {recentGroup = {id = 2, guid = secret, category = "1"}}
    groups = History.NewGroups(damaged, 7)
    assert(not groups.id and groups:Join(1, "Party-X", {1}, 16) and groups.id == 8)
    assert(groups:Join(1, "Party-Y", {1}, secret))
    groups:ObserveClock(secret)
    assert(not groups:At(19))
    groups:ObserveClock(20)
    assert(not groups:At(19) and not groups:At(secret) and groups:At(21) == 9)
    groups:ObserveClock(2)
    assert(groups:At(3) == 9)
    local early, late = {groupID = 9, t = 2}, {groupID = 9, t = 3}
    groups:Add(late)
    groups:Add({groupID = 7, t = 2})
    groups:Add(early)
    assert(#groups.rows == 2 and groups.rows[1] == early and groups.rows[2] == late)
    local tied = {groupID = 9, t = 2}
    groups:Add(tied)
    local entries = {early, late}
    History.InsertChronological(entries, tied)
    for _, rows in ipairs({groups.rows, entries}) do
        assert(#rows == 3 and rows[1] == early and rows[2] == tied and rows[3] == late,
            "equal timestamps preserve arrival order in both the group and the day")
    end
    groups:Remove(tied)
    groups:Remove(early)
    assert(#groups.rows == 1 and groups.rows[1] == late)
end
print("History tests passed")
