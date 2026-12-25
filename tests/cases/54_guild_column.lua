-- Tests: the overview's Guild column (Character.lua ScanGuild, Overview.lua). Loaded by
-- tests/run.lua. Owner's request (2026-12-25), hidden until the player asks for it.

local function rowFor(key)
    for _, row in ipairs(overviewRows()) do
        if row.key == key then return row end
    end
end

-- Runs what waits on a timer now (not what those start).
local function runTimers()
    local fns = wow.timers
    wow.timers = {}
    for _, fn in ipairs(fns) do fn() end
end

local function start(guild, saved)
    local ns = wow.load(FILES)
    wow.now = NOW
    wow.guild = guild and { name = guild, tabs = {} } or nil
    wow.login(saved or { v = 2, chars = {
        ["Zed Iron"] = alt("Zed Iron", "WARRIOR", { level = 9, guild = "Ashen Vow" }),
        ["Lone Wolf"] = alt("Lone Wolf", "ROGUE", { level = 8, guild = "" }),
        ["Old Timer"] = alt("Old Timer", "PRIEST", { level = 7 }) } })
    return ns
end

test("the guild is recorded a few seconds after login and when it changes", function()
    local ns = start("Noctis")
    eq(ns.char.guild, nil)
    runTimers()
    eq(ns.char.guild, "Noctis")
    wow.guild = nil
    wow.fire("PLAYER_GUILD_UPDATE", "player")
    eq(ns.char.guild, "", "left it")
    wow.guild = { name = "Ashen Vow", tabs = {} }
    wow.fire("PLAYER_GUILD_UPDATE", "player")
    eq(ns.char.guild, "Ashen Vow")
end)

test("no guild isn't believed in the first seconds; a guild without a name yet is asked again", function()
    local ns = start(nil, { v = 2, chars = { Aldric = alt("Aldric", "MAGE", { guild = "Noctis" }) } })
    wow.fire("PLAYER_GUILD_UPDATE", "player")
    eq(ns.char.guild, "Noctis", "too early to say they left")
    runTimers()
    eq(ns.char.guild, "")
    -- Just joined: in a guild, its name still on the way.
    wow.guild = { tabs = {} }
    wow.fire("PLAYER_GUILD_UPDATE", "player")
    eq(ns.char.guild, "")
    wow.guild.name = "Ashen Vow"
    runTimers()
    eq(ns.char.guild, "Ashen Vow")
    -- Something secret is no reading at all.
    local secret = {}
    issecretvalue = function(v) return v == secret end
    ns = start("Noctis")
    wow.guild.name = secret
    runTimers()
    eq(ns.char.guild, nil)
end)

test("the Guild column is hidden until ticked, then shows and sorts by guild", function()
    local ns = start("Noctis")
    runTimers()
    SlashCmdList.ALTSFOREVER("")
    local f = AltsForeverFrame
    local width = f.width
    eq(ns.ColumnShown("guild"), false)
    eq(rowFor("Zed Iron").cells[23].shown, false)
    ns.RefreshOverview()
    eq(f.width, width, "and stays hidden with guilds known")
    ns.ShowOptionsMenu(f.cog, true)
    local item = wow.menuItem("Columns", "Guild")
    eq(item.isSelected(), false)
    item.setSelected()
    eq(ns.ColumnShown("guild"), true)
    eq(AltsForeverDB.hiddenColumns.guild, false, "remembered")
    eq(f.width, width + 140)
    eq(rowFor("Zed Iron").cells[23].shown, true)
    eq(cell(rowFor("Aldric"), 23), "Noctis"); eq(cell(rowFor("Zed Iron"), 23), "Ashen Vow")
    eq(cell(rowFor("Lone Wolf"), 23), "", "in none"); eq(cell(rowFor("Old Timer"), 23), G .. "?|r", "not known")
    ns.SortOverview("guild")
    eq(table.concat(ns.OverviewOrder(), ", "), "Zed Iron, Aldric, Lone Wolf, Old Timer")
    -- An open overview follows a change, and /af columns guild hides it again.
    wow.guild.name = "Zenith"
    wow.fire("PLAYER_GUILD_UPDATE", "player")
    eq(cell(rowFor("Aldric"), 23), "Zenith")
    SlashCmdList.ALTSFOREVER("columns guild")
    eq(ns.ColumnShown("guild"), false)
    eq(f.width, width)
end)
