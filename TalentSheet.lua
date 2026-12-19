-- Alts Forever character window: the Talents page, after Currency. Any character's class
-- talents as Forever's own talent window draws them: the three trees side by side, each
-- under its spec's name, icon and points spent, every talent at its place with its rank, and
-- the arrows between them; Primary / Secondary above for dual spec (a player asked for each
-- character's specs, and the owner for this page at the professions window's size,
-- 2026-12-07). The points and each class's tree come from Talents.lua (ns.TalentLayout,
-- ns.TalentRanks): a tree can only be read on a character of that class, so other classes'
-- trees show once one of them logs in. Hovering a talent shows the game's spell tooltip;
-- shift-click links it in chat.
local ADDON, ns = ...
if ns.disabled then return end -- another copy of Alts Forever is running (Core.lua)
local L = ns.L

local CreateFrame, GameTooltip = CreateFrame, GameTooltip
local floor, max, min, ipairs, type = math.floor, math.max, math.min, ipairs, type

local WIDTH, HEIGHT = 673, 594      -- the professions window's size (owner's pick, 2026-12-07)
local AREA_L, AREA_T, AREA_R, AREA_B = 8, -64, -8, 8 -- the trees, under the title and spec row
local TAB_W = floor((WIDTH + AREA_R - AREA_L) / 3)
local HEAD_H = 66                   -- a tree's heading, above its first row
local MAX_STEP = 52                 -- from one talent to the next, at most
local PER_TAB = 28                  -- talent buttons a tree can show (7 rows of 4 in Forever's)
local LINES_PER_TAB = 48            -- line pieces for its arrows (an L-shaped arrow takes two)
local LINE_W = 3
local QUESTION = 134400             -- INV_Misc_QuestionMark
local GOLD, GREEN, GREY = { 1, 0.82, 0 }, { 0.25, 0.9, 0.25 }, { 0.4, 0.4, 0.4 }
-- The game's square talent frames, if this client has them (retail's names; not checked on
-- Forever: without them each talent gets a plain edge in the same colour).
local RINGS = { max = "talents-node-square-yellow", some = "talents-node-square-green", none = "talents-node-square-gray" }

local function HasAtlas(name)
    return C_Texture and C_Texture.GetAtlasInfo and name and C_Texture.GetAtlasInfo(name) ~= nil
end

---------------------------------------------------------------------------
-- What a talent looks like (no UI)
---------------------------------------------------------------------------
-- "max" (every rank taken), "some" or "none".
function ns.TalentState(rank, most)
    if not rank or rank <= 0 then return "none" end
    if rank >= most then return "max" end
    return "some"
end

-- Where the trees' talents go: the step between two talents and the size of one, so the
-- widest tree and the longest fit the page.
function ns.TalentGrid(layout)
    local cols = max(layout.cols[1], layout.cols[2], layout.cols[3])
    local areaH = HEIGHT + AREA_T - AREA_B - HEAD_H - 10
    local step = min(MAX_STEP, floor((TAB_W - 16) / (cols + 1)), floor(areaH / (layout.rows + 1)))
    local size = floor(step * 0.76)
    local x0 = floor((TAB_W - (cols * step + size)) / 2)
    return step, size, x0
end

---------------------------------------------------------------------------
-- The page
---------------------------------------------------------------------------
local function TalentEnter(b)
    local n = b.node
    if not n then return end
    GameTooltip:SetOwner(b, "ANCHOR_RIGHT")
    if n.spell and GameTooltip.SetSpellByID then GameTooltip:SetSpellByID(n.spell) end
    GameTooltip:AddLine(L["Rank %d/%d"]:format(b.rank or 0, n.max), 1, 1, 1)
    GameTooltip:Show()
end

local function TalentLeave() GameTooltip:Hide() end

-- Shift-click: the talent's spell linked in chat, as the game's own talent window does.
local function TalentClick(b)
    local n = b.node
    if not (n and n.spell and IsModifiedClick and IsModifiedClick("CHATLINK")) then return end
    local get = C_Spell and C_Spell.GetSpellLink or GetSpellLink
    local link = get and get(n.spell)
    if type(link) ~= "string" or issecretvalue(link) then return end
    if not (ChatEdit_InsertLink and ChatEdit_InsertLink(link)) and ChatFrame_OpenChat then ChatFrame_OpenChat(link) end
