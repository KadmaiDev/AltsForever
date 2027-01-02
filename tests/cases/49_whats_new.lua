-- Tests: What's new after an update (WhatsNew.lua). Loaded by tests/run.lua.
-- Owner's choice (2026-12-09): one chat line with a link, a window only when asked for.

-- A save from before (one character, nothing seen), logged in on `version`.
function wnLogin(saved, version)
    local ns = wow.load(FILES)
    wow.addonVersion = version or "1.16.1"
    wow.login(saved or { v = 2, chars = { ["Brak Stone"] = alt("Brak Stone", "WARRIOR", {}) } })
    local fns = wow.timers
    wow.timers = {}
    for _, fn in ipairs(fns) do fn() end
    return ns
end

function wnSaid()
    for _, line in ipairs(wow.printed) do
        if line:find("Updated to", 1, true) then return line end
    end
end

test("what's new: one chat line after an update, with a link that opens the notes", function()
    local ns = wnLogin()
    local line = wnSaid()
    assert(line and line:find("Updated to 1.16.1.", 1, true), tostring(line))
    assert(line:find("|Haddon:AltsForever:whatsnew|h[What's new]|h", 1, true), line)
    eq(AltsForeverDB.versionSeen, "1.16.1")
    wow.clickLink("addon:AltsForever:whatsnew")
    local f = AltsForeverWhatsNewFrame
    eq(f:IsShown(), true)
    eq(f.title.text, "Alts Forever", "whose window it is")
    eq(f.logo.texture, "Interface\\AddOns\\AltsForever\\media\\logo.tga")
    eq(f.heading.text, "What's new")
    local text = f.body.text
    assert(text:find("Version 1.16.1", 1, true) and text:find("Version 1.16.0", 1, true), text)
    assert(text:find("• A Currency tab in the character window.", 1, true), text)
    assert(text:find("1.16.1", 1, true) < text:find("1.16.0", 1, true), "newest first")
    eq(f.check:GetChecked(), true)
    -- Another addon's link does nothing here.
    f:Hide()
    wow.clickLink("addon:SomeoneElse:whatsnew")
    eq(f:IsShown(), false)
    -- Next login on the same version: nothing more.
    wnLogin(AltsForeverDB)
    eq(wnSaid(), nil)
end)

test("what's new: nothing on a fresh install, nor for a version without notes; never goes back", function()
    wnLogin({ v = 2, chars = {} })
    eq(wnSaid(), nil, "the welcome covers a fresh install")
    eq(AltsForeverDB.versionSeen, "1.16.1")
    -- A newer version whose notes aren't written: remembered, nothing said.
    wnLogin(AltsForeverDB, "1.16.2")
    eq(wnSaid(), nil)
    eq(AltsForeverDB.versionSeen, "1.16.2")
    -- An older copy running (the dev copy, a rollback): nothing, and the newer one is kept.
    wnLogin(AltsForeverDB, "1.16.0")
    eq(wnSaid(), nil)
    eq(AltsForeverDB.versionSeen, "1.16.2")
    -- The window lists every version in the notes, the coming one too on a dev copy.
    local ns = wnLogin(AltsForeverDB, "1.16.0")
    ns.ShowWhatsNew()
    assert(AltsForeverWhatsNewFrame.body.text:find("Version 1.17.0", 1, true), "a dev copy shows the coming release's notes")
end)

test("what's new: skipped updates are told about; turned off it says nothing but keeps count", function()
    local saved = { v = 2, chars = { ["Brak Stone"] = alt("Brak Stone", "WARRIOR", {}) }, versionSeen = "1.15.0" }
    wnLogin(saved)
    assert(wnSaid(), "1.16.0 and 1.16.1 are new")
    -- Off from the window's tick box: the next update says nothing.
    local ns = wnLogin(AltsForeverDB, "1.16.1")
    ns.ShowWhatsNew()
    local f = AltsForeverWhatsNewFrame
    f.check:SetChecked(false)
    f.check.scripts.OnClick(f.check)
    eq(AltsForeverDB.whatsNewOff, true)
    AltsForeverDB.versionSeen = "1.16.0"
    wnLogin(AltsForeverDB, "1.16.1")
    eq(wnSaid(), nil)
    eq(AltsForeverDB.versionSeen, "1.16.1", "counted all the same")
    -- /af new on or off, and alone opens the window.
    SlashCmdList.ALTSFOREVER("new on")
    eq(AltsForeverDB.whatsNewOff, nil)
    SlashCmdList.ALTSFOREVER("new off")
    eq(AltsForeverDB.whatsNewOff, true)
    SlashCmdList.ALTSFOREVER("new")
    eq(AltsForeverWhatsNewFrame:IsShown(), true)
    eq(AltsForeverWhatsNewFrame.check:GetChecked(), false)
end)

test("what's new: in the options menu, and damaged values are dropped at load", function()
    local ns = wnLogin({ v = 2, chars = { ["Brak Stone"] = alt("Brak Stone", "WARRIOR", {}) }, versionSeen = 5, whatsNewOff = "yes" })
    eq(AltsForeverDB.whatsNewOff, nil)
    eq(AltsForeverDB.versionSeen, "1.16.1", "a wrong value is read as nothing seen")
    ns.ShowOptionsMenu(UIParent)
    wow.menuItem("What's new").fn()
    eq(AltsForeverWhatsNewFrame:IsShown(), true)
end)

