-- World buffs on each character (a player's request, 2026-12-19, with Onyxia live and her
-- head dropping): Rallying Cry, Warchief's Blessing, Might of Stormwind, Zandalar, Songflower, the Dire Maul
-- buffs and Sayge's fortunes, with how long each has left, so the player can see which alt
-- still carries what. Shown in the overview's World buffs column (only once someone has one)
-- and its row tooltip. The Cozy Sleeping Bag's Well-Rested (more experience, for 2 hours) is
-- kept with them, and the cell says how long the first to run out has left (a player's
-- request, 2026-12-30).
--
-- Read from the player's own buffs (C_UnitAuras.GetAuraDataByIndex) out of combat only:
-- Forever's aura calls throw while auras are secret (in combat; research notes). Kept as
-- c.wbuffs = { [Classic spell ID] = clock time it ends }. On Classic a world buff's timer
-- stops while you're logged out; assumed the same on Forever (PAUSED_OFFLINE, not yet
-- checked in game), so an offline character's time left is what it had when they logged out
-- (ends - c.seen), and logging in again moves the end time on, which the next reading takes.

local ADDON, ns = ...
if ns.disabled then return end
local L = ns.L

local pairs, ipairs, type, pcall, next, wipe, floor = pairs, ipairs, type, pcall, next, wipe, math.floor
local time = time
local issecretvalue = issecretvalue or function() return false end

