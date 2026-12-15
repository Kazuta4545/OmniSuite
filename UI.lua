-- UI: slim info bar (FPS, latency, gold, durability, bag space, coordinates, clock),
-- plus auto-repair and auto-sell of grey items at vendors.
local _, ns = ...

ns:Module("UI", "Info bar & vendor helpers", "info bar, auto-repair, auto-sell greys", function(db)
    if db.repair == nil then db.repair = true end
    if db.sell == nil then db.sell = true end
    local floor = math.floor

    local bar, placed = ns.Panel("InfoBar", 520, 18)
    if not placed then bar:SetPoint("TOP", UIParent, "TOP", 0, -2) end
    local text = ns.Text(bar, "GameFontHighlightSmall", "CENTER", 0, 0)

    local function durability()
        local low
        for slot = 1, 18 do
            local cur, max = GetInventoryItemDurability(slot)
            if cur and max and max > 0 then
                local pct = cur / max * 100
                if not low or pct < low then low = pct end
            end
        end
        return low
    end

    local function freeSlots()
        local free = 0
        local get = C_Container and C_Container.GetContainerNumFreeSlots or GetContainerNumFreeSlots
        if not get then return nil end
        for bag = 0, 4 do free = free + (get(bag) or 0) end
        return free
    end

    local function colour(pct)
        if pct < 25 then return "|cffff4040" elseif pct < 60 then return "|cffffd040" end
        return "|cff40ff40"
    end

    local function paint()
        local parts = {}
        local _, _, home = GetNetStats()
        parts[#parts + 1] = ("%d fps"):format(floor(GetFramerate() or 0))
        parts[#parts + 1] = ("%d ms"):format(floor(home or 0))
        parts[#parts + 1] = ns.Money(GetMoney() or 0)
        local dur = durability()
        if dur then parts[#parts + 1] = "Dur " .. colour(dur) .. floor(dur) .. "%|r" end
        local free = freeSlots()
        if free then parts[#parts + 1] = "Bags " .. free end
        local map = C_Map.GetBestMapForUnit("player")
        local pos = map and C_Map.GetPlayerMapPosition(map, "player")
        if pos then
            local x, y = pos:GetXY()
            parts[#parts + 1] = ("%.1f, %.1f"):format(x * 100, y * 100)
        end
        parts[#parts + 1] = date("%H:%M")
        text:SetText(table.concat(parts, "   |cff555555|||r   "))
    end
    C_Timer.NewTicker(1, function() ns.Safe("Info bar", paint) end)

    ns:On("MERCHANT_SHOW", function()
        if db.sell then
            if C_MerchantFrame and C_MerchantFrame.SellAllJunkItems then
                C_MerchantFrame.SellAllJunkItems()
            elseif C_Container and C_Container.GetContainerItemInfo then
                local sold = 0
                for bag = 0, 4 do
                    for slot = 1, C_Container.GetContainerNumSlots(bag) or 0 do
                        local item = C_Container.GetContainerItemInfo(bag, slot)
                        if item and item.quality == 0 and not item.hasNoValue then
                            C_Container.UseContainerItem(bag, slot)
                            sold = sold + 1
                        end
                    end
                end
                if sold > 0 then ns.Print("sold " .. sold .. " grey item stacks.") end
            end
        end
        if db.repair and CanMerchantRepair and CanMerchantRepair() then
            local cost, possible = GetRepairAllCost()
            if possible and cost and cost > 0 then
                if cost <= GetMoney() then
                    RepairAllItems()
                    ns.Print("repaired for " .. ns.Money(cost) .. ".")
                else
                    ns.Print("not enough gold to repair (" .. ns.Money(cost) .. ").")
                end
            end
        end
    end, "Vendor helpers")

    ns.Command("ui", "/omni ui [repair|sell|bar] - toggle auto-repair, auto-sell greys, info bar", function(arg)
        arg = arg:lower()
        if arg == "repair" or arg == "sell" then
            db[arg] = not db[arg]
            ns.Print("auto " .. arg .. ": " .. (db[arg] and "on" or "off"))
        else
            bar:SetShown(not bar:IsShown())
        end
    end)
end)
