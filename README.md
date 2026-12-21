# Situational Gear (WoW: Forever)

Lots of Forever gear gets a bonus in certain biomes (swamps, forests, caves...) or against certain enemies (dragonkin, undead, elementals...). Situational Gear watches which biome you're in and, out in the world, the type of boss you've targeted. When an item in your bags has its bonus switched on, it shows one slim alert at the top of the screen so you can equip it before the pull. It can swap for you if you'd rather.

## How it behaves
- **Silent unless it matters.** One alert, only when a bonus turns on for an item in your bags (or turns off on one SG put on, to put your usual item back). Closed, it stays closed until that bonus comes on again. Never in combat or on a flight path: a bonus that came on mid-fight shows once afterwards.
- **Biomes everywhere, creature types in raids.** Biome bonuses work everywhere, dungeons and raids included. Creature-type bonuses (against Beasts, Demons and so on) count against raid bosses; Alerts > Creature types > Open world too adds elites, rares and world bosses you target in the open world. Inside raids the game hides a boss's creature type from addons, but SG can still tell it's a boss and can still let the game draw the type. When you target a boss you carry gear or a potion for, the SG raid button lights up green and a banner says so in the alert's spot; the button's list marks the matching gear. In dungeons bosses look the same as trash to addons, so SG doesn't guess there.
- **Swaps back.** When the bonus stops applying, it offers your usual item back (or, in Swap mode, puts it back).
- **Takes no for an answer.** Take a bonus item off yourself and SG won't bring it up again until you move on (another zone, biome, or creature type).
- **No upgrade guessing.** It tells you a bonus is active; you decide. Anything you never want suggested can be ignored.

## What you'll see
- **The alert:** item icon, its name, which biome's bonus is on, and **Equip**. Right-click or the small x: not now. Shift-click **Equip**: never suggest that item. When more than one item in your bags has a bonus (two swamp trinkets, say), it's one alert, "Marsh & Swamp: 2 items have a bonus here", with **Choose**: a list drops down under it with each item, its bonus and its slot; click the ones you want to put on. For a ring or trinket the row shows the two you're wearing: click the one to take off (one-handers too, Main or Off, when you dual wield). It stays up until you close it with the x.
- **Biome label** under the minimap: every biome you're in, written out on a small dark strip so it reads on snow and sand too ("Forest & Grassland · Snowy · Mountainous"). The one your gear counts for comes first.
- **Bag badges:** a small icon on items with a bonus, so you don't sell or delete them: the biome, or for gear with a creature-type bonus the creature type (Beast, Undead...). Works in Baganator (also listed in its icon-corner settings), atrocityEssentials bags, EllesmereUI Bags and the default bags.
- **Bonus numbers in tooltips:** the item's own green line shows the real number instead of "tripled" or "2 times as much" (in a forest the Jewel of the Guard Captain reads "by up to 24 in Forest and Grassland areas"), the part that doesn't apply in grey, and (Active) or (Inactive) at the end. The right of the item's name shows where the bonus works ("Forest & Grassland"); three or more show as icons, with names while you hold Shift. Works with every bag addon.
- **Raid button** (raids only, when you carry gear or slaying potions with a creature-type bonus): a small square that lights up green on a boss you carry something for. Click it for your gear and potions per creature type, the match marked green; click an item to put it on (for a ring or trinket, click the worn one to take off). The list stays open after a pick. Right-click: hide the banner until that fight ends. Beside it, the **potion bar**: your slaying potions (Beast Slaying, Demon Slaying, Elemental Purging) with counts, which work in combat. When a fight starts, the alert spot names the potion for that boss and it glows on the bar (Raids > Potions at the pull, off by default).
- **Swap notes** (Swap mode): after SG changes gear, a short note in the alert's spot says what went on and what came off, with **Undo**. It also says when it put your usual item back, or when a swap couldn't happen (combat started, bags full). Leaves on its own after 6 seconds; hover to keep it.

