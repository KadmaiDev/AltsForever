-- Alts Forever search: every item any of your characters has, or can craft, by name
-- (the owner's idea, 2026-10-16, after trying EasyFind and Forever Spotlight; theirs search
-- the whole game, ours your characters). One row per item: how many, who has them, who can
-- make it. Enter opens the bags window on the character who has it (you first, else the
-- most), with it lit up, and the search stays open beside it; Shift+Enter links it in chat. Only item IDs are stored, so names
-- are looked up when the window opens and let go when it closes:
-- nothing is kept or runs while it's shut.
local _, ns = ...
if ns.disabled then return end -- another copy of Alts Forever is running (Core.lua)
local L = ns.L

local C_Item = C_Item
local issecretvalue = issecretvalue or function() return false end
local floor, min, max = math.floor, math.min, math.max
local sort, wipe = table.sort, wipe

local ROWS, ROW, WIDTH = 8, 36, 480
local MAX_MATCHES = 50
local SHOWN_HOLDERS = 3
local LOCS = { "bags", "bank", "mail", "equip" }
local GREY = "|cff9d9d9d"
local SEP = " · "

local frame, box
local rows = {}
local pool, names     -- every item's lower-case name, and its name, while the window is shown
local matches = {}
-- `selected` = the row picked (0 = none: with the bags window open, every match is lit
-- there until one is picked; the owner's idea, 2026-11-18).
local selected, offset = 0, 0
local matchVer = 0 -- counts searches, so the lit matches follow a new list
-- Every item the search matches (item ID -> true), not only the MAX_MATCHES rows listed:
-- what the bags window lights with nothing picked (peer review, 2026-11-18). A new table per
-- search, as the bags window keeps the one it's given.
local matched = {}
local opened = 0 -- counts openings, so a wait for names from an earlier one stops
local NAME_TRIES = 5
-- Whose items: `only` = the characters ticked in the menu beside the box (a set of keys), or
-- nil for all of them (owner, 2026-10-16: always there, several at once). With the bags
-- window open, the search starts on the character it shows, docked beside it, and the
-- matches lit there as you type and the selected one alone once picked (previewed /
-- previewedVer; with nothing to show, back to the last pick: savedLit, savedView, or the
-- matches kept with Enter: savedSet, savedText). Hovering a row shows its item alone there
-- while the mouse is on it (`hoverId`) without picking it (owner, 2026-11-18); off it, back
-- to what was shown. Closing the search clears what's lit.
-- The last search is kept for the next opening (this session only).
local only, savedLit, savedView, savedSet, savedText, previewed, previewedVer, docked
local hoverId
local lastText = ""
local ApplyScope, Dock, PickCharacters, Update

-- A character the search counts: ticked, or with none ticked, shown in tooltips. A ticked
-- one counts even on another ruleset or faction: opened from that character's bags window,
-- the search is on them.
local function Counted(key, c)
    if only then return only[key] == true end
    return not ns.Hidden(c)
end

-- A guild bank the search counts (GuildBank.lua), and on whom its Guild bank view opens: with
-- characters ticked, one of theirs that's ticked; else one within reach, on you if you're a
-- member, else its first member (nil if none is known: listed, but there's nothing to open).
local function GuildCounted(rec)
    if ns.db.guildBankOff then return false end
    local members = rec.members or {}
    if only then
        local who
        for key in pairs(members) do
            if only[key] and (not who or key < who) then who = key end
        end
        return who ~= nil, who
    end
    if ns.Elsewhere(rec) then return false end
    if members[ns.charKey] then return true, ns.charKey end
    local who
    for key in pairs(members) do
        local c = ns.db.chars[key]
        if c and not ns.Hidden(c) and (not who or key < who) then who = key end
    end
    return true, who
end

-- Whether one of the guild's members is a character the search's picker offers.
local function Pickable(rec)
    for key in pairs(rec.members or {}) do
        local c = ns.db.chars[key]
        if c and not ns.Hidden(c) then return true end
    end
    return false
end

local function ItemName(id)
    local name = C_Item.GetItemNameByID(id)
    if not issecretvalue(name) and type(name) == "string" and name ~= "" then return name end
end

---------------------------------------------------------------------------
-- What there is to find
---------------------------------------------------------------------------
-- Every item ID on the characters tooltips show (your ruleset and faction, unless "Show
-- other rulesets and factions" is on): owned anywhere, or made by a recipe they know.
-- Returns true if some names are still loading (they've been asked for).
local function Build()
    local seen, loading = {}, false
    pool, names = {}, {}
    for key, c in pairs(ns.db.chars) do
        if Counted(key, c) or not ns.Hidden(c) then
            for i = 1, #LOCS do
                local t = c[LOCS[i]]
                if t then for id in pairs(t) do seen[id] = true end end
            end
            for _, items in pairs(c.crafts or {}) do
                for id in pairs(items) do
                    if type(id) == "number" then seen[id] = true end
                end
            end
        end
    end
    -- Guild banks: every one within reach, and every one a character the picker offers
    -- belongs to (another world's, with other rulesets shown), ticked or not, as for
    -- characters above, so ticking more characters finds theirs without building again
    -- (Codex review).
    for _, key in ipairs(ns.GuildBankKeys()) do
        local rec = ns.db.guildBanks[key]
        if GuildCounted(rec) or not ns.db.guildBankOff and (not ns.Elsewhere(rec) or Pickable(rec)) then
            for id in pairs(ns.GuildBankItems(rec)) do seen[id] = true end
        end
    end
    for id in pairs(seen) do
        local name = ItemName(id)
        if name then
            names[id] = name
            pool[#pool + 1] = { id = id, low = name:lower() }
        else
            loading = true
            if C_Item.RequestLoadItemDataByID then C_Item.RequestLoadItemDataByID(id) end
        end
    end
    return loading
end

-- What there is to find, built again, and the same search again: the item selected and the
-- scroll stay where the player left them, if it's still found (ns.SearchMatches starts at
-- the top). Returns Build's answer.
local Render, RetryNames
local function Rebuild()
    local e = matches[selected]
    local id, top = e and e.id, offset
    local missing = Build()
    ns.SearchMatches(box:GetText())
    for i = 1, #matches do
        if matches[i].id == id then
            selected, offset = i, top
            break
        end
    end
    Render()
    return missing
end

-- Some names were still loading: again each second while open, a few times (one that
-- never loads, such as an item removed from the game, stops it). One run at a time.
local retries = 0
function RetryNames()
    if not (C_Timer and C_Timer.After) then return end
    retries = retries + 1
    local this, shown, tries = retries, opened, 0
    local function Again()
        if not frame:IsShown() or opened ~= shown or retries ~= this then return end
        tries = tries + 1
        if Rebuild() and tries < NAME_TRIES then C_Timer.After(1, Again) end
    end
    C_Timer.After(1, Again)
end

-- A guild bank read, forgotten or turned on or off (GuildBank.lua): an open search finds
-- what's there now (names still loading tried again, as when it opens).
function ns.SearchGuildChanged()
    if frame and frame:IsShown() and Rebuild() then RetryNames() end
end

local function ByCount(a, b)
    if a.n ~= b.n then return a.n > b.n end
    return (a.key or "") < (b.key or "")
end

local function YouFirst(a, b)
    if (a.key == ns.charKey) ~= (b.key == ns.charKey) then return a.key == ns.charKey end
    return a.key < b.key
end

-- Who has the item, most first, and how many in all.
local function Holders(id)
    local list, total = {}, 0
    for key, c in pairs(ns.db.chars) do
        if Counted(key, c) then
            local n = 0
            for i = 1, #LOCS do
                local t = c[LOCS[i]]
                n = n + (t and t[id] or 0)
            end
            if n > 0 then
                list[#list + 1] = { key = key, c = c, n = n }
                total = total + n
            end
        end
    end
    -- Guild banks too (`guild` = its record; `key` = whose Guild bank view shows it).
    for _, gkey in ipairs(ns.GuildBankKeys()) do
        local rec = ns.db.guildBanks[gkey]
        local counted, who = GuildCounted(rec)
        local n = counted and ns.GuildBankItems(rec)[id] or 0
        if n > 0 then
            list[#list + 1] = { key = who, guild = rec, n = n }
            total = total + n
        end
    end
    sort(list, ByCount)
    return list, total
end

-- Who can make it, and with which profession (the one whose entry is the recipe's).
local function Crafters(id)
    local list = {}
    for key, c in pairs(ns.db.chars) do
        local crafts = Counted(key, c) and c.crafts
        if crafts then
            for prof, items in pairs(crafts) do
                if items[id] and ns.CraftProf(crafts, prof, id) == prof then
                    list[#list + 1] = { key = key, c = c, prof = prof }
                    break
                end
            end
        end
    end
    sort(list, YouFirst)
    return list
end

---------------------------------------------------------------------------
-- Matching
---------------------------------------------------------------------------
-- How well a name matches: 0 the whole name, 1 its start, 2 the start of a later word,
-- 3 anywhere, 4 every word typed somewhere in it; nil not at all.
local function Rank(low, text, words)
    if low == text then return 0 end
    local s = low:find(text, 1, true)
    if s == 1 then return 1 end
    if s then return low:sub(s - 1, s - 1):find("[%s%-%(:']") and 2 or 3 end
    if #words < 2 then return nil end
    for i = 1, #words do
        if not low:find(words[i], 1, true) then return nil end
    end
    return 4
end
ns.NameRank = Rank -- also the Hidden items window's search (HiddenItems.lua)

local function Better(a, b)
    if a.rank ~= b.rank then return a.rank < b.rank end
    if a.total ~= b.total then return a.total > b.total end
    return a.low < b.low
end

-- "@owned linen", "@craft sword": a word after @ narrows it to what the characters searched
-- have, or what they can make (an @mine for the one you're on was dropped, 2026-10-16: the
-- character menu does that). Any start of the word will do; the same words in every
-- language, as the hint says.
local FILTERS = { "owned", "craft" }
local filter -- the one in use, for the rows

local function Filter(word)
    if word == "" then return nil end
    for _, f in ipairs(FILTERS) do
        if f:find(word, 1, true) == 1 then return f end
    end
end

function ns.SearchMatches(text)
    wipe(matches)
    matched = {}
    selected, offset, hoverId = 0, 0, nil
    matchVer = matchVer + 1
    text = (text or ""):lower():match("^%s*(.-)%s*$")
    filter = nil
    local word, rest = text:match("^@(%S*)%s*(.*)$")
    if word then
        filter = Filter(word)
        text = rest
    end
    if text == "" or not pool then return matches end
    local words = {}
    for w in text:gmatch("%S+") do words[#words + 1] = w end
    for _, e in ipairs(pool) do
        local rank = Rank(e.low, text, words)
        if rank then
            e.rank = rank
            e.holders, e.total = Holders(e.id)
            e.crafters = Crafters(e.id)
            e.count = e.total
            -- Only what the ticked characters have or can make.
            if (e.total > 0 or #e.crafters > 0) and (filter ~= "owned" or e.total > 0)
                and (filter ~= "craft" or #e.crafters > 0) then
                matches[#matches + 1] = e
                matched[e.id] = true
            end
        end
    end
    sort(matches, Better)
    for i = #matches, MAX_MATCHES + 1, -1 do matches[i] = nil end
    return matches
end

-- The row's second line: who has how many, then who can make it. The total sits apart,
-- at the end of the name's line (owner, 2026-10-16: "1 Sabine 1" read as two numbers
-- around her name).
function ns.SearchDetail(e)
    local parts = {}
    local crafting -- with @craft, who can make it comes first, so it's never cut off
    if #e.crafters > 0 then
        local who = {}
        for i, cr in ipairs(e.crafters) do
            if i > SHOWN_HOLDERS then
                who[#who + 1] = L["+%d more"]:format(#e.crafters - SHOWN_HOLDERS)
                break
            end
            who[i] = ns.ListShortName(cr.key, cr.c) .. GREY .. " (" .. cr.prof .. ")|r"
        end
        crafting = GREY .. L["can craft:"] .. "|r " .. table.concat(who, ", ")
    end
    if crafting and filter == "craft" then parts[1] = crafting end
    if e.total > 0 then
        local who = {}
        for i = 1, min(#e.holders, SHOWN_HOLDERS) do
            local h = e.holders[i]
            who[i] = (h.guild and ns.GuildBankLabel(h.guild) or ns.ListShortName(h.key, h.c)) .. " " .. h.n
        end
        if #e.holders > SHOWN_HOLDERS then who[#who + 1] = L["+%d more"]:format(#e.holders - SHOWN_HOLDERS) end
        parts[#parts + 1] = table.concat(who, ", ")
    else
        parts[#parts + 1] = GREY .. L["none owned"] .. "|r"
    end
    if crafting and filter ~= "craft" then parts[#parts + 1] = crafting end
    return table.concat(parts, GREY .. SEP .. "|r")
end

---------------------------------------------------------------------------
-- Picking one
---------------------------------------------------------------------------
local function Link(e)
    local _, link = C_Item.GetItemInfo(e.id)
    if type(link) ~= "string" or issecretvalue(link) then return end
    -- Into the chat box being typed in; if none is open, open one with it.
    if not (ChatEdit_InsertLink and ChatEdit_InsertLink(link)) and ChatFrame_OpenChat then ChatFrame_OpenChat(link) end
end

-- Enter or a click: the bags, bank or mail of whoever has it (you first, else the most),
-- with it lit up; worn, their gear. Only Shift links it in chat: an item nobody has (one
-- they can craft) was linked by a plain click until the owner found that confusing
-- (2026-11-18); with the bags window open it's lit there as "not here", else nothing.
-- The search stays open beside the bags window (owner, 2026-10-16), so the next one is a
-- click away; what's lit now is what closing it goes back to.
local function Kept()
    savedLit, savedView, savedSet, savedText = ns.BagsState()
    previewed, previewedVer = savedLit, savedSet and matchVer or nil
    box:SetFocus()
end

-- The row Enter acts on: the one picked; with none, the first, unless the bags window is
-- open (then every match is lit there, and Enter keeps them lit).
local function Target()
    if selected > 0 then return selected end
    return ns.BagsShownKey() and 0 or (#matches > 0 and 1 or 0)
end

local function SearchedText()
    return ((box and box:GetText()) or ""):match("^%s*(.-)%s*$")
end

local function Open(key, view, id)
    local opening = not ns.BagsShownKey()
    ns.ShowBags(key, view, id)
    if opening then Dock() end
    Kept()
end

local function Num(x) return type(x) == "number" and not issecretvalue(x) and x end

-- Their gear: the panel opens on the far side of the search from the bags window, and the
-- search stays open (owner, 2026-10-16).
local function Gear(key)
    local side = "RIGHT"
    local bags = ns.BagsWindow()
    if docked and bags and bags:IsShown() then
        local left, bagsLeft = Num(frame:GetLeft()), Num(bags:GetLeft())
        if left and bagsLeft and left < bagsLeft then side = "LEFT" end
    end
    ns.ShowGear(key, frame, side)
    box:SetFocus()
end

local function Pick(e, link)
    if not e then return end
    if link then return Link(e) end
    -- The bags window open on someone who has it: lit up there, where you're looking.
    if ns.BagsShownKey() and ns.BagsPreview(e.id) then return Kept() end
    -- You first, then the character with most, then a guild bank.
    local h
    for _, x in ipairs(e.holders) do
        if not x.guild and (x.key == ns.charKey or not h) then h = x end
        if h and h.key == ns.charKey then break end
    end
    h = h or e.holders[1]
    if not (h and h.key) then
        if ns.BagsShownKey() then Kept() end
        return
    end
    if h.guild then return Open(h.key, "guild", e.id) end
    local c = h.c
    if c.bags and c.bags[e.id] then
        Open(h.key, "bags", e.id)
    elseif c.bank and c.bank[e.id] then
        Open(h.key, "bank", e.id)
    elseif c.equip and c.equip[e.id] then
        Gear(h.key)
    else
        Open(h.key, "mail", e.id)
    end
end

---------------------------------------------------------------------------
-- The window
---------------------------------------------------------------------------

-- The item's own tooltip, with everything Alts Forever adds to it: who has it where,
-- Can craft, upgrades.
local function RowTip(row)
    if not row.entry then return end
    GameTooltip:SetOwner(row, "ANCHOR_RIGHT")
    GameTooltip:SetItemByID(row.entry.id)
    GameTooltip:Show()
end

-- The mouse on a row shows its tooltip and its item alone in the bags window; only a click
-- (or the arrow keys) picks it.
local function RowEnter(row)
    hoverId = row.entry and row.entry.id
    Render()
    RowTip(row)
end

local function RowLeave()
    GameTooltip:Hide()
    if hoverId == nil then return end
    hoverId = nil
    Render()
end

-- A tooltip open on one of the rows follows the selection when the keys move it.
local function FollowTip()
    local owner = GameTooltip:IsShown() and GameTooltip:GetOwner()
    if not (owner and owner.index and rows[owner.index] == owner) then return end
    local row = rows[selected - offset]
    if row and row.entry then RowTip(row) else GameTooltip:Hide() end
end

-- Right-click: every character who has it and where, to open exactly that one.
local function HolderMenu(row)
    local e = row.entry
    if not (e and MenuUtil and MenuUtil.CreateContextMenu) then return end
    local id, name = e.id, names[e.id] or ""
    local index = offset + row.index
    -- Choosing where to look picks this result, as a click would (only once chosen: a menu
    -- closed without a choice changes nothing; peer review, 2026-11-18).
    local function Chosen(fn)
        return function()
            if matches[index] == e then selected = index end
            hoverId = nil
            fn()
            Render()
        end
    end
    ns.OpenMenu(row, function(_, root)
        root:CreateTitle(name)
        for _, h in ipairs(e.holders) do
            local key, c = h.key, h.c
            if h.guild then
                local b = root:CreateButton(L["%s: %d in the guild bank"]:format(ns.GuildBankLabel(h.guild), h.n),
                    Chosen(function() Open(key, "guild", id) end))
                if not key then b:SetEnabled(false) end
            else
                local who = ns.ListName(key, c)
                local inBags, inBank = c.bags and c.bags[id] or 0, c.bank and c.bank[id] or 0
                local inMail, worn = c.mail and c.mail[id] or 0, c.equip and c.equip[id] or 0
                if inBags > 0 then
                    root:CreateButton(L["%s: %d in bags"]:format(who, inBags), Chosen(function() Open(key, "bags", id) end))
                end
                if inBank > 0 then
                    root:CreateButton(L["%s: %d in the bank"]:format(who, inBank), Chosen(function() Open(key, "bank", id) end))
                end
                if worn > 0 then
                    root:CreateButton(L["%s: wearing it"]:format(who), Chosen(function() Gear(key) end))
                end
                if inMail > 0 then
                    root:CreateButton(L["%s: %d in the mail"]:format(who, inMail), Chosen(function() Open(key, "mail", id) end))
                end
            end
        end
        root:CreateButton(L["Link in chat"], function() Link(e) end)
    end)
end

local function RowClick(row, button)
    if button == "RightButton" then return HolderMenu(row) end
    local link = IsModifiedClick and IsModifiedClick()
    -- Shift-click links it in chat and nothing else: what's picked and lit stays as it was
    -- (owner, 2026-11-18).
    if link then return Pick(row.entry, true) end
    if not row.entry then return end
    local index = offset + row.index
    -- The picked one clicked again: unpicked, every match lit again (the mouse is still on
    -- it, but showing it alone would look as if the click did nothing).
    if selected == index then
        selected, hoverId = 0, nil
        Render()
        return box:SetFocus()
    end
    -- Picked: its place in the list, not on screen (the list may have scrolled with the
    -- arrow keys; the owner saw the wrong one selected).
    selected = index
    Pick(row.entry)
    Render()
end

local function Row(i)
    local row = CreateFrame("Button", nil, frame)
    row:SetHeight(ROW)
    row:SetPoint("TOPLEFT", frame, "TOPLEFT", 12, -64 - (i - 1) * ROW)
    row:SetPoint("RIGHT", frame, "RIGHT", -30, 0)
    row.lit = row:CreateTexture(nil, "BACKGROUND")
    row.lit:SetAllPoints()
    row.lit:SetColorTexture(1, 1, 1, 0.1)
    local hl = row:CreateTexture(nil, "HIGHLIGHT")
    hl:SetAllPoints()
    hl:SetColorTexture(1, 1, 1, 0.05)
    row.icon = row:CreateTexture(nil, "ARTWORK")
    row.icon:SetSize(28, 28)
    row.icon:SetPoint("LEFT", 4, 0)
    row.icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
    row.name = row:CreateFontString(nil, "OVERLAY", "GameFontNormal")
    -- How many in all, at the right of the name's line.
    row.total = row:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
    row.total:SetPoint("TOPRIGHT", row, "TOPRIGHT", -6, -3)
    row.total:SetJustifyH("RIGHT")
    ns.SkinText(row.total)
    row.name:SetPoint("TOPLEFT", row.icon, "TOPRIGHT", 8, -1)
    row.name:SetPoint("RIGHT", row.total, "LEFT", -8, 0)
    row.name:SetJustifyH("LEFT")
    row.name:SetWordWrap(false)
    row.detail = row:CreateFontString(nil, "OVERLAY", ns.Font("GameFontHighlightSmall"))
    row.detail:SetPoint("BOTTOMLEFT", row.icon, "BOTTOMRIGHT", 8, 1)
    row.detail:SetPoint("RIGHT", row, "RIGHT", -4, 0)
    row.detail:SetJustifyH("LEFT")
    row.detail:SetWordWrap(false)
    ns.SkinText(row.name)
    ns.SkinText(row.detail)
    row.index = i
    row:RegisterForClicks("LeftButtonUp", "RightButtonUp")
    row:SetScript("OnEnter", RowEnter)
    row:SetScript("OnLeave", RowLeave)
    row:SetScript("OnClick", RowClick)
    rows[i] = row
    return row
end

local function QualityColor(id)
    local q = C_Item.GetItemQualityByID and C_Item.GetItemQualityByID(id)
    local c = q and ITEM_QUALITY_COLORS and ITEM_QUALITY_COLORS[q]
    return c and c.r or 1, c and c.g or 1, c and c.b or 1
end

Render = function()
    local n = #matches
    selected = max(0, min(selected, n))
    if selected > 0 and selected <= offset then offset = selected - 1 end
    if selected > offset + ROWS then offset = selected - ROWS end
    offset = max(0, min(offset, n - ROWS))
    local target = Target()
    for i = 1, ROWS do
        local row, e = rows[i], matches[offset + i]
        row.entry = e
        if e then
            row.icon:SetTexture(C_Item.GetItemIconByID(e.id) or 134400)
            row.name:SetText(names[e.id] or "")
            row.name:SetTextColor(QualityColor(e.id))
            row.total:SetText(e.count > 0 and e.count or "")
            row.detail:SetText(ns.SearchDetail(e))
            row.lit:SetShown(offset + i == target)
            row:Show()
        else
            row:Hide()
        end
    end
    frame.up:SetEnabled(offset > 0)
    frame.down:SetEnabled(offset + ROWS < n)
    local text = box:GetText() or ""
    local typed = text:match("^%s*@?%S*%s*(.-)%s*$")
    local empty = text:match("^%s*$") or (text:match("^%s*@") and typed == "")
    frame.hint:SetShown(empty and true or false)
    if empty then
        frame.status:SetText("")
    elseif n == 0 then
        frame.status:SetText(GREY .. L["Nothing matching '%s'."]:format(text) .. "|r")
    elseif ns.BagsShownKey() and selected == 0 then
        frame.status:SetText(GREY .. L["Point at one to see it, click to keep it · Escape: close and show every slot"] .. "|r")
    elseif ns.BagsShownKey() then
        frame.status:SetText(GREY .. L["Enter: keep it lit · Escape: close and show every slot"] .. "|r")
    else
        frame.status:SetText(GREY .. L["Enter: open their bags · Right-click: choose whose · Shift+Enter: link in chat"] .. "|r")
    end
    -- In the open bags window, in place: the picked item ("not here" if the character it
    -- shows hasn't got it); with none picked, every match; with nothing found, the bags as
    -- they were.
    if ns.BagsShownKey() and frame:IsShown() then
        local e = selected > 0 and matches[selected]
        local id = hoverId or (e and e.id)
        if id then
            if id ~= previewed or previewedVer then
                previewed, previewedVer = id, nil
                ns.BagsPreview(id)
            end
        elseif n > 0 and not empty then
            if previewedVer ~= matchVer then
                previewed, previewedVer = nil, matchVer
                ns.BagsPreviewAll(matched, SearchedText())
            end
        elseif previewed ~= nil or previewedVer ~= nil then
            previewed, previewedVer = nil, nil
            ns.BagsRestore(savedLit, savedView, savedSet, savedText)
        end
    end
end

Update = function()
    ns.SearchMatches(box:GetText())
    Render()
end

local function Move(by)
    if #matches == 0 then return end
    -- The keys take over from the mouse: the bags window follows them, not the row it's on
    -- (peer review, 2026-11-18).
    hoverId = nil
    -- From the row Enter would act on: with none (every match lit), Down starts at the top.
    local from = Target()
    if from == 0 then
        selected = by > 0 and 1 or #matches
    else
        selected = (from - 1 + by) % #matches + 1
    end
    Render()
    FollowTip()
end

local function Scroll(by)
    offset = max(0, min(offset + by, #matches - ROWS))
    if selected > 0 then selected = max(offset + 1, min(selected, offset + ROWS)) end
    -- Scrolled under the mouse (the wheel): the row it's on now shows another item, so its
    -- tooltip and the bags window follow.
    local owner = GameTooltip:IsShown() and GameTooltip:GetOwner()
    local under = owner and owner.index and rows[owner.index] == owner and matches[offset + owner.index]
    if under then hoverId = under.id end
    Render()
    if under then RowTip(owner) end
end

local function CreateWindow()
    local f = ns.NewWindow("AltsForeverSearchFrame")
    frame = f
    f:SetSize(WIDTH, 64 + ROWS * ROW + 34)
    f:SetPoint("CENTER", UIParent, "CENTER", 0, 120)
    f:SetFrameStrata("DIALOG")
    f:SetToplevel(true)
    f:SetMovable(true)
    f:EnableMouse(true)
    f:RegisterForDrag("LeftButton")
    f:SetScript("OnDragStart", f.StartMoving)
    -- It moves beside the bags window whenever that opens, so nothing is placed against it.
    ns.NeverDockTo(f)
    ns.TrackWindow(f, "search", true, function(self)
        -- Beside the overview if it's open, else where it always opened.
        if ns.OverviewShown() then return ns.DockToOverview(self) end
        self:ClearAllPoints()
        self:SetPoint("CENTER", UIParent, "CENTER", 0, 120)
    end)
    f:SetClampedToScreen(true)
    f.title = f.TitleText or f:CreateFontString(nil, "OVERLAY", "GameFontNormal")
    if not f.TitleText then f.title:SetPoint("TOP", 0, -6) end
    f.title:SetText(L["Search your characters"])

    local okBox, b = pcall(CreateFrame, "EditBox", "AltsForeverSearchBox", f, "InputBoxTemplate")
    if not okBox then b = CreateFrame("EditBox", "AltsForeverSearchBox", f) end
    box = b
    b:SetHeight(24)
    b:SetPoint("TOPLEFT", f, "TOPLEFT", 20, -32)
    b:SetPoint("TOPRIGHT", f, "TOPRIGHT", -156, -32)
    b:SetAutoFocus(false)
    b:SetFontObject("GameFontHighlight")
    b:SetScript("OnTextChanged", Update)
    b:SetScript("OnEscapePressed", function() f:Hide() end)
    b:SetScript("OnEnterPressed", function()
        local link = IsShiftKeyDown and IsShiftKeyDown()
        local i = Target()
        if i > 0 then return Pick(matches[i], link) end
        -- Only one found: picking it is the same, and a worn one opens their gear.
        if link or #matches == 1 then return Pick(matches[1], link) end
        -- Nothing picked, every match lit in the bags window: keep them lit.
        if #matches > 0 then Kept() end
    end)
    b:SetScript("OnArrowPressed", function(_, key)
        if key == "UP" then Move(-1) elseif key == "DOWN" then Move(1) end
    end)
    b:SetScript("OnTabPressed", function() Move(IsShiftKeyDown and IsShiftKeyDown() and -1 or 1) end)
    ns.SkinEditBox(b)

    -- Whose items: all your characters, or the ones ticked.
    local chars = CreateFrame("Button", nil, f, "UIPanelButtonTemplate")
    chars:SetSize(132, 22)
    chars:SetPoint("TOPRIGHT", f, "TOPRIGHT", -16, -33)
    chars:SetScript("OnClick", function(self) PickCharacters(self) end)
    chars:SetScript("OnEnter", function(self)
        GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
        GameTooltip:AddLine(L["Whose items to search: all your characters, or the ones you tick."], 1, 1, 1, true)
        GameTooltip:Show()
    end)
    chars:SetScript("OnLeave", function() GameTooltip:Hide() end)
    ns.SkinButton(chars)
    f.chars = chars

    for i = 1, ROWS do Row(i) end
    -- Paging arrows (a controller can't turn the mouse wheel), and the wheel.
    f.up = ns.PageButton(f, true, function() Scroll(-ROWS) end)
    f.up:SetPoint("TOPRIGHT", f, "TOPRIGHT", -8, -66)
    f.down = ns.PageButton(f, false, function() Scroll(ROWS) end)
    f.down:SetPoint("TOPRIGHT", f, "TOPRIGHT", -8, -64 - ROWS * ROW + 20)
    f:EnableMouseWheel(true)
    f:SetScript("OnMouseWheel", function(_, delta) Scroll(-delta) end)

    -- Before anything's typed: what it searches, and the two words that narrow it.
    local function Word(word, what) return "|cffffd100" .. word .. "|r  " .. what end
    f.hint = f:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
    f.hint:SetPoint("TOPLEFT", f, "TOPLEFT", 24, -76)
    f.hint:SetPoint("RIGHT", f, "RIGHT", -36, 0)
    f.hint:SetJustifyH("LEFT")
    f.hint:SetSpacing(4)
    f.hint:SetText(L["Type part of an item's name to find everything your characters have or can craft."] .. "\n\n"
        .. L["Start with one of these to narrow it:"] .. "\n"
        .. Word("@owned", L["any of your characters has it"]) .. "\n"
        .. Word("@craft", L["one of your characters can make it"]) .. "\n\n"
        .. GREY .. L["For example: %s"]:format("@craft linen") .. "|r")
    ns.SkinText(f.hint)

    f.status = f:CreateFontString(nil, "OVERLAY", ns.Font("GameFontHighlightSmall"))
    f.status:SetPoint("BOTTOMLEFT", f, "BOTTOMLEFT", 16, 12)
    f.status:SetPoint("BOTTOMRIGHT", f, "BOTTOMRIGHT", -16, 12)
    f.status:SetJustifyH("LEFT")
    ns.SkinText(f.status)

    ns.SkinWindow(f)
    f:SetScript("OnShow", function(self)
        self:Raise()
        opened = opened + 1
        if Build() then RetryNames() end
        Update()
        -- A frame later: focused at once, the key that opened it (a binding) would be typed in.
        -- The last search is selected, so typing replaces it.
        local function Focus()
            box:SetFocus()
            box:HighlightText()
        end
        if C_Timer and C_Timer.After then
            C_Timer.After(0, function() if frame:IsShown() then Focus() end end)
        else
            Focus()
        end
    end)
    f:SetScript("OnHide", function()
        lastText = box:GetText() or ""
        -- Closing the search ends it in the bags window too: nothing lit, every slot back
        -- (owner, 2026-10-16), on the bags or bank of the last pick (not one only hovered).
        if ns.BagsLighting() then ns.BagsRestore(nil, savedView) end
        previewed, previewedVer, hoverId = nil, nil, nil
        ns.BagsHold(false)
        box:ClearFocus()
        pool, names = nil, nil
        wipe(matches)
        for i = 1, ROWS do rows[i].entry = nil end
        GameTooltip:Hide()
    end)
    -- Escape closes it, like Blizzard's own windows.
    ns.EscapeCloses(f)
    f:Hide()
    ns.GamepadWindow(f)
    ns.ScaleWindow(f)
end

-- The title and the menu button say whose items: one character, several, or all.
ApplyScope = function()
    local n, one = 0, nil
    for key in pairs(only or {}) do
        if ns.db.chars[key] then
            n, one = n + 1, key
        else
            only[key] = nil
        end
    end
    if n == 0 then only = nil end
    if n == 1 then
        local c = ns.db.chars[one]
        frame.title:SetText(L["Search %s"]:format(ns.ColoredName(one, c)))
        frame.chars:SetText(ns.ColoredName(one, c))
    else
        frame.title:SetText(L["Search your characters"])
        frame.chars:SetText(n == 0 and L["All characters"] or L["%d characters"]:format(n))
    end
end

local function Changed()
    ApplyScope()
    Update()
end

-- The menu: All characters, then a tick box per character (in the overview's order, headed
-- by ruleset and faction as there). Ticking one while all are searched starts with just them.
PickCharacters = function(owner)
    ns.OpenMenu(owner, function(_, root)
        root:CreateCheckbox(L["All characters"], function() return only == nil end, function()
            only = nil
            Changed()
        end)
        root:CreateDivider()
        local chars = ns.db.chars
        local byRealm, byFaction = ns.GroupParts()
        local group
        for _, key in ipairs(ns.OverviewOrder()) do
            local c = chars[key]
            if c and not ns.Hidden(c) then
                if ns.overviewSplit and ns.GroupKey(c, byRealm, byFaction) ~= group then
                    if group then root:CreateDivider() end
                    group = ns.GroupKey(c, byRealm, byFaction)
                    root:CreateTitle(ns.GroupLabel(c, byRealm, byFaction))
                end
                root:CreateCheckbox(ns.ListName(key, c), function() return only ~= nil and only[key] == true end,
                    function()
                        only = only or {}
                        only[key] = not only[key] or nil
                        if next(only) == nil then only = nil end
                        Changed()
                    end)
            end
        end
    end)
end

-- Where the player left it, if they put it somewhere: it never moves from there by itself
-- (owner, 2026-11-12: a search placed at the side jumped beside the bags window on picking
-- a result). Otherwise beside the bags window when that's open (right of it if there's
-- room, else left), so neither covers the other, else its default (ns.PlaceWindow).
-- `opening`: the search is being opened, so it's placed even if it wasn't beside the bags.
Dock = function(opening)
    local bags = ns.BagsWindow()
    local open = bags and bags:IsShown()
    -- The bags window keeps a steady height while the search is open with it, wherever
    -- the search is.
    if open then ns.BagsHold(true) end
    if ns.WindowPlaced(frame) then
        if opening then ns.PlaceWindow(frame) end
        docked = false
    elseif open then
        frame:ClearAllPoints()
        local right = bags:GetRight()
        if type(right) == "number" and not issecretvalue(right)
            and right + 4 + WIDTH > UIParent:GetWidth() / ns.WindowScale() then
            frame:SetPoint("TOPRIGHT", bags, "TOPLEFT", -4, 0)
        else
            frame:SetPoint("TOPLEFT", bags, "TOPRIGHT", 4, 0)
        end
        docked = true
    elseif docked or opening then
        ns.PlaceWindow(frame)
        docked = false
    end
end

-- Opens the search (with some text to start from; else the last search), or closes it if
-- open and none is given.
function ns.ToggleSearch(text)
    if not frame then CreateWindow() end
    text = text and text:match("^%s*(.-)%s*$") or ""
    if frame:IsShown() and text == "" then return frame:Hide() end
    if not frame:IsShown() then
        -- The bags window open: the character it shows; otherwise all of them.
        local shown = ns.BagsShownKey()
        only = shown and { [shown] = true } or nil
        savedLit, savedView, savedSet, savedText = ns.BagsState()
        previewed, previewedVer = savedLit, nil
        ApplyScope()
        Dock(true)
        if text == "" then text = lastText end
    end
    box:SetText(text)
    if frame:IsShown() then Update() else frame:Show() end
end

function ns.SearchWindow() return frame end

-- The bags window's "Showing" line was clicked: every slot shown there, so nothing is picked
-- here either, and nothing lit again until the player hovers, picks or types.
function ns.SearchUnpick()
    if not (frame and frame:IsShown()) then return end
    selected, hoverId = 0, nil
    previewed, previewedVer = nil, matchVer
    savedLit, savedSet, savedText = nil, nil, nil
    Render()
end
