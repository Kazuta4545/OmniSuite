-- Mounts: pick a mount from a list and get step-by-step waypoints to obtain it.
-- Data below is hand-written by OmniSuite from public facts (community guide sites such as
-- wowforever.be and conquestcapped.com, plus general Classic knowledge). No database was copied.
-- Coordinates marked approx = true are from memory and still need checking in game.
-- Zones are given by name and resolved to map IDs at runtime, so they survive map ID differences.
local _, ns = ...

-- f = faction ("A", "H" or nil for both). steps = { zone, x, y, text } (x, y in 0-100 map units).
local MOUNTS = {
    -- Racial vendors (level 40, riding skill required)
    { name = "Horses (Brown, Chestnut, Pinto)", kind = "Vendor", f = "A", cost = "40g", lvl = 40,
      steps = { { "Elwynn Forest", 84.2, 65.5, "Katie Hunter, Eastvale Logging Camp" } } },
    { name = "Swift Steeds (Brown, Palomino, White)", kind = "Vendor", f = "A", cost = "1000g", lvl = 60,
      steps = { { "Elwynn Forest", 84.2, 65.5, "Katie Hunter, Eastvale Logging Camp" } } },
    { name = "Black Stallion", kind = "Vendor", f = "A", cost = "42g 10s", lvl = 40,
      steps = { { "Wetlands", nil, nil, "Unger Statforth (location not yet checked)" } } },
    { name = "Rams (Brown, Gray, White)", kind = "Vendor", f = "A", cost = "40g", lvl = 40,
      steps = { { "Dun Morogh", 63.5, 50.6, "Veron Amberstill, outside Amberstill Ranch" } } },
    { name = "Swift Rams", kind = "Vendor", f = "A", cost = "1000g", lvl = 60,
      steps = { { "Dun Morogh", 63.5, 50.6, "Veron Amberstill" } } },
    { name = "Mechanostriders", kind = "Vendor", f = "A", cost = "40g", lvl = 40,
      steps = { { "Dun Morogh", 49.2, 48.0, "Milli Featherwhistle, Steelgrill's Depot" } } },
    { name = "Swift Mechanostriders", kind = "Vendor", f = "A", cost = "1000g", lvl = 60,
      steps = { { "Dun Morogh", 49.2, 48.0, "Milli Featherwhistle" } } },
    { name = "Sabers (Spotted/Striped Frost, Striped Night)", kind = "Vendor", f = "A", cost = "42g 10s", lvl = 40,
      steps = { { "Darnassus", 38.3, 15.8, "Lelanai, Cenarion Enclave", approx = true } } },
    { name = "Swift Sabers (Frost, Mist, Storm)", kind = "Vendor", f = "A", cost = "1000g", lvl = 60,
      steps = { { "Darnassus", 38.3, 15.8, "Lelanai", approx = true } } },
    { name = "Wolves (Brown, Dire, Timber)", kind = "Vendor", f = "H", cost = "40g", lvl = 40,
      steps = { { "Orgrimmar", 69.4, 12.6, "Ogunaro Wolfrunner, Valley of Honor", approx = true } } },
    { name = "Swift Wolves", kind = "Vendor", f = "H", cost = "888g 88s", lvl = 60,
      steps = { { "Orgrimmar", 69.4, 12.6, "Ogunaro Wolfrunner", approx = true } } },
    { name = "Raptors (Emerald, Turquoise, Violet)", kind = "Vendor", f = "H", cost = "42g 10s", lvl = 40,
      steps = { { "Durotar", 55.2, 75.6, "Zjolnir, Sen'jin Village" } } },
    { name = "Swift Raptors", kind = "Vendor", f = "H", cost = "1000g", lvl = 60,
      steps = { { "Durotar", 55.2, 75.6, "Zjolnir, Sen'jin Village" } } },
    { name = "Kodos (Brown, Gray)", kind = "Vendor", f = "H", cost = "35g 55s", lvl = 40,
      steps = { { "Mulgore", 47.5, 58.5, "Harb Clawhoof, Bloodhoof Village" } } },
    { name = "Great Kodos (Brown, Gray, White)", kind = "Vendor", f = "H", cost = "1052g", lvl = 60,
      steps = { { "Mulgore", 47.5, 58.5, "Harb Clawhoof, Bloodhoof Village" } } },
    { name = "Skeletal Horses (Blue, Brown, Red)", kind = "Vendor", f = "H", cost = "40-42g", lvl = 40,
      steps = { { "Tirisfal Glades", 59.8, 52.6, "Zachariah Post, Brill", approx = true } } },
    { name = "Skeletal Warhorses (Green, Purple)", kind = "Vendor", f = "H", cost = "1052g", lvl = 60,
      steps = { { "Tirisfal Glades", 59.8, 52.6, "Zachariah Post, Brill", approx = true } } },

    -- Forever additions
    { name = "Galestriders (Empyrean, Stormy, Umber)", kind = "Vendor", cost = "20g", lvl = 40,
      note = "Needs Galestrider Riding.",
      steps = { { "Zephras Isle", nil, nil, "Genn Fairweather (location not yet checked)" } } },
    { name = "Swift Galestriders", kind = "Vendor", cost = "200g", lvl = 60, note = "Needs Galestrider Riding.",
      steps = { { "Zephras Isle", nil, nil, "Genn Fairweather (location not yet checked)" } } },
    { name = "Pack Kodo (Alliance)", kind = "Reputation", f = "A", cost = "6000 Merchant's Favor", lvl = 60,
      note = "Exalted with Azeroth Commerce Authority (sources disagree on details).",
      steps = { { "Redridge Mountains", nil, nil, "Huey Sunnydale (location not yet checked)" } } },
    { name = "Pack Kodo (Horde)", kind = "Reputation", f = "H", cost = "6000 Merchant's Favor", lvl = 60,
      note = "Exalted with Durotar Supply and Logistics (sources disagree on details).",
      steps = { { "The Barrens", nil, nil, "Okamache (location not yet checked)" } } },
    { name = "First riding mount quest", kind = "Quest", lvl = 40,
      note = "Forever reportedly gives a free first mount by racial quest at 40 (e.g. 'Your First Riding Wolf'). Unconfirmed.",
      steps = { { nil, nil, nil, "Visit your racial mount vendor at level 40 and look for the quest" } } },

    -- Reputation / PvP
    { name = "Winterspring Frostsaber", kind = "Reputation", f = "A", cost = "1125g", lvl = 60,
      note = "Exalted with Wintersaber Trainers (long daily-style grind).",
      steps = { { "Winterspring", 49.9, 9.8, "Rivern Frostwind, north of Everlook" } } },
    { name = "Stormpike Battle Charger", kind = "Reputation", f = "A", cost = "800g", lvl = 60,
      note = "Exalted with Stormpike Guard (Alterac Valley).",
      steps = { { "Alterac Mountains", 41.8, 80.4, "Gaelden Hammersmith, outside Alterac Valley", approx = true } } },
    { name = "Frostwolf Howler", kind = "Reputation", f = "H", cost = "800g", lvl = 60,
      note = "Exalted with Frostwolf Clan (Alterac Valley).",
      steps = { { "Alterac Mountains", 62.9, 59.3, "Grunnda Wolfheart, outside Alterac Valley", approx = true } } },
    { name = "Black War mounts (Alliance)", kind = "PvP", f = "A", cost = "100g", lvl = 60, note = "PvP Rank 11.",
      steps = { { nil, nil, nil, "Lieutenant Karter (battleground vendor area, not yet checked)" } } },
    { name = "Black War mounts (Horde)", kind = "PvP", f = "H", cost = "100g", lvl = 60, note = "PvP Rank 11.",
      steps = { { nil, nil, nil, "Raider Bork (battleground vendor area, not yet checked)" } } },

    -- Drops (farmable)
    { name = "Deathcharger's Reins", kind = "Drop", lvl = 58, chance = 0.8, boss = "Baron Rivendare",
      note = "Stratholme undead side. No weekly lockout (5 instances per hour cap).",
      steps = { { "Eastern Plaguelands", 47.9, 23.9, "Stratholme service entrance (undead side)", approx = true },
                { nil, nil, nil, "Clear to Baron Rivendare at the end of the undead side" } } },
    { name = "Swift Razzashi Raptor", kind = "Drop", lvl = 60, chance = 1, boss = "Bloodlord Mandokir",
      note = "Zul'Gurub raid.",
      steps = { { "Stranglethorn Vale", 53.8, 17.4, "Zul'Gurub entrance", approx = true },
                { nil, nil, nil, "Kill Bloodlord Mandokir" } } },
    { name = "Swift Zulian Tiger", kind = "Drop", lvl = 60, chance = 1, boss = "High Priest Thekal",
      note = "Zul'Gurub raid.",
      steps = { { "Stranglethorn Vale", 53.8, 17.4, "Zul'Gurub entrance", approx = true },
                { nil, nil, nil, "Kill High Priest Thekal" } } },
    { name = "Qiraji Battle Tanks (Blue, Green, Red, Yellow)", kind = "Drop", lvl = 60,
      note = "Drop from trash in Ahn'Qiraj (40); only usable inside AQ.",
      steps = { { "Silithus", 28.6, 92.4, "Gates of Ahn'Qiraj", approx = true } } },
}

