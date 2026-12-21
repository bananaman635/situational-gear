-- Context engine: works out where you are (biomes) and what you're targeting.
-- Produces SG.ctx and fires "CONTEXT_CHANGED" (ctx, reason) whenever something relevant changes.
local _, SG = ...
local Safe = SG.Safe

local ctx = {
  ready = false,        -- false until zone text is available (empty for ~2 s after login)
  zone = nil, subzone = nil, mapID = nil,
  inInstance = false, instanceType = nil,
  zoneAreaID = nil, subAreaID = nil, subGuessed = false,
  biomes = {},          -- set: [key] = true
  biomeList = {},       -- sorted list of keys (for display / signatures)
  inWater = false,
  inCombat = false,
  target = nil,         -- see readTarget()
}
SG.ctx = ctx

------------------------------------------------------------------ area name index
local nameIndex -- [localized name] = { areaID, ... }

local function buildIndex()
  nameIndex = {}
  for id, a in pairs(SG.Areas) do
    local name
    if C_Map and C_Map.GetAreaInfo then
      local ok, n = pcall(C_Map.GetAreaInfo, id)
      if ok then name = Safe(n) end
    end
    if type(name) ~= "string" or name == "" then name = a.n end -- fallback: enUS name from data
    local list = nameIndex[name]
    if not list then list = {}; nameIndex[name] = list end
    list[#list + 1] = id
  end
end

local function hasAncestor(id, ancestor)
  local a, guard = SG.Areas[id], 0
  while a and a.p and a.p ~= 0 and guard < 16 do
    if a.p == ancestor then return true end
    a, guard = SG.Areas[a.p], guard + 1
  end
  return false
end

-- Zone: a top-level area (p == 0) on the current map. Falls back to the only area of that name on the map.
local function findZone(name, mapID)
  local list = nameIndex[name]
  if not list then return nil end
  local onMap, last = 0, nil
  for _, id in ipairs(list) do
    local a = SG.Areas[id]
    if a.m == mapID then
      if a.p == 0 then return id end
      onMap, last = onMap + 1, id
    end
  end
  if onMap == 1 then return last end
  return nil
end

-- Subzone: an area of that name on the current map whose ancestor chain contains the zone.
-- If the zone itself isn't in the data, accept the name only when it is unique on this map.
local function findSub(name, mapID, zoneID)
  local list = nameIndex[name]
  if not list then return nil, false end
  local onMap, last = 0, nil
  for _, id in ipairs(list) do
    local a = SG.Areas[id]
    if a.m == mapID then
      if zoneID and hasAncestor(id, zoneID) then return id, false end
      onMap, last = onMap + 1, id
    end
  end
  if not zoneID and onMap == 1 then return last, true end
  return nil, false
end

local function addChain(set, id)
  local guard = 0
  while id and id ~= 0 and guard < 16 do
    local a = SG.Areas[id]
    if not a then return end
    if a.b then for _, k in ipairs(a.b) do set[k] = true end end
    id, guard = a.p, guard + 1
  end
end

------------------------------------------------------------------ target
local function npcIDFromGUID(guid)
  if type(guid) ~= "string" then return nil end
  local kind, id = guid:match("^(%a+)%-%d+%-%d+%-%d+%-%d+%-(%d+)%-")
  if kind == "Creature" or kind == "Vehicle" then return tonumber(id) end
  return nil
end

-- Raid bosses: UnitIsBossMob is true for them and readable even where name and type are hidden
-- (checked in Hyjal Summit). In dungeons it's false for bosses too, so this only ever helps in raids.
local function isBoss()
  if type(UnitIsBossMob) ~= "function" then return false end
  local ok, v = pcall(UnitIsBossMob, "target")
  return ok and Safe(v) == true
end

local function readTarget()
  local rawExists = UnitExists("target")
  local existsHidden = SG.IsSecret(rawExists)
  if not existsHidden and not rawExists then return nil end
  local t = {}
  t.boss = isBoss()
  if existsHidden then -- a target exists, but the game hides who it is
    t.hidden = true
    return t
  end
  t.name = Safe(UnitName("target"))
  t.player = Safe(UnitIsPlayer("target")) and true or false
  t.hostile = Safe(UnitCanAttack("player", "target")) -- nil if hidden
  local _, typeID, hidden = SG.SafeCall2(UnitCreatureType, "target")
  t.typeID = typeID
  t.typeKey = typeID and SG.CreatureTypes[typeID] or nil
  t.hidden = hidden and true or false          -- the game hid the creature type
  t.classification = Safe(UnitClassification("target"))
  t.npcID = npcIDFromGUID(Safe(UnitGUID("target")))
  t.group = t.npcID and SG.db and SG.db.enemyTags[t.npcID] or nil -- manual enemy-group tag
  return t
end

------------------------------------------------------------------ evaluation
local lastSig = ""
local retries = 0

local function signature()
  local t = ctx.target
  return table.concat({
    tostring(ctx.ready), tostring(ctx.mapID), tostring(ctx.zoneAreaID), tostring(ctx.subAreaID),
    table.concat(ctx.biomeList, ","), tostring(ctx.inWater), tostring(ctx.inCombat),
    t and table.concat({ tostring(t.typeID), tostring(t.hostile), tostring(t.npcID), tostring(t.group), tostring(t.hidden), tostring(t.boss) }, ":") or "-",
  }, "|")
end

local function changed(reason)
  local sig = signature()
  if sig == lastSig then return end
  lastSig = sig
  SG:Debug("context (%s): %s", reason, SG:DescribeContext(true))
  SG:Fire("CONTEXT_CHANGED", ctx, reason)
end

local evaluateZone
local function scheduleRetry()
  if retries >= 15 then return end
  retries = retries + 1
  C_Timer.After(1, function() evaluateZone("retry") end)
end

evaluateZone = function(reason)
  if not nameIndex then buildIndex() end
  local zone = Safe(GetZoneText())
  local sub = Safe(GetSubZoneText())
  local inInst, instType = IsInInstance()
  local mapID = Safe((select(8, GetInstanceInfo())))

  ctx.zone, ctx.subzone, ctx.mapID = zone, sub, mapID
  ctx.inInstance = Safe(inInst) and true or false
  ctx.instanceType = Safe(instType)

  wipe(ctx.biomes); wipe(ctx.biomeList)
  ctx.zoneAreaID, ctx.subAreaID, ctx.subGuessed = nil, nil, false

  if type(zone) ~= "string" or zone == "" or type(mapID) ~= "number" then
    ctx.ready = false                      -- not loaded yet: never guess
    scheduleRetry()
    changed(reason)
    return
  end
  ctx.ready, retries = true, 0

  ctx.zoneAreaID = findZone(zone, mapID)
  -- Note: a subzone may share the zone's name (The Barrow Deeps room 17180). findSub only matches
  -- areas *below* the zone, so the zone itself is never matched as its own subzone.
  if type(sub) == "string" and sub ~= "" then
    ctx.subAreaID, ctx.subGuessed = findSub(sub, mapID, ctx.zoneAreaID)
    if ctx.subGuessed and sub == zone then ctx.subAreaID, ctx.subGuessed = nil, false end
  end
  addChain(ctx.biomes, ctx.zoneAreaID)
  addChain(ctx.biomes, ctx.subAreaID)
  for k in pairs(ctx.biomes) do ctx.biomeList[#ctx.biomeList + 1] = k end
  table.sort(ctx.biomeList)
  changed(reason)
end

local function evaluateTarget(reason)
  ctx.target = readTarget()
  changed(reason)
end

function SG:RefreshContext(reason)
  evaluateZone(reason or "refresh")
  evaluateTarget(reason or "refresh")
end

------------------------------------------------------------------ description (for debug and Right now)
function SG:DescribeContext(short)
  local parts = {}
  if not ctx.ready then
    parts[#parts + 1] = "zone not loaded yet"
  else
    local labels = {}
    for _, k in ipairs(ctx.biomeList) do labels[#labels + 1] = SG.Biomes[k] and SG.Biomes[k].label or k end
    parts[#parts + 1] = string.format("%s%s - %s", ctx.zone, (ctx.subzone and ctx.subzone ~= "" and ctx.subzone ~= ctx.zone) and (" / " .. ctx.subzone) or "",
      #labels > 0 and table.concat(labels, ", ") or "no biome")
  end
  if ctx.inWater then parts[#parts + 1] = "in water" end
  if ctx.inCombat then parts[#parts + 1] = "IN COMBAT" end
  local t = ctx.target
  if t then
    local what
    if t.hidden then what = "type hidden by game"
    elseif t.typeKey then what = t.typeKey
    else what = "type " .. tostring(t.typeID) end
    parts[#parts + 1] = string.format("target %s (%s%s%s)", t.name or "?", what,
      t.group and (", group " .. t.group) or "", t.hostile == false and ", friendly" or "") .. (t.boss and " [boss]" or "")
  end
  if not short then
    parts[#parts + 1] = string.format("[map %s, zoneArea %s, subArea %s%s]", tostring(ctx.mapID),
      tostring(ctx.zoneAreaID), tostring(ctx.subAreaID), ctx.subGuessed and " (unique-name match)" or "")
  end
  return table.concat(parts, " - ")
end

------------------------------------------------------------------ events
SG:On("PLAYER_LOGIN", function()
  buildIndex()
  ctx.inCombat = InCombatLockdown() and true or false
  SG:RefreshContext("login")
  -- water has no event: check once per second (cheap)
  C_Timer.NewTicker(1, function()
    local w = Safe(IsSwimming()) and true or false
    if w ~= ctx.inWater then ctx.inWater = w; changed("water") end
  end)
end)
for _, ev in ipairs({ "PLAYER_ENTERING_WORLD", "ZONE_CHANGED", "ZONE_CHANGED_INDOORS", "ZONE_CHANGED_NEW_AREA" }) do
  SG:On(ev, function(event) evaluateZone(event) end)
end
SG:On("PLAYER_TARGET_CHANGED", function(event) evaluateTarget(event) end)
SG:On("PLAYER_REGEN_DISABLED", function() ctx.inCombat = true; changed("combat start") end)
SG:On("PLAYER_REGEN_ENABLED", function()
  ctx.inCombat = false
  SG:RefreshContext("combat end") -- pre-pull only: just re-evaluate after the fight
end)
