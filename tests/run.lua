-- Test runner. From the addon folder: luajit tests/run.lua
package.path = "tests/?.lua;" .. package.path
wow = require("wow")

FILES = { "Locales.lua", "Locale_deDE.lua", "Locale_esES.lua", "Locale_frFR.lua", "Locale_ptBR.lua", "Locale_zhCN.lua", "Locale_zhTW.lua", "Core.lua", "Scanner.lua", "GuildBank.lua", "Mail.lua", "MailRules.lua", "MailTake.lua", "Money.lua", "Professions.lua", "WorldBuffs.lua", "Recipes.lua", "Sheets.lua", "TalentSheet.lua", "Character.lua", "Talents.lua", "Columns.lua", "Overview.lua", "Bars.lua", "Gear.lua", "Bags.lua", "Icons.lua", "Upgrades.lua", "Weights.lua", "Flyout.lua", "Search.lua", "HiddenItems.lua", "Export.lua", "WhatsNew.lua", "Crates.lua", "Tooltip.lua", "Options.lua", "Reputation.lua", "Currency.lua", "Lockouts.lua", "Dungeons.lua", "Sync.lua", "Skin.lua", "Gamepad.lua", "API.lua" }
tests, passed, failed = {}, 0, 0

function test(name, fn) tests[#tests + 1] = { name = name, fn = fn } end

function eq(actual, expected, msg)
    if actual ~= expected then
        error((msg or "values differ") .. ": expected " .. tostring(expected) .. ", got " .. tostring(actual), 2)
    end
end

-- Right-hand text as the tooltip builds it: grey breakdown, then the count.
-- Tests write "Bags 12 · Bank 40"; the words are swapped for the real icons.
ICON = {
    Bags = "|TInterface\\Icons\\INV_Misc_Bag_01:0:0:0:0:64:64:5:59:5:59|t",
    Bank = "|TInterface\\Minimap\\Tracking\\Banker:0|t",
    Mail = "|TInterface\\Minimap\\Tracking\\Mailbox:0|t",
    Wearing = "|TInterface\\Icons\\INV_Shirt_White_01:0:0:0:0:64:64:5:59:5:59|t",
}
function R(breakdown, n)
    breakdown = breakdown:gsub("(%a+) ", function(word) return assert(ICON[word], word) .. " " end)
    return "|cffe0e0e0" .. breakdown .. "|r    " .. n
end

-- A tick box on the Options page by its label, used like a menu item: the set-once
-- settings left the options menu for the page (2026-10-16).
function pageBox(label)
    local page = AltsForeverOptionsPanel
    page:Show()
    page.scripts.OnShow(page) -- shows what's set now
    for _, check in ipairs(page.checks) do
        if check.label.text == label then
            return { kind = "checkbox",
                isSelected = function()
                    page.scripts.OnShow(page)
                    return check:GetChecked()
                end,
                setSelected = function()
                    page.scripts.OnShow(page)
                    check:SetChecked(not check:GetChecked())
                    check.scripts.OnClick(check)
                end }
        end
    end
    error("no tick box " .. label)
end

-- A part's radio button in the Options page's tooltip grid ("counts", "always"), and a
-- click on it, as the player would.
function pageMode(part, mode)
    local page = AltsForeverOptionsPanel
    page:Show()
    page.scripts.OnShow(page) -- shows what's set now
    local row = page.modes and page.modes[part]
    if not row then error("no tooltip part " .. part) end
    return row[mode]
end

function pickMode(part, mode)
    local b = pageMode(part, mode)
    b:SetChecked(true)
    b.scripts.OnClick(b)
end

-- A saved character, in the stored shape.
function alt(name, class, data)
    data.name, data.class = name, class
    return data
end


-- The tests themselves, by area. Top-level helpers are shared between files, so no name
-- may be defined in two of them: checked before loading.
CASES = {
    "01_data.lua",
    "02_professions.lua",
    "03_overview.lua",
    "04_mail.lua",
    "05_gear.lua",
    "06_craft.lua",
    "07_names.lua",
    "08_skillups.lua",
    "09_options.lua",
    "10_reputation.lua",
    "11_send_to_alt.lua",
    "12_skins.lua",
    "13_bars.lua",
    "14_bags.lua",
    "15_stats.lua",
    "16_columns.lua",
    "17_minimap.lua",
    "18_toc.lua",
    "19_locales.lua",
    "20_welcome.lua",
    "21_find.lua",
    "22_icons.lua",
    "23_bags.lua",
    "24_gamepad.lua",
    "25_upgrades.lua",
    "26_legacy.lua",
    "27_crates.lua",
    "28_rulesets.lua",
    "29_flyout.lua",
    "30_search.lua",
    "31_export.lua",
    "32_launch.lua",
    "33_damaged.lua",
    "34_lockouts.lua",
    "35_sync.lua",
    "36_instances.lua",
    "37_tooltips.lua",
    "38_recipes.lua",
    "39_mail_rules.lua",
    "40_bag_space.lua",
    "41_api.lua",
    "42_cooldowns.lua",
    "43_character_window.lua",
    "44_set_bonuses.lua",
    "45_hide.lua",
    "46_specs.lua", "47_talents.lua",
    "48_mail_take.lua",
    "49_whats_new.lua",
    "50_respecs.lua",
    "51_guild_bank.lua",
    "52_world_buffs.lua",
    "53_levelling_accounts.lua",
    "54_guild_column.lua",
    "57_hidden_items.lua",
    "58_dungeons.lua",
}
do
    local where = {}
    for _, file in ipairs(CASES) do
        for line in io.lines("tests/cases/" .. file) do
            local name = line:match("^function ([%w_]+)") or line:match("^([%a_][%w_]*) =")
            if name then
                assert(not where[name] or where[name] == file,
                    "helper '" .. name .. "' is defined in both " .. tostring(where[name]) .. " and " .. file)
                where[name] = file
            end
        end
    end
end
for _, file in ipairs(CASES) do
    assert(loadfile("tests/cases/" .. file))()
end

---------------------------------------------------------------------------
for _, t in ipairs(tests) do
    local ok, err = pcall(t.fn)
    if ok then
        passed = passed + 1
        io.write("  ok    ", t.name, "\n")
    else
        failed = failed + 1
        io.write("  FAIL  ", t.name, "\n        ", tostring(err), "\n")
    end
end
io.write(("\n%d passed, %d failed\n"):format(passed, failed))
os.exit(failed == 0 and 0 or 1)
