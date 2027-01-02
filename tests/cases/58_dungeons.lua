-- Tests: dungeon quests per character (Dungeons.lua; two players' requests, 2026-12-29 and
-- 2027-01-02). Loaded by tests/run.lua.

local RFC = { 5723, 5722, 5724, 5725, 5728, 5761 } -- Ragefire Chasm, Horde only
local TICK = "|TInterface\\RaidFrame\\ReadyCheck-Ready:14:14|t"
local GREY, YELLOW = "|cff9d9d9d", "|cffffd100"

local function set(...)
    local t = {}
    for _, id in ipairs({ ... }) do t[id] = true end
    return t
end

-- Logged in on a level 20 Horde hunter; the game's answers as given.
local function duStart(saved, level)
    local ns = wow.load(FILES)
    wow.player = { name = wow.player.name, class = "HUNTER", faction = "Horde", race = 2 }
    wow.stats.level = level or 20
    wow.login(saved)
    return ns
end

local function dungeon(ns, name)
    for _, d in ipairs(ns.DungeonList()) do if d[2] == name then return d end end
    error("no dungeon " .. name)
end

local function window() return AltsForeverDungeonsFrame end

-- The rows as shown: "name | cell | cell", a line of names as "= name, name".
local function rowsShown()
    local out = {}
    for _, row in ipairs(window().rows) do
        if row:IsShown() then
            local parts = {}
            if row.dungeon or row.quest then
                parts[1] = row.name.text
                for _, b in ipairs(row.cells) do if b:IsShown() then parts[#parts + 1] = b.text.text end end
                out[#out + 1] = table.concat(parts, " | ")
            else
                for _, fs in ipairs(row.names) do if fs:IsShown() then parts[#parts + 1] = fs.text end end
                out[#out + 1] = "= " .. table.concat(parts, ", ")
            end
        end
    end
    return out
end

local function rowNamed(name)
    for _, row in ipairs(window().rows) do
        if row:IsShown() and row.name.text:find(name, 1, true) then return row end
    end
    error("no row for " .. name)
end

local function hover(f) f.scripts.OnEnter(f) return tipLines() end

test("dungeons: every quest in the list is one dungeon's own, and reads as it should", function()
    local ns = duStart()
    local list = ns.DungeonList()
    eq(#list, 28)
    local n = 0
    for i, d in ipairs(list) do
        local seen = {}
        assert(type(d[1]) == "number" and d[3] <= d[4], d[2])
        assert(i == 1 or d[3] >= list[i - 1][3] or d[2] == "Dire Maul", d[2] .. " out of order")
        assert(#d.quests > 0, d[2])
        for _, id in ipairs(d.quests) do
            assert(not seen[id], d[2] .. ": " .. id .. " twice")
            seen[id], n = true, n + 1
        end
    end
    eq(n, 319)
    -- The player's own example: Hall of Thanes 5, Ruins of Lordaeron 4, the Deadmines 7.
    local ally = alt("Ann", "MAGE", { faction = "Alliance", quests = ";;;1" })
    for name, all in pairs({ ["Hall of Thanes"] = 5, ["Ruins of Lordaeron"] = 4, ["The Deadmines"] = 7 }) do
        eq(select(2, ns.DungeonCount(ally, dungeon(ns, name))), all, name)
    end
end)

test("dungeons: only quests of the character's faction, class and race count", function()
    local ns = duStart()
    local function all(class, faction, name, quests)
        local _, n = ns.DungeonCount(alt("X", class, { faction = faction, quests = quests or ";;;1" }), dungeon(ns, name))
        return n
    end
    eq(all("HUNTER", "Horde", "Ragefire Chasm"), 6); eq(all("HUNTER", "Alliance", "Ragefire Chasm"), 0)
    eq(all("WARLOCK", "Horde", "Shadowfang Keep"), 4, "and the warlock's"); eq(all("MAGE", "Horde", "Shadowfang Keep"), 3)
    eq(all("PALADIN", "Alliance", "The Deadmines"), 8)
    eq(all("PALADIN", "Alliance", "The Deadmines", ";;1654;1"), 7, "a race it isn't offered to")
    eq(ns.QuestState(alt("X", "MAGE", { faction = "Horde" }), 214), nil, "the other faction's")
    eq(ns.QuestState(alt("X", "MAGE", { faction = "Horde" }), 5723), "?", "not read yet")
end)

test("dungeons: read a few seconds after login, with quests finished long ago", function()
    local ns = wow.load(FILES)
    wow.player.class, wow.player.faction, wow.player.race = "HUNTER", "Horde", 2
    wow.questsDone = set(5723, 5722, 914, 214, 12345) -- 214 the other faction's, 12345 no dungeon's
    wow.questsOn = set(5724, 777)
    wow.login(nil)
    eq(ns.char.quests, nil, "not in the login rush")
    runTimers()
    eq(ns.char.quests, "5723,5722,914;5724;;1")
    eq(ns.QuestState(ns.char, 5723), "done"); eq(ns.QuestState(ns.char, 5724), "on"); eq(ns.QuestState(ns.char, 5725), "no")
    local have, all, on = ns.DungeonCount(ns.char, dungeon(ns, "Ragefire Chasm"))
    eq(have, 2); eq(all, 6); eq(on, 1)
end)

test("dungeons: a race's own quests are left out for the others", function()
    local function read(race, class, faction)
        local ns = wow.load(FILES)
        wow.player.class, wow.player.faction, wow.player.race = class, faction, race
        wow.stats.level = 1
        wow.login(nil)
        runTimers()
        return ns.char.quests
    end
    eq(read(1, "PALADIN", "Alliance"), ";;;1", "a human paladin has both of theirs")
    eq(read(4, "PALADIN", "Alliance"), ";;1654,8418;1")
    eq(read(5, "PALADIN", "Horde"), ";;1049;1", "an Undead one the sword, not the Compendium")
    eq(read(2, "PALADIN", "Horde"), ";;95036;1")
    eq(read(nil, "PALADIN", "Horde"), ";;;1", "a race the client doesn't say: nothing left out")
end)

test("dungeons: picked up, handed in and dropped quests are read a moment later, once for a burst", function()
    local ns = duStart()
    wow.questsDone = {}
    runTimers()
    eq(ns.char.quests, nil, "a level 20 with no quest finished at all: the game hasn't said yet")
    wow.questsDone, wow.timers = set(5), {}
    wow.fire("QUEST_ACCEPTED", 777)
    eq(#wow.timers, 0, "no dungeon's quest")
    wow.questsOn = set(5723)
    wow.fire("QUEST_ACCEPTED", 5723); wow.fire("QUEST_ACCEPTED", 5724)
    eq(#wow.timers, 1, "one reading")
    wow.questsOn[5724] = true
    runTimers()
    eq(ns.char.quests, ";5723,5724;;1")
    -- Handed in: counted though the game's list is a moment behind, and it stays so.
    wow.questsOn[5723] = nil
    wow.fire("QUEST_TURNED_IN", 5723, 100, 0); wow.fire("QUEST_REMOVED", 5723, false)
    runTimers()
    eq(ns.char.quests, "5723;5724;;1")
    -- Dropped.
    wow.questsOn[5724] = nil
    wow.fire("QUEST_REMOVED", 5724, false)
    runTimers()
    eq(ns.char.quests, "5723;;;1")
end)

test("dungeons: what was read is never lost to a game that hasn't its list yet", function()
    local saved = { v = 2, chars = { ["Aldric"] = alt("Aldric", "HUNTER", { faction = "Horde", quests = "5723;5724;;1" }) } }
    local ns = duStart(saved)
    wow.questsDone, wow.noQuests = set(5723), true
    runTimers()
    eq(ns.char.quests, "5723;5724;;1", "kept")
    -- One handed in before the list is there: still kept, and both counted once it is.
    wow.fire("QUEST_TURNED_IN", 5722, 100, 0)
    runTimers()
    eq(ns.char.quests, "5723;5724;;1", "not replaced by the one just handed in")
    wow.noQuests = nil
    wow.questsOn = set(5724)
    wow.fire("QUEST_REMOVED", 5722, false)
    runTimers()
    eq(ns.char.quests, "5723,5722;5724;;1")
end)

test("dungeons: asked again while the game has no answer, and when the window opens", function()
    -- By itself: no dungeon quest picked up or handed in.
    local ns = duStart()
    wow.questsDone, wow.noQuests = set(5723), true
    runTimers()
    eq(ns.char.quests, nil)
    runTimers()
    eq(ns.char.quests, nil)
    wow.noQuests = nil
    runTimers()
    eq(ns.char.quests, "5723;;;1")
    runTimers()
    wow.timers = {}
    -- Five times at most.
    ns = duStart()
    wow.questsDone, wow.noQuests = set(5723), true
    for _ = 1, 20 do runTimers() end
    eq(#wow.timers, 0, "given up")
    wow.noQuests = nil
    SlashCmdList.ALTSFOREVER("dungeons")
    eq(ns.char.quests, "5723;;;1", "read as the window opens")
    eq(rowNamed("Ragefire").cells[1].text.text, "1/6")
end)

test("dungeons: a new character under a forgotten one's name starts afresh", function()
    local ns = duStart({ v = 2, chars = { ["Aldric"] = alt("Aldric", "HUNTER", { faction = "Horde", quests = "5723;5724;;1" }) } })
    -- Other quests finished, none of these: a new character under the same name.
    wow.questsDone = set(5)
    runTimers()
    eq(ns.char.quests, ";;;1")
end)

test("dungeons: a beginner with nothing finished is read as such; secrets change nothing", function()
    local ns = duStart(nil, 3)
    wow.questsDone = {}
    runTimers()
    eq(ns.char.quests, ";;;1")
    wow.questsDone = set(5723)
    local real = C_QuestLog.IsOnQuest
    C_QuestLog.IsOnQuest = function() return wow.SECRET end
    wow.fire("QUEST_ACCEPTED", 5723)
    runTimers()
    eq(ns.char.quests, ";;;1")
    C_QuestLog.IsOnQuest, wow.timers = real, {}
    wow.fire("QUEST_ACCEPTED", wow.SECRET)
    wow.fire("QUEST_TURNED_IN", wow.SECRET)
    eq(#wow.timers, 0)
    wow.fire("QUEST_ACCEPTED", 5723)
    runTimers()
    eq(ns.char.quests, "5723;;;1")
end)

test("dungeons: a client without the quest calls just has nothing to show", function()
    local ns = wow.load(FILES)
    C_QuestLog, C_Map = nil, nil
    wow.login(nil)
    runTimers()
    eq(ns.char.quests, nil)
    SlashCmdList.ALTSFOREVER("dungeons")
    eq(window():IsShown(), true)
    window().rows[1].scripts.OnClick(window().rows[1])
    assert(rowsShown()[1]:find("^#%d+ | "), rowsShown()[1])
end)

test("dungeons: a damaged record is dropped and read again", function()
    local function kept(v)
        duStart({ v = 2, chars = { ["Tarn Moon"] = alt("Tarn Moon", "DRUID", { quests = v }) } })
        return AltsForeverDB.chars["Tarn Moon"].quests
    end
    eq(kept("5723,5722;;;1"), "5723,5722;;;1"); eq(kept(";;;1"), ";;;1"); eq(kept(";;1654;12"), ";;1654;12")
    for _, bad in ipairs({ "5723", "a;b;c;1", "5723;;;", "", 5 }) do eq(kept(bad), nil, tostring(bad)) end
end)

-- Four characters, in the overview's order: Aldric (you, Horde), Brak with Ragefire done, Dorn
-- too low, then Cora, on the Alliance and never read.
local function four()
    return { v = 2, chars = {
        ["Aldric"] = alt("Aldric", "HUNTER", { faction = "Horde" }),
        ["Brak Stone"] = alt("Brak Stone", "WARRIOR", { faction = "Horde", level = 30, quests = table.concat(RFC, ",") .. ",914;962;;1" }),
        ["Cora Vale"] = alt("Cora Vale", "MAGE", { faction = "Alliance", level = 18 }),
        ["Dorn Ash"] = alt("Dorn Ash", "WARLOCK", { faction = "Horde", level = 5, quests = ";;;1" }),
    } }
end

local function opened()
    local ns = duStart(four())
    wow.questsDone = set(5723, 5722)
    wow.questsOn = set(914)
    runTimers()
    SlashCmdList.ALTSFOREVER("dungeons")
    return ns
end

test("dungeons window: dungeons down, characters across; click opens one's quests, Back returns", function()
    opened()
    local f = window()
    eq(f:IsShown(), true)
    eq(f.names.texts[1].text, "[HUNTER]Aldric"); eq(f.names.texts[2].text, "[WARRIOR]Brak")
    eq(f.names.texts[3].text, "[WARLOCK]Dorn"); eq(f.names.texts[4].text, "[MAGE]Cora", "as the overview has them")
    local r = rowsShown()
    eq(#r, 28, "every dungeon has something for one of them")
    eq(r[1], "Ragefire Chasm | 2/6 | " .. TICK .. " | " .. GREY .. "0/6|r | ")
    eq(rowNamed("Ragefire").levels.text, GREY .. "13-18|r")
    eq(rowNamed("Hall of Thanes").cells[4].text.text, GREY .. "?|r", "never read")
    eq(rowNamed("The Stockade").cells[1].text.text, "", "nothing there for the Horde")
    eq(rowNamed("Wailing").cells[1].text.text, YELLOW .. "0/7|r", "one in the quest log")
    eq(rowNamed("Wailing").cells[2].text.text, YELLOW .. "1/7|r")
    eq(f.back:IsShown(), false); eq(f.hint:IsShown(), true)

    wow.questTitles = { [5723] = "Testing an Enemy's Strength" }
    local row = rowNamed("Ragefire")
    row.cells[2].scripts.OnClick(row.cells[2])
    r = rowsShown()
    eq(#r, 6)
    eq(r[1], "Testing an Enemy's Strength" .. GREY .. " (Horde)|r | " .. TICK .. " | " .. TICK .. " | " .. GREY .. "To do|r | ")
    assert(r[3]:find("^#5724"), "a number until the game has the name")
    assert(f.heading.text:find("Ragefire Chasm", 1, true)); eq(f.back:IsShown(), true); eq(f.hint:IsShown(), false)
    row = rowNamed("Testing")
    row.scripts.OnClick(row) -- a quest: nothing to open
    eq(#rowsShown(), 6)
    f.back.scripts.OnClick(f.back)
    eq(#rowsShown(), 28)
    -- The row itself opens it too, and a class's quest names the class.
    row = rowNamed("Shadowfang")
    row.scripts.OnClick(row)
    assert(rowNamed("#1740").name.text:find("(Warlock)", 1, true) or rowNamed("#1740").name.text:find("(WARLOCK)", 1, true), rowNamed("#1740").name.text)
    eq(rowNamed("#1740").cells[1].text.text, "", "not a hunter's")
    eq(rowNamed("#1740").cells[3].text.text, GREY .. "To do|r")
    -- Closed and opened: the dungeons again.
    SlashCmdList.ALTSFOREVER("dungeons")
    eq(f:IsShown(), false)
    SlashCmdList.ALTSFOREVER("dungeon")
    eq(#rowsShown(), 28)
end)

test("dungeons window: quest names arriving late fill in, once for a burst, under the mouse too", function()
    opened()
    local row = rowNamed("Ragefire")
    row.scripts.OnClick(row)
    eq(#wow.questAsks, 6, "each asked for once"); wow.timers = {}
    local lines = hover(rowNamed("#5724"))
    assert(lines[1]:find("#5724", 1, true), lines[1])
    eq(#wow.questAsks, 6)
    wow.questTitles = { [5723] = "First", [5724] = "Second" }
    wow.fire("QUEST_DATA_LOAD_RESULT", 999, true)
    eq(#wow.timers, 0, "somebody else's quest")
    wow.fire("QUEST_DATA_LOAD_RESULT", 5723, true); wow.fire("QUEST_DATA_LOAD_RESULT", 5724, true)
    eq(#wow.timers, 1)
    runTimers()
    assert(rowsShown()[1]:find("^First"), rowsShown()[1])
    assert(tipLines()[1]:find("^Second"), tipLines()[1])
    -- After it's closed nothing happens.
    window():Hide()
    wow.fire("QUEST_DATA_LOAD_RESULT", 5725, true)
    eq(#wow.timers, 0)
end)

test("dungeons window: pointing at a cell lists that character's quests, at a quest everyone's", function()
    opened()
    wow.questTitles = { [5723] = "First" }
    local row = rowNamed("Ragefire")
    local lines = hover(row.cells[1])
    eq(row.highlightLocked, true, "the whole row lit")
    assert(lines[1]:find("Ragefire Chasm = 13-18", 1, true), lines[1])
    assert(lines[2]:find("Aldric", 1, true) and lines[2]:find("2/6", 1, true), lines[2])
    assert(lines[3]:find("First = |cff1eff00Done|r", 1, true), lines[3])
    eq(#lines, 2 + 6)
    assert(lines[5]:find("#5724 = " .. GREY .. "To do|r", 1, true), lines[5])
    assert(hasLine(hover(rowNamed("Wailing").cells[1]), "#914 = " .. YELLOW .. "On it|r"))
    row.cells[1].scripts.OnLeave(row.cells[1])
    eq(row.highlightLocked, false)
    assert(hasLine(hover(rowNamed("Hall of Thanes").cells[4]), "Log in on them once"))
    assert(hasLine(hover(rowNamed("The Stockade").cells[1]), "No quests here for them."))
    assert(hasLine(hover(row.cells[3]), "Level 5"), "too low")
    assert(not hasLine(hover(row.cells[2]), "Level 30"))
    assert(hasLine(hover(row), "Click to see its quests."))
    row.scripts.OnClick(row)
    lines = tipLines()
    assert(lines[1]:find("^First"), "the tooltip follows the page: " .. lines[1])
    assert(lines[2]:find("Aldric", 1, true) and lines[2]:find("Done", 1, true), lines[2])
    eq(#lines, 4, "nothing for the Alliance's")
end)

test("dungeons window: kept current while open; forgotten and hidden characters leave it", function()
    local ns = opened()
    wow.questsDone[5724] = true
    wow.fire("QUEST_TURNED_IN", 5724, 1, 1)
    runTimers()
    eq(rowNamed("Ragefire").cells[1].text.text, "3/6")
    ns.SetCharHidden("Dorn Ash", true)
    eq(rowNamed("Ragefire").cells[3].text.text, "", "Cora's now"); eq(rowNamed("Ragefire").cells[4]:IsShown(), false)
    eq(window().names.texts[4]:IsShown(), false)
    -- The only one a dungeon's quests are for, forgotten with it open: back to the dungeons.
    local row = rowNamed("The Stockade")
    row.scripts.OnClick(row)
    hover(window().rows[5])
    eq(#rowsShown(), 6)
    ns.ForgetCharacter("Cora Vale")
    eq(window().back:IsShown(), false)
    eq(rowNamed("Ragefire") ~= nil, true)
    for _, line in ipairs(rowsShown()) do assert(not line:find("The Stockade", 1, true), "nobody's now") end
end)

test("dungeons window: the game's own dungeon names, in the player's language", function()
    local ns = opened()
    wow.areas = { [2437] = "Der Flammenschlund", [718] = "" }
    ns.DungeonsChanged()
    assert(rowsShown()[1]:find("^Der Flammenschlund"), rowsShown()[1])
    eq(rowNamed("Wailing Caverns") ~= nil, true, "English where it has none")
end)

test("dungeons window: never bigger than the screen; characters in blocks, rows in pages", function()
    local saved = four()
    for i = 1, 20 do
        local key = ("Alt%02d"):format(i)
        saved.chars[key] = alt(key, "MAGE", { faction = "Horde", level = 30, quests = "5723;;;1" })
    end
    local ns = duStart(saved)
    UIParent.width, UIParent.height = 1280, 720
    SlashCmdList.ALTSFOREVER("dungeons")
    local f = window()
    eq(f.width <= 1280, true, "fits across: " .. f.width); eq(f.height <= 720, true, "fits down: " .. f.height)
    eq(f.down:IsShown(), true)
    assert(f.footer.text:find("of 57", 1, true), "28 dungeons twice and a line of names: " .. f.footer.text)
    local names, pages = {}, 0
    local function collect()
        for _, fs in ipairs(f.names.texts) do if fs:IsShown() then names[fs.text] = true end end
        for _, line in ipairs(rowsShown()) do
            for name in line:gmatch("%[%u+%]%w+") do names[name] = true end
        end
        pages = pages + 1
    end
    collect()
    while f.down:IsEnabled() and pages < 10 do f.down.scripts.OnClick(f.down) collect() end
    local n = 0
    for _ in pairs(names) do n = n + 1 end
    eq(n, 24, "everyone somewhere")
    eq(f.height <= 720, true)
    f.scripts.OnMouseWheel(f, 1)
    eq(f.down:IsEnabled(), true, "the wheel scrolls back")
    -- On a short screen a page can start with the line of names: shown once, above the rows,
    -- and the tooltip of the row it took the place of goes.
    UIParent.height = 400
    ns.DungeonsChanged()
    f.scripts.OnMouseWheel(f, 100)
    eq(f.up:IsEnabled(), false)
    hover(f.rows[1])
    f.scripts.OnMouseWheel(f, -28 / 3) -- three rows a notch
    eq(f.rows[1].dungeon, nil, "the line of names")
    for _, fs in ipairs(f.rows[1].names) do eq(fs:IsShown(), false) end
    eq(f.names.texts[1].text, "[MAGE]Alt15", "the second block's")
    eq(f.rows[1].highlightLocked, false); eq(GameTooltip:IsShown(), false)
    f.scripts.OnMouseWheel(f, 1)
    eq(f.rows[4].names[1]:IsShown(), true, "between the blocks")
    -- Page by page, down and up again: every row comes by, though a page with the line of
    -- names holds fewer.
    local function shown() return f.footer.text:match("(%d+)%-(%d+) of 57") end
    f.scripts.OnMouseWheel(f, 100)
    local a, b = shown()
    while f.down:IsEnabled() do
        f.down.scripts.OnClick(f.down)
        local from, to = shown()
        assert(tonumber(from) <= b + 1, "down from " .. a .. "-" .. b .. " to " .. from .. "-" .. to)
        a, b = from, to
    end
    eq(tonumber(b), 57)
    while f.up:IsEnabled() do
        f.up.scripts.OnClick(f.up)
        local from, to = shown()
        assert(tonumber(from) < tonumber(a) and tonumber(to) >= a - 1, "up from " .. a .. "-" .. b .. " to " .. from .. "-" .. to)
        a, b = from, to
    end
    eq(tonumber(a), 1)
    UIParent.height = 720
    -- 300% on the same screen, chosen while it's open: drawn smaller, just enough to fit.
    ns.SetWindowScale(3)
    eq(f.scale < 3 and f.width * f.scale <= 1280 and f.height * f.scale <= 720, true, f.width * f.scale .. " x " .. f.height * f.scale)
    -- A smaller screen, or another UI scale.
    UIParent.width, UIParent.height = 800, 600
    wow.fire("DISPLAY_SIZE_CHANGED")
    eq(f.width * f.scale <= 800 and f.height * f.scale <= 600, true, f.width * f.scale .. " x " .. f.height * f.scale)
    UIParent.width, UIParent.height = 700, 500
    wow.fire("UI_SCALE_CHANGED")
    eq(f.width * f.scale <= 700 and f.height * f.scale <= 500, true, f.width * f.scale .. " x " .. f.height * f.scale)
    f:Hide()
    local fills = f.width
    UIParent.width, UIParent.height = 1280, 720
    wow.fire("UI_SCALE_CHANGED")
    eq(f.width, fills, "closed: laid out as it opens")
end)

test("dungeons window: a dungeon with one quest for them still fits a small screen at 300%", function()
    local saved = { v = 2, chars = {} }
    for i = 1, 20 do
        local key = ("Lock%02d"):format(i)
        saved.chars[key] = alt(key, "WARLOCK", { faction = "Alliance", level = 30, quests = ";;;1" })
    end
    local ns = wow.load(FILES)
    wow.player.class, wow.player.faction = "WARLOCK", "Alliance"
    wow.login(saved)
    UIParent.width, UIParent.height = 1280, 720
    ns.SetWindowScale(3)
    SlashCmdList.ALTSFOREVER("dungeons")
    local f, row = window(), rowNamed("Shadowfang")
    row.scripts.OnClick(row)
    eq(#rowsShown() >= 8, true, "the fewest rows")
    eq(f.width * f.scale <= 1280 and f.height * f.scale <= 720, true, f.width * f.scale .. " x " .. f.height * f.scale)
end)

test("dungeons window: a faction only known after login takes the other one's quests away", function()
    local ns = wow.load(FILES)
    wow.player.class, wow.player.faction, wow.player.race = "HUNTER", "", 2
    wow.login(nil)
    SlashCmdList.ALTSFOREVER("dungeons")
    eq(#rowsShown(), 28, "either side's")
    wow.player.faction = "Horde"
    wow.fire("PLAYER_ENTERING_WORLD")
    eq(ns.char.faction, "Horde")
    eq(#rowsShown(), 26, "not the Deadmines or the Stockade")
end)

test("dungeons window: with a controller, no frame is made while it's open, and B goes back first", function()
    opened()
    SlashCmdList.ALTSFOREVER("dungeons")
    UIParent.width, UIParent.height = 560, 2000 -- two characters across: two blocks, both pages
    SlashCmdList.ALTSFOREVER("dungeons")
    local f, made = window(), #wow.frames
    for _, name in ipairs({ "Blackrock Depths", "Ragefire" }) do
        local row = rowNamed(name)
        row.scripts.OnClick(row)
        assert(#rowsShown() >= 6, name)
        eq(f:SmartNavigationCloseHandler(), true, "handled")
        eq(#rowsShown(), 57); eq(f:IsShown(), true)
    end
    eq(#wow.frames, made)
    f.SmartNavigationCloseHandler()
    eq(f:IsShown(), false)
end)

test("dungeons window: from the overview's title bar, placed beside it, closed by Escape's rule and a fight", function()
    opened()
    SlashCmdList.ALTSFOREVER("dungeons")
    SlashCmdList.ALTSFOREVER("")
    local b = AltsForeverFrame.dungeonsButton
    assert(hasLine(hover(b), "Dungeons"))
    b.scripts.OnClick(b)
    eq(window():IsShown(), true)
    eq(window().toplevel, true)
    wow.fire("PLAYER_REGEN_DISABLED")
    eq(window():IsShown(), false)
end)

test("dungeons: a line in /af help", function()
    opened()
    wow.printed = {}
    SlashCmdList.ALTSFOREVER("help")
    assert(table.concat(wow.printed, "\n"):find("/af dungeons", 1, true))
end)