-- Classic's spell IDs, in the order they're shown. Forever may give a buff an ID of its own,
-- so a buff is also known by its name, read from these IDs in the client's language.
local BUFFS = {
    22888, -- Rallying Cry of the Dragonslayer (Onyxia, Nefarian)
    16609, -- Warchief's Blessing (Rend)
    460939, -- Might of Stormwind (Forever's own: the Alliance's answer to Warchief's Blessing)
    24425, -- Spirit of Zandalar
    15366, -- Songflower Serenade
    22817, -- Fengus' Ferocity (Dire Maul)
    22818, -- Mol'dar's Moxie
    22820, -- Slip'kik's Savvy
    23768, 23736, 23766, 23738, 23737, 23735, 23767, 23769, -- Sayge's Dark Fortunes (Darkmoon Faire)
    429959, -- Well-Rested (Cozy Sleeping Bag)
}
-- Known by its ID alone: Forever uses this very one, and Legacy's Well Rested may go by the
-- same name in some language.
local BY_ID = { [429959] = true }
local ORDER = {}
for i, id in ipairs(BUFFS) do ORDER[id] = i end
ns.WORLD_BUFFS = BUFFS

local PAUSED_OFFLINE = true
local SETTLE = 1 -- seconds after a buff change before reading: UNIT_AURA comes in bursts
local RETRIES, RETRY_WAIT = 5, 2 -- goes at buffs the game would not say, and seconds between
local CELL_ICONS = 4
local LONGEST = 1000000 -- seconds (over 11 days): past any world buff, for the sort value

local byName, namesDone = {}, false

-- Each buff's name in the client's language -> its ID; done once every name has loaded.
local function Names()
    if namesDone then return end
    local get = C_Spell and C_Spell.GetSpellName
    if not get then return end
    local all = true
    for _, id in ipairs(BUFFS) do
        if not BY_ID[id] then
            local ok, name = pcall(get, id)
            if ok and not issecretvalue(name) and type(name) == "string" and name ~= "" then
                byName[name] = id
            else
                all = false
            end
        end
    end
    namesDone = all
end

local function Readable()
    if InCombatLockdown and InCombatLockdown() then return false end
    local secret = C_Secrets and C_Secrets.ShouldAurasBeSecret
    if secret then
        local ok, on = pcall(secret)
        if not ok or issecretvalue(on) or on == true then return false end
    end
    return true
end

local found = {} -- reused: the reading's ID -> end time

-- Reads the player's world buffs into `c`; true if anything changed. Nothing changes when
-- the buffs can't be read (in combat, a failed call, or any field secret: then a buff
-- missing from the reading may only be unreadable, so it isn't taken as gone). `exact`
-- (the first reading of a session) takes every end time as read: a buff paused while
-- logged out comes back with a new end time, however little it moved (a short relog).
-- The second value is true when the buffs were read.
function ns.ScanWorldBuffs(c, exact)
    local get = C_UnitAuras and C_UnitAuras.GetAuraDataByIndex
    if not (c and get and GetTime) or not Readable() then return false end
    Names()
    wipe(found)
    local now, game = time(), GetTime()
    for i = 1, 255 do
        local ok, a = pcall(get, "player", i, "HELPFUL")
        if not ok then return false end
        if a == nil then break end
        if type(a) == "table" then
            local id, name, ends = a.spellId, a.name, a.expirationTime
            if issecretvalue(id) or issecretvalue(name) or issecretvalue(ends) then return false end
            local key = (type(id) == "number" and ORDER[id] and id) or (type(name) == "string" and byName[name])
            if key and type(ends) == "number" and ends > 0 then
                local at = floor(now + ns.CooldownLeft(ends - game) + 0.5)
                if at > now and (not found[key] or at > found[key]) then found[key] = at end
            end
        end
    end
    local t = c.wbuffs
    local changed = false
    if type(t) == "table" then
        for id in pairs(t) do
            if not found[id] then changed = true end
        end
    end
    for id, at in pairs(found) do
        local had = type(t) == "table" and t[id]
        -- A steady reading drifts by a second or so: only a real change is recorded.
        if not had or (exact and had ~= at) or had < at - 60 or had > at + 60 then changed = true end
    end
    if not changed then return false, true end
    if next(found) == nil then
        c.wbuffs = nil
    else
        if type(t) ~= "table" then t = {} c.wbuffs = t end
        wipe(t)
        for id, at in pairs(found) do t[id] = at end
    end
    return true, true
end

-- When an offline character's buffs stopped counting down: when they logged out (seen), or
-- their last update if later (a crash records no logout).
local function Stopped(c)
    local at = type(c.seen) == "number" and c.seen or nil
    if type(c.updated) == "number" and (not at or c.updated > at) then at = c.updated end
    return at
end

-- Seconds left on a buff ending at `ends` for character `key`; 0 or less = gone.
local function Left(key, c, ends, now)
    if key == ns.charKey or not PAUSED_OFFLINE then return ends - now end
    local stopped = Stopped(c)
    if not stopped then return ends - now end
    return ends - stopped
end

-- The character's world buffs with time left, in BUFFS order, as { id, seconds left };
-- nil when none. Built only when asked for (a tooltip).
function ns.WorldBuffRows(key, c, now)
    local t = c.wbuffs
    if type(t) ~= "table" then return nil end
    local rows
    for _, id in ipairs(BUFFS) do
        local ends = t[id]
        if type(ends) == "number" then
            local left = Left(key, c, ends, now)
            if left > 0 then
                rows = rows or {}
                rows[#rows + 1] = { id, left }
            end
        end
    end
    return rows
end

-- How many world buffs the character has now, and the seconds left on the first to run out
-- (nil with none), without building rows.
local function Count(key, c, now)
    local t = c.wbuffs
    if type(t) ~= "table" then return 0 end
    local n, first = 0, nil
    for _, id in ipairs(BUFFS) do
        local ends = t[id]
        local left = type(ends) == "number" and Left(key, c, ends, now) or 0
        if left > 0 then
            n = n + 1
            if not first or left < first then first = left end
        end
    end
    return n, first
end

-- Whether any character has a world buff: the overview's column shows itself only then.
function ns.AnyWorldBuffs()
    local now = time()
    for key, c in pairs(ns.db.chars) do
        if Count(key, c, now) > 0 then return true end
    end
    return false
end

function ns.WorldBuffName(id)
    local get = C_Spell and C_Spell.GetSpellName
    local ok, name = false, nil
    if get then ok, name = pcall(get, id) end
    if ok and not issecretvalue(name) and type(name) == "string" and name ~= "" then return name end
    return "#" .. id
end

local function Icon(id)
    local get = C_Spell and C_Spell.GetSpellTexture
    local ok, icon = false, nil
    if get then ok, icon = pcall(get, id) end
    if ok and not issecretvalue(icon) and icon then return icon end
    return "Interface\\Icons\\INV_Misc_QuestionMark"
end

function ns.WorldBuffIcon(id, size)
    return ("|T%s:%d:%d:0:0:64:64:5:59:5:59|t"):format(tostring(Icon(id)), size or 14, size or 14)
end

-- "1h 52m" / "15 min" (minutes rounded up), as the cooldowns' times.
local function Duration(left)
    local h, m = floor(left / 3600), math.ceil(left % 3600 / 60)
    if m == 60 then h, m = h + 1, 0 end
    if h > 0 then return L["%dh %dm"]:format(h, m) end
    return L["%d min"]:format(m)
end
ns.WorldBuffTime = Duration

-- The overview's cell: an icon per buff, up to four (with more, three and "+n"), then how
-- long the first to run out has left; blank with none. The column's 110 units hold four
-- icons of 14, or three and the count, and the time.
function ns.WorldBuffCell(key, c, now)
    local t = c.wbuffs
    if type(t) ~= "table" then return "" end
    local n, first = Count(key, c, now)
    if n == 0 then return "" end
    local shown = n > CELL_ICONS and CELL_ICONS - 1 or n
    local text, i = "", 0
    for _, id in ipairs(BUFFS) do
        local ends = t[id]
        if i < shown and type(ends) == "number" and Left(key, c, ends, now) > 0 then
            i = i + 1
            text = text .. ns.WorldBuffIcon(id)
        end
    end
    if n > shown then text = text .. ("+%d"):format(n - shown) end
    return text .. " " .. Duration(first)
end

-- What the column sorts by (smallest first): the most buffs first; with as many, by the
-- time the cell shows, the longest first; none last.
function ns.WorldBuffSortValue(key, c, now)
    local n, first = Count(key, c, now)
    if n == 0 then return nil end
    return -n - (first < LONGEST and first or LONGEST - 1) / LONGEST
end

-- Seconds until the logged-in character's next buff runs out (an offline one's is paused),
-- at most a minute; nil with none. The open overview's timed refresh, so the time in its
-- cell counts down and the icon goes.
function ns.WorldBuffsChangeIn(now)
    local c = ns.char
    local t = c and c.wbuffs
    if type(t) ~= "table" then return nil end
    local wait
    for id, ends in pairs(t) do
        if ORDER[id] and type(ends) == "number" and ends > now and (not wait or ends - now < wait) then wait = ends - now end
    end
    return wait and (wait < 60 and wait or 60) or nil
end

-- Tooltip lines: { name with icon, time left }, then a note when the time is paused.
function ns.WorldBuffLines(key, c, now)
    local rows = ns.WorldBuffRows(key, c, now)
    if not rows then return nil end
    local lines = {}
    for i, r in ipairs(rows) do
        lines[i] = { ns.WorldBuffIcon(r[1]) .. " " .. ns.WorldBuffName(r[1]), Duration(r[2]) }
    end
    return lines, PAUSED_OFFLINE and key ~= ns.charKey
end

function ns.StartWorldBuffs()
    local char = ns.char
    local waiting, again, pending, first = false, false, false, true
    local tries, retrying = 0, false
    local Read
    -- The game wouldn't say, out of combat (auras can stay secret a moment after a fight):
    -- asked again a few times, then left until the next change.
    local function Retry()
        if retrying or tries >= RETRIES or not (C_UnitAuras and C_Timer and C_Timer.After) then return end
        retrying, tries = true, tries + 1
        C_Timer.After(RETRY_WAIT, function()
            retrying = false
            Read()
        end)
    end
    function Read()
        if InCombatLockdown and InCombatLockdown() then
            pending = true -- read when the fight ends
            return
        end
        pending = false
        local changed, read = ns.ScanWorldBuffs(char, first)
        if read then first, tries = false, 0 else Retry() end
        if changed and ns.RefreshOverview then ns.RefreshOverview() end
    end
    -- Read at once (a player who takes a buff and logs out straight away keeps it: auras
    -- can't be trusted at logout), then once more a second later if more changes came in
    -- that burst, so a burst costs two readings at most.
    local function Settled()
        waiting = false
        if again then
            again = false
            Read()
        end
    end
    local function Soon()
        if waiting then
            again = true
            return
        end
        tries = 0
        Read()
        if C_Timer and C_Timer.After then
            waiting = true
            C_Timer.After(SETTLE, Settled)
        end
    end
    -- Whether a buff change may touch a world buff: then it's read at once, even inside
    -- another change's second, so a player who takes one and logs out straight away keeps
    -- it (Codex review). UNIT_AURA's second value lists what changed; a full update, no
    -- list, a removal or refresh while a world buff is kept, an added world buff, or
    -- anything unreadable = yes. Other changes (Well Fed, a mage's buff) wait as above.
    local function Touches(info)
        if type(info) ~= "table" or issecretvalue(info) then return true end
        local full = info.isFullUpdate
        if issecretvalue(full) or full then return true end
        if char.wbuffs and (next(info.removedAuraInstanceIDs or {}) or next(info.updatedAuraInstanceIDs or {})) then
            return true
        end
        Names()
        for _, a in ipairs(info.addedAuras or {}) do
            if type(a) ~= "table" then return true end
            local id, name = a.spellId, a.name
            if issecretvalue(id) or issecretvalue(name) then return true end
            if (type(id) == "number" and ORDER[id]) or (type(name) == "string" and byName[name]) then return true end
        end
        return false
    end
    -- The player's own buffs only: a frame of its own, as UNIT_AURA fires for every unit.
    local f = CreateFrame("Frame")
    if pcall(f.RegisterUnitEvent, f, "UNIT_AURA", "player") then
        f:SetScript("OnEvent", function(_, _, unit, info)
            if unit ~= nil and unit ~= "player" then return end
            local ok, now = pcall(Touches, info)
            if (not ok or now) and waiting then
                Read() -- inside a burst: read this one now, the trailing reading still comes
            else
                Soon()
            end
        end)
    end
    ns.On("PLAYER_ENTERING_WORLD", Soon)
    ns.On("PLAYER_REGEN_ENABLED", function()
        if pending then Soon() end
    end)
    Soon()
end
