-- Leveling: XP per hour, time to level, rested XP, kills to level. (Stats only: no route guide.)
local _, ns = ...

ns:Module("Leveling", "Leveling stats", "XP/hour, time to level, rested XP, kills to level", function(db)
    local floor = math.floor
    local win, placed = ns.Panel("Leveling", 200, 78)
    if not placed then win:SetPoint("TOPLEFT", UIParent, "TOPLEFT", 20, -180) end
    local bar = ns.Bar(win, 188, 14)
    bar:SetPoint("TOP", 0, -6)
    bar:SetStatusBarColor(0.58, 0, 0.82)
    local rest = bar:CreateTexture(nil, "BORDER")
    rest:SetColorTexture(0.2, 0.5, 1, 0.5)
    rest:SetPoint("TOPLEFT")
    rest:SetPoint("BOTTOMLEFT")
    local line1 = ns.Text(win, "GameFontHighlightSmall", "TOPLEFT", 6, -24)
    local line2 = ns.Text(win, "GameFontHighlightSmall", "TOPLEFT", 6, -38)
    local line3 = ns.Text(win, "GameFontHighlightSmall", "TOPLEFT", 6, -52)

    local start, gained, lastXP, lastMax = GetTime(), 0, nil, nil
    local lastKill, questAt, kills = nil, 0, 0

    local function atCap()
        return IsPlayerAtEffectiveMaxLevel and IsPlayerAtEffectiveMaxLevel()
    end

    local function onXP()
        local cur, max = UnitXP("player"), UnitXPMax("player")
        if ns.IsSecret(cur) or ns.IsSecret(max) or not cur or not max then return end
        if lastXP then
            local delta = cur - lastXP
            if delta < 0 then delta = (lastMax - lastXP) + cur end -- levelled up
            if delta > 0 then
                gained = gained + delta
                if GetTime() - questAt > 1 then -- not a quest hand-in, so treat it as a kill
                    lastKill = delta
                    kills = kills + 1
                end
            end
        end
        lastXP, lastMax = cur, max
    end

    local function paint()
        if atCap() then win:Hide() return end
        win:Show()
        local cur, max = UnitXP("player"), UnitXPMax("player")
        if ns.IsSecret(cur) or ns.IsSecret(max) or not max or max == 0 then return end
        local rested = GetXPExhaustion() or 0
        bar:SetMinMaxValues(0, max)
        bar:SetValue(cur)
        rest:SetWidth(math.max(1, math.min(1, (cur + rested) / max) * 188))
        bar.left:SetText("Level " .. UnitLevel("player"))
        bar.right:SetText(("%.1f%%"):format(cur / max * 100))
        local elapsed = GetTime() - start
        local perHour = elapsed > 5 and gained / elapsed * 3600 or 0
        local need = max - cur
        line1:SetText("XP/hour: |cffffffff" .. ns.Short(perHour) .. "|r    Session: " .. ns.Short(gained))
        line2:SetText("To level: |cffffffff" .. (perHour > 0 and ns.Duration(need / perHour * 3600) or "--") ..
            "|r    Rested: " .. ("%d%%"):format(floor(rested / max * 100)))
        line3:SetText(lastKill and ("Kills to level: |cffffffff%d|r  (last kill %d XP)"):format(
            math.ceil(need / lastKill), lastKill) or "Kills to level: --")
    end

    ns:On("PLAYER_XP_UPDATE", onXP, "Leveling")
    ns:On("QUEST_TURNED_IN", function() questAt = GetTime() end, "Leveling")
    ns:On("PLAYER_UPDATE_RESTING", function()
        if IsResting() and not atCap() then ns.Print("you are resting: rested XP is building up.") end
    end, "Leveling")
    onXP()
    C_Timer.NewTicker(1, function() ns.Safe("Leveling", paint) end)

    ns.Command("xp", "/omni xp [reset] - print or reset leveling stats", function(arg)
        if arg:lower() == "reset" then
            start, gained, kills, lastKill = GetTime(), 0, 0, nil
            ns.Print("leveling session reset.")
        else
            local elapsed = GetTime() - start
            ns.Print(("session %s: %s XP, %d kills, %s XP/hour"):format(ns.Duration(elapsed), ns.Short(gained),
                kills, ns.Short(elapsed > 5 and gained / elapsed * 3600 or 0)))
        end
    end)
end)
