-- Tests: respecs at a class trainer, class talents and Legacy (Talents.lua). Loaded by tests/run.lua.
-- The owner's request (2026-12-10): detect resets and track what they cost. The trainer's offer is
-- CONFIRM_TALENT_WIPE (copper, kind: 1 = class talents, 5 = Legacy; owner's probe: 5g and 10g).

local RS_NOW = 1800000000
local RS_DAY = 86400

function rsLogin(saved)
    local ns = wow.load(FILES)
    wow.now = RS_NOW
    wow.money = 1000000
    wow.login(saved)
    wow.fire("PLAYER_ENTERING_WORLD")
    return ns
end

-- The lines as "label = value", joined.
function rsText(ns, c, now)
    local out = {}
    for _, l in ipairs(ns.RespecLines(c, now or RS_NOW)) do out[#out + 1] = l[1] .. " = " .. l[2] end
    return table.concat(out, " | ")
end

-- The trainer offers a reset, the player accepts, and the gold goes.
function rsPay(cost, kind)
    wow.fire("CONFIRM_TALENT_WIPE", cost, kind)
    ConfirmTalentWipe()
    wow.money = wow.money - cost
    wow.fire("PLAYER_MONEY")
end

test("respecs: the trainer's price is kept, and a reset counts once its gold has gone", function()
    local ns = rsLogin()
    local c = ns.char
    wow.fire("CONFIRM_TALENT_WIPE", 50000, 1)
    local r = ns.RespecRecord(c, "talents")
    eq(r.quote, 50000); eq(r.quoteAt, RS_NOW); eq(r.count, 0)
    eq(rsText(ns, c), "Next talent reset = " .. ns.GoldShort(50000), "no reset seen: no countdown")
    ConfirmTalentWipe()
    eq(ns.RespecRecord(c, "talents").count, 0, "not until the gold goes")
    wow.money = wow.money - 50000
    wow.fire("PLAYER_MONEY")
    r = ns.RespecRecord(c, "talents")
    eq(r.count, 1); eq(r.copper, 50000); eq(r.last, RS_NOW)
    eq(rsText(ns, c, RS_NOW + 2 * RS_DAY), "Talent resets = 1 · " .. ns.GoldShort(50000) .. " spent · last 2d ago"
        .. " | Next talent reset = about " .. ns.GoldShort(100000) .. " · " .. ns.GoldShort(50000) .. " in 5d 0h")
    eq(rsText(ns, c), "Talent resets = 1 · " .. ns.GoldShort(50000) .. " spent · last just now"
        .. " | Next talent reset = about " .. ns.GoldShort(100000) .. " · " .. ns.GoldShort(50000) .. " in 7d 0h")
    -- A second, dearer one adds up.
    rsPay(100000, 1)
    r = ns.RespecRecord(c, "talents")
    eq(r.count, 2); eq(r.copper, 150000)
    eq(ns.RespecRecord(c, "legacy"), nil, "Legacy untouched")
    eq(c.respecs.talents, "2,150000," .. RS_NOW .. ",100000," .. RS_NOW .. ",1", "stored as one short string")
end)

test("respecs: a cancelled or refused reset isn't counted, nor is gold spent later", function()
    local ns = rsLogin()
    local c = ns.char
    -- Cancelled: no accept, then gold spent elsewhere.
    wow.fire("CONFIRM_TALENT_WIPE", 50000, 1)
    wow.money = wow.money - 50000
    wow.fire("PLAYER_MONEY")
    eq(ns.RespecRecord(c, "talents").count, 0, "cancelled")
    -- Accepted, but the server refused it (no gold went); gold spent much later doesn't count.
    wow.fire("CONFIRM_TALENT_WIPE", 50000, 1)
    ConfirmTalentWipe()
    wow.money = wow.money + 100
    wow.fire("PLAYER_MONEY")
    eq(ns.RespecRecord(c, "talents").count, 0, "gold came in, not out")
    wow.gameTime = wow.gameTime + 31
    wow.money = wow.money - 50000
    wow.fire("PLAYER_MONEY")
    eq(ns.RespecRecord(c, "talents").count, 0, "too late to be the reset")
    -- Refused, then gold spent inside the 30 s: more than the price, or after an error message.
    wow.fire("CONFIRM_TALENT_WIPE", 50000, 1)
    ConfirmTalentWipe()
    wow.money = wow.money - 60000
    wow.fire("PLAYER_MONEY")
    eq(ns.RespecRecord(c, "talents").count, 0, "not the price: not the reset")
    wow.money = wow.money - 50000
    wow.fire("PLAYER_MONEY")
    eq(ns.RespecRecord(c, "talents").count, 0, "only the next change to the gold counts")
    wow.fire("CONFIRM_TALENT_WIPE", 50000, 1)
    ConfirmTalentWipe()
    wow.fire("UI_ERROR_MESSAGE", 1, "You can't do that")
    wow.money = wow.money - 50000
    wow.fire("PLAYER_MONEY")
    eq(ns.RespecRecord(c, "talents").count, 0, "the game said no")
    -- An accept with no offer seen does nothing.
    ConfirmTalentWipe()
    wow.money = wow.money - 50000
    wow.fire("PLAYER_MONEY")
    eq(ns.RespecRecord(c, "talents").count, 0)
    -- Other kinds and secret values are left alone.
    wow.fire("CONFIRM_TALENT_WIPE", 70000, 2)
    wow.fire("CONFIRM_TALENT_WIPE", 70000, nil)
    wow.fire("CONFIRM_TALENT_WIPE", wow.SECRET, 5)
    wow.fire("CONFIRM_TALENT_WIPE", 70000, wow.SECRET)
    eq(ns.RespecRecord(c, "legacy"), nil)
    eq(ns.RespecRecord(c, "talents").quote, 50000, "the talent price untouched")
    ConfirmTalentWipe()
    wow.money = wow.money - 70000
    wow.fire("PLAYER_MONEY")
    eq(ns.RespecRecord(c, "talents").count, 0, "an unknown kind's reset isn't counted")
end)

test("respecs: Legacy's price steps up with each reset and down a step every 7 days", function()
    local ns = rsLogin()
    local c = ns.char
    wow.fire("CONFIRM_TALENT_WIPE", 100000, 5)
    eq(rsText(ns, c), "Next Legacy reset = " .. ns.GoldShort(100000), "the lowest step: nothing to wait for")
    rsPay(100000, 5)
    local price, worked, dropAt, dropTo = ns.RespecPrice(c, "legacy", RS_NOW + 3 * RS_DAY)
    eq(price, 200000); eq(worked, true); eq(dropAt, RS_NOW + 7 * RS_DAY); eq(dropTo, 100000)
    eq(rsText(ns, c, RS_NOW + 3 * RS_DAY), "Legacy resets = 1 · " .. ns.GoldShort(100000) .. " spent · last 3d ago"
        .. " | Next Legacy reset = about " .. ns.GoldShort(200000) .. " · " .. ns.GoldShort(100000) .. " in 4d 0h")
    eq(ns.RespecPrice(c, "legacy", RS_NOW + 7 * RS_DAY), 100000, "a week on, a step lower")
    eq(select(3, ns.RespecPrice(c, "legacy", RS_NOW + 7 * RS_DAY)), nil, "at the bottom: no countdown")
    -- Three resets in a row: 10, 20, 40, so the next is 100g, three steps from the bottom.
    rsPay(200000, 5)
    rsPay(400000, 5)
    price, worked, dropAt, dropTo = ns.RespecPrice(c, "legacy", RS_NOW + 8 * RS_DAY)
    eq(price, 400000, "100g a week on is 40g"); eq(worked, true)
    eq(dropAt, RS_NOW + 14 * RS_DAY, "the next step down"); eq(dropTo, 200000)
    eq(ns.RespecPrice(c, "legacy", RS_NOW + 100 * RS_DAY), 100000, "never below the first step")
    -- The trainer's word wins over the estimate, and the clock still runs from the reset.
    wow.now = RS_NOW + 2 * RS_DAY
    wow.fire("CONFIRM_TALENT_WIPE", 200000, 5)
    price, worked, dropAt, dropTo = ns.RespecPrice(c, "legacy", RS_NOW + 3 * RS_DAY)
    eq(price, 200000); eq(worked, false); eq(dropAt, RS_NOW + 7 * RS_DAY); eq(dropTo, 100000)
    price, worked, dropAt = ns.RespecPrice(c, "legacy", RS_NOW + 7 * RS_DAY)
    eq(price, 100000, "a step lower at the reset's week"); eq(worked, true); eq(dropAt, nil)
    -- A price not on the list is shown as asked, and not guessed once paid.
    local other = {}
    ns.RespecQuoted(other, "legacy", 123456, RS_NOW)
    eq(ns.RespecPrice(other, "legacy", RS_NOW + 30 * RS_DAY), 123456)
    ns.RespecPaid(other, "legacy", 123456, RS_NOW)
    eq(ns.RespecPrice(other, "legacy", RS_NOW), nil)
    eq(rsText(ns, {}), "", "none known: nothing said")
end)

test("respecs: a price asked in the same second as a reset is the newer one", function()
    local ns = rsLogin()
    local c = {}
    ns.RespecPaid(c, "talents", 50000, RS_NOW)
    ns.RespecQuoted(c, "talents", 100000, RS_NOW)
    local price, worked = ns.RespecPrice(c, "talents", RS_NOW)
    eq(price, 100000, "the trainer's next price, not a step past it"); eq(worked, false)
    -- Offered and paid in one second: the reset is the newer.
    local d = {}
    ns.RespecQuoted(d, "talents", 100000, RS_NOW)
    ns.RespecPaid(d, "talents", 100000, RS_NOW)
    price, worked = ns.RespecPrice(d, "talents", RS_NOW)
    eq(price, 150000); eq(worked, true)
    -- A record from before the flag is read from its times.
    local old = { respecs = { talents = "1,50000," .. RS_NOW .. ",50000," .. RS_NOW } }
    eq(ns.RespecRecord(old, "talents").paid, true)
    eq(ns.RespecPrice(old, "talents", RS_NOW), 100000)
    old.respecs.talents = "1,50000," .. RS_NOW .. ",100000," .. (RS_NOW + 5)
    eq(ns.RespecRecord(old, "talents").paid, false)
    eq(ns.RespecPrice(old, "talents", RS_NOW + 5), 100000)
    eq(ns.RespecRecord({ respecs = { talents = "1,50000,0,50000,0,2" } }, "talents"), nil, "a flag of 0 or 1 only")
end)

test("respecs: class talents climb 1g, 5g, 10g, then 5g a time to 50g, a step down every 7 days", function()
    local ns = rsLogin()
    local c = ns.char
    rsPay(10000, 1)
    rsPay(50000, 1)
    rsPay(100000, 1)
    local price, worked, dropAt, dropTo = ns.RespecPrice(c, "talents", RS_NOW)
    eq(price, 150000); eq(worked, true); eq(dropAt, RS_NOW + 7 * RS_DAY); eq(dropTo, 100000)
    eq(ns.RespecPrice(c, "talents", RS_NOW + 15 * RS_DAY), 50000, "two weeks on, two steps down")
    for _ = 1, 10 do rsPay(ns.RespecPrice(c, "talents", RS_NOW), 1) end
    eq(ns.RespecPrice(c, "talents", RS_NOW), 500000, "no dearer than 50g")
    -- A price asked with no reset seen here: no countdown, but it still falls week by week.
    local other = {}
    ns.RespecQuoted(other, "talents", 50000, RS_NOW)
    price, worked, dropAt = ns.RespecPrice(other, "talents", RS_NOW + RS_DAY)
    eq(price, 50000); eq(worked, false); eq(dropAt, nil)
    price, worked = ns.RespecPrice(other, "talents", RS_NOW + 7 * RS_DAY)
    eq(price, 10000); eq(worked, true)
end)

test("respecs: shown in the overview row and Spec cell tooltips and on the Talents page", function()
    local ns = rsLogin()
    rsPay(50000, 1)
    SlashCmdList.ALTSFOREVER("")
    local you = overviewRows()[1]
    you.scripts.OnEnter(you)
    local lines = {}
    for _, l in ipairs(GameTooltip.lines) do lines[#lines + 1] = table.concat(l, " = ") end
    local all = table.concat(lines, " | ")
    assert(all:find("Talent resets = 1 · " .. ns.GoldShort(50000) .. " spent · last just now", 1, true), all)
    -- The Talents page: a "Respec costs" line with the lines on hover; hidden with none.
    ns.ShowCharacter(ns.charKey, "talents")
    local page = ns.CharacterPage("talents")
    eq(page.respec:IsShown(), true)
    page.respec.scripts.OnEnter(page.respec)
    lines = {}
    for _, l in ipairs(GameTooltip.lines) do lines[#lines + 1] = table.concat(l, " = ") end
    all = table.concat(lines, " | ")
    assert(all:find("Respec costs", 1, true) and all:find("Talent resets = 1", 1, true), all)
    ns.char.respecs = nil
    ns.ShowCharacter(ns.charKey, "talents", nil, true)
    eq(page.respec:IsShown(), false)
end)

test("respecs: a damaged record is dropped at load, the rest kept", function()
    local ns = rsLogin({ v = 2, chars = { ["Brak Stone"] = alt("Brak Stone", "WARRIOR",
        { respecs = { talents = 5, legacy = "1,100000," .. RS_NOW .. ",100000," .. RS_NOW, [3] = "x" } }) } })
    local c = AltsForeverDB.chars["Brak Stone"]
    eq(c.respecs.talents, nil); eq(c.respecs[3], nil)
    eq(ns.RespecRecord(c, "legacy").count, 1)
    eq(ns.RespecRecord({ respecs = { legacy = "garbage" } }, "legacy"), nil, "unreadable = none")
end)
