-- Talents + Rotation: suggests the next talent point from a leveling build, and shows a
-- "cast this next" icon in combat. Builds and priorities are written by OmniSuite from general
-- community leveling knowledge; talent names that do not exist on Forever are skipped.
local _, ns = ...

-- Ordered leveling builds: { talent name, target rank }.
local BUILDS = {
    -- Destruction: the standard Classic 7/7/37 raid build, ordered for leveling (Shadow Bolt focus).
    WARLOCK_DESTRO = { "Destruction (7/7/37)", {
        { "Improved Shadow Bolt", 5 }, { "Bane", 5 }, { "Devastation", 5 }, { "Shadowburn", 1 },
        { "Cataclysm", 5 }, { "Destructive Reach", 2 }, { "Intensity", 2 }, { "Ruin", 1 },
        { "Improved Immolate", 5 }, { "Emberstorm", 5 }, { "Conflagrate", 1 },
        { "Improved Corruption", 5 }, { "Suppression", 2 }, { "Demonic Embrace", 5 }, { "Improved Voidwalker", 2 } } },
    WARLOCK = { "Affliction leveling", {
        { "Improved Corruption", 5 }, { "Improved Life Tap", 2 }, { "Improved Drain Life", 3 },
        { "Improved Curse of Agony", 3 }, { "Amplify Curse", 1 }, { "Fel Concentration", 3 },
        { "Nightfall", 2 }, { "Grim Reach", 2 }, { "Siphon Life", 1 }, { "Suppression", 3 },
        { "Shadow Mastery", 5 }, { "Dark Pact", 1 }, { "Demonic Embrace", 5 }, { "Improved Voidwalker", 3 },
        { "Fel Domination", 1 }, { "Fel Stamina", 5 }, { "Improved Health Funnel", 2 } } },
    WARRIOR = { "Arms leveling", {
        { "Improved Heroic Strike", 3 }, { "Deflection", 2 }, { "Tactical Mastery", 5 },
        { "Improved Overpower", 2 }, { "Anger Management", 1 }, { "Deep Wounds", 3 },
        { "Two-Handed Weapon Specialization", 5 }, { "Impale", 2 }, { "Sweeping Strikes", 1 },
        { "Axe Specialization", 5 }, { "Improved Rend", 1 }, { "Mortal Strike", 1 }, { "Cruelty", 5 },
        { "Unbridled Wrath", 5 }, { "Improved Battle Shout", 5 }, { "Enrage", 5 } } },
    MAGE = { "Frost leveling", {
        { "Improved Frostbolt", 5 }, { "Elemental Precision", 3 }, { "Ice Shards", 5 },
        { "Improved Frost Nova", 2 }, { "Piercing Ice", 3 }, { "Cold Snap", 1 }, { "Frost Channeling", 3 },
        { "Shatter", 5 }, { "Ice Block", 1 }, { "Arctic Reach", 2 }, { "Ice Barrier", 1 },
        { "Arcane Subtlety", 2 }, { "Arcane Focus", 3 }, { "Arcane Concentration", 5 } } },
    PRIEST = { "Shadow leveling", {
        { "Spirit Tap", 5 }, { "Improved Shadow Word: Pain", 2 }, { "Improved Mind Blast", 5 },
        { "Mind Flay", 1 }, { "Shadow Reach", 3 }, { "Shadow Focus", 3 }, { "Shadow Weaving", 5 },
        { "Vampiric Embrace", 1 }, { "Darkness", 5 }, { "Improved Vampiric Embrace", 2 },
        { "Shadowform", 1 }, { "Wand Specialization", 5 }, { "Unbreakable Will", 5 } } },
    ROGUE = { "Combat swords leveling", {
        { "Improved Sinister Strike", 2 }, { "Lightning Reflexes", 5 }, { "Precision", 5 },
        { "Deflection", 3 }, { "Dual Wield Specialization", 5 }, { "Blade Flurry", 1 },
        { "Sword Specialization", 5 }, { "Weapon Expertise", 2 }, { "Aggression", 3 },
        { "Adrenaline Rush", 1 }, { "Malice", 5 }, { "Improved Eviscerate", 3 }, { "Ruthlessness", 3 },
        { "Murder", 2 }, { "Relentless Strikes", 1 } } },
    HUNTER = { "Beast Mastery leveling", {
        { "Improved Aspect of the Hawk", 5 }, { "Endurance Training", 5 }, { "Unleashed Fury", 5 },
        { "Ferocity", 5 }, { "Intimidation", 1 }, { "Bestial Discipline", 2 }, { "Spirit Bond", 2 },
        { "Frenzy", 5 }, { "Bestial Wrath", 1 }, { "Efficiency", 5 }, { "Lethal Shots", 5 }, { "Aimed Shot", 1 } } },
    PALADIN = { "Retribution leveling", {
        { "Benediction", 5 }, { "Improved Judgement", 2 }, { "Deflection", 5 }, { "Seal of Command", 1 },
        { "Conviction", 5 }, { "Vindication", 2 }, { "Two-Handed Weapon Specialization", 3 },
        { "Sanctity Aura", 1 }, { "Vengeance", 5 }, { "Improved Blessing of Might", 5 }, { "Repentance", 1 } } },
    SHAMAN = { "Enhancement leveling", {
        { "Ancestral Knowledge", 5 }, { "Thundering Strikes", 5 }, { "Two-Handed Axes and Maces", 1 },
        { "Improved Ghost Wolf", 2 }, { "Anticipation", 3 }, { "Flurry", 5 }, { "Elemental Weapons", 3 },
        { "Parry", 1 }, { "Weapon Mastery", 5 }, { "Stormstrike", 1 } } },
    DRUID = { "Feral leveling", {
        { "Ferocity", 5 }, { "Feral Instinct", 5 }, { "Sharpened Claws", 3 }, { "Feline Swiftness", 2 },
        { "Blood Frenzy", 2 }, { "Predatory Strikes", 3 }, { "Primal Fury", 2 }, { "Savage Fury", 2 },
        { "Faerie Fire (Feral)", 1 }, { "Improved Shred", 2 }, { "Heart of the Wild", 5 },
        { "Leader of the Pack", 1 } } },
}

