-- Bars: slim experience bar (rested XP shown as a lighter overlay) and a bar for the reputation you watch.
-- Hover for exact numbers. Both are movable OmniSuite panels.
local _, ns = ...

local M = {}
local function relayout() if M.layout then M.layout() end end
ns.Options("Bars", "Interface", {
    { key = "xp", label = "Experience bar", default = true, apply = relayout },
    { key = "rep", label = "Watched reputation bar", default = true, apply = relayout },
    { key = "text", label = "Always show text on the bars", default = false, apply = relayout },
    { key = "width", label = "Bar width", type = "range", min = 200, max = 1200, step = 20, default = 520, apply = relayout },
    { key = "hideBlizzard", label = "Hide the game's own XP / rep bar", default = false, apply = relayout },
})

local REACTION = {
    { 0.80, 0.25, 0.20 }, { 0.80, 0.30, 0.22 }, { 0.75, 0.27, 0.00 }, { 0.90, 0.70, 0.00 },
    { 0.00, 0.60, 0.10 }, { 0.00, 0.70, 0.30 }, { 0.00, 0.75, 0.55 }, { 0.00, 0.80, 0.80 },
}
local STANDING = { "Hated", "Hostile", "Unfriendly", "Neutral", "Friendly", "Honored", "Revered", "Exalted" }

ns:Module("Bars", "XP & reputation bars", "slim experience bar with rested XP and a watched-reputation bar", function(db)
    local T = ns.Theme

    local function makeBar(name, h, defaultY)
        local p, placed = ns.Panel(name, db.width or 520, h + 4)
        if not placed then p:SetPoint("TOP", UIParent, "TOP", 0, defaultY) end
        p:SetFrameStrata("LOW")
        local bar = ns.Bar(p, (db.width or 520) - 4, h)
        bar:SetPoint("CENTER")
        bar.left:SetText("") bar.right:SetText("")
        ns.Font(bar.left, STANDARD_TEXT_FONT, 9, "OUTLINE")
        ns.Font(bar.right, STANDARD_TEXT_FONT, 9, "OUTLINE")
        p.bar = bar
        p:SetScript("OnEnter", function() p.hover = true M.paint() end)
        p:SetScript("OnLeave", function() p.hover = false M.paint() GameTooltip:Hide() end)
        return p
    end
    local xp = makeBar("XPBar", 8, -22)
    local rested = xp.bar:CreateTexture(nil, "ARTWORK")
    rested:SetTexture(T.bar)
    rested:SetVertexColor(0.35, 0.55, 1, 0.45)
    rested:SetPoint("TOPLEFT", xp.bar:GetStatusBarTexture(), "TOPRIGHT")
    rested:SetPoint("BOTTOMLEFT", xp.bar:GetStatusBarTexture(), "BOTTOMRIGHT")
    xp.bar:SetStatusBarColor(0.58, 0.25, 0.82)
    local rep = makeBar("RepBar", 6, -34)

    function M.paint()
        -- experience
        local level, max = UnitLevel("player"), (GetMaxPlayerLevel and GetMaxPlayerLevel()) or 60
        local showXP = db.xp and level < max
        xp:SetShown(showXP)
        if showXP then
            local cur, need, rest = UnitXP("player") or 0, math.max(1, UnitXPMax("player") or 1), GetXPExhaustion() or 0
            xp.bar:SetMinMaxValues(0, need)
            xp.bar:SetValue(cur)
            local w = xp.bar:GetWidth()
            local rw = math.min(rest, need - cur) / need * w
            rested:SetWidth(math.max(0.01, rw))
            rested:SetShown(rest > 0 and rw > 0.5)
            if db.text or xp.hover then
                xp.bar.left:SetText(("Level %d   %s / %s  (%.1f%%)"):format(level, ns.Short(cur), ns.Short(need), cur / need * 100))
                xp.bar.right:SetText(rest > 0 and ("rested " .. ns.Short(rest)) or "")
            else
                xp.bar.left:SetText("") xp.bar.right:SetText("")
            end
        end
        -- reputation
        local data = C_Reputation and C_Reputation.GetWatchedFactionData and C_Reputation.GetWatchedFactionData()
        local showRep = db.rep and data and data.name
        rep:SetShown(showRep and true or false)
        if showRep then
            local lo, hi, cur = data.currentReactionThreshold or 0, data.nextReactionThreshold or 1, data.currentStanding or 0
            local r = data.reaction or 4
            if hi <= lo then hi = lo + 1 end
            rep.bar:SetMinMaxValues(0, hi - lo)
            rep.bar:SetValue(cur - lo)
            local c = REACTION[r] or REACTION[4]
            rep.bar:SetStatusBarColor(c[1], c[2], c[3])
            if db.text or rep.hover then
                rep.bar.left:SetText(data.name .. "  " .. (STANDING[r] or ""))
                rep.bar.right:SetText(("%s / %s"):format(ns.Short(cur - lo), ns.Short(hi - lo)))
            else
                rep.bar.left:SetText("") rep.bar.right:SetText("")
            end
        end
    end

    function M.layout()
        local w = db.width or 520
        for _, p in ipairs({ xp, rep }) do
            p:SetWidth(w)
            p.bar:SetWidth(w - 4)
        end
        local blizz = MainStatusTrackingBarContainer or (StatusTrackingBarManager)
        if blizz and blizz.SetAlpha then blizz:SetAlpha(db.hideBlizzard and 0 or 1) end
        ns.Safe("Bars", M.paint)
    end

    for _, e in ipairs({ "PLAYER_XP_UPDATE", "UPDATE_EXHAUSTION", "PLAYER_LEVEL_UP", "UPDATE_FACTION", "PLAYER_ENTERING_WORLD" }) do
        ns:On(e, function() C_Timer.After(0.1, function() ns.Safe("Bars", M.paint) end) end, "Bars")
    end
    C_Timer.After(1, M.layout)
end)
