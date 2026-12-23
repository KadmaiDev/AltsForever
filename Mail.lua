-- Alts Forever mail: reads the inbox while the mailbox is open, credits items you mail
-- to your own characters straight away, warns when mail with items or gold is about to
-- expire, and adds an "Alts" button to the send-mail screen.
local _, ns = ...
if ns.disabled then return end -- another copy of Alts Forever is running (Core.lua)
local L = ns.L

local wipe, pairs, next, floor, time = wipe, pairs, next, math.floor, time
local issecretvalue = issecretvalue or function() return false end
local GetInboxNumItems, GetInboxHeaderInfo, GetInboxItem = GetInboxNumItems, GetInboxHeaderInfo, GetInboxItem
local GetSendMailItem, GetSendMailMoney = GetSendMailItem, GetSendMailMoney
local type = type

local MAX_RECEIVE = ATTACHMENTS_MAX_RECEIVE or 16
local MAX_SEND = ATTACHMENTS_MAX_SEND or 12
local DAY = 86400
local SENT_MAIL_DAYS = 30
local min, max = math.min, math.max
local sentCount = 0 -- mails sent to your characters this session
local WARN_WITHIN = 3 * DAY
local SCAN_GAP = 0.5 -- seconds between two readings of the inbox while its updates keep coming

-- How many attachments a mail's header says it has. A reader stops once it has met that many:
-- asking about all 16 slots of every mail made some 1,700 calls per update with a full inbox
-- (a player's report of slow mail, 2026-12-23). They can sit in any slots (taking one leaves a
-- gap), and one the game says nothing about yet isn't counted, so the reading goes on past it.
function ns.AttachmentCount(attached)
    return type(attached) == "number" and attached or MAX_RECEIVE
end

-- Fills `out` with itemID -> count, and returns when the soonest mail carrying items
-- or gold expires, and whether that mail will then be deleted rather than returned
-- (mail already returned once, or from the auction house or an NPC).
function ns.ScanInbox(out)
    wipe(out)
    local now, expires, deletes = time(), nil, nil
    for i = 1, GetInboxNumItems() do
        local _, _, _, _, money, _, daysLeft, attached, _, wasReturned, _, canReply = GetInboxHeaderInfo(i)
        if attached and attached ~= 0 then
            local left = ns.AttachmentCount(attached)
            for a = 1, MAX_RECEIVE do
                local _, id, _, count = GetInboxItem(i, a)
                if id and not issecretvalue(count) and count then
                    out[id] = (out[id] or 0) + count
                end
                if id then
                    left = left - 1
                    if left <= 0 then break end
                end
            end
        end
        local valuable = (attached and attached ~= 0) or (money and money > 0)
        if valuable and daysLeft then
            local at = now + floor(daysLeft * DAY)
            if not expires or at < expires then
                expires, deletes = at, (wasReturned or not canReply) and true or nil
            end
        end
    end
    return expires, deletes
end

-- "2d 4h", "5h" or "<1h"; "expired" once the time has passed.
function ns.ExpiryText(seconds)
    if seconds <= 0 then return L["expired"] end
    local d, h = floor(seconds / DAY), floor(seconds % DAY / 3600)
    if d > 0 then return L["%dd %dh"]:format(d, h) end
    if h > 0 then return L["%dh"]:format(h) end
    return L["<1h"]
end

-- Red under a day, orange under the warning window, plain otherwise.
function ns.ExpiryColor(seconds)
    if seconds < DAY then return "|cffff2020" end
    if seconds < WARN_WITHIN then return "|cffff8000" end
    return "|cffffffff"
end

