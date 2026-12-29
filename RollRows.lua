local _, ns = ...
local display = ns.RollDisplay
local Label = display.Label
local finite = ns.IsFiniteNumber
local isSecret = issecretvalue or function() return false end

function ns.CreateRollRows(ui, pendingItems, L, ROW_H, ParticipantGUID, IsActive, ContextText)
    local STATUS_WIDTH = 137
    local ALERT = { size = 8, itemGap = 3, rollGap = 5, mask = "Interface\\CharacterFrame\\TempPortraitAlphaMask" }
    local SHORT_CHOICES = ns.Locale.Labels({
        greed = {"Greed", "Алчность"}, pass = {"Pass", "Отказ"},
        disenchant = {"DE", "Расп."}, transmog = {"TM", "Обл."},
    })
    local OTHER_CHOICES = { "greed", "pass", "disenchant", "transmog" }
    local UNDECIDED_ORDER = 6
    local needPriority = { incompatible = 1, atypical = 2 }

    local TYPE_INFO = display.Choices

    local function CheckGear(e, r, class, rollType)
        class = class or r.class
        rollType = rollType or r.type
        if e.ambiguous or rollType ~= "need" or not class then return end
        if e.legacy and (r.name ~= e.winner or e.winnerType ~= "need" or class ~= e.verifiedWinnerClass) then return end
        return pendingItems:ClassifyGear(e.link, class, rollType, r.level)
    end

    function ui.RollText(rollType, value)
        return display.ChoiceText(rollType, value) or Label("Result unavailable", "Результат неизвестен")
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
            local right = ui.RollText(r.type, r.value)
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

    function ui.ShowTooltip(owner, e)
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

    function ui.ReleaseTooltip(owner)
        if GameTooltip:IsOwned(owner) then GameTooltip:Hide() end
    end

    function ui.MakeRow(parent, width, fromMain)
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
        b.warningHint = CreateFrame("Frame", nil, b)
        b.warningHint:SetAllPoints(b.alert)
        b.warningHint:SetMouseMotionEnabled(true)
        b.warningHint:SetScript("OnEnter", function(self)
            GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
            display.ExplainWarning(GameTooltip, self.kind)
            ns.Appearance.StyleTooltip(GameTooltip, 1)
            GameTooltip:Show()
        end)
        b.warningHint:SetScript("OnLeave", ui.ReleaseTooltip)
        b.warningHint:SetScript("OnHide", ui.ReleaseTooltip)
        b.warningHint:Hide()
        b.left = ns.Appearance.Text(b, nil, "OVERLAY", "GameFontNormalSmall")
        b.left:SetJustifyH("LEFT")
        b.left:SetWordWrap(false)
        b:SetHighlightTexture("Interface\\Buttons\\WHITE8X8")
        b:GetHighlightTexture():SetVertexColor(1, 1, 1, 0.08)
        b:SetScript("OnEnter", function(self)
            ui.hoverRow = self
            if self.entry then ui.ShowTooltip(self, self.entry) end
        end)
        local function leaveRow(self)
            if ui.hoverRow == self then ui.hoverRow = nil end
            ui.ReleaseTooltip(self)
        end
        b:SetScript("OnLeave", leaveRow)
        b:SetScript("OnHide", leaveRow)
        display.TrackLeftPress(b, function(self)
            return {entry = self.entry, link = self.entry and self.entry.link,
                memberGUID = ns.InspectMemberGUID(self.displayedPlayer, self.displayedClass, self.displayedGUID),
                grouped = self.grouped, player = self.displayedPlayer, class = self.displayedClass, guid = self.displayedGUID}
        end)
        b:SetScript("OnClick", function(self, button)
            local press = display.TakeLeftPress(self, button)
            if not self.entry then return end
            local target = press and press.target
            if press and (press.cancelled or self.entry ~= target.entry or self.entry.link ~= target.link) then return end
            if IsShiftKeyDown() then
                ChatEdit_InsertLink(self.entry.link)
            else
                if target and (self.grouped ~= target.grouped or self.displayedPlayer ~= target.player or self.displayedClass ~= target.class) then return end
                if self.grouped then return self:toggleGroup() end
                ui.toggleDetails(self.entry, self.fromMain, self, target)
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
                return ui.RollText(choice, score), CheckGear(e, alias, winnerClass, choice), e.winner, winnerClass
            end
            if not winnerInRolls and e.winnerType == "need" then
                winnerWarning = CheckGear(e, { name = e.winner, type = "need", class = winnerClass })
            end
            return ui.RollText(e.winnerType, e.winnerValue), winnerWarning, e.winner, winnerClass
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
            local label = row.matchChild and name or display.ShortName(name, row.entry.rolls)
            row.extendedName = label ~= display.ShortName(name)
            if not row.fromMain then
                local extra = (row.matchChild or row.extendedName) and 62 or 0
                row.player:SetWidth(60 + extra)
            end
            ns.Appearance.SetText(row.player, display.ColoredName(label, class))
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

    function ui.ResultFor(entry, participant)
        if not participant then return StatusText(entry) end
        for _, roll in ipairs(entry.rolls) do
            if roll == participant and entry.done and not entry.ambiguous then
                return ui.RollText(roll.type, roll.value), CheckGear(entry, roll), roll.name, roll.class
            end
        end
    end

    function ui.FillRow(row, e, caption, participant)
        local changed = row.entry ~= e
        row.entry = e
        row.participant = participant
        local icon = ItemIcon(e.link)
        row.icon:SetTexture(icon or "Interface\\Icons\\INV_Misc_QuestionMark")
        row.icon:SetShown(not row.matchChild)
        local r, g, b
        if ui.db.tintItems and not row.matchChild then r, g, b = e.link:match("|c%x%x(%x%x)(%x%x)(%x%x)") end
        if r then
            row.rim:SetColorTexture(tonumber(r, 16)/255, tonumber(g, 16)/255, tonumber(b, 16)/255, 0.85)
        end
        row.rim:SetShown(r ~= nil)
        local live = IsActive(e)
        local won = not participant and e.done and e.winner and ns.IsMyWin(e)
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
        local iconsOnly = row.fromMain and ui.db.compactItems
        row.left:SetShown(not iconsOnly)
        if not iconsOnly then ns.Appearance.SetText(row.left, caption or e.link) end
        local status, warning, name, class
        if row.grouped then
            status = row.grouped
        else
            status, warning, name, class = ui.ResultFor(e, participant)
        end
        row.displayedPlayer, row.displayedClass = name, class
        row.displayedGUID = name and ui.capture:GetParticipantGUID(e, name)
        local alertColor = display.WarningColors[warning]
        if row.warningHint.kind ~= warning or changed then ui.ReleaseTooltip(row.warningHint) end
        row.warningHint.kind = warning
        row.warningHint:SetShown(alertColor ~= nil)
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
        if alertColor then
            itemInset = false
        elseif name then
            itemInset = "result"
        end
        if row.itemInset ~= itemInset then
            row.itemInset = itemInset
            row.left:ClearAllPoints()
            row.left:SetPoint("LEFT", row.icon, "RIGHT", 4, 0)
            if itemInset == "result" then
                row.left:SetPoint("RIGHT", row.right, "LEFT", -3, 0)
            elseif itemInset then
                row.left:SetPoint("RIGHT", row, "RIGHT", -itemInset, 0)
            else
                row.left:SetPoint("RIGHT", row.alert, "LEFT", -ALERT.itemGap, 0)
            end
            row.alert:SetShown(alertColor ~= nil)
        end
        row:Show()
    end

    function ui.ReleaseRows(rows, first)
        for i = first, #rows do
            local row = rows[i]
            row.entry, row.participant, row.displayedGUID = nil, nil, nil
            row.displayedPlayer, row.displayedClass, row.grouped, row.matchChild = nil, nil, nil, nil
            if row.leftPress then row.leftPress.cancelled, row.leftPress.target = true, nil end
            row:Hide()
        end
    end
end
