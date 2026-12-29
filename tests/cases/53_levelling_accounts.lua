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
    wow.menuItem("Account", "Rename...").fn()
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

test("with one account there's no Account column or tooltip line", function()
    local ns = accountStart({ v = 2, account = "aaa", chars = {
        ["Main Two"] = alt("Main Two", "ROGUE", { account = "aaa", level = 9 }), ["Old Timer"] = alt("Old Timer", "PRIEST", { level = 6 }) } })
    SlashCmdList.ALTSFOREVER("")
    eq(ns.ColumnShown("account"), false)
    assert(not tip(rowFor("Main Two")):find("Account", 1, true))
end)

-- One saved file for every account (they share a WTF folder; a player, 2026-12-25): all of
-- them "aaa" until put on another by hand.
local function sharedStart(saved)
    return accountStart(saved or { v = 2, account = "aaa", chars = {
        ["Main Two"] = alt("Main Two", "ROGUE", { account = "aaa", played = 500, level = 9 }),
        ["Brak Iron"] = alt("Brak Iron", "WARRIOR", { account = "aaa", played = 300, level = 8 }),
        ["Zed Iron"] = alt("Zed Iron", "WARRIOR", { account = "aaa", played = 10, level = 7 }),
        ["Old Timer"] = alt("Old Timer", "PRIEST", { level = 6 }) } })
end

