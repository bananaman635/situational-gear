# Changelog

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
