local ADDON, ns = ...
local Label = ns.RollDisplay.Label
local finite = ns.IsFiniteNumber
local isSecret = issecretvalue or function() return false end

function ns.CreateItemTooltips(details, pendingItems)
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
        return ok and not isSecret(copper) and copper == nil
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
        local loaded, vendorPending, auctionPending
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
                    if self == droppedTooltip then auctionPending = AddSalePrices(self, link, vendor) end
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
                local _, full = pendingItems:RequestCard(link, tooltip == droppedTooltip and tooltip)
                tooltip.waitingForCapacity = full
            end
            tooltip:SetOwner(details, "ANCHOR_NONE")
            local message = (pendingItems:Get(link) or tooltip.waitingForCapacity) and Label("Loading item…", "Загрузка предмета…")
                or Label("Item data unavailable", "Данные предмета недоступны")
            tooltip:SetText(message, 1, 1, 1, 1, true)
        else
            tooltip.requestedLink, tooltip.waitingForCapacity = nil, nil
        end
        ns.Appearance.StyleTooltip(tooltip, 1)
        tooltip:Show()
        return vendorPending, auctionPending
    end

    return droppedTooltip, equippedTooltip, ReadMastercraftDisenchant, ShowComparisonTooltip
end
