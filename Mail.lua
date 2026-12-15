-- Mail: an "Open all" button on the mailbox that takes the gold and items from every letter (one at a time,
-- skipping cash-on-delivery mail), plus a summary of what is waiting and what was collected.
local _, ns = ...

ns.Options("Mail", "Economy", {
    { key = "button", label = "Open all button on the mailbox", default = true },
    { key = "summary", label = "Summary of waiting mail when you open the mailbox", default = true },
    { key = "keepItems", label = "Open all takes gold only (leave items)", default = false },
})

ns:Module("Mail", "Mailbox helper", "open all mail, gold collected summary", function(db)
    if not (GetInboxNumItems and GetInboxHeaderInfo and TakeInboxMoney) then
        ns.Print("Mail: mailbox API missing, module idle.")
        return
    end
    local running, collected, items, button, status, mailOpen
    local idx, shown

    local function header(i)
        -- packageIcon, stationeryIcon, sender, subject, money, CODAmount, daysLeft, itemCount, wasRead, ...
        local _, _, sender, subject, money, cod, _, itemCount = GetInboxHeaderInfo(i)
        return sender, subject, money or 0, cod or 0, itemCount or 0
    end

    local function summary()
        local n = GetInboxNumItems() or 0
        local gold, withItems, cods = 0, 0, 0
        for i = 1, n do
            local _, _, money, cod, cnt = header(i)
            gold = gold + money
            if cnt > 0 then withItems = withItems + 1 end
            if cod > 0 then cods = cods + 1 end
        end
        return n, gold, withItems, cods
    end

    local function stop(reason)
        running = false
        if button then button.text:SetText("Open all") end
        if collected > 0 or items > 0 then
            ns.Print(("mail: collected %s and %d item(s)%s."):format(ns.Money(collected), items, reason and (" - " .. reason) or ""))
        elseif reason then
            ns.Print("mail: " .. reason .. ".")
        end
    end

    local function step()
        if not running then return end
        if not mailOpen then stop("mailbox closed") return end
        while idx and idx >= 1 do
            local _, _, money, cod, cnt = header(idx)
            if cod == 0 and (money > 0 or (cnt > 0 and not db.keepItems)) then
                if money > 0 then
                    collected = collected + money
                    TakeInboxMoney(idx)
                elseif cnt > 0 then
                    if (ns.FreeSlots() or 0) == 0 then stop("bags are full") return end
                    items = items + cnt
                    if AutoLootMailItem then AutoLootMailItem(idx) else TakeInboxItem(idx, 1) end
                end
                -- wait for the server before the next letter (same index again: it may hold more)
                C_Timer.After(0.6, function() ns.Safe("Mail", step) end)
                return
            end
            idx = idx - 1
        end
        stop()
    end

    local function openAll()
        if running then stop("stopped") return end
        local n = GetInboxNumItems() or 0
        if n == 0 then ns.Print("mail: inbox is empty.") return end
        running, collected, items, idx = true, 0, 0, n
        if button then button.text:SetText("Stop") end
        step()
    end

    ns:On("MAIL_SHOW", function()
        mailOpen = true
        if db.button and not button and InboxFrame then
            button = ns.Button(InboxFrame, "Open all", 80, 20, openAll)
            button:SetPoint("TOP", InboxFrame, "TOP", -10, -42)
            button:SetFrameLevel(InboxFrame:GetFrameLevel() + 10)
            status = ns.Text(button, "GameFontHighlightSmall", "LEFT", 88, 0)
        end
        if button then button:SetShown(db.button) end
        if CheckInbox then pcall(CheckInbox) end
    end, "Mail")
    ns:On("MAIL_INBOX_UPDATE", function()
        local n, gold, withItems, cods = summary()
        if status then status:SetText(n > 0 and (n .. " letters, " .. ns.Money(gold)) or "") end
        if db.summary and not running and mailOpen and not shown then
            shown = true
            if n > 0 then
                ns.Print(("mail: %d letter(s), %s waiting, %d with items%s."):format(n, ns.Money(gold), withItems,
                    cods > 0 and (", " .. cods .. " cash on delivery (skipped by Open all)") or ""))
            end
        end
    end, "Mail")
    ns:On("MAIL_CLOSED", function()
        mailOpen = false
        shown = nil
        if running then stop("mailbox closed") end
    end, "Mail")

    ns.Command("mail", "/omni mail - open all mail (at a mailbox); options in /omni (Economy)", function()
        if mailOpen then openAll() else ns.Print("open a mailbox first.") end
    end)
end)
