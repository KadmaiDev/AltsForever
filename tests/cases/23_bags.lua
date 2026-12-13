-- Tests: each bag's and bank tab's slots, and the bags window. Loaded by tests/run.lua.

-- The slots on show in the bags window, as "id x count" or "-" for an empty slot.
function bagsGrid()
    local out = {}
    local ids, counts, n = wow.ns.BagsShown()
    for i = 1, n do out[i] = ids[i] and (ids[i] .. "x" .. counts[i]) or "-" end
    return table.concat(out, " ")
end

test("scans record each bag's and bank tab's slots, reusing the same tables", function()
    local ns = wow.load(FILES)
    wow.setBag(0, 4, { [1] = { 100, 20 }, [3] = { 200, 1 } })
    wow.setBag(1, 2, { [2] = { 100, 5 } })
    wow.inventory[31] = 4245
    wow.login(nil)
    local layout = ns.char.layout
    eq(table.concat(layout[0], ","), "100020,0,200001,0", "item * 1000 + count, 0 for empty")
    eq(table.concat(layout[1], ","), "0,100005")
    eq(layout[1][0], 4245, "the bag item itself, for its name")
    eq(layout[0][0], nil, "the backpack isn't an item")
    eq(layout[2], nil, "no bag in that slot: nothing stored")
    eq(ns.char.bags[100], 25, "the counts tooltips use are unchanged")
    eq(ns.char.bank, nil); eq(ns.char.bankAt, nil)
    local backpack = layout[0]
    -- A smaller bag, and a bag taken off.
    wow.setBag(0, 2, { [2] = { 300, 1 } })
    wow.setBag(1, 0, {})
    bagsChanged(0)
    eq(layout[0], backpack, "the same table, refilled")
    eq(table.concat(layout[0], ","), "0,300001")
    eq(layout[1], nil)
    -- The bank: each tab, when the bank is open.
    wow.now = 1000000
    wow.setBag(6, 3, { [1] = { 400, 2 } })
    wow.setBag(7, 2, {})
    wow.fire("BANKFRAME_OPENED")
    eq(table.concat(layout[6], ","), "400002,0,0")
    eq(table.concat(layout[7], ","), "0,0")
    eq(layout[8], nil, "a tab not bought")
    eq(ns.char.bankAt, 1000000)
    eq(ns.SlotValue(100, 1500), 100999, "a stack over 999 is capped rather than spilling into the ID")
    wow.now = nil
end)

