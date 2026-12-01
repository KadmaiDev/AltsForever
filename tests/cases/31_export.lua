-- Tests: the export window (Export.lua): every character as text to copy. Loaded by
-- tests/run.lua.

-- Logs in as Aldric (level 24, Engineering and Mining, 12s 34c) with Tarn Moon (everything
-- known) and Low (hardly anything known).
function exportStart(realms)
    local ns = wow.load(FILES)
    wow.now = NOW
    wow.money = 1234
    wow.profs = { { "Engineering", 107 }, { "Mining", 99 } }
    wow.skillLineNames[185] = "Cooking" -- First Aid's name not given: the export's own
    if realms then wow.player.realm = "ClassicBetaPvE2" end
    wow.login({ v = 2, legacyPool = 16, chars = {
        ["Tarn Moon"] = alt("Tarn Moon", "DRUID", { level = 30, xp = 2500, xpMax = 10000, rested = 16800,
            resting = true, updated = NOW - 3 * HOUR, money = 3121005, zone = "Moonglade",
            profs = { Herbalism = 160, Alchemy = 155, Cooking = 75, Fishing = 120 }, prof1 = "Herbalism", prof2 = "Alchemy",
            mail = {}, mailExpires = NOW + 2 * DAY + 4 * HOUR, played = 2 * DAY + 5 * HOUR,
            wellRested = 3, legacySpent = 3, realm = realms and "ClassicBetaPvP" or nil }),
        ["Low"] = alt("Low", "ROGUE", { level = 12, money = 500, updated = NOW - 2 * DAY,
            realm = realms and "ClassicBetaPvE2" or nil }),
    } })
    return ns
end

local function When(t) return os.date("%Y-%m-%d %H:%M", t) end

test("the export lists every character as readable lines: only what's known, no colours or icons", function()
    local ns = exportStart()
    local text = ns.ExportText("text")
    eq(text, "Alts Forever · " .. When(NOW) .. "\n"
        .. "\n"
        .. "Aldric · Mage · Level 24 (57%) · Rested 0% · 12s 34c · Engineering 107, Mining 99 · Durotar · Playing now\n"
        .. "Tarn Moon · Druid · Level 30 (25%) · Rested 168% · Well Rested 3/5 · Legacy 3/16 · 312g 10s 5c"
        .. " · Herbalism 160, Alchemy 155 · Cooking 75, Fishing 120 · Mail expires in 2d 4h · Moonglade · Played 2d 5h · Last seen 3h ago\n"
        .. "Low · Rogue · Level 12 · 5s · Last seen 2d ago\n"
        .. "\n"
        .. "Total gold: 312g 27s 39c\n"
        .. "Total played: 2d 5h")
    assert(not text:find("|", 1, true), "no colour codes or icons")
end)

