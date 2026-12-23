-- Tests: taking an item out of the mailbox (MailTake.lua). Loaded by tests/run.lua.
-- A player's request (2026-12-09): 20+ Clam Meat (5503) over 17 pages of mail; the game hands
-- addons 100 of Clarissa's 161 mails (owner's probe).

local CLAM, LINEN = 5503, 2589

-- Ten mails: Clam Meat in mails 2 (slot 3), 4 (alone), 9 (cash on delivery) and 10 (alone,
-- page 2); the others hold linen.
function mtInbox()
    local inbox = {}
    for i = 1, 10 do inbox[i] = { { LINEN, 1 }, sender = "Trader " .. i, days = 10 + i } end
    inbox[2] = { { LINEN, 4 }, [3] = { CLAM, 5 }, sender = "Kadmai Moonwhisper", days = 2.5 }
    inbox[4] = { { CLAM, 7 }, sender = "Auction House", days = 29 }
    inbox[9] = { { CLAM, 20 }, sender = "Greedy Seller", cod = 5000 }
    inbox[10] = { { CLAM, 3 } }
    return inbox
end

function mtStart()
    local ns = wow.load(FILES)
    wow.ns = ns
    wow.login(nil)
    wow.inbox = mtInbox()
    wow.openMailbox()
    return ns
end

