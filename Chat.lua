-- Chat: copy chat window, clickable web links, class-coloured names, timestamps and short channel names.
-- Messages the game marks as secret are passed through untouched.
local _, ns = ...

local M = {}
ns.Options("Chat", "Interface", {
    { key = "timestamps", label = "Timestamps", type = "choice", values = { "off", "hh:mm", "hh:mm:ss" }, default = "hh:mm",
        apply = function() if M.timestamps then M.timestamps() end end },
    { key = "classColors", label = "Class-coloured names", default = true, apply = function() if M.classColors then M.classColors() end end },
    { key = "short", label = "Short channel names ([1.G], [G], [P])", default = true }, -- reload to apply
    { key = "urls", label = "Clickable web links", default = true },
    { key = "copyButton", label = "Copy button on chat windows", default = true, apply = function() if M.buttons then M.buttons() end end },
    { type = "button", label = "Copy main chat", run = function() if M.copy then M.copy(1) end end },
})

local SHORT = {
    General = "G", Trade = "T", LocalDefense = "LD", WorldDefense = "WD", LookingForGroup = "LFG",
    GuildRecruitment = "GR", Services = "S", Guild = "G", Officer = "O", Party = "P", ["Party Leader"] = "PL",
    Raid = "R", ["Raid Leader"] = "RL", ["Raid Warning"] = "RW", Instance = "I", ["Instance Leader"] = "IL",
}

