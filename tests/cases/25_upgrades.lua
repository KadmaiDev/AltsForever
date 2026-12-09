-- Tests: upgrades in item tooltips, talent specs and Legacy's Well Rested. Loaded by
-- tests/run.lua.

-- Items used below (wow.item registers them and returns their links).
function upItems()
    return {
        gloves = upItem(5001, "Supple Gloves", { sub = 2, loc = "INVTYPE_HAND", level = 20,
            stats = { ITEM_MOD_AGILITY_SHORT = 6, ITEM_MOD_STAMINA_SHORT = 3 } }),
        oldGloves = upItem(5002, "Worn Gloves", { sub = 2, loc = "INVTYPE_HAND", bind = 1,
            stats = { ITEM_MOD_AGILITY_SHORT = 2 } }),
        mailGloves = upItem(5003, "Ringed Gloves", { sub = 3, loc = "INVTYPE_HAND", bind = 1,
            stats = { ITEM_MOD_STRENGTH_SHORT = 4 } }),
    }
end

-- The upgrade rows of a tooltip as "left = right", colour codes removed, and the header.
function upRows(lines)
    local out, header, inBlock = {}, nil, false
    for _, line in ipairs(lines) do
        local left = line[1]
        if left == "Upgrade for" or left == "Makes an upgrade for" then
            header, inBlock = left, true
        elseif inBlock then
            if left == " " then break end
            out[#out + 1] = left .. " = " .. tostring(line[2]):gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", "")
                :gsub("|T[^|]-up(%d)%.tga[^|]-|t", function(n) return ("^"):rep(tonumber(n)) end)
        end
    end
    return table.concat(out, "\n"), header
end

-- Items registered with upItem, kept so upStart can register them again: loading the
-- addon starts the fake client afresh.
UP_ITEMS = {}

function upItem(id, name, opts)
    UP_ITEMS[id] = { name, opts }
    return wow.item(id, name, opts)
end

-- Logs in as Aldric (a level 24 mage) with these characters saved.
function upStart(chars)
    local ns = wow.load(FILES)
    for id, def in pairs(UP_ITEMS) do wow.item(id, def[1], def[2]) end
    local items = upItems()
    wow.login({ v = 2, chars = chars or {} })
    return ns, items
end

function upHover(id, link, text)
    return upRows(wow.hover(GameTooltip, id, text, link))
end

function upHunter(items, data)
    data = data or {}
    data.level = data.level or 25
    data.gear = data.gear or { [10] = items.oldGloves }
    return alt("Tarn Moon", "HUNTER", data)
end

test("a BoE item lists who it's an upgrade for, best gain first, with the slot and gain", function()
    local items = upItems()
    local ns = upStart({
        ["Tarn Moon"] = upHunter(items),
        ["Vesp Ash"] = alt("Vesp Ash", "WARRIOR", { level = 20, gear = { [10] = items.mailGloves } }),
        ["Low Rogue"] = alt("Low Rogue", "ROGUE", { level = 10, gear = {} }),
    })
    local rows, header = upHover(5001, items.gloves)
    eq(header, "Upgrade for")
    -- Hunter: 6 agi x 2.4 + 3 sta x 0.4 = 15.6 against 2 agi x 2.4 = 4.8. Warrior: 9.9
    -- against 4 str x 2 = 8. The rogue is 10 levels short; the mage can't wear leather.
    eq(rows, "[HUNTER]Tarn Moon = Hands · ^^^\n[WARRIOR]Vesp Ash = Hands · ^^^")
end)

test("an empty slot, and an alt up to 5 levels short as 'at level N'; further off, nothing", function()
    local items = upItems()
    upStart({
        ["Tarn Moon"] = upHunter(items, { level = 16, gear = {} }),
        ["Vesp Ash"] = alt("Vesp Ash", "WARRIOR", { level = 14, gear = {} }),
    })
    eq(upHover(5001, items.gloves), "[HUNTER]Tarn Moon = Hands · ^^^ · empty slot · at level 20")
end)

test("mail and plate wait for level 40; armour a class never wears shows nothing", function()
    upItems()
    local plate = upItem(5010, "Iron Breastplate", { sub = 4, loc = "INVTYPE_CHEST", level = 35,
        stats = { ITEM_MOD_STRENGTH_SHORT = 10 } })
    upStart({
        ["Vesp Ash"] = alt("Vesp Ash", "WARRIOR", { level = 36, gear = {} }),
        ["Old Guard"] = alt("Old Guard", "WARRIOR", { level = 40, gear = {} }),
        ["Young Guard"] = alt("Young Guard", "WARRIOR", { level = 34, gear = {} }),
        ["Sly"] = alt("Sly", "ROGUE", { level = 40, gear = {} }),
    })
    eq(upHover(5010, plate), "[WARRIOR]Old Guard = Chest · ^^^ · empty slot\n[WARRIOR]Vesp Ash = Chest · ^^^ · empty slot · at level 40")
end)

test("a ring is compared with the weaker of the two worn", function()
    local items = upItems()
    local ring = upItem(5020, "Jade Ring", { loc = "INVTYPE_FINGER", stats = { ITEM_MOD_AGILITY_SHORT = 5 } })
    local strong = upItem(5021, "Strong Ring", { loc = "INVTYPE_FINGER", bind = 1, stats = { ITEM_MOD_AGILITY_SHORT = 10 } })
    local weak = upItem(5022, "Weak Ring", { loc = "INVTYPE_FINGER", bind = 1, stats = { ITEM_MOD_AGILITY_SHORT = 4 } })
    upStart({ ["Tarn Moon"] = upHunter(items, { gear = { [11] = strong, [12] = weak } }) })
    eq(upHover(5020, ring), "[HUNTER]Tarn Moon = Finger · ^^", "7% of all she wears: decent")
    upStart({ ["Tarn Moon"] = upHunter(items, { gear = { [11] = ring, [12] = weak } }) })
    eq(upHover(5020, ring), "", "already wearing one")
end)

test("already wearing one, or nothing gained: no row; any real gain, however small, shows", function()
    local items = upItems()
    local same = upItem(5030, "Agile Gloves", { sub = 2, loc = "INVTYPE_HAND", stats = { ITEM_MOD_AGILITY_SHORT = 2.01 } })
    local bit = upItem(5031, "Bit Better Gloves", { sub = 2, loc = "INVTYPE_HAND", stats = { ITEM_MOD_AGILITY_SHORT = 2.05 } })
    upStart({ ["Tarn Moon"] = upHunter(items) })
    eq(upHover(5030, same), "[HUNTER]Tarn Moon = Hands · ^", "0.5% better: still an upgrade")
    eq(upHover(5031, bit), "[HUNTER]Tarn Moon = Hands · ^", "2.5% better: minor")
    eq(upHover(5002, items.oldGloves), "", "the same gloves")
    local worse = upItem(5032, "Worse Gloves", { sub = 2, loc = "INVTYPE_HAND", stats = { ITEM_MOD_AGILITY_SHORT = 1 } })
    eq(upHover(5032, worse), "", "worse")
end)

test("weapons are compared only with the kind wielded now: one-handers with one-handers, two-handers with two-handers", function()
    local items = upItems()
    local staff = upItem(5040, "Long Staff", { class = 2, sub = 10, loc = "INVTYPE_2HWEAPON",
        stats = { ITEM_MOD_AGILITY_SHORT = 10 } })
    local sword = upItem(5041, "Short Sword", { class = 2, sub = 7, loc = "INVTYPE_WEAPON", bind = 1,
        stats = { ITEM_MOD_AGILITY_SHORT = 3 } })
    local dagger = upItem(5042, "Dagger", { class = 2, sub = 15, loc = "INVTYPE_WEAPON",
        stats = { ITEM_MOD_AGILITY_SHORT = 5 } })
    local shield = upItem(5043, "Buckler", { sub = 6, loc = "INVTYPE_SHIELD", bind = 1,
        stats = { ITEM_MOD_STAMINA_SHORT = 1 } })
    local bigStaff = upItem(5044, "Great Staff", { class = 2, sub = 10, loc = "INVTYPE_2HWEAPON",
        stats = { ITEM_MOD_AGILITY_SHORT = 14 } })
    upStart({ ["Tarn Moon"] = upHunter(items, { gear = { [16] = sword, [17] = sword } }) })
    eq(upHover(5042, dagger), "[HUNTER]Tarn Moon = One-Hand · ^^^", "a dual wielder: either hand")
    eq(upHover(5040, staff), "", "not against two one-handers")
    upStart({ ["Vesp Ash"] = alt("Vesp Ash", "WARRIOR", { level = 25, gear = { [16] = sword, [17] = shield } }) })
    eq(upHover(5042, dagger), "[WARRIOR]Vesp Ash = One-Hand · ^^^", "sword and shield: the main hand")
    eq(upHover(5040, staff), "", "sword and shield: no two-handers")
    upStart({ ["Tarn Moon"] = upHunter(items, { gear = { [16] = staff } }) })
    eq(upHover(5042, dagger), "", "against a two-hander")
    eq(upHover(5044, bigStaff), "[HUNTER]Tarn Moon = Two-Hand · ^^^", "a two-hander against a two-hander")
    upStart({ ["Tarn Moon"] = upHunter(items, { gear = {} }) })
    eq(upHover(5040, staff), "[HUNTER]Tarn Moon = Two-Hand · ^^^ · empty slot", "empty hands: anything")
end)

test("bind on pickup and soulbound items show only you", function()
    local items = upItems()
    local robe = upItem(5050, "Silk Robe", { sub = 1, loc = "INVTYPE_CHEST", bind = 1,
        stats = { ITEM_MOD_INTELLECT_SHORT = 5 } })
    local cloak = upItem(5051, "Wool Cloak", { sub = 1, loc = "INVTYPE_CLOAK",
        stats = { ITEM_MOD_STAMINA_SHORT = 4 } })
    upStart({ ["Tarn Moon"] = upHunter(items), ["Abe"] = alt("Abe", "WARRIOR", { level = 20, gear = {} }) })
    eq(upHover(5050, robe), "[MAGE]Aldric = Chest · ^^^ · empty slot", "bind on pickup")
    eq(upHover(5051, cloak), "[MAGE]Aldric = Back · ^^^ · empty slot\n[WARRIOR]Abe = Back · ^^^ · empty slot\n[HUNTER]Tarn Moon = Back · ^^^ · empty slot",
        "a cloak anyone can wear: you first, then by gain and name")
    eq(upHover(5051, cloak, { "Wool Cloak", "Soulbound" }), "[MAGE]Aldric = Back · ^^^ · empty slot", "soulbound")
end)

test("a 'Classes:' line and a profession requirement are respected", function()
    local items = upItems()
    local hunterOnly = upItem(5060, "Tracker's Gloves", { sub = 2, loc = "INVTYPE_HAND",
        stats = { ITEM_MOD_AGILITY_SHORT = 8 } })
    local goggles = upItem(5061, "Goggles", { sub = 1, loc = "INVTYPE_HEAD",
        stats = { ITEM_MOD_AGILITY_SHORT = 8 } })
    upStart({
        ["Tarn Moon"] = upHunter(items, { profs = { Engineering = 120 } }),
        ["Sly"] = alt("Sly", "ROGUE", { level = 25, gear = {} }),
    })
    eq(upHover(5060, hunterOnly, { "Tracker's Gloves", "Classes: Hunter" }), "[HUNTER]Tarn Moon = Hands · ^^^")
    eq(upHover(5061, goggles, { "Goggles", "Requires Engineering (100)" }), "[HUNTER]Tarn Moon = Head · ^^^ · empty slot")
end)

test("a profession requirement is read on clients that number the placeholders (as German ones do)", function()
    local items = upItems()
    local goggles = upItem(5061, "Goggles", { sub = 1, loc = "INVTYPE_HEAD",
        stats = { ITEM_MOD_AGILITY_SHORT = 8 } })
    -- A German client's is "Benötigt %1$s (%2$d)".
    wow.strings = { ITEM_MIN_SKILL = "Requires %1$s (%2$d)" }
    upStart({
        ["Tarn Moon"] = upHunter(items, { profs = { Engineering = 120 } }),
        ["Sly"] = alt("Sly", "ROGUE", { level = 25, gear = {} }),
    })
    eq(upHover(5061, goggles, { "Goggles", "Requires Engineering (100)" }), "[HUNTER]Tarn Moon = Head · ^^^ · empty slot")
end)

test("a profession requirement is read on clients that write the skill first", function()
    local items = upItems()
    local goggles = upItem(5061, "Goggles", { sub = 1, loc = "INVTYPE_HEAD",
        stats = { ITEM_MOD_AGILITY_SHORT = 8 } })
    wow.strings = { ITEM_MIN_SKILL = "%2$d in %1$s required" }
    upStart({
        ["Tarn Moon"] = upHunter(items, { profs = { Engineering = 120 } }),
        ["Sly"] = alt("Sly", "ROGUE", { level = 25, gear = {} }),
    })
    eq(upHover(5061, goggles, { "Goggles", "100 in Engineering required" }), "[HUNTER]Tarn Moon = Head · ^^^ · empty slot")
end)

test("a recipe is judged on the item it makes; one that binds on pickup lists only who can learn it", function()
    local items = upItems()
    local boe = upItem(5070, "Heavy Woolen Cloak", { sub = 1, loc = "INVTYPE_CLOAK", stats = { ITEM_MOD_STAMINA_SHORT = 3 } })
    local bop = upItem(5071, "Bound Cloak", { sub = 1, loc = "INVTYPE_CLOAK", bind = 1, stats = { ITEM_MOD_STAMINA_SHORT = 3 } })
    upStart({
        ["Tarn Moon"] = upHunter(items),
        ["Tailor"] = alt("Tailor", "WARLOCK", { level = 20, gear = {}, profs = { Tailoring = 90 },
            recipes = { Tailoring = {} } }),
    })
    local text = wow.recipeItem(4346, "Pattern: Heavy Woolen Cloak", "Tailoring", 75)
    local rows, header = upHover(4346, boe, text)
    eq(header, "Makes an upgrade for")
    eq(rows, "[MAGE]Aldric = Back · ^^^ · empty slot\n[WARLOCK]Tailor = Back · ^^^ · empty slot\n[HUNTER]Tarn Moon = Back · ^^^ · empty slot")
    text = wow.recipeItem(4347, "Pattern: Bound Cloak", "Tailoring", 75)
    eq(upHover(4347, bop, text), "[WARLOCK]Tailor = Back · ^^^ · empty slot", "only the tailor can make it")
    eq(upHover(4348, nil, wow.recipeItem(4348, "Pattern: Nothing", "Tailoring", 75)), "", "no item linked")
end)

test("a trainer's recipe (a spell tooltip) is judged on the item it makes; bind on pickup shows only you", function()
    local items = upItems()
    local boe = upItem(5070, "Heavy Woolen Cloak", { sub = 1, loc = "INVTYPE_CLOAK", stats = { ITEM_MOD_STAMINA_SHORT = 3 } })
    local bop = upItem(5071, "Bound Cloak", { sub = 1, loc = "INVTYPE_CLOAK", bind = 1, stats = { ITEM_MOD_STAMINA_SHORT = 3 } })
    local ns = upStart({ ["Tarn Moon"] = upHunter(items) })
    wow.trainerLinks = { [4] = boe, [5] = bop }
    local rows, header = upRows(wow.hoverTrainer(GameTooltip, 4, 8880, { "Tailoring: Heavy Woolen Cloak", "Heavy Woolen Cloak" }))
    eq(header, "Makes an upgrade for")
    eq(rows, "[MAGE]Aldric = Back · ^^^ · empty slot\n[HUNTER]Tarn Moon = Back · ^^^ · empty slot")
    eq(upRows(wow.hoverTrainer(GameTooltip, 5, 8881)), "[MAGE]Aldric = Back · ^^^ · empty slot", "only you learn it")
    eq(upRows(wow.hoverTrainer(GameTooltip, 6, 8882)), "", "no item: a spell, not a recipe")
    -- Other spell tooltips (spellbook, action bars) aren't the trainer's: nothing added.
    GameTooltip.lines = {}
    for _, pc in ipairs(wow.postCalls) do
        if pc.kind == Enum.TooltipDataType.Spell then pc.fn(GameTooltip, { type = 1, id = 8880 }) end
    end
    eq(#GameTooltip.lines, 0)
    -- Upgrades on Shift: the trainer's list too.
    ns.SetTipMode("upgrades", "shift")
    eq(upRows(wow.hoverTrainer(GameTooltip, 5, 8881)), "", "on Shift, not held")
    wow.shift = true
    eq(upRows(wow.hoverTrainer(GameTooltip, 5, 8881)), "[MAGE]Aldric = Back · ^^^ · empty slot", "Shift held")
    wow.shift = false
    ns.SetUpgrades(false)
    eq(upRows(wow.hoverTrainer(GameTooltip, 4, 8880)), "", "setting off")
end)

test("talents pick the role, a choice from the menu or /af role overrides it", function()
    local items = upItems()
    -- Spell hit: something for a caster, nothing for a healer (heals don't miss).
    local healRing = upItem(5080, "Sure Ring", { loc = "INVTYPE_FINGER", stats = { ITEM_MOD_HIT_SPELL_RATING_SHORT = 10 } })
    local ns = upStart({ ["Pria"] = alt("Pria", "PRIEST", { level = 25, gear = {} }) })
    local c = ns.db.chars.Pria
    eq(ns.RoleOf(c), "caster", "class default")
    assert(upHover(5080, healRing):find("Pria", 1, true), "spell hit: an upgrade for a caster")
    c.spec = 2
    ns.UpgradesChanged()
    eq(ns.RoleOf(c), "healer", "Holy tab")
    assert(not upHover(5080, healRing):find("Pria", 1, true), "nothing for a healer")
    SlashCmdList.ALTSFOREVER("role pria caster")
    eq(c.role, "caster")
    assert(upHover(5080, healRing):find("Pria", 1, true), "the choice wins over talents")
    SlashCmdList.ALTSFOREVER("role Pria auto")
    eq(c.role, nil)
    assert(wow.printed[#wow.printed]:find("follow their talents (Healer)", 1, true), wow.printed[#wow.printed])
    SlashCmdList.ALTSFOREVER("role Pria tank")
    assert(wow.printed[#wow.printed]:find("Choose from: healer, caster, or auto", 1, true), wow.printed[#wow.printed])
    -- The overview's character menu: Upgrade role, Automatic first.
    ns.ShowCharacterMenu(UIParent, "Pria")
    local roles = wow.menuItem("Upgrade role")
    local texts = {}
    for _, item in ipairs(roles.items) do texts[#texts + 1] = item.text end
    eq(table.concat(texts, " | "), "Automatic (Healer) | Healer | Caster")
    roles.items[3].setSelected()
    eq(c.role, "caster")
    eq(roles.items[3].isSelected(), true)
    -- A hunter chooses between ranged and melee (Survival).
    ns.db.chars["Tarn Moon"] = upHunter(items)
    ns.ShowCharacterMenu(UIParent, "Tarn Moon")
    texts = {}
    for _, item in ipairs(wow.menuItem("Upgrade role").items) do texts[#texts + 1] = item.text end
    eq(table.concat(texts, " | "), "Automatic (Ranged) | Ranged | Marksman | Melee")
    -- A mage has nothing to choose.
    ns.db.chars["Mira Vale"] = alt("Mira Vale", "MAGE", { level = 20, gear = {} })
    ns.ShowCharacterMenu(UIParent, "Mira Vale")
    eq(wow.menuItem("Upgrade role"), nil)
end)

test("crit and hit on items are ratings: 14 crit rating is 1% crit, 10 hit rating 1% hit", function()
    local ns = wow.load(FILES)
    wow.login(nil)
    -- Mugger's Belt: "critical strike by 1.0%", reported as 14 (checked in game 2026-11-11).
    wow.item(9311, "Mugger's Belt", { sub = 2, loc = "INVTYPE_WAIST", stats = { ITEM_MOD_CRIT_RATING_SHORT = 14 } })
    wow.item(9312, "Hit Ring", { sub = 0, loc = "INVTYPE_FINGER", stats = { ITEM_MOD_HIT_RATING_SHORT = 10 } })
    wow.item(9313, "Agile Belt", { sub = 2, loc = "INVTYPE_WAIST", stats = { ITEM_MOD_AGILITY_SHORT = 10 } })
    local function link(id) return select(2, C_Item.GetItemInfo(id)) end
    eq(ns.ItemScore(link(9311), "rogue"), 20, "1% crit, not 14%")
    eq(ns.ItemScore(link(9312), "rogue"), 18, "1% hit")
    eq(ns.ItemScore(link(9313), "rogue"), 20, "about what 10 Agility is worth")
end)

test("weights follow Forever's trees: feral weapons, casters' crit and hit, healing as damage, rogue axes", function()
    local ns = wow.load(FILES)
    wow.login(nil)
    local function link(id) return select(2, C_Item.GetItemInfo(id)) end
    wow.item(9321, "Plain Staff", { class = 2, sub = 10, loc = "INVTYPE_2HWEAPON", stats = { ITEM_MOD_DAMAGE_PER_SECOND_SHORT = 10 } })
    eq(ns.ItemScore(link(9321), "feral"), 100, "forms hit with the weapon's dps")
    eq(ns.ItemScore(link(9321), "caster"), 0)
    -- One crit and hit stat for everyone: a caster's gear carries the plain ones.
    wow.item(9322, "Crit Ring", { sub = 0, loc = "INVTYPE_FINGER", stats = { ITEM_MOD_CRIT_RATING_SHORT = 14, ITEM_MOD_HIT_RATING_SHORT = 10 } })
    eq(ns.ItemScore(link(9322), "caster"), 22, "1% crit and 1% hit")
    eq(ns.ItemScore(link(9322), "healer"), 8, "crit only: heals don't miss")
    -- Healing power is spell damage at a third.
    wow.item(9323, "Healing Ring", { sub = 0, loc = "INVTYPE_FINGER", stats = { ITEM_MOD_SPELL_HEALING_DONE_SHORT = 30 } })
    eq(math.floor(ns.ItemScore(link(9323), "caster") + 0.5), 10)
    eq(ns.ItemScore(link(9323), "healer"), 30)
    eq(ns.ItemScore(link(9323), "paladintank"), 9)
    eq(ns.ItemScore(link(9323), "tank"), 0, "a warrior tank gets nothing from it")
    -- Enhancement: Intellect is attack power and spell damage.
    wow.item(9324, "Wise Band", { sub = 0, loc = "INVTYPE_FINGER", stats = { ITEM_MOD_INTELLECT_SHORT = 10 } })
    eq(ns.ItemScore(link(9324), "enhancement"), 10)
end)

test("a levelling priest values Spirit over Stamina; a sword is never offered to one", function()
    -- A player's report (2026-11-18): +2 Stamina was offered over the +1 Spirit mace worn.
    local mace = upItem(9331, "Spirit Mace", { class = 2, sub = 4, loc = "INVTYPE_WEAPON", level = 12,
        stats = { ITEM_MOD_SPIRIT_SHORT = 1 } })
    local dagger = upItem(9332, "Sturdy Dagger", { class = 2, sub = 15, loc = "INVTYPE_WEAPON", level = 14,
        stats = { ITEM_MOD_STAMINA_SHORT = 2 } })
    local sword = upItem(9333, "Sturdy Sword", { class = 2, sub = 7, loc = "INVTYPE_WEAPON", level = 14,
        stats = { ITEM_MOD_STAMINA_SHORT = 9 } })
    local ns = upStart({ ["Pia Lux"] = alt("Pia Lux", "PRIEST", { level = 14, gear = { [16] = mace } }) })
    eq(ns.RoleOf(ns.db.chars["Pia Lux"]), "caster", "no talents yet: caster")
    assert(ns.ItemScore(mace, "caster") > ns.ItemScore(dagger, "caster"), "1 Spirit beats 2 Stamina")
    assert(not upHover(9332, dagger):find("Pia Lux", 1, true), "the dagger isn't an upgrade")
    assert(not upHover(9333, sword):find("Pia Lux", 1, true), "priests can't use swords")
    assert(ns.ItemScore(mace, "healer") > ns.ItemScore(dagger, "healer"), "for a healing priest too")
end)

test("block comes as a rating, 5 to 1%", function()
    -- Boar Signet (274078), as the game reports it: "+5 Stamina", "Increases your chance to
    -- Block attacks with a shield by 1.0%" (owner's probe, 2026-11-19).
    local ring = upItem(274078, "Boar Signet", { sub = 0, loc = "INVTYPE_FINGER",
        stats = { ITEM_MOD_STAMINA_SHORT = 5, ITEM_MOD_BLOCK_RATING_SHORT = 5 } })
    local ns = upStart()
    -- 5 Stamina x 1.5 + 1% block x 6 = 13.5 (it was 37.5, as if 5%).
    eq(ns.ItemScore(ring, "tank"), 13.5)
    eq(ns.ItemScore(ring, "paladintank"), 13.5)
end)

test("school spell damage counts for the classes and trees that cast it", function()
    -- Arcane Remnant Leggings, as the game reports them (owner's probe, 2026-11-19).
    local legs = upItem(9341, "Arcane Remnant Leggings", { sub = 2, loc = "INVTYPE_LEGS",
        stats = { ITEM_MOD_INTELLECT_SHORT = 12, ITEM_MOD_ARCANE_DAMAGE_DONE_SHORT = 17 } })
    local holy = upItem(9342, "Holy Band", { sub = 0, loc = "INVTYPE_FINGER",
        stats = { ITEM_MOD_HOLY_DAMAGE_DONE_SHORT = 10 } })
    local ns = upStart()
    local function score(link, c) return ns.ItemScore(link, ns.ScoreRole(c, ns.RoleOf(c))) end
    local function near(a, b, what) assert(math.abs(a - b) < 0.001, (what or "") .. ": " .. a .. " ~= " .. b) end
    near(score(legs, { class = "MAGE", spec = 1 }), 12 * 0.55 + 17 * 0.95, "arcane mage")
    near(score(legs, { class = "MAGE", spec = 2 }), 12 * 0.55 + 17 * 0.15, "fire mage")
    near(score(legs, { class = "MAGE" }), 12 * 0.55 + 17 * 0.4, "no tree yet")
    near(score(legs, { class = "WARLOCK", spec = 1 }), 12 * 0.55, "warlocks cast no arcane")
    near(score(legs, { class = "PRIEST", spec = 1 }), 12 * 1, "healers: Intellect only")
    near(score(legs, { class = "ROGUE" }), 0)
    -- Holy for paladins, at their spell damage weight; a warrior tank gets nothing.
    near(score(holy, { class = "PALADIN", spec = 2 }), 10, "protection: as spell damage")
    near(score(holy, { class = "PALADIN", spec = 3 }), 4, "retribution: 0.4")
    near(score(holy, { class = "PALADIN", spec = 1 }), 0, "holy: a healer")
    near(score(holy, { class = "WARRIOR", spec = 3 }), 0)
    near(score(holy, { class = "PRIEST" }), 3, "levelling priests smite")
    -- A Shadow priest the player set to Healer: healing gets nothing from shadow damage.
    eq(ns.ScoreRole({ class = "PRIEST", spec = 3 }, "healer"), "healer")
    -- A healing tree's character the player set to a damage or tank role gets the class's
    -- schools (peer review, 2026-11-19).
    local function chosen(link, c, role) return ns.ItemScore(link, ns.ScoreRole(c, role)) end
    near(chosen(holy, { class = "PALADIN", spec = 1 }, "paladintank"), 10, "holy paladin set to Tank")
    near(chosen(holy, { class = "PRIEST", spec = 1 }, "caster"), 3, "holy priest set to Caster")
    near(chosen(legs, { class = "DRUID", spec = 3 }, "caster"), 12 * 0.55 + 17 * 0.6, "restoration druid set to Caster")
end)

test("an item with only school damage is an upgrade for those who cast it", function()
    local wand = upItem(9345, "Arcane Focus", { sub = 0, loc = "INVTYPE_HOLDABLE",
        stats = { ITEM_MOD_ARCANE_DAMAGE_DONE_SHORT = 8 } })
    upStart({
        ["Ari Cane"] = alt("Ari Cane", "MAGE", { level = 30, spec = 1, gear = {} }),
        ["Lock Fell"] = alt("Lock Fell", "WARLOCK", { level = 30, spec = 1, gear = {} }),
    })
    local rows = upHover(9345, wand)
    assert(rows:find("Ari Cane", 1, true), "the arcane mage: " .. rows)
    assert(not rows:find("Lock Fell", 1, true), "warlocks cast no arcane")
end)

test("dodge, parry, haste and expertise come as ratings", function()
    local cloak = upItem(9343, "Dodgy Cloak", { sub = 1, loc = "INVTYPE_CLOAK",
        stats = { ITEM_MOD_DODGE_RATING_SHORT = 12, ITEM_MOD_PARRY_RATING_SHORT = 15 } })
    local band = upItem(9344, "Quick Band", { sub = 0, loc = "INVTYPE_FINGER",
        stats = { ITEM_MOD_HASTE_RATING_SHORT = 10, ITEM_MOD_EXPERTISE_RATING_SHORT = 10 } })
    local ns = upStart()
    eq(ns.ItemScore(cloak, "tank"), 22, "1% dodge (12) + 1% parry (10)")
    eq(ns.ItemScore(band, "rogue"), 28, "1% haste (14) + 1% expertise (14)")
    eq(ns.ItemScore(band, "caster"), 9, "casters: haste only")
    eq(ns.ItemScore(band, "hunter"), 13)
    eq(ns.ItemScore(band, "paladintank"), 6 + 6, "protection paladins keep their own haste (6) + expertise (6)")
end)

test("a rogue can be suggested a one-handed axe, never a two-handed one", function()
    local items = upItems()
    local hand = upItem(9325, "Hand Axe", { class = 2, sub = 0, loc = "INVTYPE_WEAPON", stats = { ITEM_MOD_AGILITY_SHORT = 9 } })
    local great = upItem(9326, "Great Axe", { class = 2, sub = 1, loc = "INVTYPE_2HWEAPON", stats = { ITEM_MOD_AGILITY_SHORT = 30 } })
    upStart({ ["Sly Fox"] = alt("Sly Fox", "ROGUE", { level = 20, gear = {} }) })
    assert(upHover(9325, hand):find("Sly Fox", 1, true), "the hand axe is an upgrade for the rogue")
    assert(not upHover(9326, great):find("Sly Fox", 1, true), "the two-hander isn't")
end)

test("a hunter's melee weapon is a stat stick, except for Survival, the melee tree", function()
    local ns = wow.load(FILES)
    wow.login(nil)
    wow.item(9301, "Plain Axe", { class = 2, sub = 0, loc = "INVTYPE_WEAPON", stats = { ITEM_MOD_DAMAGE_PER_SECOND_SHORT = 10 } })
    wow.item(9302, "Fine Bow", { class = 2, sub = 2, loc = "INVTYPE_RANGED", stats = { ITEM_MOD_DAMAGE_PER_SECOND_SHORT = 10 } })
    local axe, bow = select(2, C_Item.GetItemInfo(9301)), select(2, C_Item.GetItemInfo(9302))
    eq(ns.ItemScore(axe, "hunter"), 5, "10 dps: worth about 2 Agility")
    eq(ns.ItemScore(axe, "survival"), 100, "a melee weapon matters to Survival")
    eq(ns.ItemScore(bow, "hunter"), 140, "the bow is judged on its damage")
    eq(ns.ItemScore(bow, "survival"), 80, "its bow still counts, less than for the ranged trees")
    -- Talents decide: the third tab is Survival.
    eq(ns.RoleOf({ class = "HUNTER", spec = 1 }), "hunter")
    eq(ns.RoleOf({ class = "HUNTER", spec = 2 }), "marksman")
    -- Marksmanship turns Intellect into attack power; otherwise it's judged as Beast Mastery.
    wow.item(9303, "Wise Ring", { sub = 0, loc = "INVTYPE_FINGER", stats = { ITEM_MOD_INTELLECT_SHORT = 10 } })
    local ring = select(2, C_Item.GetItemInfo(9303))
    eq(ns.ItemScore(ring, "marksman"), 10)
    eq(ns.ItemScore(ring, "hunter"), 3)
    eq(ns.ItemScore(axe, "marksman"), 5)
    eq(ns.ItemScore(bow, "marksman"), 140)
    eq(ns.RoleFromWord({ class = "HUNTER" }, "marksman"), "marksman")
    eq(ns.RoleOf({ class = "HUNTER", spec = 3 }), "survival")
    eq(ns.RoleOf({ class = "HUNTER" }), "hunter", "no spec yet: ranged")
    eq(ns.RoleName("survival"), "Melee")
end)

test("a protection paladin counts spell damage as threat; a warrior tank doesn't", function()
    -- Vespera's two helms (Blacksmithing 95): same Stamina, spell damage against Defense.
    local crusader = upItem(5090, "Crusader's Silvered Chain Helm", { sub = 3, loc = "INVTYPE_HEAD",
        stats = { ITEM_MOD_STAMINA_SHORT = 9, ITEM_MOD_SPELL_POWER_SHORT = 11 } })
    local protector = upItem(5091, "Protector's Silvered Chain Helm", { sub = 3, loc = "INVTYPE_HEAD",
        stats = { ITEM_MOD_STAMINA_SHORT = 9, ITEM_MOD_DEFENSE_SKILL_RATING_SHORT = 7 } })
    local ns = upStart({
        ["Vesp Ash"] = alt("Vesp Ash", "PALADIN", { level = 23, spec = 2, gear = {} }),
        ["Brak Horn"] = alt("Brak Horn", "WARRIOR", { level = 23, spec = 3, gear = {} }),
    })
    local pala, warrior = ns.db.chars["Vesp Ash"], ns.db.chars["Brak Horn"]
    eq(ns.RoleOf(pala), "paladintank", "Protection tab")
    eq(ns.RoleName(ns.RoleOf(pala)), "Tank")
    -- 9 x 1.5 + 11 x 1 = 24.5 against 9 x 1.5 + 7 x 1.5 = 24.
    eq(ns.ItemScore(crusader, ns.RoleOf(pala)), 24.5)
    eq(ns.ItemScore(protector, ns.RoleOf(pala)), 24)
    eq(ns.RoleOf(warrior), "tank")
    eq(ns.ItemScore(crusader, "tank"), 13.5, "spell damage is nothing to a warrior")
    eq(ns.ItemScore(protector, "tank"), 24)
    -- A paladin's tank role chosen before they had their own still counts, and is ticked.
    pala.spec, pala.role = 3, "tank"
    eq(ns.RoleOf(pala), "paladintank")
    ns.ShowCharacterMenu(UIParent, "Vesp Ash")
    local roles = wow.menuItem("Upgrade role")
    local ticked = {}
    for _, item in ipairs(roles.items) do
        if item.isSelected() then ticked[#ticked + 1] = item.text end
    end
    eq(table.concat(ticked, " | "), "Tank")
    -- /af role still takes "tank", and stores the paladin's own.
    SlashCmdList.ALTSFOREVER("role Vesp Ash auto")
    eq(pala.role, nil)
    SlashCmdList.ALTSFOREVER("role Vesp Ash tank")
    eq(pala.role, "paladintank")
    eq(ns.RoleOf(pala), "paladintank")
end)

test("talent tabs are the groups of columns; the stray far column counts as the third", function()
    local ns = wow.load(FILES)
    -- Kadmai's ranked talents (checked in game) among the hunter tree's columns.
    local nodes = { { 1620, 5 }, { 2820, 1 }, { 2820, 1 }, { 2220, 4 }, { 2220, 5 }, { 2220, 2 }, { 1020, 2 }, { 2220, 1 } }
    for _, x in ipairs({ 5020, 5620, 6220, 6820, 9080, 9680, 10280, 10880, 102800 }) do nodes[#nodes + 1] = { x, 0 } end
    local points = ns.TabPoints(nodes)
    eq(points[1] .. "/" .. points[2] .. "/" .. points[3], "21/0/0")
    eq(ns.SpecFromPoints(points), 1)
    nodes[#nodes] = { 102800, 3 } -- Lightning Reflexes
    eq(ns.TabPoints(nodes)[3], 3)
    eq(ns.SpecFromPoints({ 0, 0, 0 }), nil, "no points spent")
    eq(ns.SpecFromPoints({ 0, 0, 6 }), 3, "from the first points: a level 15 druid in Restoration is a healer")
    eq(ns.SpecFromPoints({ 1, 0, 0 }), 1)
    eq(ns.SpecFromPoints({ 8, 8, 0 }), nil, "a tie")
    eq(ns.SpecFromPoints({ 2, 9, 1 }), 2)
end)

test("the spec is read on entering the world and again when talents change", function()
    local ns = wow.load(FILES)
    wow.talents = { { 1020, 5 }, { 1620, 5 }, { 5020, 0 }, { 9080, 1 } }
    wow.login(nil)
    wow.fire("PLAYER_ENTERING_WORLD")
    eq(ns.char.spec, 1)
    wow.talents[3] = { 5020, 12 }
    wow.fire("TRAIT_CONFIG_UPDATED", 101)
    eq(ns.char.spec, 2)
end)

test("a low-level druid with a few Restoration points is judged as a healer, not Feral", function()
    local ns = wow.load(FILES)
    wow.player.class = "DRUID"
    -- Balance, Feral and Restoration columns; 6 points, all in Restoration (about level 15).
    wow.talents = { { 1020, 0 }, { 5020, 0 }, { 9080, 4 }, { 9680, 2 } }
    wow.login(nil)
    wow.fire("PLAYER_ENTERING_WORLD")
    eq(ns.char.spec, 3)
    eq(ns.AutoRole(ns.char), "healer")
    eq(ns.RoleOf(ns.char), "healer")
end)

test("with dual spec the talents in use are read, and read again on switching", function()
    local ns = wow.load(FILES)
    wow.player.class = "DRUID"
    -- Spec 1 (the first config the game lists) is Feral, spec 2 Restoration; spec 2 in use.
    wow.talents = { { 1020, 0 }, { 5020, 31 }, { 9080, 0 } }
    wow.talents2 = { { 1020, 0 }, { 5020, 5 }, { 9080, 26 } }
    wow.specGroup = 2
    wow.login(nil)
    wow.fire("PLAYER_ENTERING_WORLD")
    eq(ns.char.spec, 3, "the active group's config, not the first listed")
    eq(ns.AutoRole(ns.char), "healer")
    -- The talent window's Activate: only the spec group events fire.
    wow.specGroup = 1
    wow.fire("ACTIVE_TALENT_GROUP_CHANGED", 1, 2)
    eq(ns.char.spec, 2)
    eq(ns.AutoRole(ns.char), "feral")
    wow.specGroup = 2
    wow.fire("ACTIVE_COMBAT_CONFIG_CHANGED", 102)
    eq(ns.AutoRole(ns.char), "healer")
end)

test("gear that isn't loaded yet is asked for; the alt shows once it arrives", function()
    local items = upItems()
    upStart({ ["Tarn Moon"] = upHunter(items) })
    wow.uncached[5002] = true
    wow.itemLoads = {}
    eq(upHover(5001, items.gloves), "")
    eq(wow.itemLoads[1], 5002)
    wow.uncached[5002] = nil
    wow.fire("GET_ITEM_INFO_RECEIVED", 5002, true)
    eq(upHover(5001, items.gloves), "[HUNTER]Tarn Moon = Hands · ^^^")
end)

test("hovering the same item again works nothing out again; your new gear does", function()
    local items = upItems()
    local ns = upStart({ ["Tarn Moon"] = upHunter(items) })
    upHover(5001, items.gloves)
    local first = wow.itemInfoReads
    upHover(5001, items.gloves)
    upHover(5001, items.gloves)
    eq(wow.itemInfoReads, first, "nothing looked up again")
    local cloak = upItem(5051, "Wool Cloak", { sub = 1, loc = "INVTYPE_CLOAK", stats = { ITEM_MOD_STAMINA_SHORT = 4 } })
    eq(upHover(5051, cloak), "[MAGE]Aldric = Back · ^^^ · empty slot\n[HUNTER]Tarn Moon = Back · ^^^ · empty slot")
    wow.gearLinks[15], wow.inventory[15] = cloak, 5051
    wow.fire("PLAYER_EQUIPMENT_CHANGED", 15)
    eq(upHover(5051, cloak), "[HUNTER]Tarn Moon = Back · ^^^ · empty slot", "you wear one now")
end)

test("the setting turns upgrades off and on: /af upgrades, the menu and the Options page", function()
    local items = upItems()
    local ns = upStart({ ["Tarn Moon"] = upHunter(items) })
    SlashCmdList.ALTSFOREVER("upgrades")
    eq(AltsForeverDB.upgradesOff, true)
    eq(upHover(5001, items.gloves), "")
    ns.ShowOptionsMenu(UIParent)
    pickMode("upgrades", "always")
    eq(AltsForeverDB.upgradesOff, nil)
    eq(upHover(5001, items.gloves), "[HUNTER]Tarn Moon = Hands · ^^^")
    -- On Shift: only while it's held, the trainer's spell tooltips too.
    pickMode("upgrades", "shift")
    eq(upHover(5001, items.gloves), "")
    wow.shift = true
    eq(upHover(5001, items.gloves), "[HUNTER]Tarn Moon = Hands · ^^^")
    wow.shift = false
end)

test("wearing one ring: a second of the same goes on the other finger, unless it's unique", function()
    local items = upItems()
    local stats = { ITEM_MOD_AGILITY_SHORT = 5 }
    local ring = upItem(5020, "Jade Ring", { loc = "INVTYPE_FINGER", stats = stats })
    local weak = upItem(5022, "Weak Ring", { loc = "INVTYPE_FINGER", bind = 1, stats = { ITEM_MOD_AGILITY_SHORT = 4 } })
    local only = upItem(5023, "Signet", { loc = "INVTYPE_FINGER", stats = stats })
    local equipped = upItem(5024, "Band", { loc = "INVTYPE_FINGER", stats = stats })
    local unknown = upItem(5025, "Loop", { loc = "INVTYPE_FINGER", stats = stats })
    upStart({ ["Tarn Moon"] = upHunter(items, { gear = { [11] = ring, [12] = weak } }) })
    eq(upHover(5020, ring, { "Jade Ring", "Finger" }), "[HUNTER]Tarn Moon = Finger · ^^^", "beats the weak one: 11% of all she wears")
    upStart({ ["Tarn Moon"] = upHunter(items, { gear = { [11] = only, [12] = weak } }) })
    eq(upHover(5023, only, { "Signet", "Unique", "Finger" }), "", "unique: one is all you can wear")
    upStart({ ["Tarn Moon"] = upHunter(items, { gear = { [11] = equipped, [12] = weak } }) })
    eq(upHover(5024, equipped, { "Band", "Unique-Equipped", "Finger" }), "")
    upStart({ ["Tarn Moon"] = upHunter(items, { gear = { [11] = unknown, [12] = weak } }) })
    eq(upHover(5025, unknown), "", "its lines unknown: taken as unique, as before")
    upStart({ ["Tarn Moon"] = upHunter(items, { gear = { [11] = ring, [12] = ring } }) })
    eq(upHover(5020, ring, { "Jade Ring", "Finger" }), "", "wearing two already")
    upStart({ ["Tarn Moon"] = upHunter(items, { gear = { [11] = ring } }) })
    eq(upHover(5020, ring, { "Jade Ring", "Finger" }), "[HUNTER]Tarn Moon = Finger · ^^^ · empty slot")
end)

test("an off-hand weapon is never compared with a shield", function()
    local items = upItems()
    local sword = upItem(5041, "Short Sword", { class = 2, sub = 7, loc = "INVTYPE_WEAPON", bind = 1,
        stats = { ITEM_MOD_AGILITY_SHORT = 3 } })
    local shield = upItem(5043, "Buckler", { sub = 6, loc = "INVTYPE_SHIELD", bind = 1,
        stats = { ITEM_MOD_STAMINA_SHORT = 1 } })
    local left = upItem(5045, "Left Hand Blade", { class = 2, sub = 7, loc = "INVTYPE_WEAPONOFFHAND",
        stats = { ITEM_MOD_STRENGTH_SHORT = 6 } })
    upStart({ ["Vesp Ash"] = alt("Vesp Ash", "WARRIOR", { level = 25, gear = { [16] = sword, [17] = shield } }) })
    eq(upHover(5045, left), "", "sword and shield")
    upStart({ ["Vesp Ash"] = alt("Vesp Ash", "WARRIOR", { level = 25, gear = { [16] = sword, [17] = sword } }) })
    eq(upHover(5045, left), "[WARRIOR]Vesp Ash = Off Hand · ^^^", "dual wielding")
end)

test("the same item with a better random suffix is an upgrade over the one worn; a unique ring only replaces its twin", function()
    local items = upItems()
    upItem(5050, "Bandit Gloves", { sub = 2, loc = "INVTYPE_HAND", stats = { ITEM_MOD_AGILITY_SHORT = 2 } })
    local monkey = "|cff1eff00|Hitem:5050::::::1212::|h[Bandit Gloves of the Monkey]|h|r"
    local falcon = "|cff1eff00|Hitem:5050::::::1213::|h[Bandit Gloves of the Falcon]|h|r"
    upStart({ ["Tarn Moon"] = upHunter(items, { gear = { [10] = monkey } }) })
    wow.itemStats[monkey] = { ITEM_MOD_AGILITY_SHORT = 2 }
    wow.itemStats[falcon] = { ITEM_MOD_AGILITY_SHORT = 6 }
    eq(upHover(5050, falcon, { "Bandit Gloves of the Falcon", "Hands" }), "[HUNTER]Tarn Moon = Hands · ^^^", "6 Agility over 2")
    eq(upHover(5050, monkey, { "Bandit Gloves of the Monkey", "Hands" }), "", "the very one worn: nothing gained")
    -- A unique ring with a better suffix: in place of the one worn, never on the other finger too.
    upItem(5051, "Seal", { loc = "INVTYPE_FINGER", stats = { ITEM_MOD_AGILITY_SHORT = 1 } })
    local owl = "|cff1eff00|Hitem:5051::::::1214::|h[Seal of the Owl]|h|r"
    local tiger = "|cff1eff00|Hitem:5051::::::1215::|h[Seal of the Tiger]|h|r"
    local weak = upItem(5052, "Weak Band", { loc = "INVTYPE_FINGER", bind = 1, stats = { ITEM_MOD_AGILITY_SHORT = 2 } })
    upStart({ ["Tarn Moon"] = upHunter(items, { gear = { [11] = owl, [12] = weak } }) })
    wow.itemStats[owl] = { ITEM_MOD_AGILITY_SHORT = 5 }
    wow.itemStats[tiger] = { ITEM_MOD_AGILITY_SHORT = 4 }
    -- Better than the Weak Band, but worn with the Owl it would be two of a unique ring.
    eq(upHover(5051, tiger, { "Seal of the Tiger", "Unique", "Finger" }), "", "worse than the Owl it would replace")
    local better = "|cff1eff00|Hitem:5051::::::1216::|h[Seal of the Monkey]|h|r"
    wow.itemStats[better] = { ITEM_MOD_AGILITY_SHORT = 8 }
    eq(upHover(5051, better, { "Seal of the Monkey", "Unique", "Finger" }), "[HUNTER]Tarn Moon = Finger · ^^^", "better than the Owl")
end)

-- Upgrade weights the player changes (Weights.lua, db.weights; owner, 2026-11-19, after a
-- player asked whether they can be configured like Pawn's).
function weightItems()
    return upItem(9331, "Spirit Mace", { class = 2, sub = 4, loc = "INVTYPE_WEAPON", level = 12,
        stats = { ITEM_MOD_SPIRIT_SHORT = 1 } }),
        upItem(9332, "Sturdy Dagger", { class = 2, sub = 15, loc = "INVTYPE_WEAPON", level = 14,
        stats = { ITEM_MOD_STAMINA_SHORT = 2 } })
end

test("upgrade weights: a changed weight counts at once, for that role only; the default puts it back", function()
    local mace, dagger = weightItems()
    local ns = upStart({ ["Pia Lux"] = alt("Pia Lux", "PRIEST", { level = 14, gear = { [16] = mace } }) })
    eq(ns.ItemScore(dagger, "caster"), 0.4)
    assert(not upHover(9332, dagger):find("Pia Lux", 1, true), "not an upgrade with the shipped weights")
    eq(ns.SetWeight("caster", "sta", 1), true)
    eq(AltsForeverDB.weights.caster.sta, 1)
    eq(ns.ItemScore(dagger, "caster"), 2, "scores made again")
    assert(upHover(9332, dagger):find("Pia Lux", 1, true), "now it is")
    eq(ns.ItemScore(dagger, "healer"), 0.3, "healers keep theirs")
    eq(ns.WeightChanged("caster", "sta"), true)
    eq(ns.SetWeight("caster", "sta", 0.2), true)
    eq(AltsForeverDB.weights, nil, "set back to the default: nothing saved")
    eq(ns.SetWeight("caster", "sta", -1), false, "negative")
    eq(ns.SetWeight("caster", "sta", 1001), false, "too big")
    eq(ns.SetWeight("caster", "sta", 0 / 0), false, "not a number")
    eq(ns.SetWeight("caster", "fire", 1), false, "schools aren't offered")
    eq(ns.SetWeight("wizard", "sta", 1), false, "no such role")
    eq(ns.SetWeight("caster", "sta", 0), true, "nothing at all is fine")
    eq(ns.ItemScore(dagger, "caster"), 0)
    ns.SetWeight("caster", "crit", 20)
    eq(ns.Weight("caster", "spellcrit"), 20, "spell crit follows crit")
    ns.SetWeight("caster", "sp", 2)
    eq(ns.Weight(ns.ScoreRole({ class = "MAGE", spec = 2 }, "caster"), "fire"), 1.9, "a fire mage's fire damage follows spell power")
end)

test("upgrade weights: a healer given a Hit weight scores spell hit rating too", function()
    local ns = upStart()
    wow.item(9341, "Spell Hit Ring", { sub = 0, loc = "INVTYPE_FINGER", stats = { ITEM_MOD_HIT_SPELL_RATING_SHORT = 10 } })
    local ring = select(2, C_Item.GetItemInfo(9341))
    eq(ns.ItemScore(ring, "healer"), 0, "heals don't miss: no hit weight shipped")
    eq(ns.SetWeight("healer", "hit", 5), true)
    eq(ns.Weight("healer", "spellhit"), 5, "the window's Hit is spell hit too")
    eq(ns.ItemScore(ring, "healer"), 5, "1% spell hit")
    ns.SetWeight("healer", "hit", nil)
    eq(ns.ItemScore(ring, "healer"), 0, "back to the default")
    eq(ns.ItemScore(ring, "rogue"), 0, "a melee role's hit isn't spell hit")
end)

test("upgrade weights: protection paladins follow the tank's changes unless their own was changed", function()
    local ns = upStart()
    eq(ns.Weight("paladintank", "sta"), 1.5)
    ns.SetWeight("tank", "sta", 3)
    eq(ns.Weight("paladintank", "sta"), 3, "follows the tank")
    eq(ns.DefaultWeight("paladintank", "sta"), 3)
    eq(ns.WeightParent("paladintank"), "tank")
    ns.SetWeight("paladintank", "sta", 2)
    ns.SetWeight("tank", "sta", 4)
    eq(ns.Weight("paladintank", "sta"), 2, "their own change stays")
    ns.ResetWeights("paladintank")
    eq(ns.Weight("paladintank", "sta"), 4, "reset: follows the tank again")
    ns.SetWeight("tank", "haste", 1)
    eq(ns.Weight("paladintank", "haste"), 6, "a stat they have their own weight for doesn't follow")
    eq(ns.Weight("survival", "agi"), 2.4)
    ns.SetWeight("hunter", "agi", 3)
    eq(ns.Weight("survival", "agi"), 3, "Survival and Marksman follow the hunter")
end)

test("upgrade weights: changes load at login; damaged ones are dropped", function()
    local ns = wow.load(FILES)
    wow.login({ v = 2, chars = {}, weights = { caster = { sta = 1, spi = "x", [3] = 1 }, healer = "bad",
        tank = { sta = -5 }, [4] = {}, rogue = {} } })
    eq(ns.Weight("caster", "sta"), 1)
    eq(ns.Weight("caster", "spi"), 0.6)
    eq(AltsForeverDB.weights.caster.spi, nil)
    eq(AltsForeverDB.weights.healer, nil)
    eq(AltsForeverDB.weights.rogue, nil, "an empty role goes")
    eq(ns.Weight("tank", "sta"), 1.5, "out of range: not used")
end)

test("upgrade weights window: shows a role's weights, takes a typed one, Reset puts them back", function()
    local mace = weightItems()
    local ns = upStart({ ["Pia Lux"] = alt("Pia Lux", "PRIEST", { level = 14, gear = { [16] = mace } }) })
    SlashCmdList.ALTSFOREVER("weights Pia Lux")
    local f = AltsForeverWeightsFrame
    eq(f:IsShown(), true)
    eq(f.roleButton:GetText(), "Caster · Priest, Shaman, Mage, Warlock, Druid")
    local rows = {}
    for _, row in ipairs(f.rows) do rows[row.stat] = row end
    eq(#f.rows, 22)
    eq(rows.crit.label:GetText(), "crit (per 1%)", "the game's word (missing in the fake) and per 1% for ratings")
    eq(rows.rdps.label:GetText(), "Ranged weapon DPS")
    local box = rows.sta.box
    eq(box:GetText(), "0.2")
    eq(rows.int.box:GetText(), "0.55")
    eq(rows.agi.box:GetText(), "0")
    box:SetText("1,5")
    box.scripts.OnEnterPressed(box)
    eq(AltsForeverDB.weights.caster.sta, 1.5, "a comma works as the decimal mark")
    eq(box:GetText(), "1.5")
    box:SetText("lots")
    box.scripts.OnEditFocusLost(box)
    eq(box:GetText(), "1.5", "not a number: put back")
    box:SetText("9")
    -- As in the game, losing focus runs OnEditFocusLost (the fake's ClearFocus doesn't).
    box.ClearFocus = function(self) self.scripts.OnEditFocusLost(self) end
    box.scripts.OnEscapePressed(box)
    eq(AltsForeverDB.weights.caster.sta, 1.5, "Escape cancels")
    eq(box:GetText(), "1.5")
    box:SetText("")
    box.scripts.OnEnterPressed(box)
    eq(AltsForeverDB.weights, nil, "emptied: the default again")
    eq(box:GetText(), "0.2")
    box:SetText("0.0001")
    box.scripts.OnEnterPressed(box) -- then the focus loss its ClearFocus brings
    eq(ns.Weight("caster", "sta"), 0.0001, "kept, not replaced by the rounded value the box shows")
    box.scripts.OnEditFocusLost(box)
    eq(ns.Weight("caster", "sta"), 0.0001, "nor by leaving the box untouched")
    box:SetText("")
    box.scripts.OnEnterPressed(box)
    rows.spi.box:SetText("2")
    rows.spi.box.scripts.OnEnterPressed(rows.spi.box)
    eq(ns.Weight("caster", "spi"), 2)
    f.reset.scripts.OnClick(f.reset)
    eq(ns.Weight("caster", "spi"), 0.6, "reset")
    eq(rows.spi.box:GetText(), "0.6")
    f.roleButton.scripts.OnClick(f.roleButton)
    wow.menuItem("Tank · Paladin").setSelected()
    eq(f.roleButton:GetText(), "Tank · Paladin")
    eq(f.follows:IsShown(), true)
    eq(f.follows:GetText(), "Weights you haven't changed here follow Tank · Warrior.")
    eq(rows.sta.box:GetText(), "1.5")
    SlashCmdList.ALTSFOREVER("weights")
    eq(f.roleButton:GetText(), "Caster · Priest, Shaman, Mage, Warlock, Druid", "/af weights alone: your own role (a mage)")
end)

test("upgrade weights: an Upgrade weights... button under the anvil boxes on the Options page opens the window", function()
    upStart()
    showOptionsPage()
    local f = AltsForeverOptionsPanel
    local b = f.weights
    eq(b:GetText(), "Upgrade weights...")
    local _, rel = b:GetPoint()
    eq(rel.label.text, "Show craftable upgrades when inspecting a player", "under the anvil boxes")
    b.scripts.OnEnter(b)
    assert(GameTooltip.lines[2][1]:find("/af weights", 1, true))
    pickMode("upgrades", "never")
    eq(AltsForeverDB.upgradesOff, true)
    wow.settingsShown = true
    wow.timers = {}
    b.scripts.OnClick(b)
    eq(wow.settingsShown, false, "Options closed first")
    for _, fn in ipairs(wow.timers) do fn() end
    eq(AltsForeverWeightsFrame:IsShown(), true, "opens with upgrades off too: the anvils use the weights")
    eq(AltsForeverWeightsFrame.roleButton:GetText(), "Caster · Priest, Shaman, Mage, Warlock, Druid", "your own role")
end)

-- Weapon and armour skills (a player's request, 2026-11-25) ---------------------------

-- Aldric (the level 24 mage you log in as) has Staves, Wands, Unarmed, Defense and Cloth.
function skMage()
    return { [95] = { "Defense", 100, 120 }, [136] = { "Staves", 80, 120 }, [228] = { "Wands", 120, 120 },
        [162] = { "Unarmed", 1, 120 }, [415] = { "Cloth", 1, 1 } }
end

-- upStart with the skills list the game gives you at login (nil: not ready).
function skStart(chars, skills)
    local ns = wow.load(FILES)
    for id, def in pairs(UP_ITEMS) do wow.item(id, def[1], def[2]) end
    wow.skills = skills
    wow.login({ v = 2, chars = chars or {} })
    return ns
end

function skRunTimers()
    local fns = wow.timers
    wow.timers = {}
    for _, fn in ipairs(fns) do fn() end
end

test("weapon skills are read at login: trained ones with rank and maximum, nothing while the list isn't ready", function()
    local ns = skStart({}, skMage())
    local s = ns.char.skills
    eq(s[136], 80120, "Staves 80/120")
    eq(s[95], 100120, "Defense")
    eq(s[415], 1001, "Cloth")
    eq(s[43], nil, "Swords not trained")
    ns = skStart({}, nil)
    eq(ns.char.skills, nil, "no Defense: the list isn't ready, nothing stored")
    wow.skills = skMage()
    skRunTimers() -- read again 5 s after login
    eq(ns.char.skills[136], 80120)
end)

test("learning a weapon skill is picked up once per burst of skill changes", function()
    local ns = skStart({}, skMage())
    local before = ns.UpgradesVersion()
    wow.skills[43] = { "Swords", 1, 120 }
    wow.fire("SKILL_LINES_CHANGED")
    wow.fire("SKILL_LINES_CHANGED")
    local waiting = 0
    for _, fn in ipairs(wow.timers) do if wow.delays[fn] == 5 then waiting = waiting + 1 end end
    skRunTimers()
    eq(ns.char.skills[43], 1120, "Swords learned")
    assert(ns.UpgradesVersion() > before, "upgrades worked out again")
    before = ns.UpgradesVersion()
    wow.skills[43] = { "Swords", 2, 120 }
    wow.fire("SKILL_LINES_CHANGED")
    skRunTimers()
    eq(ns.char.skills[43], 2120, "the rank is kept current")
    eq(ns.UpgradesVersion(), before, "a rank going up changes no upgrade")
end)

test("a weapon whose skill isn't trained is still listed, greyed as needing training", function()
    upItems()
    local sword = upItem(5090, "Arcane Blade", { class = 2, sub = 7, loc = "INVTYPE_WEAPON", bind = 2,
        stats = { ITEM_MOD_INTELLECT_SHORT = 10 } })
    local staff = upItem(5091, "Arcane Staff", { class = 2, sub = 10, loc = "INVTYPE_2HWEAPON", bind = 2,
        stats = { ITEM_MOD_INTELLECT_SHORT = 10 } })
    local swords = skMage()
    swords[43] = { "Swords", 1, 120 }
    local learned = {}
    for id, v in pairs(swords) do learned[id] = v[2] * 1000 + v[3] end
    skStart({
        ["Mira Swift"] = alt("Mira Swift", "MAGE", { level = 24, gear = {}, skills = learned }),
        ["Old Save"] = alt("Old Save", "MAGE", { level = 24, gear = {} }),
    }, skMage())
    local rows = upHover(5090, sword)
    assert(rows:find("[MAGE]Aldric = One-Hand · ^^^ · empty slot · needs training", 1, true), rows)
    assert(rows:find("[MAGE]Mira Swift = One-Hand · ^^^ · empty slot\n", 1, true)
        or rows:find("[MAGE]Mira Swift = One-Hand · ^^^ · empty slot$"), rows)
    assert(rows:find("[MAGE]Old Save = One-Hand · ^^^ · empty slot", 1, true), rows)
    assert(not rows:find("Old Save = [^\n]*training"), "skills not read yet: the class table decides")
    rows = upHover(5091, staff)
    assert(not rows:find("training", 1, true), rows)
end)

test("armour not trained says so; a level not reached is said instead", function()
    upItems()
    local plate = upItem(5092, "Iron Breastplate", { sub = 4, loc = "INVTYPE_CHEST", level = 35, bind = 2,
        stats = { ITEM_MOD_STRENGTH_SHORT = 10 } })
    local function Skills(plateToo)
        local s = { [95] = 200201, [415] = 1001, [414] = 1001, [413] = 1001, [433] = 1001 }
        if plateToo then s[293] = 1001 end
        return s
    end
    skStart({
        ["Old Guard"] = alt("Old Guard", "WARRIOR", { level = 42, gear = {}, skills = Skills(false) }),
        ["Trained Guard"] = alt("Trained Guard", "WARRIOR", { level = 42, gear = {}, skills = Skills(true) }),
        ["Young Guard"] = alt("Young Guard", "WARRIOR", { level = 37, gear = {}, skills = Skills(false) }),
    }, skMage())
    eq(upHover(5092, plate), "[WARRIOR]Old Guard = Chest · ^^^ · empty slot · needs training\n"
        .. "[WARRIOR]Trained Guard = Chest · ^^^ · empty slot\n"
        .. "[WARRIOR]Young Guard = Chest · ^^^ · empty slot · at level 40")
end)

test("damaged skills are repaired at load", function()
    local ns = skStart({ ["Mira Swift"] = alt("Mira Swift", "MAGE", { skills = { [95] = 1005, x = 3, [43] = "y" } }) }, nil)
    local s = ns.db.chars["Mira Swift"].skills
    eq(s[95], 1005)
    eq(s.x, nil)
    eq(s[43], nil)
end)
