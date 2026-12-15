-- Auction: price scan, auction + vendor price in item tooltips, shopping list searches.
-- Supports both auction house systems and picks by which auction window is actually open:
--   classic window (AuctionFrame)      -> QueryAuctionItems, full scan or page-by-page scan
--   modern window (AuctionHouseFrame)  -> C_AuctionHouse replicate scan
local _, ns = ...

ns:Module("Auction", "Auction prices", "price scan, tooltip prices, shopping list", function(db)
    db.prices = db.prices or {} -- [itemID] = lowest unit buyout from the last scan
    db.shop = db.shop or {}
    local AH = C_AuctionHouse
    local getItemInfo = C_Item and C_Item.GetItemInfo or GetItemInfo
    local PAGE = NUM_AUCTION_ITEMS_PER_PAGE or 50
    local statusText, scanButton
    local scan = nil -- active scan state, or nil

    local function setStatus(t) if statusText then statusText:SetText(t) end end
    local function classicOpen() return AuctionFrame ~= nil and AuctionFrame:IsShown() end
    local function modernOpen() return AuctionHouseFrame ~= nil and AuctionHouseFrame:IsShown() end

    local function note(found, itemID, buyout, stack)
        if itemID and buyout and buyout > 0 and stack and stack > 0 then
            local unit = buyout / stack
            if not found[itemID] or unit < found[itemID] then found[itemID] = unit end
        end
    end

    local function finish(reason)
        local s = scan
        scan = nil
        if scanButton then scanButton.text:SetText("Scan prices") end
        if not s then return end
        local n = 0
        for id, price in pairs(s.found) do
            db.prices[id] = math.floor(price + 0.5)
            n = n + 1
        end
        if n > 0 then db.scanned = time() end
        setStatus((reason or "Scan done") .. (": %d items priced."):format(n))
        ns.Print(("auction scan %s: %d different items priced."):format(reason and reason:lower() or "finished", n))
    end

    -- Read a big result list in slices so the game does not freeze.
    local function ingest(count, read, first)
        local s = scan
        local i, last = first, first + count - 1
        local function step()
            if scan ~= s then return end
            local stop = math.min(i + 1999, last)
            for idx = i, stop do
                -- shared layout: 3 = stack count, 10 = buyout, 17 = item id
                local _, _, stack, _, _, _, _, _, _, buyout, _, _, _, _, _, _, itemID = read(idx)
                note(s.found, itemID, buyout, stack)
            end
            i = stop + 1
            if i <= last then
                setStatus(("Reading %d / %d"):format(i - first, count))
                C_Timer.After(0, function() ns.Safe("Auction scan", step) end)
            else
                finish()
            end
        end
        step()
    end

    ---------------------------------------------------------------------
    -- Classic window: page-by-page scan (works everywhere, about 1 page a second)
    ---------------------------------------------------------------------
    local function canQuery()
        if not CanSendAuctionQuery then return true, false end
        local ok, all = CanSendAuctionQuery()
        return ok, all
    end

    local function requestPage()
        local s = scan
        if not s or s.kind ~= "pages" then return end
        if not classicOpen() then finish("Stopped (window closed)") return end
        if not canQuery() then
            C_Timer.After(0.3, function() ns.Safe("Auction scan", requestPage) end)
            return
        end
        s.waiting, s.sentAt = true, GetTime()
        -- text, minLevel, maxLevel, page, usable, rarity, getAll, exactMatch, filterData
        QueryAuctionItems("", nil, nil, s.page, false, nil, false, false, nil)
        local page = s.page
        C_Timer.After(8, function() -- no answer: ask again
            if scan == s and s.waiting and s.page == page then ns.Safe("Auction scan", requestPage) end
        end)
    end

    local function pageArrived()
        local s = scan
        if not s or not s.waiting then return end
        local batch, total = GetNumAuctionItems("list")
        batch, total = batch or 0, total or 0
        s.waiting = false
        for i = 1, batch do
            local _, _, stack, _, _, _, _, _, _, buyout, _, _, _, _, _, _, itemID = GetAuctionItemInfo("list", i)
            note(s.found, itemID, buyout, stack)
        end
        local pages = math.ceil(total / PAGE)
        s.page = s.page + 1
        if batch == 0 or s.page >= pages then
            finish()
        else
            setStatus(("Scanning page %d / %d\n(keep this window open)"):format(s.page + 1, pages))
            requestPage()
        end
    end

    ---------------------------------------------------------------------
    -- Start / stop
    ---------------------------------------------------------------------
    local function startScan()
        if scan then finish("Stopped") return end
        if classicOpen() and QueryAuctionItems then
            local ok, all = canQuery()
            if all then
                scan = { kind = "all", found = {} }
                setStatus("Requesting all auctions...")
                QueryAuctionItems("", nil, nil, 0, false, nil, true, false, nil)
                local s = scan
                C_Timer.After(20, function() -- full scan not answered: fall back to pages
                    if scan == s and not s.got then
                        scan = { kind = "pages", found = {}, page = 0 }
                        setStatus("Scanning page 1...")
                        requestPage()
                    end
                end)
            else
                scan = { kind = "pages", found = {}, page = 0 }
                setStatus("Scanning page 1...")
                requestPage()
            end
        elseif modernOpen() and AH and AH.ReplicateItems then
            scan = { kind = "replicate", found = {} }
            setStatus("Requesting all auctions...")
            AH.ReplicateItems()
            local s = scan
            C_Timer.After(45, function()
                if scan == s and not s.got then
                    scan = nil
                    if scanButton then scanButton.text:SetText("Scan prices") end
                    setStatus("No reply. Full scans are limited to one per 15 minutes.")
                end
            end)
        else
            setStatus("Open the auction window first.")
            return
        end
        if scanButton then scanButton.text:SetText("Stop scan") end
    end

    ns:On("AUCTION_ITEM_LIST_UPDATE", function()
        local s = scan
        if not s then return end
        if s.kind == "pages" then
            pageArrived()
        elseif s.kind == "all" and not s.got then
            local batch = GetNumAuctionItems("list")
            if batch and batch > PAGE then -- the full list, not a normal page
                s.got = true
                ingest(batch, function(i) return GetAuctionItemInfo("list", i) end, 1)
            end
        end
    end, "Auction")
    ns:On("REPLICATE_ITEM_LIST_UPDATE", function()
        local s = scan
        if not s or s.kind ~= "replicate" or s.got then return end
        local n = AH.GetNumReplicateItems()
        if n and n > 0 then
            s.got = true
            ingest(n, AH.GetReplicateItemInfo, 0)
        end
    end, "Auction")
    ns:On("AUCTION_HOUSE_CLOSED", function()
        if scan then finish("Stopped (window closed)") end
    end, "Auction")

    ---------------------------------------------------------------------
    -- Shopping list search
    ---------------------------------------------------------------------
    local function search(name)
        if scan then setStatus("Scan running - stop it first.") return end
        if classicOpen() then
            if AuctionFrameTab1 and AuctionFrameTab1.Click then pcall(AuctionFrameTab1.Click, AuctionFrameTab1) end
            if BrowseName then BrowseName:SetText(name) end
            if AuctionFrameBrowse_Search then
                AuctionFrameBrowse_Search()
            elseif QueryAuctionItems then
                QueryAuctionItems(name, nil, nil, 0, false, nil, false, false, nil)
            end
        elseif modernOpen() and AH and AH.SendBrowseQuery then
            local sort = Enum.AuctionHouseSortOrder and Enum.AuctionHouseSortOrder.Price or 0
            AH.SendBrowseQuery({ searchString = name, sorts = { { sortOrder = sort, reverseSort = false } }, filters = {}, itemClassFilters = {} })
        end
    end

    -- Side panel beside whichever auction window is open.
    local side, shopRows = nil, {}
    local function paintShop()
        if not side then return end
        for i = 1, 12 do
            local r, name = shopRows[i], db.shop[i]
            r:SetShown(name ~= nil)
            if name then r.text:SetText(name) r.item = name end
        end
    end
    local function attach()
        local parent = (classicOpen() and AuctionFrame) or (modernOpen() and AuctionHouseFrame) or AuctionFrame or AuctionHouseFrame
        if not parent then return false end
        if not side then
            side = CreateFrame("Frame", "OmniSuiteAuction", UIParent, "BackdropTemplate")
            side:SetSize(170, 340)
            side:SetFrameStrata("HIGH")
            ns.Skin(side)
            ns.Text(side, "GameFontNormalSmall", "TOPLEFT", 8, -8, "OmniSuite")
            scanButton = ns.Button(side, "Scan prices", 154, 22, startScan)
            scanButton:SetPoint("TOP", 0, -24)
            statusText = ns.Text(side, "GameFontDisableSmall", "TOPLEFT", 8, -52)
            statusText:SetWidth(154)
            statusText:SetJustifyH("LEFT")
            ns.Text(side, "GameFontNormalSmall", "TOPLEFT", 8, -92, "Shopping list")
            for i = 1, 12 do
                local r = ns.Button(side, "", 154, 18)
                r:SetPoint("TOP", 0, -88 - i * 19)
                r:SetScript("OnClick", function(s) ns.Safe("Auction search", search, s.item) end)
                shopRows[i] = r
            end
        end
        side:ClearAllPoints()
        side:SetPoint("TOPLEFT", parent, "TOPRIGHT", 2, -12)
        side:Show()
        if not scan then
            setStatus(db.scanned and ("Last scan: " .. date("%d %b %H:%M", db.scanned)) or "No scan yet.")
        end
        paintShop()
        return true
    end
    ns:On("AUCTION_HOUSE_SHOW", function()
        if not attach() then -- the window can appear a moment after the event
            C_Timer.After(0.5, function() ns.Safe("Auction", attach) end)
        else
            C_Timer.After(0.5, function() ns.Safe("Auction", attach) end) -- re-anchor once it is really open
        end
    end, "Auction")
    ns:On("AUCTION_HOUSE_CLOSED", function() if side then side:Hide() end end, "Auction")

    ---------------------------------------------------------------------
    -- Tooltip lines
    ---------------------------------------------------------------------
    local function addLines(tooltip, itemID)
        if not itemID or ns.IsSecret(itemID) then return end
        local price = db.prices[itemID]
        if price then tooltip:AddDoubleLine("Auction (each)", ns.Money(price), 0.85, 0.7, 0.4, 1, 1, 1) end
        local vendor = select(11, getItemInfo(itemID))
        if vendor and vendor > 0 then tooltip:AddDoubleLine("Vendor (each)", ns.Money(vendor), 0.85, 0.7, 0.4, 1, 1, 1) end
    end
    if TooltipDataProcessor and Enum.TooltipDataType then
        TooltipDataProcessor.AddTooltipPostCall(Enum.TooltipDataType.Item, function(tooltip, data)
            if (tooltip == GameTooltip or tooltip == ItemRefTooltip) and data then pcall(addLines, tooltip, data.id) end
        end)
    else
        GameTooltip:HookScript("OnTooltipSetItem", function(tooltip)
            pcall(function()
                local _, link = tooltip:GetItem()
                if link then addLines(tooltip, tonumber(link:match("item:(%d+)"))) end
            end)
        end)
    end

    ---------------------------------------------------------------------
    -- Commands
    ---------------------------------------------------------------------
    ns.Command("scan", "/omni scan - start or stop an auction price scan (auction window must be open)", function()
        attach()
        startScan()
    end)
    ns.Command("price", "/omni price [item link] - last scanned auction price", function(arg)
        local id = tonumber(arg:match("item:(%d+)"))
        if not id then ns.Print("usage: /omni price then shift-click an item") return end
        local p = db.prices[id]
        ns.Print(arg .. ": " .. (p and ns.Money(p) or "no price - run a scan at the auction house"))
    end)
    ns.Command("shop", "/omni shop add|del <name>, /omni shop - shopping list", function(arg)
        local cmd, name = arg:match("^(%S*)%s*(.-)$")
        cmd = cmd:lower()
        if cmd == "add" and name ~= "" then
            if #db.shop >= 12 then ns.Print("shopping list is full (12).") return end
            table.insert(db.shop, name)
        elseif cmd == "del" and name ~= "" then
            for i = #db.shop, 1, -1 do
                if db.shop[i]:lower() == name:lower() then table.remove(db.shop, i) end
            end
        else
            ns.Print("shopping list: " .. (#db.shop > 0 and table.concat(db.shop, ", ") or "empty"))
            return
        end
        paintShop()
        ns.Print("shopping list: " .. (#db.shop > 0 and table.concat(db.shop, ", ") or "empty"))
    end)
end)
