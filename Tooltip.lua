-- Alts Forever tooltip: adds a total and a per-character breakdown to item tooltips.
--
-- Other characters' data can't change during a session, so their lines are built
-- once per itemID and cached. The current character's line is memoised for the
-- last item shown, which covers the tooltip refreshing while you hover.
--
-- The breakdown is lined up in columns (see Align): measured once per item and kept
-- with the cached lines, so hovering an item again costs nothing extra.
local _, ns = ...
if ns.disabled then return end -- another copy of Alts Forever is running (Core.lua)
local L = ns.L

local pairs, wipe, type, pcall, floor, max, sort = pairs, wipe, type, pcall, math.floor, math.max, table.sort
local issecretvalue = issecretvalue or function() return false end
local GetItemInfoInstant = C_Item.GetItemInfoInstant

local MAX_CACHE = 500
local LOCS = { "bags", "bank", "mail", "equip" }
-- The icon (or word) shown for each place, from Icons.lua: the defaults until the
-- player's choices are known (login), then whatever they picked.
local LABELS = {}
for i, place in ipairs(LOCS) do LABELS[i] = ns.PlaceMarkup(place) end
-- Rebuilt from the player's icon choices (Icons.lua) at login and whenever one changes.
function ns.RefreshPlaceLabels()
    for i, place in ipairs(LOCS) do LABELS[i] = ns.PlaceMarkup(place) end
    ns.InvalidateCache()
end
local TOTAL = L["Total"]
-- The breakdown: light grey, a step softer than the white totals but readable on
-- Blizzard's see-through tooltip as well as darker UI skins.
local GREY = "|cffe0e0e0"
-- Characters you can't trade with (another ruleset or faction, when shown): all grey,
-- the game's colour for what isn't available to you.
local OUT = "|cff808080"
local OUT_RGB = 0.5
-- Their headings: a muted gold, still read as a heading (gold, like Total) but dimmed,
-- with the names under them indented.
local OUT_HEAD, OUT_HEAD_R, OUT_HEAD_G, OUT_HEAD_B = "|cffbf9e40", 0.75, 0.62, 0.25
local INDENT = "  "
local SEP = " · "
local EMPTY = { n = 0, total = 0 }

local cache, cacheSize = {}, 0
local names, shortNames = {}, {}
local lastId, lastVer, curCount, curText, curParts

-- An { r, g, b } colour from another addon, if it's usable.
local function Usable(c)
    return type(c) == "table" and type(c.r) == "number" and type(c.g) == "number" and type(c.b) == "number"
        and not issecretvalue(c.r)
end

local function Hex(v)
    v = v < 0 and 0 or v > 1 and 1 or v
    return ("%02x"):format(floor(v * 255 + 0.5))
end

-- A name in its class colour: the player's own class colours where their UI provides
-- them, otherwise Blizzard's.
--  1. EllesmereUI keeps its custom class colours to itself; EllesmereUI.GetClassColor is
--     how its own frames read them. It isn't part of its official skinning API, so it's
--     called guarded, and anything unexpected (an error, not a colour, or the plain white
--     it gives for unknown classes) falls through.
--  2. CUSTOM_CLASS_COLORS, the community standard (e.g. !ClassColors).
--  3. Blizzard's class colours.
local function InClassColor(class, s)
    if not class then return s end
    local eui = EllesmereUI and EllesmereUI.GetClassColor
    if eui then
        local ok, c = pcall(eui, class)
        if ok and Usable(c) and c ~= EllesmereUI._COLOR_WHITE then
            return "|cff" .. Hex(c.r) .. Hex(c.g) .. Hex(c.b) .. s .. "|r"
        end
    end
    local custom = type(CUSTOM_CLASS_COLORS) == "table" and CUSTOM_CLASS_COLORS[class]
    if Usable(custom) then
        return "|cff" .. Hex(custom.r) .. Hex(custom.g) .. Hex(custom.b) .. s .. "|r"
    end
    local color = C_ClassColor.GetClassColor(class)
    return color and color:WrapTextInColorCode(s) or s
end

