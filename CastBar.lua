-- CastBar: flat OmniSuite-style cast bars for you, your target and your focus: dark frame with bronze trim,
-- flat fill coloured by cast type, spell name and time left. Cosmetic only: size and position stay the game's.
local _, ns = ...

local M = {}
ns.Options("CastBar", "Combat", {
    { key = "player", label = "Restyle your cast bar", default = true },
    { key = "target", label = "Restyle target and focus cast bars", default = true },
    { key = "timer", label = "Show time left", default = true },
})

local COLOR = {
    cast = { 0.85, 0.66, 0.30 }, channel = { 0.35, 0.70, 0.35 }, locked = { 0.55, 0.55, 0.55 },
    failed = { 0.80, 0.20, 0.15 }, done = { 0.95, 0.85, 0.50 },
}

ns:Module("CastBar", "Cast bars", "flat cast bars with spell name and timer", function(db)
    local T = ns.Theme
    local FLAT = T.bar

    local function kind(bar)
        local t = bar.barType or bar.castType
        if type(t) ~= "string" or ns.IsSecret(t) then return bar.channeling and "channel" or "cast" end
        if t:find("channel") then return "channel" end
        if t:find("uninterrupt") or t:find("shield") then return "locked" end
        if t:find("interrupt") or t:find("fail") then return "failed" end
        if t:find("empower") then return "channel" end
        return "cast"
    end

    local function recolor(bar)
        if not bar.omniStyled then return end
        pcall(bar.SetStatusBarTexture, bar, FLAT)
        local c = COLOR[kind(bar)] or COLOR.cast
        pcall(bar.SetStatusBarColor, bar, c[1], c[2], c[3])
    end

    local function timerText(bar)
        if not (db.timer and bar.omniTime and bar:IsShown()) then return end
        local v = bar:GetValue()
        local lo, hi = bar:GetMinMaxValues()
        if ns.IsSecret(v) or ns.IsSecret(hi) or ns.IsSecret(lo) or not v or not hi then bar.omniTime:SetText("") return end
        local left = bar.channeling and (v - (lo or 0)) or (hi - v)
        if left and left >= 0 and left < 3600 then bar.omniTime:SetText(("%.1f"):format(left)) else bar.omniTime:SetText("") end
    end

    local function styleBar(bar)
        if not bar or bar.omniStyled or (bar.IsForbidden and bar:IsForbidden()) then return end
        bar.omniStyled = true
        for _, k in ipairs({ "Border", "BorderShield", "TextBorder", "Flash", "Background", "Shine" }) do
            local r = bar[k]
            if r and r.SetAlpha then r:SetAlpha(0) end
        end
        local name = bar:GetName()
        if name then
            for _, k in ipairs({ "Border", "BorderShield", "Flash" }) do
                local r = _G[name .. k]
                if r and r.SetAlpha then r:SetAlpha(0) end
            end
        end
        local f = CreateFrame("Frame", nil, bar, "BackdropTemplate")
        f:SetPoint("TOPLEFT", -2, 2) f:SetPoint("BOTTOMRIGHT", 2, -2)
        f:SetFrameLevel(math.max(0, bar:GetFrameLevel() - 1))
        ns.Skin(f, 0.9)
        bar.omniFrame = f
        local text = bar.Text or (name and _G[name .. "Text"])
        if text then
            ns.Font(text, STANDARD_TEXT_FONT, 11, "OUTLINE")
            text:SetTextColor(1, 1, 1)
        end
        bar.omniTime = bar:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
        bar.omniTime:SetPoint("RIGHT", -4, 0)
        ns.Font(bar.omniTime, STANDARD_TEXT_FONT, 10, "OUTLINE")
        bar.omniTime:SetTextColor(T.gold[1], T.gold[2], T.gold[3])
        -- the game resets the fill texture on every new cast, so put ours back after its own handler
        bar:HookScript("OnEvent", function(s) ns.Safe("CastBar colour", recolor, s) end)
        bar:HookScript("OnShow", function(s) ns.Safe("CastBar colour", recolor, s) end)
        local elapsed = 0
        bar:HookScript("OnUpdate", function(s, dt)
            elapsed = elapsed + dt
            if elapsed < 0.05 then return end
            elapsed = 0
            ns.Safe("CastBar timer", timerText, s)
        end)
        recolor(bar)
    end

    local function all()
        if db.player then styleBar(PlayerCastingBarFrame or CastingBarFrame) end
        if db.target then
            styleBar(TargetFrameSpellBar or (TargetFrame and TargetFrame.spellbar))
            styleBar(FocusFrameSpellBar or (FocusFrame and FocusFrame.spellbar))
        end
    end
    C_Timer.After(1.5, function() ns.Safe("CastBar", all) end)

    ns.Command("castbar", "/omni castbar - list which cast bars OmniSuite restyled", function()
        local function s(b) return b and (b.omniStyled and "styled" or "found") or "missing" end
        ns.Print("player " .. s(PlayerCastingBarFrame or CastingBarFrame) .. ", target " .. s(TargetFrameSpellBar)
            .. ", focus " .. s(FocusFrameSpellBar))
    end)
end)
