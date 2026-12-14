-- Tests: Waylaid Crates. Loaded by tests/run.lua.
-- The crate lists its bundles in its own tooltip (checked in game 2026-10-12, item 248689).

-- Not one of the game's crates Crates.lua lists, so these read the crate's text, as for a
-- crate Blizzard adds later. The listed ones are tested at the end.
CRATE = 900001
CRATE_TEXT = { "Waylaid Crate: Journeyman Curiosities",
    "Use: Fill the crate with any bundle from the following list:\n- 20 Soul Dust\n- 4 Greater Astral Essence\n- 6 Small Glowing Shard\n- 2 Large Glowing Shard",
    "Requires Level 10" }
CD, CW, CG = "|cff9d9d9d", "|cffe0e0e0", "|cff20ff20"

function crateAlts()
    return { v = 2, chars = {
        ["Vespera Ashward"] = alt("Vespera Ashward", "PALADIN", { bags = { [9001] = 12, [9003] = 2 } }),
        ["Tarnia Moonwhisper"] = alt("Tarnia Moonwhisper", "DRUID", { bank = { [9001] = 14 }, mail = { [9003] = 1 } }),
    } }
end

function crateStart()
    local ns = wow.load(FILES)
    wow.itemNames[9001], wow.itemNames[9003] = "Soul Dust", "Small Glowing Shard"
    wow.itemIcons = { [9001] = 111, [9002] = 222, [9003] = 333 }
    wow.setBag(0, 16, { { 9003, 4 } })
    wow.login(crateAlts())
    return ns
end

-- A grid cell list as the plain text shows it: cells two spaces apart.
function crateCells(...) return table.concat({ ... }, "  ") end
function crateIcon(id) return "|T" .. id .. ":16:16:0:0:64:64:5:59:5:59|t" end
CRATE_UNKNOWN = crateIcon("Interface\\Icons\\INV_Misc_QuestionMark")
function crateNum(n) return CW .. n .. "|r" end
function crateNone() return CD .. "-|r" end

test("a Waylaid Crate shows a grid: a column per material, a row per character who has any, and totals", function()
    crateStart()
    local text = textOf(wow.hover(GameTooltip, CRATE, CRATE_TEXT))
    local want = table.concat({
        "Materials on your characters = " .. crateCells(crateIcon(111), CRATE_UNKNOWN, crateIcon(333), CRATE_UNKNOWN),
        CD .. "Needed|r = " .. crateCells(CD .. "20|r", CD .. "4|r", CD .. "6|r", CD .. "2|r"),
        "[MAGE]Aldric = " .. crateCells(crateNone(), crateNone(), crateNum(4), crateNone()),
        "[DRUID]Tarnia = " .. crateCells(crateNum(14), crateNone(), crateNum(1), crateNone()),
        "[PALADIN]Vespera = " .. crateCells(crateNum(12), crateNone(), crateNum(2), crateNone()),
        "Total = " .. crateCells(CG .. "26|r", CD .. "0|r", CG .. "7|r", CD .. "0|r"),
    }, "\n")
    assert(text:find(want, 1, true), "you first, then most; green where there's enough; a question mark for a material nobody has\n" .. text)
end)

test("other items get no crate lines", function()
    crateStart()
    local text = textOf(wow.hover(GameTooltip, 9001, { "Soul Dust", "Use: Something.\n- not a bundle" }))
    assert(not text:find("Materials on your characters", 1, true), text)
    text = textOf(wow.hover(GameTooltip, 9002, { "A list", "- 20 Soul Dust" }))
    assert(not text:find("Materials on your characters", 1, true), "not under a Use: line\n" .. text)
end)

