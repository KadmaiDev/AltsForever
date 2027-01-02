-- Tests: professions. Loaded by tests/run.lua, which provides test, eq, wow, FILES and the
-- other shared helpers; helpers defined here are shared with the other files too.
---------------------------------------------------------------------------
-- Professions and recipes

SQUIRREL = 4408 -- Schematic: Mechanical Squirrel

function engineeringWindow(learnedNames)
    local recipes = {}
    local id = 1000
    for _, name in ipairs({ "Mechanical Squirrel", "EZ-Thro Dynamite", "Shadow Goggles", "Rough Dynamite" }) do
        id = id + 1
        recipes[id] = { name = name, learned = learnedNames[name] or false }
    end
    wow.tradeskill.prof, wow.tradeskill.recipes = "Engineering", recipes
    wow.fire("TRADE_SKILL_SHOW")
end

function recipeAlts()
    return { v = 2, chars = {
        ["Brakka"] = alt("Brakka", "HUNTER", { profs = { Engineering = 107 },
            recipes = { Engineering = { ["mechanical squirrel"] = true } } }),
        ["Elowen"] = alt("Elowen", "PRIEST", { profs = { Engineering = 110 },
            recipes = { Engineering = {} } }),
        ["Thessa"] = alt("Thessa", "DRUID", { profs = { Engineering = 60 } }),
        ["Sorrel"] = alt("Sorrel", "WARLOCK", { profs = { Engineering = 200 } }),
        ["Veyla"] = alt("Veyla", "PALADIN", { profs = { Tailoring = 150 } }),
    } }
end

test("profession skills are recorded at login and when they change", function()
    local ns = wow.load(FILES)
    wow.profs = { { "Engineering", 107 }, { "Mining", 99 } }
    wow.login(nil)
    eq(ns.char.profs.Engineering, 107)
    eq(ns.char.profs.Mining, 99)
    wow.profs = { { "Engineering", 108 } }
    wow.fire("SKILL_LINES_CHANGED")
    eq(ns.char.profs.Engineering, 108)
    eq(ns.char.profs.Mining, nil, "dropped professions are removed")
end)

test("opening a profession window records its learned recipes", function()
    local ns = wow.load(FILES)
    wow.profs = { { "Engineering", 107 } }
    wow.login(nil)
    eq(ns.char.recipes, nil, "nothing until a window opens")
    engineeringWindow({ ["Mechanical Squirrel"] = true, ["EZ-Thro Dynamite"] = true })
    local known = ns.char.recipes.Engineering
    eq(known["mechanical squirrel"], true)
    eq(known["ez-thro dynamite"], true, "stored lower-case")
    eq(known["shadow goggles"], nil, "unlearned recipes aren't stored")
end)

test("the recipe list is read once it's ready, not before", function()
    local ns = wow.load(FILES)
    wow.login(nil)
    wow.tradeskill.ready = false
    engineeringWindow({ ["Mechanical Squirrel"] = true })
    eq(ns.char.recipes, nil)
    wow.tradeskill.ready = true
    wow.fire("TRADE_SKILL_LIST_UPDATE")
    eq(ns.char.recipes.Engineering["mechanical squirrel"], true)
end)

test("someone else's linked or guild profession is never recorded", function()
    local ns = wow.load(FILES)
    wow.login(nil)
    wow.tradeskill.linked = true
    engineeringWindow({ ["Mechanical Squirrel"] = true })
    eq(ns.char.recipes, nil)
    wow.tradeskill.linked, wow.tradeskill.guild = false, true
    engineeringWindow({ ["Mechanical Squirrel"] = true })
    eq(ns.char.recipes, nil)
end)

test("learning a recipe adds it, but only to a profession already scanned", function()
    local ns = wow.load(FILES)
    wow.login(nil)
    engineeringWindow({})
    wow.fire("TRADE_SKILL_CLOSE")
    wow.tradeskill.recipes[1003].learned = true -- Shadow Goggles
    wow.fire("NEW_RECIPE_LEARNED", 1003)
    eq(ns.char.recipes.Engineering["shadow goggles"], true)
    wow.tradeskill.recipes[2001] = { name = "Linen Robe", learned = true, prof = "Tailoring" }
    wow.fire("NEW_RECIPE_LEARNED", 2001)
    eq(ns.char.recipes.Tailoring, nil, "a partial list would wrongly say 'not learned'")
end)

