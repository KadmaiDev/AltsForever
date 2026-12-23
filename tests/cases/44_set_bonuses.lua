-- Tests: item set bonuses in the upgrade score. Loaded by tests/run.lua.
--
-- The set used here, "Stronghold Battlegear", has five plate pieces and four bonuses:
-- 2 pieces +100 Armor, 3 pieces Defense +5, 4 pieces a heal on block (nothing we can put a
-- number on), 5 pieces +20 Stamina. To a tank: 5, 7.5, unknown and 30 points.
SB_PIECES = { "Stronghold Helm", "Stronghold Pauldrons", "Stronghold Chest", "Stronghold Legplates", "Stronghold Gauntlets" }
SB_BONUSES = { { 2, "+100 Armor." }, { 3, "Increased Defense +5." },
    { 4, "Chance on block to heal for 14 to 22." }, { 5, "+20 Stamina." } }

-- A piece's tooltip lines as the game writes them for someone wearing `worn` pieces: the
-- bonuses they have lose their piece count ("Set: +100 Armor."), the rest keep it.
function sbTip(name, worn, setName, pieces, bonuses)
    pieces, bonuses = pieces or SB_PIECES, bonuses or SB_BONUSES
    local lines = { name, "Binds when equipped", "Plate", (setName or "Stronghold Battlegear") .. " (" .. worn .. "/" .. #pieces .. ")" }
    for _, piece in ipairs(pieces) do lines[#lines + 1] = "  " .. piece end
    lines[#lines + 1] = " "
    for _, b in ipairs(bonuses) do
        lines[#lines + 1] = b[1] <= worn and "Set: " .. b[2] or "(" .. b[1] .. ") Set: " .. b[2]
    end
    lines[#lines + 1] = "Sell Price: 1 2 3"
    return lines
end

-- The set's pieces (10 Stamina each, 9 on the gauntlets) and three other pairs of gloves,
-- as someone wearing `worn` pieces of the set sees them. Returns their links by name.
function sbItems(worn, register)
    register = register or wow.item
    local function piece(id, name, loc, sta)
        return register(id, name, { sub = 4, loc = loc, level = 40, set = 901,
            stats = { ITEM_MOD_STAMINA_SHORT = sta }, tip = sbTip(name, worn) })
    end
    return {
        helm = piece(7001, "Stronghold Helm", "INVTYPE_HEAD", 10),
        shoulders = piece(7005, "Stronghold Pauldrons", "INVTYPE_SHOULDER", 10),
        chest = piece(7002, "Stronghold Chest", "INVTYPE_CHEST", 10),
        legs = piece(7003, "Stronghold Legplates", "INVTYPE_LEGS", 10),
        gauntlets = piece(7004, "Stronghold Gauntlets", "INVTYPE_HAND", 9),
        -- 18 points to a tank against the gauntlets' 13.5: better, by less than Defense +5.
        warder = register(7010, "Warder's Gauntlet", { sub = 4, loc = "INVTYPE_HAND", level = 35,
            stats = { ITEM_MOD_STAMINA_SHORT = 10, ITEM_MOD_DEFENSE_SKILL_RATING_SHORT = 2 } }),
        -- 30 points: better by more than any one bonus here.
        heavy = register(7011, "Heavy Gauntlets", { sub = 4, loc = "INVTYPE_HAND", level = 35,
            stats = { ITEM_MOD_STAMINA_SHORT = 20 } }),
        -- The same 13.5 as the set's gauntlets.
        plain = register(7012, "Plain Gauntlets", { sub = 4, loc = "INVTYPE_HAND", level = 35,
            stats = { ITEM_MOD_STAMINA_SHORT = 9 } }),
    }
end

-- Logs in as Aldric (a level 24 mage, who wears none of this) with Vesp Ash, a level 45
-- warrior tank wearing these slots.
function sbStart(gear, saved)
    local ns = wow.load(FILES)
    local items = sbItems(0)
    local worn = {}
    for slot, name in pairs(gear) do worn[slot] = items[name] end
    saved = saved or {}
    saved.v = 2
    saved.chars = { ["Vesp Ash"] = alt("Vesp Ash", "WARRIOR", { level = 45, role = "tank", gear = worn }) }
    wow.login(saved)
    return ns, items
end

test("set bonus: an item that would break a bonus worth more than it gains isn't an upgrade, and says why", function()
    local ns, items = sbStart({ [5] = "chest", [7] = "legs", [10] = "gauntlets" })
    -- 18 against 13.5 is a gain of 4.5; three pieces down to two loses Defense +5, 7.5.
    eq(upHover(7010, items.warder), "[WARRIOR]Vesp Ash = Hands · set bonus worth more")
    -- 30 against 13.5 is 16.5, less the 7.5: 9 of the 43.5 she wears.
    eq(upHover(7011, items.heavy), "[WARRIOR]Vesp Ash = Hands · ^^^ · loses set bonus")
    local right
    for _, line in ipairs(wow.hover(GameTooltip, 7011, nil, items.heavy)) do
        if tostring(line[2]):find("loses set bonus", 1, true) then right = line[2] end
    end
    assert(right and right:find("|cffff8000 · loses set bonus|r", 1, true), "the warning is orange: " .. tostring(right))
end)

test("set bonus: the gain is smaller by what the lost bonus was worth", function()
    local ns, items = sbStart({ [5] = "chest", [7] = "legs", [10] = "gauntlets", [1] = "helm" })
    -- Four pieces down to three loses only the heal on block, which has no number: the
    -- whole 16.5 of 58.5 counts, and the row still says a bonus goes.
    eq(upHover(7011, items.heavy), "[WARRIOR]Vesp Ash = Hands · ^^^ · loses set bonus")
    eq(upHover(7010, items.warder), "[WARRIOR]Vesp Ash = Hands · ^^ · loses set bonus", "4.5 of 58.5 is 7.7%")
    local five = sbStart({ [5] = "chest", [7] = "legs", [10] = "gauntlets", [1] = "helm", [3] = "shoulders" })
    -- Five down to four loses +20 Stamina, 30 points: 16.5 gained, 30 lost.
    eq(upHover(7011, items.heavy), "[WARRIOR]Vesp Ash = Hands · set bonus worth more")
end)

test("set bonus: a piece that completes a bonus counts it, and says so", function()
    local ns, items = sbStart({ [5] = "chest", [7] = "legs", [10] = "plain" })
    -- The same 13.5 as the gloves she wears, but a third piece: Defense +5, 7.5 of 43.5.
    eq(upHover(7004, items.gauntlets, sbTip("Stronghold Gauntlets", 0)), "[WARRIOR]Vesp Ash = Hands · ^^^ · adds set bonus")
    -- With one piece worn a second brings +100 Armor: 5 points of 28.5.
    sbStart({ [5] = "chest", [10] = "plain" })
    eq(upHover(7004, items.gauntlets, sbTip("Stronghold Gauntlets", 0)), "[WARRIOR]Vesp Ash = Hands · ^^^ · adds set bonus")
    -- Swapping one piece of the set for another piece of it changes nothing.
    sbStart({ [5] = "chest", [7] = "legs", [10] = "gauntlets" })
    eq(upHover(7004, items.gauntlets, sbTip("Stronghold Gauntlets", 0)), "", "already worn")
end)

test("set bonus: a bonus that does nothing for the role isn't mentioned", function()
    local ns = wow.load(FILES)
    local pieces = { "Scout's Cap", "Scout's Tunic" }
    local bonuses = { { 2, "Increased Defense +5." } }
    local function piece(id, name, loc)
        return wow.item(id, name, { sub = 2, loc = loc, level = 20, stats = { ITEM_MOD_AGILITY_SHORT = 5 },
            tip = sbTip(name, 0, "Scout's Garb", pieces, bonuses) })
    end
    local cap, tunic = piece(7101, "Scout's Cap", "INVTYPE_HEAD"), piece(7102, "Scout's Tunic", "INVTYPE_CHEST")
    local hood = wow.item(7103, "Swift Hood", { sub = 2, loc = "INVTYPE_HEAD", level = 20, stats = { ITEM_MOD_AGILITY_SHORT = 8 } })
    wow.login({ v = 2, chars = { ["Tarn Moon"] = alt("Tarn Moon", "HUNTER", { level = 25, gear = { [1] = cap, [5] = tunic } }) } })
    -- A hunter has no use for Defense: 3 Agility more, 7.2 of 24, and nothing about the set.
    eq(upHover(7103, hood), "[HUNTER]Tarn Moon = Head · ^^^")
end)

-- Logs in as Aldric, here a level 45 warrior tank wearing the chest, legs and gauntlets:
-- his own tooltips show the two bonuses he has without their piece counts.
function sbOwn(worn, gear, saved)
    local ns = wow.load(FILES)
    local items = sbItems(worn)
    wow.player.class = "WARRIOR"
    wow.stats.level = 45
    local links = {}
    for slot, name in pairs(gear) do
        links[slot] = items[name]
        wow.gearLinks[slot], wow.inventory[slot] = items[name], tonumber(items[name]:match("item:(%d+)"))
    end
    saved = saved or {}
    saved.v = 2
    saved.chars = { ["Aldric"] = alt("Aldric", "WARRIOR", { level = 45, role = "tank", gear = links }) }
    wow.login(saved)
    return ns, items
end

test("set bonus: on the character wearing the set, the piece counts the tooltip hides are worked out", function()
    -- Three pieces and two bonuses held: they can only be the 2 and 3 piece ones.
    local ns, items = sbOwn(3, { [5] = "chest", [7] = "legs", [10] = "gauntlets" })
    eq(upHover(7010, items.warder), "[WARRIOR]Aldric = Hands · set bonus worth more")
    eq(upHover(7011, items.heavy), "[WARRIOR]Aldric = Hands · ^^^ · loses set bonus")
end)

test("set bonus: piece counts that can't be told are left alone, until they've been seen", function()
    -- Four pieces of a set whose bonuses come at 2 and 4: wearing all four, the tooltip
    -- says only that both are held. The second could be the 3 or the 4 piece one.
    local pieces = { "Guard's Helm", "Guard's Chest", "Guard's Legs", "Guard's Gloves" }
    local bonuses = { { 2, "+100 Armor." }, { 4, "+20 Stamina." } }
    local function start(worn, saved)
        local ns = wow.load(FILES)
        local function piece(id, name, loc)
            return wow.item(id, name, { sub = 4, loc = loc, level = 40, stats = { ITEM_MOD_STAMINA_SHORT = 10 },
                tip = sbTip(name, worn, "Guard's Plate", pieces, bonuses) })
        end
        local gear = { [1] = piece(7201, "Guard's Helm", "INVTYPE_HEAD"), [5] = piece(7202, "Guard's Chest", "INVTYPE_CHEST"),
            [7] = piece(7203, "Guard's Legs", "INVTYPE_LEGS"), [10] = piece(7204, "Guard's Gloves", "INVTYPE_HAND") }
        local heavy = wow.item(7011, "Heavy Gauntlets", { sub = 4, loc = "INVTYPE_HAND", level = 35,
            stats = { ITEM_MOD_STAMINA_SHORT = 20 } })
        wow.player.class = "WARRIOR"
        wow.stats.level = 45
        for slot, link in pairs(gear) do
            wow.gearLinks[slot], wow.inventory[slot] = link, tonumber(link:match("item:(%d+)"))
        end
        saved = saved or {}
        saved.v = 2
        saved.chars = { ["Aldric"] = alt("Aldric", "WARRIOR", { level = 45, role = "tank", gear = gear }) }
        wow.login(saved)
        return ns, heavy
    end
    local ns, heavy = start(4)
    -- 30 against 15 is 15 of the 60 he wears: shown as plain gain, nothing claimed.
    eq(upHover(7011, heavy), "[WARRIOR]Aldric = Hands · ^^^")
    eq(AltsForeverDB.setSteps, nil, "nothing learnt, nothing saved")
    -- Seen once as a character wearing none of it sees it (every bonus with its piece
    -- count), the counts are kept in the saved data...
    ns, heavy = start(0)
    upHover(7011, heavy)
    eq(AltsForeverDB.setSteps["Guard's Plate"], "2,4")
    -- ...and used the next time the tooltip hides them: +20 Stamina (30) goes, 15 gained.
    ns, heavy = start(4, { setSteps = { ["Guard's Plate"] = "2,4" } })
    eq(upHover(7011, heavy), "[WARRIOR]Aldric = Hands · set bonus worth more")
end)

test("set bonus: Krol'dok Battlegear as the game writes it for someone wearing four of its five", function()
    -- The owner's screenshot, 2026-11-29: three bonuses held (no piece counts), the fifth
    -- grey, and the last two are procs: "increase your Stamina by 1" is not +1 Stamina.
    local ns = wow.load(FILES)
    local pieces = { "Krol'dok Warplate Helmet", "Krol'dok Warplate Pauldrons", "Krol'dok Warplate Chest",
        "Krol'dok Warplate Legplates", "Krol'dok Warplate Gauntlets" }
    local bonuses = { { 2, "+100 Armor." }, { 3, "Increased Defense +5." },
        { 4, "Chance on block to heal for 14 to 22. Healing is doubled in Strongholds and Cities." },
        { 5, "Taking damage has a high chance to increase your Stamina by 1 for 30 sec, stacking up to 20 times." } }
    local function piece(id, name, loc)
        return wow.item(id, name, { sub = 4, loc = loc, level = 41, stats = { ITEM_MOD_STAMINA_SHORT = 14 },
            tip = sbTip(name, 4, "Krol'dok Battlegear", pieces, bonuses) })
    end
    local helmet = piece(7201, pieces[1], "INVTYPE_HEAD")
    local worn = { [3] = piece(7202, pieces[2], "INVTYPE_SHOULDER"), [5] = piece(7203, pieces[3], "INVTYPE_CHEST"),
        [7] = piece(7204, pieces[4], "INVTYPE_LEGS"), [10] = piece(7205, pieces[5], "INVTYPE_HAND") }
    local justicar = wow.item(7206, "Justicar's Pauldrons", { sub = 4, loc = "INVTYPE_SHOULDER", level = 42,
        stats = { ITEM_MOD_STAMINA_SHORT = 24 } })
    wow.player.class = "WARRIOR"
    wow.stats.level = 45
    for slot, link in pairs(worn) do
        wow.gearLinks[slot], wow.inventory[slot] = link, tonumber(link:match("item:(%d+)"))
    end
    wow.login({ v = 2, chars = { ["Aldric"] = alt("Aldric", "WARRIOR", { level = 45, role = "tank", gear = worn }) } })
    -- 24 Stamina against 14 is 15 points of the 84 worn; four pieces down to three loses the
    -- heal on block, which has no number: the gain stands and the row says a bonus goes.
    eq(upHover(7206, justicar), "[WARRIOR]Aldric = Shoulder · ^^^ · loses set bonus")
    -- The fifth piece brings the Stamina proc: 21 points for the helmet itself, and the note.
    eq(upHover(7201, helmet, sbTip(pieces[1], 4, "Krol'dok Battlegear", pieces, bonuses)),
        "[WARRIOR]Aldric = Head · ^^^ · empty slot · adds set bonus")
    eq(AltsForeverDB.setSteps["Krol'dok Battlegear"], "0,0,0,5", "only the grey bonus showed its piece count")
end)

test("set bonus: a worn item's tooltip is read once, and not at all once the game is known to say which items are in a set", function()
    local ns, items = sbStart({ [5] = "chest", [7] = "legs", [10] = "gauntlets" })
    upHover(7010, items.warder)
    local reads = wow.tipReads
    assert(reads >= 1, "the worn gauntlets were looked at")
    upHover(7011, items.heavy)
    eq(wow.tipReads, reads, "the same worn item isn't read again")
    -- Hovering a piece shows the game gives set IDs; a worn item without one is then skipped.
    ns, items = sbStart({ [5] = "chest", [10] = "plain" })
    upHover(7004, items.gauntlets, sbTip("Stronghold Gauntlets", 0))
    local cap = wow.item(7013, "Plain Cap", { sub = 4, loc = "INVTYPE_HEAD", level = 35, stats = { ITEM_MOD_STAMINA_SHORT = 5 } })
    local helm = wow.item(7014, "Heavy Helm", { sub = 4, loc = "INVTYPE_HEAD", level = 35, stats = { ITEM_MOD_STAMINA_SHORT = 20 } })
    AltsForeverDB.chars["Vesp Ash"].gear[1] = cap
    reads = wow.tipReads
    eq(upHover(7014, helm), "[WARRIOR]Vesp Ash = Head · ^^^")
    eq(wow.tipReads, reads, "the Plain Cap is in no set: no tooltip built for it")
end)

test("set bonus: saved piece counts of the wrong shape are dropped at load", function()
    local ns = wow.load(FILES)
    wow.login({ v = 2, chars = {}, setSteps = { ["Guard's Plate"] = "2,4", [7] = "2", ["Bad"] = { 2 } } })
    eq(AltsForeverDB.setSteps["Guard's Plate"], "2,4")
    eq(AltsForeverDB.setSteps[7], nil)
    eq(AltsForeverDB.setSteps["Bad"], nil)
    ns = wow.load(FILES)
    wow.login({ v = 2, chars = {}, setSteps = "2,4" })
    eq(AltsForeverDB.setSteps, nil)
end)

test("set bonus: craftable upgrades leave out what a set bonus outweighs, and carry the note for the rest", function()
    local ns, items = sbStart({ [5] = "chest", [7] = "legs", [10] = "gauntlets" })
    local c = AltsForeverDB.chars["Vesp Ash"]
    c.crafts = { Blacksmithing = { [7010] = "warder's gauntlet", [7011] = "heavy gauntlets" } }
    local list = ns.CraftableUpgrades(10, nil, c, "Vesp Ash")
    local got = {}
    for _, e in ipairs(list) do got[#got + 1] = e.id .. " " .. tostring(e.set) end
    -- Warder's Gauntlet gains less than the Defense +5 it would cost: not offered.
    eq(table.concat(got, ", "), "7011 lose")
end)

test("set bonus: a client that writes the set lines in another order is read the same", function()
    -- "(3/5) Stronghold Battlegear" and "Set: Increased Defense +5. (3)".
    wow.strings = { ITEM_SET_NAME = "(%2$d/%3$d) %1$s", ITEM_SET_BONUS_GRAY = "Set: %2$s (%1$d)" }
    local function Reorder(id, name, opts)
        if opts.tip then
            for i, line in ipairs(opts.tip) do
                local setName, worn, total = line:match("^(.-) %((%d+)/(%d+)%)$")
                local at, words = line:match("^%((%d+)%) Set: (.+)$")
                if setName then
                    opts.tip[i] = "(" .. worn .. "/" .. total .. ") " .. setName
                elseif at then
                    opts.tip[i] = "Set: " .. words .. " (" .. at .. ")"
                end
            end
        end
        return wow.item(id, name, opts)
    end
    local ns = wow.load(FILES)
    local items = sbItems(0, Reorder)
    wow.login({ v = 2, chars = { ["Vesp Ash"] = alt("Vesp Ash", "WARRIOR", { level = 45, role = "tank",
        gear = { [5] = items.chest, [7] = items.legs, [10] = items.gauntlets } }) } })
    eq(upHover(7010, items.warder), "[WARRIOR]Vesp Ash = Hands · set bonus worth more")
    wow.strings = nil
end)

test("set bonus: in one session, a piece count shown once the player wears fewer, and a cached craftable list, follow", function()
    -- Guard's Plate: four pieces, bonuses at 2 and 4. Wearing all four the tooltips hide both
    -- counts; with three, the 4 piece one shows its count.
    local pieces = { "Guard's Helm", "Guard's Chest", "Guard's Legs", "Guard's Gloves" }
    local bonuses = { { 2, "+100 Armor." }, { 4, "+20 Stamina." } }
    local ns = wow.load(FILES)
    local ids = { [1] = 7201, [5] = 7202, [7] = 7203, [10] = 7204 }
    local names = { [1] = "Guard's Helm", [5] = "Guard's Chest", [7] = "Guard's Legs", [10] = "Guard's Gloves" }
    local locs = { [1] = "INVTYPE_HEAD", [5] = "INVTYPE_CHEST", [7] = "INVTYPE_LEGS", [10] = "INVTYPE_HAND" }
    local gear = {}
    for slot, id in pairs(ids) do
        gear[slot] = wow.item(id, names[slot], { sub = 4, loc = locs[slot], level = 40,
            stats = { ITEM_MOD_STAMINA_SHORT = 10 }, tip = sbTip(names[slot], 4, "Guard's Plate", pieces, bonuses) })
    end
    local heavy = wow.item(7011, "Heavy Gauntlets", { sub = 4, loc = "INVTYPE_HAND", level = 35,
        stats = { ITEM_MOD_STAMINA_SHORT = 20 } })
    local function Wear(worn, slots)
        for slot, id in pairs(ids) do
            wow.itemTips[id] = sbTip(names[slot], worn, "Guard's Plate", pieces, bonuses)
            local on = slots[slot]
            wow.gearLinks[slot], wow.inventory[slot] = on and gear[slot] or nil, on and id or nil
        end
    end
    wow.player.class = "WARRIOR"
    wow.stats.level = 45
    Wear(4, { [1] = true, [5] = true, [7] = true, [10] = true })
    local worn = {}
    for slot, link in pairs(gear) do worn[slot] = link end -- the scan changes the saved table
    wow.login({ v = 2, chars = { ["Aldric"] = alt("Aldric", "WARRIOR", { level = 45, role = "tank", gear = worn,
        crafts = { Blacksmithing = { [7011] = "heavy gauntlets" } } }) } })
    -- All four worn: the 4 piece count is hidden, so nothing is claimed; the gloves' anvil
    -- on the character window offers the Heavy Gauntlets.
    eq(upHover(7011, heavy), "[WARRIOR]Aldric = Hands · ^^^")
    ns.ShowCharacter("Aldric")
    local gloves = ns.CharacterPage("character").slots[10].craft
    eq(gloves:IsShown(), true, "offered while the bonus can't be told")
    -- The helm comes off: the worn pieces' tooltips now show "(4) Set: +20 Stamina.".
    Wear(3, { [5] = true, [7] = true, [10] = true })
    wow.fire("PLAYER_EQUIPMENT_CHANGED", 1, true)
    runTimers()
    -- Back on: hidden again, but the count was learnt from the gear change, the same session.
    Wear(4, { [1] = true, [5] = true, [7] = true, [10] = true })
    wow.fire("PLAYER_EQUIPMENT_CHANGED", 1, false)
    runTimers()
    eq(AltsForeverDB.setSteps["Guard's Plate"], "0,4")
    eq(upHover(7011, heavy), "[WARRIOR]Aldric = Hands · set bonus worth more")
    eq(gloves:IsShown(), false, "the open window's list follows: no longer offered")
end)

test("set bonus: a piece count learnt from a hovered item refreshes a cached craftable list", function()
    local pieces = { "Guard's Helm", "Guard's Chest", "Guard's Legs", "Guard's Gloves" }
    local bonuses = { { 2, "+100 Armor." }, { 4, "+20 Stamina." } }
    local ns = wow.load(FILES)
    local gear = {}
    local list = { { 1, 7201, "Guard's Helm", "INVTYPE_HEAD" }, { 5, 7202, "Guard's Chest", "INVTYPE_CHEST" },
        { 7, 7203, "Guard's Legs", "INVTYPE_LEGS" }, { 10, 7204, "Guard's Gloves", "INVTYPE_HAND" } }
    for _, p in ipairs(list) do
        gear[p[1]] = wow.item(p[2], p[3], { sub = 4, loc = p[4], level = 40, stats = { ITEM_MOD_STAMINA_SHORT = 10 },
            tip = sbTip(p[3], 4, "Guard's Plate", pieces, bonuses) })
        wow.gearLinks[p[1]], wow.inventory[p[1]] = gear[p[1]], p[2]
    end
    -- Another character's spare helm, as the player sees it: the same set, both counts shown
    -- (its tooltip as the game wrote it for someone wearing none).
    local spare = wow.item(7299, "Guard's Spare Helm", { sub = 4, loc = "INVTYPE_HEAD", level = 40,
        stats = { ITEM_MOD_STAMINA_SHORT = 1 }, tip = sbTip("Guard's Spare Helm", 0, "Guard's Plate", pieces, bonuses) })
    wow.item(7011, "Heavy Gauntlets", { sub = 4, loc = "INVTYPE_HAND", level = 35, stats = { ITEM_MOD_STAMINA_SHORT = 20 } })
    wow.player.class = "WARRIOR"
    wow.stats.level = 45
    wow.login({ v = 2, chars = { ["Aldric"] = alt("Aldric", "WARRIOR", { level = 45, role = "tank", gear = gear,
        crafts = { Blacksmithing = { [7011] = "heavy gauntlets" } } }) } })
    ns.ShowCharacter("Aldric")
    local gloves = ns.CharacterPage("character").slots[10].craft
    eq(gloves:IsShown(), true)
    wow.hover(GameTooltip, 7299, sbTip("Guard's Spare Helm", 0, "Guard's Plate", pieces, bonuses), spare)
    runTimers()
    eq(gloves:IsShown(), false, "the list worked out again with the count now known")
end)

test("set bonus: an item worse on its stats that brings a bonus says so, without arrows, and isn't on the anvils", function()
    -- Chest, legs and helm of the set worn, Warder's Gauntlet on the hands: the set's own
    -- gauntlets (13.5 against 18) bring back the 4 piece heal on block, which has no number.
    local ns, items = sbStart({ [1] = "helm", [5] = "chest", [7] = "legs", [10] = "warder" })
    eq(upHover(7004, items.gauntlets, sbTip("Stronghold Gauntlets", 3)), "[WARRIOR]Vesp Ash = Hands · adds set bonus")
    local c = AltsForeverDB.chars["Vesp Ash"]
    c.crafts = { Blacksmithing = { [7004] = "stronghold gauntlets" } }
    eq(#ns.CraftableUpgrades(10, nil, c, "Vesp Ash"), 0, "not an upgrade: not offered")
    -- Worse and bringing nothing: still no row.
    eq(upHover(7012, items.plain), "")
end)

-- Peer review, 2026-12-22: with nothing worn scoring, a set bonus lost still showed as NEW.
test("set bonus: with gear that scores nothing, only a real gain is an upgrade", function()
    local ns, items = sbStart({ [5] = "chest", [7] = "legs", [10] = "gauntlets" })
    ns.SetWeight("tank", "sta", 0)
    -- +2 Defense (3 points) for the loss of Defense +5 (7.5).
    eq(upHover(7010, items.warder), "[WARRIOR]Vesp Ash = Hands · set bonus worth more")
    -- No points either way.
    eq(upHover(7012, items.plain):find("^^^", 1, true), nil)
end)
