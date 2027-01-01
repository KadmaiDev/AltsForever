-- Tests: profession cooldowns (Professions.lua), read from the profession window and shown
-- in the overview's row tooltip and /af cooldowns. Loaded by tests/run.lua.

local DAY, HOUR = 86400, 3600

local function cooldownStart()
    local ns = wow.load(FILES)
    wow.now = NOW
    wow.profs = { { "Tailoring", 250 }, { "Alchemy", 250 } }
    wow.login(overviewAlts())
    return ns, ns.char
end

local function tailoring(cd)
    wow.tradeskill.prof = "Tailoring"
    wow.tradeskill.recipes = {
        [2001] = { name = "Mooncloth", learned = true, cd = cd },
        [2002] = { name = "Bolt of Silk Cloth", learned = true },
        [2003] = { name = "Mooncloth Robe", learned = false, cd = 5 * DAY }, -- not known: never kept
    }
    wow.fire("TRADE_SKILL_SHOW")
end

local function rowLines(ns)
    SlashCmdList.ALTSFOREVER("")
    local you
    for _, r in ipairs(overviewRows()) do
        if r.key == ns.charKey then you = r end
    end
    you.scripts.OnEnter(you)
    local lines = {}
    for _, l in ipairs(GameTooltip.lines) do lines[#lines + 1] = table.concat(l, " = ") end
    return table.concat(lines, " | ")
end

test("profession cooldowns: read when the window opens, only recipes on cooldown kept", function()
    local ns, c = cooldownStart()
    eq(c.cooldowns, nil, "nothing until a profession window is opened")
    tailoring(3 * DAY + HOUR)
    eq(c.cooldowns.Tailoring.Mooncloth, NOW + 3 * DAY + HOUR)
    eq(c.cooldowns.Tailoring["Bolt of Silk Cloth"], nil, "no cooldown: not kept")
    eq(c.cooldowns.Tailoring["Mooncloth Robe"], nil, "not learned: not kept")
    -- The text, rounded up to the minute, with the clock time (and weekday when not today).
    local function at(t)
        local clock = os.date("%H:%M", t)
        if os.date("%Y%j", t) ~= os.date("%Y%j", NOW) then clock = os.date("%a", t) .. " " .. clock end
        return " (at " .. clock .. ")"
    end
    eq(ns.CooldownText(NOW + 3 * DAY + HOUR, NOW), "ready in 3d 1h" .. at(NOW + 3 * DAY + HOUR))
    eq(ns.CooldownText(NOW + HOUR + 20 * 60, NOW), "ready in 1h 20m" .. at(NOW + HOUR + 20 * 60))
    eq(ns.CooldownText(NOW + 9 * 60 + 1, NOW), "ready in 10 min" .. at(NOW + 9 * 60 + 1))
    eq(ns.CooldownText(NOW, NOW), "|cff20ff20ready|r")
    eq(ns.CooldownText(NOW - DAY, NOW), "|cff20ff20ready|r", "long since: still ready")
    -- Shown in the row tooltip and /af cooldowns.
    local all = rowLines(ns)
    assert(all:find("Mooncloth = ready in 3d 1h", 1, true), all)
    wow.printed = {}
    SlashCmdList.ALTSFOREVER("cooldowns")
    local chat = table.concat(wow.printed, "\n")
    assert(chat:find("Profession cooldowns:", 1, true), chat)
    assert(chat:find("Mooncloth ready in 3d 1h", 1, true), chat)
    -- Later, offline or not, it reads as ready; the entry stays (it's a cooldown recipe).
    eq(ns.CooldownRows(c, NOW + 4 * DAY)[1][2], NOW + 4 * DAY)
end)

test("profession cooldowns: a craft with the window open starts one; a shared cooldown is one row", function()
    local ns, c = cooldownStart()
    wow.tradeskill.prof = "Alchemy"
    wow.tradeskill.recipes = {
        [3001] = { name = "Transmute: Arcanite", learned = true },
        [3002] = { name = "Transmute: Iron to Gold", learned = true },
        [3003] = { name = "Elixir of Fortitude", learned = true },
    }
    wow.fire("TRADE_SKILL_SHOW")
    eq(c.cooldowns, nil, "none on cooldown yet")
    -- A transmute made: the shared cooldown starts, the bar lands in the bags.
    wow.tradeskill.recipes[3001].cd, wow.tradeskill.recipes[3002].cd = DAY, DAY - 1
    local v = ns.version
    wow.fire("BAG_UPDATE_DELAYED")
    eq(c.cooldowns.Alchemy["Transmute: Arcanite"], NOW + DAY)
    eq(c.cooldowns.Alchemy["Transmute: Iron to Gold"], NOW + DAY - 1)
    assert(ns.version > v, "the overview and tooltips refresh")
    local rows = ns.CooldownRows(c, NOW)
    eq(#rows, 1, "one shared cooldown, one row")
    eq(ns.CooldownName(rows[1]), "Transmute: Iron to Gold +1 more", "named after the soonest")
    -- A steady reading a moment later changes nothing.
    v = ns.version
    wow.now = NOW + 5
    wow.tradeskill.recipes[3001].cd = DAY - 5
    wow.fire("BAG_UPDATE_DELAYED")
    eq(ns.version, v, "the same cooldown read again: no refresh")
    -- Window closed: bag updates read nothing.
    wow.fire("TRADE_SKILL_CLOSE")
    wow.tradeskill.recipes[3001].cd = nil
    wow.fire("BAG_UPDATE_DELAYED")
    eq(c.cooldowns.Alchemy["Transmute: Arcanite"], NOW + DAY, "kept while the window is shut")
    -- Opened again before the game has the cooldown: it goes on. Ready once its time passes.
    wow.tradeskill.recipes[3002].cd = nil
    wow.fire("TRADE_SKILL_SHOW")
    eq(c.cooldowns.Alchemy["Transmute: Arcanite"], NOW + DAY, "still counting down")
    wow.now = NOW + DAY + 5
    eq(ns.CooldownName(ns.CooldownRows(c, wow.now)[1]), "Transmute: Arcanite +1 more", "both ready: one row")
    -- Two professions: soonest first, one row each.
    tailoring(2 * HOUR)
    rows = ns.CooldownRows(c, wow.now)
    eq(#rows, 2)
    eq(rows[1][1], "Transmute: Arcanite"); eq(rows[2][1], "Mooncloth")
end)

test("profession cooldowns: forgotten with the recipe or profession; secret answers ignored; repaired at load", function()
    local ns, c = cooldownStart()
    tailoring(DAY)
    eq(c.cooldowns.Tailoring.Mooncloth, NOW + DAY)
    -- Unlearned (or renamed): gone at the next scan.
    wow.tradeskill.recipes[2001].learned = false
    wow.fire("TRADE_SKILL_SHOW")
    eq(c.cooldowns, nil, "nothing left: no table kept")
    -- A secret answer stores nothing and breaks nothing.
    wow.tradeskill.recipes[2001].learned, wow.tradeskill.recipes[2001].cd = true, wow.SECRET
    wow.fire("TRADE_SKILL_SHOW")
    eq(c.cooldowns, nil)
    -- A profession dropped takes its cooldowns with it.
    tailoring(DAY)
    eq(c.cooldowns.Tailoring.Mooncloth, NOW + DAY)
    wow.profs = { { "Alchemy", 250 } }
    wow.fire("SKILL_LINES_CHANGED")
    eq(c.cooldowns, nil)
    -- /af cooldowns with none at all.
    wow.printed = {}
    SlashCmdList.ALTSFOREVER("cooldowns")
    assert(table.concat(wow.printed, "\n"):find("No profession cooldowns seen yet", 1, true))
    -- Damaged saves: wrong types dropped, good entries kept.
    local saved = overviewAlts()
    local key = next(saved.chars)
    saved.chars[key].cooldowns = { Tailoring = { Mooncloth = NOW, bad = "x" }, [3] = {}, Alchemy = "no", Empty = { bad = true } }
    wow.load(FILES)
    wow.login(saved)
    local cd = saved.chars[key].cooldowns
    eq(cd.Tailoring.Mooncloth, NOW); eq(cd.Tailoring.bad, nil)
    eq(cd[3], nil); eq(cd.Alchemy, nil); eq(cd.Empty, nil, "emptied by the repair: dropped")
end)

local function cooldownSaved()
    local saved = overviewAlts()
    local chars = saved.chars
    chars.High.cooldowns = { Tailoring = { Mooncloth = NOW - 10 },
        Alchemy = { ["Transmute: Arcanite"] = NOW + 3 * HOUR, ["Transmute: Iron to Gold"] = NOW + 3 * HOUR } }
    chars.Far.cooldowns = { Alchemy = { ["Transmute: Arcanite"] = NOW + 2 * DAY + 4 * HOUR } }
    chars.Low.cooldowns = { Tailoring = { Mooncloth = NOW - 5 }, Alchemy = { ["Transmute: Arcanite"] = NOW - 1 } }
    return saved
end

local function rowOf(name)
    for _, r in ipairs(overviewRows()) do
        if cell(r, 1):find(name, 1, true) then return r end
    end
end

local function cooldownButton(row)
    for _, b in ipairs(row.spaces) do
        if b.which == "cooldowns" then return b end
    end
end

local function tipText()
    local lines = {}
    for _, l in ipairs(GameTooltip.lines) do lines[#lines + 1] = table.concat(l, " = ") end
    return table.concat(lines, " | ")
end

test("the overview's Cooldowns column: ready, how many, or the soonest; sorts; points and clicks", function()
    local click = sortStart(cooldownSaved())
    local READY = "|cff20ff20"
    eq(AltsForeverFrame.sorts.cooldowns.col.title, "Cooldowns")
    eq(cell(rowOf("Aldric"), 20), "", "none seen: blank")
    eq(cell(rowOf("High"), 20), READY .. "Ready|r", "Mooncloth ready, the transmutes not")
    eq(cell(rowOf("Low"), 20), READY .. "2 ready|r", "one per profession")
    eq(cell(rowOf("Far"), 20), "2d 4h", "none ready: the soonest")
    eq(cell(rowOf("High"), 24), "Orgrimmar", "Zone after World buffs, Account and Guild")
    -- Sorted: the most ready first, then the soonest; none last.
    click("cooldowns")
    eq(overviewNames(), "Low, High, Far, Aldric")
    -- Pointing at a cell lists them; a click opens their professions on the first.
    local b = cooldownButton(rowOf("High"))
    b.scripts.OnEnter(b)
    local tip = tipText()
    assert(tip:find("[PRIEST]High = Cooldowns", 1, true), tip)
    assert(tip:find("Mooncloth = " .. READY .. "ready|r", 1, true), tip)
    assert(tip:find("Transmute: Arcanite +1 more = ready in 3h 0m", 1, true), tip)
    assert(tip:find("Click to open their professions", 1, true), tip)
    b.scripts.OnLeave(b)
    b.scripts.OnClick(b, "LeftButton")
    eq(AltsForeverCharacterFrame:IsShown(), true)
    eq(AltsForeverCharacterFrame.titleText, "Tailoring", "the profession of the first one listed")
    -- A character with none: the row's own tooltip and click.
    b = cooldownButton(rowOf("Aldric"))
    b.scripts.OnEnter(b)
    tip = tipText()
    assert(tip:find("Level 24", 1, true) and not tip:find("Click to open their professions", 1, true), tip)
    b.scripts.OnClick(b, "LeftButton")
    eq(AltsForeverCharacterFrame:IsShown(), true, "their gear, as the row's click")
end)

test("the open overview turns a cooldown to Ready when its time comes, only while the column shows", function()
    local saved = overviewAlts()
    saved.chars.Low.cooldowns = { Tailoring = { Mooncloth = NOW + 30 } }
    local function countdown()
        for i = #wow.timers, 1, -1 do
            local fn = wow.timers[i]
            if wow.delays[fn] == 30 then return fn end
        end
    end
    sortStart(saved)
    eq(cell(rowOf("Low"), 20), "1 min")
    local fn = countdown()
    assert(fn, "a refresh when it's ready")
    wow.now = NOW + 30
    fn()
    eq(cell(rowOf("Low"), 20), "|cff20ff20Ready|r")
    -- Column hidden: nothing to keep current.
    saved = overviewAlts()
    saved.chars.Low.cooldowns = { Tailoring = { Mooncloth = NOW + 30 } }
    saved.hiddenColumns = { cooldowns = true }
    wow.now = NOW
    sortStart(saved)
    eq(countdown(), nil)
end)

test("the Cooldowns column shows itself once someone has a cooldown, unless the player chose", function()
    local ns = cooldownStart()
    SlashCmdList.ALTSFOREVER("")
    local f = AltsForeverFrame
    local narrow = f.width
    eq(ns.ColumnShown("cooldowns"), false, "nobody has one: hidden")
    eq(overviewRows()[1].cells[20].shown, false)
    eq(AltsForeverDB.hiddenColumns, nil, "nothing saved for it")
    -- The first one seen: the open overview makes room for it.
    tailoring(DAY)
    eq(ns.ColumnShown("cooldowns"), true)
    eq(overviewRows()[1].cells[20].shown, true)
    eq(f.width, narrow + 70)
    eq(AltsForeverDB.hiddenColumns, nil, "still the player's default")
    -- The last one forgotten: gone again.
    wow.tradeskill.recipes[2001].learned = false
    wow.fire("TRADE_SKILL_SHOW")
    eq(ns.ColumnShown("cooldowns"), false)
    eq(f.width, narrow)
    -- Shown by the player: stays with none.
    ns.SetColumnShown("cooldowns", true)
    eq(AltsForeverDB.hiddenColumns.cooldowns, false)
    eq(ns.ColumnShown("cooldowns"), true)
    -- Hidden by the player: stays hidden with one.
    ns.SetColumnShown("cooldowns", false)
    wow.tradeskill.recipes[2001].learned = true
    wow.fire("TRADE_SKILL_SHOW")
    eq(AltsForeverDB.hiddenColumns.cooldowns, true)
    eq(ns.ColumnShown("cooldowns"), false)
    eq(overviewRows()[1].cells[20].shown, false)
    -- A damaged choice counts as none.
    AltsForeverDB.hiddenColumns.cooldowns = "yes"
    eq(ns.ColumnShown("cooldowns"), true, "someone has one")
end)

test("profession cooldowns: an unreadable answer keeps a running cooldown; the open overview follows a craft", function()
    local ns, c = cooldownStart()
    SlashCmdList.ALTSFOREVER("")
    tailoring(3 * DAY)
    eq(c.cooldowns.Tailoring.Mooncloth, NOW + 3 * DAY)
    -- The call failing, or a secret answer: nothing known, the running cooldown stays.
    local real = C_TradeSkillUI.GetRecipeCooldown
    C_TradeSkillUI.GetRecipeCooldown = function() error("not now") end
    wow.fire("BAG_UPDATE_DELAYED")
    C_TradeSkillUI.GetRecipeCooldown = real
    eq(c.cooldowns.Tailoring.Mooncloth, NOW + 3 * DAY, "a failed call")
    wow.tradeskill.recipes[2001].cd = wow.SECRET
    wow.fire("BAG_UPDATE_DELAYED")
    eq(c.cooldowns.Tailoring.Mooncloth, NOW + 3 * DAY, "a secret")
    wow.tradeskill.recipes[2001].cd = "soon"
    wow.fire("BAG_UPDATE_DELAYED")
    eq(c.cooldowns.Tailoring.Mooncloth, NOW + 3 * DAY, "not a number")
    -- Nor does "no cooldown" end it: its time does.
    wow.tradeskill.recipes[2001].cd = 0
    wow.fire("BAG_UPDATE_DELAYED")
    eq(c.cooldowns.Tailoring.Mooncloth, NOW + 3 * DAY, "0: kept")
    wow.now = NOW + 3 * DAY
    ns.RefreshOverview()
    local you = overviewRows()[1]
    eq(cell(you, 20), "|cff20ff20Ready|r", "the open overview shows it")
    -- Made again with the window open: the cell follows the craft, no other refresh.
    wow.tradeskill.recipes[2001].cd = DAY
    wow.fire("BAG_UPDATE_DELAYED")
    eq(cell(you, 20), "1d 0h")
end)

test("profession cooldowns: a recipe learned with the window open is watched at once", function()
    local ns, c = cooldownStart()
    tailoring(nil)
    wow.tradeskill.recipes[2001].learned = false
    wow.fire("TRADE_SKILL_SHOW")
    -- Learned (from the pattern) and made without closing the window.
    wow.tradeskill.recipes[2001].learned = true
    wow.fire("NEW_RECIPE_LEARNED", 2001)
    wow.tradeskill.recipes[2001].cd = 4 * DAY
    wow.fire("BAG_UPDATE_DELAYED")
    eq(c.cooldowns and c.cooldowns.Tailoring.Mooncloth, NOW + 4 * DAY)
    -- Another profession's recipe isn't added.
    wow.tradeskill.recipes[9001] = { name = "Transmute: Arcanite", learned = true, cd = DAY, prof = "Alchemy" }
    wow.fire("NEW_RECIPE_LEARNED", 9001)
    eq(c.cooldowns.Alchemy, nil)
end)

-- The Salt Shaker (a player's request, 2026-11-27): an item's cooldown, kept with
-- Leatherworking's.
local SHAKER = 15846

local function shakerStart(profs)
    local ns = wow.load(FILES)
    wow.now = NOW
    wow.profs = profs or { { "Leatherworking", 250, 300, line = 165 }, { "Skinning", 250, 300, line = 393 } }
    wow.itemNames[SHAKER] = "Salt Shaker"
    return ns
end

test("the Salt Shaker's cooldown: read like the hearthstone, kept with Leatherworking's", function()
    local ns = shakerStart()
    -- Used 10 minutes ago (game seconds), 3 days' cooldown.
    wow.cooldowns[SHAKER] = { wow.gameTime - 600, 3 * DAY }
    wow.login(overviewAlts())
    local c = ns.char
    eq(c.cooldowns.Leatherworking["Salt Shaker"], NOW + 3 * DAY - 600)
    eq(ns.CooldownCell(c, NOW), "2d 23h")
    local all = rowLines(ns)
    assert(all:find("Salt Shaker = ready in 2d 23h", 1, true), all)
    wow.printed = {}
    SlashCmdList.ALTSFOREVER("cooldowns")
    assert(table.concat(wow.printed, "\n"):find("Salt Shaker ready in 2d 23h", 1, true), table.concat(wow.printed, "\n"))
    -- Opening Leatherworking: its recipes are read, the shaker isn't one of them but stays.
    wow.tradeskill.prof, wow.tradeskill.line = "Leatherworking", 165
    wow.tradeskill.recipes = { [4001] = { name = "Rugged Armor Kit", learned = true } }
    wow.fire("TRADE_SKILL_SHOW")
    eq(c.cooldowns.Leatherworking["Salt Shaker"], NOW + 3 * DAY - 600, "kept by the window's reading")
    -- Still kept when its name can't be read for the moment.
    wow.itemNames[SHAKER] = nil
    wow.fire("TRADE_SKILL_SHOW")
    eq(c.cooldowns.Leatherworking["Salt Shaker"], NOW + 3 * DAY - 600, "not dropped on a guess")
    wow.itemNames[SHAKER] = "Salt Shaker"
end)

test("the Salt Shaker: used again, the global cooldown, ready, in the bank, secret answers", function()
    local ns = shakerStart()
    wow.login(overviewAlts())
    local c = ns.char
    eq(c.cooldowns, nil, "never on cooldown: nothing")
    -- Used: the game says so with BAG_UPDATE_COOLDOWN.
    wow.cooldowns[SHAKER] = { wow.gameTime, 3 * DAY }
    local v = ns.version
    wow.fire("BAG_UPDATE_COOLDOWN")
    eq(c.cooldowns.Leatherworking["Salt Shaker"], NOW + 3 * DAY)
    assert(ns.version > v, "tooltips and the overview refresh")
    -- The global cooldown after another item isn't the shaker's.
    wow.cooldowns[SHAKER] = { wow.gameTime, 1.5 }
    wow.fire("BAG_UPDATE_COOLDOWN")
    eq(c.cooldowns.Leatherworking["Salt Shaker"], NOW + 3 * DAY, "not in the bags: may be the bank's reading, kept")
    -- No cooldown with the shaker in the bags (a player saw it ready when it wasn't): the
    -- countdown goes on; it ends when its time passes.
    c.bags = c.bags or {}
    c.bags[SHAKER] = 1
    wow.cooldowns[SHAKER] = nil
    wow.fire("BAG_UPDATE_COOLDOWN")
    eq(c.cooldowns.Leatherworking["Salt Shaker"], NOW + 3 * DAY, "a reading of none ends nothing")
    wow.fire("PLAYER_ENTERING_WORLD", false, false)
    eq(c.cooldowns.Leatherworking["Salt Shaker"], NOW + 3 * DAY, "nor at a loading screen")
    eq(ns.CooldownCell(c, NOW), "3d 0h")
    assert(ns.CooldownCell(c, NOW + 3 * DAY + 60):find("Ready", 1, true), "ready once its time has passed")
    -- A secret answer is left alone.
    wow.cooldowns[SHAKER] = { wow.gameTime, 3 * DAY }
    wow.fire("BAG_UPDATE_COOLDOWN")
    local get = C_Container.GetItemCooldown
    C_Container.GetItemCooldown = function() return wow.SECRET, wow.SECRET, 1 end
    wow.now = NOW + HOUR
    wow.fire("BAG_UPDATE_COOLDOWN")
    eq(c.cooldowns.Leatherworking["Salt Shaker"], NOW + 3 * DAY, "kept")
    C_Container.GetItemCooldown = get
end)

test("the Salt Shaker: nothing without Leatherworking, or before its name loads", function()
    local ns = shakerStart({ { "Tailoring", 250, 300, line = 197 } })
    wow.cooldowns[SHAKER] = { wow.gameTime, 3 * DAY }
    wow.login(overviewAlts())
    eq(ns.char.cooldowns, nil, "not a leatherworker")
    ns = shakerStart()
    wow.itemNames[SHAKER] = nil
    wow.cooldowns[SHAKER] = { wow.gameTime, 3 * DAY }
    wow.login(overviewAlts())
    eq(ns.char.cooldowns, nil, "no name yet")
    local asked = false
    for _, id in ipairs(wow.itemLoads or {}) do asked = asked or id == SHAKER end
    assert(asked, "its name is requested")
    -- A failed load reads nothing; the name arriving later reads it, with no other event.
    wow.fire("GET_ITEM_INFO_RECEIVED", SHAKER, false)
    eq(ns.char.cooldowns, nil, "failed")
    wow.itemNames[SHAKER] = "Salt Shaker"
    wow.fire("GET_ITEM_INFO_RECEIVED", SHAKER, true)
    eq(ns.char.cooldowns, nil, "the failed request was let go: not asked again until the next scan")
    wow.itemNames[SHAKER] = nil
    wow.fire("BAG_UPDATE_COOLDOWN")
    wow.itemNames[SHAKER] = "Salt Shaker"
    local v = ns.version
    wow.fire("GET_ITEM_INFO_RECEIVED", SHAKER, true)
    eq(ns.char.cooldowns.Leatherworking["Salt Shaker"], NOW + 3 * DAY, "read once it loads")
    assert(ns.version > v, "and shown")
    -- Another item arriving does nothing.
    wow.fire("GET_ITEM_INFO_RECEIVED", 2589, true)
end)

-- Mooncloth, transmutes and the shaker showed "Ready" on characters still on cooldown (a player,
-- 2027-01-01).
test("a countdown under way isn't ended by a reading of none or of a moment's cooldown", function()
    for _, id in ipairs({ 18560, 2001 }) do -- known to be long, and one the game says nothing of
        local ns, c = cooldownStart()
        local recipe = { name = "Mooncloth", learned = true, cd = 4 * DAY }
        wow.tradeskill.prof, wow.tradeskill.recipes = "Tailoring", { [id] = recipe }
        wow.fire("TRADE_SKILL_SHOW")
        local function kept(cd, day, msg)
            recipe.cd, recipe.day = cd, day
            wow.fire("TRADE_SKILL_SHOW")
            eq(c.cooldowns.Tailoring.Mooncloth, NOW + 4 * DAY, id .. ": " .. msg)
            wow.fire("BAG_UPDATE_DELAYED")
            eq(c.cooldowns.Tailoring.Mooncloth, NOW + 4 * DAY, id .. ": " .. msg .. ", after a craft")
        end
        kept(nil, nil, "none")
        kept(0, nil, "0")
        kept(8, nil, "8 seconds")
        kept(HOUR, nil, "an hour")
        kept(HOUR, true, "an hour, called a day cooldown")
        -- One with a long time left is the real one, sooner or later than what was kept.
        recipe.cd, recipe.day = 2 * DAY, nil
        wow.fire("BAG_UPDATE_DELAYED")
        eq(c.cooldowns.Tailoring.Mooncloth, NOW + 2 * DAY, "sooner")
        recipe.cd = 3 * DAY
        wow.fire("BAG_UPDATE_DELAYED")
        eq(c.cooldowns.Tailoring.Mooncloth, NOW + 3 * DAY, "later")
        -- Over by its time: a reading of none leaves it ready.
        wow.now = NOW + 3 * DAY + 10
        recipe.cd = nil
        wow.fire("TRADE_SKILL_SHOW")
        eq(ns.CooldownCell(c, wow.now), "|cff20ff20Ready|r")
    end
end)

test("the Salt Shaker and Dedicated Study: a moment's cooldown doesn't end their countdown either", function()
    local ns = shakerStart()
    wow.cooldowns[SHAKER] = { wow.gameTime, 3 * DAY }
    wow.login(overviewAlts())
    local c = ns.char
    for _, left in ipairs({ 8, 30, HOUR }) do
        wow.cooldowns[SHAKER] = { wow.gameTime, left }
        wow.fire("BAG_UPDATE_COOLDOWN")
        eq(c.cooldowns.Leatherworking["Salt Shaker"], NOW + 3 * DAY, left .. " seconds")
    end
    wow.cooldowns[SHAKER] = { wow.gameTime - DAY, 3 * DAY }
    wow.fire("BAG_UPDATE_COOLDOWN")
    eq(c.cooldowns.Leatherworking["Salt Shaker"], NOW + 2 * DAY, "a long one is the real one")
    wow.now = NOW + 2 * DAY + 10
    wow.cooldowns[SHAKER] = { wow.gameTime, 3 * DAY }
    wow.fire("BAG_UPDATE_COOLDOWN")
    eq(c.cooldowns.Leatherworking["Salt Shaker"], NOW + 5 * DAY + 10, "used again")

    wow.spellNames[1225469] = "Dedicated Study"
    wow.spellCooldowns[1225469] = { wow.gameTime, 23 * HOUR }
    wow.fire("SPELLS_CHANGED")
    eq(c.cooldowns.Legacy["Dedicated Study"], wow.now + 23 * HOUR)
    wow.spellCooldowns[1225469] = { wow.gameTime, 90 }
    wow.fire("SPELLS_CHANGED")
    eq(c.cooldowns.Legacy["Dedicated Study"], wow.now + 23 * HOUR, "90 seconds")
    -- Started before the PC was (GetTime counts from there): a start below 0.
    c.cooldowns = nil
    wow.spellCooldowns[1225469] = { wow.gameTime - 2 * HOUR, 23 * HOUR }
    assert(wow.gameTime < 2 * HOUR)
    wow.fire("SPELLS_CHANGED")
    eq(c.cooldowns.Legacy["Dedicated Study"], wow.now + 21 * HOUR)
end)

-- A tailor and alchemist seen before, with their recipes on record (`kept` = c.cooldowns); logs in.
local function recipesKnown(kept, spells, unnamed)
    local saved = overviewAlts()
    local c = saved.chars.Aldric or alt("Aldric", "MAGE", {})
    saved.chars.Aldric = c
    c.profs = { Tailoring = 250, Alchemy = 250 }
    c.recipes = { Tailoring = { mooncloth = true, ["bolt of silk cloth"] = true }, Alchemy = { ["transmute: legionite"] = true } }
    c.cooldowns = kept
    saved.recipeInfo = {
        Tailoring = { mooncloth = ";Mooncloth;;18560;1", ["bolt of silk cloth"] = ";Bolt of Silk Cloth;;3839;1" },
        -- One Classic hasn't got: read by its spell once it has been seen on cooldown.
        Alchemy = { ["transmute: legionite"] = ";Transmute: Legionite;;990001;2",
            -- Another character's: this one doesn't know it.
            ["transmute: arcanite"] = ";Transmute: Arcanite;;17187;2" },
    }
    local ns = wow.load(FILES)
    wow.now = NOW
    wow.profs = { { "Tailoring", 250 }, { "Alchemy", 250 } }
    if not unnamed then wow.spellNames[18560], wow.spellNames[17187] = "Mooncloth", "Transmute: Arcanite" end
    for id, cd in pairs(spells or {}) do wow.spellCooldowns[id] = { wow.gameTime - cd[1], cd[2] } end
    wow.timers = {}
    wow.login(saved)
    wow.fire("PLAYER_ENTERING_WORLD", true, false)
    return ns, ns.char
end

test("recipe cooldowns are put right at login by the recipes' spells, with no window opened", function()
    local stale = { Tailoring = { Mooncloth = NOW - DAY }, Alchemy = { ["Transmute: Legionite"] = NOW - DAY } }
    local ns, c = recipesKnown(stale, { [18560] = { HOUR, 95 * HOUR }, [990001] = { HOUR, 47 * HOUR }, [17187] = { HOUR, 47 * HOUR } })
    eq(c.cooldowns.Tailoring.Mooncloth, NOW + 94 * HOUR)
    eq(c.cooldowns.Alchemy["Transmute: Legionite"], NOW + 46 * HOUR, "one on record by its name")
    eq(c.cooldowns.Alchemy["Transmute: Arcanite"], nil, "not theirs")
    eq(ns.CooldownCell(c, NOW), "1d 22h")
    -- Never seen on cooldown before: Mooncloth and Classic's transmutes are known by ID.
    ns, c = recipesKnown(nil, { [18560] = { HOUR, 95 * HOUR }, [990001] = { HOUR, 47 * HOUR }, [3839] = { 0, 95 * HOUR } })
    eq(c.cooldowns.Tailoring.Mooncloth, NOW + 94 * HOUR)
    eq(c.cooldowns.Tailoring["Bolt of Silk Cloth"], nil); eq(c.cooldowns.Alchemy, nil, "not known to have one")
    -- Nothing from the game yet at the loading screen: read again a few seconds on, before the
    -- login reminders.
    ns, c = recipesKnown({ Tailoring = { Mooncloth = NOW - DAY } })
    eq(c.cooldowns.Tailoring.Mooncloth, NOW - DAY)
    wow.spellCooldowns[18560] = { wow.gameTime, 95 * HOUR }
    local at
    for _, fn in ipairs(wow.timers) do if wow.delays[fn] == 5 then at = true end end
    assert(at, "looked at again after 5 seconds")
    runTimers()
    eq(c.cooldowns.Tailoring.Mooncloth, NOW + 95 * HOUR)
end)

test("recipe cooldowns by spell: the global cooldown, a lockout, an hour's, a secret or none change nothing", function()
    local ns, c = recipesKnown({ Tailoring = { Mooncloth = NOW + 2 * DAY } })
    local get = C_Spell.GetSpellCooldown
    for _, cd in ipairs({ { 0, 0 }, { 0, 1.5 }, { 0, 10 }, { 0, HOUR }, { 4 * DAY, 3 * DAY } }) do
        wow.spellCooldowns[18560] = { wow.gameTime - cd[1], cd[2] }
        eq(ns.ReadCooldownSpells(c), false)
        eq(c.cooldowns.Tailoring.Mooncloth, NOW + 2 * DAY, cd[2] .. " seconds")
    end
    for _, answer in ipairs({ { startTime = wow.SECRET, duration = wow.SECRET }, {} }) do
        C_Spell.GetSpellCooldown = function() return answer end
        eq(ns.ReadCooldownSpells(c), false)
    end
    C_Spell.GetSpellCooldown = function() error("not now") end
    eq(ns.ReadCooldownSpells(c), false)
    C_Spell.GetSpellCooldown = function() return nil end
    eq(ns.ReadCooldownSpells(c), false)
    C_Spell.GetSpellCooldown = get
    eq(c.cooldowns.Tailoring.Mooncloth, NOW + 2 * DAY)
    -- Nor do they start one over again that's ready.
    c.cooldowns.Tailoring.Mooncloth = NOW - DAY
    for _, seconds in ipairs({ 1.5, 10, HOUR }) do
        wow.spellCooldowns[18560] = { wow.gameTime, seconds }
        eq(ns.ReadCooldownSpells(c), false)
        eq(c.cooldowns.Tailoring.Mooncloth, NOW - DAY, seconds .. " seconds, ready")
    end
end)

test("a cooldown started with the profession window closed is recorded by the cast", function()
    local ns, c = recipesKnown({ Tailoring = { Mooncloth = NOW - DAY } })
    runTimers()
    wow.timers = {}
    SlashCmdList.ALTSFOREVER("")
    wow.fire("UNIT_SPELLCAST_SUCCEEDED", "player", "Cast-guid", 3839)
    wow.fire("UNIT_SPELLCAST_SUCCEEDED", "party1", "Cast-guid", 18560)
    wow.fire("UNIT_SPELLCAST_SUCCEEDED", "player", "Cast-guid", wow.SECRET)
    eq(#wow.timers, 0, "another spell, someone else's, a secret one")
    wow.fire("UNIT_SPELLCAST_SUCCEEDED", "player", "Cast-guid", 18560)
    eq(#wow.timers, 2)
    eq(wow.delays[wow.timers[2]], 3, "again, in case the game is slow")
    eq(c.cooldowns.Tailoring.Mooncloth, NOW - DAY, "not before")
    wow.spellCooldowns[18560] = { wow.gameTime, 95 * HOUR }
    local v = ns.version
    runTimers()
    eq(c.cooldowns.Tailoring.Mooncloth, NOW + 95 * HOUR)
    assert(ns.version > v, "tooltips refresh")
    eq(cell(overviewRows()[1], 20), "3d 23h", "the open overview too")
end)

test("a cooldown started just before logging out is saved, its timed reads still to come (peer review)", function()
    for _, kept in ipairs({ NOW - DAY, false }) do
        local ns, c = recipesKnown(kept and { Tailoring = { Mooncloth = kept } } or nil)
        runTimers()
        wow.timers = {}
        wow.fire("UNIT_SPELLCAST_SUCCEEDED", "player", "Cast-guid", 18560)
        wow.spellCooldowns[18560] = { wow.gameTime, 95 * HOUR }
        wow.fire("PLAYER_LOGOUT")
        eq(c.cooldowns.Tailoring.Mooncloth, NOW + 95 * HOUR)
        eq(AltsForeverDB.chars.Aldric.cooldowns.Tailoring.Mooncloth, NOW + 95 * HOUR, "in the saved data")
        -- The game having let go of the character's cooldowns by then changes nothing.
        for _, cd in ipairs({ { 0, 0 }, { wow.gameTime, 1.5 } }) do
            wow.spellCooldowns[18560] = cd
            wow.fire("PLAYER_LOGOUT")
            eq(c.cooldowns.Tailoring.Mooncloth, NOW + 95 * HOUR)
        end
    end
end)

test("a long recipe is known by its ID on record, the game naming no spell at login (peer review)", function()
    local ns, c = recipesKnown(nil, nil, true)
    eq(c.cooldowns, nil, "the game has no cooldown yet either")
    wow.spellCooldowns[18560] = { wow.gameTime, 95 * HOUR }
    runTimers()
    eq(c.cooldowns.Tailoring.Mooncloth, NOW + 95 * HOUR, "looked at again after 5 seconds")
    -- And its next craft, the window closed.
    wow.now = NOW + 5 * DAY
    wow.fire("UNIT_SPELLCAST_SUCCEEDED", "player", "Cast-guid", 18560)
    runTimers()
    eq(c.cooldowns.Tailoring.Mooncloth, wow.now + 95 * HOUR)
end)

test("recipe cooldowns by spell: watched once the window has shown them; nothing for a character without", function()
    local ns, c = cooldownStart()
    wow.timers = {}
    wow.fire("PLAYER_ENTERING_WORLD", false, false)
    for _, fn in ipairs(wow.timers) do assert(wow.delays[fn] ~= 5, "no long recipe: no second look") end
    -- Read from the window the first time it's on cooldown; the next one is made with it closed.
    wow.spellNames[990001] = "Transmute: Legionite"
    wow.tradeskill.prof = "Alchemy"
    wow.tradeskill.recipes = { [990001] = { name = "Transmute: Legionite", learned = true } }
    wow.fire("TRADE_SKILL_SHOW")
    wow.timers = {}
    wow.fire("UNIT_SPELLCAST_SUCCEEDED", "player", "Cast-guid", 990001)
    eq(#wow.timers, 0, "not known to have a cooldown")
    wow.tradeskill.recipes[990001].cd = 47 * HOUR
    wow.fire("BAG_UPDATE_DELAYED")
    eq(c.cooldowns.Alchemy["Transmute: Legionite"], NOW + 47 * HOUR)
    wow.fire("TRADE_SKILL_CLOSE")
    wow.now = NOW + 3 * DAY
    wow.timers = {}
    wow.fire("UNIT_SPELLCAST_SUCCEEDED", "player", "Cast-guid", 990001)
    wow.spellCooldowns[990001] = { wow.gameTime, 47 * HOUR }
    runTimers()
    eq(c.cooldowns.Alchemy["Transmute: Legionite"], wow.now + 47 * HOUR)
    -- Learning Mooncloth with the window open: known by ID at once.
    wow.tradeskill.prof = "Tailoring"
    wow.tradeskill.recipes = { [2002] = { name = "Bolt of Silk Cloth", learned = true } }
    wow.fire("TRADE_SKILL_SHOW")
    wow.spellNames[18560] = "Mooncloth"
    wow.tradeskill.recipes[18560] = { name = "Mooncloth", learned = true }
    wow.fire("NEW_RECIPE_LEARNED", 18560)
    wow.fire("TRADE_SKILL_CLOSE")
    wow.spellCooldowns[18560] = { wow.gameTime, 95 * HOUR }
    wow.fire("UNIT_SPELLCAST_SUCCEEDED", "player", "Cast-guid", 18560)
    runTimers()
    eq(c.cooldowns.Tailoring.Mooncloth, wow.now + 95 * HOUR)
    -- The profession dropped: its recipes are let go.
    wow.profs = { { "Alchemy", 250 } }
    wow.fire("SKILL_LINES_CHANGED")
    c.cooldowns = nil
    ns.ReadCooldownSpells(c)
    eq(c.cooldowns and c.cooldowns.Tailoring, nil, "not read for a profession they gave up")
end)

-- Dedicated Study (a Legacy talent; a player's comment, 2026-11-28): a 23 h spell cooldown,
-- kept apart from the professions' and shown only once seen on cooldown.
local STUDY = 1225469

local function studyStart()
    local ns, c = cooldownStart()
    wow.spellNames[STUDY] = "Dedicated Study"
    wow.playerSpells[STUDY] = true
    return ns, c
end

local function cast(id)
    wow.spellCooldowns[id] = { wow.gameTime, 23 * HOUR }
    wow.fire("UNIT_SPELLCAST_SUCCEEDED", "player", "Cast-guid", id)
end

test("Dedicated Study: shown once cast, counting down, kept through readings of none, gone with the talent", function()
    local ns, c = studyStart()
    eq(c.cooldowns, nil, "never cast: nothing")
    wow.timers = {}
    cast(12345)
    eq(#wow.timers, 0, "another spell: nothing read")
    cast(STUDY)
    eq(c.cooldowns, nil, "read a moment later")
    runTimers()
    eq(c.cooldowns.Legacy["Dedicated Study"], NOW + 23 * HOUR)
    eq(ns.CooldownCell(c, NOW), "23h 0m")
    local all = rowLines(ns)
    assert(all:find("Dedicated Study = ready in 23h 0m", 1, true), all)
    -- With a profession's cooldown too: the cell's click opens the profession, not "Legacy".
    tailoring(3 * DAY)
    wow.fire("TRADE_SKILL_CLOSE")
    c.cooldowns.Alchemy = { ["Transmute: Arcanite"] = NOW + 2 * DAY } -- after Study, before Mooncloth
    local b = cooldownButton(rowOf("Aldric"))
    b.scripts.OnClick(b, "LeftButton")
    eq(AltsForeverCharacterFrame.titleText, "Alchemy", "the first profession's cooldown")
    c.cooldowns.Alchemy = nil
    -- The profession window's reading and a skill change leave it alone.
    wow.tradeskill.recipes[2001].learned = false
    wow.fire("TRADE_SKILL_SHOW")
    wow.profs = { { "Alchemy", 250 } }
    wow.fire("SKILL_LINES_CHANGED")
    eq(c.cooldowns.Legacy["Dedicated Study"], NOW + 23 * HOUR, "not a profession's")
    -- A reading of no cooldown (a loading screen before the game has it; a player saw
    -- "ready" with hours left in 1.14.1) or of an unknown spell keeps the countdown.
    wow.spellCooldowns[STUDY] = nil
    wow.fire("TRADE_SKILL_CLOSE")
    wow.fire("PLAYER_ENTERING_WORLD")
    wow.fire("SPELLS_CHANGED")
    wow.fire("TRAIT_CONFIG_UPDATED", 1)
    wow.playerSpells[STUDY] = false
    wow.fire("PLAYER_ENTERING_WORLD")
    eq(c.cooldowns.Legacy["Dedicated Study"], NOW + 23 * HOUR, "still counting down")
    eq(ns.CooldownCell(c, NOW), "23h 0m")
    -- The real reading arriving later, here with the spellbook: it replaces the stored time.
    wow.playerSpells[STUDY] = true
    wow.gameTime = 100000
    wow.spellCooldowns[STUDY] = { wow.gameTime - 2 * HOUR, 23 * HOUR }
    wow.fire("SPELLS_CHANGED")
    eq(c.cooldowns.Legacy["Dedicated Study"], NOW + 21 * HOUR, "read again")
    -- Once the time has passed it's ready; the talent given up then: gone.
    wow.spellCooldowns[STUDY] = nil
    c.cooldowns.Legacy["Dedicated Study"] = NOW - 60
    wow.fire("PLAYER_ENTERING_WORLD")
    eq(c.cooldowns.Legacy["Dedicated Study"], NOW - 60, "ready, talent still known")
    eq(ns.CooldownCell(c, NOW), "|cff20ff20Ready|r")
    wow.playerSpells[STUDY] = false
    wow.fire("TRAIT_CONFIG_UPDATED", 1)
    eq(c.cooldowns, nil)
end)

test("Dedicated Study: nothing from the global cooldown, a secret, or before its name is known", function()
    local ns, c = studyStart()
    wow.gameTime = 100000
    wow.spellCooldowns[STUDY] = { wow.gameTime, 1.5 }
    wow.fire("PLAYER_ENTERING_WORLD")
    eq(c.cooldowns, nil, "the global cooldown")
    wow.spellCooldowns[STUDY] = { wow.gameTime, 30 }
    wow.fire("PLAYER_ENTERING_WORLD")
    eq(c.cooldowns, nil, "a short reading")
    wow.spellCooldowns[STUDY] = { wow.SECRET, 23 * HOUR }
    wow.fire("PLAYER_ENTERING_WORLD")
    eq(c.cooldowns, nil, "a secret")
    wow.spellNames[STUDY] = nil
    wow.spellCooldowns[STUDY] = { wow.gameTime - 3600, 23 * HOUR }
    wow.fire("PLAYER_ENTERING_WORLD")
    eq(c.cooldowns, nil, "no name yet")
    -- Read at the loading screen once it's known: an hour in.
    wow.spellNames[STUDY] = "Dedicated Study"
    wow.fire("PLAYER_ENTERING_WORLD")
    eq(c.cooldowns.Legacy["Dedicated Study"], NOW + 22 * HOUR)
    -- A reading a few seconds off changes nothing; an unknown talent with no cooldown never adds one.
    wow.gameTime = wow.gameTime + 5
    wow.fire("PLAYER_ENTERING_WORLD")
    eq(c.cooldowns.Legacy["Dedicated Study"], NOW + 22 * HOUR)
end)


-- The clock time follows the game clock's 12/24-hour choice and its weekday names
-- (a player's suggestion, 2026-11-30).
test("cooldown times: the clock time in the game clock's 12-hour form, with the game's weekday names", function()
    local ns = cooldownStart()
    local saved = { GetCVarBool, TIMEMANAGER_AM, TIMEMANAGER_PM, CALENDAR_WEEKDAY_NAMES }
    local ok, err = pcall(function()
        GetCVarBool = function(name) return name ~= "timeMgrUseMilitaryTime" end
        TIMEMANAGER_AM, TIMEMANAGER_PM = "am", "pm"
        local t = os.date("*t", NOW)
        local morning = os.time({ year = t.year, month = t.month, day = t.day, hour = 9, min = 5 })
        local evening = morning + 11 * HOUR -- 20:05
        eq(ns.CooldownText(evening, morning), "ready in 11h 0m (at 8:05 pm)")
        eq(ns.CooldownText(morning + 3 * HOUR - 5 * 60, morning), "ready in 2h 55m (at 12:00 pm)")
        CALENDAR_WEEKDAY_NAMES = { "Su", "Mo", "Tu", "We", "Th", "Fr", "Sa" }
        local tomorrow = morning + DAY
        eq(ns.CooldownText(tomorrow, morning), "ready in 1d 0h (at " .. CALENDAR_WEEKDAY_NAMES[os.date("*t", tomorrow).wday] .. " 9:05 am)")
        GetCVarBool = function() return true end
        eq(ns.CooldownText(evening, morning), "ready in 11h 0m (at 20:05)", "24-hour")
    end)
    GetCVarBool, TIMEMANAGER_AM, TIMEMANAGER_PM, CALENDAR_WEEKDAY_NAMES = saved[1], saved[2], saved[3], saved[4]
    assert(ok, err)
end)

-- A chat line when a cooldown comes ready (a player's suggestion, 2026-11-30): while
-- playing, by a timer waiting for the soonest; at login for those that came ready offline.
local function readyLines()
    local out = {}
    for _, l in ipairs(wow.printed) do
        if l:find("Ready on", 1, true) then out[#out + 1] = l end
    end
    return table.concat(out, "\n")
end

test("cooldown reminders: said in chat when one comes ready, and at login for those ready while away", function()
    local ns, c = studyStart()
    runTimers() -- the login check: nothing seen before, so nothing said
    eq(AltsForeverDB.cooldownsSeen, NOW)
    eq(readyLines(), "")
    -- Cast: the wait is set for the moment it's ready.
    wow.timers = {}
    cast(STUDY)
    runTimers() -- the read 0.5 s after the cast, which sets the wait
    eq(c.cooldowns.Legacy["Dedicated Study"], NOW + 23 * HOUR)
    eq(#wow.timers, 1, "one wait")
    -- Several changes leave only the latest wait acting.
    c.cooldowns.Tailoring = { Mooncloth = NOW + 2 * HOUR, ["Mooncloth Robe"] = NOW + 2 * HOUR + 30 }
    ns.WatchReady()
    ns.WatchReady()
    wow.printed = {}
    wow.now = NOW + 2 * HOUR + 31
    runTimers()
    local said = readyLines()
    assert(said:find("Ready on", 1, true) and said:find("Mooncloth +1 more", 1, true), said)
    local _, lines = said:gsub("Ready on", "")
    eq(lines, 1, "said once, one line for the character")
    eq(#wow.timers, 1, "only the latest wait goes on to set the next")
    assert(not said:find("Dedicated Study", 1, true), "not ready yet")
    -- Logged out past Study's time: said at the next login's check.
    wow.printed = {}
    wow.now = NOW + 24 * HOUR
    ns.CheckReady()
    said = readyLines()
    assert(said:find("Dedicated Study", 1, true) and not said:find("Mooncloth", 1, true), said)
    -- Nothing twice.
    wow.printed = {}
    ns.CheckReady()
    eq(readyLines(), "")
end)

test("cooldown reminders: a cooldown further off than the game's timers reach is waited for a day at a time", function()
    local ns, c = studyStart()
    runTimers() -- the login check
    wow.timers = {}
    -- As 1.14.2 could save one (read across GetTime's roll-over), arriving after the load's
    -- repair; the timer refuses waits of 49.7 days or more.
    c.cooldowns = { Tailoring = { Mooncloth = NOW + 4334225 } }
    ns.WatchReady()
    eq(#wow.timers, 1)
    eq(wow.delays[wow.timers[1]], 86400, "a day")
    -- The day's check says nothing and waits again.
    wow.printed = {}
    wow.now = NOW + 86400
    runTimers()
    eq(readyLines(), "")
    eq(#wow.timers, 1, "waiting again")
    eq(wow.delays[wow.timers[1]], 86400)
    -- A near one is waited for exactly, as before.
    wow.timers = {}
    c.cooldowns.Tailoring.Mooncloth = wow.now + HOUR
    ns.WatchReady()
    eq(wow.delays[wow.timers[1]], HOUR + 1)
end)

test("cooldown reminders: one come ready but not yet said survives a new wait (Codex review)", function()
    local ns, c = studyStart()
    runTimers() -- the login check
    wow.timers = {} -- whatever else login left waiting
    c.cooldowns = { Tailoring = { Mooncloth = NOW + HOUR } }
    ns.WatchReady()
    -- Its time comes; something changes cooldowns before the wait runs, with none to come.
    wow.now = NOW + HOUR
    ns.WatchReady()
    eq(#wow.timers, 1, "the check due a second later says it")
    wow.printed = {}
    runTimers()
    local said = readyLines()
    assert(said:find("Mooncloth", 1, true), said)
    local _, lines = said:gsub("Ready on", "")
    eq(lines, 1, "said once")
    eq(#wow.timers, 0, "nothing left to wait for")
    -- A synced character's already-ready cooldown: said too.
    ns.db.chars["High"].cooldowns = { Alchemy = { ["Transmute: Arcanite"] = NOW + HOUR - 60 } }
    ns.WatchReady()
    wow.printed = {}
    runTimers()
    eq(readyLines(), "", "came ready before the last check: already past, not said")
    ns.db.chars["High"].cooldowns = { Alchemy = { ["Transmute: Arcanite"] = NOW + HOUR + 30 } }
    wow.now = NOW + HOUR + 60
    ns.WatchReady()
    runTimers()
    assert(readyLines():find("Transmute: Arcanite", 1, true), readyLines())
end)

-- Peer review, 2026-12-22: every weapon skill-up left a timer of up to a day.
test("cooldown reminders: a burst of skill-ups leaves one timer, and doesn't put a reminder off", function()
    local ns, c = studyStart()
    runTimers()
    -- The reminder's own waits (the weapon skill scan also waits, under 6 s).
    local function waits()
        local n, last = 0, nil
        for _, fn in ipairs(wow.timers) do
            if (wow.delays[fn] or 0) >= 6 then n, last = n + 1, wow.delays[fn] end
        end
        return n, last
    end
    wow.timers = {}
    c.cooldowns = { Tailoring = { Mooncloth = NOW + 20 * HOUR } }
    for _ = 1, 50 do wow.fire("SKILL_LINES_CHANGED") end
    eq(waits(), 1)
    -- One already ready and unsaid gets a check in 6 s; more skill-ups don't put it off.
    c.cooldowns.Tailoring["Mooncloth Robe"] = NOW + 5
    wow.now = NOW + 10
    wow.fire("SKILL_LINES_CHANGED")
    local n, last = waits()
    eq(n, 2); eq(last, 6)
    wow.now = NOW + 15
    for _ = 1, 50 do wow.fire("SKILL_LINES_CHANGED") end
    eq(waits(), 2)
    wow.printed = {}
    runTimers()
    assert(readyLines():find("Mooncloth Robe", 1, true), readyLines())
    n, last = waits()
    eq(n, 1, "then one wait, for Mooncloth"); eq(last, 20 * HOUR - 15 + 1)
end)

test("cooldown reminders: off says nothing and waits for nothing; on again starts from then", function()
    local ns, c = studyStart()
    runTimers()
    c.cooldowns = { Tailoring = { Mooncloth = NOW + HOUR } }
    SlashCmdList.ALTSFOREVER("cooldowns off")
    eq(AltsForeverDB.cooldownNoticeOff, true)
    assert(table.concat(wow.printed, "\n"):find("Cooldown reminders off.", 1, true))
    wow.timers = {}
    ns.WatchReady()
    eq(#wow.timers, 0, "no wait while off")
    wow.printed = {}
    wow.now = NOW + 2 * HOUR
    ns.CheckReady()
    eq(readyLines(), "", "off: nothing said")
    -- Another comes ready while off, with no check between (no wait while off).
    c.cooldowns.Tailoring.Mooncloth = NOW + 3 * HOUR
    wow.now = NOW + 4 * HOUR
    -- Back on: what came ready while off isn't said.
    SlashCmdList.ALTSFOREVER("cooldowns on")
    eq(AltsForeverDB.cooldownNoticeOff, nil)
    wow.printed = {}
    ns.CheckReady()
    eq(readyLines(), "")
    -- The Options page tick box is the same setting.
    pageBox("Cooldown reminders").setSelected()
    eq(AltsForeverDB.cooldownNoticeOff, true)
end)


-- GetTime() rolls over every 2^32 ms (49 days 17 h): a cooldown started on the other side of
-- it read that much too long (a player saw "50d 5h" on a 12 h cooldown, 2026-11-30).
local WRAP = 4294967.296

test("cooldowns read across GetTime's roll-over: taken back, and saved ones put right at load", function()
    local ns, c = studyStart()
    -- Recipe: seconds left, a roll-over too many.
    tailoring(WRAP + 12 * HOUR)
    eq(c.cooldowns.Tailoring.Mooncloth, NOW + 12 * HOUR, "recipe")
    -- Dedicated Study: started "after" now, by the roll-over.
    wow.spellCooldowns[STUDY] = { wow.gameTime + WRAP - HOUR, 23 * HOUR }
    ns.ScanStudy(c)
    eq(c.cooldowns.Legacy["Dedicated Study"], NOW + 22 * HOUR, "spell")
    -- Hearthstone, both ways.
    wow.cooldowns[6948] = { wow.gameTime + WRAP - 600, 3600 }
    ns.ScanHearth(c)
    eq(c.hearthReady, NOW + 3000, "hearthstone")
    local was = wow.gameTime
    wow.gameTime = WRAP + 1000 -- the clock past a roll-over, the cooldown just after it
    wow.cooldowns[6948] = { 1000 - 600, 3600 }
    ns.ScanHearth(c)
    wow.gameTime = was
    eq(c.hearthReady, NOW + 3000, "the other way round")
    -- Salt Shaker.
    ns = shakerStart()
    wow.cooldowns[SHAKER] = { wow.gameTime + WRAP - 600, 3 * DAY }
    wow.login(overviewAlts())
    eq(ns.char.cooldowns.Leatherworking["Salt Shaker"], NOW + 3 * DAY - 600, "item")
    -- Saved by 1.14.2: put right at load, on every character; good times untouched.
    local saved = overviewAlts()
    local keys = {}
    for key, alt in pairs(saved.chars) do
        keys[#keys + 1] = key
        alt.cooldowns = { Tailoring = { Mooncloth = math.floor(NOW + WRAP + 12 * HOUR + 0.5), ["Mooncloth Robe"] = NOW + 2 * DAY } }
        alt.hearthReady = math.floor(NOW + WRAP + 600 + 0.5)
    end
    ns = wow.load(FILES)
    wow.now = NOW
    wow.login(saved)
    for _, key in ipairs(keys) do
        local alt = saved.chars[key]
        eq(alt.cooldowns.Tailoring.Mooncloth, NOW + 12 * HOUR, key)
        eq(alt.cooldowns.Tailoring["Mooncloth Robe"], NOW + 2 * DAY, key)
        eq(alt.hearthReady, NOW + 600, key)
    end
    -- An alt left for 30 days: still put right (it's ready by now), going by when they were
    -- last seen, not by the login (Codex review).
    saved = overviewAlts()
    for _, key in ipairs(keys) do
        local alt = saved.chars[key]
        alt.seen, alt.updated = NOW, NOW - 60
        alt.cooldowns = { Tailoring = { Mooncloth = math.floor(NOW + WRAP + 12 * HOUR + 0.5) } }
        alt.hearthReady = math.floor(NOW + WRAP + 600 + 0.5)
    end
    ns = wow.load(FILES)
    wow.now = NOW + 30 * DAY
    wow.login(saved)
    for _, key in ipairs(keys) do
        local alt = saved.chars[key]
        eq(alt.cooldowns.Tailoring.Mooncloth, NOW + 12 * HOUR, key)
        eq(ns.CooldownCell(alt, wow.now), "|cff20ff20Ready|r", key)
        eq(alt.hearthReady, NOW + 600, key)
    end
    -- With no time at all for the character, the login's.
    saved = overviewAlts()
    local alt = saved.chars[keys[1]]
    alt.seen, alt.updated = nil, nil
    alt.cooldowns = { Tailoring = { Mooncloth = math.floor(NOW + WRAP + 12 * HOUR + 0.5) } }
    wow.load(FILES)
    wow.now = NOW
    wow.login(saved)
    eq(alt.cooldowns.Tailoring.Mooncloth, NOW + 12 * HOUR, "no time saved")
end)

test("short cooldowns are left out; a long one near its end, a day cooldown or a long spell are kept", function()
    local ns, c = cooldownStart()
    tailoring(HOUR)
    eq(c.cooldowns, nil, "a 1-hour cooldown: never kept")
    -- One kept by an earlier version goes when it's read again.
    c.cooldowns = { Tailoring = { Mooncloth = NOW - 10 } }
    wow.fire("BAG_UPDATE_DELAYED")
    eq(c.cooldowns, nil, "read again as short: dropped")
    -- A long one read in its last hour is the countdown already kept.
    wow.tradeskill.recipes[2001].cd = 3 * DAY
    wow.fire("BAG_UPDATE_DELAYED")
    eq(c.cooldowns.Tailoring.Mooncloth, NOW + 3 * DAY)
    wow.now = NOW + 3 * DAY - HOUR
    wow.tradeskill.recipes[2001].cd = HOUR
    wow.fire("BAG_UPDATE_DELAYED")
    eq(c.cooldowns.Tailoring.Mooncloth, NOW + 3 * DAY, "near its end: kept")
    -- Its last second, read a moment late: still the same countdown (Codex review).
    wow.now = NOW + 3 * DAY + 1
    wow.tradeskill.recipes[2001].cd = 1
    wow.fire("BAG_UPDATE_DELAYED")
    eq(c.cooldowns.Tailoring.Mooncloth, NOW + 3 * DAY, "read across its end: kept")
    -- First seen with little left, but the game calls it a day cooldown: kept.
    wow.now = NOW
    c.cooldowns = nil
    wow.tradeskill.recipes[2001].cd, wow.tradeskill.recipes[2001].day = 30 * 60, true
    wow.fire("BAG_UPDATE_DELAYED")
    eq(c.cooldowns.Tailoring.Mooncloth, NOW + 30 * 60, "a day cooldown")
    -- The recipe's spell says how long it is.
    c.cooldowns = nil
    wow.tradeskill.recipes[2001].day = nil
    wow.baseCooldowns[2001] = 4 * DAY * 1000
    wow.fire("BAG_UPDATE_DELAYED")
    eq(c.cooldowns.Tailoring.Mooncloth, NOW + 30 * 60, "a 4-day spell read near its end")
    -- A spell the game now says is short: what was kept goes, still running or not.
    wow.baseCooldowns[2001] = HOUR * 1000
    c.cooldowns.Tailoring.Mooncloth = NOW + 3 * DAY
    wow.fire("BAG_UPDATE_DELAYED")
    eq(c.cooldowns, nil, "a 1-hour spell, its old long countdown running: dropped")
    c.cooldowns = { Tailoring = {} }
    wow.baseCooldowns[2001] = HOUR * 1000
    c.cooldowns.Tailoring.Mooncloth = NOW - 5
    wow.tradeskill.recipes[2001].cd = nil
    wow.fire("TRADE_SKILL_SHOW")
    eq(c.cooldowns, nil, "a 1-hour spell, not on cooldown: dropped")
end)

test("cooldowns to show: unticked ones leave the column, tooltips, /af cooldowns and reminders", function()
    local ns = wow.load(FILES)
    wow.now = NOW
    wow.login(cooldownSaved())
    SlashCmdList.ALTSFOREVER("")
    local READY = "|cff20ff20"
    eq(cell(rowOf("High"), 20), READY .. "Ready|r")
    -- Right-click a cell: a tick per cooldown that character has.
    local b = cooldownButton(rowOf("High"))
    b.scripts.OnEnter(b)
    assert(tipText():find("Right-click to choose which cooldowns to show", 1, true), tipText())
    b.scripts.OnClick(b, "RightButton")
    eq(wow.menu.items[1].text, "Cooldowns to show")
    local names = {}
    for i = 2, #wow.menu.items do names[#names + 1] = wow.menu.items[i].text end
    eq(table.concat(names, ", "), "Mooncloth, Transmute: Arcanite, Transmute: Iron to Gold")
    local moon = wow.menuItem("Mooncloth")
    eq(moon.isSelected(), true)
    moon.setSelected()
    eq(moon.isSelected(), false)
    eq(AltsForeverDB.cooldownsHidden.Mooncloth, true)
    -- Gone from the cells (the open overview follows), tooltips and /af cooldowns.
    eq(cell(rowOf("High"), 20), "3h 0m")
    eq(cell(rowOf("Low"), 20), READY .. "Ready|r", "Low's transmute still ready")
    b.scripts.OnEnter(b)
    assert(not tipText():find("Mooncloth", 1, true), tipText())
    wow.printed = {}
    SlashCmdList.ALTSFOREVER("cooldowns")
    local chat = table.concat(wow.printed, "\n")
    assert(not chat:find("Mooncloth ready", 1, true), chat)
    assert(chat:find("Not shown: Mooncloth. Choose which show with Cooldowns to show... on the options' Extras page", 1, true), chat)
    -- Not said as come ready.
    local said = ns.CameReady(NOW - 100, NOW)
    for _, e in ipairs(said) do assert(not e[2]:find("Mooncloth", 1, true), e[2]) end
    -- Every one hidden: the column goes, as with none.
    ns.SetCooldownShown("Transmute: Arcanite", false)
    ns.SetCooldownShown("Transmute: Iron to Gold", false)
    eq(ns.AnyCooldowns(), false)
    eq(ns.ColumnShown("cooldowns"), false)
    -- Back from the Options page's Extras: every character's, shown again.
    local page = AltsForeverOptionsPanel
    page:Show()
    page.scripts.OnShow(page)
    local button = page.cooldownsButton
    eq(button:GetParent(), ns.OptionsPage("extras"))
    button.scripts.OnClick(button)
    eq(wow.menu.items[1].text, "Cooldowns to show")
    wow.menuItem("Transmute: Arcanite").setSelected()
    eq(ns.AnyCooldowns(), true)
    eq(ns.CooldownShown("Transmute: Arcanite"), true)
    -- Shown again, it isn't announced as just come ready.
    eq(AltsForeverDB.cooldownsSeen, NOW)
    wow.menuItem("Mooncloth").setSelected()
    wow.menuItem("Transmute: Iron to Gold").setSelected()
    eq(AltsForeverDB.cooldownsHidden, nil, "all shown: nothing kept")
    -- A character with none: the right-click is the character menu.
    SlashCmdList.ALTSFOREVER("")
    SlashCmdList.ALTSFOREVER("")
    b = cooldownButton(rowOf("Aldric"))
    b.scripts.OnClick(b, "RightButton")
    eq(wow.menuItem("Cooldowns to show"), nil)
end)

test("cooldowns to show: nothing seen yet; a damaged list is repaired at load", function()
    local saved = overviewAlts()
    saved.cooldownsHidden = { Mooncloth = "yes", [5] = true, ["Transmute: Arcanite"] = true }
    local ns = wow.load(FILES)
    wow.now = NOW
    wow.login(saved)
    eq(AltsForeverDB.cooldownsHidden.Mooncloth, nil)
    eq(AltsForeverDB.cooldownsHidden[5], nil)
    eq(AltsForeverDB.cooldownsHidden["Transmute: Arcanite"], true)
    eq(ns.HiddenCooldowns(), nil, "nobody has it")
    local page = AltsForeverOptionsPanel
    page:Show()
    page.scripts.OnShow(page)
    page.cooldownsButton.scripts.OnClick(page.cooldownsButton)
    eq(wow.menuItem("None seen yet").enabled, false)
end)

test("cooldowns to show: ticking one again still says the others' reminders, once (Codex review)", function()
    local saved = overviewAlts()
    saved.chars.Low.cooldowns = { Tailoring = { Mooncloth = NOW - 50 }, Alchemy = { ["Transmute: Arcanite"] = NOW - 40 } }
    saved.cooldownsHidden = { ["Transmute: Arcanite"] = true }
    saved.cooldownsSeen = NOW - 100
    local ns = wow.load(FILES)
    wow.now = NOW
    wow.login(saved)
    wow.printed = {}
    -- Ticked again before the login check: Mooncloth, ready while away, is said; Arcanite isn't.
    ns.SetCooldownShown("Transmute: Arcanite", true)
    local said = readyLines()
    assert(said:find("Mooncloth", 1, true) and not said:find("Arcanite", 1, true), said)
    runTimers()
    runTimers()
    local _, n = readyLines():gsub("Ready on", "")
    eq(n, 1, "said exactly once")
end)

test("short recipe cooldowns saved earlier or synced go at login, by the recipe's spell", function()
    local saved = overviewAlts()
    saved.recipeInfo = { Tailoring = { mooncloth = "250;Mooncloth;,14047:2;2001", ["quick stitch"] = "50;Quick Stitch;,2589:1;2005" } }
    saved.chars.Low.cooldowns = { Tailoring = { Mooncloth = NOW + 2 * DAY, ["Quick Stitch"] = NOW - 5, Unknown = NOW - 5 },
        Leatherworking = { ["Salt Shaker"] = NOW - 5 } }
    local ns = wow.load(FILES)
    wow.baseCooldowns[2001] = 4 * DAY * 1000
    wow.baseCooldowns[2005] = HOUR * 1000
    wow.now = NOW
    wow.login(saved)
    local t = AltsForeverDB.chars.Low.cooldowns
    eq(t.Tailoring["Quick Stitch"], nil, "a 1-hour recipe: gone before any window opens")
    eq(t.Tailoring.Mooncloth, NOW + 2 * DAY)
    eq(t.Tailoring.Unknown, NOW - 5, "no recipe on record: kept")
    eq(t.Leatherworking["Salt Shaker"], NOW - 5, "an item cooldown: kept")
    -- The same after a sync brings one in.
    t.Tailoring["Quick Stitch"] = NOW - 5
    ns.PruneShortCooldowns()
    eq(t.Tailoring["Quick Stitch"], nil)
end)

test("a sync bringing in only a short recipe cooldown never shows it in the open overview (Codex review)", function()
    local saved = overviewAlts()
    saved.recipeInfo = { Tailoring = { ["quick stitch"] = "50;Quick Stitch;,2589:1;2005" } }
    local ns = wow.load(FILES)
    wow.baseCooldowns[2005] = HOUR * 1000
    wow.now = NOW
    wow.login(saved)
    runTimers()
    SlashCmdList.ALTSFOREVER("")
    eq(overviewRows()[1].cells[20].shown, false, "nobody has a cooldown: no column")
    wow.printed, wow.sent = {}, {}
    SlashCmdList.ALTSFOREVER("sync Bob Smith")
    syncFrom(ns, "Bob Smith", { k = "hello", v = 1, reply = true, have = { ["Tarn Moon"] = NOW } })
    syncPump()
    syncFrom(ns, "Bob Smith", { k = "char", key = "Tarn Moon",
        c = alt("Tarn Moon", "DRUID", { level = 30, updated = NOW, cooldowns = { Tailoring = { ["Quick Stitch"] = NOW - 5 } } }) })
    eq(ns.db.chars["Tarn Moon"].level, 30, "merged")
    eq(ns.db.chars["Tarn Moon"].cooldowns, nil, "its 1-hour recipe dropped")
    eq(overviewRows()[1].cells[20].shown, false, "and never shown")
end)

-- A character with `n` recipes per profession, their IDs on record; `ready(i)` gives each
-- one's saved ready time (nil = none), `cat(i)` its category (nil: three among them).
local function everyRecipe(profs, n, ready, firstID, cat)
    local saved = overviewAlts()
    local low = saved.chars.Low
    low.recipes, low.cooldowns, low.crafts, saved.recipeInfo = {}, {}, {}, {}
    for _, prof in ipairs(profs) do
        local known, cds, info, made = {}, {}, {}, {}
        for i = 1, n do
            made[7000 + i] = (prof .. " Craft " .. i):lower() -- an item each (its kind: `cleaned`)
            local name = prof .. " Craft " .. i
            known[name:lower()], cds[name] = 1, ready(i)
            info[name:lower()] = "50;" .. name .. ";,2589:1;" .. (firstID or 5000) + i .. ";" .. (cat and cat(i) or 100 + i % 3)
        end
        low.recipes[prof], low.cooldowns[prof], low.crafts[prof], saved.recipeInfo[prof] = known, cds, made, info
    end
    return saved
end

local function cooldownCount(c, prof)
    local n = 0
    for _ in pairs(c.cooldowns and c.cooldowns[prof] or {}) do n = n + 1 end
    return n
end

-- Logs in with `saved` and returns Low, after checking a second cleaning finds nothing to do.
-- `bases`: lengths by spell; `goods`: how many of the items 7001 on are trade goods, the rest
-- being consumables.
local function cleaned(saved, bases, goods)
    local ns = wow.load(FILES)
    wow.skillLineNames = { [171] = "Alchemy", [197] = "Tailoring", [333] = "Enchanting", [165] = "Leatherworking" }
    for i = 1, 60 do wow.itemClass[7000 + i] = i <= (goods or 0) and 7 or 0 end
    for id, ms in pairs(bases or {}) do wow.baseCooldowns[id] = ms end
    wow.now = NOW
    wow.login(saved)
    eq(ns.PruneShortCooldowns(), false, "nothing left to do")
    return AltsForeverDB.chars.Low, ns
end

test("every recipe saved as a cooldown (the global cooldown, before 1.20.0) goes at login; Mooncloth's own stays", function()
    local saved = everyRecipe({ "Tailoring", "Enchanting" }, 40, function(i) return NOW - 9 * DAY + i % 2 end)
    local low = saved.chars.Low
    low.recipes.Tailoring.mooncloth = 1
    low.cooldowns.Tailoring.Mooncloth = NOW + 2 * DAY
    -- Recipes learned since weren't in that reading.
    for i = 1, 15 do low.recipes.Tailoring["learned later " .. i] = 1 end
    local c, ns = cleaned(saved)
    eq(c.cooldowns.Enchanting, nil, "no real cooldown there")
    eq(c.cooldowns.Tailoring.Mooncloth, NOW + 2 * DAY)
    eq(table.concat(ns.CooldownNames(), ", "), "Mooncloth", "the list to choose from")
    eq(ns.CooldownCell(c, NOW), "2d 0h")
    -- One a sync brings in from an older version goes the same way.
    c.cooldowns.Tailoring = everyRecipe({ "Tailoring" }, 40, function() return NOW - DAY end).chars.Low.cooldowns.Tailoring
    eq(ns.PruneShortCooldowns(), true)
    eq(c.cooldowns, nil)
end)

test("saved in the same reading: Mooncloth, a long spell, the Salt Shaker and what can't be judged stay", function()
    local AT = NOW - 9 * DAY
    local saved = everyRecipe({ "Leatherworking" }, 20, function() return AT end)
    local low = saved.chars.Low
    local function add(name, id)
        low.recipes.Leatherworking[name:lower()] = 1
        low.cooldowns.Leatherworking[name] = AT
        saved.recipeInfo.Leatherworking[name:lower()] = "250;" .. name .. ";,14047:2" .. (id and ";" .. id or "")
    end
    add("Mooncloth", 18560)  -- known to be long; the game gives no length
    add("New Cloth", 2001)   -- 4 days by its spell
    add("Old Record", nil)   -- no ID on record
    add("No Category", 2002) -- an ID but no category
    add("Other Day", 2003)   -- came ready by itself: a cooldown we don't know
    saved.recipeInfo.Leatherworking["other day"] = "250;Other Day;,14047:2;2003;101"
    low.cooldowns.Leatherworking["Other Day"] = AT - DAY
    low.cooldowns.Leatherworking["Salt Shaker"] = AT + 1 -- an item, ready in the same second or so
    local c = cleaned(saved, { [2001] = 4 * DAY * 1000 }, 60) -- all trade goods: only Alchemy's matter
    eq(cooldownCount(c, "Leatherworking"), 6, "the 20 plain ones went")
    eq(c.cooldowns.Leatherworking["Other Day"], AT - DAY)
    for _, name in ipairs({ "Mooncloth", "New Cloth", "Old Record", "No Category" }) do
        eq(c.cooldowns.Leatherworking[name], AT, name)
    end
    eq(c.cooldowns.Leatherworking["Salt Shaker"], AT + 1)
end)

test("a real shared cooldown is never taken for the global one, though most recipes have it (Codex review)", function()
    -- 12 transmutes of an alchemist's 20 recipes, ready together, and none we know.
    local function alchemist(at, cat)
        return everyRecipe({ "Alchemy" }, 20, function(i) return i <= 12 and at or nil end, nil, cat)
    end
    local function transmutes(i) return i <= 12 and 900 or 100 + i % 3 end
    local c, ns = cleaned(alchemist(NOW - DAY, transmutes))
    eq(cooldownCount(c, "Alchemy"), 12, "all of one category")
    -- After a sync too.
    c.cooldowns = { Alchemy = alchemist(NOW - 2 * DAY).chars.Low.cooldowns.Alchemy }
    eq(ns.PruneShortCooldowns(), false)
    eq(cooldownCount(c, "Alchemy"), 12)
    -- The rest are of several categories, as the global cooldown's are: those go...
    eq(cooldownCount(cleaned(alchemist(NOW - DAY)), "Alchemy"), 0)
    -- ...but not without a category, a recipe or its ID on record;
    local saved = alchemist(NOW - DAY)
    for lname, v in pairs(saved.recipeInfo.Alchemy) do saved.recipeInfo.Alchemy[lname] = v:match("^(.*);%d+$") end
    eq(cooldownCount(cleaned(saved), "Alchemy"), 12, "no category")
    saved = alchemist(NOW - DAY)
    for lname, v in pairs(saved.recipeInfo.Alchemy) do saved.recipeInfo.Alchemy[lname] = v:gsub(";%d+;(%d+)$", ";;%1") end
    eq(cooldownCount(cleaned(saved), "Alchemy"), 12, "no ID")
    saved = alchemist(NOW - DAY)
    saved.recipeInfo.Alchemy = nil
    eq(cooldownCount(cleaned(saved), "Alchemy"), 12, "no recipe")
    -- not while still counting down;
    eq(cooldownCount(cleaned(alchemist(NOW + DAY)), "Alchemy"), 12, "still counting down")
    -- not Classic's transmutes, nor those with a long spell;
    saved = everyRecipe({ "Alchemy" }, 12, function(i) return i <= 8 and NOW - DAY or nil end, 17558)
    eq(cooldownCount(cleaned(saved), "Alchemy"), 8, "17559 to 17566")
    local bases = {}
    for i = 1, 12 do bases[5000 + i] = DAY * 1000 end
    eq(cooldownCount(cleaned(alchemist(NOW - DAY), bases), "Alchemy"), 12, "a day by their spells")
    -- not from a list read only in part, which says nothing about how many recipes there are;
    saved = alchemist(NOW - DAY)
    saved.chars.Low.recipesAt = { Alchemy = 0 }
    eq(cooldownCount(cleaned(saved), "Alchemy"), 12, "read in part")
    -- and not from a handful, or half of them.
    eq(cooldownCount(cleaned(everyRecipe({ "Alchemy" }, 4, function() return NOW - DAY end)), "Alchemy"), 4)
    eq(cooldownCount(cleaned(everyRecipe({ "Alchemy" }, 20, function(i) return i <= 10 and NOW - DAY or nil end)), "Alchemy"), 10)
    eq(cooldownCount(cleaned(everyRecipe({ "Alchemy" }, 5, function(i) return NOW - (i <= 3 and 1 or i) * DAY end)), "Alchemy"), 5,
        "five, but only three ready together")
    eq(cooldownCount(cleaned(everyRecipe({ "Alchemy" }, 5, function(i) return NOW + (i <= 3 and -1 or 1) end)), "Alchemy"), 5,
        "two of the five have a second to go")
    eq(cooldownCount(cleaned(everyRecipe({ "Alchemy" }, 5, function(i) return NOW - DAY + i * 3 end)), "Alchemy"), 5,
        "one after another, not at once")
    eq(cooldownCount(cleaned(everyRecipe({ "Alchemy" }, 5, function(i) return NOW - DAY + (i <= 3 and 0 or 30) end)), "Alchemy"), 5,
        "three at once, two half a minute later")
end)

test("an alchemist's transmutes stay whatever comes ready with them; the potions go (Codex review)", function()
    -- 12 transmutes we don't know, of one category, and 8 potions.
    local function alchemist(potion)
        return everyRecipe({ "Alchemy" }, 20, function(i) return i <= 12 and NOW - DAY or potion(i) end, nil,
            function(i) return i <= 12 and 900 or 100 + i % 3 end)
    end
    local c = cleaned(alchemist(function(i) return i == 13 and NOW - DAY - 30 or nil end), nil, 12)
    eq(cooldownCount(c, "Alchemy"), 13, "one potion half a minute before them")
    c = cleaned(alchemist(function(i) return i == 13 and NOW - DAY or nil end), nil, 12)
    eq(cooldownCount(c, "Alchemy"), 13, "in the same second")
    -- The bug itself: everything in one reading, the transmutes included.
    local saved = alchemist(function() return NOW - DAY end)
    c = cleaned(saved, nil, 12)
    eq(cooldownCount(c, "Alchemy"), 12, "the potions went")
    for i = 1, 12 do eq(c.cooldowns.Alchemy["Alchemy Craft " .. i], NOW - DAY) end
    -- What they make isn't on record: nothing is judged.
    saved = alchemist(function() return NOW - DAY end)
    saved.chars.Low.crafts = nil
    eq(cooldownCount(cleaned(saved, nil, 12), "Alchemy"), 20)
    -- A profession we can't name (a synced character's, in another language) is judged as Alchemy.
    saved = everyRecipe({ "Alquimia" }, 20, function() return NOW - DAY end)
    eq(cooldownCount(cleaned(saved, nil, 12), "Alquimia"), 12)
end)

test("the recipes of the global cooldown are told from an alchemist's transmutes", function()
    -- 12 recipes, all in the reading, 8 of them transmutes: the other 4 are too few to judge;
    -- with 14 the other 6 go, though they're less than half of the list.
    local function all(n) return everyRecipe({ "Alchemy" }, n, function() return NOW - DAY end, 17558) end
    eq(cooldownCount(cleaned(all(12)), "Alchemy"), 12)
    eq(cooldownCount(cleaned(all(14)), "Alchemy"), 8)
end)

test("the global cooldown is never kept, whatever the game calls it, nor makes Mooncloth ready again", function()
    local ns, c = cooldownStart()
    local recipes = { [2001] = { name = "Mooncloth", learned = true } }
    for i = 1, 20 do recipes[3000 + i] = { name = "Craft " .. i, learned = true } end
    wow.tradeskill.prof, wow.tradeskill.recipes = "Tailoring", recipes
    local function all(left, day)
        for _, r in pairs(recipes) do r.cd, r.day = left, day end
    end
    all(1.5)
    wow.fire("TRADE_SKILL_SHOW")
    eq(c.cooldowns, nil, "the global cooldown")
    all(1.5, true)
    wow.fire("BAG_UPDATE_DELAYED")
    eq(c.cooldowns, nil, "called a day cooldown")
    recipes[2001].cd = 4 * DAY
    wow.fire("BAG_UPDATE_DELAYED")
    eq(c.cooldowns.Tailoring.Mooncloth, NOW + 4 * DAY)
    eq(#ns.CooldownNames(), 1, "Mooncloth alone")
    wow.now = NOW + 9 * DAY
    all(1.5, true)
    wow.fire("BAG_UPDATE_DELAYED")
    eq(c.cooldowns.Tailoring.Mooncloth, NOW + 4 * DAY, "ready since then, not now")
end)

test("a cooldown every recipe read shares is kept: five transmutes, the list whole or read in part (Codex review)", function()
    for _, part in ipairs({ false, true }) do
        for _, first in ipairs({ 17559, 4001 }) do -- Classic's, and ones we don't know
            local ns, c = cooldownStart()
            local recipes = {}
            for i = 0, 4 do recipes[first + i] = { name = "Transmute " .. i, learned = true, cd = 2 * DAY, cat = 900 } end
            if part then recipes[4100] = { name = wow.SECRET, learned = true } end
            wow.tradeskill.prof, wow.tradeskill.recipes = "Alchemy", recipes
            wow.fire("TRADE_SKILL_SHOW")
            eq(c.recipesAt.Alchemy == 0, part, "read in part")
            eq(cooldownCount(c, "Alchemy"), 5, tostring(part) .. " " .. first)
            -- Once they're ready, the cleaning at login or after a sync leaves them.
            wow.now = NOW + 2 * DAY + 1
            eq(ns.PruneShortCooldowns(), false)
            eq(cooldownCount(c, "Alchemy"), 5, "ready: " .. tostring(part) .. " " .. first)
        end
    end
end)

test("Mooncloth and the transmutes are long unless the game gives a length (Codex review)", function()
    local ns, c = cooldownStart()
    wow.tradeskill.prof = "Tailoring"
    wow.tradeskill.recipes = { [18560] = { name = "Mooncloth", learned = true, cd = 30 * 60 } }
    wow.fire("TRADE_SKILL_SHOW")
    eq(c.cooldowns.Tailoring.Mooncloth, NOW + 30 * 60, "first seen near its end, no length from the game")
    -- The game says an hour: Forever's own word, left out as any short one is, live and saved.
    wow.baseCooldowns[18560] = HOUR * 1000
    wow.fire("BAG_UPDATE_DELAYED")
    eq(c.cooldowns, nil, "read again")
    c.cooldowns = { Tailoring = { Mooncloth = NOW - 5 } }
    ns.PruneShortCooldowns()
    eq(c.cooldowns, nil, "saved")
    wow.baseCooldowns[18560] = 4 * DAY * 1000
    c.cooldowns = { Tailoring = { Mooncloth = NOW - 5 } }
    ns.PruneShortCooldowns()
    eq(c.cooldowns.Tailoring.Mooncloth, NOW - 5)
end)

test("cooldowns to show: a long list scrolls instead of running off the screen", function()
    local saved = everyRecipe({ "Alchemy" }, 30, function(i) return NOW + i * HOUR * 3 end)
    local ns = wow.load(FILES)
    wow.now = NOW
    wow.login(saved)
    SlashCmdList.ALTSFOREVER("")
    local b = cooldownButton(rowOf("Low"))
    b.scripts.OnClick(b, "RightButton")
    eq(#wow.menu.items, 31, "the title and every one")
    assert(type(wow.menu.scroll) == "number" and wow.menu.scroll <= 500, "scrolls")
end)