test("what's new: 1.24.0's notes, told to a player coming from 1.23.0, listed first", function()
    local ns = wnLogin({ v = 2, chars = { ["Brak Stone"] = alt("Brak Stone", "WARRIOR", {}) }, versionSeen = "1.23.0" }, "1.24.0")
    assert(wnSaid():find("Updated to 1.24.0.", 1, true), wnSaid())
    eq(ns.WHATS_NEW[1][1], "1.24.0")
    eq(#ns.WHATS_NEW[1][2], 2)
end)

test("what's new: 1.23.0's notes, told to a player coming from 1.22.3", function()
    local ns = wnLogin({ v = 2, chars = { ["Brak Stone"] = alt("Brak Stone", "WARRIOR", {}) }, versionSeen = "1.22.3" }, "1.23.0")
    assert(wnSaid():find("Updated to 1.23.0.", 1, true), wnSaid())
    eq(ns.WHATS_NEW[2][1], "1.23.0")
    eq(#ns.WHATS_NEW[2][2], 1)
end)

test("what's new: 1.22.3's notes, told to a player coming from 1.22.2", function()
    local ns = wnLogin({ v = 2, chars = { ["Brak Stone"] = alt("Brak Stone", "WARRIOR", {}) }, versionSeen = "1.22.2" }, "1.22.3")
    assert(wnSaid():find("Updated to 1.22.3.", 1, true), wnSaid())
    eq(ns.WHATS_NEW[3][1], "1.22.3")
    eq(#ns.WHATS_NEW[3][2], 1)
end)

test("what's new: 1.22.2's notes, told to a player coming from 1.22.1", function()
    local ns = wnLogin({ v = 2, chars = { ["Brak Stone"] = alt("Brak Stone", "WARRIOR", {}) }, versionSeen = "1.22.1" }, "1.22.2")
    assert(wnSaid():find("Updated to 1.22.2.", 1, true), wnSaid())
    eq(ns.WHATS_NEW[4][1], "1.22.2")
    eq(#ns.WHATS_NEW[4][2], 3)
end)

test("what's new: 1.22.1's notes, told to a player coming from 1.22.0", function()
    local ns = wnLogin({ v = 2, chars = { ["Brak Stone"] = alt("Brak Stone", "WARRIOR", {}) }, versionSeen = "1.22.0" }, "1.22.1")
    assert(wnSaid():find("Updated to 1.22.1.", 1, true), wnSaid())
    eq(ns.WHATS_NEW[5][1], "1.22.1")
    eq(#ns.WHATS_NEW[5][2], 3)
end)

test("what's new: 1.22.0's notes, told to a player coming from 1.21.0", function()
    local ns = wnLogin({ v = 2, chars = { ["Brak Stone"] = alt("Brak Stone", "WARRIOR", {}) }, versionSeen = "1.21.0" }, "1.22.0")
    assert(wnSaid():find("Updated to 1.22.0.", 1, true), wnSaid())
    eq(ns.WHATS_NEW[6][1], "1.22.0")
    eq(#ns.WHATS_NEW[6][2], 5)
end)

test("what's new: 1.21.0's notes, told to a player coming from 1.20.1", function()
    local ns = wnLogin({ v = 2, chars = { ["Brak Stone"] = alt("Brak Stone", "WARRIOR", {}) }, versionSeen = "1.20.1" }, "1.21.0")
    assert(wnSaid():find("Updated to 1.21.0.", 1, true), wnSaid())
    eq(ns.WHATS_NEW[7][1], "1.21.0")
    eq(#ns.WHATS_NEW[7][2], 4)
end)

test("what's new: 1.20.1's notes, told to a player coming from 1.20.0, before older ones", function()
    local ns = wnLogin({ v = 2, chars = { ["Brak Stone"] = alt("Brak Stone", "WARRIOR", {}) }, versionSeen = "1.20.0" }, "1.20.1")
    assert(wnSaid():find("Updated to 1.20.1.", 1, true), wnSaid())
    ns.ShowWhatsNew()
    local text = AltsForeverWhatsNewFrame.body.text
    assert(text:find("Version 1.20.1", 1, true), text) -- after the colour code: first
    assert(text:find("Might of Stormwind", 1, true), text)
    assert(text:find("Guild banks:", 1, true), text)
    assert(text:find("Version 1.20.0", 1, true) > text:find("Version 1.20.1", 1, true), "older notes follow")
end)

test("what's new: the window stops growing; longer notes scroll", function()
    local ns = wnLogin({ v = 2, chars = { ["Brak Stone"] = alt("Brak Stone", "WARRIOR", {}) }, versionSeen = "1.19.1" }, "1.20.0")
    ns.ShowWhatsNew()
    local f = AltsForeverWhatsNewFrame
    f.body.stringHeight = 150
    ns.ShowWhatsNew()
    eq(f.height, 92 + 150 + 46, "short notes: the window fits them")
    eq(f.scroll.height, 150)
    f.body.stringHeight = 900.4
    ns.ShowWhatsNew()
    eq(f.height, 92 + 420 + 46, "long notes: no taller than the cap")
    eq(f.scroll.height, 420)
    eq(f.content.height, 901, "the notes' own height, to scroll through")
    eq(f.scroll.scrollChild, f.content)
    -- Scrolled down, closed and opened again: back at the newest notes.
    f.scroll:SetVerticalScroll(300)
    f:Hide()
    ns.ShowWhatsNew()
    eq(f.scroll:GetVerticalScroll(), 0)
end)
