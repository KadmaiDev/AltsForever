-- Tests: the character window's Talents page. Loaded by tests/run.lua.
-- The owner's request (2026-12-07): any character's talents in a tab after Currency, drawn as
-- Forever's own talent window, at the professions window's size.

-- A druid's tree: Balance (posX 1020/1620), Feral (5020-6220), Restoration (9080); rows 600
-- apart from 1000. Balance 1 leads down to 2, Feral 4 across to 5, and 5 across then down
-- to 6. Node 8 is hidden. `r` = ranks for nodes 1-7.
function talTree(r)
    return {
        { 1020, r[1], 100, y = 1000, max = 5, spell = 501, edges = { 2 } },
        { 1020, r[2], 100, y = 1600, max = 1, spell = 502 },
        { 1620, r[3], 100, y = 1000, max = 3, spell = 503 },
        { 5020, r[4], 200, y = 1000, max = 5, spell = 504, edges = { 5 } },
        { 5620, r[5], 200, y = 1000, max = 2, spell = 505, edges = { 6 } },
        { 6220, r[6], 200, y = 2200, max = 1, spell = 506 },
        { 9080, r[7], 300, y = 1000, max = 5, spell = 507 },
        { 9080, 0, 300, y = 1600, max = 1, spell = 508, hidden = true },
    }
end

function talStart(talents, talents2, group, saved)
    local ns = wow.load(FILES)
    wow.player.class = "DRUID"
    wow.specDisplay = { { 100, 0, "Balance", 111 }, { 200, 1, "Feral", 222 }, { 300, 2, "Restoration", 333 } }
    for id = 501, 508 do wow.spellIcons[id] = id + 1000 end
    wow.talents, wow.talents2, wow.specGroup = talents, talents2, group
    wow.login(saved)
    wow.fire("PLAYER_ENTERING_WORLD")
    return ns
end

function talPage(ns, key)
    ns.ShowCharacter(key or ns.charKey, "talents")
    return ns.CharacterPage("talents"), AltsForeverCharacterFrame
end

function shownCount(list)
    local n = 0
    for _, x in ipairs(list) do if x:IsShown() then n = n + 1 end end
    return n
end

