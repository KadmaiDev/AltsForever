-- Tests: mail. Loaded by tests/run.lua, which provides test, eq, wow, FILES and the
-- other shared helpers; helpers defined here are shared with the other files too.
---------------------------------------------------------------------------
-- Mail expiry

function printedText()
    return table.concat(wow.printed, "\n")
end

test("reading the inbox records the soonest mail with items or gold", function()
    local ns = wow.load(FILES)
    wow.now = NOW
    wow.login(nil)
    wow.inbox = {
        { { 100, 1 }, days = 20 },
        {},                                    -- text only: ignored
        { money = 500, days = 2.5 },           -- gold counts
        { { 200, 1 }, days = 10, returned = true },
    }
    wow.fire("MAIL_SHOW")
    wow.fire("MAIL_INBOX_UPDATE")
    eq(ns.char.mailExpires, NOW + 2.5 * DAY)
    eq(ns.char.mailDeletes, nil, "from a player, not yet returned: goes back")
    wow.inbox = { { { 100, 1 }, days = 20 } }
    wow.gameTime = wow.gameTime + 1
    wow.fire("MAIL_INBOX_UPDATE")
    eq(ns.char.mailExpires, NOW + 20 * DAY, "moves on once the soonest is collected")
    wow.inbox = {}
    wow.fire("MAIL_INBOX_UPDATE")
    eq(ns.char.mailExpires, nil)
end)

test("mail already returned once, or from the auction house, gets deleted", function()
    local ns = wow.load(FILES)
    wow.now = NOW
    wow.login(nil)
    wow.fire("MAIL_SHOW")
    wow.inbox = { { { 100, 1 }, days = 1, returned = true } }
    wow.fire("MAIL_INBOX_UPDATE")
    eq(ns.char.mailDeletes, true)
    wow.gameTime = wow.gameTime + 1
    wow.inbox = { { money = 900, days = 1, canReply = false } }
    wow.fire("MAIL_INBOX_UPDATE")
    eq(ns.char.mailDeletes, true)
end)

test("mail sent to an alt expires in 30 days, unless they have sooner mail", function()
    wow.load(FILES)
    wow.now = NOW
    wow.login({ v = 2, chars = {
        ["Alt"] = alt("Alt", "WARRIOR", {}),
        ["Busy"] = alt("Busy", "ROGUE", { mail = {}, mailExpires = NOW + DAY, mailDeletes = true }),
    } })
    wow.outbox = { { 100, 5 } }
    SendMail("Alt", "", "")
    wow.fire("MAIL_SEND_SUCCESS")
    eq(AltsForeverDB.chars["Alt"].mailExpires, NOW + 30 * DAY)
    SendMail("Busy", "", "")
    wow.fire("MAIL_SEND_SUCCESS")
    eq(AltsForeverDB.chars["Busy"].mailExpires, NOW + DAY, "the sooner one still counts")
    eq(AltsForeverDB.chars["Busy"].mailDeletes, true)
end)

test("gold alone mailed to an alt counts as mail", function()
    wow.load(FILES)
    wow.now = NOW
    wow.login({ v = 2, chars = { ["Alt"] = alt("Alt", "WARRIOR", {}) } })
    wow.outbox, wow.outboxMoney = {}, 10000
    SendMail("Alt", "", "")
    wow.fire("MAIL_SEND_SUCCESS")
    eq(AltsForeverDB.chars["Alt"].mailExpires, NOW + 30 * DAY)
end)

