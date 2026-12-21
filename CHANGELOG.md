# Changelog

## Unreleased
- **`/sg boss <type>`: set a raid boss's type yourself.** The game hides a boss's type from addons (tested: not even the end-of-fight boss list gives it away), but its tooltip shows it to you. Target the boss before the pull and type `/sg boss demon` (any type, or `other`): it's saved the moment you pull, and that pull already names the potion. During or after a fight it's for the boss you pulled last; add part of a name to set an older one (`/sg boss elemental gloom`). SG remembers it, and a Beast, Demon or Elemental gets its slaying potion at every pull. Your answer wins over SG's own list. Nothing pops up asking. `/sg bosses` now also lists the types you set.
- **Fewer chat commands:** `/sg` keeps only what you'd use: `/sg` (settings), `/sg popup`, `/sg test` (`raid`, `pull`), `/sg tag` / `/sg untag`, `/sg bosses` and `/sg help`. Removed: `/sg sets`, `ctx`, `debug`, `groups`, `items`, `best`, `ignore`, `unignore`, `slot`, `auto`, `move`, `about`, `popup reset` and `test note`. Each has a place in the settings window (Gear sets, Right now, Ignored items, which trinket and ring come off, Ask / Swap / Off, Move frames and Reset, Test note), and `/sg tag` still lists the enemy groups when you name one it doesn't know. An old command now just shows the short help.

