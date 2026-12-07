-- Tests: the overview's Spec column. Loaded by tests/run.lua.
-- A player's request (2026-12-07): each character's spec and, with dual spec, the second one,
-- as icons with their names on hover (a paladin: Holy and Retribution).

-- Spec icons as the cell draws them: bright, or dimmed for the group not in use.
function specIcon(id, dim)
    return ("|T%d:16:16:0:0:64:64:5:59:5:59%s|t"):format(id, dim and ":110:110:110" or "")
end

-- A druid: Balance (group 100) left, Feral (200) middle, Restoration (300) right. The game
-- lists the headers in another order than the tabs, to show the order isn't relied on.
function specDruid(talents, talents2, group)
    local ns = wow.load(FILES)
    wow.player.class = "DRUID"
    wow.specDisplay = {
        { 300, 2, "Restoration", 333 },
        { 100, 0, "Balance", 111 },
        { 200, 1, "Feral", 222 },
    }
    wow.talents, wow.talents2, wow.specGroup = talents, talents2, group
    wow.login(nil)
    wow.fire("PLAYER_ENTERING_WORLD")
    return ns
end

function feral(n) return { { 1020, 0, 100 }, { 5020, n, 200 }, { 9080, 0, 300 } } end
function resto(n) return { { 1020, 0, 100 }, { 5020, 0, 200 }, { 9080, n, 300 } } end

test("each tab's name and icon are learnt from the talents in it, whatever order the game lists them", function()
    local ns = specDruid(feral(31))
    eq(select(1, ns.SpecArt("DRUID", 1)), "Balance"); eq(select(2, ns.SpecArt("DRUID", 1)), 111)
    eq(select(1, ns.SpecArt("DRUID", 2)), "Feral"); eq(select(2, ns.SpecArt("DRUID", 2)), 222)
    eq(select(1, ns.SpecArt("DRUID", 3)), "Restoration"); eq(select(2, ns.SpecArt("DRUID", 3)), 333)
    eq(AltsForeverDB.specArt.DRUID[3], "Restoration;333", "kept account-wide, per class")
    eq(ns.SpecArt("PALADIN", 1), nil, "another class: not until one of them logs in")
end)

test("without dual spec: one icon, and spec 2 isn't there", function()
    local ns = specDruid(feral(12))
    eq(ns.char.spec1, 2); eq(ns.char.spec2, nil); eq(ns.char.specGroup, 1)
    eq(ns.SpecCell(ns.char), specIcon(222))
    local lines = ns.SpecLines(ns.char)
    eq(#lines, 1); eq(lines[1][2], "Feral")
end)

test("with dual spec: both groups' specs, the one not in use dimmed; switching follows", function()
    local ns = specDruid(feral(31), resto(26), 2)
    local c = ns.char
    eq(c.spec1, 2); eq(c.spec2, 3); eq(c.specGroup, 2)
    eq(ns.SpecCell(c), specIcon(222, true) .. " " .. specIcon(333))
    local lines = ns.SpecLines(c)
    eq(lines[1][1], "Primary"); eq(lines[1][2], "Feral")
    eq(lines[2][1], "Secondary"); eq(lines[2][2], "Restoration (active)")
    wow.specGroup = 1
    wow.fire("ACTIVE_TALENT_GROUP_CHANGED", 1, 2)
    eq(c.specGroup, 1)
    eq(ns.SpecCell(c), specIcon(222) .. " " .. specIcon(333, true))
    -- A second spec with nothing spent yet.
    wow.talents2 = resto(0)
    wow.fire("PLAYER_TALENT_UPDATE")
    eq(c.spec2, 0)
    eq(ns.SpecCell(c), specIcon(222) .. " |cff808080-|r")
    eq(ns.SpecLines(c)[2][2], "No talents chosen")
end)

test("the overview's Spec column: icons in the cell, names on pointing at it", function()
    local ns = specDruid(feral(31), resto(26), 2)
    SlashCmdList.ALTSFOREVER("")
    local row = overviewRows()[1]
    eq(cell(row, 3), specIcon(222, true) .. " " .. specIcon(333))
    local b = row.spaces[1]
    eq(b.which, "spec")
    b.scripts.OnEnter(b)
    local text = textOf(GameTooltip.lines)
    assert(text:find("Secondary = Restoration (active)", 1, true), text)
    -- An alt of a class nobody has logged in on since: a question mark, and why.
    local alt = { class = "PALADIN", spec1 = 1, spec2 = 3, specGroup = 1 }
    eq(ns.SpecCell(alt), "|cff808080?|r |cff808080?|r")
    eq(ns.SpecLines(alt)[1][2], "Not known yet: log in on a character of this class (active)")
    -- Saved before dual spec was read: their one spec.
    eq(ns.SpecCell({ class = "DRUID", spec = 3 }), specIcon(333))
    eq(ns.SpecCell({ class = "DRUID" }), "")
end)

test("damaged spec names are dropped at load", function()
    local ns = wow.load(FILES)
    wow.login({ v = 2, specArt = { DRUID = { "Balance;111", 5, [3] = "Restoration;333" }, [4] = {}, MAGE = "x" },
        chars = { ["Tarn Moon"] = alt("Tarn Moon", "DRUID", { spec1 = "two", spec2 = 3 }) } })
    eq(AltsForeverDB.specArt.DRUID[1], "Balance;111")
    eq(AltsForeverDB.specArt.DRUID[2], nil)
    eq(AltsForeverDB.specArt.MAGE, nil)
    eq(AltsForeverDB.specArt[4], nil)
    eq(AltsForeverDB.chars["Tarn Moon"].spec1, nil)
    eq(AltsForeverDB.chars["Tarn Moon"].spec2, 3)
end)

test("a saved second spec goes when the game says there's only one spec group", function()
    local ns = wow.load(FILES)
    wow.player.class = "DRUID"
    wow.talents = feral(12)
    wow.login({ v = 2, chars = { ["Aldric"] = alt("Aldric", "DRUID", { spec1 = 2, spec2 = 3, specGroup = 2 }) } })
    wow.fire("PLAYER_ENTERING_WORLD")
    eq(ns.char.spec2, nil)
    eq(ns.char.specGroup, 1)
end)
