-- Alts Forever: What's new. After an update, one line in chat at the first login of any of
-- the account's characters ("Updated to 1.17.0. [What's new]"); its link opens a small window
-- with the recent versions' highlights. Never a pop-up: the owner's choice (2026-12-09), so
-- nothing takes the screen at login, nor a controller's focus. Also opened from the options
-- menu and /af new. db.versionSeen = the version last told about (account-wide); a fresh
-- install starts there in silence (the welcome covers it); db.whatsNewOff = no chat line
-- ("Tell me what's new after an update", Extras on the Options page, /af new on|off).
local ADDON, ns = ...
if ns.disabled then return end -- another copy of Alts Forever is running (Core.lua)
local L = ns.L

local floor, ipairs, type, tonumber = math.floor, ipairs, type, tonumber

-- Newest first. Each release adds its highlights here: three to five short lines, each
-- translated like any other text. Older entries can go once a few newer ones are listed.
ns.WHATS_NEW = {
    { "1.24.0", {
        L["Dungeons: a new window shows how many of each dungeon's quests each character has finished (\"4/5\"). Click a dungeon to see which quests are done and which are still to do. Use the dragon's head in the overview's title bar, or /af dungeons."],
        L["Dungeons: log in once on each character to fill in theirs. Quests finished long ago count too."],
    } },
    { "1.23.0", {
        L["Hidden items: choose items whose counts tooltips leave out. The Hearthstone is left out to start with. Use Hidden items... on the Tooltips settings page, or /af hidden."],
    } },
    { "1.22.3", {
        L["Recipe tooltips: characters synced from a game in another language now show as Known for the recipes they know."],
    } },
    { "1.22.2", {
        L["Cooldowns: Mooncloth, transmutes and the Salt Shaker no longer turn Ready too early on characters you're not playing. Log in once on each to put a wrong time right."],
        L["Cooldowns: a craft counts even if you close the profession window before it's done."],
        L["The overview's Level and profession columns always show their whole number and icon, whatever font your game uses."],
    } },
    { "1.22.1", {
        L["The overview always fits your screen now: if its columns need more room, the whole window is drawn a little smaller."],
        L["The overview's grip works both ways: drag it in for a smaller window, out for wider columns. Double-click it for the usual size."],
        L["World buffs: the Cozy Sleeping Bag's Well-Rested buff shows too, and the column has the time left on the first buff to run out."],
    } },
    { "1.22.0", {
        L["Accounts sharing one WTF folder: right-click a character in the overview and choose Account to say which game account they're on. The Account column and the hourly instance counts follow."],
        L["Guild column: the overview can show each character's guild. It starts hidden: right-click the column titles and tick Guild."],
        L["Sync works however you type the capitals in a character's name."],
        L["Cooldowns: recipes an old bug left at Ready are cleared at login. Mooncloth and the transmutes stay."],
        L["Sorting by level: characters on the same level now go by how far into it they are."],
    } },
    { "1.21.0", {
        L["Done levelling: right-click a bank or profession alt in the overview and tick it, and their rested XP no longer shows or counts in the sorting."],
        L["Which account is each character on? After a sync with another account, the overview has an Account column. Right-click a character to name their account."],
        L["Faster mail: far less work at the mailbox, most of all with a full inbox."],
        L["Fixes: a sync keeps the newer copy of a character, with roles you chose and mail you sent on the other account, and Take all waits for each item to arrive. Update both accounts."],
    } },
    { "1.20.1", {
        L["World buffs: Might of Stormwind, the Alliance's counterpart to Warchief's Blessing, now shows in the World buffs column."],
    } },
    { "1.20.0", {
        L["Guild banks: open your guild's bank once and its items show in tooltips, the bags window and the search, for every character in the guild. Turn it off with the Guild bank row on the Tooltips settings page."],
        L["World buffs: a new overview column shows which characters carry Rallying Cry, Warchief's Blessing, Zandalar, Songflower, Dire Maul or Darkmoon Faire buffs, and how long each has left."],
        L["Choose which profession cooldowns show: right-click a Cooldowns cell, or Cooldowns to show... on the Extras settings page. Cooldowns of an hour or so are left out."],
        L["Larger text in Alts Forever's windows: a new setting on the Options page."],
    } },
    { "1.19.1", {
        L["Waylaid Crates: every material now shows with its icon and your counts on every language's client, found by item ID instead of by name."],
    } },
    { "1.19.0", {
        L["Filter your bags: type in the bags window's new box to light up every matching item. The search button moved to the end of that row and takes your text with it."],
        L["At a mailbox, right-click an item in your Mail view to take all of it at once, or some."],
    } },
    { "1.18.0", {
        L["Respec costs: after a class trainer offers a reset, the overview and the Talents page show what the next class talent and Legacy reset costs, and when the price drops."],
        L["Resets you pay for are counted, with the gold they cost."],
        L["Fix: Waylaid Crate materials show on French and other clients not in English."],
    } },
    { "1.17.0", {
        L["Take items from your mail: at a mailbox, click an item in the bags window's Mail view to see every stack of it and take them one by one or all at once."],
        L["A Talents page in the character window shows any character's talents, and a Spec column in the overview shows both specs."],
        L["Hide characters you don't want listed: right-click one in the overview."],
        L["The mailbox's Alts list can name each character's class: turn it on in the Mail settings."],
        L["The overview can open by itself when you start playing: a new setting on the Options page."],
        L["Fixes: with dual spec, upgrades follow the spec you're using, and the Salt Shaker no longer shows ready too early."],
    } },
    { "1.16.1", {
        L["Upgrades follow the talent tree with the most points from the very first point, not from 10."],
    } },
    { "1.16.0", {
        L["A Currency tab in the character window."],
        L["Without EllesmereUI or ElvUI: the game's copper background and class emblem."],
        L["Drag the grip at the overview's bottom right to make it wider."],
        L["The Bags and Bank columns sort by size."],
        L["The Options page is split into pages, with a button to each at the top."],
    } },
}

