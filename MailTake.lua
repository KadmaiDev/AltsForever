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
local ceil, max, min, type, tostring = math.ceil, math.max, math.min, type, tostring

local MAX_RECEIVE = ATTACHMENTS_MAX_RECEIVE or 16
local PER_PAGE = INBOXITEMS_TO_DISPLAY or 7
local DAY = 86400
local STEP_DELAY = 0.3   -- after the inbox answers a take, before the next one
local ANSWER_WAIT = 3    -- no answer by then: look again
local MAX_TRIES = 3      -- takes in a row that took nothing: stop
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
            cod = Plain(cod)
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
                    e.cod = (cod and cod > 0) or nil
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
local waiting      -- a take has gone out and the inbox hasn't answered yet
local tick = 0     -- numbers the timers: only the latest acts
local tries = 0    -- takes in a row after which the item's count didn't drop
local lastLeft     -- how many could be taken before the last take
local lastHave     -- how many were in the bags before the last take (nil: unreadable)
local taken = 0    -- taken by this Take all
local status       -- the window's line under the rows
local scratch = {}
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
    job, waiting, lastLeft, lastHave = nil, false, nil, nil
    tick = tick + 1
    status = text
    -- Take all from the bags window's right-click menu: no list showing to say how it went.
    if text and not (win and win:IsShown()) then ns.Print(text) end
    Refresh()
end

local function Send(e)
    waiting = true
    tick = tick + 1
    local mine = tick
    TakeInboxItem(e.mail, e.slot)
    -- No answer (the server can drop a take sent too soon): look again.
    if C_Timer then
        C_Timer.After(ANSWER_WAIT, function()
            if tick ~= mine or not waiting then return end
            waiting = false
            if job then ns.MailTakeStep() else Refresh() end -- a single take: Take all back
        end)
    end
end

-- One step of Take all: the first stack that can be taken, if there's one.
function ns.MailTakeStep()
    if not job or waiting then return end
    if not Open() then return Stop(nil) end
    local list, left, shown, total = ns.MailStacks(job, scratch)
    local have = Have(job)
    if lastLeft then
        -- What reached the bags since the last take, else (the game won't say) what left the
        -- mail. Bags filled a step late only count on the next.
        local got = (have and lastHave) and have - lastHave or lastLeft - left
        if got > 0 then
            taken, tries = taken + got, 0
        else
            tries = tries + 1
        end
    end
    if tries >= MAX_TRIES then
        return Stop(L["The mailbox didn't hand it over. Try again in a moment."])
    end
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
    lastLeft, lastHave = left, have
    status = L["Taking... %d left"]:format(left)
    Send(e)
    Refresh()
end

-- Takes every stack of `id` that can be taken, one after another.
function ns.TakeAllFromMail(id)
    if not Open() then if win then win:Hide() end return end
    if waiting then return end
    -- Started from the bags window's menu with another item's list open: that list goes, so
    -- this one's progress isn't shown under its name (peer review 2026-12-13).
    if win and win:IsShown() and win.id ~= id then win:Hide() end
    job, taken, tries, lastLeft, lastHave = id, 0, 0, nil, nil
    ns.MailTakeStep()
end

-- Takes one stack (an entry from ns.MailStacks), if it's still where it was.
function ns.TakeMailStack(e)
    if not Open() then if win then win:Hide() end return end
    if waiting or job or e.cod then return end
    -- The mails may have moved up since: the row could be another sender's stack by now (peer
    -- review, 2026-12-23). The list as it is, and the player picks again.
    if stale then return Refresh() end
    -- The stack there now must be the one shown, and still free.
    local _, itemID, _, count = GetInboxItem(e.mail, e.slot)
    local cod = Plain((select(6, GetInboxHeaderInfo(e.mail))))
    if Plain(itemID) ~= (win and win.id or itemID) or Plain(count) ~= e.count or (cod and cod > 0) then
        return Refresh()
    end
    status = nil
    Send(e)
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
    -- A take answered: shown at once, and on to the next. Any other change to the inbox shows
    -- with Mail.lua's own reading of it (ns.InboxRead), not at every update of a burst.
    ns.On("MAIL_INBOX_UPDATE", function()
        if not mailOpen or not waiting then return end
        waiting = false
        if job and C_Timer then
            tick = tick + 1
            local mine = tick
            C_Timer.After(STEP_DELAY, function()
                if tick == mine then ns.MailTakeStep() end
            end)
        end
        Refresh()
    end)
    function ns.InboxRead()
        -- With a take waiting, its answer (above) or the wait's end shows it.
        if mailOpen and not waiting then Refresh() end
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