-- Rotation priorities, first usable entry wins.
-- dot = keep this debuff on the target (seconds used when auras cannot be read),
-- buff = keep this buff on yourself, exec = only below 25% target health, low = only below 20% own mana.
local ROTATIONS = {
    WARLOCK = { { "Life Tap", low = true }, { "Drain Soul", exec = true }, { "Corruption", dot = 18 },
        { "Curse of Agony", dot = 24 }, { "Immolate", dot = 15 }, { "Siphon Life", dot = 30 }, { "Shadow Bolt" } },
    WARRIOR = { { "Battle Shout", buff = true }, { "Execute", exec = true }, { "Overpower" }, { "Mortal Strike" },
        { "Bloodthirst" }, { "Rend", dot = 15 }, { "Heroic Strike" } },
    MAGE = { { "Frost Armor", buff = true }, { "Ice Armor", buff = true }, { "Fire Blast" }, { "Frostbolt" },
        { "Fireball" } },
    PRIEST = { { "Power Word: Fortitude", buff = true }, { "Inner Fire", buff = true },
        { "Shadow Word: Pain", dot = 18 }, { "Mind Blast" }, { "Mind Flay" }, { "Smite" } },
    ROGUE = { { "Slice and Dice", buff = true, combo = 2 }, { "Eviscerate", combo = 5 }, { "Sinister Strike" } },
    HUNTER = { { "Hunter's Mark", dot = 120 }, { "Serpent Sting", dot = 15 }, { "Arcane Shot" }, { "Raptor Strike" } },
    PALADIN = { { "Blessing of Might", buff = true }, { "Seal of Command", buff = true },
        { "Seal of Righteousness", buff = true }, { "Judgement" } },
    SHAMAN = { { "Lightning Shield", buff = true }, { "Stormstrike" }, { "Flame Shock", dot = 12 },
        { "Earth Shock" }, { "Lightning Bolt" } },
    DRUID = { { "Mark of the Wild", buff = true }, { "Moonfire", dot = 12 }, { "Wrath" } },
}