## 1.2.3
- **Alerts only when a bonus turns on or off.** The alert now appears when a bonus switches on for an item in your bags (you walk into its biome, target its creature type in a raid, or pick one up there), or when one turns off on gear SG put on (to put your usual item back). Nothing else brings it: it no longer comes back after every fight, and bag changes don't summon it. Closing it lasts until that bonus comes on again (leave the biome and come back).
- **Fights:** a bonus that comes on mid-fight is shown once, after the fight. An alert you'd already seen doesn't come back.
- **Flight paths:** nothing while you fly, whatever you pass over. When you land, SG checks once where you are: landing in the biome you took off from shows nothing.
- **Biome label shows every biome:** all of them written out on SG's dark strip, so it reads on snow and desert sand as well as at night: "Forest & Grassland · Snowy · Mountainous". The one your gear counts for comes first.
- **The alert's button looks like a button:** Equip, Choose and Undo now sit in their own column with a thin edge, and fill with soft bronze when you point at them. Choose stays lit while its list is open.
- **Potions at the pull is off by default** for new installs: turn it on under Raids to get the potion bar and the potion named at the pull. If you already use SG, your setting stays as it is.
- Fixed: the raid button's list sat a few pixels away from the button. It's now attached to it, like the alert's list. The Top and Bottom captions under a ring or trinket's two worn items no longer run into each other there.
- **Reset (Display > Move frames) leaves EllesmereUI anchors alone:** a frame you anchored to something in EllesmereUI's Unlock Mode stays where it is (EllesmereUI would put it straight back), and SG tells you to remove the anchor there instead. Before, Reset moved it for a moment and then it snapped back.
- Fixed: `/sg popup` shows the alert again on request (with 1.2.3's alert rules it only showed one when a bonus had just come on).
- **Right now names every biome you're in**, not just the first; the list is now headed "Boosted here".
- **SG's chat messages are bronze:** "SG ·" then the whole message in a light bronze, so they stand out from the white and yellow of the rest of chat. Item links keep their own colours.
- **Bonus numbers in the item's own tooltip line:** instead of SG's block under the tooltip, the game's green line itself now shows the real number. "This effect is tripled in Forest and Grassland areas" becomes "by up to 8. 24 in Forest and Grassland areas. (Inactive)", and in a forest "by up to 24 in Forest and Grassland areas. 8 elsewhere. (Active)". The number that applies where you are is white, the part that doesn't is grey. Doubled chances, extra damage against creature types, "an additional 8" bonuses, a single stat that doubles (Draconic Infused Emblem: "70 spell damage against Dragonkin") and halved counts get their numbers worked out the same way. A wording with no number to work out ("occurs twice as often") keeps the game's sentence, with the part that isn't on in grey. It's the tooltip's own text, so it keeps your tooltip's font and size. If an item's tooltip has no line about its bonus, SG's block appears underneath as before.
- **Where it works, on the item's name line:** the right of the item's name shows each biome, creature type or time the bonus works in, in its colour ("Forest & Grassland", "Wasteland · Haunted", "Undead"). Three or more show as icons; hold Shift to see their names.
- Fixed: SG's lines were missing from the "Equipped" comparison tooltips (the ones that open beside an item to compare it with what you wear) after the first time they showed an item.

## 1.2.2
- **Potion at the pull: our own boss list.** Which raid bosses are Beasts, Demons or Elementals is now written by hand from the bosses themselves (their lore, or checked in game), instead of generated from the cmangos and Wowhead databases. It lists the 14 bosses a slaying potion works on: Magmadar, Garr, Baron Geddon, Ragnaros, Maexxna, Lord Kazzak, Prince Thunderaan, Balnazzar, Old Gloomlurker, Ancient of Decay, Chillhowl, Well of Sorrow, Khalith the Dreadspinner and Torment of the Sayaad. Nothing changes in game: no other boss had a potion to suggest. The raid button and banner don't use this list.
- **`/sg bosses`, the boss log:** SG notes every raid boss you pull whose type it doesn't know yet (bosses like Onyxia or the Naxxramas undead, known to need no potion, are skipped). `/sg bosses` lists them with their raid, encounter ID and how often you pulled them, so their types can be checked in the tooltip and added. Only the encounter's name and ID are kept, never the boss's type. `/sg bosses clear` empties it.

## 1.2.1
- **Creature types: Raids only or Open world too** (Alerts page): gear with a bonus against a creature type (Pip's Skinner against Beasts, for example) now counts against raid bosses only, through the SG raid button, so it's no longer suggested when you target an elite or rare in the open world. Choose **Open world too** to have the alert suggest it for open-world elites, rares and world bosses as before. Biome bonuses and enemy groups you tagged with `/sg tag` work as before.
- **Several bonus items at once, one alert:** when two or more items in your bags have a bonus where you are (two swamp trinkets, say), the alert now says so, "Marsh & Swamp: 2 items have a bonus here", with **Choose**. Click it and a list drops down under the alert with each item, its bonus and its slot; click a row to put that one on. Put on as many as you like: the list stays open, each one you pick says Equipped ("1 of 2 equipped"), and the alert stays up until you close it with the x (or right-click), however long you take. Before, only the best one was offered, and closing it meant you never saw the other.
- **Gear that's already on counts in the alert:** when a bag item has a bonus here and something you're wearing does too, the alert says so: "Forest & Grassland: 2 items have a bonus here · 1 in your bags, 1 already on", with Choose. The list has two parts, **In your bags** (to equip) and **Already on** (what you're wearing with its bonus on, in green, marked Equipped with its slot; nothing to click). Before, the alert only showed the bag item, as if it were your only gear for the place.
- **Choose which ring or trinket comes off:** in the alert's list, a ring or trinket shows the two you're wearing (Top and Bottom) instead of Equip. Click the one you want to take off; SG's own pick is outlined, and clicking the row uses it. A one-handed weapon does the same (Main and Off) when you already hold a weapon in your off hand. Anything with one slot (head, cloak, a two-hander...) just has Equip. Works the same for creature-type bonuses (Open world too) as for biomes.
- **Raid button list, item by item:** each creature type lists every item you carry for it, not just the best one, so two items for one slot are both there to pick from. Rings and trinkets show your two worn ones to choose which comes off. After a pick the list stays open, with what you put on shown as Equipped.
- **Take it off and SG lets it be:** if you take off a bonus item yourself while its bonus is on (or click Undo on a swap note), SG no longer alerts about it straight away, and Swap mode doesn't put it back on. It stays quiet about that item until you move on: another zone, another biome, or a target of a different creature type. Clearing your target doesn't count. It's still listed under Right now and in the raid button's list.
- **Flush alerts:** the icon now sits right against the alert, in one box with one outline, no gap. Same for swap notes, the raid boss banner and the potion at the pull. A group's list attaches straight under the alert. (The raid banner is a new picture: restart the game, not just /reload, to see it.)
- **Size is a slider (Display):** anywhere from 1% to 200% for the alerts, raid button, potion bar and label. Dragging shows the number, and the size changes when you let go; the mouse wheel steps 1%. The settings window, the move-frames editor and the bank panel stay between 75% and 130% so they're always usable.
- **Right now lists every boosted item in your bags:** before, it showed only SG's one pick per slot, so a second Forest trinket, or one that's weaker than the two you're wearing, wasn't there even though its tooltip said the bonus was active. Now they're all listed. One that what you wear already beats says "what you wear is boosted more", and its Equip still works. What you're wearing with its bonus on is listed too, marked Equipped with its slot ("Equipped · Bottom trinket").
- **Bonuses read like the item, everywhere:** "+14 Attack Power, tripled in Forest and Grassland areas" now shows as "+42 attack power (tripled)" in the tooltip and "Attack power tripled" in the alert. Before, SG showed only the extra amount (+28), which looked like doubled. The same goes for creature-type gear: Houndmaster's Bow (+12 attack power, doubled against Beasts) reads "+24 attack power (doubled)", where it used to say "+12". Every stat is named: the caster trinkets say "healing and spell damage", not just healing; equal resistances read "all resistances"; mana per 5 sec is named properly. Crit and block show as the item's percentage (+2% crit, not +28). This wording is used in the tooltip, alerts, Right now, the raid list, the Gear guide, gear sets, the character panel and /sg items. Every item was checked against the game's own text.
- **Every bonus item has a tooltip line now:** gear whose bonus isn't a fixed stat (a proc, an on-use, "this chance is doubled in Wasteland and Haunted areas") had none. Now it shows the game's own sentence for when the effect is stronger. A proc with known numbers says what grows: the Draconic Infused Emblem reads "Its proc's spell damage is doubled to +70 against dragonkin". The tooltip only says what the bonus gives, since the item's own text already says what it does without it. Set pieces with no item text say where their bonus works. Bonuses at night, during the day and in or on water get their lines too.
- **Creature bonuses in the tooltip:** gear with a creature-type bonus gets its own tooltip line ("Against Beasts: +24 attack power (doubled) against beasts"), marked active now while your target counts.
- **Bag badges for creature-type gear:** items with a creature-type bonus get a badge too, showing the creature type (Beast, Undead...), with a bronze edge while your target counts as that type.
- Fixed: in atrocityEssentials bags the badge could end up under the item icon. It's now drawn on its overlay, above the icon.
- **Biome label names the biome your gear is for:** where a place counts as two biomes (The Hinterlands is Forest & Grassland and Mountainous), the label, the alert and Right now name the one you carry a bonus item for. The other is still a small icon next to it.
- Fixed: an item SG reads from its tooltip (one that isn't in its item list) lost its bonus once you wore it, so SG offered your usual item straight back.
- **Raids page** in the settings: Raid bosses and Potions at the pull moved here from Alerts.
- **More room in the settings:** taller rows, and the lists (Right now, Gear guide, Gear sets, Ignored items) have space between their rows.
- The settings window is a little taller (760x640).

## 1.2.0
- **Gear sets:** a new settings page (`/sg sets`). Click **New set**, name it, then **Add items** and tick the gear you want in it. Only gear with a bonus is listed (biome, creature type, enemy group, night or day, season, underwater), from what you're wearing, your bags, or your bank (as it was on your last visit). Each item in a set shows where it is: Worn, In bags, In bank or Missing. **Equip set** puts on everything that's in your bags; your other slots are left alone. Sets are only ever put on when you click; they don't trigger alerts.
- **Bank panel:** when you open the bank, a "Gear sets" panel docks beside the bank window. For each set it shows every item and where it is (Worn, Bags, Bank, Missing), with **Take out N** per set and **Take out all** in the footer, which says how many bag slots you have free. **New set** in the footer opens the Gear sets window with a new set ready to name. Hovering a bank item lights up its slot in the bank window when SG can find it. Turn it off under Display.
- **Deposit:** the bank panel has a second tab listing the bonus gear in your bags, all ticked, with the set each item is in. Untick what you want to keep and click **Deposit N** to put the rest in the bank.
- **Bonus gear button on your bags:** click it to light up everything with a bonus (biome, creature type, time of day...) in your bags and the bank, and dim the rest; click again, or close your bags, to turn it off. With atrocityEssentials bags it's an icon in the bag header next to its own icons (same builder, tinted in its accent while on). With EllesmereUI Bags it's an icon in the bag window's header row, built like its other header icons and tinted in your accent colour while on. With Baganator it's an icon button in Baganator's bottom row, styled by your Baganator skin. With other bags it's a small tab on top of the bag window. Turn it off under Display.
- **Gear sets on the character panel:** a star tab after the panel's own tabs (stats, equipment manager, titles). Its page takes the place of the stats column: each set with where its items are and **Equip**; click a set to see its items (Worn, Bags, Bank). Hovering a set marks the slots it changes on your character: bronze for gear from your bags, green for gear you're already wearing, faint for gear still in the bank. **New set** starts from the bonus gear you're wearing (ticked), lists what's in your bags and bank, and saves with a name. **Edit sets** renames sets, removes items, adds gear (Worn / Bags / Bank picker inside the set) and deletes a set (asks once more). Clicking one of the panel's own tabs, or closing it, puts its page back. With atrocityEssentials skinning the panel, the tab and header use its look. Turn it off under Display.
- With EllesmereUI Bags or atrocityEssentials bags, bag badges and the highlight are drawn through their own hooks instead of on their item buttons. The bank panel docks to the atrocityEssentials bank window by name.
- SG remembers what bonus gear is in your bank, so sets and the picker can show it while you're away from the bank.
- **Raid bosses:** the game hides a raid boss's creature type from addons, but it still tells SG the target is a boss, and it still lets SG show the type in a picture. SG uses that so only a match shows: one picture per creature type you carry gear or a potion for, and the game draws only the one for this boss's type. SG itself never learns the type.
  - **Raid button:** a small square in raids, there while you carry gear or slaying potions with a creature-type bonus. It lights up green when you target a boss you carry something for. Click it for your best gear and your potions per creature type (item, "Beast · +30 attack power", the slot, or green "Equipped"); the match is marked green. Click the gear and it goes on. Right-click: hide the banner until that fight ends. Move it with Move frames (or EllesmereUI's Unlock Mode).
  - **Banner:** on a match, "Beast boss, you carry gear and a potion for it" (or just gear, or just a potion) appears in the alert's spot, in the alert's own font and size, with an x to close it. Out of combat only; raid trash and dungeon bosses never trigger it. A normal alert or note goes first.
  - What you pick stays on while you're in that raid: SG won't offer your usual gear back or swap a biome item over it until you leave. After a pick or closing the banner, it stays away until that boss fight ends (kill or wipe).
  - **Potion bar:** your slaying potions (Beast Slaying, Demon Slaying, Elemental Purging) beside the raid button, with counts and cooldowns. They're the game's own item buttons, so they work in combat. The bar only appears, disappears or moves out of combat.
  - **Potions at the pull:** when a raid fight starts the game names the encounter, so SG knows the boss's type. If you carry the potion for it, the alert spot says "Old Gloomlurker pulled, Elemental boss · Potion of Elemental Purging" and the potion glows on the bar until you drink it (up to 20 seconds). If potions are on cooldown it says how long. New "Potions at the pull" switch under Alerts turns the bar and this off.
  - Settings: "Raid bosses" (Ask / Off) and "Potions at the pull" under Alerts. `/sg test raid` previews the button, banner and list; `/sg test pull` previews the potion at the pull.
- **The alert's x is easier to find:** it's brighter, a little bigger, and shows while the mouse is anywhere on the alert, Equip included. It used to sit underneath Equip in the corner they share, so it rarely showed and a click there could equip instead.
- **Bigger, easier to read:** the alert is now 360x64 with a 64 px icon, its text 16 (item name), 14 and 13 instead of 13 and 11, with more room around it. The raid banner and the potion prompt match it, and the alert's x has a 20 px target. The raid button and potion bar are 36 px, the pick list rows 40 px. The settings window is larger (760x580) with 14 px headings and 13 px descriptions, and the bank panel, move editor, biome label and Gear sets tab grew to match. No SG text is smaller than 12.
- **Size** (Display): draws everything SG shows at 100, 115 or 130 %. Frames you moved stay where you put them. Changes wait for the end of combat.

## 1.1.0
- **Swap notes:** in Swap mode, after SG changes gear a short note appears where the alert sits: the item, "Swapped in for Haunted" and what came off, with **Undo**. Several items at once read "Swapped in 2 items". When a bonus ends and your usual item goes back on, the note says so. When a swap can't happen (the pull started, bags full, the game refused it) it says why. Notes leave on their own after 6 seconds; hovering pauses them. Undo works out of combat and SG won't swap the same thing straight back in.
- **Gear guide** in the settings window: every item with a biome or creature-type bonus, by biome or creature type, with its bonus and where it comes from (boss and zone, quest, vendor, reputation, crafting). Search by item, boss or zone. Items you have show "Equipped" or "In bags". Hover an item for all its sources.
- **Alerts page:** new "Put my usual gear back" switch and "Notes after swaps" (All / Problems / Off). Test alert and Test note buttons sit beside the page title. `/sg test note` shows a test note.
- **Smoother drop-in:** the alert and notes now move in whole screen pixels, so the text no longer drops one last pixel on its own after the alert has stopped.
- **Quiet chat:** debug mode (`/sg debug`) now lasts one session only, so its lines (context, recommendation, inventory, data build) don't keep printing at every login after you've used it once.
- **Data for build 1.60.1.71542:** regenerated from the new game build. Nothing SG uses changed (same biomes, areas and items).
- The alert now names the creature type or biome for bonuses that aren't a plain stat (for example the Draconic Infused Emblem's proc against Dragonkin), instead of just "Bonus".

## 1.0.0
- First release for the guild, installed and updated through WowUp. Same as 1.0.0-rc6 below.

## 1.0.0-rc6
- **Alert motion ("Drop"):** the alert fades in while settling down 12 px into place, and leaves by lifting 8 px and fading. When a swap is confirmed, "Equipped" fades in green, the icon edge flashes green, and the alert leaves 1.6 s later. Entering combat still removes it instantly.
- **Default alert spot:** centre 382 px right of and 7 px below the screen centre (EllesmereUI coordinates 382, -7). A spot you saved yourself is kept; Reset in Move frames goes to the new default.
- **Three-line alert:** item name, then the biome, then "bonus active" on its own line, so nothing is cut off when Equip turns into "Equipped". The alert and its icon are 48 px tall.

## 1.0.0-rc5
- **Moving frames like EllesmereUI:** with EllesmereUI loaded, the alert and biome label are part of its Unlock Mode (grid, snap guides, anchors, coordinates). Without it, SG's own move mode has a grid, snapping (Shift for free drag), the anchor point and coordinates on each frame, an anchor picker, X / Y boxes and arrow-key nudging.
- **Test alert:** `/sg` > Alerts > Show test, or `/sg test`. Real items, one biome after another, nothing equipped.
- **Shorter biome label:** only the most specific biome is written out (Orgrimmar: "Strongholds & Cities"), the others follow as glyphs, with the full list on hover.

## 1.0.0-rc4
New look, built to sit inside an EllesmereUI layout: flat dark panels, sharp corners, your UI's font.
- **Alert** replaces the popup: a slim bar at the top of the screen with the item icon, its name in quality colour, "<Biome> bonus active" and **Equip**. After a swap it shows a green "Equipped" for a moment. Right-click or the x: not now. Shift-click Equip: never suggest.
- **Settings window** (`/sg`) replaces the Blizzard options panel: Right now, Alerts, Display, Ignored items. The AddOns options entry now just opens it.
- **Biome label** under the minimap.
- **Bag badges:** biome icon in the bottom-left of items with a biome bonus. Baganator (corner widget), EllesmereUI Bags and the default bags.
- **Tooltip line** with the item's biome bonus and "active now".
- **Move frames:** unlock to drag the alert and label (`/sg move`). Positions are saved; Reset puts them back.
- "When a bonus turns on: Ask / Swap / Off" replaces the separate auto-swap and popup switches (same saved settings).

## 1.0.0-rc3
- Inside dungeons and raids only biome bonuses are suggested. The game hides your target there, and SG no longer guesses from the bosses left in the instance. Removed: built-in boss data, boss kill tracking, `/sg bosses`, `/sg reset`, `/sg dungeon`, the instance boss-type checkboxes and the boss recorder.
- Fixed: an item SG swapped out earlier (e.g. a dragonkin trinket) was offered back even when another item in your bags had its bonus active for that slot. Now the active item wins, and takes the place of the swapped-in item that's no longer doing anything.
- The swap-back reason now names the item: "Briarwood Reed's bonus isn't active here - putting your usual item back".

## 1.0.0-rc2
- Silent boss recorder: inside dungeons and raids, when you target a boss or elite, SG notes which details the game still reveals about it (model, health, level, position and more) and saves them to your SavedVariables file. Nothing is shown. `/sg record` shows the count; `/sg record off` stops it. This is groundwork for identifying the exact boss you target inside instances.

## 1.0.0-rc1
- Swaps are checked a moment later. If the game refused one, SG says so instead of printing "swapped in".
- A failing auto-swap isn't retried over and over.
- A two-hander that would push your off hand into full bags is refused with a message.
- Holding an item on your cursor blocks the swap with a message.

## 0.9.4
- Choose which trinket and which ring comes off ("Always my top/bottom trinket", or Automatic). Also `/sg slot`.
- Slots are called top/bottom everywhere, matching the character sheet.

## 0.9.2
- Every active bonus is suggested, whatever your class. Ignore list is the only filter.

## 0.9.0
- Options panel (`/sg`).

## 0.7.0 – 0.8.0
- Swap popup, swap-back, auto-swap, ignore list. Suggestions are "this bonus is active", not upgrade maths.

## 0.2.0 – 0.6.0
- Biome and target detection, built-in boss data for every dungeon and raid, boss kill tracking, inventory scan.
