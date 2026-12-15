-- AFK: when you go away (AFK), the screen dims and shows your character with name, level, guild, zone, gold,
-- experience and how long you have been away. It goes away when you come back, or click it.
local _, ns = ...

ns.Options("AFK", "Extras", {
    { key = "model", label = "Show your character", default = true },
    { key = "dim", label = "Dim the game world", default = true },
    { type = "button", label = "Preview AFK screen", run = function() if ns.commands.afk then ns.commands.afk("test") end end },
})

ns:Module("AFK", "AFK screen", "a calm screen with your character and stats while you are away  (/omni afk test)", function(db)
    local T = ns.Theme
    local f = CreateFrame("Frame", "OmniSuiteAFK", UIParent)
    f:SetAllPoints(UIParent)
    f:SetFrameStrata("FULLSCREEN_DIALOG")
    f:EnableMouse(true)
    f:Hide()
    local dim = f:CreateTexture(nil, "BACKGROUND")
    dim:SetAllPoints()
    dim:SetColorTexture(0, 0, 0, 0.55)

    local band = CreateFrame("Frame", nil, f, "BackdropTemplate")
    band:SetPoint("BOTTOMLEFT", 0, 60) band:SetPoint("BOTTOMRIGHT", 0, 60)
    band:SetHeight(110)
    ns.Skin(band, 0.9)

    local name = ns.Text(band, "GameFontNormalHuge", "TOPLEFT", 200, -14)
    ns.Font(name, T.titleFont, 30)
    name:SetTextColor(T.gold[1], T.gold[2], T.gold[3])
    local info = ns.Text(band, "GameFontHighlight", "TOPLEFT", 202, -54)
    local stats = ns.Text(band, "GameFontHighlightSmall", "TOPLEFT", 202, -76)
    local away = ns.Text(band, "GameFontNormalLarge", "RIGHT", -30, 12)
    ns.Font(away, T.titleFont, 22)
    away:SetTextColor(T.gold[1], T.gold[2], T.gold[3])
    local clock = ns.Text(band, "GameFontHighlight", "RIGHT", -30, -16)
    local hint = ns.Text(f, "GameFontDisableSmall", "BOTTOM", 0, 30, "Away from keyboard. Click anywhere to close this screen.")

    local model
    local ok, m = pcall(CreateFrame, "PlayerModel", nil, f)
    if ok and m then
        model = m
        model:SetSize(260, 360)
        model:SetPoint("BOTTOMLEFT", band, "TOPLEFT", -20, -120)
    end

    local since
    local function paintText()
        local _, class = UnitClass("player")
        local r, g, b = ns.ClassColor(class)
        name:SetText(UnitName("player") or "")
        local guild = GetGuildInfo("player")
        local cls = UnitClass("player") or ""
        info:SetText(ns.Hex(r, g, b) .. "Level " .. UnitLevel("player") .. " " .. cls .. "|r"
            .. (guild and ("   <" .. guild .. ">") or "") .. "   " .. (GetZoneText() or ""))
        local parts = { "Gold " .. ns.Money(GetMoney()) }
        local cur, max = UnitXP("player") or 0, UnitXPMax("player") or 0
        if max > 0 and UnitLevel("player") < ((GetMaxPlayerLevel and GetMaxPlayerLevel()) or 60) then
            parts[#parts + 1] = ("XP %.1f%%"):format(cur / max * 100)
        end
        local free = ns.FreeSlots()
        if free then parts[#parts + 1] = free .. " bag slots free" end
        stats:SetText(table.concat(parts, "     "))
    end
    local elapsed = 0
    f:SetScript("OnUpdate", function(_, dt)
        elapsed = elapsed + dt
        if model and db.model then model:SetFacing((model:GetFacing() or 0) + dt * 0.25) end
        if elapsed < 1 then return end
        elapsed = 0
        away:SetText("Away " .. ns.Duration(GetTime() - (since or GetTime())))
        clock:SetText(date("%H:%M"))
    end)
    f:SetScript("OnMouseDown", function() f:Hide() end)

    local function show()
        if InCombatLockdown() then return end
        since = since or GetTime()
        dim:SetShown(db.dim)
        if model then
            model:SetShown(db.model)
            if db.model then pcall(model.SetUnit, model, "player") pcall(model.SetFacing, model, 0.4) end
        end
        ns.Safe("AFK", paintText)
        away:SetText("Away 0:00")
        clock:SetText(date("%H:%M"))
        f:Show()
    end
    local function hide()
        since = nil
        f:Hide()
    end

    ns:On("PLAYER_FLAGS_CHANGED", function(unit)
        if unit ~= "player" then return end
        local afk = UnitIsAFK("player")
        if ns.IsSecret(afk) then return end
        if afk then show() else hide() end
    end, "AFK")
    ns:On("PLAYER_REGEN_DISABLED", hide, "AFK")

    ns.Command("afk", "/omni afk test - preview the AFK screen (click to close)", function(arg)
        if arg == "test" then show() else ns.Print("the AFK screen appears when you go AFK. /omni afk test previews it.") end
    end)
end)
