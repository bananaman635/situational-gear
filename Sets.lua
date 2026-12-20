-- Sets: gear sets you make yourself. A set is a name and a list of items, picked from the gear with a bonus
-- (biome, creature type, time of day...) that you're wearing, carrying or keeping in the bank. Nothing switches
-- on by itself: you put a set on with Equip set, and the bank panel (Bank.lua) helps you take its items out.
-- SG.char.sets = { { name = "Strongholds", items = { { id = 275005, link = "|cff..." }, ... } } }
-- SG.char.bank = { time = 1766000000, items = { { id, link, bag, slot, data (only for items not in Data/Items.lua) } } }
local _, SG = ...
local Safe = SG.Safe

local EQUIP_SLOTS = { 1, 2, 3, 5, 6, 7, 8, 9, 10, 11, 12, 13, 14, 15, 16, 17, 18 }
SG.MAX_SETS = 8

function SG.Sets() SG.char.sets = SG.char.sets or {}; return SG.char.sets end

------------------------------------------------------------------ what a bonus item is boosted by, in a few words
local STAT = { ATTACK_POWER = "AP", RANGED_ATTACK_POWER = "Ranged AP", SPELL_DAMAGE = "Spell Damage", HEALING_POWER = "Healing",
  STRENGTH = "Strength", AGILITY = "Agility", STAMINA = "Stamina", INTELLECT = "Intellect", SPIRIT = "Spirit", ARMOR = "Armor",
  DEFENSE_RATING = "Defense", MP5 = "Mana per 5", CRIT_RATING = "Crit", HIT_RATING = "Hit" }
local COND = { NIGHT = "Night", DAY = "Day", WATER = "Underwater", SPRING = "Spring", SUMMER = "Summer", AUTUMN = "Autumn", WINTER = "Winter" }

