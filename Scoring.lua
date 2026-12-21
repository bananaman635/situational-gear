-- Scoring: which item in your bags has its bonus switched on RIGHT NOW?
-- An item qualifies when you're in the biome it's boosted in, your target is in an enemy group you tagged
-- (/sg tag), or (with Alerts > Creature types on "Open world too") your open-world target's creature type.
-- Raid bosses' creature types are handled by Raid.lua and the raid button.
-- There is no role or class filter: every active bonus is suggested. /sg ignore (or shift-click) blocks an item.
-- It does NOT judge upgrades: it only says a bonus is active. When the bonus stops, it offers your old item back.
-- Silent: fires RECOMMENDATION_CHANGED for the popup; /sg best prints the current answer.
local _, SG = ...
local Safe = SG.Safe


------------------------------------------------------------------ reading an item's base stats from its tooltip
local SIMPLE = { strength = "STRENGTH", agility = "AGILITY", stamina = "STAMINA", intellect = "INTELLECT", spirit = "SPIRIT" }
local SCHOOL = { arcane = "ARCANE_DAMAGE", fire = "FIRE_DAMAGE", frost = "FROST_DAMAGE", nature = "NATURE_DAMAGE", shadow = "SHADOW_DAMAGE", holy = "HOLY_DAMAGE" }
local SITUATIONAL = { "against ", "damage done to ", " vs%.? ", "versus ", "when fighting ", "slaying ", " areas", "underwater", "while swimming", "at night", "during the day" }

