-- Options: the tabbed settings window (/omni), the OmniSuite minimap button, and the option lists
-- for the modules that existed before 0.4.0. New modules declare their own options in their file.
local _, ns = ...

local TABS = { "General", "Guide", "Combat", "Interface", "Economy", "Extras" }

-- Runs an /omni subcommand if its module is loaded.
local function cmd(name, arg)
    return function()
        if ns.commands[name] then ns.commands[name](arg or "") else ns.Print("that module is switched off.") end
    end
end

---------------------------------------------------------------------------
-- Options of the modules that existed before 0.4.0 (defaults match what those modules already use)
---------------------------------------------------------------------------
ns.Options("UI", "General", {
    { key = "repair", label = "Auto-repair at vendors", default = true },
    { key = "sell", label = "Auto-sell grey items", default = true },
    { type = "button", label = "Show / hide info bar", run = cmd("ui", "bar") },
})
ns.Options("Waypoints", "General", {})
ns.Options("Guide", "Guide", {
    { key = "auto", label = "Auto accept / turn-in guide quests", default = true },
    { type = "button", label = "Show / hide guide", run = cmd("guide", "") },
})
ns.Options("SmartGuide", "Guide", {
    { key = "auto", label = "Auto accept / hand-in (Shift skips)", default = true },
    { type = "button", label = "Show / hide Journey", run = cmd("journey", "") },
})
ns.Options("Quests", "Guide", {
    { key = "autoAccept", label = "Auto accept quests", default = false },
    { key = "autoTurnIn", label = "Auto turn in quests", default = false },
    { type = "button", label = "Show / hide quest list", run = cmd("quests", "") },
})
ns.Options("Leveling", "Guide", { { type = "button", label = "Print leveling stats", run = cmd("xp", "") } })
ns.Options("Rares", "Guide", {
    { key = "sound", label = "Play a sound", default = true },
    { key = "treasure", label = "Alert on treasures", default = true },
    { key = "events", label = "Alert on events", default = false },
    { key = "all", label = "Alert on every minimap marker", default = false },
})
ns.Options("Mounts", "Guide", { { type = "button", label = "Open mount finder", run = cmd("mounts", "") } })
ns.Options("Talents", "Combat", {
    { key = "rotation", label = "Show cast-next icon", default = true },
    { key = "blizz", label = "Prefer the game's own assistant", default = true },
    { type = "button", label = "Open talent helper", run = cmd("talents", "") },
})
ns.Options("Boss", "Combat", {
    { type = "button", label = "Pull timer (10 s)", run = cmd("pull", "10") },
    { type = "button", label = "Break timer (5 min)", run = cmd("break", "5") },
})
ns.Options("Meter", "Combat", {
    { type = "button", label = "Next view", run = cmd("meter", "next") },
    { type = "button", label = "Reset meter", run = cmd("meter", "reset") },
})
ns.Options("Skin", "Interface", {
    { key = "minimap", label = "Square minimap", default = true },
    { key = "bars", label = "Flat action buttons", default = true },
    { key = "tooltips", label = "Dark tooltips", default = true },
    { key = "units", label = "Coloured unit frames", default = true },
    { key = "fonts", label = "Medieval fonts", default = true },
    { key = "chat", label = "Chat edit box", default = true },
})
ns.Options("Auction", "Economy", {
    { type = "button", label = "Scan (auction window open)", run = cmd("scan", "") },
    { type = "button", label = "Shopping list", run = cmd("shop", "") },
})

---------------------------------------------------------------------------
-- Window
---------------------------------------------------------------------------
local W, H = 660, 470
local win, tabButtons, pages, current = nil, {}, {}, nil
local T = ns.Theme

local function note(text)
    if win then win.note:SetText(text) end
end

local function value(name, it)
    local v = ns.ModuleDB(name)[it.key]
    if v == nil then v = it.default end
    return v
end

local function setValue(name, it, v)
    ns.ModuleDB(name)[it.key] = v
    if it.apply and ns.db.enabled[name] ~= false then
        ns.Safe("option " .. name .. "." .. it.key, it.apply, v)
        note("Saved.")
    else
        note("Saved. Click Reload UI to apply.")
    end
end

