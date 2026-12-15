-- Quests: compact quest list with objective progress, click-to-waypoint, optional auto accept / turn-in.
-- There is no quest database here: locations come from whatever the game client itself knows.
local _, ns = ...

ns:Module("Quests", "Quest list", "progress list, click for waypoint, auto accept/turn-in", function(db)
    local ROWS, ROWH = 20, 16
    local win, placed = ns.Panel("Quests", 280, 26 + ROWS * ROWH, "Quests")
    if not placed then win:SetPoint("RIGHT", UIParent, "RIGHT", -40, 60) end
    win:SetShown(db.shown and true or false)
    ns.Button(win, "x", 16, 16, function() win:Hide() db.shown = false end):SetPoint("TOPRIGHT", -3, -3)

    local function locate(questID)
        local map, x, y
        pcall(function() map, x, y = C_QuestLog.GetNextWaypoint(questID) end)
        if map and x and y then return map, x, y end
        local pm = C_Map.GetBestMapForUnit("player")
        local onMap
        pcall(function() onMap = pm and C_QuestLog.GetQuestsOnMap(pm) end)
        for _, q in ipairs(onMap or {}) do
            if q.questID == questID and q.x and q.y then return pm, q.x, q.y end
        end
    end

    local rows = {}
    for i = 1, ROWS do
        local r = CreateFrame("Button", nil, win)
        r:SetSize(268, ROWH)
        r:SetPoint("TOPLEFT", 6, -6 - i * ROWH)
        r.text = ns.Text(r, "GameFontHighlightSmall", "LEFT", 0, 0)
        r.text:SetWidth(268)
        r.text:SetJustifyH("LEFT")
        r.text:SetWordWrap(false)
        r:SetScript("OnClick", function(s)
            if not s.questID then return end
            local map, x, y = locate(s.questID)
            if map then
                ns.SetWaypoint(map, x, y, s.title)
                ns.Print("waypoint: " .. s.title)
            else
                ns.Print("the game has no map location for " .. s.title .. ".")
            end
        end)
        r:SetScript("OnEnter", function(s)
            if not s.questID then return end
            GameTooltip:SetOwner(s, "ANCHOR_LEFT")
            GameTooltip:AddLine(s.title)
            for _, o in ipairs(C_QuestLog.GetQuestObjectives(s.questID) or {}) do
                if o.text then
                    if o.finished then GameTooltip:AddLine(o.text, 0.4, 1, 0.4) else GameTooltip:AddLine(o.text, 1, 1, 1) end
                end
            end
            GameTooltip:AddLine("Click: set waypoint", 0.5, 0.5, 0.5)
            GameTooltip:Show()
        end)
        r:SetScript("OnLeave", function() GameTooltip:Hide() end)
        rows[i] = r
    end

    local function refresh()
        if not win:IsShown() then return end
        local n, used = C_QuestLog.GetNumQuestLogEntries(), 0
        for i = 1, n do
            local q = C_QuestLog.GetInfo(i)
            if q and not q.isHidden and used < ROWS then
                used = used + 1
                local r = rows[used]
                if q.isHeader then
                    r.questID = nil
                    r.text:SetText("|cffffd100" .. (q.title or "") .. "|r")
                else
                    local done, total = 0, 0
                    for _, o in ipairs(C_QuestLog.GetQuestObjectives(q.questID) or {}) do
                        total = total + 1
                        if o.finished then done = done + 1 end
                    end
                    local complete = C_QuestLog.IsComplete(q.questID)
                    local tag = complete and "|cff55ff55done|r" or (total > 0 and (done .. "/" .. total) or "")
                    r.questID, r.title = q.questID, q.title or "?"
                    r.text:SetText(("  [%s] %s  %s"):format(tostring(q.level or "?"), r.title, tag))
                end
                r:Show()
            end
        end
        for i = used + 1, ROWS do rows[i]:Hide() end
        win.title:SetText("Quests (" .. used .. " lines)")
    end
    win:SetScript("OnShow", function() ns.Safe("Quests", refresh) end)
    ns:On("QUEST_LOG_UPDATE", refresh, "Quests")

    -- Optional automation. Hold Shift to skip it for one conversation.
    ns:On("QUEST_DETAIL", function()
        if db.autoAccept and not IsShiftKeyDown() then AcceptQuest() end
    end, "Quests auto")
    ns:On("QUEST_PROGRESS", function()
        if db.autoTurnIn and not IsShiftKeyDown() and IsQuestCompletable() then CompleteQuest() end
    end, "Quests auto")
    ns:On("QUEST_COMPLETE", function()
        if db.autoTurnIn and not IsShiftKeyDown() and GetNumQuestChoices() <= 1 then GetQuestReward(1) end
    end, "Quests auto")

    ns.Command("quests", "/omni quests [accept|turnin] - show quest list, or toggle auto accept / auto turn-in", function(arg)
        arg = arg:lower()
        if arg == "api" then
            local pm = C_Map.GetBestMapForUnit("player")
            local function try(label, f, ...)
                local ok, r = pcall(f, ...)
                local n = type(r) == "table" and #r or tostring(r)
                ns.Print(label .. ": " .. (ok and ("ok " .. n) or ("|cffff5555" .. tostring(r) .. "|r")))
                return ok and r
            end
            ns.Print("map " .. tostring(pm))
            if C_QuestLine and C_QuestLine.RequestQuestLinesForMap then pcall(C_QuestLine.RequestQuestLinesForMap, pm) end
            local lines = try("QuestLine.GetAvailableQuestLines", C_QuestLine and C_QuestLine.GetAvailableQuestLines, pm)
            if type(lines) == "table" and lines[1] then
                local l = lines[1]
                ns.Print("  first: " .. tostring(l.questName) .. " id " .. tostring(l.questID) .. " at " .. tostring(l.x) .. "," .. tostring(l.y))
            end
            try("QuestLine.GetAvailableQuests", C_QuestLine and C_QuestLine.GetAvailableQuests, pm)
            local on = try("QuestLog.GetQuestsOnMap", C_QuestLog.GetQuestsOnMap, pm)
            local qid = C_QuestLog.GetInfo(2) and C_QuestLog.GetInfo(2).questID
            for i = 1, C_QuestLog.GetNumQuestLogEntries() do
                local q = C_QuestLog.GetInfo(i)
                if q and not q.isHeader then qid = q.questID break end
            end
            local ok, m, x, y = pcall(C_QuestLog.GetNextWaypoint, qid)
            ns.Print("GetNextWaypoint(" .. tostring(qid) .. "): " .. tostring(ok) .. " " .. tostring(m) .. " " .. tostring(x) .. " " .. tostring(y))
            try("TaskQuest.GetQuestsOnMap", C_TaskQuest and (C_TaskQuest.GetQuestsOnMap or C_TaskQuest.GetQuestsForPlayerByMapID), pm)
            if C_QuestOffer then
                local keys = {}
                for k in pairs(C_QuestOffer) do keys[#keys + 1] = k end
                table.sort(keys)
                ns.Print("C_QuestOffer: " .. table.concat(keys, ", "))
                for _, k in ipairs(keys) do
                    if k:find("^Get") then
                        local ok, r = pcall(C_QuestOffer[k], pm)
                        local first = type(r) == "table" and r[1]
                        local desc = type(r) == "table" and ("table #" .. #r) or tostring(r)
                        if type(first) == "table" then
                            local f = {}
                            for fk, fv in pairs(first) do f[#f + 1] = fk .. "=" .. tostring(fv) end
                            desc = desc .. " {" .. table.concat(f, " ") .. "}"
                        end
                        ns.Print("  " .. k .. "(map): " .. (ok and desc or ("|cffff5555" .. tostring(r) .. "|r")))
                    end
                end
            end
            local lines2 = C_QuestLine and C_QuestLine.GetAvailableQuestLines and select(2, pcall(C_QuestLine.GetAvailableQuestLines, pm))
            ns.Print("QuestLines again: " .. (type(lines2) == "table" and #lines2 or tostring(lines2)))
            ns.Print("GetQuestPOIs " .. tostring(C_QuestLog.GetQuestPOIs ~= nil) .. ", QuestPOIGetIconInfo " .. tostring(QuestPOIGetIconInfo ~= nil)
                .. ", C_AreaPoiInfo " .. tostring(C_AreaPoiInfo ~= nil) .. ", C_QuestOffer " .. tostring(C_QuestOffer ~= nil))
            return
        elseif arg == "accept" then
            db.autoAccept = not db.autoAccept
            ns.Print("auto accept: " .. (db.autoAccept and "on" or "off"))
        elseif arg == "turnin" then
            db.autoTurnIn = not db.autoTurnIn
            ns.Print("auto turn-in: " .. (db.autoTurnIn and "on" or "off"))
        else
            win:SetShown(not win:IsShown())
            db.shown = win:IsShown()
        end
    end)
end)
