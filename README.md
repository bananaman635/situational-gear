# Situational Gear (WoW: Forever)

Lots of Forever gear gets a bonus in certain biomes (swamps, forests, caves...) or against certain enemies (dragonkin, undead, elementals...). Situational Gear watches which biome you're in and, out in the world, the type of boss you've targeted. When an item in your bags has its bonus switched on, it shows one slim alert at the top of the screen so you can equip it before the pull. It can swap for you if you'd rather.

## How it behaves
- **Silent unless it matters.** One alert, only when a bonus in your bags is active. Never in combat.
- **Biomes everywhere, bosses in the open world and raids.** Biome bonuses work everywhere, dungeons and raids included. Boss-type bonuses work for elites, rares and world bosses you target in the open world. Inside raids the game hides a boss's creature type from addons, but SG can still tell it's a boss and can still let the game draw the type. When you target a boss you carry gear or a potion for, the SG raid button lights up green and a banner says so in the alert's spot; the button's list marks the matching gear. In dungeons bosses look the same as trash to addons, so SG doesn't guess there.
- **Swaps back.** When the bonus stops applying, it offers your usual item back (or, in Swap mode, puts it back).
- **No upgrade guessing.** It tells you a bonus is active; you decide. Anything you never want suggested can be ignored.

## What you'll see
- **The alert:** item icon, its name, which biome's bonus is on, and **Equip**. Right-click or the small x: not now. Shift-click **Equip**: never suggest that item.
- **Biome label** under the minimap: the biome you're in. Where a place counts as several (Orgrimmar), the most specific is written out and the rest show as small glyphs; hover for the full list.
- **Bag badges:** a small biome icon on items with a biome bonus, so you don't sell or delete them. Works in Baganator (also listed in its icon-corner settings), EllesmereUI Bags and the default bags.
- **Tooltip line:** the item's biome bonus and whether it's active now. Works with every bag addon.
- **Raid button** (raids only, when you carry gear or slaying potions with a creature-type bonus): a small square that lights up green on a boss you carry something for. Click it for your gear and potions per creature type, the match marked green; click the gear to put it on. Right-click: hide the banner until that fight ends. Beside it, the **potion bar**: your slaying potions (Beast Slaying, Demon Slaying, Elemental Purging) with counts, which work in combat. When a fight starts, the alert spot names the potion for that boss and it glows on the bar (Alerts > Potions at the pull).
- **Swap notes** (Swap mode): after SG changes gear, a short note in the alert's spot says what went on and what came off, with **Undo**. It also says when it put your usual item back, or when a swap couldn't happen (combat started, bags full). Leaves on its own after 6 seconds; hover to keep it.

- **Bank panel:** when you open the bank, a panel beside it shows where each of your gear sets' items are (worn, bags, bank, missing), and **Take out** moves a set's bank items into your bags.
- **Deposit:** at the bank, put the bonus gear from your bags away in one click (untick what you keep).
- **Bonus gear button:** on your bags (in EllesmereUI Bags' header, Baganator's button row, or a tab on other bags); lights up everything with a bonus and dims the rest.
- **Gear sets:** name a set and pick its bonus gear from what you're wearing, your bags or your bank. **Equip set** puts it on; the rest of your gear is left alone.
- **Gear sets tab on the character panel:** a star tab next to the equipment manager. Equip a set, see which slots it changes, and make or edit sets without leaving the panel.

**Moving them:** `/sg` > Display > Move frames > **Unlock** (or `/sg move`). With EllesmereUI, this opens EllesmereUI's own Unlock Mode, where the alert, label and raid button sit under "Situational Gear" with its grid, snapping, anchoring and coordinates. Without it, SG shows its own grid with snapping (hold Shift to drag freely), each frame's anchor and coordinates, an anchor picker and X / Y boxes. Arrow keys nudge 1 px (Shift: 10).

**Test alert:** `/sg` > Alerts > **Show test** (or `/sg test`) previews the alert with real items, a different biome each time. Nothing is equipped. `/sg test raid` previews the raid button, banner and list with your own gear; `/sg test pull` previews the potion at the pull.

## Settings
Type `/sg` (or Esc > Options > AddOns > Situational Gear > Open settings):
- **Right now:** your biome, what in your bags is boosted here, and against your target.
- **Alerts:** when a bonus turns on, Ask / Swap / Off. Raid bosses: Ask / Off. Potions at the pull. Put my usual gear back. Notes after swaps: All / Problems / Off. Which trinket and ring come off. Sound. Test alert and Test note buttons.
- **Display:** biome label, bag badges, tooltip line, Bonus gear tab, bank panel, Gear sets tab on the character panel, Size (100 / 115 / 130 %), move frames.
- **Gear sets:** your sets. New set, a name, Add items (Worn / Bags / Bank tabs, bonus gear only), where each item is, Equip set and Delete.
- **Gear guide:** every item with a biome or creature-type bonus, grouped by biome or creature type, with its bonus and where it comes from (boss and zone, quest, vendor, reputation, crafting). Search by item, boss or zone. Shows which ones you already have.
- **Ignored items:** items SG never suggests, with Allow again.

`/sg help` lists the chat commands. You never need them.

## Credits
Biome and area data from the WoW: Forever game files. Item data from [wowsims/forever](https://github.com/wowsims/forever) (MIT). Raid boss creature types from [cmangos classic-db](https://github.com/cmangos/classic-db) (GPL-3.0) and Wowhead's Forever database.
