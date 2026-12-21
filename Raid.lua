-- Raid bosses. Inside raids the game hides your target's creature type from addons, but UnitIsBossMob
-- (readable) still says "this is a raid boss", and the game still lets SG DRAW the hidden type. RaidUI.lua
-- turns that into pictures that only show when the boss's type matches something you carry: a green raid
-- button and a banner in the alert's spot. SG itself never learns the type, so nothing it does (sounds,
-- swaps, what you can click) depends on it: you open the raid button and pick the gear that's marked.
-- Dungeons are left alone: there the game gives bosses and trash the same answers (tested in Ragefire Chasm).
--
-- At the pull the game names the encounter (ENCOUNTER_START, readable), so there SG does know the boss's
-- type (Data/RaidBosses.lua, or what you set with /sg boss) and names the slaying potion to drink (RaidUI.lua,
-- "Potions at the pull").
--
-- Gear you pick stays on while you're in that raid: no "put it back", no biome swap over it (SG.IsHeld).
-- After a pick or closing the banner it stays away until the boss fight ends (kill or wipe) or you leave.
-- The boss's type is never read, compared or saved: it goes from the game straight into a picture's file name.
local _, SG = ...
local Safe = SG.Safe

local DEBOUNCE = 1.0   -- same wait as the normal alert
local RETRY = 2        -- another alert or note is up (it goes first): look again after this

SG.raid = { quiet = false, token = 0 }

------------------------------------------------------------------ gear held for a raid boss
-- SG.char.held[invSlot] = { id = itemID, map = instanceID, pending = true while the swap is being checked }
local function heldTable() SG.char.held = SG.char.held or {}; return SG.char.held end

function SG.IsHeld(slot)
  local h = SG.char and SG.char.held and SG.char.held[slot]
  if not h then return false end
  local ctx = SG.ctx
  if not ctx.ready then return true end                         -- loading: decide once the zone is known
  if not (ctx.inInstance and ctx.mapID == h.map) then SG.char.held[slot] = nil; return false end
  if h.pending then return true end                             -- equipping right now
  if Safe(GetInventoryItemID("player", slot)) ~= h.id then SG.char.held[slot] = nil; return false end
  return true
end

------------------------------------------------------------------ what you carry for each creature type
function SG.TypeLabel(id)
  local k = SG.CreatureTypes[id] or "?"
  return k:sub(1, 1) .. k:sub(2):lower()
end
local typeLabel = SG.TypeLabel

-- how many of an item are in your bags
function SG.ItemCount(id)
  local fn = (C_Item and C_Item.GetItemCount) or GetItemCount
  if type(fn) ~= "function" then return 0 end
  local ok, n = pcall(fn, id)
  n = ok and Safe(n) or nil
  return type(n) == "number" and n or 0
end

-- "+30 attack power vs beast" -> "+30 attack power"
local function bonusShort(why)
  local w = why and why[1]
  if type(w) ~= "string" then return "bonus" end
  return w:match("^(.-) vs ") or w
end

