-- LootLog: a window listing what you looted (items with links, money), with the vendor value of the session's
-- loot and the gold you gained since login. Built from the game's loot chat messages (no combat log needed).
local _, ns = ...

local M = {}
ns.Options("LootLog", "Economy", {
    { key = "minQuality", label = "Lowest quality to log", type = "choice", values = { "poor", "common", "uncommon", "rare" }, default = "poor" },
    { key = "money", label = "Log looted money", default = true },
    { key = "others", label = "Log what group members loot", default = false },
    { type = "button", label = "Open loot log", run = function() if M.toggle then M.toggle() end end },
    { type = "button", label = "Clear loot log", run = function() if M.clear then M.clear() end end },
})
local QUALITY = { poor = 0, common = 1, uncommon = 2, rare = 3 }

-- Turns a game format string like "You receive loot: %s." into a Lua pattern.
local function pattern(fmt)
    if type(fmt) ~= "string" then return nil end
    fmt = fmt:gsub("%%%d?%$?s", "\1"):gsub("%%%d?%$?d", "\2")
    fmt = fmt:gsub("[%^%$%(%)%%%.%[%]%*%+%-%?]", "%%%0")
    return "^" .. fmt:gsub("\1", "(.+)"):gsub("\2", "(%%d+)") .. "$"
end

ns:Module("LootLog", "Loot log", "list of looted items and money with session value  (/omni loot)", function(db)
    db.entries = db.entries or {}
    local entries = db.entries
    local startMoney = GetMoney()
    local session = { value = 0, items = 0 }

    local SELF = {}
    for _, g in ipairs({ "LOOT_ITEM_SELF_MULTIPLE", "LOOT_ITEM_PUSHED_SELF_MULTIPLE", "LOOT_ITEM_SELF", "LOOT_ITEM_PUSHED_SELF",
        "LOOT_ITEM_CREATED_SELF_MULTIPLE", "LOOT_ITEM_CREATED_SELF" }) do
        local p = pattern(_G[g])
        if p then SELF[#SELF + 1] = p end
    end
    local OTHER = {}
    for _, g in ipairs({ "LOOT_ITEM_MULTIPLE", "LOOT_ITEM" }) do
        local p = pattern(_G[g])
        if p then OTHER[#OTHER + 1] = p end
    end

    local win, smf
    local function format(e)
        local t = date("%H:%M", e.t)
        if e.money then return "|cff888888" .. t .. "|r  " .. e.money end
        return "|cff888888" .. t .. "|r  " .. (e.who and (e.who .. ": ") or "") .. e.link .. (e.n > 1 and (" x" .. e.n) or "")
    end
    local function add(e)
        entries[#entries + 1] = e
        while #entries > 300 do table.remove(entries, 1) end
        if smf then smf:AddMessage(format(e)) end
        if win and win:IsShown() then M.footer() end
    end

    ns:On("CHAT_MSG_LOOT", function(msg)
        if type(msg) ~= "string" or ns.IsSecret(msg) then return end
        local link, n, who
        for _, p in ipairs(SELF) do
            link, n = msg:match(p)
            if link then break end
        end
        if not link and db.others then
            for _, p in ipairs(OTHER) do
                who, link, n = msg:match(p)
                if link then break end
            end
        end
        if not link or not link:find("|H", 1, true) then return end
        n = tonumber(n) or 1
        local _, _, quality, _, _, _, _, _, _, _, price = ns.ItemInfo(link)
        if quality and quality < (QUALITY[db.minQuality] or 0) then return end
        if not who then
            session.items = session.items + n
            session.value = session.value + (price or 0) * n
        end
        add({ t = time(), link = link, n = n, who = who })
    end, "LootLog")
    ns:On("CHAT_MSG_MONEY", function(msg)
        if not db.money or type(msg) ~= "string" or ns.IsSecret(msg) then return end
        add({ t = time(), money = "|cffffd700" .. msg .. "|r" })
    end, "LootLog")

    function M.footer()
        local gained = GetMoney() - startMoney
        win.foot:SetText(("This session: %d items, vendor value %s   gold change %s%s"):format(session.items, ns.Money(session.value),
            gained >= 0 and "+" or "-", ns.Money(math.abs(gained))))
    end
    function M.toggle()
        if not win then
            win = ns.Panel("LootLog", 420, 300, "Loot log")
            win:ClearAllPoints()
            win:SetPoint("CENTER", 220, 0)
            win:SetFrameStrata("DIALOG")
            tinsert(UISpecialFrames, "OmniSuiteLootLog")
            ns.Button(win, "x", 16, 16, function() win:Hide() end):SetPoint("TOPRIGHT", -3, -3)
            smf = CreateFrame("ScrollingMessageFrame", nil, win)
            smf:SetPoint("TOPLEFT", 10, -24) smf:SetPoint("BOTTOMRIGHT", -10, 28)
            smf:SetFontObject(GameFontHighlightSmall)
            smf:SetJustifyH("LEFT")
            smf:SetFading(false)
            smf:SetMaxLines(300)
            smf:SetInsertMode(SCROLLING_MESSAGE_FRAME_INSERT_MODE_BOTTOM or "BOTTOM")
            smf:SetHyperlinksEnabled(true)
            smf:EnableMouseWheel(true)
            smf:SetScript("OnMouseWheel", function(s, d) if d > 0 then s:ScrollUp() else s:ScrollDown() end end)
            smf:SetScript("OnHyperlinkEnter", function(s, link)
                GameTooltip:SetOwner(s, "ANCHOR_CURSOR")
                pcall(GameTooltip.SetHyperlink, GameTooltip, link)
                GameTooltip:Show()
            end)
            smf:SetScript("OnHyperlinkLeave", function() GameTooltip:Hide() end)
            smf:SetScript("OnHyperlinkClick", function(_, link, text, button)
                if IsModifiedClick and IsModifiedClick() and HandleModifiedItemClick then pcall(HandleModifiedItemClick, text) end
            end)
            for _, e in ipairs(entries) do smf:AddMessage(format(e)) end
            win.foot = ns.Text(win, "GameFontHighlightSmall", "BOTTOMLEFT", 10, 10)
            win:Hide()
        end
        if win:IsShown() then win:Hide() else M.footer() win:Show() end
    end
    function M.clear()
        wipe(entries)
        session.items, session.value = 0, 0
        if smf then smf:Clear() end
        ns.Print("loot log cleared.")
    end

    ns.Command("loot", "/omni loot [clear] - loot log window", function(arg)
        if arg == "clear" then M.clear() else M.toggle() end
    end)
end)