local LINK_TAG = "addon:AltsForever:whatsnew"
local WIDTH, PAD, TOP, BOTTOM = 420, 20, 92, 46
-- The notes' tallest before they scroll: every release adds some, and the window grew with
-- them (owner's screenshot 2026-12-19). BAR = room for the scroll bar on the right.
local MAX_BODY, BAR = 420, 24
local LOGO = 52 -- the badge beside the heading (owner 2026-12-09: say whose window it is)

-- "1.16.1" -> a number that sorts by version; nil if it isn't one.
local function VersionNumber(v)
    if type(v) ~= "string" or issecretvalue(v) then return nil end
    local a, b, c = v:match("^(%d+)%.(%d+)%.?(%d*)")
    if not a then return nil end
    return tonumber(a) * 1000000 + tonumber(b) * 1000 + (tonumber(c) or 0)
end
ns.VersionNumber = VersionNumber

-- This copy's version, from its .toc.
function ns.AddonVersion()
    local get = C_AddOns and C_AddOns.GetAddOnMetadata or GetAddOnMetadata
    local ok, v = false, nil
    if get then ok, v = pcall(get, ADDON, "Version") end
    if ok and VersionNumber(v) then return v end
end

-- Whether the notes hold a version after `from` and up to `to` (version numbers).
local function NotesBetween(from, to)
    for _, e in ipairs(ns.WHATS_NEW) do
        local n = VersionNumber(e[1])
        if n and n > from and n <= to then return true end
    end
    return false
end

function ns.WhatsNewOn() return not ns.db.whatsNewOff end
function ns.SetWhatsNew(on) ns.db.whatsNewOff = not on or nil end

-- At login (Core.lua, after the welcome): a newer version than last time = one chat line,
-- if its notes say anything and the player wants it.
function ns.CheckWhatsNew()
    local db, now = ns.db, ns.AddonVersion()
    local n = VersionNumber(now)
    if not n then return end
    local seen = VersionNumber(db.versionSeen)
    if seen and seen >= n then return end -- nothing new (or an older copy running)
    db.versionSeen = now
    if ns.freshInstall or db.whatsNewOff then return end
    -- First version with these notes (nothing seen yet): its own notes only.
    if not NotesBetween(seen or n - 1, n) then return end
    local function Say()
        ns.Print(L["Updated to %s."]:format(now) .. " |cff71d5ff|H" .. LINK_TAG .. "|h[" .. L["What's new"] .. "]|h|r")
    end
    if C_Timer and C_Timer.After then C_Timer.After(6, Say) else Say() end
end

-- The link in chat: the game hands addon links to EventRegistry's "SetItemRef" (Forever's
-- ItemRefHandlersShared.lua, LinkTypes.AddOn), local links only.
local linkOwner = {}
if EventRegistry and EventRegistry.RegisterCallback then
    EventRegistry:RegisterCallback("SetItemRef", function(_, link)
        if link == LINK_TAG then ns.ShowWhatsNew() end
    end, linkOwner)
end

---------------------------------------------------------------------------
-- The window
---------------------------------------------------------------------------
local win

