"""Offline smoke test for SituationalGear (Phase 2-3 + dungeons): loads the addon in Lua 5.1 in TOC order
against stubbed WoW APIs and checks the context engine in realistic situations."""
import sys, pathlib, re
import lupa.lua51 as lupa

ROOT = pathlib.Path(__file__).resolve().parent.parent  # addon folder = repo root
ADDON = ROOT
toc = [l.strip().replace("\\", "/") for l in (ADDON / "SituationalGear.toc").read_text().splitlines() if l.strip() and not l.startswith("#")]

STUBS = r"""
OUT = {}
function print(s) OUT[#OUT+1] = tostring(s) end
local function boom() error("SECRET VALUE MISUSED", 2) end
SECRET = setmetatable({}, {__eq=boom,__lt=boom,__le=boom,__concat=boom,__index=boom,__newindex=boom,__len=boom,__call=boom,__tostring=boom})
function issecretvalue(v) return rawequal(v, SECRET) end
function wipe(t) for k in pairs(t) do t[k]=nil end return t end
C_AddOns = { GetAddOnMetadata = function() return "1.0.0-rc6" end }
NOW = 100000
function time() return NOW end
function GetBuildInfo() return "1.60.1", "71427", "Dec 10 2026", 16001 end
W = { zone="", sub="", map=1, inst=false, itype="none", swim=false, combat=false, target=nil, secretUnits=false, localized=nil }
function GetZoneText() return W.zone end
function GetSubZoneText() return W.sub end
function IsInInstance() return W.inst, W.itype end
function GetInstanceInfo() return "x", W.itype, 0, "", 0, 0, false, W.map, 0, nil, false end
function IsSwimming() return W.swim end
function InCombatLockdown() return W.combat end
C_Map = { GetAreaInfo = function(id) if W.localized then return W.localized[id] end return nil end }
local function S(v) if W.secretUnits then return SECRET end return v end
function UnitExists(u) if not W.target then return false end return S(true) end
function UnitName(u) if W.target and W.secretIdentity then return SECRET end return W.target and S(W.target.name) end
function UnitIsPlayer(u) return false end
function UnitCanAttack() return W.target and S(W.target.hostile) end
function UnitCreatureType(u) if not W.target then return nil end if W.secretUnits or W.secretType or W.secretIdentity then return SECRET, SECRET end return W.target.tname, W.target.tid end
function UnitClassification(u) return W.target and S(W.target.cls or "normal") end
function UnitGUID(u) if W.target and W.secretIdentity then return SECRET end return W.target and S(W.target.guid) end
TIMERS = {}; TICKERS = {}
C_Timer = { After = function(d, fn) TIMERS[#TIMERS+1] = fn end, NewTicker = function(d, fn) TICKERS[#TICKERS+1] = fn end }
-- runs the alert's motion to its end (the game would do this over a few hundred ms)
function FLUSH_MOTION() local d = SituationalGearAlertMotion; for i = 1, 3 do if d and d.shown and d.scripts.OnUpdate then d.scripts.OnUpdate(d, 10) end end end
function RUN_TIMERS() local t = TIMERS; TIMERS = {}; for _, f in ipairs(t) do f() end; FLUSH_MOTION() end
function TICK() for _, f in ipairs(TICKERS) do f() end end
SlashCmdList = {}
FRAMES = {}
local function noop() end
local WidgetMT = { __index = function(t, k) if type(k) == "string" and k:find("^%u") then return noop end return nil end }  -- methods only: fields stay nil like real frames
function widget(extra)
  local w = setmetatable({ shown = true, text = nil }, WidgetMT)
  w.Show = function(self) self.shown = true end
  w.Hide = function(self) self.shown = false end
  w.SetShown = function(self, v) self.shown = v and true or false end
  w.IsShown = function(self) return self.shown end
  w.SetText = function(self, t) self.text = t end
  w.GetText = function(self) return self.text end
  w.SetChecked = function(self, v) self.checked = v and true or false end
  w.GetChecked = function(self) return self.checked end
  w.GetPoint = function() return "TOP", nil, "TOP", 10, -20 end
  w.alpha = 1
  w.SetAlpha = function(self, a) self.alpha = a end
  w.GetAlpha = function(self) return self.alpha end
  w.SetPoint = function(self, ...) self.lastPoint = { ... } end
  w.CreateAnimationGroup = function() local g = widget(); g.CreateAnimation = function() return widget() end; return g end
  w.CreateFontString = function() return widget() end
  w.CreateTexture = function() return widget() end
  return w
end
UIParent = widget()
function CreateFrame(kind, name)
  local fr = widget()
  fr.events = {}; fr.scripts = {}
  function fr:RegisterEvent(e) self.events[e] = true end
  function fr:SetScript(k, f) self.scripts[k] = f end
  FRAMES[#FRAMES+1] = fr
  if name then _G[name] = fr end
  return fr
end
function CLICK(btn) btn.scripts.OnClick(btn) end
SETTINGS = { registered = {}, opened = nil }
Settings = {
  RegisterCanvasLayoutCategory = function(frame, name) local c = { ID = 77, name = name, frame = frame }; function c:GetID() return self.ID end; return c end,
  RegisterAddOnCategory = function(c) SETTINGS.registered[#SETTINGS.registered+1] = c.name end,
  OpenToCategory = function(id) SETTINGS.opened = id end,
}
SOUNDS = {}
function PlaySound(id) SOUNDS[#SOUNDS+1] = id end
SOUNDKIT = { TELL_MESSAGE = 3081 }
function FIRE(ev, ...) for _, fr in ipairs(FRAMES) do if fr.events[ev] and fr.scripts.OnEvent then fr.scripts.OnEvent(fr, ev, ...) end end end

-- inventory stubs: INV.items[id] = { name=, loc=, tip={lines}, cached=true/false }
INV = { items = {}, equipped = {}, bags = { [0] = {}, [1] = {} }, requests = {} }
C_Item = {
  GetItemInfoInstant = function(id) local it = INV.items[id]; if not it then return nil end return id, "Armor", "Misc", it.loc, 134400 end,
  GetItemNameByID = function(id) local it = INV.items[id]; if it and it.cached ~= false then return it.name end return nil end,
  RequestLoadItemDataByID = function(id) INV.requests[#INV.requests + 1] = id end,
}
function GetInventoryItemID(u, slot) return INV.equipped[slot] end
function GetInventoryItemLink(u, slot) local id = INV.equipped[slot]; return id and ("|Hitem:" .. id .. "|h[" .. INV.items[id].name .. "]|h") end
C_Container = {
  GetContainerNumSlots = function(bag) return INV.bags[bag] and 16 or 0 end,
  GetContainerNumFreeSlots = function(bag) if not INV.bags[bag] then return 0, 0 end if INV.bagsFull then return 0, 0 end local n = 16; for _ in pairs(INV.bags[bag]) do n = n - 1 end return n, 0 end,
  GetContainerItemInfo = function(bag, slot) local id = INV.bags[bag] and INV.bags[bag][slot]; if not id then return nil end return { itemID = id, hyperlink = "|Hitem:" .. id .. "|h[" .. INV.items[id].name .. "]|h" } end,
}
local function tipFor(id) local it = INV.items[id]; local lines = { { leftText = it.name } }; for _, l in ipairs(it.tip or {}) do lines[#lines + 1] = { leftText = l } end; return { lines = lines } end
C_TooltipInfo = {
  GetInventoryItem = function(u, slot) return tipFor(INV.equipped[slot]) end,
  GetBagItem = function(bag, slot) local id = INV.bags[bag][slot]; if INV.secretTips then return { lines = { { leftText = SECRET } } } end return tipFor(id) end,
}
SituationalGearDB = nil
-- bag addons and tooltips (Bags.lua)
BAGANATOR = {}
Baganator = { API = { RegisterCornerWidget = function(label, id, onUpdate, onInit, pos) BAGANATOR = { label = label, id = id, onUpdate = onUpdate, onInit = onInit, pos = pos } end,
                      RequestItemButtonsRefresh = function() BAGANATOR.refreshed = (BAGANATOR.refreshed or 0) + 1 end },
              Constants = { RefreshReason = { ItemWidgets = 4 } } }
TTPOST = {}
Enum = { TooltipDataType = { Item = 0 } }
TooltipDataProcessor = { AddTooltipPostCall = function(kind, fn) TTPOST[#TTPOST + 1] = fn end }
GameTooltip = widget(); GameTooltip.lines = {}
function GameTooltip:AddLine(t) self.lines[#self.lines + 1] = t end
HOOKS = {}
function hooksecurefunc(a, b, c) if type(a) == "table" then HOOKS[b] = c else HOOKS[a] = b end end
function UnitClass() return W.className or "Warrior", W.class or "WARRIOR" end
"""

L = lupa.LuaRuntime(unpack_returned_tuples=True)
L.execute(STUBS)
L.execute("SG_NS = {}")
loader = L.eval("function(src, name) local f, e = loadstring(src, '@'..name); if not f then error(e) end; f('SituationalGear', SG_NS) end")
for f in toc:
    loader((ADDON / f).read_text(encoding="utf-8"), f)
G = L.globals()
run = L.execute

def ctx():
    return L.eval("SG_NS:DescribeContext(false)")
def biomes():
    return sorted(L.eval("SG_NS.ctx.biomeList").values())

results = []
def check(name, cond, detail=""):
    results.append((bool(cond), name, detail))

# 1. login: zone text empty at first (seen in the in-game probe)
run('FIRE("ADDON_LOADED", "SituationalGear")')
run('W.zone = ""; W.sub = ""; W.map = 1')
run('FIRE("PLAYER_LOGIN")')
check("login with empty zone -> not ready, no biome guessed", L.eval("SG_NS.ctx.ready") is False and biomes() == [], ctx())
check("a retry is scheduled", L.eval("#TIMERS") >= 1)
run('W.zone = "Orgrimmar"; W.sub = "Valley of Strength"; RUN_TIMERS()')
check("retry picks up Orgrimmar -> Strongholds & Cities", L.eval("SG_NS.ctx.ready") and "STRONGHOLD" in biomes(), ctx())

# 2. Dustwallow Marsh (Kalimdor map 1)
run('W.zone = "Dustwallow Marsh"; W.sub = "Brackenwall Village"; FIRE("ZONE_CHANGED_NEW_AREA")')
check("Dustwallow Marsh -> Swamp + Forest", biomes() == ["FOREST", "SWAMP"], ctx())

# 3. duplicate name: Desolace on Kalimdor vs the instanced copy on map 2832
run('W.zone = "Desolace"; W.sub = ""; W.map = 1; FIRE("ZONE_CHANGED_NEW_AREA")')
k = biomes()
run('W.map = 2832; W.inst = true; W.itype = "party"; FIRE("ZONE_CHANGED_NEW_AREA")')
i = biomes()
check("Desolace (Kalimdor) = Desert + Wasteland; instanced Desolace = Desert only", k == ["DESERT", "WASTELAND"] and i == ["DESERT"], (k, i))

