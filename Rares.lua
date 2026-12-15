-- Rares: alert when a rare, treasure or event marker (a "vignette") appears on the minimap.
local _, ns = ...

ns:Module("Rares", "Rare alerts", "sound + popup when a rare or treasure shows on the minimap", function(db)
    db.history = db.history or {}
    if db.sound == nil then db.sound = true end
    if db.treasure == nil then db.treasure = true end
    local seenGUID, seenName = {}, {}

    local alert = CreateFrame("Frame", "OmniSuiteRareAlert", UIParent, "BackdropTemplate")
    alert:SetSize(300, 62)
    alert:SetPoint("TOP", UIParent, "TOP", 0, -210)
    alert:SetFrameStrata("HIGH")
    ns.Skin(alert)
    alert:SetBackdropBorderColor(1, 0.82, 0, 1)
    alert:Hide()
    local name = ns.Text(alert, "GameFontNormalLarge", "TOP", 0, -8)
    local sub = ns.Text(alert, "GameFontHighlightSmall", "TOP", 0, -28)

    -- Targeting needs a secure button, which may only be shown, hidden or changed out of combat.
    local target = CreateFrame("Button", "OmniSuiteRareTarget", UIParent, "SecureActionButtonTemplate,BackdropTemplate")
    target:SetSize(90, 20)
    target:SetPoint("TOP", UIParent, "TOP", -50, -276)
    target:SetFrameStrata("HIGH")
    ns.Skin(target, 1)
    target:RegisterForClicks("AnyUp", "AnyDown")
    target:SetAttribute("type", "macro")
    ns.Text(target, "GameFontHighlightSmall", "CENTER", 0, 0, "Target")
    target:Hide()

    local current
    local function hide()
        alert:Hide()
        if not InCombatLockdown() then target:Hide() end
    end
    ns.Button(alert, "Waypoint", 90, 20, function()
        if current and current.x then ns.SetWaypoint(current.map, current.x, current.y, current.name) end
    end):SetPoint("BOTTOM", 50, 6)
    ns.Button(alert, "x", 18, 18, hide):SetPoint("TOPRIGHT", -3, -3)
    ns:On("PLAYER_REGEN_ENABLED", function() if not alert:IsShown() then target:Hide() end end, "Rares")

    local function show(entry)
        current = entry
        name:SetText(entry.name)
        sub:SetText(entry.x and ("%.1f, %.1f"):format(entry.x * 100, entry.y * 100) or "position unknown")
        alert:Show()
        if not InCombatLockdown() then
            target:SetAttribute("macrotext", "/targetexact " .. entry.name)
            target:Show()
        end
        if db.sound then PlaySound(SOUNDKIT and SOUNDKIT.RAID_WARNING or 8959, "Master") end
        ns.Print("|cffffd100" .. entry.name .. "|r spotted" .. (entry.x and (" at " .. sub:GetText()) or "") .. ".")
        local stamp = GetTime()
        alert.stamp = stamp
        C_Timer.After(25, function() if alert.stamp == stamp then hide() end end)
    end

    local function wanted(info)
        if db.all then return true end
        local atlas = info.atlasName
        if type(atlas) ~= "string" or atlas == "" then return true end
        if atlas:find("VignetteKill") then return true end
        if atlas:find("VignetteLoot") then return db.treasure end
        if atlas:find("VignetteEvent") then return db.events end
        return false
    end

    local function check(guid)
        if not guid or ns.IsSecret(guid) or seenGUID[guid] then return end
        local info = C_VignetteInfo.GetVignetteInfo(guid)
        if not info or info.isDead or not info.name or ns.IsSecret(info.name) or info.name == "" then return end
        seenGUID[guid] = true
        if not wanted(info) then return end
        local now = GetTime()
        if seenName[info.name] and now - seenName[info.name] < 300 then return end
        seenName[info.name] = now
        local entry = { name = info.name, time = time() }
        local map = C_Map.GetBestMapForUnit("player")
        local pos = map and C_VignetteInfo.GetVignettePosition(guid, map)
        if pos then
            entry.map = map
            entry.x, entry.y = pos:GetXY()
        end
        table.insert(db.history, 1, entry)
        db.history[31] = nil
        show(entry)
    end

    local function scan()
        local list = C_VignetteInfo.GetVignettes()
        if not list then return end
        for i = 1, #list do
            if not pcall(check, list[i]) then break end
        end
    end
    if not C_VignetteInfo then
        ns.Print("Rares: this client has no vignette data; module idle.")
        return
    end
    ns:On("VIGNETTE_MINIMAP_UPDATED", function(guid, onMinimap) if onMinimap then check(guid) end end, "Rares")
    ns:On("VIGNETTES_UPDATED", scan, "Rares")
    ns:On("PLAYER_ENTERING_WORLD", scan, "Rares")

    ns.Command("rares", "/omni rares [sound|treasure|events|all] - recent sightings, or toggle a filter", function(arg)
        arg = arg:lower()
        if arg == "sound" or arg == "treasure" or arg == "events" or arg == "all" then
            db[arg] = not db[arg]
            ns.Print("rares " .. arg .. ": " .. (db[arg] and "on" or "off"))
            return
        end
        if #db.history == 0 then ns.Print("no rares seen yet.") return end
        for i = 1, math.min(10, #db.history) do
            local e = db.history[i]
            ns.Print(("%s  %s  %s"):format(date("%H:%M", e.time), e.name,
                e.x and ("%.1f, %.1f"):format(e.x * 100, e.y * 100) or ""))
        end
    end)
end)
