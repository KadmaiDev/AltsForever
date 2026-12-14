-- Alts Forever crates: Waylaid Crates (Merchant's Favor) list the bundles that fill them
-- in their own tooltip, one "- 20 Soul Dust" per line under the Use: line (checked in
-- game 2026-10-12, item 248689: all in one tooltip line, separated by line breaks). Under
-- them, a grid: one column per material (headed by its icon, in the crate's order),
-- the amount needed, a row per character who has any, and the total, in green when your
-- characters have enough between them. Only characters you can mail are counted.
--
-- The 30 crates the game has are listed below by item ID, with their materials' item IDs,
-- so they work in every language (a French player saw every material as "?" with 0: the
-- crate's text names them differently from the items). The amounts in the crate's own
-- text are the check: if they aren't the same amounts as the list's (in any order: the
-- list's order is from guides, not the game), the game has changed the crate and its text
-- is read instead. A crate not listed is read from its text alone.
--
-- Reading the text, only item IDs are stored, so the materials are matched by name: the
-- names of items your characters own are looked up when a crate is first hovered and kept
-- (lower-case name -> item ID), and only items not looked up yet are checked after that. A
-- material nobody owns doesn't need an ID: its total is 0.
local _, ns = ...
if ns.disabled then return end -- another copy of Alts Forever is running (Core.lua)
local L = ns.L

local pairs, ipairs, type, wipe, tonumber, sort, pcall = pairs, ipairs, type, wipe, tonumber, table.sort, pcall
local issecretvalue = issecretvalue or function() return false end
local GetItemNameByID = C_Item.GetItemNameByID

local LOCS = { "bags", "bank", "mail", "equip" }
local USE = ITEM_SPELL_TRIGGER_ONUSE or "Use:"
local MAX_ROWS = 10 -- characters; more are counted in the totals and a "+n more" row
local GREY, DIM, ENOUGH = "|cffe0e0e0", "|cff9d9d9d", "|cff20ff20"
local NO_LABELS = {}
-- Header icons at 16 px (text-sized ones were too small to tell materials apart), cropped.
local CROP = ":16:16:0:0:64:64:5:59:5:59|t"
-- A material none of your characters has ever had has no known item ID, so no icon.
local UNKNOWN_ICON = "Interface\\Icons\\INV_Misc_QuestionMark"

---------------------------------------------------------------------------
-- The crates: item ID -> material item ID, amount, ... in one flat list each. From the
-- Merchant's Favor guides as gathered for Waysplained (November 2026), the same as
-- WaylaidCost's list; Journeyman Curiosities' order and amounts seen in game.
---------------------------------------------------------------------------
local CRATES = {
    [248684] = { 2589, 40, 2318, 20 }, -- Apprentice Textiles
    [248683] = { 2770, 20, 2771, 20 }, -- Apprentice Ore
    [248682] = { 2447, 20, 765, 20, 2449, 10, 785, 10, 2450, 10 }, -- Apprentice Herbs
    [248685] = { 10940, 20, 10939, 4, 10978, 6, 11084, 2 }, -- Apprentice Curiosities
    [248702] = { 4231, 2, 2996, 20 }, -- Apprentice Fabrics
    [248703] = { 2840, 20, 3576, 20, 2841, 10 }, -- Apprentice Ingots
    [248704] = { 4359, 16, 4361, 16, 4363, 4 }, -- Apprentice Parts
    [248688] = { 2592, 20, 4306, 40, 2319, 20 }, -- Journeyman Textiles
    [248687] = { 2775, 10, 2772, 20 }, -- Journeyman Ore
    [248686] = { 3820, 10, 2453, 10, 3355, 10, 3369, 10, 3356, 10 }, -- Journeyman Herbs
    [248689] = { 11083, 20, 11082, 4, 11138, 6, 11139, 2 }, -- Journeyman Curiosities
    [248705] = { 2997, 6, 4305, 10, 4233, 2 }, -- Journeyman Fabrics
    [248706] = { 2842, 10, 3575, 20 }, -- Journeyman Ingots
    [248707] = { 4371, 8, 4375, 7, 4382, 4, 10558, 45 }, -- Journeyman Parts
    [248693] = { 4338, 40, 4234, 20 }, -- Expert Textiles
    [248692] = { 2776, 10, 3858, 20 }, -- Expert Ore
    [248690] = { 3357, 20, 3818, 10, 3821, 10, 3358, 10 }, -- Earthly Expert Herbs
    [248691] = { 3819, 10, 4625, 10, 8831, 20, 8836, 10 }, -- Flowering Expert Herbs
    [248694] = { 11137, 20, 11135, 4, 11177, 6, 11178, 2 }, -- Expert Curiosities
    [248708] = { 4339, 8, 4236, 2 }, -- Expert Fabrics
    [248709] = { 3860, 20, 3859, 15, 3577, 10 }, -- Expert Ingots
    [248710] = { 4387, 8, 10559, 5, 10560, 12, 10561, 5 }, -- Expert Parts
    [248698] = { 14047, 40, 4304, 20, 8170, 20 }, -- Artisan Textiles
    [248697] = { 7911, 10, 10620, 20, 11370, 20 }, -- Artisan Ore
    [248695] = { 13464, 10, 8838, 20, 8839, 10, 8845, 10, 8846, 10 }, -- Earthly Artisan Herbs
    [248696] = { 13463, 20, 13465, 20, 13466, 20, 13467, 20 }, -- Flowering Artisan Herbs
    [248699] = { 11176, 20, 11175, 4, 14343, 6, 14344, 2 }, -- Artisan Curiosities
    [248711] = { 14048, 8, 8172, 2 }, -- Artisan Fabrics
    [248712] = { 11371, 2, 6037, 10, 12359, 20 }, -- Artisan Ingots
    [248713] = { 15994, 5, 18631, 5, 16000, 2 }, -- Artisan Parts
}
ns.CRATES = CRATES -- tests

---------------------------------------------------------------------------
-- The crate's bundles, parsed once per item: { { qty, name, lname, id } ... } or false.
---------------------------------------------------------------------------
local parsed, parsedCount = {}, 0
-- A listed crate's bundles as made from CRATES, kept so every hover gets the same ones.
local listed = {}

local function Listed(id)
    local p = listed[id]
    if p then return p end
    local list = CRATES[id]
    p = {}
    for i = 1, #list, 2 do p[#p + 1] = { id = list[i], qty = list[i + 1] } end
    listed[id] = p
    return p
end

-- Whether two bundle lists ask for the same amounts, in any order.
local counts = {}
local function SameAmounts(a, b)
    if #a ~= #b then return false end
    wipe(counts)
    for i = 1, #a do counts[a[i].qty] = (counts[a[i].qty] or 0) + 1 end
    for i = 1, #b do
        local n = counts[b[i].qty]
        if not n or n == 0 then return false end
        counts[b[i].qty] = n - 1
    end
    return true
end

local function LineText(tt, data, i)
    local line = data and data.lines and data.lines[i]
    local text
    if line then
        text = line.leftText
    elseif not (data and data.lines) then
        local fs = tt.GetName and tt:GetName() and _G[tt:GetName() .. "TextLeft" .. i]
        text = fs and fs:GetText()
    end
    if type(text) ~= "string" or issecretvalue(text) then return nil end
    return (text:gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", ""))
end

-- Whether a tooltip without a bundle list is the whole story. An item the game hasn't
-- loaded (often the case in the auction house) first shows a partial tooltip, and its
-- Use: line can come a moment later; remembering "no list" then would hide the crate's
-- lines for the session.
local function Complete(id, sawUse)
    if C_Item.IsItemDataCachedByID and not C_Item.IsItemDataCachedByID(id) then return false end
    if sawUse then return true end
    return not (C_Item.GetItemSpell and C_Item.GetItemSpell(id))
end

-- Other languages' clients write the list with other characters: French puts a no-break
-- space before a colon (and may between a number and its word), and a typeset apostrophe,
-- dash or bullet may stand in for the plain one. Read them all as the plain ones.
local function Plain(s)
    return (s:gsub("\194\160", " "):gsub("\226\128\175", " "):gsub("\226\128[\147\148\162]", "-")
        :gsub("\226\128\153", "'"):gsub("\195\151", "x"))
end
local USE_PLAIN = Plain(USE)

-- A name as compared: plain characters, lower case (accented capitals too, which lower()
-- leaves alone), single spaces, trimmed. Item names and the crate's list go through it.
local function Upper(c) return "\195" .. string.char(c:byte() + 32) end
local function Key(s)
    s = Plain(s):lower():gsub("\195([\128-\150\152-\158])", Upper):gsub("\197\146", "\197\147"):gsub("%s+", " ")
    return (s:match("^ ?(.-) ?$"))
end
ns.CrateKey = Key -- tests

-- One bundle line: "- 20 Soul Dust", "- 20 x Soul Dust", "- 20x Soul Dust", and the
-- quantity after the name: "- Soul Dust x20", "- Soul Dust (20)", "- Soul Dust : 20".
local function Bundle(line)
    local rest = line:match("^%s*%-%s*(.-)%s*$")
    if not rest or rest == "" then return end
    local qty, name = rest:match("^(%d+)%s*[xX]?%s+(.+)$")
    if not qty then name, qty = rest:match("^(.-)%s*[xX]%s*(%d+)$") end
    if not qty then name, qty = rest:match("^(.-)%s*%((%d+)%)$") end
    if not qty then name, qty = rest:match("^(.-)%s*:%s*(%d+)$") end
    if not qty or not name or name == "" then return end
    return tonumber(qty), name
end
ns.CrateBundle = Bundle -- tests

local function Parse(tt, id, data)
    local p = parsed[id]
    if p ~= nil then return p end
    p = false
    local n = data and data.lines and #data.lines or (tt.NumLines and tt:NumLines()) or 0
    local inUse = false
    for i = 1, n do
        local text = LineText(tt, data, i)
        if text then
            text = Plain(text)
            if not inUse and text:find(USE_PLAIN, 1, true) == 1 then inUse = true end
            if inUse then
                local found = false
                for line in (text .. "\n"):gmatch("([^\n]*)\n") do
                    local qty, name = Bundle(line)
                    if qty then
                        p = p or {}
                        p[#p + 1] = { qty = qty, name = name, lname = Key(name) }
                        found = true
                    end
                end
                if p and not found then break end -- past the list
            end
        end
    end
    if CRATES[id] then
        -- The text's amounts differ: the game changed the crate, so its text is what counts.
        if p and not SameAmounts(p, Listed(id)) then
            -- kept as read
        elseif p or Complete(id, inUse) then
            p = Listed(id)
        else
            return Listed(id) -- the text isn't there yet: shown from the list, checked next time
        end
    elseif not p and not Complete(id, inUse) then
        return false -- read again next time
    end
    if parsedCount >= 200 then
        wipe(parsed)
        parsedCount = 0
    end
    parsed[id] = p
    parsedCount = parsedCount + 1
    return p
end

---------------------------------------------------------------------------
-- Names of the items your characters own: lower-case name -> item ID.
---------------------------------------------------------------------------
local index, indexed = {}, {}
local indexVer, pending
-- Names asked for (item ID -> true), and whether one of them has come since: the next hover
-- then looks them up again even after its tries are spent (AddCrateLines).
local asked, arrived, listening = {}, false, false

local function Arrived(id, success)
    -- A failed load (success false) brings no name: nothing to look up again.
    if issecretvalue(id) or issecretvalue(success) or success == false or not asked[id] then return end
    asked[id] = nil
    arrived = true
end

local function Index()
    if indexVer == ns.version and not pending then return end
    indexVer, pending = ns.version, false
    for _, c in pairs(ns.db.chars) do
        for i = 1, #LOCS do
            local t = c[LOCS[i]]
            if t then
                for id in pairs(t) do
                    if not indexed[id] then
                        local name = GetItemNameByID(id)
                        if not issecretvalue(name) and type(name) == "string" and name ~= "" then
                            indexed[id] = true
                            index[Key(name)] = id
                        else
                            -- Not loaded yet: asked for, and looked up again next hover.
                            pending = true
                            if C_Item.RequestLoadItemDataByID then
                                -- Upgrades.lua listens too, so ours stays registered once
                                -- added; it returns at once for items it didn't ask for.
                                if not listening then
                                    listening = true
                                    ns.On("GET_ITEM_INFO_RECEIVED", Arrived)
                                end
                                asked[id] = true
                                C_Item.RequestLoadItemDataByID(id)
                            end
                        end
                    end
                end
            end
        end
    end
end

-- Fills in the bundles' item IDs; true if one is still unknown.
local function Resolve(p)
    local missing = false
    for _, b in ipairs(p) do
        if not b.id then
            b.id = index[b.lname]
            if not b.id then missing = true end
        end
    end
    return missing
end

---------------------------------------------------------------------------
-- The grid: rows of { left, cell per material }, and each row's plain text (shown as it
-- is if the columns can't be measured). Rebuilt when the item, the counts (ns.version)
-- or a newly loaded name change; otherwise repeat hovers reuse it.
---------------------------------------------------------------------------
local rows, plain = {}, {}
local lastId, lastVer, lastMissing, lastP = nil, nil, false, nil
-- Rebuilds for the same item and counts while a material's name is missing: a name that
-- never loads would otherwise cost an index pass and a rebuild on every hover.
local tries, MAX_TRIES = 0, 5

local function ByCount(a, b)
    if a.you ~= b.you then return a.you end
    if a.sum ~= b.sum then return a.sum > b.sum end
    return a.key < b.key
end

local function Icon(id)
    local icon = id and C_Item.GetItemIconByID and C_Item.GetItemIconByID(id)
    if issecretvalue(icon) or not icon then icon = UNKNOWN_ICON end
    return "|T" .. icon .. CROP
end

local function Build(p)
    local chars, n = ns.db.chars, #p
    local header, need, totals = { L["Materials on your characters"] }, { DIM .. L["Needed"] .. "|r" }, { L["Total"] }
    local by, list = {}, {}
    for i, b in ipairs(p) do
        header[i + 1] = Icon(b.id)
        need[i + 1] = DIM .. b.qty .. "|r"
        local total = 0
        if b.id then
            for key, c in pairs(chars) do
                -- Only characters you can mail: another ruleset or faction can't help.
                local have = not ns.Elsewhere(c) and not ns.CharHidden(c) and ns.Describe(c, b.id) or 0
                if have > 0 then
                    local e = by[key]
                    if not e then
                        e = { key = key, c = c, sum = 0, you = key == ns.charKey }
                        by[key] = e
                        list[#list + 1] = e
                    end
                    e[i], e.sum = have, e.sum + have
                    total = total + have
                end
            end
        end
        totals[i + 1] = total == 0 and (DIM .. "0|r") or total >= b.qty and (ENOUGH .. total .. "|r") or tostring(total)
    end
    sort(list, ByCount)
    -- New tables: a tooltip still showing the previous grid keeps its own.
    rows, plain = { header, need }, {}
    for j = 1, math.min(#list, MAX_ROWS) do
        local e = list[j]
        local row = { ns.ShortName(e.key, e.c) }
        -- Green: this character has enough to fill it alone, no mail needed.
        for i = 1, n do
            local have = e[i]
            row[i + 1] = not have and (DIM .. "-|r") or ((have >= p[i].qty and ENOUGH or GREY) .. have .. "|r")
        end
        rows[#rows + 1] = row
    end
    if #list > MAX_ROWS then
        local row = { DIM .. L["+%d more"]:format(#list - MAX_ROWS) .. "|r" }
        for i = 1, n do row[i + 1] = "" end
        rows[#rows + 1] = row
    end
    rows[#rows + 1] = totals
    for r, row in ipairs(rows) do
        local text = ""
        for i = 2, #row do text = text .. (i > 2 and "  " or "") .. row[i] end
        plain[r] = text
    end
end

-- Where each tooltip's grid is, so it can be lined up again once the tooltip is shown in
-- its final font (UI addons such as EllesmereUI set theirs on show).
local shownFirst, shownRows, hooked, reshowing = {}, {}, {}, {}

local function OnShow(tt)
    local first = shownFirst[tt]
    if not first or reshowing[tt] or tt:IsForbidden() then return end
    if ns.AlignColumns(tt, first, shownRows[tt], NO_LABELS, nil, "crate") then
        reshowing[tt] = true
        pcall(tt.Show, tt)
        reshowing[tt] = nil
    end
end

local function OnCleared(tt) shownFirst[tt], shownRows[tt] = nil, nil end

function ns.AddCrateLines(tt, id, data)
    local p = Parse(tt, id, data)
    if not p then return end
    -- (a listed crate's bundles can change once its text is there to check them against)
    local fresh = id ~= lastId or ns.version ~= lastVer or p ~= lastP
    -- A name asked for has come: once more, even with the tries spent (it isn't one of them).
    if fresh or lastMissing and (arrived or tries < MAX_TRIES) then
        if fresh then tries = 0 elseif not arrived then tries = tries + 1 end
        arrived = false
        local missing = Resolve(p)
        if missing then
            Index()
            missing = Resolve(p)
        end
        lastId, lastVer, lastMissing, lastP = id, ns.version, missing and pending, p
        Build(p)
    end
    tt:AddLine(" ")
    local first = tt.NumLines and tt:NumLines() + 1
    for r, row in ipairs(rows) do
        if r == 1 then
            tt:AddDoubleLine(row[1], plain[r], 1, 0.82, 0, 1, 1, 1)
        else
            tt:AddDoubleLine(row[1], plain[r], 1, 1, 1, 1, 1, 1)
        end
    end
    if not first then return end
    if not hooked[tt] and tt.HookScript then
        hooked[tt] = true
        tt:HookScript("OnShow", OnShow)
        tt:HookScript("OnTooltipCleared", OnCleared)
    end
    shownFirst[tt], shownRows[tt] = first, rows
    ns.AlignColumns(tt, first, rows, NO_LABELS, nil, "crate")
end
