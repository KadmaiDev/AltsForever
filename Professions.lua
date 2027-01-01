-- Alts Forever professions: records each character's profession skill levels and
-- learned recipes, shows on recipe items which characters know or can learn them,
-- on craftable items which characters can make them, and on reagents which of your
-- characters can still skill up with them.
local _, ns = ...
if ns.disabled then return end -- another copy of Alts Forever is running (Core.lua)
local L = ns.L

local pairs, ipairs, next, wipe, tonumber, type, sort = pairs, ipairs, next, wipe, tonumber, type, table.sort
local pcall, floor = pcall, math.floor
local issecretvalue = issecretvalue or function() return false end
local GetProfessions, GetProfessionInfo = GetProfessions, GetProfessionInfo
local GetSpellBaseCooldown = GetSpellBaseCooldown
local GetItemInfoInstant, GetItemNameByID = C_Item.GetItemInfoInstant, C_Item.GetItemNameByID
local TS = C_TradeSkillUI

local RECIPE_CLASS = Enum.ItemClass and Enum.ItemClass.Recipe or 9

-- The game's "Requires %s (%d)" as a pattern capturing profession and skill, in every
-- language (ns.ArgPattern, Core.lua).
local REQUIRES, REQUIRES_AT = ns.GamePattern("ITEM_MIN_SKILL", "Requires %s (%d)", 2)

-- Statuses, in the order they're listed.
local KNOWN, CAN_LEARN, NEEDS_SKILL, NOT_SCANNED = 1, 2, 3, 4
local STATUS_TEXT = {
    "|cff20ff20" .. L["Known"] .. "|r",
    "|cffffd100" .. L["Can learn"] .. "|r",
    nil, -- built per row: "Needs 120 (107)"
    "|cff9d9d9d" .. L["Not scanned"] .. "|r",
}
local LIGHT = "|cffe0e0e0" -- matches the item breakdown (Tooltip.lua)
local MAX_SKILLUP_LINES = 6 -- reagent tooltip; each character shows at most 2

-- Skill-up details (grey points) in tooltips; /af skillups turns them off.
function ns.SkillupsOn()
    return not ns.db.skillupsOff
end

---------------------------------------------------------------------------
-- Recording
---------------------------------------------------------------------------
-- c.profs = { [professionName] = skillLevel }, c.profMax = { [professionName] = the
-- current rank's maximum (75, 150, 225 or 300) }; c.prof1/c.prof2 name the two main
-- professions (GetProfessions lists those first, then the secondary ones).
-- `live`: a skill change while playing (SKILL_LINES_CHANGED). A profession gone then was
-- abandoned, and the game took its recipes with it, so they're forgotten here too:
-- relearned, it reads "Not scanned" until its window is opened. A read that may be
-- incomplete changes nothing: one with a profession that couldn't be read, or one that
-- finds none at all while some were known, at login or live (a live read that finds even
-- one still drops the others). Returns true if a profession was dropped. The price: a
-- character who really unlearns their only profession keeps it listed until a read finds
-- another, the safer side of wiping every recipe on one empty read.
local read, readMax = {}, {} -- reused
-- Each profession's icon and skill line, account-wide, for showing another character's
-- profession (Recipes.lua): db.profArt[name] = "skillLine;icon". The game only tells the
-- character you're on.
local function Art(name, icon, line)
    if issecretvalue(icon) or issecretvalue(line) or type(line) ~= "number" then return end
    local art = line .. ";" .. ((type(icon) == "number" or type(icon) == "string") and icon or "")
    local db = ns.db
    if db.profArt and db.profArt[name] == art then return end
    db.profArt = db.profArt or {}
    db.profArt[name] = art
end

function ns.ScanSkills(c, live)
    local a, b, c3, d, e, f = GetProfessions()
    local profs, maxes = c.profs or {}, c.profMax or {}
    c.profs, c.profMax = profs, maxes
    if not (a or b or c3 or d or e or f) and next(profs) then return false end
    wipe(read)
    wipe(readMax)
    local unread = false
    local function Add(index)
        if not index then return end
        local name, icon, skill, max, _, _, line = GetProfessionInfo(index)
        if not issecretvalue(name) and not issecretvalue(skill) and name and skill then
            read[name] = skill
            Art(name, icon, line)
            if not issecretvalue(max) and max and max > 0 then readMax[name] = max end
            return name
        end
        unread = true
    end
    local prof1, prof2 = Add(a), Add(b)
    Add(c3) Add(d) Add(e) Add(f)
    if unread and next(profs) then return false end
    local dropped = false
    if live then
        for name in pairs(profs) do
            if not read[name] then
                if c.recipes then c.recipes[name] = nil end
                if c.crafts then c.crafts[name] = nil end
                if c.cooldowns then
                    c.cooldowns[name] = nil
                    if next(c.cooldowns) == nil then c.cooldowns = nil end
                end
                dropped = true
            end
        end
    end
    wipe(profs)
    wipe(maxes)
    for name, skill in pairs(read) do profs[name] = skill end
    for name, max in pairs(readMax) do maxes[name] = max end
    c.prof1, c.prof2 = prof1, prof2
    if dropped then ns.PruneRecipeInfo() end
    return dropped
end

local function ProfessionName(info)
    return info and (info.professionName or info.parentProfessionName)
end

-- Some clients name one profession two ways: on a Spanish client (a player's report,
-- 2026-11-25) the skill list (GetProfessionInfo, whose names every record here is kept under)
-- says "Costura" while the profession window and its recipes say "Sastrería". Names are
-- matched by skill line, the same in every language: db.profArt (the skill list's names, and
-- any other name found on the same line), else the game's name for each line (Recipes.lua).
local function LineOfName(name)
    if not ns.ProfessionArt then return nil end
    return (ns.ProfessionArt(name))
end

-- The name a character's records use for a profession the game called `name`: the same,
-- unless they have none by that name but one on the same skill line.
function ns.ProfKey(c, name)
    local profs = c and c.profs
    if name == nil or not profs or profs[name] then return name end
    local line = LineOfName(name)
    if line then
        for own in pairs(profs) do
            if LineOfName(own) == line then return own end
        end
    end
    return name
end

-- Whether the game calls skill line `line` `name`, by either of its names for a line.
local function LineCalled(line, name)
    local ok, n = pcall(TS.GetTradeSkillDisplayName or error, line)
    if ok and not issecretvalue(n) and n == name then return true end
    local info
    ok, info = pcall(TS.GetProfessionInfoBySkillLineID or error, line)
    n = ok and type(info) == "table" and ProfessionName(info)
    if issecretvalue(n) then return false end
    return n == name
end

-- The open window's profession: the name the character's records use for it, then the name
-- the window and its recipes go by. When they differ, the window's name joins db.profArt on
-- the same line, so recipe tooltips that use it find the profession too.
local function WindowProfession(c)
    local base = TS.GetBaseProfessionInfo()
    local name = ProfessionName(base)
    if issecretvalue(name) or type(name) ~= "string" then return nil end
    local profs = c.profs
    if not profs or profs[name] then return name, name end
    local line = base.professionID
    if issecretvalue(line) or type(line) ~= "number" then line = nil end
    for own in pairs(profs) do
        local ownLine = LineOfName(own)
        if ownLine and (ownLine == line or LineCalled(ownLine, name)) then
            local art = ns.db.profArt
            if not (art and art[name]) then
                ns.db.profArt = art or {}
                ns.db.profArt[name] = art and art[own] or (ownLine .. ";")
            end
            return own, name
        end
    end
    return name, name
end

-- The item a recipe makes, or nil (enchants make none). The schematic's field name
-- is the retail one, undocumented on Forever, so the recipe's item link is the fallback.
local function OutputItem(recipeID, s)
    local id = s and s.outputItemID
    if not id and TS.GetRecipeItemLink then
        local link = TS.GetRecipeItemLink(recipeID)
        id = type(link) == "string" and not issecretvalue(link) and tonumber(link:match("|Hitem:(%d+)"))
    end
    if not issecretvalue(id) and id and id > 0 then return id end
end

-- A recipe's reagents as ",itemID:qty,itemID:qty" from its schematic. The leading comma
-- lets a plain find(",<itemID>:") check whether a recipe uses an item.
local function Reagents(s)
    local slots = s and s.reagentSlotSchematics
    if type(slots) ~= "table" then return "" end
    local out
    for i = 1, #slots do
        local slot = slots[i]
        local r = slot.reagents and slot.reagents[1]
        local id, qty = r and r.itemID, slot.quantityRequired
        if not issecretvalue(id) and not issecretvalue(qty) and id and qty then
            out = (out or "") .. "," .. id .. ":" .. qty
        end
    end
    return out or ""
end

-- Account-wide facts about recipes any of your characters knows, gathered when they open
-- a profession: db.recipeInfo[profession][lowercase name] = "grey;Name;,itemID:qty,...".
-- The grey point (maxTrivialLevel) is where a recipe stops giving skill-ups. Recipes
-- nobody knows aren't stored: their names alone would cost ~50 KB across professions.
local function InfoTable(prof)
    local all = ns.db.recipeInfo
    if not all then
        all = {}
        ns.db.recipeInfo = all
    end
    local t = all[prof]
    if not t then
        t = {}
        all[prof] = t
    end
    return t
end

-- Since the alts' profession window (Recipes.lua, 2026-11-10) a value also carries, after the
-- reagents, ";recipeID;categoryID;icon;made" (the game's recipe and category IDs, its icon file,
-- how many one craft makes when more than one), each blank if not known; values saved before
-- end at the reagents. Reagent strings never hold a ";".
local INFO = "^(%d*);([^;]*);([^;]*);?(%d*);?(%d*);?(%d*);?(%d*)$"

-- grey (number or nil), display name, reagents string, then recipeID, categoryID, icon and
-- made (numbers or nil).
local function ParseInfo(v)
    if type(v) ~= "string" then return nil, nil, "" end
    local grey, name, reagents, id, cat, icon, made = v:match(INFO)
    if not name then
        -- Not in the expected shape: whatever follows the name counts as reagents, as before.
        grey, name, reagents = v:match("^(%d*);([^;]*);(.*)$")
    end
    return tonumber(grey), name, reagents or "", tonumber(id), tonumber(cat), tonumber(icon), tonumber(made)
end
ns.ParseRecipeInfo = ParseInfo

-- The stored form of a recipe's fields: the added ones without empty ones at the end (none:
-- the old three-field form).
local function JoinInfo(grey, name, reagents, id, cat, icon, made)
    local extra = (";" .. (id or "") .. ";" .. (cat or "") .. ";" .. (icon or "") .. ";"
        .. (made and made > 1 and made or "")):gsub(";+$", "")
    return (grey or "") .. ";" .. name .. ";" .. reagents .. extra
