-- Alts Forever: taking an item out of the mailbox. While the mailbox is open, clicking an
-- item in the bags window's Mail view (your own) opens a list of every stack of it in your
-- mail, one row per mail with its sender, time left and inbox page; a row takes that stack
-- as a click on it in the open mail would, leaving the mail's other attachments, and Take all
-- takes them one after another. Mails holding the item glow in the inbox, and the item glows
-- in an open mail; also for the item lit in the bags window, as from the search.
-- A player's request (2026-12-09): 20+ Clam Meat spread over 17 pages of mail, sharing its icon
-- with other items. Owner's probe on Clarissa the same day: GetInboxNumItems() = 100, 161, so
-- the game hands addons up to 100 mails; the rest come in as mail is emptied (the game's inbox
-- asks for them itself, Blizzard_MailFrame InboxMixin:Update -> RefreshInbox).
local ADDON, ns = ...
if ns.disabled then return end -- another copy of Alts Forever is running (Core.lua)
local L = ns.L

local GetInboxNumItems, GetInboxHeaderInfo, GetInboxItem = GetInboxNumItems, GetInboxHeaderInfo, GetInboxItem
local issecretvalue = issecretvalue or function() return false end
local ceil, floor, max, min, type, tostring = math.ceil, math.floor, math.max, math.min, type, tostring

local MAX_RECEIVE = ATTACHMENTS_MAX_RECEIVE or 16
local PER_PAGE = INBOXITEMS_TO_DISPLAY or 7
local DAY = 86400
local STEP_DELAY = 0.3   -- after the inbox answers a take, before the next one
local ANSWER_WAIT = 5    -- no sign of it by then: stop, as it may still be on its way
local GREY = "|cff808080"

local function Plain(x)
    if issecretvalue(x) then return nil end
    return x
end

---------------------------------------------------------------------------
-- The stacks in the inbox (no UI; tested)
---------------------------------------------------------------------------

-- Every stack of `id` in the mail the game has loaded, in inbox order, into `out` (entries
-- reused): { mail, slot, count, sender, days, cod, page }. Returns the list, how many can be
-- taken (cash on delivery left out: that's paid in the game's own window), the mails loaded
-- and the mails there are in all.
function ns.MailStacks(id, out)
    out = out or {}
    local n, takeable = 0, 0
    local shown, total = GetInboxNumItems()
    shown = Plain(shown) or 0
    total = Plain(total) or shown
    for i = 1, shown do
        local _, _, sender, _, _, cod, days, attached = GetInboxHeaderInfo(i)
        attached = Plain(attached)
        if attached and attached ~= 0 then
            -- Free only if the game says so: a charge it won't tell is taken for one.
            local free = Plain(cod) == 0
            local left = ns.AttachmentCount(attached) -- stop once they're all met (Mail.lua)
            for a = 1, MAX_RECEIVE do
                local _, itemID, _, count = GetInboxItem(i, a)
                itemID, count = Plain(itemID), Plain(count)
                if itemID == id and count then
                    n = n + 1
                    local e = out[n] or {}
                    out[n] = e
                    e.mail, e.slot, e.count, e.page = i, a, count, ceil(i / PER_PAGE)
                    e.sender, e.days = Plain(sender), Plain(days)
                    e.cod = not free or nil
                    if not e.cod then takeable = takeable + count end
                end
                if itemID then
                    left = left - 1
                    if left <= 0 then break end
                end
            end
        end
    end
    for k = n + 1, #out do out[k] = nil end
    return out, takeable, shown, total
end