-- One line per character whose mail expires within `within` seconds, soonest first.
function ns.MailWarnings(now, within)
    local list = {}
    for key, c in pairs(ns.db.chars) do
        if c.mailExpires and c.mailExpires - now < within and not ns.CharHidden(c) then list[#list + 1] = key end
    end
    local chars = ns.db.chars
    table.sort(list, function(a, b) return chars[a].mailExpires < chars[b].mailExpires end)
    for i, key in ipairs(list) do
        local c = chars[key]
        local left = c.mailExpires - now
        list[i] = ns.ColoredName(key, c) .. ": " .. ns.ExpiryColor(left) .. ns.ExpiryText(left) .. "|r"
            .. " " .. (c.mailDeletes and L["(will be |cffff2020deleted|r)"] or L["(returned to sender)"])
    end
    return list
end

function ns.PrintMailWarnings(within)
    local lines = ns.MailWarnings(time(), within or WARN_WITHIN)
    if #lines == 0 then return false end
    ns.Print(L["Mail with items or gold expiring soon:"])
    for _, line in ipairs(lines) do ns.Print("  " .. line) end
    return true
end

-- The full name typed in the To box. Forever has no realms; a "-Realm" suffix, in
-- case the client still accepts one, is ignored.
function ns.RecipientKey(recipient)
    local name = recipient:gsub("%-.*$", ""):match("^%s*(.-)%s*$")
    return ns.FindChar(name)
end

-- Whether you can mail a character from this one: not you, and your own faction on your
-- own ruleset (an unknown faction counts as yours).
function ns.CanMailTo(key)
    local c = key and ns.db.chars[key]
    if not c or key == ns.charKey then return false end
    local faction = ns.char.faction
    return (not c.faction or not faction or c.faction == faction) and not ns.Elsewhere(c)
end

---------------------------------------------------------------------------
-- "Alts" button beside the To box on the send-mail screen: picking one of your characters
-- fills in their name (nothing is sent). Characters who can still skill up with an
-- attached item are marked and listed first. Created the first time the mailbox opens;
-- the menu is only built when clicked.
---------------------------------------------------------------------------
local LIGHT = "|cffc0c0c0"
local attached, entries = {}, {}

-- The class spelled out after each name in the mailbox's lists (a player's request,
-- 2026-12-09: for players without every character's class memorised), in the game's own
-- words. Its male form: the sex isn't recorded, as in the export. nil when unknown.
function ns.ClassWord(c)
    local class, names = c and c.class, LOCALIZED_CLASS_NAMES_MALE
    local word = type(class) == "string" and type(names) == "table" and names[class]
    return type(word) == "string" and word or nil
end

-- Off by default (owner 2026-12-09: didn't like it on the list), a Mail setting.
function ns.MailClassesOn() return ns.db.mailClassesOn == true end
function ns.SetMailClasses(on) ns.db.mailClassesOn = on and true or nil end

-- A character in the mailbox's lists: the name in its class colour, then, with the
-- setting on, the class.
function ns.MailListName(key, c)
    local word = ns.MailClassesOn() and ns.ClassWord(c)
    return ns.ColoredName(key, c) .. (word and (LIGHT .. " · " .. word .. "|r") or "")
end

-- Hidden characters (Core.lua CharHidden) last, after the rest: still yours to mail, as
-- they're played now and then, but out of the way (owner, 2026-12-07).
local function ByUse(a, b)
    if a.hidden ~= b.hidden then return b.hidden end
    if a.n ~= b.n then return a.n > b.n end
    return a.i < b.i
end

function ns.SendToAltEntries()
    wipe(attached)
    for i = 1, MAX_SEND do
        local _, id = GetSendMailItem(i)
        if not issecretvalue(id) and id then attached[#attached + 1] = id end
    end
    wipe(entries)
    local chars = ns.db.chars
    local function Add(key, i, hidden)
        local c = chars[key]
        if ns.CanMailTo(key) then
            local n = 0
            for _, id in ipairs(attached) do
                if ns.CanSkillUpWith(c, id) then n = n + 1 end
            end
            entries[#entries + 1] = { key = key, n = n, i = i, hidden = hidden }
        end
    end
    local order = ns.OverviewOrder()
    for i, key in ipairs(order) do Add(key, i, false) end
    for i, key in ipairs(ns.HiddenChars()) do Add(key, #order + i, true) end
    table.sort(entries, ByUse)
    return entries
end

local function AltsMenu(owner)
    if not (MenuUtil and MenuUtil.CreateContextMenu) then return end
    ns.OpenMenu(owner, function(_, root)
        root:CreateTitle(L["Send to"])
        local list = ns.SendToAltEntries()
        if #list == 0 then root:CreateTitle("|cff9d9d9d" .. L["No other characters yet"] .. "|r") end
        local shelved = false
        for _, e in ipairs(list) do
            if e.hidden and not shelved then
                shelved = true
                root:CreateTitle(L["Hidden characters"])
            end
            local c = ns.db.chars[e.key]
            local text = ns.MailListName(e.key, c)
            if e.n > 0 then
                text = text .. LIGHT .. " · " .. (e.n == 1 and L["skill-ups with %d item"] or L["skill-ups with %d items"]):format(e.n) .. "|r"
            end
            root:CreateButton(text, function()
                SendMailNameEditBox:SetText(c.name or e.key)
                if ns.MailRecipientChosen then ns.MailRecipientChosen() end -- MailRules.lua
            end)
        end
        -- Mail rules (MailRules.lua): suggestions, "Remember for ...", the rules window.
        if ns.AddMailRuleMenu then ns.AddMailRuleMenu(root) end
    end)
end

-- The mailbox arrow can be turned off from the options menu ("Send mail to alts").
-- The subject, as the game would fill it. Forever's mail window names a mail after its
-- first attachment ("Linen Cloth (20)") only while C.O.D. can be used (Blizzard_MailFrame
-- SendMailFrame_Update, forever branch), and on live C_Mail.IsCODEnabled() is false (owner's
-- check, 2026-11-18), so attaching (by hand or with Pack) left it empty and Send greyed out
-- until one was typed. Done here the same way while the game doesn't: only into an empty
-- subject or one put there by us, and taken out again when the attachments go; a subject
-- the player typed is never touched. Part of "Send mail to alts", like the rest of the
-- mailbox help.
local subjectFilled -- the subject we put in, while it's still there
-- An attachment's name comes only once the game has loaded the item: GetSendMailItem gives
-- nil before (Blizzard's own SendMailFrame_Update allows for it). The owner once saw Send
-- greyed out after Pack (2026-11-20, not seen again: the second time the item was loaded),
-- so a missing name is asked for and the subject filled when it arrives.
local subjectWait = {} -- [itemID] = true while its name is asked for, false once that failed (not asked again)

function ns.ResetMailSubject() subjectFilled = nil end

local function AttachmentName(i)
    local name, id, _, count = GetSendMailItem(i)
    if issecretvalue(name) or issecretvalue(id) or issecretvalue(count) then return end
    if name == nil and type(id) == "number" then
        name = C_Item and C_Item.GetItemNameByID and C_Item.GetItemNameByID(id)
        if issecretvalue(name) then name = nil end
        if name == nil and subjectWait[id] == nil and C_Item and C_Item.RequestLoadItemDataByID then
            subjectWait[id] = true
            C_Item.RequestLoadItemDataByID(id)
        end
    end
    return name, count, type(id) == "number"
end

function ns.FillMailSubject()
    local box = SendMailSubjectEditBox
    if not (box and C_Mail and C_Mail.IsCODEnabled) or not ns.SendToAltOn() then return end
    local cod = C_Mail.IsCODEnabled()
    if issecretvalue(cod) or cod ~= false then return end -- the game does it itself
    local title, attachedAny
    for i = 1, MAX_SEND do
        local name, count, isItem = AttachmentName(i)
        if name ~= nil then
            title = type(count) == "number" and count > 1 and (name .. " (" .. count .. ")") or name
            break
        end
        attachedAny = attachedAny or isItem
    end
    local text = box:GetText()
    if issecretvalue(text) then return end
    text = text or ""
    if title then
        if text == "" or text == subjectFilled then
            if text ~= title then box:SetText(title) end
            subjectFilled = title
        end
    elseif subjectFilled and not attachedAny then -- names still loading keep it
        if text == subjectFilled then box:SetText("") end
        subjectFilled = nil
    end
end

function ns.SendToAltOn()
    return not ns.db.sendToAltOff
end

local altsButton
function ns.SetSendToAlt(on)
    ns.db.sendToAltOff = not on or nil
    if altsButton then altsButton:SetShown(on) end
    if ns.MailRulesChanged then ns.MailRulesChanged() end -- the mailbox and the Mail rules window
end

-- Just right of the To box, or right of Posty Forever's address book button (Postal's
-- BlackBook, the same place: 25 px at the box's right edge, 2 px up), which would cover it.
-- Placed at each MAIL_SHOW, as Posty's module can be turned off and on.
local function PlaceAltsButton()
    if not altsButton then return end
    local posty = _G.Postal_BlackBookButton
    local anchor, y = SendMailNameEditBox, 0
    if posty and posty.IsShown and posty:IsShown() then anchor, y = posty, -2 end
    altsButton:ClearAllPoints()
    altsButton:SetPoint("LEFT", anchor, "RIGHT", altsButton.elvArrow and 3 or 0, y)
end

-- Whether making a frame now would put it inside the open mailbox with the Gamepad UI on: the
-- cause of the error in ns.PrebuildMail's note. A login in combat, say, can leave our parts
-- unmade until the mailbox opens; they're then made as it closes.
function ns.InsideOpenMail()
    return ns.GamepadUI() and ((MailFrame and MailFrame:IsVisible())
        or (SendMailFrame and SendMailFrame:IsVisible())) and true or false
end

-- `early`: made before the mailbox opens (Gamepad UI, ns.PrebuildMail), so even with "Send
-- mail to alts" off; it's hidden then, and SetSendToAlt shows it.
local function CreateAltsButton(early)
    if altsButton or not (early or ns.SendToAltOn()) or not (SendMailFrame and SendMailNameEditBox) then return end
    if ns.InsideOpenMail() then return end
    -- A small dropdown arrow just right of the To box. It fits the gap before "Postage"
    -- (a 52 px button there covered it).
    local b = CreateFrame("Button", nil, SendMailFrame)
    b:SetSize(18, 18)
    b:SetPoint("LEFT", SendMailNameEditBox, "RIGHT", 0, 0)
    b:SetFrameLevel(SendMailNameEditBox:GetFrameLevel() + 2)
    b:SetNormalTexture("Interface\\ChatFrame\\UI-ChatIcon-ScrollDown-Up")
    b:SetPushedTexture("Interface\\ChatFrame\\UI-ChatIcon-ScrollDown-Down")
    b:SetHighlightTexture("Interface\\Buttons\\UI-Common-MouseHilight", "ADD")
    b.alts = true
    b:SetScript("OnClick", AltsMenu)
    b:SetScript("OnEnter", function(self)
        GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
        GameTooltip:AddLine(L["Send to one of your characters"])
        GameTooltip:AddLine(L["Characters who can still skill up with what you've attached are marked."], 1, 1, 1, true)
        GameTooltip:Show()
    end)
    b:SetScript("OnLeave", function() GameTooltip:Hide() end)
    ns.SkinArrow(b, SendMailNameEditBox)
    altsButton = b
    b:SetShown(ns.SendToAltOn())
end

-- With the Gamepad UI on (Gamepad.lua): our parts of the send tab are made while the mailbox
-- is closed. Made at the first MAIL_SHOW instead, inside the open window, Blizzard's navigator
-- rebuilds it from our code (its CreateFrame hook), which can taint its bindings: a player's
-- ADDON_ACTION_FORBIDDEN on SetPreferredGamepadInteractTarget() closing the bags (2026-11-20).
function ns.PrebuildMail()
    if (MailFrame and MailFrame:IsVisible()) or (SendMailFrame and SendMailFrame:IsVisible()) then return end
    CreateAltsButton(true)
    PlaceAltsButton()
    if ns.PrebuildMailParts then ns.PrebuildMailParts() end
    if ns.PrebuildMailGlows then ns.PrebuildMailGlows() end
end

-- Mail sent to an offline character of yours since their mailbox was last open:
-- c.mailSent = { { at = when, by = sender, n = which, items = { [itemID] = n } }, ... }, oldest
-- first (owner approved the stored data, 2026-12-22). `at` is the time it was really sent, so
-- it can be told from what their mailbox had when it was last read; `n` tells two sent in the
-- same second apart. At most ns.MAX_MAIL_SENT are kept (Core.lua): once full, anything as old
-- as the oldest kept may be one already counted and let go, so it's never added. It's counted in c.mail too; the list is what a sync goes by, so
-- mail sent from this account is added to the other account's newer copy of them, once.
local function MailID(e) return e.by .. "\n" .. e.at .. "\n" .. e.n end
local function ByTime(a, b) return a.at < b.at end

local function TakeMailSent(c, list, sentNow)
    if type(list) ~= "table" then return false end
    local MAX = ns.MAX_MAIL_SENT
    local changed, oldest = false, time() - SENT_MAIL_DAYS * DAY
    local kept = c.mailSent or {}
    local had, floor = {}, nil
    for _, e in ipairs(kept) do had[MailID(e)] = true end
    if #kept >= MAX and not sentNow then floor = kept[1].at end
    for i = 1, min(#list, MAX) do
        local e = list[i]
        local good = type(e) == "table" and type(e.at) == "number" and type(e.by) == "string"
            and type(e.n) == "number" and type(e.items) == "table"
        -- Their mailbox opened since: what's in c.mail already says what became of it.
        if good and not sentNow and (e.at <= (c.mailAt or 0) or e.at <= oldest) then good = false end
        if good and (had[MailID(e)] or (floor and e.at <= floor)) then good = false end
        if good then
            had[MailID(e)] = true
            local items = {}
            c.mail = c.mail or {}
            for id, n in pairs(e.items) do
                if type(id) == "number" and type(n) == "number" then
                    items[id] = n
                    c.mail[id] = (c.mail[id] or 0) + n
                end
            end
            -- Mail you send lasts 30 days, then goes back to you.
            local ends = e.at + SENT_MAIL_DAYS * DAY
            if not c.mailExpires or ends < c.mailExpires then c.mailExpires, c.mailDeletes = ends, nil end
            kept[#kept + 1] = { at = e.at, by = e.by, n = e.n, items = items }
            changed = true
        end
    end
    table.sort(kept, ByTime)
    -- Those gone back by now, and the oldest past the most kept.
    local drop = max(#kept - MAX, 0)
    while kept[drop + 1] and kept[drop + 1].at <= oldest do drop = drop + 1 end
    if drop > 0 then
        local n = #kept
        for i = 1, n do kept[i] = kept[i + drop] end
    end
    c.mailSent = kept[1] and kept or nil
    return changed
end
ns.TakeMailSent = TakeMailSent

function ns.StartMail()
    local char = ns.char
    local pendingKey, pending, pendingMoney = nil, {}, 0

    local function ScanInbox(later)
        char.mail = char.mail or {}
        char.mailExpires, char.mailDeletes = ns.ScanInbox(char.mail)
        char.mailAt = time() -- the bags window's Mail view says how old its list is
        char.mailSent = nil -- read from the mailbox itself now
        ns.version = ns.version + 1
        if ns.RefreshOverview then ns.RefreshOverview() end -- its Mail column, if open
        if ns.BagsWindowChanged then ns.BagsWindowChanged() end -- its Mail view, if open
        if ns.InboxRead then ns.InboxRead(later) end -- the take list and the glows (MailTake.lua)
    end

    -- The inbox can only be read while the mailbox is open. It updates for every item taken and
    -- several times as it opens, so it's read at once, then at most every SCAN_GAP: updates in
    -- between wait for one reading at the end of it.
    local mailOpen = false
    local readAt, due, tick = nil, false, 0 -- tick numbers the waits: only the latest acts
    local function ReadNow(later) -- `later`: from a wait, not during an update
        due, tick = false, tick + 1
        readAt = GetTime()
        ScanInbox(later)
    end
    -- Whether the game still has the inbox: letting go of it, it gives no mails or blank ones,
    -- which must not be taken for an emptied inbox.
    local function Readable()
        return GetInboxNumItems() > 0 and select(7, GetInboxHeaderInfo(1)) ~= nil
    end
    local function InboxChanged()
        local wait = readAt and readAt + SCAN_GAP - GetTime() or 0
        -- An emptied inbox costs nothing to read, and later it can't be told from a closed one.
        if wait <= 0 or not C_Timer or GetInboxNumItems() == 0 then return ReadNow() end
        if ns.InboxWaits then ns.InboxWaits() end -- the take list is behind until then (MailTake.lua)
        if due then return end
        due, tick = true, tick + 1
        local mine = tick
        C_Timer.After(wait, function()
            if tick ~= mine then return end
            due = false
            if Readable() then ReadNow(true) end
        end)
    end
    -- Closing with a reading still waiting: read now, so what was just taken isn't kept as mail
    -- too, unless the game has already let go of the inbox.
    local function Settle()
        if due and Readable() then ReadNow() end
        due, tick, readAt = false, tick + 1, nil
    end
    local hookedHide = false
    ns.On("MAIL_SHOW", function()
        mailOpen = true
        -- The mail window can go without MAIL_CLOSED reaching us (MailTake.lua's Open): settled
        -- then too. Updates after it still count, as an addon with a mail window of its own may
        -- have put the game's away.
        if not hookedHide and MailFrame and MailFrame.HookScript then
            hookedHide = true
            MailFrame:HookScript("OnHide", Settle)
        end
        ns.ResetMailSubject()
        CreateAltsButton()
        PlaceAltsButton()
    end)
    ns.On("MAIL_CLOSED", function()
        if mailOpen then Settle() end
        mailOpen = false
        -- A moment later, once the game's window has gone.
        if ns.GamepadUI() and C_Timer then
            C_Timer.After(0.1, function()
                if ns.GamepadUI() and not InCombatLockdown() then ns.PrebuildMail() end
            end)
        end
    end)
    ns.On("MAIL_SEND_INFO_UPDATE", function() ns.FillMailSubject() end)
    ns.On("GET_ITEM_INFO_RECEIVED", function(id, ok)
        if not subjectWait[id] then return end
        if not ok then
            subjectWait[id] = false -- the game couldn't load it: not asked again this session
            return
        end
        subjectWait[id] = nil
        if SendMailFrame and SendMailFrame:IsVisible() then ns.FillMailSubject() end
    end)
    ns.On("MAIL_INBOX_UPDATE", function()
        if mailOpen then InboxChanged() end
    end)

    -- Remember what's attached when you press Send; the attachments are only
    -- credited to the alt once the server confirms the mail went.
    hooksecurefunc("SendMail", function(recipient)
        wipe(pending)
        pendingKey = recipient and ns.RecipientKey(recipient)
        if not pendingKey or pendingKey == ns.charKey then
            pendingKey = nil
            return
        end
        for i = 1, MAX_SEND do
            local _, id, _, count = GetSendMailItem(i)
            if id and not issecretvalue(count) and count then
                pending[id] = (pending[id] or 0) + count
            end
        end
        pendingMoney = GetSendMailMoney() or 0
    end)

    ns.On("MAIL_SEND_SUCCESS", function()
        local alt = pendingKey and ns.db.chars[pendingKey]
        pendingKey = nil
        if not alt or (next(pending) == nil and pendingMoney <= 0) then return end
        sentCount = sentCount + 1
        TakeMailSent(alt, { { at = time(), by = ns.charKey, n = sentCount, items = pending } }, true)
        wipe(pending)
        pendingMoney = 0
        ns.InvalidateCache()
        if ns.RefreshOverview then ns.RefreshOverview() end
    end)

    ns.On("MAIL_FAILED", function()
        pendingKey = nil
        wipe(pending)
        pendingMoney = 0
    end)

    -- Warn a few seconds after logging in, once the login chat spam has passed.
    if C_Timer then C_Timer.After(5, function() ns.PrintMailWarnings() end) end
end