end

-- Two records of one recipe as one: each field from `main` where it has it, else from
-- `other`, so neither side's knowledge is lost (a reading without reagents, as when the game
-- gives no schematic, never wipes the reagents already known). Peer review, 2026-11-10.
local function MergeInfo(main, other)
    local g1, n1, r1, i1, c1, ic1, m1 = ParseInfo(main)
    local g2, n2, r2, i2, c2, ic2, m2 = ParseInfo(other)
    if not n1 or n1 == "" then return n2 and other or main end
    if not n2 then return main end
    return JoinInfo(g1 or g2, n1, r1 ~= "" and r1 or r2, i1 or i2, c1 or c2, ic1 or ic2, m1 or m2)
end
ns.MergeRecipeInfo = MergeInfo

function ns.RecipeGrey(prof, lname)
    local all = ns.db.recipeInfo
    local t = all and all[prof]
    return t and (ParseInfo(t[lname]))
end

-- A number from the game, or nil if it's secret or not a positive number.
local function Count(v)
    if issecretvalue(v) or type(v) ~= "number" or v <= 0 then return nil end
    return v
end

-- `made`: how many one craft makes, from the schematic (nil keeps what was recorded).
local function Record(info, r, lname, known, made)
    local grey = Count(r.maxTrivialLevel)
    local old = info[lname]
    -- Known here, or by another character (then keep the reagents they recorded).
    if known or old then
        -- What this reading says, over what was known: a field it lacks keeps its old value.
        local new = JoinInfo(grey, r.name, known or "", Count(r.recipeID), Count(r.categoryID), Count(r.icon), Count(made))
        local merged = old and MergeInfo(new, old) or new
        -- A schematic that says one is made per craft says so, though one is stored as nothing.
        if old and Count(made) == 1 then
            local g, n, reagents, id, cat, icon = ParseInfo(merged)
            merged = JoinInfo(g, n, reagents, id, cat, icon, nil)
        end
        info[lname] = merged
    end
end

-- The categories recipes are filed under, account-wide: db.recipeCategories[categoryID] =
-- "uiOrder;name" (the game's display order, then its name), for the alts' profession window.
-- Read once per category per scan.
local function RecordCategory(seen, id)
    id = Count(id)
    if not id or seen[id] or not TS.GetCategoryInfo then return end
    seen[id] = true
    local ok, cat = pcall(TS.GetCategoryInfo, id)
    local name = ok and type(cat) == "table" and cat.name
    if issecretvalue(name) or type(name) ~= "string" or name == "" or name:find(";", 1, true) then return end
    local order = cat.uiOrder
    if issecretvalue(order) or type(order) ~= "number" then order = 0 end
    ns.db.recipeCategories = ns.db.recipeCategories or {}
    ns.db.recipeCategories[id] = floor(order) .. ";" .. name
end

-- A recipe's colour for the character scanning it: Enum.TradeskillRelativeDifficulty
-- (0 orange, 1 yellow, 2 green, 3 grey), stored where `true` (known) was; true if not given.
local function Difficulty(r)
    local d = r.relativeDifficulty
    if issecretvalue(d) or type(d) ~= "number" or d < 0 or d > 3 then return true end
    return d
end

-- Every recipe name stored anywhere for a profession: any character's list or recipeInfo.
local function StoredNames(prof)
    local names = {}
    for _, c in pairs(ns.db.chars) do
        local known = c.recipes and c.recipes[prof]
        if known then
            for lname in pairs(known) do names[lname] = true end
        end
    end
    local info = ns.db.recipeInfo and ns.db.recipeInfo[prof]
    if info then
        for lname in pairs(info) do names[lname] = true end
    end
    return names
end

-- The recipe ID in a db.recipeInfo value; nil if saved before 1.4.0.
local function RecipeID(v)
    return type(v) == "string" and tonumber(v:match("^%d*;[^;]*;[^;]*;(%d+)")) or nil
end

-- A profession's recorded recipes: each stored name's recipe ID, and the set of those IDs.
-- One ID can have several names: a character synced from a client in another language may
-- call the profession the same (Alchemy is "Alquimia" in Spanish and in Portuguese), and
-- this client's recipe list never gives their name for it.
local function RecordedIDs(prof)
    local idOf, ids = {}, {}
    for lname, v in pairs(ns.db.recipeInfo and ns.db.recipeInfo[prof] or {}) do
        local id = RecipeID(v)
        if id then idOf[lname], ids[id] = id, true end
    end
    return idOf, ids
end

-- Removes recipes that don't belong to the profession from every character's lists and
-- from recipeInfo. `mine` is authoritative for every stored name (all were checked).
-- Old `true` craft values can't be checked and are left alone.
local function Repair(prof, mine)
    for _, c in pairs(ns.db.chars) do
        local known = c.recipes and c.recipes[prof]
        if known then
            for lname in pairs(known) do
                if not mine[lname] then known[lname] = nil end
            end
        end
        local crafts = c.crafts and c.crafts[prof]
        if crafts then
            for id, lname in pairs(crafts) do
                if type(lname) == "string" and not mine[lname] then crafts[id] = nil end
            end
        end
    end
    local info = ns.db.recipeInfo and ns.db.recipeInfo[prof]
    if info then
        for lname in pairs(info) do
            if not mine[lname] then info[lname] = nil end
        end
    end
end

-- c.recipes = { [professionName] = { [lowercase recipe name] = true } } and
-- c.crafts = { [professionName] = { [itemID] = lowercase recipe name } }. A profession
-- only has an entry once its window has been opened, so "missing" means "not scanned".
--
-- The game's recipe list sometimes holds other professions' recipes too (seen on build
-- 70009, after switching professions in the window), so each recipe that matters is
-- checked with GetProfessionInfoByRecipeID: learned ones, and ones already stored
-- somewhere (so strays saved by 0.2.x can be removed). Unlearned recipes nobody has are
-- skipped, which keeps this to tens of calls instead of the list's hundreds.
--
-- Returns whether it read the profession, and whether all of it: while the game can't say what
-- some listed recipe is, what's read is only added. Taking away waits for a whole reading, as
-- an unread recipe would be taken for another profession's and removed from every character
-- (peer review, 2026-12-22).
function ns.ScanRecipes(c)
    if not TS.IsTradeSkillReady() or TS.IsTradeSkillLinked() or TS.IsTradeSkillGuild() then return false end
    -- Stored under `prof`; the window's recipes name it `window` (usually the same).
    local prof, window = WindowProfession(c)
    if not prof then return false end
    local function Mine(id)
        local n = ProfessionName(TS.GetProfessionInfoByRecipeID(id))
        if n == nil then return nil end
        return n == window or n == prof
    end
    local whole = true
    local stored = StoredNames(prof)
    local idOf, recorded = RecordedIDs(prof)
    local ids = TS.GetAllRecipeIDs()
    local mine, mineIDs, found = {}, {}, false
    local learned, crafts, reagentsOf, madeOf, learnedIDs = {}, {}, {}, {}, {}
    local unchecked, cats = nil, {}
    for _, id in ipairs(ids) do
        local r = TS.GetRecipeInfo(id)
        if not (r and not issecretvalue(r.name) and r.name) then
            whole = false
        else
            local lname = r.name:lower()
            if r.learned or stored[lname] or recorded[id] then
                local ours = Mine(id)
                if ours == nil then whole = false end
                if ours then
                    found, mine[lname], mineIDs[id] = true, true, true
                    RecordCategory(cats, r.categoryID)
                    if r.learned then
                        learned[lname], learnedIDs[id] = r, r.name
                        local s = TS.GetRecipeSchematic and TS.GetRecipeSchematic(id, false)
                        local item = OutputItem(id, s)
                        if item then crafts[item] = lname end
                        reagentsOf[lname], madeOf[lname] = Reagents(s), s and s.quantityMin
                    else
                        Record(InfoTable(prof), r, lname, nil) -- refresh the grey point
                    end
                end
            elseif not found and not unchecked then
                unchecked = id
            end
        end
    end
    -- Nothing of this profession checked yet (nothing learned or stored): make sure the
    -- list really is this profession's before recording it as empty.
    if not found and unchecked and Mine(unchecked) then
        found = true
    end
    if not found then return false end -- the wrong list: try again on the next update

    c.recipes, c.crafts = c.recipes or {}, c.crafts or {}
    local first = c.recipes[prof] == nil
    local known, made = c.recipes[prof] or {}, c.crafts[prof] or {}
    if whole then
        wipe(known)
        -- What a recipe still known makes stays while the game can't say (peer review,
        -- 2026-12-23).
        local read = {}
        for _, lname in pairs(crafts) do read[lname] = true end
        for item, lname in pairs(made) do
            if not learned[lname] or read[lname] then made[item] = nil end
        end
    end
    local info = InfoTable(prof)
    for lname, r in pairs(learned) do
        known[lname] = Difficulty(r)
        Record(info, r, lname, reagentsOf[lname], madeOf[lname])
    end
    for item, lname in pairs(crafts) do made[item] = lname end
    c.recipes[prof], c.crafts[prof] = known, made
    -- Read under the window's own name before (1.12.0 and earlier, where the names differ):
    -- that copy goes, as the profession now has its recipes under the character's name.
    if whole and window ~= prof and not (c.profs and c.profs[window]) then
        c.recipes[window], c.crafts[window] = nil, nil
        if c.recipesAt then c.recipesAt[window] = nil end
        -- Cooldowns move rather than go: a recorded one that's ready, or one the game can't
        -- read right now, would not come back from a fresh reading (peer review).
        local old = c.cooldowns and c.cooldowns[window]
        if old then
            local t = c.cooldowns[prof] or {}
            for name, at in pairs(old) do
                if t[name] == nil then t[name] = at end
            end
            c.cooldowns[prof], c.cooldowns[window] = t, nil
        end
    end
    -- The skill the colours above were read at: once it moves on, they may be out of date.
    -- Read now (a skill-up from crafting may not have been picked up yet).
    ns.ScanSkills(c)
    c.recipesAt = c.recipesAt or {}
    -- 0 while no whole reading has been made: a recipe not in the list may just be unread, so
    -- nobody is told they can learn it (Status; peer review, 2026-12-22).
    if whole then
        c.recipesAt[prof] = c.profs and c.profs[prof]
    elseif first then
        c.recipesAt[prof] = 0
    end
    if whole then
        for lname, id in pairs(idOf) do
            if mineIDs[id] then mine[lname] = true end
        end
        Repair(prof, mine)
        ns.PruneRecipeInfo() -- other professions' strays too (a few hundred lookups, window open only)
    end
    ns.WatchCooldowns(c, prof, learnedIDs, not whole)
    ns.craftVersion = ns.craftVersion + 1
    return true, whole