-- One option widget, 300 px wide.
local function widget(parent, name, it)
    local kind = it.type or "toggle"
    if kind == "button" then
        local b = ns.Button(parent, it.label, 290, 20, function()
            if it.run then it.run() end
        end)
        return b
    end
    local b = ns.Button(parent, "", 290, 20)
    b.text:ClearAllPoints()
    b.text:SetPoint("LEFT", 6, 0)
    b.text:SetPoint("RIGHT", -6, 0)
    b.text:SetJustifyH("LEFT")
    local paint
    if kind == "toggle" then
        paint = function()
            b.text:SetText((value(name, it) and "|cff55ff55[x]|r  " or "|cff666666[  ]|r  ") .. it.label)
        end
        b:SetScript("OnClick", function() setValue(name, it, not value(name, it)) paint() end)
    elseif kind == "choice" then
        paint = function() b.text:SetText(it.label .. ":  |cffffd070" .. tostring(value(name, it)) .. "|r") end
        b:SetScript("OnClick", function(_, btn)
            local list, cur = it.values, value(name, it)
            local idx = 1
            for i, v in ipairs(list) do if v == cur then idx = i end end
            idx = idx + (btn == "RightButton" and -1 or 1)
            if idx > #list then idx = 1 elseif idx < 1 then idx = #list end
            setValue(name, it, list[idx])
            paint()
        end)
        b:RegisterForClicks("LeftButtonUp", "RightButtonUp")
    elseif kind == "range" then
        local step = it.step or 1
        paint = function()
            local v = value(name, it)
            local shown = (step < 1) and ("%.2f"):format(v) or tostring(v)
            b.text:SetText(it.label .. ":  |cffffd070" .. shown .. "|r")
        end
        local function bump(d)
            local v = value(name, it) + d * step
            v = math.max(it.min or 0, math.min(it.max or 100, v))
            v = math.floor(v / step + 0.5) * step
            setValue(name, it, v)
            paint()
        end
        local minus = ns.Button(b, "-", 18, 16, function() bump(-1) end)
        minus:SetPoint("RIGHT", -22, 0)
        local plus = ns.Button(b, "+", 18, 16, function() bump(1) end)
        plus:SetPoint("RIGHT", -2, 0)
        b.text:SetPoint("RIGHT", minus, "LEFT", -4, 0)
        b:EnableMouseWheel(true)
        b:SetScript("OnMouseWheel", function(_, d) bump(d > 0 and 1 or -1) end)
    end
    paint()
    b.paint = paint
    return b
end

