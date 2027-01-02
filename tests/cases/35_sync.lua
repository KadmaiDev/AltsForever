-- Tests: swapping characters with another game account by addon whispers (Sync.lua).
-- Loaded by tests/run.lua. The other side is played by hand: its messages are built with
-- the addon's own encoder and fired as CHAT_MSG_ADDON.

-- Every payload sent to `target` (or anyone), decoded, in order.
function syncSent(ns, target)
    local list, buf = {}, {}
    for _, m in ipairs(wow.sent) do
        eq(m[1], "AltsForever"); eq(m[3], "WHISPER")
        if not target or m[4] == target then
            local mark, body = m[2]:sub(1, 1), m[2]:sub(2)
            local who = m[4]
            if mark == "a" then
                list[#list + 1] = assert(ns.SyncDecode(body), body)
            elseif mark == "b" then
                buf[who] = body
            else
                buf[who] = buf[who] .. body
                if mark == "d" then list[#list + 1] = assert(ns.SyncDecode(buf[who])) end
            end
        end
    end
    return list
end

function syncKinds(list)
    local t = {}
    for i, msg in ipairs(list) do t[i] = msg.k end
    return table.concat(t, ",")
end

-- The other side sends a payload, in pieces as the addon would.
function syncFrom(ns, sender, payload)
    local pieces = ns.SyncPieces(ns.SyncEncode(payload))
    for i, piece in ipairs(pieces) do
        local mark = #pieces == 1 and "a" or i == 1 and "b" or i == #pieces and "d" or "c"
        wow.fire("CHAT_MSG_ADDON", "AltsForever", mark .. piece, "WHISPER", sender)
    end
end

-- Sends everything queued (each message waits on a timer after the first). The checks on a
-- running swap and the 10 minute check are left waiting: with the clock stopped they'd run
-- for ever.
function syncPump()
    for _ = 1, 1000 do
        local due, later = {}, {}
        for _, fn in ipairs(wow.timers) do
            local list = wow.delays[fn] >= 100 and later or due
            list[#list + 1] = fn
        end
        if #due == 0 then return end
        wow.timers = later
        for _, fn in ipairs(due) do fn() end
    end
    error("never finished")
end

-- Someone trusted starts a swap (a new one each time), offering these: { [name] = stamp }.
function syncOffer(ns, sender, have)
    syncFrom(ns, sender, { k = "hello", v = 1, have = have })
end

function syncPrinted() return table.concat(wow.printed, "\n") end

local function deepEq(a, b, path)
    path = path or "value"
    if type(a) ~= "table" or type(b) ~= "table" then return eq(a, b, path) end
    for k, v in pairs(a) do deepEq(v, b[k], path .. "." .. tostring(k)) end
    for k in pairs(b) do assert(a[k] ~= nil, path .. "." .. tostring(k) .. " is extra") end
end

-- You (Aldric) with Tarn Moon on this account, and one character forgotten yesterday.
local function syncStart()
    local ns = wow.load(FILES)
    wow.now = NOW
    wow.login({ v = 2, forgotten = { ["Gone Away"] = NOW - DAY }, chars = {
        ["Tarn Moon"] = alt("Tarn Moon", "DRUID", { updated = NOW - DAY, bags = { [118] = 2 } }) } })
    runTimers()
    wow.printed, wow.sent = {}, {}
    return ns
end

test("sync messages encode and decode every kind of value the saved data holds", function()
    local ns = wow.load(FILES)
    local v = { k = "char", n = -3.25, big = 1792713600, t = true, f = false, empty = "",
        s = "a|b;c~d\n\t\1é中~41$#{}:!?",
        link = "|cff1eff00|Hitem:2589::::::::|h[Linen Cloth]|h|r",
        arr = { 1, 0, 0, 2589020 }, map = { [2589] = 20, [118] = 5, [-2] = 1 },
        mixed = { "x", "y", key = "z", [10] = 4 }, nested = { a = { b = { c = {} } } } }
    local text = ns.SyncEncode(v)
    assert(not text:find("[%c|]"), "no control characters or pipes on the wire: " .. text)
    deepEq(ns.SyncDecode(text), v)
    deepEq(ns.SyncDecode(ns.SyncEncode({ a = print, b = 1, [print] = 2, 3, print, 4 })), { b = 1, 3, [3] = 4 },
        "what can't be sent is left out")
    eq(ns.SyncEncode(0 / 0), nil); eq(ns.SyncEncode(math.huge), nil)
end)

test("malformed or hostile sync messages decode to nothing", function()
    local ns = wow.load(FILES)
    for _, bad in ipairs({ "", "{", "$abc", "#", "#1#2", "{:#1}", "{:#1#2", "x", "{#1:{}#2}",
        "#1e999", "#nan", "{" .. ("{"):rep(20) .. ("}"):rep(21) }) do
        eq(ns.SyncDecode(bad), nil, bad)
    end
    eq(ns.SyncDecode(nil), nil); eq(ns.SyncDecode(5), nil)
end)

test("sync pieces stay within the game's 255 bytes and never cut a character in two", function()
    local ns = wow.load(FILES)
    local s = ("a中é"):rep(200)
    local pieces = ns.SyncPieces(s)
    assert(#pieces >= 5)
    for _, p in ipairs(pieces) do
        assert(#p <= 250, #p)
        local first = p:byte(1)
        assert(first < 0x80 or first >= 0xC0, "starts inside a character")
    end
    eq(table.concat(pieces), s)
end)

test("/af sync: hello, then each side asks for what it lacks or has older, and they swap", function()
    local ns = syncStart()
    SlashCmdList.ALTSFOREVER("sync Bob Smith")
    assert(syncPrinted():find("Asking Bob Smith to swap characters", 1, true))
    local hello = syncSent(ns, "Bob Smith")[1]
    eq(hello.k, "hello"); eq(hello.reply, nil); eq(hello.v, 1)
    eq(hello.have["Aldric"], NOW, "the character you're on is as of now")
    eq(hello.have["Tarn Moon"], NOW - DAY)

    -- Their answer (the game names them with a realm): what they have.
    syncFrom(ns, "Bob Smith-Realm", { k = "hello", v = 1, reply = true, have = {
        ["Bob Smith"] = NOW, ["New Alt"] = NOW - HOUR, ["Rhea Vale"] = NOW - HOUR, ["Tarn Moon"] = NOW - 2 * DAY,
        ["Aldric"] = NOW + DAY, ["Gone Away"] = NOW - 2 * DAY } })
    syncPump()
    local sent = syncSent(ns, "Bob Smith-Realm")
    eq(syncKinds(sent), "want")
    eq(table.concat(sent[1].keys, ","), "Bob Smith,New Alt,Rhea Vale",
        "not an older Tarn Moon, never you, nor one forgotten here and not played since")
    eq(ns.db.syncWith["Bob Smith"], true, "remembered once they answered")

    -- They ask for ours.
    wow.now = NOW + 60
    syncFrom(ns, "Bob Smith-Realm", { k = "want", keys = { "Aldric", "Tarn Moon", "Nobody" } })
    syncPump()
    sent = syncSent(ns, "Bob Smith-Realm")
    eq(syncKinds(sent), "want,plan,char,char,done")
    eq(sent[3].key, "Aldric"); eq(sent[3].c.updated, NOW + 60, "you, as of now")
    eq(sent[3].c.account, ns.db.account, "with the account you're on")
    eq(sent[4].key, "Tarn Moon"); eq(sent[4].c.bags[118], 2)
    eq(sent[5].n, 2)
    assert(syncPrinted():find("Sent 2 characters to Bob Smith.", 1, true))

    -- Theirs arrive, with the Lockouts and Dungeons windows open: they show as they come.
    SlashCmdList.ALTSFOREVER("lockouts")
    SlashCmdList.ALTSFOREVER("dungeons")
    assert(not lockoutWindow():find("Bob's account", 1, true), lockoutWindow())
    local link = "|cff1eff00|Hitem:2589::::::::|h[Linen Cloth]|h|r"
    syncFrom(ns, "Bob Smith-Realm", { k = "char", key = "Bob Smith",
        c = alt("Bob Smith", "WARRIOR", { updated = NOW, bags = { [2589] = 3 },
            gear = { [1] = link }, quests = "5723;;;1", saves = { ["Molten Core"] = NOW + DAY }, recipes = { Tailoring = { ["bolt of linen cloth"] = true } },
            account = "theirs", runs = { { at = NOW - 600, left = NOW - 60, map = 389, zone = 53, name = "Ragefire Chasm" } },
            cooldowns = { Tailoring = { Mooncloth = NOW + 5 * HOUR } } }),
        ri = { Tailoring = { ["bolt of linen cloth"] = "75;Bolt of Linen Cloth;2996,2589:2" } }, fn = { [72] = "Stormwind" } })
    syncFrom(ns, "Bob Smith-Realm", { k = "char", key = "New Alt", rs = "pvp",
        c = alt("New Alt", "MAGE", { realm = "Other", faction = "Horde", updated = NOW - HOUR }) })
    -- A realm whose name doesn't say, on RP-PvP (Codex review, 2026-11-27).
    syncFrom(ns, "Bob Smith-Realm", { k = "char", key = "Rhea Vale", rs = "rppvp",
        c = alt("Rhea Vale", "PRIEST", { realm = "Forever-9", faction = "Horde", updated = NOW - HOUR }) })
    syncFrom(ns, "Bob Smith-Realm", { k = "char", key = "Aldric", c = alt("Aldric", "MAGE", { updated = NOW + DAY, money = 1 }) })
    syncFrom(ns, "Bob Smith-Realm", { k = "char", key = "Tarn Moon", c = alt("Tarn Moon", "DRUID", { updated = NOW - 2 * DAY }) })
    syncFrom(ns, "Bob Smith-Realm", { k = "done", n = 3 })
    assert(syncPrinted():find("Got 3 characters from Bob Smith.", 1, true), syncPrinted())
    local window = lockoutWindow()
    assert(window:find("Bob's account | 1/10", 1, true) and window:find("Molten Core | Saved", 1, true), window)
    local named = false
    for _, fs in ipairs(AltsForeverDungeonsFrame.names.texts) do named = named or fs:IsShown() and fs.text:find("Bob", 1, true) end
    assert(named, "in the Dungeons window")
    local bob = ns.db.chars["Bob Smith"]
    eq(bob.quests, "5723;;;1")
    eq(bob.bags[2589], 3); eq(bob.gear[1], link); eq(bob.saves["Molten Core"], NOW + DAY)
    eq(bob.account, "theirs"); eq(bob.runs[1].zone, 53); eq(bob.runs[1].name, "Ragefire Chasm")
    eq(ns.db.chars["New Alt"].class, "MAGE")
    eq(ns.char.money, wow.money, "the character you're on is never overwritten")
    eq(ns.db.chars["Tarn Moon"].bags[118], 2, "an older copy is ignored")
    eq(ns.db.recipeInfo.Tailoring["bolt of linen cloth"], "75;Bolt of Linen Cloth;2996,2589:2")
    eq(ns.db.factions[72], "Stormwind")
    eq(ns.db.rulesets["Other"], "pvp")
    -- Their cooldowns: the chat reminder waits for the one coming ready.
    local waits = false
    for _, fn in ipairs(wow.timers) do
        if wow.delays[fn] == NOW + 5 * HOUR - wow.now + 1 then waits = true end
    end
    assert(waits, "a wait for Bob's Mooncloth")
    eq(ns.db.rulesets["Forever-9"], "rppvp", "RP-PvP kept")
    eq(ns.RulesetLabel("Forever-9"), "RP-PvP")

    -- Item tooltips count them now.
    local text = textOf(wow.hover(GameTooltip, 2589))
    assert(text:find("Bob Smith", 1, true), text)
end)

test("a stranger's hello asks the player first; accepting swaps, declining says no", function()
    local ns = syncStart()
    syncFrom(ns, "Cara Lin", { k = "hello", v = 1, have = { ["Cara Lin"] = NOW, ["Tarn Moon"] = NOW } })
    eq(wow.popup.which, "ALTSFOREVER_SYNC"); eq(wow.popup.text, "Cara Lin")
    eq(syncKinds(syncSent(ns, "Cara Lin")), "asking")
    -- Someone else meanwhile: busy.
    syncFrom(ns, "Dee Vo", { k = "hello", v = 1, have = {} })
    syncPump()
    eq(syncKinds(syncSent(ns, "Dee Vo")), "busy")
    -- Nothing is taken from them before the player agrees.
    syncFrom(ns, "Cara Lin", { k = "char", key = "Cara Lin", c = alt("Cara Lin", "PRIEST", { updated = NOW }) })
    eq(ns.db.chars["Cara Lin"], nil)

    StaticPopupDialogs.ALTSFOREVER_SYNC.OnAccept(nil, wow.popup.data)
    eq(AltsForeverSyncFrame:IsShown(), true, "the player agreed, so the window shows how it goes")
    AltsForeverSyncFrame:Hide()
    syncPump()
    local sent = syncSent(ns, "Cara Lin")
    eq(syncKinds(sent), "asking,hello,want")
    eq(sent[2].reply, true); eq(sent[2].have["Tarn Moon"], NOW - DAY)
    eq(table.concat(sent[3].keys, ","), "Cara Lin,Tarn Moon")
    eq(ns.db.syncWith["Cara Lin"], true)
    syncFrom(ns, "Cara Lin", { k = "char", key = "Cara Lin", c = alt("Cara Lin", "PRIEST", { updated = NOW }) })
    eq(ns.db.chars["Cara Lin"].class, "PRIEST")

    -- Declined: no, and no second pop-up this session.
    ns = syncStart()
    syncFrom(ns, "Cara Lin", { k = "hello", v = 1, have = {} })
    StaticPopupDialogs.ALTSFOREVER_SYNC.OnCancel(nil, wow.popup.data)
    StaticPopupDialogs.ALTSFOREVER_SYNC.OnHide()
    wow.popup = nil
    syncFrom(ns, "Cara Lin", { k = "hello", v = 1, have = {} })
    eq(wow.popup, nil)
    syncPump()
    eq(syncKinds(syncSent(ns, "Cara Lin")), "asking,no,no")
    eq(ns.db.syncWith, nil)
end)

test("a character already known from an earlier sync is answered without asking", function()
    local ns = syncStart()
    syncFrom(ns, "Tarn Moon", { k = "hello", v = 1, have = { ["Tarn Moon"] = NOW } })
    eq(wow.popup, nil)
    syncPump()
    eq(syncKinds(syncSent(ns, "Tarn Moon")), "hello,want")
    -- In combat, they're told to wait instead.
    ns = syncStart()
    wow.inCombat = true
    syncFrom(ns, "Tarn Moon", { k = "hello", v = 1, have = {} })
    eq(syncKinds(syncSent(ns, "Tarn Moon")), "busy")
    wow.inCombat = nil
end)

test("a first name alone is nobody else's: not the character you asked, nor one of yours", function()
    local ns = syncStart()
    SlashCmdList.ALTSFOREVER("sync Bob Smith")
    syncFrom(ns, "Bob", { k = "hello", v = 1, reply = true, have = { ["Bob Smith"] = NOW } })
    eq(#syncSent(ns, "Bob"), 0, "not taken for Bob Smith's answer")
    eq(ns.db.syncWith, nil)
    -- "Tarn" isn't your Tarn Moon: a stranger, so the player is asked.
    syncFrom(ns, "Tarn", { k = "hello", v = 1, have = {} })
    eq(wow.popup.text, "Tarn")
end)

test("asking with no answer gives up; while their player reads the pop-up it waits", function()
    local ns = syncStart()
    SlashCmdList.ALTSFOREVER("sync Bob Smith")
    syncPump()
    assert(syncPrinted():find("No answer from Bob Smith", 1, true))

    ns = syncStart()
    SlashCmdList.ALTSFOREVER("sync Bob Smith")
    syncFrom(ns, "Bob Smith", { k = "asking" })
    assert(syncPrinted():find("Waiting for Bob Smith to accept", 1, true))
    runTimers()
    eq(syncPrinted():find("No answer", 1, true), nil, "still waiting")
    syncPump()
    assert(syncPrinted():find("No answer from Bob Smith", 1, true))

    ns = syncStart()
    SlashCmdList.ALTSFOREVER("sync Bob Smith")
    syncFrom(ns, "Bob Smith", { k = "no" })
    assert(syncPrinted():find("Bob Smith declined.", 1, true))
end)

test("sync slows down when the game says so, waits out chat lockdown, and stops if they're offline", function()
    local ns = syncStart()
    wow.sendResults = { 3 } -- AddonMessageThrottle
    SlashCmdList.ALTSFOREVER("sync Bob Smith")
    eq(#wow.sent, 1)
    runTimers()
    eq(#wow.sent, 2, "sent again after a wait")
    eq(wow.sent[1][2], wow.sent[2][2])

    ns = syncStart()
    wow.sendResults = { 11 } -- AddOnMessageLockdown
    SlashCmdList.ALTSFOREVER("sync Bob Smith")
    eq(#wow.sent, 1)
    runTimers()
    eq(#wow.sent, 2, "sent again once the lockdown passed")
    eq(wow.sent[1][2], wow.sent[2][2])

    ns = syncStart()
    wow.chatLockdown = true
    SlashCmdList.ALTSFOREVER("sync Bob Smith")
    eq(#wow.sent, 0)
    wow.chatLockdown = nil
    runTimers()
    eq(#wow.sent, 1)

    ns = syncStart()
    wow.sendResults = { 12 } -- TargetOffline
    SlashCmdList.ALTSFOREVER("sync Bob Smith")
    assert(syncPrinted():find("Sync with Bob Smith stopped: they're not online.", 1, true), syncPrinted())
    syncPump()
    eq(syncPrinted():find("No answer", 1, true), nil, "already over")
end)

test("a forgotten character comes back from a sync only if played since", function()
    local ns = syncStart()
    ns.ForgetCharacter("Tarn Moon")
    eq(ns.db.forgotten["Tarn Moon"], NOW)
    syncFrom(ns, "Tarn Moon", { k = "hello", v = 1, -- no longer trusted: forgotten
        have = { ["Tarn Moon"] = NOW + 1, ["Gone Away"] = NOW } })
    eq(wow.popup.text, "Tarn Moon")
    StaticPopupDialogs.ALTSFOREVER_SYNC.OnAccept(nil, wow.popup.data)
    syncFrom(ns, "Tarn Moon", { k = "char", key = "Tarn Moon", c = alt("Tarn Moon", "DRUID", { updated = NOW - HOUR }) })
    eq(ns.db.chars["Tarn Moon"], nil, "not played since it was forgotten")
    syncFrom(ns, "Tarn Moon", { k = "char", key = "Gone Away", c = alt("Gone Away", "DRUID", { updated = NOW }) })
    eq(ns.db.chars["Gone Away"].class, "DRUID", "played since")
    eq(ns.db.forgotten["Gone Away"], nil)
end)

-- Codex review, 2026-11-28: a character online on the other account is always newer there,
-- and a copy of them from here never reaches it, so the whole-record swap lost the mark.
test("professions marked not levelled: the later choice wins, whatever the age of the rest", function()
    local ns = syncStart()
    ns.SetLevelling("Tarn Moon", "Cooking", false)
    local tarn = ns.db.chars["Tarn Moon"]
    syncFrom(ns, "Bob Smith", { k = "hello", v = 1, have = { ["Tarn Moon"] = NOW + HOUR } })
    StaticPopupDialogs.ALTSFOREVER_SYNC.OnAccept(nil, wow.popup.data)
    -- Online on their account: a newer copy without the mark.
    syncFrom(ns, "Bob Smith", { k = "char", key = "Tarn Moon", c = alt("Tarn Moon", "DRUID", { updated = NOW + HOUR, money = 7 }) })
    eq(tarn.money, 7, "the rest taken")
    eq(tarn.notLevelling.Cooking, true, "the mark kept")
    eq(tarn.notLevellingAt, NOW)
    -- Ticked again over there, later: theirs wins.
    syncOffer(ns, "Bob Smith", { ["Tarn Moon"] = NOW + 2 * HOUR })
    syncFrom(ns, "Bob Smith", { k = "char", key = "Tarn Moon", c = alt("Tarn Moon", "DRUID", { updated = NOW + 2 * HOUR, notLevellingAt = NOW + 90 }) })
    eq(tarn.notLevelling, nil); eq(tarn.notLevellingAt, NOW + 90)
    -- Unticked over there: taken too.
    syncOffer(ns, "Bob Smith", { ["Tarn Moon"] = NOW + 3 * HOUR })
    syncFrom(ns, "Bob Smith", { k = "char", key = "Tarn Moon", c = alt("Tarn Moon", "DRUID", { updated = NOW + 3 * HOUR,
        notLevelling = { Fishing = true }, notLevellingAt = NOW + 100 }) })
    eq(tarn.notLevelling.Fishing, true)
    -- Ticked here after that: kept against a newer copy holding their older choice.
    wow.now = NOW + 200
    ns.SetLevelling("Tarn Moon", "Fishing", true)
    eq(tarn.notLevelling, nil); eq(tarn.notLevellingAt, NOW + 200)
    syncOffer(ns, "Bob Smith", { ["Tarn Moon"] = NOW + 4 * HOUR })
    syncFrom(ns, "Bob Smith", { k = "char", key = "Tarn Moon", c = alt("Tarn Moon", "DRUID", { updated = NOW + 4 * HOUR,
        notLevelling = { Fishing = true }, notLevellingAt = NOW + 100 }) })
    eq(tarn.updated, NOW + 4 * HOUR, "the rest taken")
    eq(tarn.notLevelling, nil, "our later choice kept")
    eq(tarn.notLevellingAt, NOW + 200)
end)

-- Codex review, 2026-11-28 (round 2): a choice made for a character logged in on the other
-- account never reached it with the records, so the choices go with the hello too.
test("not-levelling choices go with the hello and reach the other side, the character logged in there too", function()
    local ns = syncStart()
    ns.SetLevelling("Tarn Moon", "Cooking", false)
    SlashCmdList.ALTSFOREVER("sync Bob Smith")
    local hello = syncSent(ns, "Bob Smith")[1]
    eq(hello.lv["Tarn Moon"].t, NOW); eq(hello.lv["Tarn Moon"].p.Cooking, true)
    eq(hello.lv["Aldric"], nil, "only characters with a choice")
    -- Their answer: a choice for the character you're on (never replaced as a whole), an
    -- older one for Tarn, one for a character we don't have, and junk.
    local version = ns.version
    syncFrom(ns, "Bob Smith-Realm", { k = "hello", v = 1, reply = true, have = {}, lv = {
        Aldric = { t = NOW - 60, p = { Fishing = true, Bad = "yes" } },
        ["Tarn Moon"] = { t = NOW - 60, p = {} },
        ["Nobody Here"] = { t = NOW, p = { Cooking = true } },
        ["Mira Vale"] = "junk" } })
    eq(ns.char.notLevelling.Fishing, true, "the character you're on takes it")
    eq(ns.char.notLevelling.Bad, nil)
    eq(ns.char.notLevellingAt, NOW - 60)
    assert(ns.version > version, "tooltips rebuilt")
    eq(ns.db.chars["Tarn Moon"].notLevelling.Cooking, true, "ours is later: kept")
    eq(ns.db.chars["Nobody Here"], nil, "nothing made up")
end)

-- Codex review, 2026-11-28 (rep-bars round 1): marking a profession stamped c.changed, so an
-- older copy of an alt offline on both accounts looked newest and replaced the newer one.
test("a not-levelling choice made on the older copy of a character doesn't replace the newer copy", function()
    local ns = syncStart()
    wow.now = NOW + 60
    ns.SetLevelling("Tarn Moon", "Cooking", false)
    local tarn = ns.db.chars["Tarn Moon"]
    SlashCmdList.ALTSFOREVER("sync Bob Smith")
    local hello = syncSent(ns, "Bob Smith")[1]
    eq(hello.have["Tarn Moon"], NOW - DAY, "still as old as what we saw of her")
    eq(hello.lv["Tarn Moon"].p.Cooking, true, "the choice goes on its own")
    wow.sent = {}
    -- Theirs is newer: we ask for it, and they don't ask for ours.
    syncFrom(ns, "Bob Smith", { k = "hello", v = 1, reply = true, have = { ["Tarn Moon"] = NOW - HOUR } })
    syncPump()
    local sent = syncSent(ns, "Bob Smith")
    eq(syncKinds(sent), "want")
    eq(table.concat(sent[1].keys, ","), "Tarn Moon")
    syncFrom(ns, "Bob Smith", { k = "char", key = "Tarn Moon", c = alt("Tarn Moon", "DRUID",
        { updated = NOW - HOUR, money = 99, bags = { [2589] = 5 } }) })
    eq(tarn.money, 99, "their newer observations taken"); eq(tarn.bags[2589], 5)
    eq(tarn.notLevelling.Cooking, true, "our later choice kept")
    eq(tarn.notLevellingAt, NOW + 60)
end)

test("not-levelling choices from a hello count only once the swap is accepted", function()
    local ns = syncStart()
    ns.SetLevelling("Tarn Moon", "Cooking", false)
    local lv = { ["Tarn Moon"] = { t = NOW + 5, p = {} } } -- ticked again over there, later
    syncFrom(ns, "Cy Dee", { k = "hello", v = 1, have = {}, lv = lv })
    eq(wow.popup.text, "Cy Dee")
    eq(ns.db.chars["Tarn Moon"].notLevelling.Cooking, true, "not while their player is asked")
    StaticPopupDialogs.ALTSFOREVER_SYNC.OnCancel(nil, wow.popup.data)
    eq(ns.db.chars["Tarn Moon"].notLevelling.Cooking, true, "declined: nothing taken")
    syncFrom(ns, "Bob Smith", { k = "hello", v = 1, have = {}, lv = lv })
    StaticPopupDialogs.ALTSFOREVER_SYNC.OnAccept(nil, wow.popup.data)
    eq(ns.db.chars["Tarn Moon"].notLevelling, nil, "accepted: their later tick taken")
    eq(ns.db.chars["Tarn Moon"].notLevellingAt, NOW + 5)
end)

test("done levelling: the later choice wins in a sync, whatever the age of the rest", function()
    local ns = syncStart()
    ns.SetDoneLevelling("Tarn Moon", true)
    SlashCmdList.ALTSFOREVER("sync Bob Smith")
    eq(syncSent(ns, "Bob Smith")[1].lv, nil, "not in the hello")
    syncFrom(ns, "Bob Smith", { k = "hello", v = 1, reply = true, have = {} })
    syncPump()
    local want = syncSent(ns, "Bob Smith")[2]
    eq(want.k, "want"); eq(want.dl["Tarn Moon"].on, true); eq(want.dl["Tarn Moon"].t, NOW)
    eq(want.dl.Aldric, nil, "only characters with a choice")
    -- Theirs for the character you're on: taken; an older one for Tarn: not; junk: not.
    syncFrom(ns, "Bob Smith", { k = "want", keys = {}, dl = {
        Aldric = { t = NOW - 5, on = true }, ["Tarn Moon"] = { t = NOW - 5, on = false },
        ["Mira Vale"] = { t = NOW, on = true }, ["Zed Iron"] = "junk" } })
    eq(ns.char.doneLevelling, true); eq(ns.char.doneLevellingAt, NOW - 5)
    eq(ns.db.chars["Mira Vale"], nil, "nothing made up")
    local tarn = ns.db.chars["Tarn Moon"]
    eq(tarn.doneLevelling, true)
    -- A newer copy of her without it keeps ours; one with a later choice replaces it.
    for _, later in ipairs({ false, true }) do
        ns = syncStart()
        ns.SetDoneLevelling("Tarn Moon", true)
        SlashCmdList.ALTSFOREVER("sync Bob Smith")
        syncFrom(ns, "Bob Smith", { k = "hello", v = 1, reply = true, have = { ["Tarn Moon"] = NOW + HOUR } })
        syncFrom(ns, "Bob Smith", { k = "char", key = "Tarn Moon", c = alt("Tarn Moon", "DRUID",
            { updated = NOW + HOUR, money = 7, doneLevellingAt = later and NOW + 9 or nil }) })
        tarn = ns.db.chars["Tarn Moon"]
        eq(tarn.money, 7, "the rest taken")
        eq(tarn.doneLevelling, not later or nil, later and "unticked over there, later" or "ours kept")
        eq(tarn.doneLevellingAt, later and NOW + 9 or NOW)
    end
end)

-- Codex review, 2026-12-23: a stranger's hello past 4 KB is dropped without the pop-up, so a
-- first sync would only have said "No answer".
test("a done levelling choice that says neither on nor off is passed over", function()
    for _, on in ipairs({ "none", "junk", false }) do
        local ns = syncStart()
        ns.SetDoneLevelling("Tarn Moon", true)
        SlashCmdList.ALTSFOREVER("sync Bob Smith")
        syncFrom(ns, "Bob Smith", { k = "hello", v = 1, reply = true, have = {} })
        local sent = on
        if on == "none" then sent = nil end
        syncFrom(ns, "Bob Smith", { k = "want", keys = {}, dl = { ["Tarn Moon"] = { t = NOW + 5, on = sent } } })
        local tarn = ns.db.chars["Tarn Moon"]
        eq(tarn.doneLevelling, on ~= false or nil); eq(tarn.doneLevellingAt, on == false and NOW + 5 or NOW)
    end
end)

test("a role chosen and a done levelling mark go in the same message, each taken by its own time", function()
    local ns = syncStart()
    local role = ns.RoleChoices(ns.db.chars["Tarn Moon"])[1]
    ns.SetRole("Tarn Moon", role)
    ns.SetDoneLevelling("Tarn Moon", true)
    SlashCmdList.ALTSFOREVER("sync Bob Smith")
    syncFrom(ns, "Bob Smith", { k = "hello", v = 1, reply = true, have = {} })
    syncPump()
    local want = syncSent(ns, "Bob Smith")[2]
    eq(want.rl["Tarn Moon"].r, role); eq(want.dl["Tarn Moon"].on, true)
    syncFrom(ns, "Bob Smith", { k = "want", keys = {}, rl = { ["Tarn Moon"] = { t = NOW + 5, r = false } },
        dl = { ["Tarn Moon"] = { t = NOW - 5, on = false } } })
    local tarn = ns.db.chars["Tarn Moon"]
    eq(tarn.role, nil, "their later role"); eq(tarn.doneLevelling, true, "our later mark")
end)

test("done levelling marks never make the first hello to another account too big to be read", function()
    local function big(marks)
        local ns = wow.load(FILES)
        wow.now = NOW
        local chars = {}
        for i = 1, 49 do
            local name = ("Abcdef Ghij%02d"):format(i)
            chars[name] = alt(name, "ROGUE", { updated = NOW, notLevelling = { Cooking = true }, notLevellingAt = NOW,
                doneLevelling = marks and true or nil, doneLevellingAt = marks and NOW or nil })
        end
        wow.login({ v = 2, chars = chars })
        runTimers()
        wow.printed, wow.sent = {}, {}
        SlashCmdList.ALTSFOREVER("sync Bob Smith")
        syncPump()
        return ns
    end
    big(true)
    local pieces, bytes = wow.sent, 0
    for _, m in ipairs(pieces) do bytes = bytes + #m[2] - 1 end
    assert(bytes > 3000 and bytes <= 4096, bytes)
    -- What the other account sees: a stranger's pieces, as they came.
    local ns = wow.load(FILES)
    wow.now = NOW
    wow.login({ v = 2, chars = { ["Abcdef Ghij07"] = alt("Abcdef Ghij07", "ROGUE", { updated = NOW }) } })
    runTimers()
    for _, m in ipairs(pieces) do wow.fire("CHAT_MSG_ADDON", "AltsForever", m[2], "WHISPER", "Aldric Two") end
    eq(wow.popup and wow.popup.text, "Aldric Two", "their player is asked")
    StaticPopupDialogs.ALTSFOREVER_SYNC.OnAccept(nil, wow.popup.data)
    -- Then the marks, whatever their size.
    local dl = {}
    for i = 1, 400 do dl[("Abcdef Ghij%02d"):format(i)] = { t = NOW, on = true } end
    syncFrom(ns, "Aldric Two", { k = "want", keys = {}, dl = dl })
    eq(ns.db.chars["Abcdef Ghij07"].doneLevelling, true)
end)

test("other addons' messages, other channels and broken pieces are ignored", function()
    local ns = syncStart()
    wow.fire("CHAT_MSG_ADDON", "DBMv4-Ver", "ahello", "WHISPER", "Cara Lin")
    wow.fire("CHAT_MSG_ADDON", "AltsForever", "a" .. ns.SyncEncode({ k = "hello", have = {} }), "GUILD", "Cara Lin")
    wow.fire("CHAT_MSG_ADDON", "AltsForever", "dnonsense", "WHISPER", "Cara Lin")
    wow.fire("CHAT_MSG_ADDON", "AltsForever", "a{{{", "WHISPER", "Cara Lin")
    eq(wow.popup, nil)
    eq(#wow.sent, 0)
    -- A stranger can't make us hold more than a hello's worth.
    wow.fire("CHAT_MSG_ADDON", "AltsForever", "b{:$k;$hello;$pad;$" .. ("x"):rep(249), "WHISPER", "Cara Lin")
    for _ = 1, 20 do wow.fire("CHAT_MSG_ADDON", "AltsForever", "c" .. ("x"):rep(250), "WHISPER", "Cara Lin") end
    wow.fire("CHAT_MSG_ADDON", "AltsForever", "d;$have;{}}", "WHISPER", "Cara Lin")
    eq(wow.popup, nil, "dropped once it grew past a hello's size")
    -- The same hello, small, is read.
    wow.fire("CHAT_MSG_ADDON", "AltsForever", "b{:$k;$hello;$pad;$" .. ("x"):rep(249), "WHISPER", "Cara Lin")
    wow.fire("CHAT_MSG_ADDON", "AltsForever", "d;$have;{}}", "WHISPER", "Cara Lin")
    eq(wow.popup.text, "Cara Lin")
end)

-- Sync's progress as a table, for reading in tests.
local function progress(ns)
    local fill, text, status, going = ns.SyncProgress()
    return { fill = fill, text = text, status = status, going = going }
end

-- How many messages a payload takes.
local function piecesOf(ns, payload) return #ns.SyncPieces(ns.SyncEncode(payload)) end

test("sync progress counts what's sent and received, and fills when both sides are done", function()
    local ns = syncStart()
    eq(ns.SyncProgress(), nil, "no sync yet")
    SlashCmdList.ALTSFOREVER("sync Bob Smith")
    local p = progress(ns)
    eq(p.fill, 0); eq(p.text, ""); eq(p.going, true)
    assert(p.status:find("Asking Bob Smith", 1, true), p.status)
    syncFrom(ns, "Bob Smith", { k = "asking" })
    assert(progress(ns).status:find("Waiting for Bob Smith", 1, true))

    syncFrom(ns, "Bob Smith", { k = "hello", v = 1, reply = true, have = { ["Bob Smith"] = NOW } })
    assert(progress(ns).status:find("Swapping characters with Bob Smith", 1, true))

    -- They want both of ours: told how many messages to expect, and counted out as they go.
    syncFrom(ns, "Bob Smith", { k = "want", keys = { "Aldric", "Tarn Moon" } })
    local plan
    for _, msg in ipairs(syncSent(ns, "Bob Smith")) do if msg.k == "plan" then plan = msg end end
    while not plan do
        runTimers()
        for _, msg in ipairs(syncSent(ns, "Bob Smith")) do if msg.k == "plan" then plan = msg end end
    end
    assert(plan.n >= 3, "two characters and the closing message")
    p = progress(ns)
    eq(p.text, ("Sending 0 of %d"):format(plan.n))
    runTimers()
    eq(progress(ns).text, ("Sending 1 of %d"):format(plan.n))
    assert(progress(ns).fill > 0)
    syncPump()
    p = progress(ns)
    eq(p.text, ("Sending %d of %d"):format(plan.n, plan.n)); eq(p.going, true, "theirs still to come")
    eq(p.fill, 1, "all that's known of is done")

    -- Theirs: the bar takes them in, and goes back to part way until they arrive.
    local char = { k = "char", key = "Bob Smith", c = alt("Bob Smith", "WARRIOR", { updated = NOW }) }
    local n = piecesOf(ns, char) + 1
    syncFrom(ns, "Bob Smith", { k = "plan", n = n })
    p = progress(ns)
    eq(p.text, ("Sending %d of %d · Receiving 0 of %d"):format(plan.n, plan.n, n))
    eq(p.fill, plan.n / (plan.n + n))
    syncFrom(ns, "Bob Smith", char)
    eq(progress(ns).text, ("Sending %d of %d · Receiving %d of %d"):format(plan.n, plan.n, n - 1, n))
    syncFrom(ns, "Bob Smith", { k = "done", n = 1 })
    p = progress(ns)
    eq(p.fill, 1); eq(p.going, false)
    eq(p.status, "Got 1 characters from Bob Smith. Sent 2 characters to Bob Smith.")
end)

test("a plan from someone with no sync going is ignored, and a bad one changes nothing", function()
    local ns = syncStart()
    syncFrom(ns, "Cara Lin", { k = "plan", n = 5 })
    eq(ns.SyncProgress(), nil)
    SlashCmdList.ALTSFOREVER("sync Bob Smith")
    syncFrom(ns, "Bob Smith", { k = "hello", v = 1, reply = true, have = {} })
    syncFrom(ns, "Bob Smith", { k = "plan", n = "lots" })
    syncFrom(ns, "Bob Smith", { k = "plan", n = 0 })
    eq(progress(ns).text, "")
end)

test("the sync window shows why a sync ended, and a stalled one ends", function()
    local ns = syncStart()
    SlashCmdList.ALTSFOREVER("sync Bob Smith")
    syncFrom(ns, "Bob Smith", { k = "no" })
    local p = progress(ns)
    eq(p.status, "Bob Smith declined."); eq(p.going, false)
    eq(p.fill, 0, "a sync that failed doesn't read as finished")

    ns = syncStart()
    wow.sendResults = { 12 } -- TargetOffline
    SlashCmdList.ALTSFOREVER("sync Bob Smith")
    eq(progress(ns).status, "Sync with Bob Smith stopped: they're not online.")

    -- They vanish part way, with the window open: its check notices, without any message.
    ns = syncStart()
    ns.ToggleSync(true)
    SlashCmdList.ALTSFOREVER("sync Bob Smith")
    syncFrom(ns, "Bob Smith", { k = "hello", v = 1, reply = true, have = {} })
    syncFrom(ns, "Bob Smith", { k = "plan", n = 40 })
    runTimers()
    eq(AltsForeverSyncFrame.start:IsEnabled(), false, "one at a time")
    wow.now = NOW + 121
    runTimers()
    eq(AltsForeverSyncFrame.status:GetText(), "Sync with Bob Smith stopped: nothing heard for two minutes.")
    eq(AltsForeverSyncFrame.start:IsEnabled(), true, "free to try again")
    runTimers()
    eq(#wow.timers, 0, "and the window stops checking")
end)

test("sending keeps a sync alive when the other side has nothing to send", function()
    local ns = syncStart()
    SlashCmdList.ALTSFOREVER("sync Bob Smith")
    syncFrom(ns, "Bob Smith", { k = "hello", v = 1, reply = true, have = {} })
    syncFrom(ns, "Bob Smith", { k = "want", keys = { "Aldric" } })
    for _ = 1, 3 do
        wow.now = wow.now + 100
        runTimers()
        eq(progress(ns).going, true, "not taken for a stall")
    end
end)

test("the overview's sync button opens the window, which remembers who you synced with", function()
    local ns = syncStart()
    ns.db.syncWith = { ["Old Friend"] = true, ["Tarn Moon"] = true, ["Bob Smith"] = true }
    ns.db.chars["Bob Smith"] = alt("Bob Smith", "WARRIOR", { updated = NOW - HOUR })
    eq(table.concat(ns.SyncPartners(), ","), "Bob Smith,Tarn Moon,Old Friend", "most recently played first")

    ns.ToggleOverview()
    local button = AltsForeverFrame.syncButton
    button.scripts.OnClick(button)
    local f = AltsForeverSyncFrame
    eq(f:IsShown(), true)
    eq(f.box:GetText(), "Bob Smith", "ready to go again")
    eq(f.pick:IsShown(), true)

    f.pick.scripts.OnClick(f.pick)
    eq(wow.menu.items[2].text, "Tarn Moon")
    wow.menu.items[2].fn()
    eq(f.box:GetText(), "Tarn Moon")

    f.start.scripts.OnClick(f.start)
    eq(syncSent(ns, "Tarn Moon")[1].k, "hello")
    eq(f.start:IsEnabled(), false)
    assert(f.status:GetText():find("Asking Tarn Moon", 1, true), f.status:GetText())
    f:Hide()

    button.scripts.OnClick(button)
    eq(f:IsShown(), true)
    button.scripts.OnClick(button)
    eq(f:IsShown(), false, "the button closes it again")
end)

test("the sync window needs a name, and /af sync alone opens it", function()
    local ns = syncStart()
    SlashCmdList.ALTSFOREVER("sync")
    local f = AltsForeverSyncFrame
    eq(f:IsShown(), true)
    eq(f.box:GetText(), "")
    eq(f.pick:IsShown(), false, "nobody to list yet")
    f.box:SetText("   ")
    f.start.scripts.OnClick(f.start)
    eq(#wow.sent, 0)
    f.box:SetText("Bob Smith")
    f.box.scripts.OnEnterPressed(f.box)
    eq(syncSent(ns, "Bob Smith")[1].k, "hello", "Enter works too")
end)

-- You (Aldric), having synced with Bob Smith and New Alt before; both on your ruleset and faction.
local function autoStart(saved)
    local ns = wow.load(FILES)
    wow.now = NOW
    local db = { v = 2, syncWith = { ["Bob Smith"] = true, ["New Alt"] = true }, chars = {
        ["Bob Smith"] = alt("Bob Smith", "WARRIOR", { updated = NOW - HOUR }),
        ["New Alt"] = alt("New Alt", "MAGE", { updated = NOW - DAY }),
        ["Tarn Moon"] = alt("Tarn Moon", "DRUID", { updated = NOW - DAY }) } }
    for k, v in pairs(saved or {}) do db[k] = v end
    wow.login(db)
    wow.printed, wow.sent = {}, {}
    return ns
end

-- The other side's whole answer to our quiet hello, with nothing of theirs to send.
local function autoAnswer(ns, name)
    syncFrom(ns, name, { k = "hello", v = 1, reply = true, auto = true, have = { [name] = NOW } })
    syncFrom(ns, name, { k = "want", keys = {} })
    syncFrom(ns, name, { k = "done", n = 0 })
    syncPump()
end

test("at login the characters from your other accounts are tried, most recently played first", function()
    local ns = autoStart()
    syncPump()
    eq(syncKinds(syncSent(ns, "Bob Smith")), "ping")
    eq(syncKinds(syncSent(ns, "New Alt")), "ping")
    eq(wow.sent[1][4], "Bob Smith")
    eq(#syncSent(ns, "Tarn Moon"), 0, "one of this account's own")
    eq(syncPrinted():find("Bob Smith", 1, true), nil, "nothing said in chat")
end)

test("nothing is sent at login with no one synced before, with it off, or out of reach", function()
    local ns = wow.load(FILES)
    wow.now = NOW
    wow.login({ v = 2, chars = { ["Tarn Moon"] = alt("Tarn Moon", "DRUID", { updated = NOW }) } })
    wow.sent = {}
    syncPump()
    eq(#wow.sent, 0, "a player who never synced sends nothing")

    ns = autoStart({ syncAutoOff = true })
    syncPump()
    eq(#wow.sent, 0)

    ns = autoStart()
    ns.db.chars["Bob Smith"].faction = "Horde"
    ns.db.chars["New Alt"].realm = "ElsewhereRealm"
    ns.char.realm = "HomeRealm"
    syncPump()
    eq(#wow.sent, 0, "whispers don't cross rulesets or factions")

    -- Another realm name of the same ruleset is the same world.
    ns = autoStart()
    ns.db.chars["Bob Smith"].realm = "CAMWOWUS2Realm11RP"
    ns.char.realm = "CAMWOWUS2Realm10RP"
    syncPump()
    eq(#syncSent(ns, "Bob Smith"), 1, "pinged")
end)

test("at most ten characters are tried, and the one you're on never", function()
    local ns = wow.load(FILES)
    wow.now = NOW
    local with, chars = {}, {}
    for i = 1, 15 do
        local key = "Alt Number" .. i
        with[key] = true
        chars[key] = alt(key, "MAGE", { updated = NOW - i })
    end
    with["Aldric"] = true
    wow.login({ v = 2, syncWith = with, chars = chars })
    eq(ns.db.syncWith["Aldric"], nil, "you logged in here, so it's ours")
    wow.sent = {}
    syncPump()
    eq(#wow.sent, 10)
    eq(wow.sent[1][4], "Alt Number1"); eq(wow.sent[10][4], "Alt Number10")
end)

test("a ping from a character you trust starts a quiet swap, never a pop-up", function()
    local ns = syncStart()
    ns.db.syncWith = { ["Bob Smith"] = true }
    syncFrom(ns, "Bob Smith", { k = "ping" })
    local hello = syncSent(ns, "Bob Smith")[1]
    eq(hello.k, "hello"); eq(hello.auto, true)
    eq(ns.SyncProgress(), nil, "not in the window until they answer")
    autoAnswer(ns, "Bob Smith")
    eq(wow.printed[1]:match(": (.*)$"), "Synced with Bob Smith.")
    eq(#wow.printed, 1, "one line, nothing else")
    assert(progress(ns).status:find("Got 0 characters", 1, true))
    eq(wow.popup, nil)

    -- And once a session: later swaps say nothing.
    wow.printed = {}
    syncFrom(ns, "Bob Smith", { k = "ping" })
    autoAnswer(ns, "Bob Smith")
    eq(syncPrinted(), "")
end)

test("an automatic hello is answered quietly if trusted, refused without asking if not", function()
    local ns = syncStart()
    ns.db.syncWith = { ["Bob Smith"] = true }
    syncFrom(ns, "Bob Smith", { k = "hello", v = 1, auto = true, have = { ["Bob Smith"] = NOW } })
    syncPump()
    eq(syncKinds(syncSent(ns, "Bob Smith")), "hello,want")
    eq(syncSent(ns, "Bob Smith")[1].auto, true)
    eq(syncPrinted(), "", "nobody asked, so nothing said")

    ns = syncStart()
    syncFrom(ns, "Cara Lin", { k = "hello", v = 1, auto = true, have = {} })
    syncPump()
    eq(wow.popup, nil, "a stranger can't raise the pop-up this way")
    eq(syncKinds(syncSent(ns, "Cara Lin")), "no")
    eq(ns.db.syncWith, nil)

    ns = autoStart({ syncAutoOff = true })
    syncFrom(ns, "Bob Smith", { k = "hello", v = 1, auto = true, have = {} })
    syncPump()
    eq(syncKinds(syncSent(ns, "Bob Smith")), "no", "turned off here")
end)

test("a ping is ignored from strangers, with it off, and during a swap", function()
    local ns = syncStart()
    syncFrom(ns, "Cara Lin", { k = "ping" })
    eq(#wow.sent, 0); eq(wow.popup, nil)

    ns = autoStart({ syncAutoOff = true })
    syncFrom(ns, "Bob Smith", { k = "ping" })
    eq(#wow.sent, 0)

    ns = syncStart()
    ns.db.syncWith = { ["Bob Smith"] = true }
    SlashCmdList.ALTSFOREVER("sync Bob Smith")
    wow.sent = {}
    syncFrom(ns, "Bob Smith", { k = "ping" })
    eq(#wow.sent, 0, "already swapping")
end)

test("a ping in combat swaps as soon as the fight ends", function()
    local ns = syncStart()
    ns.db.syncWith = { ["Bob Smith"] = true }
    wow.inCombat = true
    syncFrom(ns, "Bob Smith", { k = "ping" })
    eq(#wow.sent, 0)
    wow.inCombat = nil
    wow.fire("PLAYER_REGEN_ENABLED")
    eq(syncSent(ns, "Bob Smith")[1].auto, true)

    -- Once: the next fight ending has nothing to do.
    autoAnswer(ns, "Bob Smith")
    wow.sent = {}
    wow.fire("PLAYER_REGEN_ENABLED")
    eq(#wow.sent, 0)
end)

test("an automatic hello in combat is told busy, and we swap as soon as the fight ends", function()
    -- Logging in mid fight: our ping finds them idle, and their answer arrives in the fight.
    local ns = syncStart()
    ns.db.syncWith = { ["Bob Smith"] = true }
    wow.inCombat = true
    syncFrom(ns, "Bob Smith", { k = "hello", v = 1, auto = true, have = { ["Bob Smith"] = NOW } })
    syncPump()
    eq(syncKinds(syncSent(ns, "Bob Smith")), "busy")
    wow.sent = {}
    wow.inCombat = nil
    wow.fire("PLAYER_REGEN_ENABLED")
    local hello = syncSent(ns, "Bob Smith")[1]
    eq(hello.k, "hello")
    eq(hello.auto, true)
    -- And they're remembered: the 10 minute swaps go on from here.
    autoAnswer(ns, "Bob Smith")
    wow.sent = {}
    wow.now = NOW + 600
    runTimers()
    eq(syncSent(ns, "Bob Smith")[1].auto, true)
end)

test("an automatic hello in combat from a stranger, or with auto sync off, leaves nothing to do", function()
    local ns = syncStart()
    wow.inCombat = true
    syncFrom(ns, "Some Stranger", { k = "hello", v = 1, auto = true, have = {} })
    syncPump()
    eq(syncKinds(syncSent(ns, "Some Stranger")), "no")
    wow.sent = {}
    wow.inCombat = nil
    wow.fire("PLAYER_REGEN_ENABLED")
    syncPump()
    eq(#wow.sent, 0)

    ns = syncStart()
    ns.db.syncWith = { ["Bob Smith"] = true }
    ns.SetSyncAuto(false)
    wow.inCombat = true
    syncFrom(ns, "Bob Smith", { k = "hello", v = 1, auto = true, have = {} })
    syncPump()
    eq(syncKinds(syncSent(ns, "Bob Smith")), "no")
    wow.sent = {}
    wow.inCombat = nil
    wow.fire("PLAYER_REGEN_ENABLED")
    syncPump()
    eq(#wow.sent, 0)
end)

test("a hello the player sent by hand in combat is still only told busy", function()
    local ns = syncStart()
    ns.db.syncWith = { ["Bob Smith"] = true }
    wow.inCombat = true
    syncFrom(ns, "Bob Smith", { k = "hello", v = 1, have = {} })
    syncPump()
    eq(syncKinds(syncSent(ns, "Bob Smith")), "busy")
    wow.sent = {}
    wow.inCombat = nil
    wow.fire("PLAYER_REGEN_ENABLED")
    syncPump()
    eq(#wow.sent, 0, "they'll try again, and they've been told why")
end)

test("a fight ending does nothing with no swap due, or with it turned off since", function()
    local ns = syncStart()
    ns.db.syncWith = { ["Bob Smith"] = true }
    wow.fire("PLAYER_REGEN_ENABLED")
    eq(#wow.sent, 0)

    wow.inCombat = true
    syncFrom(ns, "Bob Smith", { k = "ping" })
    wow.inCombat = nil
    ns.SetSyncAuto(false)
    wow.fire("PLAYER_REGEN_ENABLED")
    eq(#wow.sent, 0)
end)

test("the 10 minute swap falling in combat runs when the fight ends, and the checks go on", function()
    local ns = syncStart()
    ns.db.syncWith = { ["Bob Smith"] = true }
    syncFrom(ns, "Bob Smith", { k = "ping" })
    autoAnswer(ns, "Bob Smith")
    wow.sent = {}
    wow.inCombat = true
    wow.now = NOW + 600
    runTimers()
    eq(#wow.sent, 0, "not in a fight")
    wow.inCombat = nil
    wow.fire("PLAYER_REGEN_ENABLED")
    eq(syncSent(ns, "Bob Smith")[1].auto, true)
    autoAnswer(ns, "Bob Smith")
    wow.sent = {}
    wow.now = NOW + 1200
    runTimers()
    eq(syncSent(ns, "Bob Smith")[1].auto, true, "still every 10 minutes")
end)

test("a swap for another reason moves the next one back, with no whole extra wait", function()
    -- As seen in game: a check that came 7 minutes after a login's swap skipped, and the next
    -- swap took 20 minutes.
    local ns = syncStart()
    ns.db.syncWith = { ["Bob Smith"] = true }
    syncFrom(ns, "Bob Smith", { k = "ping" })
    autoAnswer(ns, "Bob Smith") -- the check is set for 10 minutes from now
    wow.now = NOW + 180
    syncFrom(ns, "Bob Smith", { k = "ping" }) -- they logged in again
    autoAnswer(ns, "Bob Smith")

    wow.sent = {}
    wow.now = NOW + 600
    runTimers()
    eq(#wow.sent, 0, "seven minutes since that swap")
    eq(#wow.timers, 1)
    eq(wow.delays[wow.timers[1]], 180, "the three minutes left, not another ten")
    wow.now = NOW + 780
    runTimers()
    eq(syncSent(ns, "Bob Smith")[1].auto, true)
end)

test("while both stay online they swap every 10 minutes; once they go it stops", function()
    local ns = syncStart()
    ns.db.syncWith = { ["Bob Smith"] = true }
    syncFrom(ns, "Bob Smith", { k = "ping" })
    autoAnswer(ns, "Bob Smith")

    -- Their check came first: ours finds it was just done.
    wow.sent = {}
    wow.now = NOW + 300
    syncFrom(ns, "Bob Smith", { k = "hello", v = 1, auto = true, have = {} })
    syncFrom(ns, "Bob Smith", { k = "want", keys = {} })
    syncFrom(ns, "Bob Smith", { k = "done", n = 0 })
    syncPump()
    wow.sent = {}
    wow.now = NOW + 310
    runTimers()
    eq(#wow.sent, 0, "swapped ten seconds ago")

    wow.now = NOW + 1000
    runTimers()
    eq(syncSent(ns, "Bob Smith")[1].auto, true, "time for another")
    assert(wow.delays[wow.timers[1]] ~= nil)

    -- No answer: they've logged out. Nothing in chat, and the checks stop.
    wow.printed = {}
    syncPump()
    eq(syncPrinted(), "")
    runTimers() -- the 10 minute check, finding no one
    wow.sent = {}
    wow.now = NOW + 2000
    syncPump()
    eq(#wow.timers, 0, "no timers left running")
    eq(#wow.sent, 0)
end)

test("a sync you started by hand keeps going by itself afterwards", function()
    local ns = syncStart()
    SlashCmdList.ALTSFOREVER("sync Bob Smith")
    autoAnswer(ns, "Bob Smith")
    wow.sent = {}
    wow.now = NOW + 600
    runTimers()
    eq(syncSent(ns, "Bob Smith")[1].auto, true)
end)

test("characters a sync brings in are remembered, so any of them can be found next time", function()
    local ns = syncStart()
    SlashCmdList.ALTSFOREVER("sync Bob Smith")
    syncFrom(ns, "Bob Smith", { k = "hello", v = 1, reply = true, have = { ["New Alt"] = NOW } })
    syncFrom(ns, "Bob Smith", { k = "char", key = "New Alt", c = alt("New Alt", "MAGE", { updated = NOW }) })
    eq(ns.db.syncWith["New Alt"], true)
    eq(ns.db.syncWith["Tarn Moon"], nil, "not this account's own")
    ns.ForgetCharacter("New Alt")
    eq(ns.db.syncWith["New Alt"], nil)
end)

test("the \"no such player\" line is hidden only for the character just tried, and only briefly", function()
    local ns = autoStart()
    local line = "No player named '%s' is currently playing."
    runTimers() -- the wait after login: the pings go out
    eq(wow.chatFilter("CHAT_MSG_SYSTEM", line:format("Bob Smith")), true)
    eq(wow.chatFilter("CHAT_MSG_SYSTEM", line:format("Bob")), true, "if the game prints the first name")
    eq(wow.chatFilter("CHAT_MSG_SYSTEM", line:format("Bob Smith-Realm")), true)
    eq(wow.chatFilter("CHAT_MSG_SYSTEM", line:format("Someone Else")), false, "your own typo still shows")
    eq(wow.chatFilter("CHAT_MSG_SYSTEM", "Bob Smith has come online."), false)
    eq(wow.chatFilter("CHAT_MSG_SYSTEM", wow.SECRET), false)
    syncPump()
    eq(wow.chatFilter("CHAT_MSG_SYSTEM", line:format("Bob Smith")), false, "over after a few seconds")
    eq(#(wow.filters.CHAT_MSG_SYSTEM or {}), 0, "the filter is gone")
end)

test("a ping held back by chat lockdown at login still has its \"no such player\" line hidden", function()
    autoStart()
    local line = "No player named '%s' is currently playing."
    wow.chatLockdown = true
    runTimers() -- the wait after login: the ping is queued, but chat is locked down
    runTimers() -- more than a few seconds go by
    runTimers()
    wow.chatLockdown = nil
    runTimers() -- now it goes
    eq(wow.chatFilter("CHAT_MSG_SYSTEM", line:format("Bob Smith")), true)
    syncPump()
    eq(#(wow.filters.CHAT_MSG_SYSTEM or {}), 0, "and the filter goes after")
end)

test("the tick box and /af sync auto turn it off and on; on looks straight away", function()
    local ns = autoStart()
    syncPump()
    wow.sent = {}
    ns.ToggleSync(true)
    local f = AltsForeverSyncFrame
    eq(f.auto:GetChecked(), true, "on by default")
    f.auto:SetChecked(false)
    f.auto.scripts.OnClick(f.auto)
    eq(ns.db.syncAutoOff, true)
    syncFrom(ns, "Bob Smith", { k = "ping" })
    eq(#wow.sent, 0)

    SlashCmdList.ALTSFOREVER("sync auto")
    assert(syncPrinted():find("Automatic sync on.", 1, true))
    eq(ns.db.syncAutoOff, nil, "saves stay small")
    eq(f.auto:GetChecked(), true)
    syncPump()
    eq(syncKinds(syncSent(ns, "Bob Smith")), "ping")

    SlashCmdList.ALTSFOREVER("sync auto")
    assert(syncPrinted():find("Automatic sync off.", 1, true))
    eq(f.auto:GetChecked(), false)
end)

test("a damaged automatic sync setting is dropped at load", function()
    local ns = autoStart({ syncAutoOff = "yes" })
    eq(ns.db.syncAutoOff, nil)
end)

-- A swap with Bob Smith that has started, with everything sent and theirs still to come.
local function midSwap(ns, quiet)
    if quiet then
        ns.db.syncWith = { ["Bob Smith"] = true }
        syncFrom(ns, "Bob Smith", { k = "ping" })
    else
        SlashCmdList.ALTSFOREVER("sync Bob Smith")
    end
    syncFrom(ns, "Bob Smith", { k = "hello", v = 1, reply = true, have = { ["New Alt"] = NOW } })
    syncFrom(ns, "Bob Smith", { k = "plan", n = 40 })
    syncPump()
end

test("a swap that stalls with the window closed ends by itself, and the next check tries again", function()
    local ns = syncStart()
    midSwap(ns, true)
    wow.now = NOW + 121
    wow.sent, wow.printed = {}, {}
    runTimers() -- the check on the swap; the window was never opened
    eq(progress(ns).going, false)
    eq(syncPrinted(), "", "an automatic sync says nothing")

    wow.now = NOW + 700
    runTimers() -- the 10 minute check isn't blocked by the dead swap
    eq(syncSent(ns, "Bob Smith")[1].auto, true)
    autoAnswer(ns, "Bob Smith")
    assert(progress(ns).status:find("Got 0 characters", 1, true), progress(ns).status)
end)

test("a sync you started says so if it stalls with the window closed", function()
    local ns = syncStart()
    midSwap(ns)
    wow.now = NOW + 121
    runTimers()
    assert(syncPrinted():find("Sync with Bob Smith stopped: nothing heard for two minutes.", 1, true), syncPrinted())
    SlashCmdList.ALTSFOREVER("sync Bob Smith")
    assert(not syncPrinted():find("Already swapping", 1, true), "free to try again")
end)

test("a stalled swap doesn't swallow the other side's return, even before any check has run", function()
    local ns = syncStart()
    midSwap(ns, true)
    wow.now = NOW + 121
    wow.sent, wow.timers = {}, {} -- no check has noticed yet
    syncFrom(ns, "Bob Smith", { k = "hello", v = 1, auto = true, have = { ["Bob Smith"] = NOW + 121 } })
    syncPump()
    eq(syncKinds(syncSent(ns, "Bob Smith")), "hello,want", "answered as a new swap")
    eq(syncSent(ns, "Bob Smith")[2].keys[1], "Bob Smith")
end)

test("a swap held up for over two minutes carries on if the messages start again", function()
    local ns = syncStart()
    midSwap(ns)
    wow.now = NOW + 130 -- their chat lockdown ended before any check here came round
    syncFrom(ns, "Bob Smith", { k = "char", key = "New Alt", c = alt("New Alt", "MAGE", { updated = NOW }) })
    eq(ns.db.chars["New Alt"].class, "MAGE")
    eq(progress(ns).going, true)
end)

test("a reload on the other side part way through starts a new swap", function()
    -- They came back well inside the two minutes: their half of the old swap is gone.
    local ns = syncStart()
    midSwap(ns, true)
    wow.sent = {}
    syncFrom(ns, "Bob Smith", { k = "hello", v = 1, auto = true, have = {} })
    syncPump()
    eq(syncKinds(syncSent(ns, "Bob Smith")), "hello,want")

    ns = syncStart()
    midSwap(ns, true)
    wow.sent = {}
    syncFrom(ns, "Bob Smith", { k = "ping" })
    eq(syncSent(ns, "Bob Smith")[1].k, "hello", "their login ping does the same")
    eq(syncSent(ns, "Bob Smith")[1].reply, nil)
end)

test("the wait for an answer starts when the hello goes, however long it was held up", function()
    local ns = syncStart()
    wow.chatLockdown = true
    SlashCmdList.ALTSFOREVER("sync Bob Smith")
    eq(#wow.sent, 0)
    wow.now = NOW + 30 -- past the 20 s wait, still locked down
    runTimers()
    eq(syncPrinted():find("No answer", 1, true), nil, "nothing has gone out yet")
    eq(#wow.sent, 0)

    wow.chatLockdown = nil
    runTimers()
    eq(syncSent(ns, "Bob Smith")[1].k, "hello")
    syncFrom(ns, "Bob Smith", { k = "hello", v = 1, reply = true, have = { ["Bob Smith"] = NOW + 30 } })
    syncFrom(ns, "Bob Smith", { k = "char", key = "Bob Smith", c = alt("Bob Smith", "WARRIOR", { updated = NOW + 30 }) })
    syncFrom(ns, "Bob Smith", { k = "want", keys = {} })
    syncFrom(ns, "Bob Smith", { k = "done", n = 1 })
    syncPump()
    eq(ns.db.chars["Bob Smith"].class, "WARRIOR", "the swap finished")
    assert(syncPrinted():find("Got 1 characters from Bob Smith.", 1, true), syncPrinted())
end)

test("a sync that ends sends nothing more", function()
    local ns = syncStart()
    SlashCmdList.ALTSFOREVER("sync Bob Smith")
    syncFrom(ns, "Bob Smith", { k = "hello", v = 1, reply = true, have = {} })
    syncFrom(ns, "Bob Smith", { k = "want", keys = { "Aldric", "Tarn Moon" } })
    local before = #wow.sent
    syncFrom(ns, "Bob Smith", { k = "no" })
    syncPump()
    eq(#wow.sent, before, "what was queued for them went with it")
end)

test("the other side logging out part way through ends the swap, without a chat line per message left", function()
    -- Sends to someone gone still answer Success; the game's "no such player" line is the sign.
    local ns = syncStart()
    local line = "No player named '%s' is currently playing."
    SlashCmdList.ALTSFOREVER("sync Bob Smith")
    syncFrom(ns, "Bob Smith", { k = "hello", v = 1, reply = true, have = {} })
    syncFrom(ns, "Bob Smith", { k = "want", keys = { "Aldric", "Tarn Moon" } })
    eq(wow.chatFilter("CHAT_MSG_SYSTEM", line:format("Bob Smith")), true, "hidden while the swap runs")
    eq(wow.chatFilter("CHAT_MSG_SYSTEM", line:format("Someone Else")), false, "your own typo still shows")
    wow.fire("CHAT_MSG_SYSTEM", line:format("Someone Else"))
    eq(progress(ns).going, true, "someone else's line changes nothing")

    local before = #wow.sent
    wow.fire("CHAT_MSG_SYSTEM", line:format("Bob Smith"))
    assert(syncPrinted():find("Sync with Bob Smith stopped: they're not online.", 1, true), syncPrinted())
    eq(progress(ns).going, false)
    eq(wow.chatFilter("CHAT_MSG_SYSTEM", line:format("Bob Smith")), true, "lines for messages already sent")
    syncPump()
    eq(#wow.sent, before, "nothing more goes")
    eq(#(wow.filters.CHAT_MSG_SYSTEM or {}), 0, "the filter goes after a few seconds")
    wow.fire("CHAT_MSG_SYSTEM", line:format("Bob Smith"))
    eq(select(2, syncPrinted():gsub("not online", "")), 1, "said once")
end)

test("a \"no such player\" line with only the first name ends the swap it fits, and only one", function()
    local ns = syncStart()
    local line = "No player named '%s' is currently playing."
    SlashCmdList.ALTSFOREVER("sync Bob Smith")
    syncFrom(ns, "Bob Smith", { k = "hello", v = 1, reply = true, have = {} })
    syncFrom(ns, "Bob Smith", { k = "want", keys = { "Aldric", "Tarn Moon" } })
    eq(wow.chatFilter("CHAT_MSG_SYSTEM", line:format("Bob")), true, "hidden while the swap runs")
    local before = #wow.sent
    wow.fire("CHAT_MSG_SYSTEM", line:format("Bob"))
    assert(syncPrinted():find("Sync with Bob Smith stopped: they're not online.", 1, true), syncPrinted())
    syncPump()
    eq(#wow.sent, before, "nothing more goes")
    wow.now = NOW + 30 -- well past the few seconds the lines are hidden for after it ends
    SlashCmdList.ALTSFOREVER("sync Bob Smith") -- trying again while they're still away
    eq(wow.chatFilter("CHAT_MSG_SYSTEM", line:format("Bob")), true, "later lines stay hidden while one runs")

    -- Two swaps a first name could mean: neither is stopped on a guess.
    ns = syncStart()
    ns.db.syncWith = { ["Bob Smith"] = true, ["Bob Jones"] = true }
    syncFrom(ns, "Bob Smith", { k = "ping" })
    syncFrom(ns, "Bob Jones", { k = "ping" })
    syncFrom(ns, "Bob Smith", { k = "hello", v = 1, reply = true, auto = true, have = {} })
    syncFrom(ns, "Bob Jones", { k = "hello", v = 1, reply = true, auto = true, have = {} })
    syncFrom(ns, "Bob Smith", { k = "want", keys = { "Aldric" } })
    syncFrom(ns, "Bob Jones", { k = "want", keys = { "Aldric" } })
    wow.fire("CHAT_MSG_SYSTEM", line:format("Bob"))
    wow.sent = {}
    syncPump()
    assert(#syncSent(ns, "Bob Smith") > 0 and #syncSent(ns, "Bob Jones") > 0, "both still going")
end)

test("an automatic swap whose other side logs out says nothing and stops checking on them", function()
    local ns = syncStart()
    local line = "No player named '%s' is currently playing."
    ns.db.syncWith = { ["Bob Smith"] = true }
    syncFrom(ns, "Bob Smith", { k = "ping" })
    syncFrom(ns, "Bob Smith", { k = "hello", v = 1, reply = true, auto = true, have = {} })
    syncFrom(ns, "Bob Smith", { k = "want", keys = { "Aldric", "Tarn Moon" } })
    wow.fire("CHAT_MSG_SYSTEM", line:format("Bob Smith"))
    syncPump()
    eq(syncPrinted(), "")
    wow.sent = {}
    eq(progress(ns).going, false)
    wow.now = NOW + 700
    runTimers() -- the 10 minute check: their next login pings us instead
    wow.now = NOW + 1400
    runTimers()
    eq(#wow.sent, 0)
end)

test("a held-up hello given up on never goes out late", function()
    local ns = syncStart()
    wow.chatLockdown = true
    SlashCmdList.ALTSFOREVER("sync Bob Smith")
    wow.now = NOW + 121
    for _ = 1, 3 do runTimers() end
    assert(syncPrinted():find("Sync with Bob Smith stopped", 1, true), syncPrinted())
    wow.chatLockdown = nil
    syncPump()
    eq(#wow.sent, 0)
end)

-- The message that carried this character to the other side.
local function sent(ns, key)
    for _, msg in ipairs(syncSent(ns)) do
        if msg.k == "char" and msg.key == key then return msg end
    end
end

test("mail sent to an offline character leaves the time the rested XP estimate counts from", function()
    local ns = syncStart()
    local tarn = ns.db.chars["Tarn Moon"]
    local updated, seen = tarn.updated, tarn.seen
    wow.outbox = { { 100, 20 } }
    wow.now = NOW + 60
    SendMail("Tarn Moon", "subject", "")
    wow.fire("MAIL_SEND_SUCCESS")
    eq(tarn.updated, updated)
    eq(tarn.seen, seen)
    eq(tarn.mailSent[1].at, NOW + 60); eq(tarn.mailSent[1].by, "Aldric"); eq(tarn.mailSent[1].items[100], 20)
end)

test("a copy changed offline by 1.20.1 or before is still taken over one just as old", function()
    local ns = syncStart()
    local stamp = NOW + 60
    SlashCmdList.ALTSFOREVER("sync Bob Smith")
    syncFrom(ns, "Bob Smith", { k = "hello", v = 1, reply = true, have = { ["Tarn Moon"] = stamp } })
    syncPump()
    local keys = syncSent(ns)[2].keys
    eq(keys[1], "Tarn Moon", "theirs is newer: asked for")

    syncFrom(ns, "Bob Smith", { k = "char", key = "Tarn Moon", c = alt("Tarn Moon", "DRUID",
        { updated = NOW - DAY, changed = stamp, mail = { [100] = 20 } }) })
    eq(ns.db.chars["Tarn Moon"].mail[100], 20)
    eq(ns.db.chars["Tarn Moon"].changed, stamp)
end)

test("what you change on an offline character is offered to the other account", function()
    local ns = syncStart()
    wow.outbox = { { 100, 20 } }
    wow.now = NOW + 60
    SendMail("Tarn Moon", "subject", "")
    wow.fire("MAIL_SEND_SUCCESS")
    SlashCmdList.ALTSFOREVER("sync Bob Smith")
    eq(syncSent(ns, "Bob Smith")[1].have["Tarn Moon"], NOW - DAY, "no newer for it")
    syncFrom(ns, "Bob Smith", { k = "hello", v = 1, reply = true, have = {} })
    syncFrom(ns, "Bob Smith", { k = "want", keys = { "Tarn Moon" } })
    syncPump()
    local want
    for _, msg in ipairs(syncSent(ns, "Bob Smith")) do if msg.k == "want" then want = msg end end
    eq(want.ms["Tarn Moon"][1].items[100], 20, "the mail goes by itself")
    eq(want.rl, nil)
    eq(sent(ns, "Tarn Moon").c.mail[100], 20, "and with the character")

    ns = syncStart()
    wow.now = NOW + 90
    assert(ns.SetRole("Tarn Moon", "healer"))
    SlashCmdList.ALTSFOREVER("sync Bob Smith")
    eq(syncSent(ns, "Bob Smith")[1].have["Tarn Moon"], NOW - DAY)
    syncFrom(ns, "Bob Smith", { k = "hello", v = 1, reply = true, have = {} })
    syncPump()
    eq(syncSent(ns, "Bob Smith")[2].rl["Tarn Moon"].t, NOW + 90, "a role chosen for them")
    eq(syncSent(ns, "Bob Smith")[2].rl["Tarn Moon"].r, "healer")
end)

-- Peer review of the whole code, 2026-12-22 (P1 to P8, P20).
test("mail sent to an older copy of an alt never replaces the other account's newer one; both keep it", function()
    -- Here: yesterday's copy, mailed since, and a role chosen. There: played this morning.
    local ns = syncStart()
    local tarn = ns.db.chars["Tarn Moon"]
    wow.outbox = { { 100, 20 } }
    wow.now = NOW + 60
    SendMail("Tarn Moon", "subject", "")
    wow.fire("MAIL_SEND_SUCCESS")
    assert(ns.SetRole("Tarn Moon", "healer"))
    SlashCmdList.ALTSFOREVER("sync Bob Smith")
    syncFrom(ns, "Bob Smith", { k = "hello", v = 1, reply = true, have = { ["Tarn Moon"] = NOW - HOUR } })
    syncPump()
    eq(syncSent(ns, "Bob Smith")[2].keys[1], "Tarn Moon", "theirs is newer, whatever was done here")
    syncFrom(ns, "Bob Smith", { k = "char", key = "Tarn Moon", c = alt("Tarn Moon", "DRUID",
        { updated = NOW - HOUR, money = 99, role = "tank", roleAt = NOW - DAY, mailAt = NOW - HOUR, mail = { [100] = 1, [118] = 2 } }) })
    eq(tarn.money, 99, "their newer copy")
    eq(tarn.mail[100], 21, "with our mail added"); eq(tarn.mail[118], 2)
    eq(tarn.role, "healer", "and the later role"); eq(tarn.roleAt, NOW + 60)

    -- The other way: their copy is the old one, with mail and a role from today; ours is newer.
    ns = syncStart()
    tarn = ns.db.chars["Tarn Moon"]
    tarn.mail, tarn.mailAt = { [100] = 1 }, NOW - DAY
    local ms = { ["Tarn Moon"] = { { at = NOW - 60, by = "Bob Smith", n = 1, items = { [100] = 5 } },
        { at = NOW - 2 * DAY, by = "Bob Smith", n = 2, items = { [100] = 50 } }, "junk", { at = "x" } }, Nobody = {} }
    local function swap()
        SlashCmdList.ALTSFOREVER("sync Bob Smith")
        syncFrom(ns, "Bob Smith", { k = "hello", v = 1, reply = true, have = { ["Tarn Moon"] = NOW - 2 * DAY } })
        syncFrom(ns, "Bob Smith", { k = "want", keys = {}, ms = ms,
            rl = { ["Tarn Moon"] = { t = NOW - 30, r = "healer" }, Aldric = { t = NOW, r = "nonsense" }, Nobody = { t = 1 } } })
        syncFrom(ns, "Bob Smith", { k = "done", n = 0 })
        syncPump()
    end
    swap()
    eq(ns.char.roleAt, nil)
    eq(tarn.updated, NOW - DAY, "our newer copy stays"); eq(tarn.bags[118], 2)
    eq(tarn.mail[100], 6, "their mail added; what came before the mailbox was last open isn't")
    eq(tarn.role, "healer"); eq(ns.char.role, nil, "not a role a mage can have")
    swap()
    eq(tarn.mail[100], 6, "once, however often they tell us")
    -- One that says nothing of the role changes nothing.
    SlashCmdList.ALTSFOREVER("sync Bob Smith")
    syncFrom(ns, "Bob Smith", { k = "hello", v = 1, reply = true, have = {} })
    syncFrom(ns, "Bob Smith", { k = "want", keys = {}, rl = { ["Tarn Moon"] = { t = NOW } } })
    syncFrom(ns, "Bob Smith", { k = "done", n = 0 })
    syncPump()
    eq(tarn.role, "healer"); eq(tarn.roleAt, NOW - 30)
    -- A role cleared later (automatic) reaches us too.
    SlashCmdList.ALTSFOREVER("sync Bob Smith")
    syncFrom(ns, "Bob Smith", { k = "hello", v = 1, reply = true, have = {} })
    syncFrom(ns, "Bob Smith", { k = "want", keys = {}, rl = { ["Tarn Moon"] = { t = NOW, r = false } } })
    eq(tarn.role, nil); eq(tarn.roleAt, NOW)
end)

test("the list of mail sent goes when their mailbox is opened, and a damaged one is repaired", function()
    local ns = wow.load(FILES)
    wow.now = NOW
    wow.login({ v = 2, chars = { Aldric = alt("Aldric", "MAGE", { roleAt = "x",
        mailSent = { "junk", { at = NOW, by = "Bob", n = 1, items = { [5] = 1, x = 2 } }, { at = NOW } } }) } })
    eq(ns.char.roleAt, nil)
    eq(#ns.char.mailSent, 1); eq(ns.char.mailSent[1].items[5], 1); eq(ns.char.mailSent[1].items.x, nil)
    wow.fire("MAIL_SHOW"); wow.fire("MAIL_INBOX_UPDATE")
    eq(ns.char.mailSent, nil)
end)

test("forgetting the character you swap with stops the next swap, and one under way", function()
    local ns = syncStart()
    SlashCmdList.ALTSFOREVER("sync Bob Smith")
    syncFrom(ns, "Bob Smith", { k = "hello", v = 1, reply = true, have = { ["Bob Smith"] = NOW } })
    syncFrom(ns, "Bob Smith", { k = "want", keys = {} })
    syncFrom(ns, "Bob Smith", { k = "char", key = "Bob Smith", c = alt("Bob Smith", "WARRIOR", { updated = NOW }) })
    syncFrom(ns, "Bob Smith", { k = "done", n = 1 })
    syncPump()
    assert(ns.ForgetCharacter("Bob Smith"))
    wow.sent = {}
    wow.now = NOW + 600
    runTimers()
    syncPump()
    eq(#wow.sent, 0, "the 10 minute swap doesn't go to them")

    -- Part way through.
    ns = syncStart()
    SlashCmdList.ALTSFOREVER("sync Bob Smith")
    ns.db.chars["Bob Smith"] = alt("Bob Smith", "WARRIOR", { updated = NOW - DAY })
    syncFrom(ns, "Bob Smith", { k = "hello", v = 1, reply = true, have = { ["New Alt"] = NOW } })
    syncFrom(ns, "Bob Smith", { k = "want", keys = { "Aldric" } })
    assert(ns.ForgetCharacter("Bob Smith"))
    assert(syncPrinted():find("Sync with Bob Smith stopped: you forgot this character.", 1, true), syncPrinted())
    local n = #wow.sent
    syncPump()
    eq(#wow.sent, n, "nothing more goes")
    syncFrom(ns, "Bob Smith", { k = "char", key = "New Alt", c = alt("New Alt", "MAGE", { updated = NOW }) })
    eq(ns.db.chars["New Alt"], nil, "nothing more is taken")
end)

test("a forgotten character stays forgotten though something was done to them elsewhere since", function()
    local ns = syncStart()
    ns.db.syncWith = { ["Bob Smith"] = true }
    ns.ForgetCharacter("Tarn Moon")
    -- 1.20.1 offers them at the time of the change.
    syncOffer(ns, "Bob Smith", { ["Tarn Moon"] = NOW + HOUR })
    syncFrom(ns, "Bob Smith", { k = "char", key = "Tarn Moon", c = alt("Tarn Moon", "DRUID",
        { updated = NOW - HOUR, changed = NOW + HOUR }) })
    eq(ns.db.chars["Tarn Moon"], nil)
    eq(ns.db.forgotten["Tarn Moon"], NOW); eq((ns.db.syncWith or {})["Tarn Moon"], nil)
end)

test("a bare first name isn't taken for someone synced with before", function()
    local ns = syncStart()
    ns.db.syncWith = { ["Bob Smith"] = true }
    syncFrom(ns, "Bob", { k = "hello", v = 1, have = {} })
    eq(wow.popup and wow.popup.text, "Bob", "the player is asked")
    syncPump()
    eq(syncKinds(syncSent(ns, "Bob")), "asking")
    -- The same while the 10 minute swap's own hello is still unanswered.
    for _, auto in ipairs({ true, false }) do
        ns = syncStart()
        ns.db.syncWith = { ["Bob Smith"] = true }
        syncFrom(ns, "Bob Smith", { k = "ping" })
        eq(syncKinds(syncSent(ns, "Bob Smith")), "hello")
        syncFrom(ns, "Bob", { k = "hello", v = 1, auto = auto, have = {} })
        syncFrom(ns, "Bob", { k = "want", keys = { "Aldric" } })
        syncFrom(ns, "Bob Smith", { k = "hello", v = 1, reply = true, have = {} })
        syncPump()
        eq(syncKinds(syncSent(ns, "Bob")), auto and "no" or "asking", "nothing of ours to Bob")
        eq(syncKinds(syncSent(ns, "Bob Smith")), "hello,want", "Bob Smith's own answer still counts")
    end
end)

test("only characters asked for are taken, each once, and none before the other side has answered", function()
    local ns = syncStart()
    local new = { k = "char", key = "New Alt", c = alt("New Alt", "MAGE", { updated = NOW }) }
    local newer = { k = "char", key = "Tarn Moon", c = alt("Tarn Moon", "DRUID", { updated = NOW, money = 5 }) }
    SlashCmdList.ALTSFOREVER("sync Bob Smith")
    syncFrom(ns, "Bob Smith", new)
    eq(ns.db.chars["New Alt"], nil, "no answer from them yet")
    syncFrom(ns, "Bob Smith", { k = "want", keys = { "Aldric" } })
    syncFrom(ns, "Bob Smith", { k = "done", n = 0 })
    syncFrom(ns, "Bob Smith", { k = "hello", v = 1, reply = true, have = { ["New Alt"] = NOW } })
    syncFrom(ns, "Bob Smith", newer)
    eq(ns.db.chars["Tarn Moon"].money, nil, "never asked for")
    eq((ns.db.syncWith or {})["Tarn Moon"], nil, "nor trusted for it")
    syncFrom(ns, "Bob Smith", new)
    eq(ns.db.chars["New Alt"].class, "MAGE")
    new.c.updated, new.c.money = NOW + 5, 7
    syncFrom(ns, "Bob Smith", new)
    eq(ns.db.chars["New Alt"].money, nil, "once")
    syncPump()
    eq(syncKinds(syncSent(ns, "Bob Smith")), "hello,want", "nothing went for the early want either")
end)

test("a character lost on the way ends the swap as failed; one they no longer have doesn't", function()
    local function swap(n, arrives)
        local ns = syncStart()
        SlashCmdList.ALTSFOREVER("sync Bob Smith")
        syncFrom(ns, "Bob Smith", { k = "hello", v = 1, reply = true, have = { ["New Alt"] = NOW, ["Old Alt"] = NOW } })
        syncFrom(ns, "Bob Smith", { k = "want", keys = {} })
        if arrives then
            syncFrom(ns, "Bob Smith", { k = "char", key = "New Alt", c = alt("New Alt", "MAGE", { updated = NOW }) })
        end
        syncFrom(ns, "Bob Smith", { k = "done", n = n })
        syncPump()
        local _, _, status, going = ns.SyncProgress()
        eq(going, false)
        return status
    end
    eq(swap(2, true), "Sync with Bob Smith stopped: some characters didn't arrive.")
    eq(swap(1, false), "Sync with Bob Smith stopped: some characters didn't arrive.")
    eq(swap(1, true), "Got 1 characters from Bob Smith. Sent 0 characters to Bob Smith.", "forgotten there since")
end)

test("a record that isn't a character's is still waited for, and the count must match", function()
    local failed = "Sync with Bob Smith stopped: some characters didn't arrive."
    local function swap(n, ...)
        local ns = syncStart()
        SlashCmdList.ALTSFOREVER("sync Bob Smith")
        syncFrom(ns, "Bob Smith", { k = "hello", v = 1, reply = true, have = { ["New Alt"] = NOW } })
        syncFrom(ns, "Bob Smith", { k = "want", keys = {} })
        for _, c in ipairs({ ... }) do syncFrom(ns, "Bob Smith", { k = "char", key = "New Alt", c = c }) end
        syncFrom(ns, "Bob Smith", { k = "done", n = n })
        syncPump()
        return ns, (select(3, ns.SyncProgress()))
    end
    local ns, status = swap(1, {})
    eq(status, failed, "an empty record"); eq(ns.db.chars["New Alt"], nil)
    ns, status = swap(1, {}, { class = 5, updated = NOW }, { class = "MAGE" }, alt("New Alt", "MAGE", { updated = NOW }))
    eq(ns.db.chars["New Alt"].class, "MAGE", "the good copy after it is taken")
    eq(status, "Got 1 characters from Bob Smith. Sent 0 characters to Bob Smith.")
    ns, status = swap(3, alt("New Alt", "MAGE", { updated = NOW }))
    eq(status, failed, "they say they sent more")
    ns, status = swap("x", alt("New Alt", "MAGE", { updated = NOW }))
    eq(status, failed)
    -- One no newer than ours by the time it comes did arrive.
    ns = syncStart()
    SlashCmdList.ALTSFOREVER("sync Bob Smith")
    syncFrom(ns, "Bob Smith", { k = "hello", v = 1, reply = true, have = { ["Tarn Moon"] = NOW } })
    syncFrom(ns, "Bob Smith", { k = "want", keys = {} })
    syncFrom(ns, "Bob Smith", { k = "char", key = "Tarn Moon", c = alt("Tarn Moon", "DRUID", { updated = NOW - 2 * DAY }) })
    syncFrom(ns, "Bob Smith", { k = "done", n = 1 })
    syncPump()
    eq((select(3, ns.SyncProgress())), "Got 0 characters from Bob Smith. Sent 0 characters to Bob Smith.")
end)

test("two mails sent in the second their mailbox is read aren't counted again by a sync", function()
    local ns = syncStart()
    local tarn = ns.db.chars["Tarn Moon"]
    for _ = 1, 2 do
        wow.outbox = { { 100, 20 } }
        SendMail("Tarn Moon", "subject", "")
        wow.fire("MAIL_SEND_SUCCESS")
    end
    eq(tarn.mail[100], 40)
    eq(#tarn.mailSent, 2); eq(tarn.mailSent[1].at, NOW); eq(tarn.mailSent[2].at, NOW, "when it was really sent")
    assert(tarn.mailSent[1].n ~= tarn.mailSent[2].n)
    -- Both reach a copy that hasn't seen them, once.
    local copy = { mailAt = NOW - 5 }
    ns.TakeMailSent(copy, tarn.mailSent); ns.TakeMailSent(copy, tarn.mailSent)
    eq(copy.mail[100], 40)
    -- Their other account read the mailbox that same second, with both in it.
    ns.db.syncWith = { ["Bob Smith"] = true }
    syncOffer(ns, "Bob Smith", { ["Tarn Moon"] = NOW + 5 })
    syncFrom(ns, "Bob Smith", { k = "char", key = "Tarn Moon", c = alt("Tarn Moon", "DRUID",
        { updated = NOW + 5, mailAt = NOW, mail = { [100] = 40 } }) })
    eq(tarn.mail[100], 40)
end)

test("a long list of sent mail is bounded, and replaying it costs little and adds nothing", function()
    local ns = syncStart()
    local MAX = ns.MAX_MAIL_SENT
    local function list(first, last)
        local out = {}
        for i = first, last do out[#out + 1] = { at = NOW - 5000 + i, by = "Bob Smith", n = 1, items = { [100] = 1 } } end
        return out
    end
    local c = {}
    for _ = 1, 3 do ns.TakeMailSent(c, list(1, MAX)) end
    eq(c.mail[100], MAX); eq(#c.mailSent, MAX)
    -- More: the oldest go from the list, stay counted, and aren't added again.
    ns.TakeMailSent(c, list(MAX + 1, MAX + 50))
    eq(c.mail[100], MAX + 50); eq(#c.mailSent, MAX); eq(c.mailSent[1].at, NOW - 5000 + 51)
    ns.TakeMailSent(c, list(1, 50))
    eq(c.mail[100], MAX + 50)
    -- However long theirs is, only so many are looked at.
    local long, reads = list(1, 1000), 0
    for i, e in ipairs(long) do
        long[i] = setmetatable({}, { __index = function(_, k) reads = reads + 1 return e[k] end })
    end
    ns.TakeMailSent(c, long)
    assert(reads <= MAX * 20, reads .. " reads")
    -- A long one saved or received as part of a character is cut to the newest.
    local d = { mailSent = list(1, 1000) }
    ns.RepairChar(d)
    eq(#d.mailSent, MAX); eq(d.mailSent[MAX].at, NOW - 4000)
    -- The same with a whole character from a sync, without moving the list up over and over.
    ns.db.syncWith = { ["Bob Smith"] = true }
    syncOffer(ns, "Bob Smith", { ["New Alt"] = NOW })
    local remove, moved = table.remove, 0
    table.remove = function(t, i)
        if i and #t > MAX then moved = moved + #t - i end
        return remove(t, i)
    end
    local ok, err = pcall(syncFrom, ns, "Bob Smith", { k = "char", key = "New Alt",
        c = alt("New Alt", "MAGE", { updated = NOW, mailSent = list(1, 1000) }) })
    table.remove = remove
    assert(ok, err)
    local sent = ns.db.chars["New Alt"].mailSent
    eq(#sent, MAX); eq(sent[1].at, NOW - 5000 + 1000 - MAX + 1); eq(sent[MAX].at, NOW - 4000)
    assert(moved <= 1000, moved .. " entries moved")
end)

test("a character asked for again and again is sent once, and only what was offered goes", function()
    local ns = syncStart()
    SlashCmdList.ALTSFOREVER("sync Bob Smith")
    syncFrom(ns, "Bob Smith", { k = "hello", v = 1, reply = true, have = {} })
    ns.db.chars["Late Alt"] = alt("Late Alt", "MAGE", { updated = NOW })
    local keys = { "Late Alt" }
    for i = 1, 500 do keys[i + 1] = "Tarn Moon" end
    local encodes, encode = 0, ns.SyncEncode
    ns.SyncEncode = function(v)
        if type(v) == "table" and v.k == "char" then encodes = encodes + 1 end
        return encode(v)
    end
    syncFrom(ns, "Bob Smith", { k = "want", keys = keys })
    ns.SyncEncode = encode
    syncPump()
    eq(encodes, 1)
    eq(syncKinds(syncSent(ns, "Bob Smith")), "hello,want,plan,char,done")
end)

test("unfinished sync messages: junk pieces spoil them, and they go with time or their swap", function()
    local ns = syncStart()
    local hello = ns.SyncEncode({ k = "hello", v = 1, have = {} })
    local function piece(mark, body, who) wow.fire("CHAT_MSG_ADDON", "AltsForever", mark .. body, "WHISPER", who or "Cara Lin") end
    local a, b = hello:sub(1, 10), hello:sub(11)
    piece("b", a); piece("c", ""); piece("d", b)
    eq(wow.popup, nil, "an empty piece")
    piece("b", a); piece("x", b:sub(1, 5)); piece("d", b:sub(6))
    eq(wow.popup, nil, "a marker we never send")
    -- Tiny pieces, well under the byte limit.
    piece("b", hello:sub(1, 1))
    for i = 2, #hello - 1 do piece("c", hello:sub(i, i)) end
    piece("d", hello:sub(-1))
    eq(wow.popup, nil, "more pieces than any hello has")
    -- Nothing more of it for two minutes: dropped by itself.
    piece("b", a)
    wow.now = NOW + 121
    for _ = 1, 2 do runTimers() end
    piece("d", b)
    eq(wow.popup, nil, "too old")
    -- Five strangers at once, no more.
    for i = 1, 5 do piece("b", a, "Stranger " .. i) end
    piece("b", a); piece("d", b)
    eq(wow.popup, nil, "a sixth")
    piece("d", b, "Stranger 1")
    eq(wow.popup.text, "Stranger 1", "the others are read")

    -- With a swap: gone when it ends.
    ns = syncStart()
    SlashCmdList.ALTSFOREVER("sync Bob Smith")
    piece("b", a, "Bob Smith")
    syncFrom(ns, "Bob Other", { k = "no" })
    ns.SyncForget("Bob Smith")
    piece("d", b, "Bob Smith")
    eq(wow.popup, nil)
end)

test("open bags and search windows show what a sync brings in", function()
    local ns = syncStart()
    wow.itemNames[2589], wow.itemNames[118] = "Linen Cloth", "Minor Healing Potion"
    ns.db.syncWith = { ["Bob Smith"] = true }
    ns.ShowBags("Tarn Moon", "bags")
    ns.ToggleSearch("linen")
    local fills, searches = 0, 0
    local bags, search = ns.BagsGuildChanged, ns.SearchGuildChanged
    ns.BagsGuildChanged = function() fills = fills + 1 bags() end
    ns.SearchGuildChanged = function() searches = searches + 1 search() end
    eq(#ns.SearchMatches("linen"), 0)
    syncOffer(ns, "Bob Smith", { ["Tarn Moon"] = NOW, ["New Alt"] = NOW })
    syncFrom(ns, "Bob Smith", { k = "char", key = "Tarn Moon", c = alt("Tarn Moon", "DRUID", { updated = NOW, bags = { [2589] = 9 } }) })
    syncFrom(ns, "Bob Smith", { k = "char", key = "New Alt", c = alt("New Alt", "MAGE", { updated = NOW }) })
    syncPump()
    eq(fills, 1, "once for both characters"); eq(searches, 1)
    eq(#ns.SearchMatches("linen"), 1)
    local seen
    for _, b in ipairs(AltsForeverBagsFrame.slots) do if b:IsShown() and b.id == 2589 then seen = true end end
    eq(seen, true, "the shown alt's new cloth")
end)

test("a damaged offline change time is dropped at load", function()
    local ns = wow.load(FILES)
    wow.now = NOW
    wow.login({ v = 2, chars = { ["Tarn Moon"] = alt("Tarn Moon", "DRUID", { changed = "soon" }) } })
    eq(ns.db.chars["Tarn Moon"].changed, nil)
end)

-- A player's report, 2026-12-26 (1.21.0): they typed their other character's second name
-- without its capital. The request arrived and was accepted, but the answers come from the
-- real name, so none was matched to the swap and it gave up.
test("a name typed without its capitals still syncs, and goes by the real name from the first answer", function()
    for _, typed in ipairs({ "Bob smith", "bob smith", "BOB SMITH", "bob smith-Realm" }) do
        local ns = syncStart()
        SlashCmdList.ALTSFOREVER("sync " .. typed)
        eq(syncKinds(syncSent(ns, typed)), "hello")
        syncFrom(ns, "Bob Smith", { k = "asking" })
        assert(syncPrinted():find("Waiting for Bob Smith to accept", 1, true), typed .. ": " .. syncPrinted())
        runTimers()
        eq(syncPrinted():find("No answer", 1, true), nil, "their player is still reading the pop-up")
        syncFrom(ns, "Bob Smith", { k = "hello", v = 1, reply = true, have = { ["Bob Smith"] = NOW } })
        syncFrom(ns, "Bob Smith", { k = "want", keys = { "Aldric" } })
        syncFrom(ns, "Bob Smith", { k = "char", key = "Bob Smith", c = alt("Bob Smith", "WARRIOR", { updated = NOW }) })
        syncFrom(ns, "Bob Smith", { k = "done", n = 1 })
        syncPump()
        eq(syncKinds(syncSent(ns, "Bob Smith")), "want,plan,char,done", typed)
        eq(ns.db.chars["Bob Smith"].class, "WARRIOR")
        eq(progress(ns).going, false)
        eq(progress(ns).status, "Got 1 characters from Bob Smith. Sent 1 characters to Bob Smith.")
        eq(syncPrinted():find("No answer", 1, true), nil, syncPrinted())
        eq(table.concat(ns.SyncPartners(), ","), "Bob Smith", "only the real name is remembered")
    end
end)

test("a mistyped swap still gives up, stalls and can be tried again under the real name", function()
    -- Their player never answers the pop-up.
    local ns = syncStart()
    SlashCmdList.ALTSFOREVER("sync bob smith")
    syncFrom(ns, "Bob Smith", { k = "asking" })
    syncPump()
    assert(syncPrinted():find("No answer from Bob Smith", 1, true), syncPrinted())
    eq(progress(ns).going, false)

    -- They answer, then nothing more comes.
    ns = syncStart()
    SlashCmdList.ALTSFOREVER("sync bob smith")
    syncFrom(ns, "Bob Smith", { k = "hello", v = 1, reply = true, have = { ["Bob Smith"] = NOW } })
    wow.now = NOW + 121
    runTimers()
    assert(syncPrinted():find("Sync with Bob Smith stopped: nothing heard for two minutes.", 1, true), syncPrinted())

    -- They decline.
    ns = syncStart()
    SlashCmdList.ALTSFOREVER("sync bob smith")
    syncFrom(ns, "Bob Smith", { k = "no" })
    assert(syncPrinted():find("Bob Smith declined.", 1, true), syncPrinted())
    eq(progress(ns).going, false)
end)

test("one swap at a time with a character, however their name is typed", function()
    local ns = syncStart()
    SlashCmdList.ALTSFOREVER("sync bob smith")
    SlashCmdList.ALTSFOREVER("sync Bob Smith")
    assert(syncPrinted():find("Already swapping characters with bob smith.", 1, true), syncPrinted())
    eq(#syncSent(ns), 1, "asked once")
    syncFrom(ns, "Bob Smith", { k = "hello", v = 1, reply = true, have = {} })
    SlashCmdList.ALTSFOREVER("sync BOB SMITH")
    assert(syncPrinted():find("Already swapping characters with Bob Smith.", 1, true), syncPrinted())

    -- Both asked at once, ours held back by a chat lockdown: when it ends, all of it goes.
    ns = syncStart()
    wow.chatLockdown = true
    SlashCmdList.ALTSFOREVER("sync bob smith")
    syncFrom(ns, "Bob Smith", { k = "hello", v = 1, have = { ["Bob Smith"] = NOW } })
    eq(wow.popup, nil, "we asked them ourselves")
    eq(progress(ns).status, "Swapping characters with Bob Smith...")
    -- Stopped before anything went: the first hello, queued under the typed name, goes too.
    ns.db.chars["Bob Smith"] = alt("Bob Smith", "WARRIOR", { updated = NOW - DAY })
    assert(ns.ForgetCharacter("Bob Smith"))
    wow.chatLockdown = nil
    syncPump()
    eq(#wow.sent, 0)

    -- The 10 minute swap falling due meanwhile.
    ns = syncStart()
    midSwap(ns)
    syncFrom(ns, "Bob Smith", { k = "want", keys = {} })
    syncFrom(ns, "Bob Smith", { k = "done", n = 0 })
    syncPump()
    eq(progress(ns).going, false)
    wow.now = NOW + 600
    wow.sent = {}
    SlashCmdList.ALTSFOREVER("sync bob smith")
    local check
    for i, fn in ipairs(wow.timers) do if wow.delays[fn] == 600 then check = i end end
    table.remove(wow.timers, check)()
    syncPump()
    eq(#syncSent(ns, "bob smith"), 1)
    eq(#syncSent(ns, "Bob Smith"), 0, "it leaves the one you started alone")

    -- Forgotten while they've yet to answer.
    ns = syncStart()
    ns.db.chars["Bob Smith"] = alt("Bob Smith", "WARRIOR", { updated = NOW - DAY })
    SlashCmdList.ALTSFOREVER("sync bob smith")
    assert(ns.ForgetCharacter("Bob Smith"))
    syncFrom(ns, "Bob Smith", { k = "hello", v = 1, reply = true, have = {} })
    syncPump()
    eq(syncKinds(syncSent(ns)), "hello", "their answer comes too late")
    eq(ns.db.syncWith, nil)
end)

test("accented capitals in a typed name count as the same letter; another name never does", function()
    local ns = syncStart()
    SlashCmdList.ALTSFOREVER("sync éloise Örn")
    syncFrom(ns, "Éloise Örn", { k = "hello", v = 1, reply = true, have = {} })
    syncPump()
    eq(syncKinds(syncSent(ns, "Éloise Örn")), "want")

    ns = syncStart()
    SlashCmdList.ALTSFOREVER("sync eloise orn")
    syncFrom(ns, "Éloise Örn", { k = "hello", v = 1, reply = true, have = {} })
    syncFrom(ns, "Eloise", { k = "hello", v = 1, reply = true, have = {} })
    syncPump()
    eq(syncKinds(syncSent(ns)), "hello", "nothing to either: only capitals may differ")

    ns = syncStart()
    SlashCmdList.ALTSFOREVER("sync ALDRIC")
    eq(#wow.sent, 0, "that's you")
end)