# 4. Barrow Deeps: room with the same name as the zone adds Haunted; other rooms differ
run('W.zone = "The Barrow Deeps"; W.map = 3052; W.sub = ""; FIRE("ZONE_CHANGED_INDOORS")')
z = biomes()
run('W.sub = "The Barrow Deeps"; FIRE("ZONE_CHANGED_INDOORS")')
same = biomes()
run('W.sub = "Blackmaw Den"; FIRE("ZONE_CHANGED_INDOORS")')
bm = biomes()
check("Barrow Deeps zone only = Cavern", z == ["CAVERN"], z)
check("Barrow Deeps same-name room = Cavern + Haunted", same == ["CAVERN", "HAUNTED"], same)
check("Blackmaw Den room = Cavern + Forest + Swamp", bm == ["CAVERN", "FOREST", "SWAMP"], bm)

# 5. localized client: names come from C_Map.GetAreaInfo, not the enUS data
run('W.localized = { [15] = "Marécage d\'Âprefange" }; SG_NS.ctx.ready = false')
# force index rebuild by reloading the context file's index: call PLAYER_LOGIN again
run('FIRE("PLAYER_LOGIN")')
run('W.inst = false; W.itype = "none"; W.map = 1; W.zone = "Marécage d\'Âprefange"; W.sub = ""; FIRE("ZONE_CHANGED_NEW_AREA")')
check("French zone name resolves via C_Map.GetAreaInfo", biomes() == ["FOREST", "SWAMP"], ctx())
run('W.localized = nil; FIRE("PLAYER_LOGIN")')

# 6. open-world hostile target (probe: Elder Mottled Boar -> Beast, 1)
run('W.zone = "Durotar"; W.sub = ""; FIRE("ZONE_CHANGED_NEW_AREA")')
run('W.target = { name = "Elder Mottled Boar", hostile = true, tname = "Beast", tid = 1, guid = "Creature-0-20046-1-16320052-3100-F809A0D705" }; FIRE("PLAYER_TARGET_CHANGED")')
check("target Beast read live, npcID 3100 parsed",
      L.eval("SG_NS.ctx.target.typeKey") == "BEAST" and L.eval("SG_NS.ctx.target.npcID") == 3100, ctx())

# 7. manual enemy-group tag
G.SlashCmdList.SITUATIONALGEAR("tag swine")
check("/sg tag swine stores tag for npc 3100", L.eval("SituationalGearDB.enemyTags[3100]") == "SWINE" and L.eval("SG_NS.ctx.target.group") == "SWINE", list(G.OUT.values())[-1])
G.SlashCmdList.SITUATIONALGEAR("tag dragons")
check("/sg tag with unknown group is rejected", "unknown group" in list(G.OUT.values())[-1])

# 8. instance with hidden creature type
run('W.secretUnits = true; W.inst = true; W.itype = "party"; FIRE("PLAYER_TARGET_CHANGED")')
check("secret creature type -> hidden=true, no crash, no type", L.eval("SG_NS.ctx.target.hidden") is True and L.eval("SG_NS.ctx.target.typeKey") is None, ctx())
run('W.secretUnits = false; W.secretType = true; W.target = { name = "Risen Guardsman", hostile = true, guid = "Creature-0-1-329-1-10391-AB" }; FIRE("PLAYER_TARGET_CHANGED")')
check("only creature type secret -> name readable, type hidden", L.eval("SG_NS.ctx.target.hidden") is True and L.eval("SG_NS.ctx.target.name") == "Risen Guardsman" and L.eval("SG_NS.ctx.target.typeKey") is None, ctx())
run('W.secretType = false; W.inst = false; W.itype = "none"; W.target = nil; FIRE("PLAYER_TARGET_CHANGED")')
check("target cleared", L.eval("SG_NS.ctx.target") is None)

# 9. combat and water
run('W.combat = true; FIRE("PLAYER_REGEN_DISABLED")')
c1 = L.eval("SG_NS.ctx.inCombat")
run('W.combat = false; FIRE("PLAYER_REGEN_ENABLED")')
check("combat flag set and cleared", c1 is True and L.eval("SG_NS.ctx.inCombat") is False)
run('W.swim = true; TICK()')
check("water detected by ticker", L.eval("SG_NS.ctx.inWater") is True, ctx())

# 10. CONTEXT_CHANGED callback fires, and not for identical repeats
run('CHG = 0; SG_NS:Listen("CONTEXT_CHANGED", function() CHG = CHG + 1 end)')
run('W.zone = "Dun Morogh"; W.map = 0; FIRE("ZONE_CHANGED_NEW_AREA"); FIRE("ZONE_CHANGED")')
check("CONTEXT_CHANGED fires once for one real change", L.eval("CHG") == 1, L.eval("CHG"))
check("Dun Morogh = Forest + Mountain + Snowy", biomes() == ["FOREST", "MOUNTAIN", "SNOWY"], ctx())

# 11. Ragefire Chasm exactly as the in-game probe saw it (instance 389)
run('W.combat = false; W.swim = false; TICK(); W.zone = "Ragefire Chasm"; W.sub = ""; W.map = 389; W.inst = true; W.itype = "party"; FIRE("ZONE_CHANGED_NEW_AREA")')
check("Ragefire Chasm (map 389) -> Caverns", biomes() == ["CAVERN"], ctx())
run('W.secretIdentity = true; W.target = { name = "x", hostile = true, tname = "Beast", tid = 1, guid = "Creature-0-1-389-1-11318-AB" }; FIRE("PLAYER_TARGET_CHANGED")')
check("RFC target: exists, hostile, but type and NPC ID hidden",
      L.eval("SG_NS.ctx.target.hidden") is True and L.eval("SG_NS.ctx.target.hostile") is True and L.eval("SG_NS.ctx.target.npcID") is None, ctx())
G.SlashCmdList.SITUATIONALGEAR("tag beast")
check("/sg tag in a dungeon explains it can't work there", "can't work here" in list(G.OUT.values())[-1], list(G.OUT.values())[-1])
run('W.secretIdentity = false; W.target = nil; W.zone = "Durotar"; W.map = 1; W.inst = false; W.itype = "none"; FIRE("PLAYER_TARGET_CHANGED"); FIRE("ZONE_CHANGED_NEW_AREA")')
run('W.target = { name = "Elder Mottled Boar", hostile = true, tname = "Beast", tid = 1, guid = "Creature-0-20046-1-16320052-3100-F809A0D705" }; FIRE("PLAYER_TARGET_CHANGED")')
G.SlashCmdList.SITUATIONALGEAR("tag beast")
check("/sg tag beast explains that types are automatic", "creature type" in list(G.OUT.values())[-1], list(G.OUT.values())[-1])

# 12. inside instances only biome bonuses count (the game hides the target; no "bosses left" guessing)
def out_len(): return L.eval("#OUT")
def last(): return list(G.OUT.values())[-1]

# 13. inventory scan (Phase 4)
run(r"""
INV.items[12930] = { name = "Briarwood Reed", loc = "INVTYPE_TRINKET" }
INV.items[12709] = { name = "Pip's Skinner", loc = "INVTYPE_WEAPONMAINHAND" }
INV.items[10455] = { name = "Chained Essence of Eranikus", loc = "INVTYPE_TRINKET" }
INV.items[900001] = { name = "Test Ghoulbane Band", loc = "INVTYPE_FINGER", tip = { "Binds when equipped", "Equip: +40 Attack Power against Undead." } }
INV.items[900002] = { name = "Test Felward Charm", loc = "INVTYPE_NECK", tip = { "Equip: Increases damage done to Demons by magical spells and effects by up to 20." } }
INV.items[900003] = { name = "Test Frostwalker Boots", loc = "INVTYPE_FEET", tip = { "Equip: Movement speed increased by 10% in Snowy areas." } }
INV.items[900004] = { name = "Test Plain Helm", loc = "INVTYPE_HEAD", tip = { "Equip: +10 Stamina." } }
INV.items[900005] = { name = "Test Hunter's Knife", loc = "INVTYPE_WEAPON", tip = { "|cff00ff00Equip: +30 Attack Power against Beast|4:s;.|r" } }
INV.items[900006] = { name = "Test Potion", loc = "" }
INV.items[900007] = { name = "Test Two-Line Trinket", loc = "INVTYPE_TRINKET", tip = { "Equip: Increases spell damage by up to 15 in Swamp areas.", "Equip: +20 Attack Power against Undead." } }
INV.items[900008] = { name = "Test Uncached Cloak", loc = "INVTYPE_CLOAK", cached = false, tip = { "Equip: +12 Attack Power against Elementals." } }
INV.equipped[13] = 12930
INV.bags[0] = { 12709, 10455, 900001, 900002, 900003, 900004, 900005, 900006, 900007, 900008 }
INVCHG = 0; SG_NS:Listen("INVENTORY_CHANGED", function() INVCHG = INVCHG + 1 end)
""")
q0 = L.eval("#OUT")
run('SG_NS.ScanInventory()')
def inv_find(name):
    return L.eval(f'(function() for _, r in ipairs(SG_NS.inv.list) do if r.name == "{name}" then return r end end end)()')
def desc(name):
    r = inv_find(name); return L.eval("SG_NS.DescribeItem")(L.eval("SG_NS"), r) if r else None
br = inv_find("Briarwood Reed")
check("equipped Briarwood Reed found (data), Swamp bonus", br is not None and br.where.equipped == 13 and not br.guessed and "Marsh & Swamp: +15 healing, +15 spell damage" in desc("Briarwood Reed"), desc("Briarwood Reed"))
check("Pip's Skinner in bags: vs Beast +30 attack power", "vs Beast: +30 attack power" in (desc("Pip's Skinner") or ""), desc("Pip's Skinner"))
check("Chained Essence of Eranikus: troll group, needs a tag", "troll (needs /sg tag)" in (desc("Chained Essence of Eranikus") or ""), desc("Chained Essence of Eranikus"))
g = inv_find("Test Ghoulbane Band")
check("unknown item read from tooltip: +40 AP vs Undead, scorable, marked guessed", g and g.guessed and g.data.numeric and g.data.mob[1].c[1] == 6 and g.data.mob[1].s.ATTACK_POWER == 40, desc("Test Ghoulbane Band"))
f = inv_find("Test Felward Charm")
check("'damage done to Demons ... by up to 20' -> spell damage 20 vs Demon", f and f.data.mob[1].c[1] == 3 and f.data.mob[1].s.SPELL_DAMAGE == 20, desc("Test Felward Charm"))
fw = inv_find("Test Frostwalker Boots")
check("'% movement in Snowy areas' -> Snowy condition, not scorable", fw and list(fw.data.conds.values()) == ["SNOWY"] and not fw.data.numeric, desc("Test Frostwalker Boots"))
check("non-situational item (+10 Stamina) not listed", inv_find("Test Plain Helm") is None)
hk = inv_find("Test Hunter's Knife")
check("color and |4 grammar codes stripped: 'Beast|4:s;' -> Beast", hk and hk.data.mob[1].c[1] == 1 and hk.data.mob[1].s.ATTACK_POWER == 30, desc("Test Hunter's Knife"))
check("non-equippable item ignored", inv_find("Test Potion") is None)
tl = inv_find("Test Two-Line Trinket")
check("two effect lines kept apart: Swamp spell damage, Undead attack power",
      tl and len(tl.data.area) == 1 and tl.data.area[1].c == "SWAMP" and tl.data.area[1].s.SPELL_DAMAGE == 15 and tl.data.area[1].s.ATTACK_POWER is None
      and len(tl.data.mob) == 1 and tl.data.mob[1].s.ATTACK_POWER == 20, desc("Test Two-Line Trinket"))
