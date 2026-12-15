-- Smart guide ("Journey"): a leveling route built live from the game's own quest data.
-- Sources: your quest log (objectives and turn-ins, located with the client's quest waypoints),
-- quest givers the client marks on the map, class trainer visits, and a zone-by-level table.
-- Nothing here is copied from another addon; it is all computed in game.
local _, ns = ...

-- Zone level ranges (general game knowledge). Order = preferred progression.
local ZONES = {
    Horde = {
        { "Tirisfal Glades", 1, 10, race = "Scourge" }, { "Durotar", 1, 10, race = "Orc Troll" },
        { "Mulgore", 1, 10, race = "Tauren" }, { "Silverpine Forest", 10, 20 }, { "The Barrens", 10, 25 },
        { "Stonetalon Mountains", 15, 27 }, { "Hillsbrad Foothills", 20, 30 }, { "Ashenvale", 18, 30 },
        { "Thousand Needles", 25, 35 }, { "Desolace", 30, 40 }, { "Arathi Highlands", 30, 40 },
        { "Stranglethorn Vale", 30, 45 }, { "Badlands", 35, 45 }, { "Dustwallow Marsh", 35, 45 },
        { "Swamp of Sorrows", 35, 45 }, { "Feralas", 40, 50 }, { "Tanaris", 40, 50 }, { "The Hinterlands", 45, 50 },
        { "Searing Gorge", 43, 50 }, { "Azshara", 45, 55 }, { "Un'Goro Crater", 48, 55 }, { "Felwood", 48, 55 },
        { "Burning Steppes", 50, 58 }, { "Western Plaguelands", 51, 58 }, { "Winterspring", 53, 60 },
        { "Eastern Plaguelands", 53, 60 }, { "Silithus", 55, 60 },
    },
    Alliance = {
        { "Elwynn Forest", 1, 10, race = "Human" }, { "Dun Morogh", 1, 10, race = "Dwarf Gnome" },
        { "Teldrassil", 1, 10, race = "NightElf" }, { "Westfall", 10, 20 }, { "Loch Modan", 10, 20 },
        { "Darkshore", 10, 20 }, { "Redridge Mountains", 15, 25 }, { "Duskwood", 20, 30 }, { "Wetlands", 20, 30 },
        { "Ashenvale", 18, 30 }, { "Thousand Needles", 25, 35 }, { "Desolace", 30, 40 }, { "Arathi Highlands", 30, 40 },
        { "Stranglethorn Vale", 30, 45 }, { "Badlands", 35, 45 }, { "Dustwallow Marsh", 35, 45 },
        { "Swamp of Sorrows", 35, 45 }, { "Feralas", 40, 50 }, { "Tanaris", 40, 50 }, { "The Hinterlands", 45, 50 },
        { "Searing Gorge", 43, 50 }, { "Azshara", 45, 55 }, { "Un'Goro Crater", 48, 55 }, { "Felwood", 48, 55 },
        { "Burning Steppes", 50, 58 }, { "Western Plaguelands", 51, 58 }, { "Winterspring", 53, 60 },
        { "Eastern Plaguelands", 53, 60 }, { "Silithus", 55, 60 },
    },
}

local ICON = {
    turnin = "|TInterface\\GossipFrame\\ActiveQuestIcon:14|t",
    pickup = "|TInterface\\GossipFrame\\AvailableQuestIcon:14|t",
    objective = "|TInterface\\Icons\\INV_Sword_04:14:14:0:0:64:64:5:59:5:59|t",
    class = "|TInterface\\Icons\\INV_Misc_Book_07:14:14:0:0:64:64:5:59:5:59|t",
    travel = "|TInterface\\Icons\\INV_Misc_Map_01:14:14:0:0:64:64:5:59:5:59|t",
    train = "|TInterface\\Icons\\INV_Misc_Book_09:14:14:0:0:64:64:5:59:5:59|t",
}
-- Class milestones (Classic-era facts; Forever may differ, so each says to check with your trainer).
local CLASS_STEPS = {
    WARLOCK = { { 10, "Warlock: Voidwalker quest", "Ask your warlock trainer for the Voidwalker quest" , 697 },
        { 20, "Warlock: Succubus quest", "Ask your warlock trainer for the Succubus quest" , 712 },
        { 30, "Warlock: Felhunter quest", "Ask your warlock trainer for the Felhunter quest" , 691 },
        { 40, "Warlock: Felsteed", "Learn your Felsteed mount from the warlock trainer" , 5784 } },
    HUNTER = { { 10, "Hunter: tame your first pet", "Ask your hunter trainer for the pet quests" , 1515 } },
    WARRIOR = { { 10, "Warrior: Defensive Stance quest", "Ask your warrior trainer" , 71 },
        { 30, "Warrior: Berserker Stance quest", "Ask your warrior trainer" , 2458 } },
    DRUID = { { 10, "Druid: Bear Form quest", "Ask your druid trainer" , 5487 },
        { 16, "Druid: Aquatic Form quest", "Ask your druid trainer" , 1066 } },
    SHAMAN = { { 4, "Shaman: Earth totem quest", "Ask your shaman trainer" }, { 10, "Shaman: Fire totem quest", "Ask your shaman trainer" },
        { 20, "Shaman: Water totem quest", "Ask your shaman trainer" }, { 30, "Shaman: Air totem quest", "Ask your shaman trainer" } },
    PALADIN = { { 12, "Paladin: Redemption quest", "Ask your paladin trainer" , 7328 },
        { 40, "Paladin: Warhorse", "Learn your Warhorse from the paladin trainer" , 13819 } },
    ROGUE = { { 20, "Rogue: Poisons quest", "Ask your rogue trainer" } },
}
local CLASS_TIP = {
    WARLOCK = "DoT two mobs, let the Voidwalker tank, Life Tap instead of drinking.",
    HUNTER = "Let the pet tank and kite; keep it fed.",
    MAGE = "Pull two with Frost Nova; conjure your own food and water.",
    PRIEST = "Shield first, wand most mobs down to save mana.",
    WARRIOR = "Chain-pull to keep rage up; eat between pulls.",
    ROGUE = "Open from stealth, eat after fights, sell junk often.",
    DRUID = "Caster pull then Bear/Cat; Regrowth instead of eating.",
    SHAMAN = "Totem, Lightning Bolt the pull, finish in melee.",
    PALADIN = "Seal, Judge, re-Seal; heal yourself instead of eating.",
}

local KIND_COLOR = { class = "|cffc8a0ff", turnin = "|cff8cff8c", pickup = "|cffffe27a", objective = "|cffffffff", travel = "|cffd9b36c",
    train = "|cffc8a0ff" }

ns:Module("SmartGuide", "Journey guide", "automatic leveling route from your quests and nearby quest givers  (/omni guide)",
    function(db)
    local QL = C_QuestLog
    if db.auto == nil then db.auto = true end
    db.ignore = db.ignore or {}
    -- Quest givers learned while playing (Forever does not expose them to addons): [zoneMap][questID] = info.
    OmniSuiteDB.givers = OmniSuiteDB.givers or {}
    local givers = OmniSuiteDB.givers
    local sqrt, floor = math.sqrt, math.floor
    local faction = UnitFactionGroup("player")
    local _, race = UnitRace("player")
    local _, class = UnitClass("player")

    local function call(f, ...)
        if type(f) ~= "function" then return end
        local r = { pcall(f, ...) }
        if r[1] then return unpack(r, 2) end
    end

    ------------------------------------------------------------------ geometry
    local zoneIDs
    local function zoneID(name)
        if not zoneIDs then
            zoneIDs = {}
            for _, root in ipairs({ 947, 1414, 1415, 12, 13 }) do
                for _, m in ipairs(call(C_Map.GetMapChildrenInfo, root, nil, true) or {}) do
                    if m.name and not zoneIDs[m.name] then zoneIDs[m.name] = m.mapID end
                end
            end
        end
        return zoneIDs[name]
    end
    local function worldPos(map, x, y)
        local c, v = call(C_Map.GetWorldPosFromMapPos, map, CreateVector2D(x, y))
        if c and v then return c, v.x, v.y end
    end
    local me = {}
    local function updateMe()
        me.map = call(C_Map.GetBestMapForUnit, "player")
        local p = me.map and call(C_Map.GetPlayerMapPosition, me.map, "player")
        me.c, me.x, me.y = nil, nil, nil
        if p then me.c, me.x, me.y = worldPos(me.map, p.x, p.y) end
        local info = me.map and call(C_Map.GetMapInfo, me.map)
        -- zone-level map for quest-giver queries (walk up from a sub-zone or building)
        me.zone = me.map
        while info and info.mapType and info.mapType > 3 and info.parentMapID and info.parentMapID > 0 do
            me.zone = info.parentMapID
            info = call(C_Map.GetMapInfo, me.zone)
        end
    end
    local function distance(map, x, y)
        if not (me.c and map and x) then return nil end
        local c, wx, wy = worldPos(map, x, y)
        if not c then return nil end
        if c ~= me.c then return 1e6 end
        return sqrt((wx - me.x) ^ 2 + (wy - me.y) ^ 2)
    end

    ------------------------------------------------------------------ data
    local function questLocation(id)
        local m, x, y = call(QL.GetNextWaypoint, id)
        if m and x and y then return m, x, y end
        for _, map in ipairs({ me.map, me.zone }) do
            for _, q in ipairs((map and call(QL.GetQuestsOnMap, map)) or {}) do
                if q.questID == id and q.x then return map, q.x, q.y end
            end
        end
    end
    local function questComplete(id)
        if call(QL.ReadyForTurnIn, id) or call(QL.IsComplete, id) then return true end
        local objs = call(QL.GetQuestObjectives, id)
        if not objs or #objs == 0 then return false end
        for _, o in ipairs(objs) do if not o.finished then return false end end
        return true
    end
    local function objectiveText(id)
        for _, o in ipairs(call(QL.GetQuestObjectives, id) or {}) do
            if not o.finished and o.text then return o.text end
        end
    end

    local function questDone(id) return call(QL.IsQuestFlaggedCompleted, id) and true or false end
    local requested = {}
    local function questGivers()
        local out = {}
        local map = me.zone
        if not map then return out end
        local level = UnitLevel("player") or 1
        for id, g in pairs(givers[map] or {}) do
            local fits = (not g.faction or g.faction == faction) and (not g.minLevel or g.minLevel <= level)
                and (not g.level or g.level >= level - 6)
            if fits and not db.ignore[id] and not questDone(id) then
                out[#out + 1] = { id = id, name = g.title, map = map, x = g.x, y = g.y, npc = g.npc, level = g.level }
            end
        end
        if not C_QuestLine then return out end
        if not requested[map] and C_QuestLine.RequestQuestLinesForMap then
            requested[map] = true
            call(C_QuestLine.RequestQuestLinesForMap, map)
        end
        for _, l in ipairs(call(C_QuestLine.GetAvailableQuestLines, map) or {}) do
            if l.questID and l.x and not l.isHidden and not db.ignore[l.questID] then
                out[#out + 1] = { id = l.questID, name = l.questName, map = map, x = l.x, y = l.y }
            end
        end
        return out
    end

    local function zoneRange(name)
        for _, z in ipairs(ZONES[faction] or {}) do if z[1] == name then return z[2], z[3] end end
    end
    local function nextZones(level)
        local out, here = {}, GetRealZoneText and GetRealZoneText()
        for _, z in ipairs(ZONES[faction] or {}) do
            local raceOK = not z.race or z.race:find(race or "", 1, true)
            if raceOK and level >= z[2] and level <= z[3] - 1 and z[1] ~= here then out[#out + 1] = z end
            if #out >= 2 then break end
        end
        return out
    end

    ------------------------------------------------------------------ route building
    local steps = {}
    local xpScale = 100
    local function clean(v) if v == nil or ns.IsSecret(v) then return nil end return v end
    db.classDone = db.classDone or {}
    local soonRef
    local function build()
        updateMe()
        wipe(steps)
        local level = UnitLevel("player") or 1
        local onLog = {}
        xpScale = 0
        local n = 0
        for i = 1, (call(QL.GetNumQuestLogEntries) or 0) do
            local q = call(QL.GetInfo, i)
            local xp = q and not q.isHeader and q.questID and clean(call(GetQuestLogRewardXP, q.questID))
            if xp and xp > 0 then xpScale, n = xpScale + xp, n + 1 end
        end
        xpScale = n > 0 and xpScale / n or 100
        for i = 1, (call(QL.GetNumQuestLogEntries) or 0) do
            local q = call(QL.GetInfo, i)
            if q and not q.isHeader and not q.isHidden and q.questID and not db.ignore[q.questID] then
                onLog[q.questID] = true
                local done = questComplete(q.questID)
                local m, x, y = questLocation(q.questID)
                local d = m and distance(m, x, y)
                local xp = clean(call(GetQuestLogRewardXP, q.questID)) or 0
                local tag = call(QL.GetQuestTagInfo, q.questID)
                local tn = tag and tag.tagName
                local group = (q.suggestedGroup and q.suggestedGroup > 1) or (tn and (tn:find("Elite") or tn:find("Group")
                    or tn:find("Dungeon")))
                local s = { kind = done and "turnin" or "objective", id = q.questID, name = q.title or "?",
                    level = q.level, map = m, x = x, y = y, dist = d, xp = xp,
                    detail = done and "Hand in" or objectiveText(q.questID) }
                -- Efficiency: distance weighed against XP. Hand-ins first (XP already earned); grey and
                -- group/elite quests drop down; quests far above your level go last.
                local value = 0.5 + math.min(2, xp / math.max(1, xpScale))
                s.cost = (d or 5000) * (done and 0.5 or 1) / value
                if q.level and q.level <= level - 6 then s.cost = s.cost + 1500 s.grey = true end
                if group then s.cost = s.cost + 2000 s.group = true end
                if q.level and q.level > level + 3 then s.cost = s.cost + 3000 s.hard = true end
                steps[#steps + 1] = s
            end
        end
        for _, g in ipairs(questGivers()) do
            if not onLog[g.id] then
                local d = distance(g.map, g.x, g.y)
                steps[#steps + 1] = { kind = "pickup", id = g.id, name = g.name or "Quest", map = g.map, x = g.x, y = g.y,
                    level = g.level, dist = d, cost = (d or 5000) * 0.9, detail = "Pick up" .. (g.npc and (" from " .. g.npc) or "") }
            end
        end
        -- class trainer on even levels (spells come every two levels)
        if level >= 2 and level % 2 == 0 and (db.trained or 0) < level then
            steps[#steps + 1] = { kind = "train", name = "Visit your class trainer", detail = "New spells at level " .. level,
                cost = 400 }
        end
        for _, c in ipairs(CLASS_STEPS[class] or {}) do
            local known = c[4] and (call(IsPlayerSpell, c[4]) or call(C_SpellBook and C_SpellBook.IsSpellKnown, c[4]))
            if known then db.classDone[c[2]] = true end
            if level >= c[1] and level < c[1] + 8 and not db.classDone[c[2]] then
                steps[#steps + 1] = { kind = "class", name = c[2], detail = c[3] .. " (right-click when done)", cost = 300,
                    classKey = c[2] }
            end
        end
        -- outlevelled this zone, or nothing left to do here
        local lo, hi = zoneRange(GetRealZoneText and GetRealZoneText() or "")
        local busy = 0
        for _, s in ipairs(steps) do if s.kind ~= "train" and not s.hard then busy = busy + 1 end end
        if (hi and level >= hi) or busy == 0 then
            for _, z in ipairs(nextZones(level)) do
                local id = zoneID(z[1])
                steps[#steps + 1] = { kind = "travel", name = "Head to " .. z[1], detail = ("levels %d-%d"):format(z[2], z[3]),
                    map = id, x = id and 0.5, y = id and 0.5, cost = busy == 0 and 100 or 2500 }
            end
        end
        table.sort(steps, function(a, b) return a.cost < b.cost end)
    end

    ------------------------------------------------------------------ window
    local W, ROWS = 300, 8
    local win, placed = ns.Panel("Journey", W, 66 + ROWS * 30, "Journey")
    if not placed then win:SetPoint("TOPLEFT", UIParent, "TOPLEFT", 20, -400) end
    win:SetShown(not db.hidden)
    ns.Button(win, "x", 16, 16, function() win:Hide() db.hidden = true end):SetPoint("TOPRIGHT", -3, -3)
    local autoBtn = ns.Button(win, "", 54, 16)
    autoBtn:SetPoint("TOPRIGHT", -22, -3)
    local function paintAuto() autoBtn.text:SetText(db.auto and "Auto: on" or "Auto: off") end
    autoBtn:SetScript("OnClick", function() db.auto = not db.auto paintAuto() end)
    paintAuto()
    local sub = ns.Text(win, "GameFontDisableSmall", "TOPLEFT", 8, -22)
    sub:SetWidth(W - 16)
    sub:SetJustifyH("LEFT")

    local copy = ns.Panel("JourneyCopy", 360, 54, "Press Ctrl+C to copy, then paste into your browser")
    copy:SetFrameStrata("DIALOG")
    copy:Hide()
    local box = CreateFrame("EditBox", nil, copy)
    box:SetPoint("BOTTOMLEFT", 8, 8)
    box:SetSize(344, 18)
    box:SetFontObject("GameFontHighlightSmall")
    box:SetAutoFocus(true)
    box:SetScript("OnEscapePressed", function() copy:Hide() end)
    box:SetScript("OnEnterPressed", function() copy:Hide() end)

    local pinnedUntil, lastTop = 0, nil
    local function setWay(s, pin)
        if not (s and s.map and s.x) then return end
        ns.SetWaypoint(s.map, s.x, s.y, s.name)
        if pin then pinnedUntil = GetTime() + 60 end
    end

    local rows = {}
    for i = 1, ROWS do
        local r = CreateFrame("Button", nil, win)
        r:SetSize(W - 12, 28)
        r:SetPoint("TOPLEFT", 6, -58 - (i - 1) * 30)
        r:RegisterForClicks("LeftButtonUp", "RightButtonUp")
        local hl = r:CreateTexture(nil, "HIGHLIGHT")
        hl:SetAllPoints()
        hl:SetColorTexture(ns.Theme.gold[1], ns.Theme.gold[2], ns.Theme.gold[3], 0.08)
        r.line = r:CreateTexture(nil, "ARTWORK")
        r.line:SetPoint("BOTTOMLEFT", 0, -1) r.line:SetPoint("BOTTOMRIGHT", 0, -1) r.line:SetHeight(1)
        r.line:SetColorTexture(ns.Theme.trim[1], ns.Theme.trim[2], ns.Theme.trim[3], 0.18)
        r.top = ns.Text(r, "GameFontHighlightSmall", "TOPLEFT", 2, -2)
        r.top:SetWidth(W - 70) r.top:SetJustifyH("LEFT") r.top:SetWordWrap(false)
        r.bottom = ns.Text(r, "GameFontDisableSmall", "TOPLEFT", 20, -15)
        r.bottom:SetWidth(W - 90) r.bottom:SetJustifyH("LEFT") r.bottom:SetWordWrap(false)
        r.dist = ns.Text(r, "GameFontDisableSmall", "TOPRIGHT", -2, -2)
        r:SetScript("OnClick", function(s, btn)
            local st = s.step
            if not st then return end
            if btn == "RightButton" and st.classKey then
                db.classDone[st.classKey] = true
                ns.Print("marked done: " .. st.name)
                if soonRef then soonRef() end
            elseif btn == "RightButton" and st.kind == "train" then
                db.trained = UnitLevel("player")
                if soonRef then soonRef() end
            elseif btn == "RightButton" and st.id then
                db.ignore[st.id] = true
                ns.Print("Journey will skip " .. st.name .. ". /omni guide reset brings it back.")
            elseif IsShiftKeyDown() and st.id then
                copy:ClearAllPoints() copy:SetPoint("BOTTOM", win, "TOP", 0, 4) copy:Show()
                box:SetText("https://www.wowhead.com/forever/quest=" .. st.id) box:HighlightText() box:SetFocus()
            elseif st.map then
                setWay(st, true)
            else
                ns.Print(st.name .. ": no map location from the game.")
            end
        end)
        r:SetScript("OnEnter", function(s)
            local st = s.step
            if not st then return end
            GameTooltip:SetOwner(s, "ANCHOR_RIGHT")
            GameTooltip:AddLine(st.name, 1, 0.82, 0.45)
            if st.id then
                for _, o in ipairs(call(QL.GetQuestObjectives, st.id) or {}) do
                    if o.text then GameTooltip:AddLine(o.text, o.finished and 0.5 or 1, 1, o.finished and 0.5 or 1) end
                end
            elseif st.detail then GameTooltip:AddLine(st.detail, 1, 1, 1) end
            GameTooltip:AddLine("Click: waypoint   Shift-click: Wowhead   Right-click: skip", 0.6, 0.6, 0.6)
            GameTooltip:Show()
        end)
        r:SetScript("OnLeave", function() GameTooltip:Hide() end)
        rows[i] = r
    end

    local function yards(d)
        if not d then return "" end
        if d >= 1e6 then return "far" end
        return ("%d yd"):format(floor(d + 0.5))
    end

    local function paint()
        local level = UnitLevel("player") or 1
        local zone = GetRealZoneText and GetRealZoneText() or ""
        local lo, hi = zoneRange(zone)
        sub:SetText(("Level %d  |  %s%s"):format(level, zone, lo and (" (%d-%d)"):format(lo, hi) or "")
            .. (CLASS_TIP[class] and ("\n|cffb09060" .. CLASS_TIP[class] .. "|r") or ""))
        for i = 1, ROWS do
            local r, s = rows[i], steps[i]
            r.step = s
            if s then
                local color = s.hard and "|cffff7070" or s.grey and "|cff9d9d9d" or KIND_COLOR[s.kind]
                local lvl = s.level and ("|cff999999[" .. s.level .. "]|r ") or ""
                r.top:SetText(ICON[s.kind] .. " " .. lvl .. color .. s.name .. "|r")
                local flags = (s.group and " |cffff9040group|r" or "") .. (s.grey and " |cff888888low xp|r" or "")
                    .. (s.hard and " |cffff7070too high|r" or "")
                r.bottom:SetText((s.detail or "") .. flags)
                r.dist:SetText(yards(s.dist) .. ((s.xp and s.xp > 0) and ("  |cffd9b36c" .. s.xp .. " xp|r") or ""))
                r:Show()
            else
                r:Hide()
            end
        end
        if not steps[1] then rows[1].top:SetText("Nothing found nearby yet.") rows[1]:Show() end
    end

    local function refresh()
        build()
        if win:IsShown() then paint() end
        local top = steps[1]
        if top and top.map and GetTime() > pinnedUntil and (not lastTop or lastTop.id ~= top.id or lastTop.kind ~= top.kind
            or lastTop.name ~= top.name) then
            setWay(top)
        end
        lastTop = top
    end

    local pending
    local function soon()
        if pending then return end
        pending = true
        C_Timer.After(0.5, function() pending = false ns.Safe("Journey", refresh) end)
    end
    soonRef = soon
    for _, e in ipairs({ "QUEST_LOG_UPDATE", "QUEST_ACCEPTED", "QUEST_TURNED_IN", "QUEST_REMOVED", "ZONE_CHANGED_NEW_AREA",
        "PLAYER_LEVEL_UP", "QUESTLINE_UPDATE", "PLAYER_ENTERING_WORLD" }) do
        ns:On(e, soon, "Journey")
    end
    ns:On("TRAINER_SHOW", function() db.trained = UnitLevel("player") soon() end, "Journey")
    C_Timer.NewTicker(2, function() if win:IsShown() then ns.Safe("Journey", refresh) end end)

    ------------------------------------------------------------------ learning quest givers
    local function here()
        updateMe()
        local p = me.zone and call(C_Map.GetPlayerMapPosition, me.zone, "player")
        if p then return me.zone, p.x, p.y end
    end
    local function learn(id, title, level, npcUnit)
        if not id or ns.IsSecret(id) then return end
        local map, x, y = here()
        if not map then return end
        givers[map] = givers[map] or {}
        local g = givers[map][id] or {}
        g.title = title or g.title
        g.level = level or g.level
        g.npc = (npcUnit and UnitExists(npcUnit) and UnitName(npcUnit)) or g.npc
        g.x, g.y, g.faction = x, y, faction
        g.minLevel = math.min(g.minLevel or 99, UnitLevel("player") or 1)
        givers[map][id] = g
    end
    ns:On("QUEST_DETAIL", function()
        local id = call(GetQuestID)
        learn(id, call(GetTitleText), nil, "npc")
    end, "Journey learn")
    ns:On("GOSSIP_SHOW", function()
        if not C_GossipInfo then return end
        for _, q in ipairs(call(C_GossipInfo.GetAvailableQuests) or {}) do
            learn(q.questID, q.title, q.questLevel, "npc")
        end
    end, "Journey learn")
    ns:On("QUEST_GREETING", function()
        for i = 1, (call(GetNumAvailableQuests) or 0) do
            local title = call(GetAvailableTitle, i)
            local id = GetAvailableQuestInfo and select(5, pcall(GetAvailableQuestInfo, i))
            if type(id) == "number" then learn(id, title, nil, "npc") end
        end
    end, "Journey learn")

    ------------------------------------------------------------------ automation (Shift skips)
    local function wanted()
        return db.auto and not IsShiftKeyDown()
    end
    ns:On("QUEST_DETAIL", function()
        if wanted() then call(AcceptQuest) end
    end, "Journey auto")
    ns:On("QUEST_PROGRESS", function()
        if wanted() and call(IsQuestCompletable) then call(CompleteQuest) end
    end, "Journey auto")
    ns:On("QUEST_COMPLETE", function()
        if wanted() and (call(GetNumQuestChoices) or 0) <= 1 then call(GetQuestReward, 1) end
    end, "Journey auto")
    ns:On("GOSSIP_SHOW", function()
        if not wanted() or not C_GossipInfo then return end
        for _, q in ipairs(call(C_GossipInfo.GetActiveQuests) or {}) do
            if q.isComplete and q.questID then call(C_GossipInfo.SelectActiveQuest, q.questID) return end
        end
        for _, q in ipairs(call(C_GossipInfo.GetAvailableQuests) or {}) do
            if q.questID and not q.isTrivial then call(C_GossipInfo.SelectAvailableQuest, q.questID) return end
        end
    end, "Journey auto")

    ------------------------------------------------------------------ commands
    local function cmd(arg)
        arg = (arg or ""):lower()
        if arg == "reset" then
            wipe(db.ignore)
            ns.Print("Journey: skipped quests restored.")
            soon()
        elseif arg == "auto" then
            db.auto = not db.auto
            paintAuto()
            ns.Print("Journey auto accept / hand-in: " .. (db.auto and "on" or "off") .. " (hold Shift to skip once).")
        else
            win:SetShown(not win:IsShown())
            db.hidden = not win:IsShown()
            if win:IsShown() then soon() end
        end
    end
    if not ns.commands.guide then ns.Command("guide", "/omni guide [auto|reset] - Journey: automatic leveling route", cmd) end
    ns.Command("journey", "/omni journey [auto|reset] - Journey: automatic leveling route", cmd)
end)
