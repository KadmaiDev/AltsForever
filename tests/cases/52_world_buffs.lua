-- Tests: world buffs on each character (WorldBuffs.lua): read from the player's own buffs out
-- of combat, kept as end times, paused while a character is logged out, shown in the
-- overview's World buffs column and row tooltip. Loaded by tests/run.lua.

local HOUR, MIN = 3600, 60
local RALLY, WCB, ZG, SONG = 22888, 16609, 24425, 15366

local function buffStart(saved)
    local ns = wow.load(FILES)
    wow.now = NOW
    wow.spellNames[RALLY] = "Rallying Cry of the Dragonslayer"
    wow.spellNames[WCB] = "Warchief's Blessing"
    wow.spellNames[ZG] = "Spirit of Zandalar"
    wow.spellNames[SONG] = "Songflower Serenade"
    wow.login(saved or overviewAlts())
    runTimers()
    return ns, ns.char
end

-- Gives the player buffs { id, seconds left[, name] } and lets the addon read them.
local function buffs(list)
    wow.auras = {}
    for i, b in ipairs(list) do
        wow.auras[i] = { b[1], b[3] or wow.spellNames[b[1]] or "Other", wow.gameTime + b[2], 136000 + i }
    end
    wow.fire("UNIT_AURA", "player")
    runTimers()
end

local function rowOfKey(key)
    for _, r in ipairs(overviewRows()) do
        if r.key == key then return r end
    end
end