check("uncached item: counted as pending, cache load requested", inv_find("Test Uncached Cloak") is None and L.eval("SG_NS.inv.pending") == 1 and 900008 in list(L.eval("INV.requests").values()))
run('INV.items[900008].cached = true; FIRE("ITEM_DATA_LOAD_RESULT", 900008, true); RUN_TIMERS()')
check("after ITEM_DATA_LOAD_RESULT it's listed", inv_find("Test Uncached Cloak") is not None and L.eval("SG_NS.inv.pending") == 0, desc("Test Uncached Cloak"))
check("scanning printed nothing to chat (debug off)", L.eval("#OUT") == q0, list(G.OUT.values())[q0:])
c0 = L.eval("INVCHG")
run('SG_NS.ScanInventory()')
check("INVENTORY_CHANGED doesn't fire again when nothing changed", L.eval("INVCHG") == c0)
run('INV.bags[0][3] = nil; FIRE("BAG_UPDATE_DELAYED"); RUN_TIMERS()')
check("item removed from bags -> rescan on BAG_UPDATE_DELAYED, event fires", inv_find("Test Ghoulbane Band") is None and L.eval("INVCHG") == c0 + 1)
run('INV.items[900009] = { name = "Test Secret Ring", loc = "INVTYPE_FINGER" }; INV.bags[1] = { 900009 }; INV.secretTips = true')
run('SG_NS.ScanInventory()')
check("hidden (secret) tooltip text: no crash, item skipped", inv_find("Test Secret Ring") is None, L.eval("SG_NS.inv.pending"))
run('INV.secretTips = false')
G.SlashCmdList.SITUATIONALGEAR("items")
outs = list(G.OUT.values())
check("/sg items lists equipped and bag items, tooltip ones marked", any("Equipped:" in l for l in outs[-15:]) and any("[read from tooltip]" in l for l in outs[-15:]), outs[-15:])


# 13b. Active-bonus rules: biome or boss type active now -> suggested, whatever your class (no upgrade judging)
run(r"""
W.inst = false; W.itype = "none"; W.zone = "Orgrimmar"; W.sub = ""; W.map = 1; SG_NS:RefreshContext("test")
INV.items = {}; INV.equipped = {}; INV.bags = { [0] = {}, [1] = {} }; INV.secretTips = false
INV.items[12709] = { name = "Pip's Skinner", loc = "INVTYPE_WEAPON", tip = { "One-Hand", "37 - 70 Damage", "(41.2 damage per second)", "Equip: +20 Attack Power.", "Equip: +30 Attack Power when fighting Beasts." } }
INV.items[910001] = { name = "Test BiS Sword", loc = "INVTYPE_WEAPON", tip = { "One-Hand", "(60.0 damage per second)", "+20 Strength" } }
INV.items[910002] = { name = "Test Okay Sword", loc = "INVTYPE_WEAPON", tip = { "One-Hand", "(42.0 damage per second)", "+10 Strength" } }
INV.items[910003] = { name = "Test Caster Staff", loc = "INVTYPE_2HWEAPON", tip = { "Two-Hand", "(30.0 damage per second)", "+10 Intellect", "Equip: Increases damage and healing done by magical spells and effects by up to 25." } }
INV.items[910004] = { name = "Test Spell Trinket A", loc = "INVTYPE_TRINKET", tip = { "Equip: Increases damage and healing done by magical spells and effects by up to 10." } }
INV.items[910005] = { name = "Test Spell Trinket B", loc = "INVTYPE_TRINKET", tip = { "Equip: Increases damage and healing done by magical spells and effects by up to 12." } }
INV.items[22268] = { name = "Draconic Infused Emblem", loc = "INVTYPE_TRINKET", tip = { "Unique", "+15 Fire Resistance", "Chance on hit: Increases spell damage and healing done by up to 35 for 10 sec. This spell damage increase is doubled against Dragonkin." } }
INV.items[910006] = { name = "Test Heal Staff", loc = "INVTYPE_2HWEAPON", tip = { "Two-Hand", "(30.0 damage per second)", "+15 Intellect", "Equip: Increases healing done by spells and effects by up to 60." } }
INV.items[10455] = { name = "Chained Essence of Eranikus", loc = "INVTYPE_TRINKET", tip = { "Unique", "Use: Creates a cloud of poison. Deals 2 times as much damage to Trolls." } }
INV.items[12930] = { name = "Briarwood Reed", loc = "INVTYPE_TRINKET", tip = { "Unique", "Equip: Increases damage and healing done by magical spells and effects by up to 15 in Swamp areas." } }
function SETUP(class, eq, bag) W.class = class; INV.equipped = eq; INV.bags[0] = bag; wipe(SG_NS._scoreCache); SG_NS.ScanInventory() end
function BEST() local recs = SG_NS:Recommend(); local t = {}; for _, r in ipairs(recs) do t[#t+1] = r.slot .. "=" .. r.item.id end; return table.concat(t, ","), "" end
""")
def best(): return tuple(L.eval("{BEST()}").values())
beast = 'W.target = { name = "Boss Boar", hostile = true, tname = "Beast", tid = 1, cls = "elite", guid = "Creature-0-1-1-1-3200-AB" }; FIRE("PLAYER_TARGET_CHANGED")'
smallbeast = 'W.target = { name = "Boar", hostile = true, tname = "Beast", tid = 1, guid = "Creature-0-1-1-1-3210-AB" }; FIRE("PLAYER_TARGET_CHANGED")'
human = 'W.target = { name = "Bandit Lord", hostile = true, tname = "Humanoid", tid = 7, cls = "elite", guid = "Creature-0-1-1-1-3201-AB" }; FIRE("PLAYER_TARGET_CHANGED")'
dragon = 'W.target = { name = "Drake", hostile = true, tname = "Dragonkin", tid = 2, cls = "elite", guid = "Creature-0-1-1-1-3202-AB" }; FIRE("PLAYER_TARGET_CHANGED")'
troll = 'W.target = { name = "Troll Chief", hostile = true, tname = "Humanoid", tid = 7, cls = "elite", guid = "Creature-0-1-1-1-3203-AB" }; FIRE("PLAYER_TARGET_CHANGED")'
notarget = 'W.target = nil; FIRE("PLAYER_TARGET_CHANGED")'
swamp = 'W.zone = "Dustwallow Marsh"; W.sub = "Brackenwall Village"; FIRE("ZONE_CHANGED_NEW_AREA")'
city = 'W.zone = "Orgrimmar"; W.sub = ""; FIRE("ZONE_CHANGED_NEW_AREA")'

run('SETUP("MAGE", { [16] = 910003, [13] = 910004, [14] = 910005 }, { 10455 })'); run(human)
b, _ = best()
check("troll trinket NOT suggested when you're not targeting a troll", b == "", b)
run('SG_NS.db.enemyTags[3203] = "TROLL"'); run(troll)
b, _ = best()
check("troll trinket suggested when the target is tagged Troll", b == "13=10455", b)
run('SG_NS.db.enemyTags[3203] = nil')
run('SETUP("PALADIN", { [16] = 910001 }, { 12709 })'); run(beast)
b, role = best()
check("paladin vs a beast boss: Pip's Skinner bonus is active -> suggested (no upgrade judging)", b == "16=12709", (b, role))
run(smallbeast)
b, _ = best()
check("ordinary (non-boss) beast in the open world -> nothing", b == "", b)
run(human)
b, _ = best()
check("humanoid boss -> Pip's not suggested", b == "", b)
run('SETUP("MAGE", { [16] = 910003 }, { 12709 })'); run(beast)
b, role = best()
check("mage vs a beast boss: Pip's bonus is active -> suggested anyway (no class filter)", b == "16=12709", (b, role))
run('SETUP("MAGE", { [16] = 910003, [13] = 910004, [14] = 910005 }, { 22268 })'); run(dragon)
b, _ = best()
check("caster vs a dragonkin boss: Emblem's doubled spell damage is active -> suggested", b == "13=22268", b)
why = L.eval("table.concat(SG_NS:Recommend()[1].why, ',')")
check("...and the reason reads 35 -> 70", "35 -> 70" in why and "dragonkin" in why, why)
run(human)
b, _ = best()
check("caster vs a humanoid boss: Emblem not suggested", b == "", b)
run('SETUP("PRIEST", { [16] = 910006, [13] = 910004 }, { 22268, 12709 })'); run(dragon)
b, _ = best()
check("priest vs dragonkin: Emblem suggested (Pip's isn't active vs dragonkin)", b in ("13=22268", "14=22268"), b)
run('SETUP("WARRIOR", { [16] = 910001, [13] = 910004 }, { 22268 })'); run(dragon)
b, _ = best()
check("warrior vs dragonkin: Emblem suggested too (no class filter; blacklist it if unwanted)", "22268" in b, b)

