-- Inventory: finds every situational item you're wearing or carrying.
-- Known items come from Data/Items.lua; anything else equippable is read from its tooltip (marked guessed).
-- Silent: results are only shown by /sg items. Phase 5 (scoring) reads SG.inv.
local _, SG = ...
local Safe = SG.Safe

local EQUIP_SLOTS = { 1, 2, 3, 5, 6, 7, 8, 9, 10, 11, 12, 13, 14, 15, 16, 17, 18 } -- not 4 shirt, 19 tabard
local BAGS = { 0, 1, 2, 3, 4 }

-- equip location -> slot group used in Items.lua
local SLOT_OF = {
  INVTYPE_HEAD = "HEAD", INVTYPE_NECK = "NECK", INVTYPE_SHOULDER = "SHOULDER", INVTYPE_CHEST = "CHEST",
  INVTYPE_ROBE = "CHEST", INVTYPE_WAIST = "WAIST", INVTYPE_LEGS = "LEGS", INVTYPE_FEET = "FEET",
  INVTYPE_WRIST = "WRIST", INVTYPE_HAND = "HANDS", INVTYPE_FINGER = "FINGER", INVTYPE_TRINKET = "TRINKET",
  INVTYPE_CLOAK = "BACK", INVTYPE_WEAPON = "WEAPON", INVTYPE_2HWEAPON = "WEAPON", INVTYPE_WEAPONMAINHAND = "WEAPON",
  INVTYPE_WEAPONOFFHAND = "WEAPON", INVTYPE_SHIELD = "WEAPON", INVTYPE_HOLDABLE = "WEAPON",
  INVTYPE_RANGED = "RANGED", INVTYPE_RANGEDRIGHT = "RANGED", INVTYPE_THROWN = "RANGED", INVTYPE_RELIC = "RANGED",
}

SG.SLOT_OF = SLOT_OF
SG.inv = { list = {}, equipped = {}, pending = 0, guessed = 0 }

------------------------------------------------------------------ tooltip fallback parser (pure: tested offline)
-- English wording only: on other client languages unknown items are simply skipped.
local TYPE_WORDS = { beast = 1, dragonkin = 2, demon = 3, elemental = 4, giant = 5, undead = 6, humanoid = 7, mechanical = 9 }
local BIOME_WORDS = {
  { "forest", "FOREST" }, { "grassland", "FOREST" }, { "mountain", "MOUNTAIN" }, { "snow", "SNOWY" },
  { "desert", "DESERT" }, { "swamp", "SWAMP" }, { "marsh", "SWAMP" }, { "wasteland", "WASTELAND" },
  { "haunted", "HAUNTED" }, { "cavern", "CAVERN" }, { "underground", "CAVERN" }, { "stronghold", "STRONGHOLD" },
  { "cities", "STRONGHOLD" }, { "volcanic", "VOLCANIC" },
}
local MOB_CONTEXT = { "against ", "damage done to ", " vs%.? ", "versus ", "when fighting ", "slaying " }

local function clean(s)
  s = s:gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", "")
  s = s:gsub("|4([^:;]*):([^;]*);", "%2")   -- grammar codes: "Beast|4:s;" -> plural form
  return s
end

local function statOf(l)
  if l:find("attack power") then
    if l:find("ranged attack power") then return { RANGED_ATTACK_POWER = true } end
    return { ATTACK_POWER = true, RANGED_ATTACK_POWER = true }
  elseif l:find("healing") and l:find("spell") then return { SPELL_DAMAGE = true, HEALING_POWER = true }
  elseif l:find("healing") then return { HEALING_POWER = true }
  elseif l:find("spell") or l:find("magical") then return { SPELL_DAMAGE = true }
  end
end