-- A French client (a player's report 2026-12-09: no crate lines in French, fine in English).
-- Its exact wording is unseen: the forms it might take are all read.
test("a French client's crate list is read: no-break spaces, accents, quantity before or after", function()
    wow.strings = { ITEM_SPELL_TRIGGER_ONUSE = "Utiliser\194\160:" }
    local ns = wow.load(FILES)
    wow.itemNames[9001], wow.itemNames[9003] = "Poussière d\226\128\153âme", "Petit éclat scintillant"
    wow.itemNames[9002] = "Grand éclat scintillant"
    wow.itemIcons = { [9001] = 111, [9002] = 222, [9003] = 333 }
    wow.setBag(0, 16, { { 9003, 4 }, { 9002, 1 } })
    wow.login(crateAlts())
    local fr = { "Caisse égarée : curiosités de compagnon",
        "Utiliser\194\160: Remplir la caisse avec un des lots suivants\194\160:\n\226\128\147 20\194\160Poussière d'âme"
            .. "\n- Essence astrale supérieure x4\n- PETIT ÉCLAT SCINTILLANT (6)\n\226\128\162 2 x Grand éclat scintillant",
        "Niveau 10 requis" }
    local text = textOf(wow.hover(GameTooltip, CRATE, fr))
    assert(text:find("Total = " .. crateCells(CG .. "26|r", CD .. "0|r", CG .. "7|r", "1"), 1, true),
        "every bundle read, names matched whatever the case, accents or apostrophe\n" .. text)
    eq(ns.CrateKey("  ÉCAILLE\194\160  d’Œil  "), "écaille d'œil")
    local qty, name = ns.CrateBundle("- Poussière : 20")
    eq(qty, 20)
    eq(name, "Poussière")
    eq(ns.CrateBundle("- 3"), nil)
    eq(ns.CrateBundle("- pas un lot"), nil)
end)

test("crate totals follow your bags, and names that load later", function()
    crateStart()
    wow.itemNames[9003] = nil -- not loaded yet
    local text = textOf(wow.hover(GameTooltip, CRATE, CRATE_TEXT))
    assert(text:find("Total = " .. crateCells(CG .. "26|r", CD .. "0|r", CD .. "0|r", CD .. "0|r"), 1, true), text)
    wow.itemNames[9003] = "Small Glowing Shard"
    text = textOf(wow.hover(GameTooltip, CRATE, CRATE_TEXT))
    assert(text:find("Total = " .. crateCells(CG .. "26|r", CD .. "0|r", CG .. "7|r", CD .. "0|r"), 1, true),
        "looked up again once loaded\n" .. text)
    wow.setBag(0, 16, { { 9003, 4 }, { 9002, 3 } })
    wow.itemNames[9002] = "Large Glowing Shard"
    wow.fire("BAG_UPDATE", 0)
    wow.fire("BAG_UPDATE_DELAYED")
    text = textOf(wow.hover(GameTooltip, CRATE, CRATE_TEXT))
    assert(text:find("[MAGE]Aldric = " .. crateCells(crateNone(), crateNone(), crateNum(4), CG .. "3|r"), 1, true),
        "3 of the 2 needed: green, Aldric can fill it alone\n" .. text)
    assert(text:find("Total = " .. crateCells(CG .. "26|r", CD .. "0|r", CG .. "7|r", CG .. "3|r"), 1, true), text)
end)

test("a material's name that never loads: the crate stops looking it up after 5 more hovers", function()
    crateStart()
    wow.itemNames[9003] = nil -- never loads; Greater Astral Essence is owned by nobody
    local function asked()
        local n = 0
        for _, id in ipairs(wow.itemLoads or {}) do if id == 9003 then n = n + 1 end end
        return n
    end
    wow.itemLoads = {}
    for _ = 1, 6 do wow.hover(GameTooltip, CRATE, CRATE_TEXT) end
    -- Asked once per character holding it (three) on each index pass.
    eq(asked(), 18, "the first hover and 5 more")
    for _ = 1, 10 do wow.hover(GameTooltip, CRATE, CRATE_TEXT) end
    eq(asked(), 18, "then no more index passes or rebuilds")
    -- Your bags change: it tries again.
    wow.setBag(0, 16, { { 9003, 5 } })
    wow.fire("BAG_UPDATE", 0)
    wow.fire("BAG_UPDATE_DELAYED")
    wow.hover(GameTooltip, CRATE, CRATE_TEXT)
    eq(asked(), 21)
    for _ = 1, 10 do wow.hover(GameTooltip, CRATE, CRATE_TEXT) end
    eq(asked(), 36, "five more, then none")
    -- A failed load brings no name: no pass for it.
    wow.fire("GET_ITEM_INFO_RECEIVED", 9003, false)
    wow.hover(GameTooltip, CRATE, CRATE_TEXT)
    eq(asked(), 36)
    -- The name comes after the tries are spent: the next hover shows it, no bag change needed.
    wow.itemNames[9003] = "Small Glowing Shard"
    wow.fire("GET_ITEM_INFO_RECEIVED", 9003, true)
    local text = textOf(wow.hover(GameTooltip, CRATE, CRATE_TEXT))
    assert(text:find("Total = " .. crateCells(CG .. "26|r", CD .. "0|r", CG .. "8|r", CD .. "0|r"), 1, true), text)
    assert(text:find(crateIcon(333), 1, true), "its icon too\n" .. text)
    -- And repeat hovers are back to reusing the grid.
    wow.itemLoads = {}
    for _ = 1, 5 do wow.hover(GameTooltip, CRATE, CRATE_TEXT) end
    eq(#wow.itemLoads, 0)
end)

test("a crate first seen half-loaded (auction house) gets its lines once the tooltip fills in", function()
    crateStart()
    wow.uncached[CRATE] = true
    local text = textOf(wow.hover(GameTooltip, CRATE, { "Retrieving item information" }))
    assert(not text:find("Materials on your characters", 1, true), text)
    wow.uncached[CRATE] = nil
    wow.itemSpell[CRATE] = 1302999
    text = textOf(wow.hover(GameTooltip, CRATE, { "Waylaid Crate: Journeyman Curiosities", "Requires Level 10" }))
    assert(not text:find("Materials on your characters", 1, true), "loaded, but its Use: line not yet")
    text = textOf(wow.hover(GameTooltip, CRATE, CRATE_TEXT))
    assert(text:find("Materials on your characters", 1, true), "read again, not remembered as empty\n" .. text)
end)

test("crates list up to 10 characters, then how many more; the totals count everyone", function()
    wow.load(FILES)
    wow.itemNames[9001] = "Soul Dust"
    local chars = {}
    for i = 1, 12 do
        local name = ("Alt%02d Test"):format(i)
        chars[name] = alt(name, "WARRIOR", { bags = { [9001] = i } })
    end
    wow.login({ v = 2, chars = chars })
    local text = textOf(wow.hover(GameTooltip, CRATE, CRATE_TEXT))
    assert(text:find("[WARRIOR]Alt12 = " .. crateNum(12), 1, true), "most first\n" .. text)
    assert(not text:find("[WARRIOR]Alt02 =", 1, true), "the 11th and 12th are left out\n" .. text)
    assert(text:find(CD .. "+2 more|r = ", 1, true), text)
    assert(text:find("Total = " .. CG .. "78|r", 1, true), "1 + 2 + ... + 12\n" .. text)
end)

test("the crate grid is lined up in columns, alongside the crate's own counts", function()
    wow.load(FILES)
    local rights = columnTooltip()
    wow.itemNames[9001] = "Soul Dust"
    wow.setBag(0, 16, { { CRATE, 1 }, { 9001, 5 } })
    wow.login({ v = 2, chars = {
        ["Vespera Ashward"] = alt("Vespera Ashward", "PALADIN", { bags = { [9001] = 12, [CRATE] = 2 } }),
    } })
    local lines = wow.hover(GameTooltip, CRATE, CRATE_TEXT)
    local grid, counts
    for i, l in ipairs(lines) do
        if l[1] == "[PALADIN]Vespera" then grid = grid or i end
        if l[1] == "[PALADIN]Vespera Ashward" then counts = i end
    end
    assert(grid and counts and grid < counts, textOf(lines))
    local function check()
        local cells = cellsOn(rights[grid])
        eq(#cells, 4, "a cell per material on the crate's grid")
        eq(cells[4].text, "|cffe0e0e012|r", "Soul Dust, the first column, furthest from the edge")
        assert(#cellsOn(rights[counts]) > 0, "the crate's own counts keep their columns too")
    end
    check()
    GameTooltip.hooks.OnShow(GameTooltip) -- shown in its final font: both placed again
    check()
end)

test("hovering the same crate again places its grid without measuring it again", function()
    local ns = wow.load(FILES)
    local rights = columnTooltip()
    wow.itemNames[9001], wow.itemNames[CRATE] = "Soul Dust", CRATE_TEXT[1]
    wow.setBag(0, 16, { { CRATE, 1 }, { 9001, 5 } })
    wow.login({ v = 2, chars = {
        ["Vespera Ashward"] = alt("Vespera Ashward", "PALADIN", { bags = { [9001] = 12, [CRATE] = 2 } }),
    } })
    local measured, real = 0, ns.MeasureColumns
    ns.MeasureColumns = function(...) measured = measured + 1 return real(...) end
    local function grid()
        local lines = wow.hover(GameTooltip, CRATE, CRATE_TEXT)
        for i, l in ipairs(lines) do
            if l[1] == "[PALADIN]Vespera" then return cellsOn(rights[i]) end
        end
    end
    local first = grid()
    local once = measured
    assert(once > 0 and #first == 4, "measured and placed on the first hover")
    local again = grid()
    eq(measured, once, "nothing measured again")
    eq(#again, 4, "the same grid")
    for i = 1, 4 do
        eq(again[i].x, first[i].x) eq(again[i].width, first[i].width) eq(again[i].text, first[i].text)
    end
    -- Your bags change: the grid is worked out afresh.
    wow.setBag(0, 16, { { CRATE, 1 }, { 9001, 7 } })
    wow.fire("BAG_UPDATE", 0)
    wow.fire("BAG_UPDATE_DELAYED")
    local after = grid()
    assert(measured > once, "measured again after a change")
    eq(after[4].text, "|cffe0e0e012|r", "Vespera's own count still in its column")
end)

-- The game's 30 crates are listed by item ID (Crates.lua CRATES), so they work in any
-- language: a French player (2026-12-14) saw the list's amounts but every material as "?"
-- with 0, the crate's text naming them differently from the items.
LISTED = 248689 -- Journeyman Curiosities: Soul Dust 11083, Greater Astral Essence 11082,
-- Small Glowing Shard 11138, Large Glowing Shard 11139

function listedStart()
    local ns = wow.load(FILES)
    wow.itemIcons = { [11083] = 111, [11082] = 222, [11138] = 333, [11139] = 444 }
    wow.login({ v = 2, chars = {
        ["Vespera Ashward"] = alt("Vespera Ashward", "PALADIN", { bags = { [11083] = 12, [11138] = 2 } }),
        ["Tarnia Moonwhisper"] = alt("Tarnia Moonwhisper", "DRUID", { bank = { [11083] = 14 } }),
    } })
    return ns
end
LISTED_FR = { "Caisse égarée : curiosités de compagnon",
    "Utiliser\194\160: Remplir la caisse avec un des lots suivants\194\160:\n- 2 Grands éclats scintillants"
        .. "\n- 20 Poussières d'âme\n- 6 Petits éclats scintillants\n- 4 Essences astrales supérieures",
    "Niveau 10 requis" }

test("a listed crate finds its materials by item ID in any language, with icons nobody owns", function()
    wow.strings = { ITEM_SPELL_TRIGGER_ONUSE = "Utiliser\194\160:" }
    listedStart()
    -- No item names known at all, and the text's names and order differ from the list's.
    local text = textOf(wow.hover(GameTooltip, LISTED, LISTED_FR))
    local want = table.concat({
        "Materials on your characters = " .. crateCells(crateIcon(111), crateIcon(222), crateIcon(333), crateIcon(444)),
        CD .. "Needed|r = " .. crateCells(CD .. "20|r", CD .. "4|r", CD .. "6|r", CD .. "2|r"),
        "[DRUID]Tarnia = " .. crateCells(crateNum(14), crateNone(), crateNone(), crateNone()),
        "[PALADIN]Vespera = " .. crateCells(crateNum(12), crateNone(), crateNum(2), crateNone()),
        "Total = " .. crateCells(CG .. "26|r", CD .. "0|r", tostring(2), CD .. "0|r"),
    }, "\n")
    assert(text:find(want, 1, true), "the list's materials and order, amounts confirmed by the text\n" .. text)
    assert(not text:find(CRATE_UNKNOWN, 1, true), "no question marks\n" .. text)
end)

test("a listed crate whose text asks for other amounts is read from its text", function()
    listedStart()
    wow.itemNames[11083], wow.itemNames[11138] = "Soul Dust", "Small Glowing Shard"
    -- Blizzard changed it: 30 Soul Dust now.
    local changed = { "Waylaid Crate: Journeyman Curiosities",
        "Use: Fill the crate with any bundle from the following list:\n- 30 Soul Dust\n- 6 Small Glowing Shard",
        "Requires Level 10" }
    local text = textOf(wow.hover(GameTooltip, LISTED, changed))
    assert(text:find(CD .. "Needed|r = " .. crateCells(CD .. "30|r", CD .. "6|r"), 1, true), "the game's amounts\n" .. text)
    assert(text:find("Total = " .. crateCells("26", "2"), 1, true), "matched by name\n" .. text)
end)

test("a listed crate shows from the list before its text loads, then checks it", function()
    listedStart()
    wow.itemNames[11083] = "Soul Dust"
    wow.uncached[LISTED] = true
    local text = textOf(wow.hover(GameTooltip, LISTED, { "Retrieving item information" }))
    assert(text:find(CD .. "Needed|r = " .. crateCells(CD .. "20|r", CD .. "4|r", CD .. "6|r", CD .. "2|r"), 1, true),
        "shown from the list\n" .. text)
    wow.uncached[LISTED] = nil
    text = textOf(wow.hover(GameTooltip, LISTED, { "Waylaid Crate: Journeyman Curiosities",
        "Use: Fill the crate with any bundle from the following list:\n- 25 Soul Dust", "Requires Level 10" }))
    assert(text:find(CD .. "Needed|r = " .. CD .. "25|r", 1, true), "the text came and differs: shown as read\n" .. text)
end)

test("the crate list: 30 crates, each an item ID and amount per material, none twice", function()
    local ns = wow.load(FILES)
    local n = 0
    for crate, list in pairs(ns.CRATES) do
        n = n + 1
        assert(type(crate) == "number" and #list >= 4 and #list % 2 == 0, crate)
        local seen = {}
        for i = 1, #list, 2 do
            local id, qty = list[i], list[i + 1]
            assert(type(id) == "number" and id > 0 and not seen[id], crate .. " " .. tostring(id))
            assert(type(qty) == "number" and qty > 0 and qty == math.floor(qty), crate .. " " .. tostring(qty))
            seen[id] = true
        end
    end
    eq(n, 30)
end)
