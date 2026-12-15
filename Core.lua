-- OmniSuite core: module registry, events, saved settings, shared widgets, slash command.
local ADDON, ns = ...
OmniSuite = ns

ns.modules, ns.order, ns.commands = {}, {}, {}
local handlers, reported = {}, {}
local frame = CreateFrame("Frame")
local WHITE = "Interface\\Buttons\\WHITE8x8"

function ns.Print(...) print("|cffd9b36cOmniSuite|r:", ...) end

-- Forever uses the Midnight "secret value" rules: some combat values can be shown
-- but not compared or calculated with. Always test before doing maths.
function ns.IsSecret(v)
    if issecretvalue == nil then return false end
    return issecretvalue(v) and true or false
end

-- pcall that returns nothing on failure: for C_* calls that may be missing or blocked on this client.
function ns.Call(f, ...)
    if type(f) ~= "function" then return end
    local r = { pcall(f, ...) }
    if r[1] then return unpack(r, 2) end
end

-- Secret values (combat) cannot be compared or turned into strings; treat them as absent.
function ns.Clean(v) if v == nil or ns.IsSecret(v) then return nil end return v end

-- Runs fn, and reports the first failure per tag in chat instead of breaking the addon.
function ns.Safe(tag, fn, ...)
    local ok, err = pcall(fn, ...)
    if not ok and not reported[tag] then
        reported[tag] = true
        ns.Print("|cffff5555error in " .. tag .. "|r: " .. tostring(err))
        -- Also keep it in the saved settings (written on /reload or logout) for later diagnosis.
        if OmniSuiteDB then
            OmniSuiteDB.errors = OmniSuiteDB.errors or {}
            local log = OmniSuiteDB.errors
            log[#log + 1] = date("%Y-%m-%d %H:%M:%S") .. "  " .. tag .. ": " .. tostring(err)
            while #log > 40 do table.remove(log, 1) end
        end
    end
    return ok, err
end

-- Returns fn wrapped in ns.Safe (for timers and hooks).
function ns.Wrap(tag, fn)
    return function(...) return ns.Safe(tag, fn, ...) end
end

-- Fills missing keys in a module's saved table.
function ns.Defaults(db, defaults)
    for k, v in pairs(defaults) do
        if db[k] == nil then db[k] = v end
    end
    return db
end

-- Settings-window registry. tab = "General", "Guide", "Combat", "Interface", "Economy" or "Extras".
-- items: { key=, label=, type="toggle"|"range"|"choice"|"button", default=, min=, max=, step=, values=,
--          apply=function(value) end (live change; without it the window says "reload to apply"),
--          run=function() end (buttons) }
ns.options = {}
function ns.Options(name, tab, items)
    ns.options[name] = { tab = tab, items = items or {} }
end

-- The saved table of a module, created on demand (also for modules that are switched off).
function ns.ModuleDB(name)
    ns.db[name] = ns.db[name] or {}
    return ns.db[name]
end

-- Event registration. Unknown events (API differences between builds) are ignored.
function ns:On(event, fn, tag)
    if not handlers[event] then
        handlers[event] = {}
        pcall(frame.RegisterEvent, frame, event)
    end
    table.insert(handlers[event], { fn = fn, tag = tag or event })
end

frame:SetScript("OnEvent", function(_, event, ...)
    local list = handlers[event]
    if not list then return end
    for i = 1, #list do ns.Safe(list[i].tag, list[i].fn, ...) end
end)

function ns:Module(name, title, desc, enable)
    ns.modules[name] = { name = name, title = title, desc = desc, enable = enable }
    table.insert(ns.order, name)
end

---------------------------------------------------------------------------
-- Formatting helpers
---------------------------------------------------------------------------
function ns.Money(c)
    c = math.floor((c or 0) + 0.5)
    local g, s, k = math.floor(c / 10000), math.floor(c / 100) % 100, c % 100
    local t = ""
    if g > 0 then t = t .. ("|cffffd700%d|rg "):format(g) end
    if g > 0 or s > 0 then t = t .. ("|cffc7c7cf%d|rs "):format(s) end
    return t .. ("|cffeda55f%d|rc"):format(k)
end

function ns.Short(n)
    n = n or 0
    if n >= 1e6 then return ("%.2fm"):format(n / 1e6) end
    if n >= 1e3 then return ("%.1fk"):format(n / 1e3) end
    return ("%d"):format(math.floor(n + 0.5))
end

function ns.Duration(sec)
    if not sec or sec < 0 or sec ~= sec or sec == math.huge then return "--" end
    sec = math.floor(sec)
    if sec >= 3600 then return ("%dh %02dm"):format(math.floor(sec / 3600), math.floor((sec % 3600) / 60)) end
    return ("%d:%02d"):format(math.floor(sec / 60), sec % 60)
end

---------------------------------------------------------------------------
-- Shared widgets (one flat dark style for every window)
---------------------------------------------------------------------------
-- Theme: dark charcoal panels, a thin bronze inner line and gold medieval lettering.
local T = {
    bg = { 0.055, 0.050, 0.045 }, bgAlpha = 0.92,
    edge = { 0, 0, 0 },                 -- outer hairline
    trim = { 0.55, 0.43, 0.24 },        -- bronze inner line
    gold = { 1.00, 0.82, 0.45 },        -- highlights and titles
    button = { 0.13, 0.115, 0.10 },
    bar = "Interface\\Buttons\\WHITE8x8",
    titleFont = "Fonts\\MORPHEUS.TTF",
}
ns.Theme = T

-- Set a font, falling back to the game font if the file is missing.
function ns.Font(fs, file, size, flags)
    if not (fs and fs.SetFont) then return end
    if not (file and pcall(fs.SetFont, fs, file, size, flags or "") and fs:GetFont()) then
        pcall(fs.SetFont, fs, STANDARD_TEXT_FONT or "Fonts\\FRIZQT__.TTF", size, flags or "")
    end
end

local function skin(f, a)
    if not f.SetBackdrop then Mixin(f, BackdropTemplateMixin) end
    f:SetBackdrop({ bgFile = WHITE, edgeFile = WHITE, edgeSize = 1 })
    f:SetBackdropColor(T.bg[1], T.bg[2], T.bg[3], a or T.bgAlpha)
    f:SetBackdropBorderColor(T.edge[1], T.edge[2], T.edge[3], 1)
    if not f.omniTrim then
        -- 1px bronze line inset by one pixel, drawn as four textures.
        local t = {}
        for i = 1, 4 do
            t[i] = f:CreateTexture(nil, "BORDER")
            t[i]:SetColorTexture(T.trim[1], T.trim[2], T.trim[3], 0.9)
        end
        t[1]:SetPoint("TOPLEFT", 1, -1) t[1]:SetPoint("TOPRIGHT", -1, -1) t[1]:SetHeight(1)
        t[2]:SetPoint("BOTTOMLEFT", 1, 1) t[2]:SetPoint("BOTTOMRIGHT", -1, 1) t[2]:SetHeight(1)
        t[3]:SetPoint("TOPLEFT", 1, -1) t[3]:SetPoint("BOTTOMLEFT", 1, 1) t[3]:SetWidth(1)
        t[4]:SetPoint("TOPRIGHT", -1, -1) t[4]:SetPoint("BOTTOMRIGHT", -1, 1) t[4]:SetWidth(1)
        f.omniTrim = t
    end
end
ns.Skin = skin
function ns.SetTrim(f, r, g, b, a)
    for _, t in ipairs(f.omniTrim or {}) do t:SetColorTexture(r, g, b, a or 0.9) end
end

function ns.Text(parent, font, point, x, y, text)
    local fs = parent:CreateFontString(nil, "OVERLAY", font or "GameFontHighlightSmall")
    if point then fs:SetPoint(point, x or 0, y or 0) end
    if text then fs:SetText(text) end
    return fs
end

-- Movable window that remembers its position. Returns frame, wasPlacedFromSavedPosition.
function ns.Panel(name, w, h, title)
    local f = CreateFrame("Frame", "OmniSuite" .. name, UIParent, "BackdropTemplate")
    f:SetSize(w, h)
    skin(f)
    f:SetMovable(true)
    f:EnableMouse(true)
    f:SetClampedToScreen(true)
    f:RegisterForDrag("LeftButton")
    f:SetScript("OnDragStart", function(s) if not ns.db.locked then s:StartMoving() end end)
    f:SetScript("OnDragStop", function(s)
        s:StopMovingOrSizing()
        local p, _, rp, x, y = s:GetPoint(1)
        ns.db.pos[name] = { p, rp, x, y }
    end)
    local pos = ns.db.pos[name]
    if pos then f:SetPoint(pos[1], UIParent, pos[2], pos[3], pos[4]) end
    if title then
        f.title = ns.Text(f, "GameFontNormalSmall", "TOPLEFT", 7, -5, title)
        ns.Font(f.title, T.titleFont, 12)
        f.title:SetTextColor(T.gold[1], T.gold[2], T.gold[3])
        -- faint header band under the title
        local band = f:CreateTexture(nil, "ARTWORK")
        band:SetPoint("TOPLEFT", 2, -2) band:SetPoint("TOPRIGHT", -2, -2) band:SetHeight(17)
        band:SetColorTexture(1, 1, 1, 1)
        if band.SetGradient and CreateColor then
            pcall(band.SetGradient, band, "VERTICAL", CreateColor(0, 0, 0, 0), CreateColor(T.trim[1], T.trim[2], T.trim[3], 0.18))
        else
            band:SetColorTexture(T.trim[1], T.trim[2], T.trim[3], 0.08)
        end
        f.band = band
    end
    return f, pos ~= nil
end

function ns.Button(parent, text, w, h, onClick)
    local b = CreateFrame("Button", nil, parent, "BackdropTemplate")
    b:SetSize(w, h)
    skin(b, 1)
    b:SetBackdropColor(T.button[1], T.button[2], T.button[3], 1)
    ns.SetTrim(b, T.trim[1], T.trim[2], T.trim[3], 0.45)
    b.text = ns.Text(b, "GameFontHighlightSmall", "CENTER", 0, 0, text)
    b:SetScript("OnEnter", function(s)
        ns.SetTrim(s, T.gold[1], T.gold[2], T.gold[3], 1)
        s.text:SetTextColor(T.gold[1], T.gold[2], T.gold[3])
    end)
    b:SetScript("OnLeave", function(s)
        ns.SetTrim(s, T.trim[1], T.trim[2], T.trim[3], 0.45)
        s.text:SetTextColor(1, 1, 1)
    end)
    if onClick then b:SetScript("OnClick", function(s, btn) ns.Safe("button " .. tostring(text), onClick, s, btn) end) end
    return b
end

function ns.Bar(parent, w, h)
    local b = CreateFrame("StatusBar", nil, parent)
    b:SetSize(w, h)
    b:SetStatusBarTexture(T.bar)
    b:SetStatusBarColor(T.gold[1] * 0.8, T.gold[2] * 0.7, T.gold[3] * 0.5)
    b:SetMinMaxValues(0, 1)
    b:SetValue(0)
    b.bg = b:CreateTexture(nil, "BACKGROUND")
    b.bg:SetAllPoints()
    b.bg:SetColorTexture(0, 0, 0, 0.55)
    b.left = ns.Text(b, "GameFontHighlightSmall", "LEFT", 3, 0)
    b.right = ns.Text(b, "GameFontHighlightSmall", "RIGHT", -3, 0)
    b.left:SetPoint("RIGHT", b.right, "LEFT", -4, 0)
    b.left:SetJustifyH("LEFT")
    b.left:SetWordWrap(false)
    return b
end

---------------------------------------------------------------------------
-- Item helpers (Forever has only the C_Item versions; old globals are kept as fallbacks)
---------------------------------------------------------------------------
local CI = C_Item or {}
function ns.ItemInfo(item)
    local f = CI.GetItemInfo or GetItemInfo
    if f and item then return f(item) end
end
function ns.ItemCount(item, bank)
    local f = CI.GetItemCount or GetItemCount
    if f and item then return f(item, bank) or 0 end
    return 0
end
function ns.ItemLevel(link)
    local f = CI.GetDetailedItemLevelInfo or GetDetailedItemLevelInfo
    if f and link then
        local ok, lvl = pcall(f, link)
        if ok and type(lvl) == "number" then return lvl end
    end
end
function ns.ItemID(link)
    if type(link) == "number" then return link end
    if type(link) ~= "string" or ns.IsSecret(link) then return nil end
    return tonumber(link:match("item:(%d+)"))
end
-- Bag IDs of the backpack and the four bags.
ns.BAGS = { 0, 1, 2, 3, 4 }
function ns.FreeSlots()
    local get = C_Container and C_Container.GetContainerNumFreeSlots or GetContainerNumFreeSlots
    if not get then return nil end
    local free = 0
    for _, bag in ipairs(ns.BAGS) do free = free + (get(bag) or 0) end
    return free
end
function ns.ClassColor(class)
    local c = class and ((C_ClassColor and C_ClassColor.GetClassColor and C_ClassColor.GetClassColor(class))
        or (RAID_CLASS_COLORS and RAID_CLASS_COLORS[class]))
    if c then return c.r, c.g, c.b end
    return 1, 1, 1
end
function ns.Hex(r, g, b)
    return ("|cff%02x%02x%02x"):format(math.floor(r * 255), math.floor(g * 255), math.floor(b * 255))
end

-- Zone name (or numeric map ID) -> map ID. Built once from the map DAG and shared by all map modules.
local zoneIDs
function ns.ZoneID(name)
    if type(name) == "number" then return name end
    if type(name) ~= "string" then return nil end
    local n = tonumber(name)
    if n then return n end
    if not zoneIDs then
        zoneIDs = {}
        local ok = pcall(function()
            for _, root in ipairs({ 947, 946, 1414, 1415, 12, 13 }) do
                for _, m in ipairs(C_Map.GetMapChildrenInfo(root, nil, true) or {}) do
                    if m.name and not zoneIDs[m.name] then zoneIDs[m.name] = m.mapID end
                end
            end
        end)
        if not ok or not next(zoneIDs) then
            -- Forever may use different map roots, so scan map IDs directly.
            pcall(function()
                for id = 1, 2500 do
                    local m = C_Map.GetMapInfo(id)
                    if m and m.name and not zoneIDs[m.name] then zoneIDs[m.name] = id end
                end
            end)
        end
    end
    return zoneIDs[name]
end

-- Fallback waypoint (the game's own map pin). The Waypoints module replaces this.
function ns.SetWaypoint(mapID, x, y, title)
    local ok = pcall(function()
        C_Map.SetUserWaypoint(UiMapPoint.CreateFromCoordinates(mapID, x, y))
        C_SuperTrack.SetSuperTrackedUserWaypoint(true)
    end)
    if not ok then ns.Print("could not place a map pin here.") end
end

local sendChat = C_ChatInfo and C_ChatInfo.SendChatMessage or SendChatMessage
function ns.Say(text, channel)
    if not sendChat or not pcall(sendChat, text, channel) then ns.Print(text) end
end

---------------------------------------------------------------------------
-- Settings window: built in Options.lua (tabbed). This fallback only runs if that file failed.
---------------------------------------------------------------------------
function ns.ToggleConfig()
    ns.Print("settings window is unavailable (Options.lua did not load).")
    for _, line in ipairs(ns.help) do ns.Print(line) end
end

---------------------------------------------------------------------------
-- Slash command
---------------------------------------------------------------------------
ns.help = { "/omni - settings window" }
function ns.Command(name, usage, fn)
    ns.commands[name] = fn
    table.insert(ns.help, usage)
end

SLASH_OMNISUITE1, SLASH_OMNISUITE2 = "/omni", "/omnisuite"
SlashCmdList.OMNISUITE = function(msg)
    local cmd, rest = (msg or ""):match("^%s*(%S*)%s*(.-)%s*$")
    cmd = cmd:lower()
    if cmd == "" then
        ns.ToggleConfig()
    elseif ns.commands[cmd] then
        ns.Safe("/omni " .. cmd, ns.commands[cmd], rest)
    else
        for _, line in ipairs(ns.help) do ns.Print(line) end
    end
end

---------------------------------------------------------------------------
-- Startup
---------------------------------------------------------------------------
ns:On("ADDON_LOADED", function(name)
    if name ~= ADDON then return end
    OmniSuiteDB = OmniSuiteDB or {}
    ns.db = OmniSuiteDB
    ns.db.enabled = ns.db.enabled or {}
    ns.db.pos = ns.db.pos or {}
end)

-- "Interface action failed because of an AddOn": record which protected function was blocked.
local function blocked(kind)
    return function(addon, fn)
        if addon ~= ADDON then return end
        local text = kind .. ": " .. tostring(fn) .. (InCombatLockdown() and " (in combat)" or "")
        ns.Safe("blocked " .. tostring(fn), error, text, 0)
    end
end
ns:On("ADDON_ACTION_BLOCKED", blocked("action blocked"), "blocked")
ns:On("ADDON_ACTION_FORBIDDEN", blocked("action forbidden"), "blocked")

ns:On("PLAYER_LOGIN", function()
    for _, name in ipairs(ns.order) do
        if ns.db.enabled[name] ~= false then
            local db = ns.ModuleDB(name)
            local opt = ns.options[name]
            for _, it in ipairs(opt and opt.items or {}) do
                if it.key and it.default ~= nil and db[it.key] == nil then db[it.key] = it.default end
            end
            ns.Safe(name, ns.modules[name].enable, db)
        end
    end
    ns.Print("loaded. Type |cffffff00/omni|r for settings.")
end)