test("a tree's layout is learnt account-wide per class at login; points per spec group per character", function()
    local ns = talStart(talTree({ 5, 1, 0, 2, 0, 0, 0 }))
    local s = AltsForeverDB.talentTrees.DRUID
    assert(s:find("1,1,0,0,5,501,1501,2;", 1, true), s)
    assert(s:find(";6,2,2,2,1,506,1506,", 1, true), "across then down: column 2, row 2: " .. s)
    assert(not s:find(";8,", 1, true), "a hidden talent isn't kept")
    local layout = ns.TalentLayout("DRUID")
    eq(#layout.nodes, 7)
    eq(layout.byId[3].col, 1); eq(layout.byId[3].row, 0); eq(layout.byId[3].max, 3)
    eq(layout.byId[7].tab, 3); eq(layout.byId[7].col, 0)
    eq(table.concat(layout.cols, ","), "1,2,0"); eq(layout.rows, 2)
    eq(table.concat(layout.byId[5].edges, ","), "6")
    eq(ns.TalentLayout("DRUID"), layout, "worked out once while the saved tree is the same")
    eq(ns.TalentLayout("PALADIN"), nil)
    eq(ns.char.talents[1], "1:5,2:1,4:2", "only talents with points")
    eq(ns.char.talents[2], nil, "no dual spec")
    local spent = ns.TalentSpent(layout, ns.TalentRanks(ns.char, 1))
    eq(table.concat(spent, ","), "6,2,0")
    eq(ns.TalentGroupCount(ns.char), 1)
end)

test("dual spec: both groups' points kept; dropped again when the game has one group", function()
    local ns = talStart(talTree({ 5, 1, 0, 2, 0, 0, 0 }), talTree({ 0, 0, 0, 0, 0, 0, 5 }), 2)
    eq(ns.char.talents[1], "1:5,2:1,4:2"); eq(ns.char.talents[2], "7:5")
    eq(ns.TalentGroupCount(ns.char), 2)
    wow.talents2 = nil
    wow.specGroup = 1
    wow.fire("ACTIVE_TALENT_GROUP_CHANGED", 1, 2)
    eq(ns.char.talents[2], nil)
end)

test("the Talents page: three trees at the professions window's size, ranks, edges, arrows, the spell on hover", function()
    local ns = talStart(talTree({ 5, 1, 0, 2, 0, 0, 0 }))
    local page, f = talPage(ns)
    eq(ns.CharacterWindowShown(), "talents")
    eq(f:GetWidth(), 673); eq(f:GetHeight(), 594)
    eq(f.titleText, "Talents")
    eq(page.empty:IsShown(), false)
    local balance, feral, resto = page.trees[1], page.trees[2], page.trees[3]
    eq(balance.name:GetText(), "Balance"); eq(balance.icon.texture, 111); eq(balance.spent:GetText(), 6)
    eq(feral.spent:GetText(), 2); eq(resto.spent:GetText(), 0)
    eq(shownCount(balance.talents), 3); eq(shownCount(feral.talents), 3); eq(shownCount(resto.talents), 1)
    -- Every rank taken: gold; some: green; none: grey and desaturated, no rank shown.
    local full, some, none = balance.talents[1], feral.talents[1], balance.talents[3]
    eq(full.rankText:GetText(), 5); eq(full.badge:IsShown(), true)
    eq(full.edges[1].colour[2], 0.82, "gold")
    eq(some.edges[1].colour[2], 0.9, "green")
    eq(none.edges[1].colour[1], 0.4, "grey"); eq(none.icon.desaturated, true); eq(none.badge:IsShown(), false)
    eq(full.icon.texture, 1501)
    -- Placed on a grid fitting the widest and longest tree: step 52, talents 39 wide, centred.
    local step, size, x0 = ns.TalentGrid(ns.TalentLayout("DRUID"))
    eq(step, 52); eq(size, 39); eq(x0, 38)
    local p = feral.talents[3].point
    eq(p[4], 219 + 38 + 2 * 52); eq(p[5], -(66 + 2 * 52))
    -- Arrows: Balance's one straight down (taken: gold), Feral's across and across-then-down.
    eq(shownCount(balance.lines), 1)
    eq(balance.lines[1].width, 3); eq(balance.lines[1].colour[2], 0.82)
    eq(shownCount(feral.lines), 3)
    eq(feral.lines[2].colour[1], 0.4, "from a talent with no points: grey")
    eq(shownCount(resto.lines), 0)
    -- Hover: the game's spell tooltip and the rank.
    full.scripts.OnEnter(full)
    eq(GameTooltip.spellID, 501)
    eq(textOf(GameTooltip.lines), "Rank 5/5")
    -- Shift-click links its spell in the chat box being typed in, else opens one with it;
    -- a plain click does nothing.
    wow.modified, wow.chatOpen = false, true
    full.scripts.OnClick(full)
    eq(#wow.chatLinks, 0, "plain click")
    wow.modified = true
    full.scripts.OnClick(full)
    eq(wow.chatLinks[1], "|cff71d5ff|Hspell:501|h[501]|h|r")
    wow.chatOpen = false
    some.scripts.OnClick(some)
    eq(#wow.openedChat, 1); eq(wow.openedChat[1]:match("Hspell:(%d+)"), tostring(some.node.spell))
    wow.modified = false
    -- No second spec: no spec buttons.
    eq(page.groups[1]:IsShown(), false)
end)

test("the Talents page with dual spec: Primary / Secondary, the one in use ticked, either shown", function()
    local ns = talStart(talTree({ 5, 1, 0, 2, 0, 0, 0 }), talTree({ 0, 0, 0, 0, 0, 0, 5 }), 2)
    local page = talPage(ns)
    eq(page.groups[1]:IsShown(), true); eq(page.groups[2]:IsShown(), true)
    eq(page.groups[1].text:GetText(), "Primary")
    eq(page.groups[2].text:GetText(), "Secondary (active)")
    eq(page.shownGroup, 2, "the one in use first")
    eq(page.trees[3].spent:GetText(), 5); eq(page.trees[1].spent:GetText(), 0)
    eq(page.groups[2].line:IsShown(), true); eq(page.groups[1].line:IsShown(), false)
    page.groups[1].scripts.OnClick(page.groups[1])
    eq(page.shownGroup, 1)
    eq(page.trees[1].spent:GetText(), 6)
    eq(page.groups[1].line:IsShown(), true)
    -- Switching specs in game refills the open page.
    wow.talents = talTree({ 5, 1, 3, 2, 0, 0, 0 })
    wow.fire("PLAYER_TALENT_UPDATE")
    eq(page.trees[1].spent:GetText(), 9)
end)

test("the Talents page follows a switch of spec in game, though neither spec's points changed", function()
    local ns = talStart(talTree({ 5, 1, 0, 2, 0, 0, 0 }), talTree({ 0, 0, 0, 0, 0, 0, 5 }), 2)
    local page = talPage(ns)
    eq(page.shownGroup, 2); eq(page.groups[2].text:GetText(), "Secondary (active)")
    local before = ns.char.talents[1] .. "|" .. ns.char.talents[2]
    wow.specGroup = 1
    wow.fire("ACTIVE_TALENT_GROUP_CHANGED", 1, 2)
    eq(ns.char.talents[1] .. "|" .. ns.char.talents[2], before, "the same points in each")
    eq(ns.char.specGroup, 1)
    eq(page.groups[1].text:GetText(), "Primary (active)", "the tick moved")
    eq(page.groups[2].text:GetText(), "Secondary")
    eq(page.shownGroup, 1, "and the page follows the one in use")
    eq(page.trees[1].spent:GetText(), 6)
end)

test("the Talents page: a class whose tree isn't known yet, and a character not recorded yet", function()
    local ns = talStart(talTree({ 5, 1, 0, 2, 0, 0, 0 }), nil, nil, { v = 2, chars = {
        ["Ser Lumen"] = alt("Ser Lumen", "PALADIN", { spec = 2 }),
        ["Bark Moss"] = alt("Bark Moss", "DRUID", {}),
    } })
    talPage(ns)
    local page = talPage(ns, "Ser Lumen")
    eq(page.empty:IsShown(), true)
    eq(page.empty:GetText(), "Talents show here once you log in on a Paladin.")
    eq(shownCount(page.trees[1].talents), 0)
    page = talPage(ns, "Bark Moss")
    eq(page.empty:GetText(), "Bark Moss's talents are recorded the next time you log in on them.")
    -- The overview's Spec cell opens their Talents page.
    SlashCmdList.ALTSFOREVER("")
    for _, row in ipairs(overviewRows()) do
        if row.key == "Ser Lumen" then
            local b = row.spaces[1]
            b.scripts.OnClick(b, "LeftButton")
        end
    end
    eq(ns.CharacterWindowShown(), "talents")
    eq(select(2, ns.CharacterWindowShown()), "Ser Lumen")
end)

test("damaged talents are dropped at load", function()
    local ns = wow.load(FILES)
    wow.login({ v = 2, talentTrees = { DRUID = "1,1,0,0,5,501,0,", PALADIN = 5, [3] = "x" },
        chars = { ["Tarn Moon"] = alt("Tarn Moon", "DRUID", { talents = { "1:5", two = "2:1", [2] = 7 } }) } })
    eq(AltsForeverDB.talentTrees.DRUID, "1,1,0,0,5,501,0,")
    eq(AltsForeverDB.talentTrees.PALADIN, nil); eq(AltsForeverDB.talentTrees[3], nil)
    local t = AltsForeverDB.chars["Tarn Moon"].talents
    eq(t[1], "1:5"); eq(t.two, nil); eq(t[2], nil)
    -- A string the page can't read is skipped, not an error.
    AltsForeverDB.talentTrees.DRUID = "nonsense;1,1,0,0,5,501,0,"
    eq(#ns.TalentLayout("DRUID").nodes, 1)
end)

test("a talent placed far right by a slip in the game's data (102800 for 10280) is put back in its tree", function()
    local tree = talTree({ 5, 1, 0, 2, 0, 0, 0 })
    tree[9] = { 102800, 0, 300, y = 1000, max = 1, spell = 509 }
    local ns = talStart(tree)
    local n = ns.TalentLayout("DRUID").byId[9]
    eq(n.tab, 3); eq(n.col, 2)
end)

test("sync carries a character's class tree and spec names to an account with none of that class", function()
    local TREE = "101,1,0,0,5,1234,0,102;102,1,0,1,1,0,0,"
    -- The druid's account sends its druid...
    local ns = wow.load(FILES)
    wow.now = NOW
    wow.login({ v = 2, syncWith = { ["Bob Smith"] = true },
        talentTrees = { DRUID = TREE, MAGE = "9,1,0,0,1,0,0," },
        specArt = { DRUID = { "Balance;136096", "Feral;132115", "Restoration;136041" }, MAGE = { "Arcane;1" } },
        chars = { ["Tarn Moon"] = alt("Tarn Moon", "DRUID", { updated = NOW }) } })
    syncFrom(ns, "Bob Smith", { k = "hello", v = 1, have = {} })
    syncPump()
    syncFrom(ns, "Bob Smith", { k = "want", keys = { "Tarn Moon" } })
    syncPump()
    local sent
    for _, msg in ipairs(syncSent(ns, "Bob Smith")) do
        if msg.k == "char" and msg.key == "Tarn Moon" then sent = msg end
    end
    eq(sent.tt, TREE, "the druid tree, not the mage's")
    eq(sent.sa[3], "Restoration;136041")
    -- ... and a warrior-only account takes it in.
    ns = wow.load(FILES)
    wow.now = NOW
    wow.login({ v = 2, syncWith = { ["Bob Smith"] = true }, talentTrees = { MAGE = "1,1,0,0,1,0,0," },
        specArt = { DRUID = { [2] = "Cat;5" } } })
    eq(ns.TalentLayout("DRUID"), nil, "no druid here yet")
    sent.sa[1] = "Balance;136096"
    syncFrom(ns, "Bob Smith", { k = "hello", v = 1, have = { ["Tarn Moon"] = NOW, ["Ivy Rook"] = NOW } })
    syncPump()
    syncFrom(ns, "Bob Smith", sent)
    eq(ns.db.chars["Tarn Moon"].class, "DRUID")
    local layout = ns.TalentLayout("DRUID")
    assert(layout and layout.byId[101] and layout.byId[102], "the druid tree, learnt by sync")
    eq(ns.SpecArt("DRUID", 3), "Restoration")
    eq(ns.SpecArt("DRUID", 2), "Cat", "ours kept")
    eq(ns.db.talentTrees.MAGE, "1,1,0,0,1,0,0,", "other classes untouched")
    -- Anything not in the shapes Talents.lua writes is left out.
    syncFrom(ns, "Bob Smith", { k = "char", key = "Ivy Rook", c = alt("Ivy Rook", "ROGUE", { updated = NOW }),
        tt = "1,1,0,0,1,0,0,;os.exit()", sa = { "Assassination;abc", [7] = "Combat;1", [3] = "Subtlety;132320" } })
    eq(ns.db.talentTrees.ROGUE, nil)
    eq(ns.SpecArt("ROGUE", 1), nil); eq(ns.SpecArt("ROGUE", 3), "Subtlety")
    eq(ns.db.specArt.ROGUE[7], nil)
end)
