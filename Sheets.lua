-- Alts Forever character window pages: Character (gear and what's known about them),
-- Reputation and Skills. The window itself is the professions window's frame (Recipes.lua):
-- its side tabs are these three pages, then one per profession, as the game's own
-- character window has Character, Reputation and Skills tabs down its right edge (the
-- owner's idea, 2026-11-25: one window per character instead of a window per thing).
-- Pages are built the first time they're shown; the lists are worked out by functions
-- without UI (tested).
local ADDON, ns = ...
if ns.disabled then return end -- another copy of Alts Forever is running (Core.lua)
local L = ns.L

local CreateFrame, GameTooltip = CreateFrame, GameTooltip
local floor = math.floor
local max, min, ipairs, pairs, type, sort, tostring, tonumber = math.max, math.min, ipairs, pairs, type, table.sort, tostring, tonumber
local issecretvalue = issecretvalue or function() return false end
local GetItemInfoInstant = C_Item.GetItemInfoInstant
local GetDetailedItemLevelInfo = C_Item.GetDetailedItemLevelInfo
local GetCoinTextureString = C_CurrencyInfo.GetCoinTextureString

local GREY, ATTENTION = "|cff9d9d9d", "|cffff8000"
local WIDTH = 440                       -- the window's on these pages (professions keep 673)
-- and its height: just past the Character page's weapons and their anvils, so these pages
-- aren't left with an empty band at the bottom (professions keep 594).
local HEIGHT = 484
ns.SHEET_HEIGHT = HEIGHT
local TOP = -64                         -- where a page's content starts, under the title bar
local QUESTION = 134400                 -- INV_Misc_QuestionMark

---------------------------------------------------------------------------
-- What the pages show (no UI)
---------------------------------------------------------------------------
-- The Character page's facts as { label, value } pairs; anything not known is left out.
-- Your own facts changed (money, XP, zone, a bag or bank scan...): an open Character page
-- showing you is filled again. Called wherever the overview is told, and costs nothing
-- with the window closed or on another page or character.
function ns.CharacterFactsChanged()
    if ns.CharacterWindowShown() == "character" then ns.CharacterWindowChanged() end
end

function ns.CharacterFacts(key, c, now)
    local rows = {}
    local function Add(label, value)
        if value and value ~= "" then rows[#rows + 1] = { label, value } end
    end
    Add(L["Level"], c.level and ns.LevelText(c))
    if c.level and c.level < ns.MaxLevel() and not ns.DoneLevelling(c) then
        Add(L["Rested"], ns.RestedText(c, now))
        Add(L["Full in"], ns.RestedFullText(c, now))
    end
    Add(ns.WellRestedName(), c.wellRested and (c.wellRested .. "/5"))
    local unspent = ns.LegacyUnspent(c)
    if unspent then
        Add(L["Legacy points"], unspent > 0 and (ATTENTION .. L["%d to spend"]:format(unspent) .. "|r") or L["all spent"])
    end
    Add(L["Gold"], c.money and GetCoinTextureString(c.money))
    Add(L["Played"], c.played and ns.PlayedText(c, now))
    Add(L["Item level"], c.ilvl and tostring(c.ilvl))
    Add(L["Lowest durability"], c.dura and ns.DurabilityText(c.dura))
    Add(L["Zone"], c.zone)
    Add(L["Hearthstone"], ns.HearthText(c, now))
    local free, total = ns.BagSpace(c, "bags")
    Add(L["Bags"], free and L["%d of %d free"]:format(free, total))
    free, total = ns.BagSpace(c, "bank")
    Add(L["Bank"], free and L["%d of %d free"]:format(free, total))
    if c.mailExpires then
        local left = c.mailExpires - now
        Add(L["Mail expires"], ns.ExpiryColor(left) .. ns.ExpiryText(left) .. "|r")
    end
    Add(L["Last seen"], ns.SeenText(key, c, now))
    return rows
end

local function ByName(a, b) return a.name < b.name end

-- The Skills page, as the game's own Skills tab: sections { name, rows }, a row
-- { name, rank, max, untrained, at, weapon, prof (a profession: it has a levelling tick) }. Main professions, then secondary ones, then
-- weapon skills and armour (Upgrades.lua's ns.CombatSkills). The second value is true
-- when the weapon skills haven't been read yet (not logged in since they were added).
function ns.SkillSections(c)
    local out = {}
    local main, second = {}, {}
    for name, skill in pairs(c.profs or {}) do
        local row = { name = name, rank = skill, max = c.profMax and c.profMax[name], prof = true }
        if name == c.prof1 or name == c.prof2 then main[#main + 1] = row else second[#second + 1] = row end
    end
    sort(main, ByName)
    sort(second, ByName)
    if main[1] then out[#out + 1] = { name = L["Professions"], rows = main } end
    if second[1] then out[#out + 1] = { name = L["Secondary professions"], rows = second } end
    local weapons, armour = ns.CombatSkills(c)
    if weapons then
        out[#out + 1] = { name = L["Weapon skills"], rows = weapons }
        if armour[1] then out[#out + 1] = { name = L["Armor proficiencies"], rows = armour } end
    end
    return out, weapons == nil
end

-- The Reputation page: every faction the character has a standing with, by name.
function ns.ReputationRows(c)
    local names = ns.db.factions or {}
    local rows = {}
    for id, value in pairs(c.reps or {}) do
        local level, low, high = ns.Standing(value)
        local label, colour = ns.StandingLabel(level)
        local name = names[id]
        rows[#rows + 1] = { name = type(name) == "string" and name or ("#" .. id), id = id, value = value,
            level = level, low = low, high = high, label = label, colour = colour }
    end
    sort(rows, ByName)
    return rows
end

-- The Reputation page's rows under the game's headings (Reputation.lua files each faction
-- under the heading it was last listed under): sections { name, rows } in the game's order;
-- a faction never seen under one goes under "Other" (merged with the game's own Other,
-- whose name it shares in every language we checked: ours is translated alike). The second
-- value is true when no faction has a heading at all (then the page shows no headings).
local function BySection(a, b)
    if a.at ~= b.at then return a.at < b.at end
    return a.name < b.name
end

function ns.ReputationSections(c)
    local db = ns.db
    local groups, headings, names = db.factionGroups or {}, db.factionHeadings or {}, db.factions or {}
    local out, byName, any = {}, {}, false
    for _, r in ipairs(ns.ReputationRows(c)) do
        local h = groups[r.id]
        local name = h and type(names[h]) == "string" and names[h]
        local at = name and headings[h] or math.huge
        if name then any = true else name = L["Other"] end
        local s = byName[name]
        if not s then
            s = { name = name, rows = {}, at = at }
            byName[name] = s
            out[#out + 1] = s
        elseif at < s.at then
            s.at = at
        end
        s.rows[#s.rows + 1] = r
    end
    sort(out, BySection)
    return out, not any
end

-- The Currency page (Currency.lua), as the game's Currency tab: sections { name, rows }
-- under the game's headings in its order, rows by name: { id, name, amount, icon, max,
-- description }, the name, icon, cap and description from the game (one it can't name:
-- "#id"). A currency never filed goes under "Other". The second value is true when none is
-- filed at all (then the page shows no headings).
local function Readable(v, kind)
    if not issecretvalue(v) and type(v) == kind then return v end
end

function ns.CurrencySections(c)
    local db = ns.db
    local groups, headings = db.currencyGroups or {}, db.currencyHeadings or {}
    local C = C_CurrencyInfo
    local out, byName, any = {}, {}, false
    for id, amount in pairs(c.currencies or {}) do
        local d = C and C.GetCurrencyInfo and C.GetCurrencyInfo(id)
        if type(d) ~= "table" then d = {} end
        local name = Readable(d.name, "string")
        local cap = Readable(d.maxQuantity, "number")
        local desc = Readable(d.description, "string")
        local row = { id = id, name = name and name ~= "" and name or ("#" .. id), amount = amount,
            icon = Readable(d.iconFileID, "number") or Readable(d.iconFileID, "string"),
            max = cap and cap > 0 and cap or nil, description = desc ~= "" and desc or nil }
        local h = groups[id]
        local at = math.huge
        if type(h) == "string" then
            any, at = true, headings[h] or math.huge
        else
            h = L["Other"]
        end
        local s = byName[h]
        if not s then
            s = { name = h, rows = {}, at = at }
            byName[h] = s
            out[#out + 1] = s
        end
        s.rows[#s.rows + 1] = row
    end
    for _, s in ipairs(out) do sort(s.rows, ByName) end
    sort(out, BySection)
    return out, not any
end

---------------------------------------------------------------------------
-- A list of bars under collapsible headings (Skills and Reputation), drawn from a pool of
-- rows as far as the page allows; the mouse wheel and the page arrows scroll it.
---------------------------------------------------------------------------
local ROW_H, HEAD_H, GAP = 24, 25, 2
-- Rows shown fill the page: (window height - 64 - 14) / (ROW_H + GAP), 15 at the usual
-- height; the window grows for a character with many side tabs, and the list with it.
-- MAX_ROWS are made with the page (never later, inside an open window: the controller's
-- navigator would rebuild it from our code).
local MAX_ROWS = 24
local BAR_W = 200

local function HasAtlas(name)
    return C_Texture and C_Texture.GetAtlasInfo and name and C_Texture.GetAtlasInfo(name) ~= nil
end

local function Flat() return ns.SkinFlat and ns.SkinFlat() or false end

-- With EllesmereUI's look each slot's item level sits beside it, on the inner side, as on
-- its own character sheet (owner's screenshot, 2026-12-02), so the anvil beside a slot moves
-- past that number and the window widens by the same on each side: the facts between the
-- columns keep their room. The game's look writes the level on the icon instead and keeps
-- its layout.
local ANVIL_GAP, ANVIL_GAP_FLAT = 3, 24 -- from the slot's edge to its anvil
function ns.SheetAnvilGap() return Flat() and ANVIL_GAP_FLAT or ANVIL_GAP end
local function PageWidth() return WIDTH + (Flat() and 2 * (ANVIL_GAP_FLAT - ANVIL_GAP) or 0) end
ns.SheetWidth = PageWidth

-- A row's bar: the game's (fill cut to the share and tinted) or our plain one.
local function FillBar(bar, e)
    local max, value = e.max and e.max > 0 and e.max or 1, e.value or 0
    local r, g, b, a = e.r, e.g, e.b, 1
    -- A bar of no colour of its own (skills): the game's blue, or EllesmereUI's skill bar fill.
    if not r then
        r, g, b, a = 0.15, 0.4, 0.9, 1
        if Flat() and ns.SkinBarFill then
            local fr, fg, fb, fa = ns.SkinBarFill()
            if fr then r, g, b, a = fr, fg, fb, fa end
        end
    end
    if bar.game then
        bar:SetFillPercent(value / max)
        bar.Fill:SetVertexColor(r, g, b)
    else
        bar:SetMinMaxValues(0, max)
        bar:SetValue(value)
        bar:SetStatusBarColor(r, g, b, a)
    end
    bar.text:SetText(e.text or "")
end

local function ListRows(list)
    local shown, n = list.shown, 0
    for i = list.offset + 1, #shown do
        if n == list.perPage then break end
        n = n + 1
        local row, e = list.rows[n], shown[i]
        row.entry = e
        local head = e.head ~= nil
        for _, part in ipairs({ row.headBg, row.headText, row.toggle }) do part:SetShown(head) end
        row.label:SetShown(not head)
        -- A currency: its amount and icon at the right in place of a bar.
        local amount = not head and e.count ~= nil
        row.bar:SetShown(not head and not e.none and not amount)
        row.count:SetShown(amount)
        row.icon:SetShown(amount and e.icon ~= nil)
        -- A profession's levelling tick; the name moves right to make room.
        local prof = not head and e.prof ~= nil
        row.check:SetShown(prof)
        if prof then row.check:SetChecked(not e.notLevelling) end
        row.label:SetPoint("LEFT", prof and 34 or 12, 0)
        -- Its right end: before the bar, or with no bar (a currency) up to the amount (owner's
        -- screenshot, 2026-12-02: names cut short with the row's middle empty).
        if amount then
            row.label:SetPoint("RIGHT", row.count, "LEFT", -8, 0)
        else
            row.label:SetPoint("RIGHT", row, "RIGHT", -BAR_W - 20, 0)
        end
        row:SetHeight(head and HEAD_H or ROW_H)
        if head then
            row.headText:SetText(e.head)
            local folded = list.collapsed[e.head]
            if Flat() and HasAtlas("UI-QuestTrackerButton-Secondary-Collapse") then
                -- EllesmereUI's sign on its lists' headings: the quest tracker's, white.
                row.toggle:SetAtlas(folded and "UI-QuestTrackerButton-Secondary-Expand"
                    or "UI-QuestTrackerButton-Secondary-Collapse", false)
                row.toggle:SetSize(16, 16)
                row.toggle:SetDesaturated(true)
                row.toggle:SetVertexColor(1, 1, 1, 0.75)
            elseif HasAtlas("common-button-list-plus") then
                row.toggle:SetAtlas(folded and "common-button-list-plus" or "common-button-list-minus", true)
            else
                row.toggle:SetSize(16, 16)
                row.toggle:SetTexture(folded and "Interface\\Buttons\\UI-PlusButton-Up" or "Interface\\Buttons\\UI-MinusButton-Up")
            end
        else
            row.label:SetText(e.label)
            if e.grey then row.label:SetTextColor(0.5, 0.5, 0.5) else row.label:SetTextColor(1, 1, 1) end
            if amount then
                row.count:SetText(e.count)
                if e.grey then row.count:SetTextColor(0.5, 0.5, 0.5) else row.count:SetTextColor(1, 1, 1) end
                if e.icon then row.icon:SetTexture(e.icon) end
            elseif not e.none then
                FillBar(row.bar, e)
            end
        end
        row:Show()
    end
    for i = n + 1, MAX_ROWS do list.rows[i]:Hide() end
    local more = #shown > list.perPage
    list.up:SetShown(more)
    list.down:SetShown(more)
end

-- What's shown: each heading, then its rows unless folded away.
local function Flatten(list)
    local shown = list.shown
    for i = #shown, 1, -1 do shown[i] = nil end
    local folded
    for _, e in ipairs(list.entries) do
        if e.head then
            folded = list.collapsed[e.head]
            shown[#shown + 1] = e
        elseif not folded then
            shown[#shown + 1] = e
        end
    end
    list.offset = max(0, min(list.offset, #shown - list.perPage))
    ListRows(list)
end

local function Scroll(list, by)
    list.offset = max(0, min(#list.shown - list.perPage, list.offset + by))
    ListRows(list)
end

local function RowClick(row)
    local e, list = row.entry, row.list
    if e and e.head then
        list.collapsed[e.head] = not list.collapsed[e.head] or nil
        Flatten(list)
    end
end

-- A profession's tick on the Skills page: ticked while it's being levelled; unticked, it's
-- left out of every skill-up hint (Professions.lua ns.SetLevelling, as the overview's
-- character menu; a player's request, 2026-11-28).
local function LevellingClick(check)
    local row = check:GetParent()
    local e, page = row.entry, row.list:GetParent()
    if not (e and e.prof and page.key) then return end
    ns.SetLevelling(page.key, e.prof, check:GetChecked() and true or false)
end

local function LevellingEnter(check)
    local e = check:GetParent().entry
    if not (e and e.prof) then return end
    GameTooltip:SetOwner(check, "ANCHOR_RIGHT")
    GameTooltip:AddLine(e.prof, 1, 1, 1)
    GameTooltip:AddLine(e.notLevelling and L["Not being levelled: left out of skill-up hints. Tick to bring it back."]
        or L["Being levelled: shown in skill-up hints. Untick to leave it out."], 1, 0.82, 0, true)
    GameTooltip:Show()
end

local function RowEnter(row)
    local e = row.entry
    if not (e and e.tip) then return end
    GameTooltip:SetOwner(row, "ANCHOR_RIGHT")
    e.tip(GameTooltip, e)
    GameTooltip:Show()
end

-- Text on a bar fill: outlined in whatever font it was given (EllesmereUI's own, or the
-- game's), as a shadow set on the string itself may not draw with EllesmereUI's fonts.
local function Outline(fs)
    local path, size = fs:GetFont()
    if issecretvalue(path) or issecretvalue(size) or not path then return end
    fs:SetFont(path, size or 10, "OUTLINE")
end

-- The game's own bar, as Forever's Reputation window draws it (ColoredProgressBarTemplate,
-- Blizzard_SharedXML/Camelot/ProgressBars: a recessed common-stat-bar-BG trough and a shaded
-- common-stat-bar-white fill, masked, tinted with the standing's colour; owner's
-- screenshots, 2026-11-28: ours were flat and brighter beside it). Nil if this client
-- hasn't got it; the plain bar is drawn then.
local function GameBar(row)
    local ok, bar = pcall(CreateFrame, "Frame", nil, row, "ColoredProgressBarTemplate")
    if not (ok and bar) then return nil end
    if not (type(bar.Fill) == "table" and type(bar.Text) == "table" and type(bar.FillArea) == "table"
        and type(bar.SetFillPercent) == "function") then
        bar:Hide()
        return nil
    end
    -- The trough's art pads the fill by 6 px a side: as wide a fill as the plain bar's.
    bar:SetSize(BAR_W + 12, ROW_H + GAP)
    bar:SetPoint("RIGHT", row, "RIGHT", -2, 0)
    bar.game, bar.text = true, bar.Text
    -- Its text across the whole bar, in its middle: raised a pixel on 2026-11-28 when it read
    -- low (outlined then), it then read a pixel high (owner's screenshot, 2026-12-02).
    bar.Text:ClearAllPoints()
    bar.Text:SetPoint("LEFT", bar, "LEFT", 0, 0)
    bar.Text:SetPoint("RIGHT", bar, "RIGHT", 0, 0)
    return bar
end

-- With EllesmereUI's look the list is drawn as its own Reputation and Skills lists (its
-- WindowPacks skin, read 2026-12-02; owner's screenshot beside ours): headings a faint flat
-- band in white with its sign, bars flat in the same colours on a dark trough with a thin
-- grey edge. The numbers stay on the bars (owner: handy to see them).
local FLAT_TROUGH, FLAT_EDGE = { 0.12, 0.12, 0.12, 0.85 }, { 0.2, 0.2, 0.2, 1 }

local function MakeRow(list)
    local flat = Flat()
    local row = CreateFrame("Button", nil, list)
    row:SetWidth(PageWidth() - 16 - 44)
    row.list = list
    row.headBg = row:CreateTexture(nil, "BACKGROUND")
    row.headBg:SetAllPoints()
    if HasAtlas("common-button-list-collapseExpand") and not flat then
        row.headBg:SetAtlas("common-button-list-collapseExpand")
    else
        row.headBg:SetColorTexture(1, 1, 1, flat and 0.05 or 0.08)
    end
    row.headText = row:CreateFontString(nil, "OVERLAY", "GameFontNormal")
    row.headText:SetPoint("LEFT", 10, 0)
    row.toggle = row:CreateTexture(nil, "OVERLAY")
    row.toggle:SetPoint("RIGHT", -8, 0)
    row.label = row:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
    row.label:SetPoint("LEFT", 12, 0)
    row.label:SetPoint("RIGHT", row, "RIGHT", -BAR_W - 20, 0)
    row.label:SetJustifyH("LEFT")
    row.label:SetWordWrap(false)
    local bar = not flat and GameBar(row)
    if not bar then -- our plain bar (and EllesmereUI's flat one)
        bar = CreateFrame("StatusBar", nil, row)
        bar:SetSize(BAR_W, 18)
        bar:SetPoint("RIGHT", row, "RIGHT", -8, 0)
        bar:SetStatusBarTexture(Flat() and "Interface\\Buttons\\WHITE8X8" or "Interface\\TargetingFrame\\UI-StatusBar")
        local trough = bar:CreateTexture(nil, "BACKGROUND")
        trough:SetAllPoints()
        if flat then trough:SetColorTexture(unpack(FLAT_TROUGH)) else trough:SetColorTexture(0, 0, 0, 0.6) end
        local er, eg, eb, ea = 0.45, 0.45, 0.45, 0.9
        if flat then er, eg, eb, ea = unpack(FLAT_EDGE) end
        for _, edge in ipairs({ { "TOPLEFT", "TOPRIGHT" }, { "BOTTOMLEFT", "BOTTOMRIGHT" } }) do
            local t = bar:CreateTexture(nil, "OVERLAY")
            t:SetColorTexture(er, eg, eb, ea)
            t:SetPoint(edge[1])
            t:SetPoint(edge[2])
            t:SetHeight(1)
        end
        for _, edge in ipairs({ { "TOPLEFT", "BOTTOMLEFT" }, { "TOPRIGHT", "BOTTOMRIGHT" } }) do
            local t = bar:CreateTexture(nil, "OVERLAY")
            t:SetColorTexture(er, eg, eb, ea)
            t:SetPoint(edge[1])
            t:SetPoint(edge[2])
            t:SetWidth(1)
        end
        bar.text = bar:CreateFontString(nil, "OVERLAY", ns.Font("GameFontHighlightSmall"))
        bar.text:SetPoint("CENTER")
    end
    row.bar = bar
    -- A currency's amount and icon at the right end, as the game's Currency tab has them.
    row.icon = row:CreateTexture(nil, "ARTWORK")
    row.icon:SetSize(16, 16)
    row.icon:SetPoint("RIGHT", row, "RIGHT", -12, 0)
    row.icon:Hide()
    row.count = row:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
    row.count:SetPoint("RIGHT", row.icon, "LEFT", -8, 0)
    row.count:SetJustifyH("RIGHT")
    row.count:Hide()
    local check = CreateFrame("CheckButton", nil, row, "UICheckButtonTemplate")
    check:SetSize(22, 22)
    check:SetPoint("LEFT", row, "LEFT", 8, 0)
    check:SetScript("OnClick", LevellingClick)
    check:SetScript("OnEnter", LevellingEnter)
    check:SetScript("OnLeave", function() GameTooltip:Hide() end)
    check:Hide()
    if ns.SkinCheck then ns.SkinCheck(check) end
    row.check = check
    local hl = row:CreateTexture(nil, "HIGHLIGHT")
    hl:SetAllPoints()
    hl:SetColorTexture(1, 1, 1, 0.05)
    row:SetScript("OnClick", RowClick)
    row:SetScript("OnEnter", RowEnter)
    row:SetScript("OnLeave", function() GameTooltip:Hide() end)
    for _, fs in ipairs({ row.headText, row.label, bar.text, row.count }) do ns.SkinText(fs) end
    if flat then row.headText:SetTextColor(1, 1, 1) end
    -- EllesmereUI's look: its font as it sets it, no outline, as on its own bars (owner's
    -- screenshot, 2026-12-02: ours read heavier beside them).
    if not bar.game and not flat then Outline(bar.text) end
    return row
end

-- The game's look: the game's copper behind a page, as its own character window has
-- (owner 2026-12-02). From `top`: the Character page's starts under the window's stone
-- strip, as the game's Character tab has one (PaperDollFrame.xml TopBackgroundStripHost);
-- its Reputation and Currency tabs have none, their copper running up to the title bar
-- (CharacterFrame.xml LeftPaneHost at y -20; owner's screenshots, 2026-12-02).
local LIST_TOP, SHEET_TOP = -21, -58

local function MakeCopper(page, top)
    if ns.SkinGameLook() then page.copper = ns.CopperBackground(page, 4, top, -4, 4) end
end

local SCROLL_LINE = "UI-Character-Info-ScrollLine-Long" -- the game's lines across a list's ends

local function MakeList(page)
    MakeCopper(page, LIST_TOP)
    local list = CreateFrame("Frame", nil, page)
    list:SetPoint("TOPLEFT", page, "TOPLEFT", 16, TOP)
    list:SetPoint("BOTTOMRIGHT", page, "BOTTOMRIGHT", -28, 14)
    list.entries, list.shown, list.collapsed, list.offset, list.rows = {}, {}, {}, 0, {}
    list.perPage = MAX_ROWS
    for i = 1, MAX_ROWS do
        local row = MakeRow(list)
        if i == 1 then
            row:SetPoint("TOPLEFT", list, "TOPLEFT", 0, 0)
        else
            row:SetPoint("TOPLEFT", list.rows[i - 1], "BOTTOMLEFT", 0, -GAP)
        end
        list.rows[i] = row
    end
    list:EnableMouseWheel(true)
    list:SetScript("OnMouseWheel", function(self, delta) Scroll(self, -delta * 3) end)
    list.up = ns.PageButton(page, true, function() Scroll(list, -(list.perPage - 2)) end)
    list.up:SetSize(16, 16)
    list.up:SetPoint("TOPRIGHT", page, "TOPRIGHT", -8, TOP)
    list.down = ns.PageButton(page, false, function() Scroll(list, list.perPage - 2) end)
    list.down:SetSize(16, 16)
    list.down:SetPoint("BOTTOMRIGHT", page, "BOTTOMRIGHT", -8, 14)
    -- The game's look: its line across the top and bottom of the list, as on its Reputation tab.
    if page.copper and HasAtlas(SCROLL_LINE) then
        list.lines = {}
        for i, at in ipairs({ "TOP", "BOTTOM" }) do
            local line = page:CreateTexture(nil, "OVERLAY")
            line:SetAtlas(SCROLL_LINE, true)
            line:SetPoint("CENTER", list, at, 0, 0)
            list.lines[i] = line
        end
    end
    list.empty = page:CreateFontString(nil, "OVERLAY", "GameFontNormal")
    list.empty:SetPoint("CENTER", page, "CENTER", 0, 20)
    list.empty:SetWidth(PageWidth() - 60)
    ns.SkinText(list.empty)
    page.list = list
    return list
end

-- New entries for the list; folded headings stay folded (for the session).
local function SetEntries(list, entries, emptyText, keepOffset)
    -- As many rows as the window's height holds now.
    local h = list:GetParent():GetParent():GetHeight()
    if type(h) ~= "number" or issecretvalue(h) or h <= 0 then h = HEIGHT end
    list.perPage = max(5, min(MAX_ROWS, floor((h - 64 - 14) / (ROW_H + GAP))))
    local copper = list:GetParent().copper
    if copper then copper.Fit() end
    list.entries = entries
    if not keepOffset then list.offset = 0 end
    list.empty:SetText(emptyText or "")
    list.empty:SetShown(entries[1] == nil and emptyText ~= nil)
    Flatten(list)
end

---------------------------------------------------------------------------
-- Skills
---------------------------------------------------------------------------
local function SkillTip(tt, e)
    local r = e.row
    tt:AddLine(r.name, 1, 1, 1)
    if r.untrained then
        tt:AddLine(r.at and L["at level %d"]:format(r.at) or L["Not trained"], 0.5, 0.5, 0.5)
        if r.weapon then tt:AddLine(L["A weapon master can teach it."], 1, 0.82, 0, true) end
    elseif r.max then
        tt:AddLine(r.rank .. " / " .. r.max, 1, 1, 1)
        if r.weapon and r.rank < r.max then
            tt:AddLine(L["%d below the most for their level"]:format(r.max - r.rank), 1, 0.82, 0)
        end
    end
end

local function FillSkills(page, key, c)
    local sections, unread = ns.SkillSections(c)
    local entries = {}
    for _, s in ipairs(sections) do
        entries[#entries + 1] = { head = s.name }
        for _, r in ipairs(s.rows) do
            local e = { label = r.name, row = r, tip = SkillTip }
            if r.untrained then
                e.grey, e.value, e.max = true, 0, 1
                e.text = GREY .. (r.at and L["at level %d"]:format(r.at) or L["Not trained"]) .. "|r"
            else
                e.value, e.max = r.rank, r.max or r.rank
                e.text = r.max and (r.rank .. " / " .. r.max) or tostring(r.rank)
            end
            if r.prof then
                e.prof, e.notLevelling = r.name, ns.NotLevelling(c, r.name)
                if e.notLevelling then
                    e.grey, e.r, e.g, e.b = true, 0.35, 0.35, 0.35
                    e.text = e.text .. "  " .. L["(not levelling)"]
                end
            end
            entries[#entries + 1] = e
        end
    end
    if unread then
        entries[#entries + 1] = { head = L["Weapon skills"] }
        entries[#entries + 1] = { label = GREY .. L["Not read yet: log in on %s once."]:format(c.name or key) .. "|r", none = true }
    end
    SetEntries(page.list, entries, L["%s has no skills recorded yet."]:format(c.name or key), page.key == key)
    page.key = key
end

---------------------------------------------------------------------------
-- Reputation
---------------------------------------------------------------------------
local function RepTip(tt, e)
    local r = e.row
    tt:AddLine(r.name, 1, 1, 1)
    local label = "|cff" .. r.colour .. r.label .. "|r"
    tt:AddLine(label)
    if r.level < 8 then tt:AddLine((r.value - r.low) .. " / " .. (r.high - r.low), 1, 1, 1) end
end


local function FillReputation(page, key, c)
    local entries = {}
    local sections, flat = ns.ReputationSections(c)
    for _, s in ipairs(sections) do
        if not flat then entries[#entries + 1] = { head = s.name } end
        for _, r in ipairs(s.rows) do
            local e = { label = r.name, row = r, tip = RepTip }
            e.r, e.g, e.b = ns.StandingBarColour(r.level)
            if r.level < 8 then
                e.value, e.max = r.value - r.low, r.high - r.low
                e.text = r.label .. "  " .. (r.value - r.low) .. " / " .. (r.high - r.low)
            else
                e.value, e.max, e.text = 1, 1, r.label
            end
            entries[#entries + 1] = e
        end
    end
    SetEntries(page.list, entries, L["%s has no reputation recorded yet."]:format(c.name or key), page.key == key)
    page.key = key
end

---------------------------------------------------------------------------
-- Currency
---------------------------------------------------------------------------
local function Amount(n)
    if type(BreakUpLargeNumbers) == "function" then return BreakUpLargeNumbers(n) end
    return tostring(n)
end

local function CurrencyTip(tt, e)
    local r = e.row
    tt:AddLine(r.name, 1, 1, 1)
    tt:AddLine(e.count, 1, 1, 1)
    if r.max then tt:AddLine(L["Maximum: %s"]:format(Amount(r.max)), 1, 0.82, 0) end
    if r.description then tt:AddLine(r.description, 1, 0.82, 0, true) end
end

local function FillCurrency(page, key, c)
    local entries = {}
    local sections, flat = ns.CurrencySections(c)
    for _, s in ipairs(sections) do
        if not flat then entries[#entries + 1] = { head = s.name } end
        for _, r in ipairs(s.rows) do
            -- None of it: grey, as the game's tab shows it.
            entries[#entries + 1] = { label = r.name, row = r, tip = CurrencyTip, count = Amount(r.amount),
                icon = r.icon, grey = r.amount == 0 }
        end
    end
    SetEntries(page.list, entries, L["%s has no currencies recorded yet."]:format(c.name or key), page.key == key)
    page.key = key
end

---------------------------------------------------------------------------
-- Character: what they wear, as the game's character page lays it out, and the facts
-- between the two columns of slots.
---------------------------------------------------------------------------
local LOW_DURABILITY = 20
local SLOT_NAMES = {
    [1] = "HeadSlot", [2] = "NeckSlot", [3] = "ShoulderSlot", [4] = "ShirtSlot", [5] = "ChestSlot",
    [6] = "WaistSlot", [7] = "LegsSlot", [8] = "FeetSlot", [9] = "WristSlot", [10] = "HandsSlot",
    [11] = "Finger0Slot", [12] = "Finger1Slot", [13] = "Trinket0Slot", [14] = "Trinket1Slot",
    [15] = "BackSlot", [16] = "MainHandSlot", [17] = "SecondaryHandSlot", [18] = "RangedSlot", [19] = "TabardSlot",
}
local LEFT = { 1, 2, 3, 15, 5, 4, 19, 9 }
local RIGHT = { 10, 6, 7, 8, 11, 12, 13, 14 }
local BOTTOM = { 16, 17, 18 }
local SLOT, SLOT_GAP = 36, 44
local FACT_LINES = 16 -- above the weapons
local LABEL_W = 110 -- a fact's label; its value has the rest of the line
local TICK = 60     -- seconds between refills of an open Character page

-- A fact cut short shows whole on hover.
local function FactEnter(self)
    if not (self.value:IsTruncated() or self.label:IsTruncated()) then return end
    GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
    GameTooltip:AddLine(self.label:GetText())
    GameTooltip:AddLine(self.value:GetText(), 1, 1, 1, true)
    GameTooltip:Show()
end

local function SlotEnter(b)
    if not b.link then return end
    GameTooltip:SetOwner(b, "ANCHOR_RIGHT")
    GameTooltip:SetHyperlink(b.link)
    GameTooltip:Show()
end

local function SlotClick(b)
    -- Shift-click links the item in chat, as the game's own panels do.
    if b.link and IsModifiedClick() then HandleModifiedItemClick(b.link) end
end

-- Each slot's item level (not the shirt's or tabard's, as the game's and EllesmereUI's
-- sheets), in the item's quality colour. EllesmereUI's look: beside the slot on the inner
-- side, a little above its middle, in its font at 11 without an outline, as its sheet
-- draws them; the off hand's above it (its anvil is under it). The game's look: on the
-- icon's bottom right corner in the game's outlined number font, where it writes counts.
local NO_LEVEL = { [4] = true, [19] = true }
local function MakeLevel(b, slot, side)
    if NO_LEVEL[slot] then return end
    local fs
    if Flat() then
        fs = b:CreateFontString(nil, "OVERLAY", ns.Font("GameFontHighlightSmall"))
        ns.SkinText(fs)
        local path = fs:GetFont()
        if type(path) == "string" then fs:SetFont(path, 11, "") end
        if slot == 17 then
            fs:SetPoint("BOTTOM", b, "TOP", 0, 3)
        elseif side == "right" or slot == 16 then
            fs:SetPoint("RIGHT", b, "LEFT", -5, 10)
        else
            fs:SetPoint("LEFT", b, "RIGHT", 5, 10)
        end
    else
        fs = b:CreateFontString(nil, "OVERLAY", "NumberFontNormal")
        fs:SetPoint("BOTTOMRIGHT", b, "BOTTOMRIGHT", -2, 2)
        ns.SkinText(fs) -- ElvUI's font, if it's the UI addon in use
    end
    fs:SetAlpha(0.9)
    b.ilvl = fs
end

-- An item's level from its link (a random suffix or bonus included); nil until the game has
-- the item, which is then asked for: the page fills again when it arrives (LevelArrived).
local levelWait = false
local function ItemLevel(link, id)
    local level = GetDetailedItemLevelInfo and GetDetailedItemLevelInfo(link)
    if not issecretvalue(level) and type(level) == "number" and level > 0 then return level end
    if id and C_Item.RequestLoadItemDataByID then
        levelWait = true
        C_Item.RequestLoadItemDataByID(id)
    end
end

-- Items arriving while a level was missing: the Character page is filled again, once per
-- burst. A failed load brings nothing, so it changes nothing (an item that never loads
-- can't keep it going).
local levelSoon = false
local function LevelsArrived()
    levelSoon = false
    if ns.CharacterWindowShown and ns.CharacterWindowShown() == "character" then ns.CharacterWindowChanged() end
end
ns.On("GET_ITEM_INFO_RECEIVED", function(_, success)
    if not levelWait or issecretvalue(success) or success == false then return end
    levelWait = false
    if not (C_Timer and C_Timer.After) then return LevelsArrived() end
    if not levelSoon then
        levelSoon = true
        C_Timer.After(0.5, LevelsArrived)
    end
end)

-- EllesmereUI's look: an eye at the left of the title bar shows or hides the item levels,
-- as its sheet's Show/Hide Item Text (owner, 2026-12-02). Account-wide, db.sheetLevelsOff.
-- The game's look has no such button and always shows them.
local EYE_SIZE, EYE_INSET = 18, 22
local function LevelsShown() return not (ns.db and ns.db.sheetLevelsOff) end

local function PaintEye(page)
    local eye = page.eye
    if not eye then return end
    local shown = LevelsShown()
    if eye.icons then
        eye.art:SetTexture(shown and eye.icons[1] or eye.icons[2])
    else
        eye.art:SetDesaturated(not shown)
    end
    eye.art:SetAlpha(shown and 1 or 0.5)
    for _, b in pairs(page.slots) do
        if b.ilvl then b.ilvl:SetShown(shown) end
    end
    if page.avg then page.avg:SetShown(shown and page.avg.value ~= nil) end
end

local function EyeEnter(eye)
    GameTooltip:SetOwner(eye, "ANCHOR_BOTTOMRIGHT")
    GameTooltip:SetText(LevelsShown() and L["Hide item levels"] or L["Show item levels"], 1, 1, 1)
    GameTooltip:Show()
end

local function MakeEye(page)
    if not Flat() then return end
    local eye = CreateFrame("Button", nil, page)
    eye:SetSize(EYE_SIZE, 20)
    eye:SetPoint("CENTER", page:GetParent(), "TOPLEFT", EYE_INSET, -13)
    eye:SetFrameLevel(page:GetFrameLevel() + 20)
    eye.art = eye:CreateTexture(nil, "OVERLAY")
    eye.art:SetSize(EYE_SIZE, EYE_SIZE)
    eye.art:SetPoint("CENTER")
    local on, off = ns.SkinEyeIcons()
    if on then
        eye.icons = { on, off }
    else
        eye.art:SetTexture("Interface\\Minimap\\Tracking\\None")
    end
    eye:SetScript("OnClick", function(self)
        ns.db.sheetLevelsOff = LevelsShown() or nil
        PaintEye(page)
        if GameTooltip:IsOwned(self) then EyeEnter(self) end
    end)
    eye:SetScript("OnEnter", EyeEnter)
    eye:SetScript("OnLeave", function() GameTooltip:Hide() end)
    page.eye = eye
end

local function QualityText(text, quality)
    local qc = quality and ITEM_QUALITY_COLORS and ITEM_QUALITY_COLORS[quality]
    if not qc then return text end
    if type(qc.hex) == "string" then return qc.hex .. text .. "|r" end -- the game's own code
    return ("|cff%02x%02x%02x%s|r"):format(floor(qc.r * 255 + 0.5), floor(qc.g * 255 + 0.5), floor(qc.b * 255 + 0.5), text)
end

local function MakeSlot(page, slot, x, y, side)
    local b = CreateFrame("Button", nil, page)
    b:SetSize(SLOT, SLOT)
    b:SetPoint("TOPLEFT", page, "TOPLEFT", x, y)
    b.icon = b:CreateTexture(nil, "ARTWORK")
    b.icon:SetAllPoints()
    local hl = b:CreateTexture(nil, "HIGHLIGHT")
    hl:SetAllPoints()
    hl:SetColorTexture(1, 1, 1, 0.15)
    ns.SkinItemSlot(b)
    local ok, _, emptyTexture = pcall(GetInventorySlotInfo, SLOT_NAMES[slot])
    b.emptyArt = ok and emptyTexture or nil
    b.slot = slot
    MakeLevel(b, slot, side)
    b:SetScript("OnEnter", SlotEnter)
    b:SetScript("OnLeave", function() GameTooltip:Hide() end)
    b:SetScript("OnClick", SlotClick)
    -- The anvil for craftable upgrades (Flyout.lua's), made with the page, hidden till needed.
    if ns.CraftSlotGlyph then
        b.craft = ns.CraftSlotGlyph(b, side)
        b.craft:Hide()
    end
    page.slots[slot] = b
end

local FADE_MASK = "Interface\\AddOns\\" .. ADDON .. "\\media\\fade.tga"

-- The game's look: the class's own backdrop behind the facts, as the game draws behind its
-- stats (UI-Character-Info-<CLASS>-BG, CharacterFrame.lua; owner 2026-12-02), above the copper.
-- The class backdrop's strength (base) and its added copy's (lift: how much the emblem is
-- raised), in the game's look and in EllesmereUI's.
local CLASS_GAME = { base = 0.9, lift = 0.15 } -- between 0.85 alone (faint) and 1 + 0.35 (too light)
local CLASS_FLAT = { base = 0.55, lift = 0.25 }

-- EllesmereUI's look: the art in its window background's tones. On its Custom Color
-- background, that colour's hue at the art's own brightness (a dark colour alone would
-- darken it away), and as see-through as the background, so it never sits on a see-through
-- window as a dark patch (owner 2026-12-02). Its own background: grey, as set.
local function FlatTone(art)
    local r, g, b, a = 1, 1, 1, 1
    local cr, cg, cb, ca = ns.SkinCustomBackground()
    if cr then
        local most = max(cr, cg, cb)
        if most > 0.05 then r, g, b = cr / most, cg / most, cb / most end
        a = ca
    end
    art:SetVertexColor(r, g, b)
    art:SetAlpha(CLASS_FLAT.base * a)
    if art.glow then
        art.glow:SetVertexColor(r, g, b)
        art.glow:SetAlpha(CLASS_FLAT.lift * a)
    end
end

local function ClassArt(page, c)
    local art = page.classArt
    if not art then return end
    local class = type(c.class) == "string" and c.class or nil
    local atlas = class and ("UI-Character-Info-" .. class .. "-BG")
    ns.GameArt(art, atlas, art.w, art.h)
    if art.glow then ns.GameArt(art.glow, atlas, art.w, art.h) end
    if Flat() then FlatTone(art) end
end

local function BuildCharacter(page)
    MakeCopper(page, SHEET_TOP)
    page.slots = {}
    local top, width = TOP - 6, PageWidth()
    for i, slot in ipairs(LEFT) do MakeSlot(page, slot, 16, top - (i - 1) * SLOT_GAP, "left") end
    for i, slot in ipairs(RIGHT) do MakeSlot(page, slot, width - 16 - SLOT, top - (i - 1) * SLOT_GAP, "right") end
    for i, slot in ipairs(BOTTOM) do
        MakeSlot(page, slot, width / 2 - (SLOT * 3 + 10 * 2) / 2 + (i - 1) * (SLOT + 10), top - 8 * SLOT_GAP - 6, "bottom")
    end
    MakeEye(page)
    page:HookScript("OnHide", function() if ns.HideCraftPanel then ns.HideCraftPanel(page) end end)
    -- The facts: a label and its value per line, between the two columns of slots, each in
    -- a space of its own so a long value (a hearthstone place in another language) is cut
    -- short rather than running into the label or the gear names; hovering shows it whole.
    local left = 16 + SLOT + ns.SheetAnvilGap() + 18 + 8 -- past the slot and its anvil
    local right = width - left
    -- The game's look, and EllesmereUI's (owner, 2026-12-02): not ElvUI's.
    if page.copper or Flat() then
        -- Between the slot columns, from the top row down to the weapons.
        local art = page:CreateTexture(nil, "BACKGROUND", nil, 3)
        local x1, y1, x2, y2 = left - 12, top + 4, right + 12, top - 8 * SLOT_GAP + 6
        art:SetPoint("TOPLEFT", page, "TOPLEFT", x1, y1)
        art:SetPoint("BOTTOMRIGHT", page, "TOPLEFT", x2, y2)
        art.w, art.h = x2 - x1, y1 - y2
        -- Faded out towards its edges by our own mask, so it blends into the copper rather than
        -- sitting on it as a box (owner, 2026-12-02: at half alpha all over it all but went).
        if page.CreateMaskTexture and art.AddMaskTexture then
            local mask = page:CreateMaskTexture()
            mask:SetTexture(FADE_MASK, "CLAMPTOBLACKADDITIVE", "CLAMPTOBLACKADDITIVE")
            mask:SetAllPoints(art)
            art:AddMaskTexture(mask)
            page.classMask = mask
        end
        -- A second copy added over it (ADD) lifts the class emblem, its light parts, while its
        -- dark ground barely changes, under the same fade (owner 2026-12-02: the emblem to
        -- stand out, still blended).
        local glow = page:CreateTexture(nil, "BACKGROUND", nil, 4)
        glow:SetPoint("TOPLEFT", page, "TOPLEFT", x1, y1)
        glow:SetPoint("BOTTOMRIGHT", page, "TOPLEFT", x2, y2)
        glow:SetBlendMode("ADD")
        if page.classMask and glow.AddMaskTexture then glow:AddMaskTexture(page.classMask) end
        glow:Hide()
        art.glow = glow
        -- EllesmereUI's look is greys and black: there both are greyed and fainter, a texture
        -- in its tones rather than a brown picture on it (owner's screenshots, 2026-12-02).
        local look = Flat() and CLASS_FLAT or CLASS_GAME
        art:SetAlpha(look.base)
        glow:SetAlpha(look.lift)
        if Flat() then
            art:SetDesaturated(true)
            glow:SetDesaturated(true)
        end
        art:Hide()
        page.classArt = art
    end
    -- EllesmereUI's look: the equipped item level large at the top, as its sheet's ("49.81",
    -- size 18, its purple; owner 2026-12-02); the eye hides it with the slots' levels, and
    -- the facts start under it, without their own Item level line.
    local factsTop = top - 4
    if Flat() then
        local avg = page:CreateFontString(nil, "OVERLAY", "GameFontNormalLarge")
        ns.SkinText(avg)
        local path = avg:GetFont()
        if type(path) == "string" then avg:SetFont(path, 18, "") end
        avg:SetTextColor(0.6, 0.2, 1)
        avg:SetPoint("TOP", page, "TOPLEFT", width / 2, top - 2)
        local hover = CreateFrame("Frame", nil, page)
        hover:SetPoint("TOPLEFT", page, "TOPLEFT", left, top)
        hover:SetSize(right - left, 22)
        hover:SetScript("OnEnter", function(self)
            GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
            GameTooltip:SetText(L["Item level"], 1, 1, 1)
            GameTooltip:Show()
        end)
        hover:SetScript("OnLeave", function() GameTooltip:Hide() end)
        avg.hover = hover
        page.avg = avg
        factsTop = top - 28
    end
    page.facts = {}
    for i = 1, FACT_LINES do
        local y = factsTop - (i - 1) * 19
        local label = page:CreateFontString(nil, "OVERLAY", ns.Font("GameFontNormalSmall"))
        label:SetPoint("TOPLEFT", page, "TOPLEFT", left, y)
        label:SetWidth(LABEL_W)
        label:SetJustifyH("LEFT")
        label:SetWordWrap(false)
        local value = page:CreateFontString(nil, "OVERLAY", ns.Font("GameFontHighlightSmall"))
        value:SetPoint("TOPRIGHT", page, "TOPLEFT", right, y)
        value:SetWidth(right - left - LABEL_W - 4)
        value:SetJustifyH("RIGHT")
        value:SetWordWrap(false)
        ns.SkinText(label)
        ns.SkinText(value)
        local hover = CreateFrame("Frame", nil, page)
        hover:SetPoint("TOPLEFT", page, "TOPLEFT", left, y + 2)
        hover:SetSize(right - left, 17)
        hover:SetScript("OnEnter", FactEnter)
        hover:SetScript("OnLeave", function() GameTooltip:Hide() end)
        hover.label, hover.value = label, value
        page.facts[i] = { label, value, hover = hover }
    end
    page.empty = page:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
    page.empty:SetPoint("BOTTOM", page, "BOTTOM", 0, 24)
    page.empty:SetText(GREY .. L["No gear recorded yet.\nLog in on this character once."] .. "|r")
    ns.SkinText(page.empty)
end

-- While the Character page shows, its times (rested, hearthstone, played, last seen) move
-- on: refilled each minute, one timer at a time, none once it's closed or left.
local ticking = false
local function Tick()
    ticking = false
    if ns.CharacterWindowShown() == "character" then ns.CharacterWindowChanged() end
end

-- Craftable upgrades per slot for a character (as the character sheet's anvils: wearable
-- now, bind on equip, from characters who can mail them), worked out once per character
-- and upgrade state, not on every refill. Item data still loading: tried again on the next
-- refill (items arriving refill the page), up to MAX_TRIES times for the same state.
local MAX_TRIES = 5
local craftState, craftLists, craftAll, craftTries = {}, {}, {}, {}
local triesFor = {} -- the state craftTries[key] counts for: a new one gets its own tries
local NONE = {}

local function CraftLists(key, c)
    if not (ns.CraftableUpgrades and ns.AnvilsOn and ns.AnvilsOn()) then return NONE end
    local state = ns.UpgradesVersion() .. ":" .. (ns.craftVersion or 0) .. ":" .. (c.level or 0)
    local lists = craftLists[key]
    if lists and craftState[key] == state then return lists end
    lists = lists or {}
    craftLists[key] = lists
    wipe(lists)
    local all, pending
    if key == ns.charKey then
        all, pending = ns.CraftableUpgrades(nil, craftAll[key])
    else
        all, pending = ns.CraftableUpgrades(nil, craftAll[key], c, key)
    end
    craftAll[key] = all
    ns.GroupCraftable(all, lists)
    if triesFor[key] ~= state then craftTries[key], triesFor[key] = 0, state end
    local tries = pending and craftTries[key] + 1 or 0
    craftTries[key] = tries
    craftState[key] = (not pending or tries >= MAX_TRIES) and state or nil
    return lists
end

local function FillCharacter(page, key, c)
    if not ticking and C_Timer then
        ticking = true
        C_Timer.After(TICK, Tick)
    end
    local gear = c.gear
    local lists = CraftLists(key, c)
    if page.copper then page.copper.Fit() end
    ClassArt(page, c)
    page.empty:SetShown(not gear)
    for slot, b in pairs(page.slots) do
        local link = gear and gear[slot]
        b.link = link
        local id, icon, _
        if link then id, _, _, _, icon = GetItemInfoInstant(link) end
        local level
        if icon then
            b.icon:SetTexture(icon)
            local quality = id and C_Item.GetItemQualityByID and C_Item.GetItemQualityByID(id)
            ns.SlotQuality(b, quality)
            level = b.ilvl and ItemLevel(link, id)
            if level then level = QualityText(tostring(level), quality) end
        elseif not ns.SlotEmpty(b, b.emptyArt) then
            b.icon:SetTexture(b.emptyArt)
        end
        if b.ilvl then b.ilvl:SetText(level or "") end
        if b.craft then ns.SetCraftGlyph(b.craft, slot, lists, key ~= ns.charKey and c or nil) end
        local pct = c.duraSlots and c.duraSlots[slot]
        -- Nearly broken items are tinted red, as on the game's own panel.
        if pct and pct < LOW_DURABILITY then b.icon:SetVertexColor(1, 0.3, 0.3) else b.icon:SetVertexColor(1, 1, 1) end
    end
    local avg = page.avg
    if avg then
        avg.value = c.ilvl
        avg:SetText(c.ilvl and ("%.2f"):format(c.ilvl) or "")
        avg.hover:SetShown(c.ilvl ~= nil)
    end
    PaintEye(page)
    -- An open craft panel follows its anvil: another character's list now, or closed.
    if ns.FollowCraftPanel then ns.FollowCraftPanel(page) end
    local facts = ns.CharacterFacts(key, c, time())
    if avg then
        for i = #facts, 1, -1 do
            if facts[i][1] == L["Item level"] then table.remove(facts, i) end
        end
    end
    for i, line in ipairs(page.facts) do
        local f = facts[i]
        line[1]:SetText(f and f[1] or "")
        line[2]:SetText(f and f[2] or "")
    end
end

---------------------------------------------------------------------------
-- The pages, in tab order, for Recipes.lua's window.
---------------------------------------------------------------------------
local function ClassIcon(c)
    local class = type(c.class) == "string" and c.class or ""
    if class == "" then return QUESTION end
    return "Interface\\Icons\\ClassIcon_" .. class:sub(1, 1) .. class:sub(2):lower()
end

ns.SHEETS = {
    { id = "character", label = L["Character"], icon = ClassIcon,
        title = function(key, c) return ns.ColoredName(key, c) end,
        build = BuildCharacter, fill = FillCharacter },
    { id = "reputation", label = L["Reputation"], icon = function() return "Interface\\Icons\\Achievement_Reputation_01" end,
        title = function() return L["Reputation"] end,
        build = function(page) MakeList(page) end, fill = FillReputation },
    { id = "skills", label = L["Skills"], icon = function() return "Interface\\Icons\\INV_Sword_04" end,
        title = function() return L["Skills"] end,
        build = function(page) MakeList(page) end, fill = FillSkills },
    -- After Skills (owner, 2026-12-02); the game's own Currency tab icon.
    { id = "currency", label = L["Currency"], icon = function() return "Interface\\Icons\\INV_SideTab_Currency_c60" end,
        title = function() return L["Currency"] end,
        build = function(page) MakeList(page) end, fill = FillCurrency },
}
