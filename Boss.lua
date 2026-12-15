-- Boss: timer bars. Boss ability timers come from the game's own encounter timeline
-- (addons cannot read the combat log on this client), plus pull/break/custom timers and kill times.
local _, ns = ...

ns:Module("Boss", "Boss timers", "ability bars from the game's timeline, pull/break timers, kill times", function(db)
    db.kills = db.kills or {}
    local floor = math.floor
    local BARW, BARH, MAXBARS = 220, 18, 10
    local ET = C_EncounterTimeline

    local anchor, placed = ns.Panel("BossBars", BARW, 14, "Timers")
    if not placed then anchor:SetPoint("CENTER", UIParent, "CENTER", 320, 120) end
    anchor:SetAlpha(0.6)

    local pool, active = {}, {}
    local function getBar()
        local b = table.remove(pool)
        if not b then
            b = ns.Bar(anchor, BARW - BARH, BARH)
            b.icon = b:CreateTexture(nil, "ARTWORK")
            b.icon:SetSize(BARH, BARH)
            b.icon:SetPoint("RIGHT", b, "LEFT", 0, 0)
            b.icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
        end
        b:Show()
        return b
    end
    local function layout()
        for i, b in ipairs(active) do
            b:ClearAllPoints()
            b:SetPoint("TOPRIGHT", anchor, "BOTTOMRIGHT", 0, -2 - (i - 1) * (BARH + 2))
        end
    end
    local function release(i)
        local b = table.remove(active, i)
        b:Hide()
        b.eventID, b.onDone = nil, nil
        table.insert(pool, b)
        layout()
    end

    -- Local timer with a known duration.
    local function start(text, duration, icon, r, g, b_, onDone)
        for i = #active, 1, -1 do
            if not active[i].eventID and active[i].label == text then release(i) end
        end
        if #active >= MAXBARS then return end
        local b = getBar()
        b.label, b.duration, b.expires, b.onDone = text, duration, GetTime() + duration, onDone
        b.left:SetText(text)
        b.icon:SetTexture(icon or 134376)
        b:SetStatusBarColor(r or 1, g or 0.6, b_ or 0.1)
        b:SetMinMaxValues(0, duration)
        table.insert(active, b)
        layout()
        return b
    end
    ns.StartTimer = start

    local function cancel(text)
        for i = #active, 1, -1 do
            if active[i].label == text and not active[i].eventID then release(i) end
        end
    end

    -- Game-provided encounter events. Their values can be secret, so they are only
    -- handed to the bar and text widgets, never compared or calculated with.
    local function syncTimeline()
        if not ET or not ET.GetEventList then return end
        local ids = ET.GetEventList() or {}
        local live = {}
        for _, id in ipairs(ids) do
            live[id] = true
            local have
            for _, b in ipairs(active) do if b.eventID == id then have = true break end end
            if not have and #active < MAXBARS then
                local info = ET.GetEventInfo(id)
                if info then
                    local b = getBar()
                    b.eventID, b.label = id, nil
                    if not pcall(b.left.SetText, b.left, info.spellName) then b.left:SetText("Boss ability") end
                    if not pcall(b.icon.SetTexture, b.icon, info.iconFileID) then b.icon:SetTexture(134376) end
                    b:SetStatusBarColor(0.9, 0.2, 0.2)
                    if not pcall(b.SetMinMaxValues, b, 0, info.duration) then b:SetMinMaxValues(0, 30) end
                    table.insert(active, b)
                end
            end
        end
        for i = #active, 1, -1 do
            if active[i].eventID and not live[active[i].eventID] then release(i) end
        end
        layout()
    end

    local acc, poll = 0, 0
    anchor:SetScript("OnUpdate", function(_, elapsed)
        acc, poll = acc + elapsed, poll + elapsed
        if poll > 0.5 then
            poll = 0
            pcall(syncTimeline)
        end
        if acc < 0.05 then return end
        acc = 0
        local now = GetTime()
        for i = #active, 1, -1 do
            local b = active[i]
            if b.eventID then
                local ok, left = pcall(ET.GetEventTimeRemaining, b.eventID)
                if ok and left then
                    pcall(b.SetValue, b, left)
                    if not pcall(b.right.SetFormattedText, b.right, "%.0f", left) then b.right:SetText("") end
                end
            else
                local left = b.expires - now
                if left <= 0 then
                    local done = b.onDone
                    release(i)
                    if done then ns.Safe("timer", done) end
                else
                    b:SetValue(left)
                    b.right:SetText(left >= 60 and ns.Duration(left) or ("%.1f"):format(left))
                end
            end
        end
    end)
    for _, e in ipairs({ "ENCOUNTER_TIMELINE_EVENT_ADDED", "ENCOUNTER_TIMELINE_EVENT_REMOVED", "ENCOUNTER_TIMELINE_EVENT_STATE_CHANGED" }) do
        ns:On(e, function() pcall(syncTimeline) end, "Boss")
    end

    -- Encounter start / end, fight length and best kill time.
    local fightStart
    ns:On("ENCOUNTER_START", function(id, name)
        fightStart = GetTime()
        ns.Print("|cffff8040" .. tostring(name) .. "|r engaged.")
    end, "Boss")
    ns:On("ENCOUNTER_END", function(id, name, _, _, success)
        local len = fightStart and (GetTime() - fightStart)
        fightStart = nil
        if not len then return end
        local key = tostring(name)
        if success == 1 or success == true then
            local best = db.kills[key]
            if not best or len < best then db.kills[key] = len end
            ns.Print(("|cff55ff55%s defeated|r in %s%s"):format(key, ns.Duration(len),
                best and (len < best and " (new best!)" or (" (best " .. ns.Duration(best) .. ")")) or ""))
        else
            ns.Print(("|cffff5555Wipe on %s|r after %s"):format(key, ns.Duration(len)))
        end
    end, "Boss")

    local function inGroup() return IsInGroup and IsInGroup() end
    local function pull(arg)
        local n = tonumber(arg) or 10
        if n <= 0 then
            cancel("Pull")
            pcall(function() C_PartyInfo.DoCountdown(0) end)
            return
        end
        n = math.min(floor(n), 60)
        if inGroup() then pcall(function() C_PartyInfo.DoCountdown(n) end) end
        start("Pull", n, 132337, 1, 0.2, 0.2, function() PlaySound(SOUNDKIT and SOUNDKIT.RAID_WARNING or 8959, "Master") end)
    end
    local function brk(arg)
        local m = tonumber(arg) or 5
        if m <= 0 then cancel("Break") return end
        start("Break", m * 60, 134062, 0.3, 0.7, 1, function() ns.Print("break is over.") end)
        if inGroup() then ns.Say(("Break for %d minutes."):format(floor(m)), IsInRaid() and "RAID" or "PARTY") end
    end
    ns.Command("pull", "/omni pull [seconds] - pull countdown (0 cancels)", pull)
    ns.Command("break", "/omni break [minutes] - break timer", brk)
    ns.Command("timer", "/omni timer <seconds> [name] - custom timer bar", function(arg)
        local secs, name = arg:match("^(%d+)%s*(.*)$")
        if not secs then ns.Print("usage: /omni timer 90 Soup is ready") return end
        start(name ~= "" and name or "Timer", tonumber(secs), nil, 0.4, 0.9, 0.4, function()
            PlaySound(SOUNDKIT and SOUNDKIT.RAID_WARNING or 8959, "Master")
            ns.Print((name ~= "" and name or "Timer") .. " finished.")
        end)
    end)
    -- Take /pull and /break only when no dedicated boss mod is installed.
    if not DBM and not BigWigs then
        SLASH_OMNIPULL1, SLASH_OMNIBREAK1 = "/pull", "/break"
        SlashCmdList.OMNIPULL = function(msg) ns.Safe("/pull", pull, msg) end
        SlashCmdList.OMNIBREAK = function(msg) ns.Safe("/break", brk, msg) end
    end
end)
