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
-- (QueryGuildBankTab) and each read when GUILDBANKBAGSLOTS_CHANGED says its slots came. A tab
-- that never answers keeps its last reading, and a tab read empty that held items is asked
-- for once more before the empty reading is kept: slots the server hasn't sent yet read empty
-- too. Turned off by setting Guild bank to Never in the tooltip grid: nothing is then read.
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
    if ns.BagsGuildChanged then ns.BagsGuildChanged() end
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
local function CheckGuild()
    if not (ns.char and ns.db.guildBanks) then return end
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
local open, tick = false, 0
local rec            -- the record being read this visit
local queue, loaded, retried = {}, {}, {}
local waiting        -- the tab asked for and not yet answered
local answered       -- the tab whose slots came, read once the burst settles
local settling = false
local scratch = {}
local Next

-- Reads a tab's slots. A reading of nothing, of a tab that held something, is kept only if
-- `sure` (asked for twice): returns false otherwise.
local function Read(t, sure)
    local tab = rec.tabs[t]
    if not tab then return true end
    wipe(scratch)
    local any = false
    for slot = 1, SLOTS do
        local link = GetGuildBankItemLink(t, slot)
        if type(link) == "string" and not issecretvalue(link) then
            local id = Num((C_Item.GetItemInfoInstant(link)))
            if id then
                local _, count = GetGuildBankItemInfo(t, slot)
                scratch[id] = (scratch[id] or 0) + (Num(count) or 1)
                any = true
            end
        end
    end
    if not any and not sure and next(tab.items) then return false end
    wipe(tab.items)
    for id, n in pairs(scratch) do tab.items[id] = n end
    tab.at = time()
    rec.at, rec.by = tab.at, ns.charKey
    return true
end

function Next()
    if not (open and rec) or ns.db.guildBankOff then return end
    local t = tremove(queue, 1)
    if not t then return end
    waiting = t
    QueryGuildBankTab(t)
    local my = tick
    C_Timer.After(ANSWER_WAIT, function()
        if my == tick and waiting == t then
            waiting = nil
            Next()
        end
    end)
end

-- The tabs this character's rank can see, then each asked for in turn.
local function Plan()
    if rec or not open or ns.db.guildBankOff or not ns.char then return end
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
    -- Gold before the bank's money arrives reads 0: only kept once it says more, or with
    -- nothing known (GUILDBANK_UPDATE_MONEY brings the real amount).
    local money = Num(GetGuildBankMoney())
    if money and (money > 0 or rec.money == nil) then rec.money = money end
    Join(key)
    Changed()
    Next()
end

local function Opened()
    if open then return end
    open, tick = true, tick + 1
    rec, waiting, answered, settling = nil, nil, nil, false
    wipe(queue)
    wipe(loaded)
    wipe(retried)
    if ns.db.guildBankOff then return end
    local my = tick
    C_Timer.After(PLAN_WAIT, function()
        if my == tick then Plan() end
    end)
end

local function Closed()
    if not open then return end
    open, tick = false, tick + 1
    rec, waiting, answered = nil, nil, nil
end

-- Slots arrived: the tab asked for (asked again once if it read empty but held items), or,
-- with none asked for, something moved: every tab read this visit is read again (an empty
-- reading of one that held items is left for the next visit's question). The tab asked for
-- is taken as answered by the first event after the question, so its wait running out
-- while the burst settles can't move on to the next tab and read that one instead.
local function SlotsChanged()
    if not (open and rec) or ns.db.guildBankOff then return end
    if waiting then answered, waiting = waiting, nil end
    if settling then return end
    settling = true
    local my = tick
    C_Timer.After(SETTLE, function()
        settling = false
        if my ~= tick or not (open and rec) then return end
        local t = answered
        answered = nil
        if t then
            if Read(t, retried[t]) then
                loaded[t] = true
            else
                retried[t] = true
                table.insert(queue, 1, t)
            end
            Changed()
            C_Timer.After(PACE, function()
                if my == tick then Next() end
            end)
        else
            for tab in pairs(loaded) do Read(tab, false) end
            Changed()
        end
    end)
end

local function MoneyChanged()
    if not (open and rec) or ns.db.guildBankOff then return end
    local money = Num(GetGuildBankMoney())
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