end

local function Edge(b, layer)
    local t = b:CreateTexture(nil, "OVERLAY", nil, layer)
    t:SetColorTexture(1, 1, 1, 1)
    return t
end

local function MakeTalent(holder)
    local b = CreateFrame("Button", nil, holder)
    b.icon = b:CreateTexture(nil, "ARTWORK")
    b.icon:SetPoint("TOPLEFT", 2, -2)
    b.icon:SetPoint("BOTTOMRIGHT", -2, 2)
    b.icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
    -- Its edge: the game's frame if there is one, else four 2 px lines.
    b.ring = b:CreateTexture(nil, "OVERLAY")
    b.ring:SetPoint("CENTER")
    b.edges = { Edge(b, 1), Edge(b, 1), Edge(b, 1), Edge(b, 1) }
    b.edges[1]:SetPoint("TOPLEFT"); b.edges[1]:SetPoint("TOPRIGHT"); b.edges[1]:SetHeight(2)
    b.edges[2]:SetPoint("BOTTOMLEFT"); b.edges[2]:SetPoint("BOTTOMRIGHT"); b.edges[2]:SetHeight(2)
    b.edges[3]:SetPoint("TOPLEFT"); b.edges[3]:SetPoint("BOTTOMLEFT"); b.edges[3]:SetWidth(2)
    b.edges[4]:SetPoint("TOPRIGHT"); b.edges[4]:SetPoint("BOTTOMRIGHT"); b.edges[4]:SetWidth(2)
    -- Its rank in a small black box at the bottom right, as the game's.
    b.badge = b:CreateTexture(nil, "OVERLAY", nil, 2)
    b.badge:SetColorTexture(0, 0, 0, 0.85)
    b.badge:SetSize(14, 14)
    b.badge:SetPoint("BOTTOMRIGHT", b, "BOTTOMRIGHT", 3, -3)
    b.rankText = b:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    b.rankText:SetPoint("CENTER", b.badge, "CENTER", 0, 0)
    b:SetScript("OnEnter", TalentEnter)
    b:SetScript("OnLeave", TalentLeave)
    b:SetScript("OnClick", TalentClick)
    b:Hide()
    return b
end

-- One tab's third of the game's talent background (one picture per class with the three
-- scenes side by side, Blizzard_ClassTalentUtil SpecializationVisuals), covering w x h.
local function ArtThird(tex, atlas, tab, w, h)
    local info = atlas and C_Texture and C_Texture.GetAtlasInfo and C_Texture.GetAtlasInfo(atlas)
    local aw, ah = type(info) == "table" and info.width, type(info) == "table" and info.height
    local file = type(info) == "table" and (info.file or info.filename)
    local l, r, t, b = type(info) == "table" and info.leftTexCoord, nil, nil, nil
    if type(info) == "table" then r, t, b = info.rightTexCoord, info.topTexCoord, info.bottomTexCoord end
    if not (type(aw) == "number" and type(ah) == "number" and aw > 0 and ah > 0 and file
        and type(l) == "number" and type(r) == "number" and type(t) == "number" and type(b) == "number") then
        tex:SetColorTexture(0, 0, 0, 0.3)
        return false
    end
    local third = (r - l) / 3
    local from = l + third * (tab - 1)
    local s = max(w / (aw / 3), h / ah)
    local across, down = w / ((aw / 3) * s), h / (ah * s)
    local cut = (1 - across) / 2
    tex:SetTexture(file)
    tex:SetTexCoord(from + third * cut, from + third * (cut + across), t + (b - t) * (1 - down) / 2,
        t + (b - t) * (1 + down) / 2)
    return true
end

local function GroupClick(b)
    local page = b.page
    page.group = b.group
    local c = page.key and ns.db.chars[page.key]
    if c then page.def.fill(page, page.key, c) end
end

local function RespecEnter(b)
    local c = b.key and ns.db.chars[b.key]
    if not c then return end
    GameTooltip:SetOwner(b, "ANCHOR_BOTTOMLEFT")
    GameTooltip:AddLine(L["Respec costs"], 1, 1, 1)
    for _, l in ipairs(ns.RespecLines(c, time())) do
        GameTooltip:AddDoubleLine(l[1], l[2], 1, 0.82, 0, 1, 1, 1)
    end
    GameTooltip:Show()
end

