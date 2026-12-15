-- Cooldowns: clear countdown numbers on every action button. The client draws the numbers itself
-- (so they keep working even when combat values are secret); OmniSuite switches them on and gives them
-- the OmniSuite look: outlined font, chosen size and colour. Cosmetic only, never touches button logic.
local _, ns = ...

local M = {}
local COLORS = {
    gold = { 1.00, 0.82, 0.45 }, white = { 1, 1, 1 }, yellow = { 1, 0.95, 0.2 }, red = { 1, 0.35, 0.3 },
}
local function apply() if M.apply then M.apply() end end
ns.Options("Cooldowns", "Combat", {
    { key = "numbers", label = "Show countdown numbers", default = true, apply = apply },
    { key = "size", label = "Number size", type = "range", min = 10, max = 26, step = 1, default = 16, apply = apply },
    { key = "color", label = "Number colour", type = "choice", values = { "gold", "white", "yellow", "red" }, default = "gold", apply = apply },
    { key = "noBling", label = "Hide the flash when a cooldown ends", default = false, apply = apply },
})

ns:Module("Cooldowns", "Cooldown numbers", "countdown numbers on action buttons in the OmniSuite style", function(db)
    local PREFIXES = { "ActionButton", "MultiBarBottomLeftButton", "MultiBarBottomRightButton", "MultiBarRightButton",
        "MultiBarLeftButton", "MultiBar5Button", "MultiBar6Button", "MultiBar7Button", "PetActionButton", "StanceButton" }

    local function style(cd)
        if not cd then return end
        if cd.SetHideCountdownNumbers then cd:SetHideCountdownNumbers(not db.numbers) end
        if cd.SetDrawBling then cd:SetDrawBling(not db.noBling) end
        local fs = cd.GetCountdownFontString and cd:GetCountdownFontString()
        if not fs then
            for _, r in ipairs({ cd:GetRegions() }) do
                if r.GetObjectType and r:GetObjectType() == "FontString" then fs = r break end
            end
        end
        if fs then
            ns.Font(fs, STANDARD_TEXT_FONT, db.size or 16, "OUTLINE")
            local c = COLORS[db.color] or COLORS.gold
            fs:SetTextColor(c[1], c[2], c[3])
        end
    end

    local function all()
        if db.numbers and C_CVar and C_CVar.GetCVar("countdownForCooldowns") ~= "1" then
            pcall(C_CVar.SetCVar, "countdownForCooldowns", "1")
        end
        for _, p in ipairs(PREFIXES) do
            for i = 1, 12 do
                local b = _G[p .. i]
                if b then style(b.cooldown or b.Cooldown or _G[p .. i .. "Cooldown"]) end
            end
        end
    end
    M.apply = function() ns.Safe("Cooldowns", all) end
    -- also style the cooldowns of OmniSuite's own bag buttons and anything else created later
    M.style = style
    ns.CooldownStyle = function(cd) if ns.db.enabled.Cooldowns ~= false then ns.Safe("Cooldowns", style, cd) end end

    C_Timer.After(2, M.apply)
    for _, e in ipairs({ "PLAYER_ENTERING_WORLD", "UPDATE_SHAPESHIFT_FORMS", "PET_BAR_UPDATE", "ACTIONBAR_PAGE_CHANGED" }) do
        ns:On(e, function() C_Timer.After(0.5, M.apply) end, "Cooldowns")
    end
end)
