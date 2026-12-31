-- Tests: world buffs on each character (WorldBuffs.lua): read from the player's own buffs out
-- of combat, kept as end times, paused while a character is logged out, shown in the
-- overview's World buffs column and row tooltip. Loaded by tests/run.lua.

local HOUR, MIN = 3600, 60
local RALLY, WCB, ZG, SONG = 22888, 16609, 24425, 15366
local BAG = 429959 -- the Cozy Sleeping Bag's Well-Rested

local function buffStart(saved, auras)
    local ns = wow.load(FILES)
    wow.auras = auras or {}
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
    eq(cell:match("|t ([^|]+)$"), "1h 0m", "then the time left on the first to run out")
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
    assert(ns.WorldBuffSortValue("High", high, NOW) < ns.WorldBuffSortValue(ns.charKey, c, NOW))
    eq(ns.WorldBuffSortValue("Low", ns.db.chars.Low, NOW), nil)
end)

test("world buffs: more than four show as +n more; nobody with any = no column", function()
    local ns, c = buffStart()
    SlashCmdList.ALTSFOREVER("")
    eq(ns.ColumnShown("worldbuffs"), false, "nobody has one")
    buffs({ { RALLY, HOUR }, { WCB, HOUR }, { ZG, HOUR }, { SONG, HOUR }, { 22817, HOUR, "Fengus' Ferocity" }, { 22818, HOUR, "Mol'dar's Moxie" } })
    local cell = ns.WorldBuffCell(ns.charKey, c, NOW)
    eq(select(2, cell:gsub("|T", "")), 3, "three icons and the count fit the column")
    eq(cell:match("|t(%+3 [^|]+)$"), "+3 1h 0m")
    eq(ns.AnyWorldBuffs(), true)
    buffs({ { RALLY, HOUR }, { WCB, HOUR }, { ZG, HOUR }, { SONG, HOUR } })
    cell = ns.WorldBuffCell(ns.charKey, c, NOW)
    eq(select(2, cell:gsub("|T", "")), 4, "four: all shown")
    assert(not cell:find("+", 1, true), cell)
end)

test("world buffs: a buff taken just before logging out is kept, even inside another change's second", function()
    local ns, c = buffStart()
    local function added(id, name) return { isFullUpdate = false, addedAuras = { { spellId = id, name = name } } } end
    -- A mage's buff first: read at once, and the next second is a burst.
    wow.auras = { { 1459, "Arcane Intellect", wow.gameTime + HOUR } }
    wow.fire("UNIT_AURA", "player", added(1459, "Arcane Intellect"))
    -- Rallying Cry inside that second, then straight to logout: no timer runs.
    wow.auras[2] = { RALLY, "Rallying Cry of the Dragonslayer", wow.gameTime + 2 * HOUR }
    wow.fire("UNIT_AURA", "player", added(RALLY, "Rallying Cry of the Dragonslayer"))
    wow.fire("PLAYER_LOGOUT")
    eq(AltsForeverDB.chars[ns.charKey].wbuffs[RALLY], NOW + 2 * HOUR, "a world buff is read at once")
    -- Forever's own ID, known by name, too.
    wow.auras[3] = { 990002, "Warchief's Blessing", wow.gameTime + HOUR }
    wow.fire("UNIT_AURA", "player", added(990002, "Warchief's Blessing"))
    eq(c.wbuffs[WCB], NOW + HOUR)
    -- Its removal while one is kept, and an event with no list, are read at once too.
    wow.auras[3] = nil
    wow.fire("UNIT_AURA", "player", { isFullUpdate = false, removedAuraInstanceIDs = { 7 } })
    eq(c.wbuffs[WCB], nil, "a removal")
    wow.auras[2] = nil
    wow.fire("UNIT_AURA", "player")
    eq(c.wbuffs, nil, "no list")
    -- Another buff inside the second waits for the trailing reading.
    runTimers()
    wow.auras[2] = { SONG, "Songflower Serenade", wow.gameTime + HOUR }
    wow.fire("UNIT_AURA", "player", added(1459, "Arcane Intellect")) -- opens a burst, read at once
    eq(c.wbuffs[SONG], NOW + HOUR)
    wow.auras[3] = { 1460, "Something Else", wow.gameTime + HOUR }
    wow.auras[2] = nil
    wow.fire("UNIT_AURA", "player", added(1460, "Something Else"))
    eq(c.wbuffs[SONG], NOW + HOUR, "an unrelated change in the burst: not read yet")
    runTimers()
    eq(c.wbuffs, nil, "read when it settles")
end)

