-- Tests: characters marked done levelling, and which game account each is on. Loaded by
-- tests/run.lua. Two players' requests (2026-12-23).

local function tip(frame)
    frame.scripts.OnEnter(frame)
    return textOf(GameTooltip.lines)
end

local function rowFor(key)
    for _, row in ipairs(overviewRows()) do
        if row.key == key then return row end
    end
end

local function order()
    local keys = {}
    for _, row in ipairs(overviewRows()) do keys[#keys + 1] = row.key end
    return table.concat(keys, ", ")
end

-- Three alts short of 60 with rested XP: Bank Alt has the most.
local function restStart()
    local ns = wow.load(FILES)
    wow.now = NOW
    local function a(name, rested)
        return alt(name, "ROGUE", { level = 35, xp = 10, xpMax = 1000, rested = rested, resting = true, updated = NOW })
    end
    wow.login({ v = 2, chars = { ["Bank Alt"] = a("Bank Alt", 1200), ["Lead Alt"] = a("Lead Alt", 900), ["Slow Alt"] = a("Slow Alt", 100),
        ["Top Alt"] = alt("Top Alt", "MAGE", { level = 60, updated = NOW }) } })
    return ns
end

test("done levelling: no rested XP, sorted last, as at the maximum level; and back again", function()
    local ns = restStart()
    SlashCmdList.ALTSFOREVER("")
    ns.SortOverview("rested")
    eq(order():match("^[^,]+"), "Bank Alt")
    ns.ShowCharacterMenu(UIParent, "Bank Alt")
    local item = wow.menuItem("Done levelling")
    eq(item.kind, "checkbox"); eq(item.isSelected(), false)
    item.setSelected()
    local bank = ns.db.chars["Bank Alt"]
    eq(item.isSelected(), true)
    eq(bank.doneLevelling, true); eq(bank.doneLevellingAt, NOW)
    eq(bank.rested, 1200, "still known")
    -- The open overview followed: what a level 60 shows, and sorted among those without.
    local row, top = rowFor("Bank Alt"), rowFor("Top Alt")
    eq(cell(row, 4), cell(top, 4)); eq(cell(row, 5), cell(top, 5))
    eq(order():match("^[^,]+"), "Lead Alt")
    assert(order():find("Slow Alt.*Bank Alt"), order())
    local text = tip(row)
    assert(text:find("Done levelling", 1, true) and not text:find("Rested", 1, true), text)
    for _, fact in ipairs(ns.CharacterFacts("Bank Alt", bank, NOW)) do assert(fact[1] ~= "Rested", "not on their page") end
    -- The XP bar's list.
    GameTooltip:SetOwner(UIParent, "ANCHOR_TOP")
    ns.AddXPLines(GameTooltip, true)
    text = textOf(GameTooltip.lines)
    assert(text:find("Lead", 1, true) and not text:find("Bank", 1, true), text)
    -- Unticked.
    wow.now = NOW + 5
    ns.ShowCharacterMenu(UIParent, "Bank Alt")
    wow.menuItem("Done levelling").setSelected()
    eq(bank.doneLevelling, nil); eq(bank.doneLevellingAt, NOW + 5)
    eq(order():match("^[^,]+"), "Bank Alt")
    -- At the maximum there's nothing to tick.
    ns.ShowCharacterMenu(UIParent, "Top Alt")
    eq(wow.menuItem("Done levelling"), nil)
end)

-- Aldric (you) and Main Two on this account, two on another, one from before accounts were kept.
local function accountStart(saved)
    local ns = wow.load(FILES)
    wow.now = NOW
    wow.login(saved or { v = 2, account = "aaa", chars = {
        ["Main Two"] = alt("Main Two", "ROGUE", { account = "aaa", played = 500, level = 9 }),
        ["Brak Iron"] = alt("Brak Iron", "WARRIOR", { account = "bbb", played = 900, level = 8 }),
        ["Zed Iron"] = alt("Zed Iron", "WARRIOR", { account = "bbb", played = 10, level = 7 }),
        ["Old Timer"] = alt("Old Timer", "PRIEST", { level = 6 }),
    } })
    return ns
end

test("the Account column shows itself with two accounts known, named by the most played or by you", function()
    local ns = accountStart()
    SlashCmdList.ALTSFOREVER("")
    eq(ns.ColumnShown("account"), true)
    eq(cell(rowFor("Aldric"), 22), "Main"); eq(cell(rowFor("Main Two"), 22), "Main")
    eq(cell(rowFor("Zed Iron"), 22), "Brak"); eq(cell(rowFor("Old Timer"), 22), G .. "?|r")
    assert(tip(rowFor("Zed Iron")):find("Account", 1, true))
    assert(not tip(rowFor("Old Timer")):find("Account", 1, true), "not known: not said")
    ns.SortOverview("account")
    assert(order():find("Iron.*Iron.*Old Timer$"), order())
    -- Naming it, from any of its characters.
    ns.ShowCharacterMenu(UIParent, "Zed Iron")
    wow.menuItem("Name their account...").fn()
    eq(wow.popup.which, "ALTSFOREVER_ACCOUNT"); eq(wow.popup.text, "Zed Iron"); eq(wow.popup.data, "bbb")
    local dialog = StaticPopupDialogs.ALTSFOREVER_ACCOUNT
    local text, hidden = "x", false
    local box = { SetText = function(_, t) text = t end, GetText = function() return text end, HighlightText = function() end,
        SetFocus = function() end, GetParent = function() return { Hide = function() hidden = true end } end }
    local popup = { GetEditBox = function() return box end }
    dialog.OnShow(popup, "bbb")
    eq(text, "", "the automatic name isn't typed in for you")
    text = "  Bank |cffff0000 "
    dialog.OnAccept(popup, "bbb")
    eq(ns.db.accountNames.bbb, "Bank cffff0000", "trimmed, no colour codes")
    text = "Bank"
    dialog.EditBoxOnEnterPressed(box, "bbb")
    eq(hidden, true)
    eq(cell(rowFor("Brak Iron"), 22), "Bank"); eq(cell(rowFor("Zed Iron"), 22), "Bank")
    dialog.OnShow(popup, "bbb")
    eq(text, "Bank")
    eq(order():match("^[^,]+"):match("Iron"), "Iron", "sorted by the new name at once")
    -- The instance count in the footer and the Lockouts window go by it too.
    ns.db.chars["Brak Iron"].runs = { { at = NOW - 60, map = 389, name = "Ragefire Chasm" } }
    assert(ns.InstanceText(NOW):find("Bank ", 1, true), ns.InstanceText(NOW))
    ns.ToggleLockouts()
    local seen = false
    for _, line in ipairs(AltsForeverLockoutsFrame.lines) do seen = seen or line.a.text == "Bank" end
    eq(seen, true)
    -- Emptied: the automatic name, nothing left stored.
    text = "   "
    dialog.OnAccept(popup, "bbb")
    eq(ns.db.accountNames, nil)
    eq(cell(rowFor("Brak Iron"), 22), "Brak")
end)

test("two accounts whose most played characters share a first name go by the full names", function()
    local saved = { v = 2, account = "aaa", chars = {
        ["Kuro Don"] = alt("Kuro Don", "ROGUE", { account = "aaa", played = 500, level = 9 }),
        ["Ann Low"] = alt("Ann Low", "ROGUE", { account = "aaa", level = 3 }),
        ["Kuro Longbraid"] = alt("Kuro Longbraid", "WARRIOR", { account = "bbb", played = 900, level = 8 }),
        ["Zed Iron"] = alt("Zed Iron", "WARRIOR", { account = "bbb", played = 10, level = 7 }) } }
    saved.chars["Zed Iron"].runs = { { at = NOW - 60, map = 389, name = "Ragefire Chasm" } }
    local ns = accountStart(saved)
    SlashCmdList.ALTSFOREVER("")
    eq(cell(rowFor("Ann Low"), 22), "Kuro Don"); eq(cell(rowFor("Zed Iron"), 22), "Kuro Longbraid")
    ns.SortOverview("account")
    eq(order(), "Aldric, Kuro Don, Ann Low, Kuro Longbraid, Zed Iron", "each account together")
    assert(ns.InstanceText(NOW):find("Kuro Longbraid 1", 1, true), ns.InstanceText(NOW))
    ns.ToggleLockouts()
    local seen = false
    for _, line in ipairs(AltsForeverLockoutsFrame.lines) do seen = seen or line.a.text == "Kuro Longbraid's account" end
    eq(seen, true)
    -- One named: the other can have the first name to itself, unless that's the name given.
    ns.SetAccountName("bbb", "Bank")
    eq(cell(rowFor("Ann Low"), 22), "Kuro")
    ns.SetAccountName("bbb", "Kuro")
    eq(cell(rowFor("Ann Low"), 22), "Kuro Don"); eq(cell(rowFor("Zed Iron"), 22), "Kuro")
end)

test("the accounts are read once per overview refresh, not once per row", function()
    local ns = accountStart()
    SlashCmdList.ALTSFOREVER("")
    local n, read = 0, ns.ReadAccounts
    ns.ReadAccounts = function() n = n + 1 return read() end
    ns.RefreshOverview()
    eq(n, 1)
    SlashCmdList.ALTSFOREVER("columns account")
    eq(ns.ColumnShown("account"), false)
    wow.printed = {}
    SlashCmdList.ALTSFOREVER("columns nonsense")
    assert(table.concat(wow.printed, " "):find("account", 1, true), "the column list names it")
end)

test("a saved sort by account holds from the first opening after login", function()
    local ns = accountStart({ v = 2, account = "aaa", overviewSort = "account", accountNames = { aaa = "Zoo", bbb = "Bank" }, chars = {
        ["Main Two"] = alt("Main Two", "ROGUE", { account = "aaa", level = 60 }),
        ["Zed Iron"] = alt("Zed Iron", "WARRIOR", { account = "bbb", level = 7 }) } })
    eq(table.concat(ns.OverviewOrder(), ", "), "Zed Iron, Main Two, Aldric")
end)

test("with one account there's no Account column, tooltip line or menu entry", function()
    local ns = accountStart({ v = 2, account = "aaa", chars = {
        ["Main Two"] = alt("Main Two", "ROGUE", { account = "aaa", level = 9 }), ["Old Timer"] = alt("Old Timer", "PRIEST", { level = 6 }) } })
    SlashCmdList.ALTSFOREVER("")
    eq(ns.ColumnShown("account"), false)
    assert(not tip(rowFor("Main Two")):find("Account", 1, true))
    ns.ShowCharacterMenu(UIParent, "Main Two")
    eq(wow.menuItem("Name their account..."), nil)
end)

test("damaged levelling and account fields are dropped at load, good ones kept", function()
    local ns = accountStart({ v = 2, accountNames = { aaa = 5, bbb = "Bank", [3] = "x" }, chars = {
        ["Main Two"] = alt("Main Two", "ROGUE", { doneLevelling = "yes", doneLevellingAt = "x" }),
        ["Zed Iron"] = alt("Zed Iron", "ROGUE", { doneLevelling = true, doneLevellingAt = 7 }) } })
    eq(ns.db.accountNames.aaa, nil); eq(ns.db.accountNames.bbb, "Bank"); eq(ns.db.accountNames[3], nil)
    eq(ns.db.chars["Main Two"].doneLevelling, nil); eq(ns.db.chars["Main Two"].doneLevellingAt, nil)
    eq(ns.db.chars["Zed Iron"].doneLevelling, true)
    ns = accountStart({ v = 2, accountNames = { aaa = 5 }, chars = {} })
    eq(ns.db.accountNames, nil)
end)
