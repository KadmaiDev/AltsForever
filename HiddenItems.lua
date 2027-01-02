-- Alts Forever: Hidden items. Items whose counts tooltips leave out (a player's request,
-- GitHub issue #66, 2027-01-01: every character has a Hearthstone, so its counts only make
-- the tooltip long). A hidden item's tooltip has no character counts, Total or guild bank
-- lines; what else we add (Can craft, recipes, upgrades, crates) stays, and it's still in the
-- bags window and the search.
--
-- The window is the one place to choose them (owner, 2027-01-02, over a right-click menu on
-- items, as a right-click uses or equips an item in the game's own bags): a list with a tick
-- per hidden item, what's in your bags under it, a search over everything your characters
-- have, and an item dragged from the bags is added. The bags list is also a controller's way
-- in: nothing to drag or type. Opened from the Tooltips settings page, the overview's cog
-- menu and /af hidden. Names are looked up when it opens and let go when it closes.
local _, ns = ...
if ns.disabled then return end -- another copy of Alts Forever is running (Core.lua)
local L = ns.L

local C_Item = C_Item
local issecretvalue = issecretvalue or function() return false end
local pairs, ipairs, type, next = pairs, ipairs, type, next
local min, max, sort, wipe = math.min, math.max, table.sort, wipe

---------------------------------------------------------------------------
-- Which items are hidden
---------------------------------------------------------------------------
-- Hidden unless the player says otherwise: the Hearthstone.
local DEFAULT = { [6948] = true }

-- db.tipItems = { [itemID] = true (hidden) | false (shown, for one hidden by default) }, for
-- the whole account; nil with nothing changed.
function ns.ItemHidden(id)
    local chosen = ns.db.tipItems
    local v = chosen and chosen[id]
    if v == nil then return DEFAULT[id] == true end
    return v
end

function ns.SetItemHidden(id, on)
    on = on and true or false
    local chosen = ns.db.tipItems or {}
    if on == (DEFAULT[id] == true) then chosen[id] = nil else chosen[id] = on end
    ns.db.tipItems = next(chosen) ~= nil and chosen or nil
end

-- The IDs of every hidden item, in no order.
function ns.HiddenItems()
    local list = {}
    for id in pairs(DEFAULT) do
        if ns.ItemHidden(id) then list[#list + 1] = id end
    end
    for id, on in pairs(ns.db.tipItems or {}) do
        if on and not DEFAULT[id] then list[#list + 1] = id end
    end
    return list
end

---------------------------------------------------------------------------
-- The list
---------------------------------------------------------------------------
local WIDTH, ROWS, ROW = 460, 12, 26
local LIST_TOP = -112
local LOCS = { "bags", "bank", "mail", "equip" }
local NAME_TRIES = 5

local frame, box
local rows, heads = {}, {}
local entries, offset = {}, 0 -- { head = text } or { id = itemID }
local pool -- item ID -> its name, or false while it loads: everything there is to find
local top = {} -- what the Hidden part lists: what was hidden when the list was last made
local lit -- the item just dropped here, its row lit
local waits = 0 -- counts waits for names still loading: only the latest goes on

local function ItemName(id)
    local name = C_Item.GetItemNameByID(id)
    if not issecretvalue(name) and type(name) == "string" and name ~= "" then return name end
end

-- Every item whose counts a tooltip could show: what the characters tooltips show have
-- anywhere, and the guild banks within reach; the hidden ones too, had or not. Returns true
-- if some names are still loading (they've been asked for).
local function ReadNames()
    pool = {}
    local function Take(items)
        for id in pairs(items or {}) do pool[id] = false end
    end
    for _, c in pairs(ns.db.chars) do
        if not ns.Hidden(c) then
            for i = 1, #LOCS do Take(c[LOCS[i]]) end
        end
    end
    if not ns.db.guildBankOff then
        for _, key in ipairs(ns.GuildBankKeys()) do
            local rec = ns.db.guildBanks[key]
            if not ns.Elsewhere(rec) then Take(ns.GuildBankItems(rec)) end
        end
    end
    for _, id in ipairs(ns.HiddenItems()) do pool[id] = false end
    Take(top)
    local loading = false
    for id in pairs(pool) do
        local name = ItemName(id)
        if name then
            pool[id] = name
        else
            loading = true
            if C_Item.RequestLoadItemDataByID then C_Item.RequestLoadItemDataByID(id) end
        end
    end
    return loading
end

local function Typed()
    return ns.Lower((box and box:GetText()) or ""):match("^%s*(.-)%s*$")
end

local function Better(a, b)
    if a.rank ~= b.rank then return a.rank < b.rank end
    if a.low ~= b.low then return a.low < b.low end
    return a.id < b.id
end

-- One part of the list: a heading, then the items of `ids` whose names match what's typed
-- (all of them with nothing typed), by how well, then by name. Nothing found, no heading.
local function Part(title, ids, text, words)
    local found = {}
    for id in pairs(ids) do
        local name = pool[id]
        if name == nil then -- looted since the window opened
            name = ItemName(id) or false
            pool[id] = name
        end
        local low = name and ns.Lower(name)
        local rank = text == "" and 0 or low and ns.NameRank(low, text, words)
        -- A name still loading goes last, as its number.
        if rank then found[#found + 1] = { id = id, rank = low and rank or 9, low = low or "" } end
    end
    if #found == 0 then return end
    sort(found, Better)
    entries[#entries + 1] = { head = title }
    for i = 1, #found do entries[#entries + 1] = found[i] end
end

-- Makes the list: what's hidden, then your bags, or with something typed whatever of your
-- characters' items matches. `fresh` also moves the items ticked or unticked since to the
-- part they belong in; until then they stay where they are, so ticking one never puts
-- another under the mouse.
local function List(fresh)
    wipe(entries)
    if fresh then
        wipe(top)
        for _, id in ipairs(ns.HiddenItems()) do top[id] = true end
    end
    local text, words = Typed(), {}
    for w in text:gmatch("%S+") do words[#words + 1] = w end
    Part(L["Hidden from tooltips"], top, text, words)
    local rest = {}
    for id in pairs(text == "" and (ns.char and ns.char.bags or rest) or pool) do
        if not top[id] then rest[id] = true end
    end
    Part(text == "" and L["In your bags"] or L["Your characters' items"], rest, text, words)
end

---------------------------------------------------------------------------
-- The window
---------------------------------------------------------------------------
local function QualityColor(id)
    local q = C_Item.GetItemQualityByID and C_Item.GetItemQualityByID(id)
    local c = not issecretvalue(q) and q and ITEM_QUALITY_COLORS and ITEM_QUALITY_COLORS[q]
    return c and c.r or 1, c and c.g or 1, c and c.b or 1
end

-- The item's own tooltip, as its tick leaves it.
local function RowTip(row)
    if not row.id then return end
    GameTooltip:SetOwner(row, "ANCHOR_RIGHT")
    GameTooltip:SetItemByID(row.id)
    GameTooltip:Show()
end

-- A tooltip open on a row, once the row was ticked or shows another item: part of every
-- redraw, so what a click or A would tick is always the item in the tooltip.
local function FollowTip()
    local owner = GameTooltip:IsShown() and GameTooltip:GetOwner()
    if not (owner and owner.index and rows[owner.index] == owner) then return end
    if owner.id then RowTip(owner) else GameTooltip:Hide() end
end

local function Render()
    offset = max(0, min(offset, #entries - ROWS))
    for i = 1, ROWS do
        local row, head, e = rows[i], heads[i], entries[offset + i]
        local id = e and e.id
        row.id = id
        row:SetShown(id ~= nil)
        head:SetShown(e ~= nil and e.head ~= nil)
        if id then
            row.icon:SetTexture(C_Item.GetItemIconByID(id) or 134400)
            row.name:SetText(pool[id] or L["Item %d"]:format(id))
            row.name:SetTextColor(QualityColor(id))
            row.check:SetChecked(ns.ItemHidden(id))
            row.lit:SetShown(id == lit)
        elseif e then
            head.text:SetText(e.head)
        end
    end
    frame.up:SetEnabled(offset > 0)
    frame.down:SetEnabled(offset + ROWS < #entries)
    local text = Typed()
    frame.status:SetText(#entries == 0 and text ~= "" and L["Nothing matching '%s'."]:format(text) or "")
    FollowTip()
end

local function Scroll(by)
    offset = offset + by
    Render()
end

-- From the top, with everything in its own part.
local function Refresh()
    if not (frame and frame:IsShown()) then return end
    offset, lit = 0, nil
    List(true)
    Render()
end

-- Names still loading: again each second while open, a few times.
local function RetryNames()
    if not (C_Timer and C_Timer.After) then return end
    waits = waits + 1
    local this, tries = waits, 0
    local function Again()
        if waits ~= this or not frame:IsShown() then return end
        tries = tries + 1
        local loading = ReadNames()
        List()
        Render()
        if loading and tries < NAME_TRIES then C_Timer.After(1, Again) end
    end
    C_Timer.After(1, Again)
end

-- An item on the cursor (dragged from the bags, or picked up) let go or clicked on the window:
-- it's hidden, shown in the list, and goes back to its slot. False with none.
local function Dropped()
    if not (GetCursorInfo and ClearCursor) then return false end
    local kind, id = GetCursorInfo()
    if issecretvalue(kind) or kind ~= "item" or issecretvalue(id) or type(id) ~= "number" then return false end
    ClearCursor()
    ns.SetItemHidden(id, true)
    if Typed() ~= "" then box:SetText("") end
    if ReadNames() then RetryNames() end
    offset, lit = 0, id
    List(true)
    for i, e in ipairs(entries) do
        if e.id == id then
            offset = i - ROWS -- as far down as it takes, no further
            break
        end
    end
    Render()
    return true
end

local function RowClick(row)
    if Dropped() or not row.id then return end
    ns.SetItemHidden(row.id, not ns.ItemHidden(row.id))
    lit = nil
    Render()
end

local function Place(f, i)
    f:SetHeight(ROW)
    f:SetPoint("TOPLEFT", frame, "TOPLEFT", 14, LIST_TOP - (i - 1) * ROW)
    f:SetPoint("RIGHT", frame, "RIGHT", -32, 0)
end

local function MakeRow(i)
    local row = CreateFrame("Button", nil, frame)
    Place(row, i)
    row:SetFrameLevel(frame.list:GetFrameLevel() + 1) -- over the part that takes a drop
    row.lit = row:CreateTexture(nil, "BACKGROUND")
    row.lit:SetAllPoints()
    row.lit:SetColorTexture(1, 0.82, 0, 0.15)
    local hl = row:CreateTexture(nil, "HIGHLIGHT")
    hl:SetAllPoints()
    hl:SetColorTexture(1, 1, 1, 0.08)
    -- Only shows the tick: the whole row is the button, for the mouse and the D-pad.
    local check = CreateFrame("CheckButton", nil, row, "UICheckButtonTemplate")
    check:SetSize(24, 24)
    check:SetPoint("LEFT", 2, 0)
    check:EnableMouse(false)
    ns.GamepadIgnore(check)
    ns.SkinCheck(check)
    row.check, row.index = check, i
    row.icon = row:CreateTexture(nil, "ARTWORK")
    row.icon:SetSize(20, 20)
    row.icon:SetPoint("LEFT", check, "RIGHT", 4, 0)
    row.icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
    row.name = row:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
    row.name:SetPoint("LEFT", row.icon, "RIGHT", 8, 0)
    row.name:SetPoint("RIGHT", row, "RIGHT", -4, 0)
    row.name:SetJustifyH("LEFT")
    row.name:SetWordWrap(false)
    ns.SkinText(row.name)
    row:SetScript("OnClick", RowClick)
    row:SetScript("OnReceiveDrag", Dropped)
    row:SetScript("OnEnter", RowTip)
    row:SetScript("OnLeave", function() GameTooltip:Hide() end)
    rows[i] = row

    local head = CreateFrame("Frame", nil, frame)
    Place(head, i)
    head.text = head:CreateFontString(nil, "OVERLAY", "GameFontNormal")
    head.text:SetPoint("BOTTOMLEFT", 4, 5)
    ns.SkinText(head.text)
    local line = head:CreateTexture(nil, "ARTWORK")
    line:SetHeight(1)
    line:SetPoint("BOTTOMLEFT", 2, 1)
    line:SetPoint("BOTTOMRIGHT", -2, 1)
    line:SetColorTexture(1, 1, 1, 0.15)
    heads[i] = head
end

local function CreateWindow()
    local f = ns.NewWindow("AltsForeverHiddenItemsFrame")
    frame = f
    f:SetSize(WIDTH, -LIST_TOP + ROWS * ROW + 34)
    f:SetFrameStrata("HIGH")
    f:SetToplevel(true)
    f:SetMovable(true)
    f:EnableMouse(true)
    f:RegisterForDrag("LeftButton")
    f:SetScript("OnDragStart", f.StartMoving)
    ns.TrackWindow(f, "hiddenitems", false)
    f:SetClampedToScreen(true)
    local title = f.TitleText or f:CreateFontString(nil, "OVERLAY", "GameFontNormal")
    if not f.TitleText then title:SetPoint("TOP", 0, -6) end
    title:SetText(L["Hidden items"])

    f.hint = f:CreateFontString(nil, "OVERLAY", ns.Font("GameFontHighlightSmall"))
    f.hint:SetPoint("TOPLEFT", f, "TOPLEFT", 18, -32)
    f.hint:SetSize(WIDTH - 36, 44)
    f.hint:SetJustifyH("LEFT")
    f.hint:SetJustifyV("MIDDLE")
    f.hint:SetText(L["Ticked items show no counts in tooltips. Drag an item here from your bags, tick one below, or search everything your characters have."])
    ns.SkinText(f.hint)

    local ok, b = pcall(CreateFrame, "EditBox", "AltsForeverHiddenItemsBox", f, "SearchBoxTemplate")
    if not ok then b = CreateFrame("EditBox", "AltsForeverHiddenItemsBox", f, "InputBoxTemplate") end
    box = b
    b:SetHeight(20)
    b:SetPoint("TOPLEFT", f, "TOPLEFT", 24, -82)
    b:SetPoint("TOPRIGHT", f, "TOPRIGHT", -18, -82)
    b:SetAutoFocus(false)
    b:HookScript("OnTextChanged", Refresh)
    b:SetScript("OnEscapePressed", function(self)
        if Typed() == "" then return self:ClearFocus() end
        self:SetText("")
        Refresh()
    end)
    b:SetScript("OnEnterPressed", function(self) self:ClearFocus() end)
    b:SetScript("OnReceiveDrag", Dropped)
    ns.SkinEditBox(b)
    f.box = b

    -- Takes an item let go anywhere on the window, between and below the rows too. Not a stop
    -- for the D-pad, which goes to anything with an OnMouseUp; the rows aren't its children,
    -- as they'd be skipped with it.
    f:SetScript("OnReceiveDrag", Dropped)
    local list = CreateFrame("Frame", nil, f)
    list:SetPoint("TOPLEFT", f, "TOPLEFT", 10, LIST_TOP + 2)
    list:SetPoint("BOTTOMRIGHT", f, "BOTTOMRIGHT", -32, 10)
    list:EnableMouse(true)
    list:SetScript("OnReceiveDrag", Dropped)
    list:SetScript("OnMouseUp", Dropped)
    ns.GamepadIgnore(list)
    f.list = list

    for i = 1, ROWS do MakeRow(i) end
    f.rows, f.heads = rows, heads
    f.up = ns.PageButton(f, true, function() Scroll(1 - ROWS) end)
    f.up:SetPoint("TOPRIGHT", f, "TOPRIGHT", -10, LIST_TOP)
    f.down = ns.PageButton(f, false, function() Scroll(ROWS - 1) end)
    f.down:SetPoint("TOPRIGHT", f, "TOPRIGHT", -10, LIST_TOP - ROWS * ROW + 20)
    f:EnableMouseWheel(true)
    f:SetScript("OnMouseWheel", function(_, delta) Scroll(-3 * delta) end)

    f.status = f:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
    f.status:SetPoint("TOPLEFT", f, "TOPLEFT", 20, LIST_TOP - 8)
    f.status:SetPoint("RIGHT", f, "RIGHT", -36, 0)
    f.status:SetJustifyH("LEFT")
    f.status:SetTextColor(0.62, 0.62, 0.62)
    ns.SkinText(f.status)

    f:SetScript("OnShow", function(self)
        self:Raise()
        if ReadNames() then RetryNames() end
        Refresh()
    end)
    f:SetScript("OnHide", function()
        box:ClearFocus()
        box:SetText("")
        waits = waits + 1
        pool = nil
        wipe(entries)
        wipe(top)
        GameTooltip:Hide()
    end)
    ns.EscapeCloses(f)
    ns.SkinWindow(f)
    f:Hide()
    ns.GamepadWindow(f)
    ns.ScaleWindow(f)
end

-- Your bags or bank were read again (Scanner.lua): what's new is listed and can be searched
-- for. What's been ticked stays where it was, and so does the scrolling.
function ns.HiddenItemsScanned()
    if not (frame and frame:IsShown()) then return end
    if ReadNames() then RetryNames() end
    List()
    Render()
end

-- Opens the window, or brings it to the front.
function ns.ShowHiddenItems()
    if not frame then CreateWindow() end
    if frame:IsShown() then return frame:Raise() end
    ns.PlaceWindow(frame)
    frame:Show()
end
