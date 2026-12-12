-- Alts Forever talents: which talent tab each character has most points in (their spec,
-- used to pick the stats that matter for upgrades), and each character's Legacy: their
-- rank in Well Rested (faster rested XP and a higher cap, for the rested estimate) and
-- the Legacy points they have left to spend.
--
-- Forever's talents run on retail's trait system (checked in game 2026-10-05):
--  * Class talents are the trait config of type CamelotCombat (4), named after the class,
--    with one tree for all three tabs: no sub-trees and one point pool. The tabs sit side
--    by side, so a talent's tab comes from its column (posX): columns are 600 apart within
--    a tab and about 2200 apart between tabs. One hunter talent (Lightning Reflexes) sits
--    at 102800, past every other column, apparently a slip for 10280, so anything right of
--    the third group counts as the third tab. Left to right is Classic's tab order.
--  * The Legacy trees are the config of type Generic (3). Points are earned by the account
--    but each character spends them separately (Blizzard), up to a cap (16 at launch). The
--    trees share one currency (4225); GetTreeCurrencyInfo gives this character's unspent
--    points (quantity) and spent ones (checked in game 2026-10-12: 13 and 3, cap 16).
-- Read on entering the world and whenever a trait config changes; not a hot path.
local _, ns = ...
if ns.disabled then return end -- another copy of Alts Forever is running (Core.lua)

local L = ns.L

local ipairs, pairs, pcall, sort, type = ipairs, pairs, pcall, table.sort, type
local issecretvalue = issecretvalue or function() return false end

local CLASS_CONFIG, LEGACY_CONFIG = 4, 3
local TAB_GAP = 1500   -- a jump in posX bigger than this starts the next tab
-- Legacy's Well Rested (Adventure tree, 5 ranks): its trait node (tree 1188, spell
-- 1225478; checked in game 2026-10-05).
ns.WELL_RESTED_NODE = 110301
ns.WELL_RESTED_SPELL = 1225478

local function Plain(v)
    if not issecretvalue(v) and v ~= nil then return v end
end

local function ConfigType(name, fallback)
    local t = Enum.TraitConfigType
    return t and t[name] or fallback
end

-- The first config of a type, if the trait system knows any.
local function Config(kind)
    local T = C_Traits
    if not (T and T.GetConfigsByType) then return nil end
    local ok, list = pcall(T.GetConfigsByType, kind)
    return ok and type(list) == "table" and Plain(list[1]) or nil
end

