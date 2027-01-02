-- Alts Forever options: everything the slash commands do, by clicking. A page under
-- Options > AddOns, a minimap button and the minimap's addon compartment entry (click:
-- overview, right-click: options menu), the same menu from the overview's cog button, and
-- "Forget" on a character row's right-click menu. Menus and pop-ups are only built when
-- clicked.
local ADDON, ns = ...
if ns.disabled then return end -- another copy of Alts Forever is running (Core.lua)
local L = ns.L

local GREY = "|cff9d9d9d"

---------------------------------------------------------------------------
-- Actions shared by the slash commands, menus and settings page
---------------------------------------------------------------------------
function ns.SetSkillups(on)
    ns.db.skillupsOff = not on or nil
    ns.InvalidateCache()
end

-- Window size (a player's request, 2026-10-16: they play at UI scale 0.53): our own
-- windows scaled together, on top of the game's UI scale. Tooltips follow the game's.
-- With EllesmereUI and no size of our own chosen (db.scale nil), they follow its Window
-- Scale (the owner's wish, same day): EllesmereUIDB.panelScale, read only, not part of its
-- official API. Its options panel is pinned to screen pixels times that; with its
-- pixel-perfect UI scale (0.53 is 1440p's) UIParent is too, so the two match exactly.
local MIN_SCALE, MAX_SCALE = 0.5, 3
local windows = {}

local function Clamp(scale)
    return math.max(MIN_SCALE, math.min(MAX_SCALE, math.floor(scale * 100 + 0.5) / 100))
end

-- EllesmereUI's Window Scale, or nil without EllesmereUI (1 if it hasn't set one).
local function EllesmereScale()
    if type(EllesmereUI) ~= "table" then return nil end
    local v = type(EllesmereUIDB) == "table" and EllesmereUIDB.panelScale
    if type(v) == "number" and v == v and v > 0 then return Clamp(v) end
    return 1
end

function ns.HasEllesmereScale() return EllesmereScale() ~= nil end
function ns.FollowsEllesmere() return ns.db.scale == nil and EllesmereScale() ~= nil end
function ns.WindowScale() return ns.db.scale or EllesmereScale() or 1 end

-- Positions are in a window's own scaled units: one placed against the screen keeps its
-- centre where it was. One anchored to another of ours (gear, reputation) follows that.
local function Rescale(f, scale)
    local old = f:GetScale() or 1
    -- The game keeps scales less exactly than we work them out: the same, to a hair.
    if math.abs(old - scale) < 0.0005 then return end
    local x, y = f:GetCenter()
    local _, rel = f:GetPoint()
    f:SetScale(scale)
    if x and y and (rel == nil or rel == UIParent) then
        f:ClearAllPoints()
        f:SetPoint("CENTER", UIParent, "BOTTOMLEFT", x * old / scale, y * old / scale)
    end
end

-- A window's scale: the size chosen, or less if it set f.maxScale (the most at which it
-- still fits on screen: Lockouts.lua).
local function ScaleFor(f)
    local scale = ns.WindowScale()
    if f.maxScale and f.maxScale < scale then return f.maxScale end
    return scale
end

-- After a window changes its maxScale.
function ns.FitWindow(f) Rescale(f, ScaleFor(f)) end

-- For a list window that never grows past the screen (Lockouts.lua, Dungeons.lua): the
-- screen's width and height in the window's units, 0 = not known, no limit. A window size so
-- big that even its narrowest layout or fewest rows don't fit (300% on a small screen): it's
-- drawn smaller, just enough to fit.
function ns.ScreenRoom(f, minWidth, minHeight)
    local w, h = UIParent:GetWidth(), UIParent:GetHeight()
    local most = math.huge
    if w > 0 then most = w / minWidth end
    if h > 0 then most = math.min(most, h / minHeight) end
    f.maxScale = most < ns.WindowScale() and math.floor(most * 100) / 100 or nil
    ns.FitWindow(f)
    local scale = math.min(ns.WindowScale(), f.maxScale or math.huge)
    return w / scale, h / scale
end

-- Which of a list window's rows[1..n] show, from `offset` rows down, in `room` units of
-- height but at least `least` of them: the offset (never past the last page) and the last row
-- shown. Measured by where the rows sit (row.top), as the gaps between sections take room too.
-- Sets the window's page buttons and footer (f.up, f.down, f.footer), and how many rows a
-- page down and a page up go (f.pageRows, f.pageUp).
function ns.PageRows(f, rows, n, offset, height, least, room)
    local function Fits(from, to) return rows[from].top - (rows[to].top - height) <= room end
    local function LastFrom(from)
        local i = from
        while i < n and Fits(from, i + 1) do i = i + 1 end
        return math.max(i, math.min(n, from + least - 1))
    end
    local paging = LastFrom(1) < n
    if paging then
        local lowest = n -- the first row of the last page
        while lowest > 1 and Fits(lowest - 1, n) do lowest = lowest - 1 end
        offset = math.max(0, math.min(offset, lowest - 1))
    else
        offset = 0
    end
    local last = LastFrom(offset + 1)
    f.pageRows = last - offset
    -- The page before may hold fewer rows than this one (gaps): as many as fit above this one's
    -- first row, so none is skipped on the way up.
    local first = offset
    while first > 1 and (Fits(first - 1, offset) or offset - first + 2 <= least) do first = first - 1 end
    f.pageUp = offset - math.max(first, 1) + 1
    f.footer:SetText(paging and ("|cff9d9d9d" .. (offset + 1) .. "-" .. last .. " " .. L["of %d (scroll for more)"]:format(n) .. "|r") or "")
    f.up:SetShown(paging)
    f.down:SetShown(paging)
    f.up:SetEnabled(offset > 0)
    f.down:SetEnabled(last < n)
    return offset, last, paging
end

-- Lays the open ones of those windows out again: another size is another number of columns
-- and rows that fit.
local function Refit()
    for _, f in ipairs(windows) do
        if f.refit and f:IsShown() then f.refit() end
    end
end

-- Such a window, once, when it's created: `fill` lays it out and fills it. Done again while
-- it's open when our window size, the game's UI scale or the screen changes.
local fitting
function ns.FitsScreen(f, fill)
    f.refit = fill
    if fitting then return end
    fitting = true
    ns.On("UI_SCALE_CHANGED", Refit)
    ns.On("DISPLAY_SIZE_CHANGED", Refit)
end

local function ApplyScale()
    for _, f in ipairs(windows) do Rescale(f, ScaleFor(f)) end
    Refit()
    if ns.BagsWindowChanged then ns.BagsWindowChanged() end -- its default height is a share of the screen
end

-- EllesmereUI's slider calls SetPanelScale (its panel creates it when first opened): once
-- it exists, our open windows follow its slider live. Hooked once, guarded.
local hookedEllesmere
local function HookEllesmere()
    if hookedEllesmere or type(EllesmereUI) ~= "table" or type(EllesmereUI.SetPanelScale) ~= "function" then return end
    hookedEllesmere = true
    pcall(hooksecurefunc, EllesmereUI, "SetPanelScale", function()
        if ns.FollowsEllesmere() then ApplyScale() end
    end)
end

local issecretvalue = issecretvalue or function() return false end

-- A new window of ours, in the frame the game's own windows use (DefaultPanelTemplate: a
-- border and title bar drawn from the pieces Forever has its own art for, the bronze
-- frame), to which we add the game's close button and inset. Until 1.5.1 they used the
-- older BasicFrameTemplateWithInset, which draws the grey frame from before Forever; it is
-- still the fallback if this client lacks the new one, and a bare frame after that
-- (f.plainFrame: the caller gives it a backdrop if it wants one).
local function HideParent(self) self:GetParent():Hide() end

-- The game's close button hides its window through HideUIPanel, which refuses an addon's
-- window in combat ("Interface action failed because of an AddOn"; Blizzard_UIParentPanelManager
-- CheckProtectedFunctionsAllowed): the owner couldn't close the overview mid-fight, 2026-11-26.
-- Our windows aren't UI panels, so ours just hide their window, in combat too.
function ns.CloseHides(button)
    if button and button.SetScript then button:SetScript("OnClick", HideParent) end
    return button
end

function ns.NewWindow(name)
    local ok, f = pcall(CreateFrame, "Frame", name, UIParent, "DefaultPanelTemplate")
    if ok and type(f.TitleContainer) == "table" then
        f.TitleText = f.TitleContainer.TitleText
        local closed, close = pcall(CreateFrame, "Button", nil, f, "UIPanelCloseButtonDefaultAnchors")
        if not closed then
            close = CreateFrame("Button", nil, f, "UIPanelCloseButton")
            close:SetPoint("TOPRIGHT", 0, 3)
        end
        f.CloseButton = ns.CloseHides(close)
        local inset, box = pcall(CreateFrame, "Frame", nil, f, "InsetFrameTemplate")
        if inset then
            box:SetPoint("TOPLEFT", 4, -24)
            box:SetPoint("BOTTOMRIGHT", -6, 4)
            f.Inset = box
        end
        f.newFrame = true
        ns.OverTitle(f, close)
        return f
    end
    if ok then f:Hide() end
    ok, f = pcall(CreateFrame, "Frame", name, UIParent, "BasicFrameTemplateWithInset")
    if not ok then
        f = CreateFrame("Frame", name, UIParent, "BackdropTemplate")
        f.plainFrame = true
    end
    ns.CloseHides(f.CloseButton or _G[name .. "CloseButton"])
    return f
