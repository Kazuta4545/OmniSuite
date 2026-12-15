-- Reminders: a small list that appears only when something needs your attention: low durability, full bags,
-- a missing class self-buff, few soul shards, no pet out, no weapon poison, low ammo.
-- Checked out of combat every few seconds; it never casts or uses anything for you.
local _, ns = ...

local M = {}
ns.Options("Reminders", "Combat", {
    { key = "durability", label = "Warn below durability %", type = "range", min = 0, max = 60, step = 5, default = 25 },
    { key = "bags", label = "Bags full / almost full", default = true },
    { key = "buffs", label = "Missing class self-buffs", default = true },
    { key = "shards", label = "Warlock: warn below soul shards", type = "range", min = 0, max = 10, step = 1, default = 2 },
    { key = "pet", label = "No pet out (warlock / hunter)", default = true },
    { key = "poison", label = "Rogue: weapon poison missing", default = true },
    { key = "ammo", label = "Hunter: warn below ammo", type = "range", min = 0, max = 1000, step = 50, default = 200 },
    { type = "button", label = "Show a test reminder", run = function() if M.test then M.test() end end },
})

-- Self-buffs per class: each group lists spell names; the first one you know is the one expected.
local BUFFS = {
    WARLOCK = { { "Demon Armor", "Demon Skin" } },
    MAGE = { { "Mage Armor", "Ice Armor", "Frost Armor" }, { "Arcane Intellect" } },
    PRIEST = { { "Power Word: Fortitude" }, { "Inner Fire" } },
    DRUID = { { "Mark of the Wild" } },
    SHAMAN = { { "Lightning Shield" } },
    HUNTER = { { "Aspect of the Hawk", "Aspect of the Monkey" } },
}

ns:Module("Reminders", "Reminders", "durability, bags, class buffs, soul shards, pet, poisons, ammo", function(db)
    local T = ns.Theme
    local _, class = UnitClass("player")
    local win, placed = ns.Panel("Reminders", 200, 20)
    if not placed then win:SetPoint("TOP", UIParent, "TOP", 0, -140) end
    win:SetFrameStrata("MEDIUM")
    win:Hide()
    local lines = {}
    local testUntil = 0

    local function known(name)
        if not (C_Spell and C_Spell.GetSpellInfo) then return false end
        local ok, info = pcall(C_Spell.GetSpellInfo, name)
        if not (ok and info and info.spellID) then return false end
        -- name lookups can resolve spells you have not learned; only remind for spells you know
        if IsPlayerSpell and IsPlayerSpell(info.spellID) then return true end
        if IsSpellKnown and IsSpellKnown(info.spellID) then return true end
        return false
    end
    local function hasAura(name)
        if not (C_UnitAuras and C_UnitAuras.GetAuraDataBySpellName) then return true end
        local ok, a = pcall(C_UnitAuras.GetAuraDataBySpellName, "player", name, "HELPFUL")
        return not ok or a ~= nil
    end
    local function lowestDurability()
        local low
        for slot = 1, 18 do
            local cur, max = GetInventoryItemDurability(slot)
            if cur and max and max > 0 and not ns.IsSecret(cur) then
                local pct = cur / max * 100
                if not low or pct < low then low = pct end
            end
        end
        return low
    end

    local function collect()
        local out = {}
        local function add(icon, text, r, g, b) out[#out + 1] = { icon, text, r or 1, g or 0.85, b or 0.4 } end
        if GetTime() < testUntil then add(134414, "Test reminder: this is where warnings appear") end
        local dur = lowestDurability()
        if dur and db.durability and db.durability > 0 and dur < db.durability then
            add(132281, ("Repair soon: %d%% durability"):format(dur), 1, 0.35, 0.3)
        end
        if db.bags then
            local free = ns.FreeSlots()
            if free == 0 then add(133633, "Bags are full", 1, 0.35, 0.3)
            elseif free and free <= 2 then add(133633, free .. " bag slot(s) left") end
        end
        if db.buffs and BUFFS[class] and not IsResting() then
            for _, group in ipairs(BUFFS[class]) do
                local want
                for _, name in ipairs(group) do if known(name) then want = name break end end
                if want then
                    local have = false
                    for _, name in ipairs(group) do if hasAura(name) then have = true break end end
                    if not have then add(136085, "Missing " .. want) end
                end
            end
        end
        if class == "WARLOCK" and (db.shards or 0) > 0 and UnitLevel("player") >= 10 then
            local n = ns.ItemCount(6265)
            if n < db.shards then add(134075, ("Soul Shards: %d"):format(n), 0.8, 0.5, 1) end
        end
        if db.pet and (class == "WARLOCK" or class == "HUNTER") and UnitLevel("player") >= 10
            and not UnitExists("pet") and not IsMounted() and not UnitOnTaxi("player") and not IsResting() then
            add(136218, class == "WARLOCK" and "No demon summoned" or "No pet out")
        end
        if class == "ROGUE" and db.poison and UnitLevel("player") >= 20 and GetWeaponEnchantInfo then
            local mh = GetWeaponEnchantInfo()
            if not mh then add(132273, "No poison on your main-hand weapon") end
        end
        if class == "HUNTER" and (db.ammo or 0) > 0 then
            local id = GetInventoryItemID("player", 0)
            if id and id > 0 then
                local n = GetInventoryItemCount("player", 0) or 0
                if n < db.ammo then add(132382, ("Ammo low: %d"):format(n)) end
            end
        end
        return out
    end

    local function paint()
        if InCombatLockdown() then win:Hide() return end
        local list = collect()
        for i, e in ipairs(list) do
            local l = lines[i]
            if not l then
                l = CreateFrame("Frame", nil, win)
                l:SetSize(196, 18)
                l:SetPoint("TOPLEFT", 2, -2 - (i - 1) * 18)
                l.icon = l:CreateTexture(nil, "ARTWORK")
                l.icon:SetSize(14, 14)
                l.icon:SetPoint("LEFT", 4, 0)
                l.icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
                l.text = ns.Text(l, "GameFontHighlightSmall", "LEFT", 22, 0)
                lines[i] = l
            end
            l.icon:SetTexture(e[1])
            l.text:SetText(e[2])
            l.text:SetTextColor(e[3], e[4], e[5])
            l:Show()
        end
        for i = #list + 1, #lines do lines[i]:Hide() end
        local w = 120
        for i = 1, #list do w = math.max(w, (lines[i].text:GetStringWidth() or 0) + 32) end
        win:SetSize(w, 4 + #list * 18)
        win:SetShown(#list > 0)
    end
    M.paint = function() ns.Safe("Reminders", paint) end
    function M.test()
        testUntil = GetTime() + 8
        M.paint()
        C_Timer.After(8.2, M.paint)
    end

    C_Timer.NewTicker(3, M.paint)
    ns:On("PLAYER_REGEN_DISABLED", function() win:Hide() end, "Reminders")
    ns:On("PLAYER_REGEN_ENABLED", function() C_Timer.After(1, M.paint) end, "Reminders")
    ns.Command("reminders", "/omni reminders [test] - check reminders now (test shows a sample)", function(arg)
        if arg == "test" then M.test() else M.paint() ns.Print("reminders checked.") end
    end)
end)