end

function ns.RecipeLearned(c, recipeID)
    local r = TS.GetRecipeInfo(recipeID)
    local prof = ns.ProfKey(c, ProfessionName(TS.GetProfessionInfoByRecipeID(recipeID)))
    local learned = prof and c.recipes and c.recipes[prof]
    -- Only add to a profession we've scanned; a partial list would read as "not learned".
    if not (learned and r and r.name) then return end
    local lname = r.name:lower()
    learned[lname] = Difficulty(r)
    RecordCategory({}, r.categoryID)
    local s = TS.GetRecipeSchematic and TS.GetRecipeSchematic(recipeID, false)
    Record(InfoTable(prof), r, lname, Reagents(s), s and s.quantityMin)
    local crafts = c.crafts and c.crafts[prof]
    local item = crafts and OutputItem(recipeID, s)
    if item then crafts[item] = lname end
    ns.craftVersion = ns.craftVersion + 1
end

-- True when a character is at their rank's maximum (e.g. 75/75): nothing gives a
-- skill-up until they train the next rank. Saves from before 0.3.0 have no maximum.
function ns.AtRankCap(c, prof)
    local skill, max = c.profs and c.profs[prof], c.profMax and c.profMax[prof]
    return skill and max and skill >= max or false
end

-- A profession the player isn't levelling on this character (Cooking kept at 20 on every
-- alt but one; a player's request, 2026-11-28): no skill-up hints for it anywhere.
-- c.notLevelling = { [the character's own profession name] = true }, nil when none;
-- c.notLevellingAt = when the player last changed it, so a sync keeps the later choice
-- (Sync.lua Merge), even against a newer copy of the character from the other account.
function ns.NotLevelling(c, prof)
    local t = c and c.notLevelling
    return t ~= nil and prof ~= nil and t[prof] == true
end

-- Marks a character's profession as levelled (on) or not; the overview's character menu.
function ns.SetLevelling(key, prof, on)
    local c = ns.db.chars[key]
    if not (c and type(prof) == "string") then return end
    if on then
        if not (c.notLevelling and c.notLevelling[prof]) then return end
        c.notLevelling[prof] = nil
        if next(c.notLevelling) == nil then c.notLevelling = nil end
    else
        c.notLevelling = c.notLevelling or {}
        c.notLevelling[prof] = true
    end
    -- Not c.changed: that would make this whole copy of the character look newer to a sync,
    -- and a stale copy could replace the other account's newer one (Codex review,
    -- 2026-11-28). The choice goes with every sync hello on its own (Sync.lua Levelling).
    c.notLevellingAt = time()
    ns.craftVersion = ns.craftVersion + 1 -- Can craft and Skill-ups are kept per version
    if ns.InvalidateCache then ns.InvalidateCache() end
    if ns.RefreshOverview then ns.RefreshOverview() end
    if ns.CharacterWindowChanged then ns.CharacterWindowChanged() end -- its Skills page
end

-- The skill a character would gain from, or nil if nothing can give them a skill-up now.
local function SkillFor(c, prof)
    local skill = c.profs and c.profs[prof]
    if skill and not ns.AtRankCap(c, prof) and not ns.NotLevelling(c, prof) then return skill end
end

-- True if one of the character's known recipes uses the item and still gives them a
-- skill-up (not at their rank's maximum). For "Send to alt"; runs when its menu opens.
function ns.CanSkillUpWith(c, itemID)
    local info = ns.db.recipeInfo
    if not (info and c.recipes and ns.SkillupsOn()) then return false end
    local needle = "," .. itemID .. ":"
    for prof, known in pairs(c.recipes) do
        local skill, recipes = SkillFor(c, prof), info[prof]
        if skill and recipes then
            for lname in pairs(known) do
                local v = recipes[lname]
                if type(v) == "string" and v:find(needle, 1, true) then
                    local grey = ParseInfo(v)
                    if grey and skill < grey then return true end
                end
            end
        end
    end
    return false
end

-- How many of a character's known recipes in a profession still give skill-ups, or nil
-- if the profession hasn't been scanned.
function ns.SkillupCount(c, prof)
    local known = c.recipes and c.recipes[prof]
    local skill = c.profs and c.profs[prof]
    if not known or not skill then return nil end
    if ns.AtRankCap(c, prof) or ns.NotLevelling(c, prof) then return 0 end
    local n = 0
    for lname in pairs(known) do
        local grey = ns.RecipeGrey(prof, lname)
        if grey and skill < grey then n = n + 1 end
    end
    return n
end

---------------------------------------------------------------------------
-- Profession cooldowns (Mooncloth, transmutes, salt...; a player asked 2026-11-22).
-- C_TradeSkillUI.GetRecipeCooldown(recipeID) is undocumented on Forever; on retail it
-- returns the seconds left (then isDayCooldown, charges, maxCharges), and DataStore_Crafts
-- (Altoholic) reads it the same way on Forever. Read for every learned recipe while the
-- character's own profession window is open: at each recipe scan, and after each craft
-- (what it made lands in the bags: BAG_UPDATE_DELAYED). Only recipes seen on cooldown are
-- kept, c.cooldowns[profession][recipe name] = clock time it's ready (past = ready), so a
-- recipe shows only once it has been on cooldown. The long ones are also read by their spell,
-- with the window closed (ns.ReadCooldownSpells).

local cdChar, cdProf, cdIDs = nil, nil, {} -- whose window is open: recipe ID -> name
local cdPart = false -- cdIDs may lack some of theirs (the scan couldn't read every recipe)

-- Items with a cooldown of their own that goes with a profession's (a player's request,
-- 2026-11-27): the Salt Shaker, Leatherworking, about 3 days. Not a recipe, so
-- GetRecipeCooldown can't see it: read as the hearthstone is (C_Container.GetItemCooldown,
-- Character.lua) and kept with the profession's recipe cooldowns under the item's name.
-- Item ID -> skill line.
local ITEM_COOLDOWNS = { [15846] = 165 }
local itemAsked = {} -- item ID -> true: its name was requested; read again when it arrives

-- The character's own name for the profession on skill line `line`, nil without it.
local function ProfOnLine(c, line)
    if type(c.profs) ~= "table" then return nil end
    for own in pairs(c.profs) do
        if LineOfName(own) == line then return own end
    end
    return nil
end

-- Whether `name` under c.cooldowns[prof] is an item's rather than a recipe's, so the
-- profession window's reading leaves it alone. True too while such an item's name can't be
-- read, so nothing is dropped on a guess.
local function ItemCooldownName(c, prof, name)
    for id, line in pairs(ITEM_COOLDOWNS) do
        if ProfOnLine(c, line) == prof then
            local n = GetItemNameByID(id)
            if issecretvalue(n) or n == nil or n == name then return true end
        end
    end
    return false
end

-- Short cooldowns are left out (a player, 2026-12-19: recipes with a 1-hour cooldown sat at
-- "Ready" for good, beside the Mooncloth and transmutes they wanted to see). Under SHORT is
-- short, judged by, in order: the game calling it a day cooldown (GetRecipeCooldown's second
-- value, as Blizzard_Professions reads it) = long; the recipe spell's own cooldown
-- (GetSpellBaseCooldown, in ms; a recipe ID is its spell's ID; 0 = it can't say); LONG; else
-- the reading itself, unless it carries on a countdown already kept (a long one near its end).
-- Neither call is checked on Forever yet. Item cooldowns and Dedicated Study aren't recipes:
-- never judged.
local SHORT = 2 * 3600

local function BaseCooldown(id)
    if not GetSpellBaseCooldown then return nil end
    local ok, ms = pcall(GetSpellBaseCooldown, id)
    if not ok or issecretvalue(ms) or type(ms) ~= "number" or ms <= 0 then return nil end
    return ms / 1000
end

-- Mooncloth and the transmutes, by recipe ID (Classic's, which Forever kept for every recipe
-- compared): long when the game gives their spell no length.
local LONG = { [18560] = true, [17187] = true, [11479] = true, [11480] = true, [17559] = true,
    [17560] = true, [17561] = true, [17562] = true, [17563] = true, [17564] = true, [17565] = true,
    [17566] = true }

-- Whether a recipe's cooldown is a long one: true, false, or nil when it isn't known. The
-- game's own length comes first: Forever may have made one shorter than Classic's.
local function LongCooldown(id)
    local base = BaseCooldown(id)
    if base then return base >= SHORT end
    return LONG[id]
end

-- `ready` = when this reading says it's ready (nil when not on cooldown), `had` = what's kept.
local function ShortCooldown(id, ready, isDay, had, now)
    if not issecretvalue(isDay) and isDay == true then return false end
    local long = LongCooldown(id)
    if long ~= nil then return not long end
    if not ready then return false end
    -- Within the steady readings' drift, on either side of its end (Codex review: one second
    -- left on a kept 3-day cooldown read as short and deleted it).
    if had and had >= ready - 60 and had <= ready + 60 then return false end
    return ready - now < SHORT