end

-- The game's own art as its windows draw it, at no stretch: scaled to cover the space w x h
-- and cut to fit (the top kept, or with `middle` its middle; the sides cut evenly), from the
-- atlas's file and texture coordinates. Hidden, false, if the client hasn't got it.
function ns.GameArt(tex, atlas, w, h, middle)
    local info = atlas and C_Texture and C_Texture.GetAtlasInfo and C_Texture.GetAtlasInfo(atlas)
    if type(info) ~= "table" or issecretvalue(w) or issecretvalue(h) or type(w) ~= "number"
        or type(h) ~= "number" or w <= 0 or h <= 0 then
        tex:Hide()
        return false
    end
    local aw, ah, file = info.width, info.height, info.file or info.filename
    local l, r, t, b = info.leftTexCoord, info.rightTexCoord, info.topTexCoord, info.bottomTexCoord
    if type(aw) == "number" and type(ah) == "number" and aw > 0 and ah > 0 and file and type(l) == "number"
        and type(r) == "number" and type(t) == "number" and type(b) == "number" then
        local s = math.max(w / aw, h / ah)
        local across, down = w / (aw * s), h / (ah * s) -- the share of it that fits
        local from = (1 - across) / 2
        local start = middle and (1 - down) / 2 or 0
        tex:SetTexture(file)
        tex:SetTexCoord(l + (r - l) * from, l + (r - l) * (from + across), t + (b - t) * start, t + (b - t) * (start + down))
    else
        tex:SetAtlas(atlas)
    end
    tex:Show()
    return true
end

-- The game's copper background (its character window's, UI-Character-Info-General-BG,
-- Blizzard_UIPanels_Game Camelot/CharacterFrame.xml; owner 2026-12-02: in place of our black)
-- over a frame, inset by l, t, r, b as SetPoint offsets; fitted again as the frame's size
-- changes, and by its .Fit(). `middle`: its middle band where it's cut, not its top (the
-- overview: wide and short, so the top band alone read nearly black; owner 2026-12-02).
local COPPER = "UI-Character-Info-General-BG"
local SHADE_H, SHADE_A = 40, 0.6 -- the darker bands at a middle cut's top and bottom

