-- Tests: hidden characters. Loaded by tests/run.lua.
-- A player's request (2026-12-07): alts they still log in on but don't need to track, left
-- out of the overview and everything else while still recorded when played.

function hideStart()
    local ns = wow.load(FILES)
    wow.now = NOW
    wow.money = 1000
    wow.setBag(0, 16, { { 2589, 1 } })
    wow.login({ v = 2, chars = {
        ["Tarn Moon"] = alt("Tarn Moon", "DRUID", { level = 20, money = 3000, bags = { [2589] = 10 } }),
        ["Old Timer"] = alt("Old Timer", "PRIEST", { level = 12, money = 200, bank = { [2589] = 4 } }),
    } })
    return ns
end

function shownKeys()
    local keys = {}
    for _, row in ipairs(overviewRows()) do keys[#keys + 1] = row.key end
    table.sort(keys)
    return table.concat(keys, ", ")
end

test("a hidden character leaves the overview, tooltips, gold, search and the mail list, and comes back", function()
    local ns = hideStart()
    ns.ToggleOverview()
    eq(shownKeys(), "Aldric, Old Timer, Tarn Moon")
    ns.ShowCharacterMenu(UIParent, "Tarn Moon")
    wow.printed = {}
    wow.menuItem("Hide Tarn Moon").fn()
    eq(AltsForeverDB.hiddenChars["Tarn Moon"], true)
    -- The first hide says how to bring them back.
    assert(wow.printed[1]:find("/af unhide", 1, true), wow.printed[1])
    eq(shownKeys(), "Aldric, Old Timer")
    local footer = AltsForeverFrame.footer.text
    assert(footer:find("Hidden characters: 1", 1, true), footer)
    assert(footer:find("Total gold: 1200c", 1, true), "their gold left out: " .. footer)
    -- Item tooltips.
    local tip = textOf(wow.hover(GameTooltip, 2589))
    assert(not tip:find("Tarn"), tip)
    assert(tip:find("Old Timer"), tip)
    -- The bag gold tooltip.
    local tt = wow.tooltip()
    ns.AddMoneyLines(tt)
    for _, l in ipairs(tt.lines) do assert(not tostring(l[1]):find("Tarn"), "gold tooltip: " .. tostring(l[1])) end
    -- Every list built from the overview's order: search's character filter, export.
    for _, key in ipairs(ns.OverviewOrder()) do assert(key ~= "Tarn Moon", "in the overview's order") end
    eq(ns.Hidden(AltsForeverDB.chars["Tarn Moon"]), true)
    -- Back from the cog menu: the only place it says to look.
    ns.ShowOptionsMenu(UIParent, true)
    local back = wow.menuItem("Hidden characters", "[DRUID]Tarn Moon")
    assert(back, "listed under Hidden characters")
    back.fn()
    eq(AltsForeverDB.hiddenChars, nil, "nothing saved once none are hidden")
    eq(shownKeys(), "Aldric, Old Timer, Tarn Moon")
    assert(not AltsForeverFrame.footer.text:find("Hidden"), AltsForeverFrame.footer.text)
    assert(textOf(wow.hover(GameTooltip, 2589)):find("Tarn"), "back in tooltips")
    -- The hint is said once only.
    ns.SetCharHidden("Tarn Moon", true)
    eq(wow.printed[#wow.printed]:find("/af unhide", 1, true), nil, "the short line the second time")
    eq(AltsForeverDB.hideHintSeen, true)
end)

test("the mail Alts list keeps hidden characters, last, under their own heading", function()
    local ns = hideStart()
    ns.SetCharHidden("Tarn Moon", true)
    local keys = {}
    for _, e in ipairs(ns.SendToAltEntries()) do keys[#keys + 1] = e.key .. (e.hidden and "*" or "") end
    eq(table.concat(keys, ", "), "Old Timer, Tarn Moon*")
end)

test("with nobody hidden the cog menu's Hidden characters is greyed", function()
    local ns = hideStart()
    ns.ShowOptionsMenu(UIParent, true)
    local item = wow.menuItem("Hidden characters")
    assert(item, "always there")
    eq(item.enabled, false)
end)

test("a hidden character you log in on is shown and recorded, and hidden again elsewhere", function()
    local ns = wow.load(FILES)
    wow.now = NOW
    wow.player.name = "Tarn Moon"
    wow.money = 4500
    wow.login({ v = 2, hiddenChars = { ["Tarn Moon"] = true }, chars = {
        ["Tarn Moon"] = alt("Tarn Moon", "DRUID", { level = 20, money = 3000 }),
        ["Old Timer"] = alt("Old Timer", "PRIEST", { level = 12, money = 200 }),
    } })
    eq(ns.CharHidden(ns.char), false, "never the character you're on")
    eq(AltsForeverDB.chars["Tarn Moon"].money, 4500, "still recorded")
    ns.ToggleOverview()
    eq(shownKeys(), "Old Timer, Tarn Moon")
    -- Their menu offers to show them again.
    ns.ShowCharacterMenu(UIParent, "Tarn Moon")
    assert(wow.menuItem("Show Tarn Moon again"), "the menu knows they're hidden")
    eq(ns.CharHidden(AltsForeverDB.chars["Tarn Moon"]), false)
    eq(ns.IsCharHidden("Tarn Moon"), true)
end)

test("/af hide and /af unhide by name; forgetting a hidden character drops it from the list", function()
    local ns = hideStart()
    wow.printed = {}
    SlashCmdList.ALTSFOREVER("hide")
    assert(wow.printed[1]:find("/af unhide", 1, true), "none hidden: how to use it")
    SlashCmdList.ALTSFOREVER("hide tarn moon")
    eq(AltsForeverDB.hiddenChars["Tarn Moon"], true)
    SlashCmdList.ALTSFOREVER("hide")
    eq(wow.printed[#wow.printed], "|cff66ccffAlts Forever|r: Hidden characters: Tarn Moon")
    SlashCmdList.ALTSFOREVER("hide Nobody")
    assert(wow.printed[#wow.printed]:find("Nobody", 1, true))
    SlashCmdList.ALTSFOREVER("unhide Tarn Moon")
    eq(AltsForeverDB.hiddenChars, nil)
    ns.SetCharHidden("Old Timer", true)
    ns.ForgetCharacter("Old Timer")
    eq(AltsForeverDB.hiddenChars, nil, "forgotten: off the list")
end)

test("a damaged hidden list is repaired at load", function()
    local ns = wow.load(FILES)
    wow.login({ v = 2, hiddenChars = { ["Tarn Moon"] = true, [5] = true, ["Bad"] = "yes" }, hideHintSeen = "x",
        chars = { ["Tarn Moon"] = alt("Tarn Moon", "DRUID", {}) } })
    eq(AltsForeverDB.hiddenChars[5], nil)
    eq(AltsForeverDB.hiddenChars["Bad"], nil)
    eq(AltsForeverDB.hiddenChars["Tarn Moon"], true)
    eq(AltsForeverDB.hideHintSeen, nil)
end)
