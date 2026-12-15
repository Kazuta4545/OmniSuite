-- Ledger: remembers every character's bags, bank, equipped gear, gold and professions, shows how many of
-- an item each character owns in its tooltip, and lists all characters with their gold.
-- Data lives in OmniSuiteDB.ledger[realm][character]. The bank is read whenever you open it.
local _, ns = ...

local M = {}
ns.Options("Ledger", "Economy", {
    { key = "tooltip", label = "Item counts per character in tooltips", default = true },
    { key = "realmOnly", label = "Only characters on this realm", default = true },
    { key = "showTotal", label = "Total line in tooltips", default = true },
    { type = "button", label = "Open character ledger", run = function() if M.toggle then M.toggle() end end },
})

ns:Module("Ledger", "Ledger", "bank and alt items, gold and professions per character, counts in tooltips  (/omni ledger)",
    function(db)
    local CC = C_Container
    OmniSuiteDB.ledger = OmniSuiteDB.ledger or {}
    OmniSuiteDB.ledgerNames = OmniSuiteDB.ledgerNames or {}
    local names = OmniSuiteDB.ledgerNames
    local realm = GetRealmName() or "?"
    local me = UnitName("player") or "?"
    OmniSuiteDB.ledger[realm] = OmniSuiteDB.ledger[realm] or {}
    local mine = OmniSuiteDB.ledger[realm][me] or {}
    OmniSuiteDB.ledger[realm][me] = mine
    mine.bags, mine.bank, mine.worn = mine.bags or {}, mine.bank or {}, mine.worn or {}
    OmniSuiteDB.ledgerWarband = OmniSuiteDB.ledgerWarband or {}

    local function basics()
        local _, class = UnitClass("player")
        mine.class, mine.level, mine.money = class, UnitLevel("player"), GetMoney()
        mine.faction = UnitFactionGroup("player")
        mine.seen = time()
    end

    -- bank bag IDs come from Enum.BagIndex on this client (modern bank tabs); classic IDs as fallback
    local bankIDs, warbandIDs = {}, {}
    if Enum and Enum.BagIndex then
        for k, v in pairs(Enum.BagIndex) do
            if type(v) == "number" then
                if k:match("^CharacterBankTab_%d+$") or k == "Bank" or k:match("^BankBag_%d+$") then bankIDs[#bankIDs + 1] = v
                elseif k:match("^AccountBankTab_%d+$") then warbandIDs[#warbandIDs + 1] = v end
            end
        end
    end
    if #bankIDs == 0 then bankIDs = { -1, 5, 6, 7, 8, 9, 10, 11 } end

    local function readBags(ids, into)
        wipe(into)
        for _, bag in ipairs(ids) do
            for slot = 1, CC.GetContainerNumSlots(bag) or 0 do
                local info = CC.GetContainerItemInfo(bag, slot)
                local id = info and (info.itemID or ns.ItemID(info.hyperlink))
                if id then
                    into[id] = (into[id] or 0) + (info.stackCount or 1)
                    if info.hyperlink and not names[id] then
                        local n = info.hyperlink:match("%[(.-)%]")
                        if n then names[id] = n end
                    end
                end
            end
        end
    end
    local function readWorn()
        wipe(mine.worn)
        for slot = 1, 19 do
            local id = GetInventoryItemID("player", slot)
            if id then mine.worn[id] = (mine.worn[id] or 0) + 1 end
        end
    end
    local function readProfessions()
        if not GetProfessions then return end
        mine.prof = {}
        for _, idx in pairs({ GetProfessions() }) do
            if idx and GetProfessionInfo then
                local name, _, rank, max = GetProfessionInfo(idx)
                if name then mine.prof[#mine.prof + 1] = { name, rank or 0, max or 0 } end
            end
        end
    end

    local bankOpen
    local function scanBags() basics() readBags(ns.BAGS, mine.bags) readWorn() end
    local function scanBank()
        if not bankOpen then return end
        readBags(bankIDs, mine.bank)
        if #warbandIDs > 0 then readBags(warbandIDs, OmniSuiteDB.ledgerWarband) end
        mine.bankSeen = time()
    end

    local queued
    local function queue()
        if queued then return end
        queued = true
        C_Timer.After(1.5, function()
            queued = false
            ns.Safe("Ledger scan", scanBags)
            ns.Safe("Ledger bank", scanBank)
        end)
    end
    C_Timer.After(3, function() ns.Safe("Ledger scan", scanBags) ns.Safe("Ledger prof", readProfessions) end)
    ns:On("BAG_UPDATE_DELAYED", queue, "Ledger")
    ns:On("PLAYER_EQUIPMENT_CHANGED", queue, "Ledger")
    ns:On("PLAYER_MONEY", function() mine.money = GetMoney() end, "Ledger")
    ns:On("PLAYER_LEVEL_UP", function(lvl) mine.level = lvl end, "Ledger")
    ns:On("SKILL_LINES_CHANGED", function() ns.Safe("Ledger prof", readProfessions) end, "Ledger")
    ns:On("BANKFRAME_OPENED", function() bankOpen = true C_Timer.After(0.5, function() ns.Safe("Ledger bank", scanBank) end) end, "Ledger")
    ns:On("BANKFRAME_CLOSED", function() ns.Safe("Ledger bank", scanBank) bankOpen = false end, "Ledger")
    ns:On("PLAYERBANKSLOTS_CHANGED", queue, "Ledger")
    ns:On("PLAYER_LOGOUT", function() ns.Safe("Ledger scan", scanBags) end, "Ledger")

    -- characters to show
    local function chars()
        local list = {}
        for r, set in pairs(OmniSuiteDB.ledger) do
            if r == realm or not db.realmOnly then
                for name, c in pairs(set) do list[#list + 1] = { name = name, realm = r, c = c } end
            end
        end
        table.sort(list, function(a, b) return (a.c.money or 0) > (b.c.money or 0) end)
        return list
    end
    M.chars = chars

    ------------------------------------------------------------------ tooltip counts
    local function addCounts(tt, id)
        if not db.tooltip or not id or tt.omniLedger == id then return end
        tt.omniLedger = id
        local total, lines = 0, 0
        for _, e in ipairs(chars()) do
            local c = e.c
            local b, k, w = (c.bags or {})[id] or 0, (c.bank or {})[id] or 0, (c.worn or {})[id] or 0
            if b + k + w > 0 then
                local parts = {}
                if b > 0 then parts[#parts + 1] = "bags " .. b end
                if k > 0 then parts[#parts + 1] = "bank " .. k end
                if w > 0 then parts[#parts + 1] = "worn " .. w end
                local r, g, bl = ns.ClassColor(c.class)
                if lines == 0 then tt:AddLine(" ") end
                tt:AddDoubleLine(e.name, table.concat(parts, ", "), r, g, bl, 0.85, 0.85, 0.85)
                total, lines = total + b + k + w, lines + 1
            end
        end
        local wb = OmniSuiteDB.ledgerWarband[id] or 0
        if wb > 0 then
            if lines == 0 then tt:AddLine(" ") end
            tt:AddDoubleLine("Warband bank", wb, 0.6, 0.8, 1, 0.85, 0.85, 0.85)
            total, lines = total + wb, lines + 1
        end
        if db.showTotal and lines > 1 then
            tt:AddDoubleLine("Total", total, ns.Theme.gold[1], ns.Theme.gold[2], ns.Theme.gold[3], 1, 1, 1)
        end
    end
    if TooltipDataProcessor and TooltipDataProcessor.AddTooltipPostCall and Enum.TooltipDataType then
        TooltipDataProcessor.AddTooltipPostCall(Enum.TooltipDataType.Item, function(tt, data)
            if tt ~= GameTooltip and tt ~= ItemRefTooltip then return end
            ns.Safe("Ledger tooltip", function()
                local id = data and data.id
                if not id and tt.GetItem then id = ns.ItemID(select(2, tt:GetItem())) end
                if id and not ns.IsSecret(id) then addCounts(tt, id) end
            end)
        end)
        GameTooltip:HookScript("OnTooltipCleared", function(tt) tt.omniLedger = nil end)
        if ItemRefTooltip then ItemRefTooltip:HookScript("OnTooltipCleared", function(tt) tt.omniLedger = nil end) end
    end

    ------------------------------------------------------------------ window
    local win, rows
    local function paint()
        local list = chars()
        local gold = 0
        for i, e in ipairs(list) do
            local c = e.c
            gold = gold + (c.money or 0)
            local row = rows[i]
            if not row then
                row = ns.Bar(win, 460, 18)
                row:SetPoint("TOPLEFT", 10, -24 - (i - 1) * 20)
                rows[i] = row
            end
            local r, g, b = ns.ClassColor(c.class)
            row:SetStatusBarColor(r * 0.5, g * 0.5, b * 0.5)
            row:SetValue(1)
            local prof = {}
            for _, p in ipairs(c.prof or {}) do prof[#prof + 1] = p[1] .. " " .. p[2] end
            row.left:SetText(ns.Hex(r, g, b) .. e.name .. "|r  " .. (c.level or "?")
                .. (e.realm ~= realm and ("  |cff888888" .. e.realm .. "|r") or "")
                .. (#prof > 0 and ("  |cffbbbbbb" .. table.concat(prof, ", ") .. "|r") or ""))
            row.right:SetText(ns.Money(c.money or 0))
            row:Show()
        end
        for i = #list + 1, #rows do rows[i]:Hide() end
        win:SetHeight(64 + #list * 20)
        win.total:SetText("Total gold: " .. ns.Money(gold) .. "   |cff888888(" .. #list .. " characters; open each bank once to record it)|r")
    end
    function M.toggle()
        if not win then
            win = ns.Panel("Ledger", 480, 120, "Ledger - characters")
            win:ClearAllPoints()
            win:SetPoint("CENTER")
            win:SetFrameStrata("DIALOG")
            tinsert(UISpecialFrames, "OmniSuiteLedger")
            ns.Button(win, "x", 16, 16, function() win:Hide() end):SetPoint("TOPRIGHT", -3, -3)
            win.total = ns.Text(win, "GameFontHighlightSmall", "BOTTOMLEFT", 10, 12)
            rows = {}
            win:Hide()
        end
        if win:IsShown() then win:Hide() else ns.Safe("Ledger scan", scanBags) paint() win:Show() end
    end

    -- /omni find <text>: where is an item, across all characters
    local function find(text)
        text = (text or ""):lower()
        if text == "" then ns.Print("usage: /omni find <item name>") return end
        local hits = 0
        for id, n in pairs(names) do
            if n:lower():find(text, 1, true) then
                local parts = {}
                for _, e in ipairs(chars()) do
                    local c = e.c
                    local cnt = ((c.bags or {})[id] or 0) + ((c.bank or {})[id] or 0) + ((c.worn or {})[id] or 0)
                    if cnt > 0 then parts[#parts + 1] = e.name .. " " .. cnt end
                end
                local wb = OmniSuiteDB.ledgerWarband[id] or 0
                if wb > 0 then parts[#parts + 1] = "Warband " .. wb end
                if #parts > 0 then
                    hits = hits + 1
                    if hits <= 12 then ns.Print(n .. ": " .. table.concat(parts, ", ")) end
                end
            end
        end
        if hits == 0 then ns.Print("no character holds an item matching '" .. text .. "'.") end
    end

    ns.Command("ledger", "/omni ledger - all characters with gold, level and professions", function() M.toggle() end)
    ns.Command("find", "/omni find <item name> - which character holds an item (bags, bank, worn)", find)
end)