local function ColoredName(key, c)
    local s = names[key]
    if not s then
        s = InClassColor(c.class, c.name or key)
        names[key] = s
    end
    return s
end

ns.ColoredName = ColoredName

-- A name in a tooltip's list of characters: grey for one you can't trade with (shown only
-- with "Show other rulesets and factions" on), class coloured otherwise.
function ns.ListName(key, c)
    if ns.Elsewhere(c) then return OUT .. (c.name or key) .. "|r" end
    return ColoredName(key, c)
end

-- The name for narrow places (Skill-ups, crate grids, search results, mail notes, the
-- Reputation and Lockouts columns, the profession window's character button): the first
-- name, unless another of your characters shares it. On Forever every character has a
-- first and a last name, and alts often share the first (Kuro Don, Kuro Longbraid...), so
-- those get their full name (a player's PR, 2026-11-20); everyone else keeps the short
-- labels the fixed-width columns need. firstCount (first name -> characters with it) is
-- built on first use and dropped with the name cache (ns.InvalidateCache: forgetting a
-- character, a sync).
local firstCount

local function FirstName(key, c)
    local full = c.name or key
    return full:match("^(%S+)") or full, full
end

local function NarrowName(key, c)
    local first, full = FirstName(key, c)
    if not firstCount then
        firstCount = {}
        for k, other in pairs(ns.db.chars) do
            local f = FirstName(k, other)
            firstCount[f] = (firstCount[f] or 0) + 1
        end
    end
    return (firstCount[first] or 0) > 1 and full or first
end

function ns.ShortName(key, c)
    local s = shortNames[key]
    if not s then
        s = InClassColor(c.class, NarrowName(key, c))
        shortNames[key] = s
    end
    return s
end

function ns.ListShortName(key, c)
    if ns.Elsewhere(c) then return OUT .. NarrowName(key, c) .. "|r" end
    return ns.ShortName(key, c)
end

-- Returns the character's total for an item, the right-hand text (a grey breakdown
-- then the count, e.g. "[bag] 12 · [bank] 40    52"), and the breakdown's parts as
-- icon, number pairs ([bag], 12, [bank], 40) for lining up in columns.
function ns.Describe(c, id)
    local total, text, parts = 0, nil, nil
    for i = 1, #LOCS do
        local t = c[LOCS[i]]
        local n = t and t[id]
        if n then
            total = total + n
            local part = LABELS[i] .. " " .. n
            text = text and (text .. SEP .. part) or part
            parts = parts or {}
            parts[#parts + 1] = LABELS[i]
            parts[#parts + 1] = n
        end
    end
    if text then text = GREY .. text .. "|r    " .. total end
    return total, text, parts
end

-- Rows are stored flat as count, left, right, parts and kept sorted highest count first.
local function Insert(e, count, left, text, parts)
    local i = e.n
    while i > 0 and e[i * 4 - 3] < count do
        e[i * 4 + 1], e[i * 4 + 2], e[i * 4 + 3], e[i * 4 + 4] = e[i * 4 - 3], e[i * 4 - 2], e[i * 4 - 1], e[i * 4]
        i = i - 1
    end
    e[i * 4 + 1], e[i * 4 + 2], e[i * 4 + 3], e[i * 4 + 4] = count, left, text, parts
    e.n, e.total = e.n + 1, e.total + count
end

local function ByLabel(a, b) return a.label < b.label end

-- Characters you can mail; with the others shown, theirs in e.groups, one list per
-- ruleset and faction (each with its own total: they can't trade with yours).
local function BuildOthers(id)
    local e, groups, byRealm, byFaction
    for key, c in pairs(ns.db.chars) do
        if key ~= ns.charKey and not ns.TipHidden(c) then
            local count, text, parts = ns.Describe(c, id)
            if count > 0 then
                local list
                if ns.Elsewhere(c) then
                    if not groups then
                        groups = {}
                        byRealm, byFaction = ns.GroupParts()
                    end
                    local g = ns.GroupKey(c, byRealm, byFaction)
                    list = groups[g]
                    if not list then
                        list = { n = 0, total = 0, label = ns.GroupLabel(c, byRealm, byFaction) }
                        groups[g] = list
                        groups[#groups + 1] = list
                    end
                else
                    e = e or { n = 0, total = 0 }
                    list = e
                end
                Insert(list, count, list == e and ns.ListName(key, c) or (INDENT .. ns.ListName(key, c)), text, parts)
            end
        end
    end
    if groups then
        e = e or { n = 0, total = 0 }
        sort(groups, ByLabel)
        e.groups = groups
    end
    return e or EMPTY
end

---------------------------------------------------------------------------
-- Columns. The breakdown is laid out in columns with ns.MeasureColumns/PlaceColumns
-- (Overview.lua): each place is an icon then its number (right-aligned), and the count
-- is last, at the edge. Columns fill from the right, so the icons and numbers line up
-- down the list even when characters keep an item in a different number of places. The
-- cells and their widths are kept with the cached rows (per font) and redone only when
-- the current character's line or the font changes, so repeat hovers only place them.
---------------------------------------------------------------------------
local GAP, ICON_GAP = 8, 3

-- The item's rows as cells, yours first (the order of the lines), and the column spec;
-- rebuilt when ns.version changes (your own line).
local function Grid(e)
    local grid = e.grid
    if grid and grid.ver == ns.version then return grid end
    local places = curCount > 0 and curParts and #curParts / 2 or 0
    for i = 1, e.n * 4, 4 do places = max(places, #e[i + 3] / 2) end
    for _, g in ipairs(e.groups or EMPTY) do
        for i = 1, g.n * 4, 4 do places = max(places, #g[i + 3] / 2) end
    end
    local spec = {}
    for p = 1, places do
        spec[#spec + 1] = { gap = GAP, justify = "LEFT" }           -- icon
        spec[#spec + 1] = { gap = ICON_GAP, justify = "RIGHT" }     -- its number
    end
    spec[#spec + 1] = { gap = GAP * 2, justify = "RIGHT" }          -- the count
    local function Cells(parts, count, out)
        local cells, offset = {}, (places - #parts / 2) * 2
        for k = 1, #parts, 2 do
            cells[offset + k] = parts[k]
            cells[offset + k + 1] = (out and OUT or GREY) .. parts[k + 1] .. "|r"
        end
        cells[places * 2 + 1] = out and (OUT .. count .. "|r") or tostring(count)
        return cells
    end
    local rows = {}
    if curCount > 0 and curParts then rows[1] = Cells(curParts, curCount) end
    for i = 1, e.n * 4, 4 do rows[#rows + 1] = Cells(e[i + 3], e[i]) end
    -- Each other ruleset: its heading with its total in the count column, then its rows,
    -- after a blank line (a row without cells) if any of yours come first.
    if e.groups and #rows > 0 then rows[#rows + 1] = {} end
    for _, g in ipairs(e.groups or EMPTY) do
        rows[#rows + 1] = { [places * 2 + 1] = OUT_HEAD .. g.total .. "|r" }
        for i = 1, g.n * 4, 4 do rows[#rows + 1] = Cells(g[i + 3], g[i], true) end
    end
    grid = { ver = ns.version, spec = spec, rows = rows, layouts = {} }
    e.grid = grid
    return grid
end

-- The grid's layout for a font, measured once per font (a UI addon may show the tooltip
-- in a different font from the one its lines start with). Looked up without building a
-- key, so repeat hovers are free.
local function Layout(grid, tt, font, size, flags)
    local bySize = grid.layouts[font]
    if not bySize then
        bySize = {}
        grid.layouts[font] = bySize
    end
    local byFlags = bySize[size]
    if not byFlags then
        byFlags = {}
        bySize[size] = byFlags
    end
    local layout = byFlags[flags]
    if not layout then
        layout = ns.MeasureColumns(tt, grid.rows, grid.spec, font, size, flags)
        byFlags[flags] = layout -- nil (couldn't measure) is tried again next time
    end
    return layout
end

-- What our lines in each tooltip are, so they can be placed again once the tooltip is
-- shown: UI addons such as EllesmereUI set their own font on every line then, after our
-- lines were added.
local states = {}

-- Places our columns in the font the lines have now. Returns true if the tooltip needs
-- a Show to fit them.
local function Apply(tt)
    local st = states[tt]
    if not (st and st.e and st.id == lastId and st.row) then return false end
    local fs = ns.LineText(tt, "TextLeft", st.row)
    if not (fs and fs.GetFont) then return false end
    local font, size, flags = fs:GetFont()
    if not ns.UsableFont(font, size, flags) then return false end
    local grid = Grid(st.e)
    local layout = Layout(grid, tt, font, size, flags or "")
    if not layout then return false end
    return ns.PlaceColumns(tt, st.row, grid.rows, grid.spec, layout)
end

-- After the tooltip is shown (and restyled), place again in the final font; a change
-- needs another Show so the tooltip resizes.
local reshowing = {}
local function OnShow(tt)
    if reshowing[tt] or tt:IsForbidden() then return end
    if Apply(tt) then
        reshowing[tt] = true
        pcall(tt.Show, tt)
        reshowing[tt] = nil
    end
end

local function OnCleared(tt)
    local st = states[tt]
    if st then st.e = nil end
end

-- The item count lines can be turned off ("Show item counts", /af counts), e.g. for players
-- whose bag addon (Baganator, Bagnon) already lists counts across characters. Everything
-- else in item tooltips (Can craft, skill-ups, upgrades, crates, recipes) stays.
function ns.CountsOn() return not ns.db.countsOff end

function ns.SetCounts(on)
    ns.db.countsOff = not on or nil
end

-- Everything we add to tooltips, on or off as a whole (a player's request, 2026-11-08: they
-- want the game's tooltips untouched and the overview, bags and search kept). Off, nothing
-- is added to item, trainer, bag money or XP/reputation bar tooltips; each part's own
-- setting is kept for when it's turned back on. Each part also has its own switch.
function ns.TooltipsOn() return not ns.db.tooltipsOff end
function ns.SetTooltips(on) ns.db.tooltipsOff = not on or nil end
-- Can craft on items, and recipe status (Known / Can learn / Needs skill) on recipes. One
-- switch until 1.9.1 (`craftTipsOff`, folded into both at load); split at a player's request
-- (2026-11-22: Can craft made their item tooltips long, but they wanted the recipe status).
function ns.CraftTipsOn() return not ns.db.canCraftOff end
function ns.SetCraftTips(on) ns.db.canCraftOff = not on or nil end
function ns.RecipeTipsOn() return not ns.db.recipeTipsOff end
function ns.SetRecipeTips(on) ns.db.recipeTipsOff = not on or nil end
-- Each part of item tooltips Always, only while Shift is held, or Never (a player asked for
-- Skill-ups and the Total on Shift, 2026-11-26, after Profession Master's "Extend on Shift";
-- the owner made it a choice per part). Never is each part's own off switch, so the slash
-- commands and saves from before keep working; Shift is `db.tipShift[part] = true`.
ns.TIP_PARTS = { "counts", "total", "guildbank", "crafting", "skillups", "recipes", "upgrades", "crates", "rulesets" }
local OFF = { counts = "countsOff", total = "totalOff", crafting = "canCraftOff", skillups = "skillupsOff",
    recipes = "recipeTipsOff", upgrades = "upgradesOff", crates = "cratesOff", guildbank = "guildBankOff" }

function ns.TipMode(part)
    local db = ns.db
    if part == "rulesets" then
        if not db.otherRulesets then return "never" end
    elseif db[OFF[part]] then
        return "never"
    end
    return db.tipShift and db.tipShift[part] == true and "shift" or "always"
end

function ns.SetTipMode(part, mode)
    local on = mode ~= "never"
    if part == "counts" then ns.SetCounts(on)
    elseif part == "total" then ns.db.totalOff = not on or nil
    elseif part == "crafting" then ns.SetCraftTips(on)
    elseif part == "skillups" then ns.SetSkillups(on)
    elseif part == "recipes" then ns.SetRecipeTips(on)
    elseif part == "upgrades" then ns.SetUpgrades(on)
    elseif part == "crates" then ns.SetCrates(on)
    elseif part == "guildbank" then ns.SetGuildBank(on)
    elseif part == "rulesets" then ns.SetOtherRulesets(on)
    else return end
    local shift = ns.db.tipShift or {}
    shift[part] = mode == "shift" or nil
    ns.db.tipShift = next(shift) and shift or nil
    ns.InvalidateCache()
end

-- Whether any part waits for Shift (the redraw on Shift is needed only then).
function ns.AnyTipShift() return ns.db.tipShift ~= nil and next(ns.db.tipShift) ~= nil end

-- Whether a part shows in the tooltip being built now. `held` is IsShiftKeyDown(), read
-- once per tooltip by the caller.
local function Shows(db, part, held)
    if db[OFF[part]] then return false end
    local shift = db.tipShift
    return held or not (shift and shift[part] == true)
end
function ns.TipShows(part) return Shows(ns.db, part, IsShiftKeyDown()) end

-- Other rulesets and factions in item tooltips: shown with the setting, and with it on Shift
-- only while Shift is held. The lists that hold them are cached (counts, Can craft, skill-ups,
-- upgrades), so a change of Shift with that choice rebuilds them once (ns.SyncTipShift,
-- called before an item or trainer tooltip is built); without it nothing is read. Everywhere
-- else ns.Hidden counts them whenever they're not Never: search, the bags window's arrows,
-- and the gold and XP/reputation bar tooltips, which are built only on hover and so couldn't
-- follow a Shift pressed while they're open (Codex review, 2026-11-26).
local othersHeld = false
function ns.SyncTipShift()
    local shift = ns.db.tipShift
    if not (shift and shift.rulesets == true) then return end
    local held = IsShiftKeyDown() and true or false
    if held ~= othersHeld then
        othersHeld = held
        ns.InvalidateCache()
    end
end
function ns.TipHidden(c)
    if ns.CharHidden(c) then return true end
    local db = ns.db
    if db.otherRulesets and (othersHeld or not (db.tipShift and db.tipShift.rulesets == true)) then return false end
    return ns.Elsewhere(c)
end
-- The Waylaid Crate materials grid.
function ns.CratesOn() return not ns.db.cratesOff end
function ns.SetCrates(on) ns.db.cratesOff = not on or nil end
-- Your characters' gold on the bag money (Money.lua).
function ns.GoldTipOn() return not ns.db.goldTipOff end
function ns.SetGoldTip(on) ns.db.goldTipOff = not on or nil end
-- Your other characters on the XP and reputation bars (Bars.lua).
function ns.BarsOn() return not ns.db.barsOff end
function ns.SetBars(on) ns.db.barsOff = not on or nil end

function ns.InvalidateCache()
    wipe(cache)
    wipe(names)
    wipe(shortNames)
    firstCount = nil
    cacheSize = 0
    lastId = nil
    ns.version = ns.version + 1 -- also refreshes memoised recipe lines
    ns.craftVersion = ns.craftVersion + 1
end

function ns.AddLines(tt, id)
    local e = cache[id]
    if not e then
        if cacheSize >= MAX_CACHE then
            wipe(cache)
            cacheSize = 0
        end
        e = BuildOthers(id)
        cache[id] = e
        cacheSize = cacheSize + 1
    end

    if id ~= lastId or ns.version ~= lastVer then
        lastId, lastVer = id, ns.version
        curCount, curText, curParts = ns.Describe(ns.char, id)
    end

    local rows = e.n + (curCount > 0 and 1 or 0)
    if rows == 0 and not e.groups then return false end

    tt:AddLine(" ")
    local first = tt.NumLines and tt:NumLines() + 1
    -- With one character the total would just repeat their count.
    local total = rows > 1 and ns.TipShows("total")
    if total then
        tt:AddDoubleLine(TOTAL, e.total + curCount, 1, 0.82, 0, 1, 1, 1)
    end
    if curCount > 0 then
        tt:AddDoubleLine(ColoredName(ns.charKey, ns.char), curText, 1, 1, 1, 1, 1, 1)
    end
    for i = 1, e.n * 4, 4 do
        tt:AddDoubleLine(e[i + 1], e[i + 2], 1, 1, 1, 1, 1, 1)
    end
    if e.groups and rows > 0 then tt:AddLine(" ") end
    for _, g in ipairs(e.groups or EMPTY) do
        tt:AddDoubleLine(g.label, g.total, OUT_HEAD_R, OUT_HEAD_G, OUT_HEAD_B, OUT_HEAD_R, OUT_HEAD_G, OUT_HEAD_B)
        for i = 1, g.n * 4, 4 do
            tt:AddDoubleLine(g[i + 1], g[i + 2], 1, 1, 1, OUT_RGB, OUT_RGB, OUT_RGB)
        end
    end

    -- Columns only when others have it too (on your own there's nothing to line up),
    -- and only in tooltips with named lines (the game's).
    if e == EMPTY or not first then return true end
    local st = states[tt]
    if not st then
        st = {}
        states[tt] = st
        if tt.HookScript then
            tt:HookScript("OnShow", OnShow)
            tt:HookScript("OnTooltipCleared", OnCleared)
        end
    end
    st.e, st.id, st.cur = e, id, curCount > 0
    st.row = first + (total and 1 or 0)
    Apply(tt)
    return true
end


local function OnItem(tt, data)
    if (tt ~= GameTooltip and tt ~= ItemRefTooltip) or ns.db.tooltipsOff or tt:IsForbidden() then return end
    local id = data and data.id
    if issecretvalue(id) then return end
    if not id then
        local _, link = tt:GetItem()
        id = link and GetItemInfoInstant(link)
    end
    if id then
        local db = ns.db
        local held = db.tipShift ~= nil and IsShiftKeyDown()
        ns.SyncTipShift()
        if Shows(db, "recipes", held) then ns.AddRecipeLines(tt, id, data) end
        if Shows(db, "upgrades", held) then ns.AddUpgradeLines(tt, id, data) end
        if Shows(db, "crafting", held) then ns.AddCraftLines(tt, id) end
        if Shows(db, "skillups", held) then ns.AddSkillupLines(tt, id) end
        if Shows(db, "crates", held) then ns.AddCrateLines(tt, id, data) end
        -- No counts for an item the player hid, or the Hearthstone (HiddenItems.lua).
        if ns.ItemHidden(id) then return end
        local counted = Shows(db, "counts", held) and ns.AddLines(tt, id)
        -- Guild banks under your characters, not in their Total (GuildBank.lua).
        if Shows(db, "guildbank", held) then ns.AddGuildBankLines(tt, id, counted) end
    end
end

-- Whether a frame is one of ours (it or a parent is named AltsForever...).
local function Ours(f)
    for _ = 1, 8 do
        if not f or (f.IsForbidden and f:IsForbidden()) then return false end
        local name = f.GetName and f:GetName()
        if type(name) == "string" and name:find("^AltsForever") then return true end
        f = f.GetParent and f:GetParent()
    end
    return false
end

-- Shift pressed or let go with a part on Shift: the game's bag and character
-- slots redraw their tooltip every 0.2 s by themselves (their UpdateTooltip), so only a
-- tooltip shown by a window of ours is redrawn here, by hovering its owner again. Blizzard's
-- other tooltips are left alone: redrawing them from our code would taint them.
local function OnModifier(key)
    if not ns.AnyTipShift() or (key ~= "LSHIFT" and key ~= "RSHIFT") then return end
    if not GameTooltip:IsShown() or GameTooltip:IsForbidden() then return end
    local owner = GameTooltip:GetOwner()
    if not Ours(owner) then return end
    local enter = owner.GetScript and owner:GetScript("OnEnter")
    if type(enter) == "function" then enter(owner) end
end

function ns.StartTooltip()
    ns.RefreshPlaceLabels()
    ns.On("MODIFIER_STATE_CHANGED", OnModifier)
    if TooltipDataProcessor and TooltipDataProcessor.AddTooltipPostCall then
        TooltipDataProcessor.AddTooltipPostCall(Enum.TooltipDataType.Item, OnItem)
    else
        GameTooltip:HookScript("OnTooltipSetItem", OnItem)
        ItemRefTooltip:HookScript("OnTooltipSetItem", OnItem)
    end
end