end

-- Whether a reading would end a countdown under way out of turn: `had` says it still runs, this
-- says it's over soon. The game can answer before it has the cooldown, or with some moment's
-- lockout, and a countdown taken at its word then showed "Ready" on that character until they
-- were logged in again (players: the Salt Shaker and Dedicated Study at a reading of none, by
-- 1.17.0; Mooncloth and transmutes, 2027-01-01). None of these can be cut short in the game, so
-- it ends when its time passes, or at a reading of a long one (SHORT or more left).
local function CutsShort(had, ready, now)
    return had ~= nil and ready < had - 60 and ready - now < SHORT
end

-- Keeps `ready` as when c.cooldowns[group][name] is over; true if that's news. Steady readings
-- drift by a second or so: only a real change is recorded.
local function Keep(c, group, name, ready, now)
    local t = c.cooldowns and c.cooldowns[group]
    local had = t and t[name]
    if had and had >= ready - 60 and had <= ready + 60 or CutsShort(had, ready, now) then return false end
    if not t then
        c.cooldowns = c.cooldowns or {}
        t = {}
        c.cooldowns[group] = t
    end
    t[name] = ready
    return true
end

-- The global cooldown at most, in seconds: every recipe reads as on cooldown during it, so a
-- reading this short says nothing.
local GLOBAL = 2

-- Until 1.20.0 it was kept, so one spell cast at the wrong moment left every recipe of the
-- profession at "Ready" for good (a player, 2026-12-29: each tailoring and enchanting recipe,
-- a list longer than the screen). They were all read at once: when more than half of the
-- character's recipes there, MANY at least, came ready together, those go. Only what can't be
-- a real cooldown is counted or dropped (Codex review):
--  * its recipe is on record with ID and category, and isn't known to be long: so never an
--    item (the Salt Shaker);
--  * it's ready by now, so never a countdown;
--  * in Alchemy it makes something to drink or use up. Transmutes share a cooldown and Forever
--    may have some we don't know, but they make trade goods; an oil or two stay with them. A
--    profession whose skill line isn't known is judged as Alchemy;
--  * they are of more than one category of the profession's window, as recipes that really
--    share a cooldown are of a kind, while every profession has several;
--  * the list of recipes wasn't read only in part (recipesAt 0).
-- `recipes` = db.recipeInfo[prof]. True if anything went.
local MANY, ALCHEMY, CONSUMABLE = 5, 171, 0

-- The recipes (lower case) of `c`'s profession that make a consumable.
local function MakesConsumable(c, prof)
    local out, made = {}, type(c.crafts) == "table" and c.crafts[prof]
    if type(made) == "table" then
        for item, lname in pairs(made) do
            local _, _, _, _, _, class = GetItemInfoInstant(item)
            if class == CONSUMABLE then out[lname] = true end
        end
    end
    return out
end