local function Build(page)
    local area = CreateFrame("Frame", nil, page)
    area:SetPoint("TOPLEFT", page, "TOPLEFT", AREA_L, AREA_T)
    area:SetPoint("BOTTOMRIGHT", page, "BOTTOMRIGHT", AREA_R, AREA_B)
    page.area = area
    local areaH = HEIGHT + AREA_T - AREA_B
    page.trees = {}
    for t = 1, 3 do
        local x = (t - 1) * TAB_W
        local tree = { x = x, talents = {}, lines = {} }
        tree.art = area:CreateTexture(nil, "BACKGROUND", nil, 3)
        tree.art:SetPoint("TOPLEFT", area, "TOPLEFT", x, 0)
        tree.art:SetSize(TAB_W, areaH)
        if t > 1 then
            local split = area:CreateTexture(nil, "BORDER")
            split:SetColorTexture(0, 0, 0, 0.6)
            split:SetPoint("TOPLEFT", area, "TOPLEFT", x - 1, 0)
            split:SetSize(2, areaH)
        end
        -- Heading: the spec's round icon, its name and the points spent in it.
        tree.icon = area:CreateTexture(nil, "ARTWORK")
        tree.icon:SetSize(36, 36)
        tree.icon:SetPoint("TOPLEFT", area, "TOPLEFT", x + 24, -12)
        if area.CreateMaskTexture then
            local mask = area:CreateMaskTexture()
            mask:SetAllPoints(tree.icon)
            mask:SetTexture("Interface\\CharacterFrame\\TempPortraitAlphaMask", "CLAMPTOBLACKADDITIVE", "CLAMPTOBLACKADDITIVE")
            if tree.icon.AddMaskTexture then tree.icon:AddMaskTexture(mask) end
        end
        tree.name = area:CreateFontString(nil, "OVERLAY", "GameFontHighlightLarge")
        tree.name:SetPoint("LEFT", tree.icon, "RIGHT", 10, 0)
        tree.name:SetWidth(TAB_W - 84)
        tree.name:SetJustifyH("LEFT")
        ns.SkinText(tree.name)
        tree.spentBg = area:CreateTexture(nil, "OVERLAY", nil, 1)
        tree.spentBg:SetColorTexture(0, 0, 0, 0.85)
        tree.spentBg:SetSize(22, 14)
        tree.spentBg:SetPoint("CENTER", tree.icon, "BOTTOMRIGHT", -2, 2)
        tree.spent = area:CreateFontString(nil, "OVERLAY", ns.Font("GameFontNormalSmall"))
        tree.spent:SetPoint("CENTER", tree.spentBg, "CENTER", 0, 0)
        tree.rule = area:CreateTexture(nil, "BORDER")
        tree.rule:SetColorTexture(1, 0.82, 0, 0.35)
        tree.rule:SetPoint("TOPLEFT", area, "TOPLEFT", x + 12, -56)
        tree.rule:SetSize(TAB_W - 24, 1)
        for i = 1, LINES_PER_TAB do
            local line = area:CreateTexture(nil, "ARTWORK", nil, 1)
            line:SetColorTexture(1, 1, 1, 1)
            line:Hide()
            tree.lines[i] = line
        end
        for i = 1, PER_TAB do tree.talents[i] = MakeTalent(area) end
        page.trees[t] = tree
    end
    -- Primary / Secondary, as the game's talent window heads them.
    page.groups = {}
    for g = 1, 2 do
        local b = CreateFrame("Button", nil, page)
        b:SetSize(130, 24)
        b:SetPoint("TOPLEFT", page, "TOPLEFT", 16 + (g - 1) * 134, -36)
        b.text = b:CreateFontString(nil, "OVERLAY", "GameFontNormal")
        b.text:SetPoint("CENTER", b, "CENTER", 0, 1)
        ns.SkinText(b.text)
        b.line = b:CreateTexture(nil, "OVERLAY")
        b.line:SetColorTexture(1, 0.82, 0, 0.9)
        b.line:SetPoint("BOTTOMLEFT", 6, 0)
        b.line:SetPoint("BOTTOMRIGHT", -6, 0)
        b.line:SetHeight(2)
        b.page, b.group = page, g
        b:SetScript("OnClick", GroupClick)
        b:Hide()
        page.groups[g] = b
    end
    -- Respec costs, right of the spec buttons: the lines show on hover.
    local respec = CreateFrame("Button", nil, page)
    respec:SetSize(160, 24)
    respec:SetPoint("TOPRIGHT", page, "TOPRIGHT", -16, -36)
    respec.text = respec:CreateFontString(nil, "OVERLAY", "GameFontNormal")
    respec.text:SetPoint("RIGHT", respec, "RIGHT", 0, 1)
    respec.text:SetText(L["Respec costs"])
    ns.SkinText(respec.text)
    respec:SetScript("OnEnter", RespecEnter)
    respec:SetScript("OnLeave", TalentLeave)
    respec:Hide()
    page.respec = respec
    page.empty = page:CreateFontString(nil, "OVERLAY", "GameFontNormal")
    page.empty:SetPoint("CENTER", page, "CENTER", 0, 0)
    page.empty:SetWidth(WIDTH - 120)
    ns.SkinText(page.empty)