function ns.CopperBackground(holder, l, t, r, b, middle)
    local tex = holder:CreateTexture(nil, "BACKGROUND", nil, 2)
    tex:SetPoint("TOPLEFT", holder, "TOPLEFT", l, t)
    tex:SetPoint("BOTTOMRIGHT", holder, "BOTTOMRIGHT", r, b)
    tex:Hide()
    local function Fit()
        local w, h = holder:GetWidth(), holder:GetHeight()
        if issecretvalue(w) or issecretvalue(h) or type(w) ~= "number" or type(h) ~= "number" then return end
        ns.GameArt(tex, COPPER, w - l + r, h + t - b, middle)
    end
    -- Cut from its middle, it loses its own darker top and bottom (the game's Reputation list
    -- shows them; owner's screenshot, 2026-12-02): a black band fading in at each, over it.
    if middle and CreateColor then
        tex.shades = {}
        for i, edge in ipairs({ "TOP", "BOTTOM" }) do
            local band = holder:CreateTexture(nil, "BACKGROUND", nil, 3)
            band:SetColorTexture(1, 1, 1, 1)
            band:SetPoint(edge .. "LEFT", tex, edge .. "LEFT", 0, 0)
            band:SetPoint(edge .. "RIGHT", tex, edge .. "RIGHT", 0, 0)
            band:SetHeight(SHADE_H)
            local dark, clear = CreateColor(0, 0, 0, SHADE_A), CreateColor(0, 0, 0, 0)
            -- A vertical gradient runs from its bottom (first colour) to its top.
            if edge == "TOP" then band:SetGradient("VERTICAL", clear, dark) else band:SetGradient("VERTICAL", dark, clear) end
            band:Hide()
            tex.shades[i] = band
        end
    end
    local function Fitted()
        Fit()
        for _, band in ipairs(tex.shades or {}) do band:SetShown(tex:IsShown()) end
    end
    holder:HookScript("OnSizeChanged", Fitted)
    tex.Fit = Fitted
    Fitted()
    return tex
end

-- Buttons of ours on a window's title bar: the new frame draws its border and title bar
-- from a child frame at level 500, so they go above it, as the game's close button (510).
function ns.OverTitle(f, ...)
    if not f.newFrame then return end
    local level = type(f.NineSlice) == "table" and f.NineSlice:GetFrameLevel() or f:GetFrameLevel()
    if issecretvalue(level) or type(level) ~= "number" then return end
    level = math.max(level + 10, 510)
    for i = 1, select("#", ...) do
        local b = select(i, ...)
        if b then b:SetFrameLevel(level) end
    end
end

-- Each window, once, when it's created. Checked again each time it opens: EllesmereUI's
-- Window Scale may have changed while it was closed.
function ns.ScaleWindow(f)
    windows[#windows + 1] = f
    f:SetScale(ScaleFor(f))
    f:HookScript("OnShow", function(self)
        HookEllesmere()
        Rescale(self, ScaleFor(self))
    end)
end

-- Sets our own size (1 = 100%), kept between 50% and 300%; returns what it was set to.
function ns.SetWindowScale(scale)
    scale = Clamp(scale)
    ns.db.scale = scale
    ApplyScale()
    return scale
end

-- Back to the default: EllesmereUI's Window Scale if it's installed, else 100%.
function ns.FollowEllesmere()
    ns.db.scale = nil
    ApplyScale()
end

function ns.ScaleText(scale) return ("%d%%"):format(math.floor((scale or ns.WindowScale()) * 100 + 0.5)) end

-- Removes a character; returns false and a reason if it can't.
function ns.ForgetCharacter(key)
    if not ns.db.chars[key] then return false, L["No character named '%s'."]:format(tostring(key)) end
    if key == ns.charKey then return false, L["You can't forget the character you're logged in on."] end
    ns.db.chars[key] = nil
    -- Remembered, so a sync with another account doesn't bring them back (Sync.lua) unless
    -- they're played again.
    ns.db.forgotten = ns.db.forgotten or {}
    ns.db.forgotten[key] = time()
    if ns.db.syncWith then ns.db.syncWith[key] = nil end
    if ns.SyncForget then ns.SyncForget(key) end -- a swap running with them, and the next
    if ns.db.pinned then ns.SetPinned(key, false) end
    if ns.db.hiddenChars then
        ns.db.hiddenChars[key] = nil
        if next(ns.db.hiddenChars) == nil then ns.db.hiddenChars = nil end
    end
    if ns.ForgetMailRules then ns.ForgetMailRules(key) end
    if ns.GuildBanksForget then ns.GuildBanksForget(key) end
    ns.PruneRecipeInfo()
    ns.InvalidateCache()
    if ns.LockoutsChanged then ns.LockoutsChanged() end -- an open Lockouts window may list them
    if ns.DungeonsChanged then ns.DungeonsChanged() end -- and an open Dungeons window
    if ns.ReputationChanged then ns.ReputationChanged() end -- and an open Reputation panel
    if ns.RecipesChanged then ns.RecipesChanged() end -- closes their profession window
    -- The character sheet's anvils may list what they could craft.
    if ns.CharacterSheetChanged then ns.CharacterSheetChanged() end
    return true
end

-- The confirmation pop-up. Added to Blizzard's StaticPopupDialogs only the first time
-- it's needed, and never by assigning the global itself: writing a Blizzard global from
-- addon code taints every secure read of it, and Esc (ToggleGameMenu) reads this one
-- before SpellStopCasting, which then got blocked (ADDON_ACTION_FORBIDDEN).
local function ForgetDialog()
    if StaticPopupDialogs.ALTSFOREVER_FORGET then return end
    StaticPopupDialogs.ALTSFOREVER_FORGET = {
        text = L["Forget %s?\n\nAlts Forever removes their items, gold, gear and recipes. They're recorded again next time you log in on them."],
        button1 = YES or "Yes",
        button2 = NO or "No",
        OnAccept = function(_, key)
            local ok, why = ns.ForgetCharacter(key)
            ns.Print(ok and L["Forgot %s."]:format(key) or why)
            if ns.RefreshOverview then ns.RefreshOverview() end
        end,
        timeout = 0,
        whileDead = true,
        hideOnEscape = true,
        preferredIndex = 3,
    }
end

---------------------------------------------------------------------------
-- Menus
---------------------------------------------------------------------------
local function TooltipsSelected() return ns.TooltipsOn() end
local function CountsSelected() return ns.CountsOn() end
local function CraftTipsSelected() return ns.CraftTipsOn() end
local function RecipeTipsSelected() return ns.RecipeTipsOn() end
local function CratesSelected() return ns.CratesOn() end
local function GoldTipSelected() return ns.GoldTipOn() end
local function BarsSelected() return ns.BarsOn() end
local function SkillupsSelected() return ns.SkillupsOn() end
local function UpgradesSelected() return ns.UpgradesOn() end
local function AnvilsSelected() return ns.AnvilsOn() end
local function InspectAnvilsSelected() return ns.InspectAnvilsOn() end
local function SendToAltSelected() return ns.SendToAltOn() end
local function StatsSelected() return ns.StatsOn() end
local function LegacySelected() return ns.LegacyRemindersOn() end
local function CooldownNoticesSelected() return ns.CooldownNoticesOn() end
local function WhatsNewSelected() return ns.WhatsNewOn() end
local function RulesetsSelected() return ns.OtherRulesetsOn() end
local function ToggleRulesets() ns.SetOtherRulesets(not ns.OtherRulesetsOn()) end
local function OtherCharsSelected() return ns.OtherCharsShown() end
local function OtherGoldSelected() return ns.OtherGoldCounted() end
local function ItemNamesSelected() return ns.ItemNamesOn() end
local function MinimapSelected() return ns.MinimapButtonOn() end

---------------------------------------------------------------------------
-- Options > AddOns > Alts Forever
-- A "canvas" page (as Keystance, EllesmereUI and BugSack have): Blizzard's panel only
-- hosts our own frame, with the logo, an Open overview button and the settings as tick
-- boxes. None of Blizzard's setting objects (RegisterProxySetting and friends) are used,
-- so our values never run through Blizzard's settings code (a test keeps it that way).
-- The page is registered at login but only built the first time it's shown.
---------------------------------------------------------------------------
local category, canvas

-- Opens the overview from the page: Blizzard's panel closes first and the overview opens
-- a frame later (as EllesmereUI does), so nothing of ours runs inside its closing. In
-- combat the panel is left alone.
-- Opens one of our windows from the page: the Options window closes first (not in
-- combat), so ours isn't left behind it, then ours opens a frame later.
local function OpenFromOptions(open)
    if not InCombatLockdown() and SettingsPanel and SettingsPanel:IsShown() and HideUIPanel then
        HideUIPanel(SettingsPanel)
    end
    if C_Timer and C_Timer.After then
        C_Timer.After(0, open)
    else
        open()
    end
end

local function OpenOverviewFromOptions()
    OpenFromOptions(function() ns.ToggleOverview(true) end)
end

local function OpenWeightsFromOptions()
    OpenFromOptions(function() ns.ShowWeights() end)
end

local function OpenHiddenItemsFromOptions()
    OpenFromOptions(function() ns.ShowHiddenItems() end)
end

local function Tooltip(owner, title, text)
    GameTooltip:SetOwner(owner, "ANCHOR_RIGHT")
    GameTooltip:AddLine(title)
    GameTooltip:AddLine(text, 1, 1, 1, true)
    GameTooltip:Show()
end

-- The tick boxes, in this order in f.checks; `section` is where the pages put each one.
-- `sub` ones sit indented under the one before; with `needs` they grey out while that is
-- off (the owner's layout, 2026-11-08), keeping their ticks for when it's turned back on.
local SETTINGS = {
    { L["Show Alts Forever in tooltips"], TooltipsSelected, function(on) ns.SetTooltips(on) end,
        L["Everything Alts Forever adds to tooltips: item counts, Can craft and recipes, upgrades, Waylaid Crates, gold on your bag money and the XP and reputation bars. Untick it to leave tooltips as the game shows them; the overview, bags, bank, search and lockouts still work. The boxes under it turn each part on or off. Same as /af tooltips."], section = "tooltips" },
    { L["Show alts' gold on bag money"], GoldTipSelected, function(on) ns.SetGoldTip(on) end,
        L["Hovering the gold in your bags lists every character's gold and the total. Same as /af gold."], section = "tooltipsMore", sub = true, needs = TooltipsSelected },
    { L["Show alts on the XP and reputation bars"], BarsSelected, function(on) ns.SetBars(on) end,
        L["Hovering your XP bar lists your characters still levelling, and the reputation bar their standing with the faction you're watching. Same as /af bars."], section = "tooltipsMore", sub = true, needs = TooltipsSelected },
    { L["Show craftable upgrades on the character sheet"], AnvilsSelected, function(on) ns.SetAnvils(on) end,
        L["An anvil beside a slot on your character sheet means you or an alt can craft an upgrade for it that you can wear now and that binds when equipped. Hover or click it to see which. Same as /af anvils."], section = "upgrades" },
    { L["Show craftable upgrades when inspecting a player"], InspectAnvilsSelected, function(on) ns.SetInspectAnvils(on) end,
        L["An anvil beside a slot in the inspect window means you or an alt can craft an upgrade for that player that they can wear now and that binds when equipped. Hover or click it to see which. Same as /af inspect."], section = "upgrades" },
    { L["Send mail to alts"], SendToAltSelected, function(on) ns.SetSendToAlt(on) end,
        L["An arrow next to the To box at the mailbox to pick one of your characters, and your mail rules. Same as /af sendmail."], section = "mail" },
    { L["Show session stats"], StatsSelected, function(on) ns.SetStats(on) end,
        L["Off by default. Your XP bar shows this session's XP and time to level; your bag gold shows gold gained or lost this session, today and this week. Same as /af stats."], section = "extras" },
    { L["Legacy reminders"], LegacySelected, function(on) ns.SetLegacyReminders(on) end,
        L["Says in chat when the character you log in on has Legacy points to spend, and when you earn one. Same as /af legacy on or off."], section = "extras" },
    { L["Cooldown reminders"], CooldownNoticesSelected, function(on) ns.SetCooldownNotices(on) end,
        L["Says in chat when one of your characters' cooldowns comes ready (profession cooldowns, the Salt Shaker, Dedicated Study), including any that came ready while you were logged out. Same as /af cooldowns on or off."], section = "extras" },
    { L["Save item names for use outside the game"], ItemNamesSelected, function(on) ns.SetItemNames(on) end,
        L["Off by default. Only for reading Alts Forever's saved file (AltsForever.lua in your WTF folder) with other programs: it saves the name and quality of every item your characters have when you log out. It adds nothing in the game and uses a little more memory, so leave it off unless you need it. Same as /af itemnames."], section = "extras" },
    { L["Show minimap button"], MinimapSelected, function(on) ns.SetMinimapButton(on) end,
        L["Same as /af minimap. Alts Forever is also in the minimap's addon menu."], section = "windows" },
    { L["Larger text in Alts Forever's windows"], function() return ns.LargeText() end, function(on)
            ns.SetLargeText(on)
            ns.Print(L["Type /reload to see the change in windows already opened."])
        end,
        L["Uses the game's normal text size instead of the small one in Alts Forever's windows, for easier reading; the overview's columns widen to fit. Windows already opened change after /reload. Same as /af largetext."], section = "windows" },
    { L["Open the overview when you start playing"], function() return ns.OpenAtLoginOn() end, function(on) ns.SetOpenAtLogin(on) end,
        L["Off by default. Opens the overview when you log in after the game was closed, or after at least 15 minutes logged out; not on /reload or when you switch to another character. Same as /af atlogin."], section = "windows" },
    { L["Overview: show other rulesets and factions"], OtherCharsSelected, function(on) ns.SetOtherChars(on) end,
        L["The overview lists your characters on other rulesets (Normal, PvP...) and the other faction too, under their own headings. Untick to see only the characters you can mail from here. Same as /af rulesets overview."], section = "worlds" },
    { L["Count other rulesets and factions in gold totals"], OtherGoldSelected, function(on) ns.SetOtherGold(on) end,
        L["Off by default: gold totals in the overview and on your bag money count only characters you can mail from here, since gold can't be sent to another ruleset or faction. Each group's heading in the overview still shows its own gold. Same as /af rulesets gold."], section = "worlds" },
    -- The mail rules' two boxes (MailRules.lua), also in the Mail rules window; they do
    -- nothing while Send mail to alts is off, so they grey out with it.
    { L["Fill in the To box from these rules"], function() return ns.MailFillOn() end, function(on) ns.SetMailFill(on) end,
        L["When the first item you attach has a rule, its character goes in the To box, unless you've typed or picked a name."],
        section = "mail", sub = true, needs = SendToAltSelected },
    { L["Show the Pack button at the mailbox"], function() return ns.MailPackOn() end, function(on) ns.SetMailPack(on) end,
        L["A button above the attachments that attaches from your bags what your rules send to that character."],
        section = "mail", sub = true, needs = SendToAltSelected },
    { L["Name each character's class in the mailbox's lists"], function() return ns.MailClassesOn() end, function(on) ns.SetMailClasses(on) end,
        L["Adds the class after each name in the list beside the To box and in the Pack button's right-click menu."],
        section = "mail", sub = true, needs = SendToAltSelected },
    -- Automatic sync (Sync.lua), also in the Sync window.
    { L["Sync by itself when both are online"], function() return ns.SyncAutoOn() end, function(on) ns.SetSyncAuto(on) end,
        L["Once you've synced, your accounts swap changes by themselves whenever both are online: when either logs in, then every 10 minutes. Same as /af sync auto."],
        section = "sync" },
    { L["Tell me what's new after an update"], WhatsNewSelected, function(on) ns.SetWhatsNew(on) end,
        L["After Alts Forever updates, says so once in chat with a link to what's new. What's new is also in the minimap button's menu. Same as /af new on or off."], section = "extras" },
}

-- The parts of item tooltips, each Always, only with Shift, or Never (Tooltip.lua
-- ns.TipMode): a grid of radio buttons on the page under "Show Alts Forever in tooltips".
local MODES = { "always", "shift", "never" }
local TIP_HELP = {
    counts = L["Item tooltips list how many of the item each of your characters has, and where. Set it to Never if another addon, such as Baganator, already shows them; Can craft, skill-ups, upgrades and crates stay. /af counts turns it on or off."],
    total = L["The Total line above your characters' counts in item tooltips."],
    crafting = L["Item tooltips name which of your characters can craft the item. /af crafting turns it on or off."],
    skillups = L["On materials, the recipes your characters can still skill up with (Skill-ups). Never also leaves skill-ups out of Can craft and the overview. /af skillups turns it on or off."],
    recipes = L["Recipe tooltips say whether each of your characters knows the recipe, can learn it or needs more skill. /af recipes turns it on or off."],
    upgrades = L["Item tooltips name which of your characters an item would be an upgrade for, judged by their talents. Right-click a character in the overview to change their role; Upgrade weights..., on the Upgrades page, changes what each stat is worth. /af upgrades turns it on or off."],
    crates = L["A Waylaid Crate's tooltip shows how much of each material it asks for your characters have. /af crates turns it on or off."],
    guildbank = L["Item tooltips list how many your guild's bank held when one of your characters last opened it, under your characters and not in their Total. The Guild bank view in the bags window shows it tab by tab. Never also stops reading the guild bank. /af guildbank turns it on or off."],
    rulesets = L["Tooltips also list your characters on other rulesets (Normal, PvP...) and the other faction, under their own heading. They can't trade or mail with this one, so they're Never by default; the overview has its own settings for them. /af rulesets turns it on or off."],
}

function ns.TipPartName(part)
    if part == "counts" then return L["Item counts"]
    elseif part == "total" then return L["Total line"]
    elseif part == "crafting" then return L["Can craft"]
    elseif part == "skillups" then return L["Skill-ups"]
    elseif part == "recipes" then return L["Recipe status"]
    elseif part == "upgrades" then return L["Upgrades"]
    elseif part == "crates" then return L["Waylaid Crate materials"]
    elseif part == "guildbank" then return L["Guild bank"]
    elseif part == "rulesets" then return L["Other rulesets and factions"] end
    return part
end

function ns.TipModeName(mode)
    if mode == "shift" then return L["Shift"] elseif mode == "never" then return L["Never"] end
    return L["Always"]
end

local function RefreshCanvas(f)
    local tips = ns.TooltipsOn()
    local shade = tips and 1 or 0.5
    for i, check in pairs(f.checks) do
        local entry = SETTINGS[i]
        check:SetChecked(entry[2]() and true or false)
        if entry.needs then
            local on = entry.needs() and true or false
            local grey = on and 1 or 0.5
            check:SetEnabled(on)
            check.label:SetTextColor(grey, grey, grey)
        end
    end
    for part, row in pairs(f.modes or {}) do
        local mode = ns.TipMode(part)
        for _, m in ipairs(MODES) do
            row[m]:SetChecked(m == mode)
            row[m]:SetEnabled(tips)
        end
        row.label:SetTextColor(shade, shade, shade)
    end
    for _, head in ipairs(f.modeHeads or {}) do head:SetAlpha(tips and 1 or 0.5) end
    if f.slider then
        f.filling = true -- setting it isn't the player moving it
        f.slider:SetValue(ns.WindowScale() * 100)
        f.filling = nil
        f.scaleText:SetText(ns.ScaleText())
        f.followEui:SetShown(ns.HasEllesmereScale())
        f.followEui:SetChecked(ns.FollowsEllesmere())
    end
    for place, label in pairs(f.icons or {}) do
        label:SetText(ns.PlaceName(place) .. ":  " .. ns.PlaceMarkup(place) .. " 23")
    end
end

function ns.RefreshOptionsIcons()
    if canvas and canvas.built then RefreshCanvas(canvas) end
end

-- A section's gold heading, at a point on the page.
local function Heading(f, text, ...)
    local h = f:CreateFontString(nil, "OVERLAY", "GameFontNormal")
    h:SetPoint(...)
    h:SetText(text)
    ns.SkinText(h)
    return h
end

-- The section's tick boxes under its heading; returns the last one and how far it's
-- indented. A `sub` one is indented under the one before it.
local INDENT = 20
local function Checks(f, p, section, above, aboveIndent)
    -- Under the heading, rather than under another tick box (or a row indented by aboveIndent).
    local first, indent = aboveIndent == nil, aboveIndent or 0
    for i, entry in ipairs(SETTINGS) do
        if entry.section == section then
            local check = CreateFrame("CheckButton", nil, p, "UICheckButtonTemplate")
            check:SetSize(26, 26)
            check.page = p
            local dx = (entry.sub and INDENT or 0) - indent
            check:SetPoint("TOPLEFT", above, "BOTTOMLEFT", (first and -2 or 0) + dx, first and -6 or -2)
            first, indent = false, entry.sub and INDENT or 0
            local label = p:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
            label:SetPoint("LEFT", check, "RIGHT", 4, 0)
            label:SetText(entry[1])
            check.label = label
            check:SetScript("OnClick", function(self)
                entry[3](self:GetChecked() and true or false)
                RefreshCanvas(f)
            end)
            check:SetScript("OnEnter", function(self) Tooltip(self, entry[1], entry[4]) end)
            check:SetScript("OnLeave", function() GameTooltip:Hide() end)
            ns.SkinCheck(check)
            ns.SkinText(label)
            f.checks[i] = check
            above = check
        end
    end
    return above, first and 0 or indent
end

-- The grid of tooltip parts: a heading row (Always, Shift, Never over their columns), then a
-- row per part with its name and three radio buttons. Indented under the box above it;
-- returns the last row.
-- The names' width, and from one column's centre to the next. "Other rulesets and factions"
-- is ~143 wide in English (owner's screenshot, 2026-11-26); the grid then ends ~50 short of
-- the right column, which starts a little past the page's middle (RIGHT_COLUMN).
local GRID_LABEL, GRID_COL = 165, 40
local function TipGrid(f, p, above)
    f.modes, f.modeHeads = {}, {}
    local head = CreateFrame("Frame", nil, p)
    head:SetSize(GRID_LABEL + 3 * GRID_COL, 16)
    head:SetPoint("TOPLEFT", above, "BOTTOMLEFT", INDENT, -4)
    for j, mode in ipairs(MODES) do
        local fs = head:CreateFontString(nil, "OVERLAY", ns.Font("GameFontNormalSmall"))
        fs:SetPoint("CENTER", head, "LEFT", GRID_LABEL + (j - 0.5) * GRID_COL, 0)
        fs:SetText(ns.TipModeName(mode))
        ns.SkinText(fs)
        f.modeHeads[j] = fs
    end
    local row = head
    for _, part in ipairs(ns.TIP_PARTS) do
        local r = CreateFrame("Frame", nil, p)
        r:SetSize(GRID_LABEL + 3 * GRID_COL, 22)
        r:SetPoint("TOPLEFT", row, "BOTTOMLEFT", 0, row == head and -2 or 0)
        local label = r:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
        label:SetPoint("LEFT", r, "LEFT", 4, 0)
        label:SetWidth(GRID_LABEL - 8)
        label:SetJustifyH("LEFT")
        label:SetText(ns.TipPartName(part))
        ns.SkinText(label)
        -- A long name (other languages) wraps to a second line; the row grows to hold it.
        local h = label.GetStringHeight and label:GetStringHeight()
        if type(h) == "number" and h + 6 > 22 then r:SetHeight(h + 6) end
        local cells = { label = label, frame = r }
        for j, mode in ipairs(MODES) do
            local b = CreateFrame("CheckButton", nil, r, "UIRadioButtonTemplate")
            b:SetSize(16, 16)
            b:SetPoint("CENTER", r, "LEFT", GRID_LABEL + (j - 0.5) * GRID_COL, 0)
            b.part, b.mode = part, mode
            b:SetScript("OnClick", function()
                ns.SetTipMode(part, mode)
                RefreshCanvas(f)
            end)
            b:SetScript("OnEnter", function(self)
                Tooltip(self, ns.TipPartName(part) .. ": " .. ns.TipModeName(mode),
                    TIP_HELP[part] .. "\n\n" .. L["Always: in every item tooltip. Shift: only while you hold Shift. Never: left out. /af shift lists them all."])
            end)
            b:SetScript("OnLeave", function() GameTooltip:Hide() end)
            ns.SkinRadio(b)
            cells[mode] = b
        end
        f.modes[part] = cells
        row = r
    end
    return row
end

-- The pages (owner, 2026-12-03: the one page had filled up): Alts Forever itself, then a
-- sub-page each for Tooltips, Upgrades, Mail and Extras under it in the Options list, as
-- other addons have (Settings.RegisterCanvasLayoutSubcategory: each is a canvas, our own
-- frame, like the main page). Every page is built the first time any of them shows, so the
-- tick boxes, grid and slider all live on the main page's frame (`canvas`: f.checks, f.modes,
-- f.slider...), each parented to its own page.
local TOP, GAP = -164, 20
local RIGHT_COLUMN = 34 -- from the page's middle: room after the tooltip grid
local PAGES = {
    { id = "tooltips", name = L["Tooltips"], frame = "AltsForeverOptionsTooltips" },
    { id = "upgrades", name = L["Upgrades"], frame = "AltsForeverOptionsUpgrades" },
    { id = "mail", name = L["Mail"], frame = "AltsForeverOptionsMail" },
    { id = "extras", name = L["Extras"], frame = "AltsForeverOptionsExtras" },
}
local pages, subcategories = {}, {} -- by id: each sub-page's frame and its category
local NAV = { { id = "general", name = L["General"] } } -- the page buttons: page = sub-page id
for _, page in ipairs(PAGES) do NAV[#NAV + 1] = { id = page.id, name = page.name, page = page.id } end

-- A button that opens one of our windows from a page (OpenFromOptions), with its tooltip;
-- wider than `width` if its text (other languages) needs it.
local function WindowButton(p, width, text, open, title, help)
    local b = CreateFrame("Button", nil, p, "UIPanelButtonTemplate")
    b:SetText(text)
    local w = b.GetTextWidth and b:GetTextWidth()
    if issecretvalue(w) or type(w) ~= "number" then w = 0 end
    b:SetSize(math.max(width, math.ceil(w) + 24), 22)
    b:SetScript("OnClick", open)
    b:SetScript("OnEnter", function(self) Tooltip(self, title, help) end)
    b:SetScript("OnLeave", function() GameTooltip:Hide() end)
    ns.SkinButton(b)
    return b
end

-- Window size: a slider in 5% steps with the size beside it (as EllesmereUI's Window
-- Scale), plain (no template, as Advanced Graphics Tuner's) so it looks the same in any skin.
local function SizeSlider(f, p, above)
    local sizeLabel = p:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
    sizeLabel:SetPoint("TOPLEFT", above, "BOTTOMLEFT", 4, -8)
    sizeLabel:SetText(L["Window size"])
    ns.SkinText(sizeLabel)
    local slider = CreateFrame("Slider", nil, p)
    slider:SetOrientation("HORIZONTAL")
    slider:SetSize(160, 16)
    slider:SetHitRectInsets(0, 0, -4, -4)
    -- - and + either side, a step each: a controller's D-pad can't drag a slider.
    local smaller = CreateFrame("Button", nil, p, "UIPanelButtonTemplate")
    smaller:SetSize(24, 22)
    smaller:SetPoint("TOPLEFT", sizeLabel, "BOTTOMLEFT", 0, -6)
    smaller:SetText("-")
    slider:SetPoint("LEFT", smaller, "RIGHT", 8, 0)
    local bigger = CreateFrame("Button", nil, p, "UIPanelButtonTemplate")
    bigger:SetSize(24, 22)
    bigger:SetPoint("LEFT", slider, "RIGHT", 8, 0)
    bigger:SetText("+")
    local track = slider:CreateTexture(nil, "BACKGROUND")
    track:SetPoint("LEFT")
    track:SetPoint("RIGHT")
    track:SetHeight(4)
    track:SetColorTexture(1, 1, 1, 0.18)
    local thumb = slider:CreateTexture(nil, "OVERLAY")
    thumb:SetSize(10, 16)
    thumb:SetColorTexture(1, 0.82, 0, 0.95)
    slider:SetThumbTexture(thumb)
    slider:SetMinMaxValues(MIN_SCALE * 100, MAX_SCALE * 100)
    slider:SetValueStep(5)
    slider:SetObeyStepOnDrag(true)
    local scaleText = p:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
    scaleText:SetPoint("LEFT", bigger, "RIGHT", 10, 0)
    ns.SkinText(scaleText)
    slider:SetScript("OnValueChanged", function(_, value)
        if f.filling then return end
        scaleText:SetText(ns.ScaleText(ns.SetWindowScale(value / 100)))
        f.followEui:SetChecked(false)
    end)
    local function SizeTooltip(self)
        Tooltip(self, L["Window size"], L["Makes Alts Forever's windows (overview, bags, reputation, gear, icons, craftable upgrades) bigger or smaller, on top of the game's UI scale. Tooltips follow the game's. Same as /af scale."])
    end
    for _, b in ipairs({ slider, smaller, bigger }) do
        b:SetScript("OnEnter", SizeTooltip)
        b:SetScript("OnLeave", function() GameTooltip:Hide() end)
    end
    for b, step in pairs({ [smaller] = -0.05, [bigger] = 0.05 }) do
        b:SetScript("OnClick", function()
            ns.SetWindowScale(ns.WindowScale() + step)
            RefreshCanvas(f)
        end)
        ns.SkinButton(b)
    end
    -- With EllesmereUI: follow its Window Scale (the default) or not. Moving the slider
    -- chooses our own size, which unticks it. Hidden without EllesmereUI.
    local follow = CreateFrame("CheckButton", nil, p, "UICheckButtonTemplate")
    follow:SetSize(26, 26)
    follow:SetPoint("TOPLEFT", smaller, "BOTTOMLEFT", -4, -6) -- in line with the tick boxes above
    local followLabel = p:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
    followLabel:SetPoint("LEFT", follow, "RIGHT", 4, 0)
    followLabel:SetText(L["Same as EllesmereUI's Window Scale"])
    follow:SetScript("OnClick", function(self)
        if self:GetChecked() then ns.FollowEllesmere() else ns.SetWindowScale(ns.WindowScale()) end
        RefreshCanvas(f)
    end)
    follow:SetScript("OnEnter", function(self)
        Tooltip(self, L["Same as EllesmereUI's Window Scale"], L["Your Alts Forever windows take the Window Scale set in EllesmereUI's options. Move the slider to choose a size of your own instead. Same as /af scale eui."])
    end)
    follow:SetScript("OnLeave", function() GameTooltip:Hide() end)
    ns.SkinCheck(follow)
    ns.SkinText(followLabel)
    f.slider, f.scaleText, f.followEui, f.smaller, f.bigger = slider, scaleText, follow, smaller, bigger
end

-- Opens a sub-page by its id (or the main page); false if there's none. Straight from a
-- click or command only (see ns.OpenSettings).
local function OpenPage(id)
    local cat = id and subcategories[id] or category
    if not (cat and Settings.OpenToCategory) then return false end
    if InCombatLockdown() then
        ns.Print(L["The options can't be opened during combat."])
        return true
    end
    local ok, err = pcall(Settings.OpenToCategory, cat:GetID())
    if not ok and geterrorhandler then geterrorhandler()(err) end
    return true
end

-- Every page's top (owner, 2026-12-03: the same on each, so the page buttons stay put as
-- you go between them): the logo, title and Open overview, then a button to each page,
-- General being the main one; the page shown has its own greyed. The sub-pages are in the
-- Options list too, folded under Alts Forever, where they're easy to miss.
local function Header(p, current)
    local logo = p:CreateTexture(nil, "ARTWORK")
    logo:SetSize(56, 56)
    logo:SetPoint("TOPLEFT", 16, -16)
    logo:SetTexture("Interface\\AddOns\\" .. ADDON .. "\\media\\logo.tga") -- the full badge, big enough here
    p.logo = logo
    local title = p:CreateFontString(nil, "OVERLAY", "GameFontNormalLarge")
    title:SetPoint("TOPLEFT", logo, "TOPRIGHT", 10, -6)
    title:SetText("Alts Forever")
    local by = p:CreateFontString(nil, "OVERLAY", ns.Font("GameFontDisableSmall"))
    by:SetPoint("TOPLEFT", title, "BOTTOMLEFT", 0, -4)
    by:SetText(L["All your alts at a glance, by Kadmai"])
    local help = p:CreateFontString(nil, "OVERLAY", ns.Font("GameFontDisableSmall"))
    help:SetPoint("TOPLEFT", by, "BOTTOMLEFT", 0, -4)
    help:SetText(L["Type /af help for every command."])
    for _, fs in ipairs({ title, by, help }) do ns.SkinText(fs) end
    local open = CreateFrame("Button", nil, p, "UIPanelButtonTemplate")
    open:SetSize(180, 24)
    open:SetPoint("TOPRIGHT", p, "TOPRIGHT", -16, -32)
    open:SetText(L["Open overview"])
    open:SetScript("OnClick", OpenOverviewFromOptions)
    open:SetScript("OnEnter", function(self)
        Tooltip(self, L["Open overview"], L["Every character at a glance. Right-click a character there to forget them. Same as /af."])
    end)
    open:SetScript("OnLeave", function() GameTooltip:Hide() end)
    p.open = open
    ns.SkinButton(open)

    local more = Heading(p, L["More settings"], "TOPLEFT", p, "TOPLEFT", 18, -96)
    p.pageButtons = {}
    local left
    for _, page in ipairs(NAV) do
        local b = CreateFrame("Button", nil, p, "UIPanelButtonTemplate")
        b:SetSize(104, 22)
        if left then b:SetPoint("LEFT", left, "RIGHT", 4, 0) else b:SetPoint("TOPLEFT", more, "BOTTOMLEFT", 0, -6) end
        b:SetText(page.name)
        b:SetScript("OnClick", function() OpenPage(page.page) end)
        ns.SkinButton(b)
        if page.id == current then b:SetEnabled(false) end
        p.pageButtons[page.id] = b
        left = b
    end
end

-- The main page (General): the minimap button and window size (left) and the other
-- rulesets' settings (right).
local function BuildMain(f)
    Header(f, "general")
    local display = Heading(f, L["Minimap and windows"], "TOPLEFT", f, "TOPLEFT", 18, TOP)
    SizeSlider(f, f, Checks(f, f, "windows", display))
    local worlds = Heading(f, L["Other rulesets and factions"], "TOPLEFT", f, "TOP", RIGHT_COLUMN, TOP)
    Checks(f, f, "worlds", worlds)
end

-- Tooltips: the switch, the grid of parts and the boxes under it (left), the icons (right).
local function BuildTooltips(f, p)
    local above = Checks(f, p, "tooltips", Heading(p, L["Tooltips"], "TOPLEFT", p, "TOPLEFT", 18, TOP))
    above = TipGrid(f, p, above)
    local last, indent = Checks(f, p, "tooltipsMore", above, INDENT)
    -- The items tooltips leave the counts out of (HiddenItems.lua), as Upgrade weights... on
    -- its page (owner, 2027-01-02).
    local b = WindowButton(p, 150, L["Hidden items..."], OpenHiddenItemsFromOptions, L["Hidden items"],
        L["Choose items whose counts tooltips leave out, such as the Hearthstone, which is left out to start with. Same as /af hidden."])
    b:SetPoint("TOPLEFT", last, "BOTTOMLEFT", 4 - indent, -6)
    f.hiddenItems = b
    local heading = Heading(p, L["Tooltip icons"], "TOPLEFT", p, "TOP", RIGHT_COLUMN, TOP)
    f.icons = {}
    local row = heading
    for i, place in ipairs(ns.ICON_PLACES) do
        local change = CreateFrame("Button", nil, p, "UIPanelButtonTemplate")
        change:SetSize(100, 22)
        change:SetPoint("TOPLEFT", row, "BOTTOMLEFT", 0, i == 1 and -8 or -4)
        change:SetText(L["Change..."])
        change:SetScript("OnClick", function() ns.OpenIconPicker(place) end)
        ns.SkinButton(change)
        local label = p:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
        label:SetPoint("LEFT", change, "RIGHT", 10, 0)
        ns.SkinText(label)
        f.icons[place] = label
        row = change
    end
end

-- Upgrades: the two anvil boxes, then Upgrade weights (Weights.lua). Always clickable: the
-- anvils use the weights too, with upgrades in tooltips Never.
local function BuildUpgrades(f, p)
    local above = Checks(f, p, "upgrades", Heading(p, L["Upgrades"], "TOPLEFT", p, "TOPLEFT", 18, TOP))
    local b = WindowButton(p, 150, L["Upgrade weights..."], OpenWeightsFromOptions, L["Upgrade weights"],
        L["What each stat is worth to each role when upgrades are judged; you can change any of them. Same as /af weights."])
    b:SetPoint("TOPLEFT", above, "BOTTOMLEFT", 4, -6)
    f.weights = b
end

-- Mail: Send mail to alts, the mail rules' two boxes under it (also in the Mail rules
-- window), then the window itself.
local function BuildMail(f, p)
    local above, indent = Checks(f, p, "mail", Heading(p, L["Mail"], "TOPLEFT", p, "TOPLEFT", 18, TOP))
    local b = WindowButton(p, 150, L["Mail rules..."], function()
        OpenFromOptions(function() ns.ToggleMailRules(true) end)
    end, L["Mail rules"], L["/af mailrules lists which items always go to which character by mail; make rules from the arrow beside the To box at the mailbox."])
    b:SetPoint("TOPLEFT", above, "BOTTOMLEFT", 4 - indent, -6)
    f.mailRules = b
end

-- Extras: the reminders and the rest, then automatic sync (Sync.lua).
local function BuildExtras(f, p)
    local above, indent = Checks(f, p, "extras", Heading(p, L["Extras"], "TOPLEFT", p, "TOPLEFT", 18, TOP))
    -- Which cooldowns show (Professions.lua): a tick menu of every one seen on any character.
    local b = WindowButton(p, 150, L["Cooldowns to show..."], function(self)
        ns.OpenMenu(self, function(_, root) ns.FillCooldownsMenu(root, ns.CooldownNames()) end)
    end, L["Cooldowns to show"], L["Untick a cooldown to leave it out of the overview, its tooltips, /af cooldowns and the reminders; cooldowns shorter than 2 hours are always left out. The overview's Cooldowns cells have the same choice on a right-click."])
    b:SetPoint("TOPLEFT", above, "BOTTOMLEFT", 4 - (indent or 0), -6)
    f.cooldownsButton = b
    Checks(f, p, "sync", Heading(p, L["Sync"], "TOPLEFT", b, "BOTTOMLEFT", -2, -GAP))
end

local BUILD = { tooltips = BuildTooltips, upgrades = BuildUpgrades, mail = BuildMail, extras = BuildExtras }

local function BuildPages()
    if canvas.built then return end
    canvas.built = true
    canvas.checks = {}
    BuildMain(canvas)
    for _, page in ipairs(PAGES) do
        local p = pages[page.id]
        if p then
            Header(p, page.id)
            BUILD[page.id](canvas, p)
        end
    end
end

-- A page's frame: hidden until the Options window shows it (a new frame starts shown, so
-- its Show() there fired no OnShow and the page came up blank until you left it and came
-- back), then every page is built and this one filled.
local function PageFrame(name)
    local f = CreateFrame("Frame", name)
    f:Hide()
    f:SetScript("OnShow", function()
        BuildPages()
        RefreshCanvas(canvas)
    end)
    return f
end

local function RegisterSettings()
    canvas = PageFrame("AltsForeverOptionsPanel")
    local cat = Settings.RegisterCanvasLayoutCategory(canvas, "Alts Forever")
    -- The sub-pages before the category is added, as other addons do. Without the call
    -- (not seen on Forever) the settings stay on the main page's menu fallback.
    for _, page in ipairs(PAGES) do
        local p = PageFrame(page.frame)
        subcategories[page.id] = Settings.RegisterCanvasLayoutSubcategory(cat, p, page.name)
        pages[page.id] = p
    end
    Settings.RegisterAddOnCategory(cat)
    category = cat
end

function ns.StartOptions()
    if category or not (Settings and Settings.RegisterCanvasLayoutCategory and Settings.RegisterAddOnCategory
        and Settings.RegisterCanvasLayoutSubcategory) then return end
    -- The settings API isn't in Forever's documentation: report a failure, but keep going.
    local ok, err = pcall(RegisterSettings)
    if not ok then
        category, canvas = nil, nil
        wipe(pages)
        wipe(subcategories)
        if geterrorhandler then geterrorhandler()(err) end
    end
end

-- Opens Options > AddOns > Alts Forever, or one of its sub-pages by id ("tooltips"...);
-- false if there's no page. It must run straight from the player's click or command: the
-- game blocks opening the Options window from a timer (ADDON_ACTION_BLOCKED on
-- OpenSettingsPanel, seen 2026-09-28 when this waited a frame) and during combat, where it
-- says so in chat instead. A failure is reported.
function ns.OpenSettings(page)
    return OpenPage(page)
end

-- Builds the Options pages ahead of their first showing (Gamepad.lua: with the Gamepad UI on).
function ns.PrebuildOptions()
    if canvas then BuildPages() end
end

-- The sub-page frame by id, for tests and the controller.
function ns.OptionsPage(id) return pages[id] end

function ns.HasSettings() return category ~= nil end
function ns.OptionsPanel() return canvas end

-- The options menu: from the minimap button's and compartment's right-click, and the
-- overview's cog button (fromOverview: it leaves out Open overview there).
function ns.ShowOptionsMenu(owner, fromOverview)
    if not (MenuUtil and MenuUtil.CreateContextMenu) then return ns.ShowHelp() end
    ns.OpenMenu(owner, function(_, root)
        root:CreateTitle("Alts Forever")
        -- Always there from the minimap: if the overview is already open behind other
        -- windows, this brings it to the front.
        if not fromOverview then
            root:CreateButton(L["Open overview"], function() ns.ToggleOverview(true) end)
        end
        root:CreateButton(L["Bags and bank"], function() ns.ShowBags(ns.charKey, "bags") end)
        root:CreateButton(L["Search..."], function() ns.ToggleSearch() end)
        -- Only what's switched back and forth while playing; the set-once settings are on
        -- the Options page (the owner's call, 2026-10-16: the menu had grown to 15 entries).
        -- Without a page (its registration failed), the menu has them all instead.
        -- Characters you can't trade with: in tooltips, in the overview, in gold totals.
        local worlds = root:CreateButton(L["Other rulesets and factions"])
        worlds:CreateCheckbox(L["Show in tooltips"], RulesetsSelected, ToggleRulesets)
        worlds:CreateCheckbox(L["Show in the overview"], OtherCharsSelected,
            function() ns.SetOtherChars(not ns.OtherCharsShown()) end)
        worlds:CreateCheckbox(L["Count in gold totals"], OtherGoldSelected,
            function() ns.SetOtherGold(not ns.OtherGoldCounted()) end)
        -- Characters the player hid: a click shows one again (greyed with none hidden, so
        -- the first hide's hint always points somewhere).
        local hidden = ns.HiddenChars()
        local shelf = root:CreateButton(L["Hidden characters"])
        if #hidden == 0 then
            shelf:SetEnabled(false)
        else
            shelf:CreateTitle(L["Click to show again"])
            for _, key in ipairs(hidden) do
                shelf:CreateButton(ns.ColoredName(key, ns.db.chars[key]), function() ns.SetCharHidden(key, false) end)
            end
        end
        -- The items tooltips leave the counts out of (HiddenItems.lua): from the cog, and from
        -- the minimap too without an Options page, which has the button otherwise.
        if fromOverview or not ns.HasSettings() then
            root:CreateButton(L["Hidden items..."], function() ns.ShowHiddenItems() end)
        end
        -- From the overview's cog only: it's about the windows, and the other menus stay short.
        if fromOverview then
            ns.FillColumnsMenu(root:CreateButton(L["Columns"]))
            root:CreateButton(L["Reset window positions"], function() ns.ResetWindows() end)
        end
        root:CreateButton(L["What's new"], function() ns.ShowWhatsNew() end)
        if ns.HasSettings() then
            -- Wrapped: a menu button's return value is read as a MenuResponse, and
            -- OpenSettings' true kept the menu open.
            root:CreateButton(L["Settings..."], function() ns.OpenSettings() end)
        else
            for _, entry in ipairs(SETTINGS) do
                root:CreateCheckbox(entry[1], entry[2], function() entry[3](not entry[2]()) end)
            end
            ns.FillCooldownsMenu(root:CreateButton(L["Cooldowns to show"]), ns.CooldownNames(), true)
            local parts = root:CreateButton(L["Item tooltips"])
            for _, part in ipairs(ns.TIP_PARTS) do
                local sub = parts:CreateButton(ns.TipPartName(part))
                for _, mode in ipairs(MODES) do
                    sub:CreateRadio(ns.TipModeName(mode), function() return ns.TipMode(part) == mode end,
                        function() ns.SetTipMode(part, mode) end)
                end
            end
        end
    end)
end

-- A character row's right-click menu in the overview.
-- Naming a character's game account (Lockouts.lua AccountName). Added on first use, as above.
local function PopupBox(dialog)
    return dialog.GetEditBox and dialog:GetEditBox() or dialog.editBox or dialog.EditBox
end

local function AccountDialog()
    if StaticPopupDialogs.ALTSFOREVER_ACCOUNT then return end
    StaticPopupDialogs.ALTSFOREVER_ACCOUNT = {
        text = L["A name for the game account %s is on. Leave it empty to use its most played character's name."],
        button1 = ACCEPT or "Accept",
        button2 = CANCEL or "Cancel",
        hasEditBox = true,
        maxLetters = 24,
        OnShow = function(self, id)
            local box = PopupBox(self)
            box:SetText(ns.AccountName(id, true) or "")
            box:HighlightText()
            box:SetFocus()
        end,
        OnAccept = function(self, id) ns.SetAccountName(id, PopupBox(self):GetText()) end,
        EditBoxOnEnterPressed = function(box, id)
            ns.SetAccountName(id, box:GetText())
            box:GetParent():Hide()
        end,
        EditBoxOnEscapePressed = function(box) box:GetParent():Hide() end,
        timeout = 0,
        whileDead = true,
        hideOnEscape = true,
        preferredIndex = 3,
    }
end

-- Naming a new account to put a character on (Lockouts.lua MoveToNewAccount).
local function NewAccountDialog()
    if StaticPopupDialogs.ALTSFOREVER_NEWACCOUNT then return end
    StaticPopupDialogs.ALTSFOREVER_NEWACCOUNT = {
        text = L["A name for the game account %s is on. Your other characters there can then be put on it from their own Account menu."],
        button1 = ACCEPT or "Accept",
        button2 = CANCEL or "Cancel",
        hasEditBox = true,
        maxLetters = 24,
        OnShow = function(self)
            local box = PopupBox(self)
            box:SetText("")
            box:SetFocus()
        end,
        OnAccept = function(self, key) ns.MoveToNewAccount(key, PopupBox(self):GetText()) end,
        EditBoxOnEnterPressed = function(box, key)
            ns.MoveToNewAccount(key, box:GetText())
            box:GetParent():Hide()
        end,
        EditBoxOnEscapePressed = function(box) box:GetParent():Hide() end,
        timeout = 0,
        whileDead = true,
        hideOnEscape = true,
        preferredIndex = 3,
    }
end

-- Which game account a character is on: found by itself (one per saved file, or as synced),
-- or put on another by hand, for accounts that share one WTF folder and so one saved file.
local function FillAccountMenu(menu, key, c)
    local choices = ns.AccountChoices(c) -- reads the accounts, so their names below are current
    local auto = ns.AutoAccount(c)
    auto = ns.AccountName(auto) or ns.AccountName(auto, true) -- its given name with nobody left on it
    menu:CreateRadio(auto and L["Automatic (%s)"]:format(auto) or L["Automatic"],
        function() return not c.autoAccount end, function() ns.MoveToAccount(key, nil) end)
    for _, e in ipairs(choices) do
        local id = e[1]
        menu:CreateRadio(e[2], function() return c.autoAccount ~= nil and c.account == id end,
            function() ns.MoveToAccount(key, id) end)
    end
    menu:CreateButton(L["New account..."], function()
        NewAccountDialog()
        StaticPopup_Show("ALTSFOREVER_NEWACCOUNT", c.name or key, nil, key)
    end)
    local rename = menu:CreateButton(L["Rename..."], function()
        AccountDialog()
        StaticPopup_Show("ALTSFOREVER_ACCOUNT", c.name or key, nil, c.account)
    end)
    if not c.account then rename:SetEnabled(false) end
end

function ns.ShowCharacterMenu(owner, key)
    local c = ns.db.chars[key]
    if not (c and MenuUtil and MenuUtil.CreateContextMenu) then return end
    ns.OpenMenu(owner, function(_, root)
        root:CreateTitle(ns.ColoredName(key, c))
        -- The character window's pages (Sheets.lua), then their professions there.
        root:CreateButton(L["Character"], function() ns.ShowCharacter(key, "character", nil, true) end)
        root:CreateButton(L["Reputation"], function() ns.ShowCharacter(key, "reputation", nil, true) end)
        root:CreateButton(L["Skills"], function() ns.ShowCharacter(key, "skills", nil, true) end)
        root:CreateButton(L["Currency"], function() ns.ShowCharacter(key, "currency", nil, true) end)
        root:CreateButton(L["Talents"], function() ns.ShowCharacter(key, "talents", nil, true) end)
        root:CreateButton(L["Bags"], function() ns.ShowBags(key, "bags") end)
        root:CreateButton(L["Bank"], function() ns.ShowBags(key, "bank") end)
        root:CreateButton(L["Mail"], function() ns.ShowBags(key, "mail") end)
        -- Their professions, as the game's profession window shows them (Recipes.lua).
        local profs = root:CreateButton(L["Professions"], function() ns.ShowRecipes(key) end)
        if not (c.profs and next(c.profs)) then profs:SetEnabled(false) end
        -- Which of them they're levelling: the rest get no skill-up hints (Professions.lua).
        if c.profs and next(c.profs) then
            local names = {}
            for name in pairs(c.profs) do names[#names + 1] = name end
            table.sort(names)
            local levelling = root:CreateButton(L["Skill-ups"])
            levelling:CreateTitle(L["Professions being levelled"])
            for _, name in ipairs(names) do
                levelling:CreateCheckbox(name, function() return not ns.NotLevelling(c, name) end,
                    function() ns.SetLevelling(key, name, ns.NotLevelling(c, name)) end)
            end
        end
        -- Done levelling short of the maximum: no rested XP (Character.lua).
        if (c.level or 0) < ns.MaxLevel() then
            root:CreateCheckbox(L["Done levelling"], function() return ns.DoneLevelling(c) end,
                function() ns.SetDoneLevelling(key, not ns.DoneLevelling(c)) end)
        end
        -- The stats their upgrades are judged by: from talents, or the player's choice.
        local choices = ns.RoleChoices(c)
        if choices then
            local roles = root:CreateButton(L["Upgrade role"])
            roles:CreateRadio(L["Automatic (%s)"]:format(ns.RoleName(ns.AutoRole(c))),
                function() return not c.role end, function() ns.SetRole(key, nil) end)
            for _, role in ipairs(choices) do
                roles:CreateRadio(ns.RoleName(role), function() return ns.ChosenRole(c) == role end,
                    function() ns.SetRole(key, role) end)
            end
        end
        -- What each stat is worth to their role, which the player can change (Weights.lua).
        local role = ns.RoleOf(c)
        if role then
            root:CreateButton(L["Upgrade weights..."], function() ns.ShowWeights(ns.RoleOf(c)) end)
        end
        -- Pinned characters head the overview in the player's own order (Overview.lua).
        if ns.IsPinned(key) then
            root:CreateButton(L["Unpin"], function() ns.SetPinned(key, false) end)
            local up = root:CreateButton(L["Move up"], function() ns.MovePin(key, -1) end)
            if not ns.CanMovePin(key, -1) then up:SetEnabled(false) end
            local down = root:CreateButton(L["Move down"], function() ns.MovePin(key, 1) end)
            if not ns.CanMovePin(key, 1) then down:SetEnabled(false) end
        else
            root:CreateButton(L["Pin to top"], function() ns.SetPinned(key, true) end)
        end
        -- Hidden: left out of lists and tooltips but still recorded (Core.lua CharHidden).
        if ns.IsCharHidden(key) then
            root:CreateButton(L["Show %s again"]:format(c.name or key), function() ns.SetCharHidden(key, false) end)
        else
            root:CreateButton(L["Hide %s"]:format(c.name or key), function() ns.SetCharHidden(key, true) end)
        end
        FillAccountMenu(root:CreateButton(L["Account"]), key, c)
        local forget = root:CreateButton(L["Forget %s..."]:format(c.name or key), function()
            ForgetDialog()
            StaticPopup_Show("ALTSFOREVER_FORGET", c.name or key, nil, key)
        end)
        if key == ns.charKey then
            forget:SetEnabled(false)
            root:CreateTitle(GREY .. L["(the character you're on)"] .. "|r")
        end
    end)
end

---------------------------------------------------------------------------
-- Minimap button: a standard one (no library). EllesmereUI's minimap collects named
-- buttons on the minimap into its own button tray, so it needs to exist before that
-- scan at login: it's made as soon as our saved data loads. Dragging moves it around
-- the minimap's edge (the position is saved); the OnUpdate runs only while dragging.
---------------------------------------------------------------------------
-- Our logo without its outer gold ring (media/minimap.tga): the ring around the button
-- comes from the minimap border or EllesmereUI's tray, and two rings showed any small
-- misalignment between them. Built from the folder name, so a renamed test copy finds
-- its own. (The addon list uses the full logo, media/icon.tga, via the .toc.)
local ICON = "Interface\\AddOns\\" .. ADDON .. "\\media\\minimap.tga"
local DEFAULT_ANGLE = 220
local mmButton

function ns.MinimapButtonOn()
    return not ns.db.minimapHidden
end

local function Place(angle)
    local rad = math.rad(angle)
    local radius = Minimap:GetWidth() / 2 + 10
    mmButton:ClearAllPoints()
    mmButton:SetPoint("CENTER", Minimap, "CENTER", math.cos(rad) * radius, math.sin(rad) * radius)
end

local function FollowCursor()
    local mx, my = Minimap:GetCenter()
    local cx, cy = GetCursorPosition()
    local scale = Minimap:GetEffectiveScale()
    ns.db.minimapAngle = math.deg(math.atan2(cy / scale - my, cx / scale - mx))
    Place(ns.db.minimapAngle)
end

-- True while a button collector holds the button (EllesmereUI's tray, MinimapButtonButton
-- or any other that moved it off the minimap): it places the button itself, so dragging it
-- round the minimap edge would fight it (the owner's report, 2026-09-29; as in Keystance).
local function Collected()
    return mmButton ~= nil and mmButton:GetParent() ~= Minimap
end
ns.MinimapButtonCollected = Collected

local function ButtonTooltip(self)
    GameTooltip:SetOwner(self, "ANCHOR_LEFT")
    GameTooltip:AddLine("Alts Forever")
    GameTooltip:AddLine(L["Click: open the overview"], 1, 1, 1)
    GameTooltip:AddLine(L["Right-click: options"], 1, 1, 1)
    if not Collected() then GameTooltip:AddLine(L["Drag: move around the minimap"], 1, 1, 1) end
    GameTooltip:Show()
end

function ns.CreateMinimapButton()
    if mmButton or not Minimap or not ns.MinimapButtonOn() then return end
    local b = CreateFrame("Button", "AltsForeverMinimapButton", Minimap)
    b:SetSize(31, 31)
    b:SetFrameStrata("MEDIUM")
    b:SetFrameLevel(8)
    b:RegisterForClicks("LeftButtonUp", "RightButtonUp")
    b:RegisterForDrag("LeftButton")
    b:SetHighlightTexture("Interface\\Minimap\\UI-Minimap-ZoomButton-Highlight")
    -- Icon and background are pinned to all four edges with an even margin, so they stay
    -- centred when EllesmereUI's minimap tray resizes the button (a fixed top-left anchor
    -- left the logo off centre there).
    local bg = b:CreateTexture(nil, "BACKGROUND")
    bg:SetPoint("TOPLEFT", b, "TOPLEFT", 4, -4)
    bg:SetPoint("BOTTOMRIGHT", b, "BOTTOMRIGHT", -4, 4)
    bg:SetTexture("Interface\\Minimap\\UI-Minimap-Background")
    local icon = b:CreateTexture(nil, "ARTWORK")
    icon:SetPoint("TOPLEFT", b, "TOPLEFT", 5, -5)
    icon:SetPoint("BOTTOMRIGHT", b, "BOTTOMRIGHT", -5, 5)
    icon:SetTexture(ICON) -- round with transparent corners: no cropping needed
    local border = b:CreateTexture(nil, "OVERLAY")
    border:SetSize(53, 53)
    border:SetPoint("TOPLEFT")
    border:SetTexture("Interface\\Minimap\\MiniMap-TrackingBorder")
    b.icon = icon
    b:SetScript("OnClick", function(self, button)
        -- The menu belongs to UIParent, not the button: EllesmereUI's minimap tray hides
        -- itself (and this button) on any left press outside it, and a menu closes with
        -- its owner, so every click on the menu only closed it. It opens at the cursor.
        if button == "RightButton" then ns.ShowOptionsMenu(UIParent) else ns.ToggleOverview() end
    end)
    b:SetScript("OnEnter", ButtonTooltip)
    b:SetScript("OnLeave", function() GameTooltip:Hide() end)
    b:SetScript("OnDragStart", function(self)
        if not Collected() then self:SetScript("OnUpdate", FollowCursor) end
    end)
    b:SetScript("OnDragStop", function(self) self:SetScript("OnUpdate", nil) end)
    mmButton = b
    Place(ns.db.minimapAngle or DEFAULT_ANGLE)
end

function ns.SetMinimapButton(on)
    ns.db.minimapHidden = not on or nil
    if on then ns.CreateMinimapButton() end
    -- Show and Hide rather than SetShown: MinimapButtonButton hooks those two to lay its
    -- grid out again, so hiding the button doesn't leave a gap there.
    if mmButton then
        if on then mmButton:Show() else mmButton:Hide() end
    end
end

---------------------------------------------------------------------------
-- Data broker: a launcher for display addons such as Bazooka, Titan Panel or ChocolateBar
-- (a player's request, 2026-10-15), with the minimap button's clicks and tooltip. We
-- embed no libraries: the launcher is made only if a display addon has loaded
-- LibDataBroker-1.1, checked at PLAYER_LOGIN, when every addon has loaded. Hiding the
-- minimap button doesn't touch it.
---------------------------------------------------------------------------
local BROKER = "Alts Forever"

function ns.StartBroker()
    local ldb = type(LibStub) == "table" and LibStub.GetLibrary and LibStub:GetLibrary("LibDataBroker-1.1", true)
    if not ldb or ldb:GetDataObjectByName(BROKER) then return end
    ldb:NewDataObject(BROKER, {
        type = "launcher",
        label = BROKER,
        icon = ICON,
        OnClick = function(_, button)
            if button == "RightButton" then ns.ShowOptionsMenu(UIParent) else ns.ToggleOverview() end
        end,
        OnTooltipShow = function(tt)
            tt:AddLine("Alts Forever")
            tt:AddLine(L["Click: open the overview"], 1, 1, 1)
            tt:AddLine(L["Right-click: options"], 1, 1, 1)
        end,
    })
end

---------------------------------------------------------------------------
-- Minimap addon compartment (functions named in the .toc)
---------------------------------------------------------------------------
function AltsForever_OnAddonCompartmentClick(_, button, frame)
    if button == "RightButton" then
        ns.ShowOptionsMenu(frame)
    else
        ns.ToggleOverview()
    end
end

function AltsForever_OnAddonCompartmentEnter(_, frame)
    GameTooltip:SetOwner(frame, "ANCHOR_LEFT")
    GameTooltip:AddLine("Alts Forever")
    GameTooltip:AddLine(L["Click: open the overview"], 1, 1, 1)
    GameTooltip:AddLine(L["Right-click: options"], 1, 1, 1)
    GameTooltip:Show()
end

function AltsForever_OnAddonCompartmentLeave()
    GameTooltip:Hide()
end