ns:Module("Mounts", "Mount finder", "pick a mount, get waypoints to obtain it  (/omni mounts)", function(db)
    db.owned = db.owned or {}
    db.tries = db.tries or {}
    local faction = UnitFactionGroup and UnitFactionGroup("player")
    local myF = faction == "Alliance" and "A" or faction == "Horde" and "H" or nil

    -- Resolve zone names to map IDs once.
    local zoneIDs
    local function zoneID(name)
        if not name then return nil end
        if not zoneIDs then
            zoneIDs = {}
            pcall(function()
                for _, root in ipairs({ 947, 946, 1414, 1415 }) do
                    for _, m in ipairs(C_Map.GetMapChildrenInfo(root, nil, true) or {}) do
                        if m.name and not zoneIDs[m.name] then zoneIDs[m.name] = m.mapID end
                    end
                end
            end)
            -- Fallback: Forever may use different map roots, so scan map IDs directly.
            if not next(zoneIDs) then
                pcall(function()
                    for id = 1, 2500 do
                        local m = C_Map.GetMapInfo(id)
                        if m and m.name and not zoneIDs[m.name] then zoneIDs[m.name] = id end
                    end
                end)
            end
        end
        return zoneIDs[name]
    end

    -- Is the mount already collected? Uses the mount journal when present, else the manual mark.
    local journal = {}
    local function scanJournal()
        wipe(journal)
        pcall(function()
            for _, id in ipairs(C_MountJournal.GetMountIDs() or {}) do
                local n, _, _, _, _, _, _, _, _, _, collected = C_MountJournal.GetMountInfoByID(id)
                if n and collected then journal[n] = true end
            end
        end)
    end
    local function owned(m)
        if db.owned[m.name] then return true end
        return journal[m.name] or journal[(m.name:gsub("'s Reins", ""))] or false
    end

    local win, placed = ns.Panel("Mounts", 580, 340, "Mount finder")
    if not placed then win:SetPoint("CENTER") end
    win:SetFrameStrata("HIGH")
    win:Hide()
    tinsert(UISpecialFrames, "OmniSuiteMounts") -- Escape closes the window
    ns.Button(win, "x", 16, 16, function() win:Hide() end):SetPoint("TOPRIGHT", -3, -3)

    local search = CreateFrame("EditBox", nil, win, "BackdropTemplate")
    ns.Skin(search, 1)
    search:SetSize(190, 18)
    search:SetPoint("TOPLEFT", 6, -22)
    search:SetFontObject("GameFontHighlightSmall")
    search:SetTextInsets(4, 4, 0, 0)
    search:SetAutoFocus(false)
    search:SetScript("OnEscapePressed", search.ClearFocus)
    search:SetScript("OnEnterPressed", search.ClearFocus)
    local hint = ns.Text(search, "GameFontDisableSmall", "LEFT", 5, 0, "Search...")
    search:SetScript("OnEditFocusGained", function() hint:Hide() end)
    search:SetScript("OnEditFocusLost", function(s) hint:SetShown(s:GetText() == "") end)

    local showAll = false
    local allBtn = ns.Button(win, "My faction", 70, 18)
    allBtn:SetPoint("LEFT", search, "RIGHT", 4, 0)

    local LINES, list, offset, selected = 14, {}, 0, nil
    local rows = {}
    local detail = ns.Text(win, "GameFontHighlightSmall", "TOPLEFT", 290, -24)
    detail:SetWidth(270)
    detail:SetJustifyH("LEFT")
    detail:SetSpacing(2)

    local function filter()
        wipe(list)
        local q = (search:GetText() or ""):lower()
        for _, m in ipairs(MOUNTS) do
            if (showAll or not m.f or m.f == myF) and (q == "" or m.name:lower():find(q, 1, true)
                or m.kind:lower():find(q, 1, true)) then
                list[#list + 1] = m
            end
        end
        offset = math.max(0, math.min(offset, #list - LINES))
    end

    local stepButtons = {}
    local paint
    local function goStep(m, i)
        local s = m.steps[i]
        if not s then return end
        local id = zoneID(s[1])
        if id and s[2] then
            ns.SetWaypoint(id, s[2] / 100, s[3] / 100, s[4])
            ns.Print(("waypoint: %s (%s %.1f, %.1f)%s"):format(s[4], s[1], s[2], s[3], s.approx and " - approx" or ""))
        else
            ns.Print(s[4] .. (s[1] and (" in " .. s[1]) or "") .. " - no coordinates yet.")
        end
    end

    function paint()
        for i = 1, LINES do
            local m, r = list[i + offset], rows[i]
            if m then
                local c = owned(m) and "|cff55ff55" or (m == selected and "|cffffd100" or "|cffffffff")
                r.text:SetText(c .. m.name .. "|r |cff888888" .. m.kind .. "|r")
                r.m = m
                r:Show()
            else
                r:Hide()
            end
        end
        for _, b in ipairs(stepButtons) do b:Hide() end
        local m = selected
        if not m then detail:SetText("Select a mount on the left.") return end
        local t = { "|cffffd100" .. m.name .. "|r", m.kind .. (m.cost and ("  -  " .. m.cost) or "")
            .. (m.lvl and ("  -  level " .. m.lvl) or "") }
        if m.f then t[#t + 1] = m.f == "A" and "|cff4488ffAlliance|r" or "|cffff4444Horde|r" end
        if m.note then t[#t + 1] = "|cffaaaaaa" .. m.note .. "|r" end
        if m.chance then
            local n = db.tries[m.name] or 0
            local p = 1 - (1 - m.chance / 100) ^ n
            t[#t + 1] = ("Drop ~%.1f%%.  Attempts: %d  (%.0f%% luck curve)"):format(m.chance, n, p * 100)
        end
        if owned(m) then t[#t + 1] = "|cff55ff55Collected|r" end
        t[#t + 1] = " "
        t[#t + 1] = "|cffffd100How to get it:|r"
        detail:SetText(table.concat(t, "\n"))
        local y = -30 - detail:GetStringHeight()
        for i, s in ipairs(m.steps) do
            local b = stepButtons[i]
            if not b then
                b = ns.Button(win, "", 270, 18)
                b.text:ClearAllPoints()
                b.text:SetPoint("LEFT", 4, 0)
                b.text:SetWidth(262)
                b.text:SetJustifyH("LEFT")
                b.text:SetWordWrap(false)
                stepButtons[i] = b
            end
            b:SetScript("OnClick", function() ns.Safe("Mounts step", goStep, m, i) end)
            b.text:SetText(i .. ". " .. s[4] .. (s[2] and " |cffd9b36c[way]|r" or ""))
            b:ClearAllPoints()
            b:SetPoint("TOPLEFT", 290, y)
            b:Show()
            y = y - 20
        end
    end

    for i = 1, LINES do
        local r = CreateFrame("Button", nil, win)
        r:SetSize(278, 19)
        r:SetPoint("TOPLEFT", 6, -44 - (i - 1) * 19)
        r.text = ns.Text(r, "GameFontHighlightSmall", "LEFT", 2, 0)
        r.text:SetWidth(274)
        r.text:SetJustifyH("LEFT")
        r.text:SetWordWrap(false)
        local hl = r:CreateTexture(nil, "HIGHLIGHT")
        hl:SetAllPoints()
        hl:SetColorTexture(0.85, 0.7, 0.4, 0.15)
        r:SetScript("OnClick", function(s) selected = s.m paint() end)
        rows[i] = r
    end
    win:EnableMouseWheel(true)
    win:SetScript("OnMouseWheel", function(_, d)
        offset = math.max(0, math.min(offset - d * 3, #list - LINES))
        paint()
    end)
    search:SetScript("OnTextChanged", function() filter() paint() end)
    allBtn:SetScript("OnClick", function()
        showAll = not showAll
        allBtn.text:SetText(showAll and "All factions" or "My faction")
        filter() paint()
    end)

    -- Bottom buttons
    ns.Button(win, "Waypoint", 70, 20, function() if selected then goStep(selected, 1) end end)
        :SetPoint("BOTTOMLEFT", 290, 8)
    local tryBtn = ns.Button(win, "+1 try", 60, 20, function(_, btn)
        if not selected then return end
        local n = (db.tries[selected.name] or 0) + (btn == "RightButton" and -1 or 1)
        db.tries[selected.name] = n > 0 and n or nil
        paint()
    end)
    tryBtn:RegisterForClicks("LeftButtonUp", "RightButtonUp")
    tryBtn:SetPoint("BOTTOMLEFT", 364, 8)
    ns.Button(win, "Got it", 60, 20, function()
        if selected then db.owned[selected.name] = not db.owned[selected.name] or nil paint() end
    end):SetPoint("BOTTOMLEFT", 428, 8)

    local copy = ns.Panel("MountCopy", 380, 54, "Press Ctrl+C to copy, then paste into your browser")
    copy:SetFrameStrata("DIALOG")
    copy:Hide()
    copy:SetScript("OnShow", function(s) s:ClearAllPoints() s:SetPoint("BOTTOM", win, "TOP", 0, 4) end)
    local box = CreateFrame("EditBox", nil, copy)
    box:SetPoint("BOTTOMLEFT", 8, 8)
    box:SetSize(364, 18)
    box:SetFontObject("GameFontHighlightSmall")
    box:SetAutoFocus(true)
    box:SetScript("OnEscapePressed", function() copy:Hide() end)
    box:SetScript("OnEnterPressed", function() copy:Hide() end)
    ns.Button(win, "Wowhead", 66, 20, function()
        if not selected then return end
        local q = selected.name:gsub("%s*%b()", ""):gsub(" ", "+")
        copy:Show()
        box:SetText("https://www.wowhead.com/forever/search?q=" .. q)
        box:HighlightText()
        box:SetFocus()
    end):SetPoint("BOTTOMLEFT", 492, 8)

    -- Count boss kills toward drop attempts automatically.
    ns:On("ENCOUNTER_END", function(_, name, _, _, success)
        if success ~= 1 or ns.IsSecret(name) then return end
        for _, m in ipairs(MOUNTS) do
            if m.boss and m.boss == name then
                db.tries[m.name] = (db.tries[m.name] or 0) + 1
                ns.Print(("%s attempt #%d for %s."):format(name, db.tries[m.name], m.name))
            end
        end
    end, "Mounts")

    local function toggle()
        if win:IsShown() then win:Hide() return end
        scanJournal()
        filter()
        paint()
        win:Show()
    end
    ns.Command("mounts", "/omni mounts - mount finder with waypoints", toggle)
end)
