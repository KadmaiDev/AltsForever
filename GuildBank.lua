-- Alts Forever guild banks (owner's request, 2026-12-19): what your guild's bank held when one
-- of your characters last had it open, tab by tab, shown in item tooltips under your
-- characters (not counted in the Total: it isn't yours), in the bags window's Guild bank view
-- and in the search. One record per guild for the whole account, not per character:
-- db.guildBanks = { ["Guild|ruleset|faction"] = { name, realm, faction, at, by, money,
-- members = { [character] = true }, tabs = { [tab] = { name, at, items = { [itemID] = n } } } } }
-- (owner approved the stored data). `members` is which of your characters were last seen in
-- that guild, so the bags window knows whose guild bank to show.
--
-- Guild banks exist on Forever: the owner's DataStore save read one on 2026-11-23. The game's
-- window asks the server only for the tab it shows, so the others are asked for one at a time
-- (QueryGuildBankTab) and each read when GUILDBANKBAGSLOTS_CHANGED says slots came (see
-- "Reading the bank" below for how an event is put down to a tab). Turned off by setting Guild bank to Never in the tooltip grid: nothing is then read.
-- Not yet seen in game: whether Forever's server answers the queries for other tabs.
local _, ns = ...
if ns.disabled then return end -- another copy of Alts Forever is running (Core.lua)
local L = ns.L

local pairs, ipairs, next, time, sort, wipe, tremove = pairs, ipairs, next, time, table.sort, wipe, table.remove
local issecretvalue = issecretvalue or function() return false end

local SLOTS = 98        -- a guild bank tab's slots (Blizzard_GuildBankUI's MAX_GUILDBANK_SLOTS_PER_TAB)
local ANSWER_WAIT = 3   -- seconds to wait for a tab asked for; no answer = kept as it was
local SETTLE = 0.2      -- a tab's slots come in a burst of events: read once after it
local PACE = 0.3        -- between one tab's reading and asking for the next
local PLAN_WAIT = 0.5   -- after the bank opens, for the tab list to arrive
local GUILD_COLOR = "|cff40ff40"

local function Num(x) return type(x) == "number" and not issecretvalue(x) and x or nil end
local function Str(x) return type(x) == "string" and not issecretvalue(x) and x ~= "" and x or nil end

function ns.GuildBankOn() return not ns.db.guildBankOff end
function ns.SetGuildBank(on)
    ns.db.guildBankOff = not on or nil
    if not on and ns.GuildBankStop then ns.GuildBankStop() end -- a visit's reading stops now
    if ns.BagsGuildChanged then ns.BagsGuildChanged() end
    if ns.SearchGuildChanged then ns.SearchGuildChanged() end
end

---------------------------------------------------------------------------
-- The records (no UI, so tests can check it)
---------------------------------------------------------------------------
-- A guild's key: its name and its world (ruleset and faction), as guild names are only
-- unique within one.
function ns.GuildBankKey(name, c)
    local realm = c and c.realm
    return name .. "|" .. (realm and ns.RulesetOf(realm) or "") .. "|" .. (c and c.faction or "")
end

-- Every record's key in name order, rebuilt only when one is added or forgotten.
local order, orderVer, recVersion = {}, -1, 0
local function Records()
    if orderVer ~= recVersion or #order == 0 then
        wipe(order)
        for key in pairs(ns.db.guildBanks or {}) do order[#order + 1] = key end
        sort(order)
        orderVer = recVersion
    end
    return order
end
ns.GuildBankKeys = Records

-- Everything in a guild bank, every tab together (item ID -> count). Made again only after
-- a reading changed something; not saved.
local dataVersion = 0
local merged = setmetatable({}, { __mode = "k" })
function ns.GuildBankItems(rec)
    local m = merged[rec]
    if m and m.ver == dataVersion then return m.t end
    if not m then
        m = { t = {} }
        merged[rec] = m
    end
    wipe(m.t)
    for _, tab in pairs(rec.tabs or {}) do
        for id, n in pairs(tab.items) do m.t[id] = (m.t[id] or 0) + n end
    end
    m.ver = dataVersion
    return m.t
end

-- The guild bank a character was last seen in the guild of, and its key; nil if none of
-- theirs is recorded (or guild banks are Never).
function ns.GuildBankOf(key)
    if ns.db.guildBankOff or not ns.db.guildBanks then return nil end
    for _, k in ipairs(Records()) do
        local rec = ns.db.guildBanks[k]
        if rec.members and rec.members[key] then return rec, k end
    end
end

-- Guild banks the character you're on can reach (its ruleset and faction), in name order,
-- into `out` (reused); empty while guild banks are Never.
function ns.GuildBanksHere(out)
    wipe(out)
    if ns.db.guildBankOff or not ns.db.guildBanks then return out end
    for _, k in ipairs(Records()) do
        local rec = ns.db.guildBanks[k]
        if not ns.Elsewhere(rec) then out[#out + 1] = rec end
    end
    return out
end

-- What a guild bank's tab is called: its name in the game, else "Tab n".
function ns.GuildTabName(rec, tab)
    local t = rec.tabs and rec.tabs[tab]
    return t and t.name or L["Tab %d"]:format(tab)
end

local function Changed()
    dataVersion = dataVersion + 1
    if ns.BagsGuildChanged then ns.BagsGuildChanged() end
    if ns.SearchGuildChanged then ns.SearchGuildChanged() end
end

-- This character is in the guild `key` (nil: in none recorded): a member of that record
-- only.
local function Join(key)
    local me = ns.charKey
    local changed = false
    for k, rec in pairs(ns.db.guildBanks or {}) do
        if k == key then
            rec.members = rec.members or {}
            if not rec.members[me] then rec.members[me], changed = true, true end
        elseif rec.members and rec.members[me] then
            rec.members[me], changed = nil, true
            if next(rec.members) == nil then rec.members = nil end
        end
    end
    if changed then Changed() end
end

-- Which guild this character is in, at login and when it changes. A guild with no record
-- (its bank never opened) is left unrecorded; one the game hasn't named yet waits.
-- The character's world: both its realm (ruleset) and faction, or nil while one is still
-- unknown (Core.lua asks again after login): a guild's key needs both, or a second record
-- and a wrong membership would be made under a part key (Codex review).
local function WorldReady()
    local c = ns.char
    return c and Str(c.realm) and Str(c.faction) and true or false
end

local function CheckGuild()
    if not (ns.char and ns.db.guildBanks) or not WorldReady() then return end
    local name = Str((GetGuildInfo("player")))
    if name then
        local key = ns.GuildBankKey(name, ns.char)
        Join(ns.db.guildBanks[key] and key or nil)
    elseif IsInGuild and IsInGuild() == false then
        Join(nil)
    end
end

-- Forgets a guild bank; returns its name.
function ns.ForgetGuildBank(key)
    local rec = ns.db.guildBanks and ns.db.guildBanks[key]
    if not rec then return nil end
    ns.db.guildBanks[key] = nil
    if next(ns.db.guildBanks) == nil then ns.db.guildBanks = nil end
    recVersion = recVersion + 1
    Changed()
    return rec.name
end

-- A character forgotten (Options.lua) leaves every guild.
function ns.GuildBanksForget(charKey)
    for _, rec in pairs(ns.db.guildBanks or {}) do
        if rec.members then
            rec.members[charKey] = nil
            if next(rec.members) == nil then rec.members = nil end
        end
    end
    Changed()
end

---------------------------------------------------------------------------
-- Reading the bank while it's open
---------------------------------------------------------------------------
-- GUILDBANKBAGSLOTS_CHANGED doesn't say which tab its slots belong to, and another member
-- can move items while we wait for a tab, so an event is put down to the tab asked for only
-- when it can't be explained otherwise: a tab that reads as holding something is taken as
-- answered; a reading of nothing, of a tab that held something, only when no tab read
-- earlier this visit changed in the same burst, and kept only the second time (slots the
-- server hasn't sent yet read empty too). A tab read this visit that then reads empty (its
-- last stack moved to another tab) is asked for again, with its old contents kept until the
-- answer confirms it. A tab that never answers keeps its last reading.
local open, tick = false, 0  -- tick: one per visit, so a visit's timers stop when it ends
local query = 0              -- one per question, so an old question's wait can't end a newer one
local rec                    -- the record being read this visit
local queue, loaded, retried, sigs, seen = {}, {}, {}, {}, {}
-- sigs[t] = the signature of what's kept for the tab; seen[t] = of its last reading, kept or
-- not, so a tab already seen emptied (waiting to be confirmed) explains no later burst
local waiting                -- the tab asked for and not yet answered
local settling, pacing = false, false
local late = {}              -- tabs whose question went unanswered: a reading of something still counts
local expired                -- the question whose wait ran out while a burst was settling
local moneySeen = false      -- the bank's gold came this visit (a 0 then is real)
local scratch = {}
local Next

-- Reads a tab's slots into scratch: whether anything is there, and a number that changes
-- when anything in its slots does (moves within the tab included).
local function Look(t)
    wipe(scratch)
    local any, sig = false, 0
    for slot = 1, SLOTS do
        local link = GetGuildBankItemLink(t, slot)
        if type(link) == "string" and not issecretvalue(link) then
            local id = Num((C_Item.GetItemInfoInstant(link)))
            if id then
                local _, count = GetGuildBankItemInfo(t, slot)
                count = Num(count) or 1
                scratch[id] = (scratch[id] or 0) + count
                any = true
                -- Each in turn, with a multiplier bigger than any of them, so one can't make
                -- up for another (a stack moved a slot along and smaller read the same).
                sig = (sig * 1000003 + slot) % 2147483647
                sig = (sig * 1000003 + id) % 2147483647
                sig = (sig * 1000003 + count) % 2147483647
            end
        end
    end
    return any, sig
end

-- Whether what Look just read is what's kept, item by item.
local function Same(items)
    for id, n in pairs(scratch) do
        if items[id] ~= n then return false end
    end
    for id in pairs(items) do
        if scratch[id] == nil then return false end
    end
    return true
end

-- Keeps what Look just read as the tab's contents.
local function Store(t, sig)
    local tab = rec.tabs[t]
    wipe(tab.items)
    for id, n in pairs(scratch) do tab.items[id] = n end
    tab.at = time()
    rec.at, rec.by = tab.at, ns.charKey
    loaded[t], sigs[t], seen[t], late[t] = true, sig, sig, nil
end

local function AskAgain(t)
    for _, q in ipairs(queue) do
        if q == t then return end
    end
    table.insert(queue, 1, t)
end

-- Nothing is being asked: the next question after a short pause.
local function Pace()
    if waiting or pacing or not queue[1] then return end
    pacing = true
    local my = tick
    C_Timer.After(PACE, function()
        pacing = false
        if my == tick then Next() end
    end)
end

function Next()
    if waiting or not (open and rec) or ns.db.guildBankOff then return end
    -- Never while a burst settles: it began before this question, so it can't be its
    -- answer, yet Settled would take it as one (Codex review). Settled paces it after.
    if settling then return end
    local t = tremove(queue, 1)
    if not t then return end
    if not rec.tabs[t] then return Next() end
    waiting = t
    query = query + 1
    local my = query
    QueryGuildBankTab(t)
    C_Timer.After(ANSWER_WAIT, function()
        if my ~= query or waiting ~= t then return end
        -- Slots came just before: they may be its answer, so Settled decides first.
        if settling then
            expired = my
            return
        end
        waiting, retried[t] = nil, nil
        if not loaded[t] then late[t] = true end
        Next()
    end)
end

-- The tabs this character's rank can see, then each asked for in turn.
local function Plan()
    if rec or not open or ns.db.guildBankOff or not WorldReady() then return end
    local name = Str((GetGuildInfo("player")))
    local n = Num(GetNumGuildBankTabs())
    -- No tabs yet: the list hasn't come (GUILDBANK_UPDATE_TABS tries again), or the guild
    -- has none bought (nothing to keep).
    if not name or not n or n < 1 then return end
    local key = ns.GuildBankKey(name, ns.char)
    local banks = ns.db.guildBanks or {}
    ns.db.guildBanks = banks
    rec = banks[key]
    if not rec then
        rec = { tabs = {} }
        banks[key] = rec
        recVersion = recVersion + 1
    end
    rec.name, rec.realm, rec.faction = name, ns.char.realm, ns.char.faction
    rec.tabs = rec.tabs or {}
    for i in pairs(rec.tabs) do
        if i > n then rec.tabs[i] = nil end
    end
    -- The tab the game's window shows first: its answer may already be on its way.
    local current = Num(GetCurrentGuildBankTab and GetCurrentGuildBankTab())
    for i = 1, n do
        local tabName, _, viewable = GetGuildBankTabInfo(i)
        if viewable == true then
            local tab = rec.tabs[i]
            if not tab then
                tab = { items = {} }
                rec.tabs[i] = tab
            end
            tab.name = Str(tabName)
            if i == current then table.insert(queue, 1, i) else queue[#queue + 1] = i end
        end
    end
    -- Gold before the bank's money arrives reads 0: kept only once it says more, with
    -- nothing known, or once GUILDBANK_UPDATE_MONEY has come this visit.
    local money = Num(GetGuildBankMoney())
    if money and (money > 0 or rec.money == nil or moneySeen) then rec.money = money end
    Join(key)
    Changed()
    Next()
end

-- Everything this visit stops: its timers do nothing, nothing more is asked or read.
local function Stop()
    tick = tick + 1
    rec, waiting, settling, pacing, moneySeen, expired = nil, nil, false, false, false, nil
    wipe(queue)
    wipe(loaded)
    wipe(retried)
    wipe(sigs)
    wipe(seen)
    wipe(late)
end
ns.GuildBankStop = Stop

local function Opened()
    if open then return end
    open = true
    Stop()
    if ns.db.guildBankOff then return end
    local my = tick
    C_Timer.After(PLAN_WAIT, function()
        if my == tick then Plan() end
    end)
end

local function Closed()
    if not open then return end
    open = false
    Stop()
end

-- A burst of slots has settled: see what changed (above).
local function Settled()
    local t, explained, changed = waiting, false, false
    for tab in pairs(loaded) do
        if tab ~= t and rec.tabs[tab] then
            local any, sig = Look(tab)
            -- Only a change since its last reading explains this burst: one seen emptied
            -- before and still waiting to be confirmed doesn't (two emptied tabs would
            -- otherwise keep each other from ever being confirmed; peer review 2026-12-19).
            local now = sig ~= seen[tab]
            seen[tab] = sig
            if now then explained = true end
            if sig ~= sigs[tab] or not Same(rec.tabs[tab].items) then
                -- Emptied: confirmed only by its own question's answer (below).
                if any or not next(rec.tabs[tab].items) then
                    Store(tab, sig)
                    retried[tab], changed = nil, true
                elseif now then
                    retried[tab] = true
                    AskAgain(tab)
                end
            end
        end
    end
    -- A tab given up on whose slots came after all (a slow answer, or the player opened it).
    for tab in pairs(late) do
        if tab ~= t and rec.tabs[tab] then
            local any, sig = Look(tab)
            if any then
                Store(tab, sig)
                explained, changed = true, true
            end
        end
    end
    if t and rec.tabs[t] then
        local any, sig = Look(t)
        seen[t] = sig
        if any or not next(rec.tabs[t].items) then
            Store(t, sig)
            waiting, retried[t], changed = nil, nil, true
        elseif not explained then
            if retried[t] then
                Store(t, sig)
                waiting, retried[t], changed = nil, nil, true
            else
                retried[t], waiting = true, nil
                AskAgain(t)
            end
        end
        -- else: the burst was another tab's; still waiting for this one
    end
    -- Its wait ran out during the burst, which wasn't its answer: given up, as kept.
    if waiting and expired == query then
        retried[waiting] = nil
        if not loaded[waiting] then late[waiting] = true end
        waiting = nil
    end
    expired = nil
    if changed then Changed() end
    Pace()
end

local function SlotsChanged()
    if not (open and rec) or ns.db.guildBankOff or settling then return end
    settling = true
    local my = tick
    C_Timer.After(SETTLE, function()
        if my ~= tick then return end
        settling = false
        if open and rec and not ns.db.guildBankOff then Settled() end
    end)
end

local function MoneyChanged()
    if not open or ns.db.guildBankOff then return end
    moneySeen = true
    local money = rec and Num(GetGuildBankMoney())
    if money then
        rec.money = money
        Changed()
    end
end

---------------------------------------------------------------------------
-- Item tooltips: a line per guild bank holding it, under your characters
---------------------------------------------------------------------------
local labels = setmetatable({}, { __mode = "k" })
local here = {}

-- `after` = the item count lines came just before (their blank line is ours too).
function ns.AddGuildBankLines(tt, id, after)
    ns.GuildBanksHere(here)
    local first = true
    for _, r in ipairs(here) do
        local n = ns.GuildBankItems(r)[id]
        if n and n > 0 then
            if first and not after then tt:AddLine(" ") end
            first = false
            local label = labels[r]
            if not label or label.name ~= r.name then
                label = { name = r.name, text = GUILD_COLOR .. L["Guild bank: %s"]:format(r.name) .. "|r" }
                labels[r] = label
            end
            tt:AddDoubleLine(label.text, n, 1, 1, 1, 1, 1, 1)
        end
    end
end

-- The guild's name in its colour, for lists (the search).
function ns.GuildBankLabel(r) return GUILD_COLOR .. r.name .. "|r" end

-- Core.lua's WorldKnown: the realm or faction came after login, so the guild check and an
-- open bank's reading, held back until then, go ahead.
function ns.GuildWorldKnown()
    CheckGuild()
    if open and not rec then Plan() end
end

function ns.StartGuildBank()
    ns.On("GUILDBANKFRAME_OPENED", Opened)
    ns.On("GUILDBANKFRAME_CLOSED", Closed)
    local Banker = Enum.PlayerInteractionType and Enum.PlayerInteractionType.GuildBanker
    if Banker then
        ns.On("PLAYER_INTERACTION_MANAGER_FRAME_SHOW", function(kind)
            if kind == Banker then Opened() end
        end)
        ns.On("PLAYER_INTERACTION_MANAGER_FRAME_HIDE", function(kind)
            if kind == Banker then Closed() end
        end)
    end
    ns.On("GUILDBANK_UPDATE_TABS", function() if open and not rec then Plan() end end)
    ns.On("GUILDBANKBAGSLOTS_CHANGED", SlotsChanged)
    ns.On("GUILDBANK_UPDATE_MONEY", MoneyChanged)
    ns.On("PLAYER_GUILD_UPDATE", CheckGuild)
    C_Timer.After(5, CheckGuild)
end
