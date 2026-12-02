-- Alts Forever export: the overview's characters as text to copy (a player's request,
-- 2026-10-17, for their own planning page outside the game). An addon can't write a file or
-- the clipboard, so the text sits selected in a box for Ctrl+C. Three formats, picked from a
-- dropdown and remembered (db.exportFormat, nil = spreadsheet, the owner's default):
--  * "tabs": a header row and tab-separated columns, which paste into Google Sheets or
--    Excel as columns;
--  * "text": readable lines for notes or chat;
--  * "markdown": a table that Notion, Obsidian and the like turn into a real one;
--  * "items": every item the characters have, one tab-separated row per character, place
--    (bags, bank, mail, worn) and item, for a spreadsheet (a player's question, 2026-11-26:
--    "export the bags/mail/bank of all my characters to csv"). Names and qualities are the
--    game's, read as the window opens; nothing more is saved. Items the game hasn't loaded are
--    asked for and the text made again a second later, up to NAME_TRIES times.
-- The text is made when the window opens and let go when it closes.
local _, ns = ...
if ns.disabled then return end -- another copy of Alts Forever is running (Core.lua)
local L = ns.L

local floor, ipairs, next, pairs, tostring, type = math.floor, ipairs, next, pairs, tostring, type
local C_Item = C_Item
local concat = table.concat

local WIDTH, HEIGHT = 680, 440
local SEP = " · "
local TAB = "\t"

-- In the dropdown's order. CSV was considered and left out (owner, 2026-10-18): pasted, Excel
-- splits only on tabs, and a comma decimal mark would need every value quoted.
local FORMATS = { "tabs", "text", "markdown", "items" }
local NAMES = { tabs = L["Spreadsheet"], text = L["Text"], markdown = L["Markdown table"], items = L["Items"] }
local CHOICES = {
    tabs = L["Spreadsheet (Excel, Google Sheets)"],
    text = L["Text (notes, chat, documents)"],
    markdown = L["Markdown table (Notion, Obsidian)"],
    items = L["Items in bags, bank, mail and worn (spreadsheet)"],
}

local frame, box, scroll
local text -- what the box holds while open: typing in it puts this back
local NAME_TRIES = 5 -- times the items text is made again while names are still loading
local tries, tick = 0, 0

-- Colour codes and icons out: the text leaves the game.
function ns.PlainText(s)
    return (s:gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", ""):gsub("|T.-|t", ""))
end
local Plain = ns.PlainText

-- "1,234g 5s 7c" in the game's own symbols (the letters differ by language).
function ns.PlainMoney(copper)
    local g, s, c = floor(copper / 10000), floor(copper % 10000 / 100), copper % 100
    local big = BreakUpLargeNumbers or tostring
    local parts = {}
    if g > 0 then parts[#parts + 1] = big(g) .. (GOLD_AMOUNT_SYMBOL or "g") end
    if s > 0 then parts[#parts + 1] = s .. (SILVER_AMOUNT_SYMBOL or "s") end
    if c > 0 or #parts == 0 then parts[#parts + 1] = c .. (COPPER_AMOUNT_SYMBOL or "c") end
    return concat(parts, " ")
end

function ns.ExportFormat()
    local f = ns.db.exportFormat
    return NAMES[f] and f or "tabs"
end

local function ClassName(c)
    local names = LOCALIZED_CLASS_NAMES_MALE
    return type(names) == "table" and names[c.class] or c.class
end

-- Rested as "45%", or nil when unknown or at max level.
local function Rested(c, now)
    local r = Plain(ns.RestedText(c, now))
    return r:find("%%$") and r or nil
end

-- The professions as name and skill pairs, or nil when unknown or none.
local function Profs(c)
    local n1, s1, n2, s2 = ns.ProfCells(c)
    n1, n2 = Plain(n1), Plain(n2)
    if n1 == "?" or n1 == "-" then return nil end
    return n1, s1, n2, s2
end

local function When(t) return t and date("%Y-%m-%d %H:%M", t) or nil end

-- The secondary professions, as the overview's columns (a player's request, 2026-12-02): skill
-- line, and the name to use when the game hasn't given its own.
local SECONDARY = { { 185, L["Cooking"] }, { 129, L["First Aid"] }, { 356, L["Fishing"] } }
local function SecondaryName(i)
    return ns.ProfessionLineName(SECONDARY[i][1]) or SECONDARY[i][2]
end

-- The secondary professions learned, as "Cooking 150, Fishing 75"; nil when none is known.
local function Secondary(c)
    local out
    for i, s in ipairs(SECONDARY) do
        local skill = ns.LineSkill(c, s[1])
        if skill then out = (out and (out .. ", ") or "") .. SecondaryName(i) .. " " .. skill end
    end
    return out
end

-- What the readable formats show of a character, as text; nil where it isn't known.
local function Readable(key, c, now)
    local _, pct = ns.LevelParts(c)
    pct = Plain(pct)
    local r = {
        class = ClassName(c),
        xp = pct ~= "" and pct or nil,
        rested = Rested(c, now),
        wellRested = c.wellRested and (c.wellRested .. "/5"),
        legacy = ns.LegacyUnspent(c) and Plain((ns.LegacyCells(c))),
        gold = c.money and ns.PlainMoney(c.money),
        zone = c.zone,
    }
    local n1, s1, n2, s2 = Profs(c)
    if n1 then
        local p = n1 ~= "" and (n1 .. " " .. s1) or ""
        if n2 ~= "" then p = (p ~= "" and (p .. ", ") or "") .. n2 .. " " .. s2 end
        if p ~= "" then r.profs = p end
    end
    r.secondary = Secondary(c)
    if c.mail and c.mailExpires then r.mailLeft = c.mailExpires - now end
    local played = ns.PlayedNow(c, now)
    if played then r.played = ns.FormatPlayed(played) end
    if key == ns.charKey then
        r.seen = L["Playing now"]
    elseif c.updated or c.seen then
        r.ago = ns.FormatAgo(now - (c.updated or c.seen))
    end
    return r
end

-- One readable line: only what's known, with words saying what each number is.
local function Line(key, c, now)
    local r = Readable(key, c, now)
    local out = { key }
    local function Add(v) if v then out[#out + 1] = v end end
    Add(r.class)
    if c.level then Add(L["Level %d"]:format(c.level) .. (r.xp and (" (" .. r.xp .. ")") or "")) end
    Add(r.rested and L["Rested %s"]:format(r.rested))
    Add(r.wellRested and L["Well Rested %s"]:format(r.wellRested))
    Add(r.legacy and L["Legacy %s"]:format(r.legacy))
    Add(r.gold)
    Add(r.profs)
    Add(r.secondary)
    if r.mailLeft then
        Add(r.mailLeft > 0 and L["Mail expires in %s"]:format(ns.ExpiryText(r.mailLeft)) or L["Mail has expired"])
    end
    Add(r.zone)
    Add(r.played and L["Played %s"]:format(r.played))
    Add(r.seen or (r.ago and L["Last seen %s"]:format(r.ago)))
    return concat(out, SEP)
end

-- A Markdown table: the header, then the line under it (numbers right-aligned).
local function MarkdownHeader()
    return "| " .. concat({ L["Character"], L["Class"], L["Level"], L["XP"], L["Rested"], L["Well Rested"],
        L["Legacy"], L["Gold"], L["Professions"], L["Secondary professions"], L["Mail expires"], L["Zone"],
        L["Played"], L["Last seen"] }, " | ")
        .. " |", "|---|---|--:|--:|--:|:-:|:-:|--:|---|---|---|---|--:|---|"
end

local function MarkdownRow(key, c, now)
    local r = Readable(key, c, now)
    local mail = r.mailLeft and ns.ExpiryText(r.mailLeft)
    local cells = { key, r.class, c.level, r.xp, r.rested, r.wellRested, r.legacy, r.gold, r.profs,
        r.secondary, mail, r.zone, r.played, r.seen or r.ago }
    local out = {}
    for i = 1, 14 do
        -- A | in a cell would end it.
        out[i] = cells[i] == nil and "" or (tostring(cells[i]):gsub("[\r\n]", " "):gsub("|", "\\|"))
    end
    return "| " .. concat(out, " | ") .. " |"
end

local function Cell(v)
    if v == nil then return "" end
    return (tostring(v):gsub("[\t\r\n]", " "))
end

-- Gold as a number to the silver ("312.10"), with the decimal mark of the game's language,
-- which is likely the spreadsheet's too ("312,10" in German).
local function GoldNumber(copper)
    return floor(copper / 10000) .. (DECIMAL_SEPERATOR or ".") .. ("%02d"):format(floor(copper % 10000 / 100))
end

local function Header(groups)
    local cols = { L["Character"], L["Class"], L["Level"], L["XP"], L["Rested"], L["Well Rested"],
        L["Legacy spent"], L["Legacy to spend"], L["Gold"], L["Profession"], L["Skill"],
        L["Profession"], L["Skill"], SecondaryName(1), SecondaryName(2), SecondaryName(3),
        L["Mail expires"], L["Zone"], L["Played (hours)"], L["Last seen"] }
    if groups then table.insert(cols, 1, L["Group"]) end
    return concat(cols, TAB)
end

-- One spreadsheet row: numbers as plain numbers (gold, hours), times as dates, so a
-- spreadsheet can sort and add them; a blank cell where it isn't known.
local function Row(key, c, now, group)
    local _, pct = ns.LevelParts(c)
    local unspent = ns.LegacyUnspent(c)
    local n1, s1, n2, s2 = Profs(c)
    local played = ns.PlayedNow(c, now)
    local cells = {
        key, ClassName(c), c.level, Plain(pct), Rested(c, now), c.wellRested,
        unspent and c.legacySpent, unspent,
        c.money and GoldNumber(c.money),
        n1, n1 and s1 ~= "" and s1 or nil, n2, n2 and s2 ~= "" and s2 or nil,
        ns.LineSkill(c, 185), ns.LineSkill(c, 129), ns.LineSkill(c, 356),
        c.mail and When(c.mailExpires), c.zone, played and floor(played / 3600),
        When(key == ns.charKey and now or c.updated or c.seen),
    }
    local out = {}
    if group then out[1] = Cell(group) end
    for i = 1, 20 do out[#out + 1] = Cell(cells[i]) end
    return concat(out, TAB)
end

-- The items format: where each character keeps things, in this order, named as the tooltips do.
local ITEM_PLACES = { "bags", "bank", "mail", "equip" }
local PLACE_WORDS = { bags = L["Bags"], bank = L["Bank"], mail = L["Mail"], equip = L["Worn"] }
local IsSecret = issecretvalue or function() return false end
local asked = {} -- items asked for since the window opened, so each is asked for once

-- Asks the game to load an item, once per opening of the window.
local function Ask(id)
    if not asked[id] and C_Item.RequestLoadItemDataByID then
        asked[id] = true
        C_Item.RequestLoadItemDataByID(id)
    end
end

-- An item's name: the game's, else one saved by "Save item names" (/af itemnames); nil while
-- the game hasn't loaded it, and then it's asked for.
local function ItemName(id)
    local name = C_Item.GetItemNameByID(id)
    if not IsSecret(name) and type(name) == "string" and name ~= "" then return name end
    name = ns.db.itemNames and ns.db.itemNames[id]
    if type(name) == "string" then return name end
    Ask(id)
end

-- The quality in the game's words ("Uncommon"): the game's, else one saved with the names;
-- nil while unknown, and then the item is asked for (Codex review, 2026-11-26).
local function QualityWord(id)
    local q = C_Item.GetItemQualityByID(id)
    if IsSecret(q) or type(q) ~= "number" then
        q = ns.db.itemQuality and ns.db.itemQuality[id]
        if type(q) ~= "number" then
            Ask(id)
            return nil
        end
    end
    return _G["ITEM_QUALITY" .. q .. "_DESC"] or q
end

-- What a character keeps in a place. The bank adds the bags fitted in its bag slots: they're
-- owned items, recorded with the bank's layout (layout[tab][0], Scanner.lua BankBags) but
-- not counted in c.bank, which holds what's inside them (Codex review, 2026-11-26). Carried
-- bags are already in c.equip. A fresh table only when there are bank bags; saved counts
-- are never changed.
local function PlaceItems(c, place)
    local items = c[place]
    if place ~= "bank" or type(c.layout) ~= "table" then return items end
    local merged
    for i = 2, #ns.BANK_TABS do
        local slots = c.layout[ns.BANK_TABS[i]]
        local bag = type(slots) == "table" and slots[0]
        if type(bag) == "number" and bag > 0 then
            if not merged then
                merged = {}
                if type(items) == "table" then
                    for id, count in pairs(items) do merged[id] = count end
                end
            end
            merged[bag] = (type(merged[bag]) == "number" and merged[bag] or 0) + 1
        end
    end
    return merged or items
end

local function ByName(a, b)
    if a.name ~= b.name then
        if not a.name or not b.name then return b.name == nil end
        return a.name < b.name
    end
    return a.id < b.id
end

-- One row per character, place and item, in the overview's order; within a place by name.
-- Returns the text and how many items had no name yet.
local function ItemsText(keys, chars, split, byRealm, byFaction)
    local cols = { L["Character"], L["Place"], L["Item"], L["Quality"], L["Count"], L["Item ID"] }
    if split then table.insert(cols, 1, L["Group"]) end
    local lines, missing = { concat(cols, TAB) }, 0
    for _, key in ipairs(keys) do
        local c = chars[key]
        local group = split and Cell(ns.GroupLabel(c, byRealm, byFaction))
        for _, place in ipairs(ITEM_PLACES) do
            local items = PlaceItems(c, place)
            if type(items) == "table" and next(items) then
                local list = {}
                for id, count in pairs(items) do
                    if type(id) == "number" and type(count) == "number" and count > 0 then
                        local name, quality = ItemName(id), QualityWord(id)
                        if not (name and quality) then missing = missing + 1 end
                        list[#list + 1] = { id = id, count = count, name = name, quality = quality }
                    end
                end
                table.sort(list, ByName)
                for _, e in ipairs(list) do
                    local out = { Cell(key), PLACE_WORDS[place], Cell(e.name), Cell(e.quality), e.count, e.id }
                    if group then table.insert(out, 1, group) end
                    lines[#lines + 1] = concat(out, TAB)
                end
            end
        end
    end
    return concat(lines, "\n"), missing
end

-- Every character, in the overview's order and groups (rulesets and factions), in one of
-- the FORMATS (default: the saved choice). For "items", also how many items had no name yet.
function ns.ExportText(format)
    format = format or ns.ExportFormat()
    local now = time()
    local chars = ns.db.chars
    local keys = ns.OverviewOrder()
    local byRealm, byFaction = ns.GroupParts()
    local split = byRealm or byFaction
    local lines = {}
    if format == "items" then return ItemsText(keys, chars, split, byRealm, byFaction) end
    if format == "tabs" then
        lines[1] = Header(split)
        for _, key in ipairs(keys) do
            local c = chars[key]
            lines[#lines + 1] = Row(key, c, now, split and ns.GroupLabel(c, byRealm, byFaction))
        end
        return concat(lines, "\n")
    end
    local md = format == "markdown"
    local function Table()
        if not md then return end
        local head, under = MarkdownHeader()
        lines[#lines + 1] = head
        lines[#lines + 1] = under
    end
    lines[1] = "Alts Forever" .. SEP .. When(now)
    -- Each group headed by its name and gold: gold can't move between them.
    local gold, group = {}, nil
    if split then
        for _, key in ipairs(keys) do
            local g = ns.GroupKey(chars[key], byRealm, byFaction)
            gold[g] = (gold[g] or 0) + (chars[key].money or 0)
        end
    end
    local total, played, anyPlayed = 0, 0, false
    for _, key in ipairs(keys) do
        local c = chars[key]
        if split and ns.GroupKey(c, byRealm, byFaction) ~= group then
            group = ns.GroupKey(c, byRealm, byFaction)
            lines[#lines + 1] = ""
            lines[#lines + 1] = (md and "### " or "") .. ns.GroupLabel(c, byRealm, byFaction)
                .. " (" .. ns.PlainMoney(gold[group]) .. ")"
            if md then lines[#lines + 1] = "" end
            Table()
        elseif #lines == 1 then
            lines[#lines + 1] = ""
            Table()
        end
        lines[#lines + 1] = md and MarkdownRow(key, c, now) or Line(key, c, now)
        total = total + (c.money or 0)
        local p = ns.PlayedNow(c, now)
        if p then played, anyPlayed = played + p, true end
    end
    lines[#lines + 1] = ""
    if not split then lines[#lines + 1] = L["Total gold: %s"]:format(ns.PlainMoney(total)) end
    -- Two lines in Markdown are one paragraph unless a blank line parts them.
    if anyPlayed then
        if md and not split then lines[#lines + 1] = "" end
        lines[#lines + 1] = L["Total played: %s"]:format(ns.FormatPlayed(played))
    end
    return concat(lines, "\n")
end

-- again = made once more because item names were still loading: kept where it was scrolled to.
local function Fill(again)
    if not again then tries, asked = 0, {} end
    tick = tick + 1
    local format = ns.ExportFormat()
    frame.format:SetText(NAMES[format])
    local missing
    text, missing = ns.ExportText(format)
    box:SetText(text)
    box:SetFocus()
    box:HighlightText()
    if not again and scroll.SetVerticalScroll then scroll:SetVerticalScroll(0) end
    if missing and missing > 0 and tries < NAME_TRIES and C_Timer and C_Timer.After then
        tries = tries + 1
        local mine = tick
        C_Timer.After(1, function()
            if mine == tick and frame:IsShown() and ns.ExportFormat() == format then Fill(true) end
        end)
    end
end

local function PickFormat(owner)
    ns.OpenMenu(owner, function(_, root)
        for _, f in ipairs(FORMATS) do
            root:CreateRadio(CHOICES[f], function(v) return v == ns.ExportFormat() end, function(v)
                -- nil for the default, so saves stay small.
                ns.db.exportFormat = v ~= "tabs" and v or nil
                Fill()
            end, f)
        end
    end)
end

local function CreateWindow()
    local f = ns.NewWindow("AltsForeverExportFrame")
    frame = f
    f:SetSize(WIDTH, HEIGHT)
    f:SetPoint("CENTER")
    f:SetFrameStrata("DIALOG")
    f:SetToplevel(true)
    f:SetMovable(true)
    f:EnableMouse(true)
    f:RegisterForDrag("LeftButton")
    f:SetScript("OnDragStart", f.StartMoving)
    ns.TrackWindow(f, "export", true)
    f:SetClampedToScreen(true)
    f.title = f.TitleText or f:CreateFontString(nil, "OVERLAY", "GameFontNormal")
    if not f.TitleText then f.title:SetPoint("TOP", 0, -6) end
    f.title:SetText(L["Export your characters"])

    f.hint = f:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
    f.hint:SetPoint("TOPLEFT", f, "TOPLEFT", 18, -38)
    f.hint:SetText(L["Press Ctrl+C to copy, then paste it wherever you like."])

    -- The format dropdown, top right; remembered for next time.
    local fmt = CreateFrame("Button", nil, f, "UIPanelButtonTemplate")
    fmt:SetSize(150, 22)
    fmt:SetPoint("TOPRIGHT", f, "TOPRIGHT", -16, -33)
    fmt:SetScript("OnClick", PickFormat)
    fmt:SetScript("OnEnter", function(self)
        GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
        GameTooltip:AddLine(L["Format"])
        GameTooltip:AddLine(L["Columns for a spreadsheet, readable lines for notes or chat, or a Markdown table for Notion or Obsidian."], 1, 1, 1, true)
        GameTooltip:AddLine(L["Items lists everything your characters have, one row per item, for a spreadsheet."], 1, 1, 1, true)
        GameTooltip:Show()
    end)
    fmt:SetScript("OnLeave", function() GameTooltip:Hide() end)
    ns.SkinButton(fmt)
    f.format = fmt
    f.formatLabel = f:CreateFontString(nil, "OVERLAY", "GameFontNormal")
    f.formatLabel:SetPoint("RIGHT", fmt, "LEFT", -6, 0)
    f.formatLabel:SetText(L["Format"])

    local okScroll, s = pcall(CreateFrame, "ScrollFrame", "AltsForeverExportScroll", f, "UIPanelScrollFrameTemplate")
    if not okScroll then s = CreateFrame("ScrollFrame", "AltsForeverExportScroll", f) end
    scroll = s
    s:SetPoint("TOPLEFT", f, "TOPLEFT", 18, -66)
    s:SetPoint("BOTTOMRIGHT", f, "BOTTOMRIGHT", -34, 14)

    local b = CreateFrame("EditBox", "AltsForeverExportBox", s)
    box = b
    b:SetMultiLine(true)
    b:SetAutoFocus(false)
    b:SetFontObject("ChatFontNormal")
    b:SetWidth(WIDTH - 18 - 34)
    -- Read only: anything typed is put back, still selected for copying.
    b:SetScript("OnTextChanged", function(self, userInput)
        if userInput and text then
            self:SetText(text)
            self:HighlightText()
        end
    end)
    b:SetScript("OnEditFocusGained", function(self) self:HighlightText() end)
    b:SetScript("OnEscapePressed", function() f:Hide() end)
    s:SetScrollChild(b)
    -- Clicking anywhere in the text area puts the cursor in the box.
    s:EnableMouse(true)
    s:SetScript("OnMouseDown", function() b:SetFocus() end)

    ns.SkinWindow(f)
    f:SetScript("OnShow", function(self)
        self:Raise()
        Fill()
    end)
    f:SetScript("OnHide", function()
        box:ClearFocus()
        text, asked = nil, {}
        tick = tick + 1 -- a refill waiting for names is no longer wanted
        box:SetText("")
        GameTooltip:Hide()
    end)
    -- Escape closes it, like Blizzard's own windows.
    ns.EscapeCloses(f)
    f:Hide()
    ns.GamepadWindow(f)
    ns.ScaleWindow(f)
end

function ns.ToggleExport()
    if not frame then CreateWindow() end
    if frame:IsShown() then return frame:Hide() end
    ns.PlaceWindow(frame)
    frame:Show()
end

---------------------------------------------------------------------------
-- Item names in the saved file (a player's request, 2026-10-23, for their own planning page:
-- bags, bank and mail keep only item ID -> count, so outside the game most items can't be
-- told apart). Off by default ("Save item names for use outside the game", /af itemnames): it
-- adds nothing in the game and costs memory (~60-80 KB for the owner's 534 items), so it's
-- only for players who read the file (owner, 2026-10-23). When on: db.itemNames =
-- { [itemID] = name } and db.itemQuality = { [itemID] = quality }, once per item any
-- character has (bags, bank, mail, worn), in the game's language. Filled 10 s after login
-- (items the game hasn't loaded are asked for and saved as they arrive) and at logout (and
-- /reload) for items got since; nothing runs in play otherwise. Turning it off drops both tables.
local PLACES = { "bags", "bank", "mail", "equip" }
local NONE = {} -- a place not scanned yet
-- Item IDs asked for and not named yet; nil when none. Each name is saved as soon as it
-- arrives: by logout the game no longer gave some of them (checked in game 2026-10-23: Sabine's
-- mail items were loaded and named during play, yet missing from two saves running).
local pending, listening
local issecretvalue = issecretvalue or function() return false end

local function Owned(chars, id)
    for _, c in pairs(chars) do
        for _, place in ipairs(PLACES) do
            local items = c[place]
            if items and items[id] then return true end
        end
    end
    return false
end

function ns.ItemNamesOn() return ns.db.itemNamesOn == true end

function ns.SetItemNames(on)
    local db = ns.db
    db.itemNamesOn = on or nil
    if on then
        ns.RequestItemNames()
    else
        db.itemNames, db.itemQuality, pending = nil, nil, nil
    end
end

-- Saves one item's name and quality if the game gives them. True when it has a name.
local function Fill(names, quality, id)
    if not names[id] then
        local name = C_Item.GetItemNameByID(id)
        if issecretvalue(name) or type(name) ~= "string" or name == "" then return false end
        names[id] = name
    end
    if not quality[id] then
        local q = C_Item.GetItemQualityByID(id)
        if not issecretvalue(q) and type(q) == "number" then quality[id] = q end
    end
    return true
end

local function Arrived(id, ok)
    if not (pending and pending[id]) then return end
    pending[id] = nil
    local db = ns.db
    if ok and db.itemNamesOn and db.itemNames and db.itemQuality then Fill(db.itemNames, db.itemQuality, id) end
    if next(pending) == nil then pending = nil end
end

-- Saves the names the game already knows of every item a character has, and asks for the rest.
function ns.RequestItemNames()
    local db = ns.db
    if not (db.itemNamesOn and C_Item.RequestLoadItemDataByID and C_Item.IsItemDataCachedByID) then return end
    local names, quality = db.itemNames or {}, db.itemQuality or {}
    db.itemNames, db.itemQuality = names, quality
    for _, c in pairs(db.chars) do
        for _, place in ipairs(PLACES) do
            for id in pairs(c[place] or NONE) do
                if not names[id] and not (C_Item.IsItemDataCachedByID(id) and Fill(names, quality, id))
                    and not (pending and pending[id]) then
                    -- Upgrades.lua listens too, so ours stays registered; it returns at once
                    -- when nothing is pending.
                    if not listening then listening = ns.On("GET_ITEM_INFO_RECEIVED", Arrived) end
                    pending = pending or {}
                    pending[id] = true
                    C_Item.RequestLoadItemDataByID(id)
                end
            end
        end
    end
end

-- Saves the name and quality of every item a character has that the game knows by now,
-- and drops the items nobody has any more.
function ns.SaveItemNames()
    local db = ns.db
    local names, quality = db.itemNames or {}, db.itemQuality or {}
    db.itemNames, db.itemQuality = names, quality
    for id in pairs(names) do
        if not Owned(db.chars, id) then names[id], quality[id] = nil, nil end
    end
    for _, c in pairs(db.chars) do
        for _, place in ipairs(PLACES) do
            for id in pairs(c[place] or NONE) do Fill(names, quality, id) end
        end
    end
end

function ns.StartItemNames()
    if C_Timer and C_Timer.After then C_Timer.After(10, ns.RequestItemNames) end
    ns.On("PLAYER_LOGOUT", function()
        if ns.db.itemNamesOn then ns.SaveItemNames() end
    end)
end
