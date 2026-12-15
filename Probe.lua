-- Probe: "/omni probe" checks every game API the 0.4.0 features rely on, shows the results in a window
-- and saves them in OmniSuiteDB.probe (written to disk on /reload or logout) so they can be read later.
-- It also records once per session whether a few combat values are secret the first time combat starts.
-- Diagnostics only: nothing here changes the game.
local _, ns = ...

local function get(path)
    local o = _G
    for part in path:gmatch("[^%.]+") do
        if type(o) ~= "table" then return nil end
        o = o[part]
    end
    return o
end

-- Describes a value without ever doing maths or comparisons on a secret one.
local function describe(v, depth)
    if ns.IsSecret(v) then return "<SECRET>" end
    local t = type(v)
    if t == "nil" then return "nil" end
    if t == "string" then return '"' .. (#v > 40 and v:sub(1, 40) .. "..." or v) .. '"' end
    if t == "table" then
        if (depth or 0) > 0 then return "{...}" end
        local parts, n, secret = {}, 0, 0
        for k, val in pairs(v) do
            n = n + 1
            if ns.IsSecret(val) then secret = secret + 1 end
            if n <= 6 then parts[#parts + 1] = tostring(k) .. "=" .. describe(val, 1) end
        end
        return "{" .. table.concat(parts, ", ") .. (n > 6 and ", ..." or "") .. "}"
            .. (secret > 0 and (" [" .. secret .. " secret fields]") or "")
    end
    return tostring(v)
end

local function results(ok, ...)
    if not ok then return "ERROR " .. tostring((...)) end
    local n = select("#", ...)
    if n == 0 then return "(no value)" end
    local out = {}
    for i = 1, math.min(n, 6) do out[i] = describe((select(i, ...))) end
    return table.concat(out, ", ")
end

-- Checks: { label, kind, a, b }. kind "fn": global path exists; "call": run a sample function;
-- "event": can the event be registered.
local CHECKS = {
    "== Bags",
    { "C_Container.GetContainerNumSlots(0)", function() return C_Container.GetContainerNumSlots(0) end },
    { "C_Container.GetContainerItemInfo(0,1)", function() return C_Container.GetContainerItemInfo(0, 1) end },
    { "C_Container.SortBags", "C_Container.SortBags" },
    { "C_Item.GetItemInfo(6948)", function() return C_Item.GetItemInfo(6948) end },
    { "GetItemInfo(6948)", function() return GetItemInfo(6948) end },
    { "C_Item.GetDetailedItemLevelInfo", "C_Item.GetDetailedItemLevelInfo" },
    { "GetDetailedItemLevelInfo", "GetDetailedItemLevelInfo" },
    { "C_Item.GetItemQualityColor / ITEM_QUALITY_COLORS", function() return (C_Item and C_Item.GetItemQualityColor) ~= nil, ITEM_QUALITY_COLORS ~= nil end },
    { "ContainerFrameItemButtonTemplate", function()
        local p = CreateFrame("Frame", nil, UIParent) p:Hide()
        local ok, b = pcall(CreateFrame, "ItemButton", nil, p, "ContainerFrameItemButtonTemplate")
        if not ok then ok, b = pcall(CreateFrame, "Button", nil, p, "ContainerFrameItemButtonTemplate") end
        return ok, ok and b and b.GetObjectType and b:GetObjectType(), ok and b and b.SetItemButtonCount ~= nil
    end },
    { "ToggleAllBags / OpenAllBags / ToggleBackpack", function() return ToggleAllBags ~= nil, OpenAllBags ~= nil, ToggleBackpack ~= nil end },
    { "ContainerFrameCombinedBags / ContainerFrame1", function() return ContainerFrameCombinedBags ~= nil, ContainerFrame1 ~= nil end },
    { "Enum.BagIndex", function() return Enum and Enum.BagIndex end },
    { "BANK_CONTAINER / NUM_BANKBAGSLOTS", function() return BANK_CONTAINER, NUM_BANKBAGSLOTS, NUM_BAG_SLOTS end },
    { "event BAG_UPDATE_DELAYED", "event", "BAG_UPDATE_DELAYED" },
    { "event BANKFRAME_OPENED", "event", "BANKFRAME_OPENED" },
    { "event PLAYERBANKSLOTS_CHANGED", "event", "PLAYERBANKSLOTS_CHANGED" },
    "== Ledger / tooltips",
    { "TooltipDataProcessor.AddTooltipPostCall", "TooltipDataProcessor.AddTooltipPostCall" },
    { "Enum.TooltipDataType", function() return Enum and Enum.TooltipDataType end },
    { "GameTooltip has OnTooltipSetItem", function() return GameTooltip:HasScript("OnTooltipSetItem") end },
    { "GameTooltip:GetItem()", function() return GameTooltip.GetItem ~= nil, GameTooltip.GetUnit ~= nil, GameTooltip.GetSpell ~= nil end },
    { "GetItemCount(6948, true)", function() return GetItemCount and GetItemCount(6948, true), C_Item and C_Item.GetItemCount and C_Item.GetItemCount(6948, true) end },
    { "GetProfessions()", function() return GetProfessions() end },
    { "GetNumSkillLines()", function() return GetNumSkillLines() end },
    { "GetSkillLineInfo(1)", function() return GetSkillLineInfo(1) end },
    { "GetRealmName / UnitName", function() return GetRealmName(), UnitName("player") end },
    { "UnitGUID('player')", function() return UnitGUID("player") end },
    { "UnitGUID('target')", function() return UnitGUID("target") end },
    { "GetGuildInfo('player')", function() return GetGuildInfo("player") end },
    "== Cooldowns",
    { "ActionButton1.cooldown", function() local c = ActionButton1 and ActionButton1.cooldown return c ~= nil, c and c.SetHideCountdownNumbers ~= nil, c and c.GetCountdownFontString ~= nil end },
    { "CVar countdownForCooldowns", function() return C_CVar.GetCVar("countdownForCooldowns") end },
    { "GetActionCooldown(1)", function() return GetActionCooldown(1) end },
    { "C_ActionBar.GetActionCooldown(1)", function() return C_ActionBar.GetActionCooldown(1) end },
    { "C_Spell.GetSpellCooldown(61304)", function() return C_Spell.GetSpellCooldown(61304) end },
    "== Auras / cast bars",
    { "BuffFrame / DebuffFrame", function() return BuffFrame ~= nil, DebuffFrame ~= nil, BuffFrame and BuffFrame.auraFrames ~= nil, BuffButton1 ~= nil end },
    { "C_UnitAuras.GetAuraDataByIndex(player,1)", function() return C_UnitAuras.GetAuraDataByIndex("player", 1, "HELPFUL") end },
    { "C_UnitAuras.GetAuraDataBySpellName", "C_UnitAuras.GetAuraDataBySpellName" },
    { "DebuffTypeColor", function() return DebuffTypeColor ~= nil end },
    { "CVar buffDurations", function() return C_CVar.GetCVar("buffDurations") end },
    { "PlayerCastingBarFrame / CastingBarFrame", function() return PlayerCastingBarFrame ~= nil, CastingBarFrame ~= nil, TargetFrameSpellBar ~= nil end },
    { "UnitCastingInfo('player')", function() return UnitCastingInfo("player") end },
    { "event UNIT_SPELLCAST_START", "event", "UNIT_SPELLCAST_START" },
    "== Chat",
    { "ChatFrame_AddMessageEventFilter", "ChatFrame_AddMessageEventFilter" },
    { "ChatFrameUtil", function() return ChatFrameUtil ~= nil, ChatFrameUtil and ChatFrameUtil.AddMessageEventFilter ~= nil end },
    { "ChatFrame1:GetNumMessages / GetMessageInfo", function() return ChatFrame1:GetNumMessages(), ChatFrame1.GetMessageInfo ~= nil end },
    { "CVar showTimestamps", function() return C_CVar.GetCVar("showTimestamps") end },
    { "ChatTypeInfo.SAY.colorNameByClass", function() return ChatTypeInfo and ChatTypeInfo.SAY and ChatTypeInfo.SAY.colorNameByClass end },
    { "SetChatColorNameByClass", "SetChatColorNameByClass" },
    { "EventRegistry / LinkUtil", function() return EventRegistry ~= nil, LinkUtil ~= nil end },
    { "SetItemRef", "SetItemRef" },
    "== Mail",
    { "GetInboxNumItems", "GetInboxNumItems" },
    { "GetInboxHeaderInfo", "GetInboxHeaderInfo" },
    { "TakeInboxMoney / AutoLootMailItem / TakeInboxItem", function() return TakeInboxMoney ~= nil, AutoLootMailItem ~= nil, TakeInboxItem ~= nil end },
    { "InboxFrame / MailFrame", function() return InboxFrame ~= nil, MailFrame ~= nil end },
    { "event MAIL_INBOX_UPDATE", "event", "MAIL_INBOX_UPDATE" },
    "== XP / reputation",
    { "UnitXP / UnitXPMax / GetXPExhaustion", function() return UnitXP("player"), UnitXPMax("player"), GetXPExhaustion() end },
    { "C_Reputation.GetWatchedFactionData", function() return C_Reputation.GetWatchedFactionData() end },
    { "GetWatchedFactionInfo", function() return GetWatchedFactionInfo() end },
    { "GetMaxPlayerLevel", function() return GetMaxPlayerLevel() end },
    { "StatusTrackingBarManager / MainStatusTrackingBarContainer", function() return StatusTrackingBarManager ~= nil, MainStatusTrackingBarContainer ~= nil, MainMenuExpBar ~= nil end },
    "== Reminders",
    { "GetItemCount(6265) soul shards", function() return GetItemCount(6265) end },
    { "GetPetHappiness", function() return GetPetHappiness ~= nil, HasPetUI and HasPetUI() end },
    { "ammo slot GetInventoryItemID(0)", function() return GetInventoryItemID("player", 0), GetInventoryItemCount("player", 0) end },
    { "GetWeaponEnchantInfo", function() return GetWeaponEnchantInfo() end },
    { "IsPlayerSpell / IsSpellKnown", function() return IsPlayerSpell ~= nil, IsSpellKnown ~= nil end },
    { "C_Spell.GetSpellInfo(687)", function() return C_Spell.GetSpellInfo(687) end },
    { "GetInventoryItemDurability(5)", function() return GetInventoryItemDurability(5) end },
    "== Loot / AFK",
    { "event CHAT_MSG_LOOT", "event", "CHAT_MSG_LOOT" },
    { "event CHAT_MSG_MONEY", "event", "CHAT_MSG_MONEY" },
    { "event PLAYER_FLAGS_CHANGED", "event", "PLAYER_FLAGS_CHANGED" },
    { "UnitIsAFK('player')", function() return UnitIsAFK("player") end },
    { "PlayerModel frame", function() local ok, m = pcall(CreateFrame, "PlayerModel", nil, UIParent) if ok then m:Hide() end return ok end },
    "== General",
    { "client", function() return GetBuildInfo() end },
    { "WOW_PROJECT_ID", function() return WOW_PROJECT_ID end },
    { "InCombatLockdown()", function() return InCombatLockdown() end },
    { "CVar scriptErrors", function() return C_CVar.GetCVar("scriptErrors") end },
}

local eventFrame = CreateFrame("Frame")

local function run()
    local lines, missing, errors = {}, 0, 0
    for _, c in ipairs(CHECKS) do
        if type(c) == "string" then
            lines[#lines + 1] = c
        else
            local label, how, extra = c[1], c[2], c[3]
            local text
            if type(how) == "function" then
                text = results(pcall(how))
            elseif how == "event" then
                local ok = pcall(eventFrame.RegisterEvent, eventFrame, extra)
                pcall(eventFrame.UnregisterEvent, eventFrame, extra)
                text = ok and "registers" or "UNKNOWN EVENT"
            else
                local v = get(how)
                text = v ~= nil and ("exists (" .. type(v) .. ")") or "MISSING"
            end
            if text == "MISSING" or text == "UNKNOWN EVENT" then missing = missing + 1 end
            if text:find("^ERROR") then errors = errors + 1 end
            lines[#lines + 1] = label .. "  ->  " .. text
        end
    end
    OmniSuiteDB.probe = OmniSuiteDB.probe or {}
    OmniSuiteDB.probe.time = date("%Y-%m-%d %H:%M:%S")
    OmniSuiteDB.probe.lines = lines
    return lines, missing, errors
end

local win, box
local function show(lines)
    if not win then
        win = ns.Panel("Probe", 620, 420, "OmniSuite - API probe")
        win:ClearAllPoints()
        win:SetPoint("CENTER")
        win:SetFrameStrata("DIALOG")
        tinsert(UISpecialFrames, "OmniSuiteProbe")
        ns.Button(win, "x", 16, 16, function() win:Hide() end):SetPoint("TOPRIGHT", -3, -3)
        local sf = CreateFrame("ScrollFrame", nil, win)
        sf:SetPoint("TOPLEFT", 10, -24)
        sf:SetPoint("BOTTOMRIGHT", -10, 34)
        sf:EnableMouseWheel(true)
        sf:SetScript("OnMouseWheel", function(s, d)
            s:SetVerticalScroll(math.max(0, math.min(s:GetVerticalScrollRange() or 0, s:GetVerticalScroll() - d * 40)))
        end)
        box = CreateFrame("EditBox", nil, sf) -- selectable text, so it can be copied with Ctrl+C
        box:SetMultiLine(true)
        box:SetAutoFocus(false)
        box:SetFontObject(GameFontHighlightSmall)
        box:SetWidth(590)
        box:SetScript("OnEscapePressed", function(s) s:ClearFocus() win:Hide() end)
        sf:SetScrollChild(box)
        win.note = ns.Text(win, "GameFontDisableSmall", "BOTTOMLEFT", 12, 14, "Saved to OmniSuiteDB.probe. /reload writes it to disk.")
        ns.Button(win, "Reload UI", 80, 20, function() ReloadUI() end):SetPoint("BOTTOMRIGHT", -10, 8)
    end
    box:SetText(table.concat(lines, "\n"))
    win:Show()
end

ns.Command("probe", "/omni probe - check which game APIs exist on this client (saved for diagnosis)", function()
    local lines, missing, errors = run()
    ns.Print(("probe done: %d checks, %d missing, %d errors. Results saved; /reload writes them to disk."):format(#lines, missing, errors))
    show(lines)
end)

ns.Command("errors", "/omni errors [clear] - list OmniSuite errors saved this session and earlier", function(arg)
    local log = OmniSuiteDB.errors or {}
    if arg == "clear" then OmniSuiteDB.errors = {} ns.Print("error log cleared.") return end
    if #log == 0 then ns.Print("no errors logged.") return end
    for i = math.max(1, #log - 9), #log do ns.Print(log[i]) end
end)

-- Once per session: on entering combat, note which combat values are secret.
local combatDone
ns:On("PLAYER_REGEN_DISABLED", function()
    if combatDone or not OmniSuiteDB then return end
    combatDone = true
    C_Timer.After(1, ns.Wrap("Probe combat", function()
        local snap = { time = date("%Y-%m-%d %H:%M:%S") }
        local function rec(label, fn) snap[#snap + 1] = label .. "  ->  " .. results(pcall(fn)) end
        rec("GetActionCooldown(1)", function() return GetActionCooldown(1) end)
        rec("C_Spell.GetSpellCooldown(61304)", function() return C_Spell.GetSpellCooldown(61304) end)
        rec("UnitHealth('target')", function() return UnitHealth("target") end)
        rec("UnitGUID('target')", function() return UnitGUID("target") end)
        rec("UnitCastingInfo('target')", function() return UnitCastingInfo("target") end)
        rec("C_UnitAuras.GetAuraDataByIndex(player,1)", function() return C_UnitAuras.GetAuraDataByIndex("player", 1, "HELPFUL") end)
        rec("C_UnitAuras.GetAuraDataByIndex(target,1,HARMFUL)", function() return C_UnitAuras.GetAuraDataByIndex("target", 1, "HARMFUL") end)
        OmniSuiteDB.probe = OmniSuiteDB.probe or {}
        OmniSuiteDB.probe.combat = snap
    end))
end, "Probe combat")

---------------------------------------------------------------------------
-- /omni selftest: exercises every 0.4.0 feature once, opens their windows and records pass/fail lines
-- in OmniSuiteDB.selftest (written to disk on /reload). Diagnostics only.
---------------------------------------------------------------------------
ns.Command("selftest", "/omni selftest - try every new feature once and save the results (for testing)", function()
    local out = { time = date("%Y-%m-%d %H:%M:%S") }
    local pass, fail = 0, 0
    local function check(name, fn)
        if ns.db.enabled[name] == false then out[#out + 1] = name .. ": OFF (switched off in settings)" return end
        local ok, good, detail = pcall(fn)
        if not ok then good, detail = false, "ERROR " .. tostring(good) end
        if good then pass = pass + 1 else fail = fail + 1 end
        out[#out + 1] = name .. ": " .. (good and "PASS" or "FAIL") .. (detail and ("  " .. tostring(detail)) or "")
    end
    local function shown(n) return _G[n] and _G[n]:IsShown() end

    check("Options", function()
        ns.ToggleConfig("Interface")
        return shown("OmniSuiteOptions"), "settings window on Interface tab"
    end)
    check("Bags", function()
        if not shown("OmniSuiteBags") then ns.commands.bags("") end
        local n = 0
        for _, c in ipairs({ OmniSuiteBags:GetChildren() }) do
            for _, b in ipairs({ c:GetChildren() }) do if b.omniBag then n = n + 1 end end
        end
        return shown("OmniSuiteBags") and n > 0, n .. " item buttons"
    end)
    check("Ledger", function()
        local me = OmniSuiteDB.ledger and OmniSuiteDB.ledger[GetRealmName()] and OmniSuiteDB.ledger[GetRealmName()][UnitName("player")]
        local items = 0
        for _ in pairs(me and me.bags or {}) do items = items + 1 end
        ns.commands.ledger("")
        return shown("OmniSuiteLedger") and items > 0, items .. " different items recorded in bags, gold " .. tostring(me and me.money)
    end)
    check("Tooltip", function()
        GameTooltip:SetOwner(UIParent, "ANCHOR_CURSOR")
        GameTooltip:SetItemByID(6948)
        local found, ledger = false, false
        for i = 1, GameTooltip:NumLines() do
            local l = _G["GameTooltipTextLeft" .. i]
            local t = l and l:GetText()
            if type(t) == "string" and not ns.IsSecret(t) then
                if t:find("Item ID") then found = true end
                if t == UnitName("player") then ledger = true end
            end
        end
        GameTooltip:Hide()
        return found, "item ID line " .. tostring(found) .. ", ledger count line " .. tostring(ledger)
    end)
    check("Cooldowns", function()
        local cd = ActionButton1 and ActionButton1.cooldown
        local fs = cd and cd.GetCountdownFontString and cd:GetCountdownFontString()
        local _, size = fs and fs:GetFont()
        return size and math.abs(size - (ns.db.Cooldowns.size or 16)) < 1, "countdown font size " .. tostring(size)
    end)
    check("Auras", function()
        local n, styled = 0, 0
        for _, b in ipairs(BuffFrame and BuffFrame.auraFrames or {}) do
            if b:IsShown() then n = n + 1 if b.omniFrame then styled = styled + 1 end end
        end
        return n == 0 or styled > 0, styled .. " of " .. n .. " shown buffs styled"
    end)
    check("CastBar", function()
        local p = PlayerCastingBarFrame
        return p and p.omniStyled, "player " .. tostring(p and p.omniStyled) .. ", target " .. tostring(TargetFrameSpellBar and TargetFrameSpellBar.omniStyled)
    end)
    check("Chat", function()
        ns.commands.chat("test")
        local btn = false
        for _, c in ipairs({ ChatFrame1:GetChildren() }) do if c.text and c.text:GetText() == "C" then btn = true end end
        return true, "copy button " .. tostring(btn) .. ", timestamps CVar " .. tostring(C_CVar.GetCVar("showTimestamps"))
    end)
    check("Mail", function() return ns.commands.mail ~= nil, "loaded (needs a mailbox to test)" end)
    check("Bars", function()
        return shown("OmniSuiteXPBar") or shown("OmniSuiteRepBar") or UnitLevel("player") >= 60,
            "xp bar " .. tostring(shown("OmniSuiteXPBar")) .. ", rep bar " .. tostring(shown("OmniSuiteRepBar"))
    end)
    check("Reminders", function()
        ns.commands.reminders("test")
        return shown("OmniSuiteReminders"), "test reminder visible"
    end)
    check("LootLog", function()
        ns.commands.loot("")
        return shown("OmniSuiteLootLog"), #(ns.db.LootLog.entries or {}) .. " entries"
    end)
    check("AFK", function() return ns.commands.afk ~= nil and _G.OmniSuiteAFK ~= nil, "loaded (preview with /omni afk test)" end)

    out[#out + 1] = ("%d pass, %d fail"):format(pass, fail)
    OmniSuiteDB.selftest = out
    for i = 1, #out do ns.Print(out[i]) end
end)