-- Every version listed: a released copy only holds notes up to its own (the version is
-- bumped before it's built), and a dev copy then shows the coming release's notes too.
local function Text()
    local parts = {}
    for _, e in ipairs(ns.WHATS_NEW) do
        if #parts > 0 then parts[#parts + 1] = "" end
        parts[#parts + 1] = "|cffffd100" .. L["Version %s"]:format(e[1]) .. "|r"
        for _, line in ipairs(e[2]) do parts[#parts + 1] = "• " .. line end
    end
    return table.concat(parts, "\n")
end

local function Fill()
    win.body:SetText(Text())
    win.check:SetChecked(ns.WhatsNewOn())
    local h = win.body:GetStringHeight()
    if type(h) ~= "number" or issecretvalue(h) or h <= 0 then h = 200 end
    h = math.ceil(h)
    win.content:SetHeight(h)
    local shown = h < MAX_BODY and h or MAX_BODY
    win.scroll:SetHeight(shown)
    if win.scroll.SetVerticalScroll then win.scroll:SetVerticalScroll(0) end -- newest first: start at the top
    win:SetHeight(floor(TOP + shown + BOTTOM + 0.5))
end

local function CreateWindow()
    local f = ns.NewWindow("AltsForeverWhatsNewFrame")
    win = f
    f:SetSize(WIDTH, 300)
    f:SetPoint("CENTER")
    f:SetFrameStrata("DIALOG")
    f:SetToplevel(true)
    f:SetMovable(true)
    f:EnableMouse(true)
    f:RegisterForDrag("LeftButton")
    f:SetScript("OnDragStart", f.StartMoving)
    ns.TrackWindow(f, "whatsnew", false)
    f:SetClampedToScreen(true)
    f.title = f.TitleText or f:CreateFontString(nil, "OVERLAY", "GameFontNormal")
    if not f.TitleText then f.title:SetPoint("TOP", 0, -6) end
    f.title:SetText("Alts Forever")
    -- Whose window it is: the logo, and the heading beside it.
    -- On a frame of its own above the window's inset (drawn on the window itself it was
    -- hidden under it: owner's screenshot 2026-12-09).
    local holder = CreateFrame("Frame", nil, f)
    holder:SetSize(LOGO, LOGO)
    holder:SetPoint("TOPLEFT", f, "TOPLEFT", PAD - 4, -30)
    local level = f.Inset and f.Inset:GetFrameLevel() or f:GetFrameLevel()
    if type(level) == "number" and not issecretvalue(level) then holder:SetFrameLevel(level + 5) end
    f.logo = holder:CreateTexture(nil, "ARTWORK")
    f.logo:SetAllPoints(holder)
    f.logo:SetTexture("Interface\\AddOns\\" .. ADDON .. "\\media\\logo.tga")
    f.heading = f:CreateFontString(nil, "OVERLAY", "GameFontNormalHuge")
    f.heading:SetPoint("LEFT", f.logo, "RIGHT", 10, 0)
    f.heading:SetText(L["What's new"])
    ns.SkinText(f.heading)
    -- The notes scroll past MAX_BODY (the game's scroll bar, which hides itself while they
    -- fit; the mouse wheel scrolls too).
    local okScroll, scroll = pcall(CreateFrame, "ScrollFrame", "AltsForeverWhatsNewScroll", f, "UIPanelScrollFrameTemplate")
    if not okScroll then
        scroll = CreateFrame("ScrollFrame", "AltsForeverWhatsNewScroll", f)
        scroll:EnableMouseWheel(true)
        scroll:SetScript("OnMouseWheel", function(self, delta)
            local most = self.GetVerticalScrollRange and self:GetVerticalScrollRange() or 0
            local at = (self:GetVerticalScroll() or 0) - delta * 40
            self:SetVerticalScroll(at < 0 and 0 or at > most and most or at)
        end)
    end
    scroll.scrollBarHideable = true
    scroll:SetPoint("TOPLEFT", f, "TOPLEFT", PAD, -TOP)
    scroll:SetWidth(WIDTH - 2 * PAD - BAR)
    scroll:SetHeight(MAX_BODY)
    f.scroll = scroll
    local content = CreateFrame("Frame", nil, scroll)
    content:SetSize(WIDTH - 2 * PAD - BAR, MAX_BODY)
    scroll:SetScrollChild(content)
    f.content = content
    f.body = content:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
    f.body:SetPoint("TOPLEFT", content, "TOPLEFT", 0, 0)
    f.body:SetWidth(WIDTH - 2 * PAD - BAR)
    f.body:SetJustifyH("LEFT")
    f.body:SetJustifyV("TOP")
    if f.body.SetWordWrap then f.body:SetWordWrap(true) end
    ns.SkinText(f.body)
    local check = CreateFrame("CheckButton", nil, f, "UICheckButtonTemplate")
    check:SetSize(24, 24)
    check:SetPoint("BOTTOMLEFT", f, "BOTTOMLEFT", PAD - 4, 12)
    check.label = f:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
    check.label:SetPoint("LEFT", check, "RIGHT", 4, 0)
    check.label:SetText(L["Tell me what's new after an update"])
    ns.SkinText(check.label)
    check:SetScript("OnClick", function(self) ns.SetWhatsNew(self:GetChecked() and true or false) end)
    ns.SkinCheck(check)
    f.check = check
    ns.SkinWindow(f)
    f:SetScript("OnShow", function(self)
        self:Raise()
        Fill()
    end)
    ns.EscapeCloses(f)
    f:Hide()
    ns.GamepadWindow(f)
    ns.ScaleWindow(f)
end

function ns.ShowWhatsNew()
    if not win then CreateWindow() end
    if win:IsShown() then
        Fill()
    else
        ns.PlaceWindow(win)
        win:Show()
    end
end
