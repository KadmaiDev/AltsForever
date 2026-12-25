-- Alts Forever character: level, XP, rested XP, location, item level and time played,
-- plus an estimate of the rested XP a character has gained since logging out.
local _, ns = ...
if ns.disabled then return end -- another copy of Alts Forever is running (Core.lua)

local floor, min, time, type = math.floor, math.min, time, type
local issecretvalue = issecretvalue or function() return false end
local UnitLevel, UnitXP, UnitXPMax = UnitLevel, UnitXP, UnitXPMax
local GetXPExhaustion, IsResting = GetXPExhaustion, IsResting
local GetZoneText, GetBindLocation, GetAverageItemLevel = GetZoneText, GetBindLocation, GetAverageItemLevel
local GetTime = GetTime
local HEARTHSTONE = 6948

-- Rested XP builds at 5% of a level per 8 hours logged out in an inn or city, a
-- quarter of that anywhere else, up to 150% of a level. The inn rate was measured on
-- Forever (about 4.9%); the rate elsewhere is the classic rule, not yet measured.
-- Legacy's Well Rested (5 ranks, taken per character) makes it build 4% faster and raises the
-- cap 4% per rank (its description; whether the cap is 150% x 1.04 per rank or 150% plus
-- 4 points is not yet checked in game: this takes the first).
local RESTED_CAP = 1.5
local RESTED_PER_SECOND = 0.05 / (8 * 3600)
local AWAY_RATE = 0.25
local WELL_RESTED_STEP = 0.04

local function Plain(v)
    if not issecretvalue(v) and v ~= nil then return v end
end

function ns.MaxLevel()
    return GetMaxPlayerLevel and GetMaxPlayerLevel() or 60
end

