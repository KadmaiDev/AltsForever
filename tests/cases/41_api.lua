-- Tests: the public functions other addons call (API.lua). Loaded by tests/run.lua.

test("AltsForever.Count: before login nil; a non-number item is the caller's mistake", function()
    wow.load(FILES)
    eq(AltsForever.API_VERSION, 3)
    eq(AltsForever.Count(2589), nil, "saved data not loaded yet")
    local ok, err = pcall(AltsForever.Count, "2589")
    eq(ok, false)
    assert(tostring(err):find("itemID must be a number", 1, true), tostring(err))
end)

test("AltsForever.Count: your characters within mail's reach, you first then most, by place", function()
    local saved = rulesetAlts()
    saved.chars["Tarn Moon"].mail = { [2589] = 3 }
    saved.chars["Tarn Moon"].equip = { [2589] = 1 }
    saved.chars["Horde Side"] = alt("Horde Side", "ROGUE", { realm = PVE, faction = "Horde", bags = { [2589] = 50 } })
    saved.chars["None Here"] = alt("None Here", "MAGE", { realm = PVE, bags = { [9001] = 2 } })
    wow.load(FILES)
    wow.now = NOW
    wow.player.realm = PVE
    wow.setBag(0, 16, { { 2589, 1 } })
    wow.login(saved)
    local total, list = AltsForever.Count(2589)
    eq(total, 1 + 14 + 4, "you, Tarn (10 bags, 3 mail, 1 worn) and Old Timer (ruleset unknown: counted); not Grim (PvP) or Horde Side")
    eq(#list, 3, "only characters with any")
    eq(list[1].name, "Aldric"); eq(list[1].you, true); eq(list[1].count, 1); eq(list[1].bags, 1)
    eq(list[2].name, "Tarn Moon"); eq(list[2].you, nil); eq(list[2].count, 14)
    eq(list[2].bags, 10); eq(list[2].bank, 0); eq(list[2].mail, 3); eq(list[2].equip, 1)
    eq(list[3].name, "Old Timer"); eq(list[3].bank, 4); eq(list[3].count, 4)
    -- Nobody has it: 0 and an empty list.
    local none, empty = AltsForever.Count(123456)
    eq(none, 0); eq(#empty, 0)
    -- The caller's to keep: changing it changes nothing of ours.
    list[2].count, list[2].name = 999, "x"
    local again, list2 = AltsForever.Count(2589)
    eq(again, 19); eq(list2[2].name, "Tarn Moon"); eq(list2[2].count, 14)
end)

test("AltsForever.Items: everything Count counts, by place, hidden and out-of-reach characters left out", function()
    wow.load(FILES)
    eq(AltsForever.Items(), nil, "saved data not loaded yet")
    local saved = rulesetAlts()
    saved.chars["Tarn Moon"].mail = { [2589] = 3, bad = 4, [77] = "x", [78] = 0 }
    saved.chars["Tarn Moon"].equip = { [2589] = 1 }
    saved.chars["Horde Side"] = alt("Horde Side", "ROGUE", { realm = PVE, faction = "Horde", bags = { [2589] = 50, [4444] = 1 } })
    saved.chars["Hid Den"] = alt("Hid Den", "MAGE", { realm = PVE, bags = { [2589] = 7, [5555] = 2 } })
    saved.hiddenChars = { ["Hid Den"] = true }
    wow.load(FILES)
    wow.now = NOW
    wow.player.realm = PVE
    wow.setBag(0, 16, { { 2589, 1 } })
    wow.login(saved)
    local items = AltsForever.Items()
    local cloth = items[2589]
    eq(cloth.count, 19); eq(cloth.bags, 11); eq(cloth.bank, 4); eq(cloth.mail, 3); eq(cloth.equip, 1)
    eq(items[4444], nil, "the other faction"); eq(items[5555], nil, "hidden")
    eq(items[77], nil); eq(items[78], nil); eq(items.bad, nil)
    for id, e in pairs(items) do eq((AltsForever.Count(id)), e.count, "the same as Count for " .. id) end
    cloth.count = 999
    eq(AltsForever.Items()[2589].count, 19, "the caller's to change")
end)

test("AltsForever.DataVersion changes when counts may have, so callers can cache", function()
    rulesetStart()
    local v = AltsForever.DataVersion()
    eq(AltsForever.DataVersion(), v, "steady while nothing happens")
    wow.setBag(0, 16, { { 2589, 6 } })
    wow.fire("BAG_UPDATE", 0)
    wow.fire("BAG_UPDATE_DELAYED")
    assert(AltsForever.DataVersion() ~= v, "a bag scan")
    eq((AltsForever.Count(2589)), 6 + 10 + 4)
end)

-- Saved characters for the functions added in version 2: one in reach with gear,
-- professions and reputations, one on the other faction.
local function apiAlts()
    local saved = rulesetAlts()
    local tarn = saved.chars["Tarn Moon"]
    tarn.faction, tarn.updated = "Alliance", NOW - 60
    tarn.gear = { [1] = "|cff1eff00|Hitem:8208::::::::53:1485:::::::::|h[Tough Scorpid Helm]|h|r",
        [16] = "|cff0070dd|Hitem:10823:1900:::::::53:::::::::|h[Vanquisher's Sword]|h|r", [3] = 12, bad = "x" }
    tarn.equip = { [8208] = 1, [10823] = 1 }
    tarn.mail = { [2589] = 3 }
    tarn.profs = { Leatherworking = 251, Skinning = 300, Odd = "x" }
    tarn.profMax = { Leatherworking = 300 }
    tarn.reps = { [76] = 12552, [87] = -19050, bad = 5 }
    saved.profArt = { Leatherworking = "165;136247" }
    saved.chars["Horde Side"] = alt("Horde Side", "ROGUE", { realm = PVE, faction = "Horde", level = 31, bags = { [2589] = 50 } })
    return saved
end

local function apiStart()
    local ns = wow.load(FILES)
    wow.now = NOW
    wow.player.realm = PVE
    wow.setBag(0, 16, { { 2589, 1 } })
    wow.login(apiAlts())
    return ns
end

test("AltsForever.Characters: everyone known, you first then by name, with class, side, level and reach", function()
    wow.load(FILES)
    eq(AltsForever.Characters(), nil, "saved data not loaded yet")
    apiStart()
    local list = AltsForever.Characters()
    local names = {}
    for i, c in ipairs(list) do names[i] = c.name end
    eq(table.concat(names, ", "), "Aldric, Grim Tusk, Horde Side, Old Timer, Tarn Moon")
    eq(list[1].you, true); eq(list[1].reach, true)
    local tarn = list[5]
    eq(tarn.you, nil); eq(tarn.class, "DRUID"); eq(tarn.faction, "Alliance"); eq(tarn.level, 20)
    eq(tarn.seen, NOW - 60); eq(tarn.reach, true)
    eq(list[2].reach, nil, "Grim is on the PvP ruleset")
    eq(list[3].reach, nil, "Horde Side is on the other faction")
    eq(list[3].class, "ROGUE"); eq(list[3].level, 31)
    eq(list[4].reach, true, "ruleset not known yet: counted, as Count does")
    eq(tarn.gear, nil, "the outline only")
    -- The caller's to keep.
    list[5].name = "x"
    eq(AltsForever.Characters()[5].name, "Tarn Moon")
end)

test("AltsForever.Character: gear as item IDs, professions with skill lines, reputations", function()
    wow.load(FILES)
    eq(AltsForever.Character("Tarn Moon"), nil, "saved data not loaded yet")
    apiStart()
    eq(AltsForever.Character("No Body"), nil)
    local ok, err = pcall(AltsForever.Character, 5)
    eq(ok, false)
    assert(tostring(err):find("name must be a string", 1, true), tostring(err))
    local c = AltsForever.Character("Tarn Moon")
    eq(c.name, "Tarn Moon"); eq(c.class, "DRUID"); eq(c.level, 20); eq(c.faction, "Alliance"); eq(c.reach, true)
    eq(c.gear[1], 8208); eq(c.gear[16], 10823, "the item's ID, not its enchant's")
    eq(c.gear[3], nil, "not a link"); eq(c.gear.bad, nil)
    eq(#c.professions, 2, "what isn't a skill is left out")
    eq(c.professions[1].name, "Leatherworking"); eq(c.professions[1].skill, 251)
    eq(c.professions[1].max, 300); eq(c.professions[1].line, 165)
    eq(c.professions[2].name, "Skinning"); eq(c.professions[2].skill, 300); eq(c.professions[2].max, nil)
    eq(c.reputations[76], 12552); eq(c.reputations[87], -19050); eq(c.reputations.bad, nil)
    -- A character with nothing recorded still has the three tables.
    local old = AltsForever.Character("Old Timer")
    eq(next(old.gear), nil); eq(#old.professions, 0); eq(next(old.reputations), nil)
    -- Out of reach is still known.
    eq(AltsForever.Character("Horde Side").level, 31)
    eq(AltsForever.Character("Horde Side").reach, nil)
    -- You, as last scanned.
    eq(AltsForever.Character("Aldric").you, true)
    -- The caller's to keep: changing it changes nothing of ours.
    c.gear[1], c.professions[1].skill = 1, 1
    local again = AltsForever.Character("Tarn Moon")
    eq(again.gear[1], 8208); eq(again.professions[1].skill, 251)
    assert(AltsForeverDB.chars["Tarn Moon"].gear[1]:find("Tough Scorpid Helm", 1, true), "our links untouched")
end)

test("AltsForever.CountOn: one character's count by place, in reach or not", function()
    wow.load(FILES)
    eq(AltsForever.CountOn("Tarn Moon", 2589), nil, "saved data not loaded yet")
    apiStart()
    local have = AltsForever.CountOn("Tarn Moon", 2589)
    eq(have.name, "Tarn Moon"); eq(have.you, nil)
    eq(have.count, 13); eq(have.bags, 10); eq(have.mail, 3); eq(have.bank, 0); eq(have.equip, 0)
    eq(AltsForever.CountOn("Tarn Moon", 8208).equip, 1)
    eq(AltsForever.CountOn("Horde Side", 2589).count, 50, "reach doesn't matter here")
    eq(AltsForever.CountOn("Old Timer", 123456).count, 0, "known, has none")
    eq(AltsForever.CountOn("No Body", 2589), nil, "not known")
    local mine = AltsForever.CountOn("Aldric", 2589)
    eq(mine.you, true); eq(mine.bags, 1)
    local ok, err = pcall(AltsForever.CountOn, "Tarn Moon", "2589")
    eq(ok, false)
    assert(tostring(err):find("itemID must be a number", 1, true), tostring(err))
    ok, err = pcall(AltsForever.CountOn, nil, 2589)
    eq(ok, false)
    assert(tostring(err):find("name must be a string", 1, true), tostring(err))
end)