-- A Spanish client (a player's report, 2026-11-25): the skill list says "Costura", the
-- profession window and its recipes "Sastrería". Matched by skill line (197).
local function sastreria()
    wow.tradeskill.prof = "Sastrería"
    wow.tradeskill.recipes = {
        [3001] = { name = "Madeja de paño de seda", learned = true, item = 4305 },
        [3002] = { name = "Rueca", learned = false },
    }
    wow.fire("TRADE_SKILL_SHOW")
end

test("a profession the window names differently from the skill list is read under the skill list's name", function()
    local ns = wow.load(FILES)
    wow.profs = { { "Costura", 218, 225, line = 197 }, { "Encantamiento", 100, line = 333 } }
    wow.login(nil)
    local c = ns.char
    wow.tradeskill.line = 197 -- the window's skill line
    sastreria()
    eq(c.recipes["Sastrería"], nil, "not under the window's name")
    eq(c.recipes.Costura["madeja de paño de seda"], true)
    eq(c.crafts.Costura[4305], "madeja de paño de seda")
    eq(c.recipesAt.Costura, 218)
    assert(ns.db.recipeInfo.Costura["madeja de paño de seda"], "recipe facts under the same name")
    eq(ns.ProfKey(c, "Sastrería"), "Costura")
    eq(ns.ProfKey(c, "Encantamiento"), "Encantamiento")
    for _, p in ipairs(ns.AltProfessions(c)) do
        if p.name == "Costura" then eq(p.scanned, true, "the character window's tab has its recipes") end
    end
    -- Learning one, named by the window's name, goes to the same list.
    wow.tradeskill.recipes[3002].learned = true
    wow.fire("NEW_RECIPE_LEARNED", 3002)
    eq(c.recipes.Costura.rueca, true)
end)

test("a differently named profession found by the game's name for its skill line; old copy dropped; tooltips match", function()
    local ns = wow.load(FILES)
    wow.profs = { { "Costura", 218, 225, line = 197 } }
    wow.skillLineNames[197] = "Sastrería" -- no skill line from the window: the game's name for the line
    local text = wow.recipeItem(6000, "Patrón: Rueca", "Sastrería", 200)
    wow.login(nil)
    local c = ns.char
    -- Read under the window's name by 1.12.0.
    c.recipes = { ["Sastrería"] = { ["madeja de paño de seda"] = true } }
    c.crafts = { ["Sastrería"] = { [4305] = "madeja de paño de seda" } }
    c.recipesAt = { ["Sastrería"] = 210 }
    sastreria()
    eq(c.recipes["Sastrería"], nil, "the old copy goes")
    eq(c.crafts["Sastrería"], nil)
    eq(c.recipesAt["Sastrería"], nil)
    eq(c.recipes.Costura["madeja de paño de seda"], true)
    -- The recipe's tooltip says "Requires Sastrería (200)": the character's Costura answers.
    local lines = wow.hover(GameTooltip, 6000, text)
    eq(lines[2][1], "Sastrería (200)")
    eq(lines[3][2], "|cffffd100Can learn|r")
end)

test("cooldowns recorded under the window's name move to the skill list's name, ready or unreadable", function()
    local ns = wow.load(FILES)
    wow.now = NOW
    wow.profs = { { "Costura", 260, 300, line = 197 } }
    wow.login(nil)
    local c = ns.char
    c.recipes = { ["Sastrería"] = { ["paño lunar"] = true, ["tela de hechizo"] = true } }
    c.cooldowns = { ["Sastrería"] = { ["Paño lunar"] = NOW - 3600, ["Tela de hechizo"] = NOW + 7200 } }
    wow.tradeskill.prof, wow.tradeskill.line = "Sastrería", 197
    wow.tradeskill.recipes = {
        [3101] = { name = "Paño lunar", learned = true }, -- ready: the game gives no cooldown
        [3102] = { name = "Tela de hechizo", learned = true, cd = "?" }, -- unreadable now
    }
    wow.fire("TRADE_SKILL_SHOW")
    eq(c.cooldowns["Sastrería"], nil, "nothing left under the window's name")
    eq(c.cooldowns.Costura["Paño lunar"], NOW - 3600, "still ready")
    eq(c.cooldowns.Costura["Tela de hechizo"], NOW + 7200, "kept while unreadable")
end)

-- An alt synced from a client in another language (issue #67, 2027-01-01): their professions
-- and recipes are saved in theirs. The game names a recipe's ID in this client's language.
local function germanAlts(data, mine)
    local ns = wow.load(FILES)
    wow.profs = mine or { { "Cooking", 20, line = 185 } }
    wow.spellNames[99001] = "Filigreed Shadow Leggings"
    wow.spellNames[99002] = "Runed Shadow Robe"
    wow.spellNames[17561] = "Transmute: Earth to Water"
    wow.spellNames[17563] = "Transmute: Undeath to Water"
    wow.spellNames[13898] = "Enchant Weapon - Fiery Weapon"
    wow.login({ v = 2, chars = data.chars, recipeInfo = data.info,
        profArt = { Schneiderei = "197;", Alchemie = "171;", Verzauberkunst = "333;",
            Tailoring = "197;", Alchemy = "171;", Enchanting = "333;" } })
    return ns
end

-- What the recipe item's tooltip says of a character, without the colour codes.
local function recipeSays(who, id, name, prof, req, made)
    local text = wow.recipeItem(id, name, prof, req)
    for _, l in ipairs(wow.hover(GameTooltip, id, text, made and ("|Hitem:" .. made .. "|h[x]|h"))) do
        if l[1]:find(who, 1, true) then return (l[2]:gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", "")) end
    end
end

test("recipe tooltip: an alt from a client in another language is known by the recipe's ID", function()
    germanAlts({ chars = {
        Greta = alt("Greta", "MAGE", { profs = { Schneiderei = 220, Verzauberkunst = 270 },
            recipes = { Schneiderei = { ["filigrane schattengamaschen"] = 1 }, Verzauberkunst = { ["waffe - feurige waffe"] = true } },
            crafts = { Schneiderei = { [253943] = "filigrane schattengamaschen" }, Verzauberkunst = {} } }),
        Hilde = alt("Hilde", "MAGE", { profs = { Schneiderei = 220 },
            recipes = { Schneiderei = { ["runenverzierte schattenrobe"] = 1 } }, crafts = { Schneiderei = { [253950] = "runenverzierte schattenrobe" } } }),
    }, info = {
        Schneiderei = { ["filigrane schattengamaschen"] = "230;Filigrane Schattengamaschen;,4305:2;99001;5;6",
            ["runenverzierte schattenrobe"] = "230;Runenverzierte Schattenrobe;;99002" },
        Verzauberkunst = { ["waffe - feurige waffe"] = "290;Waffe - Feurige Waffe;;13898" },
    } })
    local leggings = { 6000, "Pattern: Filigreed Shadow Leggings", "Tailoring", 200, 253943 }
    eq(recipeSays("Greta", unpack(leggings)), "Known")
    eq(recipeSays("Hilde", unpack(leggings)), "Can learn", "a German alt who doesn't have it still can")
    eq(recipeSays("Greta", 6001, "Pattern: Runed Shadow Robe", "Tailoring", 200, 253950), "Can learn")
    eq(recipeSays("Hilde", 6001, "Pattern: Runed Shadow Robe", "Tailoring", 200, 253950), "Known")
    eq(recipeSays("Greta", 6001, "Pattern: Runed Shadow Robe", "Tailoring", 225, 253950), "Can learn", "the tooltip is remembered per item")
    eq(recipeSays("Greta", 6002, "Formula: Enchant Weapon - Fiery Weapon", "Enchanting", 265), "Known", "an enchant makes no item")
end)

test("recipe tooltip: two transmutes for one item are told apart in any language; the colon isn't in the recipe's item", function()
    local ns = germanAlts({ chars = {
        Greta = alt("Greta", "MAGE", { profs = { Alchemie = 280 },
            recipes = { Alchemie = { ["transmutieren: erde in wasser"] = 1 } }, crafts = { Alchemie = { [7080] = "transmutieren: erde in wasser" } } }),
        Mary = alt("Mary", "MAGE", { profs = { Alchemy = 280 },
            recipes = { Alchemy = { ["transmute: undeath to water"] = 1 } }, crafts = { Alchemy = { [7080] = "transmute: undeath to water" } } }),
        Nell = alt("Nell", "MAGE", { profs = { Alchemy = 280 }, -- saved before recipe IDs were
            recipes = { Alchemy = { ["transmute: earth to water"] = 1 } }, crafts = { Alchemy = { [7080] = "transmute: earth to water" } } }),
    }, info = {
        Alchemie = { ["transmutieren: erde in wasser"] = "300;Transmutieren: Erde in Wasser;;17561" },
        Alchemy = { ["transmute: undeath to water"] = "300;Transmute: Undeath to Water;;17563",
            ["transmute: earth to water"] = "300;Transmute: Earth to Water;" },
    } })
    local earth = { 6010, "Recipe: Transmute Earth to Water", "Alchemy", 275, 7080 }
    local undeath = { 6011, "Recipe: Transmute Undeath to Water", "Alchemy", 275, 7080 }
    eq(recipeSays("Greta", unpack(earth)), "Known")
    eq(recipeSays("Greta", unpack(undeath)), "Can learn", "the other transmute makes the same item")
    eq(recipeSays("Mary", unpack(earth)), "Can learn")
    eq(recipeSays("Mary", unpack(undeath)), "Known")
    eq(recipeSays("Nell", unpack(earth)), "Known")
    eq(recipeSays("Nell", unpack(undeath)), "Can learn", "no ID, this client's language: the name decides, not the item")
    -- A recipe learnt since counts at the next look.
    ns.db.chars.Greta.recipes.Alchemie["transmutieren: untod in wasser"] = 1
    ns.db.recipeInfo.Alchemie["transmutieren: untod in wasser"] = "300;Transmutieren: Untod in Wasser;;17563"
    ns.InvalidateCache()
    eq(recipeSays("Greta", unpack(undeath)), "Known")
end)

-- Alchemy is "Alquimia" in Spanish and in Portuguese: one list, two names for a recipe.
test("recipe tooltip: two languages with one name for the profession", function()
    local ns = germanAlts({ chars = {
        Ines = alt("Ines", "MAGE", { profs = { Alquimia = 280 }, recipes = { Alquimia = { ["transmutar: tierra en agua"] = 1 } } }),
        Joana = alt("Joana", "MAGE", { profs = { Alquimia = 280 }, recipes = { Alquimia = { ["transmutar: terra em agua"] = 1 } } }),
        Katia = alt("Katia", "MAGE", { profs = { Alquimia = 280 }, recipes = { Alquimia = {} } }),
    }, info = { Alquimia = { ["transmutar: tierra en agua"] = "300;Transmutar: Tierra en agua;;17561",
        ["transmutar: terra em agua"] = "300;Transmutar: Terra em agua;;17561" } } })
    ns.db.profArt.Alquimia = "171;"
    local earth = { 6010, "Recipe: Transmute Earth to Water", "Alchemy", 275, 7080 }
    eq(recipeSays("Ines", unpack(earth)), "Known")
    eq(recipeSays("Joana", unpack(earth)), "Known")
    eq(recipeSays("Katia", unpack(earth)), "Can learn")
end)

test("recipe tooltip: another language's recipe the game can't name here goes by the item it makes", function()
    germanAlts({ chars = {
        Greta = alt("Greta", "MAGE", { profs = { Schneiderei = 220 }, -- no IDs, or an ID without a name
            recipes = { Schneiderei = { ["filigrane schattengamaschen"] = 1, ["seidenrobe"] = 1, ["alte robe"] = 1 } },
            crafts = { Schneiderei = { [253943] = "filigrane schattengamaschen", [4313] = "seidenrobe", [4314] = true, [4315] = "vergessen" } } }),
    }, info = { Schneiderei = { ["filigrane schattengamaschen"] = "230;Filigrane Schattengamaschen;", ["seidenrobe"] = "230;Seidenrobe;;77777" } } })
    eq(recipeSays("Greta", 6000, "Pattern: Filigreed Shadow Leggings", "Tailoring", 200, 253943), "Known")
    eq(recipeSays("Greta", 6001, "Pattern: Silk Robe", "Tailoring", 200, 4313), "Known")
    eq(recipeSays("Greta", 6002, "Pattern: Old Robe", "Tailoring", 200, 4314), "Can learn", "no recipe name kept with the item")
    eq(recipeSays("Greta", 6003, "Pattern: Lost Robe", "Tailoring", 200, 4315), "Can learn", "a recipe they no longer have")
    eq(recipeSays("Greta", 6004, "Pattern: New Robe", "Tailoring", 200, 4399), "Can learn")
    eq(recipeSays("Greta", 6005, "Pattern: Linkless Robe", "Tailoring", 200), "Can learn")
    wow.spellNames[77777] = wow.SECRET -- a name that can't be read is no name
    eq(recipeSays("Greta", 6001, "Pattern: Silk Robe", "Tailoring", 200, 4313), "Known")
    wow.spellNames[77777] = "Silk Gown" -- the game names theirs: another recipe for the same item
    eq(recipeSays("Greta", 6001, "Pattern: Silk Robe", "Tailoring", 200, 4313), "Can learn")
    eq(recipeSays("Greta", 6006, "Pattern: Silk Gown", "Tailoring", 200, 4313), "Known")
end)

test("recipe tooltip: the item a recipe makes is taken up once its tooltip has it", function()
    local ns = germanAlts({ chars = {
        Greta = alt("Greta", "MAGE", { profs = { Schneiderei = 220 }, recipes = { Schneiderei = { ["seidenrobe"] = 1 } },
            crafts = { Schneiderei = { [4313] = "seidenrobe" } } }),
    }, info = { Schneiderei = { ["seidenrobe"] = "230;Seidenrobe;" } } })
    eq(recipeSays("Greta", 6001, "Pattern: Silk Robe", "Tailoring", 200), "Can learn", "no link yet")
    eq(recipeSays("Greta", 6001, "Pattern: Silk Robe", "Tailoring", 200, 4313), "Known", "at the very next look")
end)

test("recipe tooltip: an item two recipes make proves neither (peer review, 2027-01-02)", function()
    for _, id in ipairs({ "", ";77777" }) do -- no recipe ID, or one the game can't name
        germanAlts({ chars = {
            Greta = alt("Greta", "MAGE", { profs = { Alchemie = 280 }, recipes = { Alchemie = { ["transmutieren: erde in wasser"] = 1, ["eisen in gold"] = 1 } },
                crafts = { Alchemie = { [7080] = "transmutieren: erde in wasser", [3577] = "eisen in gold" } } }),
        }, info = { Alchemie = { ["transmutieren: erde in wasser"] = "300;Transmutieren: Erde in Wasser;" .. id, ["eisen in gold"] = "300;Eisen in Gold;" .. id } } })
        eq(recipeSays("Greta", 6011, "Recipe: Transmute Undeath to Water", "Alchemy", 275, 7080), "Can learn")
        eq(recipeSays("Greta", 6012, "Recipe: Transmute Iron to Gold", "Alchemy", 225, 3577), "Known", "only one makes Gold Bars")
    end
end)

test("recipe tooltip: a recipe's name the game gives late counts at the next look, recipes unchanged", function()
    germanAlts({ chars = {
        Greta = alt("Greta", "MAGE", { profs = { Verzauberkunst = 270 }, recipes = { Verzauberkunst = { ["waffe - feurige waffe"] = true } } }),
    }, info = { Verzauberkunst = { ["waffe - feurige waffe"] = "290;Waffe - Feurige Waffe;;13898" } } })
    local fiery = { 6002, "Formula: Enchant Weapon - Fiery Weapon", "Enchanting", 265 }
    wow.spellNames[13898] = nil
    eq(recipeSays("Greta", 6003, "Formula: Enchant Boots - Speed", "Enchanting", 225), "Can learn")
    eq(recipeSays("Greta", unpack(fiery)), "Can learn", "the game has no name yet")
    wow.spellNames[13898] = "Enchant Weapon - Fiery Weapon"
    eq(recipeSays("Greta", unpack(fiery)), "Known", "the same item again")
    germanAlts({ chars = {
        Greta = alt("Greta", "MAGE", { profs = { Verzauberkunst = 270 }, recipes = { Verzauberkunst = { ["waffe - feurige waffe"] = true } } }),
    }, info = { Verzauberkunst = { ["waffe - feurige waffe"] = "290;Waffe - Feurige Waffe;;13898" } } })
    wow.spellNames[13898] = nil
    eq(recipeSays("Greta", 6003, "Formula: Enchant Boots - Speed", "Enchanting", 225), "Can learn")
    wow.spellNames[13898] = "Enchant Weapon - Fiery Weapon"
    eq(recipeSays("Greta", unpack(fiery)), "Known", "its first look, after another's")
end)

-- A Spanish client reads its own Alquimia; the Portuguese alt's has the same name.
test("reading a profession keeps the recipes of an alt from another language that calls it the same", function()
    local ns = germanAlts({ chars = {
        Joana = alt("Joana", "MAGE", { profs = { Alquimia = 280 },
            recipes = { Alquimia = { ["transmutar: terra em agua"] = 1, ["elixir antigo"] = 1, ["armadura de couro"] = 1 } },
            crafts = { Alquimia = { [7080] = "transmutar: terra em agua", [2302] = "armadura de couro" } } }),
    }, info = { Alquimia = { ["transmutar: terra em agua"] = "300;Transmutar: Terra em agua;;17561",
        ["elixir antigo"] = "200;Elixir antigo;;17600", ["armadura de couro"] = "60;Armadura de couro;;2160" } } },
        { { "Alquimia", 280, 300, line = 171 } })
    ns.db.profArt.Alquimia = "171;"
    wow.spellNames[17561] = "Transmutar: Tierra en agua"
    wow.tradeskill.prof = "Alquimia"
    wow.tradeskill.recipes = {
        [17561] = { name = "Transmutar: Tierra en agua", learned = false, item = 7080 }, -- not learned here
        [17600] = { name = "Elixir viejo", learned = true, item = 9000 },
        [2160] = { name = "Armadura de cuero", learned = false, prof = "Peleteria" }, -- a stray in the list
    }
    wow.fire("TRADE_SKILL_SHOW")
    local joana = ns.db.chars.Joana
    eq(ns.char.recipes.Alquimia["elixir viejo"], true, "the scan was made")
    eq(joana.recipes.Alquimia["transmutar: terra em agua"], 1)
    eq(joana.recipes.Alquimia["elixir antigo"], 1)
    eq(joana.crafts.Alquimia[7080], "transmutar: terra em agua")
    assert(ns.db.recipeInfo.Alquimia["transmutar: terra em agua"], "and its facts")
    eq(joana.recipes.Alquimia["armadura de couro"], nil, "another profession's still goes")
    eq(joana.crafts.Alquimia[2302], nil)
    eq(ns.db.recipeInfo.Alquimia["armadura de couro"], nil)
    eq(recipeSays("Joana", 6010, "Receta: Transmutar Tierra en agua", "Alquimia", 275, 7080), "Known")
end)

test("recipe tooltip: only characters with the profession, you first, then by status", function()
    wow.load(FILES)
    wow.profs = { { "Engineering", 80 } }
    local text = wow.recipeItem(SQUIRREL, "Schematic: Mechanical Squirrel", "Engineering", 75)
    wow.login(recipeAlts())
    local lines = wow.hover(GameTooltip, SQUIRREL, text)
    eq(lines[1][1], " ")
    eq(lines[2][1], "Engineering (75)")
    eq(lines[3][1], "[MAGE]Aldric"); eq(lines[3][2], "|cff9d9d9dNot scanned|r")
    eq(lines[4][1], "[HUNTER]Brakka"); eq(lines[4][2], "|cff20ff20Known|r")
    eq(lines[5][1], "[PRIEST]Elowen"); eq(lines[5][2], "|cffffd100Can learn|r")
    eq(lines[6][1], "[DRUID]Thessa"); eq(lines[6][2], "|cffff2020Needs 75 (60)|r")
    eq(lines[7][1], "[WARLOCK]Sorrel"); eq(lines[7][2], "|cff9d9d9dNot scanned|r")
    eq(#lines, 7, "Veyla has no Engineering, so she is left out")
end)

test("recipe tooltip: reads the recipe's own requirement, not the crafted item's", function()
    wow.load(FILES)
    wow.profs = { { "Engineering", 107 } }
    local text = wow.recipeItem(5000, "Schematic: Shadow Goggles", "Engineering", 120, 115)
    wow.login(nil)
    local lines = wow.hover(GameTooltip, 5000, text)
    eq(lines[2][1], "Engineering (120)")
    eq(lines[3][2], "|cffff2020Needs 120 (107)|r")
end)

test("recipe tooltip: a recipe first hovered before it loads gets its lines once it has", function()
    wow.load(FILES)
    wow.profs = { { "Engineering", 107 } }
    local text = wow.recipeItem(5000, "Schematic: Shadow Goggles", "Engineering", 120, 115)
    wow.login(nil)
    wow.uncached[5000] = true
    eq(#wow.hover(GameTooltip, 5000, { "Retrieving item information" }), 0)
    wow.uncached[5000] = nil
    local lines = wow.hover(GameTooltip, 5000, text)
    eq(lines[2] and lines[2][1], "Engineering (120)", "not remembered as no recipe")
end)

test("recipe tooltip: a loaded recipe whose lines are still arriving is read again once they have", function()
    wow.load(FILES)
    wow.profs = { { "Engineering", 107 } }
    local text = wow.recipeItem(5000, "Schematic: Shadow Goggles", "Engineering", 120, 115)
    wow.login(nil)
    -- The item is cached, but only its name line has come so far.
    eq(#wow.hover(GameTooltip, 5000, { "Schematic: Shadow Goggles" }), 0)
    local lines = wow.hover(GameTooltip, 5000, text)
    eq(lines[2] and lines[2][1], "Engineering (120)", "not remembered as no recipe")
end)

test("recipe tooltip: names match regardless of capitalisation", function()
    wow.load(FILES)
    wow.profs = { { "Engineering", 107 } }
    local text = wow.recipeItem(5001, "Schematic: Ez-Thro Dynamite", "Engineering", 100)
    wow.login(nil)
    engineeringWindow({ ["EZ-Thro Dynamite"] = true })
    eq(wow.hover(GameTooltip, 5001, text)[3][2], "|cff20ff20Known|r")
end)

test("recipe tooltip: the name is cut at the first colon, ASCII or full-width (Chinese clients)", function()
    local ns = wow.load(FILES)
    wow.profs = { { "Engineering", 107 } }
    local FW = "\239\188\154" -- "："
    local SCHEMATIC = "\229\155\190\231\186\184" -- a Chinese word for the prefix
    local a = wow.recipeItem(5101, SCHEMATIC .. FW .. "Mechanical Squirrel", "Engineering", 100)
    local b = wow.recipeItem(5102, SCHEMATIC .. FW .. "Gnome: Mk II", "Engineering", 100)
    local c = wow.recipeItem(5103, "Schematic: Arc" .. FW .. "Light", "Engineering", 100)
    wow.login(nil)
    ns.char.recipes = { Engineering = { ["mechanical squirrel"] = true, ["gnome: mk ii"] = true, ["arc" .. FW .. "light"] = true } }
    eq(wow.hover(GameTooltip, 5101, a)[3][2], "|cff20ff20Known|r", "full-width colon")
    eq(wow.hover(GameTooltip, 5102, b)[3][2], "|cff20ff20Known|r", "the full-width one comes first")
    eq(wow.hover(GameTooltip, 5103, c)[3][2], "|cff20ff20Known|r", "the ASCII one comes first")
end)

test("recipe tooltip: works on clients that number the placeholders (as German ones do)", function()
    -- A German client's is "Benötigt %1$s (%2$d)".
    wow.strings = { ITEM_MIN_SKILL = "Requires %1$s (%2$d)" }
    local ns = wow.load(FILES)
    wow.profs = { { "Engineering", 107 } }
    local text = wow.recipeItem(5104, "Schematic: Mechanical Squirrel", "Engineering", 100)
    wow.login(nil)
    ns.char.recipes = { Engineering = { ["mechanical squirrel"] = true } }
    eq(wow.hover(GameTooltip, 5104, text)[3][2], "|cff20ff20Known|r")
end)

test("game format strings as patterns: numbered, swapped, punctuation, and the English fallback", function()
    local ns = wow.load(FILES)
    local p, at = ns.ArgPattern("Benötigt %1$s (%2$d)")
    eq(select(1, ns.MatchArgs("Benötigt Alchimie (50)", p, at)), "Alchimie")
    eq(select(2, ns.MatchArgs("Benötigt Alchimie (50)", p, at)), "50")
    -- Another order: the arguments still come back as the format string numbers them.
    p, at = ns.ArgPattern("%2$d points of %1$s required.")
    local prof, skill = ns.MatchArgs("75 points of Tailoring required.", p, at)
    eq(prof, "Tailoring")
    eq(skill, "75")
    eq(ns.MatchArgs("75 points of Tailoring required!", p, at), nil, "the full stop is the full stop")
    -- Full-width brackets (Chinese clients) are plain text to a pattern.
    p, at = ns.ArgPattern("需要%s（%d）")
    prof, skill = ns.MatchArgs("需要裁缝（150）", p, at)
    eq(prof, "裁缝")
    eq(skill, "150")
    -- A game string missing an argument: the English one instead.
    ITEM_MIN_SKILL_TEST = "Requires %s"
    p, at = ns.GamePattern("ITEM_MIN_SKILL_TEST", "Requires %s (%d)", 2)
    ITEM_MIN_SKILL_TEST = nil
    prof, skill = ns.MatchArgs("Requires Engineering (100)", p, at)
    eq(prof, "Engineering")
    eq(skill, "100")
    p = ns.GamePattern("NO_SUCH_STRING_TEST", "Classes: %s", 1)
    eq(("Classes: Mage, Priest"):match(p), "Mage, Priest")
end)

test("recipe tooltip: works on clients that write the skill before the profession", function()
    wow.strings = { ITEM_MIN_SKILL = "%2$d in %1$s required" }
    local ns = wow.load(FILES)
    wow.profs = { { "Engineering", 107 } }
    local text = wow.recipeItem(5104, "Schematic: Mechanical Squirrel", "Engineering", 100)
    text[#text] = "100 in Engineering required"
    wow.login(nil)
    ns.char.recipes = { Engineering = { ["mechanical squirrel"] = true } }
    -- Read the other way round, the profession would be "100": no Known.
    eq(wow.hover(GameTooltip, 5104, text)[3][2], "|cff20ff20Known|r")
end)

test("recipe tooltip: updates when you learn the recipe", function()
    wow.load(FILES)
    wow.profs = { { "Engineering", 107 } }
    local text = wow.recipeItem(SQUIRREL, "Schematic: Mechanical Squirrel", "Engineering", 75)
    wow.login(nil)
    engineeringWindow({})
    eq(wow.hover(GameTooltip, SQUIRREL, text)[3][2], "|cffffd100Can learn|r")
    wow.tradeskill.recipes[1001].learned = true
    wow.fire("NEW_RECIPE_LEARNED", 1001)
    eq(wow.hover(GameTooltip, SQUIRREL, text)[3][2], "|cff20ff20Known|r")
end)

test("recipe tooltip: nothing for non-recipes or when nobody has the profession", function()
    wow.load(FILES)
    wow.login(nil)
    eq(#wow.hover(GameTooltip, 100, { "Linen Cloth" }), 0)
    local text = wow.recipeItem(SQUIRREL, "Schematic: Mechanical Squirrel", "Engineering", 75)
    eq(#wow.hover(GameTooltip, SQUIRREL, text), 0)
end)

-- Peer review, 2026-12-22: a recipe the game couldn't describe yet read as another
-- profession's, and was removed from every character.
test("a recipe list only partly readable adds what it can and takes nothing away until it's whole", function()
    local ns = wow.load(FILES)
    wow.profs = { { "Engineering", 107 } }
    local saved = recipeAlts()
    saved.chars.Brakka.recipes.Engineering["shadow goggles"] = true
    wow.login(saved)
    engineeringWindow({ ["Mechanical Squirrel"] = true, ["EZ-Thro Dynamite"] = true })
    local mine, brakka = ns.char.recipes.Engineering, ns.db.chars.Brakka.recipes.Engineering
    ns.char.cooldowns = { Engineering = { ["EZ-Thro Dynamite"] = time() + 90000 } }
    wow.fire("TRADE_SKILL_CLOSE")
    -- Next time one recipe has no details yet, another no profession, and a new one is known.
    local real, realProf = C_TradeSkillUI.GetRecipeInfo, C_TradeSkillUI.GetProfessionInfoByRecipeID
    local function part(id)
        local r = real(id)
        if r and r.name == "EZ-Thro Dynamite" then return nil end
        return r
    end
    C_TradeSkillUI.GetRecipeInfo = part
    C_TradeSkillUI.GetProfessionInfoByRecipeID = function(id)
        if real(id).name == "Shadow Goggles" then return nil end
        return realProf(id)
    end
    engineeringWindow({ ["Mechanical Squirrel"] = true, ["EZ-Thro Dynamite"] = true, ["Rough Dynamite"] = true })
    eq(mine["rough dynamite"], true, "what can be read is added")
    eq(mine["ez-thro dynamite"], true, "yours kept")
    eq(brakka["shadow goggles"], true, "an alt's kept")
    assert(ns.char.cooldowns.Engineering["EZ-Thro Dynamite"], "and its countdown")
    -- The whole list: read in full, without opening the window again.
    C_TradeSkillUI.GetRecipeInfo, C_TradeSkillUI.GetProfessionInfoByRecipeID = real, realProf
    for id, r in pairs(wow.tradeskill.recipes) do
        if r.name == "EZ-Thro Dynamite" then r.learned = false end
        if r.name == "Shadow Goggles" then r.prof = "Tailoring" end
    end
    wow.fire("TRADE_SKILL_LIST_UPDATE")
    eq(ns.char.recipes.Engineering["ez-thro dynamite"], nil, "unlearned: goes now")
    eq(brakka["shadow goggles"], nil, "really another profession's: goes now")
end)

test("a profession first read in part tells nobody they can learn what's unread, until it's whole", function()
    local ns = wow.load(FILES)
    local text = wow.recipeItem(SQUIRREL, "Schematic: Mechanical Squirrel", "Engineering", 75)
    wow.profs = { { "Engineering", 107 } }
    wow.login(nil)
    local real = C_TradeSkillUI.GetRecipeInfo
    C_TradeSkillUI.GetRecipeInfo = function(id)
        local r = real(id)
        if r and r.name == "Mechanical Squirrel" then return nil end
        return r
    end
    engineeringWindow({ ["Mechanical Squirrel"] = true, ["Rough Dynamite"] = true })
    eq(ns.char.recipes.Engineering["rough dynamite"], true)
    local function line()
        return wow.hover(GameTooltip, SQUIRREL, text)[3][2]
    end
    -- Closed before the rest could be read: the same after a login.
    wow.fire("TRADE_SKILL_CLOSE")
    assert(line():find("Not scanned", 1, true), line())
    wow.fire("TRADE_SKILL_SHOW")
    assert(line():find("Not scanned", 1, true), line())
    C_TradeSkillUI.GetRecipeInfo = real
    wow.fire("TRADE_SKILL_LIST_UPDATE")
    assert(line():find("Known", 1, true), line())
    eq(ns.char.recipesAt.Engineering, 107)
end)