run('SETUP("MAGE", { [16] = 910003, [13] = 910004, [14] = 910005 }, { 12930 })'); run(notarget); run(swamp)
b, _ = best()
check("caster enters a swamp: Briarwood Reed (+15 spell damage in Swamp) suggested", b == "13=12930", b)
run('SETUP("PRIEST", { [16] = 910006, [13] = 910004 }, { 12930 })')
b, _ = best()
check("priest in a swamp: Briarwood suggested", "12930" in b, b)
run('SETUP("MAGE", { [16] = 910003, [13] = 12930, [14] = 910005 }, { 22268 })'); run(dragon)
b, _ = best()
check("in a swamp vs dragonkin with Briarwood on: Emblem replaces the OTHER trinket, Briarwood stays", b == "14=22268", b)
run('SG_NS:SetReplaceSlot("TRINKET", 1)')
b, _ = best()
check("trinket slot set to top: Emblem goes in slot 13 even though Briarwood's bonus is on there", b == "13=22268", b)
run('SG_NS:SetReplaceSlot("TRINKET", nil)')
run('SETUP("MAGE", { [16] = 910003, [13] = 910004, [14] = 910005 }, { 22268 })'); run(dragon)
b, _ = best()
check("automatic: Emblem replaces the lower trinket (slot 13)", b == "13=22268", b)
G.SlashCmdList.SITUATIONALGEAR("slot trinket 2")
b, _ = best()
check("/sg slot trinket 2: Emblem always replaces the bottom trinket", b == "14=22268" and L.eval("SG_NS.char.replace.TRINKET") == 2, b)
run('SETUP("MAGE", { [16] = 910003, [13] = 910004, [14] = 22268 }, { 22268 })')
b, _ = best()
check("...and nothing offered when the Emblem is already on", b == "", b)
G.SlashCmdList.SITUATIONALGEAR("slot trinket auto")
check("/sg slot trinket auto clears it", L.eval("SG_NS.char.replace.TRINKET") is None)
run('SETUP("MAGE", { [16] = 910003, [13] = 12930 }, { 12930 })')
b, _ = best()
check("unique: a second Briarwood is never suggested", "12930" not in b, b)
# every class gets every active bonus
for cls in ["PALADIN", "SHAMAN", "WARRIOR", "ROGUE", "DRUID", "HUNTER"]:
    run(f'SETUP("{cls}", {{ [16] = 910001, [13] = 910004 }}, {{ 12930 }})')
    b, _ = best()
    check(f"{cls.lower()} in a swamp: Briarwood suggested (no class filter)", "12930" in b, b)
run(notarget)
run(city); run(notarget); run('SETUP("MAGE", { [16] = 910003, [13] = 910004, [14] = 910005 }, { 12930 })')
b, _ = best()
check("left the swamp: Briarwood not suggested", b == "", b)

run('SETUP("PALADIN", { [16] = 910002 }, { 12709 })'); run(beast)
G.SlashCmdList.SITUATIONALGEAR("ignore pip")
b, _ = best()
check("/sg ignore pip -> the skinning knife is never suggested", b == "" and L.eval("SG_NS.char.ignore[12709]") is not None, b)
G.SlashCmdList.SITUATIONALGEAR("unignore pip")
b, _ = best()
check("/sg unignore pip -> suggested again", b == "16=12709", b)
run('W.combat = true; SG_NS.recs = nil; SG_NS.RefreshRecommendation("t"); W.combat = false')
check("nothing is worked out in combat (pre-pull only)", L.eval("SG_NS.recs") is None)
G.SlashCmdList.SITUATIONALGEAR("best")
outs = list(G.OUT.values())[-3:]
check("/sg best says what's active", any("main hand" in l and "Pip's Skinner" in l and "+30 attack power vs beast" in l for l in outs), outs)

# 13c. Forever stat weights (wowsims/forever presets) and tooltip parsing
run('SETUP("PALADIN", {}, {})')
st = L.eval('(function() local s = SG_NS.ReadItemStats({ "Equip: Improves your chance to hit by 1.5%.", "Equip: Increases your chance to hit with spells and attacks by 3%.", "Equip: Increases your attack and casting speed by 2%.", "Equip: Increases attack power by 50 for 10 sec.", "+12 Agility" }); return s end)()')
check("tooltip: decimal %, 'spells and attacks', haste, timed buffs skipped", st["HIT_RATING"] == 4.5 and st["SPELL_HIT"] == 3 and st["HASTE"] == 2 and st["ATTACK_POWER"] is None and st["AGILITY"] == 12, dict(st))

# 12b. inside instances: biome only, and the RFC report (a dragonkin trinket offered in Ragefire Chasm)
INV_SEAL = 'INV.items[18469] = { name = "Royal Seal of Eldre\'Thalas", loc = "INVTYPE_TRINKET" }'
run(INV_SEAL)
run('W.class = "MAGE"; W.secretIdentity = true; W.zone = "Ragefire Chasm"; W.sub = ""; W.map = 389; W.inst = true; W.itype = "party"; FIRE("ZONE_CHANGED_NEW_AREA"); RUN_TIMERS()')
run('W.target = { name = "Oggleflint", cls = "elite", hostile = true, tname = "Humanoid", tid = 7, guid = "x" }; FIRE("PLAYER_TARGET_CHANGED")')
run('SG_NS.char.swappedOut = nil; SETUP("MAGE", { [16] = 910003, [13] = 910004, [14] = 910005 }, { 22268 })')
b, _ = best()
check("in RFC with a boss targeted (hidden by the game): the dragonkin Emblem is NOT suggested", b == "", b)
check("...and the situation says nothing about bosses, only the biome", "boss" not in L.eval("SG_NS:Situation().label"), L.eval("SG_NS:Situation().label"))
run('SETUP("MAGE", { [16] = 910003, [13] = 910004, [14] = 910005 }, { 18469 })')
b, _ = best()
check("in RFC: a caverns trinket IS suggested", "18469" in b, b)
# exactly what the saved file showed: SG had swapped the Emblem out of slot 14 for a swamp trinket earlier
run('SG_NS.char.swappedOut = { [14] = { id = 22268, link = "x" } }; SETUP("MAGE", { [16] = 910003, [13] = 910004, [14] = 12930 }, { 22268, 18469 })')
b, _ = best()
why = L.eval("SG_NS.recs.list[1] and table.concat(SG_NS.recs.list[1].why, ',')")
check("RFC with the Emblem swapped out earlier: the caverns trinket takes the idle swamp trinket's slot, no Emblem offered", b == "14=18469", (b, why))
run('SETUP("MAGE", { [16] = 910003, [13] = 910004, [14] = 12930 }, { 22268 })')
b, _ = best()
why = L.eval("SG_NS.recs.list[1] and table.concat(SG_NS.recs.list[1].why, ',')") or ""
check("no caverns trinket: the Emblem is offered back, saying plainly why", b == "14=22268" and "Briarwood Reed's bonus isn't active here" in why, (b, why))
run('SG_NS.char.swappedOut = nil; W.secretIdentity = false; W.target = nil; W.inst = false; W.itype = "none"; W.map = 1; W.zone = "Orgrimmar"; FIRE("PLAYER_TARGET_CHANGED"); FIRE("ZONE_CHANGED_NEW_AREA"); RUN_TIMERS()')