-- The Account entries of a character's menu: "*" before the ones picked.
local function accountMenu(ns, key)
    ns.ShowCharacterMenu(UIParent, key)
    local out = {}
    for _, item in ipairs(wow.menuItem("Account").items) do
        out[#out + 1] = (item.isSelected and item.isSelected() and "*" or "") .. item.text
    end
    return table.concat(out, ", ")
end

-- Typing a name into the New account pop-up, accepted by its button or Enter.
local function newAccount(ns, key, name, enter)
    ns.ShowCharacterMenu(UIParent, key)
    wow.menuItem("Account", "New account...").fn()
    eq(wow.popup.which, "ALTSFOREVER_NEWACCOUNT"); eq(wow.popup.text, key); eq(wow.popup.data, key)
    local dialog, text, hidden = StaticPopupDialogs.ALTSFOREVER_NEWACCOUNT, "left over", false
    local box = { SetText = function(_, t) text = t end, GetText = function() return text end, HighlightText = function() end,
        SetFocus = function() end, GetParent = function() return { Hide = function() hidden = true end } end }
    local popup = { GetEditBox = function() return box end }
    dialog.OnShow(popup, key)
    eq(text, "", "starts empty")
    text = name
    if enter then
        dialog.EditBoxOnEnterPressed(box, key)
        eq(hidden, true)
    else
        dialog.OnAccept(popup, key)
    end
end

test("accounts sharing one saved file: a character is put on another account by hand", function()
    local ns = sharedStart()
    SlashCmdList.ALTSFOREVER("")
    eq(ns.ColumnShown("account"), false, "all one account to begin with")
    eq(accountMenu(ns, "Brak Iron"), "*Automatic (Main), New account..., Rename...")
    newAccount(ns, "Brak Iron", "  Second ")
    -- The column shows itself, and only Brak moved.
    eq(ns.ColumnShown("account"), true)
    eq(cell(rowFor("Brak Iron"), 22), "Second"); eq(cell(rowFor("Zed Iron"), 22), "Main")
    eq(accountMenu(ns, "Brak Iron"), "Automatic (Main), *Second, New account..., Rename...")
    -- The next one is picked from the list.
    eq(accountMenu(ns, "Zed Iron"), "*Automatic (Main), Second, New account..., Rename...")
    wow.menuItem("Account", "Second").setSelected()
    eq(cell(rowFor("Zed Iron"), 22), "Second")
    eq(ns.db.chars["Zed Iron"].account, ns.db.chars["Brak Iron"].account)
    ns.SortOverview("account")
    assert(order():find("Iron.*Iron.*Old Timer$"), order())
    -- One whose account isn't known can be put on one too, and back to not known.
    eq(accountMenu(ns, "Old Timer"), "*Automatic, Main, Second, New account..., Rename...")
    eq(wow.menuItem("Account", "Rename...").enabled, false, "no account to name")
    wow.menuItem("Account", "Second").setSelected()
    eq(cell(rowFor("Old Timer"), 22), "Second")
    eq(accountMenu(ns, "Old Timer"), "Automatic, Main, *Second, New account..., Rename...")
    wow.menuItem("Account", "Automatic").setSelected()
    eq(ns.db.chars["Old Timer"].account, nil); eq(ns.db.chars["Old Timer"].autoAccount, nil)
    eq(cell(rowFor("Old Timer"), 22), G .. "?|r")
end)

test("the instances this hour are counted by the accounts chosen", function()
    local ns = sharedStart()
    local chars = ns.db.chars
    chars["Main Two"].runs = { { at = NOW - 60, map = 389, name = "Ragefire Chasm" } }
    chars["Brak Iron"].runs = { { at = NOW - 90, map = 389, name = "Ragefire Chasm" }, { at = NOW - 50, map = 36, name = "Deadmines" } }
    eq(#ns.InstanceCounts(NOW), 1); eq(ns.InstanceCounts(NOW)[1].n, 3)
    ns.MoveToNewAccount("Brak Iron", "Second")
    local text = ns.InstanceText(NOW)
    assert(text:find("Main 1/10, Second 2/10", 1, true), text)
    -- You on the other account: it's then "this account", listed first.
    ns.MoveToNewAccount("Aldric", "second")
    eq(ns.char.account, chars["Brak Iron"].account, "the same name in other letters is the same account")
    text = ns.InstanceText(NOW)
    assert(text:find("Second 2/10, Main 1/10", 1, true), text)
end)

test("the account chosen is kept when you log in on the character; Automatic puts them back", function()
    local ns = sharedStart()
    newAccount(ns, "Aldric", "Second", true)
    local second = ns.char.account
    assert(second ~= "aaa"); eq(ns.char.autoAccount, "aaa")
    ns = accountStart(ns.db)
    eq(ns.char.account, second, "not back on the file's account")
    eq(ns.db.account, "aaa", "which is still the same")
    eq(accountMenu(ns, "Aldric"), "Automatic (Main), *Second, New account..., Rename...")
    wow.menuItem("Account", "Automatic (Main)").setSelected()
    eq(ns.char.account, "aaa"); eq(ns.char.autoAccount, nil)
    -- Nobody on it any more: the account made by hand is gone, with its name.
    eq(ns.db.accountNames, nil)
    eq(accountMenu(ns, "Brak Iron"), "*Automatic (Main), New account..., Rename...")
end)

test("nothing typed makes no account; the account's own name means Automatic", function()
    local ns = sharedStart()
    newAccount(ns, "Brak Iron", "  | ")
    eq(ns.db.chars["Brak Iron"].account, "aaa"); eq(ns.db.accountNames, nil)
    newAccount(ns, "Brak Iron", "main")
    eq(ns.db.chars["Brak Iron"].account, "aaa"); eq(ns.db.chars["Brak Iron"].autoAccount, nil)
    eq(ns.db.accountNames, nil)
    -- Everyone moved off the file's own account: it's still there to go back to, by its name.
    ns.SetAccountName("aaa", "First")
    for _, key in ipairs({ "Aldric", "Main Two", "Brak Iron", "Zed Iron" }) do ns.MoveToNewAccount(key, "Second") end
    eq(ns.db.accountNames.aaa, "First")
    eq(accountMenu(ns, "Brak Iron"), "Automatic (First), *Second, New account..., Rename...")
    -- Typing that name means it, not a second account called First (Codex review).
    newAccount(ns, "Old Timer", "first")
    eq(ns.db.chars["Old Timer"].account, "aaa")
    newAccount(ns, "Brak Iron", "First")
    eq(ns.db.chars["Brak Iron"].account, "aaa"); eq(ns.db.chars["Brak Iron"].autoAccount, nil)
    eq(accountMenu(ns, "Zed Iron"), "Automatic (First), *Second, New account..., Rename...")
    -- The same name in other capitals, accented ones included.
    newAccount(ns, "Brak Iron", "Équipe")
    newAccount(ns, "Zed Iron", "équipe")
    assert(ns.db.chars["Brak Iron"].account ~= "aaa")
    local team = ns.db.chars["Brak Iron"].account
    eq(ns.db.chars["Zed Iron"].account, team)
    newAccount(ns, "Old Timer", "ÉQUIPE")
    eq(ns.db.chars["Old Timer"].account, team)
    -- An account without a given name, by its most played character's.
    ns = sharedStart({ v = 2, account = "aaa", chars = {
        ["Émile Noir"] = alt("Émile Noir", "ROGUE", { account = "bbb", played = 500, level = 9 }),
        ["Zed Iron"] = alt("Zed Iron", "WARRIOR", { account = "aaa", played = 10, level = 7 }) } })
    newAccount(ns, "Zed Iron", "émile")
    eq(ns.db.chars["Zed Iron"].account, "bbb"); eq(ns.db.accountNames, nil)
end)

-- A newer copy of a character arrives from Bob Smith's account.
local function bobSends(ns, key, c)
    ns.db.syncWith = { ["Bob Smith"] = true }
    syncOffer(ns, "Bob Smith", { [key] = c.updated })
    syncPump()
    syncFrom(ns, "Bob Smith", { k = "char", key = key, c = c })
    syncPump()
end

test("a sync keeps the account chosen here, whatever they say; Automatic is theirs", function()
    local ns = accountStart()
    ns.MoveToNewAccount("Zed Iron", "Third")
    local zed = ns.db.chars["Zed Iron"]
    local third = zed.account
    eq(zed.autoAccount, "bbb")
    bobSends(ns, "Zed Iron", alt("Zed Iron", "WARRIOR", { account = "ccc", level = 12, updated = NOW + 100 }))
    eq(zed.level, 12, "the newer copy came in")
    eq(zed.account, third); eq(zed.autoAccount, "ccc", "Automatic is what they say now")
    -- Put on another by hand on their side too: ours still holds, theirs is a click away.
    bobSends(ns, "Zed Iron", alt("Zed Iron", "WARRIOR", { account = "ddd", autoAccount = "ccc", level = 13, updated = NOW + 200 }))
    eq(zed.level, 13); eq(zed.account, third); eq(zed.autoAccount, "ddd")
    ns.MoveToAccount("Zed Iron", nil)
    eq(zed.account, "ddd"); eq(zed.autoAccount, nil)
end)

test("a choice made here outlives a sync that agrees with it for a while (Codex review)", function()
    local ns = accountStart()
    SlashCmdList.ALTSFOREVER("")
    ns.SetAccountName("aaa", "First")
    ns.SetAccountName("bbb", "Other")
    ns.MoveToAccount("Zed Iron", "aaa")
    local zed = ns.db.chars["Zed Iron"]
    local function sent(at, account)
        bobSends(ns, "Zed Iron", alt("Zed Iron", "WARRIOR", { account = account, level = 12, updated = at,
            runs = { { at = NOW - 60, left = NOW - 30, map = 389, name = "Ragefire Chasm" } } }))
        eq(zed.updated, at)
    end
    local function count(id)
        for _, e in ipairs(ns.InstanceCounts(NOW)) do if e.id == id then return e.n end end
        return 0
    end
    sent(NOW + 100, "aaa")
    eq(zed.account, "aaa"); eq(zed.autoAccount, "aaa", "still chosen")
    local menu = accountMenu(ns, "Zed Iron")
    assert(menu:find("^Automatic %(First%), %*First, "), menu)
    -- Picking the one already picked, from the menu or by its name, changes nothing.
    wow.menuItem("Account", "First").setSelected()
    eq(zed.autoAccount, "aaa")
    newAccount(ns, "Zed Iron", "first")
    eq(zed.autoAccount, "aaa")
    sent(NOW + 200, "bbb")
    eq(zed.account, "aaa"); eq(zed.autoAccount, "bbb"); eq(count("aaa"), 1); eq(count("bbb"), 0)
    -- Automatic while they agree is Automatic from then on.
    sent(NOW + 300, "aaa")
    accountMenu(ns, "Zed Iron")
    wow.menuItem("Account", "Automatic (First)").setSelected()
    eq(zed.account, "aaa"); eq(zed.autoAccount, nil)
    menu = accountMenu(ns, "Zed Iron")
    assert(menu:find("^%*Automatic %(First%), ") and not menu:find("), First", 1, true), menu)
    sent(NOW + 400, "bbb")
    eq(zed.account, "bbb"); eq(count("bbb"), 1); eq(count("aaa"), 0)
end)

test("a choice holds at login too when it's this saved file's own account", function()
    local ns = sharedStart()
    ns.char.account, ns.char.autoAccount = "aaa", "bbb" -- synced from another account, chosen here
    ns = accountStart(ns.db)
    eq(ns.char.account, "aaa"); eq(ns.char.autoAccount, "aaa")
    ns.MoveToAccount("Aldric", nil)
    eq(ns.char.account, "aaa"); eq(ns.char.autoAccount, nil)
end)

test("an account chosen on the other side comes across, and so does going back to Automatic (Codex review)", function()
    local ns = accountStart()
    -- One we have and one we don't, both put on "hand" there; an instance each this hour.
    local function theirs(key, at, account, mark)
        return alt(key, "WARRIOR", { account = account, autoAccount = mark, played = 5, level = 12, updated = at,
            runs = { { at = NOW - 60, left = NOW - 30, map = key == "Zed Iron" and 389 or 36, name = "Somewhere" } } })
    end
    for _, key in ipairs({ "Zed Iron", "New Face" }) do bobSends(ns, key, theirs(key, NOW + 100, "hand", "ccc")) end
    local zed, new = ns.db.chars["Zed Iron"], ns.db.chars["New Face"]
    local function counts()
        local out = {}
        for _, e in ipairs(ns.InstanceCounts(NOW)) do if e.n > 0 then out[#out + 1] = e.id .. " " .. e.n end end
        return table.concat(out, ", ")
    end
    eq(zed.account, "hand"); eq(new.account, "hand"); eq(counts(), "hand 2")
    eq(zed.autoAccount, nil, "not a choice made here"); eq(new.autoAccount, nil)
    -- There they went back to Automatic, and played on.
    for _, key in ipairs({ "Zed Iron", "New Face" }) do bobSends(ns, key, theirs(key, NOW + 200, "ccc")) end
    eq(zed.account, "ccc"); eq(new.account, "ccc"); eq(counts(), "ccc 2")
end)

test("a character sent in a sync doesn't say its account was chosen by hand", function()
    local ns = accountStart()
    ns.MoveToNewAccount("Zed Iron", "Third")
    local zed = ns.db.chars["Zed Iron"]
    ns.db.syncWith = { ["Bob Smith"] = true }
    syncOffer(ns, "Bob Smith", {})
    syncPump()
    syncFrom(ns, "Bob Smith", { k = "want", keys = { "Zed Iron" } })
    syncPump()
    local sent
    for _, m in ipairs(syncSent(ns)) do if m.k == "char" and m.key == "Zed Iron" then sent = m.c end end
    assert(sent, "Zed went")
    eq(sent.account, zed.account); eq(sent.autoAccount, nil)
    eq(zed.autoAccount, "bbb", "still a choice here")
end)

test("damaged levelling and account fields are dropped at load, good ones kept", function()
    local ns = accountStart({ v = 2, accountNames = { aaa = 5, bbb = "Bank", [3] = "x" }, chars = {
        ["Main Two"] = alt("Main Two", "ROGUE", { doneLevelling = "yes", doneLevellingAt = "x" }),
        ["Zed Iron"] = alt("Zed Iron", "ROGUE", { doneLevelling = true, doneLevellingAt = 7 }) } })
    eq(ns.db.accountNames.aaa, nil); eq(ns.db.accountNames.bbb, "Bank"); eq(ns.db.accountNames[3], nil)
    eq(ns.db.chars["Main Two"].doneLevelling, nil); eq(ns.db.chars["Main Two"].doneLevellingAt, nil)
    eq(ns.db.chars["Zed Iron"].doneLevelling, true)
    ns = accountStart({ v = 2, account = "aaa", chars = {
        ["Main Two"] = alt("Main Two", "ROGUE", { account = "bbb", autoAccount = 7, guild = {} }),
        ["Zed Iron"] = alt("Zed Iron", "ROGUE", { autoAccount = "aaa" }) } })
    eq(ns.db.chars["Main Two"].account, "bbb"); eq(ns.db.chars["Main Two"].autoAccount, nil); eq(ns.db.chars["Main Two"].guild, nil)
    eq(ns.db.chars["Zed Iron"].autoAccount, nil, "chosen, but no account: not a choice")
    ns = accountStart({ v = 2, accountNames = { aaa = 5 }, chars = {} })
    eq(ns.db.accountNames, nil)
end)