-- Builds the scroll page of one tab.
local function buildPage(tab)
    local page = CreateFrame("Frame", nil, win.scroll)
    page:SetSize(W - 40, 10)
    local y = -4
    local names = {}
    for _, name in ipairs(ns.order) do
        local opt = ns.options[name]
        if (opt and opt.tab or "Extras") == tab then names[#names + 1] = name end
    end
    if tab == "General" then
        -- OmniSuite-wide settings first
        local hdr = ns.Text(page, "GameFontNormal", "TOPLEFT", 4, y, "OmniSuite")
        ns.Font(hdr, T.titleFont, 13)
        hdr:SetTextColor(T.gold[1], T.gold[2], T.gold[3])
        y = y - 20
        local gl = {
            { key = "locked", label = "Lock all OmniSuite windows", default = false },
            { key = "minimap", label = "Minimap button", default = true, apply = function(v) if ns.MinimapButton then ns.MinimapButton:SetShown(v) end end },
        }
        for i, it in ipairs(gl) do
            local b = ns.Button(page, "", 290, 20)
            b.text:ClearAllPoints() b.text:SetPoint("LEFT", 6, 0)
            local function paint()
                local v = ns.db[it.key] if v == nil then v = it.default end
                b.text:SetText((v and "|cff55ff55[x]|r  " or "|cff666666[  ]|r  ") .. it.label)
            end
            b:SetScript("OnClick", function()
                local v = ns.db[it.key] if v == nil then v = it.default end
                ns.db[it.key] = not v
                if it.apply then ns.Safe("option " .. it.key, it.apply, ns.db[it.key]) end
                paint()
                if win.lock then win.lock.paint() end
            end)
            paint()
            b:SetPoint("TOPLEFT", 4 + ((i - 1) % 2) * 300, y)
        end
        y = y - 30
    end
    for _, name in ipairs(names) do
        local m = ns.modules[name]
        local head = ns.Button(page, "", W - 48, 22)
        head:SetPoint("TOPLEFT", 4, y)
        head.text:ClearAllPoints()
        head.text:SetPoint("LEFT", 6, 0)
        head.text:SetPoint("RIGHT", -6, 0)
        head.text:SetJustifyH("LEFT")
        head.text:SetWordWrap(false)
        local function paintHead()
            local on = ns.db.enabled[name] ~= false
            head.text:SetText((on and "|cff55ff55ON |r  " or "|cffff5555OFF|r  ")
                .. "|cffffd070" .. m.title .. "|r   |cff999999" .. (m.desc or "") .. "|r")
        end
        head:SetScript("OnClick", function()
            ns.db.enabled[name] = ns.db.enabled[name] == false
            paintHead()
            note("Module switched " .. (ns.db.enabled[name] ~= false and "on" or "off") .. ". Click Reload UI to apply.")
        end)
        paintHead()
        y = y - 26
        local items = ns.options[name] and ns.options[name].items or {}
        for i, it in ipairs(items) do
            local wdg = widget(page, name, it)
            wdg:SetPoint("TOPLEFT", 14 + ((i - 1) % 2) * 300, y - math.floor((i - 1) / 2) * 23)
        end
        y = y - math.ceil(#items / 2) * 23 - 10
    end
    page:SetHeight(-y + 10)
    return page
end

local function selectTab(tab)
    current = tab
    for t, b in pairs(tabButtons) do
        local on = t == tab
        ns.SetTrim(b, on and T.gold[1] or T.trim[1], on and T.gold[2] or T.trim[2], on and T.gold[3] or T.trim[3], on and 1 or 0.45)
        b.text:SetTextColor(on and T.gold[1] or 1, on and T.gold[2] or 1, on and T.gold[3] or 1)
    end
    for _, p in pairs(pages) do p:Hide() end
    pages[tab] = pages[tab] or buildPage(tab)
    pages[tab]:Show()
    win.scroll:SetScrollChild(pages[tab])
    win.scroll:SetVerticalScroll(0)
    ns.db.optionsTab = tab
end

local function build()
    win = ns.Panel("Options", W, H, "OmniSuite - settings")
    win:ClearAllPoints()
    win:SetPoint("CENTER")
    win:SetFrameStrata("DIALOG")
    win:SetToplevel(true)
    tinsert(UISpecialFrames, "OmniSuiteOptions") -- Escape closes it (pop-up window, not a HUD panel)
    ns.Button(win, "x", 16, 16, function() win:Hide() end):SetPoint("TOPRIGHT", -3, -3)

    local tw = math.floor((W - 20 - (#TABS - 1) * 4) / #TABS)
    for i, tab in ipairs(TABS) do
        local b = ns.Button(win, tab, tw, 22, function() selectTab(tab) end)
        b:SetPoint("TOPLEFT", 10 + (i - 1) * (tw + 4), -24)
        ns.Font(b.text, T.titleFont, 12)
        b:SetScript("OnLeave", function(s)
            local on = current == tab
            ns.SetTrim(s, on and T.gold[1] or T.trim[1], on and T.gold[2] or T.trim[2], on and T.gold[3] or T.trim[3], on and 1 or 0.45)
            s.text:SetTextColor(on and T.gold[1] or 1, on and T.gold[2] or 1, on and T.gold[3] or 1)
        end)
        tabButtons[tab] = b
    end

    local sf = CreateFrame("ScrollFrame", nil, win)
    sf:SetPoint("TOPLEFT", 10, -54)
    sf:SetPoint("BOTTOMRIGHT", -18, 38)
    sf:EnableMouseWheel(true)
    sf:SetScript("OnMouseWheel", function(s, d)
        local max = s:GetVerticalScrollRange() or 0
        s:SetVerticalScroll(math.max(0, math.min(max, s:GetVerticalScroll() - d * 46)))
    end)
    win.scroll = sf
    -- slim scroll position indicator
    local track = win:CreateTexture(nil, "ARTWORK")
    track:SetPoint("TOPRIGHT", -8, -54) track:SetPoint("BOTTOMRIGHT", -8, 38) track:SetWidth(3)
    track:SetColorTexture(0, 0, 0, 0.5)
    local thumb = win:CreateTexture(nil, "OVERLAY")
    thumb:SetWidth(3)
    thumb:SetColorTexture(T.trim[1], T.trim[2], T.trim[3], 0.9)
    sf:SetScript("OnUpdate", function(s)
        local range = s:GetVerticalScrollRange() or 0
        local h = track:GetHeight() or 1
        if range <= 0 then thumb:Hide() return end
        local child = s:GetScrollChild()
        local th = math.max(20, h * h / math.max(h, (child and child:GetHeight() or h)))
        thumb:SetHeight(th)
        thumb:ClearAllPoints()
        thumb:SetPoint("TOPRIGHT", track, "TOPRIGHT", 0, -(h - th) * (s:GetVerticalScroll() / range))
        thumb:Show()
    end)

    win.note = ns.Text(win, "GameFontDisableSmall", "BOTTOMLEFT", 12, 14, "Click a module's bar to switch it on or off.  /omni help lists commands.")
    ns.Button(win, "Reload UI", 80, 20, function() ReloadUI() end):SetPoint("BOTTOMRIGHT", -10, 9)
    ns.Button(win, "Close", 60, 20, function() win:Hide() end):SetPoint("BOTTOMRIGHT", -96, 9)
    selectTab(ns.db.optionsTab or "General")
end

function ns.ToggleConfig(tab)
    if not win then
        build()
        win:Show()
    elseif tab then
        win:Show()
    else
        win:SetShown(not win:IsShown())
    end
    if tab and win:IsShown() then selectTab(tab) end
end

-- /omni config [tab]  opens a given tab (also handy for testing).
ns.Command("config", "/omni config [general|guide|combat|interface|economy|extras] - settings window", function(arg)
    arg = (arg or ""):lower()
    for _, t in ipairs(TABS) do
        if t:lower() == arg then ns.ToggleConfig(t) return end
    end
    ns.ToggleConfig()
end)

---------------------------------------------------------------------------
-- Minimap button: left click settings, right click Journey.
---------------------------------------------------------------------------
ns:On("PLAYER_LOGIN", function()
    if not Minimap then return end
    local b = CreateFrame("Button", "OmniSuiteMinimapButton", Minimap, "BackdropTemplate")
    b:SetSize(22, 22)
    ns.Skin(b, 1)
    b:SetFrameStrata("MEDIUM")
    b:SetFrameLevel((Minimap:GetFrameLevel() or 1) + 8)
    local icon = b:CreateTexture(nil, "ARTWORK")
    icon:SetPoint("TOPLEFT", 3, -3) icon:SetPoint("BOTTOMRIGHT", -3, 3)
    icon:SetTexture("Interface\\Icons\\INV_Misc_Book_09")
    icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
    b:SetPoint("BOTTOMLEFT", Minimap, "BOTTOMLEFT", 2, 2)
    b:RegisterForClicks("LeftButtonUp", "RightButtonUp")
    b:SetScript("OnClick", function(_, btn)
        if btn == "RightButton" then cmd("journey", "")() else ns.ToggleConfig() end
    end)
    b:SetScript("OnEnter", function(s)
        ns.SetTrim(s, T.gold[1], T.gold[2], T.gold[3], 1)
        GameTooltip:SetOwner(s, "ANCHOR_LEFT")
        GameTooltip:AddLine("OmniSuite", T.gold[1], T.gold[2], T.gold[3])
        GameTooltip:AddLine("Left click: settings", 1, 1, 1)
        GameTooltip:AddLine("Right click: Journey guide", 1, 1, 1)
        GameTooltip:Show()
    end)
    b:SetScript("OnLeave", function(s) ns.SetTrim(s, T.trim[1], T.trim[2], T.trim[3], 0.9) GameTooltip:Hide() end)
    b:SetShown(ns.db.minimap ~= false)
    ns.MinimapButton = b
end, "Minimap button")
