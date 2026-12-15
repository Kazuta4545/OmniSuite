-- Bags: one window for the backpack and all bags, with search, item level on gear, junk marking and the
-- total vendor value of your junk. Item buttons use the game's own container button template, so
-- clicking, dragging, tooltips and using items work exactly like the normal bags.
local _, ns = ...

local M = {}
ns.Options("Bags", "Interface", {
    { key = "replace", label = "Open these instead of the game's bags", default = true },
    { key = "ilvl", label = "Item level on gear", default = true, apply = function() if M.refresh then M.refresh() end end },
    { key = "junk", label = "Mark junk (grey items)", default = true, apply = function() if M.refresh then M.refresh() end end },
    { key = "quality", label = "Quality-coloured borders", default = true, apply = function() if M.refresh then M.refresh() end end },
    { key = "columns", label = "Columns", type = "range", min = 6, max = 18, step = 1, default = 10, apply = function() if M.layout then M.layout() end end },
    { key = "size", label = "Button size", type = "range", min = 26, max = 44, step = 2, default = 34, apply = function() if M.layout then M.layout() end end },
    { type = "button", label = "Open bags", run = function() if M.toggle then M.toggle(true) end end },
    { type = "button", label = "Sort bags", run = function() if M.sort then M.sort() end end },
    { type = "button", label = "Mark all items as seen", run = function() if M.markSeen then M.markSeen() end end },
})