-- Points per tab from a list of { posX, rank }: tabs are the groups of columns.
function ns.TabPoints(nodes)
    local xs, seen = {}, {}
    for _, n in ipairs(nodes) do
        if not seen[n[1]] then
            seen[n[1]] = true
            xs[#xs + 1] = n[1]
        end
    end
    sort(xs)
    local tabOf, tab = {}, 1
    for i, x in ipairs(xs) do
        if i > 1 and x - xs[i - 1] > TAB_GAP then tab = tab + 1 end
        tabOf[x] = tab > 3 and 3 or tab
    end
    local points = { 0, 0, 0 }
    for _, n in ipairs(nodes) do
        local t = tabOf[n[1]]
        points[t] = points[t] + n[2]
    end
    return points, tabOf
end

-- Each tab's name and icon, in the player's language, as Forever's talent window heads them
-- (Blizzard_PlayerSpells Camelot ClassTalentsFrame RefreshTreeHeaders:
-- C_Traits.GetGroupDisplayInfoByTreeID gives each tab's group, name and icon). A tab's group
-- is matched to our tab by its talents (each node's groupIDs), so nothing hangs on the order
-- the game lists them in. Kept account-wide per class (db.specArt[CLASS] = { "name;icon" x3 }),
-- as the game lists only the logged-in class's tree: other classes' names come once one of
-- them logs in (a player's request for spec columns, 2026-12-07).
function ns.LearnSpecArt(class, tree, nodes, tabOf, groups)
    local T = C_Traits
    if type(class) ~= "string" or not (T and T.GetGroupDisplayInfoByTreeID) then return end
    local ok, infos = pcall(T.GetGroupDisplayInfoByTreeID, tree)
    if not ok or type(infos) ~= "table" then return end
    local votes = {}
    for i, ids in pairs(groups) do
        local tab = tabOf[nodes[i][1]]
        for _, id in ipairs(ids) do
            id = Plain(id)
            if id then
                local v = votes[id] or { 0, 0, 0 }
                votes[id] = v
                v[tab] = v[tab] + 1
            end
        end
    end
    local art
    for _, d in ipairs(infos) do
        local id = type(d) == "table" and Plain(d.groupID)
        local name, icon = id and Plain(d.displayName), id and Plain(d.icon)
        local v = id and votes[id]
        if v and type(name) == "string" and name ~= "" then
            local best = 1
            for t = 2, 3 do
                if v[t] > v[best] then best = t end
            end
            art = art or {}
            if v[best] > 0 and not art[best] then
                art[best] = (name:gsub(";", ",")) .. ";" .. (type(icon) == "number" and icon or "")
            end
        end
    end
    if not art then return end
    local db = ns.db
    db.specArt = db.specArt or {}
    local known = db.specArt[class] or {}
    db.specArt[class] = known
    for t = 1, 3 do
        if art[t] then known[t] = art[t] end
    end
end

-- A spec's name and icon (file ID) for a class, or nil if no character of that class has
-- logged in since spec names were kept.
function ns.SpecArt(class, tab)
    local known = ns.db.specArt and class and ns.db.specArt[class]
    local s = known and tab and known[tab]
    if not s then return nil end
    local name, icon = s:match("^(.-);(.*)$")
    return name, tonumber(icon)
end

---------------------------------------------------------------------------
-- The Talents page (TalentSheet.lua): each character's points and each class's tree.
-- A tree can only be read while a character of its class is logged in, so its layout is
-- kept account-wide per class (db.talentTrees[CLASS] = one string, a talent per ";":
-- "node,tab,column,row,max rank,spell,icon,arrows to/to"), learnt at every login, and each
-- character keeps the points they spent per spec group (c.talents[group] = "node:rank,...",
-- talents with points only). Owner approved both, 2026-12-07 (a player asked for specs).
---------------------------------------------------------------------------
local DEFAULT_STEP = 600 -- between two columns or rows of talents (posX/posY)
local MAX_COL, MAX_ROW = 6, 15

-- The smallest gap between two different values: the grid's step.
local function Step(values)
    sort(values)
    local step
    for i = 2, #values do
        local d = values[i] - values[i - 1]
        if d > 50 and (not step or d < step) then step = d end
    end
    return step or DEFAULT_STEP
end

local function Round(v) return math.floor(v + 0.5) end

-- A talent's spell and icon: its entry's definition, as the game's talent buttons find them.
local function SpellOf(T, config, node)
    local entry = Plain(node.activeEntry)
    entry = type(entry) == "table" and Plain(entry.entryID) or nil
    if type(entry) ~= "number" then
        local ids = Plain(node.entryIDs)
        entry = type(ids) == "table" and Plain(ids[1]) or nil
    end
    if type(entry) ~= "number" or not (T.GetEntryInfo and T.GetDefinitionInfo) then return nil end
    local ok, e = pcall(T.GetEntryInfo, config, entry)
    local def = ok and type(e) == "table" and Plain(e.definitionID)
    if type(def) ~= "number" then return nil end
    local found, d = pcall(T.GetDefinitionInfo, def)
    if not found or type(d) ~= "table" then return nil end
    local spell, icon = Plain(d.spellID), Plain(d.overrideIcon)
    if type(spell) ~= "number" then spell = nil end
    if type(icon) ~= "number" and spell and C_Spell and C_Spell.GetSpellTexture then
        local got, tex = pcall(C_Spell.GetSpellTexture, spell)
        icon = got and Plain(tex) or nil
    end
    return spell, type(icon) == "number" and icon or nil
end

-- infos[i] = { node ID, node info } for nodes[i] (TabPoints' { posX, rank }). Columns count
-- from each tab's leftmost talent, rows from the tree's top one.
function ns.LearnTalentLayout(class, config, nodes, tabOf, infos)
    local T = C_Traits
    if type(class) ~= "string" then return end
    local left, xs, ys, minY, keep = {}, { {}, {}, {} }, {}, nil, {}
    for i, n in ipairs(nodes) do
        local e = infos[i]
        local node = e and e[2]
        local y = node and Plain(node.posY)
        if node and Plain(node.isVisible) ~= false and type(y) == "number" and type(e[1]) == "number" then
            local t = tabOf[n[1]]
            keep[#keep + 1] = i
            if not left[t] or n[1] < left[t] then left[t] = n[1] end
            xs[t][#xs[t] + 1] = n[1]
            ys[#ys + 1] = y
            if not minY or y < minY then minY = y end
        end
    end
    if #keep == 0 then return end
    local stepX, stepY = math.min(Step(xs[1]), Step(xs[2]), Step(xs[3])), Step(ys)
    local out = {}
    for _, i in ipairs(keep) do
        local id, node = infos[i][1], infos[i][2]
        local x = nodes[i][1]
        local t = tabOf[x]
        local col = Round((x - left[t]) / stepX)
        if col > MAX_COL then
            -- Lightning Reflexes' slip (102800 for 10280, see the top): a tenth of it if that fits.
            local fixed = Round((x / 10 - left[t]) / stepX)
            col = (fixed >= 0 and fixed <= MAX_COL) and fixed or MAX_COL
        end
        local row = math.min(MAX_ROW, Round((Plain(node.posY) - minY) / stepY))
        local most = Plain(node.maxRanks)
        local spell, icon = SpellOf(T, config, node)
        local to = {}
        local edges = Plain(node.visibleEdges)
        if type(edges) == "table" then
            for _, edge in ipairs(edges) do
                local target = type(edge) == "table" and Plain(edge.targetNode)
                if type(target) == "number" then to[#to + 1] = target end
            end
        end
        out[#out + 1] = table.concat({ id, t, col, row, type(most) == "number" and most > 0 and most or 1,
            spell or 0, icon or 0, table.concat(to, "/") }, ",")
    end
    local db = ns.db
    db.talentTrees = db.talentTrees or {}
    db.talentTrees[class] = table.concat(out, ";")
end

-- A class's tree: { nodes = { { id, tab, col, row, max, spell, icon, edges } }, byId,
-- cols = { last column per tab }, rows = last row }, or nil if no character of the class
-- has logged in since trees were kept. Worked out again only when the saved string changes.
local layouts = {}
function ns.TalentLayout(class)
    local trees = ns.db.talentTrees
    local s = type(class) == "string" and trees and trees[class]
    if type(s) ~= "string" or s == "" then return nil end
    local cached = layouts[class]
    if cached and cached.s == s then return cached.layout end
    local nodes, byId, cols, rows = {}, {}, { 0, 0, 0 }, 0
    for part in s:gmatch("[^;]+") do
        local id, t, col, row, most, spell, icon, edges =
            part:match("^(%d+),(%d),(%d+),(%d+),(%d+),(%d+),(%d+),([%d/]*)$")
        id, t = tonumber(id), tonumber(t)
        if id and t and t >= 1 and t <= 3 then
            local n = { id = id, tab = t, col = tonumber(col), row = tonumber(row),
                max = math.max(1, tonumber(most)), spell = tonumber(spell), icon = tonumber(icon), edges = {} }
            if n.spell == 0 then n.spell = nil end
            if n.icon == 0 then n.icon = nil end
            for target in edges:gmatch("%d+") do n.edges[#n.edges + 1] = tonumber(target) end
            nodes[#nodes + 1] = n
            byId[id] = n
            if n.col > cols[t] then cols[t] = n.col end
            if n.row > rows then rows = n.row end
        end
    end
    if #nodes == 0 then return nil end
    local layout = { nodes = nodes, byId = byId, cols = cols, rows = rows }
    layouts[class] = { s = s, layout = layout }
    return layout
end

-- A character's points in one spec group ({ [node] = rank }), or nil if never read.
local rankCache = setmetatable({}, { __mode = "k" })
function ns.TalentRanks(c, group)
    local s = c and type(c.talents) == "table" and c.talents[group]
    if type(s) ~= "string" then return nil end
    local per = rankCache[c]
    if not per then
        per = {}
        rankCache[c] = per
    end
    local hit = per[group]
    if hit and hit.s == s then return hit.ranks end
    local ranks = {}
    for id, r in s:gmatch("(%d+):(%d+)") do ranks[tonumber(id)] = tonumber(r) end
    per[group] = { s = s, ranks = ranks }
    return ranks
end

-- 2 once a second spec group is known (read, or seen in the Spec column), else 1.
function ns.TalentGroupCount(c)
    if (type(c.talents) == "table" and c.talents[2]) or c.spec2 ~= nil then return 2 end
    return 1
end

-- Points spent per tab.
function ns.TalentSpent(layout, ranks)
    local spent = { 0, 0, 0 }
    for _, n in ipairs(layout.nodes) do
        local r = ranks[n.id]
        if r then spent[n.tab] = spent[n.tab] + r end
    end
    return spent
end

-- The tab with the most points, or nil with none spent or on a tie for the most. From the
-- first point: until 1.16.0 it waited for 10, so a level 15 druid with 6 points in
-- Restoration was still judged as Feral, the class default (a player's report, 2026-12-05).
function ns.SpecFromPoints(points)
    local best, total, tie = 1, 0, false
    for t = 1, 3 do
        total = total + points[t]
        if t > 1 then
            if points[t] > points[best] then best, tie = t, false
            elseif points[t] == points[best] then tie = true end
        end
    end
    if total == 0 or tie then return nil end
    return best
end

-- The spec a talent config's points give (1-3, or nil for none yet), whether the talents
-- could be read at all, and the points as c.talents keeps them. With `learn` (a class),
-- each tab's name and icon and the tree's layout are kept.
local function SpecOf(config, learn)
    local T = C_Traits
    local ok, info = pcall(T.GetConfigInfo, config)
    local tree = ok and type(info) == "table" and type(info.treeIDs) == "table" and Plain(info.treeIDs[1])
    if not tree then return nil, false end
    local nodes, groups, ranks, infos = {}, nil, {}, learn and {} or nil
    for _, id in ipairs(T.GetTreeNodes(tree) or {}) do
        local node = T.GetNodeInfo(config, id)
        local x, rank = node and Plain(node.posX), node and Plain(node.currentRank)
        -- The inspect probe counted ranksPurchased; whichever is filled in.
        local bought = node and Plain(node.ranksPurchased)
        if type(bought) == "number" and (type(rank) ~= "number" or bought > rank) then rank = bought end
        if x and rank then
            nodes[#nodes + 1] = { x, rank }
            if type(id) == "number" and type(rank) == "number" and rank > 0 then ranks[#ranks + 1] = id .. ":" .. rank end
            if infos then infos[#nodes] = { id, node } end
            local ids = learn and Plain(node.groupIDs)
            if type(ids) == "table" then
                groups = groups or {}
                groups[#nodes] = ids
            end
        end
    end
    if #nodes == 0 then return nil, false end
    local points, tabOf = ns.TabPoints(nodes)
    if groups then ns.LearnSpecArt(learn, tree, nodes, tabOf, groups) end
    if infos then ns.LearnTalentLayout(learn, config, nodes, tabOf, infos) end
    return ns.SpecFromPoints(points), true, table.concat(ranks, ",")
end

-- The spec of the player being inspected, once the game has their talents: the same
-- trait calls under the inspect config (checked in game 2026-11-11 on another class: config
-- -1, type 4, its own tree 1100 with 51 nodes, 12 points read). Second value false if
-- their talents can't be read (yet).
function ns.InspectSpec()
    local T = C_Traits
    if not (T and T.GetConfigInfo and T.HasValidInspectData) then return nil, false end
    local ok, valid = pcall(T.HasValidInspectData)
    if not ok or issecretvalue(valid) or not valid then return nil, false end
    local consts = Constants and Constants.TraitConsts
    return SpecOf(consts and Plain(consts.INSPECT_TRAIT_CONFIG_ID) or -1)
end

-- The class talents in use: the active spec group's config, as Forever's talent window
-- finds it (Blizzard_PlayerSpells Camelot ClassTalentsFrame: GetActiveSpecGroup, then
-- GetCombatConfigIDForSpecGroup). With dual spec there is a config per group, and the
-- first of GetConfigsByType's list is not always the one in use: until 1.16.1 we read
-- only that, so a druid switched to Restoration stayed Feral (a player's report,
-- 2026-12-07). Falls back to the first config if the game can't say.
local function GroupConfig(group)
    local SI = C_SpecializationInfo
    if not (SI and SI.GetCombatConfigIDForSpecGroup) then return nil end
    local ok, config = pcall(SI.GetCombatConfigIDForSpecGroup, group)
    config = ok and Plain(config)
    return type(config) == "number" and config or nil
end

-- The config in use and its spec group (nil when the game can't say).
local function ActiveCombatConfig()
    local SI = C_SpecializationInfo
    if SI and SI.GetActiveSpecGroup then
        local ok, group = pcall(SI.GetActiveSpecGroup)
        group = ok and Plain(group)
        if type(group) == "number" then
            local config = GroupConfig(group)
            if config then return config, group end
        end
    end
    return Config(ConfigType("CamelotCombat", CLASS_CONFIG)), nil
end

-- c.spec1 / c.spec2 = each spec group's tab with most points (0 = none spent or a tie;
-- spec2 nil until dual spec is unlocked, GetNumSpecGroups() > 1) and c.specGroup = the group
-- in use, for the overview's Spec column. A group whose talents can't be read keeps its last
-- reading.
local function SetRanks(c, group, ranks)
    c.talents = c.talents or {}
    c.talents[group] = ranks
end

local function ScanGroups(c, active, spec, ranks)
    local ok, n = pcall(GetNumSpecGroups)
    n = ok and Plain(n)
    if type(n) ~= "number" then return SetRanks(c, active, ranks) end
    c.specGroup = active
    for g = 1, 2 do
        local field = g == 1 and "spec1" or "spec2"
        if g > n then
            c[field] = nil
            if c.talents then c.talents[g] = nil end
        elseif g == active then
            c[field] = spec or 0
            SetRanks(c, g, ranks)
        else
            local config = GroupConfig(g)
            local s, read, r
            if config then s, read, r = SpecOf(config) end
            if read then
                c[field] = s or 0
                SetRanks(c, g, r)
            end
        end
    end
end

-- What the Talents page shows of a character: both groups' points and the one in use (a
-- switch alone changes only that: Codex review 2026-12-09).
local function TalentsKey(c)
    local t = c.talents
    return (t and ((t[1] or "") .. "|" .. (t[2] or "")) or "") .. "|" .. (c.specGroup or 0)
end

-- c.spec = the tab with most points (1-3) in the talents in use, or nil; c.spec1, c.spec2 and
-- c.specGroup as ScanGroups. Left alone if talents can't be read.
function ns.ScanTalents(c)
    local config, group = ActiveCombatConfig()
    if not config then return end
    local spec, read, ranks = SpecOf(config, c.class)
    if not read then return end
    local before = (c.spec or 0) * 100 + (c.spec1 or 9) * 10 + (c.spec2 or 9) + (c.specGroup or 0) * 1000
    local talentsBefore = TalentsKey(c)
    if group then ScanGroups(c, group, spec, ranks) else SetRanks(c, 1, ranks) end
    if TalentsKey(c) ~= talentsBefore and ns.CharacterWindowShown and ns.CharacterWindowShown() == "talents" then
        ns.CharacterWindowChanged()
    end
    local changed = spec ~= c.spec
    c.spec = spec
    if changed and ns.UpgradesChanged then ns.UpgradesChanged() end
    local after = (c.spec or 0) * 100 + (c.spec1 or 9) * 10 + (c.spec2 or 9) + (c.specGroup or 0) * 1000
    if after ~= before and ns.RefreshOverview then ns.RefreshOverview() end
end

-- The Spec column's cell: an icon per spec group (the one not in use dimmed), "-" for a
-- group with no points spent, "?" for a spec whose name no character of that class has
-- read yet. Characters not logged in since dual spec was read show their one spec.
local DIM = ":110:110:110"
local function SpecIcon(c, tab, dim)
    if not tab or tab == 0 then return "|cff808080-|r" end
    local name, icon = ns.SpecArt(c.class, tab)
    if not icon then return "|cff808080?|r" end
    return ("|T%d:16:16:0:0:64:64:5:59:5:59%s|t"):format(icon, dim and DIM or "")
end

function ns.SpecCell(c)
    local s1, s2, active = c.spec1, c.spec2, c.specGroup
    if s1 == nil and s2 == nil then
        if not c.spec then return "" end
        return SpecIcon(c, c.spec, false)
    end
    if s2 == nil then return SpecIcon(c, s1, false) end
    return SpecIcon(c, s1, active == 2) .. " " .. SpecIcon(c, s2, active == 1)
end

-- The Spec cell's tooltip lines: { label, value } per group.
function ns.SpecLines(c)
    local function Name(tab)
        if not tab or tab == 0 then return L["No talents chosen"] end
        return (ns.SpecArt(c.class, tab)) or L["Not known yet: log in on a character of this class"]
    end
    local out = {}
    local s1, s2 = c.spec1, c.spec2
    if s1 == nil and s2 == nil then
        if c.spec then out[1] = { L["Spec"], Name(c.spec) } end
        return out
    end
    local primary, secondary = DUAL_SPEC_PRIMARY or L["Primary"], DUAL_SPEC_SECONDARY or L["Secondary"]
    out[1] = { primary, Name(s1) .. ((s2 ~= nil and c.specGroup == 1) and (" " .. L["(active)"]) or "") }
    if s2 ~= nil then
        out[2] = { secondary, Name(s2) .. (c.specGroup == 2 and (" " .. L["(active)"]) or "") }
    end
    return out
end

-- c.wellRested = this character's Well Rested rank (0-5); c.legacySpent = the Legacy points
-- it has spent; db.legacyPool = the points each character can spend in all (the account's
-- earned points, up to the cap). The pool never shrinks: points aren't taken away, and a
-- reading made before the client has the data mustn't lower it. Left alone if unreadable.
-- Returns true if the pool grew (a point was earned).
function ns.ScanLegacy(c, db)
    local T = C_Traits
    local node = ns.WELL_RESTED_NODE
    local config = node and Config(ConfigType("Generic", LEGACY_CONFIG))
    if not config then return end
    local info = T.GetNodeInfo(config, node)
    local rank = info and Plain(info.ID) == node and Plain(info.currentRank)
    if type(rank) == "number" then c.wellRested = rank end
    -- The points are the first currency any of the trees reports: the first of the four
    -- trees (1118) has none, the other three share it (checked in game 2026-10-12).
    local cinfo = T.GetConfigInfo and T.GetConfigInfo(config)
    local trees = cinfo and type(cinfo.treeIDs) == "table" and cinfo.treeIDs
    if not (trees and T.GetTreeCurrencyInfo) then return end
    local left, spent
    for _, tree in ipairs(trees) do
        local ok, list = pcall(T.GetTreeCurrencyInfo, config, Plain(tree), false)
        local cur = ok and type(list) == "table" and list[1]
        if type(cur) == "table" then
            left, spent = Plain(cur.quantity), Plain(cur.spent)
            if type(left) == "number" and type(spent) == "number" then break end
        end
    end
    if type(left) ~= "number" or type(spent) ~= "number" then return end
    c.legacySpent = spent
    local pool, old = left + spent, db.legacyPool
    if old and pool <= old then return end
    db.legacyPool = pool
    return old ~= nil
end

-- Legacy points a character has left to spend, or nil if never read. For a character
-- that's logged out it counts the points the account has earned since.
function ns.LegacyUnspent(c)
    local pool, spent = ns.db.legacyPool, c.legacySpent
    if not (pool and spent) then return nil end
    return pool > spent and pool - spent or 0
end

-- Well Rested's rank for the rested estimate: the character's own, else the account-wide
-- value saved before 0.11.0 (read from whoever logged out last), else none.
function ns.WellRestedRank(c)
    return c.wellRested or ns.db.wellRested or 0
end

-- Well Rested's name in the player's language (the Legacy talent's spell).
function ns.WellRestedName()
    local name = C_Spell and C_Spell.GetSpellName and C_Spell.GetSpellName(ns.WELL_RESTED_SPELL)
    if not issecretvalue(name) and type(name) == "string" and name ~= "" then return name end
    return L["Well Rested"]
end

---------------------------------------------------------------------------
-- Reminders in chat: when this character has Legacy points to spend, and when a point is
-- earned. On unless turned off (db.legacyRemindOff).
---------------------------------------------------------------------------
function ns.LegacyRemindersOn() return not ns.db.legacyRemindOff end

function ns.SetLegacyReminders(on)
    ns.db.legacyRemindOff = not on or nil
end

-- At login: this character's unspent points, if any.
function ns.RemindLegacy(c)
    local n = ns.LegacyUnspent(c)
    if not (n and n > 0 and ns.LegacyRemindersOn()) then return false end
    ns.Print((n == 1 and L["You have %d Legacy point to spend on this character."]
        or L["You have %d Legacy points to spend on this character."]):format(n))
    return true
end

-- A point earned: how many characters now have points to spend.
function ns.AnnounceLegacyPoint()
    if not ns.LegacyRemindersOn() then return end
    local count = 0
    for _, c in pairs(ns.db.chars) do
        local n = ns.LegacyUnspent(c)
        if n and n > 0 then count = count + 1 end
    end
    ns.Print(L["Legacy point earned! %d of your characters can spend it (/af legacy lists them)."]:format(count))
end

-- /af legacy: everyone's unspent points and Well Rested rank, most to spend first.
function ns.LegacyLines()
    local list, chars = {}, ns.db.chars
    for key, c in pairs(chars) do
        if ns.LegacyUnspent(c) or c.wellRested then list[#list + 1] = key end
    end
    sort(list, function(a, b)
        local na, nb = ns.LegacyUnspent(chars[a]) or -1, ns.LegacyUnspent(chars[b]) or -1
        if na ~= nb then return na > nb end
        return a < b
    end)
    local wr = ns.WellRestedName()
    for i, key in ipairs(list) do
        local c = chars[key]
        local n = ns.LegacyUnspent(c)
        local parts = {}
        if n then parts[#parts + 1] = n > 0 and ("|cffff8000" .. L["%d to spend"]:format(n) .. "|r") or L["all spent"] end
        if c.wellRested then parts[#parts + 1] = wr .. " " .. c.wellRested .. "/5" end
        list[i] = ns.ColoredName(key, c) .. ": " .. table.concat(parts, " · ")
    end
    return list
end

---------------------------------------------------------------------------
-- Respecs (owner's request 2026-12-10, stored data approved): class talents and Legacy are
-- both reset at a class trainer. Choosing a reset there sends CONFIRM_TALENT_WIPE (price in
-- copper, kind) before the game's "are you sure" box; accepting it calls ConfirmTalentWipe()
-- (Blizzard_StaticPopup_Game GameDialogDefs, forever branch). Nothing tells the price away
-- from the trainer, so a price is the trainer's latest, or for Legacy worked out from it.
---------------------------------------------------------------------------
-- The event's kind: 1 = class talents, 5 = Legacy (owner's probe 2026-12-10: 5g and 10g).
local RESPEC_KINDS = { [1] = "talents", [5] = "legacy" }
ns.RESPEC_KINDS = RESPEC_KINDS
-- Reset prices in gold, step by step: one step up per reset, one step down every 7 days,
-- counted here from the last reset. Unconfirmed in game.
-- Class talents: 1g, 5g, 10g reported by players on live (and the owner's hunter, 2026-12-11);
-- past that 5g more each time up to 50g, as Classic, assumed. A drop "only once per week"
-- (Blizzard, October interview, via iggm.com), a step about 7 days after the last reset
-- (player reports, via dtgre.com). The beta's hourly drop didn't reach live.
-- Legacy: datamined by zockify.com, only 10g and 20g reported by players; a step lower every
-- 7 days (zockify, and the owner, 2026-12-10).
local STEPS = {
    talents = { 1, 5, 10, 15, 20, 25, 30, 35, 40, 45, 50 },
    legacy = { 10, 20, 40, 100, 150, 200, 250, 300, 350, 425, 500 },
}
local WEEK = 7 * 86400
local floor, max, min = math.floor, math.max, math.min

local function Duration(seconds)
    local d, h = floor(seconds / 86400), floor(seconds % 86400 / 3600)
    if d > 0 then return L["%dd %dh"]:format(d, h) end
    return L["%dh"]:format(max(h, 1))
end

local function Ago(seconds)
    if seconds < 3600 then return L["just now"] end
    return ns.FormatAgo(seconds)
end

-- c.respecs[kind] = "count,copper,last,quote,quoteAt,paid": resets paid, the copper paid for
-- them, when the last was paid, the trainer's latest price, when it was asked (0 = never), and
-- 1 if that price is the one paid last, 0 if it's newer (a flag, not the times, which are whole
-- seconds: a price asked in the second of a reset is still newer; Codex review 2026-12-12).
-- Without the flag (dev builds before it) it's worked out from the times. Returns a fresh table
-- (not a hot path), or nil if none.
function ns.RespecRecord(c, kind)
    local s = c.respecs and c.respecs[kind]
    if type(s) ~= "string" then return nil end
    local n, copper, last, quote, quoteAt, paid = s:match("^(%d+),(%d+),(%d+),(%d+),(%d+),?([01]?)$")
    if not n then return nil end
    last, quoteAt = tonumber(last), tonumber(quoteAt)
    if paid == "" then paid = last > 0 and last >= quoteAt else paid = paid == "1" end
    return { count = tonumber(n), copper = tonumber(copper), last = last,
        quote = tonumber(quote), quoteAt = quoteAt, paid = paid }
end

local function StoreRespec(c, kind, r)
    c.respecs = c.respecs or {}
    c.respecs[kind] = ("%d,%d,%d,%d,%d,%d"):format(r.count, r.copper, r.last, r.quote, r.quoteAt,
        r.paid and 1 or 0)
end

local function NoRespecs() return { count = 0, copper = 0, last = 0, quote = 0, quoteAt = 0, paid = false } end

-- The trainer offered a reset at this price.
function ns.RespecQuoted(c, kind, cost, now)
    local r = ns.RespecRecord(c, kind) or NoRespecs()
    r.quote, r.quoteAt, r.paid = cost, now, false
    StoreRespec(c, kind, r)
end

-- A reset was paid for: its price is the latest one, and the one paid.
function ns.RespecPaid(c, kind, cost, now)
    local r = ns.RespecRecord(c, kind) or NoRespecs()
    r.count, r.copper, r.last = r.count + 1, r.copper + cost, now
    r.quote, r.quoteAt, r.paid = cost, now, true
    StoreRespec(c, kind, r)
end

local function StepOf(steps, copper)
    for i, g in ipairs(steps) do
        if g * 10000 == copper then return i end
    end
end

-- The next reset's price: copper, true if worked out (not the trainer's own price this week),
-- and when it next drops a step and to what (nil at the lowest step, or with no reset seen
-- here: a price asked alone doesn't say when the last reset was). nil when not known: never
-- asked, or paid a price that isn't on the list.
function ns.RespecPrice(c, kind, now)
    local r = ns.RespecRecord(c, kind)
    if not r or (r.quoteAt == 0 and r.last == 0) then return nil end
    local steps = STEPS[kind]
    local paidLast = r.paid
    local step = steps and StepOf(steps, r.quote)
    if not step then
        if paidLast then return nil end
        return r.quote, false
    end
    -- The clock runs from the last reset (else from the price asked).
    local anchor = r.last > 0 and r.last or r.quoteAt
    local weeks = max(0, floor((now - anchor) / WEEK))
    local drops
    if paidLast then
        step, drops = min(step + 1, #steps), weeks
    else
        drops = weeks - max(0, floor((r.quoteAt - anchor) / WEEK))
    end
    step = max(1, step - drops)
    local dropAt, dropTo
    if step > 1 and r.last > 0 then dropAt, dropTo = anchor + (weeks + 1) * WEEK, steps[step - 1] * 10000 end
    if not paidLast and drops == 0 then return r.quote, false, dropAt, dropTo end
    return steps[step] * 10000, true, dropAt, dropTo
end

-- Label / value rows for tooltips: resets paid and the next price, per kind. Empty if none.
function ns.RespecLines(c, now)
    local out = {}
    for _, kind in ipairs({ "talents", "legacy" }) do
        local r = ns.RespecRecord(c, kind)
        if r then
            local legacy = kind == "legacy"
            if r.count > 0 then
                out[#out + 1] = { legacy and L["Legacy resets"] or L["Talent resets"],
                    L["%d · %s spent · last %s"]:format(r.count, ns.GoldShort(r.copper), Ago(now - r.last)) }
            end
            local price, worked, dropAt, dropTo = ns.RespecPrice(c, kind, now)
            if price then
                local text = ns.GoldShort(price)
                if worked then text = L["about %s"]:format(text) end
                if dropAt then
                    text = text .. " · " .. L["%s in %s"]:format(ns.GoldShort(dropTo), Duration(dropAt - now))
                end
                out[#out + 1] = { legacy and L["Next Legacy reset"] or L["Next talent reset"], text }
            end
        end
    end
    return out
end

local function RespecChanged()
    if ns.RefreshOverview then ns.RefreshOverview() end
    if ns.CharacterWindowChanged then ns.CharacterWindowChanged() end
end

-- The trainer's offer is remembered; accepting it counts once the gold has gone (a reset
-- the server refuses, such as for want of gold, takes none and isn't counted).
local function WatchRespecs(char)
    local pending
    ns.On("CONFIRM_TALENT_WIPE", function(cost, kind)
        pending = nil
        if issecretvalue(cost) or issecretvalue(kind) then return end
        kind = RESPEC_KINDS[kind]
        if not kind or type(cost) ~= "number" or cost < 0 then return end
        ns.RespecQuoted(char, kind, cost, time())
        pending = { kind = kind, cost = cost }
        RespecChanged()
    end)
    if type(ConfirmTalentWipe) == "function" then
        hooksecurefunc("ConfirmTalentWipe", function()
            local p = pending
            if not p then return end
            local money = GetMoney()
            if issecretvalue(money) then pending = nil return end
            if p.cost == 0 then
                pending = nil
                ns.RespecPaid(char, p.kind, 0, time())
                return RespecChanged()
            end
            p.money, p.by = money, GetTime() + 30
        end)
    end
    -- The reset is the next change to the gold, by exactly its price, within 30 s. Any other
    -- change, or an error message from the game, ends the attempt, so a refused reset followed
    -- by spending isn't taken for it (Codex review 2026-12-12); gold coming in between would
    -- miss a real one, which is the safer mistake.
    ns.On("UI_ERROR_MESSAGE", function()
        if pending and pending.money then pending = nil end
    end)
    ns.On("PLAYER_MONEY", function()
        local p = pending
        if not (p and p.money) then return end
        pending = nil
        if GetTime() > p.by then return end
        local money = GetMoney()
        if issecretvalue(money) or money ~= p.money - p.cost then return end
        ns.RespecPaid(char, p.kind, p.cost, time())
        RespecChanged()
    end)
end

function ns.StartTalents()
    local char, db = ns.char, ns.db
    local function Legacy()
        if ns.ScanLegacy(char, db) then ns.AnnounceLegacyPoint() end
        if ns.RefreshOverview then ns.RefreshOverview() end
    end
    local first = true
    ns.On("PLAYER_ENTERING_WORLD", function()
        if not first then return end
        first = false
        ns.ScanTalents(char)
        ns.ScanLegacy(char, db)
        -- Remind once the login chat has passed, reading again in case the Legacy data
        -- wasn't in yet. A point earned while logged out needs no announcement of its own.
        local function Remind()
            ns.ScanLegacy(char, db)
            ns.RemindLegacy(char)
        end
        if C_Timer and C_Timer.After then C_Timer.After(6, Remind) else Remind() end
    end)
    ns.On("TRAIT_CONFIG_UPDATED", function()
        ns.ScanTalents(char)
        Legacy()
    end)
    -- Switching between dual specs (the talent window's Activate) may fire none of the
    -- above; any of these means the talents in use may have changed.
    local function Talents() ns.ScanTalents(char) end
    ns.On("ACTIVE_TALENT_GROUP_CHANGED", Talents)
    ns.On("ACTIVE_COMBAT_CONFIG_CHANGED", Talents)
    ns.On("PLAYER_TALENT_UPDATE", Talents)
    -- Should fire when Legacy points are earned or spent (not yet seen in game).
    ns.On("TRAIT_TREE_CURRENCY_INFO_UPDATED", Legacy)
    WatchRespecs(char)
end
