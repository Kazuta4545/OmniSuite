-- SpellRanks: when you learn a higher rank of a spell, every action-bar button that holds a lower rank of it
-- is swapped to the new rank. Runs only out of combat and only when nothing is on your cursor; it never casts
-- anything. It only changes buttons that already hold that spell.
local _, ns = ...

local M = {}
ns.Options("SpellRanks", "Combat", {
    { key = "announce", label = "Say in chat when a button is upgraded", default = true },
    { type = "button", label = "Upgrade bar spells now", run = function() if M.scan then M.scan(true) end end },
})

local function rankFrom(text)
    if type(text) ~= "string" or ns.IsSecret(text) then return 0 end
    return tonumber(text:match("(%d+)")) or 0
end

-- Highest known rank of every spell in the spellbook: [name] = { id = spellID, rank = n }.
local function bestRanks()
    local best = {}
    local function consider(name, id, sub)
        if type(name) ~= "string" or not id or ns.IsSecret(name) or ns.IsSecret(id) then return end
        local rank = rankFrom(sub)
        local cur = best[name]
        if not cur or rank > cur.rank or (rank == cur.rank and id > cur.id) then best[name] = { id = id, rank = rank } end
    end
    local SB = C_SpellBook
    if SB and SB.GetNumSpellBookSkillLines and SB.GetSpellBookSkillLineInfo and SB.GetSpellBookItemInfo then
        local bank = Enum and Enum.SpellBookSpellBank and Enum.SpellBookSpellBank.Player or 0
        local SPELL = Enum and Enum.SpellBookItemType and Enum.SpellBookItemType.Spell
        for tab = 1, SB.GetNumSpellBookSkillLines() or 0 do
            local line = SB.GetSpellBookSkillLineInfo(tab)
            if line and line.numSpellBookItems then
                local offset = line.itemIndexOffset or 0
                for i = offset + 1, offset + line.numSpellBookItems do
                    local ok, info = pcall(SB.GetSpellBookItemInfo, i, bank)
                    if ok and info and not info.isPassive and (SPELL == nil or info.itemType == SPELL) then
                        consider(info.name, info.spellID or info.actionID, info.subName)
                    end
                end
            end
        end
        return best
    end
    if GetNumSpellTabs and GetSpellTabInfo and GetSpellBookItemName then -- old API fallback
        for tab = 1, GetNumSpellTabs() do
            local _, _, offset, count = GetSpellTabInfo(tab)
            for i = (offset or 0) + 1, (offset or 0) + (count or 0) do
                local kind, id = GetSpellBookItemInfo(i, "spell")
                if kind == "SPELL" then
                    local name, sub = GetSpellBookItemName(i, "spell")
                    consider(name, id, sub)
                end
            end
        end
    end
    return best
end

local function rankOf(id)
    local f = (C_Spell and C_Spell.GetSpellSubtext) or GetSpellSubtext
    if not f then return 0 end
    local ok, sub = pcall(f, id)
    return ok and rankFrom(sub) or 0
end

local function spellName(id)
    if C_Spell and C_Spell.GetSpellName then
        local ok, n = pcall(C_Spell.GetSpellName, id)
        if ok and n then return n end
    end
    local info = C_Spell and C_Spell.GetSpellInfo and C_Spell.GetSpellInfo(id)
    return info and info.name
end

ns:Module("SpellRanks", "Spell rank upgrades", "puts newly learned higher spell ranks on your action bars automatically",
    function(db)
    local pickup = (C_Spell and C_Spell.PickupSpell) or PickupSpell
    if not (GetActionInfo and PlaceAction and pickup) then
        ns.Print("Spell rank upgrades: action bar API missing, module idle.")
        return
    end
    local waiting

    local function scan(verbose)
        if InCombatLockdown() then waiting = true return end
        if GetCursorInfo() then -- don't disturb something you are dragging
            C_Timer.After(2, function() ns.Safe("SpellRanks", scan, verbose) end)
            return
        end
        local best = bestRanks()
        local done = {}
        local changed = 0
        for slot = 1, 180 do
            local kind, id = GetActionInfo(slot)
            if kind == "spell" and type(id) == "number" and not ns.IsSecret(id) then
                local name = spellName(id)
                local b = name and best[name]
                if b and b.id ~= id and b.rank > 0 and b.rank > rankOf(id) then
                    ClearCursor()
                    pickup(b.id)
                    if GetCursorInfo() == "spell" then
                        PlaceAction(slot)
                        ClearCursor() -- PlaceAction puts the old rank on the cursor; drop it
                        local k2, id2 = GetActionInfo(slot)
                        if k2 == "spell" and id2 == b.id then
                            changed = changed + 1
                            done[name] = done[name] or { rank = b.rank, n = 0 }
                            done[name].n = done[name].n + 1
                        end
                    end
                    ClearCursor()
                end
            end
        end
        if db.announce or verbose then
            for name, d in pairs(done) do
                ns.Print(("%s upgraded to rank %d on %d button(s)."):format(name, d.rank, d.n))
            end
            if verbose and changed == 0 then ns.Print("all spells on your bars are already at their highest rank.") end
        end
    end
    M.scan = function(verbose) ns.Safe("SpellRanks", scan, verbose) end

    local queued
    local function soon()
        if queued then return end
        queued = true
        C_Timer.After(1, function() queued = false M.scan(false) end)
    end
    ns:On("LEARNED_SPELL_IN_TAB", soon, "SpellRanks")
    ns:On("LEARNED_SPELL_IN_SKILL_LINE", soon, "SpellRanks")
    ns:On("SPELLS_CHANGED", soon, "SpellRanks")
    ns:On("PLAYER_REGEN_ENABLED", function() if waiting then waiting = false soon() end end, "SpellRanks")
    C_Timer.After(5, soon) -- spells learned since last time

    ns.Command("ranks", "/omni ranks - put the highest rank of each spell on your bars now", function() M.scan(true) end)
end)