test("the keyring shows only its keys and never counts as free bag space", function()
    local ns = wow.load(FILES)
    wow.ns = ns
    local ring = Enum.BagIndex.Keyring
    wow.setBag(0, 4, { [1] = { 100, 20 } })
    wow.setBag(ring, 32, {})
    wow.login(nil)
    SlashCmdList.ALTSFOREVER("bags")
    local f = AltsForeverBagsFrame
    eq(#ns.char.layout[ring], 32, "still recorded slot by slot")
    eq(bagsGrid(), "100x20 - - -", "an empty keyring takes no room")
    eq(f.info.text, "3 of 4 slots free")
    eq(ns.BagsContents(ns.char, "bags", true), "slots")
    eq(select(5, ns.BagsShown()), 1, "and has no section of its own")
    -- Keys: shown, in either view, but they aren't bag slots.
    wow.setBag(ring, 32, { [5] = { 300, 1 }, [9] = { 301, 1 } })
    bagsChanged(ring)
    eq(bagsGrid(), "100x20 - - - 300x1 301x1")
    eq(f.info.text, "3 of 4 slots free")
    ns.BagsContents(ns.char, "bags", true)
    eq(bagsGrid(), "100x20 - - - 300x1 301x1")
    local _, _, _, sections, n = ns.BagsShown()
    eq(n, 2)
    eq(sections[2].bag, ring)
    eq(sections[2].used, 2)
    f:Hide()
end)

test("the bags window shows a character's bags slot by slot, with free slots and a quality border", function()
    local ns = wow.load(FILES)
    wow.ns = ns
    wow.setBag(0, 4, { [1] = { 100, 20 }, [3] = { 200, 1 } })
    wow.itemQuality[200] = 3
    wow.itemQuality[100] = 1
    wow.login(nil)
    SlashCmdList.ALTSFOREVER("bags")
    local f = AltsForeverBagsFrame
    eq(f:IsShown(), true)
    eq(bagsGrid(), "100x20 - 200x1 -")
    eq(f.info.text, "2 of 4 slots free")
    eq(f.who.text, ns.ColoredName(ns.charKey, ns.char))
    eq(f.empty:IsShown(), false)
    -- Rare gets a blue border; common none.
    local rare, linen = f.slots[3], f.slots[1]
    eq(rare.border:IsShown(), true); eq(linen.border:IsShown(), false)
    eq(linen.count.text, 20); eq(rare.count.text, "")
    -- Hover: the item's own tooltip; shift-click links it.
    rare.scripts.OnEnter(rare)
    eq(GameTooltip.itemID, 200)
    wow.itemLinks = { [200] = "|Hitem:200|h[Rare]|h" }
    wow.modified = true
    rare.scripts.OnClick(rare)
    eq(wow.chatLinks[#wow.chatLinks], "|Hitem:200|h[Rare]|h")
    wow.modified = nil
    -- Bags change while it's open: it follows.
    wow.setBag(0, 4, { [2] = { 100, 3 } })
    bagsChanged(0)
    eq(bagsGrid(), "- 100x3 - -")
    -- The same again closes it.
    SlashCmdList.ALTSFOREVER("bags")
    eq(f:IsShown(), false)
end)

-- The section headings on show.
function bagsHeadings()
    local out = {}
    for _, h in ipairs(AltsForeverBagsFrame.headers) do
        if h:IsShown() then out[#out + 1] = h.text end
    end
    return table.concat(out, " | ")
end

test("all in one or by bag (remembered), bank tabs as sections, and money at the bottom", function()
    local ns = wow.load(FILES)
    wow.ns = ns
    wow.login({ v = 2, chars = {
        ["Tarn Moon"] = alt("Tarn Moon", "DRUID", { level = 20, bank = { [500] = 40 }, bags = { [600] = 1 }, money = 12345 }),
        ["Old Timer"] = alt("Old Timer", "MAGE", { level = 10, bags = {} }),
    } })
    wow.setBag(0, 2, { [1] = { 100, 1 } })
    wow.setBag(1, 2, { [2] = { 101, 1 } })
    wow.inventory[31] = 4245
    wow.itemNames[4245] = "Red Linen Bag"
    wow.setBag(6, 2, { [1] = { 400, 2 } })
    wow.setBag(7, 3, { [3] = { 401, 1 } })
    bagsChanged(0)
    wow.fire("BANKFRAME_OPENED")
    SlashCmdList.ALTSFOREVER("bags")
    local f = AltsForeverBagsFrame
    eq(f.split:GetChecked(), false, "all in one by default")
    eq(bagsHeadings(), "Bags|cff9d9d9d  (2 / 4)|r")
    eq(bagsGrid(), "100x1 - - 101x1")
    f.split:SetChecked(true)
    f.split.scripts.OnClick(f.split)
    eq(AltsForeverDB.bagsSplit, true, "remembered")
    eq(bagsHeadings(), "Backpack|cff9d9d9d  (1 / 2)|r | Red Linen Bag|cff9d9d9d  (1 / 2)|r")
    f.bank.scripts.OnClick(f.bank)
    eq(bagsHeadings(), "Bank|cff9d9d9d  (1 / 2)|r | Tab 2|cff9d9d9d  (1 / 3)|r", "tab 1 is the bank itself; a bank bag with no bag recorded yet stays Tab 2")
    eq(bagsGrid(), "400x2 - - - 401x1")
    eq(f.info.text, "3 of 5 slots free")
    assert(f.seen.text:find("Bank last visited", 1, true), f.seen.text)
    eq(f.money.text, ns.char.money .. "c")
    -- The dropdown lists every character; an alt seen before slots were recorded shows totals.
    f.who.scripts.OnClick(f.who)
    eq(#wow.menu.items, 3)
    local tarn = wow.menuItem("[DRUID]Tarn Moon")
    eq(tarn.isSelected(tarn.data), false)
    tarn.setSelected(tarn.data)
    eq(bagsGrid(), "500x40", "one slot per item, with its total")
    eq(bagsHeadings(), "Bank|cff9d9d9d   Totals only: visit the bank on this character to see its slots.|r",
        "the note beside the heading, not in the bottom row where it ran into Last seen")
    eq(f.info.text, "")
    eq(f.money.text, "12345c")
    f.bags.scripts.OnClick(f.bags)
    eq(bagsGrid(), "600x1")
    -- Nothing recorded: says what to do.
    ns.ShowBags("Old Timer", "bank")
    eq(f.empty:IsShown(), true)
    assert(f.empty.text:find("Visit the bank", 1, true), f.empty.text)
    eq(f.info.text, "")
    eq(f.money.text, "")
end)

test("a bank not seen yet shows nothing, not the bags", function()
    local ns = wow.load(FILES)
    wow.login(nil)
    local c = { bags = { [500] = 40 } }
    eq(ns.BagsContents(c, "bank"), nil)
    eq(ns.BagsContents(c, "bags"), "counts")
end)

test("a tall bank scrolls instead of growing past the screen", function()
    local ns = wow.load(FILES)
    wow.ns = ns
    for bag = 6, 8 do wow.setBag(bag, 98, {}) end
    wow.login(nil)
    wow.fire("BANKFRAME_OPENED")
    ns.ShowBags(nil, "bank")
    local f = AltsForeverBagsFrame
    local before = f.content.point
    assert(f.holder:GetHeight() <= 560, f.holder:GetHeight())
    f.scripts.OnMouseWheel(f, -1)
    assert(f.content.point[5] > 0, "scrolled down")
    f.scripts.OnMouseWheel(f, 100)
    eq(f.content.point[5], 0, "not past the top")
end)

test("the bags window opens from the overview's button, a character's menu and /af bank Name", function()
    local ns = wow.load(FILES)
    wow.ns = ns
    wow.login({ v = 2, chars = { ["Tarn Moon"] = alt("Tarn Moon", "DRUID", { level = 20, bank = { [500] = 40 } }) } })
    ns.ToggleOverview(true)
    local o = AltsForeverFrame
    o.bagsButton.scripts.OnClick(o.bagsButton)
    eq(AltsForeverBagsFrame:IsShown(), true)
    AltsForeverBagsFrame:Hide()
    ns.ShowCharacterMenu(o, "Tarn Moon")
    wow.menuItem("Bank").fn()
    eq(bagsGrid(), "500x40")
    SlashCmdList.ALTSFOREVER("bank nobody")
    eq(wow.printed[#wow.printed]:find("No character named 'nobody'", 1, true) ~= nil, true)
    SlashCmdList.ALTSFOREVER("bags tarn moon")
    eq(AltsForeverBagsFrame.bags ~= nil, true)
end)

test("an item whose quality isn't loaded yet is requested and the window fills again", function()
    local ns = wow.load(FILES)
    wow.ns = ns
    wow.setBag(0, 1, { [1] = { 700, 1 } })
    wow.login(nil)
    wow.itemLoads = {}
    ns.ShowBags(nil, "bags")
    eq(wow.itemLoads[1], 700)
end)

-- Opens one of Blizzard's menus that addons add to (by its tag) and returns it.
function openBlizzardMenu(tag)
    return MenuUtil.CreateContextMenu(nil, function(owner, root) wow.menuMods[tag](owner, root) end)
end

test("shortcuts: with the Gamepad UI on, Blizzard's bag menus get no entry (it tainted the navigator)", function()
    wow.load(FILES)
    wow.login(nil)
    wow.gamepadUI = true
    for _, tag in ipairs({ "MENU_CONTAINER_FRAME_COMBINED", "MENU_CONTAINER_FRAME" }) do
        local menu = openBlizzardMenu(tag)
        eq(wow.menuItem("Alts Forever: every character's bags"), nil, tag)
        eq(#menu.items, 0, "nothing added at all, not even the divider")
    end
    wow.gamepadUI = false
    openBlizzardMenu("MENU_CONTAINER_FRAME_COMBINED")
    assert(wow.menuItem("Alts Forever: every character's bags"), "switched off again: back")
end)

test("shortcuts: Blizzard's bag menus get an entry; the bank, ElvUI and EllesmereUI a button in their header", function()
    local ns = wow.load(FILES)
    wow.ns = ns
    -- EllesmereUI's bags header, as its code builds it: search, then sort 13 px to its left,
    -- then Show Bags 6 px left of sort (the search box is an internal field).
    local eui = CreateFrame("Frame", "EUI_MainBagFrame")
    local header = CreateFrame("Frame", nil, eui)
    eui._searchBox = CreateFrame("EditBox", nil, header)
    local sort = CreateFrame("Button", nil, header)
    sort:SetPoint("RIGHT", eui._searchBox, "LEFT", -13, 0)
    eui._bagsBtn = CreateFrame("Button", nil, header)
    eui._bagsBtn:SetPoint("RIGHT", sort, "LEFT", -6, 0)
    CreateFrame("Frame", "ElvUI_ContainerFrame")
    wow.login(nil)
    wow.fire("PLAYER_ENTERING_WORLD")
    -- Blizzard's bags, combined and separate: an entry in the portrait menu, no button.
    for _, tag in ipairs({ "MENU_CONTAINER_FRAME_COMBINED", "MENU_CONTAINER_FRAME" }) do
        openBlizzardMenu(tag)
        local entry = wow.menuItem("Alts Forever: every character's bags")
        assert(entry, tag)
        eq(entry.fn(), nil, "returns nothing, so the menu closes")
        eq(AltsForeverBagsFrame:IsShown(), true)
        eq(AltsForeverBagsFrame.bags.highlightLocked, true, "on the bags")
    end
    local s = ns.BagShortcuts()
    local e = s.EUI_MainBagFrame
    eq(e.parent, header, "in EllesmereUI's header")
    eq(e.point[1], "RIGHT"); eq(e.point[2], eui._bagsBtn); eq(e.point[3], "LEFT")
    eq(e.icon.texture, "Interface\\AddOns\\AltsForever\\media\\logo.tga", "the logo with its gold ring, like EllesmereUI's buttons")
    eq(e.icon.alpha, 0.9)
    e.scripts.OnEnter(e)
    eq(e.icon.alpha, 1, "brightens on hover")
    e.scripts.OnLeave(e)
    eq(e.icon.alpha, 0.9)
    local elv = s.ElvUI_ContainerFrame
    eq(elv.parent, ElvUI_ContainerFrame)
    eq(elv.icon.texture, "Interface\\AddOns\\AltsForever\\media\\icon.tga", "square elsewhere: the ringless logo")
    eq(elv.point[1], "TOPLEFT", "inside ElvUI's top-left corner")
    eq(elv.point[4] > 0 and elv.point[5] < 0, true)
    elv.scripts.OnEnter(elv)
    eq(GameTooltip.lines[2][1], "Every character's bags")
    eq(s.BankFrame, nil, "no bank window yet")
    -- Blizzard's bank, made on the first visit: left of its search box.
    CreateFrame("Frame", "BankFrame")
    CreateFrame("EditBox", "BankItemSearchBox", BankFrame)
    wow.fire("BANKFRAME_OPENED")
    local bank = s.BankFrame
    assert(bank, "attached when the bank opens")
    eq(bank.point[2], BankItemSearchBox)
    AltsForeverBagsFrame:Hide()
    bank.scripts.OnClick(bank)
    eq(AltsForeverBagsFrame:IsShown(), true)
    eq(AltsForeverBagsFrame.bank.highlightLocked, true, "opened on the bank")
    bank.scripts.OnClick(bank)
    eq(AltsForeverBagsFrame:IsShown(), true, "a second click leaves it open")
    -- EllesmereUI's bank, found later (opening bags checks again): its header has sort and a
    -- Show Bags button that isn't stored anywhere; ours goes left of both, not on top.
    local euiBank = CreateFrame("Frame", "EUI_BankFrame")
    local bankHeader = CreateFrame("Frame", nil, euiBank)
    euiBank._searchBox = CreateFrame("EditBox", nil, bankHeader)
    local bankSort = CreateFrame("Button", nil, bankHeader)
    bankSort:SetPoint("RIGHT", euiBank._searchBox, "LEFT", -13, 0)
    local bankBags = CreateFrame("Button", nil, bankHeader)
    bankBags:SetPoint("RIGHT", bankSort, "LEFT", -6, 0)
    ToggleAllBags()
    eq(s.EUI_BankFrame.point[2], bankBags, "left of Show Bags")
    eq(s.EUI_BankFrame.point[4], -6)
    eq(ns.HeaderRowEnd(euiBank._searchBox), s.EUI_BankFrame, "another addon chaining on would go left of ours")
    -- With sort turned off (an EllesmereUI setting) it's hidden and Show Bags sits by the search box.
    local head = CreateFrame("Frame")
    local search = CreateFrame("EditBox", nil, head)
    local hiddenSort = CreateFrame("Button", nil, head)
    hiddenSort:SetPoint("RIGHT", search, "LEFT", -13, 0)
    hiddenSort:Hide()
    local bagsButton = CreateFrame("Button", nil, head)
    bagsButton:SetPoint("RIGHT", search, "LEFT", -13, 0)
    eq(ns.HeaderRowEnd(search), bagsButton, "the shown one, not the hidden sort")
    eq(s.ContainerFrameCombinedBags, nil, "never a button outside a window")
end)

test("shortcuts: ours follows EllesmereUI's header row when it is laid out again", function()
    local ns = wow.load(FILES)
    wow.ns = ns
    -- EllesmereUI 9.8.4: SyncHeaderIcons chains the junk coin on, and Sell Junk at a merchant.
    local eui = CreateFrame("Frame", "EUI_MainBagFrame")
    local header = CreateFrame("Frame", nil, eui)
    eui._searchBox = CreateFrame("EditBox", nil, header)
    eui._searchBox:SetPoint("RIGHT", header, "RIGHT", -35, 0)
    local bags = CreateFrame("Button", nil, header)
    bags:SetPoint("RIGHT", eui._searchBox, "LEFT", -13, 0)
    local coin, sell
    local merchant = false
    function eui:SyncHeaderIcons()
        if not coin then
            coin = CreateFrame("Button", nil, header)
            sell = CreateFrame("Button", nil, header)
            sell:SetPoint("RIGHT", coin, "LEFT", -6, 0)
        end
        coin:SetPoint("RIGHT", bags, "LEFT", -6, 0)
        if merchant then sell:Show() else sell:Hide() end
    end
    wow.login(nil)
    wow.fire("PLAYER_ENTERING_WORLD")
    local e = ns.BagShortcuts().EUI_MainBagFrame
    eq(e.point[2], bags, "left of Show Bags to start with")
    eui:SyncHeaderIcons()
    eq(e.point[2], coin, "the coin came: ours moved left of it")
    merchant = true
    eui:SyncHeaderIcons()
    eq(e.point[2], sell, "left of Sell Junk, not on top of it")
    eq(e.point[1], "RIGHT"); eq(e.point[3], "LEFT"); eq(e.point[4], -6)
    merchant = false
    eui:SyncHeaderIcons()
    eq(e.point[2], coin, "back beside the coin when the merchant closes")
    -- A change that didn't run the layout is picked up when the window next opens.
    coin:Hide()
    eui:Hide(); eui:Show()
    eq(e.point[2], bags)
    eq(eui._searchBox.point[2], header, "the search box is left where it was")
end)

test("shortcuts: with no room beside EllesmereUI's slot count, ours moves to the footer's left end", function()
    local ns = wow.load(FILES)
    wow.ns = ns
    EUI_BankFrame = nil
    local eui = CreateFrame("Frame", "EUI_MainBagFrame")
    local header = CreateFrame("Frame", nil, eui)
    eui._searchBox = CreateFrame("EditBox", nil, header)
    eui._searchBox:SetPoint("RIGHT", header, "RIGHT", -35, 0)
    local bags = CreateFrame("Button", nil, header)
    bags:SetPoint("RIGHT", eui._searchBox, "LEFT", -13, 0)
    -- The flat look: title and count share the row with the icons.
    local title, count = CreateFrame("Frame", nil, header), CreateFrame("Frame", nil, header)
    title.rect, count.rect = { 8, 70 }, { 78, 150 }
    eui.Header = { title = title, itemCount = count }
    eui.Footer = CreateFrame("Frame", nil, eui)
    function eui:SyncHeaderIcons() end
    function eui:FitHeaderText() end
    wow.login(nil)
    wow.fire("PLAYER_ENTERING_WORLD")
    local e = ns.BagShortcuts().EUI_MainBagFrame
    e.rect = { 200, 224 }
    eui:SyncHeaderIcons()
    eq(e.point[2], bags, "room: in the row")
    -- Sell Junk pushed ours left, onto the count.
    e.rect = { 140, 164 }
    eui:SyncHeaderIcons()
    eq(e.point[1], "LEFT"); eq(e.point[2], eui.Footer); eq(e.point[3], "LEFT")
    eq(e:IsShown(), true)
    eq(count.point, nil, "EllesmereUI's text is left alone")
    -- The window was made wider: EllesmereUI fits its text again, and ours goes back.
    e.rect = { 200, 224 }
    eui:FitHeaderText()
    eq(e.point[2], bags, "back in the row")
    -- A count that EllesmereUI has hidden (alpha 0) takes no room: the title counts.
    e.rect = { 140, 164 }
    count:SetAlpha(0)
    eui:FitHeaderText()
    eq(e.point[2], bags)
    count:SetAlpha(1)
    -- Tracked currencies are listed from the footer's left: nowhere to go, so ours hides.
    local currency = CreateFrame("Frame", nil, eui.Footer)
    eui._currencyPool = { displays = { currency } }
    eui:FitHeaderText()
    eq(e:IsShown(), false, "hidden rather than on top of a currency")
    currency:Hide()
    eui:FitHeaderText()
    eq(e:IsShown(), true)
    eq(e.point[2], eui.Footer)
end)

test("shortcuts: in EllesmereUI's Forever look ours sits between the search box and the icons", function()
    local ns = wow.load(FILES)
    wow.ns = ns
    EUI_BankFrame = nil -- an earlier test's, so ours isn't attached to it at login
    -- There the icons hang from the header's right edge and the search box stretches up to them.
    local eui = CreateFrame("Frame", "EUI_MainBagFrame")
    local header = CreateFrame("Frame", nil, eui)
    local sort = CreateFrame("Button", nil, header)
    sort:SetPoint("RIGHT", header, "TOPRIGHT", -9, -39)
    local bags = CreateFrame("Button", nil, header)
    bags:SetPoint("RIGHT", sort, "LEFT", -6, 0)
    local coin = CreateFrame("Button", nil, header)
    coin:SetPoint("RIGHT", bags, "LEFT", -6, 0)
    coin:Hide()
    eui._searchBox = CreateFrame("EditBox", nil, header)
    local edge = bags
    function eui:SyncHeaderIcons() self._searchBox:SetPoint("RIGHT", edge, "LEFT", -6, 0) end
    eui:SyncHeaderIcons()
    wow.login(nil)
    wow.fire("PLAYER_ENTERING_WORLD")
    local e = ns.BagShortcuts().EUI_MainBagFrame
    eq(e.point[2], bags, "left of the leftmost icon")
    eq(eui._searchBox.point[2], e, "and the search box ends at ours")
    eui:Hide(); eui:Show()
    eq(e.point[2], bags, "opening again changes nothing")
    eq(eui._searchBox.point[2], e)
    -- Its bank is restyled once at login and has no layout function: sort at the header's
    -- right, Show Bags left of it, the search box up to Show Bags.
    local bank = CreateFrame("Frame", "EUI_BankFrame")
    local bankHeader = CreateFrame("Frame", nil, bank)
    local bankSort = CreateFrame("Button", nil, bankHeader)
    bankSort:SetPoint("RIGHT", bankHeader, "TOPRIGHT", -9, -39)
    bank._bagsBtn = CreateFrame("Button", nil, bankHeader)
    bank._bagsBtn:SetPoint("RIGHT", bankSort, "LEFT", -6, 0)
    bank._searchBox = CreateFrame("EditBox", nil, bankHeader)
    bank._searchBox:SetPoint("RIGHT", bank._bagsBtn, "LEFT", -6, 0)
    ToggleAllBags()
    local be = ns.BagShortcuts().EUI_BankFrame
    eq(be.point[2], bank._bagsBtn, "the bank: left of Show Bags")
    eq(bank._searchBox.point[2], be, "its search box ends at ours")
    bank:Hide(); bank:Show()
    eq(be.point[2], bank._bagsBtn)
    eq(bank._searchBox.point[2], be)
    coin:Show()
    edge = coin
    eui:SyncHeaderIcons()
    eq(e.point[2], coin, "a new icon: ours moves left of it")
    eq(eui._searchBox.point[2], e)
end)

test("the bags window resizes: width sets the columns, height how tall before it scrolls; both remembered", function()
    local ns = wow.load(FILES)
    wow.ns = ns
    wow.setBag(0, 20, {})
    for bag = 6, 8 do wow.setBag(bag, 98, {}) end
    wow.login(nil)
    ns.ShowBags(nil, "bags")
    local f = AltsForeverBagsFrame
    local function place(i) return f.slots[i].point[4], f.slots[i].point[5] end
    eq(f:GetWidth(), 12 * 2 + 14 * 39 - 3, "14 columns to start")
    eq(select(2, place(15)), -20 - 39, "slot 15 starts the second row")
    -- Drag the grip narrower: the grid reflows as soon as fewer columns fit.
    f.grip.scripts.OnMouseDown(f.grip)
    f:SetWidth(12 * 2 + 10 * 39 - 3 + 5)
    f:SetHeight(300)
    f.scripts.OnSizeChanged(f, f:GetWidth(), 300)
    eq(select(2, place(11)), -20 - 39, "10 columns: slot 11 starts the second row")
    eq(f:GetHeight(), 300, "the height follows the drag")
    f.grip.scripts.OnMouseUp(f.grip)
    eq(AltsForeverDB.bagsCols, 10)
    -- At 10 columns the filter box has a row of its own under the top row (28 more).
    eq(AltsForeverDB.bagsHeight, 300 - 88 - 34)
    eq(f:GetWidth(), 12 * 2 + 10 * 39 - 3, "snapped to whole slots")
    eq(f:GetHeight(), 88 + 3 * 39 + 34, "20 slots fit: the window shrinks to them (never below 3 rows)")
    eq(f.holder.point[5], -88, "the slots under the box's row")
    -- The bank is taller than the chosen height: it scrolls at that height.
    wow.fire("BANKFRAME_OPENED")
    ns.ShowBags(nil, "bank")
    eq(f.holder:GetHeight(), 300 - 88 - 34)
    -- Remembered after a reload.
    local saved = AltsForeverDB
    ns = wow.load(FILES)
    wow.ns = ns
    wow.login(saved)
    ns.ShowBags(nil, "bags")
    eq(AltsForeverBagsFrame:GetWidth(), 12 * 2 + 10 * 39 - 3)
    -- Dragging back to 14 forgets the setting.
    f = AltsForeverBagsFrame
    f.grip.scripts.OnMouseDown(f.grip)
    f:SetWidth(12 * 2 + 14 * 39 - 3)
    f.scripts.OnSizeChanged(f, f:GetWidth(), f:GetHeight())
    f.grip.scripts.OnMouseUp(f.grip)
    eq(AltsForeverDB.bagsCols, nil)
    -- As narrow as the game's bank, 8 across, and no narrower.
    eq(f.resizeBounds[1], 12 * 2 + 8 * 39 - 3, "the grip stops at 8")
    f.grip.scripts.OnMouseDown(f.grip)
    f:SetWidth(12 * 2 + 6 * 39 - 3)
    f.scripts.OnSizeChanged(f, f:GetWidth(), f:GetHeight())
    f.grip.scripts.OnMouseUp(f.grip)
    eq(AltsForeverDB.bagsCols, 8)
    eq(f:GetWidth(), 12 * 2 + 8 * 39 - 3)
end)

test("our windows come to the front when opened or clicked, so they never draw through each other", function()
    local ns = wow.load(FILES)
    wow.ns = ns
    wow.login({ v = 2, chars = { ["Tarn Moon"] = alt("Tarn Moon", "DRUID", { level = 20, reps = {} }) } })
    ns.ToggleOverview(true)
    ns.ShowBags(nil, "bags")
    ns.ToggleReputation()
    ns.ShowGear("Tarn Moon")
    for _, name in ipairs({ "AltsForeverFrame", "AltsForeverBagsFrame", "AltsForeverRepFrame", "AltsForeverCharacterFrame" }) do
        local f = _G[name]
        eq(f.toplevel, true, name .. ": raised when clicked")
        assert((f.raised or 0) > 0, name .. ": raised when opened")
    end
end)

test("the bags window plays the game's bag sounds when it opens and closes, and only then", function()
    local ns = wow.load(FILES)
    wow.ns = ns
    wow.setBag(0, 4, {})
    wow.login(nil)
    ns.ShowBags(nil, "bags")
    eq(table.concat(wow.sounds, ","), "862", "open")
    AltsForeverBagsFrame.bank.scripts.OnClick(AltsForeverBagsFrame.bank)
    eq(#wow.sounds, 1, "switching views is silent")
    ns.ShowBags(nil, "bank")
    eq(table.concat(wow.sounds, ","), "862,863", "close")
end)

test("a bag's name that loads late replaces 'Bag n'; an item that never loads stops asking after a few tries", function()
    local ns = wow.load(FILES)
    wow.ns = ns
    wow.setBag(0, 2, { [1] = { 100, 1 } })
    wow.setBag(1, 2, { [2] = { 101, 1 } })
    wow.inventory[31] = 4245
    wow.itemQuality[100], wow.itemQuality[101] = 1, 1
    wow.login(nil)
    AltsForeverDB.bagsSplit = true
    wow.timers = {}
    ns.ShowBags(nil, "bags")
    eq(bagsHeadings(), "Backpack|cff9d9d9d  (1 / 2)|r | Bag 1|cff9d9d9d  (1 / 2)|r", "the bag's name isn't loaded")
    wow.itemNames[4245] = "Red Linen Bag"
    runTimers()
    eq(bagsHeadings(), "Backpack|cff9d9d9d  (1 / 2)|r | Red Linen Bag|cff9d9d9d  (1 / 2)|r", "filled in once it loads")
    eq(#wow.timers, 0, "nothing else to wait for")
    -- Item 102's quality never comes: a few tries, then no more.
    wow.setBag(0, 2, { [1] = { 100, 1 }, [2] = { 102, 1 } })
    bagsChanged(0)
    local tries = 0
    for _ = 1, 20 do
        if #wow.timers == 0 then break end
        tries = tries + 1
        runTimers()
    end
    eq(#wow.timers, 0, "stopped")
    assert(tries <= 5, tries)
    -- Opening it again asks afresh.
    AltsForeverBagsFrame:Hide()
    ns.ShowBags(nil, "bags")
    eq(AltsForeverBagsFrame:IsShown(), true)
    eq(#wow.timers, 1)
end)

local DAGGER = "|cff1eff00|Hitem:2632::::::::36:1486:::1:12754::::::|h[Curved Dagger of Intellect]|h|r"
local ENCHANTED = "|cff1eff00|Hitem:9624:8486:::::::36:1486::11:::::::|h[Triprunner Dungarees]|h|r"
local PLAIN = "|cffffffff|Hitem:2633::::::::36:1486::11:::::::|h[Plain Dagger]|h|r"

test("weapons and armour with a random bonus or enchant keep their link; nothing else is read or stored", function()
    local ns = wow.load(FILES)
    wow.itemClass[2632], wow.itemClass[9624], wow.itemClass[2633] = 2, 4, 2
    wow.setBag(0, 5, { [1] = { 2632, 1, DAGGER }, [2] = { 2589, 20 }, [4] = { 2633, 1, PLAIN } })
    wow.login(nil)
    eq(ns.char.links[0][1], DAGGER, "its bonus ID kept")
    eq(ns.char.links[0][4], nil, "a plain weapon: its ID says it all")
    eq(wow.linkReads, 2, "only the two weapons were read, not the cloth")
    -- The bank: an enchanted item; its own table, kept apart from the bags'.
    wow.setBag(6, 3, { [2] = { 9624, 1, ENCHANTED } })
    wow.fire("BANKFRAME_OPENED")
    eq(ns.char.links[6][2], ENCHANTED)
    eq(ns.char.links[0][1], DAGGER, "the bags' links untouched by a bank scan")
    -- Moved, then gone: the slot follows, and nothing is left behind.
    wow.setBag(0, 5, { [3] = { 2632, 1, DAGGER } })
    bagsChanged(0)
    eq(ns.char.links[0][1], nil); eq(ns.char.links[0][3], DAGGER)
    wow.setBag(0, 5, {})
    bagsChanged(0)
    eq(ns.char.links[0], nil, "no table for a bag without any")
    wow.bankOpen = nil
    wow.fire("BANKFRAME_CLOSED")
    wow.setBag(6, 3, {})
    wow.fire("BANKFRAME_OPENED")
    eq(ns.char.links, nil, "none left: no field at all")
    eq(ns.SpecialLink(PLAIN), nil)
    eq(ns.SpecialLink("|Hitem:2632::::::1012::36:1486::::::::|h[x]|h"), "|Hitem:2632::::::1012::36:1486::::::::|h[x]|h", "an old-style suffix ID")
end)

test("the bags window shows an item with a bonus as itself: its tooltip and shift-click use its link", function()
    local ns = wow.load(FILES)
    wow.ns = ns
    wow.itemClass[2632], wow.itemClass[2633] = 2, 2
    wow.setBag(0, 3, { [1] = { 2632, 1, DAGGER }, [2] = { 2633, 1, PLAIN } })
    wow.login(nil)
    ns.ShowBags(nil, "bags")
    local f = AltsForeverBagsFrame
    local dagger, plain = f.slots[1], f.slots[2]
    GameTooltip.itemID, GameTooltip.hyperlink = nil, nil
    dagger.scripts.OnEnter(dagger)
    eq(GameTooltip.hyperlink, DAGGER, "of Intellect, with its stats")
    eq(GameTooltip.itemID, nil)
    plain.scripts.OnEnter(plain)
    eq(GameTooltip.itemID, 2633, "a plain one as before")
    wow.modified = true
    dagger.scripts.OnClick(dagger)
    eq(wow.chatLinks[#wow.chatLinks], DAGGER)
    wow.modified = nil
    eq(select(6, ns.BagsShown())[1], DAGGER)
    -- A slot reused for a plain item forgets the link.
    wow.setBag(0, 3, { [1] = { 2633, 1 } })
    bagsChanged(0)
    dagger.scripts.OnEnter(dagger)
    eq(GameTooltip.itemID, 2633)
end)

test("a damaged links table is repaired at load", function()
    local ns = wow.load(FILES)
    local c = alt("Tarn Moon", "DRUID", { links = { [0] = { [1] = DAGGER, [2] = 5, x = DAGGER }, [1] = "bad", y = {}, [6] = {} } })
    wow.login({ v = 2, chars = { ["Tarn Moon"] = c } })
    local links = AltsForeverDB.chars["Tarn Moon"].links
    eq(links[0][1], DAGGER); eq(links[0][2], nil); eq(links[0].x, nil)
    eq(links[1], nil); eq(links.y, nil); eq(links[6], nil, "an empty bag's table goes")
end)

test("the Mail view: what was in the mailbox when last opened, saying newer mail isn't shown", function()
    local ns = wow.load(FILES)
    wow.ns = ns
    wow.now = 1000000
    wow.login({ v = 2, chars = { ["Alt"] = alt("Alt", "WARRIOR", {}) } })
    local f
    ns.ShowBags(nil, "mail")
    f = AltsForeverBagsFrame
    eq(f.mail.highlightLocked, true); eq(f.bags.highlightLocked, false)
    eq(f.split:IsEnabled(), false, "By bag means nothing for mail")
    eq(f.empty:IsShown(), true)
    assert(f.empty.text:find("Mailbox not seen yet", 1, true), f.empty.text)
    eq(f.note:IsShown(), false)
    eq(f.seen.text, "")
    -- Open the mailbox: two letters, linen in both.
    wow.fire("MAIL_SHOW")
    wow.inbox = { { { 2589, 20 }, { 4306, 2 }, days = 20 }, { { 2589, 5 }, days = 3 } }
    wow.fire("MAIL_INBOX_UPDATE")
    eq(ns.char.mailAt, 1000000)
    eq(bagsGrid(), "2589x25 4306x2", "one slot per item, with its total")
    eq(f.empty:IsShown(), false)
    eq(f.note:IsShown(), true)
    assert(f.note.text:find("Newer mail isn't shown", 1, true), f.note.text)
    eq(f.info.text, "", "no free slots in a mailbox")
    wow.now = 1000000 + 3 * 86400
    ns.ShowBags(nil, "bags"); ns.ShowBags(nil, "mail")
    assert(f.seen.text:find("Mailbox last opened: 3d ago", 1, true), f.seen.text)
    -- Emptied: says so, and still when.
    wow.inbox = {}
    wow.fire("MAIL_INBOX_UPDATE")
    eq(f.empty:IsShown(), true)
    assert(f.empty.text:find("empty when this character last opened it", 1, true), f.empty.text)
    assert(f.seen.text:find("Mailbox last opened", 1, true), f.seen.text)
    -- Mail you send another character is in theirs at once, though they haven't opened it.
    wow.outbox = { { 2589, 5 } }
    SendMail("Alt", "", "")
    wow.fire("MAIL_SEND_SUCCESS")
    ns.ShowBags("Alt", "mail")
    eq(bagsGrid(), "2589x5")
    eq(f.seen.text, "", "their mailbox itself never seen")
    -- The character menu opens it too.
    f:Hide()
    ns.ShowCharacterMenu(UIParent, "Alt")
    wow.menuItem("Mail").fn()
    eq(f:IsShown(), true); eq(select(2, ns.BagsState()), "mail")
    wow.now = nil
end)

test("with an item lit, Bags, Bank and Mail say how many the shown character has there; the row still fits", function()
    local ns = wow.load(FILES)
    wow.ns = ns
    wow.login({ v = 2, chars = {
        ["Tarn Moon"] = alt("Tarn Moon", "DRUID", { bags = { [4306] = 12 }, bank = { [4306] = 40 }, mail = { [4306] = 3 } }),
        ["Big Stack"] = alt("Big Stack", "PRIEST", { bags = { [4306] = 1200 }, bank = { [4306] = 4000 }, mail = { [4306] = 300 } }),
    } })
    ns.ShowBags("Tarn Moon", "bags")
    local f = AltsForeverBagsFrame
    -- Where the filter box's left edge is anchored (the fake keeps only the last point).
    local anchors = {}
    f.filter.SetPoint = function(self, p, rel, ...) anchors[p] = rel; self.point = { p, rel, ... } end
    -- Text widths as the columns tests' fake font: 6 per character.
    for _, v in ipairs({ "bags", "bank", "mail" }) do
        local b = f[v]
        b.GetFontString = function() return { GetStringWidth = function() return textWidth(b.text or "") end } end
    end
    f.split.label.GetStringWidth = function(self) return textWidth(self.text or "") end
    local name = { SetWidth = function(self, w) self.width = w end }
    f.who.GetFontString = function() return name end
    local function texts() return f.bags.text .. " | " .. f.bank.text .. " | " .. f.mail.text end
    ns.ShowBags("Tarn Moon", "bags")
    eq(texts(), "Bags | Bank | Mail", "nothing lit: just the words")
    -- Lit from the search: how many of it, not how many slots.
    ns.ShowBags("Tarn Moon", "bags", 4306)
    eq(texts(), "Bags (12) | Bank (40) | Mail (3)")
    eq(f.bags.width, 9 * 6 + 20, "sized to its text")
    -- 14 columns: the filter box and search button end the row (10 + 80 + 6 + 22 at least).
    eq(anchors.LEFT, f.split, "the box in the row")
    eq(f.split.label.shown, false, "with the numbers and the box, 'By bag' gives up its words")
    local function inRow()
        return f.who.width + 4 + f.bags.width + 4 + f.bank.width + 4 + f.mail.width + 4 + 24 + 118
    end
    assert(inRow() <= f:GetWidth() - 24, "fits: " .. inRow())
    f.clear.scripts.OnClick(f.clear)
    eq(f.split.label.shown, true, "nothing lit: room for 'By bag' and the box")
    eq(anchors.LEFT, f.split.label, "the box after the words")
    ns.ShowBags("Tarn Moon", "bags", 4306)
    -- Another character: their numbers; a place without it has none.
    ns.char.bags[4306] = nil
    ns.ShowBags(ns.charKey, "bags", 4306)
    eq(texts(), "Bags | Bank | Mail")
    -- A narrow window (10 columns): the row must fit inside it.
    local function width(n)
        f.grip.scripts.OnMouseDown(f.grip)
        f:SetWidth(12 * 2 + n * 39 - 3)
        f.scripts.OnSizeChanged(f, f:GetWidth(), f:GetHeight())
        f.grip.scripts.OnMouseUp(f.grip)
    end
    width(10)
    local room = f:GetWidth() - 12 * 2
    local function row()
        local w = f.who.width + 4 + f.bags.width + 4 + f.bank.width + 4 + f.mail.width + 4 + 24
        if f.split.label.shown then w = w + 6 + textWidth(f.split.label.text) end
        return w
    end
    eq(f.split.label.shown, true, "no numbers: 'By bag' fits at 10 columns")
    eq(f.who.width, 140)
    ns.ShowBags("Tarn Moon", "bags", 4306)
    eq(f.split.label.shown, false, "numbers: 'By bag' gives up its words")
    assert(row() <= room, "fits: " .. row() .. " of " .. room)
    ns.ShowBags("Big Stack", "bags", 4306)
    eq(texts(), "Bags (1200) | Bank (4000) | Mail (300)")
    assert(f.who.width < 140 and f.who.width >= 80, "the character button gives up width: " .. f.who.width)
    eq(name.width, f.who.width - 16, "its name is cut to fit inside it")
    assert(row() <= room, "fits: " .. row() .. " of " .. room)
    -- The narrowest (8 columns, as the game's bank): even with the character button at its
    -- narrowest the numbers don't fit, so they go (the character menu has them).
    width(8)
    eq(f:GetWidth(), 12 * 2 + 8 * 39 - 3, "8 columns")
    room = f:GetWidth() - 12 * 2
    eq(texts(), "Bags | Bank | Mail", "numbers dropped")
    eq(f.split.label.shown, false)
    assert(f.who.width >= 80, "the character button: " .. f.who.width)
    assert(row() <= room, "fits: " .. row() .. " of " .. room)
    ns.ShowBags("Tarn Moon", "bags", 4306)
    eq(texts(), "Bags | Bank | Mail")
    assert(row() <= room, "fits: " .. row() .. " of " .. room)
    width(10)
    eq(texts(), "Bags (12) | Bank (40) | Mail (3)", "wider again: the numbers come back")
    -- Cleared: back to the words, and room for 'By bag' again.
    f.clear.scripts.OnClick(f.clear)
    eq(texts(), "Bags | Bank | Mail")
    eq(f.split.label.shown, true)
    eq(f.who.width, 140)
end)

test("the footer fits the narrowest window: the time line shortens to the time, then goes; a lit name is cut", function()
    local ns = wow.load(FILES)
    wow.ns = ns
    wow.now = 2000000000
    wow.itemNames[4306] = string.rep("x", 30)
    wow.login({ v = 2, chars = {
        ["Tarn Moon"] = alt("Tarn Moon", "DRUID", { bank = { [4306] = 40 }, bankAt = wow.now - 3 * 86400, money = 5 }),
    } })
    ns.ShowBags("Tarn Moon", "bank")
    local f = AltsForeverBagsFrame
    local function measure(fs) fs.GetStringWidth = function(self) return textWidth(self.text or "") end end
    for _, fs in ipairs({ f.info, f.seen, f.stop, f.clear.text }) do measure(fs) end
    f.money.GetStringWidth = function() return 120 end
    local function width(n)
        f.grip.scripts.OnMouseDown(f.grip)
        f:SetWidth(12 * 2 + n * 39 - 3)
        f.scripts.OnSizeChanged(f, f:GetWidth(), f:GetHeight())
        f.grip.scripts.OnMouseUp(f.grip)
    end
    local full, ago = ns.L["Bank last visited: %s"]:format(ns.FormatAgo(3 * 86400)), ns.FormatAgo(3 * 86400)
    local function seen() return (f.seen.text or ""):gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", "") end
    ns.ShowBags("Tarn Moon", "bank")
    eq(seen(), full, "14 columns: the whole line")
    width(8)
    eq(seen(), ago, "8 columns: the time alone")
    local room = f:GetWidth() - 12 * 2 - 2 - 14
    assert(textWidth(f.info.text or "") + 20 + textWidth(f.seen.text) + 20 + 120 <= room, "fits")
    -- Lit from the search: the name is cut to fit and the time line gives way.
    ns.ShowBags("Tarn Moon", "bank", 4306)
    eq(f.clear.text.width, 60, "the name cut short")
    eq(f.clear.width, 80)
    eq(seen(), "", "no room for the time")
    width(14)
    eq(f.clear.text.width, 0, "wider: the whole name")
    eq(f.clear.width, textWidth(f.clear.text.text) + 20)
    wow.now = nil
end)

-- Types into the bags window's filter box, as the player would.
local function filterType(text)
    local box = AltsForeverBagsFrame.filter
    box:SetText(text)
    box.scripts.OnTextChanged(box, true)
end

test("the filter box lights what matches in the bags window; the search button after it takes the text along", function()
    local ns = wow.load(FILES)
    wow.ns = ns
    wow.item(2589, "Linen Cloth", {})
    wow.item(2996, "Bolt of Linen Cloth", {})
    wow.item(4306, "Silk Cloth", {})
    wow.item(2770, "Copper Ore", {})
    wow.login({ v = 2, chars = {
        ["Aldric"] = alt("Aldric", "MAGE", { realm = "Realm", bags = {} }),
        ["Tarn Moon"] = alt("Tarn Moon", "DRUID", { realm = "Realm", bags = { [2589] = 5, [2770] = 3 }, bank = { [2996] = 2 } }),
        ["Bram"] = alt("Bram", "PRIEST", { realm = "Realm", bags = { [2589] = 20 }, mail = { [4306] = 2 } }),
        ["Far Away"] = alt("Far Away", "WARRIOR", { realm = "Elsewhere", bags = { [4306] = 9 } }),
    } })
    -- Aldric is the one logged in (the fake's player): the scan empties his saved bags.
    ns.ShowBags("Tarn Moon", "bags")
    local f = AltsForeverBagsFrame
    eq(f.filter ~= nil and f.searchButton == f.find, true)
    eq(f.find.point[1], "TOPRIGHT", "the search button ends the top row")
    eq(ns.BagsLighting(), false)
    -- Every word, any order, any case: Linen Cloth and Bolt of Linen Cloth, not Silk.
    filterType("CLOTH linen")
    local _, view, set, text = ns.BagsState()
    eq(view, "bags", "stays on what you're looking at")
    eq(set[2589] and set[2996] and not set[4306] and not set[2770], true)
    eq(text, "CLOTH linen", "the footer says it as typed")
    eq(f.bank.text, "Bank (2)", "the other views count theirs")
    -- The arrows go to other characters with some (Bram has linen).
    eq(f.next:IsShown(), true)
    -- Another character from the menu keeps it.
    ns.BagsStep(1)
    eq(ns.BagsShownKey() ~= nil, true)
    eq(select(3, ns.BagsState()) == set, true, "still lit on the next character")
    -- A character of another ruleset shown: their items are matched too.
    ns.ShowBags("Far Away", "bags")
    eq(f.filter.text, "", "opening another character from outside empties the box")
    filterType("silk")
    eq(select(3, ns.BagsState())[4306], true)
    -- Emptying the box puts every slot back.
    filterType("")
    eq(ns.BagsLighting(), false)
    -- Escape: empties, then lets go.
    filterType("ore")
    eq(select(3, ns.BagsState())[2770], true)
    f.filter.scripts.OnEscapePressed(f.filter)
    eq(f.filter.text, "")
    eq(ns.BagsLighting(), false, "Escape emptied it")
    -- The "Showing" line's cross empties the box too.
    filterType("ore")
    f.clear.scripts.OnClick(f.clear)
    eq(f.filter.text, "")
    eq(ns.BagsLighting(), false)
    -- The search button takes the text to the search window, which looks everywhere.
    ns.ShowBags("Tarn Moon", "bags")
    filterType("linen")
    f.searchButton.scripts.OnClick(f.searchButton)
    eq(AltsForeverSearchFrame:IsShown(), true)
    eq(AltsForeverSearchBox.text, "linen", "the search starts from it")
    eq(f.filter.text, "", "and the box lets go")
    AltsForeverSearchFrame:Hide()
    -- Empty box: the button just opens the search.
    f.searchButton.scripts.OnClick(f.searchButton)
    eq(AltsForeverSearchFrame:IsShown(), true)
    AltsForeverSearchFrame:Hide()
    -- Closing the window empties it.
    filterType("ore")
    f:Hide()
    eq(f.filter.text, "")
end)

test("the filter box: names still loading are matched once they arrive; a bag scan is matched too", function()
    local ns = wow.load(FILES)
    wow.ns = ns
    wow.item(2589, "Linen Cloth", {})
    wow.login({ v = 2, chars = {
        ["Aldric"] = alt("Aldric", "MAGE", { realm = "Realm", bags = {} }),
        ["Tarn Moon"] = alt("Tarn Moon", "DRUID", { realm = "Realm", bags = { [2589] = 5, [4306] = 3 } }),
    } })
    ns.ShowBags("Tarn Moon", "bags")
    filterType("cloth")
    eq(select(3, ns.BagsState())[4306], nil, "Silk Cloth not loaded yet")
    eq(select(3, ns.BagsState())[2589], true)
    local queued = #wow.timers
    filterType("cloth ")
    eq(#wow.timers, queued, "trimmed, the same search: not matched again")
    wow.itemNames[4306] = "Silk Cloth"
    runTimers()
    eq(select(3, ns.BagsState())[4306], true, "matched a second later")
    -- Your own bags scanned while it lights: new items are matched too.
    wow.item(2770, "Copper Ore", {})
    ns.ShowBags("Aldric", "bags")
    filterType("ore")
    eq(select(3, ns.BagsState())[2770], nil, "nobody has ore yet")
    wow.setBag(0, 20, { [1] = { 2770, 4 } })
    wow.fire("BAG_UPDATE", 0)
    wow.fire("BAG_UPDATE_DELAYED")
    eq(ns.char.bags[2770], 4)
    eq(select(3, ns.BagsState())[2770], true, "lit after the scan")
    -- The same with another character shown: your scan still adds the match.
    wow.item(2771, "Tin Ore", {})
    ns.ShowBags("Tarn Moon", "bags")
    filterType("tin")
    eq(select(3, ns.BagsState())[2771], nil)
    wow.setBag(0, 20, { [1] = { 2770, 4 }, [2] = { 2771, 2 } })
    wow.fire("BAG_UPDATE", 0)
    wow.fire("BAG_UPDATE_DELAYED")
    eq(select(3, ns.BagsState())[2771], true, "lit while Tarn is shown")
    eq(AltsForeverBagsFrame.filter.text, "tin")
end)