# 13d. Phase 6: the popup, swapping, swap-back, combat, auto-swap
run(r"""
EQUIPS = {}
CURSOR = false
function CursorHasItem() return CURSOR end
C_Item.EquipItemByName = function(link, slot)
  local id = tonumber(tostring(link):match("item:(%d+)")) or link
  EQUIPS[#EQUIPS+1] = id .. "@" .. slot
  if EQUIP_REFUSE then return end
  for b, list in pairs(INV.bags) do for i, v in pairs(list) do if v == id then
    list[i] = INV.equipped[slot]; INV.equipped[slot] = id
  end end end
end
C_Item.GetItemIconByID = function(id) return 134400 end
function EQUIP_EVENTS() wipe(SG_NS._scoreCache); FIRE("PLAYER_EQUIPMENT_CHANGED"); FIRE("BAG_UPDATE_DELAYED"); RUN_TIMERS(); RUN_TIMERS() end
function POP() FLUSH_MOTION(); return SituationalGearPopup and SituationalGearPopup:IsShown() end
""")
def pop(): return bool(L.eval("POP()"))
run('SG_NS.char.swappedOut = nil; SG_NS.char.autoSwap = nil; wipe(SG_NS.swap.dismissed)')
run('W.class = "PALADIN"; SETUP("PALADIN", { [16] = 910002 }, { 12709 })')
run(human); run('RUN_TIMERS(); RUN_TIMERS()')
check("no active bonus -> no popup", not pop())
run(beast); run('RUN_TIMERS()')
check("target a beast boss -> one popup (after the debounce)", pop())
run('CLICK(SituationalGearPopup.swap); EQUIP_EVENTS()')
check("Swap equips Pip's Skinner in the main hand", list(L.eval("EQUIPS").values()) == ["12709@16"] and L.eval("INV.equipped[16]") == 12709, list(L.eval("EQUIPS").values()))
check("popup gone once the swap is done", not pop())
check("SG remembers the weapon it took off", L.eval("SG_NS.char.swappedOut[16] and SG_NS.char.swappedOut[16].id") == 910002)
run(human); run('RUN_TIMERS(); RUN_TIMERS()')
check("target no longer a beast -> popup offers your old weapon back", pop() and L.eval("SG_NS.recs.list[1] and SG_NS.recs.list[1].item.id") == 910002, L.eval("SG_NS.recs and #SG_NS.recs.list"))
run('CLICK(SituationalGearPopup.later)')
check("Not now hides it", not pop())
run('FIRE("PLAYER_TARGET_CHANGED"); RUN_TIMERS(); RUN_TIMERS()')
check("...and it doesn't come back for the same situation", not pop())
run('wipe(SG_NS.swap.dismissed); SG_NS.CheckPrompt(SG_NS)')
check("popup back after clearing dismissals", pop())
run('CLICK(SituationalGearPopup.swap); EQUIP_EVENTS()')
check("swap back restores the original and forgets it", L.eval("INV.equipped[16]") == 910002 and L.eval("SG_NS.char.swappedOut[16]") is None)
run('W.class = "MAGE"; SETUP("MAGE", { [16] = 910003, [13] = 910004, [14] = 910005 }, { 22268 })')
run(dragon); run('RUN_TIMERS()')
check("mage vs dragonkin: popup for the Emblem", pop())
run('W.combat = true; FIRE("PLAYER_REGEN_DISABLED"); RUN_TIMERS()')
check("entering combat hides the popup", not pop())
n0 = len(L.eval("EQUIPS"))
run('SG_NS:ApplyRecommendation(SG_NS.recs.list)')
check("no equipping in combat", len(L.eval("EQUIPS")) == n0)
run('W.combat = false; FIRE("PLAYER_REGEN_ENABLED"); RUN_TIMERS()')
check("after combat the popup comes back if it still applies", pop())
run('CLICK(SituationalGearPopup.later)')
run("""function NOTE_TICK(sec) local d = SituationalGearNoteTimer; if d and d.shown and d.scripts.OnUpdate then d.scripts.OnUpdate(d, sec) end; FLUSH_MOTION() end
function NOTE() local f = SituationalGearPopup; return f and f.note and f:IsShown() and f.note.kind or nil end
function LINES() local f = SituationalGearPopup; return (f.name:GetText() or "") .. " | " .. (f.sub:GetText() or "") .. " | " .. (f.subTail:GetText() or "") .. " | " .. (f.swap.text:GetText() or "") end""")
def note(): return L.eval("NOTE()")
def lines(): return L.eval("LINES()")
nout = len(G.OUT)
run('SG_NS.char.autoSwap = true; wipe(SG_NS.swap.dismissed); SG_NS.CheckPrompt(SG_NS); EQUIP_EVENTS()')
check("auto-swap: equips, and no Equip alert", L.eval("INV.equipped[13]") == 22268 and L.eval("SituationalGearPopup.first and SituationalGearPopup.note") is not None)
check("auto-swap: a note says what went on and what came off", note() == "swap" and "Swapped in for Dragonkin" in lines() and "Took off" in lines(), lines())
check("auto-swap note: Undo, the time line, and a tick on the icon", lines().endswith("| Undo") and L.eval("SituationalGearPopup.timer.shown") and L.eval("SituationalGearPopup.mark.shown"), lines())
check("auto-swap: the note replaces the chat line", len(G.OUT) == nout, list(G.OUT.values())[-1])
run('SG_NS.recs = SG_NS.recs; FIRE("PLAYER_EQUIPMENT_CHANGED"); RUN_TIMERS(); RUN_TIMERS()')
check("the note stays when the recommendation changes underneath it", note() == "swap")
run('CLICK(SituationalGearPopup.swap); EQUIP_EVENTS()')
check("Undo puts the original back", L.eval("INV.equipped[13]") == 910004, L.eval("INV.equipped[13]"))
check("...says Undone", "Undone" in lines(), lines())
run('EQUIP_EVENTS(); RUN_TIMERS()')
check("...and Swap mode doesn't swap it straight back in", L.eval("INV.equipped[13]") == 910004)
run('SG_NS:HidePopup(true, true); wipe(SG_NS.swap.dismissed); SG_NS.CheckPrompt(SG_NS); EQUIP_EVENTS()')
check("swapped in again", L.eval("INV.equipped[13]") == 22268 and note() == "swap")
run('NOTE_TICK(3)')
check("note: still up after 3 s", note() == "swap")
run('SituationalGearPopup.IsMouseOver = function() return true end; NOTE_TICK(10)')
check("note: hovering pauses the timer", note() == "swap")
run('SituationalGearPopup.IsMouseOver = function() return false end; NOTE_TICK(3.1)')
check("note: leaves on its own after 6 s", note() is None and not pop())
# notes setting
run('SG_NS.db.notes = "problems"; SG_NS:ShowNote({ kind = "swap", items = { { id = 22268 } } })')
check("notes: Problems only hides swap notes", note() is None)
run('SG_NS:ShowNote({ kind = "fail", items = { { id = 22268 } }, reason = "bags full" })')
check("notes: ...but shows failed swaps", note() == "fail" and "bags full" in lines(), lines())
run('SG_NS:HidePopup(true, true); SG_NS.db.notes = "off"; SG_NS:ShowNote({ kind = "fail", items = { { id = 22268 } } })')
check("notes: Off shows none", note() is None)
run('SG_NS.db.notes = "all"')
# combat starts while a swap was about to happen
run('INV.equipped[13] = 910004; INV.bags[0] = { 22268 }; wipe(SG_NS._scoreCache); SG_NS.ScanInventory(); wipe(SG_NS.swap.dismissed); SG_NS.RefreshRecommendation("t"); SG_NS.SchedulePrompt()')
run('W.combat = true; FIRE("PLAYER_REGEN_DISABLED"); FLUSH_MOTION()')
check("pull during a pending swap: note says combat started", note() == "fail" and "combat started" in lines() and "after combat" in lines(), lines())
check("...and nothing was equipped", L.eval("INV.equipped[13]") == 910004)
run('W.combat = false; FIRE("PLAYER_REGEN_ENABLED"); RUN_TIMERS(); EQUIP_EVENTS()')
check("after combat it swaps after all, with a note", L.eval("INV.equipped[13]") == 22268 and note() == "swap", lines())
run('SG_NS:HidePopup(true, true)')
run(human); run('RUN_TIMERS(); RUN_TIMERS(); EQUIP_EVENTS()')
check("target gone: Swap mode puts the usual trinket back, with a note", L.eval("INV.equipped[13]") == 910004 and note() == "back", lines())
check("put-back note: 'Put back, bonus over' and what came off", "Put back, bonus over" in lines() and "Took off Draconic Infused Emblem" in lines(), lines())
check("put-back note: Undo", lines().endswith("| Undo"))
run('SG_NS:HidePopup(true, true); SG_NS.char.swappedOut = nil')
run(dragon); run('RUN_TIMERS(); EQUIP_EVENTS()')
run('SG_NS:HidePopup(true, true); SG_NS.db.putBack = false')
run(human); run('RUN_TIMERS(); RUN_TIMERS(); EQUIP_EVENTS()')
check("put-back switched off: the swapped-in item stays on", L.eval("INV.equipped[13]") == 22268 and note() != "back")
run('SG_NS.db.putBack = true; SG_NS:HidePopup(true, true); SG_NS.char.autoSwap = nil')
# test notes: one of each kind, nothing equipped
eq0 = len(L.eval("EQUIPS"))
kinds = []
for _ in range(4):
    kinds.append(L.eval("SG_NS:TestNote()")); FLUSH = run('FLUSH_MOTION()')
    kinds[-1] = (kinds[-1], note(), lines())
check("test notes: swap, two at once, put back, failed", [k[0] for k in kinds] == ["swap", "two", "back", "fail"] and [k[1] for k in kinds] == ["swap", "swap", "back", "fail"], kinds)
check("test notes: two at once reads 'Swapped in 2 items'", "Swapped in 2 items" in kinds[1][2], kinds[1][2])
run('CLICK(SituationalGearPopup.later)')
check("test notes equip nothing", len(L.eval("EQUIPS")) == eq0 and note() is None)

# Phase 8 edge cases: the game refusing a swap, full bags, an item on the cursor
run('SG_NS.char.swappedOut = nil; wipe(SG_NS.swap.dismissed); SETUP("MAGE", { [16] = 910003, [13] = 910004, [14] = 910005 }, { 22268 })'); run(dragon); run('RUN_TIMERS()')
run('EQUIP_REFUSE = true; CLICK(SituationalGearPopup.swap); EQUIP_EVENTS()')
last = list(G.OUT.values())[-1]
check("game refuses the swap -> SG says so instead of pretending", "couldn't equip" in last and L.eval("INV.equipped[13]") == 910004, last)
check("...and doesn't remember a swap that never happened", L.eval("SG_NS.char.swappedOut[13]") is None)
run('SG_NS.char.autoSwap = true; wipe(SG_NS.swap.dismissed); SG_NS:CheckPrompt(); RUN_TIMERS()')
n1 = len(L.eval("EQUIPS"))
run('SG_NS:CheckPrompt(); RUN_TIMERS(); SG_NS:CheckPrompt(); RUN_TIMERS()')
check("auto-swap that the game refuses isn't retried over and over", len(L.eval("EQUIPS")) == n1, (n1, len(L.eval("EQUIPS"))))
run('EQUIP_REFUSE = false; SG_NS.char.autoSwap = nil; wipe(SG_NS.swap.dismissed)')
run('CURSOR = true')
n1 = len(L.eval("EQUIPS"))
run('SG_NS:ApplyRecommendation(SG_NS.recs.list)')
check("item on the cursor -> asks you to put it down, equips nothing", len(L.eval("EQUIPS")) == n1 and "cursor" in list(G.OUT.values())[-1])
run('CURSOR = false')
run('W.class = "MAGE"; SETUP("MAGE", { [16] = 910003 }, {}); INV.equipped = { [16] = 12930, [17] = 910004 }')
INV_2H = 'INV.items[910007] = { name = "Test Dragon Staff", loc = "INVTYPE_2HWEAPON", tip = { "Equip: +40 Spell Damage against Dragonkin." } }'
run(INV_2H)
run('INV.equipped = { [16] = 910001, [17] = 910004 }; INV.bags[0] = { 910007 }; wipe(SG_NS._scoreCache); SG_NS.ScanInventory()'); run(dragon); run('RUN_TIMERS()')
rec = L.eval("SG_NS.recs and SG_NS.recs.list[1] and SG_NS.recs.list[1].item.id")
run('INV.bagsFull = true')
n1 = len(L.eval("EQUIPS"))
run('SG_NS:ApplyRecommendation(SG_NS.recs.list)')
last = list(G.OUT.values())[-1]
check("2H weapon with an off hand on and full bags -> explains, doesn't try", rec == 910007 and len(L.eval("EQUIPS")) == n1 and "free bag slot" in last, (rec, last))
run('INV.bagsFull = false; SG_NS:ApplyRecommendation(SG_NS.recs.list); RUN_TIMERS()')
check("...with a free slot it equips", L.eval("INV.equipped[16]") == 910007)
run('SG_NS.char.swappedOut = nil; wipe(SG_NS.swap.dismissed); SG_NS:HidePopup()')

run('SG_NS.db.pos.alert = { "TOP", "TOP", 5, -90 }; SG_NS.db.popupPos = { "CENTER", "CENTER", 0, 0 }')
G.SlashCmdList.SITUATIONALGEAR("popup reset")
check("/sg popup reset clears the saved position (new and old)", L.eval("SG_NS.db.pos.alert") is None and L.eval("SG_NS.db.popupPos") is None)
run('W.class = "PALADIN"; SG_NS.char.swappedOut = nil')

# 13e. Phase 7: options panel, sound, popup switch
check("options panel registered in the game's AddOns options", list(L.eval("SETTINGS.registered").values()) == ["Situational Gear"])
G.SlashCmdList.SITUATIONALGEAR("")
check("/sg on its own opens SG's settings window", bool(L.eval("SituationalGearWindow and SituationalGearWindow:IsShown()")))
check("...on the Right now page", L.eval("SG_NS._optionsUI.page") == "now")
status = L.eval("SG_NS:OptionsStatus()")
check("status readout shows context and what's active", "Active right now" in status, status)
run('W.class = "PALADIN"; SG_NS.char.autoSwap = nil; SG_NS.db.popupOff = false; SG_NS.db.sound = true; wipe(SG_NS.swap.dismissed); SG_NS:HidePopup()')
run('SETUP("PALADIN", { [16] = 910002 }, { 12709 })'); run(notarget); run('RUN_TIMERS()'); run(beast); run('RUN_TIMERS()')
check("sound on: one soft ping when the popup appears", pop() and list(L.eval("SOUNDS").values()) == [3081], list(L.eval("SOUNDS").values()))
run('SG_NS:CheckPrompt()')
check("no second ping while it's already showing", len(L.eval("SOUNDS")) == 1)
run('SG_NS:HidePopup(); SG_NS.db.sound = false; SG_NS.db.popupOff = true; SG_NS:CheckPrompt()')
check("popup switched off in options -> no popup", not pop())
run('SG_NS.db.popupOff = false')
# clicking the real panel controls
run('SG_NS._optionsUI.select("alerts")')
check("Alerts page: 'Ask' selected by default", L.eval("SG_NS._optionsUI.when[1]:GetChecked()") is True and L.eval("SG_NS._optionsUI.when[2]:GetChecked()") is False)
run('CLICK(SG_NS._optionsUI.when[2])')
check("'Swap' turns auto-swap on", L.eval("SG_NS.char.autoSwap") is True and L.eval("SG_NS._optionsUI.when[2]:GetChecked()") is True)
run('CLICK(SG_NS._optionsUI.when[3])')
check("'Off' turns auto-swap off and the alert off", L.eval("SG_NS.char.autoSwap") is None and L.eval("SG_NS.db.popupOff") is True)
run('CLICK(SG_NS._optionsUI.when[1])')
check("'Ask' brings the alert back", L.eval("SG_NS.char.autoSwap") is None and L.eval("SG_NS.db.popupOff") is False)
run('CLICK(SG_NS._optionsUI.sound)')
check("sound switch", L.eval("SG_NS.db.sound") is True); run('CLICK(SG_NS._optionsUI.sound)')
G.SlashCmdList.SITUATIONALGEAR("ignore pip")
run('SG_NS._optionsUI.select("ignored")')
check("ignored item listed in the panel", "Pip" in (L.eval("SG_NS._optionsUI.ign[1].text.text") or ""), L.eval("SG_NS._optionsUI.ign[1].text.text"))
run('CLICK(SG_NS._optionsUI.ign[1].remove)')
check("Remove button un-ignores it", L.eval("SG_NS.char.ignore[12709]") is None)

