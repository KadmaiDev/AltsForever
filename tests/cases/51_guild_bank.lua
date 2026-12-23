-- Tests: guild banks (GuildBank.lua): read tab by tab while open, shown in item tooltips under
-- your characters (not in their Total), in the bags window's Guild bank view and the search.
-- Loaded by tests/run.lua.

-- Runs the timers queued so far (and those they queue), up to `rounds` rounds, whatever
-- their delays.
function gbTimers(rounds)
    for _ = 1, rounds or 10 do
        local fns = wow.timers
        if #fns == 0 then return end
        wow.timers = {}
        for _, fn in ipairs(fns) do fn() end
    end
end

-- A clock for the guild bank's timers: gbRun(s) moves it on s seconds, running each timer
-- when it's due, in the order they fall due (the reading depends on which comes first).
gbNow, gbPending, gbSeq = 0, {}, 0
local function gbCollect()
    for _, fn in ipairs(wow.timers) do
        gbSeq = gbSeq + 1
        gbPending[#gbPending + 1] = { due = gbNow + (wow.delays[fn] or 0), fn = fn, seq = gbSeq }
    end
    wow.timers = {}
end
function gbRun(seconds)
    local stop = gbNow + seconds + 1e-9
    gbCollect()
    while true do
        table.sort(gbPending, function(a, b)
            if a.due ~= b.due then return a.due < b.due end
            return a.seq < b.seq
        end)
        local first = gbPending[1]
        if not first or first.due > stop then break end
        table.remove(gbPending, 1)
        gbNow = first.due
        first.fn()
        gbCollect()
    end
    gbNow = stop
end

-- Aldric in the guild Noctis, with Tarn Moon (an alt holding linen too).
function gbStart(saved)
    local ns = wow.load(FILES)
    wow.player.realm = "Realm"
    wow.item(2589, "Linen Cloth", {})
    wow.item(4306, "Silk Cloth", {})
    wow.guild = { name = "Noctis", money = 0, tabs = {
        { name = "Cloth", slots = { [1] = { 2589, 20 }, [5] = { 2589, 15 }, [9] = { 4306, 4 } } },
        { name = "Officers", viewable = false, slots = { [1] = { 4306, 99 } } },
        { name = "Mats", slots = { [2] = { 2589, 5 } } },
    } }
    wow.login(saved or { v = 2, chars = {
        ["Tarn Moon"] = alt("Tarn Moon", "DRUID", { realm = "Realm", faction = "Alliance", bags = { [2589] = 7 } }),
    } })
    gbTimers(1) -- the login's own timers (guild check after 5 s included)
    wow.timers, gbNow, gbPending = {}, 0, {}
    return ns
end

-- Opens the guild bank: the tab list comes after half a second.
function gbOpen()
    wow.fire("GUILDBANKFRAME_CLOSED") -- the last visit's over
    gbRun(10)
    wow.guildQueries, wow.guildSent = {}, {}
    wow.fire("GUILDBANKFRAME_OPENED")
    gbRun(0.5)
end

-- Opens the guild bank and lets every tab asked for answer at once (or none, with false).
function gbVisit(answer)
    gbOpen()
    local asked = 0
    while #wow.guildQueries > asked do
        asked = asked + 1
        local t = wow.guildQueries[asked]
        if answer ~= false then wow.answerGuildTab(t) end
        gbRun(answer ~= false and 0.5 or 3) -- read after the burst settles, then the next
    end
end

function gbRecord()
    for _, rec in pairs(AltsForeverDB.guildBanks or {}) do
        if rec.name == "Noctis" then return rec end
    end
end

test("guild bank: every tab the rank can see is read one at a time, the shown one first", function()
    local ns = gbStart()
    wow.guildCurrent = 3
    wow.guild.money = 123456
    gbVisit()
    eq(table.concat(wow.guildQueries, ","), "3,1", "tab 2 can't be viewed")
    local rec = gbRecord()
    assert(rec, "a record for the guild, keyed by its name and world")
    eq(rec.name, "Noctis"); eq(rec.by, "Aldric"); eq(rec.money, 123456)
    eq(rec.members.Aldric, true)
    eq(rec.tabs[1].name, "Cloth"); eq(rec.tabs[1].items[2589], 35); eq(rec.tabs[1].items[4306], 4)
    eq(rec.tabs[2], nil, "never seen: nothing kept"); eq(rec.tabs[3].items[2589], 5)
    eq(ns.GuildBankItems(rec)[2589], 40)
    -- Item tooltips: a line under your characters, not in the Total.
    wow.setBag(0, 16, { [1] = { 2589, 2 } })
    wow.fire("BAG_UPDATE", 0); wow.fire("BAG_UPDATE_DELAYED")
    local lines = wow.hover(GameTooltip, 2589)
    eq(lines[2][1], "Total"); eq(lines[2][2], 9, "your characters only")
    local last = lines[#lines]
    eq(last[1], "|cff40ff40Guild bank: Noctis|r"); eq(last[2], 40)
    -- Only the guild bank has it: its own blank line first.
    lines = wow.hover(GameTooltip, 4306)
    eq(#lines, 2); eq(lines[1][1], " "); eq(lines[2][2], 4)
    -- Gold sent later replaces what was read.
    wow.guild.money = 5
    wow.fire("GUILDBANK_UPDATE_MONEY")
    eq(rec.money, 5)
    -- Closed: further events read nothing.
    wow.fire("GUILDBANKFRAME_CLOSED")
    wow.guild.tabs[1].slots = {}
    wow.fire("GUILDBANKBAGSLOTS_CHANGED")
    gbRun(10)
    eq(rec.tabs[1].items[2589], 35)
end)

test("guild bank: a tab that doesn't answer, or reads empty once, keeps what it held", function()
    gbStart()
    gbVisit()
    local rec = gbRecord()
    eq(rec.tabs[1].items[2589], 35)
    -- Next visit, nothing answers: every tab kept.
    gbVisit(false)
    eq(rec.tabs[1].items[2589], 35); eq(rec.tabs[3].items[2589], 5)
    -- The tab emptied: the first empty reading is asked again, the second kept.
    wow.guild.tabs[1].slots = {}
    gbVisit()
    eq(table.concat(wow.guildQueries, ","), "1,1,3", "the empty tab asked for twice")
    eq(next(rec.tabs[1].items), nil, "empty, once sure")
    eq(rec.tabs[3].items[2589], 5)
    -- Something moved while open (no tab asked for): read again.
    wow.guild.tabs[3].slots = { [1] = { 4306, 1 } }
    wow.fire("GUILDBANKBAGSLOTS_CHANGED")
    gbRun(1)
    eq(rec.tabs[3].items[4306], 1); eq(rec.tabs[3].items[2589], nil)
    -- A tab read this visit that then reads empty is asked again; no answer = kept.
    wow.guildSent[3] = nil
    wow.fire("GUILDBANKBAGSLOTS_CHANGED")
    gbRun(5)
    eq(wow.guildQueries[#wow.guildQueries], 3, "asked again")
    eq(rec.tabs[3].items[4306], 1, "an empty re-read isn't trusted")
    -- Its retry never answered: another tab's change doesn't confirm it empty.
    wow.guild.tabs[1].slots[40] = { 4306, 3 }
    wow.fire("GUILDBANKBAGSLOTS_CHANGED")
    gbRun(5)
    eq(rec.tabs[1].items[4306], 3)
    eq(rec.tabs[3].items[4306], 1, "still kept")
    -- Nor while its retry waits to be sent.
    wow.fire("GUILDBANKBAGSLOTS_CHANGED")
    gbRun(0.21) -- read: tab 3 empty, asked again after a pause
    wow.guild.tabs[1].slots[41] = { 4306, 1 }
    wow.fire("GUILDBANKBAGSLOTS_CHANGED")
    gbRun(0.2) -- tab 1's change read before the question goes
    eq(rec.tabs[1].items[4306], 4)
    eq(rec.tabs[3].items[4306], 1, "kept before its retry is sent")
    gbRun(5)
    eq(rec.tabs[3].items[4306], 1, "and after it goes unanswered")
end)

test("guild bank: two tabs emptied together are both confirmed, and the asking stops", function()
    gbStart()
    gbVisit()
    local rec = gbRecord()
    -- Tabs 1 and 3 both lose everything while the bank is open; every question answers.
    wow.guild.tabs[1].slots, wow.guild.tabs[3].slots = {}, {}
    local before = #wow.guildQueries
    wow.fire("GUILDBANKBAGSLOTS_CHANGED")
    local answered = before
    for _ = 1, 40 do
        gbRun(0.25)
        if #wow.guildQueries > answered then
            answered = #wow.guildQueries
            wow.answerGuildTab(wow.guildQueries[answered])
        end
    end
    eq(next(rec.tabs[1].items), nil, "tab 1 confirmed empty")
    eq(next(rec.tabs[3].items), nil, "tab 3 confirmed empty")
    local asked = { unpack(wow.guildQueries, before + 1) }
    table.sort(asked)
    eq(table.concat(asked, ","), "1,3", "each asked once")
    gbRun(30)
    eq(#wow.guildQueries, before + 2, "then no more questions")
end)

test("guild bank: an answer in a question's last moments is still its answer", function()
    gbStart()
    gbVisit()
    local rec = gbRecord()
    wow.guild.tabs[1].slots[50] = { 4306, 6 }
    gbOpen()
    eq(wow.guildQueries[1], 1)
    gbRun(2.9)
    wow.answerGuildTab(1) -- settles at 3.1 s, after the wait ends at 3.0 s
    gbRun(0.3)
    eq(rec.tabs[1].items[4306], 10, "tab 1's answer read as tab 1's")
    eq(rec.tabs[3].items[2589], 5, "tab 3 not taken as answered")
    gbRun(0.3)
    eq(wow.guildQueries[2], 3, "then tab 3 asked")
    wow.answerGuildTab(3)
    gbRun(0.5)
    eq(rec.tabs[3].items[2589], 5)
end)

test("guild bank: the last stack moved to another tab is counted once, once confirmed", function()
    local ns = gbStart()
    gbVisit()
    local rec = gbRecord()
    eq(ns.GuildBankItems(rec)[2589], 40)
    local asked = #wow.guildQueries
    -- Mats' only stack goes to Cloth.
    wow.guild.tabs[3].slots = {}
    wow.guild.tabs[1].slots[20] = { 2589, 5 }
    wow.fire("GUILDBANKBAGSLOTS_CHANGED")
    gbRun(0.5)
    eq(rec.tabs[1].items[2589], 40, "the destination at once")
    eq(rec.tabs[3].items[2589], 5, "the source kept until confirmed")
    eq(wow.guildQueries[asked + 1], 3, "the emptied tab asked again")
    wow.answerGuildTab(3)
    gbRun(0.5)
    eq(rec.tabs[3].items[2589], nil, "confirmed empty")
    eq(ns.GuildBankItems(rec)[2589], 40, "counted once")
end)

test("guild bank: another tab's changes while one is asked for aren't put down to it", function()
    gbStart()
    gbVisit()
    local rec = gbRecord()
    -- Next visit: tab 3 is asked for and its answer withheld; tab 1 changes twice meanwhile.
    gbOpen()
    eq(wow.guildQueries[1], 1)
    wow.answerGuildTab(1)
    gbRun(0.5)
    eq(wow.guildQueries[2], 3)
    wow.guild.tabs[1].slots[30] = { 4306, 2 }
    wow.fire("GUILDBANKBAGSLOTS_CHANGED")
    gbRun(0.25)
    eq(rec.tabs[1].items[4306], 6, "tab 1's change read")
    wow.guild.tabs[1].slots[31] = { 4306, 1 }
    wow.fire("GUILDBANKBAGSLOTS_CHANGED")
    gbRun(0.25)
    eq(rec.tabs[1].items[4306], 7, "and the next")
    eq(#wow.guildQueries, 2, "tab 3 not asked again: its answer hasn't come")
    gbRun(5)
    eq(rec.tabs[3].items[2589], 5, "never answered: kept")
end)

test("guild bank: an old question's wait doesn't end the retry of the same tab", function()
    gbStart()
    gbVisit()
    local rec = gbRecord()
    wow.guild.tabs[1].slots = {}
    gbOpen()
    -- The empty answer comes late, at 2.4 s; the retry is asked at about 2.9 s.
    gbRun(2.4)
    wow.answerGuildTab(1)
    gbRun(0.5)
    eq(table.concat(wow.guildQueries, ","), "1,1")
    -- The first question's wait ends at 3 s: the retry keeps waiting, and its answer counts.
    gbRun(0.5)
    eq(#wow.guildQueries, 2, "still waiting for the retry")
    wow.answerGuildTab(1)
    gbRun(0.5)
    eq(next(rec.tabs[1].items), nil, "the retry's answer kept")
    eq(wow.guildQueries[3], 3)
end)

test("guild bank: gold of 0 is kept once the bank says so", function()
    gbStart()
    wow.guild.money = 500
    gbVisit()
    eq(gbRecord().money, 500)
    wow.guild.money = 0
    wow.fire("GUILDBANKFRAME_CLOSED")
    gbRun(1)
    wow.fire("GUILDBANKFRAME_OPENED")
    wow.fire("GUILDBANK_UPDATE_MONEY") -- before the tab list
    gbRun(0.5)
    eq(gbRecord().money, 0)
end)

test("guild bank: Never reads nothing and shows nothing; the grid and /af guildbank set it", function()
    local ns = gbStart()
    gbVisit()
    -- Never between a slot event and its reading: nothing read.
    gbOpen()
    wow.answerGuildTab(1)
    local reads = wow.guildReads
    pickMode("guildbank", "never")
    gbRun(5)
    eq(wow.guildReads, reads, "nothing read once Never")
    eq(#wow.guildQueries, 1, "nothing more asked")
    eq(AltsForeverDB.guildBankOff, true)
    local lines = wow.hover(GameTooltip, 4306)
    eq(#lines, 0)
    wow.guild.tabs[1].slots[9] = { 4306, 50 }
    gbVisit()
    eq(#wow.guildQueries, 0, "nothing asked for")
    eq(gbRecord().tabs[1].items[4306], 4, "kept as it was")
    eq(ns.GuildBankOf("Aldric"), nil)
    SlashCmdList.ALTSFOREVER("guildbank")
    eq(AltsForeverDB.guildBankOff, nil)
    assert(wow.printed[#wow.printed]:find("Guild banks on.", 1, true), wow.printed[#wow.printed])
    eq(#wow.hover(GameTooltip, 4306), 2)
    -- On Shift: only while it's held.
    pickMode("guildbank", "shift")
    eq(#wow.hover(GameTooltip, 4306), 0)
    wow.shift = true
    eq(#wow.hover(GameTooltip, 4306), 2)
end)

test("guild bank: members follow the guild each character is in; forgetting", function()
    local ns = gbStart()
    gbVisit()
    eq(ns.GuildBankOf("Aldric"), gbRecord())
    -- Tarn joins Noctis: seen at their login.
    local saved, guild = AltsForeverDB, wow.guild
    wow.load(FILES)
    wow.player.name, wow.player.realm, wow.guild = "Tarn Moon", "Realm", guild
    wow.login(saved)
    gbTimers(1)
    eq(gbRecord().members["Tarn Moon"], true)
    -- Then leaves it.
    wow.guild = nil
    wow.fire("PLAYER_GUILD_UPDATE", "player")
    eq(gbRecord().members["Tarn Moon"], nil)
    eq(gbRecord().members.Aldric, true)
    -- Another guild with no record: nothing made for it.
    wow.guild = { name = "Other", tabs = {} }
    wow.fire("PLAYER_GUILD_UPDATE", "player")
    for _, rec in pairs(AltsForeverDB.guildBanks) do assert(rec.name ~= "Other", "no record for Other") end
    -- Forgetting a character takes them out; forgetting the guild bank by name.
    saved = AltsForeverDB
    ns = wow.load(FILES)
    wow.player.realm = "Realm"
    wow.login(saved)
    SlashCmdList.ALTSFOREVER("guildbank forget")
    assert(wow.printed[#wow.printed]:find("Noctis", 1, true), wow.printed[#wow.printed])
    SlashCmdList.ALTSFOREVER("guildbank forget noctis")
    eq(AltsForeverDB.guildBanks, nil)
    assert(wow.printed[#wow.printed]:find("Forgot Noctis's guild bank.", 1, true), wow.printed[#wow.printed])
end)

test("guild bank: another ruleset's or faction's guild bank isn't in your tooltips", function()
    gbStart({ v = 2, chars = {}, guildBanks = {
        ["Far|pvp|Horde"] = { name = "Far", realm = "PvP", faction = "Horde",
            tabs = { [1] = { at = 1, items = { [4306] = 9 } } } },
    } })
    eq(#wow.hover(GameTooltip, 4306), 0)
end)

test("guild bank: the bags window's Guild bank view, tab by tab with By bag", function()
    local ns = gbStart()
    wow.ns = ns
    wow.guild.money = 777
    ns.ShowBags(nil, "bags")
    local f = AltsForeverBagsFrame
    eq(f.guild:IsShown(), false, "no guild bank recorded yet")
    gbVisit()
    eq(f.guild:IsShown(), true, "shown once read")
    ns.ShowBags(nil, "guild")
    eq(f.guild.highlightLocked, true)
    eq(bagsGrid(), "2589x40 4306x4", "every tab together, one slot per item")
    eq(f.note:IsShown(), true)
    assert(f.note.text:find("in the tabs their rank could see", 1, true), f.note.text)
    eq(f.money.text, "777c")
    assert(f.seen.text:find("Guild bank last visited", 1, true), f.seen.text)
    eq(f.headers[1].text, "Noctis|cff9d9d9d  (2)|r")
    f.split:SetChecked(true)
    f.split.scripts.OnClick(f.split)
    eq(bagsGrid(), "2589x35 4306x4 2589x5")
    eq(f.headers[1].text, "Cloth|cff9d9d9d  (2)|r"); eq(f.headers[2].text, "Mats|cff9d9d9d  (1)|r")
    -- The narrowest window (8 columns): the row still fits, the button saying only "Guild".
    f.grip.scripts.OnMouseDown(f.grip)
    f:SetWidth(12 * 2 + 8 * 39 - 3)
    f.scripts.OnSizeChanged(f, f:GetWidth(), f:GetHeight())
    f.grip.scripts.OnMouseUp(f.grip)
    local w = f.who.width + 4 + f.bags.width + 4 + f.bank.width + 4 + f.mail.width + 4 + f.guild.width + 4 + 24
    if f.split.label.shown then w = w + 6 + textWidth(f.split.label.text) end
    assert(w <= f:GetWidth() - 12 * 2, "fits: " .. w .. " of " .. (f:GetWidth() - 12 * 2))
    eq(f.guild.text, "Guild")
    -- Tarn isn't in the guild: no button, and their bags in its place.
    ns.ShowBags("Tarn Moon", "guild")
    eq(f.guild:IsShown(), false)
    eq(select(2, ns.BagsState()), "bags")
    -- Lit from elsewhere, the arrows step to the guild bank too.
    ns.ShowBags(nil, "bags", 4306)
    ns.BagsStep(1)
    eq(select(2, ns.BagsState()), "guild")
end)

-- Text widths as tests/cases/23_bags.lua measures them (6 per character).
function gbMeasure(f)
    for _, v in ipairs({ "bags", "bank", "mail", "guild" }) do
        local b = f[v]
        local fs = { SetWidth = function(self, w) self.width = w end,
            GetStringWidth = function() return textWidth(b.text or "") end }
        b.GetFontString = function() return fs end
    end
    f.split.label.GetStringWidth = function(self) return textWidth(self.text or "") end
    local name = { SetWidth = function(self, w) self.width = w end }
    f.who.GetFontString = function() return name end
end

-- The whole top row of the bags window, as tests/cases/23_bags.lua measures it.
function gbRowWidth(f)
    local w = f.who.width + 4 + f.bags.width + 4 + f.bank.width + 4 + f.mail.width + 4 + 24
    if f.guild:IsShown() then w = w + f.guild.width + 4 end
    if f.split.label.shown then w = w + 6 + textWidth(f.split.label.text) end
    return w
end

test("guild bank: the bags window's top row fits at 8 columns in Spanish too", function()
    wow.locale = "esES"
    local ok, err = pcall(function()
        local ns = gbStart()
        wow.ns = ns
        gbVisit()
        ns.ShowBags(nil, "guild")
        local f = AltsForeverBagsFrame
        gbMeasure(f)
        f.grip.scripts.OnMouseDown(f.grip)
        f:SetWidth(12 * 2 + 8 * 39 - 3)
        f.scripts.OnSizeChanged(f, f:GetWidth(), f:GetHeight())
        f.grip.scripts.OnMouseUp(f.grip)
        eq(f.guild:IsShown(), true)
        local room = f:GetWidth() - 12 * 2
        assert(gbRowWidth(f) <= room, "fits: " .. gbRowWidth(f) .. " of " .. room)
        assert(f.guild.width >= 24, "the guild button: " .. f.guild.width)
        eq(f.guild.text, "Hermandad")
    end)
    wow.locale = nil
    assert(ok, err)
end)

test("guild bank: the search lists it as a holder and opens its view", function()
    local ns = gbStart()
    wow.ns = ns
    gbVisit()
    ns.ToggleSearch()
    local found = ns.SearchMatches("silk")
    eq(#found, 1)
    eq(found[1].total, 4)
    eq(found[1].holders[1].guild, gbRecord())
    eq(ns.SearchDetail(found[1]), "|cff40ff40Noctis|r 4")
    searchType("silk")
    AltsForeverSearchBox.scripts.OnEnterPressed(AltsForeverSearchBox)
    eq(AltsForeverBagsFrame:IsShown(), true)
    eq(select(2, ns.BagsState()), "guild")
    eq(ns.BagsHighlight(), 4306)
end)

test("guild bank: the search opened on a character outside the guild finds it once all are ticked", function()
    local ns = gbStart()
    wow.ns = ns
    gbVisit()
    ns.ShowBags("Tarn Moon", "bags")
    ns.ToggleSearch()
    eq(#ns.SearchMatches("silk"), 0, "Tarn alone: not in the guild")
    searchTick("All characters")
    local found = ns.SearchMatches("silk")
    eq(#found, 1, "the guild's silk, found without building again")
    eq(found[1].holders[1].guild, gbRecord())
end)

test("guild bank: an open search follows the guild bank turned off, on and forgotten", function()
    local ns = gbStart()
    wow.ns = ns
    gbVisit()
    ns.ToggleSearch()
    searchType("silk")
    local shown = searchRows()
    assert(shown:find("Noctis", 1, true), shown)
    -- What the open window shows, without typing again.
    SlashCmdList.ALTSFOREVER("guildbank")
    eq(AltsForeverDB.guildBankOff, true)
    eq(searchRows(), "", "off: gone from the open search")
    SlashCmdList.ALTSFOREVER("guildbank")
    eq(searchRows(), shown, "on again")
    SlashCmdList.ALTSFOREVER("guildbank forget Noctis")
    eq(searchRows(), "", "forgotten")
end)

test("guild bank: forgetting by a name two worlds share forgets only the one asked for", function()
    gbStart({ v = 2, chars = {}, guildBanks = {
        ["Noctis|pvp|Horde"] = { name = "Noctis", realm = "PvP", faction = "Horde",
            tabs = { [1] = { at = 1, items = { [4306] = 9 } } } },
        ["Noctis|rp|Horde"] = { name = "Noctis", realm = "RP", faction = "Horde",
            tabs = { [1] = { at = 1, items = { [4306] = 3 } } } },
    } })
    gbVisit()
    SlashCmdList.ALTSFOREVER("guildbank forget")
    local listed = table.concat(wow.printed, "\n", #wow.printed - 2)
    assert(listed:find("Noctis (PvP · Horde)", 1, true), listed)
    assert(listed:find("Noctis (Roleplaying · Horde)", 1, true), listed)
    -- Three of that name: the one on this character's world.
    SlashCmdList.ALTSFOREVER("guildbank forget Noctis")
    eq(AltsForeverDB.guildBanks["Noctis|normal|Alliance"], nil, "yours forgotten")
    eq(AltsForeverDB.guildBanks["Noctis|pvp|Horde"] ~= nil, true, "the other worlds' kept")
    eq(AltsForeverDB.guildBanks["Noctis|rp|Horde"] ~= nil, true)
    -- Two left, neither here: refused, both kept.
    SlashCmdList.ALTSFOREVER("guildbank forget Noctis")
    eq(AltsForeverDB.guildBanks["Noctis|pvp|Horde"] ~= nil, true, "refused")
    eq(AltsForeverDB.guildBanks["Noctis|rp|Horde"] ~= nil, true, "refused")
    local said = table.concat(wow.printed, "\n", #wow.printed - 3)
    assert(said:find("Several guild banks are named Noctis", 1, true), said)
end)

test("guild bank: with this character's realm unknown, a shared name forgets nothing", function()
    local ns = gbStart({ v = 2, chars = {}, guildBanks = {
        ["Noctis|pvp|Alliance"] = { name = "Noctis", realm = "PvP", faction = "Alliance",
            tabs = { [1] = { at = 1, items = { [4306] = 9 } } } },
        ["Noctis|rp|Alliance"] = { name = "Noctis", realm = "RP", faction = "Alliance",
            tabs = { [1] = { at = 1, items = { [4306] = 3 } } } },
    } })
    ns.char.realm = nil
    SlashCmdList.ALTSFOREVER("guildbank forget Noctis")
    eq(AltsForeverDB.guildBanks["Noctis|pvp|Alliance"] ~= nil, true, "kept")
    eq(AltsForeverDB.guildBanks["Noctis|rp|Alliance"] ~= nil, true, "kept")
    assert(wow.printed[#wow.printed - 3]:find("Several guild banks", 1, true) or
        table.concat(wow.printed, "\n", #wow.printed - 3):find("Several guild banks", 1, true))
end)

test("guild bank: a guild item whose name is still loading turns up in an open search", function()
    local ns = gbStart()
    wow.ns = ns
    gbVisit()
    wow.item(7002, "Late Silk", {})
    local late = wow.itemNames[7002]
    wow.itemNames[7002] = nil
    ns.ToggleSearch()
    searchType("late")
    eq(searchRows(), "")
    wow.guild.tabs[1].slots[60] = { 7002, 2 }
    wow.fire("GUILDBANKBAGSLOTS_CHANGED")
    gbRun(0.3)
    wow.itemNames[7002] = late
    gbRun(1.1)
    local rows = searchRows()
    assert(rows:find("Late Silk", 1, true), rows)
end)

test("guild bank: a damaged record is repaired at load", function()
    gbStart({ v = 2, chars = {}, guildBanks = {
        ["Noctis|normal|Alliance"] = { name = "Noctis", money = "lots", at = 5, members = { Aldric = true, [3] = true, X = "yes" },
            tabs = { [1] = { name = 4, items = { [2589] = 3, x = 1, [4306] = "two" } }, [2] = "tab", x = {} } },
        ["Broken"] = { tabs = {} },
        [7] = { name = "Seven" },
    } })
    local rec = gbRecord()
    eq(rec.money, nil); eq(rec.at, 5)
    eq(rec.members.Aldric, true); eq(rec.members[3], nil); eq(rec.members.X, nil)
    eq(rec.tabs[1].name, nil); eq(rec.tabs[1].items[2589], 3); eq(rec.tabs[1].items[4306], nil); eq(rec.tabs[1].items.x, nil)
    eq(rec.tabs[2], nil); eq(rec.tabs.x, nil)
    eq(AltsForeverDB.guildBanks.Broken, nil, "no name: dropped")
    eq(AltsForeverDB.guildBanks[7], nil)
end)

-- Codex review (release 1.20.0): two slot events before a tab's retry is asked, and no reply.
test("guild bank: slots that came before a retry was asked never answer it", function()
    gbStart()
    gbVisit()
    local rec = gbRecord()
    eq(rec.tabs[1].items[2589], 35)
    -- Next visit: tab 1 is asked and doesn't answer; an unrelated burst reads it empty.
    gbOpen()
    eq(wow.guildQueries[1], 1)
    wow.fire("GUILDBANKBAGSLOTS_CHANGED")
    gbRun(0.4) -- settled at 0.2: read empty once, asked again after a pause
    wow.fire("GUILDBANKBAGSLOTS_CHANGED") -- settles at 0.6, after the retry would go at 0.5
    gbRun(0.3)
    eq(rec.tabs[1].items[2589], 35, "a burst from before the retry isn't its answer")
    gbRun(10) -- the retry is asked and never answered
    eq(rec.tabs[1].items[2589], 35, "no answer: kept")
    local again = 0
    for _, t in ipairs(wow.guildQueries) do
        if t == 1 then again = again + 1 end
    end
    eq(again >= 2, true, "it was asked again")
end)

test("guild bank: an alt of another world ticked in an open search finds their guild's items", function()
    local ns = gbStart({ v = 2, otherRulesets = true, chars = {
        ["Tarn Moon"] = alt("Tarn Moon", "DRUID", { realm = "Realm", faction = "Alliance" }),
        ["Far Away"] = alt("Far Away", "ROGUE", { realm = "PvP", faction = "Horde" }),
    }, guildBanks = {
        ["Far|pvp|Horde"] = { name = "Far", realm = "PvP", faction = "Horde", members = { ["Far Away"] = true },
            tabs = { [1] = { at = 1, items = { [4306] = 9 } } } },
    } })
    wow.ns = ns
    ns.ToggleSearch()
    eq(#ns.SearchMatches("silk"), 0, "all characters: another world's guild isn't counted")
    searchTick("Far Away")
    local found = ns.SearchMatches("silk")
    eq(#found, 1, "ticked: found without opening the search again")
    eq(found[1].holders[1].guild.name, "Far")
end)

test("guild bank: while the world is still unknown, no record is made or left; read once it's known", function()
    local ns = wow.load(FILES)
    wow.player.faction = "" -- not readable at login (Core.lua asks again)
    wow.item(2589, "Linen Cloth", {})
    wow.guild = { name = "Noctis", money = 0, tabs = {
        { name = "Cloth", slots = { [1] = { 2589, 20 } } },
    } }
    wow.login({ v = 2, chars = { ["Aldric"] = alt("Aldric", "MAGE", { faction = "" }) } })
    eq(ns.char.faction, nil, "not known yet")
    local key = ns.GuildBankKey("Noctis", { realm = ns.char.realm, faction = "Alliance" })
    AltsForeverDB.guildBanks = { [key] = { name = "Noctis", realm = ns.char.realm, faction = "Alliance",
        members = { Aldric = true }, tabs = { [1] = { at = 1, items = { [2589] = 3 } } } } }
    gbTimers(1) -- the guild check after 5 s
    wow.timers, gbNow, gbPending = {}, 0, {}
    wow.fire("PLAYER_GUILD_UPDATE")
    eq(AltsForeverDB.guildBanks[key].members.Aldric, true, "membership kept")
    gbOpen()
    eq(#wow.guildQueries, 0, "nothing read under a part key")
    local n = 0
    for _ in pairs(AltsForeverDB.guildBanks) do n = n + 1 end
    eq(n, 1, "no second record")
    -- The faction comes: the open bank is read into its record.
    wow.player.faction = "Alliance"
    wow.fire("PLAYER_ENTERING_WORLD", false, false)
    eq(ns.char.faction, "Alliance")
    eq(wow.guildQueries[1], 1, "asked now")
    wow.answerGuildTab(1)
    gbRun(1)
    eq(AltsForeverDB.guildBanks[key].tabs[1].items[2589], 20)
    n = 0
    for _ in pairs(AltsForeverDB.guildBanks) do n = n + 1 end
    eq(n, 1)
    wow.player.faction = nil
end)

-- Peer review, 2026-12-22.
test("guild bank: an answer after the wait is still read, and isn't put down to the next tab", function()
    gbStart()
    gbVisit()
    local rec = gbRecord()
    wow.guild.tabs[1].slots[50] = { 4306, 6 }
    wow.guild.tabs[3].slots = { [2] = { 2589, 5 } }
    gbOpen()
    eq(wow.guildQueries[1], 1)
    gbRun(3.1)
    eq(wow.guildQueries[2], 3, "tab 1 given up on, tab 3 asked")
    wow.answerGuildTab(1)
    gbRun(0.3)
    eq(rec.tabs[1].items[4306], 10, "the late answer read")
    eq(#wow.guildQueries, 2, "tab 3 isn't taken as having answered empty")
    wow.answerGuildTab(3)
    gbRun(0.5)
    eq(rec.tabs[3].items[2589], 5)
    -- Never answered, then opened by the player later in the visit.
    wow.guild.tabs[1].slots[51] = { 4306, 1 }
    gbVisit(false)
    gbRun(20)
    eq(rec.tabs[1].items[4306], 10)
    wow.answerGuildTab(1)
    gbRun(0.5)
    eq(rec.tabs[1].items[4306], 11)
end)

test("guild bank: a stack moved a slot on and made smaller at once is noticed", function()
    gbStart()
    wow.guild.tabs[3].slots = { [1] = { 2589, 10 } }
    gbVisit()
    local rec = gbRecord()
    eq(rec.tabs[3].items[2589], 10)
    wow.guild.tabs[3].slots = { [2] = { 2589, 3 } }
    wow.fire("GUILDBANKBAGSLOTS_CHANGED")
    gbRun(0.5)
    eq(rec.tabs[3].items[2589], 3)
end)
