-- Consumables with a creature-type bonus: itemID -> { t = game CreatureType ID, n = name, bonus = short text }.
-- From WoW: Forever 1.60.1 game data (ItemSparse) and wowsims/forever's tooltips (MIT): each is instant,
-- lasts 5 min and shares the 2 min potion cooldown. Kept by hand: only three exist.
local _, SG = ...

SG.Consumables = {
  [250955] = { t = 1, n = "Potion of Beast Slaying", bonus = "+180 attack power" },
  [9224]   = { t = 3, n = "Potion of Demon Slaying", bonus = "+180 attack power" },
  [250954] = { t = 4, n = "Potion of Elemental Purging", bonus = "+105 spell damage" },
}
-- the order they sit on the potion bar
SG.CONSUMABLE_ORDER = { 250955, 9224, 250954 }