test("world buffs: a short relog keeps a paused buff, though its end time moved under a minute", function()
    local saved = overviewAlts()
    saved.chars.Aldric = alt("Aldric", "MAGE", {})
    local me = saved.chars.Aldric
    -- Logged out 30 s ago with 20 s left: the saved end is already past.
    me.seen = NOW - 30
    me.wbuffs = { [RALLY] = NOW - 10 }
    local ns, c = buffStart(saved, { { RALLY, "Rallying Cry of the Dragonslayer", 1000 + 20 } })
    eq(c.wbuffs[RALLY], NOW + 20, "the first reading takes the end time as read")
    eq(#ns.WorldBuffRows(ns.charKey, c, NOW), 1)
    -- Later readings ignore drift again.
    wow.auras[1][3] = 1000 + 50
    wow.fire("UNIT_AURA", "player")
    eq(c.wbuffs[RALLY], NOW + 20)
end)

test("world buffs: a reading with a secret field changes nothing", function()
    local ns, c = buffStart()
    buffs({ { RALLY, 2 * HOUR } })
    runTimers()
    wow.auras = { { RALLY, "Rallying Cry of the Dragonslayer", wow.SECRET } }
    wow.fire("UNIT_AURA", "player")
    runTimers()
    eq(c.wbuffs[RALLY], NOW + 2 * HOUR, "can't tell whether it's still there: kept")
    wow.auras = { { wow.SECRET, "Rallying Cry of the Dragonslayer", wow.gameTime + HOUR } }
    wow.fire("UNIT_AURA", "player")
    runTimers()
    eq(c.wbuffs[RALLY], NOW + 2 * HOUR)
end)

test("world buffs: an ID the addon doesn't list (a damaged or newer record) shows and counts nothing", function()
    local saved = overviewAlts()
    saved.chars.High.wbuffs = { [99999] = NOW + HOUR }
    local ns = buffStart(saved)
    local high = ns.db.chars.High
    eq(ns.WorldBuffCell("High", high, NOW), "")
    eq(ns.WorldBuffSortValue("High", high, NOW), nil)
    eq(ns.AnyWorldBuffs(), false)
    eq(ns.WorldBuffRows("High", high, NOW), nil)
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

test("world buffs: Might of Stormwind (Forever's own ID) is read, listed after Warchief's Blessing", function()
    local MOS = 460939
    local ns, c = buffStart()
    buffs({ { MOS, HOUR, "Might of Stormwind" }, { RALLY, 2 * HOUR } })
    eq(c.wbuffs[MOS], NOW + HOUR, "kept by its ID")
    local rows = ns.WorldBuffRows(ns.charKey, c, NOW)
    eq(#rows, 2); eq(rows[1][1], RALLY); eq(rows[2][1], MOS)
    buffs({ { WCB, HOUR }, { MOS, HOUR, "Might of Stormwind" } })
    rows = ns.WorldBuffRows(ns.charKey, c, NOW)
    eq(rows[1][1], WCB, "Warchief's Blessing first"); eq(rows[2][1], MOS)
end)

-- Peer review, 2026-12-22: auras can stay secret a moment after the fight, with nothing after.
test("world buffs: a reading the game refuses out of combat is tried again, a few times", function()
    local ns, c = buffStart()
    wow.inCombat = true
    wow.auras = { { RALLY, "Rallying Cry of the Dragonslayer", wow.gameTime + HOUR, 1 } }
    wow.fire("UNIT_AURA", "player")
    runTimers()
    wow.timers = {}
    wow.inCombat = nil
    wow.aurasFail = true
    wow.fire("PLAYER_REGEN_ENABLED")
    eq(c.wbuffs, nil)
    eq(#wow.timers, 2, "the burst's own second look, and one more try")
    wow.aurasFail = nil
    runTimers()
    eq(c.wbuffs[RALLY], NOW + HOUR)
    -- Never readable: left alone after five, until something changes again.
    wow.timers = {}
    wow.aurasFail = true
    wow.fire("PLAYER_ENTERING_WORLD")
    for _ = 1, 20 do runTimers() end
    eq(#wow.timers, 0)
    wow.aurasFail = nil
end)

-- A player's request, 2026-12-30.
test("world buffs: the Cozy Sleeping Bag's Well-Rested is kept with them, known by its ID alone", function()
    local ns, c = buffStart()
    wow.spellNames[BAG] = "Well-Rested"
    buffs({ { BAG, 2 * HOUR } })
    eq(c.wbuffs[BAG], NOW + 2 * HOUR)
    eq(ns.AnyWorldBuffs(), true, "enough for the column to show itself")
    local lines = ns.WorldBuffLines(ns.charKey, c, NOW)
    eq(#lines, 1)
    assert(lines[1][1]:find("Well-Rested", 1, true), lines[1][1])
    eq(lines[1][2], "2h 0m")
    -- After the world buffs proper.
    buffs({ { BAG, HOUR }, { SONG, HOUR } })
    local rows = ns.WorldBuffRows(ns.charKey, c, NOW)
    eq(rows[1][1], SONG); eq(rows[2][1], BAG)
    -- Another buff of the same name (Legacy's Well Rested, in some language) isn't it.
    buffs({ { 1225478, HOUR, "Well-Rested" } })
    eq(c.wbuffs, nil)
end)

test("world buffs: the column's time is the first to run out, counts down, and sorts equal counts", function()
    local saved = overviewAlts()
    saved.chars.High.seen, saved.chars.Low.seen = NOW - HOUR, NOW - HOUR
    saved.chars.High.wbuffs = { [BAG] = NOW - HOUR + 20 * MIN }
    saved.chars.Low.wbuffs = { [BAG] = NOW - HOUR + 90 * MIN }
    local ns, c = buffStart(saved)
    buffs({ { RALLY, 2 * HOUR }, { BAG, 50 * MIN } })
    local function said() return ns.WorldBuffCell(ns.charKey, c, wow.now):match("|t ([^|]+)$") end
    eq(said(), "50 min", "Well-Rested ends before Rallying Cry")
    wow.now = NOW + 49 * MIN + 30
    eq(said(), "1 min")
    wow.now = NOW + 51 * MIN
    eq(said(), "1h 9m", "gone: Rallying Cry's time")
    -- Logged out: what they had when they left, however long ago.
    local high, low = ns.db.chars.High, ns.db.chars.Low
    eq(ns.WorldBuffCell("High", high, NOW + 9 * HOUR):match("|t ([^|]+)$"), "20 min")
    -- One buff each: the longest left first; two buffs go before either.
    local v = ns.WorldBuffSortValue
    assert(v("Low", low, NOW) < v("High", high, NOW))
    assert(v(ns.charKey, c, NOW) < v("Low", low, NOW))
    -- A damaged end time years away still counts as one buff.
    high.wbuffs[BAG] = NOW + 1e12
    assert(v(ns.charKey, c, NOW) < v("High", high, NOW))
    assert(v("High", high, NOW) < v("Low", low, NOW))
end)

test("world buffs: the open overview keeps your own buff's time current", function()
    local ns = buffStart()
    buffs({ { BAG, 2 * HOUR } })
    SlashCmdList.ALTSFOREVER("")
    local function said() return rowOfKey(ns.charKey).cells[21].text:match("|t ([^|]+)$") end
    eq(said(), "2h 0m")
    wow.now = NOW + 60
    wow.gameTime = wow.gameTime + 60
    runTimers()
    eq(said(), "1h 59m")
end)