-- the bonus as the item words it ("Attack power tripled", "+18 more healing"), from SG.BonusText (Scoring.lua);
-- falls back to the biggest stat when that isn't loaded
local function topStat(s, d)
  if SG.BonusText then
    local t = SG.BonusText(s or {}, d and d.b, d and d.guessed)
    if t then return "· " .. t:sub(1, 1):upper() .. t:sub(2) end
  end
  local best, bv
  local keys = {}
  for k in pairs(s or {}) do keys[#keys + 1] = k end
  table.sort(keys)
  for _, k in ipairs(keys) do if s[k] > 0 and (not bv or s[k] > bv) then best, bv = k, s[k] end end
  if not best then return nil end
  return string.format("+%s %s", tostring(bv), STAT[best] or (best:sub(1, 1) .. best:sub(2):lower():gsub("_", " ")))
end

local function cap(k) return (k:lower():gsub("_", " "):gsub("^%l", string.upper)) end

-- glyph key (or nil), whether the glyph takes the biome colour, and text: "Haunted · +18 more healing",
-- "Forest & Grassland · Attack power tripled"
function SG.BonusLabel(d)
  if not d then return nil, false, "" end
  local S = SG.Style
  for _, k in ipairs(S.BIOME_ORDER) do
    for _, a in ipairs(d.area or {}) do
      if a.c == k then local t = topStat(a.s, d); return k, true, S.BiomeLabel(k) .. (t and (" " .. t) or "") end
    end
  end
  for _, k in ipairs(S.BIOME_ORDER) do
    for _, c in ipairs(d.conds or {}) do if c == k then return k, true, S.BiomeLabel(k) end end
  end
  for _, a in ipairs(d.area or {}) do
    if COND[a.c] then local t = topStat(a.s, d); return (a.c == "NIGHT" or a.c == "DAY") and a.c or nil, false, COND[a.c] .. (t and (" " .. t) or "") end
  end
  for _, c in ipairs(d.conds or {}) do
    if COND[c] then return (c == "NIGHT" or c == "DAY") and c or nil, false, COND[c] end
  end
  for _, m in ipairs(d.mob or {}) do
    local key = SG.CreatureTypes[m.c and m.c[1]]
    if key then local t = topStat(m.s, d); return key, false, cap(key) .. (t and (" " .. t) or "") end
  end
  for _, id in ipairs(d.mobs or {}) do
    local key = SG.CreatureTypes[id]
    if key then return key, false, cap(key) end
  end
  for _, f in ipairs(d.fams or {}) do return "HUMANOID", false, cap(f) end
  return nil, false, "Bonus"
end

------------------------------------------------------------------ the bank
local function bankBags()
  local out = { (Enum and Enum.BagIndex and Enum.BagIndex.Bank) or BANK_CONTAINER or -1 }
  local first = (NUM_BAG_SLOTS or 4) + 1
  for b = first, first + (NUM_BANKBAGSLOTS or 7) - 1 do out[#out + 1] = b end
  return out
end
SG.BankBags = bankBags
SG.bankOpen = false

-- the game only shows the bank while you're at it: remember its bonus gear each visit, for the set picker
function SG:SnapshotBank()
  if not SG.bankOpen then return end
  local items = {}
  for _, bag in ipairs(bankBags()) do
    for slot = 1, (Safe(C_Container.GetContainerNumSlots(bag)) or 0) do
      local info = C_Container.GetContainerItemInfo(bag, slot)
      local id = info and Safe(info.itemID)
      if type(id) == "number" then
        local link = Safe(info.hyperlink) or ("item:" .. id)
        local r = SG.ExamineItem(id, link, { bag = bag, slot = slot, bank = true }, function() return C_TooltipInfo.GetBagItem(bag, slot) end)
        if type(r) == "table" then
          items[#items + 1] = { id = id, link = link, bag = bag, slot = slot, name = r.name, icon = r.icon,
                                data = not SG.Items[id] and r.data or nil }
        end
      end
    end
  end
  SG.char.bank = { time = time and time() or 0, items = items }
  SG:Fire("BANK_CHANGED")
end

------------------------------------------------------------------ gear you can put in a set
-- bonus gear by where it is: "worn", "bags" or "bank" (the bank as of your last visit)
-- each: { id, link, name, icon, data, slot (Items.lua slot group), where = { equipped | bag, slot } }
function SG:BonusGear(where)
  local out = {}
  if where == "bank" then
    for _, it in ipairs(SG.char.bank and SG.char.bank.items or {}) do
      local d = SG.Items[it.id] or it.data
      if d then out[#out + 1] = { id = it.id, link = it.link, name = it.name or d.n, icon = it.icon, data = d, slot = d.slot,
                                  where = { bag = it.bag, slot = it.slot, bank = true } } end
    end
  else
    for _, it in ipairs(SG.inv.list or {}) do
      if (where == "worn") == (it.where.equipped ~= nil) then out[#out + 1] = it end
    end
  end
  table.sort(out, function(a, b) return (a.name or "") < (b.name or "") end)
  return out
end

------------------------------------------------------------------ sets
function SG:NewSet()
  local list = SG.Sets()
  if #list >= SG.MAX_SETS then return nil end
  local set = { name = "", items = {} }
  list[#list + 1] = set
  return set
end

function SG:DeleteSet(set)
  for i, s in ipairs(SG.Sets()) do if s == set then table.remove(SG.Sets(), i); return true end end
end

function SG.SetHas(set, id)
  for _, it in ipairs(set.items or {}) do if it.id == id then return true end end
  return false
end

-- adds items ({ id, link } each) that aren't in the set yet. Returns how many it added.
function SG:AddToSet(set, list)
  local n = 0
  set.items = set.items or {}
  for _, it in ipairs(list) do
    if it.id and not SG.SetHas(set, it.id) then set.items[#set.items + 1] = { id = it.id, link = it.link }; n = n + 1 end
  end
  SG:Fire("SETS_CHANGED")
  return n
end

function SG:RemoveFromSet(set, index)
  table.remove(set.items or {}, index)
  SG:Fire("SETS_CHANGED")
end

------------------------------------------------------------------ where is it?
local function wornSlot(id)
  for _, slot in ipairs(EQUIP_SLOTS) do if Safe(GetInventoryItemID("player", slot)) == id then return slot end end
end

local function findIn(bags, id, used)
  for _, bag in ipairs(bags) do
    for slot = 1, (Safe(C_Container.GetContainerNumSlots(bag)) or 0) do
      local info = C_Container.GetContainerItemInfo(bag, slot)
      local key = bag .. ":" .. slot
      if info and Safe(info.itemID) == id and not (used and used[key]) then
        if used then used[key] = true end
        return bag, slot, Safe(info.hyperlink)
      end
    end
  end
end
local BAGS = { 0, 1, 2, 3, 4 }

-- "worn", "bags", "bank" or "missing", and for bags / bank the bag and slot
function SG:ItemLocation(id)
  if wornSlot(id) then return "worn" end
  local bag, slot = findIn(BAGS, id)
  if bag then return "bags", bag, slot end
  if SG.bankOpen then
    bag, slot = findIn(bankBags(), id)
    if bag then return "bank", bag, slot end
    return "missing"
  end
  for _, it in ipairs(SG.char.bank and SG.char.bank.items or {}) do
    if it.id == id then return "bank", it.bag, it.slot end
  end
  return "missing"
end

-- counts by place: { worn = n, bags = n, bank = n, missing = n }
function SG:SetStatus(set)
  local c = { worn = 0, bags = 0, bank = 0, missing = 0 }
  for _, it in ipairs(set.items or {}) do
    local w = SG:ItemLocation(it.id)
    c[w] = c[w] + 1
  end
  return c
end

------------------------------------------------------------------ putting a set on
local SINGLE = { INVTYPE_HEAD = 1, INVTYPE_NECK = 2, INVTYPE_SHOULDER = 3, INVTYPE_CHEST = 5, INVTYPE_ROBE = 5, INVTYPE_WAIST = 6,
  INVTYPE_LEGS = 7, INVTYPE_FEET = 8, INVTYPE_WRIST = 9, INVTYPE_HAND = 10, INVTYPE_CLOAK = 15, INVTYPE_2HWEAPON = 16,
  INVTYPE_WEAPONMAINHAND = 16, INVTYPE_WEAPONOFFHAND = 17, INVTYPE_SHIELD = 17, INVTYPE_HOLDABLE = 17,
  INVTYPE_RANGED = 18, INVTYPE_RANGEDRIGHT = 18, INVTYPE_THROWN = 18, INVTYPE_RELIC = 18 }
local PAIR = { INVTYPE_FINGER = { 11, 12 }, INVTYPE_TRINKET = { 13, 14 }, INVTYPE_WEAPON = { 16, 17 } }

SG.WornSlot = wornSlot

-- the character slots a set touches, for marking them on the character panel:
-- { { slot = 7, where = "worn" | "bags" | "bank" | "missing", id = 12345 }, ... }
function SG:SetSlots(set)
  local out, taken = {}, {}
  for _, it in ipairs(set.items or {}) do
    local s = wornSlot(it.id)
    if s and not taken[s] then taken[s] = true; out[#out + 1] = { slot = s, where = "worn", id = it.id } end
  end
  for _, it in ipairs(set.items or {}) do
    if not wornSlot(it.id) then
      local _, _, _, loc = C_Item.GetItemInfoInstant(it.id)
      local slot = SINGLE[loc or ""]
      local pair = PAIR[loc or ""]
      if pair then slot = (not taken[pair[1]] and pair[1]) or (not taken[pair[2]] and pair[2]) or nil end
      if slot and not taken[slot] then
        taken[slot] = true
        out[#out + 1] = { slot = slot, where = (SG:ItemLocation(it.id)), id = it.id }
      end
    end
  end
  return out
end

-- the swaps that put on every piece of the set that's in your bags (same shape as recommendations)
function SG:SetEquipRecs(set)
  local taken, recs, used = {}, {}, {}
  -- slots already holding a piece of this set stay as they are
  for _, it in ipairs(set.items or {}) do local s = wornSlot(it.id); if s then taken[s] = true end end
  for _, it in ipairs(set.items or {}) do
    if not wornSlot(it.id) then
      local bag, bslot, link = findIn(BAGS, it.id, used)
      local _, _, _, loc = C_Item.GetItemInfoInstant(it.id)
      local slot = SINGLE[loc or ""]
      local pair = PAIR[loc or ""]
      if pair then slot = (not taken[pair[1]] and pair[1]) or (not taken[pair[2]] and pair[2]) or nil end
      if bag and slot and not taken[slot] then
        taken[slot] = true
        local cur = Safe(GetInventoryItemID("player", slot))
        recs[#recs + 1] = { slot = slot, set = set, gain = 0, why = { "gear set " .. (set.name or "") },
          item = { id = it.id, link = link or it.link, data = SG.ItemData(it.id), where = { bag = bag, slot = bslot }, equipLoc = loc },
          replaces = cur, replacesLink = cur and Safe(GetInventoryItemLink("player", slot)) or nil }
      end
    end
  end
  return recs
end

-- Equip set. done(okCount, triedCount). Returns how many swaps it tried (0 in combat or with nothing to do).
function SG:EquipSet(set, done)
  local recs = SG:SetEquipRecs(set)
  if #recs == 0 then if done then done(0, 0) end return 0 end
  local tried = SG:ApplyRecommendation(recs, function(ok) if done then done(#ok, #recs) end end, true)
  if tried == 0 and done then done(0, 0) end
  return tried
end

------------------------------------------------------------------ events
SG:On("BANKFRAME_OPENED", function() SG.bankOpen = true; SG:SnapshotBank() end)
SG:On("BANKFRAME_CLOSED", function() SG.bankOpen = false end)
local function bankChanged() if SG.bankOpen then SG:SnapshotBank() end end
SG:On("PLAYERBANKSLOTS_CHANGED", bankChanged)
SG:On("BAG_UPDATE_DELAYED", bankChanged)
