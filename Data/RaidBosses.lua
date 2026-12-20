-- Raid bosses: encounter ID (what ENCOUNTER_START reports) -> the boss's creature type.
-- Kept by hand. Encounter IDs come from the WoW: Forever DungeonEncounter table; each type is written from
-- the boss itself (its lore, or checked in game by killing it), not copied from any database.
-- Only bosses a slaying potion works on are listed (Beast 1, Demon 3, Elemental 4: see Consumables.lua).
-- Any other boss gets no potion prompt. To add one: confirm its type in game, then add a line with a note.
-- Used at the pull only, to name the slaying potion for that boss.
local _, SG = ...
SG.RaidBosses = {
  -- Molten Core
  [664]  = 1,   -- Magmadar: a core hound (Beast)
  [666]  = 4,   -- Garr: a fire elemental lord (Elemental)
  [668]  = 4,   -- Baron Geddon: a fire elemental lord (Elemental)
  [672]  = 4,   -- Ragnaros: the Firelord (Elemental)
  -- Naxxramas
  [1116] = 1,   -- Maexxna: a giant spider (Beast)
  -- The Tainted Scar
  [3026] = 3,   -- Lord Kazzak: a Burning Legion doomlord (Demon)
  -- The Crystal Vale
  [3079] = 4,   -- Prince Thunderaan: the Windseeker (Elemental)
  -- Scarlet Enclave
  [3185] = 3,   -- Balnazzar: a nathrezim dreadlord (Demon)
  -- Hyjal Summit
  [3338] = 4,   -- Old Gloomlurker (Elemental): checked in game
  [3344] = 4,   -- Ancient of Decay (Elemental): checked in game
  -- The Barrow Deeps
  [3491] = 1,   -- Chillhowl (Beast): checked in game
  [3483] = 4,   -- Well of Sorrow (Elemental): checked in game
  [3489] = 1,   -- Khalith the Dreadspinner (Beast): checked in game
  [3485] = 3,   -- Torment of the Sayaad: a sayaad, a succubus (Demon)
}

-- Bosses known to need no slaying potion (dragons, trolls, the undead of Naxxramas...): the /sg bosses log skips
-- them. Written from the bosses themselves too. Every other raid boss you pull is logged until its type is known.
SG.RaidBossesNoPotion = {
  [1084] = true,                                                      -- Onyxia (a dragon)
  [610] = true, [611] = true, [612] = true, [613] = true,             -- Blackwing Lair: Razorgore, Vaelastrasz,
  [614] = true, [615] = true, [616] = true, [617] = true,             -- Broodlord, Firemaw, Ebonroc, Flamegor, Chromaggus, Nefarian (dragons)
  [784] = true, [785] = true, [786] = true, [787] = true,             -- Zul'Gurub: Venoxis, Jeklik, Mar'li, Mandokir,
  [789] = true, [791] = true, [792] = true,                           -- Thekal, Arlokk, Jin'do (trolls)
  [1107] = true, [1108] = true, [1109] = true, [1111] = true,         -- Naxxramas: Anub'Rekhan, Gluth, Gothik, Grobbulus,
  [1112] = true, [1113] = true, [1114] = true, [1115] = true,         -- Heigan, Razuvious, Kel'Thuzad, Loatheb,
  [1117] = true, [1118] = true, [1119] = true, [1120] = true,         -- Noth, Patchwerk, Sapphiron, Thaddius,
  [1121] = true,                                                      -- the Four Horsemen (undead)
  [1110] = true,                                                      -- Grand Widow Faerlina (a human)
  [3027] = true,                                                      -- Azuregos (a dragon)
  [3111] = true, [3112] = true, [3113] = true, [3114] = true,         -- Nightmare Grove: Emeriss, Lethon, Taerar, Ysondre (dragons)
  [3186] = true,                                                      -- Solistrasza (a dragon)
}