end

local function Colour(tex, rgb) tex:SetColorTexture(rgb[1], rgb[2], rgb[3], 1) end

local function HideTrees(page)
    for _, tree in ipairs(page.trees) do
        for _, b in ipairs(tree.talents) do b:Hide() end
        for _, line in ipairs(tree.lines) do line:Hide() end
        tree.icon:Hide(); tree.name:Hide(); tree.spent:Hide(); tree.spentBg:Hide(); tree.rule:Hide()
    end
end

-- A line piece from (x1, y1) to (x2, y2), straight across or down (y counts downwards).
local function Piece(tree, used, x1, y1, x2, y2, rgb)
    used = used + 1
    local line = tree.lines[used]
    if not line then return used - 1 end
    line:ClearAllPoints()
    if x1 == x2 then
        line:SetPoint("TOPLEFT", tree.area, "TOPLEFT", x1 - LINE_W / 2, -min(y1, y2))
        line:SetSize(LINE_W, math.abs(y2 - y1))
    else
        line:SetPoint("TOPLEFT", tree.area, "TOPLEFT", min(x1, x2), -(y1 - LINE_W / 2))
        line:SetSize(math.abs(x2 - x1), LINE_W)
    end
    Colour(line, rgb)
    line:Show()
    return used
end

-- The arrows from each talent to those it leads to: down, across, or across then down.
local function DrawLines(tree, layout, ranks, place, size)
    local used = 0
    for _, n in ipairs(tree.nodes) do
        local from = place[n.id]
        for _, to in ipairs(n.edges) do
            local target = layout.byId[to]
            local at = target and target.tab == n.tab and place[to]
            if at then
                local rgb = (ranks[n.id] or 0) > 0 and GOLD or GREY
                local half = size / 2
                local fx, fy, tx, ty = from[1] + half, from[2] + half, at[1] + half, at[2] + half
                if fx == tx then
                    used = Piece(tree, used, fx, fy + half, tx, ty - half, rgb)
                elseif fy == ty then
                    local x1, x2 = fx < tx and fx + half or fx - half, fx < tx and tx - half or tx + half
                    used = Piece(tree, used, x1, fy, x2, ty, rgb)
                else
                    used = Piece(tree, used, fx < tx and fx + half or fx - half, fy, tx, fy, rgb)
                    used = Piece(tree, used, tx, fy, tx, ty - half, rgb)
                end
            end
        end
    end
    for i = used + 1, #tree.lines do tree.lines[i]:Hide() end
end

local function ShowTalent(b, n, rank, size, x, y, area)
    b.node, b.rank = n, rank
    b:ClearAllPoints()
    b:SetPoint("TOPLEFT", area, "TOPLEFT", x, -y)
    b:SetSize(size, size)
    b.icon:SetTexture(n.icon or (n.spell and C_Spell and C_Spell.GetSpellTexture and C_Spell.GetSpellTexture(n.spell)) or QUESTION)
    local state = ns.TalentState(rank, n.max)
    -- Untaken talents greyed, as the game's.
    b.icon:SetDesaturated(state == "none")
    b.icon:SetAlpha(state == "none" and 0.55 or 1)
    local rgb = state == "max" and GOLD or state == "some" and GREEN or GREY
    local ring = RINGS[state]
    if HasAtlas(ring) then
        b.ring:SetAtlas(ring)
        b.ring:SetSize(size + 12, size + 12)
        b.ring:Show()
        for _, e in ipairs(b.edges) do e:Hide() end
    else
        b.ring:Hide()
        for _, e in ipairs(b.edges) do
            Colour(e, rgb)
            e:Show()
        end
    end
    local shown = rank and rank > 0
    b.badge:SetShown(shown)
    b.rankText:SetShown(shown)
    b.rankText:SetText(shown and rank or "")
    b:Show()