local function clean(s)
  return (s:gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", ""):gsub("|4([^:;]*):([^;]*);", "%2"))
end

-- lines: array of tooltip strings (left text). Returns stats table, weapon dps, weapon speed.
function SG.ReadItemStats(lines)
  local st, dps = {}, nil
  local function add(k, v) st[k] = (st[k] or 0) + v end
  for _, raw in ipairs(lines or {}) do
    if type(raw) == "string" then
      local l = clean(raw):lower()
      local situational = false
      for _, w in ipairs(SITUATIONAL) do if l:find(w) then situational = true end end
      local timed = l:find(" for %d+ sec") or l:find(" for %d+ min")   -- temporary buffs aren't base stats
      if not situational and not timed and not l:find("^use:") and not l:find("^chance on hit:") then
        local n, word = l:match("^%+(%d+) (%a+)$")
        if n and SIMPLE[word] then add(SIMPLE[word], tonumber(n)) end
        n = l:match("^(%d+) armor$"); if n then add("ARMOR", tonumber(n)) end
        n = l:match("^equip: %+(%d+) ranged attack power"); if n then add("RANGED_ATTACK_POWER", tonumber(n))
        else
          n = l:find("cat, bear") and l:match("%+(%d+) attack power")
          if n then add("FERAL_ATTACK_POWER", tonumber(n))
          else n = l:match("^equip: %+(%d+) attack power"); if n then add("ATTACK_POWER", tonumber(n)); add("RANGED_ATTACK_POWER", tonumber(n)) end end
        end
        n = l:match("damage and healing done by magical spells and effects by up to (%d+)")
        if n then add("SPELL_DAMAGE", tonumber(n)); add("HEALING_POWER", tonumber(n)) end
        n = l:match("healing done by spells and effects by up to (%d+)"); if n then add("HEALING_POWER", tonumber(n)) end
        local school; school, n = l:match("damage done by (%a+) spells and effects by up to (%d+)")
        if school and SCHOOL[school] then add(SCHOOL[school], tonumber(n)) end
        local P = "(%d+%.?%d*)%%"
        n = l:match("chance to hit with spells and attacks by " .. P)
        if n then add("SPELL_HIT", tonumber(n)); add("HIT_RATING", tonumber(n))
        else
          n = l:match("chance to hit with spells by " .. P); if n then add("SPELL_HIT", tonumber(n))
          else n = l:match("chance to hit by " .. P); if n then add("HIT_RATING", tonumber(n)) end end
        end
        n = l:match("critical strike with spells and attacks by " .. P)
        if n then add("SPELL_CRIT", tonumber(n)); add("CRIT_RATING", tonumber(n))
        else
          n = l:match("critical strike with spells by " .. P); if n then add("SPELL_CRIT", tonumber(n))
          else n = l:match("critical strike by " .. P); if n then add("CRIT_RATING", tonumber(n)) end end
        end
        n = l:match("attack and casting speed by " .. P) or l:match("attack speed by " .. P) or l:match("casting speed by " .. P)
        if n then add("HASTE", tonumber(n)) end
        n = l:match("restores (%d+) mana per 5 sec"); if n then add("MP5", tonumber(n)) end
        n = l:match("increased defense %+(%d+)"); if n then add("DEFENSE_RATING", tonumber(n)) end
        n = l:match("dodge an attack by (%d+%.?%d*)%%"); if n then add("DODGE_RATING", tonumber(n)) end
        n = l:match("parry an attack by (%d+%.?%d*)%%"); if n then add("PARRY_RATING", tonumber(n)) end
        n = l:match("block attacks with a shield by (%d+%.?%d*)%%"); if n then add("BLOCK_RATING", tonumber(n)) end
        n = l:match("block value of your shield by (%d+)"); if n then add("BLOCK_VALUE", tonumber(n)) end
        n = l:match("%((%d+%.?%d*) damage per second%)"); if n then dps = tonumber(n) end
      end
    end
  end
  return st, dps
end

------------------------------------------------------------------ item records (tooltip cached per link)
local cache = {}  -- link -> { lines, red, stats, dps }
local function readTooltip(data)
  local lines, red = {}, false
  if type(data) == "table" and type(data.lines) == "table" then
    for _, ln in ipairs(data.lines) do
      lines[#lines + 1] = Safe(ln.leftText)
      local c = ln.leftColor
      local r, g, b = c and Safe(c.r), c and Safe(c.g), c and Safe(c.b)
      if type(r) == "number" and r > 0.9 and type(g) == "number" and g < 0.2 and type(b) == "number" and b < 0.2 then red = true end
    end
  end
  return lines, red
end

local function record(id, link, getTip, data)
  local key = link or ("item:" .. id)
  local c = cache[key]
  if not c then
    local ok, tip = pcall(getTip)
    local lines, red = readTooltip(ok and tip or nil)
    if #lines == 0 then return nil end
    local st, dps = SG.ReadItemStats(lines)
    -- data fallback only when the tooltip showed no stats we understand
    if next(st) == nil and data and data.b then for k, v in pairs(data.b) do st[k] = v end end
    if not dps and data and data.w then dps = (data.w[1] + data.w[2]) / 2 / data.w[3] end
    c = { stats = st, dps = dps, red = red }
    cache[key] = c
  end
  local _, _, _, equipLoc = C_Item.GetItemInfoInstant(id)
  return { id = id, link = link, data = data or SG.Items[id], stats = c.stats, dps = c.dps, red = c.red, equipLoc = equipLoc,
           unique = (data or SG.Items[id] or {}).unique }
end
SG._scoreCache = cache

------------------------------------------------------------------ equipped items
-- what the inventory scan knows about an item: SG's data, or what it read from the tooltip for items not in it
local function scannedData(id)
  for _, it in ipairs(SG.inv and SG.inv.list or {}) do
    if it.id == id and it.data then return it.data end
  end
end

local function equippedRecord(invSlot)
  local id = Safe(GetInventoryItemID("player", invSlot))
  if type(id) ~= "number" then return nil end
  local link = Safe(GetInventoryItemLink("player", invSlot))
  -- an item read from its tooltip keeps its bonus once worn (otherwise SG would offer your usual item straight back)
  return record(id, link, function() return C_TooltipInfo.GetInventoryItem("player", invSlot) end, SG.Items[id] or scannedData(id))
end

------------------------------------------------------------------ the current situation
-- Your target's creature type counts only with Creature types on "Open world too", and then only for a
-- boss-type enemy (elite, rare elite or world boss) whose type the game shows.
-- On "Raids only" (the default) creature-type bonuses are for raid bosses, through the raid button.
-- A tagged enemy group counts either way.
local BOSSY = { elite = true, rareelite = true, worldboss = true }
function SG.TargetTypesInWorld() return SG.db and SG.db.targetTypes == "world" or false end
-- Returns { types = {[id] = weight}, fams = {[key] = weight}, conds = {[key] = true}, label = text }
function SG:Situation()
  local ctx, s = SG.ctx, { types = {}, fams = {}, conds = {}, labels = {} }
  for k in pairs(ctx.biomes or {}) do s.conds[k] = true end
  if ctx.inWater then s.conds.WATER = true end
  local t = ctx.target
  local bossy = t and t.hostile and BOSSY[t.classification or ""]
  if SG.TargetTypesInWorld() and bossy and t.typeID and not t.hidden then
    s.types[t.typeID] = 1
    s.labels[#s.labels + 1] = "target is " .. ((SG.CreatureTypes[t.typeID] or "?"):lower())
  end
  if t and t.hostile and t.group then s.fams[t.group] = 1; s.labels[#s.labels + 1] = "target tagged " .. t.group:lower() end
  -- Inside dungeons and raids the game hides your target, so only biome bonuses count there.
  -- (No "bosses left" lists: suggestions come from the real target or not at all.)
  local b = {}
  for k in pairs(s.conds) do b[#b + 1] = SG.Biomes[k] and SG.Biomes[k].label or k:lower() end
  table.sort(b)
  if #b > 0 then s.labels[#s.labels + 1] = table.concat(b, ", ") end
  s.label = table.concat(s.labels, "; ")
  return s
end

------------------------------------------------------------------ is an item's bonus switched on, and does it suit you?
local function statValue(stats)          -- sum of the bonus amounts (only used to rank two boosted items)
  local v = 0
  for _, n in pairs(stats or {}) do v = v + n end
  return v
end

local STATNAME = { ATTACK_POWER = "attack power", RANGED_ATTACK_POWER = "ranged attack power", SPELL_DAMAGE = "spell damage",
  HEALING_POWER = "healing", STRENGTH = "strength", AGILITY = "agility", STAMINA = "stamina", INTELLECT = "intellect",
  SPIRIT = "spirit", ARMOR = "armor", DEFENSE_RATING = "defense", MP5 = "mana per 5 sec", HIT_RATING = "hit rating",
  CRIT_RATING = "% crit", SPELL_HIT = "% spell hit", SPELL_CRIT = "% spell crit", M_P5 = "mana per 5 sec",
  SPELL_PIERCING = "spell penetration", BLOCK_RATING = "% block", ARCANE_RESISTANCE = "arcane resistance",
  FIRE_RESISTANCE = "fire resistance", FROST_RESISTANCE = "frost resistance", NATURE_RESISTANCE = "nature resistance",
  SHADOW_RESISTANCE = "shadow resistance", HEALTH = "health", DODGE_RATING = "dodge rating", PARRY_RATING = "parry rating" }
-- ratings shown as a percentage, as the item does ("by ${$s1/14}.1%"): rating points per 1%
local PER_PCT = { CRIT_RATING = 14, BLOCK_RATING = 5 }
local RESISTS = { ARCANE_RESISTANCE = true, FIRE_RESISTANCE = true, FROST_RESISTANCE = true, NATURE_RESISTANCE = true, SHADOW_RESISTANCE = true }

-- the biggest stat in a bonus, as text: "+30 attack power"
local function bonusText(stats)
  local best, bv
  local keys = {}
  for k in pairs(stats) do keys[#keys + 1] = k end
  table.sort(keys)                     -- stable choice: ATTACK_POWER before RANGED_ATTACK_POWER on a tie
  for _, k in ipairs(keys) do
    local n = stats[k]
    if n > 0 and (not bv or n > bv) then best, bv = k, n end
  end
  if not best then return nil end
  return string.format("+%s %s", tostring(stats[best]), STATNAME[best] or best:lower())
end

local function typeNames(list)
  local n = {}
  for _, id in ipairs(list) do n[#n + 1] = (SG.CreatureTypes[id] or "?"):lower() end
  return table.concat(n, "/")
end

local PLURAL = { BEAST = "Beasts", DRAGONKIN = "Dragonkin", DEMON = "Demons", ELEMENTAL = "Elementals", GIANT = "Giants",
  UNDEAD = "Undead", HUMANOID = "Humanoids", MECHANICAL = "Mechanicals" }
function SG.TypesPlural(list)            -- { 1, 6 } -> "Beasts and Undead"
  local n = {}
  for _, id in ipairs(list or {}) do local k = SG.CreatureTypes[id]; n[#n + 1] = PLURAL[k] or (k and (k:sub(1, 1) .. k:sub(2):lower())) or "?" end
  if #n <= 1 then return n[1] or "" end
  return table.concat(n, ", ", 1, #n - 1) .. " and " .. n[#n]
end

local function share(list, sit)              -- how much of the situation these creature types cover (0..1)
  local v = 0
  for _, id in ipairs(list) do v = v + (sit.types[id] or 0) end
  return math.min(1, v)
end

local MULT = { [2] = "doubled", [3] = "tripled", [4] = "quadrupled" }

-- A bonus as the item words it. extra: what the bonus adds; base: the item's own stats (or nil).
-- Stats with the same numbers go together ("healing and spell damage"); ranged attack power equal to
-- attack power is left out. The Guard Captain's rune has +14 attack power, +28 more in forests:
--   short: "attack power tripled"     long: "+42 attack power (tripled)"
-- Not a clean multiple (Felbane Sword: +18, +15 more vs Demons): "+15 more attack power" / "+33 attack power (+15 more)".
-- (Only what the bonus gives: the item's own tooltip already shows what it does without it.)
local function statGroups(extra, base, asRead)   -- asRead: stats read from a tooltip (already in %)
  base = base or {}
  local keys, groups, byKey = {}, {}, {}
  for k, n in pairs(extra or {}) do
    if type(n) == "number" and n > 0 and not (k == "RANGED_ATTACK_POWER" and extra.ATTACK_POWER == n) then keys[#keys + 1] = k end
  end
  table.sort(keys)
  for _, k in ipairs(keys) do
    local b, e = tonumber(base[k]) or 0, extra[k]
    if PER_PCT[k] and not asRead then b, e = b / PER_PCT[k], e / PER_PCT[k] end
    local g = byKey[b .. ":" .. e]
    if not g then g = { b = b, e = e, names = {}, resists = 0 }; byKey[b .. ":" .. e] = g; groups[#groups + 1] = g end
    g.names[#g.names + 1] = STATNAME[k] or (k:lower():gsub("_", " "))
    if RESISTS[k] then g.resists = g.resists + 1 end
  end
  for _, g in ipairs(groups) do            -- all five resistances: "all resistances"
    if g.resists == 5 then
      local n = { "all resistances" }
      for _, x in ipairs(g.names) do if not x:find("resistance$") then n[#n + 1] = x end end
      g.names = n
    end
  end
  return groups
end
local function joinNames(t)
  if #t <= 1 then return t[1] or "" end
  return table.concat(t, ", ", 1, #t - 1) .. " and " .. t[#t]
end
local function num(n)                    -- 2 -> "2", 1.5 -> "1.5"
  if n == math.floor(n) then return tostring(n) end
  return string.format("%.1f", n)
end
local function amount(n, names, more)  -- "+8 more to all resistances", "+2% crit", "+15 more attack power"
  local s = joinNames(names)
  local sep = s:sub(1, 1) == "%" and "" or " "
  if s:find("^all ") then s = "to " .. s end
  return "+" .. num(n) .. (more and (sep == "" and s .. " more" or " more " .. s) or (sep .. s))
end
local function multWord(g)
  if g.b > 0 and (g.b + g.e) % g.b == 0 then return MULT[(g.b + g.e) / g.b] end
end
local function bonusShort(extra, base, asRead)
  local out, byWord = {}, {}
  for _, g in ipairs(statGroups(extra, base, asRead)) do
    local w = multWord(g)
    if w and byWord[w] then                                  -- "healing and spell damage doubled", not twice
      for _, n in ipairs(g.names) do byWord[w].names[#byWord[w].names + 1] = n end
    elseif w then
      byWord[w] = { names = { unpack(g.names) }, at = #out + 1 }
      out[#out + 1] = false
    else
      out[#out + 1] = amount(g.e, g.names, g.b > 0)
    end
  end
  for w, t in pairs(byWord) do
    local n = {}
    for i, x in ipairs(t.names) do n[i] = x:sub(1, 2) == "% " and (x:sub(3) .. " chance") or x end   -- "crit chance doubled"
    out[t.at] = joinNames(n) .. " " .. w
  end
  if #out == 0 then return nil end
  return table.concat(out, ", ")
end
local function bonusLong(extra, base, asRead)
  local out = {}
  for _, g in ipairs(statGroups(extra, base, asRead)) do
    local w = multWord(g)
    if g.b > 0 then
      local pct = joinNames(g.names):sub(1, 1) == "%" and "%" or ""
      out[#out + 1] = string.format("%s (%s)", amount(g.b + g.e, g.names), w or ("+" .. num(g.e) .. pct .. " more"))
    else
      out[#out + 1] = amount(g.e, g.names)
    end
  end
  if #out == 0 then return nil end
  return table.concat(out, ", ")
end
SG.BonusText = function(extra, base, asRead) return bonusShort(extra, base, asRead) end
SG.BonusLong = bonusLong
SG.StatName = function(k) return STATNAME[k] or (k and (k:lower():gsub("_", " "))) end
SG.MultWord = function(n) return MULT[n] or (tostring(n) .. " times as much") end

-- Returns value (only to rank two boosted items against each other), reasons{} - or 0 if no bonus is active.
function SG:ActiveBonus(data, sit)
  if not data then return 0, {} end
  local v, why = 0, {}
  for _, a in ipairs(data.area or {}) do
    if sit.conds[a.c] then
      local val = statValue(a.s)
      if val > 0 then
        v = v + val
        why[#why + 1] = (bonusShort(a.s, data.b, data.guessed) or bonusText(a.s)) .. " in " .. (SG.Biomes[a.c] and SG.Biomes[a.c].label or a.c:lower())
      end
    end
  end
  for _, m in ipairs(data.mob or {}) do
    local sh = share(m.c, sit)
    local val = statValue(m.s)
    if sh > 0 and val > 0 then
      v = v + val * sh
      why[#why + 1] = (bonusShort(m.s, data.b, data.guessed) or bonusText(m.s)) .. " vs " .. typeNames(m.c)
    end
  end
  for _, fx in ipairs(data.fx or {}) do
    do
      local function on(mult, sh, what)
        if sh <= 0 then return end
        if fx.xon and fx.s then
          local amt = fx.s[fx.xon] or 0
          local val = amt * (mult - 1)
          if val > 0 then
            v = v + val * sh
            why[#why + 1] = string.format("%s proc %s vs %s (%d -> %d)", STATNAME[fx.xon] or fx.xon:lower(), MULT[mult] or (mult .. "x"), what, amt, amt * mult)
          end
        elseif fx.dmg then
          v = v + fx.dmg * (mult - 1) * 0.05 * sh
          why[#why + 1] = string.format("damage %s vs %s", MULT[mult] or (mult .. "x"), what)
        end
      end
      for id, mult in pairs(fx.x or {}) do on(mult, sit.types[id] or 0, (SG.CreatureTypes[id] or "?"):lower()) end
      for fam, mult in pairs(fx.xf or {}) do on(mult, sit.fams[fam] or 0, fam:lower()) end
      for id, st in pairs(fx.add or {}) do
        local sh, val = sit.types[id] or 0, statValue(st)
        if sh > 0 and val > 0 then
          v = v + val * 0.25 * sh
          why[#why + 1] = bonusText(st) .. " on proc vs " .. (SG.CreatureTypes[id] or "?"):lower()
        end
      end
    end
  end
  return v, why
end

------------------------------------------------------------------ choosing what to suggest
local SINGLE = { HEAD = 1, NECK = 2, SHOULDER = 3, CHEST = 5, WAIST = 6, LEGS = 7, FEET = 8, WRIST = 9, HANDS = 10, BACK = 15, RANGED = 18 }
local PAIRS = { FINGER = { 11, 12 }, TRINKET = { 13, 14 } }

-- which of the pair to take off: nil = automatic, 1 = top, 2 = bottom (as on the character sheet; per character)
SG.PAIR_NAMES = { TRINKET = "trinket", FINGER = "ring" }
function SG:ReplaceSlot(group)
  local p = PAIRS[group]
  local n = p and SG.char.replace and SG.char.replace[group]
  return n and p[n] or nil
end
function SG:SetReplaceSlot(group, n)
  if not PAIRS[group] then return end
  SG.char.replace = SG.char.replace or {}
  SG.char.replace[group] = (n == 1 or n == 2) and n or nil
  if SG.RefreshRecommendation then SG.RefreshRecommendation("replace slot") end
end
-- plain words for the choice, e.g. "your bottom trinket (Royal Seal of Eldre'Thalas)"
SG.PAIR_POS = { "top", "bottom" }
function SG:EquippedName(slot)
  local link = Safe(GetInventoryItemLink("player", slot))
  return type(link) == "string" and (link:match("%[(.-)%]") or link) or nil
end
function SG:ReplaceText(group)
  local p, what = PAIRS[group], SG.PAIR_NAMES[group]
  local n = SG.char.replace and SG.char.replace[group]
  if not (p and n) then return "whichever " .. (what or "one") .. " has no active bonus" end
  local name = SG:EquippedName(p[n])
  return string.format("your %s %s%s", SG.PAIR_POS[n], what, name and (" (" .. name .. ")") or "")
end

local function usable(r)
  if r.red then return false end
  if C_Item.IsEquippableItem then local ok, v = pcall(C_Item.IsEquippableItem, r.id); if ok and v == false then return false end end
  return true
end

local function itemLevel(r)
  if not r then return 0 end
  if C_Item.GetDetailedItemLevelInfo and r.link then
    local ok, v = pcall(C_Item.GetDetailedItemLevelInfo, r.link)
    v = ok and Safe(v) or nil
    if type(v) == "number" then return v end
  end
  return (r.data and r.data.ilvl) or 0
end

-- Returns recs (the best item per slot: what Swap mode and "Equip all" put on), the situation, and choices:
-- recs plus every other item whose bonus is on and that would beat what you wear in that slot (two Forest
-- trinkets: both). The alert lists the choices when there's more than one, so none of them gets lost.
-- sitIn: a situation to use instead of the current one (the raid boss pick list asks "what if it's a Beast?").
-- Gear you picked for a raid boss stays on while you're in that raid: normal suggestions leave those slots alone
-- (SG.IsHeld, Raid.lua). The pick list itself may change them.
function SG:Recommend(sitIn)
  local sit = sitIn or SG:Situation()
  local function held(slot) return not sitIn and SG.IsHeld ~= nil and SG.IsHeld(slot) end
  local recs, bag, seen = {}, {}, {}
  local cands = {}
  -- items SG took off earlier come first (so they keep their "original" mark), then your situational items
  for _, it in ipairs(SG.SwapBackCandidates and SG.SwapBackCandidates() or {}) do cands[#cands + 1] = it end
  for _, it in ipairs(SG.inv.list or {}) do cands[#cands + 1] = it end
  for _, it in ipairs(cands) do
    local key = it.where.bag and (it.where.bag .. ":" .. it.where.slot)
    local ignored = SG.char.ignore and SG.char.ignore[it.id] and not it.original   -- /sg ignore
    if key and not seen[key] and not ignored then
      seen[key] = true
      local r = record(it.id, it.link, function() return C_TooltipInfo.GetBagItem(it.where.bag, it.where.slot) end, it.data)
      if r and usable(r) then
        r.where, r.name, r.group = it.where, it.name, it.slot
        r.active, r.why = SG:ActiveBonus(r.data, sit)
        r.original = it.original
        bag[#bag + 1] = r
      end
    end
  end
  local function push(slot, new, old, why, note)
    recs[#recs + 1] = { slot = slot, item = new, replaces = old and old.id, replacesLink = old and old.link, gain = new.active or 0, why = why, note = note }
  end
  local function act(r) if not r then return 0 end return (SG:ActiveBonus(r.data, sit)) end
  -- 2) boosted items whose bonus is on right now
  local best = {}   -- slot -> { r, v }
  local offers = {} -- every offer: { slot, r, v, note }
  local more = {}   -- boosted too, but what you wear in that slot is boosted more (the Right now page lists them)
  local function keep(slot, r, cur)
    if held(slot) then return end
    more[#more + 1] = { slot = slot, item = r, replaces = cur and cur.id, replacesLink = cur and cur.link,
                        gain = r.active or 0, why = r.why, worse = true }
  end
  local function offer(slot, r, v, note)
    if held(slot) then return end
    offers[#offers + 1] = { slot = slot, r = r, v = v, note = note }
    if not best[slot] or v > best[slot].v then best[slot] = { r = r, v = v, note = note } end
  end
  for _, r in ipairs(bag) do
    if r.active > 0 and not r.original then
      local g = r.group
      if PAIRS[g] then
        local s1, s2 = PAIRS[g][1], PAIRS[g][2]
        local c1, c2 = equippedRecord(s1), equippedRecord(s2)
        local function blocked(other)   -- unique / same limit category as the item staying on
          if not other then return false end
          if other.id == r.id and (r.unique or (r.data and r.data.unique)) then return true end
          local la, lb = r.data and r.data.limit, other.data and other.data.limit
          return la and lb and la[1] == lb[1] and (la[2] or 1) < 2
        end
        -- the slot you chose to always swap out (/sg slot, options panel); otherwise the equipped one
        -- whose own bonus is weakest right now, ties going to the lower item level
        local slot = SG:ReplaceSlot(g)
        local chosen = slot ~= nil
        if not slot then
          local a1, a2 = act(c1), act(c2)
          -- a slot holding something SG swapped in earlier, now doing nothing, goes first
          -- (so the new item takes its place instead of you being offered the old one back)
          local so = SG.char.swappedOut or {}
          local idle1, idle2 = so[s1] and a1 == 0, so[s2] and a2 == 0
          if idle1 ~= idle2 then slot = idle1 and s1 or s2
          elseif (a1 < a2) or (a1 == a2 and itemLevel(c1) <= itemLevel(c2)) then slot = s1 else slot = s2 end
        end
        -- that one holds your raid boss pick: use the other, unless you chose which one comes off
        if held(slot) and not chosen then slot = slot == s1 and s2 or s1 end
        local other = slot == s1 and c2 or c1
        if not (c1 and c1.id == r.id) and not (c2 and c2.id == r.id) and not blocked(other) then
          local cur = slot == s1 and c1 or c2
          if r.active > act(cur) then offer(slot, r, r.active) else keep(slot, r, cur) end
        end
      elseif g == "WEAPON" then
        local mh = equippedRecord(16)
        local loc = r.equipLoc
        if loc == "INVTYPE_WEAPONOFFHAND" or loc == "INVTYPE_SHIELD" or loc == "INVTYPE_HOLDABLE" then
          if not (mh and mh.equipLoc == "INVTYPE_2HWEAPON") then
            local oh = equippedRecord(17)
            if r.active > act(oh) then offer(17, r, r.active) else keep(17, r, oh) end
          end
        elseif loc == "INVTYPE_2HWEAPON" and held(17) then
          -- a two-hander would push your raid boss pick out of the off hand
        elseif r.active > act(mh) then
          local note = loc == "INVTYPE_2HWEAPON" and equippedRecord(17) and "your off-hand goes to your bags"
                    or (mh and mh.equipLoc == "INVTYPE_2HWEAPON" and loc ~= "INVTYPE_2HWEAPON") and "leaves your off hand empty" or nil
          offer(16, r, r.active, note)
        else
          keep(16, r, mh)
        end
      elseif g == "RANGED" then
        local rg = equippedRecord(18)
        if r.active > act(rg) then offer(18, r, r.active) else keep(18, r, rg) end
      elseif SINGLE[g] then
        local slot = SINGLE[g]
        local cur = equippedRecord(slot)
        if r.active > act(cur) then offer(slot, r, r.active) else keep(slot, r, cur) end
      end
    end
  end
  for slot, b in pairs(best) do push(slot, b.r, equippedRecord(slot), b.r.why, b.note) end

  -- swap back: SG put something on earlier whose bonus is no longer on, and nothing active wants
  -- that slot now -> offer your usual item back
  for _, orig in ipairs(bag) do
    local slot = orig.original
    if slot and not sitIn and not best[slot] and SG.db.putBack ~= false and not held(slot) then
      local cur = equippedRecord(slot)
      if cur and act(cur) == 0 then
        local curName = cur.link and cur.link:match("%[(.-)%]")
        push(slot, orig, cur, { curName and (curName .. "'s bonus isn't active here - putting your usual item back")
                                         or "the swapped-in item's bonus isn't active here - putting your usual item back" })
      end
    end
  end

  table.sort(recs, function(a, b) return a.gain > b.gain end)
  local choices = {}
  for _, r in ipairs(recs) do choices[#choices + 1] = r end
  for _, o in ipairs(offers) do
    if best[o.slot].r ~= o.r then
      local old = equippedRecord(o.slot)
      choices[#choices + 1] = { slot = o.slot, item = o.r, replaces = old and old.id, replacesLink = old and old.link,
                                gain = o.v or 0, why = o.r.why, note = o.note, alt = true }
    end
  end
  table.sort(choices, function(a, b)
    if a.alt ~= b.alt then return not a.alt end   -- the best per slot first, in recs' order
    return a.gain > b.gain
  end)
  table.sort(more, function(a, b) return a.gain > b.gain end)
  return recs, sit, choices, more
end

-- what you're wearing whose bonus is on right now, in slot order: { slot, item = { id, link, data, name }, why }
-- (the alert lists them under "Already on", so a bag item isn't mistaken for your only gear for the place)
function SG:WornActive(sitIn)
  local sit = sitIn or SG:Situation()
  local out, seen = {}, {}
  for _, it in ipairs(SG.inv and SG.inv.list or {}) do
    local s = it.where and it.where.equipped
    if s and not seen[s] then
      seen[s] = true
      local r = equippedRecord(s)
      if r and r.id == it.id then
        local v, why = SG:ActiveBonus(r.data, sit)
        if v > 0 then out[#out + 1] = { slot = s, item = { id = r.id, link = r.link, data = r.data, name = it.name }, why = why, worn = true } end
      end
    end
  end
  table.sort(out, function(a, b) return a.slot < b.slot end)
  return out
end

------------------------------------------------------------------ keeping it current (silently)
local lastSig
local function refresh(reason)
  if InCombatLockdown() then return end         -- pre-pull only
  if not SG.inv or not SG.inv.list then return end
  local ok, recs, sit, choices, more = pcall(SG.Recommend, SG)
  if not ok then SG:Debug("scoring error: %s", tostring(recs)); return end
  local parts = {}
  for _, r in ipairs(choices) do parts[#parts + 1] = r.slot .. "=" .. r.item.id end
  local sig = table.concat(parts, ",")
  local mparts = {}
  for _, r in ipairs(more or {}) do mparts[#mparts + 1] = r.slot .. "=" .. r.item.id end
  sig = sig .. "|" .. table.concat(mparts, ",")
  SG.recs = { list = recs, situation = sit, choices = choices, more = more or {} }
  if sig ~= lastSig then
    lastSig = sig
    SG:Debug("recommendation (%s): %s", reason or "?", #recs > 0 and sig or "nothing to swap")
    SG:Fire("RECOMMENDATION_CHANGED", SG.recs)
  end
end
SG.RefreshRecommendation = refresh
SG:Listen("CONTEXT_CHANGED", function(_, reason) refresh(reason) end)
SG:Listen("INVENTORY_CHANGED", function() wipe(cache); refresh("inventory") end)

------------------------------------------------------------------ /sg best
local SLOTNAME = { [1] = "head", [2] = "neck", [3] = "shoulder", [5] = "chest", [6] = "waist", [7] = "legs", [8] = "feet",
  [9] = "wrist", [10] = "hands", [11] = "top ring", [12] = "bottom ring", [13] = "top trinket", [14] = "bottom trinket", [15] = "back",
  [16] = "main hand", [17] = "off hand", [18] = "ranged" }
SG.SLOTNAME = SLOTNAME

function SG:PrintBest()
  local recs, sit = SG:Recommend()
  SG:Print("Situation: %s", sit.label ~= "" and sit.label or "nothing special")
  if #recs == 0 then SG:PrintMore("  No bonus in your bags is active right now.") return end
  for _, r in ipairs(recs) do
    SG:PrintMore(string.format("  %s: equip %s%s - %s%s", SLOTNAME[r.slot] or r.slot, r.item.link or r.item.name or "?",
      r.replacesLink and (" instead of " .. r.replacesLink) or "", table.concat(r.why or {}, ", "), r.note and (" (" .. r.note .. ")") or ""))
  end
end

------------------------------------------------------------------ /sg ignore: never suggest an item
-- arg: an item link (shift-click it into chat) or part of its name, matched against your situational items
local function findItem(arg)
  local id = tonumber(arg:match("item:(%d+)") or arg:match("^(%d+)$") or "")
  if id then return id end
  local a = arg:lower()
  for _, it in ipairs(SG.inv.list or {}) do
    if it.name and it.name:lower():find(a, 1, true) then return it.id, it.name end
  end
  for i, n in pairs(SG.char.ignore or {}) do
    if type(n) == "string" and n:lower():find(a, 1, true) then return i, n end
  end
end

function SG:Ignore(arg, on)
  SG.char.ignore = SG.char.ignore or {}
  arg = (arg or ""):gsub("^%s+", ""):gsub("%s+$", "")
  if arg == "" then
    local names = {}
    for _, n in pairs(SG.char.ignore) do names[#names + 1] = type(n) == "string" and n or "?" end
    SG:Print("ignored items: %s", #names > 0 and table.concat(names, ", ") or "none. /sg ignore <item> to add one")
    return
  end
  local id, name = findItem(arg)
  if not id then SG:Print("couldn't find '%s' in your situational items", arg) return end
  name = name or (C_Item.GetItemNameByID and C_Item.GetItemNameByID(id)) or tostring(id)
  if on then SG.char.ignore[id] = name; SG:Print("SG will never suggest %s (/sg unignore to undo)", name)
  else SG.char.ignore[id] = nil; SG:Print("%s can be suggested again", name) end
  if SG.RefreshRecommendation then SG.RefreshRecommendation("ignore") end
end
