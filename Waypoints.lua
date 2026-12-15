-- Waypoints: /way command, direction arrow with distance, coordinates on the world map.
local _, ns = ...

ns:Module("Waypoints", "Waypoints", "/way, direction arrow, map coordinates", function(db)
    local floor, sqrt, atan2 = math.floor, math.sqrt, math.atan2

    local arrow, placed = ns.Panel("Arrow", 160, 80)
    if not placed then arrow:SetPoint("TOP", UIParent, "TOP", 0, -120) end
    arrow:Hide()
    -- Floating arrow: no panel behind it, just the arrow and outlined text (still draggable).
    arrow:SetBackdrop(nil)
    for _, t in ipairs(arrow.omniTrim or {}) do t:Hide() end
    local tex = arrow:CreateTexture(nil, "ARTWORK")
    tex:SetSize(44, 44)
    tex:SetPoint("TOP", 0, 0)
    tex:SetTexture("Interface\\Minimap\\MiniMap-QuestArrow")
    local title = ns.Text(arrow, "GameFontNormalSmall", "BOTTOM", 0, 16)
    title:SetWidth(160)
    title:SetWordWrap(false)
    ns.Font(title, ns.Theme.titleFont, 13, "OUTLINE")
    title:SetTextColor(ns.Theme.gold[1], ns.Theme.gold[2], ns.Theme.gold[3])
    local dist = ns.Text(arrow, "GameFontHighlightSmall", "BOTTOM", 0, 2)
    ns.Font(dist, nil, 11, "OUTLINE")

    local function clear(quiet)
        db.way = nil
        arrow:Hide()
        pcall(function() C_Map.ClearUserWaypoint() end)
        if not quiet then ns.Print("waypoint cleared.") end
    end

    function ns.SetWaypoint(mapID, x, y, name)
        db.way = { map = mapID, x = x, y = y, title = name or "Waypoint" }
        title:SetText(db.way.title)
        pcall(function()
            if C_Map.CanSetUserWaypointOnMap(mapID) then
                C_Map.SetUserWaypoint(UiMapPoint.CreateFromCoordinates(mapID, x, y))
                C_SuperTrack.SetSuperTrackedUserWaypoint(true)
            end
        end)
        arrow:Show()
    end

    -- Waypoint given in world coordinates (used by the Guide module). wx = north axis, wy = west axis.
    function ns.SetWorldWaypoint(continent, wx, wy, name, mapHint)
        db.way = { c = continent, wx = wx, wy = wy, title = name or "Waypoint", quiet = true }
        title:SetText(db.way.title)
        pcall(function()
            local map, pos = C_Map.GetMapPosFromWorldPos(continent, CreateVector2D(wx, wy), mapHint)
            if map and pos then
                local x, y = pos:GetXY()
                db.way.map, db.way.x, db.way.y = map, x, y
                if C_Map.CanSetUserWaypointOnMap(map) then
                    C_Map.SetUserWaypoint(UiMapPoint.CreateFromCoordinates(map, x, y))
                    C_SuperTrack.SetSuperTrackedUserWaypoint(true)
                end
            end
        end)
        arrow:Show()
    end

    local function world(map, x, y)
        local continent, pos = C_Map.GetWorldPosFromMapPos(map, CreateVector2D(x, y))
        if pos then return continent, pos.x, pos.y end
    end

    local function update()
        local w = db.way
        if not w then arrow:Hide() return end
        local pm = C_Map.GetBestMapForUnit("player")
        local pp = pm and C_Map.GetPlayerMapPosition(pm, "player")
        if not pp then tex:Hide() dist:SetText("no position here") return end
        local px, py = pp:GetXY()
        local c1, ax, ay = world(pm, px, py)
        local c2, bx, by
        if w.wx then c2, bx, by = w.c, w.wx, w.wy else c2, bx, by = world(w.map, w.x, w.y) end
        if not c1 or c1 ~= c2 then tex:Hide() dist:SetText("different continent") return end
        -- World axes: x grows north, y grows west. Facing is 0 = north, counter-clockwise.
        local dn, dw = bx - ax, by - ay
        local d = sqrt(dn * dn + dw * dw)
        if d < 8 then
            if not w.quiet then
                PlaySound(SOUNDKIT and SOUNDKIT.MAP_PING or 3175)
                ns.Print("arrived at " .. w.title .. ".")
            end
            clear(true)
            return
        end
        dist:SetText(floor(d) .. " yd")
        local facing = GetPlayerFacing()
        if facing then
            tex:Show()
            tex:SetRotation(atan2(dw, dn) - facing)
        else
            tex:Hide()
        end
    end

    local acc = 0
    arrow:SetScript("OnUpdate", function(_, elapsed)
        acc = acc + elapsed
        if acc < 0.05 then return end
        acc = 0
        if not pcall(update) then tex:Hide() dist:SetText("position hidden") end
    end)
    arrow:SetScript("OnMouseUp", function(_, btn) if btn == "RightButton" then clear() end end)
    arrow:SetScript("OnEnter", function(s)
        GameTooltip:SetOwner(s, "ANCHOR_BOTTOM")
        GameTooltip:AddLine("Right-click to clear. Drag to move.")
        GameTooltip:Show()
    end)
    arrow:SetScript("OnLeave", function() GameTooltip:Hide() end)

    if db.way then
        title:SetText(db.way.title)
        arrow:Show()
    end

    -- /way 45.2 67.8 some note     /way #1453 45 67 note     /way clear
    local function way(msg)
        msg = (msg or ""):gsub(",", " ")
        if msg:match("^%s*$") or msg:match("^%s*clear") then clear() return end
        local map = tonumber(msg:match("^%s*#(%d+)"))
        msg = msg:gsub("^%s*#%d+", "")
        local x, y, desc = msg:match("^%s*([%d%.]+)%s+([%d%.]+)%s*(.*)$")
        x, y = tonumber(x), tonumber(y)
        map = map or C_Map.GetBestMapForUnit("player")
        if not x or not y or not map then
            ns.Print("usage: /way 45.2 67.8 [note]   or   /way clear")
            return
        end
        if desc == "" then desc = ("%.1f, %.1f"):format(x, y) end
        ns.SetWaypoint(map, x / 100, y / 100, desc)
        ns.Print("waypoint set: " .. desc)
    end
    ns.Command("way", "/omni way 45.2 67.8 [note] - set a waypoint (also /way)", way)
    if not SlashCmdList.TOMTOM_WAY then
        SLASH_OMNIWAY1 = "/way"
        SlashCmdList.OMNIWAY = function(msg) ns.Safe("/way", way, msg) end
    end

    -- Player and cursor coordinates on the world map.
    if WorldMapFrame then
        local holder = CreateFrame("Frame", nil, WorldMapFrame)
        holder:SetSize(1, 1)
        holder:SetPoint("BOTTOM", WorldMapFrame, "BOTTOM", 0, 8)
        holder:SetFrameStrata("HIGH")
        local text = ns.Text(holder, "GameFontHighlightSmall", "BOTTOM", 0, 0)
        local t = 0
        holder:SetScript("OnUpdate", function(_, elapsed)
            t = t + elapsed
            if t < 0.1 then return end
            t = 0
            pcall(function()
                local out = ""
                local map = C_Map.GetBestMapForUnit("player")
                local pos = map and C_Map.GetPlayerMapPosition(map, "player")
                if pos then
                    local x, y = pos:GetXY()
                    out = ("Player %.1f, %.1f"):format(x * 100, y * 100)
                end
                local sc = WorldMapFrame.ScrollContainer
                if sc and sc:IsMouseOver() then
                    local cx, cy = sc:GetNormalizedCursorPosition()
                    if cx and cx >= 0 and cx <= 1 and cy >= 0 and cy <= 1 then
                        out = out .. ("    Cursor %.1f, %.1f"):format(cx * 100, cy * 100)
                    end
                end
                text:SetText(out)
            end)
        end)
    end
end)
