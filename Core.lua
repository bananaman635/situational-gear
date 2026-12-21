-- Situational Gear: core (namespace, events, callbacks, saved variables)
local ADDON, SG = ...
SG.name = ADDON
SG.version = C_AddOns and C_AddOns.GetAddOnMetadata and C_AddOns.GetAddOnMetadata(ADDON, "Version") or "dev"
if not SG.version or SG.version:find("@", 1, true) then SG.version = "dev" end

local DEFAULTS = {
  debug = false,      -- print context changes to chat (this session only; /run SituationalGearDB.debug = true)
  enemyTags = {},     -- [npcID] = enemy group key (e.g. "TROLL"), set with /sg tag
  sound = false,      -- play a sound when the popup appears
  popupOff = false,   -- true: never show the popup (auto-swap still works if it's on)
  showLabel = true,   -- biome label under the minimap
  bagBadges = true,   -- biome icons on items in your bags
  bagTab = true,      -- the "Bonus gear" tab on your bag window
  tooltipLine = true, -- biome line in item tooltips
  pos = {},           -- [frame key] = { point, relPoint, x, y } for frames you dragged
  notes = "all",      -- notes after Swap mode changes gear: "all", "problems" (only failed swaps) or "off"
  putBack = true,     -- when a bonus ends, put back the item SG took off
  bankPanel = true,   -- list your bonus gear when you open the bank
  charTab = true,     -- the Gear sets tab on the character panel
  raidBoss = "ask",   -- raid bosses (type hidden by the game): "ask" lights the raid button and shows the banner, "off"
  pullPotions = false, -- raid bosses: the potion bar, and naming the slaying potion to drink when the fight starts (off until you turn it on)
  size = 100,         -- Display > Size: everything SG draws at 100, 115 or 130 %
  targetTypes = "raids", -- creature-type bonuses: "raids" (raid bosses, through the raid button) or "world" (also
                         -- elites, rares and world bosses you target in the open world)
  bossLog = {},       -- [encounterID] = { n = name, z = raid, c = pulls, last = date }: raid bosses pulled whose type SG doesn't know (/sg bosses)
  bossTypes = {},     -- [encounterID] = { t = creature type ID (0: other, no potion), n = name, z = raid }: types you set with /sg boss
}

-- Chat lines are all bronze so they stand out from the white and yellow of
-- other chat: an "SG ·" tag, then the message in light bronze. Coloured parts
-- (item links, names) end with |r, which would drop back to white, so the
-- bronze is put back after each one.
local CHAT_TAG, CHAT_BODY = "|cfff0a868SG|r|cff8a6a50 \194\183 |r", "|cfff2d2b4"
local function bronze(msg)
  return CHAT_BODY .. (tostring(msg):gsub("|r", "|r" .. CHAT_BODY)) .. "|r"
end

function SG:Print(fmt, ...)
  local msg = select("#", ...) > 0 and string.format(fmt, ...) or fmt
  print(CHAT_TAG .. bronze(msg))
end

-- A follow-on line under an SG:Print (indented lists), in the same bronze.
function SG:PrintMore(fmt, ...)
  local msg = select("#", ...) > 0 and string.format(fmt, ...) or fmt
  print(bronze(msg))
end

function SG:Debug(fmt, ...)
  if self.db and self.db.debug then self:Print("|cff888888" .. string.format(fmt, ...) .. "|r") end
end

------------------------------------------------------------------ events
local frame = CreateFrame("Frame")
local handlers = {}

function SG:On(event, fn)
  if not handlers[event] then
    handlers[event] = {}
    frame:RegisterEvent(event)
  end
  table.insert(handlers[event], fn)
end

frame:SetScript("OnEvent", function(_, event, ...)
  local list = handlers[event]
  if not list then return end
  for i = 1, #list do
    local ok, err = pcall(list[i], event, ...)
    if not ok then SG:Print("|cffff5555error in %s: %s|r", event, tostring(err)) end
  end
end)

------------------------------------------------------------------ internal callbacks
local callbacks = {}
function SG:Listen(name, fn)
  callbacks[name] = callbacks[name] or {}
  table.insert(callbacks[name], fn)
end
function SG:Fire(name, ...)
  local list = callbacks[name]
  if not list then return end
  for i = 1, #list do
    local ok, err = pcall(list[i], ...)
    if not ok then SG:Print("|cffff5555error in %s: %s|r", name, tostring(err)) end
  end
end

------------------------------------------------------------------ saved variables
local function applyDefaults(db, defaults)
  for k, v in pairs(defaults) do
    if db[k] == nil then
      if type(v) == "table" then db[k] = {} ; applyDefaults(db[k], v) else db[k] = v end
    end
  end
end

SG:On("ADDON_LOADED", function(_, name)
  if name ~= ADDON then return end
  SituationalGearDB = SituationalGearDB or {}
  SituationalGearCharDB = SituationalGearCharDB or {}
  applyDefaults(SituationalGearDB, DEFAULTS)
  SituationalGearDB.debug = false   -- debug lines are for one session only
  SG.db = SituationalGearDB
  SG.char = SituationalGearCharDB
  SG:Fire("LOADED")
end)