ns:Module("Bags", "Bags", "one-bag window with search, item level and junk value  (/omni bags)", function(db)
    local T = ns.Theme
    local CC = C_Container
    if not (CC and CC.GetContainerNumSlots and CC.GetContainerItemInfo) then
        ns.Print("Bags: container API missing, module idle.")
        return
    end

    local win = ns.Panel("Bags", 400, 300, "Bags")
    win:ClearAllPoints()
    local pos = ns.db.pos.Bags
    if pos then win:SetPoint(pos[1], UIParent, pos[2], pos[3], pos[4]) else win:SetPoint("BOTTOMRIGHT", UIParent, "BOTTOMRIGHT", -60, 110) end
    win:SetFrameStrata("HIGH")
    win:Hide()
    tinsert(UISpecialFrames, "OmniSuiteBags")
    ns.Button(win, "x", 16, 16, function() win:Hide() end):SetPoint("TOPRIGHT", -3, -3)

    -- search box
    local search = CreateFrame("EditBox", nil, win, "BackdropTemplate")
    search:SetSize(150, 16)
    search:SetPoint("TOPRIGHT", -24, -3)
    ns.Skin(search, 1)
    search:SetBackdropColor(0, 0, 0, 0.6)
    search:SetFontObject(GameFontHighlightSmall)
    search:SetTextInsets(4, 4, 0, 0)
    search:SetAutoFocus(false)
    local hint = ns.Text(search, "GameFontDisableSmall", "LEFT", 4, 0, "search...")
    search:SetScript("OnEscapePressed", function(s) s:SetText("") s:ClearFocus() end)
    search:SetScript("OnEnterPressed", function(s) s:ClearFocus() end)

    local footer = ns.Text(win, "GameFontHighlightSmall", "BOTTOMLEFT", 8, 8)
    local sortBtn = ns.Button(win, "Sort", 44, 16, function() M.sort() end)
    sortBtn:SetPoint("BOTTOMRIGHT", -6, 5)
    local seenBtn = ns.Button(win, "Seen", 44, 16, function() M.markSeen() end)
    seenBtn:SetPoint("RIGHT", sortBtn, "LEFT", -4, 0)
    seenBtn:HookScript("OnEnter", function(s)
        GameTooltip:SetOwner(s, "ANCHOR_TOP")
        GameTooltip:SetText("Mark all items as seen (removes the new-item glow)")
        GameTooltip:Show()
    end)
    seenBtn:HookScript("OnLeave", function() GameTooltip:Hide() end)
    local sellNote = ns.Text(win, "GameFontDisableSmall", "BOTTOMRIGHT", -104, 8)

    -- one holder per bag carries the bag ID, which the button template reads from its parent
    local holders, buttons = {}, {}
    for _, bag in ipairs(ns.BAGS) do
        local h = CreateFrame("Frame", nil, win)
        h:SetAllPoints()
        h:SetID(bag)
        holders[bag] = h
    end

    local function newButton(bag, slot)
        local h = holders[bag]
        local ok, b = pcall(CreateFrame, "ItemButton", nil, h, "ContainerFrameItemButtonTemplate")
        if not ok then ok, b = pcall(CreateFrame, "Button", nil, h, "ContainerFrameItemButtonTemplate") end
        if not ok or not b then return nil end
        b:SetID(slot)
        if b.SetBagID then pcall(b.SetBagID, b, bag) end
        b.omniBag = bag
        local nt = b.GetNormalTexture and b:GetNormalTexture()
        if nt then nt:SetAlpha(0) end
        local icon = b.icon or b.Icon
        if icon then icon:SetTexCoord(0.08, 0.92, 0.08, 0.92) end
        -- themed square border behind the icon
        local f = CreateFrame("Frame", nil, b, "BackdropTemplate")
        f:SetPoint("TOPLEFT", -1, 1) f:SetPoint("BOTTOMRIGHT", 1, -1)
        f:SetFrameLevel(math.max(0, b:GetFrameLevel() - 1))
        ns.Skin(f, 0.8)
        b.omniFrame = f
        if b.IconBorder then b.IconBorder:SetAlpha(0) end
        b.omniLevel = ns.Text(b, "NumberFontNormalSmall", "TOPLEFT", 2, -2)
        ns.Font(b.omniLevel, STANDARD_TEXT_FONT, 10, "OUTLINE")
        b.omniJunk = b:CreateTexture(nil, "OVERLAY")
        b.omniJunk:SetSize(12, 12)
        b.omniJunk:SetPoint("TOPLEFT", 1, -1)
        b.omniJunk:SetTexture("Interface\\Buttons\\UI-GroupLoot-Coin-Up")
        local cd = b.Cooldown or b.cooldown
        if cd and ns.CooldownStyle then ns.CooldownStyle(cd) end
        return b
    end

    local function buttonFor(bag, slot)
        buttons[bag] = buttons[bag] or {}
        local b = buttons[bag][slot]
        if not b then
            b = newButton(bag, slot)
            buttons[bag][slot] = b
        end
        return b
    end

    local junkValue, junkCount = 0, 0
    local function paintButton(b, bag, slot, filter)
        local info = CC.GetContainerItemInfo(bag, slot)
        local tex, count, quality, link, locked = nil, 0, nil, nil, false
        if info then
            tex, count, quality, link, locked = info.iconFileID, info.stackCount or 0, info.quality, info.hyperlink, info.isLocked
        end
        if b.SetItemButtonTexture then b:SetItemButtonTexture(tex) elseif SetItemButtonTexture then SetItemButtonTexture(b, tex) end
        if b.SetItemButtonCount then b:SetItemButtonCount(count) elseif SetItemButtonCount then SetItemButtonCount(b, count) end
        if SetItemButtonDesaturated then pcall(SetItemButtonDesaturated, b, locked) end
        if b.IconBorder then b.IconBorder:SetAlpha(0) end
        local icon = b.icon or b.Icon
        if icon and not tex then icon:SetTexture(nil) end

        -- cooldown
        local cd = b.Cooldown or b.cooldown or _G[(b:GetName() or "") .. "Cooldown"]
        if cd and CC.GetContainerItemCooldown then
            local start, dur, enable = CC.GetContainerItemCooldown(bag, slot)
            if CooldownFrame_Set and start and not ns.IsSecret(start) then pcall(CooldownFrame_Set, cd, start, dur, enable) end
        end

        -- quality border
        local r, g, bl, a = T.trim[1], T.trim[2], T.trim[3], 0.5
        if db.quality and quality and quality >= 2 then
            local c = ITEM_QUALITY_COLORS and ITEM_QUALITY_COLORS[quality]
            if c then r, g, bl, a = c.r, c.g, c.b, 1 end
        end
        ns.SetTrim(b.omniFrame, r, g, bl, a)

        -- item level on gear, junk marker and junk value
        b.omniLevel:SetText("")
        b.omniJunk:Hide()
        local name, sell, equipLoc
        if link then
            local n, _, _, _, _, _, _, _, loc, _, price = ns.ItemInfo(link)
            name, equipLoc, sell = n, loc, price
            if db.ilvl and equipLoc and equipLoc ~= "" and equipLoc ~= "INVTYPE_BAG" and (quality or 0) >= 1 then
                local lvl = ns.ItemLevel(link)
                if lvl and lvl > 1 then
                    b.omniLevel:SetText(lvl)
                    local c = ITEM_QUALITY_COLORS and ITEM_QUALITY_COLORS[quality or 1]
                    if c then b.omniLevel:SetTextColor(c.r, c.g, c.b) end
                end
            end
            if quality == 0 and not (info and info.hasNoValue) then
                if db.junk then b.omniJunk:Show() end
                junkValue = junkValue + (sell or 0) * math.max(1, count)
                junkCount = junkCount + 1
            end
        end

        -- new-item glow: only while the game still counts the item as new
        local isNew = C_NewItems and C_NewItems.IsNewItem and link and C_NewItems.IsNewItem(bag, slot)
        if not isNew then
            for _, k in ipairs({ "NewItemTexture", "BattlepayItemTexture" }) do
                if b[k] then b[k]:Hide() end
            end
            for _, k in ipairs({ "flashAnim", "newitemglowAnim" }) do
                local anim = b[k]
                if anim and anim.IsPlaying and anim:IsPlaying() then anim:Stop() end
            end
        end

        -- search filter
        if filter then
            local hit = name and name:lower():find(filter, 1, true)
            b:SetAlpha(hit and 1 or 0.2)
        else
            b:SetAlpha(1)
        end
    end

    local order = {}
    local function layout()
        local size, cols, gap = db.size or 34, db.columns or 10, 3
        wipe(order)
        for _, bag in ipairs(ns.BAGS) do
            for slot = 1, CC.GetContainerNumSlots(bag) or 0 do
                local b = buttonFor(bag, slot)
                if b then order[#order + 1] = b end
            end
        end
        -- hide buttons of slots that no longer exist (bag swapped)
        for bag, list in pairs(buttons) do
            local n = CC.GetContainerNumSlots(bag) or 0
            for slot, b in pairs(list) do if slot > n then b:Hide() end end
        end
        for i, b in ipairs(order) do
            b:SetSize(size, size)
            b:ClearAllPoints()
            b:SetPoint("TOPLEFT", win, "TOPLEFT", 8 + ((i - 1) % cols) * (size + gap), -24 - math.floor((i - 1) / cols) * (size + gap))
            b:Show()
        end
        local rows = math.max(1, math.ceil(#order / cols))
        win:SetSize(math.max(240, 16 + cols * (size + gap) - gap), 24 + rows * (size + gap) + 24)
        M.refresh()
    end
    M.layout = function() ns.Safe("Bags layout", layout) end

    function M.refresh()
        if not win:IsShown() then M.dirty = true return end
        M.dirty = false
        local text = search:GetText() or ""
        hint:SetShown(text == "" and not search:HasFocus())
        local filter = text ~= "" and text:lower() or nil
        junkValue, junkCount = 0, 0
        for bag, list in pairs(buttons) do
            local n = CC.GetContainerNumSlots(bag) or 0
            for slot, b in pairs(list) do
                if slot <= n then ns.Safe("Bags paint", paintButton, b, bag, slot, filter) end
            end
        end
        local free = ns.FreeSlots() or 0
        footer:SetText(("%d free   %s"):format(free, ns.Money(GetMoney())))
        sellNote:SetText(junkCount > 0 and ("junk " .. junkCount .. ": " .. ns.Money(junkValue)) or "")
        M.junkValue = junkValue
    end
    search:SetScript("OnTextChanged", function() ns.Safe("Bags search", M.refresh) end)
    search:SetScript("OnEditFocusGained", function() hint:Hide() end)
    search:SetScript("OnEditFocusLost", function(s) hint:SetShown((s:GetText() or "") == "") end)

    function M.sort()
        if InCombatLockdown() then ns.Print("can't sort bags in combat.") return end
        if CC.SortBags then CC.SortBags() else ns.Print("sorting is not available on this client.") end
    end

    local built
    function M.toggle(show)
        if show == nil then show = not win:IsShown() end
        if show then
            if not built then built = true layout() end
            win:Show()
            M.refresh()
        else
            win:Hide()
            search:ClearFocus()
        end
    end
    win:SetScript("OnShow", function() if M.dirty then ns.Safe("Bags", M.refresh) end end)

    function M.markSeen()
        if C_NewItems and C_NewItems.ClearAll then C_NewItems.ClearAll()
        elseif C_NewItems and C_NewItems.RemoveNewItem then
            for _, bag in ipairs(ns.BAGS) do
                for slot = 1, CC.GetContainerNumSlots(bag) or 0 do pcall(C_NewItems.RemoveNewItem, bag, slot) end
            end
        end
        M.refresh()
    end

    -- Replace the game's bag windows. One key press can run several bag functions (B runs ToggleAllBags,
    -- which itself opens or closes each bag), so all calls within one frame are merged into one decision,
    -- applied a moment later. The game's own bag frames are hidden directly; OmniSuite never calls
    -- CloseAllBags itself (calling it from addon code could block protected UI actions).
    local want, toggled, scheduled
    local function hideBlizzard()
        local list = { ContainerFrameCombinedBags }
        for i = 1, (NUM_CONTAINER_FRAMES or 13) do list[#list + 1] = _G["ContainerFrame" .. i] end
        for _, f in ipairs(list) do
            if f and f:IsShown() then
                local id = f.GetID and f:GetID() or 0
                if f == ContainerFrameCombinedBags or (id >= 0 and id <= 4) then f:Hide() end -- bank bags stay
            end
        end
    end
    local function request(action)
        -- A key press (toggle) wins over any open/close the game ran inside that same press; the game's own
        -- bag frame is always hidden, so the game itself would otherwise always think "open".
        if action == "toggle" then
            if not toggled then toggled = true want = not win:IsShown() end
        elseif not toggled then
            want = (action == "open")
        end
        if scheduled then return end
        scheduled = true
        C_Timer.After(0, function()
            scheduled = false
            local w = want
            want, toggled = nil, false
            ns.Safe("Bags hook", function()
                hideBlizzard()
                M.toggle(w and true or false)
            end)
        end)
    end
    local function hook(fname, action)
        if type(_G[fname]) ~= "function" then return end
        hooksecurefunc(fname, function(id)
            if not db.replace then return end
            if fname == "ToggleBag" and type(id) == "number" and (id < 0 or id > 4) then return end -- bank bags stay Blizzard's
            request(action)
        end)
    end
    -- No flash of the old bags: the game's frames for bags 0-4 are made invisible the moment they show
    -- (cosmetic alpha only), then hidden on the next frame. Bank bags keep their normal look.
    local function veil(f)
        if not f or f.omniVeil then return end
        f.omniVeil = true
        f:HookScript("OnShow", function(s)
            local id = s.GetID and s:GetID() or 0
            local mine = s == ContainerFrameCombinedBags or (id >= 0 and id <= 4)
            s:SetAlpha((db.replace and mine) and 0 or 1)
        end)
    end
    veil(ContainerFrameCombinedBags)
    for i = 1, (NUM_CONTAINER_FRAMES or 13) do veil(_G["ContainerFrame" .. i]) end

    hook("ToggleAllBags", "toggle")
    hook("ToggleBackpack", "toggle")
    hook("ToggleBag", "toggle")
    hook("OpenAllBags", "open")
    hook("OpenBackpack", "open")
    hook("CloseAllBags", "close")

    local pending
    local function soon()
        if pending then return end
        pending = true
        C_Timer.After(0.1, function() pending = false ns.Safe("Bags", M.refresh) end)
    end
    ns:On("BAG_UPDATE_DELAYED", function() if built then M.layout() end end, "Bags")
    for _, e in ipairs({ "ITEM_LOCK_CHANGED", "BAG_UPDATE_COOLDOWN", "PLAYER_MONEY", "GET_ITEM_INFO_RECEIVED", "INVENTORY_SEARCH_UPDATE" }) do
        ns:On(e, soon, "Bags")
    end
    ns:On("PLAYER_REGEN_ENABLED", function() if M.pending then M.pending = false M.layout() end end, "Bags")

    ns.Command("bags", "/omni bags [sort] - open the one-bag window (or sort your bags)", function(arg)
        if arg == "sort" then M.sort() else M.toggle() end
    end)
end)