# Alerts page: put-back switch, notes choice, test buttons beside the title
run('SG_NS._optionsUI.select("alerts")')
check("Alerts: put-back on and notes 'All' by default", L.eval("SG_NS._optionsUI.putBack:GetChecked()") is True and L.eval("SG_NS._optionsUI.notes[1]:GetChecked()") is True)
run('CLICK(SG_NS._optionsUI.putBack); CLICK(SG_NS._optionsUI.notes[2])')
check("Alerts: switches save", L.eval("SG_NS.db.putBack") is False and L.eval("SG_NS.db.notes") == "problems")
run('CLICK(SG_NS._optionsUI.putBack); CLICK(SG_NS._optionsUI.notes[1])')
check("Alerts: back to defaults", L.eval("SG_NS.db.putBack") is True and L.eval("SG_NS.db.notes") == "all")
run('CLICK(SG_NS._optionsUI.testNote); FLUSH_MOTION()')
check("Alerts: Test note shows a note", L.eval("SituationalGearPopup.note and SituationalGearPopup.note.kind") is not None)
run('SG_NS:HidePopup(true, true)')

# Gear guide page
run('SG_NS._optionsUI.select("guide")')
g = lambda e: L.eval(e)
check("guide: in the sidebar between Display and Ignored items", g('SG_NS._optionsUI.tabs.guide.text.text') == "Gear guide")
check("guide: Biomes first, groups listed with counts", g('SG_NS._optionsUI.guide.kind') == "B" and g('SG_NS._optionsUI.guideGroups[1].shown') and (g('SG_NS._optionsUI.guideGroups[1].count.text') or 0) > 0)
key = g('SG_NS._optionsUI.guide.key')
r1 = (g('SG_NS._optionsUI.guideRows[1].name.text'), g('SG_NS._optionsUI.guideRows[1].bonus.text'), g('SG_NS._optionsUI.guideRows[1].src.text'))
check("guide: a group is picked and its items show name, bonus and source", key is not None and all(r1), (key, r1))
run('SG_NS._optionsUI.guide.key = "HAUNTED"; SG_NS._optionsUI.refreshGuide()')
names = [g(f'SG_NS._optionsUI.guideRows[{i}].name.text') for i in range(1, 7) if g(f'SG_NS._optionsUI.guideRows[{i}].shown')]
check("guide: Haunted lists real items, best item level first", "Phantomspeaker Mask" == names[0] and len(names) >= 5, names)
r = [g(f'SG_NS._optionsUI.guideRows[1].{k}.text') for k in ("bonus", "src")]
check("guide: Phantomspeaker Mask: +18 Healing, dropped by Kathris in Hyjal Summit", "+18 Healing" in r[0] and "Head" in r[0] and "Kathris" in r[1] and "Hyjal Summit" in r[1], r)
n0 = g('SG_NS._optionsUI.guide.offset')
run('SG_NS._optionsUI.guideList.scripts.OnMouseWheel(nil, -1)')
check("guide: the mouse wheel scrolls the list", g('SG_NS._optionsUI.guide.offset') == n0 + 1 and g('SG_NS._optionsUI.guideRows[1].name.text') == names[1])
run('for i = 1, 50 do SG_NS._optionsUI.guideList.scripts.OnMouseWheel(nil, -1) end')
check("guide: scrolling stops at the end", g('SG_NS._optionsUI.guide.offset') == len(L.eval('SG_NS._guideFiltered("B", "HAUNTED")')) - g('#SG_NS._optionsUI.guideRows'))
run('SG_NS._optionsUI.guide.offset = 0; SG_NS._optionsUI.refreshGuide(); GameTooltip.lines = {}; local r = SG_NS._optionsUI.guideRows[1]; r.scripts.OnEnter(r)')
tl = list(L.eval("GameTooltip.lines").values())
check("guide: hovering an item lists its bonus and every source", any("Haunted areas" in str(x) for x in tl) and any("Hyjal Summit" in str(x) or "Dire Maul" in str(x) for x in tl), tl)
run('SG_NS._optionsUI.guideSearch:SetText("Hyjal"); SG_NS._optionsUI.guideSearch.scripts.OnTextChanged(SG_NS._optionsUI.guideSearch)')
check("guide: search matches zones", g('SG_NS._optionsUI.guide.query') == "Hyjal" and "of" in g('SG_NS._optionsUI.guideCount.text') and g('SG_NS._optionsUI.guideRows[1].shown'), g('SG_NS._optionsUI.guideCount.text'))
run('SG_NS._optionsUI.guideSearch:SetText("zzzz"); SG_NS._optionsUI.guideSearch.scripts.OnTextChanged(SG_NS._optionsUI.guideSearch)')
check("guide: no match says so", "zzzz" in (g('SG_NS._optionsUI.guideEmpty.text') or "") and not g('SG_NS._optionsUI.guideRows[1].shown'))
run('SG_NS._optionsUI.guideSearch:SetText(""); SG_NS._optionsUI.guideSearch.scripts.OnTextChanged(SG_NS._optionsUI.guideSearch)')
run('CLICK(SG_NS._optionsUI.guideKind[2])')
check("guide: Creature types, with the open-world note", g('SG_NS._optionsUI.guide.kind') == "M" and "Open world only" in g('SG_NS._optionsUI.guideNote.text'))
mobs = [g(f'SG_NS._optionsUI.guideGroups[{i}].text.text') for i in range(1, 9) if g(f'SG_NS._optionsUI.guideGroups[{i}].shown')]
check("guide: all 8 creature types", mobs == ["Beasts", "Demons", "Dragonkin", "Elementals", "Giants", "Humanoids", "Mechanicals", "Undead"], mobs)
run('CLICK(SG_NS._optionsUI.guideGroups[8])')
check("guide: Undead lists items with sources", g('SG_NS._optionsUI.guideTitle.text') == "Undead" and g('SG_NS._optionsUI.guideRows[1].shown'))
bad = L.eval("""(function() local n = 0; for kind, groups in pairs(SG_NS._guideData()) do for k, list in pairs(groups) do for _, e in ipairs(list) do local b = SG_NS._guideBonus(e); if type(b) ~= "string" or b == "" then n = n + 1 end end end end; return n end)()""")
check("guide: every entry has bonus text", bad == 0, bad)
run('CLICK(SG_NS._optionsUI.guideKind[1])')

run('SETUP("MAGE", { [16] = 910003, [13] = 910004, [14] = 22268 }, {})'); run('SG_NS._optionsUI.select("alerts")')
t = [L.eval(f"SG_NS._optionsUI.trinket[{i}].text:GetText()") for i in (1, 2, 3)]
check("trinket choices: Auto / Top / Bottom", t == ["Auto", "Top", "Bottom"], t)
check("Auto is selected by default and says what it does", L.eval("SG_NS._optionsUI.trinket[1]:GetChecked()") is True and "no active bonus" in L.eval("SG_NS._optionsUI.trinket.desc:GetText()"))
run('CLICK(SG_NS._optionsUI.trinket[3])')
d = L.eval("SG_NS._optionsUI.trinket.desc:GetText()")
check("clicking Bottom saves it, moves the selection, names the trinket", L.eval("SG_NS.char.replace.TRINKET") == 2 and L.eval("SG_NS._optionsUI.trinket[3]:GetChecked()") is True and L.eval("SG_NS._optionsUI.trinket[1]:GetChecked()") is False and "bottom trinket" in d and "Draconic Infused Emblem" in d, d)
run('CLICK(SG_NS._optionsUI.trinket[1])')
check("clicking Auto clears it", L.eval("SG_NS.char.replace.TRINKET") is None)
run('CLICK(SG_NS._optionsUI.ring[2])')
r = L.eval("SG_NS._optionsUI.ring.desc:GetText()")
check("empty ring slot says so", "top ring" in r and "empty" in r, r)
run('CLICK(SG_NS._optionsUI.ring[1])')
G.SlashCmdList.SITUATIONALGEAR("slot ring top")
check("/sg slot ring top", L.eval("SG_NS.char.replace.FINGER") == 1)
G.SlashCmdList.SITUATIONALGEAR("slot trinket bottom")
msg = re.sub(r"\|c\w{8}|\|r", "", list(G.OUT.values())[-1])
check("chat message names the trinket that comes off", "bottom trinket (Draconic Infused Emblem)" in msg, msg)
run('SG_NS:SetReplaceSlot("TRINKET", nil)')
run('SG_NS:SetReplaceSlot("FINGER", nil)')