local function call(f, ...)
    if type(f) ~= "function" then return end
    local r = { pcall(f, ...) }
    if r[1] then return unpack(r, 2) end
end
local function clean(v) if v == nil or ns.IsSecret(v) then return nil end return v end

ns:Module("Talents", "Talents + rotation", "next talent point and a cast-next icon  (/omni talents)", function(db)
    local _, class = UnitClass("player")
    if db.rotation == nil then db.rotation = true end
    -- Classes with more than one build: db.build picks which (cycled with the Build button).
    local CHOICES = { WARLOCK = { "WARLOCK_DESTRO", "WARLOCK" } }
    local function currentBuild()
        local c = CHOICES[class]
        if c then
            db.build = db.build or c[1]
            return BUILDS[db.build] or BUILDS[c[1]]
        end
        return BUILDS[class]
    end

    -------------------------------------------------------------------- talents
    -- Forever uses the modern trait system (C_ClassTalents / C_Traits) with classic-style trees.
    -- Each talent becomes { name, rank, max, open, tab, node, tal = classic tab/index }.
    local function configID() return clean(call(C_ClassTalents and C_ClassTalents.GetActiveConfigID)) end
    local subNames = {}
    local function readTraits()
        local cfg = configID()
        if not cfg then return nil end
        local info = call(C_Traits.GetConfigInfo, cfg)
        if not info or not info.treeIDs then return nil end
        local list, pts = {}, 0
        for _, tree in ipairs(info.treeIDs) do
            local cur = call(C_Traits.GetTreeCurrencyInfo, cfg, tree, false)
            if cur and cur[1] then pts = pts + (clean(cur[1].quantity) or 0) end
            for _, node in ipairs(call(C_Traits.GetTreeNodes, tree) or {}) do
                local n = call(C_Traits.GetNodeInfo, cfg, node)
                local entry = n and (n.activeEntry and n.activeEntry.entryID or (n.entryIDs and n.entryIDs[1]))
                local e = entry and call(C_Traits.GetEntryInfo, cfg, entry)
                local def = e and e.definitionID and call(C_Traits.GetDefinitionInfo, e.definitionID)
                local name = def and (def.overrideName or (def.spellID and C_Spell and call(C_Spell.GetSpellName, def.spellID)))
                if name and name ~= "" then
                    local tab = ""
                    if n.subTreeID then
                        if subNames[n.subTreeID] == nil then
                            local st = call(C_Traits.GetSubTreeInfo, cfg, n.subTreeID)
                            subNames[n.subTreeID] = st and st.name or ""
                        end
                        tab = subNames[n.subTreeID]
                    end
                    list[name] = { rank = clean(n.currentRank) or clean(n.ranksPurchased) or 0, max = clean(n.maxRanks) or 1,
                        open = n.canPurchaseRank and true or false, tab = tab, node = node, cfg = cfg }
                end
            end
        end
        return list, pts
    end
    -- Classic API fallback (GetTalentInfo), in case a future build provides it.
    local function readClassic()
        local tabs = call(GetNumTalentTabs)
        if not tabs or tabs == 0 then return nil end
        local list, spent = {}, {}
        for t = 1, tabs do
            spent[t] = 0
            for i = 1, call(GetNumTalents, t) or 0 do
                local name, _, tier, _, rank, max = call(GetTalentInfo, t, i)
                if name then
                    rank = clean(rank) or 0
                    list[name] = { rank = rank, max = clean(max) or rank, tier = clean(tier) or 1, tal = { tab = t, index = i } }
                    spent[t] = spent[t] + rank
                end
            end
        end
        for _, v in pairs(list) do
            v.open = spent[v.tal.tab] >= (v.tier - 1) * 5
            local a, b = call(GetTalentTabInfo, v.tal.tab)
            v.tab = type(a) == "string" and a or type(b) == "string" and b or ""
        end
        return list, clean(call(GetUnspentTalentPoints) or call(UnitCharacterPoints, "player")) or 0
    end
    local function readTalents()
        local list, pts = readTraits()
        if list and next(list) then return list, pts end
        list, pts = readClassic()
        return list or {}, pts or 0
    end
    local function unspent() local _, pts = readTalents() return pts end

    -- Next talents to take: first build entries not yet at target rank.
    local function nextTalents(count)
        local build = currentBuild()
        if not build then return {} end
        local list = readTalents()
        local out = {}
        for _, e in ipairs(build[2]) do
            local tal = list[e[1]]
            if tal and tal.rank < math.min(e[2], tal.max) then
                out[#out + 1] = { name = e[1], tal = tal, target = math.min(e[2], tal.max), open = tal.open }
                if #out >= count then break end
            end
        end
        -- Prefer the first one that can be bought now.
        table.sort(out, function(a, b) return a.open and not b.open end)
        return out
    end
    local function tabName(t) return t.tab or "" end

    local win, placed = ns.Panel("Talents", 260, 150, "Talent helper")
    if not placed then win:SetPoint("CENTER", 0, 120) end
    win:SetFrameStrata("HIGH")
    win:Hide()
    tinsert(UISpecialFrames, "OmniSuiteTalents")
    ns.Button(win, "x", 16, 16, function() win:Hide() end):SetPoint("TOPRIGHT", -3, -3)
    local body = ns.Text(win, "GameFontHighlightSmall", "TOPLEFT", 8, -22)
    body:SetWidth(244)
    body:SetJustifyH("LEFT")
    body:SetSpacing(2)

    local paint
    local learn = ns.Button(win, "Learn next", 90, 20, function()
        if InCombatLockdown() then ns.Print("cannot learn talents in combat.") return end
        local n = nextTalents(1)[1]
        if not n or not n.open then ns.Print("no learnable talent in the build right now.") return end
        if unspent() < 1 then ns.Print("no unspent talent points.") return end
        local ok
        if n.tal.node then
            ok = pcall(function()
                assert(C_Traits.PurchaseRank(n.tal.cfg, n.tal.node))
                assert(C_ClassTalents.CommitConfig(n.tal.cfg))
            end)
        else
            ok = pcall(LearnTalent, n.tal.tal.tab, n.tal.tal.index)
        end
        ns.Print(ok and ("learning " .. n.name .. ".") or "the game refused; spend it in the talent window instead.")
        C_Timer.After(0.5, function() if win:IsShown() then paint() end end)
    end)
    learn:SetPoint("BOTTOMLEFT", 8, 8)
    if CHOICES[class] then
        ns.Button(win, "Build", 50, 20, function()
            local c = CHOICES[class]
            local i = 1
            for k, v in ipairs(c) do if v == db.build then i = k end end
            db.build = c[i % #c + 1]
            paint()
        end):SetPoint("BOTTOMLEFT", 196, 8)
    end
    ns.Button(win, "Talent window", 90, 20, function()
        if ToggleTalentFrame then pcall(ToggleTalentFrame) elseif PlayerSpellsUtil then
            pcall(PlayerSpellsUtil.ToggleClassTalentOrSpecFrame) end
    end):SetPoint("BOTTOMLEFT", 102, 8)

    function paint()
        local build = currentBuild()
        local t = {}
        if not build then
            t[1] = "No build written for this class yet."
        else
            local pts = unspent()
            t[#t + 1] = "|cffffd100" .. build[1] .. "|r   Unspent points: " .. (pts > 0 and "|cff55ff55" or "") .. pts .. "|r"
            local list = nextTalents(5)
            if #list == 0 then t[#t + 1] = "Build complete (or talents not readable here)." end
            for i, n in ipairs(list) do
                t[#t + 1] = ("%s%d. %s|r  %d/%d  |cff888888%s|r"):format(n.open and "|cffffffff" or "|cff777777", i, n.name,
                    n.tal.rank, n.target, tabName(n.tal))
            end
        end
        body:SetText(table.concat(t, "\n"))
    end

    local function remind()
        if unspent() > 0 and currentBuild() then
            local n = nextTalents(1)[1]
            if n then ns.Print(("you have a talent point. Next: |cffffd100%s|r (%s). /omni talents"):format(n.name,
                tabName(n.tal))) end
        end
        if win:IsShown() then paint() end
    end
    ns:On("PLAYER_LEVEL_UP", function() C_Timer.After(1, remind) end, "Talents")
    ns:On("CHARACTER_POINTS_CHANGED", function() C_Timer.After(0.3, remind) end, "Talents")
    ns:On("PLAYER_ENTERING_WORLD", function() C_Timer.After(5, remind) end, "Talents")

    -------------------------------------------------------------------- rotation
    local rot, rplaced = ns.Panel("Rotation", 46, 46)
    if not rplaced then rot:SetPoint("CENTER", 0, -160) end
    rot:Hide()
    local icon = rot:CreateTexture(nil, "ARTWORK")
    icon:SetPoint("TOPLEFT", 3, -3)
    icon:SetPoint("BOTTOMRIGHT", -3, 3)
    icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
    local label = ns.Text(rot, "GameFontHighlightSmall", "TOP", 0, -48)
    local source = ns.Text(rot, "GameFontDisableSmall", "TOP", 0, -60)

    local casts = {} -- [spell] = { guid, time } for dot timing when auras cannot be read
    ns:On("UNIT_SPELLCAST_SUCCEEDED", function(unit, _, spellID)
        if unit ~= "player" or ns.IsSecret(spellID) then return end
        local info = C_Spell and call(C_Spell.GetSpellInfo, spellID)
        if info and info.name then casts[info.name] = { guid = clean(UnitGUID("target")), time = GetTime() } end
    end, "Rotation")

    local function spellInfo(name) return C_Spell and call(C_Spell.GetSpellInfo, name) end
    local function knows(name)
        local info = spellInfo(name)
        if not info or not info.spellID then return nil end
        if IsPlayerSpell and call(IsPlayerSpell, info.spellID) == false and IsSpellKnown
            and not call(IsSpellKnown, info.spellID) then return nil end
        return info
    end
    local function usable(name)
        local u, noMana = call(C_Spell and C_Spell.IsSpellUsable, name)
        u, noMana = clean(u), clean(noMana)
        if u == false then return false end
        local cd = call(C_Spell and C_Spell.GetSpellCooldown, name)
        if cd then
            local s, d = clean(cd.startTime), clean(cd.duration)
            if s and d and d > 1.6 and s + d - GetTime() > 0.3 then return false end
        end
        return true
    end
    local function aura(unit, name, filter)
        if not (C_UnitAuras and C_UnitAuras.GetAuraDataBySpellName) then return nil end
        local ok, data = pcall(C_UnitAuras.GetAuraDataBySpellName, unit, name, filter)
        if not ok then return nil end -- unreadable (restricted)
        return data and true or false
    end
    local function pct(unit, powerType)
        local cur, max
        if powerType then cur, max = call(UnitPower, unit, powerType), call(UnitPowerMax, unit, powerType)
        else cur, max = call(UnitHealth, unit), call(UnitHealthMax, unit) end
        cur, max = clean(cur), clean(max)
        if cur and max and max > 0 then return cur / max end
    end

    local function ownSuggestion()
        for _, e in ipairs(ROTATIONS[class] or {}) do
            local info = knows(e[1])
            if info and usable(e[1]) then
                local want = true
                if e.buff then
                    want = aura("player", e[1], "HELPFUL") == false
                elseif e.dot then
                    local has = aura("target", e[1], "HARMFUL|PLAYER")
                    if has == nil then
                        local c = casts[e[1]]
                        has = c and c.guid and c.guid == clean(UnitGUID("target")) and GetTime() - c.time < e.dot
                    end
                    want = not has
                end
                if want and e.exec then local p = pct("target") want = p ~= nil and p < 0.25 end
                if want and e.low then local p = pct("player", 0) want = p ~= nil and p < 0.2 and (pct("player") or 0) > 0.5 end
                if want and e.combo then
                    local cp = clean(call(GetComboPoints, "player", "target")) or clean(call(UnitPower, "player", 4)) or 0
                    want = cp >= e.combo
                end
                if want then return info end
            end
        end
    end

    local function suggestion()
        if db.blizz ~= false and C_AssistedCombat and C_AssistedCombat.GetNextCastSpell then
            local id = clean(call(C_AssistedCombat.GetNextCastSpell))
            local info = id and spellInfo(id)
            if info then return info, "game assistant" end
        end
        local info = ownSuggestion()
        if info then return info, "OmniSuite" end
    end

    local elapsed = 0
    rot:SetScript("OnUpdate", function(_, dt)
        elapsed = elapsed + dt
        if elapsed < 0.2 then return end
        elapsed = 0
        ns.Safe("Rotation", function()
            local info, src = suggestion()
            if info then
                icon:SetTexture(info.iconID or info.originalIconID)
                label:SetText(info.name)
                source:SetText(src)
                icon:SetAlpha(1)
            else
                icon:SetAlpha(0.2)
                label:SetText("")
            end
        end)
    end)
    local function updateShown()
        local show = db.rotation and UnitExists("target") and UnitCanAttack("player", "target")
            and not UnitIsDead("target")
        rot:SetShown(show and true or false)
    end
    ns:On("PLAYER_TARGET_CHANGED", function() ns.Safe("Rotation", updateShown) end, "Rotation")
    ns:On("PLAYER_REGEN_DISABLED", function() ns.Safe("Rotation", updateShown) end, "Rotation")

    -------------------------------------------------------------------- commands
    ns.Command("talents", "/omni talents [api] - talent helper (api = list which game APIs exist)", function(arg)
        if arg == "api" then
            local function has(v) return v and "|cff55ff55yes|r" or "|cffff5555no|r" end
            ns.Print("GetTalentInfo " .. has(GetTalentInfo) .. ", LearnTalent " .. has(LearnTalent) .. ", tabs "
                .. tostring((call(GetNumTalentTabs))) .. ", talents in tab 1 " .. tostring((call(GetNumTalents, 1)))
                .. ", unspent " .. tostring(unspent()))
            local ok, a1, a2, a3, a4, a5, a6 = pcall(GetTalentInfo, 1, 1)
            ns.Print("GetTalentInfo(1,1): " .. tostring(ok) .. " " .. tostring(a1) .. " " .. tostring(a2) .. " "
                .. tostring(a3) .. " " .. tostring(a4) .. " " .. tostring(a5) .. " " .. tostring(a6))
            ns.Print("GetUnspentTalentPoints " .. has(GetUnspentTalentPoints) .. " = " .. tostring((call(GetUnspentTalentPoints)))
                .. ", UnitCharacterPoints = " .. tostring((call(UnitCharacterPoints, "player")))
                .. ", C_SpecializationInfo " .. has(C_SpecializationInfo) .. ", GetSpecialization " .. has(GetSpecialization))
            ns.Print("C_ClassTalents " .. has(C_ClassTalents) .. ", C_Traits " .. has(C_Traits)
                .. ", C_AssistedCombat " .. has(C_AssistedCombat and C_AssistedCombat.GetNextCastSpell)
                .. ", aura API " .. has(C_UnitAuras and C_UnitAuras.GetAuraDataBySpellName))
            return
        end
        if win:IsShown() then win:Hide() else paint() win:Show() end
    end)
    ns.Command("rotation", "/omni rotation [on|off|own|game|test] - cast-next icon; own/game picks the source", function(arg)
        if arg == "test" then
            local id = C_AssistedCombat and clean(call(C_AssistedCombat.GetNextCastSpell))
            local gi = id and spellInfo(id)
            local own = ownSuggestion()
            ns.Print("game assistant: " .. (gi and gi.name or tostring(id)) .. "   OmniSuite: " .. (own and own.name or "none"))
            return
        elseif arg == "own" then db.blizz = false ns.Print("rotation uses OmniSuite priorities.")
        elseif arg == "game" then db.blizz = true ns.Print("rotation prefers the game's assistant when available.")
        else
            db.rotation = (arg == "on") or (arg ~= "off" and not db.rotation)
            ns.Print("rotation icon " .. (db.rotation and "on" or "off") .. ".")
        end
        updateShown()
    end)
end)
