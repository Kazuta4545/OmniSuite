-- Auras: restyles your buff and debuff icons (top right) in the OmniSuite look: square cropped icons, a thin
-- frame coloured by debuff type, outlined timer and stack numbers. Cosmetic only: never moves the frames.
local _, ns = ...

local M = {}
local function apply() if M.apply then M.apply() end end
ns.Options("Auras", "Interface", {
    { key = "style", label = "Restyle buff and debuff icons", default = true, apply = apply },
    { key = "timers", label = "Show time left under icons", default = true, apply = apply },
    { key = "timerSize", label = "Timer text size", type = "range", min = 8, max = 16, step = 1, default = 11, apply = apply },
})

-- debuff type colours (the client on Forever has no DebuffTypeColor table)
local DEBUFF = {
    Magic = { 0.2, 0.6, 1.0 }, Curse = { 0.6, 0.0, 1.0 }, Disease = { 0.6, 0.4, 0.0 }, Poison = { 0.0, 0.6, 0.0 },
    none = { 0.8, 0.0, 0.0 },
}

ns:Module("Auras", "Buffs & debuffs", "restyled buff/debuff icons with timers and debuff-type borders", function(db)
    local T = ns.Theme

    local function styleButton(b, harmful)
        if type(b) ~= "table" or not b.GetObjectType then return end
        if b.IsForbidden and b:IsForbidden() then return end
        local icon = b.Icon or b.icon
        if type(icon) ~= "table" or not icon.SetTexCoord then return end -- aura buttons without a real icon texture
        if not b.omniFrame then
            icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
            local f = CreateFrame("Frame", nil, b, "BackdropTemplate")
            f:SetPoint("TOPLEFT", icon, "TOPLEFT", -1, 1)
            f:SetPoint("BOTTOMRIGHT", icon, "BOTTOMRIGHT", 1, -1)
            f:SetFrameLevel(math.max(0, b:GetFrameLevel() - 1))
            ns.Skin(f, 0.9)
            b.omniFrame = f
        end
        b.omniFrame:SetShown(db.style)
        if not db.style then return end
        -- hide the default round/blizzard borders, keep our square one
        for _, k in ipairs({ "Border", "DebuffBorder", "IconBorder" }) do
            if b[k] and b[k].SetAlpha then b[k]:SetAlpha(0) end
        end
        local r, g, bl = T.trim[1], T.trim[2], T.trim[3]
        if harmful then
            local data = b.buttonInfo or b.auraInfo
            local kind = data and (data.dispelName or data.debuffType)
            if kind and ns.IsSecret(kind) then kind = nil end
            local c = DEBUFF[kind or "none"] or DEBUFF.none
            r, g, bl = c[1], c[2], c[3]
        elseif b.TempEnchantBorder and b.TempEnchantBorder:IsShown() then
            r, g, bl = 0.6, 0.3, 0.9
        end
        ns.SetTrim(b.omniFrame, r, g, bl, 1)
        local dur = b.Duration or b.duration
        if dur then
            ns.Font(dur, STANDARD_TEXT_FONT, db.timerSize or 11, "OUTLINE")
            dur:SetTextColor(T.gold[1], T.gold[2], T.gold[3])
            dur:SetAlpha(db.timers and 1 or 0)
        end
        local count = b.Count or b.count
        if count then ns.Font(count, STANDARD_TEXT_FONT, 12, "OUTLINE") end
    end

    local function styleContainer(frame, harmful)
        if not frame then return end
        for _, b in ipairs(frame.auraFrames or {}) do styleButton(b, harmful) end
        -- some builds keep buttons as plain children
        if not frame.auraFrames and frame.AuraContainer then
            for _, b in ipairs({ frame.AuraContainer:GetChildren() }) do styleButton(b, harmful) end
        end
    end

    local function all()
        if db.timers and C_CVar and C_CVar.GetCVar("buffDurations") ~= "1" then pcall(C_CVar.SetCVar, "buffDurations", "1") end
        styleContainer(BuffFrame, false)
        styleContainer(DebuffFrame, true)
    end
    M.apply = function() ns.Safe("Auras", all) end

    -- re-style whenever the game rebuilds its aura buttons
    local hooked
    for _, f in ipairs({ BuffFrame, DebuffFrame }) do
        if f then
            for _, m in ipairs({ "UpdateAuraButtons", "Update", "UpdateGridLayout" }) do
                if type(f[m]) == "function" then hooksecurefunc(f, m, function() M.apply() end) hooked = true end
            end
        end
    end
    local queued
    ns:On("UNIT_AURA", function(unit)
        if unit ~= "player" or queued then return end
        queued = true
        C_Timer.After(0.1, function() queued = false M.apply() end)
    end, "Auras")
    ns:On("PLAYER_ENTERING_WORLD", function() C_Timer.After(1, M.apply) end, "Auras")
    C_Timer.After(2, M.apply)
    M.hooked = hooked
end)