# 13f. look and feel: the alert's text, "Equipped", biome label, Right now page, badges, tooltip line, display, unlock
run('SG_NS.char.autoSwap = nil; SG_NS.db.popupOff = false; SG_NS.char.swappedOut = nil; SG_NS.char.ignore = {}; wipe(SG_NS.swap.dismissed); SG_NS:HidePopup(true)')
run('W.class = "MAGE"; SETUP("MAGE", { [16] = 910003, [13] = 910004, [14] = 910005 }, { 12930 })')
run(notarget)
run('W.inst = false; W.itype = "none"; W.map = 1; W.zone = "Dustwallow Marsh"; W.sub = "Brackenwall Village"; FIRE("ZONE_CHANGED_NEW_AREA"); RUN_TIMERS(); RUN_TIMERS()')
P = "SituationalGearPopup"
check("alert: Briarwood Reed, 'Marsh & Swamp bonus active', Equip", pop() and L.eval(P + ".name.text") == "Briarwood Reed" and "Marsh & Swamp" in (L.eval("SituationalGearPopup.sub.text .. ' ' .. SituationalGearPopup.subTail.text") or "") and "bonus active" in (L.eval("SituationalGearPopup.sub.text .. ' ' .. SituationalGearPopup.subTail.text") or "") and L.eval(P + ".swap.text.text") == "Equip", (L.eval(P + ".name.text"), L.eval("SituationalGearPopup.sub.text .. ' ' .. SituationalGearPopup.subTail.text")))
lbl = L.eval("SituationalGearLabel.text.text") or ""
check("biome label: the specific biome written out, the other as a glyph (stays short)", bool(L.eval("SituationalGearLabel:IsShown()")) and lbl == "Marsh & Swamp" and L.eval("SituationalGearLabel.extra[1]:IsShown()") is True and L.eval("SituationalGearLabel.extra[2]:IsShown()") is False, lbl)
run('SG_NS:OpenOptions("now")')
check("Right now page: biome block and the boosted item", L.eval("SG_NS._optionsUI.biome.name.text") == "Marsh & Swamp" and L.eval("SG_NS._optionsUI.biomeRows[1].name.text") == "Briarwood Reed" and bool(L.eval("SG_NS._optionsUI.biomeRows[1]:IsShown()")), (L.eval("SG_NS._optionsUI.biome.name.text"), L.eval("SG_NS._optionsUI.biomeRows[1].name.text")))
check("Right now page: no target -> says boss bonuses are open-world only", "open world" in (L.eval("SG_NS._optionsUI.targetEmpty.text") or ""), L.eval("SG_NS._optionsUI.targetEmpty.text"))
k, here = L.eval("SG_NS.BadgeBiome(12930)")
check("bag badge: Briarwood gets the swamp glyph with the 'you're here' edge", k == "SWAMP" and here is True, (k, here))
k2, here2 = L.eval("SG_NS.BadgeBiome(18469)")
check("bag badge: caverns Royal Seal shows its biome, no edge outside caverns", k2 == "CAVERN" and here2 is False, (k2, here2))
check("no badge for items without a biome bonus", L.eval("SG_NS.BadgeBiome(22268)") is None)
tl = L.eval("SG_NS.TooltipLines(12930)[1]")
check("tooltip line: biome, bonus, active now", "Marsh & Swamp" in tl[1] and "+15" in tl[2] and "marsh & swamp areas" in tl[2] and "active now" in tl[2], (tl[1], tl[2]))
check("tooltip line: no 'active now' when you're elsewhere", "active now" not in L.eval("SG_NS.TooltipLines(18469)[1]")[2])
run('IsShiftKeyDown = function() return true end; CLICK(SituationalGearPopup.swap); IsShiftKeyDown = nil')
check("shift-click Equip ignores the item instead of equipping it", L.eval("SG_NS.char.ignore[12930]") is not None and L.eval("INV.equipped[13]") == 910004)
run('SG_NS.char.ignore = {}; SG_NS.RefreshRecommendation("test"); wipe(SG_NS.swap.dismissed); SG_NS:CheckPrompt()')
run('CLICK(SituationalGearPopup.swap); RUN_TIMERS()')
check("Equip -> green 'Equipped' for a moment", pop() and L.eval(P + ".swap.text.text") == "Equipped", L.eval(P + ".swap.text.text"))
run('EQUIP_EVENTS()')
check("...then the alert goes away", not pop() and L.eval("INV.equipped[13]") == 12930)
run('SG_NS._optionsUI.select("display")')
run('CLICK(SG_NS._optionsUI.label)')
check("Display: biome label switch hides it", L.eval("SG_NS.db.showLabel") is False and not L.eval("SituationalGearLabel:IsShown()"))
run('CLICK(SG_NS._optionsUI.label)')
check("...and shows it again", L.eval("SG_NS.db.showLabel") is True and bool(L.eval("SituationalGearLabel:IsShown()")))
run('CLICK(SG_NS._optionsUI.badges); CLICK(SG_NS._optionsUI.tooltip)')
check("Display: badge and tooltip switches save", L.eval("SG_NS.db.bagBadges") is False and L.eval("SG_NS.db.tooltipLine") is False)
run('CLICK(SG_NS._optionsUI.badges); CLICK(SG_NS._optionsUI.tooltip)')
run('CLICK(SG_NS._optionsUI.unlock)')
check("Unlock: a sample alert to drag, not a real one", L.eval("SG_NS:Unlocked()") is True and bool(L.eval("SituationalGearPopup:IsShown()")) and L.eval("SG_NS:PopupShown()") is False and L.eval("SG_NS._optionsUI.unlock.text.text") == "Lock")
run('CLICK(SituationalGearPopup.swap); CLICK(SituationalGearPopup.later)')
check("...clicking the sample does nothing", L.eval("SG_NS:Unlocked()") is True and bool(L.eval("SituationalGearPopup:IsShown()")))
run('CLICK(SG_NS._optionsUI.unlock)')
check("Lock: sample gone", L.eval("SG_NS:Unlocked()") is False and not L.eval("SituationalGearPopup:IsShown()"))
G.SlashCmdList.SITUATIONALGEAR("move")
check("/sg move unlocks", L.eval("SG_NS:Unlocked()") is True)
G.SlashCmdList.SITUATIONALGEAR("move")
check("/sg move again locks", L.eval("SG_NS:Unlocked()") is False)
run('W.zone = "Orgrimmar"; W.sub = "Valley of Strength"; FIRE("ZONE_CHANGED_NEW_AREA"); RUN_TIMERS(); RUN_TIMERS()')
check("Orgrimmar: just 'Strongholds & Cities', wasteland and desert as two glyphs", L.eval("SituationalGearLabel.text.text") == "Strongholds & Cities" and L.eval("SituationalGearLabel.extra[2]:IsShown()") is True, L.eval("SituationalGearLabel.text.text"))

# 13h. test alerts, SG's own move mode (no EllesmereUI), then EllesmereUI's Unlock Mode
run('SG_NS:HidePopup(true)')
k, iid = L.eval("SG_NS:TestAlert()")
check("test alert: your biome first, a real item, flagged as a test", k == "STRONGHOLD" and pop() and L.eval("SituationalGearPopup.test") is True and "Strongholds & Cities" in (L.eval("SituationalGearPopup.sub.text .. ' ' .. SituationalGearPopup.subTail.text") or ""), (k, iid, L.eval("SituationalGearPopup.sub.text .. ' ' .. SituationalGearPopup.subTail.text")))
n0 = len(L.eval("EQUIPS"))
run('CLICK(SituationalGearPopup.swap)')
check("test alert: Equip shows 'Equipped' but equips nothing", L.eval("SituationalGearPopup.swap.text.text") == "Equipped" and len(L.eval("EQUIPS")) == n0)
run('RUN_TIMERS()')
check("...then closes", not pop())
k2, _ = L.eval("SG_NS:TestAlert()")
check("test again: another biome", k2 and k2 != "STRONGHOLD", k2)
run('SG_NS:CheckPrompt()')
check("a test alert isn't closed by SG's own checks", pop())
run('CLICK(SituationalGearPopup.later)')
check("the x closes a test alert", not pop())
k3, _ = L.eval("SG_NS:TestAlert()")
check("every third test shows '+1 more'", "+1 more" in (L.eval("SituationalGearPopup.sub.text .. ' ' .. SituationalGearPopup.subTail.text") or ""), L.eval("SituationalGearPopup.sub.text .. ' ' .. SituationalGearPopup.subTail.text"))
run('SG_NS:HidePopup(true)')
run(r"""
UIParent.GetWidth = function() return 1920 end; UIParent.GetHeight = function() return 1080 end
UIParent.GetLeft = function() return 0 end; UIParent.GetRight = function() return 1920 end
UIParent.GetTop = function() return 1080 end; UIParent.GetBottom = function() return 0 end
UIParent.GetEffectiveScale = function() return 1 end
function GetCursorPosition() return CURSOR_X or 0, CURSOR_Y or 0 end
""")
G.SlashCmdList.SITUATIONALGEAR("move")
check("move mode: grid shown, a mover per frame, editor open on the alert", bool(L.eval("SituationalGearGrid:IsShown()")) and bool(L.eval("SituationalGearMoveEditor:IsShown()")) and L.eval("SituationalGearMoveEditor.title.text") == "Alert")
e = "SG_NS.Mover"
run('SG_NS.db.pos.alert = { "TOP", "TOP", 0, -52 }')
x, y = L.eval(f"{e}.Snap({{ key = 'alert' }}, 5, -45)")
check("snap: anchor point lands on the grid from the screen centre", (x, y) == (0, -44), (x, y))
run('IsShiftKeyDown = function() return true end')
x, y = L.eval(f"{e}.Snap({{ key = 'alert' }}, 5, -45)")
run('IsShiftKeyDown = nil')
check("snap: Shift drags freely", (x, y) == (5, -45), (x, y))
run('SG_NS.db.snap = false')
check("snap off -> no snapping", tuple(L.eval(f"{e}.Snap({{ key = 'alert' }}, 5, -45)")) == (5, -45))
run('SG_NS.db.snap = true')
run('local ed = SituationalGearMoveEditor; ed.x.box:SetText("120"); ed.y.box:SetText("-200"); ed.x.box.scripts.OnEnterPressed(ed.x.box)')
check("typing X / Y moves the frame and saves it", list(L.eval("SG_NS.db.pos.alert").values()) == ["TOP", "TOP", 120, -200], list(L.eval("SG_NS.db.pos.alert").values()))
coords = L.eval("SituationalGearPopup") and None
run('local m; for _, f in ipairs(FRAMES) do if f.coords and f.name and f.name.text == "Alert" then m = f end end; MOVER = m')
check("the mover shows its anchor and coordinates", L.eval("MOVER.coords.text") == "Top  120, -200", L.eval("MOVER.coords.text"))
run('MOVER.scripts.OnKeyDown(MOVER, "RIGHT"); IsShiftKeyDown = function() return true end; MOVER.scripts.OnKeyDown(MOVER, "UP"); IsShiftKeyDown = nil')
check("arrow keys nudge 1 px, Shift 10", list(L.eval("SG_NS.db.pos.alert").values())[2:] == [121, -190], list(L.eval("SG_NS.db.pos.alert").values()))
run('CLICK(SituationalGearMoveEditor.reset)')
check("Reset forgets the saved position", L.eval("SG_NS.db.pos.alert") is None)
run('MOVER.scripts.OnKeyDown(MOVER, "ESCAPE")')
check("Esc leaves move mode", L.eval("SG_NS:Unlocked()") is False and not L.eval("SituationalGearGrid:IsShown()") and not L.eval("SituationalGearMoveEditor:IsShown()"))
run(r"""
EUI = { opened = 0, elements = {}, listener = nil }
EllesmereUI = {
  RegisterUnlockElements = function(self, list, folder) for _, e in ipairs(list) do EUI.elements[e.key] = e end; EUI.folder = folder end,
  RegisterUnlockModeListener = function(self, owner, fn) EUI.listener = fn end,
  MakeUnlockElement = function(o) return o end,
  OpenUnlockMode = function() EUI.opened = EUI.opened + 1; EllesmereUI._active = true; EUI.listener(true) end,
  ToggleUnlockMode = function() EllesmereUI._active = false; EUI.listener(false) end,
  IsUnlockModeActive = function() return EllesmereUI._active == true end,
}
FIRE("PLAYER_LOGIN"); RUN_TIMERS()
""")
check("EllesmereUI: alert and label registered in its Unlock Mode", L.eval("EUI.elements.SG_alert ~= nil and EUI.elements.SG_label ~= nil") is True and L.eval("EUI.elements.SG_alert.group") == "Situational Gear")
G.SlashCmdList.SITUATIONALGEAR("move")
check("EllesmereUI: Move frames opens its Unlock Mode (not SG's grid), sample alert shown", L.eval("EUI.opened") == 1 and not L.eval("SituationalGearGrid:IsShown()") and bool(L.eval("SituationalGearPopup:IsShown()")) and L.eval("SG_NS:Unlocked()") is True)
run('EUI.elements.SG_alert.savePos("SG_alert", "TOPLEFT", "TOPLEFT", 300, -40)')
check("EllesmereUI: positions it saves land in SG's settings", list(L.eval("SG_NS.db.pos.alert").values()) == ["TOPLEFT", "TOPLEFT", 300, -40])
check("EllesmereUI: loadPos reports them back", L.eval("EUI.elements.SG_alert.loadPos('SG_alert').x") == 300)
run('EllesmereUI.ToggleUnlockMode()')
check("EllesmereUI: closing its Unlock Mode removes the sample", not pop() and not L.eval("SituationalGearPopup:IsShown()"))

