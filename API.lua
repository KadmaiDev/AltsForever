-- Alts Forever's public functions, for other addons (2026-11-22: the owner's own addon
-- Waysplained wanted the materials on alts for Waylaid Crates). The one global of ours
-- besides AltsForeverRunning and the saved data. Reading AltsForeverDB from outside would
-- copy its format and our reach rules, which change; this stays the same.
--
-- Rules for changing it: only ever add (a new function or a new field), never rename,
-- remove or change what something returns; bump API_VERSION with each addition, so a
-- caller can check `AltsForever.API_VERSION >= n` before using something added in n.
--
--   AltsForever.API_VERSION                                 -- 3
--   local total, characters = AltsForever.Count(itemID)
--     total: how many of the item your characters within mail's reach have, you included
--       (same ruleset and faction as the character you're on; anyone whose ruleset isn't
--       known yet counts), in bags, bank, mailbox and worn, as last seen. nil until the
--       player has logged in (PLAYER_LOGIN).
--     characters: a new list each call, yours to keep or change; only characters with any,
--       you first, then most first: { name = "First Last", you = true|nil, count, bags,
--       bank, mail, equip } (each place 0 when none).
--   AltsForever.DataVersion()
--     A number that changes whenever any count may have changed (a scan, mail sent to an
--     alt, a sync, a character forgotten): cache Count's answers until it does.
--
-- Since version 2 (2026-11-29, for the owner's addon Upgrade Trail: looking at another
-- character's gear and what they could get next):
--   local list = AltsForever.Characters()
--     Every character Alts Forever knows, in reach or not: you first, then by name. nil
--     until the player has logged in. A new list each call: { name = "First Last",
--     you = true|nil, reach = true|nil (within mail's reach: one Count counts),
--     class = class file ("HUNTER") | nil, faction = "Horde"|"Alliance"|nil,
--     level = number|nil, seen = time last recorded | nil }.
--   local c = AltsForever.Character(name)
--     One of them by name, as last seen; nil if not known or not logged in yet. A new table
--     each call, with the fields above and
--       gear = { [inventory slot ID] = itemID } what they wear,
--       professions = { { name = as their client named it, line = skill line ID | nil
--         (not known yet), skill, max = the rank's maximum | nil }, ... } by name,
--       reputations = { [factionID] = earned reputation, the game's own number (0 is the
--         start of Neutral, 3000 Friendly, 9000 Honored, 21000 Revered, 42000 Exalted) }.
--   local have = AltsForever.CountOn(name, itemID)
--     How many of the item that one character has, whoever they are (reach doesn't
--     matter): { name, you, count, bags, bank, mail, equip }, each 0 when none. nil if the
--     character isn't known or the player hasn't logged in yet.
--
-- Since version 3 (2026-12-16, for the owner's addon Loot Tally: advice on selling
-- everything the player holds):
--   local items = AltsForever.Items()
--     Every item Count would count, in one go: { [itemID] = { count, bags, bank, mail,
--     equip } }, totals over the characters within mail's reach. nil until the player has
--     logged in. A new table each call.
local ADDON, ns = ...
if ns.disabled then return end

local type, ipairs, pairs, sort, error, tonumber = type, ipairs, pairs, table.sort, error, tonumber

local api = {}
api.API_VERSION = 3

local PLACES = { "bags", "bank", "mail", "equip" }

local function Before(a, b)
    if a.you ~= b.you then return a.you == true end
    if a.count ~= b.count then return a.count > b.count end
    return a.name < b.name
end

function api.Count(itemID)
    if type(itemID) ~= "number" then error("AltsForever.Count: itemID must be a number", 2) end
    local db = ns.db
    if not (db and db.chars and ns.char) then return nil end
    local total, list = 0, {}
    for key, c in pairs(db.chars) do
        if type(c) == "table" and not ns.Elsewhere(c) and not ns.CharHidden(c) then
            local e
            for _, place in ipairs(PLACES) do
                local t = c[place]
                local n = type(t) == "table" and t[itemID]
                if type(n) == "number" and n > 0 then
                    e = e or { name = key, you = c == ns.char or nil, count = 0, bags = 0, bank = 0, mail = 0, equip = 0 }
                    e[place] = n
                    e.count = e.count + n
                end
            end
            if e then
                total = total + e.count
                list[#list + 1] = e
            end
        end
    end
    sort(list, Before)
    return total, list
end

function api.DataVersion() return ns.version end

-- Since 3.
function api.Items()
    local db = ns.db
    if not (db and db.chars and ns.char) then return nil end
    local items = {}
    for _, c in pairs(db.chars) do
        if type(c) == "table" and not ns.Elsewhere(c) and not ns.CharHidden(c) then
            for _, place in ipairs(PLACES) do
                if type(c[place]) == "table" then
                    for id, n in pairs(c[place]) do
                        if type(id) == "number" and type(n) == "number" and n > 0 then
                            local e = items[id]
                            if not e then
                                e = { count = 0, bags = 0, bank = 0, mail = 0, equip = 0 }
                                items[id] = e
                            end
                            e[place] = e[place] + n
                            e.count = e.count + n
                        end
                    end
                end
            end
        end
    end
    return items
end

---------------------------------------------------------------------------
-- Characters (since 2)
---------------------------------------------------------------------------
local function Typed(v, kind) return type(v) == kind and v or nil end

-- What Characters lists of one character.
local function Outline(key, c)
    return { name = key, you = c == ns.char or nil, reach = not ns.Elsewhere(c) or nil,
        class = Typed(c.class, "string"), faction = Typed(c.faction, "string"),
        level = Typed(c.level, "number"), seen = Typed(c.updated, "number") or Typed(c.seen, "number") }
end

local function ByName(a, b)
    if a.you ~= b.you then return a.you == true end
    return a.name < b.name
end

local function Known()
    local db = ns.db
    return db and db.chars and ns.char and db.chars or nil
end

function api.Characters()
    local chars = Known()
    if not chars then return nil end
    local list = {}
    for key, c in pairs(chars) do
        if type(c) == "table" then list[#list + 1] = Outline(key, c) end
    end
    sort(list, ByName)
    return list
end

local function ByProfession(a, b) return a.name < b.name end

function api.Character(name)
    if type(name) ~= "string" then error("AltsForever.Character: name must be a string", 2) end
    local chars = Known()
    local c = chars and chars[name]
    if type(c) ~= "table" then return nil end
    local out = Outline(name, c)
    out.gear, out.professions, out.reputations = {}, {}, {}
    if type(c.gear) == "table" then
        for slot, link in pairs(c.gear) do
            local id = type(slot) == "number" and type(link) == "string" and tonumber(link:match("item:(%d+)"))
            if id then out.gear[slot] = id end
        end
    end
    if type(c.profs) == "table" then
        for prof, skill in pairs(c.profs) do
            if type(prof) == "string" and type(skill) == "number" then
                out.professions[#out.professions + 1] = { name = prof, skill = skill,
                    line = ns.ProfessionArt and (ns.ProfessionArt(prof)) or nil,
                    max = type(c.profMax) == "table" and Typed(c.profMax[prof], "number") or nil }
            end
        end
        sort(out.professions, ByProfession)
    end
    if type(c.reps) == "table" then
        for id, value in pairs(c.reps) do
            if type(id) == "number" and type(value) == "number" then out.reputations[id] = value end
        end
    end
    return out
end

function api.CountOn(name, itemID)
    if type(name) ~= "string" then error("AltsForever.CountOn: name must be a string", 2) end
    if type(itemID) ~= "number" then error("AltsForever.CountOn: itemID must be a number", 2) end
    local chars = Known()
    local c = chars and chars[name]
    if type(c) ~= "table" then return nil end
    local e = { name = name, you = c == ns.char or nil, count = 0, bags = 0, bank = 0, mail = 0, equip = 0 }
    for _, place in ipairs(PLACES) do
        local t = c[place]
        local n = type(t) == "table" and t[itemID]
        if type(n) == "number" and n > 0 then
            e[place] = n
            e.count = e.count + n
        end
    end
    return e
end

AltsForever = api
