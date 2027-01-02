## Alts Forever 1.23.0

- **Dungeons:** a new window shows which dungeon quests each of your characters has finished: dungeons down the side with their levels, characters across the top, and "4/5" or a tick in each cell. Yellow means one of them is in that character's quest log. Point at a cell for the quests, or click a dungeon to see each of its quests with who has done it, who is on it and who still needs it. Open it with the dragon's head in the overview's title bar, or with `/af dungeons`. Thanks to the two players who asked for it.
- **Everything already finished counts:** the game remembers every quest a character has ever finished, so log in once on each character and their column fills in. Until then it shows "?". Characters synced from another account come along.
- **What counts:** quests given, done or handed in inside the dungeon that the character's faction and class can take. Repeatable quests, and ones that only lead you to the dungeon and can be skipped, are left out. It counts quests, not how often you've been there. If a quest is missing or shouldn't be there, please tell me.
- **Hidden items:** choose items whose counts tooltips leave out. Open the new Hidden items window with the button on the Tooltips settings page, from the cog menu in the overview, or with `/af hidden`. Then drag an item in from your bags, tick one of those in your bags, or search for anything your characters have; untick an item to bring its counts back. The list is shared by all your characters. Thanks to larrys for the idea.
- **The Hearthstone is hidden to start with,** as every character has one. Untick it in the window to see its counts again.
- **Everything else about a hidden item stays:** only its counts, the Total and the guild bank lines go. Can craft, recipes and upgrades still show, and it's still in the bags window and the search.
- **Smaller fixes:** the Lockouts window adjusts straight away when you change the window size with it open, and its page up button no longer skips a row.

## Alts Forever 1.22.3

- **Recipes known in another language:** if you play two accounts in different languages and sync them, recipe items said "Can learn" for a character from the other account who already knew the recipe. They now say "Known". Nothing needs syncing or scanning again, unless a character hasn't opened that profession in a long time: then open it once on them and sync. Thanks to ChRK77, who reported it and found the cause.
- **Transmute recipes:** the recipe items for transmutes said "Can learn" for alchemists who already knew them, because the item's name is written slightly differently from the recipe's. They now say "Known".
- **Two languages, one profession name:** opening a profession no longer removes the recipes of a synced character whose language calls that profession the same as yours, such as Alquimia in Spanish and Portuguese.

## Alts Forever 1.22.2

- **Cooldowns no longer turn Ready too early:** Mooncloth, transmutes and the Salt Shaker could show "Ready" on a character whose cooldown was still running. The game sometimes says there's no cooldown, or only a few seconds of one, before it has loaded the real one, and Alts Forever took that at its word. A running cooldown now ends when its time is up. If a character shows a wrong time now, log in on them once. Thanks to the player who reported it.
- **Crafts with the window closed:** Mooncloth and transmute cooldowns are now read when you log in and as soon as the craft is done, without the profession window. Closing the window before the craft had finished used to leave the last cooldown's "Ready".
- **Nothing cut off in the overview:** the level, the profession icons and the skill numbers always show whole. With a font larger than the game's own they were cut to "...", and a wider column or a bigger window didn't help. Thanks to the player who reported it.
- **Smaller fix:** the tip about hiding columns is no longer cut by the window's border when you have only a few characters.

## Alts Forever 1.22.1

- **The overview fits your screen:** its columns had come to need more room than an ordinary widescreen has at the game's normal interface size, so one end was cut off and the window couldn't be moved. It's now drawn just small enough to fit, with every column showing and a little room to move it. Thanks to the player who reported it.
- **Make the overview smaller:** the grip at its bottom right now works both ways. Drag it in and the whole window gets smaller, down to half its size; drag it out for wider columns, as before. Double-click it for the usual size. The size is remembered, and Reputation and Lockouts still open beside it.
- **Cozy Sleeping Bag:** its Well-Rested buff now shows in the overview's World buffs column, and the column has the time left on the first buff to run out. Point at it to see how long each has left. Thanks to the player who asked.

## Alts Forever 1.22.0

- **Say which account a character is on:** right-click a character in the overview and choose **Account** to put them on a game account by hand: one already known, or a new one you name. It's for accounts that share one WTF folder: they share one saved file too, so Alts Forever saw them all as one account, with no Account column and one hourly instance count for the lot. The Account column, its sorting, the Lockouts window and the instance counts follow your choice, and it's kept when you log in on the character. **Automatic** puts them back, and **Rename...** replaces Name their account. Thanks to the player who explained their setup.
- **Guild column:** the overview can show each character's guild, and sort by it. It's hidden to start with: right-click the column titles and tick Guild (or type `/af columns guild`). A character's guild is recorded the next time you log in on them; until then it shows "?".
- **Sync works however you type the name's capitals:** entering "Bob smith" for Bob Smith sent the request and they could accept it, but their answers weren't recognised and the sync gave up. It now carries on under their real name. Only the account you type the name on needs this update. Thanks to the player who reported it and found the cause.
- **Cooldowns you can't have:** some characters had every recipe of a profession listed in the Cooldowns column, saved by versions before 1.20.0. Those are now cleared when you log in, leaving the real ones (Mooncloth, the transmutes), and are no longer saved. A long list of cooldowns to choose from now scrolls instead of running off the screen. Thanks to the player who reported it.
- **Sorting by level:** characters on the same level now go by how far into it they are, not by name. Click Level a second time to put your lowest character first. Thanks to the player who asked.

## Alts Forever 1.21.0

- **Done levelling:** right-click a character in the overview and tick Done levelling for a bank or profession alt you won't level further. Their Rested and Full in columns then look as they do at the maximum level, so they sort last, and they leave the XP bar's list. Untick it any time; the choice follows a sync to your other account. Thanks to the player who asked.
- **Which account is each character on?** Once Alts Forever knows characters from two or more of your game accounts (after a sync), the overview has an Account column, which you can sort by. An account goes by its most played character until you name it: right-click one of its characters and choose Name their account. The Lockouts window and the overview's instance count use that name too. Thanks to the player who asked.
- **Faster mail:** Alts Forever now does far less work at the mailbox, most of all with a full inbox or when opening one mail after another. It stops looking through a mail once it has found everything in it, and groups the inbox's many updates into one reading every half second. Thanks to the player who reported it and found the cause.
- **Sync between accounts:** sending mail to a character, or choosing their upgrade role, no longer lets an older copy of them replace the newer one on your other account; the mail and the role now go across by themselves. Forgetting the character you sync with stops the sync at once. A character lost on the way is no longer reported as a finished sync, and open bags and search windows show what came in.
- **Taking items from mail:** Take all waits for each item to really arrive before asking for the next, stops if the mailbox doesn't answer, and never takes mail whose cash on delivery it can't read.
- **Professions:** opening a profession before the game has loaded every recipe no longer removes recipes already recorded for your characters.
- **Guild banks:** a tab the game answers late is no longer lost or mistaken for another being empty, and a stack moved and split at once is noticed.
- **Smaller fixes:** upgrades no longer show an arrow when losing a set bonus outweighs the item, mail rules follow the first item still attached, world buffs are read again if the game held them back after a fight, cooldown reminders no longer pile up timers, mailbox parts are never made inside the open mailbox with a controller, and damaged recipe lists are repaired when the game loads.

## Alts Forever 1.20.1

- **Might of Stormwind:** the Alliance's world buff, the counterpart to Warchief's Blessing, now shows in the overview's World buffs column and its tooltips, listed after Warchief's Blessing.

## Alts Forever 1.20.0

- **World buffs:** a World buffs column in the overview shows which of your characters carries Rallying Cry of the Dragonslayer, Warchief's Blessing, Spirit of Zandalar, Songflower Serenade, the Dire Maul buffs or a Darkmoon Faire fortune. Point at one to see how long each has left; a character's time stops while they're logged out, as the buffs do. The column appears once any character has one. Thanks to the player who asked with Onyxia now live.
- **Guild banks:** open your guild's bank and Alts Forever reads every tab your rank can see. Item tooltips show how many it held under your characters, as "Guild bank: Name" (not in their Total), the bags window has a Guild bank view for every character in that guild (every tab together, or tab by tab with By bag, with the guild's gold), and the search lists it among who has an item. It's what the bank held when one of your characters last opened it. Set Guild bank to Never on the Tooltips page (or `/af guildbank`) and it isn't read at all; `/af guildbank forget Name` forgets one.
- **Choose which cooldowns show:** right-click a character's Cooldowns cell in the overview, or use Cooldowns to show... on the Extras page of the options, and untick any cooldown you don't want to see. It then stays out of the overview, its tooltips, `/af cooldowns` and the chat reminders, but is still kept track of, so ticking it again shows the right time. Cooldowns shorter than 2 hours are left out by themselves, so they no longer sit at "Ready" beside Mooncloth and the transmutes. Thanks to the player who asked.
- **Larger text:** a new setting on the options' main page, **Larger text in Alts Forever's windows** (or `/af largetext`), uses the game's normal text size in place of the small one in every Alts Forever window, for easier reading without making the windows themselves bigger. The overview's columns widen to fit. Windows already opened change after `/reload`. Thanks to the player who asked.
- **For addon authors:** `AltsForever.Items()` (API version 3) gives everything your characters hold in one call: for each item ID, the total and how many are in bags, bank, mail and worn, over the same characters `Count` counts.