-- One row per creature type that some of your gear has a bonus against, sorted by type name:
-- { type, label, item, bonus, slot, recs = swaps to make } or, when the best of it is already on,
-- { type, label, item, bonus, slot, worn = true }. Each row also has .items, one per item for the list:
-- what you wear with that bonus ({ worn = true }), then every item you could put on ({ recs = { choice } }),
-- so two items for one slot are both offered and you pick.
function SG.RaidPickRows()
  local rows = {}
  local list = SG.inv and SG.inv.list or {}
  for id in pairs(SG.CreatureTypes) do
    local sit = { types = { [id] = 1 }, fams = {}, conds = {}, labels = {}, label = typeLabel(id) }
    local any, worn = false, nil
    for _, it in ipairs(list) do
      if (SG:ActiveBonus(it.data, sit)) > 0 then
        any = true
        if it.where and it.where.equipped and not worn then worn = it end
      end
    end
    if any then
      local ok, recs, _, choices = pcall(SG.Recommend, SG, sit)
      local swaps = {}
      for _, r in ipairs(ok and recs or {}) do
        if not r.item.original and (r.gain or 0) > 0 then swaps[#swaps + 1] = r end
      end
      if swaps[1] then
        rows[#rows + 1] = { type = id, label = sit.label, item = swaps[1].item, bonus = bonusShort(swaps[1].why),
                            slot = swaps[1].slot, recs = swaps }
      elseif worn then
        local _, why = SG:ActiveBonus(worn.data, sit)
        rows[#rows + 1] = { type = id, label = sit.label, item = { id = worn.id, link = worn.link, name = worn.name, data = worn.data },
                            bonus = bonusShort(why), slot = worn.where.equipped, worn = true }
      end
      local row = rows[#rows]
      if row and row.type == id then
        local items = {}
        for _, it in ipairs(list) do
          local v, why = SG:ActiveBonus(it.data, sit)
          if v > 0 and it.where and it.where.equipped then
            items[#items + 1] = { type = id, label = sit.label, item = { id = it.id, link = it.link, name = it.name, data = it.data },
                                  bonus = bonusShort(why), slot = it.where.equipped, worn = true }
          end
        end
        for _, c in ipairs(ok and choices or {}) do
          if not c.item.original and (c.gain or 0) > 0 then
            items[#items + 1] = { type = id, label = sit.label, item = c.item, bonus = bonusShort(c.why), slot = c.slot,
                                  choice = c, recs = { c } }
          end
        end
        row.items = items
      end
    end
  end
  table.sort(rows, function(a, b) return a.label < b.label end)
  return rows
end

-- Everything you carry with a creature-type bonus, cached until your bags or gear change:
-- { rows = SG.RaidPickRows(), pots = { { id, t, n, bonus, count }, ... } (slaying potions in your bags),
--   gear = { [type] = row }, potion = { [type] = pot }, types = { type, ... } sorted by name }
local owned
function SG.RaidOwned()
  if owned then return owned end
  local o = { rows = SG.RaidPickRows(), pots = {}, gear = {}, potion = {}, types = {} }
  for _, r in ipairs(o.rows) do o.gear[r.type] = r end
  for _, id in ipairs(SG.CONSUMABLE_ORDER or {}) do
    local d = SG.Consumables[id]
    local n = d and SG.ItemCount(id) or 0
    if n > 0 then
      local p = { id = id, t = d.t, n = d.n, bonus = d.bonus, count = n }
      o.pots[#o.pots + 1] = p
      o.potion[d.t] = o.potion[d.t] or p
    end
  end
  local seen = {}
  for t in pairs(o.gear) do seen[t] = true end
  for t in pairs(o.potion) do seen[t] = true end
  for t in pairs(seen) do o.types[#o.types + 1] = t end
  table.sort(o.types, function(a, b) return typeLabel(a) < typeLabel(b) end)
  owned = o
  return o
end
function SG.RaidOwnedChanged() owned = nil end

------------------------------------------------------------------ when to show it
function SG.InRaid()
  local ctx = SG.ctx
  return ctx and ctx.ready and ctx.inInstance and ctx.instanceType == "raid" and true or false
end

function SG.RaidBossTargeted()
  if not (SG.db and SG.char) or SG.db.raidBoss == "off" then return false end
  if not SG.InRaid() then return false end
  local t = SG.ctx.target
  if not t then return false end
  -- not over a dead boss (after a kill) or while you're dead (after a wipe)
  local function yes(fn, unit)
    if type(fn) ~= "function" then return false end
    local ok, v = pcall(fn, unit)
    return ok and Safe(v) == true
  end
  if yes(UnitIsDead, "target") or yes(UnitIsDeadOrGhost, "player") then return false end
  -- only while the game hides the type: when it doesn't, the normal alert already knows what to suggest
  return t.boss == true and t.hidden == true and t.hostile ~= false and not t.player
end

-- the target's creature type ID as the game gives it: hidden from SG in raids, so it is only ever handed on
-- to a picture's file name (RaidUI.lua), never compared or kept
function SG.RaidTargetType()
  local ok, _, id = pcall(UnitCreatureType, "target")
  if ok then return id end
end

local schedule
function SG:CheckRaidPick()
  local R = SG.raid
  if R.picking or SG:RaidPickTest() then return end
  local o = SG.InRaid() and SG.RaidOwned() or nil
  SG:UpdateRaidButton(o)                 -- the raid button and potion bar (shown or hidden out of combat only)
  if not (o and o.types[1]) or InCombatLockdown() or not SG.RaidBossTargeted() then
    SG:LightRaidButton(nil)
    SG:HideRaidPick()
    return
  end
  local id = SG.RaidTargetType()
  SG:LightRaidButton(o, id)              -- green only if you carry something for this boss's type
  if R.quiet then SG:HideRaidPick(); return end
  if SG:AlertBusy() then SG:HideRaidPick(); schedule(RETRY); return end   -- the normal alert or a note goes first
  SG:ShowRaidPick(o, id)
end

schedule = function(delay)
  SG.raid.token = SG.raid.token + 1
  local my = SG.raid.token
  C_Timer.After(delay or DEBOUNCE, function() if my == SG.raid.token then SG:CheckRaidPick() end end)
end
SG.ScheduleRaidPick = schedule

-- a row was clicked: equip it, hold it for this raid, then quiet until the fight is over
function SG:RaidPick(row)
  local R = SG.raid
  if not row or row.worn or not row.recs or R.picking then return end
  if InCombatLockdown() then SG:Print("can't change gear in combat - try again after the fight"); return end
  local map, held = SG.ctx.mapID, heldTable()
  -- held before equipping: the game moves the item at once and SG re-scores before the check below,
  -- and that must not offer your old item straight back
  local before = {}                   -- an earlier pick in that slot: kept if this one doesn't go on
  for _, r in ipairs(row.recs) do
    before[r.slot] = held[r.slot] or false
    held[r.slot] = { id = r.item.id, map = map, pending = true }
  end
  R.picking = true
  local tried = SG:ApplyRecommendation(row.recs, function(ok, failed, okRecs, failedRecs)
    R.picking = nil
    local on = {}
    for _, r in ipairs(okRecs) do on[r] = true end
    for _, r in ipairs(row.recs) do     -- failed or skipped (bags full): nothing to hold there
      if on[r] and held[r.slot] then held[r.slot].pending = nil
      elseif not on[r] then held[r.slot] = before[r.slot] or nil end
    end
    if #ok > 0 then R.quiet = true end
    owned = nil
    SG:RaidPickResult(row, okRecs, failedRecs)
    if SG.RefreshRecommendation then SG.RefreshRecommendation("raid pick") end
    schedule()
  end)
  if tried == 0 then
    R.picking = nil
    for _, r in ipairs(row.recs) do held[r.slot] = before[r.slot] or nil end
  end
end

-- the banner's x or a right-click on the raid button: quiet until this fight is over
function SG:DismissRaidPick()
  if SG:RaidPickTest() then SG:EndRaidTest(); return end   -- closing the test doesn't silence the real one
  SG.raid.quiet = true
  SG:HideRaidPick()
end

------------------------------------------------------------------ events
local lastMap
SG:Listen("CONTEXT_CHANGED", function(ctx)
  if not (ctx.inInstance and ctx.instanceType == "raid") then SG.raid.quiet = false; SG.raid.pending = nil; SG.raid.inFight = nil end
  if ctx.mapID ~= lastMap then lastMap = ctx.mapID; owned = nil end
  schedule()
end)
SG:Listen("INVENTORY_CHANGED", function() owned = nil; schedule() end)
SG:On("BAG_UPDATE_DELAYED", function() owned = nil; schedule() end)          -- potions drunk, bought or looted
-- one hidden boss to another looks the same to the context (nothing readable changed), so watch the target
-- itself: the pictures then follow the new boss's type
SG:On("PLAYER_TARGET_CHANGED", function() schedule() end)
SG:Listen("ALERT_GONE", function() schedule() end)      -- the normal alert or a note left: the banner can come back
SG:On("ENCOUNTER_END", function()
  SG.raid.quiet = false
  SG.raid.inFight = nil
  schedule()
end)
SG:On("PLAYER_REGEN_ENABLED", function() schedule() end)

------------------------------------------------------------------ boss types: the hand-kept list and yours
-- The game won't tell addons a raid boss's type, but its tooltip shows it to you. /sg boss <type> saves what you
-- read there: for the boss you're targeting before the pull (saved when you pull it), otherwise the boss you
-- pulled last, or one you name. Yours win over Data/RaidBosses.lua.
-- The type of a boss SG knows: a creature type ID, or nil (no potion for it, or not known). known: true if SG knows.
function SG.BossType(id)
  local mine = SG.db and SG.db.bossTypes and SG.db.bossTypes[id]
  if mine and mine.t then return mine.t ~= 0 and mine.t or nil, true end
  if SG.RaidBosses[id] then return SG.RaidBosses[id], true end
  return nil, SG.RaidBossesNoPotion[id] == true
end

------------------------------------------------------------------ the boss log (/sg bosses)
-- At the pull the game names the encounter (readable). A raid boss SG doesn't know gets a line: its name, raid
-- and encounter ID, so you can set its type. Only that readable encounter info is kept; the type is never read.
-- Every raid pull also becomes "the boss you pulled last", which /sg boss <type> sets.
-- A type you gave before the pull (targeting the boss) is saved for it now.
function SG.ClaimPendingBoss(id, name, raid)
  local p = SG.raid.pending
  if not p or type(id) ~= "number" then return end
  SG.raid.pending = nil
  if p.map ~= SG.ctx.mapID then return end
  SG.db.bossTypes[id] = { t = p.t, n = name, z = raid }
  SG:Print("%s saved as %s.", name or ("encounter " .. id), p.t == 0 and "other (no potion)" or ("a " .. SG.TypeLabel(p.t)))
end

local function today() return type(date) == "function" and date("%Y-%m-%d") or nil end

function SG.LogBoss(encounterID, encounterName)
  local id = SG.Safe(encounterID)
  if type(id) ~= "number" or not SG.db or not SG.InRaid() then return end
  local name = SG.Safe(encounterName)
  name = type(name) == "string" and name ~= "" and name or nil
  local raid = SG.Safe((GetInstanceInfo()))
  raid = type(raid) == "string" and raid ~= "" and raid or nil
  SG.db.lastBoss = { id = id, n = name, z = raid }
  SG.raid.inFight = true
  SG.ClaimPendingBoss(id, name, raid)
  if select(2, SG.BossType(id)) then return end
  local log = SG.db.bossLog
  local e = log[id] or {}
  log[id] = e
  e.n = name or e.n
  e.z = raid or e.z
  e.c = (e.c or 0) + 1
  e.last = today() or e.last
end

-- still unknown: logged, and no type for it since
function SG.UnlistedBosses()
  local out = {}
  for id, e in pairs(SG.db and SG.db.bossLog or {}) do
    if not select(2, SG.BossType(id)) then out[#out + 1] = { id = id, n = e.n, z = e.z, c = e.c or 1, last = e.last } end
  end
  table.sort(out, function(a, b) if (a.z or "") ~= (b.z or "") then return (a.z or "") < (b.z or "") end return a.id < b.id end)
  return out
end

function SG:PrintBossLog()
  local list, mine = SG.UnlistedBosses(), SG.MyBossTypes()
  if #list == 0 then
    SG:Print("no raid bosses pulled whose type SG doesn't know. SG notes every raid boss you pull whose type it doesn't know.")
  else
    SG:Print("raid bosses you pulled whose type SG doesn't know yet:")
    for _, e in ipairs(list) do
      SG:PrintMore(string.format("  %s (%s, encounter %d) - pulled %d time%s%s", e.n or "Unknown boss", e.z or "unknown raid", e.id,
        e.c, e.c == 1 and "" or "s", e.last and (", last " .. e.last) or ""))
    end
    SG:PrintMore("  Check its type in its tooltip, then /sg boss <type> right after the pull (or /sg boss <type> <name>). /sg bosses clear empties this list.")
  end
  if #mine > 0 then
    SG:PrintMore("  Types you set:")
    for _, e in ipairs(mine) do
      SG:PrintMore(string.format("    %s (%s): %s", e.n or ("encounter " .. e.id), e.z or "unknown raid", e.t == 0 and "other (no potion)" or SG.TypeLabel(e.t)))
    end
  end
end

-- the types you set, sorted by raid then name
function SG.MyBossTypes()
  local out = {}
  for id, e in pairs(SG.db and SG.db.bossTypes or {}) do
    if e.t then out[#out + 1] = { id = id, t = e.t, n = e.n, z = e.z } end
  end
  table.sort(out, function(a, b) if (a.z or "") ~= (b.z or "") then return (a.z or "") < (b.z or "") end return (a.n or "") < (b.n or "") end)
  return out
end

------------------------------------------------------------------ /sg boss <type> [name]
-- "demon" or "dem" -> 3; "other" or "none" -> 0; anything else -> nil
local function typeFromWord(w)
  w = (w or ""):lower()
  if w == "other" or w == "none" then return 0 end
  if #w < 3 then return nil end
  for id, key in pairs(SG.CreatureTypes) do
    if key:lower():sub(1, #w) == w or key:lower() .. "s" == w then return id end
  end
end

-- a boss you name: part of its name, matched against the log, your types and the boss you pulled last
local function findBoss(words)
  local q = words:lower()
  local function hit(n) return type(n) == "string" and n:lower():find(q, 1, true) end
  local last = SG.db.lastBoss
  if last and hit(last.n) then return last.id, last.n, last.z end
  for id, e in pairs(SG.db.bossLog) do if hit(e.n) then return id, e.n, e.z end end
  for id, e in pairs(SG.db.bossTypes) do if hit(e.n) then return id, e.n, e.z end end
end

function SG:SetBossType(rest)
  local word, name = (rest or ""):match("^(%S*)%s*(.-)$")
  local t = typeFromWord(word)
  local last = SG.db.lastBoss
  if not t then
    if word ~= "" then SG:Print("'%s' isn't a creature type.", word) end
    SG:Print("/sg boss <type> sets a raid boss's type, read from its tooltip: the boss you're targeting before the pull, otherwise the one you pulled last%s.",
      last and (" (" .. (last.n or ("encounter " .. last.id)) .. ")") or "")
    SG:PrintMore("  Types: beast, demon, elemental, dragonkin, giant, humanoid, mechanical, undead, or other. Add a name to set an older one: /sg boss demon kazzak")
    return
  end
  -- targeting a raid boss you haven't pulled: saved for it when you pull it (its name only shows then)
  local tg = SG.ctx and SG.ctx.target
  local dead = false
  if UnitIsDead then local ok, v = pcall(UnitIsDead, "target"); dead = ok and SG.Safe(v) == true end
  local fighting = SG.raid.inFight
  if type(IsEncounterInProgress) == "function" then                 -- the game's own answer, if it gives one
    local ok, v = pcall(IsEncounterInProgress)
    if ok and type(SG.Safe(v)) == "boolean" then fighting = SG.Safe(v) end
  end
  if name == "" and SG.InRaid() and not fighting and tg and tg.boss and tg.hostile ~= false and not tg.player and not dead then
    SG.raid.pending = { t = t, map = SG.ctx.mapID }
    SG:Print("the boss you're targeting gets %s when you pull it.", t == 0 and "other (no potion)" or SG.TypeLabel(t))
    return
  end
  local id, n, z
  if name ~= "" then
    id, n, z = findBoss(name)
    if not id then SG:Print("no raid boss called '%s' in your boss log.", name); return end
  elseif last then
    id, n, z = last.id, last.n, last.z
  else
    SG:Print("pull a raid boss first: /sg boss <type> sets the one you pulled last.")
    return
  end
  SG.db.bossTypes[id] = { t = t, n = n, z = z }
  local who = n or ("encounter " .. id)
  local pot
  for _, pid in ipairs(SG.CONSUMABLE_ORDER or {}) do
    local d = SG.Consumables[pid]
    if d and d.t == t then pot = d.n; break end
  end
  if t == 0 then SG:Print("%s: other. No potion for it.", who)
  elseif pot then SG:Print("%s is a %s: SG names your %s at the pull (with Potions at the pull on).", who, SG.TypeLabel(t), pot)
  else SG:Print("%s is a %s. No slaying potion works on it, so nothing at the pull.", who, SG.TypeLabel(t)) end
end

SG:On("ENCOUNTER_START", function(_, encounterID, encounterName) SG.LogBoss(encounterID, encounterName) end)