-- Runs the timers waiting at most `limit` seconds (all with none), keeping the others.
function mtRun(limit)
    local fns = wow.timers
    wow.timers = {}
    for _, fn in ipairs(fns) do
        if not limit or (wow.delays[fn] or 0) <= limit then fn() else wow.timers[#wow.timers + 1] = fn end
    end
end

-- The bags window's Mail view slot holding `id`.
function mtSlot(id)
    for _, b in ipairs(AltsForeverBagsFrame.slots) do
        if b:IsShown() and b.id == id then return b end
    end
end

function mtRows()
    local out = {}
    for _, row in ipairs(AltsForeverMailTakeFrame.rows) do
        if row:IsShown() then out[#out + 1] = row.count.text .. " " .. row.sender.text end
    end
    return table.concat(out, " | ")
end

function mtGlows()
    local mails, attach = wow.ns.MailGlowTextures()
    local a, b = {}, {}
    for i = 1, 7 do if mails[i] and mails[i]:IsShown() then a[#a + 1] = i end end
    for i = 1, 16 do if attach[i] and attach[i]:IsShown() then b[#b + 1] = i end end
    return table.concat(a, ","), table.concat(b, ",")
end

test("every stack of an item in the mail, with its mail, page and sender; cash on delivery not counted", function()
    local ns = mtStart()
    local list, left, shown, total = ns.MailStacks(CLAM)
    eq(#list, 4); eq(left, 15, "5 + 7 + 3: the 20 on cash on delivery left out")
    eq(shown, 10); eq(total, 10)
    eq(list[1].mail, 2); eq(list[1].slot, 3); eq(list[1].count, 5); eq(list[1].sender, "Kadmai Moonwhisper")
    eq(list[1].days, 2.5); eq(list[1].page, 1); eq(list[1].cod, nil)
    eq(list[3].cod, true)
    eq(list[4].page, 2, "mail 10: the game's inbox shows 7 a page")
    eq(ns.MailPages(list), "1, 2")
    -- The same list tables are used again, and shortened.
    wow.inbox = { { { CLAM, 1 } } }
    local again = ns.MailStacks(CLAM, list)
    eq(again, list); eq(#list, 1)
    -- More mail than the game hands over (100 of 161 on Clarissa).
    wow.inboxTotal = 161
    eq(select(4, ns.MailStacks(CLAM)), 161)
end)

test("at the mailbox, clicking an item in your Mail view lists its stacks; a row takes just that one", function()
    local ns = mtStart()
    ns.ShowBags(nil, "mail")
    local b = mtSlot(CLAM)
    b.scripts.OnEnter(b)
    assert(textOf(GameTooltip.lines):find("Click to find it in your mail", 1, true), textOf(GameTooltip.lines))
    b.scripts.OnClick(b)
    local f = AltsForeverMailTakeFrame
    eq(f:IsShown(), true)
    eq(f.id, CLAM)
    eq(mtRows(), "5 Kadmai Moonwhisper | 7 Auction House | |cff80808020|r |cff808080Greedy Seller (cash on delivery)|r | 3 Sender")
    eq(f.sub.text, "15 in your mail. Inbox pages: 1, 2")
    eq(f.all.text, "Take all (15)")
    -- Hover: the item, where the mail is, what a click does.
    local row = f.rows[2]
    row.scripts.OnEnter(row)
    eq(GameTooltip.itemID, CLAM)
    assert(textOf(GameTooltip.lines):find("Mail 4, page 1 of your inbox", 1, true), textOf(GameTooltip.lines))
    -- Take the Auction House stack: only that attachment is taken.
    row.scripts.OnClick(row)
    eq(table.concat(wow.takes, " "), "4:1")
    row.scripts.OnClick(row)
    eq(#wow.takes, 1, "nothing more while the inbox hasn't answered")
    wow.deliverMail()
    eq(mtRows(), "5 Kadmai Moonwhisper | |cff80808020|r |cff808080Greedy Seller (cash on delivery)|r | 3 Sender",
        "mail 4 emptied and gone; the list read again")
    eq(f.all.text, "Take all (8)")
    -- Taking from mail 2 leaves its linen.
    f.rows[1].scripts.OnClick(f.rows[1])
    eq(wow.takes[2], "2:3")
    wow.deliverMail()
    eq(wow.inbox[2][1][1], LINEN)
    -- A cash on delivery row takes nothing: that's paid in the game's own window.
    f.rows[1].scripts.OnEnter(f.rows[1])
    assert(textOf(GameTooltip.lines):find("Cash on delivery", 1, true), textOf(GameTooltip.lines))
    f.rows[1].scripts.OnClick(f.rows[1])
    eq(#wow.takes, 2)
    -- Shift-click still links it in chat; the mailbox closing closes the list.
    wow.closeMailbox()
    eq(f:IsShown(), false)
end)

test("no taking from someone else's Mail view, nor with the mailbox shut", function()
    local ns = wow.load(FILES)
    wow.ns = ns
    wow.login({ v = 2, chars = { ["Alt"] = alt("Alt", "WARRIOR", { mail = { [CLAM] = 4 } }) } })
    ns.char.mail = { [CLAM] = 15 }
    ns.ShowBags(nil, "mail")
    local b = mtSlot(CLAM)
    b.scripts.OnEnter(b)
    eq(textOf(GameTooltip.lines):find("Click to find it", 1, true), nil, "mailbox shut")
    b.scripts.OnClick(b)
    eq(AltsForeverMailTakeFrame, nil)
    wow.inbox = mtInbox()
    wow.openMailbox()
    ns.ShowBags("Alt", "mail")
    b = mtSlot(CLAM)
    b.scripts.OnEnter(b)
    eq(textOf(GameTooltip.lines):find("Click to find it", 1, true), nil, "their mail, not yours")
    b.scripts.OnClick(b)
    eq(AltsForeverMailTakeFrame, nil)
end)

test("Take all: one stack at a time, waiting for the inbox; cash on delivery left; how many taken", function()
    local ns = mtStart()
    ns.ShowMailTake(CLAM)
    local f = AltsForeverMailTakeFrame
    f.all.scripts.OnClick(f.all)
    eq(table.concat(wow.takes, " "), "2:3")
    eq(f.status.text, "Taking... 15 left")
    eq(f.all:IsEnabled(), false)
    mtRun(1); eq(#wow.takes, 1, "no second take before the answer")
    wow.deliverMail()
    eq(#wow.takes, 1, "a short pause after the answer")
    mtRun(1)
    eq(wow.takes[2], "4:1")
    wow.deliverMail(); mtRun(1)
    -- Mail 4 emptied and was deleted: mail 10 is now 9, after the cash on delivery one (8).
    eq(wow.takes[3], "9:1")
    wow.deliverMail(); mtRun(1)
    eq(#wow.takes, 3)
    eq(f.status.text, "Took 15.")
    eq(mtRows(), "|cff80808020|r |cff808080Greedy Seller (cash on delivery)|r")
    eq(f.all:IsEnabled(), false, "nothing left to take")
    eq(select(2, ns.MailTaking()), false)
end)

test("Take all stops when the bags are full, when nothing comes out, and says when more mail is to come", function()
    local ns = mtStart()
    ns.ShowMailTake(CLAM)
    local f = AltsForeverMailTakeFrame
    wow.bagsFull = true
    f.all.scripts.OnClick(f.all)
    wow.deliverMail()
    eq(f.status.text, "Inventory is full.", "the game's own words")
    eq(ns.MailTaking(), nil)
    mtRun()
    eq(#wow.takes, 1)
    -- No answer at all: given up, never asked for again while it may still come.
    wow.bagsFull = nil
    f.all.scripts.OnClick(f.all)
    eq(#wow.takes, 2)
    mtRun(); mtRun(); mtRun()
    eq(#wow.takes, 2)
    eq(f.status.text, "The mailbox didn't hand it over. Try again in a moment.")
    eq(ns.MailTaking(), nil)
    -- 161 mails, 100 handed over: the rest come in as mail is emptied.
    wow.pendingTakes = {}
    wow.inbox = { { { CLAM, 2 } } }
    wow.inboxTotal = 61
    wow.fire("MAIL_INBOX_UPDATE")
    ns.ShowMailTake(LINEN); ns.ShowMailTake(CLAM)
    eq(f.status.text, "60 more mails aren't loaded yet. The game brings them in as you empty mail.")
    f.all.scripts.OnClick(f.all)
    wow.deliverMail(); mtRun(1)
    eq(f.status.text, "Took 2. More mail comes in as you empty some: look again in a minute.")
end)

test("mails holding the item glow in the inbox, and the item in an open mail", function()
    local ns = mtStart()
    eq((mtGlows()), "", "nothing marked")
    -- Lit in the bags window (as from the search): mails 2 and 4 on page 1.
    ns.ShowBags(nil, "mail", CLAM)
    eq((mtGlows()), "2,4")
    InboxFrame.pageNum = 2
    InboxFrame:Update()
    eq((mtGlows()), "2,3", "page 2: mails 9 and 10")
    -- Open mail 2: its Clam Meat glows, not its linen.
    InboxFrame.pageNum = 1
    InboxFrame.openMailID = 2
    OpenMailFrame:Show()
    OpenMailFrame:Update()
    eq(select(2, mtGlows()), "3")
    -- The bags window closed: nothing marked; the take list marks its own item.
    AltsForeverBagsFrame:Hide()
    eq((mtGlows()), "")
    ns.ShowMailTake(CLAM)
    eq((mtGlows()), "2,4")
    AltsForeverMailTakeFrame:Hide()
    eq((mtGlows()), "")
    -- Another character's bags window marks nothing in yours.
    ns.db.chars["Alt"] = alt("Alt", "WARRIOR", { mail = { [CLAM] = 1 } })
    ns.ShowBags("Alt", "mail", CLAM)
    eq((mtGlows()), "")
end)

test("with the Gamepad UI on, the glows are made before the mailbox opens, never inside it", function()
    local ns = wow.load(FILES)
    wow.ns = ns
    wow.gamepadUI = true
    wow.login(nil)
    wow.inbox = mtInbox()
    wow.openMailbox()
    local mails = ns.MailGlowTextures()
    eq(next(mails), nil, "not made inside the open mailbox")
    wow.closeMailbox()
    SendMailFrame:Hide() -- the fake's send tab is shown from the start
    ns.PrebuildMail()
    mails = ns.MailGlowTextures()
    eq(#mails, 7)
    wow.openMailbox()
    ns.ShowBags(nil, "mail", CLAM)
    eq((mtGlows()), "2,4")
    eq(AltsForeverInboxButton:IsShown(), false, "no button in the inbox for the navigator")
    -- Back to mouse and keyboard: it shows at the next mailbox.
    wow.closeMailbox()
    wow.gamepadUI = false
    wow.openMailbox()
    eq(AltsForeverInboxButton:IsShown(), true)
end)

test("the inbox's own way in: our button opens your Mail view, which says what a click does", function()
    local ns = mtStart()
    local b = AltsForeverInboxButton
    eq(b:GetParent(), InboxFrame, "on the inbox tab only")
    eq(b:IsShown(), true)
    b.scripts.OnEnter(b)
    assert(textOf(GameTooltip.lines):find("Take from mail", 1, true), textOf(GameTooltip.lines))
    b.scripts.OnClick(b)
    eq(ns.BagsShownKey(), ns.charKey)
    eq(select(2, ns.BagsState()), "mail")
    local note = AltsForeverBagsFrame.note
    assert(note.text:find("Click an item", 1, true), note.text)
    -- Clicking an item there lists its stacks.
    local slot = mtSlot(CLAM)
    slot.scripts.OnClick(slot, "LeftButton")
    eq(AltsForeverMailTakeFrame:IsShown(), true)
    -- Away from the mailbox the note says it's the mailbox as last seen again.
    wow.closeMailbox()
    assert(note.text:find("last opened", 1, true), note.text)
    -- A second click on the button closes the Mail view.
    wow.openMailbox()
    b.scripts.OnClick(b)
    eq(AltsForeverBagsFrame:IsShown(), false)
end)

test("the game's mail window gone without MAIL_CLOSED: the list closes and nothing is taken", function()
    local ns = mtStart()
    ns.ShowMailTake(CLAM)
    local f = AltsForeverMailTakeFrame
    eq(f:IsShown(), true)
    MailFrame:Hide()
    eq(f:IsShown(), false, "closed with the mail window")
    eq(ns.MailboxOpen(), false)
    ns.ShowMailTake(CLAM)
    eq(f:IsShown(), false, "can't be opened again away from it")
    ns.TakeAllFromMail(CLAM)
    eq(#wow.takes, 0)
    -- Hidden without its OnHide reaching us: Take all still takes nothing, and the list goes.
    wow.openMailbox()
    ns.ShowMailTake(CLAM)
    MailFrame.shown = false
    f.all.scripts.OnClick(f.all)
    eq(#wow.takes, 0)
    eq(f:IsShown(), false)
    f:Show()
    f.rows[1].scripts.OnClick(f.rows[1])
    eq(#wow.takes, 0)
    eq(f:IsShown(), false)
end)

test("Take all counts what reaches the bags: emptied mail replaced by new mail with the item isn't a failure", function()
    local ns = mtStart()
    -- 200 mails, 3 loaded with 5 Clam Meat each; each emptied one lets in another the same.
    wow.inbox = { { { CLAM, 5 }, days = 29 }, { { CLAM, 5 }, days = 28 }, { { CLAM, 5 }, days = 27 } }
    wow.inboxTotal = 200
    wow.fire("MAIL_INBOX_UPDATE")
    ns.ShowMailTake(CLAM)
    local f = AltsForeverMailTakeFrame
    f.all.scripts.OnClick(f.all)
    for i = 1, 4 do
        wow.deliverMail()
        wow.inbox[#wow.inbox + 1] = { { CLAM, 5 }, days = 27 - i } -- the game brings in the next mail
        wow.fire("MAIL_INBOX_UPDATE")
        eq(ns.MailStacks(CLAM, {}) and select(2, ns.MailStacks(CLAM, {})), 15, "the inbox's count stays the same")
        mtRun(1)
        assert(not f.status.text:find("didn't hand it over", 1, true), f.status.text)
    end
    eq(#wow.takes, 5, "still taking")
    -- No more come in: the last three go, and every one taken is counted.
    for _ = 1, 3 do wow.deliverMail(); mtRun(1) end
    wow.deliverMail(); mtRun(1)
    eq(f.status.text, "Took 35. More mail comes in as you empty some: look again in a minute.")
end)

test("one stack clicked with no answer from the inbox: Take all comes back after the wait", function()
    local ns = mtStart()
    wow.itemNames[CLAM], wow.itemNames[LINEN] = "Clam Meat", "Linen Cloth" -- loaded: no refill of its own
    ns.ShowMailTake(CLAM)
    wow.timers = {} -- login's own
    local f = AltsForeverMailTakeFrame
    f.rows[1].scripts.OnClick(f.rows[1])
    eq(#wow.takes, 1)
    eq(#wow.timers, 1, "only the answer's wait: nothing else will refill the window")
    eq(f.all:IsEnabled(), false, "waiting for the inbox")
    wow.pendingTakes = {} -- the server never answers
    mtRun()
    eq(f.all:IsEnabled(), true, "no longer waiting")
    eq(select(2, ns.MailTaking()), false)
end)

test("right-click an item in your Mail view: Take some opens the list, Take all takes every stack at once", function()
    local ns = mtStart()
    wow.inbox[5] = { { 4306, 2 }, sender = "Trader 5", days = 15 }
    wow.openMailbox()
    ns.ShowBags(nil, "mail")
    local b = mtSlot(CLAM)
    b.scripts.OnEnter(b)
    assert(textOf(GameTooltip.lines):find("Right-click to take all of it at once.", 1, true), textOf(GameTooltip.lines))
    b.scripts.OnClick(b, "RightButton")
    local some, all = wow.menuItem("Take some..."), wow.menuItem("Take all (15)")
    eq(some ~= nil and all ~= nil, true)
    eq(some.enabled ~= false and all.enabled ~= false, true, "several stacks: both")
    -- Take some: the list, as a click.
    some.fn()
    eq(AltsForeverMailTakeFrame:IsShown(), true)
    eq(AltsForeverMailTakeFrame.id, CLAM)
    AltsForeverMailTakeFrame:Hide()
    -- Take all: straight away, no list; how it went said in chat.
    b.scripts.OnClick(b, "RightButton")
    wow.menuItem("Take all (15)").fn()
    eq(AltsForeverMailTakeFrame:IsShown(), false)
    eq(table.concat(wow.takes, " "), "2:3")
    b.scripts.OnClick(b, "RightButton")
    eq(wow.menu.items[2].text:find("Take all", 1, true), 1)
    eq(wow.menu.items[2].enabled, false, "not while taking")
    for _ = 1, 3 do wow.deliverMail(); mtRun(1) end
    eq(#wow.takes, 3)
    assert(wow.printed[#wow.printed]:find("Took 15.", 1, true), wow.printed[#wow.printed])
    -- One stack only: nothing to choose, so Take some is greyed.
    local silk = mtSlot(4306)
    silk.scripts.OnClick(silk, "RightButton")
    eq(wow.menuItem("Take some...").enabled, false)
    eq(wow.menuItem("Take all (2)").enabled ~= false, true)
    -- Another item's list open: Take all from the menu closes it, so its progress isn't
    -- shown under the other item, and says how it went in chat.
    ns.ShowMailTake(CLAM)
    eq(AltsForeverMailTakeFrame:IsShown(), true)
    silk.scripts.OnClick(silk, "RightButton")
    wow.menuItem("Take all (2)").fn()
    eq(AltsForeverMailTakeFrame:IsShown(), false)
    eq(wow.takes[#wow.takes], "4:1", "the silk mail, moved up as the emptied clam mail went")
    wow.deliverMail(); mtRun(1)
    assert(wow.printed[#wow.printed]:find("Took 2.", 1, true), wow.printed[#wow.printed])
    -- Not at the mailbox, or someone else's mail: no menu.
    wow.menu = nil
    wow.closeMailbox()
    silk = mtSlot(4306)
    if silk then silk.scripts.OnClick(silk, "RightButton") end
    eq(wow.menu, nil)
end)

-- Peer review, 2026-12-22.
test("an inbox update that isn't the take's answer sends nothing more", function()
    local ns = mtStart()
    wow.inbox = { { { CLAM, 5 } }, { { LINEN, 1 } }, { { CLAM, 2 } } }
    ns.ShowMailTake(CLAM)
    local f = AltsForeverMailTakeFrame
    f.all.scripts.OnClick(f.all)
    eq(table.concat(wow.takes, " "), "1:1")
    wow.fire("MAIL_INBOX_UPDATE") -- new mail, say
    wow.fire("BAG_UPDATE_DELAYED")
    mtRun(1)
    eq(#wow.takes, 1, "still waiting for the first")
    eq(select(2, ns.MailTaking()), true)
    wow.deliverMail(); mtRun(1)
    eq(wow.takes[2], "2:1", "the clams, not the linen that moved up")
    wow.deliverMail(); mtRun(1)
    eq(f.status.text, "Took 7.")
    eq(wow.inbox[1][1][1], LINEN)
end)

-- The server's answer in two halves, as they can come apart: out of the inbox, into the bags.
local function outOfMail(mail)
    table.remove(wow.inbox, mail)
    wow.fire("MAIL_INBOX_UPDATE")
end
local function intoBags(count)
    wow.fromMail[CLAM] = (wow.fromMail[CLAM] or 0) + count
    wow.fire("BAG_UPDATE_DELAYED")
end

test("a take's items reaching the bags late aren't taken for the next one's", function()
    local ns = mtStart()
    wow.inbox = { { { CLAM, 5 }, days = 20 }, { { CLAM, 5 }, days = 19 }, { { LINEN, 1 } } }
    ns.TakeAllFromMail(CLAM)
    outOfMail(1); mtRun(1)
    eq(table.concat(wow.takes, " "), "1:1 1:1", "the first has left the mail: on to the second")
    intoBags(5); mtRun(1) -- the first one's
    eq(select(2, ns.MailTaking()), true, "the second is still waited for")
    eq(#wow.takes, 2, "its place isn't asked for again: linen moves up into it")
    outOfMail(1); mtRun(1)
    eq(#wow.takes, 2); eq(ns.MailTaking(), nil)
    assert(wow.printed[#wow.printed]:find("Took 10.", 1, true), wow.printed[#wow.printed])
    -- The bags first: the stack still shows in the inbox, so its place is left alone.
    ns = mtStart()
    wow.inbox = { { { CLAM, 5 }, days = 20 }, { { CLAM, 5 }, days = 19 }, { { LINEN, 1 } } }
    ns.TakeAllFromMail(CLAM)
    intoBags(5); mtRun(1)
    eq(#wow.takes, 1)
    outOfMail(1); mtRun(1)
    eq(#wow.takes, 2)
    -- One row at a time does the same.
    ns = mtStart()
    wow.inbox = { { { CLAM, 5 }, days = 20 }, { { CLAM, 5 }, days = 19 }, { { LINEN, 1 } } }
    ns.ShowMailTake(CLAM)
    ns.TakeMailStack(ns.MailStacks(CLAM)[1])
    outOfMail(1)
    ns.TakeMailStack(ns.MailStacks(CLAM)[1])
    eq(#wow.takes, 2)
    intoBags(5)
    eq(select(2, ns.MailTaking()), true)
end)

test("a mail emptied now and deleted a moment later doesn't pass for the next row's take", function()
    local ns = mtStart()
    wow.inbox = { { { CLAM, 5 }, days = 20 }, { { CLAM, 5 }, days = 19 }, { { LINEN, 1 } } }
    ns.ShowMailTake(CLAM)
    ns.TakeMailStack(ns.MailStacks(CLAM)[1])
    wow.inbox[1] = { days = 20 } -- emptied, not gone yet
    wow.fire("MAIL_INBOX_UPDATE")
    ns.TakeMailStack(ns.MailStacks(CLAM)[1])
    eq(table.concat(wow.takes, " "), "1:1 2:1")
    outOfMail(1); intoBags(5) -- both the first one's
    eq(select(2, ns.MailTaking()), true, "the second hasn't come")
    outOfMail(1)
    eq(select(2, ns.MailTaking()), false)
end)

test("a mail emptied while another with the item loads in its place is known by its time left", function()
    local ns = mtStart()
    wow.inboxTotal = 200
    wow.inbox = { { { CLAM, 5 }, days = 20 } }
    ns.TakeAllFromMail(CLAM)
    wow.fire("MAIL_INBOX_UPDATE"); mtRun(1)
    eq(#wow.takes, 1)
    wow.inbox, wow.inboxTotal = { { { CLAM, 5 }, days = 19 } }, 199
    wow.fire("MAIL_INBOX_UPDATE"); mtRun(1)
    eq(#wow.takes, 2, "a new mail with as many")
    -- Pushed out of the loaded mail by a new one: no fewer in all, so only the bags can say.
    wow.inbox = { { { LINEN, 1 }, days = 30 } }
    wow.fire("MAIL_INBOX_UPDATE"); mtRun(1)
    eq(select(2, ns.MailTaking()), true)
    intoBags(5); mtRun(1)
    eq(select(2, ns.MailTaking()), true, "the first one's")
    intoBags(5); mtRun(1)
    eq(select(2, ns.MailTaking()), false)
end)

test("another stack of the item leaving the mail isn't the take's answer (peer review, 2026-12-23)", function()
    local ns = mtStart()
    wow.inbox = { { { CLAM, 5 } }, { { LINEN, 1 } }, { { CLAM, 5 } } }
    ns.TakeAllFromMail(CLAM)
    outOfMail(3); mtRun(1) -- expired, or sent back
    eq(table.concat(wow.takes, " "), "1:1", "the first is still there")
    eq(select(2, ns.MailTaking()), true)
    intoBags(5); mtRun(1) -- even with as many more in the bags
    eq(#wow.takes, 1)
    wow.fromMail[CLAM] = nil
    wow.deliverMail(); mtRun(1)
    eq(#wow.takes, 1); eq(wow.inbox[1][1][1], LINEN, "untouched")
    assert(wow.printed[#wow.printed]:find("Took 5.", 1, true), wow.printed[#wow.printed])
    -- The one before it goes: told apart by the time left, though ours has moved up.
    ns = mtStart()
    wow.inbox = { { { LINEN, 1 } }, { { CLAM, 5 }, days = 20 }, { { CLAM, 5 }, days = 19 }, { { LINEN, 2 } } }
    ns.ShowMailTake(CLAM)
    ns.TakeMailStack(ns.MailStacks(CLAM)[2])
    outOfMail(2)
    eq(select(2, ns.MailTaking()), true)
    intoBags(5)
    eq(select(2, ns.MailTaking()), true, "the inbox can tell: it's still there")
    outOfMail(2)
    eq(select(2, ns.MailTaking()), false)
    -- New mail on top while the one asked for stays.
    ns = mtStart()
    wow.inbox = { { { CLAM, 5 }, days = 20 }, { { LINEN, 1 } } }
    ns.TakeAllFromMail(CLAM)
    table.insert(wow.inbox, 1, { { CLAM, 5 }, days = 30 })
    wow.fire("MAIL_INBOX_UPDATE"); mtRun(1)
    eq(#wow.takes, 1)
end)

test("a neighbour told apart by its other attachments (peer review, 2026-12-23)", function()
    local ns = mtStart()
    wow.inbox = { { { CLAM, 5 } }, { { CLAM, 5 }, { LINEN, 9 } }, { { LINEN, 1 } } }
    ns.TakeAllFromMail(CLAM)
    outOfMail(2) -- sent back
    intoBags(5); mtRun(1) -- the first one's, before the inbox shows it gone
    eq(table.concat(wow.takes, " "), "1:1")
    eq(select(2, ns.MailTaking()), true)
    wow.fromMail[CLAM] = nil
    wow.deliverMail(); mtRun(1)
    eq(#wow.takes, 1); eq(wow.inbox[1][1][1], LINEN, "untouched")
    assert(wow.printed[#wow.printed]:find("Took 5.", 1, true), wow.printed[#wow.printed])
    -- Ours goes and that one moves up: it holds more than ours did, so no need of the bags.
    ns = mtStart()
    wow.inbox = { { { CLAM, 5 } }, { { CLAM, 5 }, { LINEN, 9 } }, { { LINEN, 1 } } }
    ns.TakeAllFromMail(CLAM)
    outOfMail(1); mtRun(1)
    eq(table.concat(wow.takes, " "), "1:1 1:1")
    -- The same above it.
    ns = mtStart()
    wow.inbox = { { { LINEN, 1 } }, { { CLAM, 5 }, { LINEN, 9 } }, { { CLAM, 5 } } }
    ns.ShowMailTake(CLAM)
    ns.TakeMailStack(ns.MailStacks(CLAM)[2])
    outOfMail(2); intoBags(5)
    eq(select(2, ns.MailTaking()), true)
    outOfMail(2)
    eq(select(2, ns.MailTaking()), false)
    -- Only worth it to say a stack is there: its own mail lost something else and a neighbour
    -- left, which isn't it gone.
    ns = mtStart()
    wow.inbox = { { { CLAM, 5 }, { LINEN, 9 } }, { { CLAM, 5 } } }
    ns.TakeAllFromMail(CLAM)
    wow.inbox[1][2] = nil
    outOfMail(2)
    eq(select(2, ns.MailTaking()), true)
    -- Its own stack leaving is no mark against its mail.
    ns = mtStart()
    wow.inbox = { { { CLAM, 5 }, { LINEN, 9 } } }
    ns.TakeAllFromMail(CLAM)
    wow.deliverMail()
    eq(select(2, ns.MailTaking()), false)
    -- Nor when one like it as it was turns up beside it.
    ns = mtStart()
    wow.inbox = { { { CLAM, 5 } } }
    ns.ShowMailTake(CLAM)
    ns.TakeMailStack(ns.MailStacks(CLAM)[1])
    wow.inbox = { {}, { { CLAM, 5 } } }
    wow.fire("MAIL_INBOX_UPDATE")
    eq(select(2, ns.MailTaking()), true, "that one, or a new one?")
    intoBags(5)
    eq(select(2, ns.MailTaking()), false)
end)

test("a stack replaced by one just like it, time left and all, can't be told from one still there: Take all stops", function()
    local ns = mtStart()
    wow.inboxTotal = 200
    wow.inbox = { { { CLAM, 5 }, days = 20 } }
    ns.TakeAllFromMail(CLAM)
    wow.inboxTotal = 199
    wow.fire("MAIL_INBOX_UPDATE")
    intoBags(5)
    eq(select(2, ns.MailTaking()), true)
    mtRun(); mtRun()
    eq(#wow.takes, 1, "never asked for twice"); eq(ns.MailTaking(), nil)
    assert(wow.printed[#wow.printed]:find("didn't hand it over", 1, true), wow.printed[#wow.printed])
    ns.TakeAllFromMail(CLAM)
    eq(#wow.takes, 2, "it can be pressed again")
end)

test("two mails too alike to tell apart: the bags decide, and with no sign from them it stops", function()
    local ns = mtStart()
    wow.inbox = { { { CLAM, 5 }, days = 20 }, { { CLAM, 5 }, days = 20 }, { { LINEN, 1 } } }
    ns.TakeAllFromMail(CLAM)
    outOfMail(1); mtRun(1)
    eq(#wow.takes, 1, "which of them went?")
    intoBags(5); mtRun(1)
    eq(#wow.takes, 2)
    outOfMail(1); mtRun(1)
    assert(wow.printed[#wow.printed]:find("Took 10.", 1, true), wow.printed[#wow.printed])
    -- What an earlier row's take brought, late, isn't theirs.
    ns = mtStart()
    wow.inbox = { { { CLAM, 5 }, days = 21 }, { { CLAM, 5 }, days = 20 }, { { CLAM, 5 }, days = 20 } }
    ns.ShowMailTake(CLAM)
    ns.TakeMailStack(ns.MailStacks(CLAM)[1]); outOfMail(1)
    ns.TakeMailStack(ns.MailStacks(CLAM)[1]); outOfMail(1)
    eq(#wow.takes, 2)
    intoBags(5)
    eq(select(2, ns.MailTaking()), true)
    intoBags(5)
    eq(select(2, ns.MailTaking()), false)
    ns = mtStart()
    wow.inbox = { { { CLAM, 5 }, days = 20 }, { { CLAM, 5 }, days = 20 }, { { LINEN, 1 } } }
    ns.TakeAllFromMail(CLAM)
    outOfMail(2)
    mtRun(); mtRun()
    eq(#wow.takes, 1); eq(ns.MailTaking(), nil)
    assert(wow.printed[#wow.printed]:find("didn't hand it over", 1, true), wow.printed[#wow.printed])
end)

test("a sender the game hasn't loaded, or an attachment it won't name, doesn't make the stack look gone", function()
    local ns = mtStart()
    wow.inboxTotal = 10
    wow.inbox = { { { CLAM, 5 }, sender = wow.SECRET }, { { LINEN, 1 } } }
    ns.TakeAllFromMail(CLAM)
    wow.inbox[1].sender = "Kadmai Moonwhisper"
    wow.inboxTotal = 9
    wow.fire("MAIL_INBOX_UPDATE")
    eq(select(2, ns.MailTaking()), true)
    wow.inbox[1][1] = { wow.SECRET, wow.SECRET }
    wow.fire("MAIL_INBOX_UPDATE")
    eq(select(2, ns.MailTaking()), true)
end)

test("mail whose charge the game won't tell, or that has one by now, is never taken", function()
    local ns = mtStart()
    wow.inbox = { { { CLAM, 5 }, cod = wow.SECRET }, { { CLAM, 6 } } }
    local list, left = ns.MailStacks(CLAM)
    eq(list[1].cod, true); eq(left, 6)
    ns.ShowMailTake(CLAM)
    local f = AltsForeverMailTakeFrame
    -- The mail changes between the list and the click: Take all, then a row.
    local asked = 0
    setmetatable(wow.inbox[2], { __index = function(_, k)
        if k ~= "cod" then return nil end
        asked = asked + 1
        return asked > 1 and 5000 or 0
    end })
    f.all.scripts.OnClick(f.all)
    eq(#wow.takes, 0, "a charge by the time it's taken")
    eq(f.status.text, "The mailbox didn't hand it over. Try again in a moment.")
    wow.inbox[2] = { { CLAM, 6 } }
    ns.ShowMailTake(CLAM); ns.ShowMailTake(CLAM)
    if not f:IsShown() then ns.ShowMailTake(CLAM) end
    wow.inbox[2].cod = 5000
    for _, row in ipairs(f.rows) do if row:IsShown() then row.scripts.OnClick(row) end end
    eq(#wow.takes, 0)
end)
test("marking mails reads each only until its attachments are met", function()
    local ns = wow.load(FILES)
    wow.ns = ns
    wow.login(nil)
    wow.inbox = { { { 1, 1 } }, { [2] = { CLAM, 1 }, [4] = { 1, 1 } }, { { 1, 1 }, [3] = { 2, 1 } }, { money = 5 } }
    wow.openMailbox()
    ns.ShowMailTake(CLAM)
    eq((mtGlows()), "2")
    wow.inboxReads = 0
    ns.MarkMail()
    eq(wow.inboxReads, 1 + 2 + 3)
end)

test("a burst of inbox updates fills the open list once at once and once at its end", function()
    local ns = wow.load(FILES)
    wow.ns = ns
    wow.itemNames[CLAM] = "Clam Meat" -- known, so the list doesn't look again for it
    wow.login(nil)
    for i = 1, 100 do wow.inbox[i] = { { i == 100 and CLAM or 1, 1 } } end
    wow.openMailbox()
    ns.ShowMailTake(CLAM)
    eq(mtRows(), "1 Sender")
    local scans, stacks = 0, ns.MailStacks
    ns.MailStacks = function(...) scans = scans + 1 return stacks(...) end
    wow.gameTime = wow.gameTime + 1
    local from = #wow.timers
    wow.inboxReads = 0
    wow.inbox[1][1][1] = CLAM
    for _ = 1, 20 do wow.fire("MAIL_INBOX_UPDATE") end
    eq(scans, 1, "the first at once")
    eq(mtRows(), "1 Sender | 1 Sender")
    wow.inbox[2][1] = { CLAM, 7 }
    wow.fire("MAIL_INBOX_UPDATE")
    eq(scans, 1)
    wow.gameTime = wow.gameTime + 0.5
    for i = from + 1, #wow.timers do wow.timers[i]() end
    eq(scans, 2)
    eq(mtRows(), "1 Sender | 7 Sender | 1 Sender", "the last change shows")
end)

test("a row of a list behind the inbox takes nothing: the list catches up instead", function()
    -- What moves up into the first mail's place: cash on delivery, or another sender's.
    for _, second in ipairs({ { { CLAM, 5 }, cod = 100, sender = "Bee" }, { { CLAM, 5 }, sender = "Bee" } }) do
        local ns = wow.load(FILES)
        wow.ns = ns
        wow.login(nil)
        wow.inbox = { { { CLAM, 5 }, sender = "Ada" }, second }
        wow.openMailbox()
        ns.ShowMailTake(CLAM)
        local row = AltsForeverMailTakeFrame.rows[1]
        table.remove(wow.inbox, 1)
        wow.fire("MAIL_INBOX_UPDATE")
        eq(row.sender.text, "Ada", "not shown yet")
        row.scripts.OnClick(row)
        eq(#wow.takes, 0)
        eq(row.sender.text:find("Bee") ~= nil, true, "now it is")
        row.scripts.OnClick(row)
        eq(#wow.takes, second.cod and 0 or 1, "and a click takes it, if it's free")
    end
end)

test("a stack that became cash on delivery without the inbox saying so isn't taken", function()
    local ns = wow.load(FILES)
    wow.ns = ns
    wow.login(nil)
    wow.inbox = { { { CLAM, 5 } } }
    wow.openMailbox()
    ns.ShowMailTake(CLAM)
    wow.inbox[1].cod = 100
    local row = AltsForeverMailTakeFrame.rows[1]
    row.scripts.OnClick(row)
    eq(#wow.takes, 0)
end)

test("a take's answer fills the list once, and the next row can be clicked straight after", function()
    for _, gap in ipairs({ 1, 0.1 }) do -- the inbox read at once, or waiting its turn
        local ns = wow.load(FILES)
        wow.ns = ns
        wow.itemNames[CLAM] = "Clam Meat"
        wow.login(nil)
        wow.inbox = { { { CLAM, 5 } }, { { CLAM, 7 } } }
        wow.openMailbox()
        ns.ShowMailTake(CLAM)
        local row = AltsForeverMailTakeFrame.rows[1]
        row.scripts.OnClick(row)
        local scans, stacks = 0, ns.MailStacks
        ns.MailStacks = function(...) scans = scans + 1 return stacks(...) end
        wow.gameTime = wow.gameTime + gap
        wow.deliverMail()
        eq(scans, 1, gap)
        eq(mtRows(), "7 Sender")
        row.scripts.OnClick(row)
        eq(#wow.takes, 2, gap)
    end
end)

-- The reading of the inbox (Mail.lua, at most twice a second) and the watch on a take, together.
test("while a take waits, other inbox changes show in the list, and are checked without reading every slot", function()
    local ns = mtStart()
    wow.itemNames[CLAM] = "Clam Meat"
    wow.inbox = {}
    for i = 1, 100 do wow.inbox[i] = { { CLAM, i }, days = 30 - i / 10 } end
    ns.ShowMailTake(CLAM)
    local f = AltsForeverMailTakeFrame
    f.rows[1].scripts.OnClick(f.rows[1])
    eq(#wow.takes, 1)
    wow.gameTime = wow.gameTime + 1
    wow.inbox[2][1][2] = 77 -- changed under us; the take hasn't come
    wow.inboxReads = 0
    wow.fire("MAIL_INBOX_UPDATE")
    eq(select(2, ns.MailTaking()), true)
    assert(mtRows():find("77 ", 1, true), mtRows())
    assert(wow.inboxReads <= 600, wow.inboxReads)
    -- Again at once: only the watch on the take reads, each attachment once.
    wow.inboxReads = 0
    wow.fire("MAIL_INBOX_UPDATE")
    assert(wow.inboxReads <= 100, wow.inboxReads)
    -- What changed in between shows when the waiting reading comes, though no update follows it.
    wow.inbox[3][1][2] = 88
    wow.fire("MAIL_INBOX_UPDATE")
    assert(not mtRows():find("88 ", 1, true), "not yet")
    wow.gameTime = wow.gameTime + 0.5
    mtRun(1)
    eq(select(2, ns.MailTaking()), true)
    assert(mtRows():find("88 ", 1, true), mtRows())
end)

test("a stack unreadable for a moment isn't gone while the header still counts it (peer review, 2026-12-23)", function()
    for _, hide in ipairs({ "id", "count", "both", "header" }) do
        local ns = mtStart()
        wow.inbox = { { { CLAM, 5 } }, { { LINEN, 1 } } }
        ns.TakeAllFromMail(CLAM)
        eq(#wow.takes, 1)
        -- Hidden for one update, still counted in the header.
        if hide == "header" then
            wow.blankMail = 1
        else
            wow.inbox[1][1] = { hide == "count" and CLAM or nil, hide == "id" and 5 or nil }
        end
        wow.fire("MAIL_INBOX_UPDATE")
        wow.blankMail = nil
        wow.inbox[1][1] = { CLAM, 5 }
        mtRun(1)
        eq(#wow.takes, 1, "asked for once"); eq(select(2, ns.MailTaking()), true)
        wow.deliverMail(); mtRun(1)
        eq(#wow.takes, 1); eq(wow.inbox[1][1][1], LINEN, "untouched")
    end
end)