## Alts Forever 1.19.1

- **Waylaid Crates in every language:** Alts Forever now knows all 30 Waylaid Crates and their materials by item ID, so the materials grid shows every material's icon and your characters' counts on French and other clients too, where the crate's list names the materials differently from the items. If Blizzard changes a crate's amounts, its own text is read instead, as before. Thanks to the French player who kept reporting it.

## Alts Forever 1.19.0

- **Filter your bags:** the bags window has a filter box in its top row. Type part of an item's name and everything matching lights up in the bags, bank or mail you're looking at; the Bags, Bank and Mail buttons count the matches in the other views, and the arrows step to your other characters who have some. The Search your characters button moved to the end of that row, and takes what you typed with it. In a narrow window the two get a row of their own.
- **Take all from the bags window:** at a mailbox, right-click an item in your Mail view for Take some (the list of its stacks, as a click opens) or Take all, which takes every stack straight away and says in chat how it went.

## Alts Forever 1.18.0

- **Respec costs:** when a class trainer offers to reset your talents or your Legacy talents, Alts Forever notes the price, even if you cancel. The overview's row and Spec tooltips and the Talents page (hover "Respec costs" at the top right) then show what the next reset costs and when the price next drops a step. Resets you pay for are counted, with the gold they cost. Prices are worked out from what players report: class talents 1g, 5g, 10g, then 5g more each time up to 50g, Legacy 10g, 20g, 40g, 100g and up, each dropping a step every 7 days after your last reset; the trainer's own price is used whenever you've seen it that week. Blizzard hasn't published these, so they're shown as "about".
- **Waylaid Crates on other languages:** the crate's materials grid now shows on French and other clients not in English, which write the crate's bundle list differently. Thanks to the player who reported it.

## Alts Forever 1.17.0

- **Take items from your mail:** at a mailbox, open the bags window's Mail view (or click the Alts Forever button at the top of the inbox) and click an item to list every stack of it in your mail, with who sent it, which inbox page it's on and how long it has left. Click a stack to take just that one, leaving the rest of the mail, or Take all to take every stack one after another. Mails holding the item glow in the inbox. Cash on delivery mail is shown but left for you to pay in the game's own window. With more than 100 mails the game only hands over 100 at a time; the rest come in as you empty mail. Thanks to the player who suggested it.
- **Talents page:** the character window has a Talents page after Currency, showing any character's three trees with the points they've spent, and both specs once dual spec is unlocked. Hover a talent for its spell, shift-click to link it in chat. A class's tree shows once you've logged in on a character of that class (or synced one from another account).
- **Spec column:** the overview shows each character's spec as its icon, both specs side by side with the one not in use dimmed. Hover for their names, click to open the Talents page. Thanks to the player who suggested it.
- **Dual spec:** upgrades now follow the spec you're using. Until now the first spec was always read, whichever was active.
- **Hide characters:** right-click a character in the overview and choose Hide to leave them out of the overview, tooltips, gold totals and search, while still recording them when you play them. Show them again from Hidden characters in the overview's cog menu, or with `/af unhide` and their name. Thanks to the player who asked.
- **Open the overview when you start playing:** a new setting on the Options page (off by default) opens the overview at your first login of a session, not after a reload or a quick relog. Thanks to the player who asked.
- **Class names at the mailbox:** tick "Name each character's class in the mailbox's lists" on the Mail page of the Options to see each character's class after their name in the Alts list and the Pack button's menu. Thanks to the player who suggested it.
- **What's new:** after an update, one line in chat links to a window of the latest highlights. Untick "Tell me what's new after an update" to stop it; `/af new` or What's new in the minimap button's menu opens it any time.
- **Salt Shaker fix:** the Salt Shaker could show ready while it was still on cooldown. Its countdown now runs until it ends. Thanks to the player who reported it.
- **Sync:** a character synced from another account now brings its class's talent tree and spec names with it.

## Alts Forever 1.16.1

- **Upgrades follow your talents from the first point:** a character's upgrade suggestions now go by the talent tree they've put most points in from their very first point, instead of waiting for 10. A low-level Restoration druid was being offered Feral gear until the role was set to Healer by hand; the same goes for healing shamans and priests, protection paladins and warriors, and the other trees. With no points spent, or the same number in two trees, the class's usual role is used as before. Thanks to the player who reported it.

## Alts Forever 1.16.0

- **Currency tab:** the character window has a Currency page after Skills, listing each character's currencies under the game's own headings with their amounts and icons, as the game's Currency tab does. Hover one for its description and maximum. One you've moved to Unused in the game stays under its own heading. A character's currencies are read the next time you log in on them.
- **The game's look, in the game's art:** without EllesmereUI or ElvUI, the overview and the character window now sit on the game's own copper background instead of black, and the Character page shows the class's emblem behind its stats, as the game's character window does. The class emblem shows in EllesmereUI's look too.
- **Wider overview:** drag the grip at the overview's bottom right to make it wider. Every column with text gets a share of the room, so names, zones and the like that were cut off now fit, without making the whole window bigger. The width is kept between sessions; double-click the grip to put it back. Thanks to the player who asked.
- **Bags and Bank columns sort by size:** smallest bags first, then the fewest free slots, so the order no longer changes with every item looted and you can see who needs bigger bags. Thanks to the player who suggested it.
- **Options in pages:** the Options page is now split into General, Tooltips, Upgrades, Mail and Extras, with buttons to each at the top of every page. The Mail page also has the mail rules' switches (fill in the To box, the Pack button), and Extras has automatic sync.

## Alts Forever 1.15.0

- **Set bonuses in upgrades:** upgrades now weigh the set bonuses an item would bring or cost. An item that would break a set bonus says "loses set bonus" in orange, and one whose stats gain less than the bonus it costs says "set bonus worth more" in grey and isn't offered on the character sheet's anvils. A set piece that completes a bonus says "adds set bonus", without arrows if it's worse on its stats. Common stat bonuses (armor, defense, stats, attack and spell power, crit, hit and the like) count towards the score on English clients; other bonuses, such as procs, are named but not scored. Piece counts the game hides while you wear a set are learnt as you see the set's items and remembered.
- **Character window in EllesmereUI's look:** with EllesmereUI, the character window now matches its character sheet: item levels on each slot, the equipped item level at the top, an eye in the title bar to hide them, Character, Reputation and Skills as tabs along the bottom (or down the side if you use its "Use Side Tabs"), professions down the side, and flat Reputation and Skills lists with skill bars in its bar colour. The game's look is unchanged.
- **Secondary professions in the export:** Cooking, First Aid and Fishing are now in every export format.
- **Recipe tooltips on German and other clients:** clients that number the parts of the game's "Requires" line (German "Benötigt %1$s (%2$d)") showed no Known / Can learn / Needs skill lines on recipes, and upgrades ignored profession requirements. Both now read it.
- **Fixes:** the overview's group +/- is no longer cut off at the window's edge, the numbers on the character window's bars sit in the middle again, and a cooldown reminder far in the future no longer asks the game for a timer it refuses.
- **For addon authors:** API version 2 adds `AltsForever.Characters()`, `AltsForever.Character(name)` and `AltsForever.CountOn(name, itemID)`. See the README.

## Alts Forever 1.14.3

- **Cooldowns 49 days too long:** a cooldown on the character you're playing could show about 50 days left ("50d 5h" on a 12-hour cooldown). The game's cooldown clock restarts every 49.7 days of PC uptime, and readings across that restart are now put right, for profession cooldowns, the Salt Shaker, Dedicated Study and the hearthstone. Times already saved wrong are corrected the next time you log in. Thanks to the player who reported it.

