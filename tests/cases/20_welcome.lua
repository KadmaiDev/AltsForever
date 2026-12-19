-- Tests: the settings page and the first-run experience. Loaded by tests/run.lua.

-- Shows our Options page as Blizzard's panel would, and returns it.
function showOptionsPage()
    local page = wow.settings
    assert(page and page.registered, "the page is registered")
    page.frame.scripts.OnShow(page.frame)
    return page.frame
end

test("the Options page is built the first time the Options window shows it", function()
    wow.load(FILES)
    wow.login(nil)
    local f = wow.settings.frame
    eq(f:IsShown(), false, "starts hidden, so the window's Show() fires OnShow")
    f:Show() -- what the Options window does when you pick Alts Forever
    assert(f.built and f.logo, "not blank on the first visit")
end)

test("Options > AddOns > Alts Forever: logo, Open overview, and the seventeen settings as tick boxes", function()
    wow.load(FILES)
    wow.login(nil)
    eq(wow.settings.name, "Alts Forever")
    local f = showOptionsPage()
    eq(f.logo.texture, "Interface\\AddOns\\AltsForever\\media\\logo.tga", "the full logo")
    local names = {}
    for _, check in ipairs(f.checks) do names[#names + 1] = check.label.text end
    eq(table.concat(names, " | "), "Show Alts Forever in tooltips | Show alts' gold on bag money | Show alts on the XP and reputation bars | Show craftable upgrades on the character sheet | Show craftable upgrades when inspecting a player | Send mail to alts | Show session stats | Legacy reminders | Cooldown reminders | Save item names for use outside the game | Show minimap button | Larger text in Alts Forever's windows | Open the overview when you start playing | Overview: show other rulesets and factions | Count other rulesets and factions in gold totals | Fill in the To box from these rules | Show the Pack button at the mailbox | Name each character's class in the mailbox's lists | Sync by itself when both are online | Tell me what's new after an update")
    -- The tick boxes show and change the same settings as the menu and commands.
    local stats, minimap = f.checks[7], f.checks[11]
    eq(stats:GetChecked(), false, "session stats off by default")
    eq(minimap:GetChecked(), true)
    stats:SetChecked(true)
    stats.scripts.OnClick(stats)
    eq(AltsForeverDB.statsOn, true)
    minimap:SetChecked(false)
    minimap.scripts.OnClick(minimap)
    eq(AltsForeverMinimapButton:IsShown(), false)
    SlashCmdList.ALTSFOREVER("minimap") -- changed elsewhere: the page shows it next time
    f.scripts.OnShow(f)
    eq(minimap:GetChecked(), true)
    -- Hovering explains each one.
    stats.scripts.OnEnter(stats)
    assert(GameTooltip.lines[2][1]:find("Off by default", 1, true))
    -- Open overview: the panel closes first, the overview opens a moment later.
    wow.settingsShown = true
    f.open.scripts.OnClick(f.open)
    eq(wow.settingsShown, false, "Options closed first")
    for _, fn in ipairs(wow.timers) do fn() end
    eq(AltsForeverFrame:IsShown(), true)
end)

test("the Options page uses none of Blizzard's setting objects (they run through Blizzard's settings code)", function()
    local text = assert(io.open("Options.lua")):read("*a"):gsub("%-%-[^\n]*", "")
    for _, name in ipairs({ "RegisterProxySetting", "RegisterAddOnSetting", "RegisterVerticalLayoutCategory",
        "Settings.CreateCheckbox", "CreateSettingsButtonInitializer" }) do
        assert(not text:find(name, 1, true), "Options.lua uses " .. name)
    end
end)

test("the options menu has Settings..., which opens the page", function()
    wow.load(FILES)
    wow.login(nil)
    AltsForever_OnAddonCompartmentClick("AltsForever", "RightButton", UIParent)
    local timers = #wow.timers
    eq(wow.menuItem("Settings...").fn(), nil, "returns nothing, so the menu closes (a return value is a MenuResponse)")
    eq(wow.settingsOpened, 77, "straight from the click: the game blocks opening the Options window from a timer")
    eq(#wow.timers, timers, "no timer")
    -- In combat the game blocks it: say so instead.
    wow.settingsOpened = nil
    wow.inCombat = true
    wow.printed = {}
    AltsForever_OnAddonCompartmentClick("AltsForever", "RightButton", UIParent)
    wow.menuItem("Settings...").fn()
    eq(wow.settingsOpened, nil)
    assert(wow.printed[1]:find("during combat", 1, true), wow.printed[1])
    wow.inCombat = nil
end)

test("/af settings (or options, config) opens the Options page; /af help still lists the commands", function()
    wow.load(FILES)
    wow.login(nil)
    for _, word in ipairs({ "settings", "Options", "config" }) do
        wow.settingsOpened = nil
        wow.printed = {}
        SlashCmdList.ALTSFOREVER(word)
        eq(wow.settingsOpened, 77, word)
        eq(#wow.printed, 0, word .. ": no help text")
    end
    wow.printed = {}
    SlashCmdList.ALTSFOREVER("help")
    assert(table.concat(wow.printed, " "):find("/af settings opens the Options page", 1, true))
end)

test("without Blizzard's settings API the addon still works, with no Settings... entry", function()
    wow.load(FILES)
    Settings = nil
    wow.login(nil)
    AltsForever_OnAddonCompartmentClick("AltsForever", "RightButton", UIParent)
    for _, item in ipairs(wow.menu.items) do assert(item.text ~= "Settings...", "no entry") end
end)

local function runTimers() for _, fn in ipairs(wow.timers) do fn() end end

test("a fresh install says how to use Alts Forever, once", function()
    wow.load(FILES)
    wow.login(nil)
    runTimers()
    local text = table.concat(wow.printed, "\n")
    assert(text:find("Welcome!", 1, true), text)
    assert(text:find("Options > AddOns > Alts Forever", 1, true), text)
    assert(text:find("bank, mailbox and profession windows", 1, true), text)
    eq(AltsForeverDB.welcomed, true)
    -- Next session: nothing.
    local saved = AltsForeverDB
    wow.load(FILES)
    wow.login(saved)
    runTimers()
    eq(#wow.printed, 0)
end)

test("existing players never see the welcome; a new character gets one line", function()
    wow.load(FILES)
    wow.login({ v = 2, chars = { ["Aldric"] = alt("Aldric", "MAGE", {}) } })
    runTimers()
    eq(#wow.printed, 0, "an existing player on a known character: nothing")
    eq(AltsForeverDB.welcomed, true, "and they never will")
    local saved = AltsForeverDB
    wow.load(FILES)
    wow.player.name = "Tarn Moon"
    wow.login(saved)
    runTimers()
    eq(#wow.printed, 1)
    assert(wow.printed[1]:find("Now tracking Tarn Moon", 1, true), wow.printed[1])
end)

test("with only one character the overview says how to add the others", function()
    wow.load(FILES)
    wow.login(nil)
    SlashCmdList.ALTSFOREVER("")
    assert(AltsForeverFrame.credit.text:find("Log in on your other characters once", 1, true))
    local saved = AltsForeverDB
    saved.chars["Brak Stone"] = alt("Brak Stone", "WARRIOR", {})
    wow.load(FILES)
    wow.login(saved)
    SlashCmdList.ALTSFOREVER("")
    eq(AltsForeverFrame.credit.text, "Alts Forever by Kadmai")
end)

-- Sub-pages under Alts Forever in the Options list (owner, 2026-12-03: the one page was
-- full): Tooltips, Upgrades, Mail, Extras, each its own canvas.
test("the Options page has sub-pages: each setting on its page, a button to each, mail and sync boxes", function()
    local ns = wow.load(FILES)
    wow.login(nil)
    local names = {}
    for _, sub in ipairs(wow.subSettings) do
        names[#names + 1] = sub.name
        eq(sub.parent, wow.settings, sub.name .. ": under Alts Forever")
        eq(sub.added, nil, sub.name .. ": made before the category is added, as other addons do")
    end
    eq(table.concat(names, " | "), "Tooltips | Upgrades | Mail | Extras")
    eq(wow.settings.registered, true)
    -- Showing any one page builds them all, once.
    local mail = wow.subSettings[3].frame
    eq(mail, ns.OptionsPage("mail"))
    mail:Show()
    mail.scripts.OnShow(mail)
    local f = ns.OptionsPanel()
    eq(f.built, true)
    local checks = #f.checks
    eq(checks, 20)
    f.scripts.OnShow(f)
    eq(#f.checks, checks, "built once")
    -- Where each box went.
    local where = {}
    for _, check in ipairs(f.checks) do
        local page = check.page == f and "main" or nil
        for id in pairs({ tooltips = 1, upgrades = 1, mail = 1, extras = 1 }) do
            if check.page == ns.OptionsPage(id) then page = id end
        end
        where[#where + 1] = check.label.text .. "=" .. tostring(page)
    end
    eq(table.concat(where, "\n"), table.concat({
        "Show Alts Forever in tooltips=tooltips", "Show alts' gold on bag money=tooltips",
        "Show alts on the XP and reputation bars=tooltips",
        "Show craftable upgrades on the character sheet=upgrades", "Show craftable upgrades when inspecting a player=upgrades",
        "Send mail to alts=mail", "Show session stats=extras", "Legacy reminders=extras", "Cooldown reminders=extras",
        "Save item names for use outside the game=extras", "Show minimap button=main",
        "Larger text in Alts Forever's windows=main", "Open the overview when you start playing=main",
        "Overview: show other rulesets and factions=main", "Count other rulesets and factions in gold totals=main",
        "Fill in the To box from these rules=mail", "Show the Pack button at the mailbox=mail", "Name each character's class in the mailbox's lists=mail",
        "Sync by itself when both are online=extras", "Tell me what's new after an update=extras" }, "\n"))
    eq(f.modes.counts.frame:GetParent(), ns.OptionsPage("tooltips"), "the grid on Tooltips")
    eq(f.weights:GetParent(), ns.OptionsPage("upgrades"), "Upgrade weights... on Upgrades")
    eq(f.slider:GetParent(), f, "window size on the main page")
    -- Every page has the same top: the logo, Open overview and a button to each page, General
    -- (the main page) first, straight from the click; the page shown has its own greyed.
    local ids = { "general", "tooltips", "upgrades", "mail", "extras" }
    for _, at in ipairs(ids) do
        local p = at == "general" and f or ns.OptionsPage(at)
        assert(p.logo and p.open, at .. ": the header")
        for i, id in ipairs(ids) do
            local b = p.pageButtons[id]
            eq(b.text, i == 1 and "General" or wow.subSettings[i - 1].name)
            eq(b:IsEnabled(), id ~= at, at .. ": " .. id)
            wow.settingsOpened = nil
            b.scripts.OnClick(b)
            eq(wow.settingsOpened, i == 1 and 77 or wow.subSettings[i - 1]:GetID(), at .. ": " .. id)
        end
    end
    -- Open overview works from a sub-page too.
    wow.settingsShown = true
    local open = ns.OptionsPage("extras").open
    open.scripts.OnClick(open)
    eq(wow.settingsShown, false, "Options closed first")
    for _, fn in ipairs(wow.timers) do fn() end
    eq(AltsForeverFrame:IsShown(), true)
    AltsForeverFrame:Hide()
    wow.timers = {}
    -- The mail rules' boxes change the same settings as the Mail rules window, and grey out
    -- while Send mail to alts is off, keeping their ticks.
    local fill, pack, sendmail, auto, classes = f.checks[16], f.checks[17], f.checks[6], f.checks[19], f.checks[18]
    eq(fill:GetChecked(), true); eq(pack:GetChecked(), true)
    pack:SetChecked(false)
    pack.scripts.OnClick(pack)
    eq(AltsForeverDB.mailPackOff, true)
    eq(ns.MailPackOn(), false)
    sendmail:SetChecked(false)
    sendmail.scripts.OnClick(sendmail)
    eq(fill:IsEnabled(), false, "greyed with Send mail to alts off")
    eq(fill:GetChecked(), true, "keeping its tick")
    eq(classes:IsEnabled(), false, "class names greyed too"); eq(classes:GetChecked(), false, "off by default")
    sendmail:SetChecked(true)
    sendmail.scripts.OnClick(sendmail)
    eq(fill:IsEnabled(), true)
    -- Automatic sync, as the Sync window's box and /af sync auto.
    eq(auto:GetChecked(), true)
    auto:SetChecked(false)
    auto.scripts.OnClick(auto)
    eq(AltsForeverDB.syncAutoOff, true)
    SlashCmdList.ALTSFOREVER("sync auto")
    mail.scripts.OnShow(mail)
    eq(auto:GetChecked(), true, "changed elsewhere: shown next time")
    -- Mail rules... closes the Options window, then opens the window.
    wow.settingsShown = true
    f.mailRules.scripts.OnClick(f.mailRules)
    eq(wow.settingsShown, false)
    for _, fn in ipairs(wow.timers) do fn() end
    eq(AltsForeverMailRulesFrame:IsShown(), true)
end)

test("without sub-pages in the settings API there's no page, and the menu has every setting", function()
    wow.load(FILES)
    Settings.RegisterCanvasLayoutSubcategory = nil
    wow.login(nil)
    eq(wow.settings, nil)
    AltsForever_OnAddonCompartmentClick("AltsForever", "RightButton", UIParent)
    eq(wow.menuItem("Settings..."), nil)
    eq(wow.menuItem("Fill in the To box from these rules").kind, "checkbox")
    eq(wow.menuItem("Sync by itself when both are online").kind, "checkbox")
    eq(wow.menuItem("Cooldowns to show", "None seen yet").enabled, false, "the cooldowns chooser too (Codex review)")
end)
