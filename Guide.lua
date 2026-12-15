-- Guide: step-by-step leveling guide window with arrow, auto-advance, smart sync and Wowhead links.
-- OmniSuite's own engine and guide format (step blocks, .goto, .accept, .turnin, .complete, ...).
-- Guides are registered with OmniSuite.RegisterGuide(text). See SmartGuide.lua for the automatic route.
local _, ns = ...

ns.rawGuides = ns.rawGuides or {}
function ns.RegisterGuide(text)
    if type(text) == "string" then ns.rawGuides[#ns.rawGuides + 1] = text end
end

ns:Module("Guide", "Leveling guide", "step-by-step route with arrow, auto-advance, Wowhead links", function(db)
    local floor, sqrt = math.floor, math.sqrt
    local QL = C_QuestLog
    local WOWHEAD = "https://www.wowhead.com/forever/"
    if db.auto == nil then db.auto = true end
    db.chars = db.chars or {}
    local charKey = (UnitName("player") or "?") .. "-" .. (GetRealmName and GetRealmName() or "")
    db.chars[charKey] = db.chars[charKey] or { done = {} }
    local cdb = db.chars[charKey]
    cdb.done = cdb.done or {}

    ---------------------------------------------------------------------
    -- Player facts and the "<< Class/Race !Other 12" filter language
    ---------------------------------------------------------------------
    local _, classFile = UnitClass("player")
    local _, raceFile = UnitRace("player")
    local faction = UnitFactionGroup("player")
    classFile = (classFile or ""):upper()
    local hardcore = C_GameRules and C_GameRules.IsHardcoreActive and C_GameRules.IsHardcoreActive() or false

    local function tokenTrue(tok)
        if tok == "TRUE" then return true end
        if tok == "FALSE" then return false end
        local level = tonumber(tok)
        if level then return (UnitLevel("player") or 1) >= level end
        if tok == "Undead" then tok = "Scourge" end
        local up = tok:upper()
        if up == "DK" then up = "DEATHKNIGHT" end
        return up == classFile or tok == raceFile or tok == faction or up == "FOREVER"
    end
    local function applies(filter)
        if not filter or filter == "" then return true end
        -- brackets first, innermost outwards
        local guard = 0
        while filter:find("%(") and guard < 20 do
            guard = guard + 1
            filter = filter:gsub("(!?)%(%s*([^()]-)%s*%)", function(neg, inner)
                return (applies(inner) ~= (neg == "!")) and "TRUE" or "FALSE"
            end)
        end
        for alt in filter:gmatch("[^/]+") do -- "/" means OR
            local ok = true
            for tok in alt:gmatch("!?[%w]+") do -- several words mean AND
                local neg = tok:sub(1, 1) == "!"
                if neg then tok = tok:sub(2) end
                if tokenTrue(tok) == neg then ok = false break end
            end
            if ok then return true end
        end
        return false
    end

    ---------------------------------------------------------------------
    -- Guide list (headers only; steps are parsed when a guide is opened)
    ---------------------------------------------------------------------
    local GAMES = { "classic", "tbc", "wotlk", "cata", "mop", "df", "retail", "forever" }
    local guides, byKey = {}, {}
    local function readHeader(text)
        local g, enabled = { text = text }, true
        for line in text:gmatch("[^\r\n]+") do
            line = line:gsub("^%s+", ""):gsub("%s+$", "")
            if line:sub(1, 4) == "step" then break end
            if line:sub(1, 2) ~= "--" then
                local code, filter = line:match("^(.-)%s*<<%s*(.+)$")
                if filter then
                    if code == "" then
                        if not applies(filter) then enabled = false end
                        line = ""
                    elseif applies(filter) then
                        line = code
                    else
                        line = ""
                    end
                end
                local tag, value = line:match("^#(%S+)%s*(.*)$")
                if tag and g[tag] == nil then g[tag] = value ~= "" and value or true end
            end
        end
        if not enabled or type(g.name) ~= "string" or type(g.group) ~= "string" then return end
        local tagged
        for _, game in ipairs(GAMES) do tagged = tagged or g[game] end
        if tagged and not (g.forever or g.classic) then return end
        g.key = g.group .. "||" .. g.name
        g.title = type(g.displayname) == "string" and g.displayname or g.name
        return g
    end
    for _, text in ipairs(ns.rawGuides) do
        local ok, g = pcall(readHeader, text)
        if ok and g and not byKey[g.key] then
            guides[#guides + 1] = g
            byKey[g.key] = g
        end
    end
    -- No hand-written guides installed: the automatic route (SmartGuide.lua) takes over /omni guide.
    if #guides == 0 then return end

    ---------------------------------------------------------------------
    -- Step parser
    ---------------------------------------------------------------------
    local COLORS = { FRIENDLY = "ff55ff55", ENEMY = "ffff5555", WARN = "ffffa040", LOOT = "ff40c0ff",
        PICK = "ffc080ff", BUY = "ffffe060", TEXT = "ffffffff" }
    local function pretty(text)
        if not text then return nil end
        text = text:gsub("|cOS_(%u+)_", function(k) return "|c" .. (COLORS[k] or "ffffffff") end)
        return text:gsub("\\n", "\n")
    end
    local function firstID(arg)
        return arg and tonumber((tostring(arg):match("%-?(%d+)"))) or nil
    end

    local zoneIDs
    local function zoneID(name)
        local n = tonumber(name)
        if n then return n end
        if not zoneIDs then
            zoneIDs = {}
            pcall(function()
                for _, m in ipairs(C_Map.GetMapChildrenInfo(947, nil, true) or {}) do
                    if m.name and not zoneIDs[m.name] then zoneIDs[m.name] = m.mapID end
                end
            end)
        end
        return zoneIDs[name]
    end

    local OBJECTIVE = { accept = true, turnin = true, complete = true, xp = true, collect = true, train = true,
        zone = true, subzone = true }
    local MANUAL = { fp = "Get the flight path", fly = "Fly", hs = "Use your Hearthstone", home = "Set your Hearthstone",
        vendor = "Visit the vendor", trainer = "Visit your trainer", stable = "Visit the stable master",
        destroy = "Destroy the item", bankdeposit = "Deposit at the bank", bankwithdraw = "Withdraw from the bank",
        abandon = "Abandon the quest", skill = "Train the skill", equip = "Equip the item", cast = "Cast the spell",
        usespell = "Cast the spell", deathskip = "Die and resurrect at the spirit healer", money = "Have enough money" }
    local CONDITION = { isOnQuest = true, isNotOnQuest = true, isQuestComplete = true, isQuestNotComplete = true,
        isQuestTurnedIn = true, isQuestAvailable = true, maxlevel = true, itemcount = true, zoneskip = true,
        subzoneskip = true, dungeon = true }

    local function parseSteps(guide)
        local steps, labels = {}, {}
        local step, skipping, started, lastZone
        local pendingGotos = {}
        local function closeStep()
            if not step then return end
            for _, g in ipairs(pendingGotos) do g.owner = step.lastObjective end
            pendingGotos = {}
        end
        for line in guide.text:gmatch("[^\r\n]+") do
            line = line:gsub("^%s+", ""):gsub("%s+$", ""):gsub("%s+%-%-[^|]*$", "")
            if line:sub(1, 4) == "step" then
                closeStep()
                started = true
                local filter = line:match("<<%s*(.+)")
                skipping = filter and not applies(filter)
                if not skipping then
                    step = { index = #steps + 1, els = {}, gotos = {}, conds = {}, targets = {} }
                    steps[step.index] = step
                else
                    step = nil
                end
            elseif started and step and not skipping and line ~= "" and line:sub(1, 2) ~= "--" then
                local filter
                line = line:gsub("%s*<<%s*(.+)$", function(f) filter = f return "" end)
                if applies(filter) then
                    local tag, value = line:match("^#(%S+)%s*(.*)$")
                    if tag then
                        if step[tag] == nil then step[tag] = value ~= "" and value or true end
                        if tag == "label" and value ~= "" then labels[value] = step.index end
                    else
                        local text
                        line = line:gsub("%s*>>%s*(.*)$", function(t) if t ~= "" then text = t end return "" end)
                        local cmd, args = line:match("^%.(%S+)%s*(.*)$")
                        if cmd then
                            local a = {}
                            for part in args:gsub("%s*,%s*", ","):gmatch("[^,]+") do a[#a + 1] = part end
                            if cmd == "goto" or cmd == "waypoint" then
                                local zone, x, y = a[1], tonumber(a[2]), tonumber(a[3])
                                if zone and not x and tonumber(zone) and lastZone then -- ".goto x,y" reuses the zone
                                    zone, x, y, a[4], a[5] = lastZone, tonumber(a[1]), tonumber(a[2]), a[3], a[4]
                                end
                                if zone and x and y then
                                    lastZone = zone
                                    local g = { radius = tonumber(a[4]), pass = a[5] ~= nil }
                                    local map, continent = zone:match("^(%d+)/(%d+)$")
                                    if map then -- world coordinates: "map/continent, west, north"
                                        g.map, g.c, g.wy, g.wx = tonumber(map), tonumber(continent), x, y
                                    else
                                        g.zone, g.x, g.y = zone, x / 100, y / 100
                                    end
                                    step.gotos[#step.gotos + 1] = g
                                    pendingGotos[#pendingGotos + 1] = g
                                end
                                if text then step.els[#step.els + 1] = { kind = "note", text = pretty(text) } end
                            elseif CONDITION[cmd] then
                                step.conds[#step.conds + 1] = { cmd = cmd, a = a }
                            elseif cmd == "target" or cmd == "mob" or cmd == "unitscan" then
                                local name = args:gsub("^%+", "")
                                if name ~= "" then step.targets[#step.targets + 1] = name end
                            elseif cmd == "xp" and a[2] then -- ".xp <12,1": only a skip rule
                                step.conds[#step.conds + 1] = { cmd = "xpskip", a = a }
                            elseif OBJECTIVE[cmd] or MANUAL[cmd] then
                                local el = { kind = cmd, a = a, id = firstID(a[1]), text = pretty(text), manual = MANUAL[cmd] ~= nil }
                                if cmd == "complete" then el.obj = tonumber(a[2]) end
                                if cmd == "collect" then el.count = tonumber(a[2]) or 1 end
                                step.els[#step.els + 1] = el
                                step.lastObjective = el
                                for _, g in ipairs(pendingGotos) do g.owner = el end
                                pendingGotos = {}
                            elseif text then
                                step.els[#step.els + 1] = { kind = "note", text = pretty(text) }
                            end
                        elseif line:sub(1, 1) == "+" then
                            local el = { kind = "manual", manual = true, text = pretty(line:sub(2)) }
                            step.els[#step.els + 1] = el
                            step.lastObjective = el
                            for _, g in ipairs(pendingGotos) do g.owner = el end
                            pendingGotos = {}
                        elseif line:sub(1, 1) == "*" then
                            step.els[#step.els + 1] = { kind = "note", text = pretty(line:sub(2)) }
                        elseif text then
                            step.els[#step.els + 1] = { kind = "note", text = pretty(text) }
                        end
                    end
                end
            end
        end
        closeStep()
        guide.steps, guide.labels = steps, labels
    end

    ---------------------------------------------------------------------
    -- Game state checks
    ---------------------------------------------------------------------
    local turnedIn = {} -- quests handed in this session (the server flag can lag a moment)
    local function questDone(id)
        return id and (turnedIn[id] or (QL.IsQuestFlaggedCompleted and QL.IsQuestFlaggedCompleted(id))) or false
    end
    local function onQuest(id) return id and QL.IsOnQuest and QL.IsOnQuest(id) or false end
    local function questReady(id)
        if not onQuest(id) then return false end
        if QL.IsComplete and QL.IsComplete(id) then return true end
        local objs = QL.GetQuestObjectives and QL.GetQuestObjectives(id)
        if not objs or #objs == 0 then return true end
        for _, o in ipairs(objs) do if not o.finished then return false end end
        return true
    end
    local getItemCount = C_Item and C_Item.GetItemCount or GetItemCount
    local function itemCount(id) return id and getItemCount and getItemCount(id) or 0 end
    local function spellKnown(id)
        if not id then return false end
        if C_SpellBook and C_SpellBook.IsSpellKnown then return C_SpellBook.IsSpellKnown(id) end
        if IsPlayerSpell then return IsPlayerSpell(id) end
        return IsSpellKnown and IsSpellKnown(id) or false
    end
    local function inZone(name, sub)
        local id = tonumber(name)
        if id then return C_Map.GetBestMapForUnit("player") == id end
        if sub then return GetSubZoneText() == name or GetMinimapZoneText() == name end
        return GetRealZoneText() == name or GetZoneText() == name
    end
    local function levelReached(a1)
        local op, lvl, extra = tostring(a1):gsub(" ", ""):match("^(<?)(%d+)([%+%.%-]?%d*)")
        lvl = tonumber(lvl)
        if not lvl then return true, false end
        local level, xp, max = UnitLevel("player") or 1, UnitXP("player"), UnitXPMax("player")
        if ns.IsSecret(xp) or ns.IsSecret(max) then xp, max = 0, 1 end
        local need = 0
        local n = tonumber(extra)
        if extra:sub(1, 1) == "+" then need = n or 0
        elseif extra:sub(1, 1) == "." then need = (tonumber("0" .. extra) or 0) * (max or 1)
        elseif extra:sub(1, 1) == "-" then lvl, need = lvl - 1, (max or 0) + (n or 0) end
        local reached = level > lvl or (level == lvl and (xp or 0) >= need)
        return reached, op == "<"
    end

    local function elementDone(step, el, marks)
        if el.kind == "note" then return true end
        if marks and marks[el] then return true end
        local k = el.kind
        if k == "accept" then return onQuest(el.id) or questDone(el.id) end
        if k == "turnin" then return questDone(el.id) end
        if k == "complete" then
            if questDone(el.id) then return true end
            if not onQuest(el.id) then return false end
            if el.obj then
                local objs = QL.GetQuestObjectives(el.id)
                local o = objs and objs[el.obj]
                if o then return o.finished and true or false end
            end
            return questReady(el.id)
        end
        if k == "xp" then return (levelReached(el.a[1])) end
        if k == "collect" then return itemCount(el.id) >= el.count end
        if k == "train" then return spellKnown(el.id) end
        if k == "zone" then return inZone(el.a[1]) end
        if k == "subzone" then return inZone(el.a[1], true) end
        return false
    end

    -- true when the step does not apply to this character right now
    local function stepSkipped(step)
        if step.som or step.ssf or step.dungeon then return true end
        if step.season and not tostring(step.season):find("0") then return true end
        if (step.hardcore or step.hardcoreserver) and not hardcore then return true end
        if (step.softcore or step.softcoreserver) and hardcore then return true end
        if type(step.xprate) == "string" then
            local op, lo, hi = step.xprate:match("^([<>]?)%s*(%d+%.?%d*)%-?(%d*%.?%d*)")
            lo, hi = tonumber(lo), tonumber(hi)
            if lo then
                if op == ">" and not (1 > lo) then return true end
                if op == "<" and not (1 < lo) then return true end
                if op == "" and (1 < lo or (hi and 1 > hi)) then return true end
            end
        end
        for _, c in ipairs(step.conds) do
            local cmd, a = c.cmd, c.a
            if cmd == "dungeon" then
                if not tostring(a[1]):find("^!") then return true end -- dungeon detours are off
            elseif cmd == "maxlevel" then
                if (UnitLevel("player") or 1) > (tonumber(a[1]) or 999) then return true end
            elseif cmd == "xpskip" then
                local reached, reverse = levelReached(a[1])
                if reverse then if not reached then return true end elseif reached then return true end
            elseif cmd == "itemcount" then
                local want = tostring(a[2] or "1")
                local have = itemCount(firstID(a[1]))
                local less = want:match("^<(%d+)")
                if less then if have >= tonumber(less) then return true end
                elseif have < (tonumber(want) or 1) then return true end
            elseif cmd == "zoneskip" or cmd == "subzoneskip" then
                local here = inZone(a[1], cmd == "subzoneskip")
                if a[2] then here = not here end
                if here then return true end
            else
                local any, all = false, true
                for _, raw in ipairs(a) do
                    local id = firstID(raw)
                    local v
                    if cmd == "isOnQuest" then v = onQuest(id)
                    elseif cmd == "isNotOnQuest" then v = not onQuest(id)
                    elseif cmd == "isQuestComplete" then v = questReady(id)
                    elseif cmd == "isQuestNotComplete" then v = not questReady(id)
                    elseif cmd == "isQuestTurnedIn" then v = questDone(id)
                    elseif cmd == "isQuestAvailable" then v = not onQuest(id) and not questDone(id) end
                    any, all = any or v, all and v
                end
                if cmd == "isNotOnQuest" or cmd == "isQuestNotComplete" or cmd == "isQuestAvailable" then
                    if not all then return true end
                elseif not any then
                    return true
                end
            end
        end
        return false
    end

    ---------------------------------------------------------------------
    -- Current guide state
    ---------------------------------------------------------------------
    local guide, current, marks = nil, 1, {}
    local paint, pickNext -- defined below

    local function playerWorld()
        local map = C_Map.GetBestMapForUnit("player")
        local pos = map and C_Map.GetPlayerMapPosition(map, "player")
        if not pos then return end
        local c, w = C_Map.GetWorldPosFromMapPos(map, pos)
        if w then return c, w.x, w.y end
    end
    local function gotoWorld(g)
        if g.wx then return g.c, g.wx, g.wy end
        g.map = g.map or zoneID(g.zone)
        if not g.map then return end
        local c, w = C_Map.GetWorldPosFromMapPos(g.map, CreateVector2D(g.x, g.y))
        if w then g.c, g.wx, g.wy = c, w.x, w.y return c, w.x, w.y end
    end
    local function distanceTo(g)
        local ok, d = pcall(function()
            local pc, px, py = playerWorld()
            local gc, gx, gy = gotoWorld(g)
            if not pc or not gc or pc ~= gc then return nil end
            return sqrt((gx - px) ^ 2 + (gy - py) ^ 2)
        end)
        return ok and d or nil
    end

    local function hasObjectives(step)
        for _, el in ipairs(step.els) do if el.kind ~= "note" then return true end end
        return false
    end
    local function stepDone(step)
        local saved = cdb.done[guide.key]
        if saved and saved[step.index] then return true end
        if stepSkipped(step) then return true end
        if #step.els == 0 and #step.gotos == 0 then return true end
        if not hasObjectives(step) then return false end
        local m = marks[step.index]
        for _, el in ipairs(step.els) do
            if not elementDone(step, el, m) then return false end
        end
        return true
    end
    local function isSide(step) return step.completewith or step.sticky end
    local function sideTarget(step)
        local cw = step.completewith
        if type(cw) == "string" and cw ~= "next" and guide.labels[cw] then return guide.labels[cw] end
        for i = step.index + 1, #guide.steps do
            if not isSide(guide.steps[i]) then return i end
        end
        return #guide.steps
    end

    local function markDone(index)
        cdb.done[guide.key] = cdb.done[guide.key] or {}
        cdb.done[guide.key][index] = true
    end

    -- Next unreached waypoint of a step.
    local function activeGoto(step)
        local m = marks[step.index]
        for _, g in ipairs(step.gotos) do
            local ownerDone = g.owner and elementDone(step, g.owner, m)
            if not g.reached and not ownerDone then return g end
        end
    end

    local lastWay
    local function updateArrow()
        local step = guide and guide.steps[current]
        local g = step and activeGoto(step)
        if not g then return end
        if lastWay == g then return end
        lastWay = g
        local title = "Step " .. current
        for _, el in ipairs(step.els) do
            if el.text then title = el.text:gsub("|T.-|t", ""):gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", "") break end
        end
        pcall(function()
            local c, wx, wy = gotoWorld(g)
            if c and ns.SetWorldWaypoint then
                ns.SetWorldWaypoint(c, wx, wy, title, g.map)
            elseif g.map and g.x then
                ns.SetWaypoint(g.map, g.x, g.y, title)
            end
        end)
    end

    local function advance()
        if not guide then return end
        local n, moved = #guide.steps, false
        while current <= n do
            local step = guide.steps[current]
            local side = isSide(step)
            if side or stepDone(step) then
                if not side then markDone(current) end -- remember, so hand-ticked steps survive a reload
                current = current + 1
                moved = true
            else
                break
            end
        end
        if moved then lastWay = nil end
        if current > n then pickNext() return end
        updateArrow()
        paint()
    end

    -- Proximity: tick off pass-through waypoints and finish travel-only steps.
    local function proximity()
        if not guide then return end
        local step = guide.steps[current]
        if not step then return end
        local g = activeGoto(step)
        if not g then return end
        local d = distanceTo(g)
        if not d then return end
        local last = step.gotos[#step.gotos] == g
        if g.radius and g.radius > 0 and d <= g.radius and not (last and hasObjectives(step)) then
            g.reached = true
            lastWay = nil
            if last then markDone(step.index) end
            advance()
        elseif last and not hasObjectives(step) and d <= (g.radius and g.radius > 0 and g.radius or 12) then
            markDone(step.index)
            advance()
        end
    end

    -- Smart sync: jump past everything before the last step whose quest work is already done.
    local function sync()
        if not guide then return end
        local furthest = 0
        for i, step in ipairs(guide.steps) do
            if not stepSkipped(step) then
                for _, el in ipairs(step.els) do
                    if (el.kind == "accept" or el.kind == "turnin") and elementDone(step, el) then furthest = i end
                end
            end
        end
        for i = 1, furthest do
            local step = guide.steps[i]
            local pending
            for _, el in ipairs(step.els) do
                if (el.kind == "accept" or el.kind == "turnin" or el.kind == "complete") and not elementDone(step, el) then
                    pending = true
                end
            end
            if not pending then markDone(i) end
        end
    end

    local function load(g, keepProgress)
        if not g then return end
        if not g.steps then
            local ok, err = pcall(parseSteps, g)
            if not ok then ns.Print("could not read guide " .. g.title .. ": " .. tostring(err)) return end
        end
        guide, current, marks, lastWay = g, 1, {}, nil
        cdb.guide = g.key
        for _, step in ipairs(g.steps) do
            for _, w in ipairs(step.gotos) do w.reached = nil end
        end
        if not keepProgress and not cdb.done[g.key] then pcall(sync) end
        advance()
        if guide == g then paint() end
    end

    function pickNext()
        local finished = guide
        local nextName = type(finished.next) == "string" and finished.next or nil
        if nextName then
            for name in nextName:gmatch("[^;]+") do
                name = name:gsub("^%s+", ""):gsub("%s+$", "")
                local g = byKey[finished.group .. "||" .. name]
                if g then
                    ns.Print("guide finished. Next: |cffffff00" .. g.title .. "|r")
                    load(g)
                    return
                end
            end
        end
        current = #finished.steps + 1
        ns.Print("guide finished: " .. finished.title .. ". Pick another with /omni guide list.")
        paint()
    end

    ---------------------------------------------------------------------
    -- Window
    ---------------------------------------------------------------------
    local W, LINES = 320, 14
    local win, placed = ns.Panel("Guide", W, 120, "Guide")
    if not placed then win:SetPoint("LEFT", UIParent, "LEFT", 30, 60) end
    win:SetShown(db.hidden ~= true)
    win.title:SetWidth(W - 150)
    win.title:SetJustifyH("LEFT")
    win.title:SetWordWrap(false)
    local progress = ns.Bar(win, W - 12, 6)
    progress:SetPoint("TOPLEFT", 6, -22)
    progress:SetStatusBarColor(0.85, 0.7, 0.4)

    local picker
    local function step(delta)
        if not guide then return end
        if delta > 0 then
            if guide.steps[current] then markDone(current) end
            advance()
        else
            local saved = cdb.done[guide.key] or {}
            local i = current - 1
            while i >= 1 and (isSide(guide.steps[i]) or stepSkipped(guide.steps[i])) do i = i - 1 end
            if i >= 1 then
                saved[i] = nil
                marks[i] = nil
                current, lastWay = i, nil
                updateArrow()
                paint()
            end
        end
    end
    ns.Button(win, "x", 16, 16, function() win:Hide() db.hidden = true end):SetPoint("TOPRIGHT", -3, -3)
    ns.Button(win, ">", 18, 16, function() step(1) end):SetPoint("TOPRIGHT", -22, -3)
    ns.Button(win, "<", 18, 16, function() step(-1) end):SetPoint("TOPRIGHT", -42, -3)
    ns.Button(win, "Guides", 50, 16, function() picker:SetShown(not picker:IsShown()) end):SetPoint("TOPRIGHT", -63, -3)

    -- Small copy box for Wowhead links (addons cannot open a browser).
    local copy = ns.Panel("Copy", 380, 54, "Press Ctrl+C to copy, then paste into your browser")
    copy:SetPoint("CENTER", UIParent, "CENTER", 0, 120)
    copy:SetFrameStrata("DIALOG")
    copy:Hide()
    local box = CreateFrame("EditBox", nil, copy)
    box:SetPoint("BOTTOMLEFT", 8, 8)
    box:SetSize(364, 18)
    box:SetFontObject("GameFontHighlightSmall")
    box:SetAutoFocus(true)
    box:SetScript("OnEscapePressed", function() copy:Hide() end)
    box:SetScript("OnEnterPressed", function() copy:Hide() end)
    local function showLink(url)
        copy:Show()
        box:SetText(url)
        box:HighlightText()
        box:SetFocus()
    end

    local rows = {}
    for i = 1, LINES do
        local r = CreateFrame("Button", nil, win)
        r:SetWidth(W - 12)
        r:RegisterForClicks("LeftButtonUp", "RightButtonUp")
        r.text = ns.Text(r, "GameFontHighlightSmall", "TOPLEFT", 0, 0)
        r.text:SetWidth(W - 12)
        r.text:SetJustifyH("LEFT")
        r.text:SetWordWrap(true)
        r:SetScript("OnClick", function(s, btn)
            local el, st = s.el, s.step
            if not el then return end
            if btn == "RightButton" then
                if el.id and (el.kind == "accept" or el.kind == "turnin" or el.kind == "complete") then
                    showLink(WOWHEAD .. "quest=" .. el.id)
                elseif el.id and el.kind == "collect" then
                    showLink(WOWHEAD .. "item=" .. el.id)
                elseif el.id and el.kind == "train" then
                    showLink(WOWHEAD .. "spell=" .. el.id)
                elseif st and st.targets[1] then
                    showLink(WOWHEAD .. "search?q=" .. st.targets[1]:gsub(" ", "+"))
                end
            elseif el.kind ~= "note" then -- left-click ticks an objective by hand
                marks[st.index] = marks[st.index] or {}
                marks[st.index][el] = not marks[st.index][el] or nil
                ns.Safe("Guide", advance)
            end
        end)
        rows[i] = r
    end

    local function label(el)
        if el.text then return el.text end
        local k, id = el.kind, el.id
        local title = id and QL.GetTitleForQuestID and QL.GetTitleForQuestID(id) or (id and ("quest " .. id)) or ""
        if k == "accept" then return "Accept " .. title end
        if k == "turnin" then return "Turn in " .. title end
        if k == "complete" then return "Complete " .. title end
        if k == "xp" then return "Grind to level " .. tostring(el.a[1]) end
        if k == "zone" or k == "subzone" then return "Travel to " .. tostring(el.a[1]) end
        if k == "collect" then return "Collect item " .. tostring(id) .. " x" .. el.count end
        if k == "train" then return "Train spell " .. tostring(id) end
        return MANUAL[k] or k
    end

    function paint()
        if not win:IsShown() then return end
        local used, y = 0, -34
        local function add(text, el, st)
            if used >= LINES then return end
            used = used + 1
            local r = rows[used]
            r.el, r.step = el, st
            r.text:SetText(text)
            local h = math.max(12, r.text:GetStringHeight() or 12)
            r:SetHeight(h)
            r:ClearAllPoints()
            r:SetPoint("TOPLEFT", win, "TOPLEFT", 6, y)
            r:Show()
            y = y - h - 3
        end
        local function addStep(st, dim)
            local m = marks[st.index]
            for _, el in ipairs(st.els) do
                if el.kind == "note" then
                    add((dim and "|cff999999" or "|cffdddddd") .. el.text .. "|r", el, st)
                else
                    local done = elementDone(st, el, m)
                    local box = done and "|cff55ff55[x]|r " or (el.manual and "|cffffd100[ ]|r " or "|cffffffff[ ]|r ")
                    add(box .. (dim and "|cffaaaaaa" or "") .. label(el) .. (dim and "|r" or ""), el, st)
                end
            end
        end
        if not guide then
            win.title:SetText("Guide")
            add(#guides > 0 and "No guide selected. Click |cffffff00Guides|r to choose one." or
                "No guides are installed for this character.")
            progress:SetValue(0)
        elseif current > #guide.steps then
            win.title:SetText(guide.title)
            add("|cff55ff55Guide complete.|r Click |cffffff00Guides|r for the next one.")
            progress:SetMinMaxValues(0, 1)
            progress:SetValue(1)
        else
            local n = #guide.steps
            win.title:SetText(("%s  |cff888888%d/%d|r"):format(guide.title, current, n))
            progress:SetMinMaxValues(0, n)
            progress:SetValue(current - 1)
            local st = guide.steps[current]
            addStep(st)
            if not hasObjectives(st) and #st.gotos == 0 then
                add("|cff888888(click > when done)|r")
            end
            if st.targets[1] then
                add("|cff888888Target: " .. table.concat(st.targets, ", ", 1, math.min(3, #st.targets)) .. "|r", { kind = "note" }, st)
            end
            local shown = 0
            for i = 1, current - 1 do -- side tasks that run alongside the main step
                local side = guide.steps[i]
                if isSide(side) and shown < 3 and sideTarget(side) >= current and not stepDone(side)
                    and (hasObjectives(side) or side.els[1]) then
                    shown = shown + 1
                    add("|cffd9b36cAlso:|r")
                    addStep(side, true)
                end
            end
        end
        for i = used + 1, LINES do rows[i]:Hide() rows[i].el = nil end
        win:SetHeight(math.max(60, -y + 6))
    end
    win:SetScript("OnShow", function() ns.Safe("Guide", paint) end)

    ---------------------------------------------------------------------
    -- Guide picker
    ---------------------------------------------------------------------
    local PROWS = 16
    picker = ns.Panel("GuidePicker", 340, 44 + PROWS * 18, "Choose a guide  (mouse wheel scrolls)")
    picker:SetPoint("CENTER")
    picker:SetFrameStrata("DIALOG")
    picker:Hide()
    ns.Button(picker, "x", 16, 16, function() picker:Hide() end):SetPoint("TOPRIGHT", -3, -3)
    local offset, flat, prow = 0, {}, {}
    local function paintPicker()
        for i = 1, PROWS do
            local r, item = prow[i], flat[i + offset]
            r:SetShown(item ~= nil)
            if item then
                r.guide = item.guide
                r.text:SetText(item.guide and ("    " .. item.guide.title .. (guide == item.guide and "  |cff55ff55(active)|r" or ""))
                    or ("|cffffd100" .. item.header .. "|r"))
            end
        end
    end
    for i = 1, PROWS do
        local r = ns.Button(picker, "", 324, 17)
        r:SetPoint("TOPLEFT", 8, -8 - i * 18)
        r.text:ClearAllPoints()
        r.text:SetPoint("LEFT", 4, 0)
        r:SetScript("OnClick", function(s)
            if s.guide then
                picker:Hide()
                win:Show()
                db.hidden = false
                ns.Safe("Guide", load, s.guide)
            end
        end)
        prow[i] = r
    end
    picker:EnableMouseWheel(true)
    picker:SetScript("OnMouseWheel", function(_, delta)
        offset = math.max(0, math.min(math.max(0, #flat - PROWS), offset - delta * 3))
        paintPicker()
    end)
    picker:SetScript("OnShow", function()
        flat = {}
        local lastGroup
        for _, g in ipairs(guides) do
            local head = g.group .. (type(g.subgroup) == "string" and (" - " .. g.subgroup) or "")
            if head ~= lastGroup then
                flat[#flat + 1] = { header = head }
                lastGroup = head
            end
            flat[#flat + 1] = { guide = g }
        end
        offset = math.min(offset, math.max(0, #flat - PROWS))
        paintPicker()
    end)

    ---------------------------------------------------------------------
    -- Events
    ---------------------------------------------------------------------
    local function refresh() if guide then advance() end end
    for _, e in ipairs({ "QUEST_ACCEPTED", "QUEST_LOG_UPDATE", "QUEST_REMOVED", "PLAYER_XP_UPDATE", "PLAYER_LEVEL_UP",
        "ZONE_CHANGED", "ZONE_CHANGED_NEW_AREA", "ZONE_CHANGED_INDOORS", "BAG_UPDATE_DELAYED", "LEARNED_SPELL_IN_TAB",
        "SPELLS_CHANGED" }) do
        ns:On(e, refresh, "Guide")
    end
    ns:On("QUEST_TURNED_IN", function(id)
        if id then turnedIn[id] = true end
        refresh()
    end, "Guide")
    C_Timer.NewTicker(0.5, function() ns.Safe("Guide", proximity) end)

    -- Auto accept / turn in, but only for quests the current step asks for.
    local function stepWants(kind)
        local id = GetQuestID and GetQuestID()
        if not db.auto or not guide or not id or id == 0 or IsShiftKeyDown() then return false end
        local function has(st)
            for _, el in ipairs(st.els) do if el.kind == kind and el.id == id then return true end end
        end
        local st = guide.steps[current]
        if st and has(st) then return true end
        for i = math.max(1, current - 15), current - 1 do
            local side = guide.steps[i]
            if isSide(side) and sideTarget(side) >= current and has(side) then return true end
        end
        return false
    end
    ns:On("QUEST_DETAIL", function() if stepWants("accept") then AcceptQuest() end end, "Guide auto")
    ns:On("QUEST_PROGRESS", function()
        if stepWants("turnin") and IsQuestCompletable() then CompleteQuest() end
    end, "Guide auto")
    ns:On("QUEST_COMPLETE", function()
        if stepWants("turnin") and GetNumQuestChoices() <= 1 then GetQuestReward(1) end
    end, "Guide auto")

    ---------------------------------------------------------------------
    -- Start-up and commands
    ---------------------------------------------------------------------
    local function defaultGuide()
        local level, best = UnitLevel("player") or 1, nil
        for _, g in ipairs(guides) do
            if type(g.defaultfor) == "string" and applies(g.defaultfor) then
                local lo, hi = g.name:match("^(%d+)%-(%d+)")
                lo, hi = tonumber(lo), tonumber(hi)
                if lo and level >= lo and level < hi then return g end
                best = best or g
            end
        end
        -- Past the starting zone: first guide covering this level, preferring the main leveling group.
        local main, mainLo, fallback
        for _, g in ipairs(guides) do
            local lo, hi = g.name:match("^(%d+)%-(%d+)%s")
            lo, hi = tonumber(lo), tonumber(hi)
            if lo and hi <= 70 and level >= lo and level < hi then
                if best and g.group == best.group then
                    if not main or lo > mainLo then main, mainLo = g, lo end -- tightest match wins
                else
                    fallback = fallback or g
                end
            end
        end
        return main or fallback or best
    end
    local function start()
        local g = cdb.guide and byKey[cdb.guide]
        if g then load(g, true) else load(defaultGuide()) end
        if not guide then paint() end
    end
    ns:On("PLAYER_ENTERING_WORLD", function()
        if not guide then start() else refresh() end
    end, "Guide")

    ns.Command("guide", "/omni guide [list|next|back|sync|reset|auto|link] - leveling guide", function(arg)
        arg = arg:lower()
        if arg == "list" then
            picker:Show()
        elseif arg == "next" then
            step(1)
        elseif arg == "back" then
            step(-1)
        elseif arg == "sync" and guide then
            sync()
            advance()
            ns.Print("guide synced to your quest log: step " .. current .. ".")
        elseif arg == "reset" and guide then
            cdb.done[guide.key] = nil
            load(guide, true)
            ns.Print("guide progress reset.")
        elseif arg == "auto" then
            db.auto = not db.auto
            ns.Print("guide auto accept / turn-in: " .. (db.auto and "on" or "off"))
        elseif arg == "link" and guide and guide.steps[current] then
            for _, el in ipairs(guide.steps[current].els) do
                if el.id and (el.kind == "accept" or el.kind == "turnin" or el.kind == "complete") then
                    showLink(WOWHEAD .. "quest=" .. el.id)
                    return
                end
            end
            ns.Print("this step has no quest to look up.")
        else
            win:SetShown(not win:IsShown())
            db.hidden = not win:IsShown()
        end
    end)
    ns.guideCount = #guides
end)