## Alts Forever 1.14.2

- **Cooldown reminders:** a line in chat when one of your characters' cooldowns comes ready (profession cooldowns, the Salt Shaker, Dedicated Study), and at login for any that came ready while you were away. Turn it off under Extras on the Options page, or with `/af cooldowns off`.
- **When it's ready, by the clock:** cooldown times now also say when they'll be ready, such as "ready in 3h 20m (at 20:19)", in the game clock's 12 or 24-hour form, with the day when it isn't today. Thanks to the player who suggested both.
- **Dedicated Study fix:** a character could show Dedicated Study as ready while it still had hours of cooldown left. The countdown now stays until it runs out, and is read again when the game finishes loading your spells. After a Legacy respec, which resets the cooldown, the new time shows the next time you use it. Thanks to the player who reported it.

## Alts Forever 1.14.1

- **Dedicated Study:** the Legacy talent's 23-hour cooldown now shows with the profession cooldowns: in the Cooldowns column, the character's tooltip in the overview and `/af cooldowns`. Each character appears once they've used it, and it turns to Ready when the cooldown ends, or after a Legacy respec, which resets it. Thanks to the player who suggested it.

## Alts Forever 1.14.0

- **Professions you're not levelling:** untick a profession you're keeping where it is, such as Cooking on every alt but one, on the Skills page of the character window, or from Skill-ups when you right-click a character in the overview. That character then drops out of the Skill-ups list on materials, loses "skill-ups to" under Can craft and the skill-up marks in the mail list, and the overview says "not levelling" beside it. They're still listed under Can craft. Thanks to the player who suggested it.
- **Bars as the game draws them:** the character window's Reputation and Skills bars now use the game's own bar, as its Reputation window does, instead of a flat brighter one.
- **Reputation headings:** the character window's Reputation page groups factions under the game's own headings (Horde, Steamwheedle Cartel, Other...), in the game's order. Each faction's heading is learnt from your reputation list, so one under a heading you keep folded shut shows under Other until you open it once.
- **Docked windows stay with the overview:** clicking the overview, or a window docked to it, brings them all to the front together, so another window can no longer end up between them.

## Alts Forever 1.13.2

- **Salt Shaker cooldown:** a leatherworker's Salt Shaker now shows with the profession cooldowns: in the Cooldowns column, the character's tooltip in the overview and `/af cooldowns`, once it has been used. Thanks to the player who suggested it.

## Alts Forever 1.13.1

- **New characters sorted again:** since a recent game update the game no longer tells addons which realm a character is on, so every character made since then stayed under "Not sorted yet" in the overview, and could be counted with characters it can't mail. Alts Forever now asks the game which ruleset the character plays under and sorts it by that. Characters already sorted stay as they are, and unsorted ones sort themselves the next time you log into each. Thanks to the player who reported it and ran the checks.
- **RP-PvP is its own group:** RP-PvP characters were grouped with Roleplaying ones; they now have their own heading, and their own mail and auction house in tooltips.

## Alts Forever 1.13.0

- **Export your items:** the Export window (the note button in the overview, or `/af export`) has a fourth format, **Items**: every item in each character's bags, bank, mailbox and worn gear, one row per item with the character, where it is, its name, quality, count and item ID, ready to paste into Excel or Google Sheets. Items the game hasn't loaded yet fill in a second or two after the window opens. Thanks to the player who asked.
- **Windows close in combat:** the close button (X) on Alts Forever's windows did nothing during a fight (the game refused it with "Interface action failed because of an AddOn"); it now closes them, in combat too. And starting a fight now closes every Alts Forever window, as EllesmereUI closes its options, so none is left over the screen while you fight. They can still be opened during a fight.
- **Choose what item tooltips show, and what waits for Shift:** on the Options page, each part of item tooltips is now **Always**, **Shift** or **Never**: item counts, the Total line, Can craft, Skill-ups, recipe status, upgrades, Waylaid Crate materials, and other rulesets and factions. Put the long parts on Shift and the tooltip stays short until you hold Shift. `/af shift` lists the choices and `/af shift <part>` puts one on Shift. Your current settings carry over (on is Always, off is Never), and the Total line can now be turned off too. Upgrade weights... now sits under the two craftable-upgrade boxes. Other rulesets on Shift applies to item tooltips; the gold and XP bar tooltips show them unless set to Never. Thanks to the player who asked for Skill-ups and the Total on Shift.

## Alts Forever 1.12.2

- **Silver back in the overview:** characters with under 100 gold show their gold and silver again ("12g 45s"); from 100 gold it's still whole gold, to keep the window narrow. Thanks to the player who asked.
- **New characters sorted into their ruleset and faction:** if the game hadn't said which realm a character is on by the time Alts Forever started, the character stayed under "Not sorted yet" in the overview, every session. It's now asked again as the world loads and a few times in the first minute, and the realm's shown name is used if the game gives no other. Gold history kept for such a character joins its group's once the realm is known. Thanks to the player who reported it.
- **Bags window down to 8 slots across:** drag it as narrow as the game's own bank, so a bank sorted in rows of 8 keeps its rows (it stopped at 10). At that width the Bags, Bank and Mail buttons leave out the lit item's count (the character menu still has it), and the footer shortens "Bank last visited: 3d ago" to "3d ago" when space is short. Thanks to the player who asked.
- **Easier to read reputation bars:** the Reputation page's bars take the game's own reputation colours, darker than before, and the text on them is outlined, so it no longer gets lost on bright yellow and green.

## Alts Forever 1.12.1

- **Professions the game names two ways:** some game clients call a profession by one name in the skills list and another in the profession window (a Spanish client says "Costura" in one and "Sastrería" in the other for Tailoring). Alts Forever took them for two professions, so that profession's recipes never showed: its tab said "Not scanned" and recipe tooltips couldn't find it. Professions are now matched by skill line, which is the same in every language. Open the profession's window once on each character it affected. Thanks to the player who reported it and ran the checks.

## Alts Forever 1.12.0

- **One window per character:** a character's gear, reputation, skills and professions are now one window with tabs down its side, as the game's own character window has: **Character** (their gear as on the character sheet, with level, rested XP, gold, item level, durability, zone, hearthstone, time played and the like between), **Reputation**, **Skills**, then a tab per profession, with the professions window's look. Click a character in the overview for it, or pick a page from a character's right-click menu; the character button at the top switches character and stays on the same page. It replaces the separate gear panel and professions window.
- **Craftable upgrades on every character's page:** the Character page shows the same anvils as your character sheet, for whoever you're looking at: an anvil with green chevrons beside a slot when one of your characters who can mail them can craft something better for it that they can wear now and that binds when equipped. Hover it for the best few and who makes them, click it for all of them. So you can see that Vespera could make Kadmai a better belt without logging in to Kadmai. It follows the "Show craftable upgrades on the character sheet" setting.
- **Skills, as in the game's Skills tab:** every character's professions, secondary professions, weapon skills and armour, with their ranks as bars. Weapons and armour their class could use but they haven't trained show as **Not trained** (or the level they can learn it at), and hovering a weapon skill says how far it is behind the most for their level. Weapon skills are read each time a character logs in. Thanks to the player who asked.
- **Upgrades they haven't trained for:** an upgrade a character can't use until a weapon master teaches them the skill (or, for armour, until they learn it) is still listed in item tooltips, in grey with "needs training", and the character sheet's anvils leave it out. Characters who haven't logged in since are judged by their class as before.
- **Gold you can actually move:** gold totals now count only the characters you can mail from the one you're on, since gold can't be sent to another ruleset or faction: the overview's Total gold (now always shown, also when the overview is split into groups) and the Total on your bag gold. Each group's heading still shows its own gold. Tick **Count other rulesets and factions in gold totals** on the Options page (or `/af rulesets gold`) to count everyone again.
- **Hide other rulesets and factions in the overview:** untick **Overview: show other rulesets and factions** (or `/af rulesets overview`) to list only the characters you can mail; the footer says how many are hidden. The options menu now has all three switches under **Other rulesets and factions**: in tooltips, in the overview, in gold totals. Before, its one tick box only changed tooltips, which looked as if it did nothing. Thanks to the player who asked.
- **Columns you can hide:** the first time you open the overview, a short tip points out that right-clicking the column titles chooses which columns show. It shows once.

## Alts Forever 1.11.0

