-- Skin: restyles the game's own UI in OmniSuite's look (dark, minimal, bronze trim, medieval lettering).
-- Purely cosmetic: textures, colours and fonts only, never positions of secure frames, and only out of
-- combat. Each part is optional (/omni skin) and every call is guarded, so a missing frame is skipped.
local _, ns = ...

ns:Module("Skin", "UI skin", "minimal medieval restyle of minimap, action bars, tooltips, unit frames  (/omni skin)",
    function(db)
    local T = ns.Theme
    local FLAT = T.bar
    for _, k in ipairs({ "minimap", "bars", "tooltips", "units", "fonts", "chat", "bags", "micro" }) do
        if db[k] == nil then db[k] = true end
    end

    local function hide(obj)
        if not obj then return end
        if obj.SetAlpha then pcall(obj.SetAlpha, obj, 0) end
        if obj.Hide then pcall(obj.Hide, obj) end
    end
    local function path(root, ...)
        local o = type(root) == "string" and _G[root] or root
        for i = 1, select("#", ...) do
            if type(o) ~= "table" then return nil end
            o = o[select(i, ...)]
        end
        return o
    end
    -- A themed frame drawn just outside a region, behind it.
    local function frame(owner, pad, level)
        if owner.omniFrame then return owner.omniFrame end
        local f = CreateFrame("Frame", nil, owner, "BackdropTemplate")
        f:SetPoint("TOPLEFT", -pad, pad)
        f:SetPoint("BOTTOMRIGHT", pad, -pad)
        f:SetFrameLevel(math.max(0, owner:GetFrameLevel() + (level or -1)))
        ns.Skin(f, 0.85)
        owner.omniFrame = f
        return f
    end

    ------------------------------------------------------------------ minimap
    local function skinMinimap()
        local mm = _G.Minimap
        if not mm then return end
        pcall(mm.SetMaskTexture, mm, "Interface\\Buttons\\WHITE8x8")
        for _, n in ipairs({ "MinimapBorder", "MinimapBorderTop", "MinimapCompassTexture", "MinimapBackdrop",
            "MinimapZoomIn", "MinimapZoomOut", "MiniMapWorldMapButton", "MinimapToggleButton" }) do hide(_G[n]) end
        hide(path("MinimapCluster", "BorderTop"))
        hide(path(mm, "ZoomIn")) hide(path(mm, "ZoomOut"))
        local border = frame(mm, 2, 2)
        border:SetBackdropColor(0, 0, 0, 0) -- frame only, keep the map visible
        mm:EnableMouseWheel(true)
        mm:SetScript("OnMouseWheel", function(self, d)
            local z = self:GetZoom() + (d > 0 and 1 or -1)
            if z >= 0 and z <= self:GetZoomLevels() - 1 then self:SetZoom(z) end
        end)
        GetMinimapShape = function() return "SQUARE" end
        local zone = path("MinimapCluster", "ZoneTextButton", "Text") or _G.MinimapZoneText
        if zone then ns.Font(zone, T.titleFont, 12) end
    end

    ------------------------------------------------------------------ action bars
    local BARS = { "ActionButton", "MultiBarBottomLeftButton", "MultiBarBottomRightButton", "MultiBarRightButton",
        "MultiBarLeftButton", "MultiBar5Button", "MultiBar6Button", "MultiBar7Button", "PetActionButton",
        "StanceButton" }
    local function skinButton(b)
        if not b or b.omniSkinned then return end
        b.omniSkinned = true
        local nt = b.GetNormalTexture and b:GetNormalTexture()
        if nt then nt:SetAlpha(0) end
        hide(b.NormalTexture) hide(b.SlotArt) hide(b.SlotBackground) hide(b.FloatingBG) hide(b.Border)
        hide(_G[(b:GetName() or "") .. "FloatingBG"])
        local icon = b.icon or b.Icon or _G[(b:GetName() or "") .. "Icon"]
        if icon then
            if b.IconMask and icon.RemoveMaskTexture then pcall(icon.RemoveMaskTexture, icon, b.IconMask) end
            icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
        end
        local f = frame(b, 1, -1)
        f:SetBackdropColor(0, 0, 0, 0.6)
        local hk = b.HotKey or _G[(b:GetName() or "") .. "HotKey"]
        if hk then hk:SetTextColor(T.gold[1], T.gold[2], T.gold[3]) end
    end
    local function skinBars()
        for _, prefix in ipairs(BARS) do
            for i = 1, 12 do skinButton(_G[prefix .. i]) end
        end
        -- end-cap gryphons and bar art
        for _, root in ipairs({ "MainMenuBar", "MainActionBar" }) do
            hide(path(root, "EndCaps")) hide(path(root, "BorderArt")) hide(path(root, "Background"))
        end
        for _, n in ipairs({ "MainMenuBarLeftEndCap", "MainMenuBarRightEndCap", "MainMenuBarTexture0",
            "MainMenuBarTexture1", "MainMenuBarTexture2", "MainMenuBarTexture3" }) do hide(_G[n]) end
    end

    ------------------------------------------------------------------ bag bar
    -- Blizzard draws the bag bar (BagsBar) as a gold-framed atlas row: BorderArt frame atlas, a gold
    -- icon-frame atlas on every slot and NineSlice dividers between them. Flat theme: hide all three
    -- and give each bag slot the same 1px dark frame the action buttons get.
    local BAG_SLOTS = { "MainMenuBarBackpackButton", "CharacterBag0Slot", "CharacterBag1Slot", "CharacterBag2Slot",
        "CharacterBag3Slot", "CharacterReagentBag0Slot", "KeyRingButton" }
    local function restyleBagButton(b)
        if type(b) ~= "table" or not b.GetObjectType then return end
        -- Blizzard repaints these in BaseBagSlotButtonMixin:UpdateTextures (alpha + atlas), so this is
        -- re-run on BAG_UPDATE_DELAYED rather than done once.
        for _, g in ipairs({ "GetNormalTexture", "GetPushedTexture", "GetHighlightTexture", "GetDisabledTexture" }) do
            if b[g] then
                local ok, t = pcall(b[g], b)
                if ok then hide(t) end
            end
        end
        if b.icon then
            if b.SquareMask and b.icon.RemoveMaskTexture then pcall(b.icon.RemoveMaskTexture, b.icon, b.SquareMask) end
            if not (b.GetName and b:GetName() == "KeyRingButton") then
                pcall(b.icon.SetTexCoord, b.icon, 0.08, 0.92, 0.08, 0.92)
            end
        end
        local f = frame(b, 1, -1)
        f:SetBackdropColor(0, 0, 0, 0.6)
        if b.Count and b.Count.SetTextColor then pcall(b.Count.SetTextColor, b.Count, T.gold[1], T.gold[2], T.gold[3]) end
    end
    local function hideBagDividers(bar)
        if not bar.GetChildren then return end
        for _, c in ipairs({ bar:GetChildren() }) do
            -- the pool dividers are the unnamed Frame children; buttons and BagSlotCluster are named
            if c.GetObjectType and c:GetObjectType() == "Frame" and not (c.GetName and c:GetName()) then hide(c) end
        end
    end
    local bagHooks
    local function skinBags()
        local bar = _G.BagsBar
        if bar then
            hide(bar.BorderArt)
            local panel = frame(bar, 3, -2) -- the theme's own flat panel with the bronze hairline
            panel:SetBackdropColor(T.bg[1], T.bg[2], T.bg[3], 0.85)
            hideBagDividers(bar)
            if not bagHooks then
                bagHooks = true
                if hooksecurefunc and bar.UpdateDividers then
                    pcall(hooksecurefunc, bar, "UpdateDividers", function(self) ns.Safe("Skin bags", hideBagDividers, self) end)
                end
            end
        end
        for _, n in ipairs(BAG_SLOTS) do restyleBagButton(_G[n]) end
    end

    ------------------------------------------------------------------ micro menu
    -- MicroMenu draws a gold frame (BorderArt) on a plate (BackgroundArt) behind the row, and every micro
    -- button has its own gold plate atlas (Background / PushedBackground). Flat theme: hide all of them,
    -- put the theme panel behind the row and the same 1px dark frame behind every micro button.
    local MICRO_FALLBACK = { "CharacterMicroButton", "ProfessionMicroButton", "SpellbookMicroButton",
        "PlayerSpellsMicroButton", "TalentMicroButton", "AchievementMicroButton", "LegacyMicroButton",
        "QuestLogMicroButton", "HousingMicroButton", "GuildMicroButton", "LFDMicroButton", "CollectionsMicroButton",
        "EJMicroButton", "StoreMicroButton", "MainMenuMicroButton", "HelpMicroButton" }
    local function restyleMicroButton(b)
        if type(b) ~= "table" or not b.GetObjectType then return end
        hide(b.Background) hide(b.PushedBackground) hide(b.Shadow) hide(b.PushedShadow)
        local f = frame(b, 1, -1)
        f:SetBackdropColor(0, 0, 0, 0.6)
    end
    local function skinMicro()
        local menu = _G.MicroMenu
        if menu then
            hide(menu.BorderArt) hide(menu.BackgroundArt)
            local panel = frame(menu, 5, -2)
            panel:SetBackdropColor(T.bg[1], T.bg[2], T.bg[3], 0.85)
        end
        local done = {}
        local list = type(MICRO_BUTTONS) == "table" and MICRO_BUTTONS or MICRO_FALLBACK
        for _, n in ipairs(list) do
            local b = _G[n]
            if b then done[b] = true restyleMicroButton(b) end
        end
        -- buttons really inside the menu (MicroMenuMixin:AddButton reparents them there)
        if menu and menu.GetChildren then
            for _, c in ipairs({ menu:GetChildren() }) do
                if not done[c] and c.GetObjectType and c:GetObjectType() == "Button" then
                    done[c] = true
                    restyleMicroButton(c)
                end
            end
        end
    end

    ------------------------------------------------------------------ tooltips
    local function themeTooltip(tt)
        if not tt then return end
        local ns9 = tt.NineSlice
        if ns9 and ns9.SetCenterColor then
            pcall(ns9.SetCenterColor, ns9, T.bg[1], T.bg[2], T.bg[3], 0.94)
            pcall(ns9.SetBorderColor, ns9, T.trim[1], T.trim[2], T.trim[3], 1)
        elseif tt.SetBackdropColor then
            pcall(tt.SetBackdropColor, tt, T.bg[1], T.bg[2], T.bg[3], 0.94)
            pcall(tt.SetBackdropBorderColor, tt, T.trim[1], T.trim[2], T.trim[3], 1)
        end
    end
    local function skinTooltips()
        for _, n in ipairs({ "GameTooltip", "ItemRefTooltip", "ShoppingTooltip1", "ShoppingTooltip2", "EmbeddedItemTooltip" }) do
            local tt = _G[n]
            if tt and not tt.omniHooked then
                tt.omniHooked = true
                tt:HookScript("OnShow", themeTooltip)
                themeTooltip(tt)
            end
        end
        local bar = _G.GameTooltipStatusBar
        if bar then
            pcall(bar.SetStatusBarTexture, bar, FLAT)
            bar:SetHeight(4)
        end
    end

    ------------------------------------------------------------------ unit frames
    -- A flat texture is white, and modern unit frames rely on their textures' built-in colour,
    -- so OmniSuite colours the bars itself: class colour for players, reaction colour for NPCs,
    -- and the game's power colours for mana, rage and energy.
    local bars = {}
    local function barRole(c)
        local name = (c.GetDebugName and select(2, pcall(c.GetDebugName, c))) or c:GetName() or ""
        if ns.IsSecret(name) then return nil end -- secret frame names cannot be turned into strings in combat
        name = tostring(name):lower()
        if name:find("health") then return "health" end
        if name:find("mana") or name:find("power") then return "power" end
    end
    local function healthColor(unit)
        if UnitIsPlayer(unit) or unit == "player" then
            local _, cls = UnitClass(unit)
            local c = cls and ((C_ClassColor and C_ClassColor.GetClassColor and C_ClassColor.GetClassColor(cls))
                or (RAID_CLASS_COLORS and RAID_CLASS_COLORS[cls]))
            if c then return c.r * 0.85, c.g * 0.85, c.b * 0.85 end
        end
        if UnitIsTapDenied and UnitIsTapDenied(unit) then return 0.5, 0.5, 0.5 end
        local r = UnitReaction(unit, "player")
        if r then
            if r <= 3 then return 0.75, 0.2, 0.15 end
            if r == 4 then return 0.85, 0.7, 0.2 end
        end
        return 0.25, 0.65, 0.25
    end
    local function powerColor(unit)
        local _, token = UnitPowerType(unit)
        local c = token and PowerBarColor and PowerBarColor[token]
        if c and c.r then return c.r, c.g, c.b end
        return 0.2, 0.4, 0.9
    end
    local function colorBars()
        for c, info in pairs(bars) do
            local unit = info.unit
            if unit and UnitExists(unit) then
                local r, g, b
                if info.role == "health" then r, g, b = healthColor(unit) else r, g, b = powerColor(unit) end
                pcall(c.SetStatusBarColor, c, r, g, b)
            end
        end
    end
    ns.SkinColorBars = colorBars
    local function flatBars(root, depth, unit)
        if not root or depth > 6 or not root.GetChildren then return end
        unit = unit or root.unit
        for _, c in ipairs({ root:GetChildren() }) do
            if c.GetObjectType and c:GetObjectType() == "StatusBar" and not c.omniFlat then
                local role = barRole(c)
                local u = unit or c.unit
                if role and u then -- only bars we can colour; leave others (cast bars etc.) alone
                    c.omniFlat = true
                    pcall(c.SetStatusBarTexture, c, FLAT)
                    bars[c] = { role = role, unit = u }
                end
            end
            flatBars(c, depth + 1, unit or c.unit)
        end
    end
    local function skinUnits()
        for _, n in ipairs({ "PlayerFrame", "TargetFrame", "FocusFrame", "PetFrame", "TargetFrameToT" }) do
            if _G[n] then flatBars(_G[n], 0) end
        end
        for i = 1, 4 do if _G["PartyMemberFrame" .. i] then flatBars(_G["PartyMemberFrame" .. i], 0) end end
        if _G.PartyFrame then flatBars(_G.PartyFrame, 0) end
        -- names in medieval lettering
        for _, fs in ipairs({ path("PlayerName") or path("PlayerFrame", "name"), path("TargetFrame", "name"),
            path("TargetFrame", "TargetFrameContent", "TargetFrameContentMain", "Name") }) do
            if fs and fs.SetFont then ns.Font(fs, T.titleFont, 12) end
        end
        colorBars()
    end

    ------------------------------------------------------------------ fonts and chat
    local function skinFonts()
        local header = path("ObjectiveTrackerFrame", "Header", "Text") or path("ObjectiveTrackerBlocksFrame", "QuestHeader", "Text")
        if header then ns.Font(header, T.titleFont, 14) header:SetTextColor(T.gold[1], T.gold[2], T.gold[3]) end
        for _, n in ipairs({ "ZoneTextString", "SubZoneTextString" }) do
            local fs = _G[n]
            if fs then local _, size = fs:GetFont() ns.Font(fs, T.titleFont, size or 28, "OUTLINE") end
        end
    end
    local function skinChat()
        for i = 1, (NUM_CHAT_WINDOWS or 10) do
            local eb = _G["ChatFrame" .. i .. "EditBox"]
            if eb and not eb.omniSkinned then
                eb.omniSkinned = true
                for _, part in ipairs({ "Left", "Mid", "Right", "FocusLeft", "FocusMid", "FocusRight" }) do
                    hide(_G["ChatFrame" .. i .. "EditBox" .. part]) hide(eb[part])
                end
                local f = frame(eb, -2, -1)
                f:SetPoint("TOPLEFT", 2, -4) f:SetPoint("BOTTOMRIGHT", -2, 4)
            end
            local tab = _G["ChatFrame" .. i .. "Tab"]
            local text = tab and (tab.Text or _G["ChatFrame" .. i .. "TabText"])
            if text then ns.Font(text, T.titleFont, 12) end
        end
    end

    ------------------------------------------------------------------ apply
    local PARTS = { minimap = skinMinimap, bars = skinBars, bags = skinBags, micro = skinMicro, tooltips = skinTooltips,
        units = skinUnits, fonts = skinFonts, chat = skinChat }
    local function apply()
        if InCombatLockdown() then return false end
        for k, fn in pairs(PARTS) do
            if db[k] then ns.Safe("Skin " .. k, fn) end
        end
        return true
    end
    local done
    local function tryApply() if not done then done = apply() end end
    C_Timer.After(1, tryApply)
    ns:On("PLAYER_ENTERING_WORLD", function() C_Timer.After(1.5, function() done = false tryApply() end) end, "Skin")
    ns:On("PLAYER_REGEN_ENABLED", function() if not done then tryApply() end end, "Skin")
    -- buttons created later (pet bar, stance bar) get skinned when they update
    ns:On("UPDATE_SHAPESHIFT_FORMS", function() if not InCombatLockdown() then ns.Safe("Skin bars", skinBars) end end, "Skin")
    for _, e in ipairs({ "PLAYER_TARGET_CHANGED", "PLAYER_FOCUS_CHANGED", "UNIT_DISPLAYPOWER", "UNIT_PET",
        "GROUP_ROSTER_UPDATE", "UNIT_FACTION" }) do
        ns:On(e, function() if db.units then colorBars() end end, "Skin colours")
    end
    -- Blizzard may repaint a bar when it updates, so re-apply our colours twice a second (cheap).
    C_Timer.NewTicker(0.5, function() if db.units then ns.Safe("Skin colours", colorBars) end end)
    ns:On("PET_BAR_UPDATE", function() if not InCombatLockdown() then ns.Safe("Skin bars", skinBars) end end, "Skin")
    -- bag buttons are repainted by Blizzard's UpdateTextures after every bag change; re-hide the atlases
    ns:On("BAG_UPDATE_DELAYED", function() if db.bags and not InCombatLockdown() then ns.Safe("Skin bags", skinBags) end end, "Skin bags")

    ------------------------------------------------------------------ probe (diagnostics only)
    -- "/omni skin probe": records which bag-bar and micro-menu frames exist and what their textures are,
    -- into OmniSuiteDB.skinprobe (written to disk on /reload). Changes nothing.
    local PROBE_FRAMES = { "BagsBar", "BagBarExpandToggle", "MainMenuBarBackpackButton", "CharacterBag0Slot",
        "CharacterBag1Slot", "CharacterBag2Slot", "CharacterBag3Slot", "CharacterReagentBag0Slot",
        "MicroMenu", "MicroMenuContainer", "MicroButtonAndBagsBar", "CharacterMicroButton", "ProfessionMicroButton",
        "PlayerSpellsMicroButton", "SpellbookMicroButton", "TalentMicroButton", "AchievementMicroButton",
        "QuestLogMicroButton", "GuildMicroButton", "SocialsMicroButton", "LFDMicroButton", "CollectionsMicroButton",
        "EJMicroButton", "StoreMicroButton", "MainMenuMicroButton", "HelpMicroButton", "HousingMicroButton" }
    local function regionInfo(r)
        local ok, ot = pcall(r.GetObjectType, r)
        if not ok then return "?" end
        local s = ot
        if ot == "Texture" then
            local atlas = r.GetAtlas and select(2, pcall(r.GetAtlas, r))
            local tex = r.GetTexture and select(2, pcall(r.GetTexture, r))
            if atlas then s = s .. " atlas=" .. tostring(atlas) elseif tex then s = s .. " tex=" .. tostring(tex) end
            local layer = r.GetDrawLayer and select(2, pcall(r.GetDrawLayer, r))
            if layer then s = s .. " " .. tostring(layer) end
        elseif ot == "FontString" then
            local font, size, flags = r:GetFont()
            s = s .. ' "' .. tostring(r:GetText()) .. '" ' .. tostring(font) .. " " .. tostring(size) .. " " .. tostring(flags)
        end
        if r.IsShown then s = s .. (r:IsShown() and " shown" or " hidden") end
        if r.GetAlpha then s = s .. (" a=%.2f"):format(r:GetAlpha() or 0) end
        return s
    end
    local function probeFrame(f, out, name)
        if type(f) ~= "table" or not f.GetObjectType then out[#out + 1] = name .. ": MISSING" return end
        local w, h = f:GetSize()
        out[#out + 1] = ("%s: %s %dx%d %s level=%d"):format(name, f:GetObjectType(), w or 0, h or 0,
            f:IsShown() and "shown" or "hidden", f:GetFrameLevel() or 0)
        local seen = {}
        for k, v in pairs(f) do
            if type(k) == "string" and type(v) == "table" and v.GetObjectType and v ~= f then
                local ok, ot = pcall(v.GetObjectType, v)
                if ok and (ot == "Texture" or ot == "FontString" or ot == "MaskTexture" or ot == "Cooldown"
                    or ot == "Frame" or ot == "Button" or ot == "AnimationGroup") then
                    seen[v] = true
                    out[#out + 1] = "   ." .. k .. " = " .. regionInfo(v)
                end
            end
        end
        for _, g in ipairs({ "GetNormalTexture", "GetPushedTexture", "GetHighlightTexture", "GetDisabledTexture",
            "GetCheckedTexture" }) do
            if f[g] then
                local ok, t = pcall(f[g], f)
                if ok and t then out[#out + 1] = "   " .. g .. "() = " .. regionInfo(t) end
            end
        end
        if f.GetRegions then
            local n = 0
            for _, r in ipairs({ f:GetRegions() }) do
                if not seen[r] then
                    n = n + 1
                    if n <= 8 then out[#out + 1] = "   region " .. tostring(r:GetName() or "?") .. " = " .. regionInfo(r) end
                end
            end
            if n > 8 then out[#out + 1] = "   (+" .. (n - 8) .. " more unnamed regions)" end
        end
        if f.GetNumChildren then out[#out + 1] = "   children: " .. f:GetNumChildren() end
        if f.GetScript and f:GetObjectType() == "Button" then
            out[#out + 1] = "   protected=" .. tostring(f.IsProtected and f:IsProtected()) ..
                " OnEnter=" .. tostring(f:GetScript("OnEnter") ~= nil)
        end
    end
    local function probe()
        local out = { "time " .. date("%Y-%m-%d %H:%M:%S"), "combat " .. tostring(InCombatLockdown()) }
        local list = {}
        if type(MICRO_BUTTONS) == "table" then
            for _, n in ipairs(MICRO_BUTTONS) do list[#list + 1] = tostring(n) end
        end
        out[#out + 1] = "MICRO_BUTTONS = " .. (#list > 0 and table.concat(list, ", ") or tostring(MICRO_BUTTONS))
        for _, n in ipairs(PROBE_FRAMES) do ns.Safe("Skin probe " .. n, probeFrame, _G[n], out, n) end
        for _, n in ipairs(list) do
            local found
            for _, m in ipairs(PROBE_FRAMES) do if m == n then found = true end end
            if not found then ns.Safe("Skin probe " .. n, probeFrame, _G[n], out, n) end
        end
        local mm = _G.MicroMenu
        if mm and mm.GetChildren then
            local names = {}
            for _, c in ipairs({ mm:GetChildren() }) do names[#names + 1] = tostring(c:GetName() or c:GetDebugName()) end
            out[#out + 1] = "MicroMenu children: " .. table.concat(names, ", ")
        end
        OmniSuiteDB.skinprobe = out
        ns.Print("skin probe saved (" .. #out .. " lines). /reload writes it to disk.")
    end

    ns.Command("skin", "/omni skin [minimap|bars|bags|micro|tooltips|units|fonts|chat|probe] - toggle a part of the UI skin", function(arg)
        arg = (arg or ""):lower()
        if arg == "probe" then probe() return end
        if PARTS[arg] then
            db[arg] = not db[arg]
            ns.Print("skin " .. arg .. ": " .. (db[arg] and "on" or "off (reload to fully undo)") .. ".")
            if db[arg] then ns.Safe("Skin " .. arg, PARTS[arg]) end
        else
            local t = {}
            for k in pairs(PARTS) do t[#t + 1] = k .. "=" .. (db[k] and "on" or "off") end
            table.sort(t)
            ns.Print("skin parts: " .. table.concat(t, ", ") .. ". Turn the whole skin off in /omni.")
        end
    end)
end)