-- While logging out the game already reports XP, max XP and item level as 0 and
-- the character as not resting, so a reading with max XP 0 is ignored rather than
-- stored (it would wipe the real values).
function ns.ScanCharacter(c)
    local level, xp, xpMax = Plain(UnitLevel("player")), Plain(UnitXP("player")), Plain(UnitXPMax("player"))
    if level and level > 0 then c.level = level end
    if xp and xpMax and xpMax > 0 then
        c.xp, c.xpMax = xp, xpMax
        c.rested = Plain(GetXPExhaustion()) or 0
        c.resting = IsResting() and true or nil
    end
    local zone = GetZoneText()
    if not issecretvalue(zone) and zone and zone ~= "" then c.zone = zone end
    local hearth = GetBindLocation()
    if not issecretvalue(hearth) and hearth and hearth ~= "" then c.hearth = hearth end
    local _, equipped = GetAverageItemLevel()
    -- To two decimals, as the game's and EllesmereUI's sheets show it (whole numbers before
    -- 2026-12-02; those read as they are until the character's next scan).
    if Plain(equipped) and equipped > 0 then c.ilvl = floor(equipped * 100 + 0.5) / 100 end
    ns.ScanHearth(c)
    c.updated = time()
end

-- The guild they're in, for the overview's Guild column (owner's request, 2026-12-25):
-- c.guild = its name, "" in none, nil when not read since. For the first seconds after login
-- the game may not know the guild yet, so being in none is only believed once `guildReady`;
-- a name always is. Returns false when in a guild the game hasn't named yet (just joined).
local GUILD_WAIT = 5
local guildReady = false

function ns.ScanGuild(c)
    local guild
    if IsInGuild and Plain(IsInGuild()) == false then
        guild = guildReady and "" or nil
    else
        guild = GetGuildInfo and Plain((GetGuildInfo("player")))
        if type(guild) ~= "string" or guild == "" then return false end
    end
    if not guild or guild == c.guild then return end
    c.guild = guild
    if ns.RefreshOverview then ns.RefreshOverview() end
end

-- The hearthstone's cooldown (a player's request, 2026-11-20: where it's set showed, not
-- when it can be used). c.hearthReady = the clock time it's ready again, 0 when it was ready
-- at the last reading, nil never read. The game counts cooldowns in GetTime() seconds, so
-- the end is turned into a clock time to keep. A cooldown of 2 seconds or less is the global
-- cooldown after another spell, not the hearthstone's.
function ns.ScanHearth(c)
    local get = C_Container and C_Container.GetItemCooldown
    if not (get and GetTime) then return end
    local start, duration = get(HEARTHSTONE)
    if issecretvalue(start) or issecretvalue(duration) or type(start) ~= "number" or type(duration) ~= "number" then return end
    local now = time()
    if start > 0 and duration > 2 then
        local ready = floor(now + ns.CooldownLeft(start + duration - GetTime()) + 0.5)
        c.hearthReady = ready > now and ready or 0
    else
        c.hearthReady = 0
    end
end

-- "Stormwind · ready in 23 min", "Stormwind · ready", or just the place when the cooldown
-- was never read; nil without a place.
function ns.HearthText(c, now)
    if not c.hearth then return nil end
    local ready = c.hearthReady
    if not ready then return c.hearth end
    if ready > now then
        return c.hearth .. " · " .. ns.L["ready in %s"]:format(ns.L["%d min"]:format(math.ceil((ready - now) / 60)))
    end
    return c.hearth .. " · " .. ns.L["ready"]
end

-- Returns rested XP now, the cap, and seconds until full, or nil at max level.
-- For characters that are logged out it adds what they've gained since.
-- A character the player is done levelling, short of the maximum (bank alts, a profession alt
-- parked at 35; a player's request, 2026-12-23): their rested XP is left out as at the
-- maximum level, which also sorts them last, and so is their row on the XP bar.
-- c.doneLevelling = true|nil; c.doneLevellingAt = when the player last chose, so a sync keeps
-- the later choice (Sync.lua), as c.notLevellingAt does for a profession.
function ns.DoneLevelling(c) return c.doneLevelling == true end

function ns.SetDoneLevelling(key, on)
    local c = ns.db.chars[key]
    if not c or ns.DoneLevelling(c) == (on and true or false) then return end
    c.doneLevelling = on and true or nil
    c.doneLevellingAt = time()
    if ns.RefreshOverview then ns.RefreshOverview() end
end

function ns.RestedNow(c, now)
    local xpMax = c.xpMax
    if not xpMax or xpMax == 0 or not c.rested then return nil end
    if c.level and c.level >= ns.MaxLevel() or ns.DoneLevelling(c) then return nil end
    local bonus = 1 + WELL_RESTED_STEP * ns.WellRestedRank(c)
    local cap = xpMax * RESTED_CAP * bonus
    local rate = xpMax * RESTED_PER_SECOND * bonus * (c.resting and 1 or AWAY_RATE)
    local elapsed = (c ~= ns.char and c.updated) and (now - c.updated) or 0
    local rested = min(cap, c.rested + elapsed * rate)
    return rested, cap, rested < cap and (cap - rested) / rate or 0
end

---------------------------------------------------------------------------
-- Played time: c.played is total seconds as of c.playedAt.
---------------------------------------------------------------------------
function ns.PlayedNow(c, now)
    if not c.played then return nil end
    if c == ns.char and c.playedAt then return c.played + (now - c.playedAt) end
    return c.played
end

function ns.RecordPlayed(c, total, now)
    if issecretvalue(total) or type(total) ~= "number" then return end
    c.played, c.playedAt = total, now
end

-- The game answers RequestTimePlayed with TIME_PLAYED_MSG, and every chat window
-- listening for that event prints "Total time played". To keep our login request out
-- of chat, those windows stop listening until the answer has arrived. (Wrapping the
-- global ChatFrame_DisplayTimePlayed didn't hide it on build 70009.) A /played typed
-- by the player still prints, and is recorded too.
local muted = {}

local function MuteChat()
    for i = 1, NUM_CHAT_WINDOWS or 10 do
        local frame = _G["ChatFrame" .. i]
        if frame and frame:IsEventRegistered("TIME_PLAYED_MSG") then
            frame:UnregisterEvent("TIME_PLAYED_MSG")
            muted[#muted + 1] = frame
        end
    end
end

local function UnmuteChat()
    for i = #muted, 1, -1 do
        muted[i]:RegisterEvent("TIME_PLAYED_MSG")
        muted[i] = nil
    end
end

local function StartPlayed(char)
    -- What's saved is the total as of the last logout: this session counts from now, not from
    -- then (the time logged out isn't played), until the game's own answer comes.
    if char.played then char.playedAt = time() end
    ns.On("TIME_PLAYED_MSG", function(total)
        ns.RecordPlayed(char, total, time())
        -- Listen again a moment later, once every window has had its turn at the event.
        if #muted > 0 then C_Timer.After(1, UnmuteChat) end
    end)
    ns.On("PLAYER_LOGOUT", function()
        local total = ns.PlayedNow(char, time())
        if total then char.played, char.playedAt = total, time() end
    end)
    if not (RequestTimePlayed and C_Timer) then return end
    C_Timer.After(3, function()
        MuteChat()
        RequestTimePlayed()
        C_Timer.After(10, UnmuteChat) -- in case no answer comes
    end)
end

---------------------------------------------------------------------------
-- Session stats: shown only with "Show session stats" on (off by default: some players
-- don't want a pace to keep up with). Nothing here is saved.
---------------------------------------------------------------------------
function ns.StatsOn() return ns.db.statsOn == true end

function ns.SetStats(on)
    ns.db.statsOn = on or nil
end

-- XP gained since login, counting level-ups, from each reading of level, XP and max XP.
local sessionStart, sessionXP = 0, 0
local lastLevel, lastXP, lastMax

local function TrackXP(c)
    local level, xp, xpMax = c.level, c.xp, c.xpMax
    if not (level and xp and xpMax) then return end
    if lastLevel then
        if level == lastLevel and xp > lastXP then
            sessionXP = sessionXP + xp - lastXP
        elseif level > lastLevel then
            sessionXP = sessionXP + (lastMax - lastXP) + xp
        end
    end
    lastLevel, lastXP, lastMax = level, xp, xpMax
end

-- Seconds this session, XP gained, and seconds to level at this session's pace (nil
-- until there's a pace: some XP gained and a minute played, and not at max level).
function ns.SessionXP(now)
    local c = ns.char
    local seconds = now - sessionStart
    local toLevel
    if sessionXP > 0 and seconds >= 60 and c.level and c.level < ns.MaxLevel() and c.xp and c.xpMax then
        toLevel = (c.xpMax - c.xp) * seconds / sessionXP
    end
    return seconds, sessionXP, toLevel
end

-- /reload keeps the session: a reload fires PLAYER_LOGOUT like a real logout, so the
-- session's numbers are saved then, and PLAYER_ENTERING_WORLD says whether the UI came
-- back from a reload (keep them) or a fresh login (start again). One small write at
-- logout, one check when entering the world; nothing while playing.
local function SaveSession()
    ns.db.session = { key = ns.charKey, at = time(), start = sessionStart, xp = sessionXP,
        gold = ns.SessionGold and ns.SessionGold() }
end

-- "Open the overview when you start playing" (db.openAtLogin, off by default; a player's
-- request 2026-12-07, who asked for the first login of a play session only): a login that
-- isn't a reload, with no logout recorded in the last PLAY_GAP seconds by any character of
-- this saved file (so not a quick switch to another character). No logout recorded at all
-- (first run, or the game crashed) counts as a new session.
local PLAY_GAP = 15 * 60
function ns.OpenAtLoginOn() return ns.db.openAtLogin == true end
function ns.SetOpenAtLogin(on) ns.db.openAtLogin = on and true or nil end

local function PlayStarted()
    if not (ns.OpenAtLoginOn() and C_Timer and C_Timer.After) then return end
    -- A moment after the loading screen, and never into a fight.
    C_Timer.After(2, function()
        if ns.OpenAtLoginOn() and not InCombatLockdown() then ns.ToggleOverview(true) end
    end)
end

local checkedSession = false
local function RestoreSession(_, isReloadingUi)
    if checkedSession then return end
    checkedSession = true
    local s = ns.db.session
    ns.db.session = nil
    local since = s and type(s.at) == "number" and time() - s.at or nil
    -- The event's second value says it's a reload; if a client doesn't send it, a
    -- logout under a minute ago counts as one.
    local reload = isReloadingUi == true or (isReloadingUi == nil and since ~= nil and since < 60)
    if not reload and (since == nil or since >= PLAY_GAP) then PlayStarted() end
    if not (s and s.key == ns.charKey and s.start) then return end
    if not reload then return end
    sessionStart, sessionXP = s.start, s.xp or 0
    if s.gold and ns.SetSessionGold then ns.SetSessionGold(s.gold) end
end

function ns.StartCharacter()
    local char = ns.char
    sessionStart = time()
    ns.On("PLAYER_LOGOUT", SaveSession)
    ns.On("PLAYER_ENTERING_WORLD", RestoreSession)
    local function Scan()
        ns.ScanCharacter(char)
        TrackXP(char)
    end
    for _, event in ipairs({
        "PLAYER_XP_UPDATE", "UPDATE_EXHAUSTION", "PLAYER_LEVEL_UP", "PLAYER_UPDATE_RESTING",
        "ZONE_CHANGED_NEW_AREA", "HEARTHSTONE_BOUND", "PLAYER_AVG_ITEM_LEVEL_UPDATE",
        "PLAYER_ENTERING_WORLD",
    }) do
        ns.On(event, Scan)
    end
    ns.On("BAG_UPDATE_COOLDOWN", function() ns.ScanHearth(char) end)
    local function ReadGuild()
        if ns.ScanGuild(char) == false then
            C_Timer.After(2, function() ns.ScanGuild(char) end) -- once more, named by then
        end
    end
    ns.On("PLAYER_GUILD_UPDATE", ReadGuild)
    C_Timer.After(GUILD_WAIT, function()
        guildReady = true
        ReadGuild()
    end)
    -- Don't read stats at logout (they're already zeroed); just note the time, which
    -- is where the offline rested XP estimate starts from.
    ns.On("PLAYER_LOGOUT", function() char.updated = time() end)
    Scan()
    StartPlayed(char)
end
