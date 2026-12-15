-- Tooltip: extra lines on tooltips: item ID and item level, spell ID, NPC ID, what a unit is targeting,
-- guild rank, class-coloured player names, and an option to show tooltips at the mouse cursor.
-- Values the game marks as secret are skipped.
local _, ns = ...

ns.Options("Tooltip", "Interface", {
    { key = "itemID", label = "Item ID", default = true },
    { key = "ilvl", label = "Item level on gear", default = true },
    { key = "spellID", label = "Spell ID", default = true },
    { key = "npcID", label = "NPC ID", default = true },
    { key = "target", label = "Unit's target", default = true },
    { key = "rank", label = "Guild rank", default = true },
    { key = "classNames", label = "Class-coloured player names", default = true },
    { key = "cursor", label = "Tooltip at the mouse cursor", default = false },
})

ns:Module("Tooltip", "Tooltip extras", "item/spell/NPC IDs, item level, unit target, guild rank", function(db)
    local T = ns.Theme
    local GREY = { 0.6, 0.6, 0.6 }
    if not (TooltipDataProcessor and TooltipDataProcessor.AddTooltipPostCall and Enum and Enum.TooltipDataType) then
        ns.Print("Tooltip extras: tooltip data API missing, module idle.")
        return
    end
    local TYPE = Enum.TooltipDataType
    local function ok(v) return v ~= nil and not ns.IsSecret(v) end
    local function line(tt, left, right)
        tt:AddDoubleLine(left, right, GREY[1], GREY[2], GREY[3], 1, 1, 1)
    end
    local function ours(tt) return tt == GameTooltip or tt == ItemRefTooltip end

    TooltipDataProcessor.AddTooltipPostCall(TYPE.Item, function(tt, data)
        if not ours(tt) then return end
        ns.Safe("Tooltip item", function()
            local id = data and data.id
            local link = tt.GetItem and select(2, tt:GetItem())
            if not ok(id) then id = ns.ItemID(link) end
            if db.ilvl and ok(link) then
                local equip = C_Item and C_Item.GetItemInfoInstant and select(4, C_Item.GetItemInfoInstant(link))
                if equip and equip ~= "" and equip ~= "INVTYPE_BAG" and equip ~= "INVTYPE_NON_EQUIP_IGNORE" then
                    local lvl = ns.ItemLevel(link)
                    if lvl and lvl > 1 then tt:AddLine("Item level " .. lvl, T.gold[1], T.gold[2], T.gold[3]) end
                end
            end
            if db.itemID and ok(id) then line(tt, "Item ID", id) end
        end)
    end)

    TooltipDataProcessor.AddTooltipPostCall(TYPE.Spell, function(tt, data)
        if not ours(tt) or not db.spellID then return end
        ns.Safe("Tooltip spell", function()
            local id = data and data.id
            if ok(id) then line(tt, "Spell ID", id) end
        end)
    end)

    TooltipDataProcessor.AddTooltipPostCall(TYPE.Unit, function(tt)
        if tt ~= GameTooltip then return end
        ns.Safe("Tooltip unit", function()
            local _, unit = tt:GetUnit()
            if not ok(unit) then unit = (UnitExists("mouseover") and "mouseover") or nil end
            if not unit then return end
            local isPlayer = UnitIsPlayer(unit)
            if ns.IsSecret(isPlayer) then return end
            if isPlayer then
                if db.classNames then
                    local _, class = UnitClass(unit)
                    local left1 = _G.GameTooltipTextLeft1
                    if ok(class) and left1 then left1:SetTextColor(ns.ClassColor(class)) end
                end
                if db.rank then
                    local guild, rankName = GetGuildInfo(unit)
                    if ok(guild) and ok(rankName) then line(tt, "Guild rank", rankName) end
                end
            elseif db.npcID then
                local guid = UnitGUID(unit)
                if ok(guid) then
                    local kind, _, _, _, _, npc = strsplit("-", guid)
                    if (kind == "Creature" or kind == "Vehicle") and npc then line(tt, "NPC ID", npc) end
                end
            end
            if db.target then
                local tu = unit .. "target"
                if UnitExists(tu) then
                    local name = UnitName(tu)
                    if ok(name) then
                        local r, g, b = 1, 1, 1
                        if UnitIsUnit(tu, "player") then name, r, g, b = "|cffff4040>> YOU <<|r", 1, 0.25, 0.25
                        elseif UnitIsPlayer(tu) then local _, c = UnitClass(tu) if ok(c) then r, g, b = ns.ClassColor(c) end end
                        tt:AddDoubleLine("Target", name, GREY[1], GREY[2], GREY[3], r, g, b)
                    end
                end
            end
        end)
    end)

    if type(GameTooltip_SetDefaultAnchor) == "function" then
        hooksecurefunc("GameTooltip_SetDefaultAnchor", function(tt, parent)
            if db.cursor and tt == GameTooltip and not InCombatLockdown() then
                pcall(tt.SetOwner, tt, parent, "ANCHOR_CURSOR_RIGHT", 16, -10)
            end
        end)
    end
end)