-- lines: array of tooltip line strings. Returns an Items.lua-style entry, or nil if nothing situational.
function SG.ParseTooltipLines(lines)
  local e = { mob = {}, area = {}, mobs = {}, conds = {}, numeric = false, guessed = true, text = {} }
  local seenT, seenC = {}, {}
  for _, raw in ipairs(lines) do
    local line = type(raw) == "string" and clean(raw) or nil
    local l = line and line:lower()
    if l and (l:find("^equip:") or l:find("^use:") or l:find("^chance on hit:")) then
      local lt, lc = {}, {}   -- this line's creature types and conditions
      local ctx = false
      for _, c in ipairs(MOB_CONTEXT) do if l:find(c) then ctx = true end end
      if ctx then
        for w, id in pairs(TYPE_WORDS) do
          if l:find("%f[%a]" .. w .. "s?%f[%A]") then lt[#lt + 1] = id end
        end
        table.sort(lt)
      end
      if l:find("area") then
        local got = {}
        for _, bw in ipairs(BIOME_WORDS) do
          if l:find(bw[1]) and not got[bw[2]] then got[bw[2]] = true; lc[#lc + 1] = bw[2] end
        end
      end
      if l:find("underwater") or l:find("while swimming") then lc[#lc + 1] = "WATER" end
      if l:find("at night") or l:find("during the night") then lc[#lc + 1] = "NIGHT" end
      if l:find("during the day") then lc[#lc + 1] = "DAY" end
      if #lt > 0 or #lc > 0 then
        e.text[#e.text + 1] = line
        for _, id in ipairs(lt) do if not seenT[id] then seenT[id] = true; e.mobs[#e.mobs + 1] = id end end
        for _, c in ipairs(lc) do if not seenC[c] then seenC[c] = true; e.conds[#e.conds + 1] = c end end
        -- a flat number + a known stat makes it scorable ("+30 Attack Power against Beasts")
        local num = tonumber(l:match("by up to (%d+)") or l:match("%+(%d+)") or l:match("by (%d+)"))
        local stats = statOf(l)
        if num and stats and not l:find("%%") then
          local st = {}
          for k in pairs(stats) do st[k] = num end
          if #lt > 0 then e.mob[#e.mob + 1] = { c = lt, s = st } end
          for _, c in ipairs(lc) do e.area[#e.area + 1] = { c = c, s = st } end
          e.numeric = true
        end
      end
    end
  end
  if #e.mobs == 0 and #e.conds == 0 then return nil end
  if #e.mob == 0 then e.mob = nil end
  if #e.area == 0 then e.area = nil end
  if #e.mobs == 0 then e.mobs = nil end
  if #e.conds == 0 then e.conds = nil end
  return e
end

------------------------------------------------------------------ scanning
local parsed = {}   -- link -> parsed entry or false (tooltip already read this session)
local requested = {} -- itemID -> true (cache load requested)

local function tooltipLines(data)
  local out = {}
  if type(data) == "table" and type(data.lines) == "table" then
    for _, ln in ipairs(data.lines) do out[#out + 1] = Safe(ln.leftText) end
  end
  return out
end

local function examine(id, link, where, getTooltip)
  local _, _, _, equipLoc, icon = C_Item.GetItemInfoInstant(id)
  local slot = SLOT_OF[equipLoc or ""]
  if not slot then return nil end
  local data, guessed = SG.Items[id], false
  local name = (data and data.n) or Safe((C_Item.GetItemNameByID and C_Item.GetItemNameByID(id)) or (GetItemInfo and GetItemInfo(id)))
  if not data then
    if parsed[link] == nil then
      if not name then
        if not requested[id] and C_Item.RequestLoadItemDataByID then requested[id] = true; C_Item.RequestLoadItemDataByID(id) end
        return "pending"
      end
      local ok, tip = pcall(getTooltip)
      local lines = ok and tooltipLines(tip) or {}
      if #lines == 0 then return "pending" end
      parsed[link] = SG.ParseTooltipLines(lines) or false
    end
    data, guessed = parsed[link] or nil, true
    if data then data.slot = data.slot or slot; data.n = data.n or name end
  end
  if not data then return nil end
  return { id = id, link = link, name = name or data.n, icon = icon, slot = slot, equipLoc = equipLoc, data = data, guessed = guessed, where = where }
end

SG.ExamineItem = examine   -- Bank.lua reads bank items the same way

local function scan()
  local list, equipped, pending, guessedN = {}, {}, 0, 0
  local function add(r)
    if r == "pending" then pending = pending + 1
    elseif r then list[#list + 1] = r; if r.guessed then guessedN = guessedN + 1 end end
  end
  for _, invSlot in ipairs(EQUIP_SLOTS) do
    local id = Safe(GetInventoryItemID("player", invSlot))
    if type(id) == "number" then
      equipped[invSlot] = id
      local link = Safe(GetInventoryItemLink("player", invSlot)) or ("item:" .. id)
      add(examine(id, link, { equipped = invSlot }, function() return C_TooltipInfo.GetInventoryItem("player", invSlot) end))
    end
  end
  for _, bag in ipairs(BAGS) do
    local n = Safe(C_Container.GetContainerNumSlots(bag)) or 0
    for slot = 1, n do
      local info = C_Container.GetContainerItemInfo(bag, slot)
      local id = info and Safe(info.itemID)
      if type(id) == "number" then
        local link = Safe(info.hyperlink) or ("item:" .. id)
        add(examine(id, link, { bag = bag, slot = slot }, function() return C_TooltipInfo.GetBagItem(bag, slot) end))
      end
    end
  end
  table.sort(list, function(a, b)
    local ea, eb = a.where.equipped and 0 or 1, b.where.equipped and 0 or 1
    if ea ~= eb then return ea < eb end
    return (a.name or "") < (b.name or "")
  end)
  local sigParts = {}
  for _, r in ipairs(list) do sigParts[#sigParts + 1] = r.id .. "@" .. (r.where.equipped or (r.where.bag .. "/" .. r.where.slot)) end
  local sig = table.concat(sigParts, ",")
  local inv = SG.inv
  inv.list, inv.equipped, inv.pending, inv.guessed = list, equipped, pending, guessedN
  if sig ~= inv.sig then
    inv.sig = sig
    SG:Debug("inventory: %d situational item(s)%s", #list, pending > 0 and (", " .. pending .. " still loading") or "")
    SG:Fire("INVENTORY_CHANGED", inv)
  end
end
SG.ScanInventory = scan

-- an item's bonus data: from Data/Items.lua, or read from its tooltip earlier this session
function SG.ItemData(id)
  if not id then return nil end
  if SG.Items[id] then return SG.Items[id] end
  for _, r in ipairs(SG.inv.list or {}) do if r.id == id then return r.data end end
end

-- one scan per burst of events
local token = 0
local function queue(delay)
  token = token + 1
  local mine = token
  C_Timer.After(delay or 0.3, function() if mine == token then scan() end end)
end

SG:On("PLAYER_ENTERING_WORLD", function() queue(2) end)
SG:On("BAG_UPDATE_DELAYED", function() queue() end)
SG:On("PLAYER_EQUIPMENT_CHANGED", function() queue() end)
SG:On("ITEM_DATA_LOAD_RESULT", function(_, id, ok)
  id = Safe(id)
  if requested[id] then requested[id] = nil; if Safe(ok) then queue(0.5) end end
end)

------------------------------------------------------------------ /sg items
local STAT_LABEL = {
  ATTACK_POWER = "attack power", RANGED_ATTACK_POWER = "ranged attack power", SPELL_DAMAGE = "spell damage",
  HEALING_POWER = "healing", SPIRIT = "spirit", CRIT_RATING = "crit", BLOCK_RATING = "block",
  SPELL_PIERCING = "spell penetration", FIRE_RESISTANCE = "fire res", FROST_RESISTANCE = "frost res",
  NATURE_RESISTANCE = "nature res", SHADOW_RESISTANCE = "shadow res", ARCANE_RESISTANCE = "arcane res",
}
local function statText(s)
  local t = {}
  for k, v in pairs(s) do
    if not (k == "RANGED_ATTACK_POWER" and s.ATTACK_POWER == v) then
      t[#t + 1] = string.format("+%s %s", tostring(v), STAT_LABEL[k] or k:lower())
    end
  end
  table.sort(t)
  return table.concat(t, ", ")
end
local function condLabel(c)
  if SG.Biomes[c] then return SG.Biomes[c].label end
  return c:sub(1, 1) .. c:sub(2):lower()
end
local function typeLabel(ids)
  local t = {}
  for _, id in ipairs(ids) do local k = SG.CreatureTypes[id]; t[#t + 1] = k and (k:sub(1, 1) .. k:sub(2):lower()) or tostring(id) end
  return table.concat(t, "/")
end

function SG:DescribeItem(r)
  local d, parts = r.data, {}
  local function words(s) return SG.BonusLong and SG.BonusLong(s, d.b, d.guessed) or statText(s) end   -- as the item words it
  if d.area then for _, a in ipairs(d.area) do parts[#parts + 1] = condLabel(a.c) .. ": " .. words(a.s) end end
  if d.mob then for _, m in ipairs(d.mob) do parts[#parts + 1] = "vs " .. typeLabel(m.c) .. ": " .. words(m.s) end end
  if not d.area and d.conds then
    local c = {}
    for _, k in ipairs(d.conds) do c[#c + 1] = condLabel(k) end
    parts[#parts + 1] = table.concat(c, " or ") .. " (proc, on-use or % effect: not a fixed bonus)"
  end
  if not d.mob and d.mobs then parts[#parts + 1] = "vs " .. typeLabel(d.mobs) .. " (proc, on-use or % effect: not a fixed bonus)" end
  if d.fams then
    local f = {}
    for _, k in ipairs(d.fams) do f[#f + 1] = k:lower():gsub("_", " ") end
    parts[#parts + 1] = "vs " .. table.concat(f, "/") .. " (needs /sg tag)"
  end
  return table.concat(parts, "; ") .. (r.guessed and " [read from tooltip]" or "")
end

function SG:ListItems()
  scan()
  local inv = SG.inv
  if #inv.list == 0 then
    SG:Print("no situational items found on you or in your bags%s", inv.pending > 0 and " (some items are still loading, try again in a moment)" or "")
    return
  end
  SG:Print("%d situational item(s):", #inv.list)
  local header
  for _, r in ipairs(inv.list) do
    local h = r.where.equipped and "Equipped" or "In bags"
    if h ~= header then SG:PrintMore("  " .. h .. ":"); header = h end
    SG:PrintMore(string.format("    %s - %s", r.link or r.name, SG:DescribeItem(r)))
  end
  if inv.pending > 0 then SG:PrintMore(string.format("  (%d item(s) still loading, run /sg items again in a moment)", inv.pending)) end
end
