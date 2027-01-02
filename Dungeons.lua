-- Alts Forever dungeon quests: which quests of each dungeon your characters have finished, and
-- which they're on (two players' requests, 2026-12-29 and 2027-01-02: "HoT 4/5, RoL 4/4", "does
-- Y or Z still need quest chain X?"). The Dungeons window has dungeons down and characters
-- across; a dungeon opened shows its quests down.
-- Stored per character as c.quests = "finished;in the quest log;not for them;list version",
-- each a comma-separated list of quest IDs, only of the quests listed here (owner-approved);
-- nil = not read yet, shown as "?". The game answers only for the character you're playing,
-- but for everything they have ever finished.
local _, ns = ...
if ns.disabled then return end -- another copy of Alts Forever is running (Core.lua)
local L = ns.L

local ipairs, type, tonumber, wipe, select = ipairs, type, tonumber, wipe, select
local floor, ceil, max, min, huge = math.floor, math.ceil, math.max, math.min, math.huge
local concat = table.concat
local issecretvalue = issecretvalue or function() return false end

local GREY, YELLOW, GREEN = "|cff9d9d9d", "|cffffd100", "|cff1eff00"
local TICK = "|TInterface\\RaidFrame\\ReadyCheck-Ready:14:14|t"

---------------------------------------------------------------------------
-- The quests. Our own list, from public guides checked against the game's quest data and
-- characters who had finished them (2027-01-02). A quest counts if it's given, done or handed
-- in inside the dungeon. Left out: repeatable ones, lead-ins that can be skipped (and then
-- never done), ones needing a profession, the level 60 mount and dungeon set chains, and the
-- books that drop in Dire Maul. Only IDs: the game has the names, in the player's language.
-- { area ID (for the dungeon's name), its English name, levels from, to, quests in order }.
-- A quest: A Alliance, H Horde, B both; a class quest has its class after it.
---------------------------------------------------------------------------
-- Goes up whenever quests are added. It's kept with each character's record, so a later
-- version can tell who hasn't been read with its new quests.
local LIST_VERSION = 1
local DUNGEONS = {
    { 2437, "Ragefire Chasm", 13, 18, "H5723 H5722 H5724 H5725 H5728 H5761" },
    { 16919, "Hall of Thanes", 13, 20, "A96393 A96394 B96395 B96403 A98423" },
    { 16611, "Ruins of Lordaeron", 15, 22, "A95250 A95195 A92415 A95189 H92401 H92421 H92422 H95216 H95204 H97288" },
    { 718, "Wailing Caverns", 15, 24, "H914 H962 B1486 B1491 B1487 B959 B6981" },
    { 1581, "The Deadmines", 17, 26, "A214 A167 A168 A2040 A166 A373 A92753 A1654:PALADIN" },
    { 209, "Shadowfang Keep", 20, 30, "H1098 H1013 H1014 A1654:PALADIN H95036:PALADIN B1740:WARLOCK" },
    { 719, "Blackfathom Deeps", 24, 32, "A971 A1275 A1198 A1199 A1200 H6563 H6564 H6565 H6921 H6561 H6922 B1740:WARLOCK" },
    { 717, "The Stockade", 24, 32, "A386 A377 A387 A388 A378 A391" },
    { 16732, "Excavation Site: Wetlands", 26, 33, "A95646 A95647 A95772 A95795 A95809 A95810 A98815 H95682 H95697 H95664" },
    { 16544, "City of Dalaran", 28, 35, "A92456 A92457 A92458 A92489 H96984 H96986 H96987 H96988" },
    { 721, "Gnomeregan", 29, 38, "A2922 A2924 A2926 A2928 A2929 A2930 A2962 H2841 B2904" },
    { 491, "Razorfen Kraul", 29, 38, "A1101 A1142 H1102 H1109 H6522 B1144 B1221 A1701:WARRIOR H1838:WARRIOR" },
    { 796, "Scarlet Monastery", 30, 46, "H1113 H1051 H1160 H1048 H1049 A1050 A1053 A96800 B1951:MAGE" },
    { 16550, "The Drowned City", 35, 42, "A95787 A95788 A97130 H95775 H95776 H96774 B95789 B95791" },
    { 722, "Razorfen Downs", 37, 46, "B6626 B3523 B3525 A3636 A96773 H3341 H6521 H97196 B93604" },
    { 16842, "Krol'dok Stronghold", 40, 47, "A94980 A94982 A94983 A94984 A96771 H94968 H94972 H94973 H94975" },
    { 1337, "Uldaman", 41, 51,
        "A721 A722 A17 A704 A1139 A1360 A2198 A2200 A2201 A2204 A2240 A2279 H2202 H2283 H2284 H2318 H2339 " ..
        "H2342 H2280 B2418 B709 B2278 B1956:MAGE" },
    { 1176, "Zul'Farrak", 44, 54, "A2991 A96770 H2936 H96775 B2865 B3042 B2846 B2768 B2770 B3527" },
    { 2100, "Maraudon", 46, 55, "A7041 A7065 A7070 H7029 H7064 H7068 H96776 B7028 B7044 B7046 B7066 B7067 B93404" },
    { 16620, "Alcaz Prison", 48, 55, "A95262 A95263 A96381 A96772 H95309 H95454 H96369 H95483 H96332 H96334 B96335 B96337" },
    { 1417, "Sunken Temple", 50, 60,
        "A1475 A4143 H1445 H4146 B3446 B3447 B3528 B1446 B3373 B8232:HUNTER B8236:ROGUE B8253:MAGE " ..
        "B8257:PRIEST H8413:SHAMAN A8418:PALADIN B8422:WARLOCK B8425:WARRIOR B9053:DRUID" },
    { 1584, "Blackrock Depths", 52, 60,
        "A4126 A4263 A4286 A4341 A4342 A4361 A4362 A4363 A4241 A4242 A4264 A4282 A4322 H3907 H3981 H3982 " ..
        "H4001 H4003 H4004 H4063 H4081 H4082 H4132 H4134 H7201 H97197 B3801 B3802 B4024 B4123 B4136 B4201 " ..
        "B7848" },
    { 16554, "Blackmaw Hold", 55, 60, "A92344 A97173 H92343 H97198 B92069 B92070 B92065 B92066 B97327 H99187:PALADIN" },
    { 1583, "Blackrock Spire", 55, 60,
        "A4701 A4764 A5001 A5002 A5081 A5089 A5102 A6502 H4724 H4768 H4903 H4974 H4981 H4982 H4983 H6569 " ..
        "H6602 B4729 B4862 B4866 B4867 B4788 B4734 B4735 B4742 B4743 B5047 B5160 B6821 B7761" },
    { 2557, "Dire Maul", 54, 60, "A7482 A7488 H7481 H7489 B7441 B5526 B7461 B7703 B5518 B5525 B5528 B7463:MAGE" },
    { 2057, "Scholomance", 58, 60, "A5343 H5341 B4771 B5382 B5384 B5466 B5515 B5529" },
    { 2017, "Stratholme", 58, 60, "H6163 B5125 B5212 B5213 B5214 B5243 B5251 B5262 B5263 B5282 B5463 B5464 B5848" },
    { 16667, "Shaper's Terrace", 58, 60, "A95790 A95924 A95925 H95926 H95928 H97049" },
}

-- Quests only some races are offered, by the game's race IDs: another character of that class
-- or faction could never finish them, so they don't count for them.
local HUMAN, DWARF, UNDEAD = 1, 3, 5
local ONLY = { [1654] = { [HUMAN] = true, [DWARF] = true }, [95036] = { [UNDEAD] = true } }
ONLY[8418] = ONLY[1654]
local NEVER = { [1049] = UNDEAD }

local SIDES = { A = "Alliance", H = "Horde" }
local unique          -- every quest once; nil until first needed
local longest = 0     -- the most quests any dungeon has
local side, class = {}, {} -- [quest ID] = "Alliance"/"Horde", or class; nil = anyone

-- The list's texts into IDs, once: d.quests = { quest ID, ... }.
local function Load()
    if unique then return end
    unique = {}
    local seen = {}
    for _, d in ipairs(DUNGEONS) do
        local ids = {}
        for who, id, cls in d[5]:gmatch("(%u)(%d+):?(%u*)") do
            id = tonumber(id)
            ids[#ids + 1] = id
            if not seen[id] then
                seen[id] = true
                unique[#unique + 1] = id
                side[id], class[id] = SIDES[who], cls ~= "" and cls or nil
            end
        end
        d.quests, d[5] = ids, nil
        longest = max(longest, #ids)
    end
end

function ns.DungeonList()
    Load()
    return DUNGEONS
end

-- Whether a quest is offered to a character at all, by faction and class (c.faction not
-- known yet: either).
local function Offered(c, id)
    return (not side[id] or not c.faction or side[id] == c.faction)
        and (not class[id] or class[id] == c.class)
end

---------------------------------------------------------------------------
-- Reading the character you're playing
---------------------------------------------------------------------------
local done, on, never = {}, {}, {}
local turned = {} -- handed in this session: the game may say so a moment late

-- Returns false if the game couldn't say yet: worth another look.
function ns.ScanQuests(c)
    local Q = C_QuestLog
    if not (Q and Q.IsQuestFlaggedCompleted and Q.IsOnQuest) then return true end
    Load()
    wipe(done)
    wipe(on)
    wipe(never)
    local race = UnitRace and select(3, UnitRace("player"))
    if issecretvalue(race) then race = nil end
    local told = false -- the game itself names a finished one; those just handed in don't show that
    for i = 1, #unique do
        local id = unique[i]
        if Offered(c, id) then
            if race and (ONLY[id] and not ONLY[id][race] or NEVER[id] == race) then
                never[#never + 1] = id
            else
                local finished, going = Q.IsQuestFlaggedCompleted(id), Q.IsOnQuest(id)
                if issecretvalue(finished) or issecretvalue(going) then return false end
                told = told or finished
                if finished or turned[id] then
                    done[#done + 1] = id
                elseif going then
                    on[#on + 1] = id
                end
            end
        end
    end
    -- None of them finished, where some were before or the character is no beginner: the game
    -- may not have its list yet. It has if any other quest is finished (a character deleted and
    -- made again under the same name is believed then).
    if not told and ((c.quests and c.quests:find("^%d")) or (c.level or 1) > 5) then
        local all = Q.GetAllCompletedQuestIDs and Q.GetAllCompletedQuestIDs()
        if issecretvalue(all) or type(all) ~= "table" or #all == 0 then return false end
    end
    local now = concat(done, ",") .. ";" .. concat(on, ",") .. ";" .. concat(never, ",") .. ";" .. LIST_VERSION
    if now ~= c.quests then
        c.quests = now
        ns.DungeonsChanged()
    end
    return true
end

---------------------------------------------------------------------------
-- What a character has done (no UI, tested)
---------------------------------------------------------------------------
-- A character's record opened up, by its text, while the window needs them.
local read = {}

local function States(text)
    local t = read[text]
    if t then return t end
    t = {}
    local part = 0
    for list in (text .. ";"):gmatch("([^;]*);") do
        part = part + 1
        local state = part == 1 and "done" or part == 2 and "on" or part == 3 and "never"
        if state then
            for id in list:gmatch("%d+") do t[tonumber(id)] = state end
        end
    end
    read[text] = t
    return t
end

-- "done", "on" (in their quest log), "no" (neither), "?" (not read yet), or nil for a
-- quest they can't have.
function ns.QuestState(c, id)
    Load()
    if not Offered(c, id) then return nil end
    if not c.quests then return "?" end
    local state = States(c.quests)[id]
    if state == "never" then return nil end
    return state or "no"
end

-- How many of a dungeon's quests a character has finished, of how many they can, and how many
-- are in their quest log. Finished is nil if they haven't been read.
function ns.DungeonCount(c, d)
    local have, all, going = 0, 0, 0
    for _, id in ipairs(d.quests) do
        local state = ns.QuestState(c, id)
        if state then
            all = all + 1
            if state == "done" then have = have + 1 elseif state == "on" then going = going + 1 end
        end
    end
    return c.quests and have or nil, all, going
end

-- A cell of the grid: a tick with all done; yellow with one in the quest log; grey for a
-- character below the dungeon's levels who has none of them; empty if it has none for them.
function ns.DungeonCell(c, d)
    local have, all, going = ns.DungeonCount(c, d)
    if all == 0 then return "" end
    if not have then return GREY .. "?|r" end
    if have == all then return TICK end
    local text = have .. "/" .. all
    if going > 0 then return YELLOW .. text .. "|r" end
    if have == 0 and c.level and c.level < d[3] then return GREY .. text .. "|r" end
    return text
end

-- The dungeon's name as the game has it, else English.
function ns.DungeonName(d)
    local name = C_Map and C_Map.GetAreaInfo and C_Map.GetAreaInfo(d[1])
    if issecretvalue(name) or type(name) ~= "string" or name == "" then return d[2] end
    return name
end

---------------------------------------------------------------------------
-- The window
---------------------------------------------------------------------------
local ROW, CELL, LEFT, MIN_WIDTH = 18, 64, 270, 420 -- LEFT: the names' column, on both pages
local STRIP, HEAD, TOP = -30, -62, -80 -- the line under the title, the names, the rows
local GAP = 8 -- above a line of names between two blocks
local MIN_ROWS = 8 -- shown however small the screen
local panel
local rows, plan, keys = {}, {}, {}
local opened            -- the dungeon whose quests show, nil = all dungeons
local offset = 0        -- rows scrolled past, when they don't all fit on screen
local asked, waiting = {}, false -- quest names requested; a refill on its way
local tipped            -- whose tooltip is up
local Fill

-- A quest's name from the game, asked for if it isn't loaded: its number until then.
local function QuestName(id)
    local Q = C_QuestLog
    local name = Q and Q.GetTitleForQuestID and Q.GetTitleForQuestID(id)
    if not issecretvalue(name) and type(name) == "string" and name ~= "" then return name end
    if not asked[id] and Q and Q.RequestLoadQuestByID then
        asked[id] = true
        Q.RequestLoadQuestByID(id)
    end
    return "#" .. id
end

-- With who it's for, unless that's everyone in the window.
local function QuestLabel(id, both)
    local who = class[id] and (LOCALIZED_CLASS_NAMES_MALE and LOCALIZED_CLASS_NAMES_MALE[class[id]] or class[id])
    if not who and both and side[id] then
        who = side[id] == "Alliance" and (FACTION_ALLIANCE or "Alliance") or (FACTION_HORDE or "Horde")
    end
    return QuestName(id) .. (who and (GREY .. " (" .. who .. ")|r") or "")
end

local STATES = {
    done = GREEN .. L["Done"] .. "|r",
    on = YELLOW .. L["On it"] .. "|r",
    no = GREY .. L["To do"] .. "|r",
    ["?"] = GREY .. "?|r",
}

local function Levels(d) return d[3] .. "-" .. d[4] end

local function DungeonTip(d, key)
    local c = ns.db.chars[key]
    if not c then return end -- forgotten since (it's refilled then too)
    local have, all = ns.DungeonCount(c, d)
    GameTooltip:AddDoubleLine(ns.DungeonName(d), Levels(d))
    GameTooltip:AddDoubleLine(ns.ColoredName(key, c), have and (have .. "/" .. all) or "?", 1, 1, 1, 1, 1, 1)
    if all == 0 then
        GameTooltip:AddLine(GREY .. L["No quests here for them."] .. "|r")
    elseif not have then
        GameTooltip:AddLine(GREY .. L["Log in on them once to read their quests."] .. "|r")
    else
        if c.level and c.level < d[3] then GameTooltip:AddLine(GREY .. L["Level %d"]:format(c.level) .. "|r") end
        for _, id in ipairs(d.quests) do
            local state = ns.QuestState(c, id)
            if state then GameTooltip:AddDoubleLine(QuestName(id), STATES[state], 1, 1, 1, 1, 1, 1) end
        end
    end
end

local function QuestTip(id)
    GameTooltip:AddLine(QuestLabel(id, true))
    for _, key in ipairs(keys) do
        local c = ns.db.chars[key]
        local state = c and ns.QuestState(c, id)
        if state then GameTooltip:AddDoubleLine(ns.ColoredName(key, c), STATES[state], 1, 1, 1, 1, 1, 1) end
    end
end

local function Leave(f)
    (f.row or f):UnlockHighlight()
    tipped = nil
    GameTooltip:Hide()
end

-- The tooltip of the row or cell under the mouse; again after each refill, as quest names
-- arrive a moment after they're first asked for.
local function ShowTip(f)
    local row = f.row or f
    if not (row.quest or row.dungeon) then return Leave(f) end -- now a line of names
    tipped = f
    GameTooltip:SetOwner(f, "ANCHOR_RIGHT")
    if row.quest then
        QuestTip(row.quest)
    elseif f.key then
        DungeonTip(row.dungeon, f.key)
    else
        GameTooltip:AddDoubleLine(ns.DungeonName(row.dungeon), Levels(row.dungeon))
        GameTooltip:AddLine(L["Click to see its quests."], 1, 1, 1)
    end
    GameTooltip:Show()
end

local function Enter(f)
    (f.row or f):LockHighlight() -- the whole row, whichever cell the mouse is on
    ShowTip(f)
end

local function Open(d)
    opened, offset = d, 0
    Fill()
end

local function Click(f)
    local row = f.row or f
    if row.dungeon then Open(row.dungeon) end
end

local function Text(parent, justify)
    local fs = parent:CreateFontString(nil, "OVERLAY", ns.Font("GameFontHighlightSmall"))
    ns.SkinText(fs)
    fs:SetWordWrap(false)
    fs:SetJustifyH(justify or "CENTER")
    return fs
end

local function Row(i)
    local row = rows[i]
    if row then return row end
    row = CreateFrame("Button", nil, panel)
    row:SetHeight(ROW)
    local hl = row:CreateTexture(nil, "HIGHLIGHT")
    hl:SetAllPoints()
    hl:SetColorTexture(1, 1, 1, 0.08)
    row:SetScript("OnClick", Click)
    row:SetScript("OnEnter", Enter)
    row:SetScript("OnLeave", Leave)
    row.name = Text(row, "LEFT")
    row.name:SetPoint("LEFT", row, "LEFT", 4, 0)
    row.levels = Text(row, "RIGHT")
    row.levels:SetPoint("RIGHT", row, "LEFT", LEFT - 8, 0)
    row.cells, row.names = {}, {}
    rows[i] = row
    return row
end

local function Cell(row, j)
    local b = row.cells[j]
    if b then return b end
    b = CreateFrame("Button", nil, row)
    b.row = row
    b:SetSize(CELL, ROW)
    b.text = Text(b)
    b.text:SetPoint("CENTER")
    b.text:SetWidth(CELL - 4)
    b:SetScript("OnClick", Click)
    b:SetScript("OnEnter", Enter)
    b:SetScript("OnLeave", Leave)
    row.cells[j] = b
    return b
end

-- The names of characters from..to over their columns, on the line above the rows or, with
-- too many characters to fit across, between two blocks of rows.
local function Names(parent, names, from, to)
    for j = from, to do
        local i, key = j - from + 1, keys[j]
        names[i] = names[i] or Text(parent)
        names[i]:ClearAllPoints()
        names[i]:SetPoint("LEFT", parent, "LEFT", LEFT + (i - 1) * CELL + 2, 0)
        names[i]:SetWidth(CELL - 4)
        names[i]:SetText(ns.ShortName(key, ns.db.chars[key]))
        names[i]:Show()
    end
    for i = max(to - from + 2, 1), #names do names[i]:Hide() end
end

-- The rows there are to show: every dungeon with a quest for one of the characters, or the
-- opened dungeon's quests for any of them.
local function Things()
    local out, both = {}, false
    if opened then
        for _, id in ipairs(opened.quests) do
            for _, key in ipairs(keys) do
                if ns.QuestState(ns.db.chars[key], id) then
                    out[#out + 1] = id
                    break
                end
            end
        end
        local first
        for _, key in ipairs(keys) do
            local f = ns.db.chars[key].faction
            if f and first and f ~= first then both = true end
            first = first or f
        end
        return out, both
    end
    for _, d in ipairs(DUNGEONS) do
        for _, key in ipairs(keys) do
            if select(2, ns.DungeonCount(ns.db.chars[key], d)) > 0 then
                out[#out + 1] = d
                break
            end
        end
    end
    return out, both
end

function Fill()
    Load()
    wipe(keys)
    for _, key in ipairs(ns.OverviewOrder()) do keys[#keys + 1] = key end
    local things, both = Things()
    if opened and #things == 0 then -- the last character it had quests for is gone
        opened = nil
        things, both = Things()
    end
    -- Never past the screen, as the Lockouts window: characters that don't fit across go in
    -- another block of rows below, rows that don't fit scroll.
    -- The fewest rows may have a gap at every second one (a dungeon with one quest for them).
    local sw, sh = ns.ScreenRoom(panel, MIN_WIDTH, -TOP + MIN_ROWS * ROW + MIN_ROWS / 2 * GAP + 50)
    local across = #keys
    if sw > 0 then across = max(1, min(across, floor((sw - 8 - LEFT - 32) / CELL))) end
    wipe(plan)
    local y = 0
    for from = 1, #keys, across do
        local to = min(#keys, from + across - 1)
        if from > 1 then
            y = y - GAP
            plan[#plan + 1] = { from = from, to = to, top = y }
            y = y - ROW
        end
        for _, thing in ipairs(things) do
            plan[#plan + 1] = { from = from, to = to, top = y, thing = thing }
            y = y - ROW
        end
    end
    local n = #plan
    local room = sh > 0 and sh + TOP - 50 or huge
    -- Every row and cell either page can need, made before the window shows: with a
    -- controller, the game works an open window out again for each frame made in it.
    if not panel:IsShown() then
        local most = max(n, ceil(#keys / across) * (longest + 1))
        for i = 1, min(most, max(MIN_ROWS, floor(room / ROW))) do
            for j = 1, across do Cell(Row(i), j) end
        end
    end
    local last, paging
    offset, last, paging = ns.PageRows(panel, plan, n, offset, ROW, MIN_ROWS, room)
    Names(panel.names, panel.names.texts, plan[offset + 1].from, plan[offset + 1].to)
    for i = offset + 1, last do
        local row, p = Row(i - offset), plan[i]
        local thing = p.thing
        row:ClearAllPoints()
        row:SetPoint("TOPLEFT", panel, "TOPLEFT", 8, TOP + p.top - plan[offset + 1].top)
        row:SetPoint("RIGHT", panel, "RIGHT", -8, 0)
        row.dungeon = not opened and thing or nil
        row.quest = opened and thing or nil
        row:EnableMouse(thing ~= nil)
        row.name:SetWidth(LEFT - (opened and 12 or 62))
        row.name:SetText(not thing and "" or opened and QuestLabel(thing, both) or ns.DungeonName(thing))
        row.levels:SetText(row.dungeon and (GREY .. Levels(thing) .. "|r") or "")
        if thing or i == offset + 1 then -- at the top they're just above it already
            for _, fs in ipairs(row.names) do fs:Hide() end
        else
            Names(row, row.names, p.from, p.to)
        end
        local shown = thing and p.to - p.from + 1 or 0
        for j = 1, shown do
            local b, key = Cell(row, j), keys[p.from + j - 1]
            local c = ns.db.chars[key]
            b:ClearAllPoints()
            b:SetPoint("LEFT", row, "LEFT", LEFT + (j - 1) * CELL, 0)
            b.key = key
            local state = opened and ns.QuestState(c, thing)
            b.text:SetText(not opened and ns.DungeonCell(c, thing) or state == "done" and TICK or STATES[state] or "")
            b:Show()
        end
        for j = shown + 1, #row.cells do row.cells[j]:Hide() end
        row:Show()
    end
    for i = last - offset + 1, #rows do rows[i]:Hide() end
    panel.back:SetShown(opened ~= nil)
    panel.hint:SetShown(opened == nil)
    panel.heading:SetShown(opened ~= nil)
    if opened then panel.heading:SetText(ns.DungeonName(opened) .. GREY .. "  " .. Levels(opened) .. "|r") end
    panel:SetWidth(max(MIN_WIDTH, 8 + LEFT + across * CELL + 16))
    panel:SetHeight(-TOP - (plan[last].top - plan[offset + 1].top) + ROW + 14 + (paging and 22 or 0))
    if tipped then
        if tipped:IsVisible() then ShowTip(tipped) else Leave(tipped) end
    end
end

local function Scroll(by)
    offset = max(0, offset + by)
    Fill()
end

-- For changes made elsewhere: a character forgotten or hidden, a sync, a quest picked up.
function ns.DungeonsChanged()
    if panel and panel:IsShown() then Fill() end
end

-- Quest names arrive one by one: the window is filled again once for a burst of them.
local function NameLoaded(id)
    if issecretvalue(id) or not asked[id] or waiting then return end
    waiting = true
    C_Timer.After(0.2, function()
        waiting = false
        ns.DungeonsChanged()
    end)
end

local function CreatePanel()
    local f = ns.NewWindow("AltsForeverDungeonsFrame")
    panel = f
    f.rows = rows
    f:SetFrameStrata("HIGH")
    -- Comes to the front when clicked or opened, so our windows never draw through each other.
    f:SetToplevel(true)
    f:HookScript("OnShow", f.Raise)
    f:SetMovable(true)
    f:EnableMouse(true)
    f:RegisterForDrag("LeftButton")
    f:SetScript("OnDragStart", f.StartMoving)
    ns.TrackWindow(f, "dungeons", true, ns.DockToOverview)
    f:SetClampedToScreen(true)
    f:EnableMouseWheel(true)
    f:SetScript("OnMouseWheel", function(_, delta) Scroll(-delta * 3) end)
    local title = f.TitleText or f:CreateFontString(nil, "OVERLAY", "GameFontNormal")
    if not f.TitleText then title:SetPoint("TOP", 0, -6) end
    title:SetText(L["Dungeons"])
    f.hint = f:CreateFontString(nil, "OVERLAY", ns.Font("GameFontHighlightSmall"))
    f.hint:SetPoint("TOPLEFT", f, "TOPLEFT", 12, STRIP)
    f.hint:SetPoint("RIGHT", f, "RIGHT", -12, 0)
    f.hint:SetHeight(28)
    f.hint:SetJustifyH("LEFT")
    f.hint:SetJustifyV("MIDDLE")
    f.hint:SetTextColor(0.62, 0.62, 0.62)
    f.hint:SetText(L["Quests finished in each dungeon; yellow: one is in their quest log. Click a dungeon for its quests."])
    ns.SkinText(f.hint)
    f.back = CreateFrame("Button", nil, f, "UIPanelButtonTemplate")
    f.back:SetSize(90, 22)
    f.back:SetPoint("TOPLEFT", f, "TOPLEFT", 12, STRIP - 3)
    f.back:SetText(L["Back"])
    f.back:SetScript("OnClick", function() Open(nil) end)
    ns.SkinButton(f.back)
    f.heading = f:CreateFontString(nil, "OVERLAY", "GameFontNormal")
    f.heading:SetPoint("LEFT", f.back, "RIGHT", 10, 0)
    f.heading:SetPoint("RIGHT", f, "RIGHT", -12, 0)
    f.heading:SetJustifyH("LEFT")
    f.heading:SetWordWrap(false)
    ns.SkinText(f.heading)
    f.names = CreateFrame("Frame", nil, f)
    f.names:SetHeight(ROW)
    f.names:SetPoint("TOPLEFT", f, "TOPLEFT", 8, HEAD)
    f.names:SetPoint("RIGHT", f, "RIGHT", -8, 0)
    f.names.texts = {}
    f.footer = f:CreateFontString(nil, "OVERLAY", ns.Font("GameFontHighlightSmall"))
    f.footer:SetPoint("BOTTOM", f, "BOTTOM", 0, 10)
    ns.SkinText(f.footer)
    -- Page buttons when it doesn't all fit (a controller has no mouse wheel).
    f.down = ns.PageButton(f, false, function() Scroll(f.pageRows or MIN_ROWS) end)
    f.down:SetPoint("BOTTOMRIGHT", f, "BOTTOMRIGHT", -10, 6)
    f.up = ns.PageButton(f, true, function() Scroll(-(f.pageUp or MIN_ROWS)) end)
    f.up:SetPoint("RIGHT", f.down, "LEFT", -2, 0)
    f:SetScript("OnHide", function()
        if tipped then Leave(tipped) end
        wipe(read)
        wipe(plan)
        wipe(asked) -- a name that never came is asked for again next time; late ones do nothing
    end)
    ns.On("QUEST_DATA_LOAD_RESULT", NameLoaded)
    ns.EscapeCloses(f)
    ns.SkinWindow(f)
    f:Hide()
    ns.GamepadWindow(f)
    -- A controller's B goes back to the dungeons first, then closes.
    f.SmartNavigationCloseHandler = function()
        if opened then Open(nil) else f:Hide() end
        return true
    end
    ns.ScaleWindow(f)
    ns.FitsScreen(f, Fill)
end

-- Opens the window beside the overview if it's open (ns.DockToOverview); again closes it.
function ns.ToggleDungeons()
    if not panel then CreatePanel() end
    if panel:IsShown() then return panel:Hide() end
    opened, offset = nil, 0
    ns.ScanQuests(ns.char) -- as of now
    Fill()
    ns.PlaceWindow(panel)
    panel:Show()
end

function ns.StartDungeons()
    local char, pending, tries = ns.char, false, 0
    -- While the game has no answer yet it's asked again, five times at most; after that the
    -- next dungeon quest or the window opening does.
    local function Scan()
        pending = false
        if ns.ScanQuests(char) then
            tries = 0
        elseif tries < 5 and C_Timer and C_Timer.After then
            tries = tries + 1
            C_Timer.After(10, Scan)
        end
    end
    -- One reading for a burst: handing in one quest often brings the next.
    local function Soon(id)
        if issecretvalue(id) or pending or not (C_Timer and C_Timer.After) then return end
        Load()
        for i = 1, #unique do
            if unique[i] == id then
                pending = true
                return C_Timer.After(1, Scan)
            end
        end
    end
    ns.On("QUEST_ACCEPTED", Soon)
    ns.On("QUEST_REMOVED", Soon)
    ns.On("QUEST_TURNED_IN", function(id)
        if issecretvalue(id) or type(id) ~= "number" then return end
        turned[id] = true
        Soon(id)
    end)
    -- The quests may not be there yet the moment you log in.
    if C_Timer and C_Timer.After then C_Timer.After(5, Scan) else Scan() end
end