ns:Module("Chat", "Chat", "copy chat, clickable links, class colours, timestamps, short channel names  (/omni copy)",
    function(db)
    local T = ns.Theme
    local urls, nextURL = {}, 0

    ------------------------------------------------------------------ settings applied through the game
    function M.timestamps()
        local v = ({ off = "none", ["hh:mm"] = "%H:%M ", ["hh:mm:ss"] = "%H:%M:%S " })[db.timestamps or "off"] or "none"
        if C_CVar then pcall(C_CVar.SetCVar, "showTimestamps", v) end
    end
    local TYPES = { "SAY", "YELL", "EMOTE", "WHISPER", "WHISPER_INFORM", "PARTY", "PARTY_LEADER", "RAID", "RAID_LEADER",
        "RAID_WARNING", "GUILD", "OFFICER", "INSTANCE_CHAT", "INSTANCE_CHAT_LEADER" }
    for i = 1, 20 do TYPES[#TYPES + 1] = "CHANNEL" .. i end
    function M.classColors()
        local on = db.classColors and true or false
        for _, t in ipairs(TYPES) do
            if SetChatColorNameByClass then pcall(SetChatColorNameByClass, t, on) end
            if ChatTypeInfo and ChatTypeInfo[t] then ChatTypeInfo[t].colorNameByClass = on end
        end
    end

    ------------------------------------------------------------------ message rewriting
    local function shortChannel(open, name, close)
        local num, rest = name:match("^(%d+)%. (.+)$")
        local base = (rest or name):match("^([^%-]-)%s*%-") or rest or name
        base = base:gsub("%s+$", "")
        local s = SHORT[base] or SHORT[(base:gsub("%s", ""))] or base:sub(1, 3)
        return open .. "[" .. (num and (num .. "." .. s) or s) .. "]" .. close
    end
    local function linkURL(url)
        nextURL = nextURL % 200 + 1
        urls[nextURL] = url
        return "|cff66bbff|Haddon:OmniSuite:url:" .. nextURL .. "|h[" .. url .. "]|h|r"
    end
    -- web addresses become clickable links (applied through the game's chat filter API)
    local function addURLs(msg)
        if not (msg:find("://", 1, true) or msg:find("www.", 1, true)) then return msg end
        msg = msg:gsub("(%f[%S]https?://[%w%-%._~:/%?#@!%$&%+,;=%%]+)", linkURL)
        msg = msg:gsub("(%f[%S]www%.[%w%-]+%.[%w%-%._~:/%?#@!%$&%+,;=%%]+)", linkURL)
        return msg
    end
    M.addURLs = addURLs
    local function rewrite(msg)
        return (msg:gsub("(|Hchannel:[^|]+|h)%[(.-)%](|h)", shortChannel))
    end
    local hooked = {}
    local function hookFrame(cf)
        if not cf or hooked[cf] or cf == ChatFrame2 then return end -- ChatFrame2 is the combat log tab
        hooked[cf] = true
        local orig = cf.AddMessage
        cf.AddMessage = function(self, msg, ...)
            if db.short and type(msg) == "string" and not ns.IsSecret(msg) then
                local ok, out = pcall(rewrite, msg)
                if ok and out then msg = out end
            end
            return orig(self, msg, ...)
        end
    end

    -- clicking a web link: show it in a small box, selected, ready for Ctrl+C
    local box
    local function showURL(url)
        if not box then
            box = ns.Panel("URL", 420, 54, "Copy link (Ctrl+C, then Escape)")
            box:ClearAllPoints()
            box:SetPoint("CENTER", 0, 120)
            box:SetFrameStrata("DIALOG")
            tinsert(UISpecialFrames, "OmniSuiteURL")
            local eb = CreateFrame("EditBox", nil, box, "BackdropTemplate")
            eb:SetPoint("TOPLEFT", 8, -22) eb:SetPoint("BOTTOMRIGHT", -8, 8)
            ns.Skin(eb, 1)
            eb:SetBackdropColor(0, 0, 0, 0.6)
            eb:SetFontObject(GameFontHighlightSmall)
            eb:SetTextInsets(4, 4, 0, 0)
            eb:SetAutoFocus(false)
            eb:SetScript("OnEscapePressed", function() box:Hide() end)
            eb:SetScript("OnEnterPressed", function() box:Hide() end)
            box.eb = eb
        end
        box.eb:SetText(url)
        box:Show()
        box.eb:SetFocus()
        box.eb:HighlightText()
    end
    M.showURL = showURL
    local lastClick = 0
    local function onLink(link)
        if type(link) ~= "string" or ns.IsSecret(link) then return end
        local n = link:match("^addon:OmniSuite:url:(%d+)")
        if not n or GetTime() - lastClick < 0.2 then return end
        lastClick = GetTime()
        local url = urls[tonumber(n)]
        if url then showURL(url) end
    end
    if EventRegistry and EventRegistry.RegisterCallback then
        EventRegistry:RegisterCallback("SetItemRef", function(_, link) ns.Safe("Chat link", onLink, link) end, M)
    end

    ------------------------------------------------------------------ copy chat
    local copyWin
    local function plain(s)
        s = s:gsub("|T.-|t", ""):gsub("|A.-|a", "")
        s = s:gsub("|H.-|h(.-)|h", "%1")
        s = s:gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|cn[^:|]*:", ""):gsub("|r", "")
        return s
    end
    function M.copy(index)
        local cf = _G["ChatFrame" .. (index or 1)] or ChatFrame1
        if not copyWin then
            copyWin = ns.Panel("CopyChat", 560, 360, "Copy chat (select, Ctrl+C)")
            copyWin:ClearAllPoints()
            copyWin:SetPoint("CENTER")
            copyWin:SetFrameStrata("DIALOG")
            tinsert(UISpecialFrames, "OmniSuiteCopyChat")
            ns.Button(copyWin, "x", 16, 16, function() copyWin:Hide() end):SetPoint("TOPRIGHT", -3, -3)
            local sf = CreateFrame("ScrollFrame", nil, copyWin)
            sf:SetPoint("TOPLEFT", 10, -24) sf:SetPoint("BOTTOMRIGHT", -10, 10)
            sf:EnableMouseWheel(true)
            sf:SetScript("OnMouseWheel", function(s, d)
                s:SetVerticalScroll(math.max(0, math.min(s:GetVerticalScrollRange() or 0, s:GetVerticalScroll() - d * 40)))
            end)
            local eb = CreateFrame("EditBox", nil, sf)
            eb:SetMultiLine(true)
            eb:SetAutoFocus(false)
            eb:SetFontObject(ChatFontNormal or GameFontHighlightSmall)
            eb:SetWidth(530)
            eb:SetScript("OnEscapePressed", function(s) s:ClearFocus() copyWin:Hide() end)
            sf:SetScrollChild(eb)
            copyWin.eb, copyWin.sf = eb, sf
        end
        local lines, skipped = {}, 0
        local n = cf.GetNumMessages and cf:GetNumMessages() or 0
        for i = 1, n do
            local text = cf:GetMessageInfo(i)
            if type(text) == "string" and not ns.IsSecret(text) then lines[#lines + 1] = plain(text) else skipped = skipped + 1 end
        end
        if skipped > 0 then lines[#lines + 1] = "(" .. skipped .. " protected messages left out)" end
        copyWin.eb:SetText(table.concat(lines, "\n"))
        copyWin:Show()
        C_Timer.After(0, function() copyWin.sf:SetVerticalScroll(copyWin.sf:GetVerticalScrollRange() or 0) end)
    end

    local copyButtons = {}
    function M.buttons()
        for i = 1, (NUM_CHAT_WINDOWS or 10) do
            local cf = _G["ChatFrame" .. i]
            if cf and i ~= 2 then
                local b = copyButtons[i]
                if not b and db.copyButton then
                    b = ns.Button(cf, "C", 16, 16, function() M.copy(i) end)
                    b:SetPoint("TOPRIGHT", cf, "TOPRIGHT", 2, 2)
                    b:SetFrameLevel(cf:GetFrameLevel() + 5)
                    b:SetAlpha(0.35)
                    b:HookScript("OnEnter", function(s)
                        s:SetAlpha(1)
                        GameTooltip:SetOwner(s, "ANCHOR_LEFT")
                        GameTooltip:SetText("Copy this chat window")
                        GameTooltip:Show()
                    end)
                    b:HookScript("OnLeave", function(s) s:SetAlpha(0.35) GameTooltip:Hide() end)
                    copyButtons[i] = b
                end
                if b then b:SetShown(db.copyButton) end
            end
        end
    end

    local addFilter = (ChatFrameUtil and ChatFrameUtil.AddMessageEventFilter) or ChatFrame_AddMessageEventFilter
    local function urlFilter(_, _, msg, ...)
        if db.urls and type(msg) == "string" and not ns.IsSecret(msg) then
            local ok, out = pcall(addURLs, msg)
            if ok and out ~= msg then return false, out, ... end
        end
        return false, msg, ...
    end
    if addFilter then
        for _, e in ipairs({ "CHAT_MSG_SAY", "CHAT_MSG_YELL", "CHAT_MSG_WHISPER", "CHAT_MSG_WHISPER_INFORM", "CHAT_MSG_PARTY",
            "CHAT_MSG_PARTY_LEADER", "CHAT_MSG_RAID", "CHAT_MSG_RAID_LEADER", "CHAT_MSG_GUILD", "CHAT_MSG_OFFICER",
            "CHAT_MSG_CHANNEL", "CHAT_MSG_INSTANCE_CHAT", "CHAT_MSG_INSTANCE_CHAT_LEADER", "CHAT_MSG_BN_WHISPER",
            "CHAT_MSG_BN_WHISPER_INFORM", "CHAT_MSG_EMOTE" }) do
            pcall(addFilter, e, urlFilter)
        end
    end
    C_Timer.After(1, function()
        ns.Safe("Chat timestamps", M.timestamps)
        ns.Safe("Chat colours", M.classColors)
        ns.Safe("Chat buttons", M.buttons)
        -- short channel names rewrite the finished line; only installed when that option is on at login
        if db.short then
            for i = 1, (NUM_CHAT_WINDOWS or 10) do ns.Safe("Chat hook", hookFrame, _G["ChatFrame" .. i]) end
        end
    end)
    -- temporary windows (whisper tabs) are created later
    if FCF_OpenTemporaryWindow then
        hooksecurefunc("FCF_OpenTemporaryWindow", function()
            if not db.short then return end
            for _, name in ipairs(CHAT_FRAMES or {}) do ns.Safe("Chat hook", hookFrame, _G[name]) end
        end)
    end

    ns.Command("copy", "/omni copy [window number] - copy text out of a chat window", function(arg)
        M.copy(tonumber(arg) or 1)
    end)
    ns.Command("chat", "/omni chat [test] - chat options are in /omni (Interface tab); test prints a sample link", function(arg)
        if arg == "test" then
            DEFAULT_CHAT_FRAME:AddMessage(addURLs("OmniSuite chat test: https://www.wowhead.com/classic and www.example.com"))
        else
            ns.ToggleConfig("Interface")
        end
    end)
end)