- **A narrower overview:** each main profession now shows as its icon and skill instead of its name, and gold shows to the whole gold with the coin ("1,234"). Hover a row for the professions' names and gold to the copper. With every column shown the window is about 130 pixels narrower, even with the new secondary profession columns below. Thanks to the player who asked.
- **Secondary professions in the overview:** Cooking, First Aid and Fishing get a narrow column each after Professions, under the profession's icon, with each character's skill (blank if they haven't learned it). Click an icon to sort by it, highest first. Hide all three at once from the column menu ("Secondary professions") or with /af columns secondary. Thanks to the same player.

## Alts Forever 1.10.1

- **Pack for someone else:** right-click the **Pack** button at the mailbox for everyone your mail rules have something for in your bags, with how many stacks each. Pick one to put them in the To box, and Pack packs theirs instead, so you can skip the character it picked without typing a name.
- **Full in:** a new overview column beside Rested shows how long until each character's rested XP is full ("2d 4h"), at the rate where they logged out: in orange when they're outside an inn or city, where it fills four times slower. Click its title to sort by it, soonest first, or hide it from the column menu. Thanks to the player who asked.
- **Sync stops when the other character logs out:** if your other account logged out part way through a sync, the rest of the swap went on being sent to them, and every message printed "No player named ... is currently playing." in chat until you relogged or they came back. The sync now stops at the first of those lines, and hides them.

## Alts Forever 1.10.0

- **Profession cooldowns:** Mooncloth, transmutes and other crafts with a cooldown now show when each of your characters can make them again, in a new **Cooldowns** column in the overview: a green Ready (or "2 ready") when one is, otherwise how long until the soonest. Point at it to see each one, or click it to open that character's professions. The column appears once one of your characters has a cooldown, so it stays out of the way for everyone else; hide it or show it from the column menu like any other; /af cooldowns lists everyone in chat. A cooldown is picked up when that character crafts it with their profession window open, or opens the window while it's running. Transmutes that share one cooldown show as one line. Thanks to the player who asked.
- **Every character's bags at a glance:** point at the **Bags** or **Bank** column title in the overview for a grid of all your characters: each bag's slots (the backpack and the bank's own slots, the same for everyone, are left out), a "-" where a bag slot is empty, then free slots of the total, as in Altoholic's bag report. Handy for planning bag upgrades or passing old bags to an alt. An empty reagent bag slot now counts as a bag slot with no bag, and the bank shows each bank bag by name, bought bank bag slots with no bag in them, and how many are still to buy (from each character's next bank visit). Thanks to the player who asked.
- **Special bags aren't counted as free space:** quivers, ammo pouches, soul bags and profession bags (herb, enchanting, mining and the like) only hold some things, so the Bags and Bank columns now count only the space your loot can go in. They're still listed when you point at a cell, and they're coloured in the lists and the grid, with a key saying which is which. The reagent bag still counts, and has a colour of its own.
- **Can craft and recipe status are now two settings:** "Show Can craft and recipes" is split into **Show Can craft** (which of your characters can make an item, on item tooltips) and **Show recipe status** (Known, Can learn or Needs skill for each character, on recipe tooltips), so you can keep one without the other. On the Options page, or `/af crafting` and the new `/af recipes`. If you had the old one off, both start off. Thanks to the player who asked.
- **Alts with the same first name are told apart:** where Alts Forever shows only first names to save room (Skill-ups and crate tooltips, search results, the mail rules, the Reputation and Lockouts windows, the profession window's character button), a character whose first name another of yours shares now shows their full name, so Kuro Don and Kuro Longbraid no longer both read "Kuro". Thanks to jeske for the fix.
- **For addon authors:** other addons can now ask Alts Forever how many of an item your characters have, with `AltsForever.Count(itemID)`. Described in the README.

## Alts Forever 1.9.1

- **Hearthstone cooldown:** pointing at a character in the overview now shows when their hearthstone is ready again, beside where it's set ("Stormwind · ready in 23 min"). Each character's is read when you next log in on them. Thanks to FelixFitzgerald for the suggestion.
- **Controllers:** the small Alts Forever button that 1.9.0 put in the bag window's title bar with the Gamepad UI on is gone again: it didn't work well with a controller. Open every character's bags with the **Bags and bank** key binding (Key Bindings > Alts Forever) or a `/af bags` macro instead.

## Alts Forever 1.9.0

- **Mail rules for bind-on-equip items:** send all your BoE weapons to one character (to sell them, say) and all BoE armour, or every BoE item, to another. Attach a BoE item at the mailbox, open the arrow beside the To box and tick the rule you want. A rule for the item itself or its category still comes first, then BoE weapons or armour, then all BoE. Rings, necks, trinkets, cloaks and shields count as armour. The Pack button picks up only items that aren't bound yet. Thanks to the player who asked.
- **Bag space in the overview:** new **Bags** and **Bank** columns show each character's free slots out of all their slots, in orange once a tenth or less is free. Point at one to see every bag in turn: its name, what kind it is (Herb Bag, Quiver...), how full it is, and any bag slot with no bag in it; for the bank, each tab and when it was last visited. Click it to open that character's bags or bank. Group headings add them up, the column titles total every character and name who has a bag slot to fill or a bank not visited yet, and a click on the title sorts the fullest first. Hide either from the column menu like any other. Thanks to the player who asked for Altoholic's bag report.
- **Change the upgrade weights:** a new **Upgrade weights** window shows what each stat is worth to each role (Caster, Healer, Tank, Melee...), and you can change any of them. Changes count for every character judged by that role, and **Reset this role** puts them back. Open it with the **Weights...** button beside Show upgrades on the Options page, from a character's right-click menu, or with /af weights. Thanks to the player who asked whether the weights can be set like Pawn's.
- **Controllers:** with WoW's Gamepad UI on, any Alts Forever menu (the cog, a character's right-click menu, the column and character pickers, the bag portrait entry...) left the game blaming Alts Forever with an "AddOn tried to call the protected function SetPreferredGamepadInteractTarget()" error once the menu or a window closed. That's a quirk of the game's controller support with any addon's menu, so with the Gamepad UI on Alts Forever now shows its menus in a small window of its own, which the D-pad moves through: entries with more choices open a sub-list, B goes back. The profession window's filter becomes a plain Filter button, and the bag portrait entry is replaced by a small Alts Forever button in the bag window's title bar, beside the close button. Mouse and keyboard players see the same menus as before. Thanks to the player who sent the error.
- **Escape closes one layer at a time:** with a window open over the overview (bags, gear, reputation, lockouts, professions...), Escape now closes that window and leaves the overview open; the next press closes the overview. Before, some windows took the overview with them and others (search, export) didn't.
- **Send no longer stays greyed out at the mailbox:** when an attached item hadn't been loaded by the game yet, its name (and so the mail's subject) was missing, and Send needs a subject. Alts Forever now asks for the name and fills the subject in as soon as it arrives.

## Alts Forever 1.8.1

- **Upgrade suggestions weigh stats more like Pawn:** casters and healers now value Spirit and Intellect more and Stamina less, so a priest is no longer offered +2 Stamina over the +1 Spirit they wear. Rogues value Strength more; tanks value armour less and their weapon more; protection paladins value spell damage a little less and Intellect, crit and mana regeneration a little; Survival hunters value their melee weapon more. Hunters' other weights are unchanged. Some upgrade arrows and anvils will change. Thanks to the player who asked.
- **Dodge, parry and block were badly overrated:** the game gives them as ratings (12 dodge, 15 parry or 5 block is 1%), and Alts Forever counted each point as a whole percent, so gear like the Boots of Avoidance or the Boar Signet looked like huge upgrades for tanks.
- **New stats count:** haste, expertise and spell damage of one school ("+17 Arcane Damage") now count towards upgrades. School damage counts for the classes and talent trees that cast it: Arcane for an Arcane mage, Shadow for a warlock or Shadow priest, Holy for a Protection or Retribution paladin, Nature for a shaman, and so on.

## Alts Forever 1.8.0

- **Mail in the bags window:** a new **Mail** button beside Bags and Bank (also in a character's right-click menu) shows what was in that character's mailbox when they last opened it, plus anything your characters have mailed them since. It can't know about mail that arrived after that, and says so, with when the mailbox was last opened at the bottom. Searching for an item that's only in someone's mail now opens it there. Thanks to the player who asked.
- **Items keep their bonus:** weapons and armour with a random bonus or an enchant, such as a Curved Dagger of Intellect, now show as themselves in the bags window, with their full name and stats, and link as themselves. Each character's items are picked up the next time you log in on them or visit their bank. Thanks to the player who reported it.
- **Search lights up every match:** with the bags window open, everything matching what you type is lit up, and the Bags, Bank and Mail buttons say how many are in each. Point at a result to see only that item, click it to keep it, and click it again to go back to every match. While one item is lit, the buttons show how many of it are in each place.
- **Only Shift links:** clicking a result that nobody has (one your characters can only craft) no longer puts it in chat. Shift-click or Shift+Enter links an item and changes nothing else.
- **Mail subject:** WoW Forever's mail window doesn't name a mail after what you attach, so the Send button stayed greyed out until you typed a subject. Alts Forever now fills an empty subject with the first item, e.g. "Linen Cloth (20)", when you attach something or use Pack. A subject you type is never changed.
- **Tooltips:** if the per-character counts can't be lined up in columns (an unusual font, or another addon getting in the way), they now show as plain text instead of leaving only the names. Thanks to the player who reported it.
- **Sync:** the game's "No player named ... is currently playing" line for an offline sync partner no longer slips through when the automatic check had to wait its turn.

## Alts Forever 1.7.0

- **Mail rules:** tell Alts Forever which of your characters always gets an item, or a whole kind of item, such as all your cloth to your tailor. At the mailbox, attach something, pick the character from the arrow beside the To box, then open the arrow again and tick **Always send Silk Cloth here** or **Always send all Cloth here**. The arrow also suggests rules from who uses the item in their known recipes.
  - When the first item you attach has a rule, its character is filled in for you, and a line above the attachments says which rule did it (click it to undo). A name you type or pick yourself is never replaced.
  - A **Pack** button above the attachments attaches everything in your bags that your rules send to that character, in one click. Shift-click it to send full stacks only. Soulbound items are left out.
  - **Mail rules...** at the bottom of the arrow's menu, or `/af mailrules`, lists your rules, removes them, and turns the filling in or the Pack button off. Horde and Alliance characters can each have their own. Turning off **Send mail to alts** turns mail rules off too, and keeps them.
- **Posty Forever:** the Alts Forever arrow now sits beside Posty's address book button instead of under it, and the Mail rules window opens past its Quick Attach buttons. With Posty's **Autofill last person mailed**, a mail rule takes over from the name Posty filled in (undo puts it back).
- **`/af settings`** (or `/af options`) opens the Options page. `/af help` still lists every command in chat.

## Alts Forever 1.6.0

- **WoW Forever's window frame:** Alts Forever's windows now use the same bronze frame as the game's own windows, in place of the older grey one. With EllesmereUI or ElvUI they keep those looks, as before.
- **Windows stay where you put them:** the overview, bags, search, professions, reputation, lockouts, export and sync windows open where you last left them, on every character. Drop one against an edge of the overview and it docks there and follows the overview when you move it. The bags window and the search now open beside the overview when it's open. **Reset window positions** in the overview's cog menu, or `/af resetwindows`, puts them all back.
- **Pin characters:** right-click a character in the overview and choose **Pin to top**. Pinned characters stay at the top of their group in the order you choose (**Move up** and **Move down** in the same menu), whatever column the overview is sorted by, and are marked with a star. `/af pin Name` does the same.
- **Hide columns:** right-click the column titles in the overview, or open **Columns** in its cog menu, and untick the columns you don't want; the window narrows to fit. **Show all columns** at the top of that list, or `/af columns`, brings them all back.

Thanks to Veltharen for these suggestions.

## Alts Forever 1.5.1

- **Sort the overview:** click a column title to order your characters by it, and click again to reverse it. Character, Level, Rested, Well Rested, Legacy, Gold, Mail, Zone, Played and Last seen can all be sorted, and a small arrow shows which one is in use. Your choice is kept when you reload or log back in. Level, highest first with the character you're on at the top, is still how it starts; click Level to go back to it. With ruleset or faction headings, characters are sorted inside each group. The character lists in the bags window, the search, the professions window and the export follow the same order. Thanks to Han for the suggestion.

## Alts Forever 1.5.0

- **Craftable upgrades for other players:** inspect a player and an anvil appears beside each of their slots that you or one of your characters could craft an upgrade for, as on your own character sheet. Hover it for the best few and who makes them, click it for the full list. They're judged by the role their talents give (the hover says which), and only items that bind when equipped and that they can wear now are shown, since nothing else can be handed over. Players of the other faction are left out. Turn it off with the new **Show craftable upgrades when inspecting a player** box on the Options page, or `/af inspect`. Thanks to the player who suggested it.
- **Upgrades: crit and hit were badly overrated.** The game reports them as ratings (14 crit rating is 1% crit, 10 hit rating is 1% hit), and Alts Forever counted each point as a whole percent. Items with crit or hit on them now score what they're worth, so some upgrade arrows and anvils will change.
- **Upgrades follow Forever's talent trees more closely:** a druid's weapon damage now counts in cat and bear form; casters and healers get credit for crit and hit, which are one stat for everyone on Forever; healing power counts a little for casters and protection paladins; Intellect counts for Enhancement shamans and Marksmanship hunters; rogues can be suggested one-handed axes. Beast Mastery and Marksmanship hunters' melee weapons are judged on their stats, not their damage, while Survival's count for more and its bow for less; Intellect and spell damage count a little more for Retribution paladins, and spell damage a little for Enhancement. Hunters can now pick Ranged, Marksman or Melee under Upgrade role (or `/af role`).
- **EllesmereUI's bags:** the Alts Forever button in its bags and bank header no longer sits under EllesmereUI's newer buttons (the junk coin, and Sell Junk at a merchant). It now follows that row as it changes, in both the EllesmereUI and the WoW Forever style. On a very narrow bags window with no room left in the row, it moves to the bottom left corner until there is.
- **Overview buttons with EllesmereUI or ElvUI:** every button at the top of the overview now takes their look, not only the first few.
- **Reputation panel:** it now updates when you forget a character or a sync arrives while it's open, and hovering a faction afterwards no longer raises an error.
- **Craftable upgrades on the character sheet:** the anvils keep trying for a few seconds while the game is still loading item details after login, so they no longer stay missing until the sheet is reopened.
- **Waylaid Crates:** a material whose name the game loads late is now filled in on the next hover.
- **Professions:** a skill reading that comes back empty while you play no longer removes a character's professions.
- **Recipes:** recipe items are now recognised on clients that write the name with a full-width colon (Chinese).
- **Search:** closing and reopening the search keeps the item you had selected.
- **Gear:** upgrade arrows refresh only when a character's gear really changed.

## Alts Forever 1.4.0

- **Your alts' professions:** press the new anvil button at the top of the overview, right-click a character and choose **Professions**, or type `/af prof` and their name, to browse their recipes in a window laid out like the game's own profession window, even while they're offline: a tab for each profession, the rank bar, the recipes in the game's categories with the skill-up arrows they had when that character last opened it (grey once their skill has passed it), how many they could make from their bags and bank, and each recipe's reagents with how many they have. Search and filter as in the game (have materials, has skill-up). Open each profession once on each character after updating, so Alts Forever learns the categories and colours; until then their recipes are listed under Other, with a note saying so.
- The overview's row hint now says right-click opens the menu (bags, professions and more), not only Forget.
- **Instances this hour on every character:** the overview's Lockouts column now shows each character's game account's count ("2/10", orange at 10/10) on every character of that account, so you can see at a glance who can still go in, then the number of raid lockouts the character has, after a key icon. Hover a character for the account's visits still counting, then their lockouts. The counts and the footer's wait now update by themselves while the overview is open, so an account at 10/10 shows free again as soon as a visit stops counting. A character not logged in since 1.2.0 shows "?" until they are, rather than looking free.
- **Upgrades for protection paladins:** spell damage now counts for a paladin judged as a tank, as much as Stamina or Defense: most of a protection paladin's threat is holy damage (seals, Consecration, Retribution Aura). Before, a helm with spell damage scored as if it had none, so the Defense one always won. Warrior tanks are unchanged. A paladin you already set to Tank stays that way.

## Alts Forever 1.3.0

- **Lockouts window:** the new key button at the top of the overview (or `/af lockouts`) opens a window with the instances each game account has entered this hour, listing every one still counting with the character who went in and when it frees up (hover one for when you entered and left), and your raid lockouts with raids down and characters across, as in the Reputation panel (hover a raid for each character's bosses killed and reset). It updates while open, counting down each visit's minutes. With more characters or visits than fit on your screen, the raid grid repeats in blocks and the window scrolls (mouse wheel or the arrows). `/af lockouts` no longer prints to chat.
- **Reputation and Lockouts beside the overview:** they now open where they don't cover the overview or each other: below it, beside or below the other one, above it, or to its side, wherever the screen has room. One opened under an overview near the bottom of the screen used to be pushed up over it.
- **Tooltips off, all or in part:** a new **Show Alts Forever in tooltips** box at the top of the Options page (or `/af tooltips`) turns off everything Alts Forever adds to tooltips, for players who want the game's tooltips untouched; the overview, bags and bank, search and lockouts still work. The boxes under it turn each part on or off: item counts, Can craft and recipes (new, `/af crafting`), skill-up details, upgrades, Waylaid Crate materials (new, `/af crates`), your alts' gold on the bag money (new, `/af gold`), your alts on the XP and reputation bars (new, `/af bars`), and other rulesets and factions. They grey out while it's off and keep their ticks for when it's back on. Until now Can craft, recipes, crates, gold and the bars couldn't be turned off.

## Alts Forever 1.2.0

- **Lockouts:** the raids each character is saved to, and when each resets, as with SavedInstances on retail. A new Lockouts column in the overview, the list (with bosses killed) when you hover a character, and `/af lockouts`. Read each time you log in on a character and after every boss kill. Forever's raids aren't out yet, so the column stays empty until then (dungeons don't lock you out).
- **Instances this hour:** Forever lets each game account enter 10 dungeons and raids an hour, all its characters together. The overview's footer now counts them ("Instances this hour: 3/10", in orange with the wait once you reach 10), and `/af lockouts` says when the next one frees up. Going back into the same dungeon (a corpse run, a reload, stepping out and in) isn't counted twice. With your accounts synced, you see each account's count by its most played character ("Kadmai 3/10, Brak 1/10").

## Alts Forever 1.1.1

- **Characters on one ruleset are no longer split up:** the game can give characters on the same ruleset different realm names (Realm10RP and Realm11RP). They now count as one group, so they share a heading in the overview and show up for each other in the mailbox's Send to list, tooltips, gold totals and sync. Gold history kept separately for each realm name is joined up too. Thanks to Aaron for the report.
- **Sync timing:** a sync that falls due while you're in combat now runs as soon as the fight ends, and syncing by itself really is every 10 minutes (it could take up to 20).

## Alts Forever 1.1.0

- **Sync with your other game accounts:** see all your characters from every account, under the same Battle.net account or not. Press the new sync button at the top of the overview (or type `/af sync`), enter the name of your character on the other account and press Sync; a progress bar shows how it's going. Both characters must be online at the same time, on the same ruleset and faction, and the other side is asked to accept the first time. Each side sends every character it knows, so one sync brings your characters on every ruleset and faction.
- **Stays in sync by itself:** once you've synced, your accounts swap changes on their own whenever both are online, when either logs in and then every 10 minutes. Untick it in the sync window, or type `/af sync auto`. A character you forget stays forgotten unless it's played again.

## Alts Forever 1.0.2

- **Bags window:** the keyring no longer counts as free bag space, so the slots free line shows the room you really have. Empty keyring slots are gone from the window, and any keys you carry still show.
- **Gold tooltip with EllesmereUI's bags:** if you've turned EllesmereUI's gold tracking off, Alts Forever's gold tooltip shows there again. EllesmereUI had moved that setting.

## Alts Forever 1.0.1

Fixes found in a full review of the code before the live launch.

- Rulesets (Normal, PvP, Roleplaying, Hardcore) are now named from what the game says it's running, not only from the realm name, so the overview and tooltips name them correctly on live realms whatever they're called.
- **Moving to the live game:** characters from the beta are recognised in older saves too (from before 0.12, which didn't record realms), and a live character whose realm couldn't be read once is never taken for one of them.
- **Played time** no longer counts time spent logged out.
- **Professions:** a profession you drop is no longer offered for crafting or skill-ups, and its recipes are forgotten (learn it again and its recipes read "Not scanned" until you open it). A login where the game hasn't sent your professions yet no longer loses them.
- **Recipe tooltips:** recipe lines no longer go missing after hovering a recipe before it has loaded.
- **Upgrades:** the same item with a better random suffix ("of the Monkey") now shows as an upgrade; a second copy of a ring that isn't unique can go on the other finger; an off-hand weapon is never compared with a shield.
- **Bags window:** a character's bank you haven't visited no longer shows their bags instead; a bag name that loads late fills in.
- **Search:** opened from another ruleset's bags window, it finds that character's items; item names that load slowly are waited for.
- **Overview:** the Mail column updates while the overview is open when you read your inbox or mail an alt.
- **Gold history:** days start at local midnight during daylight saving time too, not an hour off.
- **Character sheet anvils:** worked out once when a batch of items arrives instead of once per item; forgetting a crafter updates them.
- **Sturdier saved data:** more kinds of damage are repaired at login instead of causing errors.
- Hovering the same Waylaid Crate again is quicker.

## Alts Forever 1.0.0

Ready for the launch of WoW Forever. Thank you to everyone who tried Alts Forever during the beta and sent ideas and reports: many of the features here came from you.

- **Item names for use outside the game** (off by default; options, or `/af itemnames`): for players who read Alts Forever's saved file with their own tools. Bags, bank and mail store only item IDs and counts there; with this on, the name and quality of every item your characters have are saved too when you log out. It adds nothing in the game and uses a little more memory, so leave it off unless you read the file. Thanks to the player who asked for this!
- **Ready for the live game:** the first time you log in on a live realm, Alts Forever forgets your characters from the beta, who don't carry over, along with their gold history and Legacy points, and tells you in chat (your settings are kept). A new character with the same name as one of your beta characters starts fresh instead of inheriting the beta one's bags, bank and gold.
- **Sturdier saved data:** if Alts Forever's saved file is damaged (edited by hand, or written by another copy of the addon), it's repaired when you log in instead of stopping the addon from loading. Only the damaged values are dropped and recorded again as you play; everything else is kept.

## Alts Forever 0.16.0

- **Export your characters** (the note button in the overview's title bar, or `/af export`): every character's level, XP, rested, Well Rested, Legacy points, gold, professions, mail expiry, zone, time played and when you last played them, ready to copy with Ctrl+C, grouped by ruleset and faction like the overview. Pick the format: **Spreadsheet** (columns that paste straight into Excel or Google Sheets, with gold, percentages and dates as numbers), **Text** (readable lines for notes or chat) or **Markdown table** (for Notion, Obsidian and the like). (A player's request.)
- The overview's "Online" (your own row, under Last seen) is now in your game's language.

## Alts Forever 0.15.0

- **Search your characters** (`/afs`, the magnifier in the overview, Search... in the options menu, or a key binding): type part of a name to find every item your characters have or can craft, with how many, who has them and who can make it. Enter opens that character's bags or bank with the item lit up, and the search stays open beside it for the next one; a worn item opens their gear on the search's other side (it stays lit as you switch character or bags and bank; the arrows at the bottom step through everyone who has it, the character list shows how many each has, and "Showing: ..." clears it). Right-click a result to choose whose bags or bank; Shift+Enter links it. The bags window has a search button in its title bar too, and a character menu beside the search box narrows it to any characters you tick, or all of them. With the bags window open the search starts on that character, opened beside it, with the selected item lit as you go (Enter keeps it lit while the search is open, and closing the search shows every slot again; the bags window keeps one height meanwhile). The search remembers what you last typed. `@owned` (has it) or `@craft` (can make it) narrows it. `/af find` opens it too, instead of listing items in chat.
- **Bags window with EllesmereUI:** its slots, and the gear panel's and craft list's, now look like EllesmereUI's bags and character sheet: square icons with a thin border in the item's quality colour, faded empty slots, outlined counts and light grey section headings, and with EllesmereUI's bags in use the same background as theirs.
- **Options page tidied:** two columns with headings (tooltips and their icons on the left; extras, minimap button and window size on the right), so nothing runs off the bottom.
- **Shorter options menu:** right-clicking the minimap button (or the overview's cog) now offers Open overview, Bags and bank, Show other rulesets and factions and Settings…; the settings you only set once are on the Options page. Memory use is still `/af mem`.
- **Controller:** the character sheet's anvils work with the Gamepad UI (A opens the list with focus in it, B closes it), and the window size has - and + buttons.

## Alts Forever 0.14.0

- **Upgrades shown as chevrons:** instead of a percentage, an upgrade now shows one green chevron for minor, two stacked for decent and three for major. It's judged against everything the character wears, not just the item it replaces, so +1 Agility over a cloak with only armour no longer shows as +583%.
- **Craftable upgrades on the character sheet:** a small anvil appears beside a gear slot when you or one of your alts can craft an upgrade for it that you can wear now and that binds when equipped. Armour is only the heaviest type you wear (no leather for a warrior), and only characters who can mail you count. The anvil carries the best one's chevrons, so you can judge each slot at a glance. Hover it to see the best few and who makes them; click it to see them all (shift-click one to link it). Turn them off with **Show craftable upgrades on the character sheet** in the options, or `/af anvils`.
- **Window size** (options, or `/af scale 150`): make Alts Forever's windows bigger or smaller, from 50% to 300%, on top of the game's UI scale. Handy if you play at a small UI scale. With EllesmereUI, the windows follow its Window Scale until you choose a size of your own. Thanks to the player who asked for this!
- **Weapons compared like for like:** a weapon is only judged against the kind you wield now. With a sword and shield (or two one-handers) you see one-handed upgrades, not two-handers weighed against both; with a two-hander, only two-handers.

## Alts Forever 0.13.0

- **Show item counts** (options, or `/af counts`): turn off the item counts in tooltips if another addon, such as Baganator or Bagnon, already shows them, so you don't see two lists. Can craft, skill-ups, upgrades and Waylaid Crates stay.
- **Data broker launcher:** with a data broker display such as Bazooka, Titan Panel or ChocolateBar, Alts Forever shows up there: click for the overview, right-click for options. Hide the minimap button and it stays. Thanks to the player who asked for this!
- **Upgrades at the profession trainer:** hovering a recipe in a trainer's list now shows which of your characters the item it makes would be an upgrade for, like recipe items already did. If the item binds on pickup, only you are listed.

## Alts Forever 0.12.0

- **Rulesets and factions kept apart:** Normal, PvP, Roleplaying and Hardcore each have their own auction house and mail, and mail never crosses factions, so those characters can't trade with yours. Alts Forever now notes each character's ruleset when you log in on them. Thanks to the player who asked for this!
  - The overview groups your characters by ruleset and faction (e.g. "Normal · Horde"), each with its own gold total. Click a group's heading to collapse it. The bags window's character list uses the same groups.
  - Tooltips (items, gold, Can craft, skill-ups, upgrades, XP and reputation bars) and `/af find` list only characters you can mail. Turn on "Show other rulesets and factions" in the options, or `/af rulesets`, to see the others too, in grey under their own heading and total.
  - Send to alt only offers characters you can mail, and gold today and this week (session stats) are counted per ruleset and faction.
  - Characters you haven't logged in on since updating count as being on yours until you do.
- **Waylaid Crates:** hovering a crate adds a grid of the materials it takes: a column per material, how many are needed, a row for each of your characters who has any, and the total. Green shows who has enough to fill it alone, and whether your characters have enough between them.

## Alts Forever 0.11.0

- **Legacy points to spend:** Legacy points are earned by your account but each character spends them separately, so it's easy to forget one. Logging in on a character with points to spend now says so in chat ("You have 13 Legacy points to spend on this character"). Earning a new point tells you how many of your characters can spend it. Thanks to the player who asked for this!
  - The overview has two new columns beside Rested, **Well Rested** (e.g. 3/5) and **Legacy** (points spent of the total each character can spend, e.g. 3/16, in orange while some are left), and hovering a character shows both. Each character's are read the next time you log in on them.
  - `/af legacy` lists every character's points and Well Rested rank. Turn the chat reminders off with "Legacy reminders" in the options, or `/af legacy off`.
- **Where they're resting:** rested XP in the overview (and on the XP bar's list of alts) is orange for a character logged out outside an inn or city, where it builds at a quarter of the speed, so you can spot who to move. Full stays blue.
- **Fixed: Well Rested is per character.** 0.10.0 read it as if it were account-wide, so every character's rested estimate used the rank of whoever you logged out on last. Each character now uses their own.

## Alts Forever 0.10.0

- **Upgrades for your characters:** hovering an item you could pass on (binds when equipped, not yet bound) lists which of your characters it would be an upgrade for, the slot and by how much, e.g. "Hands · +18%", or "empty slot". Characters up to 5 levels short show in grey with the level they can wear it at. A recipe shows the same for the item it makes ("Makes an upgrade for"); if that item binds on pickup, only characters who know the recipe or can learn it are listed. Items that are yours alone (bind on pickup or soulbound) show your own row.
  - Each character is judged by their role: the talent tab they've put most points in (melee, ranged, caster, healer, tank or feral, depending on class), or their class's usual levelling role under 10 points. Right-click a character in the overview and pick Upgrade role to choose it yourself, or type `/af role Name healer` (`auto` follows talents again).
  - Armour types and the step up to mail or plate at 40, weapon types, dual wield, "Classes:" lines and profession requirements are all checked. Rings and trinkets are compared with the weaker of the two worn, a two-hander with main and off hand together.
  - Turn it off with "Show upgrades" in the options, or `/af upgrades`.
- **Rested XP with Legacy's Well Rested:** the rested estimate for your logged-out characters now counts Well Rested's ranks (4% faster and a 4% higher cap per rank), read from your account's Legacy tree.
- **Controller support (Forever's Gamepad UI):** Alts Forever's windows now work with the D-pad. Focus jumps into a window when it opens, the D-pad moves between its buttons and shows their tooltips, A presses, B closes, and LT/RT switch between open windows.
  - Open the overview or the bags window with a key binding (Key Bindings > AddOns > Alts Forever) or a macro of `/af` or `/af bags` on a gamepad action bar.
  - A on a character in the overview opens their menu, which now also has Gear (the right-click menu has it too).
  - The Reputation panel and the icon picker have page buttons, and the bags window scrolls to the slot you move onto.
  - With the mouse and keyboard nothing changes.

## Alts Forever 0.9.1

- **Fixed: with EllesmereUI's bank, the Alts Forever button covered its Show Bags button.** It now sits at the left end of the header's buttons, in the bags and the bank.
- **Fixed: the minimap button could be dragged out of a minimap button collector** (EllesmereUI's tray, MinimapButtonButton and the like). While one holds it, the collector decides where it sits; dragging only moves it round the minimap when it's on the minimap itself. Hiding it with "Show minimap button" also updates MinimapButtonButton's grid.

## Alts Forever 0.9.0

- **Bags and bank window:** see any character's bags or bank slot by slot, as you last saw them, with stack counts, empty and free slots, quality borders and their gold. Show everything in one grid, or tick "By bag" for a section per bag or bank tab ("Red Linen Bag (7 / 8)"). Pick the character from a dropdown and switch between bags and bank. It plays the game's bag sounds as it opens and closes. Drag the corner to resize it: the width sets how many slots per row, the height how tall it gets before it scrolls, and both are remembered. Each character's slots are recorded the next time you log in on them or visit their bank; until then it shows their items with totals. Suggested by a player: thank you!
  - Open it from your own bags and bank: an entry at the bottom of the bag's portrait menu, or a small Alts Forever button in the header of Blizzard's bank and of ElvUI's and EllesmereUI's bags and bank.
  - Or from the overview's new bag button, by right-clicking a character in the overview, from the minimap button's menu, or with `/af bags` and `/af bank` (add a name for another character, e.g. `/af bank Tarnia`).
- **Options menu:** Open overview is always in the minimap button's menu now (it brings the overview to the front if it's already open), with Bags and bank below it.
- **Fixed: Settings... in the options menu** could be blocked by the game ("AddOn tried to call the protected function"). It now opens the Options page straight away, and in combat says it can't instead.
- **Windows stay in front:** the overview, Reputation, gear and bags windows come to the front when you click or open them, instead of drawing through each other.

## Alts Forever 0.8.0

- **Choose your tooltip icons:** pick the icons item tooltips use for bags, bank, mail and worn items, or words instead, from Options > AddOns > Alts Forever (or `/af icons`). The picker has recommended icons, a search by item or spell name, and every spell and item icon in the game to browse, with a preview. Hover an icon to see what it is.
- **New bag icon:** tooltips now show a white linen bag for bags. The red one is still in the picker if you prefer it.
- **Find an item across your characters:** `/af find linen` lists every item whose name contains "linen" on any character (bags, bank, mail or worn), biggest total first, with who has how many. Links are clickable.
- **Settings page:** Alts Forever now has its own page under Options > AddOns, with the logo, an Open overview button and all its settings (skill-up details, send mail to alts, session stats, minimap button), each explained when you hover it. The options menu has a Settings... entry that opens it.
- **A friendlier start:** on a new install, a short welcome in chat explains how to use Alts Forever and what to visit on each character. Logging in on a new character says it's now tracked, and the overview says how to add your other characters while it only knows one.
- **Translations:** Alts Forever now speaks German, French, Spanish (Spain and Latin America), Brazilian Portuguese, and Simplified and Traditional Chinese, following your game's language. Corrections from native speakers are very welcome.
- **Works on every language's client:** the "(0 skill-up recipes)" rule for gathering professions no longer depends on English profession names.
- **Fixed: the options menu with EllesmereUI's minimap.** Right-clicking the minimap button inside EllesmereUI's button tray opened the menu, but clicking any entry just closed it. Every entry works now.
- **Two copies enabled:** if two copies of Alts Forever are enabled at once (for example an old and a new install), only the first one runs and it says so in chat, so tooltips don't show everything twice and your saved data can't be mixed up.

## Alts Forever 0.7.0

- **Session stats (optional, off by default):** turn on "Show session stats" in the options menu or type `/af stats`.
  - Your XP bar shows this session's time, XP gained, and about how long to level at that pace.
  - Your bag gold shows gold gained or lost this session, today and this week across all your characters, in green or red.
  - A `/reload` doesn't reset the session. With it off, nothing changes.
- **Tidier tooltips:** item counts, the XP and reputation bar lists, and the professions in the overview's character tooltip are lined up in proper columns, so icons, numbers and totals sit exactly under each other, with any font or UI addon. Every line uses the tooltip's own font, so they're all the same size with UI addons like EllesmereUI. The breakdown and the "skill-ups to" notes are a lighter grey, easier to read on the default tooltip.
- **Overview window:** the XP percentages line up, and gathering professions (Fishing, Skinning, Herbalism) no longer say "(0 skill-up recipes)" when their few recipes (Fish Bowl, Camp Chair) have gone grey.
- **Gold with ElvUI and EllesmereUI bags:** hovering the gold in ElvUI's bags shows your gold across characters. EllesmereUI's bags keep their own gold summary; turn off its gold tracking (in EllesmereUI's bag options) to see Alts Forever's there instead.

## Alts Forever 0.6.0

- **Your alts on the XP bar:** hover the experience bar to see your other characters that are still levelling, with their level, XP and rested XP (including what they've built up while logged out), lined up in columns.
- **Your alts on the reputation bar:** hover the reputation bar to see your other characters' standing with the faction you're watching, e.g. "Friendly 8%  500 / 6000".
- Both work with Blizzard's bars, ElvUI's and EllesmereUI's.
- **New commands** for what could only be clicked before: `/af rep` opens the Reputation panel, `/af minimap` shows or hides the minimap button, and `/af sendmail` turns the send-to-alt arrow at the mailbox on or off. `/af help` lists them all.

## Alts Forever 0.5.0

- **Minimap button:** Alts Forever now has a normal minimap button: click for the overview, right-click for options, drag to move it. Hide it with "Show minimap button" in the options menu. With EllesmereUI it appears in its minimap button tray.
- **Your class colours:** character names use your custom class colours from EllesmereUI, ElvUI or addons like !ClassColors, instead of Blizzard's defaults, and follow them if you change them.
- **EllesmereUI look:** with EllesmereUI installed, Alts Forever's windows (overview, gear and reputation) take on your EllesmereUI theme, accent colour and font, including its square icon buttons. Without it, nothing changes. You can turn it off for Alts Forever in EllesmereUI's options (Blizz UI Enhanced > Blizzard Window Skins > Third-Party Addons).
- **ElvUI look:** with ElvUI installed, Alts Forever's windows get ElvUI's flat backdrop, close button and font, and the gear panel's item slots, the title-bar icon buttons and the mail window's Alts arrow match ElvUI's style. If you run both EllesmereUI and ElvUI, EllesmereUI's look is used.
- **New icon:** the addon list icon is the logo without its outer ring, so it's easier to make out at that size.

## Alts Forever 0.4.0

- **Reputation across your characters.** A new Reputation panel shows every character's standing with each faction side by side, e.g. "Honored 27%", coloured by standing. Hover a faction for the exact numbers. Open it with the reputation button in the overview's title bar. Standings are recorded as you play, without changing how your reputation window is expanded or collapsed.
- **Send to alt.** At the mailbox, a small arrow next to the To box lists your characters (your faction). Picking one fills in their name; nothing is sent until you press Send. Characters who can still skill up with what you've attached are marked, e.g. "skill-ups with 1 item", and listed first. Turn it off with "Send mail to alts" in the options menu.
- **Click instead of typing:**
  - Alts Forever is in the minimap's addon menu, the small number at the top of the minimap: click to open the overview, right-click for options.
  - The overview has an options button: skill-up details on/off, send mail to alts on/off, and memory use.
  - Right-click a character in the overview to forget them (with a confirmation). The row's tooltip says so.
- All the slash commands still work.

## Alts Forever 0.3.0

- **Skill-ups across your alts.** Alts Forever now knows the level at which each recipe your characters know stops giving skill-ups (read from the game when a profession window opens):
  - **Can craft:** characters who'd still get a skill-up from making the item are marked "· skill-ups to 115".
  - **Materials:** hovering a material adds a "Skill-ups" section listing the recipes your characters can still skill up with it, e.g. "Heavy Linen Bandage   Tarnia · to 115". You come first, then your other characters, each with their 2 recipes that have the most skill-ups left, up to 6 lines.
  - **Overview:** a character's row tooltip counts each profession's recipes that still give skill-ups, or says "train to skill up" when they're at their rank's maximum (e.g. 75/75). Characters at their maximum aren't listed for skill-ups until they train.
  - Open each profession window once per character to fill this in. `/af skillups` turns it all off.
- **Fixed:** recipes could be saved under the wrong profession (the game's recipe list sometimes includes all of a character's professions). Recipes are now checked, and lists saved by earlier versions are repaired automatically when a profession window is opened; nothing is reset.
- **Faster:** the "Can craft" lines are looked up when you hover an item instead of kept in memory for every craftable item.
- `/af delete` now also forgets recipes no remaining character knows.
- **Removed** the old `/it` command (use `/af`).

## Alts Forever 0.2.2

- **Fixed:** since WoW Forever build 70009, characters were saved under their first name only (e.g. "Mira" instead of "Mira Dawnfield"), because the game now gives the surname separately. Alts Forever now reads the full name, renames first-name entries and merges any duplicates.

## Alts Forever 0.2.1

- **Saved data works normally now.** Blizzard fixed the WoW Forever bug that stopped addons' saved data from loading (build 1.60.1.70009), so the built-in workaround is gone. If you made the `SavedData` folder link for Alts Forever, you no longer need it.
- **Fixed:** since build 70009 a character could be saved twice, once under their first name only (e.g. "Mira" and "Mira Dawnfield"), because the game briefly reports only the first name after login. Alts Forever now waits for the full name, and merges any duplicates it already saved.
- **Fixed:** "Total time played" no longer shows up in chat when you log in. Typing `/played` still works as usual.
- **Removed:** the "No saved data was loaded" chat message, which only explained the Blizzard bug.

## Alts Forever 0.2.0 (first release, beta)

Keeps track of all your characters on WoW Forever.

- **Item counts in tooltips:** a total and a per-character breakdown (bags, bank, mail, equipped) for every item, including the keyring and reagent bag.
- **Gold:** hover the money in your bags to see every character's gold and the total.
- **Overview window (`/af`):** level and XP, rested XP (including what's built up while logged out), gold, main professions, mail expiry, zone, time played and when you last played each character. Click a character to see their gear.
- **Recipes:** recipe tooltips show which characters know the recipe, can learn it or need more skill.
- **Can craft:** item tooltips list which of your characters can make the item.
- **Mail expiry:** a warning at login when mail with items or gold is about to expire.
- **Mail to alts:** items and gold you mail to your own characters are counted straight away.

**WoW Forever beta:** the game currently saves addon data but doesn't load it back. Alts Forever tells you in chat when this happens; see the description for the workaround.