-- "3, 7, 12": the inbox pages a list from ns.MailStacks is on.
function ns.MailPages(list)
    local pages, last = {}, nil
    for _, e in ipairs(list) do
        if e.page ~= last then
            pages[#pages + 1] = tostring(e.page)
            last = e.page
        end
    end
    return table.concat(pages, ", ")
end

-- Whether mail `index` holds `id`.
local function MailHas(index, id)
    local attached = Plain((select(8, GetInboxHeaderInfo(index))))
    if not attached or attached == 0 then return false end
    local left = ns.AttachmentCount(attached)
    for a = 1, MAX_RECEIVE do
        local _, itemID = GetInboxItem(index, a)
        itemID = Plain(itemID)
        if itemID == id then return true end
        if itemID then
            left = left - 1
            if left <= 0 then return false end
        end
    end
    return false
end

---------------------------------------------------------------------------
-- Taking
---------------------------------------------------------------------------
local win, Fill
local mailOpen = false
local job          -- the item Take all is working through
local waiting      -- a take has gone out and nothing shows it came yet
local tick = 0     -- numbers the timers: only the latest acts
-- What the takes of an item so far brought, so one's items reaching the bags late never pass
-- for the next one's (peer review, 2026-12-22). Begun again when nothing has been taken for a
-- while (Ledger).
local sentId       -- the item
local sentMail, sentSlot, sentCount -- the stack the take under way is for
local credited = 0 -- how many the takes before it brought
local startHave    -- how many were in the bags before the first (nil: unreadable)
local sentTotal    -- mails in the inbox, counting those not loaded, when it went
local sentAt = 0   -- when it went, or came
local taken = 0    -- how many this Take all has brought
local status       -- the window's line under the rows
local scratch = {}
local before, now = {}, {} -- the inbox when the take went, and as it is (Snapshot)
local stale = false -- the inbox has changed since the list was filled (ns.InboxWaits)

-- At a mailbox: MAIL_SHOW came and the game's mail window still shows. The window is checked
-- too: a player could still press Take all after walking away from the mailbox (owner,
-- 2026-12-09), so its going counts whether or not MAIL_CLOSED reached us.
local function Open()
    if not mailOpen then return false end
    local mf = MailFrame
    if mf and mf.IsShown and not mf:IsShown() then return false end
    return true
end

-- How many of `id` the bags hold, nil if the game won't say. A take worked if this rose: the
-- inbox's own count can't tell, as emptying a mail can bring in a new one holding the item
-- (more than 100 mails; Codex review 2026-12-09).
local function Have(id)
    local count = C_Item and C_Item.GetItemCount
    if not count then return nil end
    local ok, n = pcall(count, id, false, false, true)
    n = ok and Plain(n)
    return type(n) == "number" and n or nil
end

local function Refresh()
    if win and win:IsShown() then Fill() end
    if ns.MarkMail then ns.MarkMail() end
end

local function Stop(text)
    job, waiting = nil, false
    tick = tick + 1
    status = text
    -- Take all from the bags window's right-click menu: no list showing to say how it went.
    if text and not (win and win:IsShown()) then ns.Print(text) end
    Refresh()
end

-- The loaded inbox into `s`: s.n mails, each one's sender, subject and days left, and its
-- attachments as itemID * 1000 + count, MAX_RECEIVE to a mail (0 = none, -1 = the game won't
-- say). Only while taking.
local function Snapshot(s)
    local shown, total = GetInboxNumItems()
    s.n = Plain(shown) or 0
    s.total = Plain(total) or s.n
    for i = 1, s.n do
        local _, _, sender, subject, _, _, days, attached = GetInboxHeaderInfo(i)
        s.sender[i], s.subject[i], s.days[i] = Plain(sender) or false, Plain(subject) or false, Plain(days) or false
        local any = issecretvalue(attached) or (attached and attached ~= 0)
        -- Stops asking once every attachment is met, as the other readers (Mail.lua).
        local left = any and ns.AttachmentCount(Plain(attached)) or 0
        for a = 1, MAX_RECEIVE do
            local stack = 0
            if left > 0 then
                local _, itemID, _, count = GetInboxItem(i, a)
                if issecretvalue(itemID) or issecretvalue(count) then
                    stack = -1
                elseif itemID and count then
                    stack, left = itemID * 1000 + count, left - 1
                end
            end
            s.stacks[(i - 1) * MAX_RECEIVE + a] = stack
        end
        -- Fewer met than the header says it has: the empty ones may only be unreadable for a
        -- moment, which mustn't pass for the stack having left (peer review, 2026-12-23). The
        -- same for a header with nothing in it, not even the days left.
        if left > 0 and type(Plain(attached)) == "number" or days == nil then
            for a = (i - 1) * MAX_RECEIVE + 1, i * MAX_RECEIVE do
                if s.stacks[a] == 0 then s.stacks[a] = -1 end
            end
        end
    end
end
for _, s in ipairs({ before, now }) do s.sender, s.subject, s.days, s.stacks = {}, {}, {}, {} end

-- Whether mail `j` now can be mail `i` from before: the same sender, subject and time left
-- (within the seconds a take may be waited for; what isn't known fits anything), and nothing
-- in it that wasn't there. Returns what that's worth: MAIL, and one more if nothing else has
-- left it either (the stack asked for aside).
local NEAR = (ANSWER_WAIT + 2) / DAY
local MAIL = 1000 -- more than the mails the game loads
local function SameMail(i, j)
    local d, e = before.days[i], now.days[j]
    if d and e and (d - e > NEAR or e - d > NEAR) then return false end
    local x, y = before.sender[i], now.sender[j]
    if x and y and x ~= y then return false end
    x, y = before.subject[i], now.subject[j]
    if x and y and x ~= y then return false end
    local worth = MAIL + 1
    for a = 1, MAX_RECEIVE do
        local was, is = before.stacks[(i - 1) * MAX_RECEIVE + a], now.stacks[(j - 1) * MAX_RECEIVE + a]
        if is ~= was and is ~= -1 and was ~= -1 then
            if is ~= 0 then return false end
            if not (i == sentMail and a == sentSlot) then worth = MAIL end
        end
    end
    return worth
end

-- above[j]: the most (as SameMail counts) mails before the one taken from that can be matched, in order, with the
-- first j there are now; below[j]: the same for those after it with the ones from j on.
local above, below = {}, {}
local function Match()
    local n = now.n
    for j = 0, n + 1 do above[j], below[j] = 0, 0 end
    for i = 1, sentMail - 1 do
        local diagonal = 0
        for j = 1, n do
            local was = above[j]
            above[j] = max(was, above[j - 1], diagonal + (SameMail(i, j) or 0))
            diagonal = was
        end
    end
    for i = before.n, sentMail + 1, -1 do
        local diagonal = 0
        for j = n, 1, -1 do
            local was = below[j]
            below[j] = max(was, below[j + 1], diagonal + (SameMail(i, j) or 0))
            diagonal = was
        end
    end
end

-- What became of the very stack asked for: "gone", "there" or "unsure". The inbox as it was is
-- lined up with the inbox as it is, once taking the stack as still there and once as gone;
-- whichever leaves more mails in place is what happened. Another stack of the item leaving
-- (its mail expired or sent back, say) is so never taken for this one (peer review,
-- 2026-12-23). Neither better: mails too alike to tell apart, next to each other. As many
-- either way, but only with it gone must other attachments have left too: it's there. The
-- other way round isn't enough to say it's gone. One that leaves as another just like it,
-- time left and all, loads in its place reads as still there: Take all then stops, taking
-- nothing wrong, and can be pressed again.
local function Fate()
    Match()
    local stack = sentId * 1000 + sentCount
    local there, gone, vanished = -1, -1, -1 -- no such mail
    for j = 0, now.n do
        vanished = max(vanished, above[j] + below[j + 1])
        local worth = j > 0 and SameMail(sentMail, j)
        if worth then
            local is, fit = now.stacks[(j - 1) * MAX_RECEIVE + sentSlot], above[j - 1] + worth + below[j + 1]
            if is == stack or is == -1 then there = max(there, fit) else gone = max(gone, fit) end
        end
    end
    if there > gone and there > vanished then return "there" end
    there, gone, vanished = floor(there / MAIL), floor(gone / MAIL), floor(vanished / MAIL)
    if gone > there and gone >= vanished then return "gone" end
    -- The whole mail gone: then there are fewer in all. If not, it may only have been pushed
    -- out of those the game has loaded.
    if vanished > there and now.total < sentTotal then return "gone" end
    return "unsure"
end

-- Whether the take sent has come. The bags count only where the inbox can't tell, and must
-- hold what every take of the item so far was for: while the inbox still shows the stack,
-- taking the next would ask for the same place twice, and get whatever has moved up into it.
-- Nor is any other inbox update (new mail arriving, say) an answer.
local function Came()
    Snapshot(now)
    local fate = Fate()
    if fate == "there" then return false end
    local due = credited + sentCount
    if fate == "unsure" then
        local have = Have(sentId)
        if not (have and startHave and have - startHave >= due) then return false end
    end
    credited, sentAt = due, time()
    if job then taken = taken + sentCount end
    return true
end

-- Starts the count again for another item, or once the last take's items have had time to
-- reach the bags (what's sold or used since would throw it out).
local function Ledger(id)
    if sentId == id and time() - sentAt <= ANSWER_WAIT then return end
    sentId, credited, startHave = id, 0, Have(id)
end

-- The stack is read again right before it's taken: still that item and that many, in a mail
-- the game says is free. False (nothing sent) if not.
local function Send(id, mail, slot, count)
    local _, itemID, _, n = GetInboxItem(mail, slot)
    local _, _, _, _, _, cod = GetInboxHeaderInfo(mail)
    if Plain(itemID) ~= id or Plain(n) ~= count or Plain(cod) ~= 0 then return false end
    Snapshot(before)
    sentMail, sentSlot, sentCount, sentTotal, sentAt = mail, slot, count, before.total, time()
    waiting = true
    tick = tick + 1
    local mine = tick
    TakeInboxItem(mail, slot)
    -- No sign of it: stop rather than ask again, as both could still be answered.
    if C_Timer then
        C_Timer.After(ANSWER_WAIT, function()
            if tick ~= mine or not waiting then return end
            waiting = false
            if Came() then
                if job then ns.MailTakeStep() else Refresh() end
            else
                Stop(L["The mailbox didn't hand it over. Try again in a moment."])
            end
        end)
    end
    return true
end

-- One step of Take all: the first stack that can be taken, if there's one.
function ns.MailTakeStep()
    if not job or waiting then return end
    if not Open() then return Stop(nil) end
    local list, left, shown, total = ns.MailStacks(job, scratch)
    local e
    for _, s in ipairs(list) do
        if not s.cod then e = s; break end
    end
    if not e then
        if total > shown then
            return Stop(L["Took %d. More mail comes in as you empty some: look again in a minute."]:format(taken))
        end
        return Stop(L["Took %d."]:format(taken))
    end
    status = L["Taking... %d left"]:format(left)
    if not Send(job, e.mail, e.slot, e.count) then
        return Stop(L["The mailbox didn't hand it over. Try again in a moment."])
    end
    Refresh()
end

-- Takes every stack of `id` that can be taken, one after another.
function ns.TakeAllFromMail(id)
    if not Open() then if win then win:Hide() end return end
    if waiting then return end
    -- Started from the bags window's menu with another item's list open: that list goes, so
    -- this one's progress isn't shown under its name (peer review 2026-12-13).
    if win and win:IsShown() and win.id ~= id then win:Hide() end
    job, taken = id, 0
    Ledger(id)
    ns.MailTakeStep()
end

-- Takes one stack (an entry from ns.MailStacks), if it's still where it was.
function ns.TakeMailStack(e)
    if not Open() then if win then win:Hide() end return end
    if waiting or job or e.cod then return end
    -- The mails may have moved up since: the row could be another sender's stack by now (peer
    -- review, 2026-12-23). The list as it is, and the player picks again.
    if stale then return Refresh() end
    local id = win and win.id or Plain((select(2, GetInboxItem(e.mail, e.slot))))
    if id then Ledger(id) end
    if id and Send(id, e.mail, e.slot, e.count) then status = nil end
    Refresh()
end

function ns.MailTaking() return job, waiting end

---------------------------------------------------------------------------
-- The window
---------------------------------------------------------------------------
local WIDTH, ROW_H, ROWS, TOP = 340, 22, 8, 64
local rows, list = {}, {}
local offset = 0

local function Expiry(days)
    if not days then return "" end
    local left = days * DAY
    return ns.ExpiryColor(left) .. ns.ExpiryText(left) .. "|r"
end

local function RowEnter(row)
    local e = row.entry
    if not e then return end
    GameTooltip:SetOwner(row, "ANCHOR_RIGHT")
    if win.id and GameTooltip.SetItemByID then GameTooltip:SetItemByID(win.id) end
    GameTooltip:AddLine(" ")
    GameTooltip:AddLine(L["Mail %d, page %d of your inbox"]:format(e.mail, e.page), 1, 1, 1)
    if e.cod then
        GameTooltip:AddLine(L["Cash on delivery: open this mail in the mailbox to pay for it and take it."], 1, 0.5, 0.25, true)
    else
        GameTooltip:AddLine(L["Click to take this stack."], 0.6, 0.8, 1)
    end
    GameTooltip:Show()
end

local function MakeRow(i)
    local row = CreateFrame("Button", nil, win)
    row:SetSize(WIDTH - 50, ROW_H)
    row:SetPoint("TOPLEFT", win, "TOPLEFT", 16, -TOP - (i - 1) * ROW_H)
    local hl = row:CreateTexture(nil, "HIGHLIGHT")
    hl:SetAllPoints()
    hl:SetColorTexture(1, 1, 1, 0.08)
    row.count = row:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
    row.count:SetPoint("LEFT", row, "LEFT", 0, 0)
    row.count:SetWidth(36)
    row.count:SetJustifyH("RIGHT")
    ns.SkinText(row.count)
    row.sender = row:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
    row.sender:SetPoint("LEFT", row.count, "RIGHT", 10, 0)
    row.sender:SetWidth(150)
    row.sender:SetJustifyH("LEFT")
    if row.sender.SetWordWrap then row.sender:SetWordWrap(false) end
    ns.SkinText(row.sender)
    row.when = row:CreateFontString(nil, "OVERLAY", ns.Font("GameFontHighlightSmall"))
    row.when:SetPoint("RIGHT", row, "RIGHT", -4, 0)
    row.when:SetJustifyH("RIGHT")
    ns.SkinText(row.when)
    row:SetScript("OnEnter", RowEnter)
    row:SetScript("OnLeave", function() GameTooltip:Hide() end)
    row:SetScript("OnClick", function(self)
        if self.entry then ns.TakeMailStack(self.entry) end
    end)
    rows[i] = row
    return row
end

local function ItemTitle(id)
    local name = C_Item.GetItemNameByID and C_Item.GetItemNameByID(id)
    if type(name) ~= "string" or issecretvalue(name) then
        if C_Item.RequestLoadItemDataByID then C_Item.RequestLoadItemDataByID(id) end
        return L["Item %d"]:format(id), true
    end
    local q = C_Item.GetItemQualityByID and C_Item.GetItemQualityByID(id)
    local color = q and ITEM_QUALITY_COLORS and ITEM_QUALITY_COLORS[q]
    if color and color.hex then return color.hex .. name .. "|r" end
    return name
end

Fill = function()
    if not win then return end
    local id = win.id
    local _, left, shown, total = ns.MailStacks(id, list)
    stale = false
    local title, missing = ItemTitle(id)
    win.icon:SetTexture(C_Item.GetItemIconByID(id) or "Interface\\Icons\\INV_Misc_QuestionMark")
    win.name:SetText(title)
    if #list == 0 then
        win.sub:SetText(L["None left in your mail."])
    else
        win.sub:SetText(L["%d in your mail. Inbox pages: %s"]:format(left, ns.MailPages(list)))
    end
    offset = max(0, min(offset, #list - ROWS))
    for i = 1, ROWS do
        local row = rows[i]
        local e = list[i + offset]
        row.entry = e
        if e then
            row.count:SetText(e.cod and (GREY .. e.count .. "|r") or e.count)
            local who = e.sender or L["Unknown sender"]
            row.sender:SetText(e.cod and (GREY .. who .. " (" .. L["cash on delivery"] .. ")|r") or who)
            row.when:SetText(L["page %d"]:format(e.page) .. "  " .. Expiry(e.days))
            row:Show()
        else
            row:Hide()
        end
    end
    win.up:SetEnabled(offset > 0)
    win.down:SetEnabled(offset + ROWS < #list)
    win.up:SetShown(#list > ROWS); win.down:SetShown(#list > ROWS)
    win.all:SetText(L["Take all (%d)"]:format(left))
    win.all:SetEnabled(left > 0 and not job and not waiting)
    local line = status
    if not line and total > shown then
        line = L["%d more mails aren't loaded yet. The game brings them in as you empty mail."]:format(total - shown)
    end
    win.status:SetText(line or "")
    if missing and C_Timer then
        C_Timer.After(1, function() if win:IsShown() then Fill() end end)
    end
end

local function CreateWindow()
    local f = ns.NewWindow("AltsForeverMailTakeFrame")
    win = f
    f.rows = rows
    f:SetSize(WIDTH, TOP + ROWS * ROW_H + 76)
    f:SetFrameStrata("HIGH")
    f:SetToplevel(true)
    f:HookScript("OnShow", f.Raise)
    f:SetMovable(true)
    f:EnableMouse(true)
    f:RegisterForDrag("LeftButton")
    f:SetScript("OnDragStart", f.StartMoving)
    ns.TrackWindow(f, "mailtake", false, ns.BesideMail)
    f:SetClampedToScreen(true)
    f:EnableMouseWheel(true)
    f:SetScript("OnMouseWheel", function(_, delta)
        offset = max(0, offset - delta * 3)
        Fill()
    end)
    local title = f.TitleText or f:CreateFontString(nil, "OVERLAY", "GameFontNormal")
    if not f.TitleText then title:SetPoint("TOP", 0, -6) end
    title:SetText(L["Take from mail"])
    f.icon = f:CreateTexture(nil, "ARTWORK")
    f.icon:SetSize(28, 28)
    f.icon:SetPoint("TOPLEFT", f, "TOPLEFT", 16, -30)
    f.icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
    f.name = f:CreateFontString(nil, "OVERLAY", "GameFontNormal")
    f.name:SetPoint("TOPLEFT", f.icon, "TOPRIGHT", 8, -1)
    f.name:SetWidth(WIDTH - 70)
    f.name:SetJustifyH("LEFT")
    ns.SkinText(f.name)
    f.sub = f:CreateFontString(nil, "OVERLAY", ns.Font("GameFontHighlightSmall"))
    f.sub:SetPoint("TOPLEFT", f.name, "BOTTOMLEFT", 0, -3)
    f.sub:SetWidth(WIDTH - 70)
    f.sub:SetJustifyH("LEFT")
    ns.SkinText(f.sub)
    -- Every row made now, with the window: the controller navigator rebuilds a shown window
    -- from the code that creates a frame in it (Gamepad.lua).
    for i = 1, ROWS do MakeRow(i):Hide() end
    f.up = ns.PageButton(f, true, function() offset = max(0, offset - ROWS); Fill() end)
    f.up:SetPoint("TOPRIGHT", f, "TOPRIGHT", -10, -TOP)
    f.down = ns.PageButton(f, false, function() offset = offset + ROWS; Fill() end)
    f.down:SetPoint("TOPRIGHT", f, "TOPRIGHT", -10, -TOP - ROWS * ROW_H + 20)
    f.all = CreateFrame("Button", nil, f, "UIPanelButtonTemplate")
    f.all:SetSize(130, 22)
    f.all:SetPoint("BOTTOMLEFT", f, "BOTTOMLEFT", 14, 38)
    f.all:SetScript("OnClick", function() ns.TakeAllFromMail(f.id) end)
    f.all:SetScript("OnEnter", function(self)
        GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
        GameTooltip:AddLine(L["Take all"])
        GameTooltip:AddLine(L["Takes every stack above, one at a time, leaving the mails' other items. Cash on delivery mail is left for you to pay in the mailbox."], 1, 1, 1, true)
        GameTooltip:Show()
    end)
    f.all:SetScript("OnLeave", function() GameTooltip:Hide() end)
    ns.SkinButton(f.all)
    f.status = f:CreateFontString(nil, "OVERLAY", ns.Font("GameFontHighlightSmall"))
    f.status:SetPoint("BOTTOMLEFT", f, "BOTTOMLEFT", 16, 12)
    f.status:SetWidth(WIDTH - 32)
    f.status:SetJustifyH("LEFT")
    ns.SkinText(f.status)
    f:HookScript("OnHide", function()
        if job then Stop(nil) end
        f.id = nil
        if ns.MarkMail then ns.MarkMail() end
    end)
    ns.EscapeCloses(f)
    ns.SkinWindow(f)
    f:Hide()
    ns.GamepadWindow(f)
    ns.ScaleWindow(f)
end

-- Opens the list for `id` (an item ID); only while the mailbox is open.
function ns.ShowMailTake(id)
    if not Open() or not id then return end
    if not win then CreateWindow() end
    if win.id ~= id then
        if job then Stop(nil) end
        status, offset = nil, 0
    end
    win.id = id
    Fill()
    if not win:IsShown() then
        ns.PlaceWindow(win)
        win:Show()
    end
    win:Raise()
    ns.MarkMail()
end

function ns.MailboxOpen() return Open() end

---------------------------------------------------------------------------
-- Glows in the game's inbox
---------------------------------------------------------------------------
local inboxGlow, openGlow
local mailGlows, attachGlows = {}, {}

local function Glow(holder, button)
    local t = holder:CreateTexture(nil, "OVERLAY")
    t:SetTexture("Interface\\Buttons\\UI-ActionButton-Border")
    t:SetBlendMode("ADD")
    local w = button and button.GetWidth and button:GetWidth()
    if type(w) ~= "number" or issecretvalue(w) or w <= 0 then w = 37 end
    t:SetSize(w * 1.8, w * 1.8)
    t:SetPoint("CENTER", button, "CENTER", 0, 0)
    t:Hide()
    return t
end

-- Made with the mailbox closed while the Gamepad UI is on (ns.PrebuildMail), else at the first
-- MAIL_SHOW: a frame made inside the open mailbox makes the controller navigator rebuild it from
-- our code (Mail.lua's note on ns.PrebuildMail).
-- The way in from the game's inbox (owner, 2026-12-09: taking from mail was hard to find):
-- our logo in the mail window's title bar, left of its close button, on the inbox tab only.
-- It opens your Mail view in the bags window, where clicking an item lists its stacks.
-- Hidden with the Gamepad UI on: inside the inbox the navigator would make it a stop among the
-- mails, as the button once put in Blizzard's bags did (removed for working badly with a
-- controller, 2026-11-20); there the Bags and bank binding opens the Mail view.
local ICON = "Interface\\AddOns\\" .. ADDON .. "\\media\\icon.tga"

local function InboxEnter(b)
    GameTooltip:SetOwner(b, "ANCHOR_BOTTOM")
    GameTooltip:AddLine("Alts Forever")
    GameTooltip:AddLine(L["Take from mail"], 1, 1, 1)
    GameTooltip:AddLine(L["Shows the items in your mail. Click one to see every stack of it and take them, leaving the rest of each mail."], 0.6, 0.8, 1, true)
    GameTooltip:Show()
end

local inboxButton

local function InboxButton()
    local b = CreateFrame("Button", "AltsForeverInboxButton", InboxFrame)
    b:SetSize(20, 20)
    local close = MailFrame and (MailFrame.CloseButton or _G.MailFrameCloseButton)
    if close then
        b:SetPoint("RIGHT", close, "LEFT", -2, 0)
    else
        b:SetPoint("TOPRIGHT", InboxFrame, "TOPRIGHT", -30, -3)
    end
    -- Above the window's border and title bar (a child frame drawn over its contents).
    local slice = MailFrame and MailFrame.NineSlice
    local level = type(slice) == "table" and slice.GetFrameLevel and slice:GetFrameLevel()
    if type(level) == "number" and not issecretvalue(level) then b:SetFrameLevel(level + 10) end
    b.icon = b:CreateTexture(nil, "ARTWORK")
    b.icon:SetAllPoints()
    b.icon:SetTexture(ICON)
    local hl = b:CreateTexture(nil, "HIGHLIGHT")
    hl:SetAllPoints()
    hl:SetColorTexture(1, 1, 1, 0.15)
    b:SetScript("OnClick", function() ns.ShowBags(ns.charKey, "mail") end)
    b:SetScript("OnEnter", InboxEnter)
    b:SetScript("OnLeave", function() GameTooltip:Hide() end)
    inboxButton = b
end

local function CreateGlows()
    if inboxGlow or not (InboxFrame and OpenMailFrame and _G.MailItem1Button) then return end
    if ns.GamepadUI() and MailFrame and MailFrame:IsVisible() then return end
    inboxGlow = CreateFrame("Frame", nil, InboxFrame)
    inboxGlow:SetAllPoints(InboxFrame)
    inboxGlow:SetFrameLevel((InboxFrame:GetFrameLevel() or 0) + 20)
    for i = 1, PER_PAGE do
        local b = _G["MailItem" .. i .. "Button"]
        if b then mailGlows[i] = Glow(inboxGlow, b) end
    end
    openGlow = CreateFrame("Frame", nil, OpenMailFrame)
    openGlow:SetAllPoints(OpenMailFrame)
    openGlow:SetFrameLevel((OpenMailFrame:GetFrameLevel() or 0) + 20)
    for a = 1, MAX_RECEIVE do
        local b = _G["OpenMailAttachmentButton" .. a]
        if b then attachGlows[a] = Glow(openGlow, b) end
    end
    InboxButton()
    if InboxFrame.Update then hooksecurefunc(InboxFrame, "Update", function() ns.MarkMail() end) end
    if OpenMailFrame.Update then hooksecurefunc(OpenMailFrame, "Update", function() ns.MarkMail() end) end
    OpenMailFrame:HookScript("OnShow", function() ns.MarkMail() end)
end
ns.PrebuildMailGlows = CreateGlows
function ns.MailGlowTextures() return mailGlows, attachGlows end -- for the tests

-- The item to mark: the take list's, else the one lit in the bags window while it shows you.
local function Marked()
    if win and win:IsShown() and win.id then return win.id end
    if ns.BagsShownKey and ns.BagsShownKey() == ns.charKey then
        local lit = ns.BagsState()
        if type(lit) == "number" then return lit end
    end
end

function ns.MarkMail()
    if not inboxGlow then return end
    local id = Open() and Marked()
    local first = ((Plain(InboxFrame.pageNum) or 1) - 1) * PER_PAGE
    local shown = Plain((GetInboxNumItems())) or 0
    for i, t in pairs(mailGlows) do
        local index = first + i
        local b = _G["MailItem" .. i .. "Button"]
        t:SetShown(id and index <= shown and b and b:IsShown() and MailHas(index, id) or false)
    end
    local open = Plain(InboxFrame.openMailID) or 0
    local openShown = id and open > 0 and open <= shown and OpenMailFrame:IsShown()
    for a, t in pairs(attachGlows) do
        local on = false
        if openShown then
            local b = _G["OpenMailAttachmentButton" .. a]
            local _, itemID = GetInboxItem(open, a)
            on = b and b:IsShown() and Plain(itemID) == id or false
        end
        t:SetShown(on)
    end
end

-- The mailbox closed: MAIL_CLOSED, or the game's mail window hiding (whichever comes first).
local function Closed()
    if not mailOpen then return end
    mailOpen = false
    if job or waiting then Stop(nil) end
    if win then win:Hide() end
    ns.MarkMail()
    if ns.BagsWindowChanged then ns.BagsWindowChanged() end -- its Mail view's note
end

local hookedHide = false

function ns.StartMailTake()
    ns.On("MAIL_SHOW", function()
        mailOpen = true
        CreateGlows()
        if inboxButton then inboxButton:SetShown(not ns.GamepadUI()) end
        if not hookedHide and MailFrame and MailFrame.HookScript then
            hookedHide = true
            MailFrame:HookScript("OnHide", Closed)
        end
        if ns.BagsWindowChanged then ns.BagsWindowChanged() end
    end)
    ns.On("MAIL_CLOSED", Closed)
    -- The inbox or the bags changed: if that was the take, it shows at once, and on to the
    -- next. Any other change to the inbox shows with Mail.lua's own reading of it
    -- (ns.InboxRead), not at every update of a burst.
    local unshown = false -- read while a take waits, before it's known whether that's its answer
    local function Changed()
        if not mailOpen or not waiting then return end
        if Came() then
            waiting, unshown = false, true
            if job and C_Timer then
                tick = tick + 1
                local mine = tick
                C_Timer.After(STEP_DELAY, function()
                    if tick == mine then ns.MailTakeStep() end
                end)
            end
        end
        if unshown then unshown = false Refresh() end
    end
    ns.On("MAIL_INBOX_UPDATE", Changed)
    ns.On("BAG_UPDATE_DELAYED", Changed)
    -- `later`: read once its turn came, not in the middle of an update Changed is about to see.
    function ns.InboxRead(later)
        if not mailOpen then return end
        if waiting and not later then unshown = true else Refresh() end
    end
    function ns.InboxWaits() stale = true end
    -- Bags full, or no room for another of a unique item: the game says so; stop there.
    ns.On("UI_ERROR_MESSAGE", function(_, message)
        if not waiting or issecretvalue(message) then return end
        if message == ERR_INV_FULL or message == ERR_ITEM_MAX_COUNT then
            Stop(message)
        end
    end)
end