test("for spreadsheets: a header row and tab-separated columns, numbers as numbers and times as dates", function()
    local ns = exportStart()
    local lines = {}
    for line in (ns.ExportText("tabs") .. "\n"):gmatch("(.-)\n") do lines[#lines + 1] = line end
    eq(#lines, 4)
    eq(lines[1], table.concat({ "Character", "Class", "Level", "XP", "Rested", "Well Rested", "Legacy spent",
        "Legacy to spend", "Gold", "Profession", "Skill", "Profession", "Skill", "Cooking", "First Aid", "Fishing",
        "Mail expires", "Zone",
        "Played (hours)", "Last seen" }, "\t"))
    eq(lines[2], table.concat({ "Aldric", "Mage", "24", "57%", "0%", "", "", "", "0.12", "Engineering", "107",
        "Mining", "99", "", "", "", "", "Durotar", "", When(NOW) }, "\t"))
    eq(lines[3], table.concat({ "Tarn Moon", "Druid", "30", "25%", "168%", "3", "3", "13", "312.10", "Herbalism",
        "160", "Alchemy", "155", "75", "", "120", When(NOW + 2 * DAY + 4 * HOUR), "Moonglade", "53", When(NOW - 3 * HOUR) }, "\t"))
    eq(lines[4], table.concat({ "Low", "Rogue", "12", "", "", "", "", "", "0.05", "", "", "", "", "", "", "", "", "", "",
        When(NOW - 2 * DAY) }, "\t"), "a blank cell for anything not known")
end)

test("characters on other rulesets are grouped as in the overview, each heading with its own gold", function()
    local ns = exportStart(true)
    local text = ns.ExportText("text")
    assert(text:find("\n\nNormal (17s 34c)\nAldric · Mage", 1, true), text)
    assert(text:find("\nLow · Rogue · Level 12 · 5s · Last seen 2d ago\n\nPvP (312g 10s 5c)\nTarn Moon · ", 1, true), text)
    assert(not text:find("Total gold", 1, true), "no total mixing gold that can't be traded")
    local tabs = ns.ExportText("tabs")
    assert(tabs:find("^Group\tCharacter\t"), tabs)
    assert(tabs:find("\nNormal\tAldric\t", 1, true), tabs)
    assert(tabs:find("\nPvP\tTarn Moon\t", 1, true), tabs)
end)

test("the export as a Markdown table: readable values, a table per ruleset and faction", function()
    local ns = exportStart()
    eq(ns.ExportText("markdown"), "Alts Forever · " .. When(NOW) .. "\n"
        .. "\n"
        .. "| Character | Class | Level | XP | Rested | Well Rested | Legacy | Gold | Professions | Secondary professions | Mail expires | Zone | Played | Last seen |\n"
        .. "|---|---|--:|--:|--:|:-:|:-:|--:|---|---|---|---|--:|---|\n"
        .. "| Aldric | Mage | 24 | 57% | 0% |  |  | 12s 34c | Engineering 107, Mining 99 |  |  | Durotar |  | Playing now |\n"
        .. "| Tarn Moon | Druid | 30 | 25% | 168% | 3/5 | 3/16 | 312g 10s 5c | Herbalism 160, Alchemy 155 | Cooking 75, Fishing 120 | 2d 4h | Moonglade | 2d 5h | 3h ago |\n"
        .. "| Low | Rogue | 12 |  |  |  |  | 5s |  |  |  |  |  | 2d ago |\n"
        .. "\n"
        .. "Total gold: 312g 27s 39c\n"
        .. "\n"
        .. "Total played: 2d 5h")
    local split = exportStart(true)
    local text = split.ExportText("markdown")
    assert(text:find("\n\n### Normal (17s 34c)\n\n| Character |", 1, true), text)
    assert(text:find("| 2d ago |\n\n### PvP (312g 10s 5c)\n\n| Character |", 1, true), text)
end)

test("/af export and the overview's button open the export with the text selected; it can't be typed over", function()
    local ns = exportStart()
    SlashCmdList.ALTSFOREVER("export")
    local f, box = AltsForeverExportFrame, AltsForeverExportBox
    eq(f:IsShown(), true)
    eq(f.format:GetText(), "Spreadsheet", "for a spreadsheet unless chosen otherwise")
    eq(box:GetText(), ns.ExportText("tabs"))
    -- Typing puts the text back.
    box:SetText("oops")
    box.scripts.OnTextChanged(box, true)
    eq(box:GetText(), ns.ExportText("tabs"))
    -- The format dropdown, remembered for next time.
    f.format.scripts.OnClick(f.format)
    local choices = {}
    for _, item in ipairs(wow.menu.items) do
        choices[#choices + 1] = item.text .. (item.isSelected(item.data) and " *" or "")
    end
    eq(table.concat(choices, "; "), "Spreadsheet (Excel, Google Sheets) *; Text (notes, chat, documents);"
        .. " Markdown table (Notion, Obsidian); Items in bags, bank, mail and worn (spreadsheet)")
    wow.menuItem("Text (notes, chat, documents)").setSelected("text")
    eq(AltsForeverDB.exportFormat, "text")
    eq(f.format:GetText(), "Text")
    eq(box:GetText(), ns.ExportText("text"))
    box.scripts.OnEscapePressed(box)
    eq(f:IsShown(), false, "Escape closes it")
    eq(box:GetText(), "", "the text is let go when it closes")
    SlashCmdList.ALTSFOREVER("")
    AltsForeverFrame.exportButton.scripts.OnClick(AltsForeverFrame.exportButton)
    eq(f:IsShown(), true)
    eq(box:GetText(), ns.ExportText("text"), "still text")
    f.format.scripts.OnClick(f.format)
    wow.menuItem("Spreadsheet (Excel, Google Sheets)").setSelected("tabs")
    eq(AltsForeverDB.exportFormat, nil, "the default isn't saved")
    SlashCmdList.ALTSFOREVER("export")
    eq(f:IsShown(), false, "/af export again closes it")
end)

-- Item names in the saved file (/af itemnames): only for reading the file outside the game.
test("item names: off by default; when on, every item's name and quality is saved at logout", function()
    local ns = exportStart()
    wow.itemNames[2589], wow.itemQuality[2589] = "Linen Cloth", 1
    wow.itemNames[2318], wow.itemQuality[2318] = "Light Leather", 1
    wow.itemNames[4306], wow.itemQuality[4306] = "Silk Cloth", 0
    wow.itemNames[9999], wow.itemQuality[9999] = "Mail Thing", 2
    wow.itemNames[7777], wow.itemQuality[7777] = "Not Loaded Yet", 3
    wow.uncached[7777] = true
    local tarn = AltsForeverDB.chars["Tarn Moon"]
    tarn.bags = { [2589] = 20, [7777] = 1 }
    tarn.bank = { [2318] = 5 }
    tarn.mail = { [9999] = 1 }
    ns.char.bags[4306] = 3
    wow.fire("PLAYER_LOGOUT")
    eq(AltsForeverDB.itemNames, nil, "off: nothing saved")
    eq(AltsForeverDB.itemQuality, nil)
    eq(pageBox("Save item names for use outside the game").isSelected(), false)

    wow.itemLoads = nil
    pageBox("Save item names for use outside the game").setSelected()
    eq(AltsForeverDB.itemNamesOn, true)
    eq(table.concat(wow.itemLoads or {}, ","), "7777", "items the game hasn't loaded are asked for")
    wow.fire("PLAYER_LOGOUT")
    local names, quality = AltsForeverDB.itemNames, AltsForeverDB.itemQuality
    eq(names[2589], "Linen Cloth"); eq(quality[2589], 1)
    eq(names[2318], "Light Leather", "bank"); eq(names[9999], "Mail Thing", "mail")
    eq(names[4306], "Silk Cloth"); eq(quality[4306], 0, "poor quality is kept")
    eq(names[7777], "Not Loaded Yet", "the game knows it by logout")

    -- Gone from everyone: dropped. Kept names aren't looked up again.
    tarn.bank[2318] = nil
    wow.itemNames[2589] = nil
    wow.fire("PLAYER_LOGOUT")
    eq(names[2318], nil); eq(quality[2318], nil)
    eq(names[2589], "Linen Cloth")

    -- Next login: still on, and anything still missing is asked for 10 s in.
    wow.itemLoads = nil
    tarn.bags[1234] = 1
    wow.uncached[1234] = true
    runTimers()
    eq(table.concat(wow.itemLoads or {}, ","), "1234")

    -- Off again: the names leave the saved file.
    SlashCmdList.ALTSFOREVER("itemnames")
    eq(AltsForeverDB.itemNamesOn, nil)
    eq(AltsForeverDB.itemNames, nil); eq(AltsForeverDB.itemQuality, nil)
    assert(wow.printed[#wow.printed]:find("no longer saved", 1, true))
    SlashCmdList.ALTSFOREVER("itemnames")
    eq(AltsForeverDB.itemNamesOn, true)
    assert(wow.printed[#wow.printed]:find("only for reading the file outside the game", 1, true))
end)

test("item names: a secret or missing name isn't saved", function()
    local ns = exportStart()
    AltsForeverDB.itemNamesOn = true
    ns.char.bags[2589] = 1
    ns.char.bags[3000] = 1
    wow.itemNames[2589] = "Linen Cloth"
    wow.itemNames[3000] = wow.SECRET
    wow.itemQuality[2589] = wow.SECRET
    ns.SaveItemNames()
    eq(AltsForeverDB.itemNames[2589], "Linen Cloth")
    eq(AltsForeverDB.itemNames[3000], nil)
    eq(AltsForeverDB.itemQuality[2589], nil)
end)

test("item names: saved as soon as they arrive, so a name the game drops by logout is kept", function()
    local ns = exportStart()
    wow.itemNames[2589], wow.itemQuality[2589] = "Linen Cloth", 1
    wow.itemNames[2078], wow.itemQuality[2078] = "Northern Shortsword", 2
    wow.uncached[2078] = true
    local tarn = AltsForeverDB.chars["Tarn Moon"]
    tarn.mail = { [2078] = 1, [2589] = 2 }
    wow.itemLoads = nil
    SlashCmdList.ALTSFOREVER("itemnames")
    eq(AltsForeverDB.itemNames[2589], "Linen Cloth", "a loaded item is saved at once")
    eq(AltsForeverDB.itemNames[2078], nil, "not loaded yet")
    eq(table.concat(wow.itemLoads or {}, ","), "2078")

    wow.itemLoads = nil
    ns.RequestItemNames()
    eq(wow.itemLoads, nil, "asked for once, not again while it's on its way")

    wow.uncached[2078] = nil
    wow.fire("GET_ITEM_INFO_RECEIVED", 2078, true)
    eq(AltsForeverDB.itemNames[2078], "Northern Shortsword", "saved when it arrives")
    eq(AltsForeverDB.itemQuality[2078], 2)

    wow.itemNames[2078], wow.itemQuality[2078] = nil, nil -- the game no longer gives it at logout
    wow.fire("PLAYER_LOGOUT")
    eq(AltsForeverDB.itemNames[2078], "Northern Shortsword", "still saved")

    -- An item someone else loads isn't ours to save; one that fails to load stays unnamed.
    wow.itemNames[4306] = "Silk Cloth"
    wow.fire("GET_ITEM_INFO_RECEIVED", 4306, true)
    eq(AltsForeverDB.itemNames[4306], nil)
end)

-- The items format: every item each character has, for a spreadsheet (a player's question,
-- 2026-11-26). Aldric carries Linen Cloth and an unloaded item; Tarn Moon has bags, bank, mail
-- and worn items; Low has nothing recorded.
local function itemsStart(realms)
    local ns = exportStart(realms)
    ITEM_QUALITY0_DESC, ITEM_QUALITY1_DESC, ITEM_QUALITY2_DESC = "Poor", "Common", "Uncommon"
    wow.itemNames[2589], wow.itemQuality[2589] = "Linen Cloth", 1
    wow.itemNames[2318], wow.itemQuality[2318] = "Light Leather", 1
    wow.itemNames[4306], wow.itemQuality[4306] = "Silk Cloth", 1
    wow.itemNames[2078], wow.itemQuality[2078] = "Northern Shortsword", 2
    wow.itemNames[6948], wow.itemQuality[6948] = "Hearthstone", 1
    wow.itemNames[118], wow.itemQuality[118] = "Minor Healing Potion", 1
    wow.itemNames[7777] = nil
    wow.uncached[7777] = true
    for id in pairs(ns.char.bags) do ns.char.bags[id] = nil end
    ns.char.bags[2589], ns.char.bags[7777] = 20, 1
    for id in pairs(ns.char.equip or {}) do ns.char.equip[id] = nil end
    local tarn = AltsForeverDB.chars["Tarn Moon"]
    tarn.bags = { [6948] = 1, [4306] = 12, [118] = 5 }
    tarn.bank = { [2318] = 40 }
    tarn.mail = { [2078] = 1 }
    tarn.equip = { [2078] = 1 }
    return ns
end

local function rows(text)
    local out = {}
    for line in (text .. "\n"):gmatch("(.-)\n") do out[#out + 1] = line end
    return out
end

test("items export: a row per character, place and item, by name within each place, for a spreadsheet", function()
    local ns = itemsStart()
    wow.itemLoads = nil
    local text, missing = ns.ExportText("items")
    local r = rows(text)
    eq(r[1], "Character\tPlace\tItem\tQuality\tCount\tItem ID")
    eq(r[2], "Aldric\tBags\tLinen Cloth\tCommon\t20\t2589")
    eq(r[3], "Aldric\tBags\t\t\t1\t7777", "not loaded yet: blank name, still counted, ID given")
    eq(r[4], "Tarn Moon\tBags\tHearthstone\tCommon\t1\t6948")
    eq(r[5], "Tarn Moon\tBags\tMinor Healing Potion\tCommon\t5\t118")
    eq(r[6], "Tarn Moon\tBags\tSilk Cloth\tCommon\t12\t4306")
    eq(r[7], "Tarn Moon\tBank\tLight Leather\tCommon\t40\t2318")
    eq(r[8], "Tarn Moon\tMail\tNorthern Shortsword\tUncommon\t1\t2078")
    eq(r[9], "Tarn Moon\tWorn\tNorthern Shortsword\tUncommon\t1\t2078")
    eq(#r, 9, "Low has nothing recorded")
    eq(missing, 1)
    eq(table.concat(wow.itemLoads or {}, ","), "7777", "the unloaded item is asked for")
    assert(not text:find("|", 1, true), "no colour codes")

    -- A name saved by /af itemnames stands in for one the game hasn't loaded; without a saved
    -- quality the item is still waited for.
    AltsForeverDB.itemNames = { [7777] = "Saved Name" }
    text, missing = ns.ExportText("items")
    eq(rows(text)[3], "Aldric\tBags\tSaved Name\t\t1\t7777")
    eq(missing, 1, "its quality is still loading")
    -- Its saved quality too: nothing left to wait for.
    AltsForeverDB.itemQuality = { [7777] = 2 }
    text, missing = ns.ExportText("items")
    eq(rows(text)[3], "Aldric\tBags\tSaved Name\tUncommon\t1\t7777")
    eq(missing, 0)
end)

test("items export: bags fitted in the bank's bag slots are listed with the bank, with any of the same bag inside it", function()
    local ns = itemsStart()
    wow.itemNames[4245], wow.itemQuality[4245] = "Small Silk Pack", 1
    wow.itemNames[804], wow.itemQuality[804] = "Large Blue Sack", 1
    local tarn = AltsForeverDB.chars["Tarn Moon"]
    local tabs = ns.BANK_TABS
    tarn.layout = {
        [tabs[1]] = { 2318040 }, -- the bank itself: no bag of its own
        [tabs[2]] = { [0] = 4245, 0, 0 }, -- an empty Small Silk Pack
        [tabs[3]] = { [0] = 804, 0 }, -- a Large Blue Sack
    }
    tarn.bank = { [2318] = 40, [4245] = 1 } -- another Small Silk Pack lying in the bank
    local text = ns.ExportText("items")
    assert(text:find("Tarn Moon\tBank\tSmall Silk Pack\tCommon\t2\t4245", 1, true), text)
    assert(text:find("Tarn Moon\tBank\tLarge Blue Sack\tCommon\t1\t804", 1, true), text)
    assert(text:find("Tarn Moon\tBank\tLight Leather\tCommon\t40\t2318", 1, true), text)
    eq(tarn.bank[4245], 1, "the saved counts are left as they were")
    eq(tarn.bank[804], nil)
    -- No bank visit yet, but bags recorded: they're listed on their own.
    tarn.bank = nil
    text = ns.ExportText("items")
    assert(text:find("Tarn Moon\tBank\tSmall Silk Pack\tCommon\t1\t4245", 1, true), text)
end)

test("items export: grouped by ruleset and faction as the overview, a Group column first", function()
    local ns = itemsStart(true)
    local r = rows((ns.ExportText("items")))
    eq(r[1], "Group\tCharacter\tPlace\tItem\tQuality\tCount\tItem ID")
    eq(r[2], "Normal\tAldric\tBags\tLinen Cloth\tCommon\t20\t2589")
    eq(r[4], "PvP\tTarn Moon\tBags\tHearthstone\tCommon\t1\t6948")
end)

test("items export in the window: picked from the format menu, filled in again as names load", function()
    local ns = itemsStart()
    SlashCmdList.ALTSFOREVER("export")
    local f, box = AltsForeverExportFrame, AltsForeverExportBox
    wow.timers = {}
    f.format.scripts.OnClick(f.format)
    wow.menuItem("Items in bags, bank, mail and worn (spreadsheet)").setSelected("items")
    eq(AltsForeverDB.exportFormat, "items")
    eq(f.format:GetText(), "Items")
    eq(rows(box:GetText())[3], "Aldric\tBags\t\t\t1\t7777")
    eq(#wow.timers, 1, "made again a second later while a name is missing")

    -- The name arrives: the next go has it, and nothing more is waited for.
    wow.itemNames[7777], wow.itemQuality[7777] = "Mystery Box", 2
    wow.uncached[7777] = nil
    runTimers()
    eq(rows(box:GetText())[2], "Aldric\tBags\tLinen Cloth\tCommon\t20\t2589")
    eq(rows(box:GetText())[3], "Aldric\tBags\tMystery Box\tUncommon\t1\t7777")
    eq(#wow.timers, 0)

    -- A name that never comes: tried a few times, then left blank.
    ns.char.bags[8888] = 1
    wow.uncached[8888] = true
    f:Hide(); f:Show()
    local goes = 0
    while #wow.timers > 0 and goes < 20 do runTimers(); goes = goes + 1 end
    eq(goes, 5, "five more goes at most")
    assert(box:GetText():find("\t\t\t1\t8888", 1, true))

    -- Closed: a waiting go does nothing.
    wow.timers = {}
    f:Hide(); f:Show()
    eq(#wow.timers, 1)
    f:Hide()
    runTimers()
    eq(box:GetText(), "", "nothing filled in after closing")
end)