local function hoverLines(frame)
    frame.scripts.OnEnter(frame)
    local out = {}
    for _, l in ipairs(GameTooltip.lines) do out[#out + 1] = table.concat(l, " = ") end
    return table.concat(out, " | ")
end

test("world buffs: read from the player's buffs, only the known ones, kept as end times", function()
    local ns, c = buffStart()
    eq(c.wbuffs, nil, "none yet")
    buffs({ { RALLY, 2 * HOUR }, { 12345, HOUR, "Arcane Intellect" }, { WCB, HOUR } })
    eq(c.wbuffs[RALLY], NOW + 2 * HOUR)
    eq(c.wbuffs[WCB], NOW + HOUR)
    eq(c.wbuffs[12345], nil, "not a world buff")
    -- Forever may give a buff its own ID: known by its name in the client's language too.
    buffs({ { 990001, 90 * MIN, "Rallying Cry of the Dragonslayer" } })
    eq(c.wbuffs[RALLY], NOW + 90 * MIN, "by name")
    eq(c.wbuffs[WCB], nil, "gone when the buff goes")
    buffs({})
    eq(c.wbuffs, nil, "none left: nothing kept")
end)

test("world buffs: never read in combat or while auras are secret; read when the fight ends", function()
    local ns, c = buffStart()
    buffs({ { RALLY, 2 * HOUR } })
    wow.inCombat = true
    buffs({})
    eq(c.wbuffs[RALLY], NOW + 2 * HOUR, "in combat: kept as it was")
    wow.inCombat = nil
    wow.fire("PLAYER_REGEN_ENABLED")
    runTimers()
    eq(c.wbuffs, nil, "read once the fight is over")
    buffs({ { RALLY, 2 * HOUR } })
    wow.aurasFail = true
    buffs({})
    eq(c.wbuffs[RALLY], NOW + 2 * HOUR, "a call that throws changes nothing")
    wow.aurasFail = nil
end)

test("world buffs: a small drift isn't a change; a new reading is", function()
    local ns, c = buffStart()
    buffs({ { RALLY, 2 * HOUR } })
    wow.now = NOW + 30
    buffs({ { RALLY, 2 * HOUR } }) -- game time didn't move with the clock: 30 s later on paper
    eq(c.wbuffs[RALLY], NOW + 2 * HOUR, "within a minute: kept")
    wow.now = NOW
    buffs({ { RALLY, 3 * HOUR } })
    eq(c.wbuffs[RALLY], NOW + 3 * HOUR)
end)

test("world buffs: an offline character's time stops at logout; the overview column and tooltips", function()
    local saved = overviewAlts()
    -- High logged out 3 hours ago with Rallying Cry ending 2 hours after that and
    -- Songflower already used up: still 2 hours left, as the timer stops offline.
    saved.chars.High.seen = NOW - 3 * HOUR
    saved.chars.High.wbuffs = { [RALLY] = NOW - HOUR, [SONG] = NOW - 3 * HOUR - MIN, [ZG] = NOW - 2 * HOUR }
    local ns, c = buffStart(saved)
    local high = ns.db.chars.High
    local rows = ns.WorldBuffRows("High", high, NOW)
    eq(#rows, 2, "the used-up one left out")
    eq(rows[1][1], RALLY); eq(rows[1][2], 2 * HOUR)
    eq(rows[2][1], ZG); eq(rows[2][2], HOUR)
    eq(ns.WorldBuffTime(2 * HOUR), "2h 0m")
    eq(ns.WorldBuffTime(14 * MIN + 1), "15 min")
    -- The column shows itself only once someone has one: High has.
    SlashCmdList.ALTSFOREVER("")
    eq(ns.ColumnShown("worldbuffs"), true)
    local row = rowOfKey("High")
    local cell = row.cells[21].text
    assert(cell:find("|T", 1, true) and select(2, cell:gsub("|T", "")) == 2, cell)
    eq(rowOfKey(ns.charKey).cells[21].text, "", "you have none")
    -- Pointing at the cell lists each buff and says the time is paused.
    local b
    for _, s in ipairs(row.spaces) do
        if s.which == "worldbuffs" then b = s end
    end
    local tip = hoverLines(b)
    assert(tip:find("Rallying Cry of the Dragonslayer = 2h 0m", 1, true), tip)
    assert(tip:find("Spirit of Zandalar = 1h 0m", 1, true), tip)
    assert(tip:find("stop counting down while logged out", 1, true), tip)
    -- The row tooltip too.
    tip = hoverLines(row)
    assert(tip:find("Rallying Cry of the Dragonslayer = 2h 0m", 1, true), tip)
    -- Yours count down, without the note.
    buffs({ { WCB, 40 * MIN } })
    tip = hoverLines(rowOfKey(ns.charKey))
    assert(tip:find("Warchief's Blessing = 40 min", 1, true), tip)
    assert(not tip:find("stop counting down", 1, true), tip)
    eq(ns.WorldBuffsChangeIn(NOW), 60, "the open overview looks again within a minute")
    -- Sorted by how many: High (2) before you (1); nobody else.
    eq(ns.WorldBuffSortValue("High", high, NOW), -2)
    eq(ns.WorldBuffSortValue(ns.charKey, c, NOW), -1)
    eq(ns.WorldBuffSortValue("Low", ns.db.chars.Low, NOW), nil)
end)

test("world buffs: more than four show as +n more; nobody with any = no column", function()
    local ns, c = buffStart()
    SlashCmdList.ALTSFOREVER("")
    eq(ns.ColumnShown("worldbuffs"), false, "nobody has one")
    buffs({ { RALLY, HOUR }, { WCB, HOUR }, { ZG, HOUR }, { SONG, HOUR }, { 22817, HOUR, "Fengus' Ferocity" }, { 22818, HOUR, "Mol'dar's Moxie" } })
    local cell = ns.WorldBuffCell(ns.charKey, c, NOW)
    eq(select(2, cell:gsub("|T", "")), 4)
    assert(cell:find("+2 more", 1, true), cell)
    eq(ns.AnyWorldBuffs(), true)
end)

test("world buffs: a damaged save keeps only number -> number", function()
    local saved = overviewAlts()
    saved.chars.High.wbuffs = { [RALLY] = NOW, bad = 5, [WCB] = "soon" }
    saved.chars.Low.wbuffs = { x = "y" }
    saved.chars.Far.wbuffs = "nope"
    local ns = buffStart(saved)
    eq(ns.db.chars.High.wbuffs[RALLY], NOW)
    eq(ns.db.chars.High.wbuffs.bad, nil); eq(ns.db.chars.High.wbuffs[WCB], nil)
    eq(ns.db.chars.Low.wbuffs, nil, "nothing left: dropped")
    eq(ns.db.chars.Far.wbuffs, nil)
end)