end

local function ClassName(c)
    local names = LOCALIZED_CLASS_NAMES_MALE
    return (type(c.class) == "string" and names and names[c.class]) or c.class or "?"
end

local function Fill(page, key, c)
    if page.key ~= key then page.group = nil end
    page.key = key
    local count = ns.TalentGroupCount(c)
    local active = c.specGroup or 1
    local group = page.group or active
    if group > count then group = 1 end
    page.shownGroup = group
    page.respec.key = key
    page.respec:SetShown(#ns.RespecLines(c, time()) > 0)
    -- The spec buttons, with dual spec: the one in use ticked, the one shown underlined.
    local tick = (CreateAtlasMarkup and HasAtlas("Talents-Checkmark-c60")) and (" " .. CreateAtlasMarkup("Talents-Checkmark-c60", 20, 15))
        or (" " .. L["(active)"])
    for g, b in ipairs(page.groups) do
        local label = g == 1 and (DUAL_SPEC_PRIMARY or L["Primary"]) or (DUAL_SPEC_SECONDARY or L["Secondary"])
        b.text:SetText(label .. (g == active and tick or ""))
        if g == group then b.text:SetTextColor(1, 1, 1) else b.text:SetTextColor(0.6, 0.6, 0.6) end
        b.line:SetShown(g == group)
        b:SetShown(count > 1)
    end
    local layout = ns.TalentLayout(c.class)
    local ranks = ns.TalentRanks(c, group)
    local atlas = type(c.class) == "string" and ("talent-background-" .. c.class:lower()) or nil
    local areaH = HEIGHT + AREA_T - AREA_B
    for t, tree in ipairs(page.trees) do ArtThird(tree.art, atlas, t, TAB_W, areaH) end
    if not layout or not ranks then
        HideTrees(page)
        page.empty:SetText(not layout and L["Talents show here once you log in on a %s."]:format(ClassName(c))
            or L["%s's talents are recorded the next time you log in on them."]:format(c.name or key))
        page.empty:Show()
        return
    end
    page.empty:Hide()
    local step, size, x0 = ns.TalentGrid(layout)
    local spent = ns.TalentSpent(layout, ranks)
    local place = {}
    for t, tree in ipairs(page.trees) do
        tree.area = page.area
        tree.nodes = {}
        local name, icon = ns.SpecArt(c.class, t)
        tree.icon:SetTexture(icon or QUESTION)
        tree.name:SetText(name or "")
        tree.spent:SetText(spent[t])
        tree.icon:Show(); tree.name:Show(); tree.spent:Show(); tree.spentBg:Show(); tree.rule:Show()
    end
    for _, n in ipairs(layout.nodes) do
        local tree = page.trees[n.tab]
        if #tree.nodes < PER_TAB then
            tree.nodes[#tree.nodes + 1] = n
            local x, y = tree.x + x0 + n.col * step, HEAD_H + n.row * step
            place[n.id] = { x, y }
            ShowTalent(tree.talents[#tree.nodes], n, ranks[n.id] or 0, size, x, y, page.area)
        end
    end
    for _, tree in ipairs(page.trees) do
        for i = #tree.nodes + 1, PER_TAB do tree.talents[i]:Hide() end
        DrawLines(tree, layout, ranks, place, size)
    end
end

-- The tab's icon: the spec in use, else a plain talents icon.
local function TabIcon(c)
    local spec = (c.specGroup == 2 and c.spec2) or c.spec1 or c.spec
    local _, icon = ns.SpecArt(c.class, spec ~= 0 and spec or nil)
    return icon or "Interface\\Icons\\Ability_Marksmanship"
end

local def = { id = "talents", label = L["Talents"], icon = TabIcon,
    title = function() return L["Talents"] end, width = WIDTH, height = HEIGHT }
def.build = function(page)
    page.def = def
    Build(page)
end
def.fill = Fill
ns.SHEETS[#ns.SHEETS + 1] = def