local function DropShared(c, prof, t, recipes, now)
    local known = type(c.recipes) == "table" and c.recipes[prof]
    if type(known) ~= "table" or (c.recipesAt and c.recipesAt[prof] == 0) then return false end
    local line = LineOfName(prof)
    local uses = (line == nil or line == ALCHEMY) and MakesConsumable(c, prof) or nil
    -- Whether it may be a real cooldown, by what is known of it; its category; its ID.
    local function Judge(lname)
        local _, _, _, id, cat = ParseInfo(recipes[lname])
        return (id and LongCooldown(id)) or (uses ~= nil and not uses[lname]), cat, id
    end
    local function Plain(name, at)
        if at > now then return false end
        local real, cat, id = Judge(name:lower())
        return not real and id ~= nil and cat ~= nil, cat
    end
    local times = {}
    for name, at in pairs(t) do
        if Plain(name, at) then times[#times + 1] = at end
    end
    if #times < MANY then return false end -- nearly every character stops here
    local n = 0
    for lname in pairs(known) do
        if not Judge(lname) then n = n + 1 end
    end
    sort(times)
    -- The most of them ready together, from times[from] on: they were read at once, so a
    -- couple of seconds apart at most.
    local from, most, first = 1, 0, 1
    for i = 1, #times do
        while times[i] - times[first] > GLOBAL do first = first + 1 end
        if i - first + 1 > most then from, most = first, i - first + 1 end
    end
    if most < MANY or most * 2 <= n then return false end
    local start = times[from]
    local group, category, several = {}, nil, false
    for name, at in pairs(t) do
        local plain, cat = Plain(name, at)
        if plain and at >= start and at <= start + GLOBAL then
            group[name] = true
            if category and cat ~= category then several = true end
            category = cat
        end
    end
    if not several then return false end
    for name in pairs(group) do t[name] = nil end
    return true
end

-- Recipe cooldowns kept before short ones were left out (an earlier version, or a synced
-- character's), dropped when the recipe's spell says it's short; at login and after a sync
-- (Codex review: an alt's stayed "Ready" until that alt opened the profession). Entries with
-- no recipe ID on record or no length known, and item cooldowns, stay, unless the global
-- cooldown was kept for them (DropShared).
function ns.PruneShortCooldowns()
    local info = ns.db.recipeInfo
    if type(info) ~= "table" then return false end
    local changed, now = false, time()
    for _, c in pairs(ns.db.chars) do
        local cds = c.cooldowns
        if type(cds) == "table" then
            for prof, t in pairs(cds) do
                local recipes = info[prof]
                if type(recipes) == "table" then
                    if DropShared(c, prof, t, recipes, now) then changed = true end
                    for name in pairs(t) do
                        local id = select(4, ParseInfo(recipes[name:lower()]))
                        if id and LongCooldown(id) == false then t[name], changed = nil, true end
                    end
                    if next(t) == nil then cds[prof] = nil end
                end
            end
            if next(cds) == nil then c.cooldowns = nil end
        end
    end
    return changed
end

-- Reads the open window's cooldowns into the character's record; true if anything changed.
local function ReadCooldowns()
    local get, c, prof = TS.GetRecipeCooldown, cdChar, cdProf
    if not (get and c and prof) then return false end
    local now = time()
    local t = c.cooldowns and c.cooldowns[prof]
    local changed = false
    for id, name in pairs(cdIDs) do
        local ok, left, isDay = pcall(get, id)
        if ok and not issecretvalue(left) and type(left) == "number" then left = ns.CooldownLeft(left) end
        local had = t and t[name]
        -- A failed call, a secret or anything but a number or nil says nothing: what's
        -- stored stays.
        if not ok or issecretvalue(left) or (left ~= nil and type(left) ~= "number") then
            -- unreadable
        elseif left and left > 0 and left <= GLOBAL then
            -- the global cooldown: nothing about this recipe
        else
            local ready = left and left > 0 and floor(now + left + 0.5) or nil
            if ready and LongCooldown(id) ~= false and CutsShort(had, ready, now) then
                -- a countdown under way goes on
            elseif ShortCooldown(id, ready, isDay, had, now) then
                if had then t[name], changed = nil, true end -- kept by an earlier version, or judged again
            elseif ready and Keep(c, prof, name, ready, now) then
                t, changed = c.cooldowns[prof], true
            end -- no cooldown says nothing: a countdown goes on, a past one is ready
        end
    end
    -- Recipes no longer known (unlearned or renamed) go.
    if t then
        for name in pairs(t) do
            local still = cdPart
            for _, n in pairs(cdIDs) do
                if n == name then still = true break end
            end
            if not still then still = ItemCooldownName(c, prof, name) end
            if not still then t[name], changed = nil, true end
        end
        if next(t) == nil then
            c.cooldowns[prof] = nil
            if next(c.cooldowns) == nil then c.cooldowns = nil end
        end
    end
    return changed
end

-- The character's recipes with a long cooldown, by the recipe's spell: spell ID -> { profession,
-- recipe name, in lower case }: every one on record for them, and those of LONG they know, by
-- the recipe's ID on record (never its spell's name: the game may not have it yet at login;
-- peer review, 2027-01-01). Read by ns.ReadCooldownSpells.
local cdSpells = {}

local function ListSpells(c)
    wipe(cdSpells)
    local all, cds = ns.db.recipeInfo, c.cooldowns
    if type(c.recipes) ~= "table" or type(all) ~= "table" then return end
    for prof, known in pairs(c.recipes) do
        local info = all[prof]
        if type(info) == "table" then
            for name in pairs(type(cds) == "table" and cds[prof] or {}) do
                local lname = name:lower()
                local id = select(4, ParseInfo(info[lname]))
                if id and LongCooldown(id) ~= false then cdSpells[id] = { prof, name, lname } end
            end
            for lname in pairs(known) do
                local v = info[lname]
                local id = type(v) == "string" and tonumber(v:match("^[^;]*;[^;]*;[^;]*;(%d+)"))
                if id and LONG[id] and not cdSpells[id] and LongCooldown(id) then
                    cdSpells[id] = { prof, select(2, ParseInfo(v)), lname }
                end
            end
        end
    end
end

-- A cooldown recorded, ended or forgotten: an open overview shows it (its Cooldowns
-- column may appear or go). The caller bumps ns.version as for any profession change.
local function CooldownsRead()
    local changed = ReadCooldowns()
    ListSpells(cdChar)
    if changed and ns.RefreshOverview then ns.RefreshOverview() end
end

-- Called by a recipe scan with its learned recipes (ID -> name); reads them at once.
function ns.WatchCooldowns(c, prof, ids, part)
    cdChar, cdProf, cdPart = c, prof, part or false
    wipe(cdIDs)
    for id, name in pairs(ids) do cdIDs[id] = name end
    CooldownsRead()
end

-- A recipe learned with its profession's window open (from a recipe item or the trainer):
-- watched from now on, so making it at once records its cooldown.
local function WatchLearned(recipeID)
    if not cdProf then return end
    local r = TS.GetRecipeInfo(recipeID)
    if not (r and r.name and r.learned ~= false) then return end
    if ns.ProfKey(cdChar, ProfessionName(TS.GetProfessionInfoByRecipeID(recipeID))) ~= cdProf then return end
    cdIDs[recipeID] = r.name
    CooldownsRead()
end

local function StopCooldowns()
    cdChar, cdProf = nil, nil
    wipe(cdIDs)
end

-- Reads the item cooldowns (ITEM_COOLDOWNS) of a character with the profession; true if
-- anything changed. As with recipes, an item shows only once it has been on cooldown. The
-- game counts in GetTime() seconds, turned into a clock time to keep; 2 seconds or less is
-- the global cooldown. A reading of none never ends a countdown (until 1.16.1 it did with the
-- item in the bags: a player saw the Salt Shaker "ready" when it wasn't, 2026-12-09, as Dedicated
-- Study's in 1.14.1, presumably read before the game had the cooldown), nor does one of a moment's
-- cooldown (CutsShort); it ends when its time passes or a real reading replaces it.
function ns.ScanItemCooldowns(c)
    local get = C_Container and C_Container.GetItemCooldown
    if not (get and GetTime and c) then return false end
    local now, changed = time(), false
    for id, line in pairs(ITEM_COOLDOWNS) do
        local prof = ProfOnLine(c, line)
        local name = prof and GetItemNameByID(id)
        if issecretvalue(name) or type(name) ~= "string" or name == "" then
            name = nil
            if prof and C_Item.RequestLoadItemDataByID then
                itemAsked[id] = true
                C_Item.RequestLoadItemDataByID(id)
            end
        end
        local ok, start, duration = false, nil, nil
        if name then ok, start, duration = pcall(get, id) end
        if ok and not issecretvalue(start) and not issecretvalue(duration)
            and type(start) == "number" and type(duration) == "number" then
            local ready = 0
            if start ~= 0 and duration > 2 then ready = floor(now + ns.CooldownLeft(start + duration - GetTime()) + 0.5) end
            if ready > now and Keep(c, prof, name, ready, now) then changed = true end
        end
    end
    return changed
end

-- Dedicated Study (a Legacy talent in the Professions tree; a player's comment, 2026-11-28):
-- a 25 s cast with a 23 h cooldown that gives the character's lowest profession a point.
-- Spell 1225469 is from the Forever spell database (next to Well Rested's 1225478, checked in
-- game); not yet seen in game. Read with C_Spell.GetSpellCooldown, which gave the Salt
-- Shaker's spell the same answer as its item (2026-11-28), and kept under
-- c.cooldowns[STUDY_GROUP][spell name]. As with recipes it shows only once seen on cooldown,
-- so a wrong ID or a character without the talent shows nothing. Read at each loading
-- screen, when the spellbook or the Legacy tree changes, and after the player's own cast of it.
-- A reading of no cooldown never ends a countdown (1.14.1 took it as ready: a player saw
-- "ready" with 3-4 h left, 2026-11-30, presumably read before the game had the cooldown);
-- a countdown ends when its time passes or a real reading replaces it, so a respec's reset
-- (Forever bug tracker #342) shows from the next cast. Once ready, it's dropped when the game
-- says the spell isn't known (IsPlayerSpell, unchecked for Legacy talents).
local STUDY, STUDY_GROUP = 1225469, "Legacy" -- the group is a key only, never shown
ns.STUDY_SPELL = STUDY

local function SpellCooldown(id)
    local get = C_Spell and C_Spell.GetSpellCooldown
    if not get then return nil end
    local ok, a, b = pcall(get, id)
    if not ok then return nil end
    if type(a) == "table" then return a.startTime, a.duration end
    return a, b
end

-- Reads the character's Dedicated Study cooldown; true if anything changed.
function ns.ScanStudy(c)
    if not (c and GetTime) then return false end
    local start, duration = SpellCooldown(STUDY)
    if issecretvalue(start) or issecretvalue(duration) or type(start) ~= "number" or type(duration) ~= "number" then
        return false
    end
    local now = time()
    local t = c.cooldowns and c.cooldowns[STUDY_GROUP]
    if start ~= 0 and duration > 60 then -- a 23 h cooldown; shorter is the global cooldown or a glitch
        local ok, name = pcall(C_Spell.GetSpellName, STUDY)
        if not ok or issecretvalue(name) or type(name) ~= "string" or name == "" then return false end
        local ready = floor(now + ns.CooldownLeft(start + duration - GetTime()) + 0.5)
        if ready <= now then return false end
        local had = t and t[name]
        if had and had >= ready - 60 and had <= ready + 60 then return false end -- steady readings drift
        if CutsShort(had, ready, now) then return false end
        if not t then
            c.cooldowns = c.cooldowns or {}
            t = {}
            c.cooldowns[STUDY_GROUP] = t
        end
        wipe(t) -- one entry (a name read in another language replaced)
        t[name] = ready
        return true
    end
    if not t then return false end
    for _, at in pairs(t) do
        if at > now then return false end -- still counting down: kept
    end
    local ok, known = false, nil
    if IsPlayerSpell then ok, known = pcall(IsPlayerSpell, STUDY) end
    if ok and known == false then -- ready, and the talent was given up
        c.cooldowns[STUDY_GROUP] = nil
        if next(c.cooldowns) == nil then c.cooldowns = nil end
        return true
    end
    return false
end

-- Reads the character's long recipe cooldowns by the recipes' own spells, which needs no
-- profession window (players, 2027-01-01: the window closed before the craft was done left the
-- last one's "Ready", and logging in on the character put nothing right until it was opened).
-- C_Spell.GetSpellCooldown answered for the Salt Shaker's spell, in no spellbook, after a relog
-- too (2026-11-28); not yet seen for a recipe's. It gives the whole length, so anything under
-- SHORT (the global cooldown, a lockout) is told apart and left out. True if anything changed.
function ns.ReadCooldownSpells(c)
    if not (c and GetTime) then return false end
    local now, changed = time(), false
    for id, e in pairs(cdSpells) do
        local known = c.recipes and c.recipes[e[1]] -- gone with a profession given up
        local start, duration
        if known and known[e[3]] ~= nil then start, duration = SpellCooldown(id) end
        if not issecretvalue(start) and not issecretvalue(duration) and type(start) == "number"
            and type(duration) == "number" and start ~= 0 and duration >= SHORT then
            local ready = floor(now + ns.CooldownLeft(start + duration - GetTime()) + 0.5)
            if ready > now and Keep(c, e[1], e[2], ready, now) then changed = true end
        end
    end
    return changed
end

local DAY, HOUR = 86400, 3600
local READY = "|cff20ff20"

-- How long until ready: "2d 4h" / "3h 20m" / "15 min" (minutes rounded up).
local function TimeLeft(left)
    local d, h, m = floor(left / DAY), floor(left % DAY / HOUR), math.ceil(left % HOUR / 60)
    if m == 60 then h, m = h + 1, 0 end
    if h == 24 then d, h = d + 1, 0 end
    local text
    if d > 0 then
        text = L["%dd %dh"]:format(d, h)
    elseif h > 0 then
        text = L["%dh %dm"]:format(h, m)
    else
        text = L["%d min"]:format(m)
    end
    return text
end

-- The clock time something is ready at, in the game clock's 12/24-hour choice (the
-- timeMgrUseMilitaryTime CVar, as its clock; 24-hour when it can't be read), with the
-- weekday when it isn't today: "20:19", "Tue 8:19 PM". A player's suggestion, 2026-11-30.
local function Clock(at, now)
    local t = date("*t", at)
    local h, m, text = t.hour, t.min, nil
    local ok, mil = false, nil
    if GetCVarBool then ok, mil = pcall(GetCVarBool, "timeMgrUseMilitaryTime") end
    if ok and not issecretvalue(mil) and mil == false then
        text = ("%d:%02d %s"):format((h + 11) % 12 + 1, m, h < 12 and (TIMEMANAGER_AM or "AM") or (TIMEMANAGER_PM or "PM"))
    else
        text = ("%02d:%02d"):format(h, m)
    end
    if date("%Y%j", at) ~= date("%Y%j", now) then
        local days = CALENDAR_WEEKDAY_NAMES
        local day = type(days) == "table" and days[t.wday] or date("%a", at)
        text = day .. " " .. text
    end
    return text
end

-- "ready" (green) or "ready in 2d 4h (at Tue 20:19)" / "3h 20m (at 20:19)" / "15 min (at 18:44)".
function ns.CooldownText(ready, now)
    if ready <= now then return READY .. L["ready"] .. "|r" end
    return L["ready in %s (at %s)"]:format(TimeLeft(ready - now), Clock(ready, now))
end

-- Cooldowns the player chose not to see (db.cooldownsHidden = { [name] = true }, account-wide,
-- by the name shown; a player's request 2026-12-19, set from a Cooldowns cell's right-click or
-- the Options page's Extras). Still read and kept, so one shown again has its right time;
-- left out of the column, tooltips, /af cooldowns and the reminders.
local function Hidden(name)
    local h = ns.db.cooldownsHidden
    return h ~= nil and h[name] == true
end

function ns.CooldownShown(name) return not Hidden(name) end

function ns.SetCooldownShown(name, on)
    local db = ns.db
    -- Shown again: what came ready while it was hidden isn't news. The others' reminders still
    -- to come are said first, while it's left out, which moves the cutoff past it (Codex
    -- review: moving the cutoff alone lost them).
    if on and Hidden(name) then ns.CheckReady() end
    db.cooldownsHidden = db.cooldownsHidden or {}
    db.cooldownsHidden[name] = not on or nil
    if next(db.cooldownsHidden) == nil then db.cooldownsHidden = nil end
    if ns.RefreshOverview then ns.RefreshOverview() end
    ns.WatchReady()
end

-- Every cooldown name kept for `c` (nil: for any character), hidden ones included, by name.
function ns.CooldownNames(c)
    local seen, list = {}, {}
    local function Add(char)
        if type(char.cooldowns) ~= "table" then return end
        for _, t in pairs(char.cooldowns) do
            for name in pairs(t) do
                if not seen[name] then seen[name] = true list[#list + 1] = name end
            end
        end
    end
    if c then Add(c) else for _, char in pairs(ns.db.chars) do Add(char) end end
    sort(list)
    return list
end

-- The hidden ones that any character has, as "Name, Name"; nil when none.
function ns.HiddenCooldowns()
    if not ns.db.cooldownsHidden then return nil end
    local out = {}
    for _, name in ipairs(ns.CooldownNames()) do
        if Hidden(name) then out[#out + 1] = name end
    end
    return out[1] and table.concat(out, ", ") or nil
end

-- For the overview's Cooldowns column, without building rows: how many cooldowns are
-- ready (one per profession with any ready, as CooldownRows makes them one row), and when
-- the soonest of the rest is. nil, nil when the character has none.
local function Soonest(c, now)
    local t = c.cooldowns
    if type(t) ~= "table" or next(t) == nil then return nil, nil end
    local ready, soon, found = 0, nil, false
    for _, recipes in pairs(t) do
        local any = false
        for name, at in pairs(recipes) do
            if not Hidden(name) then
                found = true
                if at <= now then
                    any = true
                elseif not soon or at < soon then
                    soon = at
                end
            end
        end
        if any then ready = ready + 1 end
    end
    if not found then return nil, nil end
    return ready, soon
end

-- Whether any character has a cooldown recorded: the overview's Cooldowns column shows
-- itself only then (unless the player chose).
function ns.AnyCooldowns()
    local now = time()
    for _, c in pairs(ns.db.chars) do
        if Soonest(c, now) then return true end
    end
    return false
end

-- The cell: green "Ready" / "2 ready" when any are, else how long until the soonest;
-- blank for a character with none.
function ns.CooldownCell(c, now)
    local ready, soon = Soonest(c, now)
    if not ready then return "" end
    if ready == 1 then return READY .. L["Ready"] .. "|r" end
    if ready > 1 then return READY .. L["%d ready"]:format(ready) .. "|r" end
    return soon and TimeLeft(soon - now) or ""
end

-- What the column sorts by (smallest first): the most ready first, then the soonest.
function ns.CooldownSortValue(c, now)
    local ready, soon = Soonest(c, now)
    if not ready then return nil end
    if ready > 0 then return now - ready end
    return soon
end

-- Seconds until some character's Cooldowns cell next changes (at most a minute, as the
-- cell counts minutes), nil when none is waiting. The overview's timed refresh.
function ns.CooldownsChangeIn(now)
    local wait
    for _, c in pairs(ns.db.chars) do
        local _, soon = Soonest(c, now)
        if soon and (not wait or soon - now < wait) then wait = soon - now end
    end
    return wait and (wait < 60 and wait or 60) or nil
end

local function ByReady(a, b)
    if a[2] ~= b[2] then return a[2] < b[2] end
    if a[4] ~= b[4] then return a[4] < b[4] end
    return a[1] < b[1]
end

-- Entries { name, ready at, 0, profession } sorted, one profession's ready within 60 s of
-- each other folded into the first (its third value counts the rest).
local function Group(all)
    sort(all, ByReady)
    local rows, last = {}, nil
    for _, e in ipairs(all) do
        if last and last[4] == e[4] and e[2] - last[2] <= 60 then
            last[3] = last[3] + 1
        else
            rows[#rows + 1] = e
            last = e
        end
    end
    return rows
end

-- A character's cooldowns, soonest ready first, as { name, ready at, more, profession }:
-- recipes of one profession ready together (a shared cooldown, as Classic's transmutes, or
-- all of them ready) make one row named after the first, with how many more. nil when none.
-- Built only when asked for (a tooltip or /af cooldowns).
function ns.CooldownRows(c, now)
    if type(c.cooldowns) ~= "table" then return nil end
    local all = {}
    for prof, t in pairs(c.cooldowns) do
        for name, ready in pairs(t) do
            if not Hidden(name) then all[#all + 1] = { name, ready > now and ready or now, 0, prof } end
        end
    end
    if not all[1] then return nil end
    return Group(all)
end

-- "Transmute: Arcanite Bar +5 more"
function ns.CooldownName(row)
    return row[3] > 0 and (row[1] .. " " .. L["+%d more"]:format(row[3])) or row[1]
end

-- Cooldowns coming ready (a player's suggestion, 2026-11-30): a chat line per character
-- whose cooldowns came ready, while playing and at login for any that came ready while
-- logged out. db.cooldownsSeen = when this was last checked (account-wide; set at every
-- check, notices on or not, so nothing older is ever announced); one C_Timer waits for the
-- soonest cooldown of any character, set again whenever cooldowns change (numbered, so
-- only the latest acts). On unless db.cooldownNoticeOff.
function ns.CooldownNoticesOn() return not ns.db.cooldownNoticeOff end

function ns.SetCooldownNotices(on)
    ns.db.cooldownNoticeOff = not on or nil
    ns.db.cooldownsSeen = time() -- turned on: from now on
    ns.WatchReady()
end

-- Each character's cooldowns that came ready after `since` and by `now`, in the overview's
-- order: { { key, "Name, Other +2 more" } }; nil when none.
function ns.CameReady(since, now)
    local out
    for _, key in ipairs(ns.OverviewOrder()) do
        local c = ns.db.chars[key]
        if type(c.cooldowns) == "table" then
            local all
            for prof, t in pairs(c.cooldowns) do
                for name, at in pairs(t) do
                    if at > since and at <= now and not Hidden(name) then
                        all = all or {}
                        all[#all + 1] = { name, at, 0, prof }
                    end
                end
            end
            if all then
                local names = {}
                for i, r in ipairs(Group(all)) do names[i] = ns.CooldownName(r) end
                out = out or {}
                out[#out + 1] = { key, table.concat(names, ", ") }
            end
        end
    end
    return out
end

local readyTick = 0
local readyDue -- when the check waited for is due; nil with none

function ns.CheckReady()
    local db, now = ns.db, time()
    local since = db.cooldownsSeen
    db.cooldownsSeen = now
    if since and since < now and ns.CooldownNoticesOn() then
        local list = ns.CameReady(since, now)
        if list then
            for _, e in ipairs(list) do
                ns.Print(L["Ready on %s: %s"]:format(ns.ColoredName(e[1], db.chars[e[1]]), e[2]))
            end
        end
    end
    ns.WatchReady()
end

-- Whether a character has a cooldown that came ready after `seen` and by `now`: not yet said.
local function Unsaid(c, seen, now)
    if type(c.cooldowns) ~= "table" then return false end
    for _, t in pairs(c.cooldowns) do
        for name, at in pairs(t) do
            if at > seen and at <= now and not Hidden(name) then return true end
        end
    end
    return false
end

-- One that came ready but isn't said yet (a sync brought it in, say) gets a check a few
-- seconds on (Codex review 2026-11-30: without it the reminder was lost); before the login
-- check (`seen` nil) that check says them. A check already due by then is left to do it, as
-- this runs at every skill-up: a new timer each time piled up for up to a day, and put an
-- unsaid reminder off again and again (peer review, 2026-12-22).
local UNSAID_WAIT = 6

-- C_Timer.After refuses a wait of 2^32 ms (49.7 days) or more, with an error each time
-- (a player, 2026-11-30: a cooldown saved ~50 days away by 1.14.2 gave "duration is too
-- large" 43 times, and stutter). A cooldown further off than a day is waited for a day at
-- a time: the check then says nothing and sets the next wait.
local MAX_WAIT = 86400

function ns.WatchReady()
    if not (ns.CooldownNoticesOn() and C_Timer and C_Timer.After) then
        readyTick, readyDue = readyTick + 1, nil
        return
    end
    local seen = ns.db.cooldownsSeen
    local now, soon, unsaid = time(), nil, false
    for _, c in pairs(ns.db.chars) do
        local _, s = Soonest(c, now)
        if s and (not soon or s < soon) then soon = s end
        if seen and not unsaid then unsaid = Unsaid(c, seen, now) end
    end
    local wait = soon and soon - now + 1
    if unsaid and not (wait and wait < UNSAID_WAIT) then wait = UNSAID_WAIT end
    if not wait then return end
    if wait > MAX_WAIT then wait = MAX_WAIT end
    if readyDue and readyDue <= now + wait then return end
    readyTick, readyDue = readyTick + 1, now + wait
    local tick = readyTick
    C_Timer.After(wait, function()
        if tick ~= readyTick then return end
        readyDue = nil
        ns.CheckReady()
    end)
end

function ns.StartProfessions()
    local char = ns.char
    local pending = false

    local function Changed()
        ns.version = ns.version + 1
        if ns.RecipesChanged then ns.RecipesChanged() end -- an open profession window showing this character
        ns.WatchReady() -- a cooldown may have started or moved
    end
    ns.PruneShortCooldowns()
    -- Cooldowns that came ready while logged out, once the login chat has passed; then
    -- the wait for the next one.
    if C_Timer and C_Timer.After then C_Timer.After(6, ns.CheckReady) else ns.CheckReady() end

    local function TryScan()
        if not pending then return end
        local read, whole = ns.ScanRecipes(char)
        if read then
            pending = not whole -- the rest at the next list update
            Changed()
        end
    end

    -- Item cooldowns (the Salt Shaker): read when the game says a cooldown in the bags
    -- changed, at each loading screen, and with the skills (the profession may come later).
    local function ItemCooldowns()
        if ns.ScanItemCooldowns(char) then
            Changed()
            if ns.RefreshOverview then ns.RefreshOverview() end
        end
    end
    ns.On("BAG_UPDATE_COOLDOWN", ItemCooldowns)
    ns.On("PLAYER_ENTERING_WORLD", ItemCooldowns)

    -- Dedicated Study: at each loading screen, a moment after the player casts it, and when
    -- the Legacy tree changes. Its own frame for the cast, as Lockouts.lua stops listening to
    -- that event on its own.
    local function Study()
        if ns.ScanStudy(char) then
            Changed()
            if ns.RefreshOverview then ns.RefreshOverview() end
        end
    end
    ns.On("PLAYER_ENTERING_WORLD", Study)
    ns.On("SPELLS_CHANGED", Study)
    ns.On("TRAIT_CONFIG_UPDATED", Study)

    -- Long recipe cooldowns by their spells: at each loading screen and once the game has had
    -- time to hand over the character's cooldowns (before the reminders, 6 s after login), and
    -- after the player makes one, twice in case the game is slow.
    local function Spells()
        if ns.ReadCooldownSpells(char) then
            Changed()
            if ns.RefreshOverview then ns.RefreshOverview() end
        end
    end
    local function SpellsIn(first, again)
        if C_Timer and C_Timer.After then
            C_Timer.After(first, Spells)
            if again then C_Timer.After(again, Spells) end
        end
    end
    ListSpells(char)
    ns.On("PLAYER_ENTERING_WORLD", function()
        if next(cdSpells) == nil then return end
        Spells()
        SpellsIn(5)
    end)
    -- Made just before logging out or switching character, with the reads below still to come
    -- (peer review, 2027-01-01). A reading of none changes nothing, if the game has let go of
    -- the character by now.
    ns.On("PLAYER_LOGOUT", function() ns.ReadCooldownSpells(char) end)
    local casts = CreateFrame("Frame")
    if pcall(casts.RegisterUnitEvent, casts, "UNIT_SPELLCAST_SUCCEEDED", "player") then
        casts:SetScript("OnEvent", function(_, _, unit, _, spellID)
            if unit ~= "player" or issecretvalue(spellID) or spellID == nil then return end
            if spellID == STUDY then
                C_Timer.After(0.5, Study)
            elseif cdSpells[spellID] then
                SpellsIn(0.5, 3)
            end
        end)
    end
    -- A name requested by the scan has arrived: read again (peer review). The event is
    -- shared with other files, so this stays registered and returns at once otherwise.
    ns.On("GET_ITEM_INFO_RECEIVED", function(id, ok)
        if issecretvalue(id) or not itemAsked[id] then return end
        itemAsked[id] = nil
        if ok then ItemCooldowns() end
    end)

    ns.On("SKILL_LINES_CHANGED", function()
        ns.ScanSkills(char, true)
        ItemCooldowns()
        ns.craftVersion = ns.craftVersion + 1 -- skill-up lines depend on skill levels
        Changed()
    end)
    -- The recipe list may not be ready when the window opens; LIST_UPDATE follows.
    ns.On("TRADE_SKILL_SHOW", function() StopCooldowns() pending = true TryScan() end)
    ns.On("TRADE_SKILL_DATA_SOURCE_CHANGED", function() StopCooldowns() pending = true TryScan() end)
    ns.On("TRADE_SKILL_LIST_UPDATE", TryScan)
    ns.On("TRADE_SKILL_CLOSE", function() pending = false StopCooldowns() end)
    -- A craft started a cooldown: its item has landed in the bags. Only while the window is
    -- open and scanned (a few hundred number reads at most, no tables).
    -- Ours runs after the scanner's (registered first), so the overview is refreshed again
    -- once the cooldown is in.
    ns.On("BAG_UPDATE_DELAYED", function()
        if cdProf and ReadCooldowns() then
            ListSpells(char) -- one seen for the first time
            Changed()
            if ns.RefreshOverview then ns.RefreshOverview() end
        end
    end)
    ns.On("NEW_RECIPE_LEARNED", function(recipeID)
        ns.RecipeLearned(char, recipeID)
        WatchLearned(recipeID)
        Changed()
    end)

    ns.ScanSkills(char)
    ns.ScanItemCooldowns(char)
end

---------------------------------------------------------------------------
-- Recipe tooltips
---------------------------------------------------------------------------
-- Profession, required skill and recipe name for a recipe item, parsed once per item.
local parsed, parsedCount = {}, 0

local function LineText(tt, data, i)
    local line = data and data.lines and data.lines[i]
    if line then return line.leftText end
    if not data or not data.lines then
        local fs = tt.GetName and tt:GetName() and _G[tt:GetName() .. "TextLeft" .. i]
        return fs and fs:GetText()
    end
end

-- The recipe's name: the item name after "Pattern: ", "Schematic: " etc., cut at the first
-- colon, ASCII or full-width ("：", bytes EF BC 9A, which Chinese clients are believed to
-- use; unverified in game). Lua patterns work on bytes, so the full-width colon is matched
-- as its three bytes in a row, never in a character class.
local FULL_COLON = "\239\188\154"
local ASCII_PREFIX = "^(.-):%s*(.+)$"
local FULL_PREFIX = "^(.-)" .. FULL_COLON .. "%s*(.+)$"
local function RecipeName(name)
    local before, after = name:match(ASCII_PREFIX)
    local beforeFull, afterFull = name:match(FULL_PREFIX)
    if afterFull and (not before or #beforeFull < #before) then return afterFull end
    return after or name
end

-- The item a recipe item teaches you to make: its tooltip data links it (checked in game
-- 2026-10-05, Upgrades.lua). An enchant's has none, or the recipe item's own.
local function MadeItem(data)
    local link = data and data.hyperlink
    if issecretvalue(link) or type(link) ~= "string" then return nil end
    return (GetItemInfoInstant(link))
end

local function ParseRecipe(tt, id, data)
    local p = parsed[id]
    if p ~= nil then
        p.made = p.made or MadeItem(data)
        return p
    end
    local prof, req
    local n = data and data.lines and #data.lines or tt:NumLines()
    -- The last "Requires X (N)" is the recipe's own; earlier ones belong to the
    -- crafted item shown inside the tooltip.
    for i = 1, n do
        local text = LineText(tt, data, i)
        if not issecretvalue(text) and text then
            local pr, lv = ns.MatchArgs(text, REQUIRES, REQUIRES_AT)
            if pr then prof, req = pr, tonumber(lv) end
        end
    end
    local name = GetItemNameByID(id) or LineText(tt, data, 1)
    -- Only recipe items come here, so one without its "Requires" line isn't complete yet
    -- ("Retrieving item information", or lines still arriving, as in the auction house):
    -- nothing is remembered, and the next hover reads it again.
    if issecretvalue(name) or not (prof and name) then return false end
    p = { prof = prof, req = req, name = RecipeName(name):lower(), made = MadeItem(data) }
    if parsedCount >= 200 then
        wipe(parsed)
        parsedCount = 0
    end
    parsed[id] = p
    parsedCount = parsedCount + 1
    return p
end

-- Recipes are kept under the names their character's client gave them, so an alt synced from
-- a client in another language has theirs in that language (issue #67, 2027-01-01: German
-- alts read "Can learn" on an English client for recipes they knew). The recipe's ID is the
-- same in every language, and is also its spell's: the game names it in this client's.
local function NameOf(id)
    local get = C_Spell and C_Spell.GetSpellName
    if not (id and get) then return nil end
    local ok, name = pcall(get, id)
    if not ok or issecretvalue(name) or type(name) ~= "string" or name == "" then return nil end
    return name:lower()
end

-- "Recipe: Transmute Iron to Gold" teaches "Transmute: Iron to Gold".
local function NoColon(name) return (name:gsub(":", "")) end

-- Per profession: this client's name for a recipe -> the other names it's stored under. Only
-- those that differ, so nearly empty with one language. Made when a recipe item is hovered
-- that someone doesn't have by its name, and again once recipes change (ns.craftVersion).
-- `unread`: the recipes among them whose name the game didn't give, asked about again.
local otherNames, unread, otherVer = {}, {}, nil

local function AddOther(t, stored, name)
    name = NoColon(name)
    if name == stored then return end
    t[name] = t[name] or {}
    t[name][#t[name] + 1] = stored
end

local function OtherNames(prof)
    if otherVer ~= ns.craftVersion then
        otherVer = ns.craftVersion
        wipe(otherNames)
        wipe(unread)
    end
    local t = otherNames[prof]
    if not t then
        t = {}
        otherNames[prof] = t
        local info = ns.db.recipeInfo and ns.db.recipeInfo[prof]
        for stored, v in pairs(info or {}) do
            local id = RecipeID(v)
            local name = NameOf(id)
            if id and not name then unread[#unread + 1] = { t = t, stored = stored, id = id } end
            AddOther(t, stored, name or stored)
        end
    end
    return t
end

-- Asks again for the names the game didn't give. True if it now has any (peer review,
-- 2027-01-02).
local function ReadNames()
    local found = false
    for i = #unread, 1, -1 do
        local u = unread[i]
        local name = NameOf(u.id)
        if name then
            AddOther(u.t, u.stored, name)
            table.remove(unread, i)
            found = true
        end
    end
    return found
end

-- Items that two recipes of one profession make: Essence of Earth and of Water (two
-- transmutes each) and the Goblin Mortar. From AtlasLoot's list of Classic's recipes,
-- 2027-01-02; any Forever added aren't known.
local SHARED = { [7076] = true, [7080] = true, [10577] = true }

-- Whether a character knows the recipe an item teaches; `prof` is their name for its
-- profession.
local function Knows(c, prof, p)
    local known = c.recipes and c.recipes[prof]
    if not known then return false end
    if known[p.name] then return true end
    local others = OtherNames(prof)[NoColon(p.name)]
    for i = 1, others and #others or 0 do
        if known[others[i]] then return true end
    end
    -- A recipe the game can't name here, under a profession this client calls something else:
    -- by the item it makes. Not for one it does name, nor an item two recipes make: theirs
    -- may be the other one.
    local made = prof ~= p.prof and p.made and not SHARED[p.made] and c.crafts and c.crafts[prof]
    local stored = made and made[p.made]
    if type(stored) ~= "string" or not known[stored] then return false end
    local info = ns.db.recipeInfo and ns.db.recipeInfo[prof]
    return NameOf(RecipeID(info and info[stored])) == nil
end

local function Status(c, p)
    local prof = ns.ProfKey(c, p.prof)
    local skill = c.profs and c.profs[prof]
    if not skill then return nil end
    local known = c.recipes and c.recipes[prof]
    if Knows(c, prof, p) then return KNOWN end
    if skill < p.req then return NEEDS_SKILL, skill end
    if not known or (c.recipesAt and c.recipesAt[prof] == 0) then return NOT_SCANNED end -- 0: read in part
    return CAN_LEARN
end

-- Whether a character knows a recipe item or can learn it now (Upgrades.lua: an item it
-- makes that binds on pickup only reaches those who can craft it).
function ns.RecipeOpenTo(c, tt, id, data)
    local p = ParseRecipe(tt, id, data)
    local status = p and Status(c, p)
    return status == KNOWN or status == CAN_LEARN
end

-- Rows are reused between hovers: keys, statuses, skills and texts in parallel arrays.
local rowKey, rowStatus, rowSkill, rowText = {}, {}, {}, {}
local lastId, lastVer, lastMade, rows = nil, nil, nil, 0

local function Before(i, j)
    if rowStatus[i] ~= rowStatus[j] then return rowStatus[i] < rowStatus[j] end
    return rowKey[i] < rowKey[j]
end

local function BuildRows(p)
    rows = 0
    local function Add(key, c)
        local status, skill = Status(c, p)
        if not status then return end
        rows = rows + 1
        rowKey[rows], rowStatus[rows], rowSkill[rows] = key, status, skill
    end
    Add(ns.charKey, ns.char)
    local first = rows -- the current character stays on top
    for key, c in pairs(ns.db.chars) do
        if key ~= ns.charKey and not ns.TipHidden(c) then Add(key, c) end
    end
    -- Insertion sort of everyone after the current character.
    for i = first + 2, rows do
        local k, s, sk = rowKey[i], rowStatus[i], rowSkill[i]
        local j = i - 1
        rowKey[0], rowStatus[0] = k, s
        while j > first and Before(0, j) do
            rowKey[j + 1], rowStatus[j + 1], rowSkill[j + 1] = rowKey[j], rowStatus[j], rowSkill[j]
            j = j - 1
        end
        rowKey[j + 1], rowStatus[j + 1], rowSkill[j + 1] = k, s, sk
    end
    -- Texts are built here, once per item, so hovering again allocates nothing. (No
    -- skill-up levels here: the owner found them confusing on recipe items.)
    for i = 1, rows do
        rowText[i] = STATUS_TEXT[rowStatus[i]] or ("|cffff2020" .. L["Needs %s (%s)"]:format(p.req, rowSkill[i]) .. "|r")
    end
end

function ns.AddRecipeLines(tt, id, data)
    local _, _, _, _, _, classID = GetItemInfoInstant(id)
    if classID ~= RECIPE_CLASS then return end
    local p = ParseRecipe(tt, id, data)
    if not p then return end
    -- Also when the tooltip has since got the link to what it makes, or the game a name.
    if ReadNames() or id ~= lastId or ns.version ~= lastVer or p.made ~= lastMade then
        lastId, lastVer, lastMade = id, ns.version, p.made
        BuildRows(p)
    end
    if rows == 0 then return end
    tt:AddLine(" ")
    tt:AddLine(p.prof .. " (" .. p.req .. ")", 1, 0.82, 0)
    local chars = ns.db.chars
    for i = 1, rows do
        local key = rowKey[i]
        tt:AddDoubleLine(ns.ListName(key, chars[key]), rowText[i], 1, 1, 1, 1, 1, 1)
    end
end

---------------------------------------------------------------------------
-- Character order for the item tooltips below: you first, then by name. Rebuilt only
-- when recipes, skills or settings change (ns.craftVersion).
---------------------------------------------------------------------------
local order, orderVer = {}, nil

local function Order()
    if orderVer == ns.craftVersion then return order end
    orderVer = ns.craftVersion
    wipe(order)
    for key, c in pairs(ns.db.chars) do
        if key ~= ns.charKey and not ns.TipHidden(c) then order[#order + 1] = key end
    end
    sort(order)
    table.insert(order, 1, ns.charKey)
    return order
end

---------------------------------------------------------------------------
-- "Can craft" on item tooltips
---------------------------------------------------------------------------
-- Everyone who can make the hovered item, looked up directly (one table lookup per
-- character and profession, ~0.1 us), with only the last item's lines kept. An index of
-- every craftable item was slower overall: it cost ~14 us and ~20 KB of garbage each
-- time any skill changed.
local lastCraft, lastCraftId, lastCraftVer = false, nil, nil

local function FindCrafters(id)
    local chars, skillups = ns.db.chars, ns.SkillupsOn()
    local list = false
    for _, key in ipairs(Order()) do
        local c = chars[key]
        if c and c.crafts then
            for prof, items in pairs(c.crafts) do
                if items[id] then
                    -- 0.2.x filed some items under other professions too (as true): the
                    -- entry holding the recipe's name is the one it's made with.
                    prof = ns.CraftProf(c.crafts, prof, id)
                    local lname = c.crafts[prof][id]
                    local text = ns.ListName(key, c)
                    -- Saves from before 0.3.0 hold true here, so the grey point is unknown.
                    local grey = skillups and type(lname) == "string" and ns.RecipeGrey(prof, lname)
                    local skill = grey and SkillFor(c, prof)
                    if skill and skill < grey then text = text .. LIGHT .. " · " .. L["skill-ups to %s"]:format(grey) .. "|r" end
                    list = list or {}
                    list[#list + 1] = "  " .. text
                    break -- once per character, even if two professions make it
                end
            end
        end
    end
    return list
end

-- A heading, then one character per line, so the tooltip never gets wide.
function ns.AddCraftLines(tt, id)
    if id ~= lastCraftId or lastCraftVer ~= ns.craftVersion then
        lastCraftId, lastCraftVer, lastCraft = id, ns.craftVersion, FindCrafters(id)
    end
    local list = lastCraft
    if not list then return end
    tt:AddLine(" ")
    tt:AddLine(L["Can craft"], 1, 0.82, 0)
    for i = 1, #list do tt:AddLine(list[i], 1, 1, 1) end
end

-- recipeInfo entries no character knows under that profession: after /af delete, and
-- after each profession scan (which also clears strays saved by 0.2.x under professions
-- nobody has opened since).
function ns.PruneRecipeInfo()
    local info = ns.db.recipeInfo
    if not info then return end
    for prof, recipes in pairs(info) do
        for lname in pairs(recipes) do
            local known = false
            for _, c in pairs(ns.db.chars) do
                if c.recipes and c.recipes[prof] and c.recipes[prof][lname] then known = true break end
            end
            if not known then recipes[lname] = nil end
        end
    end
end

---------------------------------------------------------------------------
-- "Skill-ups" on reagent tooltips
---------------------------------------------------------------------------
-- For the hovered item: the known recipes that use it and still give their character a
-- skill-up, as { recipe, who, recipe, who, ..., n = lines, more = "+N more" } (false if
-- none). Each character shows their 2 recipes with the most skill-ups left (grey point
-- minus skill); you come first, then the others by their best recipe, up to 6 lines.
-- Found by searching the known recipes' reagent strings (about 0.02 ms), so there's no
-- index in memory; only the last item's result is kept, which covers the tooltip
-- refreshing while you hover.
local lastUse, lastUseId, usesVer = false, nil, nil

-- More skill-ups left first; the same number, by recipe name.
local function Better(left, name, otherLeft, otherName)
    return left > otherLeft or (left == otherLeft and name < otherName)
end

local function ByBest(a, b)
    if a.best ~= b.best then return a.best > b.best end
    return a.key < b.key
end

local function FindUses(id)
    local info, chars = ns.db.recipeInfo, ns.db.chars
    local needle = "," .. id .. ":"
    local blocks, total = nil, 0
    for _, key in ipairs(Order()) do
        local c = chars[key]
        if c and c.recipes then
            -- This character's two best recipes: left (skill-ups left), name, grey.
            local l1, n1, g1, l2, n2, g2
            for prof, known in pairs(c.recipes) do
                local skill = SkillFor(c, prof)
                local recipes = info[prof]
                if skill and recipes then
                    for lname in pairs(known) do
                        local v = recipes[lname]
                        if type(v) == "string" and v:find(needle, 1, true) then
                            local grey, name = ParseInfo(v)
                            if grey and skill < grey then
                                total = total + 1
                                local left = grey - skill
                                if not l1 or Better(left, name, l1, n1) then
                                    l2, n2, g2 = l1, n1, g1
                                    l1, n1, g1 = left, name, grey
                                elseif not l2 or Better(left, name, l2, n2) then
                                    l2, n2, g2 = left, name, grey
                                end
                            end
                        end
                    end
                end
            end
            if l1 then
                local who = ns.ListShortName(key, c) .. LIGHT .. " · "
                local block = { key = key, best = l1, "  " .. n1, who .. L["to %s"]:format(g1) .. "|r" }
                if l2 then block[3], block[4] = "  " .. n2, who .. L["to %s"]:format(g2) .. "|r" end
                blocks = blocks or {}
                blocks[#blocks + 1] = block
            end
        end
    end
    if not blocks then return false end
    -- You stay first; everyone else by their best recipe.
    local first = blocks[1].key == ns.charKey and 2 or 1
    if #blocks > first then
        local rest = {}
        for i = first, #blocks do rest[#rest + 1] = blocks[i] end
        sort(rest, ByBest)
        for i, block in ipairs(rest) do blocks[first + i - 1] = block end
    end
    local list = { n = 0 }
    for _, block in ipairs(blocks) do
        for i = 1, #block, 2 do
            if list.n == MAX_SKILLUP_LINES then break end
            list.n = list.n + 1
            list[list.n * 2 - 1], list[list.n * 2] = block[i], block[i + 1]
        end
    end
    if total > list.n then list.more = "  " .. L["+%d more"]:format(total - list.n) end
    return list
end

function ns.AddSkillupLines(tt, id)
    if not ns.SkillupsOn() or not ns.db.recipeInfo then return end
    if usesVer ~= ns.craftVersion then
        usesVer, lastUseId = ns.craftVersion, nil
    end
    if id ~= lastUseId then
        lastUseId, lastUse = id, FindUses(id)
    end
    local list = lastUse
    if not list then return end
    tt:AddLine(" ")
    tt:AddLine(L["Skill-ups"], 1, 0.82, 0)
    for i = 1, list.n do
        tt:AddDoubleLine(list[i * 2 - 1], list[i * 2], 1, 1, 1, 1, 1, 1)
    end
    if list.more then tt:AddLine(list.more, 0.75, 0.75, 0.75) end
end
