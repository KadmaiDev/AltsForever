-- Tests: the character window (Recipes.lua's frame with Sheets.lua's pages): Character,
-- Reputation and Skills tabs, then one per profession. Loaded by tests/run.lua.

-- The list rows of a Skills or Reputation page as text: "# Heading", "Name = bar text".
-- A row bar's colour: the game's bar tints its fill; the plain one is a StatusBar.
function barTint(bar)
    return bar.game and bar.Fill.tint or bar.barColour
end

function sheetRows(page)
    local out = {}
    for _, row in ipairs(page.list.rows) do
        if row:IsShown() then
            if row.headText:IsShown() then
                out[#out + 1] = "# " .. row.headText:GetText()
            else
                local text = row.label:GetText()
                if row.bar:IsShown() then text = text .. " = " .. tostring(row.bar.text:GetText()) end
                if row.count:IsShown() then text = text .. " = " .. tostring(row.count:GetText()) end
                out[#out + 1] = text
            end
        end
    end
    return table.concat(out, " | ")
end

-- Whether a side tab is the one picked (the shared template, or our stand-in for it).
function tabOn(tab)
    if tab.selectedTex then return tab.selectedTex:IsShown() == true end
    return tab:GetChecked() == true
end

function cwChars()
    return {
        ["Vesp Ash"] = alt("Vesp Ash", "PALADIN", { level = 44, xp = 500, xpMax = 1000, money = 123456,
            profs = { Blacksmithing = 210, Mining = 197, Cooking = 75 }, profMax = { Blacksmithing = 225, Mining = 225, Cooking = 150 },
            prof1 = "Blacksmithing", prof2 = "Mining", reps = { [68] = 3500, [76] = 42999, [530] = -4000 },
            skills = { [95] = 200220, [54] = 180220, [160] = 210220, [415] = 1001, [414] = 1001, [413] = 1001, [433] = 1001 },
            ilvl = 35, dura = 80, zone = "Undercity", updated = 1000 }),
        ["Tarn Moon"] = alt("Tarn Moon", "DRUID", { level = 12 }),
    }
end

function cwStart()
    local ns = wow.load(FILES)
    wow.skills = skMage()
    local saved = { v = 2, chars = cwChars(), factions = { [68] = "Undercity", [76] = "Orgrimmar", [530] = "Darkspear Trolls" } }
    wow.login(saved)
    return ns
end

test("the Skills page lists professions, weapon skills and armour as the game's Skills tab does", function()
    local ns = cwStart()
    local sections = ns.SkillSections(ns.db.chars["Vesp Ash"])
    local names = {}
    for _, s in ipairs(sections) do names[#names + 1] = s.name .. " (" .. #s.rows .. ")" end
    eq(table.concat(names, ", "), "Professions (2), Secondary professions (1), Weapon skills (8), Armor proficiencies (5)")
    local f
    ns.ShowCharacter("Vesp Ash", "skills")
    f = AltsForeverCharacterFrame
    eq(f:IsShown(), true)
    eq(f.titleText, "Skills")
    local page = ns.CharacterPage("skills")
    eq(page:IsShown(), true)
    eq(f.profPage:IsShown(), false, "the professions page is out of the way")
    eq(sheetRows(page), "# Professions | Blacksmithing = 210 / 225 | Mining = 197 / 225 | # Secondary professions | Cooking = 75 / 150"
        .. " | # Weapon skills | Defense = 200 / 220 | One-Handed Maces = 180 / 220 | Two-Handed Maces = 210 / 220"
        .. " | One-Handed Axes = |cff9d9d9dNot trained|r | One-Handed Swords = |cff9d9d9dNot trained|r"
        .. " | Polearms = |cff9d9d9dNot trained|r | Two-Handed Axes = |cff9d9d9dNot trained|r | Two-Handed Swords = |cff9d9d9dNot trained|r"
        .. " | # Armor proficiencies", "15 rows fit; the armour comes on the next page")
end)

test("the Skills page: headings fold away, the list scrolls, untrained armour says when it comes", function()
    local ns = cwStart()
    ns.db.chars["Vesp Ash"].level = 38
    ns.ShowCharacter("Vesp Ash", "skills")
    local page = ns.CharacterPage("skills")
    local list = page.list
    local first = list.rows[1]
    first.scripts.OnClick(first) -- fold Professions
    assert(sheetRows(page):find("^# Professions | # Secondary professions"), sheetRows(page))
    list.scripts.OnMouseWheel(list, -1)
    assert(sheetRows(page):find("Plate = |cff9d9d9dat level 40|r", 1, true), sheetRows(page))
    list.scripts.OnMouseWheel(list, 1) -- back to the top
    first.scripts.OnClick(first)
    ns.db.chars["Vesp Ash"].level = 44
    ns.ShowCharacter("Vesp Ash", "skills", nil, true)
    eq(list.down:IsShown(), true, "more rows than fit: the page arrows show")
    list.scripts.OnMouseWheel(list, -1)
    list.scripts.OnMouseWheel(list, -1)
    eq(list.offset, 5, "as far as the last row")
    assert(sheetRows(page):find("Plate = |cff9d9d9dNot trained|r$"), sheetRows(page))
    -- Hovering a weapon skill says how far behind it is; an untrained one, where to learn it.
    for _, row in ipairs(list.rows) do
        if row:IsShown() and row.label:GetText() == "One-Handed Maces" then row.scripts.OnEnter(row) end
    end
    local lines = {}
    for _, l in ipairs(GameTooltip.lines) do lines[#lines + 1] = l[1] end
    eq(table.concat(lines, " | "), "One-Handed Maces | 180 / 220 | 40 below the most for their level")
end)

-- A player's request (2026-11-28): a profession not being levelled, left out of skill-up hints.
function skillRow(page, name)
    for _, row in ipairs(page.list.rows) do
        if row:IsShown() and row.label:IsShown() and row.label:GetText() == name then return row end
    end
end

test("the Skills page has a levelling tick on each profession, the same as the character menu's", function()
    local ns = cwStart()
    ns.ShowCharacter("Vesp Ash", "skills")
    local page = ns.CharacterPage("skills")
    local cooking = skillRow(page, "Cooking")
    eq(cooking.check:IsShown(), true); eq(cooking.check:GetChecked(), true)
    eq(skillRow(page, "Defense").check:IsShown(), false, "weapon skills have none")
    eq(page.list.rows[1].check:IsShown(), false, "nor headings")
    cooking.check.scripts.OnEnter(cooking.check)
    eq(GameTooltip.lines[2][1], "Being levelled: shown in skill-up hints. Untick to leave it out.")
    -- Unticked (the game ticks the box before OnClick).
    cooking.check:SetChecked(false)
    cooking.check.scripts.OnClick(cooking.check)
    local c = ns.db.chars["Vesp Ash"]
    eq(c.notLevelling.Cooking, true)
    assert(sheetRows(page):find("Cooking = 75 / 150  (not levelling)", 1, true), sheetRows(page))
    cooking = skillRow(page, "Cooking")
    eq(cooking.check:GetChecked(), false, "the page was filled again")
    eq(barTint(cooking.bar)[1], 0.35, "greyed")
    cooking.check.scripts.OnEnter(cooking.check)
    eq(GameTooltip.lines[2][1], "Not being levelled: left out of skill-up hints. Tick to bring it back.")
    -- The character menu agrees, and ticking there shows here.
    ns.ShowCharacterMenu(UIParent, "Vesp Ash")
    local item
    for _, it in ipairs(wow.menuItem("Skill-ups").items) do if it.text == "Cooking" then item = it end end
    eq(item.isSelected(), false)
    item.setSelected()
    eq(c.notLevelling, nil)
    eq(skillRow(page, "Cooking").check:GetChecked(), true)
    assert(sheetRows(page):find("Cooking = 75 / 150 |", 1, true), sheetRows(page))
end)

-- Owner's screenshots, 2026-11-28: the bars as the game's own Reputation window draws them.
test("Skills and Reputation bars are the game's own, the fill cut to the share; without it, plain ones", function()
    local ns = cwStart()
    ns.ShowCharacter("Vesp Ash", "reputation")
    local page = ns.CharacterPage("reputation")
    local bar
    for _, row in ipairs(page.list.rows) do
        if row:IsShown() and row.label:GetText() == "Undercity" then bar = row.bar end
    end
    eq(bar.template, "ColoredProgressBarTemplate")
    eq(bar.game, true)
    eq(bar.fillPercent, 500 / 6000, "Friendly 500 of 6000")
    eq(bar.text.point[5], 0, "its text in the bar's middle")
    eq(bar.Text:GetText(), "Friendly  500 / 6000")
    -- A client without the template: our plain bar.
    ns = wow.load(FILES)
    wow.missingTemplates["ColoredProgressBarTemplate"] = true
    wow.skills = skMage()
    wow.login({ v = 2, chars = cwChars(), factions = { [68] = "Undercity" } })
    ns.ShowCharacter("Vesp Ash", "reputation")
    page = ns.CharacterPage("reputation")
    bar = page.list.rows[1].bar
    eq(bar.game, nil); eq(bar.kind, "StatusBar")
    assert(sheetRows(page):find("Undercity = Friendly  500 / 6000", 1, true), sheetRows(page))
    eq(bar.text.font[3], "OUTLINE", "the plain bar's text is outlined")
    wow.missingTemplates["ColoredProgressBarTemplate"] = nil
end)

test("the Skills page for a character whose weapon skills haven't been read says so", function()
    local ns = cwStart()
    ns.ShowCharacter("Tarn Moon", "skills")
    eq(sheetRows(ns.CharacterPage("skills")), "# Weapon skills | |cff9d9d9dNot read yet: log in on Tarn Moon once.|r")
end)

test("the Reputation page lists the character's standings by name, coloured by standing", function()
    local ns = cwStart()
    ns.ShowCharacter("Vesp Ash", "reputation")
    local f = AltsForeverCharacterFrame
    eq(f.titleText, "Reputation")
    local page = ns.CharacterPage("reputation")
    eq(sheetRows(page), "Darkspear Trolls = Hostile  2000 / 3000 | Orgrimmar = Exalted | Undercity = Friendly  500 / 6000")
    ns.ShowCharacter("Tarn Moon", "reputation", nil, true)
    eq(page.list.empty:IsShown(), true)
    eq(page.list.empty:GetText(), "Tarn Moon has no reputation recorded yet.")
end)

test("Reputation bars take the game's darker bar colours; the game's bar text isn't outlined, as the game's", function()
    local ns = cwStart()
    ns.ShowCharacter("Vesp Ash", "reputation")
    local rows = {}
    for _, row in ipairs(ns.CharacterPage("reputation").list.rows) do
        if row:IsShown() and row.bar:IsShown() then rows[row.label:GetText()] = row.bar end
    end
    -- No FACTION_BAR_COLORS in the fake: retail's values.
    eq(table.concat(barTint(rows["Darkspear Trolls"]), ","), "0.8,0.3,0.22")
    eq(table.concat(barTint(rows["Undercity"]), ","), "0,0.6,0.1")
    eq(rows["Undercity"].text.font[3], nil)
    -- The game's own table wins when it's there.
    FACTION_BAR_COLORS = { [4] = { r = 0.5, g = 0.4, b = 0.1 } }
    eq(table.concat({ ns.StandingBarColour(4) }, ","), "0.5,0.4,0.1")
    eq(table.concat({ ns.StandingBarColour(5) }, ","), "0,0.6,0.1")
    FACTION_BAR_COLORS = nil
end)

test("the Character page: gear in the game's layout, and what's known about them between", function()
    local ns = cwStart()
    ns.ShowCharacter("Vesp Ash")
    local f = AltsForeverCharacterFrame
    eq(f.titleText, "[PALADIN]Vesp Ash")
    eq(f.tabs[1].icon.texture, "Interface\\Icons\\ClassIcon_Paladin")
    eq(tabOn(f.tabs[1]), true)
    local facts = characterFacts(ns)
    assert(facts:find("Level = 44  |cff9d9d9d50%|r", 1, true), facts)
    assert(facts:find("Item level = 35", 1, true), facts)
    assert(facts:find("Zone = Undercity", 1, true), facts)
    assert(facts:find("Gold = ", 1, true), facts)
    assert(not facts:find("Bank", 1, true), "nothing unknown is listed")
end)

-- Vesp Ash in a helm (blue, 40), a shirt (white) and a sword (green, 38).
function cwGear(ns)
    local c = ns.db.chars["Vesp Ash"]
    c.gear = { [1] = "|cff0070dd|Hitem:9001::::::::|h[Helm]|h|r", [4] = "|cffffffff|Hitem:9002::::::::|h[Shirt]|h|r",
        [16] = "|cff1eff00|Hitem:9003::::::::|h[Sword]|h|r" }
    wow.itemQuality[9001], wow.itemQuality[9002], wow.itemQuality[9003] = 3, 1, 2
    wow.itemLevels[9001], wow.itemLevels[9002], wow.itemLevels[9003] = 40, 1, 38
    return c
end

function skinCalls(kind)
    local n = 0
    for _, call in ipairs(wow.skinned) do if call[1] == kind then n = n + 1 end end
    return n
end

test("the Character page: each slot's item level in its quality colour, on the icon in the game's look", function()
    local ns = cwStart()
    cwGear(ns)
    wow.uncached[9003] = true
    ns.ShowCharacter("Vesp Ash")
    local slots = ns.CharacterPage("character").slots
    eq(slots[1].ilvl.text, "|cff0070de40|r", "the fake's colour has no .hex: worked out")
    eq(slots[1].ilvl.point[1], "BOTTOMRIGHT", "on the icon's corner, where the game writes counts")
    eq(slots[1].ilvl.point[2], slots[1])
    eq(slots[4].ilvl, nil, "none for the shirt, as the game's and EllesmereUI's sheets")
    eq(slots[5].ilvl.text, "", "an empty slot")
    eq(slots[16].ilvl.text, "", "the sword isn't loaded yet")
    local asked = false
    for _, id in ipairs(wow.itemLoads or {}) do asked = asked or id == 9003 end
    eq(asked, true, "so it's asked for")
    -- It arrives: the page fills again (once per burst).
    wow.uncached[9003] = nil
    wow.fire("GET_ITEM_INFO_RECEIVED", 9003, true)
    runTimers()
    eq(slots[16].ilvl.text, "|cff1aff1a38|r")
    -- The game's look keeps the game's side tabs and the anvils' place.
    local f = AltsForeverCharacterFrame
    eq(f:GetWidth(), 440)
    eq(f.tabs[1].selectedTex ~= nil, true, "our stand-in for the game's tab, untouched")
    eq(slots[1].craft.point[4], 3)
end)

test("with EllesmereUI's look: item levels beside the slots, the anvils past them, its own tabs", function()
    wow.withEllesmere = true
    local ns = wow.load(FILES)
    wow.skinCallback(wow.skinFacade)
    wow.skills = skMage()
    wow.login({ v = 2, chars = cwChars(), factions = {} })
    cwGear(ns)
    ns.ShowCharacter("Vesp Ash")
    local f = AltsForeverCharacterFrame
    local slots = ns.CharacterPage("character").slots
    ITEM_QUALITY_COLORS[3].hex = "|cff0070dd"
    ns.ShowCharacter("Vesp Ash", "character", nil, true)
    eq(slots[1].ilvl.text, "|cff0070dd40|r", "the game's own colour code")
    eq(table.concat({ slots[1].ilvl.point[1], slots[1].ilvl.point[3], slots[1].ilvl.point[4], slots[1].ilvl.point[5] }, " "),
        "LEFT RIGHT 5 10", "left column: beside the slot on the inner side, a little above its middle, as its sheet")
    eq(table.concat({ slots[10].ilvl.point[1], slots[10].ilvl.point[3], slots[10].ilvl.point[4] }, " "), "RIGHT LEFT -5",
        "right column: on its inner side")
    eq(slots[17].ilvl.point[1], "BOTTOM", "the off hand: above it, its anvil being under it")
    eq(slots[1].craft.point[4], 24, "the anvil goes past the number")
    eq(slots[10].craft.point[4], -24)
    eq(f:GetWidth(), 482, "wider by as much on each side: the facts keep their room")
    -- Text tabs along the bottom for the pages, as its sheet, in its tab look; the one picked
    -- follows the page. Each profession is an icon tab down the side on every page: one click.
    local bottom = f.bottomTabs
    local labels = {}
    for _, tab in ipairs(bottom) do if tab:IsShown() then labels[#labels + 1] = tab:GetText() end end
    eq(table.concat(labels, ", "), "Character, Reputation, Skills, Currency, Talents")
    eq(table.concat({ bottom[1].point[1], bottom[1].point[3], bottom[1].point[4], bottom[1].point[5] }, " "),
        "TOPLEFT BOTTOMLEFT 12 0", "flush under the window, as its sheet's")
    eq(bottom[1]:GetHeight(), 30)
    eq(bottom[2].point[2], bottom[1], "each after the one before")
    local bordered = 0
    for _, call in ipairs(wow.skinned) do if call[1] == "Panel" and call[2] == bottom[1] then bordered = bordered + 1 end end
    eq(bordered, 0, "no border of its own, as its sheet's")
    eq(skinCalls("Tab") >= 3, true)
    eq(wow.tabPicked[bottom[1]], true)
    eq(wow.tabPicked[bottom[2]], false)
    local function Side()
        local out = {}
        for _, tab in ipairs(f.tabs) do if tab:IsShown() then out[#out + 1] = tab.label end end
        return table.concat(out, ", ")
    end
    eq(Side(), "Blacksmithing, Mining, Cooking", "only the professions down the side")
    eq(f.tabs[1].point[1] .. " " .. f.tabs[1].point[3], "TOPLEFT TOPRIGHT", "the first at the top: no gap before it")
    bottom[2].scripts.OnClick(bottom[2])
    eq(f.titleText, "Reputation")
    eq(wow.tabPicked[bottom[2]], true)
    eq(wow.tabPicked[bottom[1]], false)
    eq(f:GetWidth(), 482, "the Reputation page too")
    -- A profession straight from the side: no bottom tab picked then.
    f.tabs[2].scripts.OnClick(f.tabs[2])
    eq(f.titleText, "Mining")
    eq(f.tabs[2].accentBar:IsShown(), true, "the side tab's line, down its edge against the window")
    eq(f.tabs[2].accentBar.point[1], "BOTTOMRIGHT", "down the outer edge (the fake keeps the last point)")
    eq(f.tabs[1].accentBar:IsShown(), false)
    eq(wow.tabPicked[bottom[2]], false)
    eq(Side(), "Blacksmithing, Mining, Cooking")
    bottom[3].scripts.OnClick(bottom[3])
    eq(f.titleText, "Skills")
    eq(f.tabs[2].accentBar:IsShown(), false)
end)

test("with EllesmereUI's look the Reputation and Skills lists are drawn as its own: flat bars, white headings", function()
    wow.withEllesmere = true
    local ns = wow.load(FILES)
    wow.skinFacade.GetAccentColor = function() return 220 / 255, 167 / 255, 127 / 255 end
    wow.skinCallback(wow.skinFacade)
    wow.atlases["UI-QuestTrackerButton-Secondary-Collapse"] = {}
    wow.skills = skMage()
    wow.login({ v = 2, chars = cwChars(), factions = { [68] = "Undercity", [76] = "Orgrimmar", [530] = "Darkspear Trolls" } })
    ns.ShowCharacter("Vesp Ash", "skills")
    local page = ns.CharacterPage("skills")
    local head, row
    for _, r in ipairs(page.list.rows) do
        if r:IsShown() and r.headText:IsShown() then head = head or r end
        if r:IsShown() and not r.headText:IsShown() then row = row or r end
    end
    eq(head.toggle.atlas, "UI-QuestTrackerButton-Secondary-Collapse", "its sign")
    eq(row.bar.game, nil, "a flat bar, not the game's")
    eq(row.bar.kind, "StatusBar")
    assert(row.bar.text:GetText():find("%d+ / %d+"), "the numbers stay: " .. tostring(row.bar.text:GetText()))
    eq(select(3, row.bar.text:GetFont()) == "OUTLINE", false, "no outline, as its bars' text")
    -- Its skill bar fill: the theme's accent at 80% (bronze here), at 95%.
    local function Fill()
        local t = {}
        for i, v in ipairs(row.bar.barColour) do t[i] = ("%.3f"):format(v) end
        return table.concat(t, ",")
    end
    eq(Fill(), "0.690,0.524,0.398")
    -- The player's own bar fill colour, followed when its looks change.
    EllesmereUIDB = EllesmereUIDB or {}
    EllesmereUIDB.blizzWinBarFill = { useCustom = true, color = { r = 1, g = 0, b = 0 }, alpha = 0.5 }
    wow.looksChanged()
    eq(Fill(), "1.000,0.000,0.000")
    EllesmereUIDB.blizzWinBarFill = nil
end)

test("with EllesmereUI's look: its Use Side Tabs puts every tab down the side; the eye hides item levels", function()
    wow.withEllesmere = true
    local ns = wow.load(FILES)
    wow.skinCallback(wow.skinFacade)
    EllesmereUIDB = EllesmereUIDB or {}
    EllesmereUIDB.charSheetForeverTabs = true
    wow.skills = skMage()
    wow.login({ v = 2, chars = cwChars(), factions = {}, sheetLevelsOff = true })
    cwGear(ns).ilvl = 49.81
    ns.ShowCharacter("Vesp Ash")
    local f = AltsForeverCharacterFrame
    EllesmereUIDB.charSheetForeverTabs = nil
    eq(f.bottomTabs, nil)
    local labels = {}
    for _, tab in ipairs(f.tabs) do if tab:IsShown() then labels[#labels + 1] = tab.label end end
    eq(table.concat(labels, ", "), "Character, Reputation, Skills, Currency, Talents, Blacksmithing, Mining, Cooking")
    eq(f.tabs[1].accentBar:IsShown(), true, "in the side tab look")
    -- The eye.
    local page = ns.CharacterPage("character")
    local eye = page.eye
    eq(eye.point[1] .. " " .. eye.point[3], "CENTER TOPLEFT", "at the left of the title bar")
    eq(page.slots[1].ilvl:IsShown(), false, "hidden from the start: the choice is kept")
    eq(page.avg:IsShown(), false, "the equipped item level with them")
    eye.scripts.OnClick(eye)
    eq(ns.db.sheetLevelsOff, nil)
    eq(page.slots[1].ilvl:IsShown(), true)
    eq(page.avg:IsShown(), true)
    eq(page.avg:GetText(), "49.81", "large at the top, to two decimals, as its sheet's")
    local labels = {}
    for _, line in ipairs(page.facts) do labels[#labels + 1] = line[1]:GetText() end
    eq(table.concat(labels, ","):find("Item level", 1, true), nil, "not again in the facts")
    eye.scripts.OnClick(eye)
    eq(ns.db.sheetLevelsOff, true)
    eq(page.slots[1].ilvl:IsShown(), false)
    eq(page.slots[16].ilvl:IsShown(), false)
    ns.CharacterWindowChanged()
    eq(page.slots[1].ilvl:IsShown(), false, "kept hidden when the page fills again")
    eye.scripts.OnClick(eye)
    eq(ns.db.sheetLevelsOff, nil)
    eq(page.slots[1].ilvl:IsShown(), true)
end)

test("the game's look keeps its side tabs: no bottom tabs", function()
    local ns = cwStart()
    ns.ShowCharacter("Vesp Ash")
    eq(AltsForeverCharacterFrame.bottomTabs, nil)
    eq(ns.CharacterPage("character").eye, nil, "nor the eye: the game's sheet has none")
    eq(ns.CharacterPage("character").avg, nil, "nor the large item level: its Item level line")
end)

test("the side tabs: the five pages, then each profession; the picker keeps the page", function()
    local ns = cwStart()
    ns.ShowCharacter("Vesp Ash", "reputation")
    local f = AltsForeverCharacterFrame
    local labels = {}
    for _, tab in ipairs(f.tabs) do if tab:IsShown() then labels[#labels + 1] = tab.label end end
    eq(table.concat(labels, ", "), "Character, Reputation, Skills, Currency, Talents, Blacksmithing, Mining, Cooking")
    eq(tabOn(f.tabs[2]), true)
    -- A profession tab: the professions page with its rank bar.
    f.tabs[6].scripts.OnClick(f.tabs[6])
    eq(f.titleText, "Blacksmithing")
    eq(f.profPage:IsShown(), true)
    eq(ns.CharacterPage("reputation"):IsShown(), false)
    eq(tabOn(f.tabs[6]), true); eq(tabOn(f.tabs[2]), false)
    -- The skills tab, then another character from the picker: still on Skills.
    f.tabs[3].scripts.OnClick(f.tabs[3])
    f.who.scripts.OnClick(f.who)
    local pick = wow.menuItem("[DRUID]Tarn Moon")
    pick.setSelected(pick.data)
    eq(f.titleText, "Skills")
    eq(select(2, ns.CharacterWindowShown()), "Tarn Moon")
    local shown = 0
    for _, tab in ipairs(f.tabs) do if tab:IsShown() then shown = shown + 1 end end
    eq(shown, 5, "no professions: just the five pages")
end)

test("the character pages are narrow, as the game's character window; professions keep their width", function()
    local ns = cwStart()
    ns.ShowCharacter("Vesp Ash", "skills")
    local f = AltsForeverCharacterFrame
    eq(f:GetWidth(), 440); eq(f:GetHeight(), 484)
    f.tabs[6].scripts.OnClick(f.tabs[6])
    eq(f:GetWidth(), 673, "a profession: the full professions window"); eq(f:GetHeight(), 594)
    f.tabs[1].scripts.OnClick(f.tabs[1])
    eq(f:GetWidth(), 440); eq(f:GetHeight(), 484)
    -- Six professions: eleven side tabs reach past 484, so the window grows to hold them.
    local c = ns.db.chars["Vesp Ash"]
    c.profs.Tailoring, c.profs["First Aid"], c.profs.Alchemy = 50, 60, 70
    ns.ShowCharacter("Vesp Ash", "character", nil, true)
    local shown = 0
    for _, tab in ipairs(f.tabs) do if tab:IsShown() then shown = shown + 1 end end
    eq(shown, 11)
    eq(f:GetHeight(), 60 + 11 * 44 + 9 * 2 + 14 + 12, "the tabs' bottom and a margin")
    -- The lists fill the taller window: (588 - 78) / 26 = 19 rows, not 15.
    ns.ShowCharacter("Vesp Ash", "skills", nil, true)
    local rows = 0
    for _, row in ipairs(ns.CharacterPage("skills").list.rows) do if row:IsShown() then rows = rows + 1 end end
    eq(rows, 19)
end)

test("the character menu opens each page; the same page again from a row closes it", function()
    local ns = cwStart()
    SlashCmdList.ALTSFOREVER("")
    ns.ShowCharacterMenu(UIParent, "Vesp Ash")
    wow.menuItem("Reputation").fn()
    eq(ns.CharacterWindowShown(), "reputation")
    ns.ShowCharacterMenu(UIParent, "Vesp Ash")
    wow.menuItem("Reputation").fn()
    eq(ns.CharacterWindowShown(), "reputation", "the menu never closes it")
    ns.ShowCharacterMenu(UIParent, "Vesp Ash")
    wow.menuItem("Skills").fn()
    eq(ns.CharacterWindowShown(), "skills")
    clickRow("Vesp Ash")
    eq(ns.CharacterWindowShown(), "character", "a row opens the Character page")
    clickRow("Vesp Ash")
    eq(AltsForeverCharacterFrame:IsShown(), false, "again: closed")
end)

test("an open Character page follows your money, XP and zone, and its times each minute", function()
    local ns = wow.load(FILES)
    wow.money = 10000
    wow.login(nil)
    runTimers()
    ns.ShowCharacter(ns.charKey)
    local before = characterFacts(ns)
    wow.money = 987654
    wow.fire("PLAYER_MONEY")
    local after = characterFacts(ns)
    assert(after ~= before and after:find("98", 1, true), after)
    wow.stats.xp = 9100
    wow.fire("PLAYER_XP_UPDATE", "player")
    assert(characterFacts(ns):find("|cff9d9d9d91%|r", 1, true), characterFacts(ns))
    wow.stats.zone = "Ironforge"
    wow.fire("ZONE_CHANGED_NEW_AREA")
    assert(characterFacts(ns):find("Zone = Ironforge", 1, true), characterFacts(ns))
    -- A bag scan tells the overview; the page hears it too (its Bags line).
    ns.RefreshOverview()
    -- One minute timer at a time while it shows; none left running once it's closed.
    local ticks = 0
    for _, fn in ipairs(wow.timers) do if wow.delays[fn] == 60 then ticks = ticks + 1 end end
    eq(ticks, 1, "one refill timer, however many fills")
    AltsForeverCharacterFrame:Hide()
    runTimers()
    ticks = 0
    for _, fn in ipairs(wow.timers) do if wow.delays[fn] == 60 then ticks = ticks + 1 end end
    eq(ticks, 0, "closed: the timer isn't renewed")
end)

test("a Character page fact too long for its space is cut short, and shows whole on hover", function()
    local ns = cwStart()
    ns.ShowCharacter("Vesp Ash")
    local line = ns.CharacterPage("character").facts[1]
    line.hover.scripts.OnEnter(line.hover)
    eq(#GameTooltip.lines, 0, "nothing cut: no tooltip")
    line[2].truncated = true
    line.hover.scripts.OnEnter(line.hover)
    eq(GameTooltip.lines[1][1], "Level")
    eq(GameTooltip.lines[2][1], line[2]:GetText())
end)

-- The Currency page (owner, 2026-12-02, from the game's own Currency tab): each character's
-- currencies under the game's headings, the amount and icon at the right.
function curList()
    UNUSED = "Unused"
    wow.currencies = {
        { nil, "Dungeon and Raid", 0, true },
        { 1, "Tarnished Undermine Real", 2, false, 1, 900, 165, "Slowly being phased out." },
        { nil, "Player vs. Player", 0, true },
        { 2, "Honor Points", 4, false, 1, 901 },
        { nil, "Arena", 0, true, 1 },               -- a sub-heading: its currencies stay under PvP
        { 5, "Arena Points", 0, false, 2, 905 },
        { nil, "Professions & Tradeskills", 0, true },
        { 3, "Merchant's Favor", 0, false, 1, 902 },
        { nil, "Unused", 0, true },
        { 6, "Old Coin", 7, false, 1, 906 },        -- the Unused heading files nothing
    }
    wow.hiddenCurrencies = { { 4, "Folded Coin", 9, false, 1, 904 } }
end

test("currencies are recorded under the game's headings, folded ones read by ID, and shown as its tab", function()
    local ns = wow.load(FILES)
    curList()
    wow.login({ v = 2, currencyGroups = { [6] = "Dungeon and Raid", [4] = "Player vs. Player" }, chars = {
        ["Aldric"] = alt("Aldric", "MAGE", { currencies = { [4] = 1 } }) } })
    runTimers()
    local c = ns.char
    eq(c.currencies[1], 2); eq(c.currencies[2], 4); eq(c.currencies[3], 0, "none of it is kept too")
    eq(c.currencies[4], 9, "under a heading folded shut: read by ID")
    local g, h = ns.db.currencyGroups, ns.db.currencyHeadings
    eq(g[1], "Dungeon and Raid"); eq(g[2], "Player vs. Player"); eq(g[5], "Player vs. Player", "a sub-heading's: its top heading")
    eq(g[3], "Professions & Tradeskills")
    eq(g[6], "Dungeon and Raid", "the Unused heading files nothing: kept where it was")
    eq(g[4], "Player vs. Player", "not listed: kept")
    eq(h["Dungeon and Raid"], 1); eq(h["Player vs. Player"], 2); eq(h["Professions & Tradeskills"], 3)
    eq(h["Arena"], nil); eq(h["Unused"], nil)
    ns.ShowCharacter("Aldric", "currency")
    local f = AltsForeverCharacterFrame
    eq(f.titleText, "Currency")
    local page = ns.CharacterPage("currency")
    eq(sheetRows(page), "# Dungeon and Raid | Old Coin = 7 | Tarnished Undermine Real = 2 | # Player vs. Player"
        .. " | Arena Points = 0 | Folded Coin = 9 | Honor Points = 4 | # Professions & Tradeskills | Merchant's Favor = 0")
    local row = page.list.rows[3]
    eq(row.icon:IsShown(), true); eq(row.icon.texture, 900)
    eq(row.bar:IsShown(), false, "no bar: the amount instead")
    eq(row.label.point[1], "RIGHT"); eq(row.label.point[2], row.count, "the name runs up to the amount, not to where a bar starts")
    row.scripts.OnEnter(row)
    local lines = {}
    for _, l in ipairs(GameTooltip.lines) do lines[#lines + 1] = l[1] end
    eq(table.concat(lines, " | "), "Tarnished Undermine Real | 2 | Maximum: 165 | Slowly being phased out.")
    UNUSED = nil
end)

test("a currency change is read again and an open Currency page follows it; an alt with none says so", function()
    local ns = wow.load(FILES)
    curList()
    wow.login({ v = 2, chars = { ["Tarn Moon"] = alt("Tarn Moon", "DRUID", { level = 12 }) } })
    runTimers()
    ns.ShowCharacter("Aldric", "currency")
    local page = ns.CharacterPage("currency")
    wow.currencies[4][3] = 30
    wow.fire("CURRENCY_DISPLAY_UPDATE")
    runTimers()
    eq(ns.char.currencies[2], 30)
    assert(sheetRows(page):find("Honor Points = 30", 1, true), sheetRows(page))
    ns.ShowCharacter("Tarn Moon", "currency", nil, true)
    eq(page.list.empty:IsShown(), true)
    eq(page.list.empty:GetText(), "Tarn Moon has no currencies recorded yet.")
    UNUSED = nil
end)

test("a currency moved to Unused files nothing, by the game's flag, whatever its heading is called", function()
    local ns = wow.load(FILES)
    UNUSED = "Unused"
    wow.currencies = {
        { nil, "Player vs. Player", 0, true },
        { 2, "Honor Points", 4, false, 1 },
        { 7, "Moved Coin", 1, false, 1, nil, nil, nil, true }, -- flagged, under a real heading
        { nil, "Ungenutzt", 0, true, 0, nil, nil, nil, true },  -- a heading flagged, not named UNUSED
        { 8, "Old Mark", 3, false, 1 },
    }
    wow.login({ v = 2, currencyGroups = { [7] = "Dungeon and Raid", [8] = "Dungeon and Raid" } })
    runTimers()
    local g, h = ns.db.currencyGroups, ns.db.currencyHeadings
    eq(g[2], "Player vs. Player")
    eq(g[7], "Dungeon and Raid", "flagged unused: kept where it was")
    eq(g[8], "Dungeon and Raid", "under a flagged heading: kept where it was")
    eq(h["Ungenutzt"], nil, "a flagged heading is no heading of ours")
    eq(ns.char.currencies[7], 1); eq(ns.char.currencies[8], 3, "still recorded")
    UNUSED = nil
end)

test("a currency change refills the window only on this character's Currency page", function()
    local ns = wow.load(FILES)
    curList()
    wow.login({ v = 2, chars = { ["Tarn Moon"] = alt("Tarn Moon", "DRUID", { level = 12 }) } })
    runTimers()
    local refills = 0
    local real = ns.CharacterWindowChanged
    ns.CharacterWindowChanged = function() refills = refills + 1; real() end
    local function change()
        wow.currencies[4][3] = wow.currencies[4][3] + 1
        wow.fire("CURRENCY_DISPLAY_UPDATE")
        runTimers()
    end
    change()
    eq(refills, 0, "window closed")
    ns.ShowCharacter("Aldric", "skills")
    change()
    eq(refills, 0, "another page")
    ns.ShowCharacter("Tarn Moon", "currency", nil, true)
    change()
    eq(refills, 0, "another character's Currency page")
    ns.ShowCharacter("Aldric", "currency", nil, true)
    change()
    eq(refills, 1, "this character's Currency page")
    eq(ns.char.currencies[2], 8, "read every time")
    UNUSED = nil
end)

test("currencies with no heading filed show without headings; one the game can't name shows its ID", function()
    local ns = wow.load(FILES)
    wow.login({ v = 2, chars = { ["Tarn Moon"] = alt("Tarn Moon", "DRUID", { currencies = { [77] = 3, [1] = 1 } }) } })
    wow.currencies = { { 1, "Honor Points", 5 } }
    ns.ShowCharacter("Tarn Moon", "currency")
    eq(sheetRows(ns.CharacterPage("currency")), "#77 = 3 | Honor Points = 1")
end)

test("damaged currency records are dropped at load", function()
    local ns = wow.load(FILES)
    wow.login({ v = 2, currencyGroups = { [5] = "PvP", x = "y", [6] = 2 }, currencyHeadings = { PvP = 1, [2] = 3, Q = "z" },
        chars = { ["Tarn Moon"] = alt("Tarn Moon", "DRUID", { currencies = { [1] = 4, [2] = "x", y = 3 } }) } })
    eq(ns.db.currencyGroups[5], "PvP"); eq(ns.db.currencyGroups.x, nil); eq(ns.db.currencyGroups[6], nil)
    eq(ns.db.currencyHeadings.PvP, 1); eq(ns.db.currencyHeadings[2], nil); eq(ns.db.currencyHeadings.Q, nil)
    local c = ns.db.chars["Tarn Moon"].currencies
    eq(c[1], 4); eq(c[2], nil); eq(c.y, nil)
end)

-- The game's look takes the game's art (owner 2026-12-02): its copper behind the overview's
-- rows and the character window's pages, its class backdrop behind the Character page's facts.
function copperAtlases()
    wow.atlases["UI-Character-Info-General-BG"] = { width = 400, height = 600, leftTexCoord = 0, rightTexCoord = 0.5,
        topTexCoord = 0, bottomTexCoord = 0.75, file = 1234 }
    wow.atlases["UI-Character-Info-PALADIN-BG"] = { width = 200, height = 400, leftTexCoord = 0.5, rightTexCoord = 1,
        topTexCoord = 0, bottomTexCoord = 1, file = 5678 }
end

-- The texture coordinates covering w x h with an atlas of aw x ah over l..r, t..b, cut to fit.
function coverCoords(aw, ah, l, r, t, b, w, h, middle)
    local s = math.max(w / aw, h / ah)
    local across, down = w / (aw * s), h / (ah * s)
    local from = (1 - across) / 2
    local start = middle and (1 - down) / 2 or 0
    return { l + (r - l) * from, l + (r - l) * (from + across), t + (b - t) * start, t + (b - t) * (start + down) }
end

function sameCoords(got, want, what)
    for i = 1, 4 do
        assert(math.abs(got[i] - want[i]) < 1e-9, what .. ": " .. table.concat(got, ",") .. " vs " .. table.concat(want, ","))
    end
end

test("the game's look: the overview and the character pages on the game's copper, the class backdrop behind the facts", function()
    local ns = wow.load(FILES)
    copperAtlases()
    wow.skills = skMage()
    wow.login({ v = 2, chars = cwChars(), factions = {} })
    SlashCmdList.ALTSFOREVER("")
    local inset = AltsForeverFrame.Inset
    local copper = AltsForeverFrame.copper
    assert(copper, "the overview has the copper")
    inset:SetSize(1000, 300)
    inset.scripts.OnSizeChanged(inset)
    eq(copper:IsShown(), true); eq(copper.texture, 1234)
    sameCoords(copper.texCoord, coverCoords(400, 600, 0, 0.5, 0, 0.75, 996, 296, true), "wide: its middle band, not stretched")
    assert(copper.texCoord[3] > 0.2, "not from its top: " .. copper.texCoord[3])
    -- Its darker top and bottom, as the game's list has them: black fading in at each edge.
    local top, bottom = copper.shades[1], copper.shades[2]
    eq(top:IsShown(), true); eq(bottom:IsShown(), true)
    eq(top.point[1], "TOPRIGHT"); eq(bottom.point[1], "BOTTOMRIGHT")
    eq(top.gradient[3].a > 0 and top.gradient[2].a == 0, true, "the top band: dark at its top")
    eq(bottom.gradient[2].a > 0 and bottom.gradient[3].a == 0, true, "the bottom band: dark at its bottom")
    inset:SetSize(300, 900)
    inset.scripts.OnSizeChanged(inset)
    sameCoords(copper.texCoord, coverCoords(400, 600, 0, 0.5, 0, 0.75, 296, 896, true), "tall: its middle, the sides cut")
    -- The character window's pages.
    ns.ShowCharacter("Vesp Ash", "character")
    local page = ns.CharacterPage("character")
    page:SetSize(440, 484)
    page.scripts.OnSizeChanged(page)
    eq(page.copper.texture, 1234)
    eq(page.copper.shades, nil, "the pages show the copper whole, its own dark ends with it")
    sameCoords(page.copper.texCoord, coverCoords(400, 600, 0, 0.5, 0, 0.75, 432, 422), "under the title bar")
    local art = page.classArt
    eq(art:IsShown(), true); eq(art.texture, 5678, "Vesp Ash is a paladin")
    eq(art.desaturated, nil, "in colour in the game's look"); eq(art:GetAlpha(), 0.9)
    eq(art.glow.desaturated, nil, "its lift in colour too")
    -- Its emblem lifted by a copy added over it, under the same fade.
    local glow = art.glow
    eq(glow:IsShown(), true); eq(glow.texture, 5678); eq(glow.blendMode, "ADD")
    assert(glow:GetAlpha() > 0 and glow:GetAlpha() < 1, "part strength: " .. glow:GetAlpha())
    sameCoords(glow.texCoord, art.texCoord, "the same part of the art")
    eq(page.classMask.texture, "Interface\\AddOns\\AltsForever\\media\\fade.tga", "its edges faded by our mask")
    local release = assert(io.open("tools/release.py")):read("*a")
    assert(release:find('"media/fade.tga"', 1, true), "fade.tga ships")
    local file = assert(io.open("media/fade.tga", "rb"), "fade.tga exists")
    file:close()
    sameCoords(art.texCoord, coverCoords(200, 400, 0.5, 1, 0, 1, art.w, art.h), "the paladin's backdrop")
    ns.ShowCharacter("Tarn Moon", "character", nil, true)
    eq(art:IsShown(), false, "no backdrop for a druid on this client: nothing")
    eq(art.glow:IsShown(), false, "nor its lift")
    for _, id in ipairs({ "reputation", "skills", "currency" }) do
        local list = ns.CharacterPage(id)
        assert(list.copper, id .. " has the copper")
        list:SetSize(440, 484)
        list.scripts.OnSizeChanged(list)
        -- No stone strip on these tabs in the game: the copper from just under the title bar.
        sameCoords(list.copper.texCoord, coverCoords(400, 600, 0, 0.5, 0, 0.75, 432, 459), id .. ": up to the title bar")
    end
end)

test("EllesmereUI's and ElvUI's looks keep their own backgrounds: no copper; EllesmereUI's has the class backdrop", function()
    for _, which in ipairs({ "withEllesmere", "withElvUI" }) do
        wow[which] = true
        local ns = wow.load(FILES)
        if which == "withEllesmere" then wow.skinCallback(wow.skinFacade) end
        copperAtlases()
        wow.skills = skMage()
        wow.login({ v = 2, chars = cwChars(), factions = {} })
        SlashCmdList.ALTSFOREVER("")
        eq(AltsForeverFrame.copper, nil, which)
        ns.ShowCharacter("Vesp Ash", "character")
        eq(ns.CharacterPage("character").copper, nil, which)
        local art = ns.CharacterPage("character").classArt
        if which == "withEllesmere" then
            eq(art:IsShown(), true, which); eq(art.texture, 5678, "the paladin's backdrop in EllesmereUI's look too")
            assert(ns.CharacterPage("character").classMask, "faded at its edges")
            eq(art.desaturated, true, "greyed, in its tones")
            assert(art:GetAlpha() < 1, "and fainter: " .. art:GetAlpha())
            eq(art.glow:IsShown(), true, "its emblem lifted too"); eq(art.glow.blendMode, "ADD")
            eq(art.glow.desaturated, true, "in grey")
        else
            eq(art, nil, which)
        end
        eq(ns.CharacterPage("reputation").copper, nil, which)
    end
end)

-- EllesmereUI's Background Style "Custom Color" (owner 2026-12-02): the class backdrop takes
-- that colour's hue and is as see-through as it, and follows a change at once.
test("EllesmereUI's custom window background: the class backdrop in its hue, as see-through as it", function()
    wow.withEllesmere = true
    local ns = wow.load(FILES)
    local style = "eui"
    wow.skinFacade.GetStyle = function() return style end
    wow.skinCallback(wow.skinFacade)
    copperAtlases()
    wow.skills = skMage()
    wow.login({ v = 2, chars = cwChars(), factions = {} })
    ns.ShowCharacter("Vesp Ash", "character")
    local art = ns.CharacterPage("character").classArt
    eq(table.concat(art.tint, ","), "1,1,1", "its own background: grey as set")
    local base, lift = art:GetAlpha(), art.glow:GetAlpha()
    -- Custom Color: a dark blue at 40%.
    style = "modern"
    EllesmereUIDB = { blizzWindowModernDefault = { r = 0.05, g = 0.1, b = 0.2, a = 0.4 } }
    wow.looksChanged()
    eq(table.concat(art.tint, ","), "0.25,0.5,1", "its hue, at the art's own brightness")
    eq(table.concat(art.glow.tint, ","), "0.25,0.5,1")
    assert(math.abs(art:GetAlpha() - base * 0.4) < 1e-9, "as see-through as the background: " .. art:GetAlpha())
    assert(math.abs(art.glow:GetAlpha() - lift * 0.4) < 1e-9, "its lift too")
    -- Nearly black: no hue to take, grey kept.
    EllesmereUIDB.blizzWindowModernDefault = { r = 0.01, g = 0.01, b = 0.02, a = 1 }
    wow.looksChanged()
    eq(table.concat(art.tint, ","), "1,1,1")
    -- Back to its own background.
    style = "eui"
    wow.looksChanged()
    eq(art:GetAlpha(), base)
    EllesmereUIDB = nil
end)
