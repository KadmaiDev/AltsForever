<p align="center"><img src="media/logo.png" alt="Alts Forever logo" width="200"></p>

# Alts Forever

By **Kadmai**.

A World of Warcraft: Forever addon that adds a total and a per-character breakdown of an item to its tooltip:

![Item tooltip for Linen Cloth: skill-ups across characters, then counts per character](media/item-tracking.png)

Locations are shown as icons: a linen bag (bags), banker (bank), mailbox (mail) and white shirt (wearing). You can pick your own icons, or words instead, with `/af icons`.

The current character always comes first. Other characters are sorted by count. Already have counts from a bag addon such as Baganator? Set **Item counts** to Never in the options (or `/af counts`); everything else in the tooltip stays. Rather keep the game's tooltips as they are? Untick **Show Alts Forever in tooltips** (or `/af tooltips`): nothing is added to any tooltip, while the overview, bags, search and everything you open yourself still work.

**Choose what item tooltips show, and what waits for Shift:** under that box, each part of item tooltips (item counts, the Total line, Can craft, Skill-ups, recipe status, upgrades, Waylaid Crate materials, other rulesets and factions) can be **Always**, **Shift** (only while you hold Shift) or **Never**. Put the long parts on Shift to keep tooltips short and see them when you want. `/af shift` lists the choices; `/af shift total` puts one part on Shift, or back to Always.

**Hide items you don't need counted:** the **Hidden items...** button on the Tooltips settings page (also in the overview's cog menu, or `/af hidden`) opens a list of items whose counts tooltips leave out. Drag an item in from your bags, tick one of those listed from your bags, or search for anything your characters have; untick one to bring its counts back. The Hearthstone is hidden to start with. Only the counts, the Total and the guild bank lines go: everything else in the tooltip stays, and the item is still in the bags window and the search. On a controller, press A on an item in the list to tick it.

Hovering the money at the bottom of your bags lists each character's gold and the total, laid out the same way (also in ElvUI's bags, and in EllesmereUI's when its own gold tracking is turned off). Hovering the **experience bar** lists your other characters still levelling, with their level, XP and rested XP, and hovering the **reputation bar** lists their standing with the faction you're watching.

Type `/af` to open the **overview**: every character with level and XP, rested XP (including what they've built up since logging out), Legacy points left to spend and their Well Rested rank, gold, main professions, profession cooldowns (Mooncloth, transmutes: Ready, or how long until the soonest), world buffs (Rallying Cry, Warchief's Blessing, Might of Stormwind, Zandalar, Songflower, Dire Maul and Darkmoon Faire) and the Cozy Sleeping Bag's Well-Rested (with the time left on the first to run out; point at one to see how long each has left; a character's time stops while they're logged out), free bag and bank slots, zone, time played and when you last played them, with total time played at the bottom. Point at the **Bags** or **Bank** column title to see every character's bags side by side, handy for planning bag upgrades: each bag's slots (not the backpack or the bank's own, which are the same for everyone), a "-" for a slot with no bag (bags, reagent bag and bought bank bag slots), then how many are free. Quivers, ammo pouches, soul bags and profession bags are coloured and not counted as free space, as they only hold some things; the reagent bag is. With characters on more than one ruleset or both factions, they're grouped under headings such as "Normal · Horde", each with its gold total; click a heading to collapse it. A **Guild** column can show each character's guild; it's hidden until you right-click the column titles and tick it. Hover a row for details such as rested XP until full, hearthstone location, item level and profession cooldowns. **Click a row** to open that character's window (see below). The first time you open the overview, a short tip points out that right-clicking the column titles chooses which columns show.

