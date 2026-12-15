-- Meter: damage / healing window fed by the game's built-in damage meter data.
-- Addons cannot read the combat log on this client, and during combat the numbers are
-- "secret": they can be drawn on bars but not sorted or added up until combat ends.
local _, ns = ...

ns:Module("Meter", "Damage meter", "damage, DPS, healing, interrupts and more", function(db)
    local DM = C_DamageMeter
    local T = Enum and Enum.DamageMeterType or {}
    local ST = Enum and Enum.DamageMeterSessionType or {}
    local modes = {
        { "Damage", T.DamageDone or 0 },
        { "DPS", T.Dps or 1, true },
        { "Healing", T.HealingDone or 2 },
        { "HPS", T.Hps or 3, true },
        { "Damage taken", T.DamageTaken or 7 },
        { "Interrupts", T.Interrupts or 5 },
        { "Dispels", T.Dispels or 6 },
        { "Deaths", T.Deaths or 9 },
    }
    db.mode = modes[db.mode] and db.mode or 1
    local ROWS, ROWH, W = 8, 16, 230

    local win, placed = ns.Panel("Meter", W, 22 + ROWS * ROWH, "Damage")
    if not placed then win:SetPoint("BOTTOMRIGHT", UIParent, "BOTTOMRIGHT", -30, 180) end
    win:SetShown(db.hidden ~= true)
    local status = ns.Text(win, "GameFontDisableSmall", "CENTER", 0, -6)
    status:SetWidth(W - 16)

    local rows = {}
    for i = 1, ROWS do
        local r = ns.Bar(win, W - 8, ROWH - 1)
        r:SetPoint("TOPLEFT", 4, -4 - i * ROWH)
        r:Hide()
        rows[i] = r
    end

    local snapshot = {}
    local function refresh()
        local mode = modes[db.mode]
        win.title:SetText(mode[1] .. " - " .. (db.overall and "overall" or "current fight"))
        local session = DM.GetCombatSessionFromType(db.overall and (ST.Overall or 0) or (ST.Current or 1), mode[2])
        local sources = session and session.combatSources
        local list = {}
        if sources then
            for i = 1, 40 do
                local s = sources[i]
                if not s then break end
                list[#list + 1] = s
            end
        end
        local secret = list[1] ~= nil and ns.IsSecret(list[1].totalAmount)
        local max = session and session.maxAmount
        if not secret then
            table.sort(list, function(a, b) return (a.totalAmount or 0) > (b.totalAmount or 0) end)
            max = (list[1] and list[1].totalAmount) or 0
            if max <= 0 then max = 1 end
            snapshot = { mode = mode[1], perSecond = mode[3] }
            for i = 1, math.min(5, #list) do
                snapshot[i] = { name = list[i].name, value = mode[3] and list[i].amountPerSecond or list[i].totalAmount }
            end
        end
        for i = 1, ROWS do
            local r, s = rows[i], list[i]
            if s then
                local c = RAID_CLASS_COLORS and RAID_CLASS_COLORS[s.classFilename]
                if c then r:SetStatusBarColor(c.r, c.g, c.b) else r:SetStatusBarColor(0.5, 0.5, 0.5) end
                if not pcall(r.SetMinMaxValues, r, 0, max) then r:SetMinMaxValues(0, 1) end
                if not pcall(r.SetValue, r, s.totalAmount) then r:SetValue(0) end
                if not pcall(r.left.SetFormattedText, r.left, "%d. %s", i, s.name) then
                    r.left:SetText(i .. ". " .. (s.isLocalPlayer and UnitName("player") or "Player"))
                end
                local v = mode[3] and s.amountPerSecond or s.totalAmount
                if secret then
                    if not pcall(r.right.SetFormattedText, r.right, "%.0f", v) then r.right:SetText("") end
                else
                    r.right:SetText(ns.Short(v))
                end
                r:Show()
            else
                r:Hide()
            end
        end
        status:SetText(#list == 0 and "No data yet." or "")
    end

    local function update()
        if not win:IsShown() then return end
        if not DM or not DM.GetCombatSessionFromType then
            status:SetText("This client has no damage meter data.")
            return
        end
        if DM.IsDamageMeterAvailable then
            local ok, available, reason = pcall(DM.IsDamageMeterAvailable)
            if ok and available == false then
                for i = 1, ROWS do rows[i]:Hide() end
                status:SetText("Damage meter unavailable: " .. tostring(reason or "turn it on in the game options"))
                return
            end
        end
        if not pcall(refresh) then
            for i = 1, ROWS do rows[i]:Hide() end
            status:SetText("Combat data is hidden right now.\nIt will appear when the fight ends.")
        end
    end

    for _, e in ipairs({ "DAMAGE_METER_COMBAT_SESSION_UPDATED", "DAMAGE_METER_CURRENT_SESSION_UPDATED", "DAMAGE_METER_RESET", "PLAYER_REGEN_ENABLED" }) do
        ns:On(e, update, "Meter")
    end
    C_Timer.NewTicker(1, function() ns.Safe("Meter", update) end)
    win:SetScript("OnShow", function() ns.Safe("Meter", update) end)

    -- Shift-click: next mode. Right-click: current fight / overall. (Plain left-drag moves the window.)
    win:SetScript("OnMouseUp", function(_, btn)
        if btn == "RightButton" then
            db.overall = not db.overall
        elseif IsShiftKeyDown() then
            db.mode = db.mode % #modes + 1
        else
            return
        end
        ns.Safe("Meter", update)
    end)
    win:SetScript("OnEnter", function(s)
        GameTooltip:SetOwner(s, "ANCHOR_TOP")
        GameTooltip:AddLine("Shift-click: next mode")
        GameTooltip:AddLine("Right-click: current fight / overall")
        GameTooltip:Show()
    end)
    win:SetScript("OnLeave", function() GameTooltip:Hide() end)

    ns.Command("meter", "/omni meter [next|overall|reset|report [say|party|raid|guild]] - damage meter", function(arg)
        local cmd, rest = arg:lower():match("^(%S*)%s*(.-)$")
        if cmd == "next" then
            db.mode = db.mode % #modes + 1
        elseif cmd == "overall" then
            db.overall = not db.overall
        elseif cmd == "reset" then
            if DM and DM.ResetAllCombatSessions then DM.ResetAllCombatSessions() end
        elseif cmd == "report" then
            if not snapshot[1] then ns.Print("nothing to report yet.") return end
            local channel = rest ~= "" and rest:upper() or nil
            local function out(text) if channel then ns.Say(text, channel) else ns.Print(text) end end
            out("OmniSuite - " .. snapshot.mode .. ":")
            for i, e in ipairs(snapshot) do out(("%d. %s  %s"):format(i, tostring(e.name), ns.Short(e.value))) end
            return
        else
            win:SetShown(not win:IsShown())
            db.hidden = not win:IsShown()
        end
        ns.Safe("Meter", update)
    end)
end)