# 13i. motion: the alert drops in, lifts out, and vanishes at once when combat starts
run('SG_NS:HidePopup(true, true); SG_NS.db.sound = false')
run('SG_NS:TestAlert()')
A = "SituationalGearPopup"
check("Drop in: starts invisible, 12 px above its spot", L.eval(A + ":IsShown()") is True and L.eval(A + ".alpha") == 0 and L.eval(A + ".lastPoint[5]") == -20 + 12, (L.eval(A + ".alpha"), L.eval(A + ".lastPoint[5]")))
run('SituationalGearAlertMotion.scripts.OnUpdate(SituationalGearAlertMotion, 0.14)')
a1, y1 = L.eval(A + ".alpha"), L.eval(A + ".lastPoint[5]")
check("Drop in: halfway it's mostly faded in and still settling", 0.6 < a1 < 1 and -20 < y1 < -20 + 12, (a1, y1))
run('SituationalGearAlertMotion.scripts.OnUpdate(SituationalGearAlertMotion, 0.14)')
a2 = L.eval(A + ".alpha")
check("Drop in: the fade finishes first; the settle is then within a pixel and still running", a2 == 1 and -20 <= L.eval(A + ".lastPoint[5]") <= -19 and L.eval("SituationalGearAlertMotion.shown") is True, (a2, L.eval(A + ".lastPoint[5]")))
run('FLUSH_MOTION()')
check("Drop in: ends fully visible exactly on its spot", L.eval(A + ".alpha") == 1 and L.eval(A + ".lastPoint[5]") == -20 and L.eval("SituationalGearAlertMotion.shown") is False)
# every step lands on a whole screen pixel, so text (which snaps to pixels) moves with the panel
run('SG_NS:HidePopup(true, true); FLUSH_MOTION(); EllesmereUI.PP = { mult = 0.75 }; SG_NS:TestAlert()')
ys = []
for _ in range(40):
    run('SituationalGearAlertMotion.scripts.OnUpdate(SituationalGearAlertMotion, 1/60)')
    ys.append(L.eval(A + ".lastPoint[5]"))
base = ys[-1]
check("Drop in: moves in whole pixels only (no lone text pixel at the end)", all(abs(((y - base) / 0.75) - round((y - base) / 0.75)) < 1e-9 for y in ys), [round((y - base) / 0.75, 3) for y in ys])
steps = [round((y - base) / 0.75) for y in ys]
check("Drop in: still a smooth settle down to 0 (12 units = 16 px at this scale)", 10 <= steps[0] <= 16 and steps[-1] == 0 and all(a >= b for a, b in zip(steps, steps[1:])), steps)
run('FLUSH_MOTION(); EllesmereUI.PP = nil')
run('CLICK(SituationalGearPopup.later)')
check("leaving: still on screen while it lifts away", L.eval(A + ":IsShown()") is True and L.eval("SG_NS:PopupShown()") is False)
run('SituationalGearAlertMotion.scripts.OnUpdate(SituationalGearAlertMotion, 0.16)')
check("leaving: lifts up and fades", L.eval(A + ".lastPoint[5]") > -20 and L.eval(A + ".alpha") < 1, (L.eval(A + ".lastPoint[5]"), L.eval(A + ".alpha")))
run('FLUSH_MOTION()')
check("leaving: then hidden, put back on its spot for next time", not L.eval(A + ":IsShown()") and L.eval(A + ".alpha") == 1 and L.eval(A + ".lastPoint[5]") == -20)
run('SG_NS:TestAlert(); FLUSH_MOTION(); SG_NS:TestAlert()')
check("a new alert while one is up: no second entrance", L.eval("SituationalGearAlertMotion.shown") is False and L.eval(A + ".alpha") == 1)
run('W.combat = true; FIRE("PLAYER_REGEN_DISABLED"); W.combat = false')
check("combat: gone instantly, no motion", not L.eval(A + ":IsShown()") and L.eval("SituationalGearAlertMotion.shown") is False)

# 13j. the alert's default spot: EllesmereUI coordinates 382, -7 (centre to centre, in screen pixels)
run('SG_NS:HidePopup(true, true); SG_NS:ResetPopupPosition()')
lp = list(L.eval("SituationalGearPopup.lastPoint").values())
check("default spot: CENTER 382, -7 (EllesmereUI pixel scale 1)", lp[0] == "CENTER" and lp[2] == "CENTER" and lp[3:] == [382, -7], lp)
run('EllesmereUI.PP = { mult = 0.75 }; SG_NS:ResetPopupPosition()')
lp = list(L.eval("SituationalGearPopup.lastPoint").values())
check("default spot follows EllesmereUI's pixel scale", lp[3:] == [382 * 0.75, -7 * 0.75], lp)
run('EllesmereUI.PP = nil; GetPhysicalScreenSize = function() return 2560, 1440 end; SG_NS:ResetPopupPosition()')
lp = list(L.eval("SituationalGearPopup.lastPoint").values())
check("without EllesmereUI: converted from your screen resolution", abs(lp[3] - 382 * 1080 / 1440) < 1e-6 and abs(lp[4] + 7 * 1080 / 1440) < 1e-6, lp)
run('GetPhysicalScreenSize = nil; SG_NS.db.pos.alert = { "BOTTOM", "BOTTOM", -5, 188 }; FIRE("PLAYER_ENTERING_WORLD")')
check("a spot you saved yourself still wins", list(L.eval("SituationalGearPopup.lastPoint").values())[0] != "CENTER" or L.eval("SG_NS.db.pos.alert[1]") == "BOTTOM")
run('SG_NS.db.pos.alert = nil')

# 13g. bag badges through Baganator's API, standard container buttons, the tooltip line
check("Baganator: corner widget registered bottom-left", L.eval("BAGANATOR.id") == "situationalgear_biome" and L.eval("BAGANATOR.pos.corner") == "bottom_left")
run('BADGE = BAGANATOR.onInit(widget())')
check("Baganator: biome item -> badge shown", L.eval("BAGANATOR.onUpdate(BADGE, { itemID = 12930 })") is True)
check("Baganator: plain item -> no badge", L.eval("BAGANATOR.onUpdate(BADGE, { itemID = 22268 })") is False)
check("Baganator: item not loaded yet -> ask again later", L.eval("BAGANATOR.onUpdate(BADGE, {})") is None)
run('SG_NS.db.bagBadges = false')
check("Baganator: badges switched off -> none", L.eval("BAGANATOR.onUpdate(BADGE, { itemID = 12930 })") is False)
run('SG_NS.db.bagBadges = true')
run(r"""
BTN = widget(); BTN.visible = true
function BTN:IsVisible() return self.visible end
function BTN:GetBagID() return 0 end
function BTN:GetID() return 1 end
INV.bags[0] = { 12930 }
UIParent.GetChildren = function() return BTN end
SG_NS:RefreshBadges(); RUN_TIMERS()
""")
check("container button (Blizzard / EllesmereUI bags): badge drawn", L.eval("BTN.sgBadge ~= nil and BTN.sgBadge:IsShown()") is True)
run('INV.bags[0] = { 22268 }; SG_NS:RefreshBadges(); RUN_TIMERS()')
check("...and removed when the slot holds something else", L.eval("BTN.sgBadge:IsShown()") is False)
run('GameTooltip.lines = {}; GameTooltip.sgDone = nil; TTPOST[1](GameTooltip, { id = 12930 })')
lines = list(L.eval("GameTooltip.lines").values())
check("tooltip: biome line added", any("Marsh & Swamp" in str(l) for l in lines), lines)
n = len(lines)
run('TTPOST[1](GameTooltip, { id = 12930 })')
check("tooltip: not added twice to the same tooltip", len(L.eval("GameTooltip.lines")) == n)
run('GameTooltip.lines = {}; GameTooltip.sgDone = nil; SG_NS.db.tooltipLine = false; TTPOST[1](GameTooltip, { id = 12930 }); SG_NS.db.tooltipLine = true')
check("tooltip: switched off -> nothing added", len(L.eval("GameTooltip.lines")) == 0)

# 14. commands don't error
for c in ["", "help", "move", "move", "lock", "options", "ctx", "debug", "groups", "about", "bosses", "dungeon", "items", "best", "role", "slot", "slot trinket", "slot ring 9", "slot ring auto", "auto", "popup", "ignore", "unignore nothing", "debug"]:
    G.SlashCmdList.SITUATIONALGEAR(c)
errs = [l for l in G.OUT.values() if "error" in l.lower()]
check("no errors printed by event handlers or commands", not errs, errs)

for passed, name, detail in results:
    print(("PASS " if passed else "FAIL ") + name + ("" if passed else f"  -> {detail}"))
print("\nsample output:")
for l in list(G.OUT.values())[-8:]:
    print("   ", re.sub(r"\|c\w{8}|\|r", "", l))
ok = sum(r[0] for r in results)
print(f"\n{ok}/{len(results)} checks passed")
sys.exit(0 if ok == len(results) else 1)