![The overview window, grouped by ruleset and faction, with a character's details](media/alt-overview.png)

**Export:** the note button in the overview's title bar (or `/af export`) shows the overview as text, selected and ready to copy with Ctrl+C. Choose the format: **Spreadsheet** pastes into Excel or Google Sheets as columns, **Text** gives readable lines for notes or chat, **Markdown table** becomes a table in Notion, Obsidian and the like, and **Items** lists every item in your characters' bags, bank, mail and worn gear, one row each (character, place, name, quality, count, item ID), for a spreadsheet. Reading Alts Forever's saved file (`AltsForever.lua` in your WTF folder) with your own tools instead? Bags, bank and mail store only item IDs and counts there; turn on **Save item names for use outside the game** in the options (or `/af itemnames`) and the name and quality of every item your characters have are saved too when you log out. It adds nothing in the game and uses a little more memory, so it's off by default.

**Sync between accounts:** more than one game account? The sync button in the overview's title bar (or `/af sync`) opens a small window: enter the full name of your character on the other account and press **Sync**, with a progress bar while it runs. Both characters must be online at the same time, on the same ruleset and faction, with Alts Forever installed; the other side is asked to accept the first time. Each side then knows every character the other does, on any ruleset or faction, so they appear in tooltips, the overview, search and everywhere else. After that it keeps itself up to date: whenever both accounts are online they swap changes by themselves, when either logs in and then every 10 minutes (untick **Sync by itself when both are online** to stop that). While the accounts aren't online together, each shows what it last received. Only accept a request from your own character: it shares everything Alts Forever knows about yours. Once two accounts are known, the overview's Account column shows which one each character is on; right-click a character and choose **Account** to name it. Accounts that share one WTF folder also share one saved file, so Alts Forever can't tell them apart: choose **Account > New account...** on a character to say which one they're on, then pick it from the same menu on your other characters there. The Account column, the Lockouts window and the hourly instance counts follow your choice.

**Done levelling:** right-click a bank or profession alt in the overview and tick it, and their rested XP is left out as a maximum level character's is.

**Lockouts and the hourly instance limit:** the overview's Lockouts column shows how many instances each character's game account has entered this hour ("2/10", the same on all its characters, orange at the limit), then the raids the character is saved to after a key icon (hover a character for the account's visits and the raid list, with bosses killed and when each resets). The key button in the overview's title bar (or `/af lockouts`) opens the **Lockouts window**: every instance still counting this hour, by account, with who went in and when it frees up, then your raid lockouts with raids down and characters across. Forever also lets each game account enter 10 dungeons and raids an hour; the footer counts them ("Instances this hour: 3/10"), and with your accounts synced it shows each account's count. Going back into the same dungeon, after dying or stepping out, isn't counted twice. The game doesn't tell addons this count, so it's worked out from what Alts Forever has seen: instances entered with the addon off aren't in it.

**Dungeons:** which character still needs which dungeon quests? The dragon's head in the overview's title bar (or `/af dungeons`) opens a window with the dungeons down the side and your characters across the top: "4/5" quests finished, a tick when all are done, yellow when one is in their quest log. Point at a cell for that character's quests, or click a dungeon to see each of its quests and who has done it, is on it or still has to do it. Only quests the character's faction and class can take count; repeatable ones and optional lead-ins don't. Quests finished before you installed Alts Forever count too: log in once on each character to fill in theirs.

**Bags and bank:** your own bags and bank (an entry in the bag's portrait menu, or a small Alts Forever button in the header of Blizzard's bank and of ElvUI's and EllesmereUI's bags and bank), the bag button in the overview's title bar (or `/af bags`, `/af bank`, or right-click a character) opens a window showing any character's bags, bank or mail, slot by slot, as you last saw them: each stack with its count, empty slots, how many slots are free, and a coloured border for uncommon and better items. Everything shows in one grid, or tick **By bag** for a section per bag or bank tab, e.g. "Red Linen Bag (7 / 8)". The character's gold is at the bottom. Drag the bottom-right corner to resize: the width sets the slots per row (10 to 30), the height how tall it gets before scrolling, and both are remembered. Pick the character from the dropdown and switch between Bags, Bank and Mail. Hover an item for its tooltip, shift-click to link it; weapons and armour with a random bonus or an enchant ("of the Bear") show as themselves. A character's slots are recorded the next time you log in on them (bags) or visit their bank; until then the window shows one slot per item with its total. **Mail** shows what was in that character's mailbox when they last opened it, plus anything your characters have mailed them since, with when that was at the bottom. Mail that arrived after that isn't known, so it can't tell you about new mail.

**Guild bank:** when you open your guild's bank, Alts Forever reads every tab your rank can see, one after another. Item tooltips then show a "Guild bank: Name" line under your characters (not counted in their Total, as it isn't yours), and the bags window gets a **Guild bank** button for every character in that guild: one slot per item with how many, all tabs together or, with **By bag**, a tab at a time, with the guild's gold and when it was last read. The search lists the guild bank among those who have an item. It's what the bank held when one of your characters last had it open, so other members' changes since aren't known. Turn it off by setting Guild bank to Never on the Tooltips page (or `/af guildbank`): it's then not read at all.

![The bags window, By bag: a section per bag with used and total slots, and the character dropdown open, grouped by ruleset and faction](media/bags-bank.png)

**Search:** `/afs` (or `/af search` or `/af find`, the magnifier in the overview, Search... in the options menu, or a key you bind under Key Bindings > Alts Forever) opens a search box for every item your characters have **or can craft**. Each result shows how many you have, who has them and who can make it. Use the arrow keys and press Enter to open that character's bags, bank or mail with the item lit up (yours first, else whoever has the most). The item stays lit as you switch character or bags and bank: the arrows beside "Showing: ..." at the bottom step through everyone who has it, and the character list shows how many each has. Right-click a result to choose whose bags or bank to open. Click "Showing: ..." to see every slot again. Shift-click a result, or Shift+Enter, to link it in chat; that's the only thing that does. Start with `@owned` (has it) or `@craft` (can make it, with the crafters listed first) to narrow it, e.g. `@craft sword`. The character menu beside the box searches all your characters or only the ones you tick. Characters on other rulesets and factions are left out unless you show them in tooltips. The bags window has a search button too, in its title bar. **The search stays open beside the bags window:** opened from it, it starts on the character it shows. As you type, every matching item is lit up there, and the Bags, Bank and Mail buttons say how many are in each. Point at a result to see only that item; click it (or use the arrow keys) to keep it, switching to their bank or mail if that's where it is, and click it again to go back to every match. Enter keeps what's lit; an item someone is wearing opens their gear on the search's other side; closing the search shows every slot again. The search remembers what you last typed, selected so typing replaces it.

![The search beside the bags window: Linen Cloth lit up in the bags, the results with who has how many and who can craft them, and the item tooltip with every character's count](media/search.png)

**Mail expiry:** a few seconds after you log in, Alts Forever warns in chat if any character has mail with items or gold expiring within 3 days, and says whether it'll be returned to the sender or deleted. The overview's Mail column shows how long each character has; `/af mail` lists them all.

**Each character's window:** click a character in the overview, or pick **Character**, **Reputation**, **Skills**, **Currency** or **Professions** from their right-click menu, for one window per character with tabs down its side, as the game's own character window has. The character button at the top switches character and stays on the same tab.

- **Character:** their gear as on the character sheet (hover an item for its tooltip, shift-click to link it; nearly broken items are tinted red), with level, rested XP, gold, item level, lowest durability, zone, hearthstone, bag and bank space, mail expiry, time played and when you last played them in between. Anvils beside the slots show craftable upgrades for them (see Upgrades below).
- **Reputation:** their standing with each faction, as bars.
- **Skills:** their professions, secondary professions, weapon skills and armour, with their ranks as bars. Weapons and armour their class could use but they haven't trained show as **Not trained** (or the level they can learn it at); hover a weapon skill for how far it is behind the most for their level. Weapon skills are read each time a character logs in.
- **Currency:** their currencies under the game's headings, with how much they have of each, as the game's own Currency tab. Read each time a character logs in and whenever an amount changes.
- **A tab per profession:** browse their recipes, even while they're offline (the anvil button at the top of the overview, or `/af prof Name`, opens it too), laid out like the game's profession window: the rank bar, the recipes in the game's categories with their skill-up arrows, how many they could make from their bags and bank (" [3] "), and each recipe's reagents with how many they have. Search and filter (have materials, has skill-up) as in the game. Colours are from the last time that character opened the profession, except that a recipe turns grey once their skill has passed its grey point. The game's own window can show another character's profession only while they're online.

Hovering a recipe (pattern, schematic, formula...) lists your characters who have that profession: **Known**, **Can learn**, **Needs 120 (107)** (required skill, their skill), or **Not scanned**. Open each profession window once on each character so Alts Forever knows which recipes they've learned.

**Can craft:** hovering any item that one of your characters knows how to make adds a "Can craft" section listing them one per line (the current character first). This also comes from opening each profession window once.

**Upgrades:** hovering an item you could pass on (binds when equipped, not yet bound) lists which of your characters it would be an upgrade for, in which slot and how big an upgrade it is: one green chevron for minor, two stacked for decent, three for major, judged against everything that character wears (so +1 Agility over a plain cloak is minor, a much better weapon major); characters up to 5 levels short are shown in grey with the level they can wear it at. Hovering a recipe, or a recipe in a profession trainer's list, does the same for the item it makes. On your character sheet, a small anvil beside a slot means you or an alt can craft an upgrade for it that you can wear now and that binds when equipped (armour only of the heaviest type you wear); it carries the best one's chevrons; hover it for the best few, click it to see them all. Turn the anvils off with **Show craftable upgrades on the character sheet** in the options, or `/af anvils`. Items bound to you show only your own row. Each character is judged by the stats their role values, from the talent tab they've put most points in; right-click a character in the overview (Upgrade role) or use `/af role` to choose it yourself. The same anvils show on every character's Character page, for whoever you're looking at, from the characters who can mail them: so you can see that Vespera could make Kadmai a better belt without logging in to Kadmai. An upgrade a character can't use until a weapon master teaches them the skill is still listed in tooltips, in grey with "needs training", and left out of the anvils. Set bonuses count too: an item that would take a character below the pieces a bonus needs is scored down by what that bonus is worth to them, and a piece that completes one is scored up; the row then says "loses set bonus" (in orange) or "adds set bonus". When the bonus is worth more than the item gains, the row reads "set bonus worth more" in grey and the item is left out of the anvils. A bonus that isn't a plain stat (a chance on hit, say) has no number, so its row carries only the note, and bonuses are given a value only on English clients so far. Alts Forever knows each character's gear from the last time you logged in on them.

![The character sheet with anvils beside slots that have a craftable upgrade, the crafting list open, and an item tooltip showing who it's an upgrade for](media/upgrades.png)

**Legacy points:** Legacy points are earned by your account but spent by each character separately, so Alts Forever keeps track of who still has points to spend. Logging in on a character with points to spend says so in chat, and earning a point tells you how many of your characters can spend it. The overview shows each character's points to spend and Well Rested rank, and the rested XP estimate counts each character's own ranks. `/af legacy` lists them all.

**Reputation:** the reputation button in the overview's title bar opens a panel with every faction down the side and your characters across, e.g. "Honored 27%"; hover a faction for exact numbers.

![The Reputation panel: factions down the side, characters across, with a faction tooltip](media/reputation-overview.png)

**EllesmereUI and ElvUI:** if you use EllesmereUI, Alts Forever's windows take on your EllesmereUI look (theme, accent colour and font) automatically, and character names use your EllesmereUI class colours. EllesmereUI can turn this off per addon in its options. With ElvUI, the windows get ElvUI's style and font instead. Custom class colours from ElvUI or addons like !ClassColors are used too. Everyone else gets the classic Warcraft look.

**Send to alt:** at the mailbox, a small arrow next to the To box lists your characters (same faction); picking one fills in their name. Characters who can still skill up with what you've attached are marked and listed first. When you attach something and the subject is empty, it's named after the first item (e.g. "Linen Cloth (20)"), which WoW Forever's mail window doesn't do; a subject you type is never changed. Turn it all off with "Send mail to alts" in the options menu.

<img src="media/mail-alt.png" alt="The Send Mail window with the Alts arrow open, listing characters to send to" width="340">

**Skill-ups across your alts:** "Can craft" marks characters who'd still get a skill-up from making the item ("Tarnia Moonwhisper · skill-ups to 115"), and hovering a material lists the recipes your characters can still skill up with it, under "Skill-ups" ("Heavy Linen Bandage   Tarnia · to 115"): you first, then your other characters, 2 recipes each with the most skill-ups left, up to 6 lines. The overview's row tooltip counts each profession's recipes that still give skill-ups, or says "train to skill up" for a character at their rank's maximum (e.g. 75/75), who is left out of the skill-up lines until they train. It all comes from the game when a profession window is opened; `/af skillups` turns it off, and the options can put the Skill-ups lines on Shift.

![Recipe tooltips showing Known, Can learn and Needs skill, and a Can craft line](media/professions.png)

**Waylaid Crates:** hovering a crate adds a grid of the materials it takes: a column per material (its icon, in the crate's order), how many are needed, a row for each of your characters who has any (you first, then whoever has most; up to 10) and the total. A character's count is green when they have enough to fill it alone, and the total is green when your characters have enough between them.

<img src="media/waylaid.png" alt="A Waylaid Crate tooltip with a grid of its materials: what's needed, each character's count and the totals" width="390">

## Playing with a controller

Item tooltips (counts, Can craft, skill-ups) work with any input. With Forever's Gamepad UI on (Options > Gameplay > Gamepad), Alts Forever's windows join it like the game's own: focus jumps into a window when it opens, the D-pad moves between its buttons and shows their tooltips, A presses, B closes, and LT/RT switch between open windows.

- **Opening it:** put a macro with `/af` (overview) or `/af bags` (bags and bank) on a gamepad action bar, or bind "Open overview" and "Bags and bank" under Key Bindings > Alts Forever. With the Gamepad UI on, the bag window has no Alts Forever entry or button: use the binding or the macro.
- **A on a character** in the overview opens their menu: Gear, Bags, Bank and Forget (with a mouse, click for gear and right-click for the menu, as before).
- **Long lists** (reputation, the icon picker) have page buttons; in the bags window, moving onto a slot scrolls it into view.
- Resizing the bags window and moving windows still need a mouse.

Controller support is new, in the game and in Alts Forever, and hasn't been tried by many players yet, so please report anything that doesn't work.

## Languages

English, German, French, Spanish (Spain and Latin America), Brazilian Portuguese, and Simplified and Traditional Chinese, following your game's language. The translations are new: if something reads oddly in your language, please say so in the comments on CurseForge.

## Status

Bags (including the keyring and reagent bag), bank tabs, mail (including items you mail to your alts), equipped items and equipped bags.
The bank and inbox are read when you open them; until then that character shows no bank or mail counts. The same goes for the guild bank.

## Install

Install it from CurseForge, or link or copy this folder to `<WoW Forever>\Interface\AddOns\AltsForever`. The folder in `AddOns` must be named `AltsForever`.

## Rulesets and factions

Each ruleset (Normal, PvP, Roleplaying, Hardcore) has its own auction house and mail, and mail never crosses factions, so characters on another ruleset or the other faction can't trade with yours. Alts Forever notes each character's ruleset when you log in on them:

- The overview groups your characters by ruleset and faction (e.g. "Normal · Horde"), each with its own gold total. Click a group's heading to collapse it; it stays collapsed until you click it again. Untick **Overview: show other rulesets and factions** (or `/af rulesets overview`) to list only the characters you can mail.
- Gold totals (the overview's footer and the Total on your bag gold) count only characters you can mail, since gold can't be sent anywhere else. Tick **Count other rulesets and factions in gold totals** (or `/af rulesets gold`) to count everyone.
- Item and gold tooltips, Can craft, skill-ups, upgrades and the XP and reputation bars list only characters you can mail. Set **Other rulesets and factions** to Always or Shift in the options (or `/af rulesets`) to see the others too, in grey (they can't trade with you) under their own heading and total.
- Send to alt and Waylaid Crates only ever count characters you can mail.

Characters you haven't logged in on since updating count as being on yours until you do.

## From the beta to the live game

Your beta characters don't carry over to the live game, so the first time you log in on a live realm, Alts Forever forgets them, with their gold history and Legacy points, and says so in chat. Your settings are kept. A new character with the same name as one of your beta characters starts fresh, so they don't inherit the beta one's bags, bank and gold.

## Settings

Options > AddOns > Alts Forever has every setting, with a short explanation of each: the main page has the minimap button, window size and the other rulesets' settings, with a page each under it for Tooltips (what they show, Always / Shift / Never, their icons, and Hidden items), Upgrades (the anvils and Upgrade weights), Mail (Send mail to alts and the mail rules' switches) and Extras (reminders, session stats, automatic sync). The minimap button's right-click menu and the cog in the overview keep to what you switch while playing (Open overview, Bags and bank, Other rulesets and factions: in tooltips, in the overview, in gold totals) and Settings... for the rest, and every setting has a slash command. **Window size** makes Alts Forever's windows bigger or smaller (50% to 300%), on top of the game's UI scale: handy if you play at a small UI scale. With EllesmereUI, it follows EllesmereUI's Window Scale until you choose a size of your own (`/af scale eui` to follow it again). **Larger text in Alts Forever's windows** (or `/af largetext`) uses the game's normal text size in place of the small one, for easier reading without making the windows bigger; the overview's columns widen to fit. Windows already opened change after `/reload`. **The overview always fits your screen:** when its columns need more room than there is, it's drawn just small enough to show them all. Drag the grip in its bottom right corner in to make it smaller still, or out to widen the columns; double-click the grip for its usual size. Right-click the column titles to hide the ones you don't need.

## Commands

Everything below can also be done by clicking: **click the Alts Forever minimap button** (or Alts Forever in the minimap's addon menu) to open the overview, **right-click it** (or the cog in the overview) for options. Drag the button to move it around the minimap, or hide it from the options menu. With a data broker display such as Bazooka, Titan Panel or ChocolateBar, Alts Forever is there too (click and right-click work the same), so you can hide the minimap button and keep it there. And **right-click a character in the overview** to open their Character, Reputation, Skills, Currency or Professions tab, their bags or bank, choose their upgrade role, or forget them.

| Command | What it does |
|---|---|
| `/af` | Open or close the overview window |
| `/af settings` (or `options`, `config`) | Open the Options page |
| `/af help` | List the commands in chat |
| `/af rep` | Open or close the Reputation panel |
| `/af export` | Show every character as text to copy: for a spreadsheet, notes or a Markdown table |
| `/af sync [Full Name]` | Open the sync window, or swap characters with your character on another game account, e.g. `/af sync Thessa Oakenbrook` |
| `/af sync auto` | Turn syncing by itself on or off |
| `/af prof [name]` | Open a character's professions (yours without a name) |
| `/af cooldowns` | List each character's profession cooldowns (Mooncloth, transmutes...) and when each is ready again (cooldowns under 2 hours are left out; right-click a Cooldowns cell in the overview to choose which others show) |
| `/af lockouts` | Open or close the Lockouts window: the instances each game account has entered this hour, and each character's raid lockouts |
| `/af dungeons` | Open or close the Dungeons window: the dungeon quests each character has finished, is on, or still has to do |
| `/af icons` | Choose the icons item tooltips use for bags, bank, mail and worn items |
| `/af bags [name]`, `/af bank [name]` | Show your bags or bank slot by slot, or another character's, e.g. `/af bank Tarnia` |
| `/afs [text]`, `/af search [text]` or `/af find [text]` | Search every item your characters have or can craft; Enter opens their bags with it lit up |
| `/af mail` | List every character's soonest mail expiry |
| `/af list` | List stored characters |
| `/af skillups` | Turn the skill-up details in tooltips on or off |
| `/af shift` | List what each part of item tooltips is set to (Always, Shift or Never); `/af shift <part>` puts one on Shift or back to Always (counts, total, guildbank, crafting, skillups, recipes, upgrades, crates, rulesets) |
| `/af hidden` | Choose items whose counts tooltips leave out, such as the Hearthstone (hidden to start with) |
| `/af upgrades` | Turn upgrades in item tooltips on or off |
| `/af anvils` | Show or hide the anvils on your character sheet that mark craftable upgrades |
| `/af itemnames` | Save item names and qualities in the saved file when you log out, only for reading it outside the game (off by default) |
| `/af tooltips` | Turn everything Alts Forever adds to tooltips on or off. `/af crafting`, `/af recipes`, `/af crates`, `/af gold` and `/af bars` turn Can craft on items, recipe status on recipes, Waylaid Crate materials, your alts' gold on the bag money, and your alts on the XP and reputation bars on or off |
| `/af guildbank` | Turn guild banks on or off (off: not read or shown); `/af guildbank forget Name` forgets that guild's bank, `/af guildbank forget` lists them |
| `/af counts` | Turn the item counts in tooltips on or off, e.g. if Baganator or Bagnon already shows them (Can craft, skill-ups, upgrades and crates stay) |
| `/af rulesets` | Show or hide your characters on other rulesets (Normal, PvP...) or the other faction in tooltips; hidden by default |
| `/af rulesets overview` | Show or hide them in the overview; shown by default |
| `/af rulesets gold` | Count their gold in gold totals or not; not counted by default |
| `/af legacy` | List each character's Legacy points to spend and Well Rested rank; `/af legacy on` or `off` turns the chat reminders on or off |
| `/af role Full Name role` | Choose what a character's upgrades are judged by: `melee`, `ranged`, `caster`, `healer`, `tank` or `feral` (whichever their class has), or `auto` to follow their talents |
| `/af sendmail` | Turn the send-to-alt arrow and your mail rules at the mailbox on or off |
| `/af mailrules` | Open the Mail rules window: which items always go to which character |
| `/af largetext` | Use the game's normal text size in Alts Forever's windows instead of the small one, or go back (after `/reload`) |
| `/af scale 150` | Make Alts Forever's windows 150% of their size (any size from 50 to 300); on its own, shows the size; `/af scale eui` follows EllesmereUI's Window Scale |
| `/af minimap` | Show or hide the minimap button (the data broker launcher stays) |
| `/af stats` | Turn session stats on or off (off by default): XP this session and time to level on the XP bar, gold this session, today and this week on your bag gold |
| `/af delete Full Name` | Forget a character, e.g. `/af delete Thessa Oakenbrook` |
| `/af mem` | Show the addon's memory use |

`/altsforever` also works.

## For addon authors

Other addons can ask Alts Forever how many of an item the player's characters have, and who those characters are. Add `## OptionalDeps: AltsForever` to your `.toc` and check that the table exists:

```lua
if AltsForever and AltsForever.API_VERSION >= 1 then
    local total, characters = AltsForever.Count(2589) -- Linen Cloth
end
```

- `AltsForever.Count(itemID)` returns the total held by the characters the player can mail (the one they're on, plus others on the same ruleset and faction) in bags, bank, mailbox and worn, as last seen, and a list of those characters with any: you first, then most first, each `{ name, you, count, bags, bank, mail, equip }`. Before the player has logged in it returns nil. The list is a new table each call, so keep or change it as you like.
- `AltsForever.DataVersion()` changes whenever a count may have changed: cache your answers until it does.
- `AltsForever.API_VERSION` goes up when something is added. Nothing is ever removed or changed.

Since `API_VERSION` 2:

- `AltsForever.Characters()` lists every character Alts Forever knows, you first, then by name, each `{ name, you, reach, class, faction, level, seen }`. `reach` is true for the ones `Count` counts, `class` is the class file (`"HUNTER"`), and `seen` is when the character was last recorded.
- `AltsForever.Character(name)` returns one of them with the same fields plus `gear` (`[inventory slot ID] = itemID`), `professions` (a list of `{ name, line, skill, max }`, where `line` is the skill line ID once known) and `reputations` (`[factionID] = earned reputation`, the game's number: 3000 is the start of Friendly, 42000 of Exalted). It returns nil for a name it doesn't know.
- `AltsForever.CountOn(name, itemID)` returns `{ name, you, count, bags, bank, mail, equip }` for that one character, in reach or not, or nil for a name it doesn't know.

All three return nil before the player has logged in, and a new table each call.

Since `API_VERSION` 3:

- `AltsForever.Items()` returns everything `Count` would count in one go: `[itemID] = { count, bags, bank, mail, equip }`, totals over the characters the player can mail. It returns nil before the player has logged in, and a new table each call.

## Tests

The tests run the addon outside the game against a small fake of the WoW API (`tests/wow.lua`). They need Lua 5.1 (the version WoW uses):

```
luajit tests/run.lua
```

## Design notes

- Item counts are stored as `itemID -> count` per location per character, without item links. For the bags window, each bag's and bank tab's slots are kept too, one number per slot (item and stack size), about 1.5 KB per character. The rest is small: each equipped item's link (for the Character page), learned recipe names with what they make, their grey point and reagents (one short string per recipe your characters know), and a few numbers such as level, gold and time played. Five characters take about 25 KB on disk.
- Scans only happen on events. `BAG_UPDATE_DELAYED` groups a batch of changes into one scan, and only when a carried bag changed. There are no OnUpdate handlers.
- Scans refill the existing tables and read stacks through one reused `ItemLocation`, so a scan allocates nothing.
- Other characters' tooltip lines are built once per item and cached, up to 500 items, and so is their column layout. The current character's line is recomputed only when their data changes. Hovering an item again creates no garbage.
- The overview, gear and bags windows aren't created until you first open them.
- Measured outside the game (`luajit tests/perf.lua`): about 500 KB for the addon, nearly all of it the addon's own code, plus about 9 KB per character. The icon picker's lists of every game icon are loaded only while the picker is open. Nothing grows while you play. `/af mem` shows the real figure in game.

## Development

Run the tests with `luajit tests/run.lua` and the memory and garbage measurements with `luajit tests/perf.lua [saved file]` from the project root (LuaJIT is Lua 5.1, the same as WoW). `tests/wow.lua` fakes just enough of the WoW API to load the addon outside the game. Run `tools/fetch-reference.ps1` to download the API references into `reference/`.