test("login warns about mail expiring within 3 days, soonest first", function()
    wow.load(FILES)
    wow.now = NOW
    wow.login({ v = 2, chars = {
        ["Later"] = alt("Later", "PRIEST", { mail = {}, mailExpires = NOW + 10 * DAY }),
        ["Soon"] = alt("Soon", "ROGUE", { mail = {}, mailExpires = NOW + 2 * DAY + 4 * HOUR }),
        ["Urgent"] = alt("Urgent", "DRUID", { mail = {}, mailExpires = NOW + 5 * HOUR, mailDeletes = true }),
    } })
    eq(#wow.printed, 0, "nothing until the login spam has passed")
    for _, fn in ipairs(wow.timers) do fn() end
    local text = printedText()
    local urgent = text:find("[DRUID]Urgent: |cffff20205h|r (will be |cffff2020deleted|r)", 1, true)
    local soon = text:find("[ROGUE]Soon: |cffff80002d 4h|r (returned to sender)", 1, true)
    assert(urgent and soon and urgent < soon, text)
    assert(not text:find("Later", 1, true), text)
end)

test("no login warning when nothing expires soon", function()
    wow.load(FILES)
    wow.now = NOW
    wow.login({ v = 2, chars = { ["Aldric"] = alt("Aldric", "MAGE", {}),
        ["Later"] = alt("Later", "PRIEST", { mail = {}, mailExpires = NOW + 10 * DAY }) } })
    for _, fn in ipairs(wow.timers) do fn() end
    eq(#wow.printed, 0)
end)

test("/af mail lists everyone with mail, however far off", function()
    wow.load(FILES)
    wow.now = NOW
    wow.login({ v = 2, chars = { ["Later"] = alt("Later", "PRIEST", { mail = {}, mailExpires = NOW + 10 * DAY }) } })
    SlashCmdList.ALTSFOREVER("mail")
    assert(printedText():find("[PRIEST]Later: |cffffffff10d 0h|r", 1, true), printedText())
    wow.load(FILES)
    wow.login(nil)
    SlashCmdList.ALTSFOREVER("mail")
    assert(printedText():find("No mail with items or gold on record.", 1, true), printedText())
end)

test("expiry text and the overview's mail column", function()
    local ns = wow.load(FILES)
    wow.login(nil)
    eq(ns.ExpiryText(2 * DAY + 4 * HOUR), "2d 4h"); eq(ns.ExpiryText(5 * HOUR), "5h")
    eq(ns.ExpiryText(600), "<1h"); eq(ns.ExpiryText(-5), "expired")
    eq(ns.MailText({}, NOW), G .. "?|r", "mailbox never opened")
    eq(ns.MailText({ mail = {} }, NOW), "", "no valuable mail")
    eq(ns.MailText({ mail = {}, mailExpires = NOW + 5 * HOUR }, NOW), "|cffff20205h|r")
end)

test("the open overview's Mail column follows the inbox and mail sent to an alt", function()
    local ns = wow.load(FILES)
    wow.now = NOW
    wow.login({ v = 2, chars = { ["Alt"] = alt("Alt", "WARRIOR", {}) } })
    SlashCmdList.ALTSFOREVER("")
    local function mailOf(key)
        for _, row in ipairs(overviewRows()) do
            if row.key == key then return cell(row, 16) end
        end
    end
    eq(mailOf(ns.charKey), G .. "?|r", "mailbox never opened")
    eq(mailOf("Alt"), G .. "?|r")
    wow.fire("MAIL_SHOW")
    wow.inbox = { { { 100, 1 }, days = 2.5 } }
    wow.fire("MAIL_INBOX_UPDATE")
    eq(mailOf(ns.charKey), ns.MailText(ns.char, NOW))
    assert(mailOf(ns.charKey):find("2d", 1, true), mailOf(ns.charKey))
    wow.outbox = { { 100, 5 } }
    SendMail("Alt", "", "")
    wow.fire("MAIL_SEND_SUCCESS")
    assert(mailOf("Alt"):find("30d", 1, true), mailOf("Alt"))
end)

---------------------------------------------------------------------------
-- What reading the inbox costs (a player's report of slow mail, 2026-12-23)

local function reads(fn)
    wow.inboxReads = 0
    fn()
    return wow.inboxReads
end
local function inboxUpdate() wow.fire("MAIL_INBOX_UPDATE") end
-- Runs the timers set since `from`, the mailbox's waits among them.
local function runSince(from)
    for i = from + 1, #wow.timers do wow.timers[i]() end
end

test("a mail isn't read further once all its attachments are met, wherever they sit", function()
    local ns = wow.load(FILES)
    wow.login(nil)
    for i = 1, 100 do wow.inbox[i] = { { 100, 1 } } end
    wow.fire("MAIL_SHOW")
    eq(reads(inboxUpdate), 100, "one slot each, not 16")
    eq(ns.char.mail[100], 100)
    -- Taking some leaves gaps: the ones after them still count.
    wow.inbox = { { [3] = { 100, 2 }, [9] = { 200, 4 } }, { [16] = { 300, 5 } }, { money = 5 } }
    wow.gameTime = wow.gameTime + 1
    eq(reads(inboxUpdate), 9 + 16)
    eq(ns.char.mail[100], 2)
    eq(ns.char.mail[200], 4)
    eq(ns.char.mail[300], 5)
    -- The take list, and the same mails read for it.
    wow.inboxReads = 0
    local _, n = ns.MailStacks(200)
    eq(n, 4)
    eq(wow.inboxReads, 9 + 16)
end)

test("a burst of inbox updates is read at once, then once more at its end", function()
    local ns = wow.load(FILES)
    wow.login(nil)
    wow.inbox = { { { 100, 5 } }, { { 200, 1 } } }
    wow.fire("MAIL_SHOW")
    local from = #wow.timers
    eq(reads(inboxUpdate), 2, "the first at once")
    table.remove(wow.inbox, 1)
    eq(reads(function() for _ = 1, 20 do inboxUpdate() end end), 0, "the rest wait")
    eq(#wow.timers, from + 1, "for one reading")
    eq(wow.delays[wow.timers[from + 1]], 0.5)
    eq(ns.char.mail[100], 5)
    wow.gameTime = wow.gameTime + 0.5
    eq(reads(function() runSince(from) end), 1)
    eq(ns.char.mail[100], nil, "the last update isn't lost")
    eq(ns.char.mail[200], 1)
    wow.gameTime = wow.gameTime + 0.5
    eq(reads(inboxUpdate), 1, "at once again after a pause")
    wow.inbox = {}
    inboxUpdate()
    eq(ns.char.mail[200], nil, "an emptied inbox doesn't wait")
end)

test("a waiting reading comes half a second after the last one, not after the update", function()
    wow.load(FILES)
    wow.login(nil)
    wow.inbox = { { { 100, 5 } } }
    wow.fire("MAIL_SHOW")
    inboxUpdate()
    wow.gameTime = wow.gameTime + 0.25
    local from = #wow.timers
    inboxUpdate()
    eq(wow.delays[wow.timers[from + 1]], 0.25)
end)

test("the mail window gone without MAIL_CLOSED: a waiting reading never wipes the mail", function()
    for _, gone in ipairs({ "none", "blank" }) do
        local ns = wow.load(FILES)
        wow.login(nil)
        wow.inbox = { { { 100, 5 }, days = 3 }, { { 200, 1 }, days = 9 } }
        wow.openMailbox()
        table.remove(wow.inbox, 1)
        local from = #wow.timers
        inboxUpdate()
        MailFrame:Hide()
        eq(ns.char.mail[100], nil, "settled as it hides")
        local expires = ns.char.mailExpires
        -- An update after it, then the inbox let go of before the wait ends.
        inboxUpdate() inboxUpdate()
        if gone == "none" then wow.inbox = {} else wow.blankInbox = true end
        wow.gameTime = wow.gameTime + 0.5
        runSince(from)
        eq(ns.char.mail[200], 1, gone)
        eq(ns.char.mailExpires, expires)
        wow.blankInbox = nil
    end
end)

test("closing the mailbox in a burst reads what was still waiting", function()
    local ns = wow.load(FILES)
    wow.login(nil)
    wow.inbox = { { { 100, 5 } }, { { 200, 1 } } }
    wow.fire("MAIL_SHOW")
    inboxUpdate()
    table.remove(wow.inbox, 1)
    local from = #wow.timers
    inboxUpdate()
    wow.fire("MAIL_CLOSED")
    eq(ns.char.mail[100], nil, "taken just before closing")
    eq(ns.char.mail[200], 1)
    eq(reads(function() wow.fire("MAIL_CLOSED") end), 0, "nothing left waiting")
    -- Opened again straight away, before the game has the inbox: the old wait reads nothing.
    wow.fire("MAIL_SHOW")
    eq(reads(function() runSince(from) end), 0)
    wow.inbox = { { { 300, 1 } } }
    inboxUpdate()
    eq(ns.char.mail[300], 1, "a new visit reads at once")
    eq(reads(function() wow.fire("MAIL_CLOSED") end), 0, "nothing waiting, nothing read")
end)

test("an inbox the game has let go of by closing isn't taken for an empty one", function()
    for _, gone in ipairs({ "none", "blank" }) do
        local ns = wow.load(FILES)
        wow.login(nil)
        wow.inbox = { { { 200, 1 } } }
        wow.fire("MAIL_SHOW")
        inboxUpdate()
        inboxUpdate() -- waiting
        if gone == "none" then wow.inbox = {} else wow.blankInbox = true end
        wow.fire("MAIL_CLOSED")
        eq(ns.char.mail[200], 1, gone)
        wow.blankInbox = nil
    end
end)
