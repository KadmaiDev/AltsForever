-- Tests: items whose counts tooltips leave out, and the window to choose them
-- (HiddenItems.lua; GitHub issue #66, 2027-01-01). Loaded by tests/run.lua.
-- The owner's choice (2027-01-02): one window, items dragged in or searched, over a
-- right-click menu on items; a list of what's in the bags for a controller.

local HEARTH, LINEN, SILK, ORE, CLAM = 6948, 2589, 4306, 2770, 15924

-- Logged in on Aldric, whose bags hold a Hearthstone, linen and ore; Tarn has silk banked
-- and clam meat in the mail.
local function hiStart(saved)
    local ns = wow.load(FILES)
    for id, name in pairs({ [HEARTH] = "Hearthstone", [LINEN] = "Linen Cloth", [SILK] = "Silk Cloth",
        [ORE] = "Copper Ore", [CLAM] = "Clam Meat" }) do wow.itemNames[id] = name end
    wow.setBag(0, 16, { [1] = { HEARTH, 1 }, [2] = { LINEN, 20 }, [3] = { ORE, 5 } })
    wow.login(saved or { v = 2, chars = {
        ["Tarn Moon"] = alt("Tarn Moon", "DRUID", { bags = { [HEARTH] = 1, [LINEN] = 7 }, bank = { [SILK] = 12 },
            mail = { [CLAM] = 3 } }),
    } })
    wow.timers = {}
    return ns
end

-- The list as shown: headings as "= text", items as "x name" (ticked) or "- name".
local function listed()
    local f, out = AltsForeverHiddenItemsFrame, {}
    for i, row in ipairs(f.rows) do
        if f.heads[i]:IsShown() then out[#out + 1] = "= " .. f.heads[i].text.text end
        if row:IsShown() then out[#out + 1] = (row.check:GetChecked() and "x " or "- ") .. row.name.text end
    end
    return table.concat(out, ", ")
end

local function rowFor(name)
    for _, row in ipairs(AltsForeverHiddenItemsFrame.rows) do
        if row:IsShown() and row.name.text == name then return row end
    end
    error("no row for " .. name)
end

local function press(name)
    local row = rowFor(name)
    row.scripts.OnClick(row, "LeftButton")
end

local function search(text)
    local box = AltsForeverHiddenItemsFrame.box
    box:SetText(text)
    box.scripts.OnTextChanged(box, true)
end

test("hidden items: the Hearthstone shows no counts to start with; anything else does", function()
    local ns = hiStart()
    eq(#wow.hover(GameTooltip, HEARTH), 0)
    eq(wow.hover(GameTooltip, LINEN)[2][2], 27, "others as before")
    eq(ns.ItemHidden(HEARTH), true); eq(ns.ItemHidden(LINEN), false)
    eq(AltsForeverDB.tipItems, nil, "nothing saved")
    -- Shown again, and hidden again: back to nothing saved.
    ns.SetItemHidden(HEARTH, false)
    eq(AltsForeverDB.tipItems[HEARTH], false)
    eq(wow.hover(GameTooltip, HEARTH)[2][2], 2)
    ns.SetItemHidden(HEARTH, true)
    eq(AltsForeverDB.tipItems, nil)
    eq(#wow.hover(GameTooltip, HEARTH), 0)
    ns.SetItemHidden(LINEN, true)
    eq(#wow.hover(GameTooltip, LINEN), 0, "at once, though its lines were cached")
    ns.SetItemHidden(LINEN, false)
    eq(AltsForeverDB.tipItems, nil)
    eq(wow.hover(GameTooltip, LINEN)[2][2], 27)
end)

test("hidden items: only the counts go: guild bank lines with them, Can craft stays, and other addons still get the count", function()
    local ns = hiStart({ v = 2, tipItems = { [LINEN] = true }, chars = {
        ["Tarn Moon"] = alt("Tarn Moon", "DRUID", { bags = { [LINEN] = 7 }, profs = { Tailoring = 50 },
            recipes = { Tailoring = { ["linen cloth"] = 0 } }, crafts = { Tailoring = { [LINEN] = "linen cloth" } } }),
    }, guildBanks = { ["Noctis||"] = { name = "Noctis", tabs = { { items = { [LINEN] = 40, [ORE] = 9 } } } } } })
    local text = {}
    for _, l in ipairs(wow.hover(GameTooltip, LINEN)) do text[#text + 1] = table.concat(l, " = ", 1, math.min(#l, 2)) end
    text = table.concat(text, " | ")
    assert(text:find("Can craft", 1, true), text)
    assert(not text:find("Total", 1, true) and not text:find("Guild bank", 1, true), text)
    local ore = wow.hover(GameTooltip, ORE)
    eq(ore[#ore][1], "|cff40ff40Guild bank: Noctis|r", "an item not hidden keeps its guild bank line")
    eq(AltsForever.Count(LINEN), 27, "the count for other addons is unchanged")
    -- Holding Shift, with the counts on Shift, doesn't bring them back.
    ns.SetTipMode("counts", "shift")
    wow.shift = true
    for _, l in ipairs(wow.hover(GameTooltip, LINEN)) do assert(l[1] ~= "Total") end
    wow.shift = nil
end)

test("hidden items: a damaged saved list keeps what's readable", function()
    local ns = hiStart({ v = 2, chars = {}, tipItems = { [LINEN] = true, [SILK] = "yes", name = true, [HEARTH] = false } })
    eq(ns.ItemHidden(LINEN), true); eq(ns.ItemHidden(SILK), false); eq(ns.ItemHidden(HEARTH), false)
    eq(AltsForeverDB.tipItems.name, nil)
    hiStart({ v = 2, chars = {}, tipItems = { [SILK] = "yes" } })
    eq(AltsForeverDB.tipItems, nil)
    hiStart({ v = 2, chars = {}, tipItems = "bad" })
    eq(AltsForeverDB.tipItems, nil)
end)

test("hidden items window: what's hidden, then your bags; a click ticks or unticks, and nothing moves until it's opened again", function()
    local ns = hiStart()
    SlashCmdList.ALTSFOREVER("hidden")
    local f = AltsForeverHiddenItemsFrame
    eq(f:IsShown(), true)
    eq(listed(), "= Hidden from tooltips, x Hearthstone, = In your bags, - Copper Ore, - Linen Cloth")
    press("Copper Ore")
    eq(AltsForeverDB.tipItems[ORE], true)
    eq(listed(), "= Hidden from tooltips, x Hearthstone, = In your bags, x Copper Ore, - Linen Cloth", "where it was")
    press("Hearthstone")
    eq(AltsForeverDB.tipItems[HEARTH], false)
    eq(listed(), "= Hidden from tooltips, - Hearthstone, = In your bags, x Copper Ore, - Linen Cloth")
    press("Hearthstone") -- a slip put right, still in place
    eq(AltsForeverDB.tipItems[HEARTH], nil)
    press("Hearthstone")
    f:Hide()
    ns.ShowHiddenItems()
    eq(listed(), "= Hidden from tooltips, x Copper Ore, = In your bags, - Hearthstone, - Linen Cloth")
    press("Copper Ore")
    f:Hide()
    ns.ShowHiddenItems()
    eq(listed(), "= In your bags, - Copper Ore, - Hearthstone, - Linen Cloth", "nothing hidden: no heading for it")
end)

test("hidden items window: the search finds anything your characters have, the hidden ones first", function()
    hiStart({ v = 2, tipItems = { [SILK] = true }, chars = {
        ["Tarn Moon"] = alt("Tarn Moon", "DRUID", { bags = { [LINEN] = 7 }, bank = { [SILK] = 12 }, mail = { [CLAM] = 3 } }),
        ["Sly Fox"] = alt("Sly Fox", "ROGUE", { bags = { [818] = 1 } }),
    }, hiddenChars = { ["Sly Fox"] = true } })
    wow.itemNames[818] = "Cloth Scrap"
    SlashCmdList.ALTSFOREVER("hidden")
    local f = AltsForeverHiddenItemsFrame
    search("cloth")
    eq(listed(), "= Hidden from tooltips, x Silk Cloth, = Your characters' items, - Linen Cloth",
        "a hidden character's items aren't counted, so there's nothing to hide")
    search("CLAM m")
    eq(listed(), "= Your characters' items, - Clam Meat", "in the mail of another character")
    press("Clam Meat")
    eq(AltsForeverDB.tipItems[CLAM], true)
    search("xyz")
    eq(listed(), ""); eq(f.status.text, "Nothing matching 'xyz'.")
    -- Escape empties the box first, then leaves it.
    f.box.scripts.OnEscapePressed(f.box)
    eq(f.box:GetText(), ""); eq(f.status.text, "")
    eq(listed(), "= Hidden from tooltips, x Clam Meat, x Hearthstone, x Silk Cloth, = In your bags, - Copper Ore, - Linen Cloth")
    search("clam")
    f:Hide()
    eq(f.box:GetText(), "", "a new opening starts on the whole list")
end)

test("hidden items window: an item dragged from the bags is hidden and goes back to its slot", function()
    hiStart()
    SlashCmdList.ALTSFOREVER("hidden")
    local f = AltsForeverHiddenItemsFrame
    search("silk")
    C_Container.PickupContainerItem(0, 2)
    eq(CursorHasItem(), true)
    f.scripts.OnReceiveDrag(f)
    eq(CursorHasItem(), false, "back in its slot")
    eq(AltsForeverDB.tipItems[LINEN], true)
    eq(f.box:GetText(), "")
    eq(listed(), "= Hidden from tooltips, x Hearthstone, x Linen Cloth, = In your bags, - Copper Ore")
    eq(rowFor("Linen Cloth").lit:IsShown(), true, "lit, so it's seen to have landed")
    eq(rowFor("Hearthstone").lit:IsShown(), false)
    -- Let go on a row, or picked up and clicked on one: the one dropped is hidden, that row's
    -- stays as it is.
    C_Container.PickupContainerItem(0, 3)
    press("Hearthstone")
    eq(AltsForeverDB.tipItems[ORE], true); eq(AltsForeverDB.tipItems[HEARTH], nil)
    eq(CursorHasItem(), false)
    eq(listed(), "= Hidden from tooltips, x Copper Ore, x Hearthstone, x Linen Cloth")
    -- Every other place an item can be let go on takes it too.
    for what, frame in pairs({ row = rowFor("Linen Cloth"), list = f.list, box = f.box }) do
        AltsForeverDB.tipItems = nil
        C_Container.PickupContainerItem(0, 2)
        frame.scripts.OnReceiveDrag(frame)
        eq(AltsForeverDB.tipItems and AltsForeverDB.tipItems[LINEN], true, what)
    end
    AltsForeverDB.tipItems = nil
    C_Container.PickupContainerItem(0, 2)
    f.list.scripts.OnMouseUp(f.list, "LeftButton")
    eq(AltsForeverDB.tipItems[LINEN], true, "picked up and clicked below the rows")
    -- Hidden already: still hidden.
    C_Container.PickupContainerItem(0, 2)
    f.scripts.OnReceiveDrag(f)
    eq(AltsForeverDB.tipItems[LINEN], true); eq(CursorHasItem(), false)
    -- Something that isn't an item, or that can't be read, stays on the cursor; nothing changes.
    for _, c in ipairs({ { kind = "spell", id = ORE }, { kind = wow.SECRET, id = ORE }, { kind = "item", id = wow.SECRET } }) do
        wow.cursor = c
        f.scripts.OnReceiveDrag(f)
        eq(AltsForeverDB.tipItems[ORE], nil); eq(wow.cursor, c)
    end
    wow.cursor = nil
end)

test("hidden items window: a row's tooltip follows its tick and the scrolling", function()
    hiStart()
    SlashCmdList.ALTSFOREVER("hidden")
    local shown = 0
    GameTooltip.SetItemByID = function(self, id) self.itemID, shown = id, shown + 1 end
    local row = rowFor("Linen Cloth")
    row.scripts.OnEnter(row)
    eq(GameTooltip.itemID, LINEN); eq(shown, 1)
    press("Linen Cloth")
    eq(shown, 2, "made again, without its counts now")
    GameTooltip.owner = UIParent
    press("Linen Cloth")
    eq(shown, 2, "someone else's tooltip is left alone")
end)

test("hidden items window: scrolled under the mouse, the tooltip is the item's now there", function()
    local ns = wow.load(FILES)
    local bags = {}
    for i = 1, 30 do
        bags[i] = { 1000 + i, 1 }
        wow.itemNames[1000 + i] = ("Item no. %02d"):format(i)
    end
    wow.itemNames[HEARTH] = "Hearthstone"
    wow.setBag(0, 30, bags)
    wow.login({ v = 2, chars = {} })
    ns.ShowHiddenItems()
    local f = AltsForeverHiddenItemsFrame
    local row = rowFor("Item no. 01")
    row.scripts.OnEnter(row)
    eq(GameTooltip.itemID, 1001)
    f.scripts.OnMouseWheel(f, -1)
    eq(GameTooltip.itemID, 1004)
    f.scripts.OnMouseWheel(f, 1)
    f.scripts.OnMouseWheel(f, 1)
    eq(GameTooltip.itemID, 1001)
end)

test("hidden items window: a long list pages by wheel and buttons, and a dropped item is scrolled to", function()
    local bags = {}
    for i = 1, 30 do
        wow.itemNames = wow.itemNames or {}
        bags[i] = { 1000 + i, 1 }
    end
    local ns = wow.load(FILES)
    for i = 1, 30 do wow.itemNames[1000 + i] = ("Item no. %02d"):format(i) end
    wow.itemNames[HEARTH] = "Hearthstone"
    wow.setBag(0, 30, bags)
    wow.login({ v = 2, chars = {} })
    ns.ShowHiddenItems()
    local f = AltsForeverHiddenItemsFrame
    eq(f.up:IsEnabled(), false); eq(f.down:IsEnabled(), true)
    eq(f.rows[4].name.text, "Item no. 01")
    f.down.scripts.OnClick(f.down)
    eq(f.up:IsEnabled(), true)
    eq(f.rows[1].name.text, "Item no. 09", "a page on, one row kept in view")
    for _ = 1, 10 do f.scripts.OnMouseWheel(f, -1) end
    eq(f.rows[#f.rows].name.text, "Item no. 30"); eq(f.down:IsEnabled(), false)
    for _ = 1, 20 do f.scripts.OnMouseWheel(f, 1) end
    eq(f.heads[1].text.text, "Hidden from tooltips"); eq(f.up:IsEnabled(), false)
    -- Twenty hidden, and one more dropped: it's further down than a page.
    for i = 1, 20 do ns.SetItemHidden(1000 + i, true) end
    C_Container.PickupContainerItem(0, 20)
    f.scripts.OnReceiveDrag(f)
    eq(rowFor("Item no. 20").lit:IsShown(), true)
end)

test("hidden items window: names still loading are asked for and filled in, without moving what's been ticked", function()
    local ns = hiStart()
    wow.itemNames[LINEN], wow.itemLoads = nil, {}
    ns.ShowHiddenItems()
    eq(listed(), "= Hidden from tooltips, x Hearthstone, = In your bags, - Copper Ore, - Item 2589")
    eq(table.concat(wow.itemLoads, ","), tostring(LINEN))
    press("Copper Ore")
    wow.itemNames[LINEN] = "Linen Cloth"
    eq(#wow.timers, 1)
    table.remove(wow.timers)()
    eq(listed(), "= Hidden from tooltips, x Hearthstone, = In your bags, x Copper Ore, - Linen Cloth")
    eq(#wow.timers, 0, "all read: no more asking")
    -- One that never loads is asked for a few times; nothing runs once it's closed.
    AltsForeverHiddenItemsFrame:Hide()
    wow.itemNames[LINEN] = nil
    ns.ShowHiddenItems()
    local asked = 0
    while #wow.timers > 0 and asked < 50 do
        asked = asked + 1
        table.remove(wow.timers, 1)()
    end
    eq(asked, 5)
    AltsForeverHiddenItemsFrame:Hide()
    ns.ShowHiddenItems()
    AltsForeverHiddenItemsFrame:Hide()
    table.remove(wow.timers, 1)()
    eq(#wow.timers, 0)
end)

test("hidden items window: when a redraw puts another item under the mouse, the tooltip changes with it", function()
    local ns = hiStart()
    wow.itemNames[ORE] = nil -- Copper Ore's name comes late, so it starts below Linen Cloth
    ns.ShowHiddenItems()
    eq(listed(), "= Hidden from tooltips, x Hearthstone, = In your bags, - Linen Cloth, - Item 2770")
    local row = rowFor("Linen Cloth")
    row.scripts.OnEnter(row)
    eq(GameTooltip.itemID, LINEN)
    wow.itemNames[ORE] = "Copper Ore"
    table.remove(wow.timers)()
    eq(row.name.text, "Copper Ore", "the order changed under the mouse")
    eq(GameTooltip.itemID, ORE, "a click now ticks the item in the tooltip")
    row.scripts.OnClick(row, "LeftButton")
    eq(AltsForeverDB.tipItems[ORE], true); eq(AltsForeverDB.tipItems[LINEN], nil)
    -- Typing and dropping redraw too.
    search("silk")
    eq(GameTooltip:IsShown(), false, "nothing on that row now: no tooltip")
    AltsForeverDB.tipItems = nil
    search("")
    row = rowFor("Hearthstone")
    row.scripts.OnEnter(row)
    search("linen")
    eq(row.name.text, "Linen Cloth"); eq(GameTooltip.itemID, LINEN)
    search("")
    eq(row.name.text, "Hearthstone"); eq(GameTooltip.itemID, HEARTH)
    C_Container.PickupContainerItem(0, 3)
    AltsForeverHiddenItemsFrame.scripts.OnReceiveDrag(AltsForeverHiddenItemsFrame)
    eq(row.name.text, "Copper Ore"); eq(GameTooltip.itemID, ORE)
end)

test("hidden items window: what's looted while it's open is listed and found, with the ticks and scrolling kept", function()
    local ns = hiStart()
    ns.ShowHiddenItems()
    press("Linen Cloth")
    wow.itemNames[2835] = "Rough Stone"
    wow.setBag(0, 16, { [1] = { HEARTH, 1 }, [2] = { LINEN, 20 }, [3] = { ORE, 5 }, [4] = { 2835, 1 } })
    wow.fire("BAG_UPDATE", 0); wow.fire("BAG_UPDATE_DELAYED")
    eq(listed(), "= Hidden from tooltips, x Hearthstone, = In your bags, - Copper Ore, x Linen Cloth, - Rough Stone")
    search("rough")
    wow.itemNames[2836] = "Rough Blasting Powder"
    wow.setBag(0, 16, { [1] = { HEARTH, 1 }, [4] = { 2835, 1 }, [5] = { 2836, 1 } })
    wow.fire("BAG_UPDATE", 0); wow.fire("BAG_UPDATE_DELAYED")
    eq(listed(), "= Your characters' items, - Rough Blasting Powder, - Rough Stone")
    -- Scrolled down a long list, it stays there.
    search("")
    local bags = {}
    for i = 1, 30 do
        bags[i] = { 1000 + i, 1 }
        wow.itemNames[1000 + i] = ("Item no. %02d"):format(i)
    end
    wow.setBag(0, 32, bags)
    wow.fire("BAG_UPDATE", 0); wow.fire("BAG_UPDATE_DELAYED")
    local f = AltsForeverHiddenItemsFrame
    f.down.scripts.OnClick(f.down)
    local before = listed()
    wow.itemNames[1031] = "Item no. 31"
    bags[31] = { 1031, 1 }
    wow.setBag(0, 32, bags)
    wow.fire("BAG_UPDATE", 0); wow.fire("BAG_UPDATE_DELAYED")
    eq(listed(), before)
    -- The bank, read as it's opened.
    wow.itemNames[2840] = "Copper Bar"
    search("bar")
    eq(listed(), "")
    wow.setBag(Enum.BagIndex.CharacterBankTab_1, 48, { [1] = { 2840, 6 } })
    wow.fire("BANKFRAME_OPENED")
    eq(listed(), "= Your characters' items, - Copper Bar")
    wow.fire("BANKFRAME_CLOSED")
    search("")
    -- Closed, a scan does nothing for it.
    f:Hide()
    wow.itemLoads = {}
    wow.itemNames[1031] = nil
    wow.setBag(0, 32, { bags[31] })
    wow.fire("BAG_UPDATE", 0); wow.fire("BAG_UPDATE_DELAYED")
    eq(#wow.itemLoads, 0)
end)

test("hidden items window: the search ignores capitals with accents too", function()
    local ns = hiStart()
    wow.itemNames[LINEN] = "Éclair de lin"
    ns.ShowHiddenItems()
    search("éclair")
    eq(listed(), "= Your characters' items, - Éclair de lin")
    search("ÉCLAIR")
    eq(listed(), "= Your characters' items, - Éclair de lin")
end)

test("hidden items window: opened from a button on the Tooltips settings page, and the overview's cog menu", function()
    local ns = hiStart()
    showOptionsPage()
    local b = AltsForeverOptionsPanel.hiddenItems
    eq(b:GetText(), "Hidden items..."); eq(b:GetParent(), ns.OptionsPage("tooltips"))
    local _, rel = b:GetPoint()
    eq(rel.label.text, "Show alts on the XP and reputation bars", "under the boxes")
    b.scripts.OnEnter(b)
    assert(GameTooltip.lines[2][1]:find("/af hidden", 1, true))
    wow.settingsShown = true
    wow.timers = {}
    b.scripts.OnClick(b)
    eq(wow.settingsShown, false, "Options closed first")
    for _, fn in ipairs(wow.timers) do fn() end
    eq(AltsForeverHiddenItemsFrame:IsShown(), true)
    AltsForeverHiddenItemsFrame:Hide()
    ns.ShowOptionsMenu(UIParent)
    eq(wow.menuItem("Hidden items..."), nil, "the minimap's menu stays short")
    ns.ShowOptionsMenu(UIParent, true)
    wow.menuItem("Hidden items...").fn()
    eq(AltsForeverHiddenItemsFrame:IsShown(), true)
end)

test("hidden items window with a controller: it takes focus, each row is one stop that A ticks, B closes it", function()
    local ns = hiStart()
    wow.gamepadUI, wow.focus = true, {}
    ns.ShowHiddenItems()
    local f = AltsForeverHiddenItemsFrame
    eq(focusCalls(), "shown AltsForeverHiddenItemsFrame")
    for _, row in ipairs(f.rows) do
        eq(row.check.smartNavigationIgnored, true, "the tick box isn't a second stop")
        eq(row.smartNavigationIgnored, nil); eq(row.parent, f, "nor under a skipped frame")
        eq(row.scripts.OnMouseUp, nil)
    end
    eq(f.list.smartNavigationIgnored, true, "nor is the part that takes a drop")
    eq(f.scripts.OnMouseUp, nil)
    press("Copper Ore") -- A is a click: the bags' list needs no dragging or typing
    eq(AltsForeverDB.tipItems[ORE], true)
    eq(f:SmartNavigationCloseHandler(), true); eq(f:IsShown(), false)
    wow.gamepadUI = nil
end)
