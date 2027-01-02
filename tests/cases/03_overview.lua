-- Tests: overview. Loaded by tests/run.lua, which provides test, eq, wow, FILES and the
-- other shared helpers; helpers defined here are shared with the other files too.
---------------------------------------------------------------------------
-- Character info, rested XP and the overview window

HOUR, DAY = 3600, 86400
NOW = 1790000000
G = "|cff9d9d9d"

function overviewRows()
    local rows = {}
    for _, f in ipairs(wow.frames) do
        -- rawget: the fake frames answer any other name with a stand-in method.
        if rawget(f, "cells") and f.shown then rows[#rows + 1] = f end
    end
    return rows
end

function cell(row, i) return row.cells[i].text end

function overviewAlts()
    return { v = 2, chars = {
        ["Low"] = alt("Low", "ROGUE", { level = 12, xp = 100, xpMax = 1000, rested = 0,
            updated = NOW - 2 * DAY, money = 500 }),
        ["High"] = alt("High", "PRIEST", { level = 40, xp = 0, xpMax = 50000, rested = 75000,
            resting = true, updated = NOW - 3 * HOUR, money = 10000, zone = "Orgrimmar",
            profs = { Tailoring = 200, Enchanting = 180 }, prof1 = "Tailoring", prof2 = "Enchanting" }),
        ["Far"] = alt("Far", "MAGE", { level = 60, money = 7 }),
    } }
end

test("character info is recorded at login and kept current", function()
    local ns = wow.load(FILES)
    wow.now = NOW
    wow.stats.rested = 2000
    wow.stats.resting = true
    wow.login(nil)
    local c = ns.char
    eq(c.level, 24); eq(c.xp, 5700); eq(c.xpMax, 10000)
    eq(c.rested, 2000); eq(c.resting, true)
    eq(c.zone, "Durotar"); eq(c.hearth, "Razor Hill")
    eq(c.ilvl, 21.6, "equipped item level, to two decimals")
    eq(c.updated, NOW)
    wow.stats.xp, wow.stats.rested, wow.stats.resting = 6000, nil, false
    wow.fire("PLAYER_XP_UPDATE", "player")
    eq(c.xp, 6000)
    eq(c.rested, 0, "no rested XP is stored as 0")
    eq(c.resting, nil)
end)

test("logging out keeps the real stats, though the game reports zeros by then", function()
    local ns = wow.load(FILES)
    wow.now = NOW
    wow.stats.rested, wow.stats.resting = 2000, true
    wow.login(nil)
    -- What the game reports during logout:
    wow.stats.xp, wow.stats.xpMax, wow.stats.rested, wow.stats.resting, wow.stats.ilvl = 0, 0, nil, false, 0
    wow.now = NOW + 60
    wow.fire("PLAYER_LOGOUT")
    local c = ns.char
    eq(c.xp, 5700); eq(c.xpMax, 10000); eq(c.rested, 2000); eq(c.resting, true); eq(c.ilvl, 21.6)
    eq(c.updated, NOW + 60, "logout time is where the offline estimate starts")
end)

test("a zeroed reading at any other time is ignored too", function()
    local ns = wow.load(FILES)
    wow.login(nil)
    wow.stats.xp, wow.stats.xpMax, wow.stats.ilvl = 0, 0, 0
    wow.fire("PLAYER_ENTERING_WORLD")
    eq(ns.char.xpMax, 10000)
    eq(ns.char.ilvl, 21.6)
end)

test("secret values are never stored as character info", function()
    local ns = wow.load(FILES)
    wow.login(nil)
    wow.stats.level = wow.SECRET
    wow.fire("PLAYER_LEVEL_UP")
    eq(ns.char.level, 24)
end)

test("rested XP builds while logged out: full rate resting, a quarter elsewhere", function()
    local ns = wow.load(FILES)
    wow.login(nil)
    local inn = { level = 20, xpMax = 10000, rested = 1000, resting = true, updated = NOW - 8 * HOUR }
    local field = { level = 20, xpMax = 10000, rested = 1000, resting = nil, updated = NOW - 8 * HOUR }
    eq(ns.RestedNow(inn, NOW), 1500, "5% of a level per 8 hours")
    eq(ns.RestedNow(field, NOW), 1125, "a quarter of that outside an inn or city")
end)

test("rested XP stops at 150% of a level and reports time until full", function()
    local ns = wow.load(FILES)
    wow.login(nil)
    local long = { level = 20, xpMax = 10000, rested = 0, resting = true, updated = NOW - 400 * DAY }
    local rested, cap, toFull = ns.RestedNow(long, NOW)
    eq(rested, 15000); eq(cap, 15000); eq(toFull, 0)
    local fresh = { level = 20, xpMax = 10000, rested = 0, resting = true, updated = NOW }
    local _, _, secs = ns.RestedNow(fresh, NOW)
    eq(secs, 240 * HOUR, "30 blocks of 8 hours from empty")
end)

test("rested XP: none at max level, and no estimate for the character you're on", function()
    local ns = wow.load(FILES)
    wow.stats.rested = 3000
    wow.login(nil)
    eq(ns.RestedNow({ level = 60, xpMax = 10000, rested = 0 }, NOW), nil)
    ns.char.updated = NOW - 10 * DAY
    eq(ns.RestedNow(ns.char, NOW), 3000, "live value, not projected")
end)

function runTimers()
    local fns = wow.timers
    wow.timers = {}
    for _, fn in ipairs(fns) do fn() end
end

test("results of the removed rested XP check are cleared from saved data", function()
    wow.load(FILES)
    wow.login({ v = 2, chars = {}, restedChecks = { { observed = 5 } }, restCheckOff = true })
    eq(AltsForeverDB.restedChecks, nil)
    eq(AltsForeverDB.restCheckOff, nil)
    SlashCmdList.ALTSFOREVER("restcheck")
    assert(table.concat(wow.printed, "\n"):find("/af opens the overview", 1, true), "unknown command shows help")
end)

test("overview text: time since, level, rested and professions", function()
    local ns = wow.load(FILES)
    wow.login(nil)
    eq(ns.FormatAgo(1800), "<1h"); eq(ns.FormatAgo(7200), "2h ago"); eq(ns.FormatAgo(3 * DAY), "3d ago")
    eq(ns.LevelText({ level = 24, xp = 5700, xpMax = 10000 }), "24  " .. G .. "57%|r")
    eq(ns.LevelText({ level = 60, xp = 0, xpMax = 0 }), "60")
    eq(ns.RestedText({ level = 20, xpMax = 10000, rested = 1500, resting = true, updated = NOW }, NOW), "15%")
    eq(ns.RestedText({ level = 20, xpMax = 10000, rested = 1500, updated = NOW }, NOW), "|cffff800015%|r",
        "orange: filling outside an inn or city")
    eq(ns.RestedText({ level = 20, xpMax = 10000, rested = 15000, updated = NOW }, NOW), "|cff4da6ff150%|r")
    eq(ns.RestedText({ level = 60, xpMax = 10000, rested = 0 }, NOW), G .. "-|r")
    eq(ns.RestedText({}, NOW), G .. "?|r", "not recorded yet")
    local L = "|cffc0c0c0"
    local n1, s1, n2, s2 = ns.ProfCells({ profs = { Engineering = 107, Mining = 99, Cooking = 35 },
        prof1 = "Engineering", prof2 = "Mining" })
    eq(n1, L .. "Engineering|r"); eq(s1, "107"); eq(n2, L .. "Mining|r"); eq(s2, "99")
    eq((ns.ProfCells({})), G .. "?|r", "never recorded")
    eq((ns.ProfCells({ profs = { Cooking = 35 } })), G .. "-|r", "no main professions")
    n1, s1, n2, s2 = ns.ProfCells({ profs = { Mining = 99 }, prof1 = "Mining" })
    eq(s1, "99"); eq(n2, ""); eq(s2, "", "only one main profession")
end)

test("the overview shows professions as icons and gold to the whole gold", function()
    local ns = wow.load(FILES)
    wow.login(nil)
    ns.db.profArt = { Engineering = "202;136243", Tailoring = "197;Interface\\Icons\\Trade_Tailoring" }
    local i1, s1, i2, s2 = ns.ProfIconCells({ profs = { Engineering = 107, Tailoring = 53, Cooking = 35 },
        prof1 = "Engineering", prof2 = "Tailoring" })
    eq(i1, "|T136243:14:14:0:0:64:64:5:59:5:59|t"); eq(s1, "107")
    eq(i2, "|TInterface\\Icons\\Trade_Tailoring:14:14:0:0:64:64:5:59:5:59|t", "an icon path"); eq(s2, "53")
    eq((ns.ProfIconCells({})), "|cff9d9d9d?|r", "never recorded")
    eq((ns.ProfIconCells({ profs = { Cooking = 35 } })), "|cff9d9d9d-|r", "no main professions")
    i1, s1, i2, s2 = ns.ProfIconCells({ profs = { Juggling = 99 }, prof1 = "Juggling" })
    eq(i1, "|cffc0c0c0Jug|r", "no icon known: its first letters"); eq(s1, "99"); eq(i2, ""); eq(s2, "")
    i1 = ns.ProfIconCells({ profs = { Mining = 99 }, prof1 = "Mining" })
    eq(i1, "|TInterface\\Icons\\Trade_Mining:14:14:0:0:64:64:5:59:5:59|t", "else the game's icon for it")
    i1, s1 = ns.ProfIconCells({ profs = { Engineering = 107 }, prof1 = "Engineering", prof2 = "Leatherworking" })
    eq(s1, "107"); eq((select(4, ns.ProfIconCells({ profs = {}, prof1 = "Engineering" }))), "")

    local GOLD = "|TInterface\\MoneyFrame\\UI-GoldIcon:0:0:2:0|t"
    eq(ns.GoldShort(12345678), "1234" .. GOLD, "silver and copper left out")
    eq(ns.GoldShort(1000000), "100" .. GOLD, "from 100 gold: whole gold")
    eq(ns.GoldShort(999999), "999900c", "under 100 gold: gold and silver, copper dropped")
    eq(ns.GoldShort(19999), "19900c", "1g 99s 99c shows its silver")
    eq(ns.GoldShort(10000), "10000c")
    eq(ns.GoldShort(9999), "9999c", "under a gold: as the game writes it")
    BreakUpLargeNumbers = function(n) return "1,234" end
    ns = wow.load(FILES)
    eq(ns.GoldShort(12345678), "1,234" .. GOLD, "thousands grouped as the game groups them")
    BreakUpLargeNumbers = nil
end)

test("main professions are the first two the game lists", function()
    local ns = wow.load(FILES)
    wow.profs = { { "Engineering", 107 }, { "Mining", 99 }, { "Cooking", 35 } }
    wow.login(nil)
    eq(ns.char.prof1, "Engineering"); eq(ns.char.prof2, "Mining")
end)

test("the overview window isn't built until /af is used", function()
    wow.load(FILES)
    wow.login(nil)
    eq(AltsForeverFrame, nil)
    SlashCmdList.ALTSFOREVER("")
    eq(AltsForeverFrame:IsShown(), true)
    SlashCmdList.ALTSFOREVER("")
    eq(AltsForeverFrame:IsShown(), false, "/af again closes it")
    SlashCmdList.ALTSFOREVER("")
    runTimers()
    pressEscape()
    eq(AltsForeverFrame:IsShown(), false, "Escape closes it")
end)

-- The game's Escape (CloseSpecialWindows): every shown frame named in UISpecialFrames, hidden
-- in one go. Returns whether any was.
function pressEscape()
    local found = false
    for _, name in pairs(UISpecialFrames) do
        local f = _G[name]
        if f and f:IsShown() then
            f:Hide()
            found = true
        end
    end
    runTimers()
    return found
end

-- Every window of ours, open at once (the overview first, the others on top).
local function openAllWindows(ns)
    ns.ToggleOverview(true)
    runTimers()
    ns.ShowBags("Tarn Moon", "bags")
    ns.ShowGear("Tarn Moon")
    ns.ToggleExport()
    ns.ToggleLockouts()
    ns.ToggleReputation()
    ns.ToggleSearch()
    ns.ToggleSync(true)
    ns.ToggleMailRules(true)
    ns.ShowWeights("tank")
    ns.ShowHiddenItems()
    ns.OpenIconPicker("bags")
    runTimers()
    return { AltsForeverFrame, AltsForeverBagsFrame, AltsForeverCharacterFrame, AltsForeverExportFrame,
        AltsForeverLockoutsFrame, AltsForeverRepFrame, AltsForeverSearchFrame, AltsForeverSyncFrame,
        AltsForeverMailRulesFrame, AltsForeverWeightsFrame, AltsForeverHiddenItemsFrame, AltsForeverIconPicker }
end

test("a window's close button works in combat: it hides the window itself, not through the game's panel code", function()
    local ns = wow.load(FILES)
    wow.login({ v = 2, chars = { ["Tarn Moon"] = alt("Tarn Moon", "DRUID", { level = 20, bags = {} }) } })
    local windows = openAllWindows(ns)
    wow.inCombat = true
    for _, f in ipairs(windows) do
        local close
        for _, b in ipairs(wow.frames) do
            if b.parent == f and (b.template == "UIPanelCloseButton" or b.template == "UIPanelCloseButtonDefaultAnchors") then
                close = b
            end
        end
        assert(close, f.frameName .. " has a close button")
        f:Show()
        close.scripts.OnClick(close)
        eq(f:IsShown(), false, f.frameName .. " closed by its button in combat")
    end
    eq(wow.blockedActions, nil, "no blocked action")
    wow.inCombat = false
end)

test("starting a fight closes every window of ours, as EllesmereUI closes its options", function()
    local ns = wow.load(FILES)
    wow.login({ v = 2, chars = { ["Tarn Moon"] = alt("Tarn Moon", "DRUID", { level = 20, bags = {} }) } })
    local windows = openAllWindows(ns)
    for _, f in ipairs(windows) do eq(f:IsShown(), true, f.frameName .. " open before the fight") end
    wow.inCombat = true
    wow.fire("PLAYER_REGEN_DISABLED")
    runTimers()
    for _, f in ipairs(windows) do eq(f:IsShown(), false, f.frameName .. " closed when the fight starts") end
    eq(pressEscape(), false, "nothing of ours left for Escape")
    -- They open again in combat if asked for, and Escape still closes them in order.
    ns.ToggleOverview(true)
    runTimers()
    ns.ShowBags("Tarn Moon", "bags")
    eq(AltsForeverFrame:IsShown(), true)
    pressEscape()
    eq(AltsForeverBagsFrame:IsShown(), false)
    eq(AltsForeverFrame:IsShown(), true)
    wow.inCombat = false
end)

test("Escape closes the window on top first, then the overview", function()
    local ns = wow.load(FILES)
    wow.login({ v = 2, chars = { ["Tarn Moon"] = alt("Tarn Moon", "DRUID", { level = 20, bags = {} }) } })
    -- The bags window made first, so it's before the stand-in in the game's list.
    ns.ShowBags("Tarn Moon", "bags")
    ns.ToggleOverview(true)
    runTimers()
    ns.ShowGear("Tarn Moon")
    eq(AltsForeverBagsFrame:IsShown(), true)
    eq(pressEscape(), true)
    eq(AltsForeverBagsFrame:IsShown(), false, "the windows on top close")
    eq(AltsForeverCharacterFrame:IsShown(), false)
    eq(AltsForeverFrame:IsShown(), true, "the overview stays")
    eq(pressEscape(), true)
    eq(AltsForeverFrame:IsShown(), false, "and closes on the next press")
    eq(pressEscape(), false, "nothing of ours left: the game opens its menu")
    -- The bags alone, listed before the stand-in: the same press doesn't reach the overview.
    ns.ToggleOverview(true)
    ns.ShowBags("Tarn Moon", "bags")
    pressEscape()
    eq(AltsForeverBagsFrame:IsShown(), false)
    eq(AltsForeverFrame:IsShown(), true, "the overview stays")
    pressEscape()
    eq(AltsForeverFrame:IsShown(), false)

    -- A window opened without the overview closes as before; the overview, reopened, still does.
    ns.ShowBags("Tarn Moon", "bags")
    pressEscape()
    eq(AltsForeverBagsFrame:IsShown(), false)
    ns.ToggleOverview(true)
    runTimers()
    pressEscape()
    eq(AltsForeverFrame:IsShown(), false)
    -- Closing it some other way leaves nothing for Escape.
    ns.ToggleOverview(true)
    runTimers()
    AltsForeverFrame:Hide()
    eq(pressEscape(), false)
    ns.ToggleOverview(true)
    runTimers()
    eq(AltsForeverFrame:IsShown(), true, "a later opening isn't closed by a stale stand-in")
    -- Opening a window from it never closes it, even if the game runs the stand-in's OnHide late
    -- (seen in game: every window opened from the overview closed it).
    ns.ShowBags("Tarn Moon", "bags")
    eq(AltsForeverEscape:IsShown(), false)
    AltsForeverEscape.scripts.OnHide(AltsForeverEscape)
    eq(AltsForeverFrame:IsShown(), true, "the late OnHide leaves the overview open")
    ns.ToggleSync(true)
    AltsForeverFrame.syncButton.scripts.OnClick(AltsForeverFrame.syncButton)
    eq(AltsForeverFrame:IsShown(), true)
end)

test("overview rows: you first, then by level; totals gold", function()
    wow.load(FILES)
    wow.now = NOW
    wow.money = 1234
    wow.profs = { { "Engineering", 107 }, { "Mining", 99 } }
    wow.login(overviewAlts())
    -- Engineering's icon as the skill scan recorded it; Mining's from the game's own list.
    AltsForeverDB.profArt = { Engineering = "202;136243" }
    SlashCmdList.ALTSFOREVER("")
    local rows = overviewRows()
    eq(#rows, 4)
    eq(cell(rows[1], 1), "[MAGE]Aldric"); eq(cell(rows[1], 26), "|cff20ff20Online|r")
    eq(cell(rows[1], 9), "|T136243:14:14:0:0:64:64:5:59:5:59|t", "a profession shows as its icon")
    eq(cell(rows[1], 10), "107")
    eq(cell(rows[1], 11), "|TInterface\\Icons\\Trade_Mining:14:14:0:0:64:64:5:59:5:59|t", "else the game's icon for it")
    eq(cell(rows[1], 12), "99")
    eq(cell(rows[2], 1), "[MAGE]Far"); eq(cell(rows[2], 2), "60"); eq(cell(rows[2], 4), G .. "-|r")
    eq(cell(rows[3], 1), "[PRIEST]High")
    eq(cell(rows[3], 4), "|cff4da6ff150%|r", "was already full")
    eq(cell(rows[3], 24), "Orgrimmar"); eq(cell(rows[3], 26), "3h ago")
    eq(cell(rows[3], 8), "10000c", "under 100 gold: gold and silver, as the game writes it")
    eq(cell(rows[4], 1), "[ROGUE]Low"); eq(cell(rows[4], 2), "12")
    eq(rows[4].pct.text, G .. "10%|r", "the percentage in its own cell, so they line up")
    eq(rows[2].pct.text, "", "none at max level")
    eq(cell(rows[4], 26), "2d ago")
end)

test("an open overview updates when your money changes", function()
    wow.load(FILES)
    wow.money = 100
    wow.login(nil)
    SlashCmdList.ALTSFOREVER("")
    eq(cell(overviewRows()[1], 8), "100c")
    wow.money = 250
    wow.fire("PLAYER_MONEY")
    eq(cell(overviewRows()[1], 8), "250c")
end)

test("hovering a row shows rested details, hearthstone and item level", function()
    wow.load(FILES)
    wow.now = NOW
    wow.login(overviewAlts())
    SlashCmdList.ALTSFOREVER("")
    local row = overviewRows()[4] -- Low: level 12, not resting, logged out 2 days ago
    row.scripts.OnEnter(row)
    local text = {}
    for _, l in ipairs(GameTooltip.lines) do text[#text + 1] = table.concat(l, " = ") end
    text = table.concat(text, "\n")
    assert(text:find("Level 12", 1, true), text)
    -- 2 days away, not resting: 6 blocks of 8h x 1.25% x 1000 XP = 75 XP (8% of the level)
    assert(text:find("Rested = 75 XP (|cffff80008%|r)", 1, true), text)
    assert(text:find("out in the world", 1, true), text)
    assert(text:find("Right-click for bags, professions and more", 1, true), "the menu is mentioned")
    local you = overviewRows()[1]
    you.scripts.OnEnter(you)
    local mine = {}
    for _, l in ipairs(GameTooltip.lines) do mine[#mine + 1] = table.concat(l, " = ") end
    assert(not table.concat(mine, "\n"):find("forget", 1, true), "not on your own row")
end)

test("the hearthstone's cooldown: when it's ready again, in the row tooltip", function()
    local ns = wow.load(FILES)
    wow.now = NOW
    -- Used 10 minutes ago (game seconds), 60 minutes' cooldown: ready in 50.
    wow.cooldowns[6948] = { wow.gameTime - 600, 3600 }
    wow.login(overviewAlts())
    local c = ns.char
    eq(c.hearthReady, NOW + 3000)
    eq(ns.HearthText(c, NOW), "Razor Hill · ready in 50 min")
    eq(ns.HearthText(c, NOW + 2950), "Razor Hill · ready in 1 min", "rounded up")
    eq(ns.HearthText(c, NOW + 3000), "Razor Hill · ready", "and once it's over, even offline")
    -- The global cooldown after another spell isn't the hearthstone's.
    wow.cooldowns[6948] = { wow.gameTime, 1.5 }
    wow.fire("BAG_UPDATE_COOLDOWN")
    eq(c.hearthReady, 0, "ready")
    eq(ns.HearthText(c, NOW), "Razor Hill · ready")
    wow.cooldowns[6948] = { wow.gameTime, 1800 }
    wow.fire("BAG_UPDATE_COOLDOWN")
    eq(c.hearthReady, NOW + 1800, "followed as it's used")
    -- A character never read since: just the place, as before.
    eq(ns.HearthText({ hearth = "Stormwind" }, NOW), "Stormwind")
    eq(ns.HearthText({}, NOW), nil)
    -- Shown on the row.
    SlashCmdList.ALTSFOREVER("")
    local you = overviewRows()[1]
    you.scripts.OnEnter(you)
    local lines = {}
    for _, l in ipairs(GameTooltip.lines) do lines[#lines + 1] = table.concat(l, " = ") end
    local all = table.concat(lines, " | ")
    assert(all:find("Hearthstone = Razor Hill · ready in 30 min", 1, true), all)
    -- A secret answer from the game is left alone.
    wow.cooldowns[6948] = nil
    local get = C_Container.GetItemCooldown
    C_Container.GetItemCooldown = function() return wow.SECRET, wow.SECRET, 1 end
    wow.fire("BAG_UPDATE_COOLDOWN")
    eq(c.hearthReady, NOW + 1800, "kept")
    C_Container.GetItemCooldown = get
end)

test("the window still opens if the client lacks Blizzard's frame templates", function()
    wow.load(FILES)
    wow.missingTemplates.DefaultPanelTemplate = true
    wow.login(nil)
    SlashCmdList.ALTSFOREVER("")
    eq(AltsForeverFrame:IsShown(), true)
    eq(AltsForeverFrame.template, "BasicFrameTemplateWithInset", "the older frame")
    wow.load(FILES)
    wow.missingTemplates.DefaultPanelTemplate = true
    wow.missingTemplates.BasicFrameTemplateWithInset = true
    wow.login(nil)
    SlashCmdList.ALTSFOREVER("")
    eq(AltsForeverFrame:IsShown(), true)
    eq(AltsForeverFrame.template, "BackdropTemplate")
end)

test("our windows use the game's current frame, with a close button, an inset and their title", function()
    local ns = wow.load(FILES)
    wow.login(nil)
    SlashCmdList.ALTSFOREVER("")
    local f = AltsForeverFrame
    eq(f.template, "DefaultPanelTemplate")
    eq(f.TitleText, f.TitleContainer.TitleText)
    eq(f.TitleText.text, "Alts Forever")
    eq(f.CloseButton.template, "UIPanelCloseButtonDefaultAnchors")
    eq(f.Inset.template, "InsetFrameTemplate")
    -- The border and title bar are drawn by a child frame at level 500: the buttons on the
    -- title bar must be above it, or they can't be seen or clicked.
    for _, name in ipairs({ "cog", "repButton", "lockoutsButton", "dungeonsButton", "profsButton", "bagsButton", "searchButton", "exportButton", "syncButton" }) do
        assert(f[name].level > 500, name .. " is over the title bar")
    end
    assert(f.CloseButton.level > 500, "the close button too")
    -- Every other window is made the same way.
    ns.ShowBags(ns.charKey, "bags")
    eq(AltsForeverBagsFrame.template, "DefaultPanelTemplate")
    eq(AltsForeverBagsFrame.searchButton.point[1], "TOPRIGHT", "the bags window's search button ends its top row")
    for _, name in ipairs({ "Export", "Search", "Sync", "Lockouts", "Reputation" }) do
        ns["Toggle" .. name]()
        local frame = _G["AltsForever" .. (name == "Reputation" and "Rep" or name) .. "Frame"]
        eq(frame.template, "DefaultPanelTemplate", name)
    end
    -- A client where the close button's template is missing still gets one.
    wow.load(FILES)
    wow.missingTemplates.UIPanelCloseButtonDefaultAnchors = true
    wow.missingTemplates.InsetFrameTemplate = true
    wow.login(nil)
    SlashCmdList.ALTSFOREVER("")
    eq(AltsForeverFrame.CloseButton.template, "UIPanelCloseButton")
    eq(rawget(AltsForeverFrame, "Inset"), nil)
end)

---------------------------------------------------------------------------
-- Ordering the overview by a column

-- The names down the overview, first to last.
function overviewNames()
    local names = {}
    -- Without a pinned character's star.
    for i, row in ipairs(overviewRows()) do names[i] = cell(row, 1):match("%](.+)$"):gsub(" |T.-|t$", "") end
    return table.concat(names, ", ")
end

-- Opens the overview on Aldric (24, 300c, Durotar) with Far (60, 7c), High (40, 1g,
-- Orgrimmar) and Low (12, 5s); returns a function clicking a column's title.
-- `before`, if given, runs after loading and before login (item data the overview needs).
function sortStart(saved, before)
    local ns = wow.load(FILES)
    if before then before() end
    wow.now = NOW
    wow.money = 300
    wow.login(saved or overviewAlts())
    SlashCmdList.ALTSFOREVER("")
    return function(name)
        local b = AltsForeverFrame.sorts[name]
        b.scripts.OnClick(b)
    end, ns
end

test("the overview starts by level with you first, the arrow on Level, nothing saved", function()
    sortStart()
    eq(overviewNames(), "Aldric, Far, High, Low")
    local f = AltsForeverFrame
    eq(f.sortArrow.texture, "Interface\\Buttons\\Arrow-Down-Up")
    eq(f.sortArrow.point[2], f.sorts.level.title, "beside the Level title")
    eq(AltsForeverDB.overviewSort, nil); eq(AltsForeverDB.overviewSortRev, nil)
    for _, name in ipairs({ "name", "level", "rested", "restedFull", "wellRested", "legacy", "gold", "cooking", "firstaid", "fishing", "mail", "bags", "bank", "cooldowns", "worldbuffs", "account", "guild", "zone", "played", "seen" }) do
        assert(f.sorts[name], name .. " can be clicked")
    end
    local n = 0
    for _ in pairs(f.sorts) do n = n + 1 end
    eq(n, 20, "professions and lockouts can't")
end)

test("clicking a column title orders by it, you among the rest; again turns it round", function()
    local click = sortStart()
    click("gold")
    eq(overviewNames(), "High, Low, Aldric, Far", "most gold first")
    eq(AltsForeverDB.overviewSort, "gold"); eq(AltsForeverDB.overviewSortRev, nil)
    local f = AltsForeverFrame
    eq(f.sortArrow.texture, "Interface\\Buttons\\Arrow-Down-Up")
    eq(f.sortArrow.point[2], f.sorts.gold.title)
    click("gold")
    eq(overviewNames(), "Far, Aldric, Low, High")
    eq(AltsForeverDB.overviewSortRev, true)
    eq(f.sortArrow.texture, "Interface\\Buttons\\Arrow-Up-Up")
    click("name")
    eq(overviewNames(), "Aldric, Far, High, Low", "a new column starts in its own natural order")
    eq(AltsForeverDB.overviewSort, "name"); eq(AltsForeverDB.overviewSortRev, nil)
    eq(f.sortArrow.texture, "Interface\\Buttons\\Arrow-Up-Up", "A first")
    click("name")
    eq(overviewNames(), "Low, High, Far, Aldric")
end)

test("Level puts the default back, and saves nothing; again is lowest first", function()
    local click = sortStart()
    click("gold")
    click("level")
    eq(overviewNames(), "Aldric, Far, High, Low", "you first again")
    eq(AltsForeverDB.overviewSort, nil); eq(AltsForeverDB.overviewSortRev, nil)
    click("level")
    eq(overviewNames(), "Low, Aldric, High, Far")
    eq(AltsForeverDB.overviewSort, nil); eq(AltsForeverDB.overviewSortRev, true)
    click("level")
    eq(overviewNames(), "Aldric, Far, High, Low")
    eq(AltsForeverDB.overviewSortRev, nil)
end)

-- A player read the order as going by the percentage (2026-12-29); their own numbers.
test("Level orders by level, then by how far into it, whatever the rested XP or the names", function()
    local function pct(level, p, rested)
        return { level = level, xp = p * 100, xpMax = 10000, rested = rested * 100, updated = NOW, resting = true }
    end
    local click = sortStart({ v = 2, chars = {
        Bea = alt("Bea", "MAGE", pct(21, 60, 60)),
        Cal = alt("Cal", "MAGE", pct(20, 55, 55)),
        Dot = alt("Dot", "MAGE", pct(22, 45, 45)),
        Abe = alt("Abe", "MAGE", pct(21, 5, 90)),
        Eve = alt("Eve", "MAGE", pct(21, 99, 10)),
    } })
    eq(overviewNames(), "Aldric, Dot, Eve, Bea, Abe, Cal", "you, 22 45%, 21 99%, 21 60%, 21 5%, 20 55%")
    click("level")
    eq(overviewNames(), "Cal, Abe, Bea, Eve, Dot, Aldric", "lowest first")
    click("rested")
    eq(overviewNames(), "Abe, Bea, Cal, Dot, Eve, Aldric", "Rested goes by its own percentage")
end)

test("characters without a value go last either way, by level", function()
    local click = sortStart()
    click("zone")
    eq(overviewNames(), "Aldric, High, Far, Low", "Durotar, Orgrimmar, then the unknown")
    click("zone")
    eq(overviewNames(), "High, Aldric, Far, Low")
    click("seen")
    eq(overviewNames(), "Aldric, High, Low, Far", "online, 3 hours, 2 days, never")
    click("rested")
    eq(overviewNames(), "High, Low, Aldric, Far", "150%, 8%, none; max level has none")
end)

test("the order is kept between sessions, and the other lists follow it", function()
    local click = sortStart()
    click("gold")
    click("gold")
    local saved = AltsForeverDB
    local _, ns = sortStart(saved)
    eq(overviewNames(), "Far, Aldric, Low, High")
    eq(AltsForeverFrame.sortArrow.texture, "Interface\\Buttons\\Arrow-Up-Up")
    eq(table.concat(ns.OverviewOrder(), ", "), "Far, Aldric, Low, High")
end)

test("a saved order that isn't one of ours is the default", function()
    local saved = overviewAlts()
    saved.overviewSort, saved.overviewSortRev = "nonsense", "yes"
    sortStart(saved)
    eq(overviewNames(), "Aldric, Far, High, Low")
    eq(AltsForeverDB.overviewSortRev, nil, "a damaged value is dropped at load")
    saved = overviewAlts()
    saved.overviewSort = 7
    sortStart(saved)
    eq(overviewNames(), "Aldric, Far, High, Low")
    eq(AltsForeverDB.overviewSort, nil)
end)

test("hovering a column title says it can be clicked", function()
    sortStart()
    local b = AltsForeverFrame.sorts.gold
    b.scripts.OnEnter(b)
    local text = {}
    for _, l in ipairs(GameTooltip.lines) do text[#text + 1] = table.concat(l, " = ") end
    text = table.concat(text, "\n")
    assert(text:find("Gold", 1, true), text)
    assert(text:find("Click to sort by this column, and again to reverse it.", 1, true), text)
end)

---------------------------------------------------------------------------
-- Where the windows are left

-- A window's anchor as "POINT relative RELPOINT x y" (the overview and the screen by name).
function placed(f)
    local p, rel, relPoint, x, y = unpack(f.point)
    local name = rel ~= nil and rel == AltsForeverFrame and "overview" or rel == UIParent and "screen" or tostring(rel)
    return ("%s %s %s %s %s"):format(p, name, tostring(relPoint), tostring(x), tostring(y))
end

-- Drops a window with its edges at left, right, top, bottom (as a drag ending there).
function drop(f, left, right, top, bottom)
    f.rect = { left, right, top, bottom }
    f.scripts.OnDragStop(f)
end

test("the overview opens where it was left, at any window size", function()
    wow.load(FILES)
    wow.login(nil)
    SlashCmdList.ALTSFOREVER("")
    local f = AltsForeverFrame
    eq(placed(f), "CENTER nil nil nil nil", "the middle until it's moved")
    eq(AltsForeverDB.windows, nil)
    drop(f, 100, 1100, 900, 700)
    eq(AltsForeverDB.windows.overview.x, 100); eq(AltsForeverDB.windows.overview.y, 900)
    local saved = AltsForeverDB
    wow.load(FILES)
    wow.login(saved)
    SlashCmdList.ALTSFOREVER("")
    eq(placed(AltsForeverFrame), "TOPLEFT screen BOTTOMLEFT 100 900")
    -- Twice the window size: the same spot on the screen, in the window's own units.
    saved = AltsForeverDB
    saved.scale = 2
    wow.load(FILES)
    wow.login(saved)
    SlashCmdList.ALTSFOREVER("")
    eq(placed(AltsForeverFrame), "TOPLEFT screen BOTTOMLEFT 50 450")
    drop(AltsForeverFrame, 60, 560, 400, 300)
    eq(AltsForeverDB.windows.overview.x, 120, "saved in the screen's units")
end)

test("a window dropped against the overview docks there; dropped elsewhere it stays", function()
    local ns = wow.load(FILES)
    wow.login(nil)
    SlashCmdList.ALTSFOREVER("")
    local ov = AltsForeverFrame
    ov.rect = { 100, 1100, 900, 700 }
    SlashCmdList.ALTSFOREVER("lockouts")
    local lock = AltsForeverLockoutsFrame
    eq(lock.point[2], ov, "beside the overview by default")
    eq(AltsForeverDB.windows, nil, "nothing saved until it's dragged")

    -- Just under the overview, its left edge a little off: below, lined up.
    drop(lock, 108, 408, 690, 500)
    eq(placed(lock), "TOPLEFT overview BOTTOMLEFT 0 -4")
    eq(AltsForeverDB.windows.lockouts.dock, "below"); eq(AltsForeverDB.windows.lockouts.off, 0)
    -- Further along the bottom edge: kept where it was dropped.
    drop(lock, 400, 700, 700, 510)
    eq(placed(lock), "TOPLEFT overview BOTTOMLEFT 300 -4")
    -- Its right edge near the overview's: lined up on the right.
    drop(lock, 795, 1095, 700, 510)
    eq(placed(lock), "TOPLEFT overview BOTTOMLEFT 700 -4")
    -- Above, right and left of it.
    drop(lock, 100, 400, 1100, 910)
    eq(placed(lock), "BOTTOMLEFT overview TOPLEFT 0 4")
    drop(lock, 1110, 1410, 895, 705)
    eq(placed(lock), "TOPLEFT overview TOPRIGHT 4 0")
    eq(AltsForeverDB.windows.lockouts.dock, "right")
    drop(lock, 1100, 1400, 800, 610)
    eq(placed(lock), "TOPLEFT overview TOPRIGHT 4 -100")
    drop(lock, -210, 90, 800, 610)
    eq(placed(lock), "TOPRIGHT overview TOPLEFT -4 -100")
    eq(AltsForeverDB.windows.lockouts.dock, "left")

    -- Closed and opened again: against the same edge.
    SlashCmdList.ALTSFOREVER("lockouts")
    lock.point = nil
    SlashCmdList.ALTSFOREVER("lockouts")
    eq(placed(lock), "TOPRIGHT overview TOPLEFT -4 -100")

    -- Well away from the overview: free, and it opens there again.
    drop(lock, 1300, 1600, 400, 210)
    eq(AltsForeverDB.windows.lockouts.dock, nil)
    eq(AltsForeverDB.windows.lockouts.x, 1300); eq(AltsForeverDB.windows.lockouts.y, 400)
    SlashCmdList.ALTSFOREVER("lockouts")
    lock.point = nil
    SlashCmdList.ALTSFOREVER("lockouts")
    eq(placed(lock), "TOPLEFT screen BOTTOMLEFT 1300 400")
    -- Near the overview's corner but not against an edge it shares: still free.
    drop(lock, 1110, 1410, 690, 500)
    eq(AltsForeverDB.windows.lockouts.dock, nil)

    -- The overview itself never docks; with it closed a docked window opens as by default.
    drop(lock, 108, 408, 690, 500)
    eq(AltsForeverDB.windows.lockouts.dock, "below")
    SlashCmdList.ALTSFOREVER("lockouts")
    ns.ToggleOverview()
    SlashCmdList.ALTSFOREVER("lockouts")
    eq(placed(lock), "CENTER nil nil nil nil")
    eq(AltsForeverDB.windows.lockouts.dock, "below", "still docked next time")
end)

test("the bags window and the search go beside an open overview, or where they were left", function()
    local ns = wow.load(FILES)
    wow.login(nil)
    ns.ShowBags(ns.charKey, "bags")
    local bags = AltsForeverBagsFrame
    eq(placed(bags), "CENTER nil nil nil nil", "no overview: where it always opened")
    ns.ShowBags(ns.charKey, "bags")
    SlashCmdList.ALTSFOREVER("")
    AltsForeverFrame.rect = { 100, 1100, 900, 700 }
    ns.ShowBags(ns.charKey, "bags")
    eq(bags.point[2], AltsForeverFrame, "beside the overview")
    drop(bags, 1300, 1700, 500, 100)
    ns.ShowBags(ns.charKey, "bags")
    bags.point = nil
    ns.ShowBags(ns.charKey, "bags")
    eq(placed(bags), "TOPLEFT screen BOTTOMLEFT 1300 500")
    ns.ShowBags(ns.charKey, "bags")
    -- The search: beside the overview, and beside the bags window when that's open.
    ns.ToggleSearch()
    local search = AltsForeverSearchFrame
    eq(search.point[2], AltsForeverFrame)
    ns.ToggleSearch()
    ns.ShowBags(ns.charKey, "bags")
    ns.ToggleSearch()
    eq(search.point[2], bags, "the bags window comes first")
    ns.ToggleSearch()
    ns.ShowBags(ns.charKey, "bags")
    ns.ToggleOverview()
    ns.ToggleSearch()
    eq(placed(search), "CENTER screen CENTER 0 120", "neither open: where it always opened")
end)

test("window positions can be reset, and a damaged one is ignored", function()
    local ns = wow.load(FILES)
    wow.login(nil)
    SlashCmdList.ALTSFOREVER("")
    local ov = AltsForeverFrame
    drop(ov, 100, 1100, 900, 700)
    SlashCmdList.ALTSFOREVER("lockouts")
    local lock = AltsForeverLockoutsFrame
    drop(lock, 1300, 1600, 400, 210)
    SlashCmdList.ALTSFOREVER("resetwindows")
    eq(AltsForeverDB.windows, nil)
    eq(placed(ov), "CENTER nil nil nil nil")
    eq(lock.point[2], ov, "an open window goes back beside the overview")
    assert(table.concat(wow.printed, " "):find("back where they open by default", 1, true))
    -- The cog menu has it too.
    drop(ov, 100, 1100, 900, 700)
    ns.ShowOptionsMenu(ov.cog, true)
    wow.menuItem("Reset window positions").fn()
    eq(AltsForeverDB.windows, nil)
    -- Damaged saves.
    for _, bad in ipairs({ "x", { overview = 5 }, { overview = { x = "a", y = 3 } }, { overview = { dock = "below", off = 0 } } }) do
        wow.load(FILES)
        wow.login({ v = 2, chars = {}, windows = bad })
        SlashCmdList.ALTSFOREVER("")
        eq(placed(AltsForeverFrame), "CENTER nil nil nil nil")
    end
end)

---------------------------------------------------------------------------
-- Pinned characters

-- Opens a character's menu from their overview row and returns the entry with this text.
function rowMenu(name, text)
    for _, row in ipairs(overviewRows()) do
        if row.key == name then row.scripts.OnClick(row, "RightButton") end
    end
    return wow.menuItem(text)
end

test("pinned characters head the overview in your order, whatever it's sorted by", function()
    local click, ns = sortStart()
    eq(overviewNames(), "Aldric, Far, High, Low")
    eq(rowMenu("Low", "Unpin"), nil)
    rowMenu("Low", "Pin to top").fn()
    eq(overviewNames(), "Aldric, Low, Far, High", "under the character you're on")
    eq(AltsForeverDB.pinned[1], "Low")
    local star = "|TInterface\\TargetingFrame\\UI-RaidTargetingIcon_1:0|t"
    assert(cell(overviewRows()[2], 1):find(star, 1, true), "marked with a star")
    assert(not cell(overviewRows()[3], 1):find(star, 1, true))
    rowMenu("High", "Pin to top").fn()
    eq(overviewNames(), "Aldric, Low, High, Far", "in the order they were pinned")
    eq(rowMenu("High", "Pin to top"), nil, "already pinned")

    -- Moving a pinned character among the pinned ones.
    eq(rowMenu("High", "Move down").enabled, false, "already the last")
    eq(rowMenu("Low", "Move up").enabled, false, "already the first")
    rowMenu("High", "Move up").fn()
    eq(overviewNames(), "Aldric, High, Low, Far")
    rowMenu("High", "Move down").fn()
    eq(overviewNames(), "Aldric, Low, High, Far")

    -- A chosen order sorts only the rest; you're sorted in with them.
    click("gold")
    eq(overviewNames(), "Low, High, Aldric, Far", "Low and High stay first, in pin order")
    click("gold")
    eq(overviewNames(), "Low, High, Far, Aldric")
    eq(table.concat(ns.OverviewOrder(), ", "), "Low, High, Far, Aldric", "the other lists follow")
    click("level")

    -- Unpinning; the last one leaves nothing saved.
    rowMenu("Low", "Unpin").fn()
    eq(overviewNames(), "Aldric, High, Far, Low")
    rowMenu("High", "Unpin").fn()
    eq(overviewNames(), "Aldric, Far, High, Low")
    eq(AltsForeverDB.pinned, nil)
end)

test("pins are kept between sessions; forgetting a character unpins them; /af pin", function()
    local _, ns = sortStart()
    SlashCmdList.ALTSFOREVER("pin Low")
    SlashCmdList.ALTSFOREVER("pin Far")
    assert(table.concat(wow.printed, " "):find("Low is pinned to the top of the overview.", 1, true))
    eq(overviewNames(), "Aldric, Low, Far, High")
    local saved = AltsForeverDB
    _, ns = sortStart(saved)
    eq(overviewNames(), "Aldric, Low, Far, High")
    ns.ForgetCharacter("Low")
    eq(#AltsForeverDB.pinned, 1); eq(AltsForeverDB.pinned[1], "Far")
    SlashCmdList.ALTSFOREVER("pin Far")
    assert(table.concat(wow.printed, " "):find("Far is no longer pinned.", 1, true))
    eq(AltsForeverDB.pinned, nil)
    SlashCmdList.ALTSFOREVER("pin Nobody")
    assert(table.concat(wow.printed, " "):find("/af pin and a character's name", 1, true))
    -- You can be pinned too: it shows once another order sorts you in.
    SlashCmdList.ALTSFOREVER("pin Aldric")
    eq(overviewNames(), "Aldric, Far, High")
    local b = AltsForeverFrame.sorts.name
    b.scripts.OnClick(b); b.scripts.OnClick(b)
    eq(overviewNames(), "Aldric, High, Far", "pinned first, the rest Z to A")
end)

test("a damaged pin list is ignored: unknown names, repeats and junk", function()
    local saved = overviewAlts()
    saved.pinned = { "Gone", 7, "Low", "Low", false, "Far" }
    local _, ns = sortStart(saved)
    eq(overviewNames(), "Aldric, Low, Far, High")
    ns.SetPinned("High", true)
    eq(table.concat(AltsForeverDB.pinned, ", "), "Low, Far, High", "tidied on the next change")
    saved = overviewAlts()
    saved.pinned = "Low"
    sortStart(saved)
    eq(overviewNames(), "Aldric, Far, High, Low")
    eq(AltsForeverDB.pinned, nil)
end)

---------------------------------------------------------------------------
-- Hiding overview columns

-- The entry with this text in the menu last opened, looking inside submenus too.
function menuEntry(text, items)
    for _, item in ipairs(items or wow.menu.items) do
        if item.text == text then return item end
        local found = menuEntry(text, item.items)
        if found then return found end
    end
end

-- Right-clicks the overview's column titles and returns the menu entry with this text.
function columnsMenu(text)
    local header = AltsForeverFrame.header
    header.scripts.OnMouseUp(header, "RightButton")
    return menuEntry(text)
end

test("columns can be hidden from the titles' right-click menu, and brought back", function()
    sortStart()
    local f = AltsForeverFrame
    local full = f.width
    local row = overviewRows()[2]
    local goldX, profX = row.cells[8].point[4], row.cells[9].point[4]
    eq(columnsMenu("Character"), nil, "the names can't be hidden")
    eq(columnsMenu("Show all columns").enabled, true, "Cooldowns waits for a cooldown, so not every column shows")
    eq(columnsMenu("Cooldowns").isSelected(), false)
    local gold = columnsMenu("Gold")
    eq(gold.kind, "checkbox"); eq(gold.isSelected(), true)
    gold.setSelected()
    eq(gold.isSelected(), false)
    eq(AltsForeverDB.hiddenColumns.gold, true)
    eq(row.cells[8].shown, false, "the cell")
    eq(f.titles[8].shown, false, "its title")
    eq(f.sorts.gold.shown, false, "and the button on it")
    eq(row.cells[9].point[4], profX - 70, "the columns after it close up")
    eq(row.cells[7].point[4], goldX - 60, "those before stay")
    eq(f.width, full - 70, "and the window is that much narrower")

    -- Professions is four cells; Level takes its percentage with it.
    columnsMenu("Professions").setSelected()
    for i = 8, 11 do eq(row.cells[i].shown, false, "profession cell " .. i) end
    columnsMenu("Level").setSelected()
    eq(row.cells[2].shown, false); eq(row.pct.shown, false)
    eq(f.sortArrow.shown, false, "sorted by a hidden column: no arrow")

    -- Any way back: the entry at the top of the list, or ticking the column again.
    local all = columnsMenu("Show all columns")
    eq(all.enabled, true)
    columnsMenu("Level").setSelected()
    eq(row.cells[2].shown, true); eq(row.pct.shown, true); eq(f.sortArrow.shown, true)
    all.fn()
    eq(AltsForeverDB.hiddenColumns.gold, nil)
    eq(AltsForeverDB.hiddenColumns.cooldowns, false, "every column, the empty Cooldowns one too")
    eq(AltsForeverDB.hiddenColumns.worldbuffs, false, "and the empty World buffs one")
    eq(AltsForeverDB.hiddenColumns.account, false, "and Account, with one account")
    eq(AltsForeverDB.hiddenColumns.guild, false, "and Guild, hidden until asked for")
    eq(f.width, full + 70 + 118 + 80 + 140)
    eq(columnsMenu("Show all columns").enabled, false, "now all are shown")
    eq(row.cells[8].shown, true); eq(row.cells[9].point[4], profX)
    eq(f.sorts.gold.shown, true)

    -- A title that sorts opens the same menu on a right-click, and doesn't sort.
    local b = f.sorts.gold
    b.scripts.OnClick(b, "RightButton")
    assert(menuEntry("Show all columns"), "the columns menu")
    eq(AltsForeverDB.overviewSort, nil)
    b.scripts.OnEnter(b)
    local text = {}
    for _, l in ipairs(GameTooltip.lines) do text[#text + 1] = table.concat(l, " = ") end
    assert(table.concat(text, " "):find("Right-click to choose which columns are shown.", 1, true))
end)

test("secondary professions: a column each under its icon, sorted by skill, hidden together", function()
    local saved = overviewAlts()
    saved.chars.High.profs = { Tailoring = 200, Enchanting = 180, Kochkunst = 150, Angeln = 75 }
    saved.chars.Low.profs = { Kochkunst = 225 }
    -- Found by skill line, in the client's language (a German client here).
    local sortBy, ns = sortStart(saved, function()
        wow.skillLineNames = { [185] = "Kochkunst", [129] = "Erste Hilfe", [356] = "Angeln" }
    end)
    local function row(name)
        for _, r in ipairs(overviewRows()) do
            if cell(r, 1):find(name, 1, true) then return r end
        end
    end
    eq(cell(row("High"), 13), 150, "Cooking"); eq(cell(row("High"), 14), "", "First Aid not learned: blank")
    eq(cell(row("High"), 15), 75, "Fishing")
    eq(cell(row("Low"), 13), 225); eq(cell(row("Far"), 13), "", "no professions recorded: blank too")
    eq(ns.LineSkill({ profs = { Cooking = 5 } }, 185), nil, "an English name on a German client isn't it")

    sortBy("cooking")
    local order = {}
    for _, r in ipairs(overviewRows()) do order[#order + 1] = cell(r, 1) end
    eq(order[1], "[ROGUE]Low"); eq(order[2], "[PRIEST]High", "the best cook first, then those without it")

    local b = AltsForeverFrame.sorts.fishing
    b.scripts.OnEnter(b)
    eq(GameTooltip.lines[1][1], "Angeln", "the icon's tooltip names it")

    SlashCmdList.ALTSFOREVER("columns secondary")
    eq(AltsForeverDB.hiddenColumns.secondary, true)
    for i = 13, 15 do eq(row("High").cells[i].shown, false, "cell " .. i) end
    eq(row("High").cells[16].shown, true, "Mail stays")
end)

test("a character synced from a client in another language shows its secondary professions", function()
    local saved = overviewAlts()
    -- Synced from a German client: its profession names are German, and the skill scan
    -- there recorded which skill line each is.
    saved.chars.High.profs = { Schneiderei = 200, Kochkunst = 150, Angeln = 75 }
    saved.profArt = { Schneiderei = "197;136249", Kochkunst = "185;133971", Angeln = "356;136245" }
    local sortBy = sortStart(saved, function()
        wow.skillLineNames = { [185] = "Cooking", [129] = "First Aid", [356] = "Fishing" }
    end)
    local high
    for _, r in ipairs(overviewRows()) do
        if cell(r, 1):find("High", 1, true) then high = r end
    end
    eq(cell(high, 13), 150, "Kochkunst is Cooking"); eq(cell(high, 14), "")
    eq(cell(high, 15), 75, "Angeln is Fishing")
    sortBy("cooking")
    eq(cell(overviewRows()[1], 1), "[PRIEST]High", "and sorts as a cook")
end)

test("hidden columns are kept between sessions; the window never gets too narrow", function()
    sortStart()
    for _, name in ipairs({ "Level", "Spec", "Rested", "Full in", "Well Rested", "Legacy", "Gold", "Professions", "Secondary professions", "Mail", "Bags", "Bank", "Lockouts", "Zone", "Played", "Last seen" }) do
        columnsMenu(name).setSelected()
    end
    local f = AltsForeverFrame
    eq(f.width, 560, "room for the title bar's buttons and the footer")
    local saved = AltsForeverDB
    local _, ns = sortStart(saved)
    f = AltsForeverFrame
    eq(f.width, 560)
    for _, row in ipairs(overviewRows()) do
        eq(row.cells[1].shown, true)
        for i = 2, 26 do eq(row.cells[i].shown, false, "cell " .. i) end
    end
    eq(ns.ColumnShown("gold"), false)
    -- The cog menu has the list too; the minimap's menu doesn't.
    ns.ShowOptionsMenu(f.cog, true)
    local columns = wow.menuItem("Columns")
    eq(columns.items[1].text, "Show all columns")
    eq(#columns.items, 21, "the twenty columns and Show all")
    local second = 0
    for _, item in ipairs(columns.items) do
        if item.text == "Secondary professions" then second = second + 1 end
    end
    eq(second, 1, "the three secondary professions are one entry")
    ns.ShowOptionsMenu(UIParent)
    eq(wow.menuItem("Columns"), nil)
    -- /af columns: one column, or all of them back.
    SlashCmdList.ALTSFOREVER("columns Gold")
    eq(ns.ColumnShown("gold"), true)
    assert(table.concat(wow.printed, " "):find("The Gold column is shown.", 1, true))
    SlashCmdList.ALTSFOREVER("columns gold")
    assert(table.concat(wow.printed, " "):find("The Gold column is hidden. /af columns brings every column back.", 1, true))
    SlashCmdList.ALTSFOREVER("columns nothing")
    assert(table.concat(wow.printed, " "):find("/af columns shows every overview column again", 1, true))
    eq(ns.ColumnShown("gold"), false)
    SlashCmdList.ALTSFOREVER("columns")
    eq(AltsForeverDB.hiddenColumns.gold, nil)
    for i = 1, 23 do eq(overviewRows()[1].cells[i].shown, true, "cell " .. i) end
end)

-- The cells whose text is never cut: the level, the professions' icons and skills, the secondary ones'.
FREE = { [2] = true, [9] = true, [10] = true, [11] = true, [12] = true, [13] = true, [14] = true, [15] = true }

test("the level, the profession icons and the skills take the room they need, whatever the font (a player)", function()
    sortStart()
    local f, row = AltsForeverFrame, overviewRows()[2]
    local function check(msg)
        for i, fs in ipairs(row.cells) do
            eq(fs.width == 0, FREE[i] == true, msg .. ": cell " .. i .. " is its text's own width")
        end
        -- The level ends at one line, 18 into its column, its percentage just after it.
        local p = row.cells[2].point
        eq(p[1] .. p[3], "RIGHTLEFT", msg); eq(p[2], row); eq(p[4], f.titles[2].point[4] + 18, msg)
        eq(row.pct.point[1] .. row.pct.point[3], "LEFTRIGHT"); eq(row.pct.point[2], row.cells[2])
        -- Icons and main skills start where their column does, secondary skills sit mid cell.
        for i = 9, 12 do
            eq(row.cells[i].point[1], "LEFT"); eq(row.cells[i].point[4], f.titles[i].point[4], msg .. " " .. i)
        end
        for i = 13, 15 do
            p = row.cells[i].point
            eq(p[1] .. p[3], "CENTERLEFT"); eq(p[4], f.titles[i].point[4] + f.titles[i].width / 2, msg .. " " .. i)
        end
        for i, fs in ipairs(f.titles) do assert(fs.width > 0, msg .. ": title " .. i .. " keeps its width") end
    end
    check("usual")
    holdGrip(f.width + 300)
    check("dragged wider")
    f.grip.scripts.OnMouseUp(f.grip)
    check("left wider")
    -- Hidden ones stay hidden, and come back in their places.
    SlashCmdList.ALTSFOREVER("columns level")
    SlashCmdList.ALTSFOREVER("columns secondary")
    eq(row.cells[2].shown, false); eq(row.cells[13].shown, false)
    SlashCmdList.ALTSFOREVER("columns level")
    SlashCmdList.ALTSFOREVER("columns secondary")
    eq(row.cells[2].shown, true); eq(row.cells[13].shown, true)
    check("shown again")
end)

-- How wide a text is drawn with `per` units a character, an 8 a bit more (an icon is as wide
-- as it says).
local function drawnWidth(text, per)
    text = tostring(text or ""):gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", "")
    local icons = 0
    text = text:gsub("|T[^|]-:(%d+)[^|]*|t", function(w) icons = icons + tonumber(w); return "" end)
    local _, wide = text:gsub("8", "8")
    return icons + #text * per + wide * per / 4
end

test("in a wider font the level, icons and skills get the room they need, none over the next (peer review)", function()
    local saved = overviewAlts()
    for _, c in pairs(saved.chars) do
        c.profs = { Tailoring = 300, Enchanting = 288, Cooking = 288, ["First Aid"] = 288, Fishing = 288, Pottery = 300 }
        c.prof1, c.prof2 = "Tailoring", "Enchanting"
        c.level, c.xp, c.xpMax = 58, 880, 1000
    end
    saved.profArt = { Tailoring = "197;136249", Enchanting = "333;136244" }
    saved.chars.Low.prof2 = "Pottery" -- one we have no icon for: its first letters
    for _, large in ipairs({ false, true }) do
        saved.largeFont = large or nil
        sortStart(saved)
        local f = AltsForeverFrame
        local usual, at = f.width, {}
        for i, fs in ipairs(f.titles) do at[i] = fs.point and fs.point[4] end
        local function font(per)
            f.probe.GetStringWidth = function(self)
                if per == "secret" then return wow.SECRET end
                if type(per) ~= "number" then return per end
                return drawnWidth(self.text, per)
            end
            f:Hide()
            SlashCmdList.ALTSFOREVER("")
        end
        -- Every cell of a row from its left to its right edge, as drawn.
        local function clear(per)
            local seen = 0
            for _, row in ipairs(overviewRows()) do
                local last, lastName = 0, "the edge"
                local function cellAt(left, width, name)
                    assert(left >= last, ("%s units a letter: %s starts at %s, %s ends at %s"):format(per, name, left, lastName, last))
                    last, lastName = left + width, name
                    seen = seen + 1
                end
                for i, fs in ipairs(row.cells) do
                    local w = fs.width > 0 and fs.width or drawnWidth(fs.text, per)
                    if fs:IsShown() and w > 0 then
                        local p = fs.point
                        cellAt(p[1] == "RIGHT" and p[4] - w or p[1] == "CENTER" and p[4] - w / 2 or p[4], w, "cell " .. i)
                        if i == 2 then
                            local pct = drawnWidth(row.pct.text, per)
                            assert(pct <= row.pct.width, per .. ": the percentage is cut")
                            cellAt(p[4] + 6, pct, "the percentage")
                            assert(p[4] + 6 + row.pct.width <= f.titles[3].point[4], per .. ": its room ends with the column")
                        end
                    end
                end
                assert(last <= f.width, per .. ": inside the window")
            end
            assert(seen > 60, "cells looked at: " .. seen)
        end
        for _, per in ipairs({ 11, 8, 15, 6.7 }) do
            font(per)
            clear(per)
        end
        font(15)
        assert(f.width > usual, "the window is as wide as its columns")
        -- The game's own font, or one that can't be measured: the usual widths.
        local secret = wow.SECRET
        wow.SECRET = 4242.5 -- a number to look at, as in the game
        for _, per in ipairs({ 5.5, 0, "secret", "wide", 0 / 0 }) do
            font(15)
            font(per)
            eq(f.width, usual)
            for i, fs in ipairs(f.titles) do eq(fs.point and fs.point[4], at[i], "column " .. i) end
        end
        wow.SECRET = secret
    end
end)

test("the grip widens the overview: every column with text gets its share, kept between sessions; double-click undoes it", function()
    sortStart()
    local f = AltsForeverFrame
    local full = f.width
    local row = overviewRows()[2]
    local function widths()
        local w = {}
        for i, fs in ipairs(row.cells) do w[i] = fs.width end
        return w, row.pct.width, row.cells[17].point[4], row.cells[26].point[4] + row.cells[26].width
    end
    local before, pct, bagsX, last = widths()
    local grip = f.grip
    eq(grip.smartNavigationIgnored, true, "mouse only")
    grip.scripts.OnEnter(grip)
    eq(GameTooltip.lines[1][1], "Drag to widen the columns, or to make the window smaller.")

    -- Dragging: laid out again as the window widens, the window left at the drag's width.
    grip.scripts.OnMouseDown(grip, "LeftButton")
    eq(f.resizeBounds[1], full / 2, "down to half its usual width")
    f:SetWidth(full + 200)
    f.scripts.OnSizeChanged(f, full + 200, f:GetHeight())
    eq(f.width, full + 200)
    local after, pct2, bagsX2, last2 = widths()
    eq(last2 - last, 200, "all of it shared out")
    eq(pct2 - pct, 12, "the level's percentage gets the Level column's share")
    eq(after[1] - before[1], 26, "the Character column its share: 200 x 180 of the 1342 shared")
    eq(after[24] - before[24], 21, "Zone its share")
    assert(bagsX2 > bagsX, "the columns after move along")
    eq(f.sorts.name.width, 180 + 26 - 2, "the title's button too")
    eq(row.spaces[2].width, after[17] + 8 - 2, "and the bag space buttons")
    grip.scripts.OnMouseUp(grip)
    eq(AltsForeverDB.overviewExtra, 200)
    eq(f.width, full + 200)

    -- Hiding a column keeps the room added; the rest share it.
    columnsMenu("Gold").setSelected()
    eq(f.width, full - 70 + 200)
    columnsMenu("Gold").setSelected()
    eq(f.width, full + 200)

    -- Kept between sessions.
    local _, ns = sortStart(AltsForeverDB)
    f, grip = AltsForeverFrame, AltsForeverFrame.grip
    eq(f.width, full + 200)
    eq(overviewRows()[2].cells[1].width, 180 + 26 - 8)

    -- Dragged back to its usual width: nothing kept.
    grip.scripts.OnMouseDown(grip, "LeftButton")
    f:SetWidth(full)
    f.scripts.OnSizeChanged(f, full, f:GetHeight())
    grip.scripts.OnMouseUp(grip)
    eq(AltsForeverDB.overviewExtra, nil); eq(AltsForeverDB.overviewFit, nil)
    eq(f.width, full)
    eq(overviewRows()[2].cells[1].width, 172)

    -- A right-button press doesn't start a drag; double-click puts it back.
    grip.scripts.OnMouseDown(grip, "RightButton")
    grip.scripts.OnMouseUp(grip)
    eq(AltsForeverDB.overviewExtra, nil)
    AltsForeverDB.overviewExtra = 90
    ns.SetColumnShown("gold", true) -- laid out again
    eq(f.width, full + 90)
    grip.scripts.OnDoubleClick(grip)
    eq(AltsForeverDB.overviewExtra, nil)
    eq(f.width, full)
    eq(overviewRows()[2].cells[1].width, 172)

    -- Nonsense saved: the usual width.
    for _, bad in ipairs({ -40, 0 / 0, "wide" }) do
        local saved = AltsForeverDB
        saved.overviewExtra = bad
        sortStart(saved)
        eq(AltsForeverFrame.width, full, tostring(bad))
    end
end)

-- How wide the overview is on the screen, to the nearest unit.
function overviewOnScreen()
    return math.floor(AltsForeverFrame.width * AltsForeverFrame:GetScale() + 0.5)
end

-- Drags the overview's grip until the window is `width` wide on the screen.
function dragGrip(width)
    local f = AltsForeverFrame
    f.grip.scripts.OnMouseDown(f.grip, "LeftButton")
    local own = width / f:GetScale()
    f:SetWidth(own)
    f.scripts.OnSizeChanged(f, own, f:GetHeight())
    f.grip.scripts.OnMouseUp(f.grip)
end

test("the overview is never wider than the screen: it's drawn smaller, just enough to fit", function()
    -- A 1920x1080 screen at the game's default UI scale (a player, 2026-12-30: the
    -- characters' end of the window was off the screen, and it couldn't be moved).
    local _, ns = sortStart(nil, function() UIParent.width, UIParent.height = 1365, 768 end)
    local f = AltsForeverFrame
    local full = f.width
    assert(full > 1365, "the usual columns are wider than that screen")
    eq(overviewOnScreen(), 1349, "a little room at each side, so it can be moved")
    eq(overviewRows()[1].cells[1].width, 172, "no column is cut")
    -- The window size setting still counts, as far as it fits.
    ns.SetWindowScale(2)
    eq(overviewOnScreen(), 1349)
    ns.SetWindowScale(0.5)
    eq(f:GetScale(), 0.5)
    ns.SetWindowScale(1)
    eq(overviewOnScreen(), 1349)
    -- With fewer columns it fits as it is; with them back it's drawn smaller again.
    columnsMenu("Zone").setSelected()
    eq(f.width, full - 140); eq(f:GetScale(), 1)
    columnsMenu("Zone").setSelected()
    eq(overviewOnScreen(), 1349)
    -- Another screen or UI scale: while it's open, and while it's closed.
    UIParent.width = 2560
    wow.fire("UI_SCALE_CHANGED")
    eq(f:GetScale(), 1)
    UIParent.width = 1228
    wow.fire("DISPLAY_SIZE_CHANGED")
    eq(overviewOnScreen(), 1212)
    f:Hide()
    UIParent.width = 1600
    f:Show()
    eq(f:GetScale(), 1)
    -- The game keeps the scale a little less exactly: opening it doesn't place it again.
    UIParent.width = 1365
    f:Hide(); f:Show()
    f.scale, f.center = f.scale + 1e-8, { 740, 400 }
    f.point = { "TOPLEFT", UIParent, "BOTTOMLEFT", 10, 500 }
    f:Hide(); f:Show()
    eq(f.point[1], "TOPLEFT")
    -- A click on the grip without dragging changes nothing.
    dragGrip(1349)
    eq(AltsForeverDB.overviewFit, nil); eq(AltsForeverDB.overviewExtra, nil)
    eq(overviewOnScreen(), 1349)
    -- The columns widened on a big screen, then opened on this one.
    local saved = AltsForeverDB
    saved.overviewExtra = 300
    sortStart(saved, function() UIParent.width, UIParent.height = 1365, 768 end)
    eq(AltsForeverFrame.width, full + 300)
    eq(overviewOnScreen(), 1349)
    dragGrip(1349)
    eq(AltsForeverDB.overviewExtra, 300, "a click on the grip there keeps them wide")
    -- It opens where it was left on the screen, at that scale.
    saved = overviewAlts()
    saved.windows = { overview = { x = 12, y = 700 } }
    sortStart(saved, function() UIParent.width, UIParent.height = 1365, 768 end)
    f = AltsForeverFrame
    eq(overviewOnScreen(), 1349)
    eq(f.point[1], "TOPLEFT")
    eq(math.floor(f.point[4] * f:GetScale() + 0.5), 12); eq(math.floor(f.point[5] * f:GetScale() + 0.5), 700)
    -- A screen the game gives no size for: no limit.
    sortStart()
    eq(AltsForeverFrame:GetScale(), 1)
end)

test("the grip dragged in makes the overview smaller, all of it still showing, kept between sessions", function()
    local _, ns = sortStart(nil, function() UIParent.width, UIParent.height = 1920, 1080 end)
    local f = AltsForeverFrame
    local full = f.width
    f.rect = { 100, 100 + full, 900, 700 }
    f.grip.scripts.OnMouseDown(f.grip, "LeftButton")
    f:SetWidth(1200)
    f.scripts.OnSizeChanged(f, 1200, 200)
    local last = overviewRows()[1].cells[26]
    assert(last.point[4] + last.width <= 1200, "the columns stay inside the window as it's dragged")
    for i, fs in ipairs(overviewRows()[1].cells) do assert(fs.width > 0 or FREE[i], "cell " .. i) end
    f.grip.scripts.OnMouseUp(f.grip)
    eq(overviewOnScreen(), 1200, "it stays as wide as it was left")
    eq(f.width, full); eq(overviewRows()[1].cells[1].width, 172, "by being drawn smaller: nothing cut")
    eq(AltsForeverDB.overviewFit, 1200); eq(AltsForeverDB.overviewExtra, nil)
    -- Its top left corner stays where it was.
    local p, s = f.point, f:GetScale()
    eq(p[1] .. p[3], "TOPLEFTBOTTOMLEFT"); eq(p[2], UIParent)
    eq(math.floor(p[4] * s + 0.5), 100); eq(math.floor(p[5] * s + 0.5), 900)

    -- Kept between sessions; fewer columns are drawn larger in the same room, never past
    -- the window size setting.
    _, ns = sortStart(AltsForeverDB, function() UIParent.width, UIParent.height = 1920, 1080 end)
    f = AltsForeverFrame
    eq(overviewOnScreen(), 1200)
    columnsMenu("Zone").setSelected()
    eq(overviewOnScreen(), 1200)
    columnsMenu("Last seen").setSelected(); columnsMenu("Played").setSelected()
    eq(f:GetScale(), 1); eq(f.width, full - 290)
    for _, name in ipairs({ "Zone", "Last seen", "Played" }) do columnsMenu(name).setSelected() end
    eq(f.width, full); eq(overviewOnScreen(), 1200)
    -- A click without dragging changes nothing.
    dragGrip(1200)
    eq(AltsForeverDB.overviewFit, 1200)
    -- Never smaller than half size, however far in.
    f.grip.scripts.OnMouseDown(f.grip, "LeftButton")
    eq(math.floor(f.resizeBounds[1] * f:GetScale() + 0.5), full / 2)
    eq(math.floor(f.resizeBounds[3] * f:GetScale() + 0.5), 1904, "out to the screen's edges")
    f.grip.scripts.OnMouseUp(f.grip)

    -- Dragged out past its usual width: wider columns at the usual size.
    dragGrip(full + 100)
    eq(AltsForeverDB.overviewFit, nil); eq(AltsForeverDB.overviewExtra, 100)
    eq(f:GetScale(), 1); eq(f.width, full + 100)
    -- In again: the wider columns go, too.
    dragGrip(1300)
    eq(AltsForeverDB.overviewFit, 1300); eq(AltsForeverDB.overviewExtra, nil)
    eq(overviewOnScreen(), 1300)
    f.grip.scripts.OnDoubleClick(f.grip)
    eq(AltsForeverDB.overviewFit, nil); eq(f:GetScale(), 1); eq(f.width, full)

    -- Closed in the middle of a drag: as it was before.
    f.grip.scripts.OnMouseDown(f.grip, "LeftButton")
    f:SetWidth(900)
    f.scripts.OnSizeChanged(f, 900, 200)
    f:Hide(); f:Show()
    eq(f.width, full); eq(overviewRows()[1].cells[1].width, 172)
    eq(AltsForeverDB.overviewFit, nil)
    f.grip.scripts.OnMouseUp(f.grip)
    eq(AltsForeverDB.overviewFit, nil, "letting go later changes nothing")

    -- With the window size setting at 80%, its usual width is 80% of it.
    ns.SetWindowScale(0.8)
    dragGrip(1000)
    eq(overviewOnScreen(), 1000); eq(AltsForeverDB.overviewFit, 1000)
    dragGrip(math.floor(full * 0.8 + 0.5))
    eq(AltsForeverDB.overviewFit, nil); eq(f:GetScale(), 0.8)

    -- Nonsense saved: its usual size, or no smaller than half.
    for _, bad in ipairs({ -40, 0 / 0, "wide", 0 }) do
        local saved = overviewAlts()
        saved.overviewFit = bad
        sortStart(saved)
        eq(AltsForeverFrame:GetScale(), 1, tostring(bad))
        if type(bad) == "string" then eq(AltsForeverDB.overviewFit, nil, "dropped at load") end
    end
    local saved = overviewAlts()
    saved.overviewFit = 1
    sortStart(saved)
    eq(AltsForeverFrame:GetScale(), 0.5)
end)

-- Presses the overview's grip and drags it to `own` wide in the window's own units (as far in
-- as it goes without), leaving it held.
function holdGrip(own)
    local f = AltsForeverFrame
    f.grip.scripts.OnMouseDown(f.grip, "LeftButton")
    own = own or f.resizeBounds[1]
    f:SetWidth(own)
    f.scripts.OnSizeChanged(f, own, f:GetHeight())
    return own
end

-- Every column showing ends inside the window as it is now.
function columnsInside(msg)
    local f = AltsForeverFrame
    for i, fs in ipairs(overviewRows()[1].cells) do
        if fs:IsShown() then
            assert((fs.width > 0 or FREE[i]) and fs.point[4] + fs.width <= f.width, ("%s: cell %d ends at %s of %s"):format(msg, i, fs.point[4] + fs.width, f.width))
        end
    end
end

test("the grip goes no further in than the columns can narrow, at any window size (peer review)", function()
    for _, size in ipairs({ 0.5, 0.8, 1, 1.5, 2, 3 }) do
        local _, ns = sortStart(nil, function() UIParent.width, UIParent.height = 5120, 2160 end)
        ns.SetWindowScale(size)
        local f, msg = AltsForeverFrame, "window size " .. size
        local full = f.width
        eq(f:GetScale(), size)
        local own = holdGrip()
        assert(own <= full, msg)
        columnsInside(msg)
        local left = own * size
        f.grip.scripts.OnMouseUp(f.grip)
        eq(overviewOnScreen(), math.floor(left + 0.5), msg .. ": it stays as wide as it was left")
        eq(f.width, full)
        -- Each drag goes on from there: half size is within reach whatever the setting.
        for _ = 1, 2 do
            holdGrip()
            columnsInside(msg .. ", again")
            f.grip.scripts.OnMouseUp(f.grip)
        end
        eq(overviewOnScreen(), full / 2, msg)
    end
    -- Few columns: the window has room to spare, so its half size is reached at once, and a
    -- group's heading ends inside it too.
    local saved = overviewAlts()
    saved.chars.High.faction = "Horde"
    saved.hiddenColumns = {}
    local _, ns = sortStart(saved)
    for _, col in ipairs(AltsForeverFrame.titles) do
        local id = ns.ColumnId(tostring(col.text):lower():gsub(" ", ""))
        if id then ns.SetColumnShown(id, false) end
    end
    ns.SetColumnShown("professions", false); ns.SetColumnShown("secondary", false)
    local f = AltsForeverFrame
    eq(f.width, 560)
    eq(holdGrip(), 280)
    columnsInside("few columns")
    local heads = 0
    for _, h in ipairs(wow.frames) do
        if h.texts and h.label and h:IsShown() then
            heads = heads + 1
            assert(h.label.point[4] + h.label.width <= 280, "heading ends at " .. h.label.point[4] + h.label.width)
        end
    end
    assert(heads > 1, "headings checked")
    f.grip.scripts.OnMouseUp(f.grip)
    eq(overviewOnScreen(), 280)
end)

test("a column that comes or goes while the grip is held waits until it's let go (peer review)", function()
    local RALLY, _ = 22888, nil
    local function start(extra)
        local saved = overviewAlts()
        saved.overviewExtra = extra
        local _, ns = sortStart(saved, function() UIParent.width, UIParent.height = 1365, 768 end)
        ns.char.wbuffs = { [RALLY] = NOW + 60 }
        ns.RefreshOverview()
        eq(ns.ColumnShown("worldbuffs"), true)
        return ns, AltsForeverFrame, AltsForeverFrame.width
    end
    -- The last world buff runs out during a press that never moves: a click, so nothing is
    -- forgotten, and the column goes once it's let go.
    local ns, f, wide = start(300)
    f.grip.scripts.OnMouseDown(f.grip, "LeftButton")
    wow.now = NOW + 120
    ns.RefreshOverview()
    eq(ns.ColumnShown("worldbuffs"), false)
    eq(f.width, wide, "not while it's held")
    f.grip.scripts.OnMouseUp(f.grip)
    eq(AltsForeverDB.overviewExtra, 300)
    eq(f.width, wide - 118); eq(overviewOnScreen(), 1349)
    wow.now = NOW

    -- During a real drag: the columns stay inside, and it's left where it was dragged to.
    ns, f, wide = start(nil)
    holdGrip(1300)
    wow.now = NOW + 120
    ns.RefreshOverview()
    f:SetWidth(1200)
    f.scripts.OnSizeChanged(f, 1200, 200)
    columnsInside("buff gone mid-drag")
    local left = math.floor(1200 * f:GetScale() + 0.5)
    f.grip.scripts.OnMouseUp(f.grip)
    eq(overviewOnScreen(), left); eq(AltsForeverDB.overviewFit, left)
    eq(f.width, wide - 118)
    wow.now = NOW

    -- A first buff taken during a drag: its column comes after it, never squeezed in past
    -- the window's edge.
    _, ns = sortStart(nil, function() UIParent.width, UIParent.height = 1920, 1080 end)
    f = AltsForeverFrame
    local usual = f.width
    holdGrip(1300)
    ns.char.wbuffs = { [RALLY] = NOW + 60 }
    ns.RefreshOverview()
    f:SetWidth(1250)
    f.scripts.OnSizeChanged(f, 1250, 200)
    columnsInside("buff taken mid-drag")
    f.grip.scripts.OnMouseUp(f.grip)
    eq(f.width, usual + 118); eq(overviewOnScreen(), 1250)

    -- A column hidden by hand meanwhile (/af columns): after the drag, too.
    ns, f, wide = start(300)
    f.grip.scripts.OnMouseDown(f.grip, "LeftButton")
    ns.SetColumnShown("zone", false)
    eq(f.width, wide)
    f.grip.scripts.OnMouseUp(f.grip)
    eq(AltsForeverDB.overviewExtra, 300)
    eq(f.width, wide - 140)
end)

test("the grip stops at half size even with columns widened far past the screen (peer review)", function()
    local saved = overviewAlts()
    saved.overviewExtra = 2000
    sortStart(saved, function() UIParent.width, UIParent.height = 1365, 768 end)
    local f = AltsForeverFrame
    local full = f.width - 2000
    assert(f:GetScale() < 0.5)
    local own = holdGrip()
    eq(math.floor(own * f:GetScale() + 0.5), full / 2)
    columnsInside("widened far")
    f.grip.scripts.OnMouseUp(f.grip)
    eq(overviewOnScreen(), full / 2, "no wider than it was left")
    eq(f.width, full)
    -- A screen so narrow that it's under half size already: no smaller, and no jump.
    sortStart(nil, function() UIParent.width, UIParent.height = 700, 500 end)
    f = AltsForeverFrame
    eq(overviewOnScreen(), 684)
    eq(holdGrip(), full)
    f.grip.scripts.OnMouseUp(f.grip)
    eq(overviewOnScreen(), 684); eq(AltsForeverDB.overviewFit, nil)
end)

test("damaged hidden columns hide nothing; the Character column can't be hidden", function()
    for _, bad in ipairs({ "gold", { gold = "yes", name = true, [3] = true } }) do
        local saved = overviewAlts()
        saved.hiddenColumns = bad
        local _, ns = sortStart(saved)
        for i = 1, 26 do eq(overviewRows()[1].cells[i].shown, i < 20 or i > 23, "cell " .. i .. " (Cooldowns, World buffs, Account: nothing to show; Guild: not asked for)") end
        ns.SetColumnShown("name", false)
        ns.SetColumnShown("character", false)
        eq(overviewRows()[1].cells[1].shown, true)
    end
end)

-- Gives a window the edges its anchor implies (the fake lays nothing out): `w` by `h`
-- against the window it's anchored to, which must have edges already.
function layOut(f, w, h)
    local p, rel, relPoint, dx, dy = unpack(f.point)
    local r = rel.rect
    local x = (relPoint:find("LEFT") and r[1] or r[2]) + (dx or 0)
    local y = (relPoint:find("TOP") and r[3] or r[4]) + (dy or 0)
    local left = p:find("LEFT") and x or x - w
    local top = p:find("TOP") and y or y + h
    f.rect = { left, left + w, top, top - h }
end

-- Whether following anchors from a window ever comes back to it.
function anchorLoop(f)
    local seen, at = {}, f
    while type(at) == "table" and at.point do
        if seen[at] then return true end
        seen[at] = true
        at = at.point[2]
    end
    return false
end

test("opening the bags from the search never anchors the two to each other", function()
    local ns = wow.load(FILES)
    wow.setBag(0, 16, { { 2589, 5 } })
    wow.login(nil)
    SlashCmdList.ALTSFOREVER("")
    UIParent.width, UIParent.height = 1920, 1080
    local ov = AltsForeverFrame
    -- The overview near the top: the search goes below it, where the bags would go too,
    -- and there is room for the bags beside the search.
    ov.rect = { 100, 1100, 1000, 800 }
    ns.ToggleSearch()
    local search = AltsForeverSearchFrame
    eq(search.point[2], ov, "the search is beside the overview")
    layOut(search, 400, 300)
    -- The bags window opens (as picking a search result does), then the search moves
    -- beside it.
    ns.ShowBags(ns.charKey, "bags")
    local bags = AltsForeverBagsFrame
    assert(bags.point[2] ~= search, "the bags window isn't placed against the search")
    eq(placed(bags), "TOPLEFT overview TOPRIGHT 4 0", "but clear of it: right of the overview")
    ns.ToggleSearch(); ns.ToggleSearch()
    eq(search.point[2], bags, "the search follows the bags window")
    eq(anchorLoop(bags), false); eq(anchorLoop(search), false)
end)

test("a panel is never placed against one that follows it", function()
    wow.load(FILES)
    wow.login(nil)
    SlashCmdList.ALTSFOREVER("")
    UIParent.width, UIParent.height = 1920, 1080
    local ov = AltsForeverFrame
    ov.rect = { 100, 1100, 1000, 600 }
    SlashCmdList.ALTSFOREVER("lockouts")
    local lock = AltsForeverLockoutsFrame
    layOut(lock, 300, 200)
    SlashCmdList.ALTSFOREVER("rep")
    local rep = AltsForeverRepFrame
    -- Reputation beside Lockouts, anchored to it (as it opens when there's room).
    rep.width, rep.height = 300, 200
    rep.point = { "TOPLEFT", lock, "TOPRIGHT", 4, 0 }
    layOut(rep, 300, 200)
    -- Lockouts closed and opened again with no room left under the overview: the only
    -- other panel is Reputation, which is anchored to it.
    SlashCmdList.ALTSFOREVER("lockouts")
    ov.rect = { 100, 1100, 700, 50 }
    rep.rect = { 1200, 1500, 500, 300 } -- with room under it
    SlashCmdList.ALTSFOREVER("lockouts")
    assert(lock.point[2] ~= rep, "not against the panel that follows it")
    eq(lock.point[2], ov, "above the overview")
    eq(anchorLoop(lock), false); eq(anchorLoop(rep), false)
end)

test("resetting window positions also moves closed windows, and the bags without the overview", function()
    local ns = wow.load(FILES)
    wow.login(nil)
    -- Export and Sync: moved, closed, reset, opened again.
    for _, name in ipairs({ "Export", "Sync" }) do
        ns["Toggle" .. name]()
        local f = _G["AltsForever" .. name .. "Frame"]
        drop(f, 1300, 1700, 500, 100)
        eq(placed(f), "CENTER nil nil nil nil", "the fake doesn't move it: it was dropped there")
        f.point = { "TOPLEFT", UIParent, "BOTTOMLEFT", 1300, 500 } -- where the drag left it
        ns["Toggle" .. name]()
        SlashCmdList.ALTSFOREVER("resetwindows")
        ns["Toggle" .. name]()
        eq(placed(f), "CENTER nil nil nil nil", name .. " opens in the middle again")
        ns["Toggle" .. name]()
    end
    -- The bags window, open, with the overview closed.
    ns.ShowBags(ns.charKey, "bags")
    local bags = AltsForeverBagsFrame
    drop(bags, 1300, 1700, 500, 100)
    bags.point = { "TOPLEFT", UIParent, "BOTTOMLEFT", 1300, 500 }
    SlashCmdList.ALTSFOREVER("resetwindows")
    eq(placed(bags), "CENTER nil nil nil nil", "back to the middle at once")
    eq(AltsForeverDB.windows, nil)
    -- The search, closed.
    ns.ShowBags(ns.charKey, "bags")
    ns.ToggleSearch()
    local search = AltsForeverSearchFrame
    drop(search, 1300, 1700, 500, 100)
    search.point = { "TOPLEFT", UIParent, "BOTTOMLEFT", 1300, 500 }
    ns.ToggleSearch()
    SlashCmdList.ALTSFOREVER("resetwindows")
    ns.ToggleSearch()
    eq(placed(search), "CENTER screen CENTER 0 120")
end)

test("a window at a smaller scale than the overview docks by where it is on screen", function()
    wow.load(FILES)
    wow.login(nil)
    SlashCmdList.ALTSFOREVER("")
    local ov = AltsForeverFrame
    ov.rect = { 100, 1100, 900, 700 }
    SlashCmdList.ALTSFOREVER("lockouts")
    local lock = AltsForeverLockoutsFrame
    -- Half size (as when it wouldn't fit on screen): its own edges read twice as far out.
    lock.scale = 0.5
    -- On screen: just under the overview, 300 along it.
    drop(lock, 800, 1400, 1380, 1000)
    eq(AltsForeverDB.windows.lockouts.dock, "below")
    eq(AltsForeverDB.windows.lockouts.off, 300, "saved in the screen's units")
    eq(placed(lock), "TOPLEFT overview BOTTOMLEFT 600 -4", "anchored in its own")
    -- The same numbers at the overview's scale would be far from it: not docked.
    lock.scale = 1
    drop(lock, 800, 1400, 1380, 1000)
    eq(AltsForeverDB.windows.lockouts.dock, nil)
    -- On screen far from the overview, though its own numbers look docked: free.
    lock.scale = 0.5
    drop(lock, 108, 408, 690, 500)
    eq(AltsForeverDB.windows.lockouts.dock, nil)
    eq(AltsForeverDB.windows.lockouts.x, 54)
    -- Down the side, and opened again at that scale.
    drop(lock, 2208, 2808, 1600, 1200)
    eq(AltsForeverDB.windows.lockouts.dock, "right"); eq(AltsForeverDB.windows.lockouts.off, 100)
    eq(placed(lock), "TOPLEFT overview TOPRIGHT 4 -200")
end)

test("a panel opens beside an overview drawn smaller by where it is on screen", function()
    wow.load(FILES)
    UIParent.width, UIParent.height = 1920, 1080
    wow.login(nil)
    SlashCmdList.ALTSFOREVER("")
    local ov = AltsForeverFrame
    -- Half size, low on the screen: 100 to 1100 across, 60 to 460 up.
    ov.scale = 0.5
    ov.rect = { 200, 2200, 920, 120 }
    SlashCmdList.ALTSFOREVER("lockouts")
    local lock = AltsForeverLockoutsFrame
    assert(lock:GetHeight() > 60, "no room under it")
    eq(placed(lock), "BOTTOMLEFT overview TOPLEFT 0 4", "above it")
    SlashCmdList.ALTSFOREVER("lockouts")
    -- Under it when there's room, however the overview's own numbers read.
    ov.rect = { 200, 2200, 1800, 1000 }
    SlashCmdList.ALTSFOREVER("lockouts")
    eq(placed(lock), "TOPLEFT overview BOTTOMLEFT 0 -4")
end)

test("the Full in column: how long until rested XP is full, orange outside an inn; sorts soonest first", function()
    local click, ns = sortStart()
    local O = "|cffff8000"
    -- 5% of a level per 8 hours in an inn: from 0 to 150% is 30 periods, 10 days.
    eq(ns.RestedFullText({ level = 20, xpMax = 10000, rested = 0, resting = true, updated = NOW }, NOW), "10d 0h")
    eq(ns.RestedFullText({ level = 20, xpMax = 10000, rested = 0, updated = NOW }, NOW), O .. "40d 0h|r",
        "a quarter of the rate outside an inn or city, in orange as the Rested cell")
    eq(ns.RestedFullText({ level = 20, xpMax = 10000, rested = 14900, resting = true, updated = NOW }, NOW), "1h",
        "under an hour left still says 1h")
    eq(ns.RestedFullText({ level = 20, xpMax = 10000, rested = 15000, resting = true, updated = NOW }, NOW), "", "full: blank")
    eq(ns.RestedFullText({ level = 20, xpMax = 10000, rested = 0, resting = true, updated = NOW - 10 * DAY }, NOW), "",
        "filled up while logged out")
    eq(ns.RestedFullText({ level = 60, xpMax = 10000, rested = 0 }, NOW), "", "max level: blank")
    eq(ns.RestedFullText({}, NOW), G .. "?|r", "not logged in since: unknown")

    local f = AltsForeverFrame
    eq(f.sorts.restedFull.col.title, "Full in")
    local function of(name)
        for _, r in ipairs(overviewRows()) do
            if cell(r, 1):find(name, 1, true) then return r end
        end
    end
    eq(cell(of("Low"), 5), O .. "38d 0h|r", "Low: 7.5% after two days outside, 142.5% to go at 1.25% per 8 hours")
    eq(cell(of("High"), 5), "", "High is full")
    eq(cell(of("Far"), 5), "", "Far is level 60")
    eq(cell(of("Aldric"), 5), O .. "40d 0h|r", "you: none yet, outside an inn, if you logged out now")
    click("restedFull")
    eq(overviewNames(), "High, Low, Aldric, Far", "full already first, then soonest; max level last")
end)

test("a one-time hint that columns can be hidden: shown on the first opening only, gone once used", function()
    local ns = wow.load(FILES)
    wow.now = NOW
    wow.login(overviewAlts())
    SlashCmdList.ALTSFOREVER("")
    local f = AltsForeverFrame
    local hint = f.hint
    assert(hint and hint:IsShown(), "shown the first time")
    eq(hint.text:GetText(), "Tip: right-click the column titles to choose which columns show.")
    -- The words wrap to the box, which is as tall as they are (measured as it shows), with
    -- the game's tip arrow pointing up at the titles.
    eq(hint.text.width, 196)
    hint.text.stringHeight = 42
    hint:Hide(); hint:Show()
    eq(hint:GetHeight(), 72, "two lines and the padding: nothing cut off")
    eq(hint.arrow.point[1], "BOTTOM")
    -- With only a row or two the tip hangs over the window's bottom edge: it's drawn over
    -- the border there, not cut across by it (owner's screenshot, 2026-12-31).
    assert(hint:GetFrameLevel() > f.NineSlice:GetFrameLevel(), "over the window's border")
    assert(hint.close:GetFrameLevel() > hint:GetFrameLevel(), "its cross over the tip")
    eq(ns.db.columnsHintSeen, true, "remembered as soon as it shows")
    columnsMenu("Gold")
    eq(hint:IsShown(), false, "using the columns menu puts it away")
    f:Hide()
    f:Show()
    eq(hint:IsShown(), false, "not again")
    -- Closed with its cross, and not shown to a saved file that has seen it.
    wow.load(FILES)
    local saved = overviewAlts()
    wow.login(saved)
    SlashCmdList.ALTSFOREVER("")
    AltsForeverFrame.hint.close.scripts.OnClick(AltsForeverFrame.hint.close)
    eq(AltsForeverFrame.hint:IsShown(), false, "the cross closes it")
    wow.load(FILES)
    saved.columnsHintSeen = true
    wow.login(saved)
    SlashCmdList.ALTSFOREVER("")
    eq(AltsForeverFrame.hint, nil, "never made for a file that has seen it")
end)

test("clicking the overview or a window docked to it brings the whole group to the front", function()
    local ns = wow.load(FILES)
    wow.login(nil)
    SlashCmdList.ALTSFOREVER("")
    local ov = AltsForeverFrame
    ov.rect = { 100, 1100, 900, 700 }
    SlashCmdList.ALTSFOREVER("lockouts")
    local lock = AltsForeverLockoutsFrame
    eq(lock.point[2], ov, "docked beside the overview")
    ns.ToggleSync(true)
    local sync = AltsForeverSyncFrame
    eq(sync.point[2] == ov, false, "a free window")
    local function counts() return (ov.raised or 0) .. " " .. (lock.raised or 0) .. " " .. (sync.raised or 0) end
    ov.raised, lock.raised, sync.raised = 0, 0, 0
    -- A click on a button in the overview: the docked window comes too, the free one doesn't.
    wow.mouseFocus = ov.CloseButton or ov
    wow.fire("GLOBAL_MOUSE_DOWN", "LeftButton")
    eq(counts(), "1 1 0")
    -- On the docked window: the overview comes with it.
    wow.mouseFocus = lock
    wow.fire("GLOBAL_MOUSE_DOWN", "LeftButton")
    eq(counts(), "2 2 0")
    -- On the free window, or nothing of ours: left to the game.
    wow.mouseFocus = sync
    wow.fire("GLOBAL_MOUSE_DOWN", "LeftButton")
    wow.mouseFocus = UIParent
    wow.fire("GLOBAL_MOUSE_DOWN", "LeftButton")
    wow.mouseFocus = nil
    wow.fire("GLOBAL_MOUSE_DOWN", "LeftButton")
    eq(counts(), "2 2 0")
    -- /af with the overview already open brings its docked windows too.
    ns.ToggleOverview(true)
    eq(counts(), "3 3 0")
    -- With the overview closed, clicks do nothing.
    ns.ToggleOverview()
    wow.mouseFocus = lock
    wow.fire("GLOBAL_MOUSE_DOWN", "LeftButton")
    eq(counts(), "3 3 0")
end)

-- A player's request (2026-12-07): the overview opening by itself, on the first login of a
-- play session only.
function loginAfter(saved, gap, isReloadingUi, name)
    local ns = wow.load(FILES)
    wow.now = NOW
    if name then wow.player.name = name end
    if saved and gap then saved.session = { key = "Aldric", at = NOW - gap, start = NOW - gap - 600, xp = 0 } end
    wow.login(saved)
    wow.timers = {}
    wow.fire("PLAYER_ENTERING_WORLD", not isReloadingUi, isReloadingUi or false)
    for _, fn in ipairs(wow.timers) do fn() end
    return ns
end

test("open the overview when you start playing: off by default; on, only on a play session's first login", function()
    loginAfter({ v = 2, chars = {} }, nil)
    eq(AltsForeverFrame and AltsForeverFrame:IsShown() or false, false, "off by default")
    -- No logout recorded (first run, or a crash): a new session.
    loginAfter({ v = 2, chars = {}, openAtLogin = true }, nil)
    eq(AltsForeverFrame:IsShown(), true, "first login")
    loginAfter({ v = 2, chars = {}, openAtLogin = true }, 20 * 60)
    eq(AltsForeverFrame:IsShown(), true, "back after 20 minutes")
    loginAfter({ v = 2, chars = {}, openAtLogin = true }, 5 * 60, false, "Tarn Moon")
    eq(AltsForeverFrame and AltsForeverFrame:IsShown() or false, false, "a switch to another character")
    loginAfter({ v = 2, chars = {}, openAtLogin = true }, 10, true)
    eq(AltsForeverFrame and AltsForeverFrame:IsShown() or false, false, "a /reload")
    -- The game's word that it's a reload is enough, however long since the logout.
    loginAfter({ v = 2, chars = {}, openAtLogin = true }, 20 * 60, true)
    eq(AltsForeverFrame and AltsForeverFrame:IsShown() or false, false, "a /reload, said by the game")
    wow.player.name = "Aldric"
end)

test("/af atlogin turns it on and off; so does its Options box", function()
    local ns = wow.load(FILES)
    wow.login(nil)
    SlashCmdList.ALTSFOREVER("atlogin")
    eq(AltsForeverDB.openAtLogin, true)
    SlashCmdList.ALTSFOREVER("atlogin")
    eq(AltsForeverDB.openAtLogin, nil)
end)

test("larger text: the game's normal fonts in our windows, the overview's text columns widened", function()
    wow.load(FILES)
    wow.now = NOW
    wow.login(overviewAlts())
    SlashCmdList.ALTSFOREVER("")
    local f = AltsForeverFrame
    local small = f.width
    local row = overviewRows()[1]
    eq(row.cells[1].font[1], "font:GameFontHighlightSmall")
    eq(f.titles[1].font[1], "font:GameFontNormalSmall")
    -- Turned on: said to need a reload; the setting is kept.
    wow.printed = {}
    SlashCmdList.ALTSFOREVER("largetext")
    eq(AltsForeverDB.largeFont, true)
    assert(table.concat(wow.printed, "\n"):find("Larger text on. Type /reload", 1, true))
    -- After the reload: normal fonts, wider text columns.
    local saved = AltsForeverDB
    wow.load(FILES)
    wow.login(saved)
    SlashCmdList.ALTSFOREVER("")
    f = AltsForeverFrame
    row = overviewRows()[1]
    eq(row.cells[1].font[1], "font:GameFontHighlight")
    eq(f.titles[1].font[1], "font:GameFontNormal")
    assert(f.width > small * 1.1, ("wider: %s from %s"):format(f.width, small))
    SlashCmdList.ALTSFOREVER("bags")
    eq(AltsForeverBagsFrame.info.font[1], "font:GameFontHighlight", "the bags window too")
    -- Off again from the Options page box; a damaged value reads as off.
    local box = pageBox("Larger text in Alts Forever's windows")
    eq(box.isSelected(), true)
    box.setSelected()
    eq(AltsForeverDB.largeFont, nil)
    saved = AltsForeverDB
    saved.largeFont = "yes"
    wow.load(FILES)
    wow.login(saved)
    eq(AltsForeverDB.largeFont, nil, "repaired at load")
end)