- **Bank panel:** when you open the bank, a panel beside it shows where each of your gear sets' items are (worn, bags, bank, missing), and **Take out** moves a set's bank items into your bags.
- **Deposit:** at the bank, put the bonus gear from your bags away in one click (untick what you keep).
- **Bonus gear button:** on your bags (in EllesmereUI Bags' header, Baganator's button row, or a tab on other bags); lights up everything with a bonus and dims the rest.
- **Gear sets:** name a set and pick its bonus gear from what you're wearing, your bags or your bank. **Equip set** puts it on; the rest of your gear is left alone.
- **Gear sets tab on the character panel:** a star tab next to the equipment manager. Equip a set, see which slots it changes, and make or edit sets without leaving the panel.

**Moving them:** `/sg` > Display > Move frames > **Unlock**. With EllesmereUI, this opens EllesmereUI's own Unlock Mode, where the alert, label and raid button sit under "Situational Gear" with its grid, snapping, anchoring and coordinates. Without it, SG shows its own grid with snapping (hold Shift to drag freely), each frame's anchor and coordinates, an anchor picker and X / Y boxes. Arrow keys nudge 1 px (Shift: 10).

**Test alert:** `/sg` > Alerts > **Show test** (or `/sg test`) previews the alert with real items, a different biome each time. Nothing is equipped. `/sg test raid` previews the raid button, banner and list with your own gear; `/sg test pull` previews the potion at the pull.

## Settings
Type `/sg` (or Esc > Options > AddOns > Situational Gear > Open settings):
- **Right now:** your biome, what in your bags is boosted here, and against your target.
- **Alerts:** when a bonus turns on, Ask / Swap / Off. Creature types: Raids only / Open world too. Put my usual gear back. Notes after swaps: All / Problems / Off. Which trinket and ring come off. Sound. Test alert and Test note buttons.
- **Raids:** Raid bosses: Ask / Off. Potions at the pull (off by default: turns on the potion bar and the potion named at the pull).
- **Display:** biome label, bag badges, bonus numbers in tooltips, Bonus gear tab, bank panel, Gear sets tab on the character panel, Size (a slider, 1% to 200%; the settings window stays 75% to 130%), move frames.
- **Gear sets:** your sets. New set, a name, Add items (Worn / Bags / Bank tabs, bonus gear only), where each item is, Equip set and Delete.
- **Gear guide:** every item with a biome or creature-type bonus, grouped by biome or creature type, with its bonus and where it comes from (boss and zone, quest, vendor, reputation, crafting). Search by item, boss or zone. Shows which ones you already have.
- **Ignored items:** items SG never suggests, with Allow again.

**Boss types:** the game won't tell addons a raid boss's type, but its tooltip shows it to you. Target the boss before the pull and type `/sg boss <type>` (e.g. `/sg boss demon`, or `other`): SG saves it when you pull, and that same pull already gets the potion. During or after a fight it's for the boss you pulled last. SG remembers it: a Beast, Demon or Elemental gets its slaying potion at every pull. Add part of a name to set an older one (`/sg boss demon kazzak`). Nothing asks on its own. `/sg bosses` lists the bosses still unknown and the types you set; `/sg bosses clear` empties the list.

**Chat commands** (you never need them; everything is in `/sg`): `/sg popup` shows the alert again, `/sg test` (`raid`, `pull`) previews, `/sg tag <group>` / `/sg untag` remember your target's enemy group, `/sg boss <type>` sets a raid boss's type, `/sg bosses` is the boss log, `/sg help` lists them.

## Credits
Biome and area data from the WoW: Forever game files. Item data from [wowsims/forever](https://github.com/wowsims/forever) (MIT). Raid boss creature types (for the potion at the pull) are kept by hand from the bosses themselves, checked in game.

## Licence
Copyright (c) 2026 bananaman. All rights reserved: you may install and use Situational Gear, but not copy, modify or redistribute it without permission. See [LICENSE](LICENSE). The wowsims item data stays under its MIT licence.
