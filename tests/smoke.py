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
function GetTime() return NOW end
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
function UnitIsBossMob(u) return W.target ~= nil and W.target.boss == true end
function UnitIsDead(u) return W.target ~= nil and W.target.dead == true end
function UnitIsDeadOrGhost(u) return W.dead == true end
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
  w.SetText = function(self, t) self.text = t; self.fmt = nil; self.fmtArg = nil end
  w.SetFormattedText = function(self, fmt, v) self.text = nil; self.fmt = fmt; self.fmtArg = v end
  w.GetText = function(self) return self.text end
  w.SetChecked = function(self, v) self.checked = v and true or false end
  w.GetChecked = function(self) return self.checked end
  w.GetPoint = function() return "TOP", nil, "TOP", 10, -20 end
  w.alpha = 1
  w.SetAlpha = function(self, a) self.alpha = a end
  w.GetAlpha = function(self) return self.alpha end
  w.SetPoint = function(self, ...) self.lastPoint = { ... } end
  w.SetScale = function(self, s) self.scale = s end
  w.GetScale = function(self) return self.scale or 1 end
  w.SetSize = function(self, a, b) self.w, self.h = a, b end
  w.SetHeight = function(self, b) self.h = b end
  w.SetFont = function(self, path, size) self.fontSize = size end
  w.CreateAnimationGroup = function() local g = widget(); g.CreateAnimation = function() return widget() end; return g end
  w.CreateFontString = function() return widget() end
  w.CreateTexture = function() return widget() end
  return w
end
UIParent = widget()
function CreateFrame(kind, name, parent, template)
  local fr = widget()
  fr.events = {}; fr.scripts = {}; fr.template = template; fr.attrs = {}
  function fr:SetAttribute(k, v) self.attrs[k] = v end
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
    r = inv_find(name); return (r.name, r.guessed, r.data) if r else None
br = inv_find("Briarwood Reed")
check("equipped Briarwood Reed found (data), Swamp bonus", br is not None and br.where.equipped == 13 and not br.guessed and br.data.area[1].c == "SWAMP", desc("Briarwood Reed"))
pip = inv_find("Pip's Skinner")
check("Pip's Skinner in bags: a Beast bonus from the data", pip is not None and not pip.where.equipped and pip.data.mob[1].c[1] == 1, desc("Pip's Skinner"))
ce = inv_find("Chained Essence of Eranikus")
check("Chained Essence of Eranikus: troll group (needs a tag)", ce is not None and "TROLL" in list(ce.data.fams.values()), desc("Chained Essence of Eranikus"))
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
function SETUP(class, eq, bag) W.class = class; INV.equipped = eq; INV.bags[0] = bag; wipe(SG_NS._scoreCache); if SG_NS.ForgetTakenOff then SG_NS.ForgetTakenOff() end; if SG_NS.ForgetOffers then SG_NS.ForgetOffers() end; SG_NS.ScanInventory() end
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
# Creature types: "Raids only" by default, so an open-world elite's type doesn't count (the user's report:
# Pip's Skinner suggested against an elite beast in the open world)
check("Creature types default to Raids only", L.eval("SG_NS.db.targetTypes") == "raids")
run('SETUP("PALADIN", { [16] = 910001 }, { 12709 })'); run(beast)
b, _ = best()
check("Raids only: elite beast in the open world -> Pip's Skinner NOT suggested", b == "" and L.eval("next(SG_NS:Situation().types)") is None, b)
check("...but the engine still scores it for a situation with Beast in it (raid bosses)",
      L.eval("SG_NS:Recommend({ types = { [1] = 1 }, fams = {}, conds = {}, labels = {} })[1].item.id") == 12709)
run('SG_NS.db.enemyTags[3203] = "TROLL"; SETUP("MAGE", { [16] = 910003, [13] = 910004, [14] = 910005 }, { 10455 })'); run(troll)
b, _ = best()
check("Raids only: a tagged enemy group still counts", b == "13=10455", b)
run('SG_NS.db.enemyTags[3203] = nil')
# the flows below use open-world targets: Open world too, the old behaviour
run('SG_NS.db.targetTypes = "world"')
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
run('SG_NS:SetReplaceSlot("TRINKET", 2)')
b, _ = best()
check("trinket slot set to bottom: Emblem always replaces the bottom trinket", b == "14=22268" and L.eval("SG_NS.char.replace.TRINKET") == 2, b)
run('SETUP("MAGE", { [16] = 910003, [13] = 910004, [14] = 22268 }, { 22268 })')
b, _ = best()
check("...and nothing offered when the Emblem is already on", b == "", b)
run('SG_NS:SetReplaceSlot("TRINKET", 0)')
check("automatic clears it", L.eval("SG_NS.char.replace.TRINKET") is None)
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
run('SG_NS:Ignore("pip", true)')
b, _ = best()
check("ignore pip -> the skinning knife is never suggested", b == "" and L.eval("SG_NS.char.ignore[12709]") is not None, b)
run('SG_NS:Ignore("pip", false)')
b, _ = best()
check("unignore pip -> suggested again", b == "16=12709", b)
run('W.combat = true; SG_NS.recs = nil; SG_NS.RefreshRecommendation("t"); W.combat = false')
check("nothing is worked out in combat (pre-pull only)", L.eval("SG_NS.recs") is None)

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
G.SlashCmdList.SITUATIONALGEAR("popup")
check("/sg popup shows it again on request", pop())
run('wipe(SG_NS.swap.dismissed); SG_NS.ForgetOffers(); SG_NS.CheckPrompt(SG_NS)')
check("popup back after clearing dismissals (as on a fresh login)", pop())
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
check("after combat an alert you'd already seen stays away (only a bonus turning on brings one)", not pop())
# a bonus that turns on mid-fight: shown once, after the fight
run('SG_NS:HidePopup(true, true); wipe(SG_NS.swap.dismissed); SETUP("MAGE", { [16] = 910003, [13] = 910004, [14] = 910005 }, {})'); run('RUN_TIMERS(); RUN_TIMERS()')
check("(no Emblem in the bags: nothing)", not pop())
run('W.combat = true; FIRE("PLAYER_REGEN_DISABLED"); INV.bags[0] = { 22268 }; EQUIP_EVENTS(); RUN_TIMERS()')
check("Emblem looted mid-fight: nothing during the fight", not pop())
run('W.combat = false; FIRE("PLAYER_REGEN_ENABLED"); RUN_TIMERS(); RUN_TIMERS()')
check("...the alert comes once the fight ends", pop())
run('W.combat = true; FIRE("PLAYER_REGEN_DISABLED"); RUN_TIMERS(); W.combat = false; FIRE("PLAYER_REGEN_ENABLED"); RUN_TIMERS(); RUN_TIMERS()')
check("...and after the next fight it doesn't come back", not pop())
run('SG_NS:CheckPrompt()')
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
check("...Undo counts as taking it off yourself: not swapped back in here", L.eval("INV.equipped[13]") == 910004)
run('SG_NS.ForgetTakenOff(); SG_NS.ScanInventory(); SG_NS:HidePopup(true, true); wipe(SG_NS.swap.dismissed); SG_NS.CheckPrompt(SG_NS); EQUIP_EVENTS()')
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
run('INV.equipped[13] = 910004; INV.bags[0] = { 22268 }; wipe(SG_NS._scoreCache); SG_NS.ForgetTakenOff(); SG_NS.ScanInventory(); wipe(SG_NS.swap.dismissed); SG_NS.RefreshRecommendation("t"); SG_NS.SchedulePrompt()')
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
run('SG_NS:ResetPopupPosition()')
check("Reset clears the saved position (new and old)", L.eval("SG_NS.db.pos.alert") is None and L.eval("SG_NS.db.popupPos") is None)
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
check("Alerts page: Creature types shows the setting (Open world too here)", L.eval("SG_NS._optionsUI.targetTypes[2]:GetChecked()") is True)
run('CLICK(SG_NS._optionsUI.targetTypes[1])')
check("'Raids only' saves it", L.eval("SG_NS.db.targetTypes") == "raids" and L.eval("SG_NS._optionsUI.targetTypes[1]:GetChecked()") is True)
run('CLICK(SG_NS._optionsUI.targetTypes[2])')
check("'Open world too' saves it", L.eval("SG_NS.db.targetTypes") == "world")
run('CLICK(SG_NS._optionsUI.sound)')
check("sound switch", L.eval("SG_NS.db.sound") is True); run('CLICK(SG_NS._optionsUI.sound)')
run('SG_NS:Ignore("pip", true)')
run('SG_NS._optionsUI.select("ignored")')
check("ignored item listed in the panel", "Pip" in (L.eval("SG_NS._optionsUI.ign[1].text.text") or ""), L.eval("SG_NS._optionsUI.ign[1].text.text"))
run('CLICK(SG_NS._optionsUI.ign[1].remove)')
check("settings lists have room: ignored rows 44 tall, 8 apart",
      L.eval("SG_NS._optionsUI.ign[1].h") == 44 and L.eval("SG_NS._optionsUI.ign[1].lastPoint[3] - SG_NS._optionsUI.ign[2].lastPoint[3]") == 52)
check("...Right now item rows 48 tall, 8 apart", L.eval("SG_NS._optionsUI.biomeRows[1].h") == 48
      and L.eval("SG_NS._optionsUI.biomeRows[1].lastPoint[3] - SG_NS._optionsUI.biomeRows[2].lastPoint[3]") == 56)
check("...Raids has its own page", L.eval("SG_NS._optionsUI.tabs.raids ~= nil") is True)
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
check("guide: Phantomspeaker Mask: +18 more healing, dropped by Kathris in Hyjal Summit", "+18 more healing" in r[0] and "Head" in r[0] and "Kathris" in r[1] and "Hyjal Summit" in r[1], r)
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
check("guide: Creature types, with the note on where they count", g('SG_NS._optionsUI.guide.kind') == "M" and "open-world elites" in g('SG_NS._optionsUI.guideNote.text') and "Not in dungeons" in g('SG_NS._optionsUI.guideNote.text'), g('SG_NS._optionsUI.guideNote.text'))
run('SG_NS.db.targetTypes = "raids"; SG_NS._optionsUI.refreshGuide()')
check("guide: on Raids only the note says so", "Raid bosses only" in g('SG_NS._optionsUI.guideNote.text'), g('SG_NS._optionsUI.guideNote.text'))
run('SG_NS.db.targetTypes = "world"; SG_NS._optionsUI.refreshGuide()')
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
run('SG_NS:SetReplaceSlot("FINGER", 1)')
check("ring: top saved", L.eval("SG_NS.char.replace.FINGER") == 1)
run('SG_NS:SetReplaceSlot("TRINKET", 2)')
msg = L.eval('SG_NS:ReplaceText("TRINKET")')
check("the choice names the trinket that comes off", "bottom trinket (Draconic Infused Emblem)" in msg, msg)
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
def lrest(): return L.eval("SituationalGearLabel.rest.text") or ""
check("biome label: the specific biome first, the other written after it", bool(L.eval("SituationalGearLabel:IsShown()")) and lbl == "Marsh & Swamp"
      and lrest().count("\u00b7") == 1 and "Forest & Grassland" in lrest() and "SWAMP" not in lrest(), (lbl, lrest()))
check("...on SG's dark strip", L.eval("SituationalGearLabel.bg ~= nil") is True and L.eval("SituationalGearLabel.border ~= nil") is True)
run('SG_NS:OpenOptions("now")')
check("Right now page: biome block and the boosted item", (L.eval("SG_NS._optionsUI.biome.name.text") or "").startswith("Marsh & Swamp") and "Forest & Grassland" in (L.eval("SG_NS._optionsUI.biome.name.text") or "") and L.eval("SG_NS._optionsUI.biomeRows[1].name.text") == "Briarwood Reed" and bool(L.eval("SG_NS._optionsUI.biomeRows[1]:IsShown()")), (L.eval("SG_NS._optionsUI.biome.name.text"), L.eval("SG_NS._optionsUI.biomeRows[1].name.text")))
check("Right now page: no target -> says which targets count", "Elites, rares and world bosses" in (L.eval("SG_NS._optionsUI.targetEmpty.text") or ""), L.eval("SG_NS._optionsUI.targetEmpty.text"))
run('SG_NS.db.targetTypes = "raids"; SG_NS:RefreshOptions()')
check("Right now page on Raids only: says where to turn on the open world", "Alerts > Creature types" in (L.eval("SG_NS._optionsUI.targetEmpty.text") or ""), L.eval("SG_NS._optionsUI.targetEmpty.text"))
run('SG_NS.db.targetTypes = "world"; SG_NS:RefreshOptions()')
k, here = L.eval("SG_NS.BadgeBiome(12930)")
check("bag badge: Briarwood gets the swamp glyph with the 'you're here' edge", k == "SWAMP" and here is True, (k, here))
k2, here2 = L.eval("SG_NS.BadgeBiome(18469)")
check("bag badge: caverns Royal Seal shows its biome, no edge outside caverns", k2 == "CAVERN" and here2 is False, (k2, here2))
check("no badge for items without a biome bonus", L.eval("SG_NS.BadgeBiome(22268)") is None)
tl = L.eval("SG_NS.TooltipLines(12930)[1]")
check("tooltip line: biome, bonus, active now", "Marsh & Swamp" in tl[1] and "+30" in tl[2] and "+15" not in tl[2] and "marsh & swamp areas" in tl[2] and "active now" in tl[2], (tl[1], tl[2]))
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
run('W.zone = "Orgrimmar"; W.sub = "Valley of Strength"; FIRE("ZONE_CHANGED_NEW_AREA"); RUN_TIMERS(); RUN_TIMERS()')
check("Orgrimmar: 'Strongholds & Cities' first, then Wasteland and Desert written out", L.eval("SituationalGearLabel.text.text") == "Strongholds & Cities"
      and lrest().count("\u00b7") == 2 and lrest().index("Wasteland") < lrest().index("Desert"), (L.eval("SituationalGearLabel.text.text"), lrest()))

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
check("every third test shows a group: the biome, '2 items have a bonus here', Choose",
      L.eval("SituationalGearPopup.group") is True and L.eval("SituationalGearPopup.sub.text") == "2 items have a bonus here"
      and L.eval("SituationalGearPopup.swap.text.text") == "Choose" and not L.eval("SG_NS:AlertListShown()"),
      (L.eval("SituationalGearPopup.name.text"), L.eval("SituationalGearPopup.sub.text"), L.eval("SituationalGearPopup.swap.text.text")))
run('CLICK(SituationalGearPopup.swap)')
check("Choose opens the list, a row per item", L.eval("SG_NS:AlertListShown()") is True
      and L.eval("SituationalGearPopup.list.rows[1]:IsShown()") is True and L.eval("SituationalGearPopup.list.rows[2]:IsShown()") is True)
check("...the list sits right under the alert, no gap, no hairline where they meet", L.eval("SituationalGearPopup.list.h") == 4 * 2 + 56 * 2 + 4
      and L.eval("SituationalGearPopup.list.lastPoint[1]") == "TOPLEFT" and L.eval("SituationalGearPopup.list.lastPoint[5]") == 0
      and L.eval("SituationalGearPopup.list.edge[1].shown") is False, (L.eval("SituationalGearPopup.list.h"), L.eval("SituationalGearPopup.list.lastPoint[5]")))
n0 = len(L.eval("EQUIPS"))
run('CLICK(SituationalGearPopup.list.rows[2])')
check("test group: a row shows 'Equipped' and equips nothing", "Equipped" in (L.eval("(SituationalGearPopup.list.rows[2].equip.text or '') .. ' ' .. (SituationalGearPopup.list.rows[2].sub.text or '')") or "") and len(L.eval("EQUIPS")) == n0,
      L.eval("(SituationalGearPopup.list.rows[2].equip.text or '') .. ' ' .. (SituationalGearPopup.list.rows[2].sub.text or '')"))
run('CLICK(SituationalGearPopup.list.rows[1])')
check("test group: picking the other too keeps it up, both Equipped", pop() and L.eval("SituationalGearPopup.sub.text") == "2 of 2 equipped" and len(L.eval("EQUIPS")) == n0,
      L.eval("SituationalGearPopup.sub.text"))
run('SG_NS:HidePopup(true); SG_NS:TestAlert(); SG_NS:TestAlert(); SG_NS:TestAlert()')
run('CLICK(SituationalGearPopup.swap); CLICK(SituationalGearPopup.swap)')
check("Choose again closes the list", not L.eval("SG_NS:AlertListShown()"))
run('SG_NS:HidePopup(true)')
check("closing the alert closes the list", not pop() and not L.eval("SG_NS:AlertListShown()"))

# two bonus items for one biome (the bug: one alert, close it and the other never showed)
run('SG_NS.char.autoSwap = nil; SG_NS.db.popupOff = false; wipe(SG_NS.swap.dismissed); SG_NS:HidePopup(true)')
run('INV.items[900030] = { name = "Test Bog Charm", loc = "INVTYPE_TRINKET", tip = { "Equip: Increases damage and healing done by magical spells and effects by up to 12 in Swamp areas." } }')
run('SETUP("MAGE", { [16] = 910003, [13] = 910004, [14] = 910005 }, { 12930, 900030 })'); run(notarget); run(swamp); run('RUN_TIMERS()'); run('RUN_TIMERS()')
nch = L.eval("#SG_NS.recs.choices")
check("two swamp trinkets in the bags: both are choices", nch == 2, nch)
check("...one grouped alert: 'Marsh & Swamp', 2 items, Choose", pop() and L.eval("SituationalGearPopup.group") is True
      and "Marsh & Swamp" in (L.eval("SituationalGearPopup.name.text") or "") and L.eval("SituationalGearPopup.sub.text") == "2 items have a bonus here"
      and L.eval("SituationalGearPopup.swap.text.text") == "Choose",
      (L.eval("SituationalGearPopup.name.text"), L.eval("SituationalGearPopup.sub.text")))
run('CLICK(SituationalGearPopup.swap)')
rows = [L.eval("SituationalGearPopup.list.rows[%d].name.text" % i) for i in (1, 2)]
check("...the list names both", sorted(rows) == ["Briarwood Reed", "Test Bog Charm"], rows)
i_br = 1 if rows[0] == "Briarwood Reed" else 2
R = "SituationalGearPopup.list.rows[%d]"
def rsub(i): return L.eval((R % i) + ".sub.text") or ""
def slotb(i, j, what): return L.eval((R % i) + ".slots[%d].%s" % (j, what))
check("trinkets: no Equip, your two worn trinkets instead, captioned Top and Bottom",
      not L.eval((R % i_br) + ".equip:IsShown()") and slotb(i_br, 1, "slot") == 13 and slotb(i_br, 2, "slot") == 14
      and slotb(i_br, 1, "cap.text") == "Top" and slotb(i_br, 2, "cap.text") == "Bottom" and L.eval((R % i_br) + ".slots[1]:IsShown()") is True,
      (slotb(i_br, 1, "cap.text"), slotb(i_br, 2, "cap.text")))
check("...SG's pick (the top one here) is outlined, the other isn't", L.eval((R % i_br) + ".slots[1].edge[1]:IsShown()") is True and not L.eval((R % i_br) + ".slots[2].edge[1]:IsShown()"))
n0 = len(L.eval("EQUIPS"))
run(('CLICK(' + R + '.slots[2]); RUN_TIMERS()') % i_br)
eq = list(L.eval("EQUIPS").values())[n0:]
check("clicking the bottom trinket puts Briarwood there instead (only that item)", eq == ["12930@14"], eq)
check("...and the row says Equipped, bottom trinket", rsub(i_br).startswith("Equipped"), rsub(i_br))
run('EQUIP_EVENTS()')
i_bog = 3 - i_br
check("after one pick the group stays open: '1 of 2 equipped', the list still up",
      pop() and L.eval("SituationalGearPopup.group") is True and L.eval("SituationalGearPopup.sub.text") == "1 of 2 equipped"
      and L.eval("SG_NS:AlertListShown()") is True,
      (pop(), L.eval("SituationalGearPopup.sub.text"), L.eval("SG_NS:AlertListShown()")))
check("...the picked row still says Equipped, the other still offers both slots",
      rsub(i_br).startswith("Equipped") and not rsub(i_bog).startswith("Equipped") and L.eval((R % i_bog) + ".slots[1]:IsShown()") is True
      and L.eval((R % i_bog) + ".name.text") == "Test Bog Charm",
      (rsub(1), rsub(2)))
check("...the Briarwood row: its slot green, the other dimmed", L.eval((R % i_br) + ".slots[2].edge[1]:IsShown()") is True and slotb(i_br, 1, "icon.alpha") < 0.5)
n0 = len(L.eval("EQUIPS"))
run(('CLICK(' + R + '); RUN_TIMERS()') % i_bog)
eq = list(L.eval("EQUIPS").values())[n0:]
check("...clicking the Bog Charm's row uses SG's pick: the top trinket (Briarwood stays)", eq == ["900030@13"] and L.eval("INV.equipped[13]") == 900030 and L.eval("INV.equipped[14]") == 12930, eq)
run('EQUIP_EVENTS(); RUN_TIMERS(); RUN_TIMERS(); RUN_TIMERS(); RUN_TIMERS()')
check("...both on: the alert stays up, '2 of 2 equipped', both rows Equipped, the list still open",
      pop() and L.eval("SituationalGearPopup.sub.text") == "2 of 2 equipped" and L.eval("SG_NS:AlertListShown()") is True
      and rsub(1).startswith("Equipped") and rsub(2).startswith("Equipped"),
      (pop(), L.eval("SituationalGearPopup.sub.text"), L.eval("SituationalGearPopup.swap.text.text")))
check("...your old trinket isn't offered straight back (the Bog Charm is read from its tooltip)", L.eval("#SG_NS.recs.list") == 0,
      L.eval("SG_NS.recs.list[1] and table.concat(SG_NS.recs.list[1].why, ';')"))
run('SG_NS:CheckPrompt(); W.zone = "Orgrimmar"; W.sub = "Valley of Strength"; FIRE("ZONE_CHANGED_NEW_AREA"); RUN_TIMERS(); RUN_TIMERS(); SG_NS:CheckPrompt()')
check("...it waits for the x, even after leaving the swamp", pop() and L.eval("SituationalGearPopup.group") is True)
run('CLICK(SituationalGearPopup.later)')
check("...the x closes it", not pop())
run(swamp); run('RUN_TIMERS(); RUN_TIMERS()')

# picking one, then closing it: it closes (the x isn't overridden by the group staying open)
run('SG_NS:HidePopup(true); wipe(SG_NS.swap.dismissed)')
run('SETUP("MAGE", { [16] = 910003, [13] = 910004, [14] = 910005 }, { 12930, 900030 })'); run(swamp); run('RUN_TIMERS()'); run('RUN_TIMERS()')
SW = "SituationalGearPopup.swap"
def lit(): return (L.eval(f"{SW}.hl:IsShown()"), L.eval(f"{SW}.bg:IsShown()"), L.eval(f"{SW}.edge:IsShown()"))
check("Choose at rest: a faint column with a hairline edge, no bronze", lit() == (False, True, True), lit())
run(f'{SW}.scripts.OnEnter({SW})')
check("...pointed at: it fills with bronze", lit() == (True, False, True), lit())
run(f'{SW}.scripts.OnLeave({SW})')
check("...and back when the mouse leaves", lit() == (False, True, True), lit())
run('CLICK(SituationalGearPopup.swap)')
check("...stays lit while its list is open", lit()[0] is True, lit())
run('CLICK(SituationalGearPopup.swap)')
check("...and goes back when the list closes", lit() == (False, True, True), lit())
run('CLICK(SituationalGearPopup.swap)')
rows = [L.eval("SituationalGearPopup.list.rows[%d].name.text" % i) for i in (1, 2)]
i_br = 1 if rows[0] == "Briarwood Reed" else 2
run('CLICK(SituationalGearPopup.list.rows[%d]); RUN_TIMERS(); EQUIP_EVENTS()' % i_br)
check("(one picked, group still open)", pop() and L.eval("SituationalGearPopup.sub.text") == "1 of 2 equipped")
run('CLICK(SituationalGearPopup.later)')
check("the x after a pick closes it", not pop())
run('SG_NS:CheckPrompt()')
check("...and it stays closed", not pop())
run('SG_NS:HidePopup(true); wipe(SG_NS.swap.dismissed)')
run('SETUP("MAGE", { [16] = 910003, [13] = 910004, [14] = 910005 }, { 12930, 900030 })'); run(swamp); run('RUN_TIMERS()'); run('RUN_TIMERS()')
run('CLICK(SituationalGearPopup.later)')
check("closing the group closes it for both", not pop())
run('SG_NS:CheckPrompt()')
check("...and it stays closed", not pop())
run('SETUP("MAGE", { [16] = 910003, [13] = 910004, [14] = 910005 }, { 12930 })'); run('RUN_TIMERS()'); run('RUN_TIMERS()'); run('SG_NS:CheckPrompt()')
check("one swamp trinket: a single alert with Equip", pop() and not L.eval("SituationalGearPopup.group") and L.eval("SituationalGearPopup.swap.text.text") == "Equip"
      and L.eval("SituationalGearPopup.name.text") == "Briarwood Reed", (L.eval("SituationalGearPopup.name.text"), L.eval("SituationalGearPopup.swap.text.text")))
run('SG_NS:HidePopup(true); wipe(SG_NS.swap.dismissed)')

# only a bonus turning on brings the alert: closing it lasts until you leave and come back; flights don't count
orgri = 'W.zone = "Orgrimmar"; W.sub = "Valley of Strength"; FIRE("ZONE_CHANGED_NEW_AREA"); RUN_TIMERS(); RUN_TIMERS()'
run('TAXI = false; function UnitOnTaxi() return TAXI end')
run('SETUP("MAGE", { [16] = 910003, [13] = 910004, [14] = 910005 }, { 12930 })'); run(notarget); run(swamp); run('RUN_TIMERS(); RUN_TIMERS(); SG_NS:CheckPrompt()')
check("(swamp: the Briarwood alert)", pop())
run('CLICK(SituationalGearPopup.later)')
run('SG_NS.ScanInventory(); EQUIP_EVENTS(); RUN_TIMERS(); RUN_TIMERS()')
check("closed: bag changes don't bring it back", not pop())
run(orgri); run(swamp); run('RUN_TIMERS(); RUN_TIMERS()')
check("walk out of the swamp and back in: the bonus turns on again, so does the alert", pop())
run('CLICK(SituationalGearPopup.later)')
run('TAXI = true'); run(orgri); run(swamp); run('RUN_TIMERS(); RUN_TIMERS()')
check("on a flight path: nothing, whatever you fly over", not pop())
run('TAXI = false; FIRE("PLAYER_CONTROL_GAINED"); RUN_TIMERS(); RUN_TIMERS()')
check("...landing in the swamp you took off from: nothing", not pop())
run('TAXI = true'); run(orgri)
run('TAXI = false; FIRE("PLAYER_CONTROL_GAINED"); RUN_TIMERS(); RUN_TIMERS()')
check("...landing in Orgrimmar: nothing (no bonus there)", not pop())
run('TAXI = true'); run(swamp); run('RUN_TIMERS(); RUN_TIMERS()')
check("...flying back into the swamp: still nothing in the air", not pop())
run('TAXI = false; FIRE("PLAYER_CONTROL_GAINED"); RUN_TIMERS(); RUN_TIMERS()')
check("...landing there: the alert", pop())
run('UnitOnTaxi = nil; SG_NS:HidePopup(true); wipe(SG_NS.swap.dismissed)')

# took it off yourself: quiet about it until you move on
run('SETUP("MAGE", { [16] = 910003, [13] = 910004, [14] = 910005 }, { 12930 })'); run(notarget); run(swamp); run('RUN_TIMERS(); RUN_TIMERS(); SG_NS:CheckPrompt()')
run('CLICK(SituationalGearPopup.swap); RUN_TIMERS(); EQUIP_EVENTS(); RUN_TIMERS(); RUN_TIMERS()')
check("(Briarwood on from the alert)", L.eval("INV.equipped[13]") == 12930)
run('SG_NS:HidePopup(true)')
run('INV.equipped[13] = 910004; INV.bags[0] = { 12930 }; EQUIP_EVENTS(); RUN_TIMERS(); SG_NS:CheckPrompt()')
check("you take Briarwood off in the swamp: no new alert", not pop() and L.eval("SG_NS.TakenOffHere(12930, SG_NS:Situation())") is True)
check("...still listed under Right now", "12930" in str([L.eval("SG_NS.recs.list[1] and SG_NS.recs.list[1].item.id")]))
run(beast); run('RUN_TIMERS(); RUN_TIMERS(); SG_NS:CheckPrompt()'); run(notarget); run('RUN_TIMERS(); RUN_TIMERS(); SG_NS:CheckPrompt()')
check("...targeting something and clearing it: still quiet", not pop())
run('W.zone = "Orgrimmar"; W.sub = "Valley of Strength"; FIRE("ZONE_CHANGED_NEW_AREA"); RUN_TIMERS(); RUN_TIMERS(); SG_NS:CheckPrompt()')
run(swamp); run('RUN_TIMERS(); RUN_TIMERS(); SG_NS:CheckPrompt()')
check("...after you leave and come back: it alerts again", pop() and L.eval("SituationalGearPopup.name.text") == "Briarwood Reed", L.eval("SituationalGearPopup.name.text"))
run('SG_NS:HidePopup(true); wipe(SG_NS.swap.dismissed)')
# creature types: quiet while you target the same type; a different type is moving on
run('SETUP("PALADIN", { [16] = 910002 }, { 12709 })'); run(beast); run('RUN_TIMERS(); RUN_TIMERS(); SG_NS:CheckPrompt()')
run('CLICK(SituationalGearPopup.swap); RUN_TIMERS(); EQUIP_EVENTS(); RUN_TIMERS(); RUN_TIMERS(); SG_NS:HidePopup(true)')
run('INV.equipped[16] = 910002; INV.bags[0] = { 12709 }; EQUIP_EVENTS(); RUN_TIMERS(); SG_NS:CheckPrompt()')
check("Pip's Skinner taken off against a Beast: no alert", not pop() and L.eval("INV.equipped[16]") == 910002)
run(notarget); run('RUN_TIMERS()'); run(beast); run('RUN_TIMERS(); RUN_TIMERS(); SG_NS:CheckPrompt()')
check("...another Beast: still quiet", not pop())
run(human); run('RUN_TIMERS(); RUN_TIMERS()'); run(beast); run('RUN_TIMERS(); RUN_TIMERS(); SG_NS:CheckPrompt()')
check("...a Humanoid in between, then a Beast: it alerts again", pop() and L.eval("SituationalGearPopup.name.text") == "Pip's Skinner", L.eval("SituationalGearPopup.name.text"))
run('SG_NS:HidePopup(true); wipe(SG_NS.swap.dismissed)'); run(notarget); run('RUN_TIMERS()')
# Swap mode doesn't put it straight back on either
run('SETUP("PALADIN", { [16] = 910002 }, { 12709 })'); run('SG_NS.char.autoSwap = true'); run(beast); run('RUN_TIMERS(); RUN_TIMERS(); EQUIP_EVENTS()')
check("(Swap mode put it on)", L.eval("INV.equipped[16]") == 12709)
run('SG_NS:HidePopup(true, true); INV.equipped[16] = 910002; INV.bags[0] = { 12709 }; EQUIP_EVENTS(); RUN_TIMERS(); RUN_TIMERS(); EQUIP_EVENTS()')
check("Swap mode: you take it off, it stays off", L.eval("INV.equipped[16]") == 910002)
run('SG_NS.char.autoSwap = nil; SG_NS:HidePopup(true, true); wipe(SG_NS.swap.dismissed)'); run(notarget); run('RUN_TIMERS()')

# only items with two slots get the worn-item buttons; one slot (a cloak) just says Equip
def rowof(name):
    for i in (1, 2, 3):
        if L.eval("SituationalGearPopup.list.rows[%d] and SituationalGearPopup.list.rows[%d]:IsShown() and SituationalGearPopup.list.rows[%d].name.text" % (i, i, i)) == name: return i
run('INV.items[900032] = { name = "Test Bog Cloak", loc = "INVTYPE_CLOAK", tip = { "Equip: Increases damage and healing done by magical spells and effects by up to 10 in Swamp areas." } }')
run('SETUP("MAGE", { [16] = 910003, [13] = 910004, [14] = 910005 }, { 12930, 900032 })'); run('RUN_TIMERS(); RUN_TIMERS(); SG_NS:CheckPrompt(); CLICK(SituationalGearPopup.swap)')
ic, it_ = rowof("Test Bog Cloak"), rowof("Briarwood Reed")
check("a cloak and a trinket: the cloak row says Equip, the trinket row shows your two trinkets",
      ic and it_ and L.eval((R % ic) + ".equip.text") == "Equip" and L.eval((R % ic) + ".equip:IsShown()") is not False
      and not L.eval((R % ic) + ".slots[1]:IsShown()") and L.eval((R % it_) + ".slots[1]:IsShown()") is True and not L.eval((R % it_) + ".equip:IsShown()"),
      (ic, it_))
n0 = len(L.eval("EQUIPS"))
run(('CLICK(' + R + '); RUN_TIMERS()') % ic)
check("...clicking the cloak row equips the cloak", list(L.eval("EQUIPS").values())[n0:] == ["900032@15"], list(L.eval("EQUIPS").values())[n0:])
run('SG_NS:HidePopup(true); wipe(SG_NS.swap.dismissed); EQUIP_EVENTS(); SG_NS:HidePopup(true, true)')

# creature types (open world on): two Beast one-handers. Dual wielding: main or off hand; otherwise just Equip.
run('INV.items[900005] = { name = "Test Hunter\'s Knife", loc = "INVTYPE_WEAPON", tip = { "One-Hand", "(30.0 damage per second)", "Equip: +30 Attack Power against Beasts." } }')
run('SETUP("WARRIOR", { [16] = 910001, [17] = 910002 }, { 12709, 900005 })'); run(beast); run('RUN_TIMERS(); RUN_TIMERS(); SG_NS:CheckPrompt()')
check("two Beast weapons against a Beast: one alert, '2 items have a bonus now'", pop() and L.eval("SituationalGearPopup.group") is True
      and L.eval("SituationalGearPopup.sub.text") == "2 items have a bonus now", (L.eval("SituationalGearPopup.name.text"), L.eval("SituationalGearPopup.sub.text")))
run('CLICK(SituationalGearPopup.swap)')
ip = rowof("Pip's Skinner")
check("...dual wielding: a one-hander shows Main and Off", ip and L.eval((R % ip) + ".slots[1]:IsShown()") is True
      and slotb(ip, 1, "cap.text") == "Main" and slotb(ip, 2, "cap.text") == "Off" and slotb(ip, 1, "slot") == 16 and slotb(ip, 2, "slot") == 17, ip)
n0 = len(L.eval("EQUIPS"))
run(('CLICK(' + R + '.slots[2]); RUN_TIMERS()') % ip)
check("...clicking Off puts it in your off hand", list(L.eval("EQUIPS").values())[n0:] == ["12709@17"], list(L.eval("EQUIPS").values())[n0:])
run('SG_NS:HidePopup(true); wipe(SG_NS.swap.dismissed); EQUIP_EVENTS()')
run('SETUP("PALADIN", { [16] = 910002 }, { 12709, 900005 })'); run(beast); run('RUN_TIMERS(); RUN_TIMERS(); SG_NS:CheckPrompt(); CLICK(SituationalGearPopup.swap)')
ip = rowof("Pip's Skinner")
check("...nothing in the off hand: the one-hander just says Equip", ip and not L.eval((R % ip) + ".slots[1]:IsShown()") and L.eval((R % ip) + ".equip.text") == "Equip", ip)
run('SG_NS:HidePopup(true); wipe(SG_NS.swap.dismissed)'); run(notarget); run('RUN_TIMERS()')
run(r"""
UIParent.GetWidth = function() return 1920 end; UIParent.GetHeight = function() return 1080 end
UIParent.GetLeft = function() return 0 end; UIParent.GetRight = function() return 1920 end
UIParent.GetTop = function() return 1080 end; UIParent.GetBottom = function() return 0 end
UIParent.GetEffectiveScale = function() return 1 end
function GetCursorPosition() return CURSOR_X or 0, CURSOR_Y or 0 end
""")
run('SG_NS:SetUnlocked(true)')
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
run('SG_NS:SetUnlocked(true)')
check("EllesmereUI: Move frames opens its Unlock Mode (not SG's grid), sample alert shown", L.eval("EUI.opened") == 1 and not L.eval("SituationalGearGrid:IsShown()") and bool(L.eval("SituationalGearPopup:IsShown()")) and L.eval("SG_NS:Unlocked()") is True)
run('EUI.elements.SG_alert.savePos("SG_alert", "TOPLEFT", "TOPLEFT", 300, -40)')
check("EllesmereUI: positions it saves land in SG's settings", list(L.eval("SG_NS.db.pos.alert").values()) == ["TOPLEFT", "TOPLEFT", 300, -40])
check("EllesmereUI: loadPos reports them back", L.eval("EUI.elements.SG_alert.loadPos('SG_alert').x") == 300)
run('EllesmereUI.ToggleUnlockMode()')
check("EllesmereUI: closing its Unlock Mode removes the sample", not pop() and not L.eval("SituationalGearPopup:IsShown()"))
# Reset: leaves a frame anchored in EllesmereUI where EllesmereUI puts it
run('EllesmereUI.IsUnlockAnchored = function(k) return k == "SG_label" end')
run('SG_NS.db.pos.label = { "CENTER", "CENTER", -1104, -492 }; SG_NS.db.pos.alert = { "CENTER", "CENTER", 412, 1 }; OUT = {}')
run('CLICK(SG_NS._optionsUI.resetPos)')
check("Reset: the alert goes back to its default spot", L.eval("SG_NS.db.pos.alert") is None)
check("...the label, anchored in EllesmereUI, keeps its place, and SG says why",
      L.eval("SG_NS.db.pos.label and SG_NS.db.pos.label[3]") == -1104 and "anchored in EllesmereUI" in (L.eval("OUT[#OUT]") or ""), L.eval("OUT[#OUT]"))
run('EllesmereUI.IsUnlockAnchored = nil')

run('SG_NS:TestAlert(); FLUSH_MOTION(); SituationalGearPopup.later:SetAlpha(0); SituationalGearPopup.swap.scripts.OnEnter(SituationalGearPopup.swap)')
check("the alert's x shows when the mouse is on Equip too", L.eval("SituationalGearPopup.later.alpha") == 1)
run('SG_NS:HidePopup(true, true)')

# 13h2. sizes: the alert 360x64 with 16 / 14 / 13 text, nothing below 12, and Display > Size
P = "SituationalGearPopup"
check("the alert is 360x64 with a 64 icon", L.eval(f"{P}.w") == 360 and L.eval(f"{P}.h") == 64 and L.eval(f"{P}.icon.w") == 64, (L.eval(f"{P}.w"), L.eval(f"{P}.h")))
check("...its text 16 / 14 / 13, Equip 14", [L.eval(f"{P}.{k}.fontSize") for k in ("name", "sub", "subTail", "swap.text")] == [16, 14, 13, 14],
      [L.eval(f"{P}.{k}.fontSize") for k in ("name", "sub", "subTail", "swap.text")])
check("...and its x is a 20 px target", L.eval(f"{P}.later.w") == 20 and L.eval(f"{P}.later.h") == 20)
check("flush: no gap between icon and text, a dark line between them, one hairline round it all",
      L.eval("SG_NS.ALERT_SIZE.gap") == 0 and L.eval(f"{P}.sep ~= nil and {P}.edge ~= nil and {P}.edge.lines[1] ~= nil") is True)
check("no SG text below 12", L.eval("SG_NS.Style.Text(UIParent, 9).fontSize") == 12)
run('SG_NS:TestPullPrompt()')
check("the pull prompt matches the alert", L.eval("SituationalGearPullPrompt.w") == 360 and L.eval("SituationalGearPullPrompt.h") == 64 and L.eval("SituationalGearPullPrompt.name.fontSize") == 16)
run('SG_NS:HidePullPrompt()')
run('SG_NS.db.pos.alert = { "CENTER", "CENTER", 100, -52 }; SG_NS:OpenOptions("display")')
check("Display: Size is a slider, starting at 100%", L.eval("SG_NS._optionsUI.size:GetValue()") == 100 and L.eval("SG_NS._optionsUI.size.text.text") == "100%" and L.eval("SG_NS.db.size") == 100)
run('SG_NS._optionsUI.size:SetValue(130, true)')
check("Size 130%: the alert, the label and this window grow", L.eval("SG_NS.db.size") == 130 and L.eval(f"{P}.scale") == 1.3
      and L.eval("SituationalGearLabel.scale") == 1.3 and L.eval("SituationalGearWindow.scale") == 1.3)
check("...and the alert stays on its spot (its offset is in its own, larger units)",
      L.eval(f"math.abs({P}.lastPoint[4] * 1.3 - 100) < 0.01 and math.abs({P}.lastPoint[5] * 1.3 + 52) < 0.01") is True, L.eval(f"{P}.lastPoint"))
run(f'{P}.GetWidth = function() return 360 end; {P}.GetHeight = function() return 64 end')
check("EllesmereUI's Unlock Mode is told the grown size", L.eval("math.abs(select(1, EUI.elements.SG_alert.getSize()) - 468) < 0.01") is True, L.eval("EUI.elements.SG_alert.getSize()"))
run(f'{P}.GetWidth = nil; {P}.GetHeight = nil')
run('W.combat = true; SG_NS._optionsUI.size:SetValue(100, true)')
check("in combat the size waits", L.eval("SG_NS.db.size") == 100 and L.eval(f"{P}.scale") == 1.3)
run('W.combat = false; FIRE("PLAYER_REGEN_ENABLED")')
check("...and changes when combat ends", L.eval(f"{P}.scale") == 1 and L.eval(f"{P}.lastPoint[4]") == 100)
# the slider goes from 1% to 200%; this window stays 75% to 130%
run('SG_NS._optionsUI.size:SetValue(200, true)')
check("Size 200%: the alert doubles, this window stops at 130%", L.eval(f"{P}.scale") == 2 and L.eval("SituationalGearWindow.scale") == 1.3
      and L.eval("SG_NS._optionsUI.size.text.text") == "200%", (L.eval(f"{P}.scale"), L.eval("SituationalGearWindow.scale")))
run('SG_NS._optionsUI.size:SetValue(1, true)')
check("Size 1%: the alert at 1%, this window stays readable at 75%", L.eval(f"{P}.scale") == 0.01 and L.eval("SituationalGearWindow.scale") == 0.75
      and L.eval("SG_NS.db.size") == 1, (L.eval(f"{P}.scale"), L.eval("SituationalGearWindow.scale")))
run('SG_NS._optionsUI.size:SetValue(500, true)')
check("...it can't go past 200%", L.eval("SG_NS.db.size") == 200 and L.eval("SG_NS._optionsUI.size:GetValue()") == 200)
# dragging: only the number moves until you let go
run('local b = SG_NS._optionsUI.size.bar; b.GetLeft = function() return 100 end; b.GetEffectiveScale = function() return 1 end; CURSOR_X = 100 + 160 * (114 / 199)')
run('local b = SG_NS._optionsUI.size.bar; b.scripts.OnMouseDown(b)')
check("dragging: the number follows, the size waits", L.eval("SG_NS._optionsUI.size.text.text") == "115%" and L.eval("SG_NS.db.size") == 200, L.eval("SG_NS._optionsUI.size.text.text"))
run('local b = SG_NS._optionsUI.size.bar; b.scripts.OnMouseUp(b)')
check("...let go: 115% everywhere", L.eval("SG_NS.db.size") == 115 and L.eval(f"{P}.scale") == 1.15, L.eval("SG_NS.db.size"))
run('local b = SG_NS._optionsUI.size.bar; b.scripts.OnMouseWheel(b, -1); b.scripts.OnMouseWheel(b, -1)')
check("the mouse wheel steps 1% and applies when it stops", L.eval("SG_NS._optionsUI.size.text.text") == "113%" and L.eval("SG_NS.db.size") == 115)
run('RUN_TIMERS()')
check("...113%", L.eval("SG_NS.db.size") == 113)
run('SG_NS._optionsUI.size:SetValue(100, true)')
run('SG_NS._optionsWindow():Hide(); SG_NS.db.pos.alert = nil')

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
check("Baganator: plain item -> no badge", L.eval("BAGANATOR.onUpdate(BADGE, { itemID = 910004 })") is False)
check("Baganator: creature-type item (Emblem, Dragonkin) -> badge shown", L.eval("BAGANATOR.onUpdate(BADGE, { itemID = 22268 })") is True)
k, here, col = L.eval("SG_NS.BadgeKey(12709)")
check("creature badge: Pip's Skinner shows the Beast icon, not in the biome colours", k == "BEAST" and col is False, (k, here, col))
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
run('INV.bags[0] = { 910004 }; SG_NS:RefreshBadges(); RUN_TIMERS()')
check("...and removed when the slot holds something else", L.eval("BTN.sgBadge:IsShown()") is False)
run('GameTooltip.lines = {}; GameTooltip.sgDone = nil; TTPOST[1](GameTooltip, { id = 12930 })')
lines = list(L.eval("GameTooltip.lines").values())
check("tooltip: biome line added", any("Marsh & Swamp" in str(l) for l in lines), lines)
n = len(lines)
run('TTPOST[1](GameTooltip, { id = 12930 })')
check("tooltip: not added twice to the same tooltip", len(L.eval("GameTooltip.lines")) == n)
run('GameTooltip.lines = {}; GameTooltip.sgDone = nil; SG_NS.db.tooltipLine = false; TTPOST[1](GameTooltip, { id = 12930 }); SG_NS.db.tooltipLine = true')
check("tooltip: switched off -> nothing added", len(L.eval("GameTooltip.lines")) == 0)
run(r"""
SHOP = widget(); SHOP.lines = {}; SHOP.hooks = {}
function SHOP:AddLine(t) self.lines[#self.lines + 1] = t end
function SHOP:GetName() return "ShoppingTooltip1" end
function SHOP:HookScript(k, f) self.hooks[k] = f end
TTPOST[1](SHOP, { id = 12930 })
""")
check("comparison tooltip (Equipped): SG's lines added", any("Marsh & Swamp" in str(l) for l in L.eval("SHOP.lines").values()))
run('SHOP.lines = {}; SHOP.hooks.OnTooltipCleared(SHOP); TTPOST[1](SHOP, { id = 12930 })')
check("...and again the next time it shows the same item", any("Marsh & Swamp" in str(l) for l in L.eval("SHOP.lines").values()), L.eval("SHOP.lines"))

# 13d2. the bonus written into the game's own green line
run(r"""
SAVED_BIOMES, SAVED_RECS = SG_NS.ctx.biomes, SG_NS.recs
function BONUS(state, id, text)
  SG_NS.ctx.biomes = state.biomes or {}
  SG_NS.recs = { situation = { conds = state.biomes or {}, types = state.types or {}, fams = state.fams or {} } }
  return SG_NS.BonusLineText(id, text)
end
""")
G_ = "|cff808080"; W_ = "|cffffffff"
JEWEL = "Equip: Increases damage and healing done by magical spells and effects by up to 8. This effect is tripled in Forest and Grassland areas."
def bonus(state, id_, text): return L.eval("BONUS")(L.eval(state), id_, text)
check("green line, elsewhere: the usual 8, the forest 24 grey, (Inactive) grey",
      bonus("{}", 270225, JEWEL) == "Equip: Increases damage and healing done by magical spells and effects by up to 8. " + G_ + "24 in Forest and Grassland areas.|r " + G_ + "(Inactive)|r",
      bonus("{}", 270225, JEWEL))
check("green line, in a forest: the 24 white, the usual 8 grey, (Active) white",
      bonus("{ biomes = { FOREST = true } }", 270225, JEWEL) == "Equip: Increases damage and healing done by magical spells and effects by up to " + W_ + "24|r in Forest and Grassland areas. " + G_ + "8 elsewhere.|r " + W_ + "(Active)|r",
      bonus("{ biomes = { FOREST = true } }", 270225, JEWEL))
UTHER = "Equip: 2% chance when struck in melee to gain a holy shield, absorbing 216 damage for 10 sec. This chance is doubled in Wasteland and Haunted areas."
check("a doubled chance: only the chance doubles (2% -> 4%), not the shield or its 10 sec",
      bonus("{ biomes = { HAUNTED = true } }", 11302, UTHER) == "Equip: " + W_ + "4%|r chance when struck in melee to gain a holy shield, absorbing 216 damage for 10 sec in Wasteland and Haunted areas. " + G_ + "2% elsewhere.|r " + W_ + "(Active)|r",
      bonus("{ biomes = { HAUNTED = true } }", 11302, UTHER))
HAMMER = "Chance on hit: Smites a target for 105 Holy damage. Deals 2 times as much damage to Undead."
check("damage against a creature type: 210 to Undead while it isn't your target",
      bonus("{}", 276419, HAMMER) == "Chance on hit: Smites a target for 105 Holy damage. " + G_ + "210 to Undead.|r " + G_ + "(Inactive)|r", bonus("{}", 276419, HAMMER))
check("...and 210 against Undead when it is",
      bonus("{ types = { [6] = 1 } }", 276419, HAMMER) == "Chance on hit: Smites a target for " + W_ + "210|r Holy damage against Undead. " + G_ + "105 against others.|r " + W_ + "(Active)|r",
      bonus("{ types = { [6] = 1 } }", 276419, HAMMER))
SEAL = "Equip: Increases all Resistances by 4. Gain an additional 8 to all Resistances in Forest and Grassland areas."
check("an additional amount is added up: 4 + 8 = 12",
      bonus("{}", 271906, SEAL) == "Equip: Increases all Resistances by 4. " + G_ + "12 in Forest and Grassland areas.|r " + G_ + "(Inactive)|r", bonus("{}", 271906, SEAL))
ROSE = "Equip: Increases mount speed by 7% in Desert areas."
check("a bonus that only works there: all grey while it's off",
      bonus("{}", 274648, ROSE) == "Equip: " + G_ + "Increases mount speed by 7% in Desert areas.|r " + G_ + "(Inactive)|r", bonus("{}", 274648, ROSE))
check("...its number white while it's on",
      bonus("{ biomes = { DESERT = true } }", 274648, ROSE) == "Equip: Increases mount speed by " + W_ + "7%|r in Desert areas. " + W_ + "(Active)|r",
      bonus("{ biomes = { DESERT = true } }", 274648, ROSE))
ORB = "Use: Restores 340 Mana. This effect is doubled in Wasteland and Haunted areas. (5 Min Cooldown)"
check("the cooldown stays at the end",
      bonus("{}", 20512, ORB) == "Use: Restores 340 Mana. " + G_ + "680 in Wasteland and Haunted areas.|r " + G_ + "(Inactive)|r (5 Min Cooldown)", bonus("{}", 20512, ORB))
EMBLEM = "Equip: Chance on harmful spellcast to increase your spell damage and healing by up to 35 for 10 sec. This spell damage increase is doubled against Dragonkin."
check("only one stat doubles (Draconic Infused Emblem): 70 spell damage against Dragonkin, healing stays 35",
      bonus("{}", 22268, EMBLEM) == "Equip: Chance on harmful spellcast to increase your spell damage and healing by up to 35 for 10 sec. " + G_ + "70 spell damage against Dragonkin.|r " + G_ + "(Inactive)|r",
      bonus("{}", 22268, EMBLEM))
check("...and the 70 white while you target Dragonkin",
      bonus("{ types = { [2] = 1 } }", 22268, EMBLEM) == "Equip: Chance on harmful spellcast to increase your spell damage and healing by up to 35 for 10 sec. " + W_ + "70|r spell damage against Dragonkin. " + W_ + "(Active)|r",
      bonus("{ types = { [2] = 1 } }", 22268, EMBLEM))
CRUSADER = "Chance on hit: Increases Attack Power by 100, and Attack Power against Undead by an additional 100 for 12 sec."
check("an additional amount in the same sentence is added up: 200 Attack Power against Undead",
      bonus("{}", 13246, CRUSADER) == CRUSADER + " " + G_ + "200 Attack Power against Undead.|r " + G_ + "(Inactive)|r", bonus("{}", 13246, CRUSADER))
HALVED = "Use: Marks a target for delivery. After landing 6 to 8 spells or attacks, deal 467 Fire damage. Number of spells or attacks is halved in Snowy areas."
check("halved: 6 to 8 spells or attacks becomes 3 to 4 in Snowy areas",
      bonus("{}", 274760, HALVED) == "Use: Marks a target for delivery. After landing 6 to 8 spells or attacks, deal 467 Fire damage. " + G_ + "3 to 4 spells or attacks in Snowy areas.|r " + G_ + "(Inactive)|r",
      bonus("{}", 274760, HALVED))
OFTEN = "Equip: Sometimes heals bearer of 198 damage when damaging an enemy in melee. This effect occurs twice as often in Strongholds and Cities."
check("a wording with no number to work out: the game's text, the Strongholds sentence grey",
      bonus("{}", 19287, OFTEN) == "Equip: Sometimes heals bearer of 198 damage when damaging an enemy in melee. " + G_ + "This effect occurs twice as often in Strongholds and Cities.|r " + G_ + "(Inactive)|r",
      bonus("{}", 19287, OFTEN))
check("lines that aren't about the bonus are left alone",
      bonus("{}", 270225, "Equip: +7 Critical Strike.") is None and bonus("{}", 270225, "Unique-Equipped") is None and bonus("{}", 999999999, JEWEL) is None)
check("a line SG already rewrote isn't rewritten again", bonus("{}", 270225, bonus("{}", 270225, JEWEL)) is None)
run(r"""
TT2 = widget(); TT2.lines = {}; TT2.n = 0
function TT2:GetName() return "ShoppingTooltip2" end
function TT2:NumLines() return self.n end
function TT2:AddLine(t) self.lines[#self.lines + 1] = t end
function TT2:Show() self.shown = (self.shown or 0) + 1 end
local function fs(t) return { t = t, GetText = function(s) return s.t end, SetText = function(s, v) s.t = v end } end
for i, t in ipairs({ "Jewel of the Guard Captain", "Item Level 51", "Trinket", JEWEL_TEXT }) do _G["ShoppingTooltip2TextLeft" .. i] = fs(t); TT2.n = i end
ShoppingTooltip2TextRight1 = fs(""); ShoppingTooltip2TextRight1.Show = function() end
""".replace("JEWEL_TEXT", '"' + JEWEL + '"'))
run('SG_NS.ctx.biomes = {}; SG_NS.recs = { situation = {} }; TTPOST[1](TT2, { id = 270225 })')
check("in a real tooltip: the game's green line is rewritten, and SG adds no block underneath",
      "24 in Forest and Grassland areas." in L.eval("ShoppingTooltip2TextLeft4.t") and len(L.eval("TT2.lines")) == 0 and L.eval("TT2.shown") == 1,
      [L.eval("ShoppingTooltip2TextLeft4.t"), list(L.eval("TT2.lines").values())])
run('SG_NS.db.tooltipLine = false; ShoppingTooltip2TextLeft4.t = "' + JEWEL + '"; TT2.sgDone = nil; TTPOST[1](TT2, { id = 270225 }); SG_NS.db.tooltipLine = true')
check("...switched off: the game's line stays as the game wrote it", L.eval("ShoppingTooltip2TextLeft4.t") == JEWEL)
# the label on the right of the item's name
check("label: one biome, its name", "Forest & Grassland" in (L.eval("ShoppingTooltip2TextRight1 and ShoppingTooltip2TextRight1.t") or ""), L.eval("ShoppingTooltip2TextRight1 and ShoppingTooltip2TextRight1.t"))
t2 = L.eval("(SG_NS.TooltipTagText(11302))")
check("label: two biomes, both names", "Wasteland" in t2 and "Haunted" in t2 and "|T" in t2, t2)
check("label: night and creature types get one too", "Night" in L.eval("(SG_NS.TooltipTagText(278203))") and "Undead" in L.eval("(SG_NS.TooltipTagText(276419))"))
run('SG_NS.Items[990001] = { n = "Test", slot = "TRINKET", conds = { "FOREST", "SNOWY", "MOUNTAIN" } }')
t3 = L.eval("(SG_NS.TooltipTagText(990001))")
check("label: three biomes, icons only", t3.count("|T") == 3 and "Snowy" not in t3, t3)
check("...names while Shift is held", "Snowy" in L.eval("(SG_NS.TooltipTagText(990001, true))"))
run(r"""
ShoppingTooltip2TextRight1.t = ""; TT2.sgDone = nil; TT2.sgTagText = nil
function TT2:IsShown() return true end
SGTT_SAVED = rawget(_G, "ShoppingTooltip2"); ShoppingTooltip2 = TT2
TTPOST[1](TT2, { id = 990001 })
""")
check("in a tooltip: three biomes show as icons", "Snowy" not in L.eval("ShoppingTooltip2TextRight1.t"))
run('IsShiftKeyDown = function() return true end; FIRE("MODIFIER_STATE_CHANGED", "LSHIFT", 1)')
check("...pressing Shift swaps in the names", "Snowy" in L.eval("ShoppingTooltip2TextRight1.t"), L.eval("ShoppingTooltip2TextRight1.t"))
run('IsShiftKeyDown = nil; FIRE("MODIFIER_STATE_CHANGED", "LSHIFT", 0)')
check("...letting go shows the icons again", "Snowy" not in L.eval("ShoppingTooltip2TextRight1.t"))
run('ShoppingTooltip2TextRight1.t = "Shield"; TT2.sgDone = nil; TT2.sgTagText = nil; TTPOST[1](TT2, { id = 270225 })')
check("label: never replaces something the game put there", L.eval("ShoppingTooltip2TextRight1.t") == "Shield")
run('SG_NS.Items[990001] = nil; ShoppingTooltip2 = SGTT_SAVED')
run('SG_NS.ctx.biomes, SG_NS.recs = SAVED_BIOMES, SAVED_RECS')

# 13e. gear sets: bonus gear only, from worn / bags / bank; the bank panel beside the bank window
run(r"""
W.combat = false
INV.items = {}; INV.equipped = {}; INV.bags = { [0] = {}, [1] = {} }; INV.secretTips = false; INV.bagsFull = false
INV.items[12930] = { name = "Briarwood Reed", loc = "INVTYPE_TRINKET" }
INV.items[12709] = { name = "Pip's Skinner", loc = "INVTYPE_WEAPON", tip = { "Equip: +30 Attack Power when fighting Beasts." } }
INV.items[18469] = { name = "Royal Seal of Eldre'Thalas", loc = "INVTYPE_TRINKET" }
INV.items[900022] = { name = "Test Stamina Trinket", loc = "INVTYPE_TRINKET", tip = { "Equip: +10 Stamina." } }
INV.items[900001] = { name = "Test Ghoulbane Band", loc = "INVTYPE_FINGER", tip = { "Equip: +40 Attack Power against Undead." } }
INV.items[900020] = { name = "Test Lost Ring", loc = "INVTYPE_FINGER", tip = { "Equip: +20 Attack Power against Demons." } }
INV.items[900021] = { name = "Test Plain Boots", loc = "INVTYPE_FEET", tip = { "Equip: +5 Agility." } }
INV.equipped[13] = 12930
INV.bags[0] = { 12709, 900022, nil, nil, 900021 }
C_Container.UseContainerItem = function(bag, slot)
  local id = INV.bags[bag][slot]; if not id then return end
  for i = 1, 16 do if INV.bags[0][i] == nil then INV.bags[0][i] = id; INV.bags[bag][slot] = nil; MOVED = (MOVED or 0) + 1; return end end
end
SG_NS.char.bank = nil; SG_NS.char.sets = nil
SG_NS.ScanInventory(); RUN_TIMERS()
""")
def names(lst): return sorted(str(lst[i].name) for i in range(1, len(lst) + 1)) if lst else []
check("sets: Worn tab lists only bonus gear you're wearing", names(L.eval('SG_NS:BonusGear("worn")')) == ["Briarwood Reed"], names(L.eval('SG_NS:BonusGear("worn")')))
check("sets: Bags tab skips gear without a bonus", names(L.eval('SG_NS:BonusGear("bags")')) == ["Pip's Skinner"], names(L.eval('SG_NS:BonusGear("bags")')))
check("sets: Bank tab empty before your first bank visit", len(L.eval('SG_NS:BonusGear("bank")')) == 0)
run(r"""
BankFrame = widget(); BankFrame.shown = true
INV.bags[-1] = { 18469, 900022, 900001 }
FIRE("BANKFRAME_OPENED"); RUN_TIMERS(); RUN_TIMERS()
""")
check("bank snapshot: bonus gear only (the Stamina trinket is left out)", names(L.eval('SG_NS:BonusGear("bank")')) == ["Royal Seal of Eldre'Thalas", "Test Ghoulbane Band"], names(L.eval('SG_NS:BonusGear("bank")')))
g, col, txt = L.eval('SG_NS.BonusLabel(SG_NS.ItemData(900001) or SG_NS.char.bank.items[2].data)')
check("bonus line for a creature item: 'Undead · +40 attack power'", txt == "Undead · +40 attack power", (g, txt))
g, col, txt = L.eval('SG_NS.BonusLabel(SG_NS.Items[19120])')
check("bonus line reads like the item: 'Forest & Grassland · Attack power tripled'", txt == "Forest & Grassland · Attack power tripled", txt)
g, col, txt = L.eval('SG_NS.BonusLabel(SG_NS.Items[12930])')
check("bonus line for a biome item names the biome", "Swamp" in str(txt), txt)
run(r"""
TSET = SG_NS:NewSet(); TSET.name = "Maraudon"
SG_NS:AddToSet(TSET, { { id = 12930 }, { id = 12709 }, { id = 18469 }, { id = 900020 }, { id = 12930 } })
""")
st = L.eval("SG_NS:SetStatus(TSET)")
check("set: duplicates skipped, worn / bags / bank / missing counted", L.eval("#TSET.items") == 4 and (st.worn, st.bags, st.bank, st.missing) == (1, 1, 1, 1), (L.eval("#TSET.items"), st.worn, st.bags, st.bank, st.missing))
check("bank panel: shown beside the bank window", L.eval("SituationalGearBank and SituationalGearBank:IsShown()") is True and L.eval("SituationalGearBank.lastPoint[2] == BankFrame") is True and L.eval("SituationalGearBank.lastPoint[3]") == "TOPRIGHT")
check("bank panel: summary line", L.eval("SituationalGearBank.summary.text") == "1 item for 1 set is in your bank.", L.eval("SituationalGearBank.summary.text"))
rows = [(L.eval(f"SituationalGearBank.rows[{i}].title.text"), L.eval(f"SituationalGearBank.rows[{i}].tag.text"), L.eval(f"SituationalGearBank.rows[{i}].status.text")) for i in range(1, 6)]
check("bank panel: set header then each item tagged Worn / Bags / Bank / Missing",
      rows[0][0] == "Maraudon" and rows[0][2] == "1 in bank" and [r[1] for r in rows[1:]] == ["Worn", "Bags", "Bank", "Missing"], rows)
check("bank panel: missing item says it's not in bank or bags", L.eval("SituationalGearBank.rows[5].note.text") == "not in bank or bags")
check("bank panel: Take out all 1", L.eval("SituationalGearBank.all.text.text") == "Take out all 1", L.eval("SituationalGearBank.all.text.text"))
run('MOVED = 0; CLICK(SituationalGearBank.all); RUN_TIMERS(); FIRE("PLAYERBANKSLOTS_CHANGED"); FIRE("BAG_UPDATE_DELAYED"); RUN_TIMERS()')
check("Take out all: the Royal Seal moved into your bags, nothing else", L.eval("MOVED") == 1 and L.eval("(SG_NS:ItemLocation(18469))") == "bags" and L.eval("INV.bags[-1][3]") == 900001, (L.eval("MOVED"), L.eval("SG_NS:ItemLocation(18469)"), L.eval("INV.bags[-1][3]")))
check("bank panel: refreshed after the move", L.eval("SituationalGearBank.summary.text") == "Nothing from your sets is in your bank.", L.eval("SituationalGearBank.summary.text"))
run('INV.bagsFull = true; MOVED = 0; SG_NS:AddToSet(TSET, { { id = 900001 } }); CLICK(SituationalGearBank.all); RUN_TIMERS(); INV.bagsFull = false')
check("Take out: nothing moves with full bags", L.eval("MOVED") == 0)
check("bank panel: New set in the footer on the Gear sets tab", L.eval("SituationalGearBank.new:IsShown()") is True and L.eval("SituationalGearBank.new.text.text") == "New set")
run('NSETS = #SG_NS.Sets(); CLICK(SituationalGearBank.new)')
check("bank panel: New set opens the Gear sets page with a new set selected", L.eval("SituationalGearWindow:IsShown()") is True and L.eval("SG_NS._optionsUI.page") == "sets" and L.eval("#SG_NS.Sets()") == L.eval("NSETS") + 1 and L.eval("SG_NS._optionsUI.sets.sel") == L.eval("#SG_NS.Sets()"), (L.eval("SG_NS._optionsUI.page"), L.eval("#SG_NS.Sets()")))
run('SG_NS:DeleteSet(SG_NS.Sets()[#SG_NS.Sets()]); SituationalGearWindow:Hide(); SG_NS:RefreshBank()')
run('W.combat = true; FIRE("PLAYER_REGEN_DISABLED")')
check("bank panel: hidden in combat", L.eval("SituationalGearBank:IsShown()") is False)
run('W.combat = false; FIRE("PLAYER_REGEN_ENABLED"); RUN_TIMERS()')
check("...back after combat while the bank is open", L.eval("SituationalGearBank:IsShown()") is True)
run('FIRE("BANKFRAME_CLOSED")')
check("bank closed: panel hidden, the bank item is still known to be in your bank", L.eval("SituationalGearBank:IsShown()") is False and L.eval("(SG_NS:ItemLocation(900001))") == "bank", (L.eval("SituationalGearBank:IsShown()"), L.eval("SG_NS:ItemLocation(900001)")))
run('SG_NS.db.bankPanel = false; FIRE("BANKFRAME_OPENED"); RUN_TIMERS(); RUN_TIMERS()')
check("Bank panel switched off: not shown", L.eval("SituationalGearBank:IsShown()") is False)
run('FIRE("BANKFRAME_CLOSED"); SG_NS.db.bankPanel = true')

# the Gear sets page
run('SG_NS:OpenOptions("sets")')
U = "SG_NS._optionsUI.sets"
check("Gear sets page: the set listed with its status", L.eval(U + ".rows[1].name.text") == "Maraudon" and "missing" in str(L.eval(U + ".rows[1].what.text")), (L.eval(U + ".rows[1].name.text"), L.eval(U + ".rows[1].what.text")))
items = [(L.eval(f"{U}.items[{i}].name.text"), L.eval(f"{U}.items[{i}].tag.text")) for i in range(1, 6)]
check("Gear sets page: items with where they are", items == [("Briarwood Reed", "Worn"), ("Pip's Skinner", "In bags"), ("Royal Seal of Eldre'Thalas", "In bags"), ("item 900020", "Missing"), ("item 900001", "In bank")] or [i[1] for i in items] == ["Worn", "In bags", "In bags", "Missing", "In bank"], items)
check("Gear sets page: footer says what's left to put on", "to put on" in str(L.eval(U + ".status.text")), L.eval(U + ".status.text"))
run(f'CLICK({U}.addMore)')
check("picker: tabs show counts, Worn first", L.eval(U + ".pick:IsShown()") is True and L.eval(U + ".tabs[1].text.text") == "Worn 1" and L.eval(U + ".tabs[2].text.text") == "Bags 2" and L.eval(U + ".tabs[3].text.text") == "Bank 1", (L.eval(U + ".tabs[1].text.text"), L.eval(U + ".tabs[2].text.text"), L.eval(U + ".tabs[3].text.text")))
check("picker: item already in the set is marked", L.eval(U + ".picks[1].inSet.text") == "In set")
run(f'CLICK({U}.picks[1])')
check("picker: unticking an item in the set marks it for removal", L.eval(U + ".picks[1].inSet.text") == "Removing" and L.eval(U + ".add.text.text") == "Remove 1 item" and "1 to remove" in str(L.eval(U + ".hint.text")), (L.eval(U + ".picks[1].inSet.text"), L.eval(U + ".add.text.text")))
run(f'CLICK({U}.picks[1])')
check("picker: ticking it again keeps it", L.eval(U + ".picks[1].inSet.text") == "In set" and L.eval(U + ".add.text.text") == "Add")
run(f'CLICK({U}.tabs[3])')
check("picker: Bank tab says it's from your last visit", L.eval(U + ".hint.text") == "From your last bank visit")
run('TSET2 = SG_NS:NewSet(); TSET2.name = "Nights"; SG_NS._optionsUI.sets.sel = 2; SG_NS._optionsUI.sets.picking = false; SG_NS:RefreshOptions()')
check("new set: empty state with Add items", L.eval(U + ".empty:IsShown()") is True)
run(f'CLICK({U}.addItems); CLICK({U}.tabs[2]); CLICK({U}.picks[1]); SG_NS:RefreshOptions()')
check("picker: ticking shows 'Add 1 item'", L.eval(U + ".add.text.text") == "Add 1 item", L.eval(U + ".add.text.text"))
run(f'CLICK({U}.add)')
check("picker: Add puts it in the set and closes the picker", L.eval("#TSET2.items") == 1 and L.eval(U + ".pick:IsShown()") is False)
run(f'CLICK({U}.addMore); CLICK({U}.tabs[2]); CLICK({U}.picks[1]); CLICK({U}.add)')
check("picker: Remove takes it out of the set", L.eval("#TSET2.items") == 0)
run(f'CLICK({U}.addItems); CLICK({U}.tabs[2]); CLICK({U}.picks[1]); CLICK({U}.add)')
run(f'EQUIPS = {{}}; SG_NS.char.swappedOut = {{}}; CLICK({U}.equip); EQUIP_EVENTS()')
check("Equip set: puts the bag item on", any("@16" in str(e) or "@17" in str(e) for e in L.eval("EQUIPS").values()) and L.eval("(SG_NS:ItemLocation(TSET2.items[1].id))") == "worn", list(L.eval("EQUIPS").values()))
check("Equip set: no put-back offer for a set you chose", L.eval("(function() local t = SG_NS.char.swappedOut or {}; return next(t) == nil end)()") is True, L.eval("(function() local o = {}; for k, v in pairs(SG_NS.char.swappedOut or {}) do o[#o+1] = k .. '=' .. tostring(v.id) end; return table.concat(o, ',') end)()"))
run(f'CLICK({U}.delete)')
check("Delete removes the set", L.eval("#SG_NS.Sets()") == 1 and L.eval(U + ".rows[1].name.text") == "Maraudon")
run(f'SG_NS:RemoveFromSet(TSET, 4); SG_NS:RefreshOptions()')
check("remove an item from a set", L.eval("#TSET.items") == 4)

run("function MK(h) return SG_NS._marks[h] or {} end")
# 13f. Deposit (bonus gear from your bags into the bank) and the Bonus gear tab on the bags
run(r"""
INV.equipped = { [13] = 12930 }
INV.bags[0] = { 12709, 900022, 18469, nil, 900021 }
INV.bags[-1] = { nil, nil, 900001 }
C_Container.UseContainerItem = function(bag, slot)
  local id = INV.bags[bag][slot]; if not id then return end
  local dest = (bag >= 0 and SG_NS.bankOpen) and INV.bags[-1] or INV.bags[0]
  for i = 1, 16 do if dest[i] == nil then dest[i] = id; INV.bags[bag][slot] = nil; MOVED = (MOVED or 0) + 1; return end end
end
SG_NS.ScanInventory(); RUN_TIMERS()
FIRE("BANKFRAME_OPENED"); RUN_TIMERS(); RUN_TIMERS()
CLICK(SituationalGearBank.tabs[2])
""")
B = "SituationalGearBank"
check("Deposit tab: counts the bonus gear in your bags", L.eval(B + ".tabs[2].text.text") == "Deposit 2", L.eval(B + ".tabs[2].text.text"))
drows = [(L.eval(f"{B}.rows[{i}].name.text"), L.eval(f"{B}.rows[{i}].inSet.text"), L.eval(f"{B}.rows[{i}]:IsShown()")) for i in (1, 2, 3)]
check("Deposit tab: lists only bonus gear, with the set it's in", drows[0][0] == "Pip's Skinner" and drows[1][0] == "Royal Seal of Eldre'Thalas" and drows[1][1] == "Maraudon" and drows[2][2] is False, drows)
check("Deposit tab: all ticked, 'Deposit 2', free bank slots", L.eval(B + ".all.text.text") == "Deposit 2" and L.eval(B + ".free.text") == "15 free bank slots", (L.eval(B + ".all.text.text"), L.eval(B + ".free.text")))
run(f'CLICK({B}.rows[2])')
check("untick one: 'Deposit 1', summary says one is kept", L.eval(B + ".all.text.text") == "Deposit 1" and "Keeping 1" in str(L.eval(B + ".summary.text")), (L.eval(B + ".all.text.text"), L.eval(B + ".summary.text")))
run(f'MOVED = 0; CLICK({B}.all); RUN_TIMERS(); FIRE("BAG_UPDATE_DELAYED"); RUN_TIMERS()')
check("Deposit: the ticked item went into the bank, the kept one stayed", L.eval("MOVED") == 1 and L.eval("(SG_NS:ItemLocation(12709))") == "bank" and L.eval("(SG_NS:ItemLocation(18469))") == "bags", (L.eval("MOVED"), L.eval("(SG_NS:ItemLocation(12709))")))
check("Deposit tab after: 'Keeping the last bonus item in your bags.'", L.eval(B + ".summary.text") == "Keeping the last bonus item in your bags." and L.eval(B + ".tabs[2].text.text") == "Deposit 1", L.eval(B + ".summary.text"))
run(f'CLICK({B}.tabs[1])')
check("back on Gear sets: set header and item tags again", L.eval(B + ".rows[1].title.text") == "Maraudon" and L.eval(B + ".rows[2].tag:IsShown()") is not False and L.eval(B + ".rows[2].box:IsShown()") is False)
run('FIRE("BANKFRAME_CLOSED")')

run(r"""
BTN.visible = true
INV.bags[0][1] = 900022
SG_NS:RefreshBadges(); RUN_TIMERS()
""")
check("Bonus gear tab: shown on the bag window", L.eval("SituationalGearBagTab and SituationalGearBagTab:IsShown()") is True)
run('CLICK(SituationalGearBagTab); RUN_TIMERS()')
check("tab on: gear without a bonus is dimmed", L.eval("SG_NS.highlight") is True and L.eval("MK(BTN).dim and MK(BTN).dim:IsShown()") is True and not L.eval("MK(BTN).edge and MK(BTN).edge:IsShown()"))
run('INV.bags[0][1] = 18469; SG_NS:RefreshBadges(); RUN_TIMERS()')
check("tab on: bonus gear gets the edge, not dimmed", L.eval("MK(BTN).edge:IsShown()") is True and L.eval("MK(BTN).dim:IsShown()") is False)
bg = L.eval("(function() local b = BAGANATOR.onInit(widget()); return BAGANATOR.onUpdate(b, { itemID = 900001 }), b:IsShown() end)()")
check("Baganator: with the tab on, the corner badge shows on a creature-bonus item too", bg[0] is True and bg[1] is True, bg)
run('CLICK(SituationalGearBagTab); RUN_TIMERS()')
check("tab off: edges and dimming gone", L.eval("SG_NS.highlight") is False and L.eval("MK(BTN).edge:IsShown()") is False and L.eval("MK(BTN).dim:IsShown()") is False)
bg2 = L.eval("(function() local b = BAGANATOR.onInit(widget()); return BAGANATOR.onUpdate(b, { itemID = 900001 }) end)()")
check("Baganator: tab off, no badge for a non-biome item", not bg2, bg2)
run('SG_NS.db.bagTab = false; SG_NS.RefreshBagTab()')
check("Display switch off: no tab", L.eval("SituationalGearBagTab:IsShown()") is False)
run('SG_NS.db.bagTab = true; BTN.visible = false; SG_NS.RefreshBagTab()')
check("bags closed: tab hidden", L.eval("SituationalGearBagTab:IsShown()") is False)

# 13g. Baganator: the Bonus gear button in its own button row, and dimming through the corner hook
run(r"""
REGIONS = {}; SKINNED = {}; LAYOUTS = 0
Baganator.API.RegisterRegion = function(label, id, view, pos, frame) REGIONS[#REGIONS+1] = { id = id, view = view, pos = pos, frame = frame } end
Baganator.API.RequestLayoutUpdate = function() LAYOUTS = LAYOUTS + 1 end
Baganator.Skins = { AddFrame = function(kind, frame, tags) SKINNED[#SKINNED+1] = kind end }
BTN.visible = true; SG_NS.RefreshBagTab()
SG_NS.SetupBaganatorButton()
""")
check("Baganator: button registered in its bottom-left button row, skinned as an icon button", L.eval("#REGIONS") == 1 and L.eval("REGIONS[1].view") == "backpack" and L.eval("REGIONS[1].pos") == "bottom_left" and L.eval("SKINNED[1]") == "IconButton" and L.eval("LAYOUTS") >= 1)
check("Baganator: tooltip says what it does", L.eval("SituationalGearBaganatorButton.tooltipHeader") == "Bonus gear")
run('SG_NS.RefreshBagTab()')
check("Baganator: the floating tab isn't used", L.eval("SituationalGearBagTab:IsShown()") is False)
run(r"""
BAGBTN1 = widget(); BAGBTN2 = widget()
BADGE1 = BAGANATOR.onInit(BAGBTN1); BADGE2 = BAGANATOR.onInit(BAGBTN2)
CLICK(SituationalGearBaganatorButton)
BAGANATOR.onUpdate(BADGE1, { itemID = 18469 }); BAGANATOR.onUpdate(BADGE2, { itemID = 900022 })
""")
check("Baganator: click lights up bonus gear and dims the rest", L.eval("SG_NS.highlight") is True and L.eval("MK(BAGBTN1).edge:IsShown()") is True and L.eval("MK(BAGBTN2).dim:IsShown()") is True and not L.eval("MK(BAGBTN1).dim and MK(BAGBTN1).dim:IsShown()"))
run('CLICK(SituationalGearBaganatorButton); BAGANATOR.onUpdate(BADGE1, { itemID = 18469 }); BAGANATOR.onUpdate(BADGE2, { itemID = 900022 })')
check("Baganator: click again, back to normal", L.eval("SG_NS.highlight") is False and L.eval("MK(BAGBTN1).edge:IsShown()") is False and L.eval("MK(BAGBTN2).dim:IsShown()") is False)
run('SG_NS.db.bagTab = false; SG_NS.RefreshBagTab()')
check("Baganator: Display switch off hides the button", L.eval("SituationalGearBaganatorButton:IsShown()") is False)
run('SG_NS.db.bagTab = true; SG_NS.RefreshBagTab()')

# 13h. EllesmereUI Bags: an icon in its header row, highlight drawn through its overlay hook
run(r"""
EUI_HEADER = widget(); EUI_EDGE = widget(); EUI_SEARCH = widget()
EUI_SEARCH.GetNumPoints = function() return 2 end
EUI_SEARCH.GetPoint = function(self, i) if i == 2 then return "RIGHT", EUI_EDGE, "LEFT", -6, 0 end return "LEFT", EUI_HEADER, "TOPLEFT", 45, -39 end
EUI_OVERLAYS = {}; EUI_SYNCS = 0
EllesmereUI = { GetAccentColor = function() return 0.05, 0.82, 0.62 end, ShowWidgetTooltip = function(o, t) EUI_TIP = t end, HideWidgetTooltip = function() end }
EUI_Bags = widget()
EUI_Bags.RegisterItemOverlayIcon = function(name, fn) EUI_OVERLAYS[name] = fn end
EUI_Bags._bagsBtn = widget(); EUI_Bags._bagsBtn.GetParent = function() return EUI_HEADER end
EUI_Bags._searchBox = EUI_SEARCH
EUI_Bags.SyncHeaderIcons = function(self) EUI_SYNCS = EUI_SYNCS + 1 end
EUI_Bags.HookScript = function() end
SG_NS.SetupEllesmereButton()
""")
check("EllesmereUI Bags: header icon made, placed left of its other icons, search box shortened to fit",
      L.eval("SituationalGearEUIButton ~= nil") is True and L.eval("SituationalGearEUIButton.lastPoint[2] == EUI_EDGE") is True and L.eval("SituationalGearEUIButton.lastPoint[1]") == "RIGHT" and L.eval("EUI_SEARCH.lastPoint[2] == SituationalGearEUIButton") is True)
check("EllesmereUI Bags: no Baganator button or floating tab", L.eval("SG_NS.SetupBaganatorButton() == nil") is True)
run(r"""
EUIBTN1 = widget(); EUIBTN1._textOverlay = widget()
EUIBTN2 = widget(); EUIBTN2._textOverlay = widget()
SG_NS.EUIPaint(EUIBTN1, { bag = 0, slot = 1, info = { itemID = 18469 } })
SG_NS.EUIPaint(EUIBTN2, { bag = 0, slot = 2, info = { itemID = 900022 } })
CLICK(SituationalGearEUIButton)
""")
M = "SG_NS._marks"
check("EllesmereUI Bags: click lights up bonus gear and dims the rest, drawn on its text overlay",
      L.eval("SG_NS.highlight") is True and L.eval(M + "[EUIBTN1._textOverlay].edge:IsShown()") is True and L.eval(M + "[EUIBTN2._textOverlay].dim:IsShown()") is True)
check("EllesmereUI Bags: nothing stored on its item buttons", L.eval("rawget(EUIBTN1, 'sgEdge') == nil and rawget(EUIBTN1, 'sgDim') == nil and rawget(EUIBTN1, 'sgBadge') == nil") is True)
run('CLICK(SituationalGearEUIButton)')
check("EllesmereUI Bags: click again, back to normal", L.eval("SG_NS.highlight") is False and L.eval(M + "[EUIBTN1._textOverlay].edge:IsShown()") is False and L.eval(M + "[EUIBTN2._textOverlay].dim:IsShown()") is False)
run('EUI_Bags = nil; EllesmereUI = nil')

# 13i. atrocityEssentials bags: header icon from its own builder, highlight on its slot holders, bank docking
run(r"""
AE_HEADER = widget(); AE_WIN = widget(); AE_KEYRING = widget(); AE_BAGS = widget()
AE_BG = { active = true, header = AE_HEADER, win = AE_WIN, keyringBtn = AE_KEYRING, bagsBtn = AE_BAGS, slots = {} }
function AE_BG:Owns() return self.active end
function AE_BG.IconButton(parent, tex, tip, onClick) local b = CreateFrame("Button"); b.tex = widget(); b:SetScript("OnClick", onClick); b.parent = parent; b.texture = tex; return b end
function AE_BG:PaintSlot(rec) end
function AE_BG:UpdateKeyringButton() end
atrocityEssentials = { NS = { ResolveAccent = function() return 0.4, 0.7, 1 end }, GetModule = function(self, name) if name == "Bags" then return AE_BG end end }
SG_NS.RefreshBagTab()
""")
check("atrocity bags: header icon made with its own builder, placed after its keyring icon", L.eval("AE_BG.header ~= nil") is True and L.eval("(function() for _, fr in ipairs(FRAMES) do if fr.parent == AE_HEADER and fr.texture and fr.texture:find('NIGHT') then AEB = fr; return true end end end)()") is True and L.eval("AEB.lastPoint[2] == AE_KEYRING") is True and L.eval("AEB.lastPoint[3]") == "RIGHT")
check("atrocity bags: no floating tab", L.eval("SituationalGearBagTab:IsShown()") is False)
run(r"""
H1 = widget(); H2 = widget()
AE_BG.slots[1] = { bag = 0, slot = 1, itemID = 18469 }; AE_BG.slots[2] = { bag = 0, slot = 2, itemID = 900022 }
SG_NS.AEPaint(AE_BG, { si = 1, bag = 0, slot = 1, holder = H1, btn = widget() })
SG_NS.AEPaint(AE_BG, { si = 2, bag = 0, slot = 2, holder = H2, btn = widget() })
CLICK(AEB)
""")
check("atrocity bags: click lights up bonus gear and fades the whole slot of the rest (border too)", L.eval("SG_NS.highlight") is True and L.eval("MK(H1).edge:IsShown()") is True and L.eval("H2:GetAlpha()") == 0.25 and L.eval("H1:GetAlpha()") == 1 and not L.eval("MK(H2).dim and MK(H2).dim:IsShown()") and L.eval("AEB._on") is True)
run(r"""
local cf = CreateFrame
function CreateFrame(kind, name, parent, t) local f = cf(kind, name, parent, t); f.parentFrame = parent; return f end
OV3 = widget(); OV3.GetFrameLevel = function() return 9 end; OV4 = widget(); OV4.GetFrameLevel = function() return 9 end
AE_BG.slots[3] = { bag = 0, slot = 3, itemID = 12930 }; AE_BG.slots[4] = { bag = 0, slot = 4, itemID = 12709 }
SG_NS.AEPaint(AE_BG, { si = 3, bag = 0, slot = 3, holder = widget(), btn = widget(), ov = OV3 })
SG_NS.AEPaint(AE_BG, { si = 4, bag = 0, slot = 4, holder = widget(), btn = widget(), ov = OV4 })
CreateFrame = cf
function AEBADGE(ov) for _, f in ipairs(FRAMES) do if f.parentFrame == ov then return f end end end
""")
check("atrocity bags: biome badge drawn on its overlay frame (above the icon)", L.eval("AEBADGE(OV3) ~= nil and AEBADGE(OV3):IsShown()") is True)
check("atrocity bags: creature-type gear gets a badge too", L.eval("AEBADGE(OV4) ~= nil and AEBADGE(OV4):IsShown()") is True)
run('CLICK(AEB)')
check("atrocity bags: click again, back to normal", L.eval("SG_NS.highlight") is False and L.eval("MK(H1).edge:IsShown()") is False and L.eval("H2:GetAlpha()") == 1)
run(r"""
AE_BankFrame = widget(); AE_BankFrame.IsVisible = function() return true end
FIRE("BANKFRAME_OPENED"); RUN_TIMERS(); RUN_TIMERS()
""")
check("bank panel docks to atrocity's bank window", L.eval("SituationalGearBank.lastPoint[2] == AE_BankFrame") is True and L.eval("SituationalGearBank.lastPoint[3]") == "TOPRIGHT")
run('FIRE("BANKFRAME_CLOSED"); AE_BankFrame = nil; AE_BG.active = false; atrocityEssentials = nil')

# 13j. Gear sets tab on the character panel: a tab after the game's own, its page in place of the stats column
run(r"""
W.combat = false
INV.items = {}; INV.equipped = {}; INV.bags = { [0] = {}, [1] = {} }; INV.bagsFull = false
INV.items[12930] = { name = "Briarwood Reed", loc = "INVTYPE_TRINKET" }
INV.items[12709] = { name = "Pip's Skinner", loc = "INVTYPE_WEAPON", tip = { "Equip: +30 Attack Power when fighting Beasts." } }
INV.items[18469] = { name = "Royal Seal of Eldre'Thalas", loc = "INVTYPE_TRINKET" }
INV.equipped[13] = 12930
INV.bags[0] = { 12709, 18469 }
SG_NS.char.bank = nil; SG_NS.char.sets = nil
SG_NS.ScanInventory(); RUN_TIMERS()
local function hookable(w) w.hooks = {}; w.HookScript = function(self, k, f) self.hooks[k] = f end; return w end
AES_CALLS = {}
atrocityEssentials = { NS = { Skins = {
  Backdrop = function(f) AES_CALLS.backdrop = f; return widget() end,
  ControlFill = function() AES_CALLS.fill = true end,
  HeaderPlate = function(f) AES_CALLS.header = f; return widget() end,
  palette = { hover = { 1, 1, 1, 0.1 } } } } }
CharacterStatsPane = widget(); CharacterStatsPane.shown = true
PaperDollFrame = hookable(widget())
PaperDollFrame.EquipmentManagerPane = widget(); PaperDollFrame.EquipmentManagerPane.shown = false
PaperDollFrame.TitleManagerPane = widget(); PaperDollFrame.TitleManagerPane.shown = false
CharacterFrame = widget(); CharacterFrame.RightPaneHost = widget()
PaperDollSidebarTabs = widget()
PAPERDOLL_SIDEBARS = { { frame = "CharacterStatsPane" }, { frame = "PaperDollFrame.EquipmentManagerPane" }, { frame = "PaperDollFrame.TitleManagerPane" } }
for i = 1, 3 do local t = hookable(widget()); t.GetSize = function() return 30, 32 end; t.checked = i == 1; _G["PaperDollSidebarTab" .. i] = t end
function PaperDollFrame_SetSidebar(self, i)
  for j, e in ipairs({ CharacterStatsPane, PaperDollFrame.EquipmentManagerPane, PaperDollFrame.TitleManagerPane }) do e.shown = (j == i) end
  if HOOKS.PaperDollFrame_SetSidebar then HOOKS.PaperDollFrame_SetSidebar(self, i) end
end
function PaperDollFrame_UpdateSidebarTabs() end
CharacterTrinket0Slot = widget(); CharacterTrinket1Slot = widget(); CharacterMainHandSlot = widget()
SG_NS.SetupCharTab()
CP = SituationalGearCharSets
function CPROW(kind, test) local p = SG_NS._charPools[kind]; if not p then return nil end for i = 1, p.n do if not test or test(p[i]) then return p[i] end end end
function CPKINDS() local out = {}; for _, l in ipairs(SG_NS._charLines()) do out[#out + 1] = l.kind end; return table.concat(out, ",") end
""")
check("character panel: Gear sets tab made after the game's third tab, same size", L.eval("SituationalGearCharTab ~= nil") is True and L.eval("SituationalGearCharTab.lastPoint[2] == PaperDollSidebarTab3") is True and L.eval("SituationalGearCharTab.lastPoint[3]") == "RIGHT")
check("character panel: tab and header use atrocity's own skin", L.eval("AES_CALLS.backdrop == SituationalGearCharTab") is True and L.eval("AES_CALLS.fill") is True and L.eval("AES_CALLS.header ~= nil") is True)
check("character panel: page hidden until the tab is clicked", L.eval("CP:IsShown()") is False)
check("character panel: page has a solid background so the stats list can't show through", L.eval("CP.bg ~= nil and CP.bg ~= CP.Hide") is True)
run("CLICK(SituationalGearCharTab)")
check("tab click: our page shows, the stats pane hides, the game's tabs unselected",
      L.eval("CP:IsShown()") is True and L.eval("CharacterStatsPane:IsShown()") is False and L.eval("PaperDollSidebarTab1:GetChecked()") is False and L.eval("SG_NS.charSets.active") is True)
check("no sets yet: one line inviting a new set, Edit sets off", L.eval("CPKINDS()") == "empty" and L.eval("CP.right.usable") is False)
run("CLICK(CP.left)")
check("New set: Wearing and In your bags listed, worn bonus gear ticked", L.eval("CPKINDS()") == "sec,pick,sec,pick,pick" and L.eval("SG_NS.charSets.tick[12930]") is True and not L.eval("SG_NS.charSets.tick[18469]"), L.eval("CPKINDS()"))
check("New set: Save stays off until the set has a name", L.eval("CP.right.usable") is False and L.eval("CP.right.text.text") == "Save set · 1 item", L.eval("CP.right.text.text"))
run('CP.name:SetText("Daytime"); CP.name.scripts.OnTextChanged(CP.name)')
check("New set: named, Save on", L.eval("CP.right.usable") is True)
run("CLICK(CPROW('pick', function(r) return r.line.item.id == 18469 end))")
check("New set: ticking the Royal Seal adds it to the count", L.eval("CP.right.text.text") == "Save set · 2 items" and L.eval("SG_NS.charSets.tick[18469]") is True, L.eval("CP.right.text.text"))
run("CLICK(CP.right)")
check("Save: the set made with its name and both items, back on the list", L.eval("#SG_NS.Sets()") == 1 and L.eval("SG_NS.Sets()[1].name") == "Daytime" and L.eval("#SG_NS.Sets()[1].items") == 2 and L.eval("SG_NS.charSets.view") == "list")
check("list: the set says what's left to put on", L.eval("CPROW('set').status.text") == "1 to put on", L.eval("CPROW('set').status.text"))
run("local r = CPROW('set'); r.scripts.OnEnter(r)")
check("hovering a set marks its slots: worn in green, from bags in bronze",
      L.eval("SG_NS._charMarks[13] and SG_NS._charMarks[13]:IsShown()") is True and L.eval("SG_NS._charMarks[14] and SG_NS._charMarks[14]:IsShown()") is True)
run("local r = CPROW('set'); CLICK(r)")
check("clicking a set opens its items with where they are", L.eval("CPKINDS()") == "set,item,item" and L.eval("CPROW('item', function(r) return r.line.item.id == 18469 end).tag.text") == "Bags", L.eval("CPKINDS()"))
run("W.combat = true; CLICK(CPROW('set').equip); W.combat = false")
check("Equip in combat: says it can't, changes nothing", L.eval("CPROW('set').status.text") == "Can't change gear in combat", L.eval("CPROW('set').status.text"))
run("CLICK(CP.right)")
check("Edit sets: name, items with remove, Add gear", L.eval("CPKINDS()") == "ehead,eitem,eitem,add" and L.eval("CPROW('ehead').box.text") == "Daytime", L.eval("CPKINDS()"))
run("local b = CPROW('ehead').box; b:SetText('  Day runs '); b.scripts.OnEditFocusLost(b)")
check("Edit sets: renaming saves the trimmed name", L.eval("SG_NS.Sets()[1].name") == "Day runs")
run("local b = CPROW('ehead').box; b:SetText(''); b.scripts.OnEditFocusLost(b)")
check("Edit sets: an empty name keeps the old one", L.eval("SG_NS.Sets()[1].name") == "Day runs" and L.eval("CPROW('ehead').box.text") == "Day runs")
run("CLICK(CPROW('eitem', function(r) return r.line.item.id == 18469 end).x)")
check("Edit sets: the remove cross takes the item out", L.eval("#SG_NS.Sets()[1].items") == 1 and L.eval("CPKINDS()") == "ehead,eitem,add", L.eval("CPKINDS()"))
run("CLICK(CPROW('add'))")
check("Add gear: picker opens on Bags, only gear not in the set", L.eval("CPKINDS()") == "ehead,eitem,add,segs,pick,pick,padd" and L.eval("SG_NS.charSets.apTab") == "bags" and L.eval("CPROW('padd').go.usable") is False, L.eval("CPKINDS()"))
run("CLICK(CPROW('pick', function(r) return r.line.item.id == 12709 end)); CLICK(CPROW('padd').go)")
check("Add gear: ticked item added, picker closed", L.eval("#SG_NS.Sets()[1].items") == 2 and L.eval("SG_NS.Sets()[1].items[2].id") == 12709 and L.eval("SG_NS.charSets.apSet") is None)
run("CLICK(CPROW('ehead').del)")
check("Delete asks once more first", L.eval("#SG_NS.Sets()") == 1 and L.eval("CPROW('ehead').del.text.text") == "Delete?")
run("RUN_TIMERS()")
check("...and forgets after a few seconds", L.eval("CPROW('ehead').del.text.text") == "Delete")
run("CLICK(CPROW('ehead').del); CLICK(CPROW('ehead').del)")
check("Delete clicked twice: the set is gone", L.eval("#SG_NS.Sets()") == 0)
run("CLICK(CP.done)")
check("Done: back to the list", L.eval("SG_NS.charSets.view") == "list")
run("PaperDollSidebarTab2.hooks.OnClick(PaperDollSidebarTab2); PaperDollFrame_SetSidebar(PaperDollFrame, 2); RUN_TIMERS()")
check("clicking a game tab: our page hides, the game's page shows", L.eval("CP:IsShown()") is False and L.eval("SG_NS.charSets.active") is False and L.eval("PaperDollFrame.EquipmentManagerPane:IsShown()") is True)
run("CLICK(SituationalGearCharTab); PaperDollFrame.hooks.OnHide(PaperDollFrame)")
check("closing the panel puts back the page that was open", L.eval("CP:IsShown()") is False and L.eval("PaperDollFrame.EquipmentManagerPane:IsShown()") is True and L.eval("CharacterStatsPane:IsShown()") is False)
run("SG_NS.db.charTab = false; SG_NS.SetupCharTab()")
check("Display switch off hides the tab", L.eval("SituationalGearCharTab:IsShown()") is False)
run("SG_NS.db.charTab = true; SG_NS.SetupCharTab(); atrocityEssentials = nil")
check("...and on brings it back", L.eval("SituationalGearCharTab:IsShown()") is True)

check("Potions at the pull: off by default", L.eval("SG_NS.db.pullPotions") is False)

# 13e. Raid bosses: the game hides the type, UnitIsBossMob says "boss". SG puts the hidden type into picture
# file names (only <kind><T>-<T> files exist), so the banner, the green button and the list marks only draw
# on a match. Potions: a bar of the game's own item buttons, and the potion to drink named at the pull.
RAID_FILES = sorted(p.stem for p in (ADDON / "Media" / "Raid").glob("*.tga"))
run("RAID_FILES = {" + ", ".join(f'["{n}"] = true' for n in RAID_FILES) + "}")
run(r"""
SG_NS:HidePopup(true, true); SG_NS.char.swappedOut = nil; SG_NS.char.autoSwap = nil; SG_NS.char.held = nil
SG_NS.db.popupOff = false; SG_NS.db.raidBoss = "ask"; SG_NS.db.pullPotions = true; SG_NS.db.putBack = true; wipe(SG_NS.swap.dismissed); SG_NS.raid.quiet = false
W.class = "PALADIN"; W.combat = false
INV.items[12709] = { name = "Pip's Skinner", loc = "INVTYPE_WEAPON", tip = { "One-Hand", "37 - 70 Damage", "(41.2 damage per second)", "Equip: +20 Attack Power.", "Equip: +30 Attack Power when fighting Beasts." } }
INV.items[910002] = { name = "Test Okay Sword", loc = "INVTYPE_WEAPON", tip = { "One-Hand", "(42.0 damage per second)", "+10 Strength" } }
INV.items[910004] = { name = "Test Spell Trinket A", loc = "INVTYPE_TRINKET", tip = { "Equip: Increases damage and healing done by magical spells and effects by up to 10." } }
INV.items[910005] = { name = "Test Spell Trinket B", loc = "INVTYPE_TRINKET", tip = { "Equip: Increases damage and healing done by magical spells and effects by up to 12." } }
INV.items[22268] = { name = "Draconic Infused Emblem", loc = "INVTYPE_TRINKET", tip = { "Unique", "+15 Fire Resistance", "Chance on hit: Increases spell damage and healing done by up to 35 for 10 sec. This spell damage increase is doubled against Dragonkin." } }
INV.bagsFull = false; EQUIP_REFUSE = false; CURSOR = false
-- slaying potions: 3 Beast, 1 Elemental
INV.counts = { [250955] = 3, [250954] = 1 }
C_Item.GetItemCount = function(id) return INV.counts[id] or 0 end
COOLDOWNS = {}
C_Container.GetItemCooldown = function(id) local c = COOLDOWNS[id]; if c then return c[1], c[2], 1 end return 0, 0, 1 end
SETUP("PALADIN", { [16] = 910002, [13] = 910004, [14] = 910005 }, { 12709, 22268 })
W.zone = "Test Raid"; W.sub = ""; W.map = 2981; W.inst = true; W.itype = "raid"; W.secretIdentity = true
W.target = nil; FIRE("ZONE_CHANGED_NEW_AREA"); FIRE("PLAYER_TARGET_CHANGED"); RUN_TIMERS(); RUN_TIMERS()
function RAIDBOSS() W.target = { name = "Bandalar", hostile = true, tname = "Humanoid", tid = 7, cls = "elite", boss = true, guid = "x" }; FIRE("PLAYER_TARGET_CHANGED"); RUN_TIMERS(); RUN_TIMERS() end
function RAIDTRASH() W.target = { name = "Trash", hostile = true, tname = "Humanoid", tid = 7, cls = "elite", guid = "x" }; FIRE("PLAYER_TARGET_CHANGED"); RUN_TIMERS(); RUN_TIMERS() end
function RAIDUP() return SG_NS:RaidPickShown() end
BTN = SituationalGearRaidButton
BANNER = function() return SituationalGearRaidBanner end
LIST = function() return SituationalGearPickList end
POT = function(id) return _G["SituationalGearPotion" .. id] end
-- what the game would draw: a picture string shows only if its file exists once the type is filled in
function DRAWS(fs, realType)
  if not fs or not fs.fmt then return false end
  local v = fs.fmtArg
  if rawequal(v, SECRET) then v = realType end
  local name = string.format(fs.fmt:match("Raid\\([^:]+):"), v)
  return RAID_FILES[name] == true
end
-- the pictures in a table of font strings that would draw for a boss of this type, e.g. "g1,p4"
function DRAWN(pics, realType)
  local t = {}
  for k, fs in pairs(pics or {}) do if DRAWS(fs, realType) then t[#t + 1] = tostring(k) end end
  table.sort(t)
  return table.concat(t, ",")
end
function SET(pics) local t = {}; for k, fs in pairs(pics or {}) do if fs.fmt then t[#t + 1] = tostring(k) end end; table.sort(t); return table.concat(t, ",") end
function ROWS()
  local t = {}
  for _, r in ipairs(LIST() and LIST().rows or {}) do
    if r.shown and r.entry then t[#t + 1] = (r.entry.row and r.entry.row.label .. (r.entry.row.worn and "(worn)" or "") or ("potion" .. r.entry.pot.id)) end
  end
  return table.concat(t, ",")
end
-- true if a hidden value got stored anywhere in t
function HASSECRET(t, seen)
  seen = seen or {}
  if rawequal(t, SECRET) then return true end
  if type(t) ~= "table" or seen[t] then return false end
  seen[t] = true
  for k, v in pairs(t) do if HASSECRET(k, seen) or HASSECRET(v, seen) then return true end end
  return false
end
-- the game's rule: item buttons (and what they're anchored to) can't be shown, hidden or moved in combat
BLOCKED = {}
function GUARD(fr, label)
  if not fr or fr.guarded then return end
  fr.guarded = true
  for _, m in ipairs({ "Show", "Hide", "SetShown", "SetPoint", "ClearAllPoints", "SetAttribute" }) do
    local orig = fr[m]
    fr[m] = function(self, ...) if W.combat then BLOCKED[#BLOCKED + 1] = label .. ":" .. m end return orig(self, ...) end
  end
end
GUARD(BTN, "button")
""")
def raidup(): return bool(L.eval("RAIDUP()"))
def guard_bar(): run('GUARD(POT(250955), "beast potion"); GUARD(POT(250954), "elemental potion"); GUARD(POT(9224), "demon potion"); GUARD(LIST(), "list")')

check("in a raid with bonus gear and potions: the raid button shows", L.eval("BTN:IsShown()") is True)
check("potion bar: your two slaying potions, as the game's item buttons",
      L.eval("POT(250955) and POT(250955):IsShown()") is True and L.eval("POT(250954) and POT(250954):IsShown()") is True
      and L.eval("POT(9224) == nil") is True and L.eval("POT(250955).template") == "SecureActionButtonTemplate"
      and L.eval("POT(250955).attrs.type") == "item" and L.eval("POT(250955).attrs.item") == "item:250955")
check("...with counts", L.eval("POT(250955).count.text") == "3" and L.eval("POT(250954).count.text") == "")
guard_bar()
run('RAIDTRASH()')
check("raid trash (UnitIsBossMob false): no banner, the button stays dim", not raidup() and L.eval("SET(BTN.lit)") == "")
run('SOUNDS = {}; SG_NS.db.sound = true; RAIDBOSS()')
check("raid boss: the banner is up in the alert's spot", raidup() and L.eval("SG_NS.ctx.target.boss") is True)
check("banner: one picture per type you carry (Beast: gear and potion, Dragonkin: gear, Elemental: potion)", L.eval("SET(BANNER().pics)") == "b1,g2,p4", L.eval("SET(BANNER().pics)"))
check("...each gets the game's hidden type, which SG never sees", L.eval("rawequal(BANNER().pics.b1.fmtArg, SECRET)") is True)
check("a Humanoid boss: none of them draws (no file for it)", L.eval("DRAWN(BANNER().pics, 7)") == "", L.eval("DRAWN(BANNER().pics, 7)"))
check("a Beast boss: only the Beast banner draws", L.eval("DRAWN(BANNER().pics, 1)") == "b1")
check("an Elemental boss: the potion banner", L.eval("DRAWN(BANNER().pics, 4)") == "p4")
check("the button lights the same way", L.eval("SET(BTN.lit)") == "1,2,4" and L.eval("DRAWN(BTN.lit, 2)") == "2" and L.eval("DRAWN(BTN.lit, 7)") == "")
check("no sound (SG can't know whether it matched)", L.eval("#SOUNDS") == 0)
run('SG_NS.db.sound = false')
check("hidden values are never stored (raid state, context, saved data)",
      not L.eval("HASSECRET(SG_NS.raid)") and not L.eval("HASSECRET(SG_NS.ctx)") and not L.eval("HASSECRET(SG_NS.char)") and not L.eval("HASSECRET(SG_NS.db)"))
run('SG_NS:CheckPrompt()')
check("the normal alert's 'nothing to suggest' doesn't close the banner", raidup())
run('CLICK(BTN)')
check("click the button: the list opens", L.eval("LIST():IsShown()") is True)
check("...attached to the button, no gap", L.eval("LIST().lastPoint[2] == BTN") is True and L.eval("LIST().lastPoint[4]") == 0 and L.eval("LIST().lastPoint[5]") == 0,
      [L.eval(f"LIST().lastPoint[{i}]") for i in (1, 3, 4, 5)])
check("list: per creature type your gear, then your potion", L.eval("ROWS()") == "Beast,potion250955,Dragonkin,potion250954", L.eval("ROWS()"))
r = lambda i, k: L.eval(f"LIST().rows[{i}].{k}.text")
check("gear row: item, 'Type · bonus', slot", r(1, "name") == "Pip's Skinner" and r(1, "sub").startswith("Beast · +") and r(1, "right") == "Main hand", (r(1, "name"), r(1, "sub"), r(1, "right")))
check("potion row: name, bonus, count", r(2, "name") == "Potion of Beast Slaying" and r(2, "sub") == "Beast · +180 attack power · potion" and r(2, "right") == "x3", (r(2, "sub"), r(2, "right")))
check("rows are marked by picture: on a Dragonkin boss only the Dragonkin row",
      L.eval("DRAWS(LIST().rows[3].mark, 2) and not DRAWS(LIST().rows[1].mark, 2) and not DRAWS(LIST().rows[4].mark, 2)") is True)
n0 = len(L.eval("EQUIPS"))
run('CLICK(LIST().rows[2])')
check("clicking a potion row equips nothing (drink it from the bar)", len(L.eval("EQUIPS")) == n0)
run('CLICK(BTN)')
check("click again closes the list", L.eval("LIST():IsShown()") is False)
run('CLICK(BTN); CLICK(LIST().rows[1])')
check("while the swap is checked, the item is already held (no put-back can sneak in)",
      L.eval("SG_NS.char.held[16] and SG_NS.char.held[16].pending") is True)
run('EQUIP_EVENTS()')
check("clicking the Beast row equips it", L.eval("INV.equipped[16]") == 12709)
check("...a note in the alert's spot says what went on and what came off",
      pop() and L.eval("SituationalGearPopup.name.text") == "Pip's Skinner" and L.eval("SituationalGearPopup.sub.text") == "Swapped in for Beast"
      and L.eval("SituationalGearPopup.subTail.text") == "Took off Test Okay Sword",
      (L.eval("SituationalGearPopup.sub.text"), L.eval("SituationalGearPopup.subTail.text")))
check("...the banner goes, the list stays open with the Beast pick now Equipped", L.eval("LIST():IsShown()") is True and not raidup()
      and L.eval("ROWS()").startswith("Beast(worn)"), L.eval("ROWS()"))
run('LIST():Hide()')
check("...and it's held for this raid", L.eval("SG_NS.char.held[16].id") == 12709 and L.eval("SG_NS.char.held[16].pending") is None and L.eval("SG_NS.char.held[16].map") == 2981)
run('SG_NS:HidePopup(true, true)')
run('RAIDTRASH()')
check("next target: no 'put your usual weapon back' while held in the raid",
      not pop() and L.eval("INV.equipped[16]") == 12709 and not any(r.slot == 16 for r in L.eval("SG_NS.recs.list").values()))
run('SG_NS.char.autoSwap = true; wipe(SG_NS.swap.dismissed); SG_NS.RefreshRecommendation("t"); SG_NS:CheckPrompt(); EQUIP_EVENTS(); SG_NS.char.autoSwap = nil; SG_NS:HidePopup(true, true)')
check("...not in Swap mode either", L.eval("INV.equipped[16]") == 12709)
run('RAIDBOSS()')
check("after a pick: no banner until the boss fight ends", not raidup())
check("...but the button still lights", L.eval("SET(BTN.lit)") == "1,2,4")
run('FIRE("ENCOUNTER_END", 1, "x", 1, 20, 0); RUN_TIMERS()')
run('CLICK(BTN)')
check("ENCOUNTER_END: the banner is back, the Beast pick shows as worn", raidup() and L.eval("ROWS()") == "Beast(worn),potion250955,Dragonkin,potion250954", L.eval("ROWS()"))
check("worn row: green Equipped, and where", r(1, "right") == "Equipped · Main hand", r(1, "right"))
n0 = len(L.eval("EQUIPS"))
run('CLICK(LIST().rows[1]); RUN_TIMERS()')
check("...clicking it equips nothing", len(L.eval("EQUIPS")) == n0)
run('CLICK(BTN)')
run('BTN.scripts.OnClick(BTN, "RightButton")')
check("right-click the button: banner gone for this fight", not raidup() and L.eval("SG_NS.raid.quiet") is True)
run('RAIDTRASH(); RAIDBOSS()')
check("...stays away", not raidup())
run('FIRE("ENCOUNTER_END", 1, "x", 1, 20, 1); RUN_TIMERS()')
check("...and comes back after the fight", raidup())
run('CLICK(BANNER().close)')
check("the banner's x does the same", not raidup() and L.eval("SG_NS.raid.quiet") is True)
run('SG_NS.raid.quiet = false; SG_NS:CheckRaidPick(); CLICK(BTN)')
check("(banner and list up)", raidup() and L.eval("LIST():IsShown()") is True)
# combat: the last moment before it tidies up; after that, only pictures, counts and glow change
run('GUARD(LIST(), "list"); W.combat = true; BTN:Show(); W.combat = false')
check("(the combat guard catches a Show in combat)", L.eval("#BLOCKED") == 1)
run('BLOCKED = {}; FIRE("PLAYER_REGEN_DISABLED"); W.combat = true; FIRE("PLAYER_TARGET_CHANGED"); RUN_TIMERS(); RUN_TIMERS()')
check("combat: banner and list gone, the button dim", not raidup() and L.eval("LIST():IsShown()") is False and L.eval("SET(BTN.lit)") == "")
check("...the button and bar stay where they are", L.eval("BTN:IsShown()") is True and L.eval("POT(250955):IsShown()") is True)
run('INV.counts[250955] = 0; FIRE("BAG_UPDATE_DELAYED"); RUN_TIMERS(); RUN_TIMERS()')
check("drank your last Beast potion in combat: count 0, greyed, left in place", L.eval("POT(250955).count.text") == "0" and L.eval("POT(250955):IsShown()") is True)
check("nothing was shown, hidden or moved in combat", L.eval("#BLOCKED") == 0, list(L.eval("BLOCKED").values()))
run('W.combat = false; FIRE("PLAYER_REGEN_ENABLED"); RUN_TIMERS(); RUN_TIMERS()')
check("after combat: the empty potion leaves the bar, the banner is back", L.eval("POT(250955):IsShown()") is False and L.eval("POT(250954):IsShown()") is True and raidup())
check("...and Beast is now gear only", L.eval("SET(BANNER().pics)") == "g1,g2,p4" and L.eval("SET(BTN.lit)") == "1,2,4")
run('INV.counts[250955] = 3; FIRE("BAG_UPDATE_DELAYED"); RUN_TIMERS(); RUN_TIMERS()')
check("(bought more: back on the bar, and the banner says gear and a potion again)", L.eval("POT(250955):IsShown()") is True and L.eval("SET(BANNER().pics)") == "b1,g2,p4")
# a normal alert (or note) goes first
run('SG_NS:TestAlert(); FLUSH_MOTION()')
check("a normal alert replaces the banner", pop() and not raidup() and L.eval("SituationalGearPopup.test") is True)
run('FIRE("PLAYER_TARGET_CHANGED"); RUN_TIMERS(); RUN_TIMERS()')
check("...and the banner waits while it's up", not raidup())
run('SG_NS:HidePopup(true); FLUSH_MOTION(); RUN_TIMERS()')
check("...then comes back when it's gone", raidup())
# held slots are skipped by normal suggestions; the other ring/trinket is used
run('SG_NS:HidePopup(true, true); SG_NS.raid.quiet = true; W.secretIdentity = false; INV.equipped[16] = 910002; INV.bags[0] = { 12709, 22268 }; EQUIP_EVENTS()')
run('W.target = { name = "Raptor", hostile = true, tname = "Beast", tid = 1, cls = "elite", guid = "Creature-0-1-1-1-3300-AB" }; FIRE("PLAYER_TARGET_CHANGED"); RUN_TIMERS()')
check("(type visible: Pip's Skinner offered for the main hand)", "16=12709" in best()[0], best())
run('SG_NS.char.held = { [16] = { id = 910002, map = 2981 } }')
check("main hand held for a raid boss: not offered", "16=" not in best()[0], best())
run('SG_NS.char.held = { [13] = { id = 910004, map = 2981 } }; W.target = { name = "Drake", hostile = true, tname = "Dragonkin", tid = 2, cls = "elite", guid = "x" }; FIRE("PLAYER_TARGET_CHANGED"); RUN_TIMERS()')
check("top trinket held: the Emblem goes to the bottom trinket", best()[0] == "14=22268", best())
run('SG_NS.char.held = { [13] = { id = 910004, map = 2981 }, [14] = { id = 910005, map = 2981 } }')
check("both trinkets held: no trinket offered", best()[0] == "", best())
run('SG_NS.char.held = { [13] = { id = 910004, map = 2981 } }; SG_NS:SetReplaceSlot("TRINKET", 1)')
check("top trinket held and you chose 'always take off the top one': the bottom one is left alone", best()[0] == "", best())
run('SG_NS:SetReplaceSlot("TRINKET", nil)')
run('INV.items[910020] = { name = "Test Raptor Greatsword", loc = "INVTYPE_2HWEAPON", tip = { "Two-Hand", "(50.0 damage per second)", "Equip: +60 Attack Power when fighting Beasts." } }')
run('INV.items[910021] = { name = "Test Shield", loc = "INVTYPE_SHIELD", tip = { "Shield", "500 Armor" } }')
run('SG_NS.char.held = nil; SETUP("PALADIN", { [16] = 910002, [17] = 910021, [13] = 910004, [14] = 910005 }, { 910020 })')
run('W.target = { name = "Raptor", hostile = true, tname = "Beast", tid = 1, cls = "elite", guid = "Creature-0-1-1-1-3300-AB" }; FIRE("PLAYER_TARGET_CHANGED"); RUN_TIMERS()')
check("(a beast two-hander is offered for the main hand)", best()[0] == "16=910020", best())
run('SG_NS.char.held = { [17] = { id = 910021, map = 2981 } }')
check("off hand held for a raid boss: no two-hander that would push it into your bags", best()[0] == "", best())
run('SG_NS.char.held = nil; SETUP("PALADIN", { [16] = 910002, [13] = 910004, [14] = 910005 }, { 12709, 22268 })')
# one boss to another, dead bosses; leaving the raid lets go and your usual weapon is offered back
run('SG_NS.char.held = nil; W.secretIdentity = true; SG_NS.raid.quiet = false')
run('SHOWN = 0; local s = SG_NS.ShowRaidPick; SG_NS.ShowRaidPick = function(...) SHOWN = SHOWN + 1; return s(...) end')
run('INV.equipped[16] = 910002; INV.bags[0] = { 12709, 22268 }; EQUIP_EVENTS(); SG_NS:HidePopup(true, true); SG_NS.raid.quiet = false; RAIDBOSS()')
run('SHOWN = 0; W.target = { name = "Second Boss", hostile = true, tname = "Undead", tid = 6, cls = "elite", boss = true, guid = "y" }; FIRE("PLAYER_TARGET_CHANGED"); RUN_TIMERS()')
check("one boss straight to another: the pictures are filled in again for the new boss", raidup() and L.eval("SHOWN") >= 1, L.eval("SHOWN"))
run('W.target.dead = true; FIRE("PLAYER_TARGET_CHANGED"); RUN_TIMERS()')
check("dead boss (after a kill): no banner, button dim", not raidup() and L.eval("SET(BTN.lit)") == "")
run('W.target.dead = nil; W.dead = true; FIRE("PLAYER_TARGET_CHANGED"); RUN_TIMERS()')
check("you're dead (after a wipe): no banner", not raidup())
run('W.dead = nil; RAIDBOSS()')
run('CLICK(BTN); CLICK(LIST().rows[1]); EQUIP_EVENTS(); RUN_TIMERS(); SG_NS:HidePopup(true, true)')
check("(picked Pip's Skinner again)", L.eval("INV.equipped[16]") == 12709 and L.eval("SG_NS.char.held[16] ~= nil"))
run('W.secretIdentity = false; W.target = nil; W.inst = false; W.itype = "none"; W.map = 1; W.zone = "Orgrimmar"; FIRE("ZONE_CHANGED_NEW_AREA"); FIRE("PLAYER_TARGET_CHANGED"); RUN_TIMERS(); RUN_TIMERS()')
check("left the raid: hold released, your usual weapon offered back",
      L.eval("SG_NS.char.held[16]") is None and pop() and L.eval("SG_NS.recs.list[1].item.id") == 910002 and L.eval("SG_NS.recs.list[1].slot") == 16)
check("...the raid button and potion bar are gone", L.eval("BTN:IsShown()") is False and L.eval("POT(250955):IsShown()") is False)
run('CLICK(SituationalGearPopup.swap); EQUIP_EVENTS(); RUN_TIMERS(); FLUSH_MOTION()')
check("...and it goes back on", L.eval("INV.equipped[16]") == 910002)
# dungeons, the settings, the API missing
run('W.secretIdentity = true; W.zone = "Ragefire Chasm"; W.map = 389; W.inst = true; W.itype = "party"; FIRE("ZONE_CHANGED_NEW_AREA"); RAIDBOSS()')
check("dungeons: never (bosses look like trash there)", not raidup() and L.eval("BTN:IsShown()") is False)
run('W.zone = "Test Raid"; W.map = 2981; W.itype = "raid"; FIRE("ZONE_CHANGED_NEW_AREA"); RAIDBOSS()')
check("(back in the raid: shows)", raidup() and L.eval("BTN:IsShown()") is True)
run('SG_NS.db.raidBoss = "off"; SG_NS:CheckRaidPick()')
check("Raid bosses Off: no banner, no light", not raidup() and L.eval("SET(BTN.lit)") == "")
check("...the button stays for the potion bar", L.eval("BTN:IsShown()") is True and L.eval("POT(250955):IsShown()") is True)
run('RAIDTRASH(); RAIDBOSS()')
check("...and the banner stays off", not raidup())
run('SG_NS._optionsUI.select("raids"); SG_NS:RefreshOptions()')
check("Raids page: the Potions at the pull switch, on", L.eval("SG_NS._optionsUI.pullPotions:GetChecked()") is True)
run('CLICK(SG_NS._optionsUI.pullPotions)')
check("switched off: no potion bar, and with Raid bosses off no button either",
      L.eval("SG_NS.db.pullPotions") is False and L.eval("POT(250955):IsShown()") is False and L.eval("BTN:IsShown()") is False)
run('SG_NS.db.raidBoss = "ask"; SG_NS:CheckRaidPick()')
check("Raid bosses back on, potions off: the button without a bar", raidup() and L.eval("BTN:IsShown()") is True and L.eval("POT(250955):IsShown()") is False)
run('local ub = UnitIsBossMob; UnitIsBossMob = nil; RAIDTRASH(); RAIDBOSS(); UnitIsBossMob = ub')
check("game without UnitIsBossMob: no banner, no error", not raidup())
run('CLICK(SG_NS._optionsUI.pullPotions); W.target = nil; FIRE("PLAYER_TARGET_CHANGED"); RUN_TIMERS(); RUN_TIMERS()')
check("(potions back on)", L.eval("SG_NS.db.pullPotions") is True and L.eval("POT(250955):IsShown()") is True)
# the hand-kept boss list: only bosses a slaying potion works on, 14 of them
check("boss list: 14 bosses, every one a type with a slaying potion",
      L.eval("(function() local n, ok = 0, true; for _, t in pairs(SG_NS.RaidBosses) do n = n + 1; local f = false; "
             "for _, d in pairs(SG_NS.Consumables) do if d.t == t then f = true end end; ok = ok and f end; return n == 14 and ok end)()") is True)
# at the pull: the game names the encounter, so the potion is known
run('BLOCKED = {}; FIRE("PLAYER_REGEN_DISABLED"); W.combat = true; FIRE("ENCOUNTER_START", 3338, "Old Gloomlurker", 14, 20); RUN_TIMERS()')
P = "SituationalGearPullPrompt"
check("pull, Elemental boss: the alert spot names the potion", L.eval(f"{P}:IsShown()") is True
      and L.eval(f"{P}.name.fmt") == "%s pulled" and L.eval(f"{P}.name.fmtArg") == "Old Gloomlurker"
      and L.eval(f"{P}.sub.text") == "Elemental boss · Potion of Elemental Purging" and L.eval(f"{P}.tail.text") == "Click it on your SG potion bar",
      (L.eval(f"{P}.sub.text"), L.eval(f"{P}.tail.text")))
check("...and it glows on the bar", L.eval("POT(250954).glowing") is True and L.eval("POT(250955).glowing") is False)
check("...without showing, hiding or moving anything that's locked in combat", L.eval("#BLOCKED") == 0, list(L.eval("BLOCKED").values()))
run(f'COOLDOWNS[250954] = {{ NOW - 10, 120 }}; {P}.scripts.OnUpdate({P}, 0.3)')
check("potions on cooldown (from before the pull): it says how long", L.eval(f"{P}:IsShown()") is True and L.eval(f"{P}.tail.text") == "Potions on cooldown, 1:50 left", L.eval(f"{P}.tail.text"))
run(f'COOLDOWNS[250954] = {{ NOW, 120 }}; {P}.scripts.OnUpdate({P}, 0.3)')
check("drunk: it goes away and the glow stops", L.eval(f"{P}:IsShown()") is False and L.eval("POT(250954).glowing") is False)
run(f'COOLDOWNS = {{}}; FIRE("ENCOUNTER_START", 3338, SECRET, 14, 20)')
check("a hidden encounter name goes straight into the text", L.eval(f"{P}:IsShown()") is True and L.eval(f"rawequal({P}.name.fmtArg, SECRET)") is True)
run(f'{P}.scripts.OnUpdate({P}, 25)')
check("it leaves on its own after a while", L.eval(f"{P}:IsShown()") is False)
run('FIRE("ENCOUNTER_START", 3338, "Old Gloomlurker", 14, 20); FIRE("ENCOUNTER_END", 3338, "Old Gloomlurker", 14, 20, 0)')
check("...or when the fight ends", L.eval(f"{P}:IsShown()") is False)
run('FIRE("ENCOUNTER_START", 3337, "Bandalar, Summit Guardian", 14, 20)')
check("Humanoid boss (no slaying potion for it): nothing", L.eval(f"{P}:IsShown()") is False)
# the boss log: a boss on neither list is noted (name, raid, encounter ID), a known one isn't
check("boss log: an unknown boss is noted with its name, raid and pull count",
      L.eval("SG_NS.db.bossLog[3337] and SG_NS.db.bossLog[3337].n") == "Bandalar, Summit Guardian"
      and L.eval("SG_NS.db.bossLog[3337].z") == "x" and L.eval("SG_NS.db.bossLog[3337].c") == 1)
check("...a boss on the potion list isn't", L.eval("SG_NS.db.bossLog[3338]") is None)
run('FIRE("ENCOUNTER_START", 1084, "Onyxia", 14, 20); FIRE("ENCOUNTER_START", 3337, "Bandalar, Summit Guardian", 14, 20); FIRE("ENCOUNTER_START", 3488, SECRET, 14, 20)')
check("...nor one known to need no potion (Onyxia)", L.eval("SG_NS.db.bossLog[1084]") is None)
check("...the same boss again counts up", L.eval("SG_NS.db.bossLog[3337].c") == 2)
check("...a hidden name: the encounter ID is still kept, the name isn't", L.eval("SG_NS.db.bossLog[3488] ~= nil") is True and L.eval("SG_NS.db.bossLog[3488].n") is None)
run('SECRET_ID = SECRET; FIRE("ENCOUNTER_START", SECRET, "Hidden", 14, 20)')
check("...a hidden encounter ID: nothing kept, no error", L.eval("#SG_NS.UnlistedBosses()") == 2)
run('OUT = {}')
G.SlashCmdList.SITUATIONALGEAR("bosses")
_bl = [re.sub(r"\|c\w{8}|\|r", "", L.eval(f"OUT[{i}]") or "") for i in range(1, 5)]
check("/sg bosses prints each boss with its raid, encounter ID and pulls",
      _bl[1] == "  Bandalar, Summit Guardian (x, encounter 3337) - pulled 2 times" and _bl[2] == "  Unknown boss (x, encounter 3488) - pulled 1 time"
      and "/sg boss <type>" in (_bl[3] or ""), _bl)
check("/sg bosses lists both", L.eval("SG_NS.UnlistedBosses()[1].id") == 3337 and L.eval("SG_NS.UnlistedBosses()[2].id") == 3488)
run('SG_NS.RaidBosses[3488] = 3')
check("...one added to the list drops out", L.eval("#SG_NS.UnlistedBosses()") == 1)
run('SG_NS.RaidBosses[3488] = nil')
G.SlashCmdList.SITUATIONALGEAR("bosses clear")
check("/sg bosses clear empties it", L.eval("#SG_NS.UnlistedBosses()") == 0 and L.eval("next(SG_NS.db.bossLog)") is None)
G.SlashCmdList.SITUATIONALGEAR("bosses")
# /sg boss <type>: you set the type you read in the tooltip; nothing asks on its own
def lastout(): return re.sub(r"\|c\w{8}|\|r", "", list(G.OUT.values())[-1])
run(f'{P}:Hide(); FIRE("ENCOUNTER_START", 3337, "Bandalar, Summit Guardian", 14, 20); FIRE("ENCOUNTER_END", 3337, "Bandalar, Summit Guardian", 14, 20, 1); RUN_TIMERS()')
check("a pull and a kill: the boss is noted as the one pulled last, nothing pops up", L.eval("SG_NS.db.lastBoss.id") == 3337 and L.eval(f"{P}:IsShown()") is False)
G.SlashCmdList.SITUATIONALGEAR("boss beast")
check("/sg boss beast sets the boss pulled last", L.eval("SG_NS.db.bossTypes[3337].t") == 1 and L.eval("SG_NS.db.bossTypes[3337].n") == "Bandalar, Summit Guardian", lastout())
check("...and says which potion it'll name", "Bandalar, Summit Guardian is a Beast" in lastout() and "Potion of Beast Slaying" in lastout(), lastout())
check("...it's no longer an unknown boss", L.eval("#SG_NS.UnlistedBosses()") == 0)
run('FIRE("ENCOUNTER_START", 3337, "Bandalar, Summit Guardian", 14, 20)')
check("next pull of it: the potion at the pull", L.eval(f"{P}:IsShown()") is True and L.eval(f"{P}.sub.text") == "Beast boss · Potion of Beast Slaying", L.eval(f"{P}.sub.text"))
run(f'{P}:Hide(); FIRE("ENCOUNTER_END", 3337, "x", 14, 20, 1)')
check("...and later pulls aren't counted in the log any more", L.eval("SG_NS.db.bossLog[3337].c") == 1, L.eval("SG_NS.db.bossLog[3337].c"))
G.SlashCmdList.SITUATIONALGEAR("boss humanoid")
check("/sg boss humanoid: a type with no potion, said plainly", L.eval("SG_NS.db.bossTypes[3337].t") == 7 and "No slaying potion works on it" in lastout(), lastout())
run('FIRE("ENCOUNTER_START", 3337, "Bandalar, Summit Guardian", 14, 20)')
check("...so nothing at its pull", L.eval(f"{P}:IsShown()") is False)
run('FIRE("ENCOUNTER_START", 3338, "Old Gloomlurker", 14, 20)')
check("a boss on the hand-kept list is the one pulled last too", L.eval("SG_NS.db.lastBoss.id") == 3338)
run(f'{P}:Hide()')
G.SlashCmdList.SITUATIONALGEAR("boss other")
run('FIRE("ENCOUNTER_START", 3338, "Old Gloomlurker", 14, 20)')
check("/sg boss other: your answer wins over the hand-kept list (no potion)", L.eval("SG_NS.db.bossTypes[3338].t") == 0 and L.eval(f"{P}:IsShown()") is False)
G.SlashCmdList.SITUATIONALGEAR("boss elem gloom")
check("/sg boss elem gloom: a short type and part of a name set an older boss", L.eval("SG_NS.db.bossTypes[3338].t") == 4, lastout())
G.SlashCmdList.SITUATIONALGEAR("boss Beasts bandalar")
check("...plural and any case work too", L.eval("SG_NS.db.bossTypes[3337].t") == 1)
G.SlashCmdList.SITUATIONALGEAR("boss beast nobody")
check("an unknown name is refused, nothing changed", "no raid boss called 'nobody'" in lastout() and L.eval("SG_NS.db.bossTypes[3337].t") == 1, lastout())
G.SlashCmdList.SITUATIONALGEAR("boss fish")
check("an unknown type is refused with the list of types", any("'fish' isn't a creature type" in re.sub(r"\|c\w{8}|\|r", "", l) for l in list(G.OUT.values())[-3:]) and "Types: beast" in lastout(), lastout())
G.SlashCmdList.SITUATIONALGEAR("boss")
check("/sg boss alone says what it does and which boss it would set", any("(Old Gloomlurker)" in l for l in list(G.OUT.values())[-2:]), list(G.OUT.values())[-2:])
run('OUT = {}')
G.SlashCmdList.SITUATIONALGEAR("bosses")
_bl = [re.sub(r"\|c\w{8}|\|r", "", l) for l in G.OUT.values()]
check("/sg bosses lists the types you set", "  Types you set:" in _bl and "    Bandalar, Summit Guardian (x): Beast" in _bl and "    Old Gloomlurker (x): Elemental" in _bl, _bl)
run(f'{P}:Hide(); SG_NS.db.bossTypes = {{}}; SG_NS.db.lastBoss = nil')
G.SlashCmdList.SITUATIONALGEAR("boss beast")
check("before any pull: says to pull a boss first", "pull a raid boss first" in lastout(), lastout())
# before the pull: targeting the boss, the type waits for the pull and that same pull gets the potion
run('FIRE("ENCOUNTER_END", 3338, "Old Gloomlurker", 14, 20, 1); W.combat = false; FIRE("PLAYER_REGEN_ENABLED"); RAIDBOSS()')
check("(targeting a hidden raid boss before the pull)", L.eval("SG_NS.ctx.target.boss") is True and L.eval("SG_NS.InRaid()") is True, ctx())
G.SlashCmdList.SITUATIONALGEAR("boss beast")
check("/sg boss beast while targeting it: waits for the pull", L.eval("SG_NS.raid.pending.t") == 1 and L.eval("next(SG_NS.db.bossTypes)") is None and "when you pull it" in lastout(), lastout())
run('FIRE("PLAYER_REGEN_DISABLED"); W.combat = true; FIRE("ENCOUNTER_START", 3337, "Bandalar, Summit Guardian", 14, 20)')
check("...the pull saves it under the boss's name", L.eval("SG_NS.db.bossTypes[3337].t") == 1 and L.eval("SG_NS.db.bossTypes[3337].n") == "Bandalar, Summit Guardian" and L.eval("SG_NS.raid.pending") is None)
check("...and that same pull names the potion", L.eval(f"{P}:IsShown()") is True and L.eval(f"{P}.sub.text") == "Beast boss · Potion of Beast Slaying", L.eval(f"{P}.sub.text"))
run('IsEncounterInProgress = function() return true end; RAIDBOSS()')
G.SlashCmdList.SITUATIONALGEAR("boss humanoid")
run('IsEncounterInProgress = nil')
check("mid-fight (the game says a fight is on), even targeting the boss, it's for the boss you're fighting", L.eval("SG_NS.db.bossTypes[3337].t") == 7 and L.eval("SG_NS.raid.pending") is None)
run(f'{P}:Hide(); FIRE("ENCOUNTER_END", 3337, "x", 14, 20, 1); W.combat = false; FIRE("PLAYER_REGEN_ENABLED"); SG_NS.db.bossTypes = {{}}')
G.SlashCmdList.SITUATIONALGEAR("boss demon")
run('SAVEDW = { W.zone, W.sub, W.inst, W.itype, W.map, W.target }; W.zone = "Orgrimmar"; W.inst = false; W.itype = "none"; W.map = 1; W.target = nil; FIRE("ZONE_CHANGED_NEW_AREA"); FIRE("PLAYER_TARGET_CHANGED")')
check("a type given before a pull you never make is dropped when you leave the raid", L.eval("SG_NS.raid.pending") is None)
run('W.zone, W.sub, W.inst, W.itype, W.map, W.target = SAVEDW[1], SAVEDW[2], SAVEDW[3], SAVEDW[4], SAVEDW[5], SAVEDW[6]; FIRE("ZONE_CHANGED_NEW_AREA"); FIRE("PLAYER_TARGET_CHANGED"); RUN_TIMERS(); RUN_TIMERS()')
run('SG_NS.db.pullPotions = false; FIRE("ENCOUNTER_START", 3338, "Old Gloomlurker", 14, 20)')
check("Potions at the pull off: nothing", L.eval(f"{P}:IsShown()") is False)
run('SG_NS.db.pullPotions = true; INV.counts[250954] = 0; FIRE("ENCOUNTER_START", 3338, "Old Gloomlurker", 14, 20)')
check("no potion for it in your bags: nothing", L.eval(f"{P}:IsShown()") is False)
check("(still nothing moved in combat)", L.eval("#BLOCKED") == 0, list(L.eval("BLOCKED").values()))
run('INV.counts[250954] = 1; W.combat = false; FIRE("PLAYER_REGEN_ENABLED"); RUN_TIMERS(); RUN_TIMERS()')
G.SlashCmdList.SITUATIONALGEAR("test pull")
check("/sg test pull shows it with your first potion", L.eval(f"{P}:IsShown()") is True and L.eval(f"{P}.sub.text") == "Beast boss · Potion of Beast Slaying" and L.eval("POT(250955).glowing") is True)
run(f'CLICK({P}.later)')
check("...the x closes it", L.eval(f"{P}:IsShown()") is False and L.eval("POT(250955).glowing") is False)
# the raid list: one row per item, and a trinket shows your two worn trinkets to choose from
run('INV.items[900040] = { name = "Test Beast Charm", loc = "INVTYPE_TRINKET", tip = { "Equip: +20 Attack Power against Beasts." } }')
run('SAVED14 = INV.equipped[14]; SAVEDHELD = SG_NS.char.held; SG_NS.char.held = nil; table.insert(INV.bags[0], 900040); EQUIP_EVENTS(); SG_NS.RaidOwnedChanged()')
run('if LIST() then LIST():Hide() end; CLICK(BTN)')
run('''function RAIDROW(id) for i, r in ipairs(LIST().rows) do if r.shown and r.entry and r.entry.row and r.entry.row.item.id == id then return i end end end''')
ri = L.eval("RAIDROW(900040)")
check("raid list: the Beast trinket has its own row with your two worn trinkets", ri is not None
      and L.eval("LIST().rows[%d].slots[1]:IsShown()" % ri) is True and L.eval("LIST().rows[%d].slots[2].slot" % ri) == 14
      and not L.eval("LIST().rows[%d].right:IsShown()" % ri), (ri, L.eval("ROWS()")))
n0 = len(L.eval("EQUIPS"))
run('CLICK(LIST().rows[%d].slots[2]); RUN_TIMERS(); EQUIP_EVENTS()' % ri)
check("...clicking the bottom trinket puts it there", list(L.eval("EQUIPS").values())[n0:] == ["900040@14"], list(L.eval("EQUIPS").values())[n0:])
ri = L.eval("RAIDROW(900040)")
check("...the list stays open, the trinket now Equipped", L.eval("LIST():IsShown()") is True and ri is not None
      and (L.eval("LIST().rows[%d].right.text" % ri) or "").startswith("Equipped"), (ri, L.eval("ROWS()")))
run('LIST():Hide(); for i, v in ipairs(INV.bags[0]) do if v == SAVED14 or v == 900040 then table.remove(INV.bags[0], i) end end')
run('INV.equipped[14] = SAVED14; SG_NS.char.held = SAVEDHELD; SG_NS.raid.quiet = false; EQUIP_EVENTS(); SG_NS.RaidOwnedChanged()')
# /sg test raid: works anywhere, equips nothing
run('W.target = nil; FIRE("PLAYER_TARGET_CHANGED"); RUN_TIMERS(); RUN_TIMERS()')
n0 = len(L.eval("EQUIPS"))
G.SlashCmdList.SITUATIONALGEAR("test raid")
check("/sg test raid: button lit and banner up as on a boss of your first type (a plain ID)",
      raidup() and L.eval("SG_NS:RaidPickTest()") is True and L.eval("BANNER().pics.b1.fmtArg") == 1
      and L.eval("DRAWN(BANNER().pics, 1)") == "b1" and L.eval("DRAWN(BTN.lit, 1)") == "1")
run('FIRE("PLAYER_TARGET_CHANGED"); RUN_TIMERS()')
check("...stays up when nothing is targeted", raidup())
run('CLICK(BTN); CLICK(LIST().rows[1])')
check("...picking shows the note and equips nothing", len(L.eval("EQUIPS")) == n0 and pop() and L.eval("SituationalGearPopup.sub.text") == "Swapped in for Beast" and L.eval("SG_NS:RaidPickTest()") is False)
run('SG_NS:HidePopup(true, true)')
G.SlashCmdList.SITUATIONALGEAR("test raid")
run('BTN.scripts.OnClick(BTN, "RightButton")')
check("closing the test doesn't make the real banner quiet", not raidup() and L.eval("SG_NS.raid.quiet") is False)
run('W.zone = "Orgrimmar"; W.map = 1; W.inst = false; W.itype = "none"; FIRE("ZONE_CHANGED_NEW_AREA"); RUN_TIMERS(); RUN_TIMERS()')
G.SlashCmdList.SITUATIONALGEAR("test raid")
check("outside raids the test shows the button too", raidup() and L.eval("BTN:IsShown()") is True)
run('FIRE("PLAYER_REGEN_DISABLED"); RUN_TIMERS()')
check("...and combat ends the test, the button goes", not raidup() and L.eval("BTN:IsShown()") is False and L.eval("SG_NS:RaidPickTest()") is False)
run('SG_NS.char.held = nil; SG_NS.raid.quiet = false; SG_NS.db.sound = false')

# 13b. The Hinterlands: Forest + Mountainous; the Guard Captain trinkets ("tripled in Forest and Grassland areas")
run('SG_NS:HidePopup(true, true); SG_NS.db.popupOff = true')
run('INV.items[19120] = { name = "Rune of the Guard Captain", loc = "INVTYPE_TRINKET", tip = { "Unique" } }')
run('INV.items[270275] = { name = "Cleansed Vilebranch Medallion", loc = "INVTYPE_TRINKET", tip = { "Unique" } }')
run('INV.items[270225] = { name = "Jewel of the Guard Captain", loc = "INVTYPE_TRINKET", tip = { "Unique" } }')
run('W.target = nil; W.inst = false; W.itype = "none"; W.map = 0; W.zone = "The Hinterlands"; W.sub = "Revantusk Village"; FIRE("ZONE_CHANGED_NEW_AREA"); RUN_TIMERS(); RUN_TIMERS()')
check("The Hinterlands -> Forest + Mountainous", biomes() == ["FOREST", "MOUNTAIN"], ctx())
check("bonus text: the rune's attack power reads tripled (+14, +28 more)",
      L.eval('SG_NS.BonusText({ ATTACK_POWER = 28, RANGED_ATTACK_POWER = 28 }, { ATTACK_POWER = 14, RANGED_ATTACK_POWER = 14 })') == "attack power tripled",
      L.eval('SG_NS.BonusText({ ATTACK_POWER = 28, RANGED_ATTACK_POWER = 28 }, { ATTACK_POWER = 14, RANGED_ATTACK_POWER = 14 })'))
check("...the jewel names healing and spell damage both",
      L.eval('SG_NS.BonusText({ HEALING_POWER = 16, SPELL_DAMAGE = 16 }, { HEALING_POWER = 8, SPELL_DAMAGE = 8 })') == "healing and spell damage tripled")
check("...a stat the item doesn't have stays a plus (Royal Seal: +16 spirit)",
      L.eval('SG_NS.BonusText({ SPIRIT = 16 }, { HEALING_POWER = 22 })') == "+16 spirit")
check("...two different stats both listed", L.eval('SG_NS.BonusText({ STAMINA = 10, SPIRIT = 5 })') == "+5 spirit, +10 stamina",
      L.eval('SG_NS.BonusText({ STAMINA = 10, SPIRIT = 5 })'))
def bt(expr): return L.eval(expr)
check("creature bonus with a base: Houndmaster's Bow reads doubled",
      bt('SG_NS.BonusLong(SG_NS.Items[11628].mob[1].s, SG_NS.Items[11628].b)') == "+24 attack power (doubled)"
      and bt('SG_NS.BonusText(SG_NS.Items[11628].mob[1].s, SG_NS.Items[11628].b)') == "attack power doubled")
check("not a clean multiple: Felbane Sword +33 (+15 more), '+15 more'",
      bt('SG_NS.BonusLong(SG_NS.Items[10696].mob[1].s, SG_NS.Items[10696].b)') == "+33 attack power (+15 more)"
      and bt('SG_NS.BonusText(SG_NS.Items[10696].mob[1].s, SG_NS.Items[10696].b)') == "+15 more attack power")
check("five equal resistances read 'all resistances'",
      bt('SG_NS.BonusLong(SG_NS.Items[271906].area[1].s, SG_NS.Items[271906].b)') == "+12 to all resistances (tripled)",
      bt('SG_NS.BonusLong(SG_NS.Items[271906].area[1].s, SG_NS.Items[271906].b)'))
check("mana per 5 named (not 'm p5')", bt('SG_NS.BonusText(SG_NS.Items[271903].area[1].s, SG_NS.Items[271903].b)') == "mana per 5 sec tripled")
check("crit rating shown as % (14 rating = 1%): +2% (doubled)",
      bt('SG_NS.BonusLong({ CRIT_RATING = 14 }, { CRIT_RATING = 14 })') == "+2% crit (doubled)"
      and bt('SG_NS.BonusText({ CRIT_RATING = 14 }, { CRIT_RATING = 14 })') == "crit chance doubled")
check("...but crit read from a tooltip is already in %", bt('SG_NS.BonusText({ CRIT_RATING = 2 }, nil, true)') == "+2% crit")
check("healing and spell damage both doubled read as one", bt('SG_NS.BonusText({ HEALING_POWER = 18, SPELL_DAMAGE = 6 }, { HEALING_POWER = 18, SPELL_DAMAGE = 6 })') == "healing and spell damage doubled")
run('SETUP("HUNTER", { [13] = 19120, [14] = 910004 }, { 270275, 270225 }); SG_NS.RefreshRecommendation("t")')
tip = L.eval('SG_NS.TooltipLines(19120)[1][2]') or ""
check("tooltip line: +42 (tripled), active now",
      tip == "+42 attack power (tripled) while you're in forest & grassland areas · active now", tip)
tip = L.eval('SG_NS.TooltipLines(270225)[1][2]') or ""
check("tooltip line: the jewel shows spell damage too", tip.startswith("+24 healing and spell damage (tripled)"), tip)
run('INV.items[11628] = { name = "Houndmaster\'s Bow", loc = "INVTYPE_RANGED", tip = { "Equip" } }')
tl = L.eval('SG_NS.TooltipLines(11628)[1]')
check("tooltip: a creature bonus gets its own line", tl is not None and tl[1] == "Against Beasts" and tl[2] == "+24 attack power (doubled) against beasts",
      tl and (tl[1], tl[2]))
tl = L.eval('SG_NS.TooltipLines(22268)[1]')
check("tooltip: a proc bonus (Draconic Infused Emblem) says what it is", tl is not None and tl[1] == "Against Dragonkin"
      and tl[2] == "Its proc's spell damage is doubled to +70 against dragonkin", tl and (tl[1], tl[2]))
tl = L.eval('SG_NS.TooltipLines(11302)[1]')
check("tooltip: a 'doubled in ... areas' effect uses the game's sentence", tl is not None and "Wasteland" in tl[1] and "Haunted" in tl[1]
      and tl[2] == "This chance is doubled in Wasteland and Haunted areas.", tl and (tl[1], tl[2]))
tl = L.eval('SG_NS.TooltipLines(271207)[1]')
check("tooltip: a set piece with no item text still says where it works", tl is not None and tl[2] == "Its bonus works in wasteland and haunted areas", tl and tl[2])
tl = L.eval('SG_NS.TooltipLines(278930)[1]')
check("tooltip: a bonus in or on water gets its line", tl is not None and tl[2] == "+2% crit (doubled) while in or on water", tl and tl[2])
check("tooltip: every bonus item has a line", L.eval("(function() local n = 0 for id in pairs(SG_NS.Items) do if #SG_NS.TooltipLines(id) == 0 then n = n + 1 end end return n end)()") == 0)
lbl = L.eval("SituationalGearLabel.text.text") or ""
check("biome label: Forest & Grassland first (your gear has a bonus there), Mountainous after it",
      lbl == "Forest & Grassland" and "Mountainous" in lrest(), (lbl, lrest()))
_w = L.eval("{W.zone, W.sub, W.map, W.inst, W.itype}")
_w = [_w[i] for i in range(1, 6)]
run('W.zone = "Hyjal Summit"; W.sub = "Southern Peaks"; W.map = 2981; W.inst = true; W.itype = "raid"; FIRE("ZONE_CHANGED_NEW_AREA"); RUN_TIMERS()')
check("Hyjal / Southern Peaks: Forest & Grassland first, then Snowy and Mountainous written out",
      L.eval("SituationalGearLabel.text.text") == "Forest & Grassland" and list(L.eval("SG_NS.Style.BiomesHere()").values()) == ["FOREST", "SNOWY", "MOUNTAIN"]
      and lrest().index("Snowy") < lrest().index("Mountainous") and lrest().count("\u00b7") == 2, lrest())
check("Right now names all three: Forest & Grassland, Snowy, Mountainous",
      (lambda t: t.startswith("Forest & Grassland") and "Snowy" in t and "Mountainous" in t)((run('SG_NS:OpenOptions("now")') or L.eval("SG_NS._optionsUI.biome.name.text")) or ""),
      L.eval("SG_NS._optionsUI.biome.name.text"))
run('SG_NS:CloseOptions()' if L.eval("SG_NS.CloseOptions ~= nil") else 'SituationalGearWindow:Hide()')
run('W.zone, W.sub, W.map, W.inst, W.itype = %s; FIRE("ZONE_CHANGED_NEW_AREA"); RUN_TIMERS()' % ", ".join(repr(v) if isinstance(v, str) else ("nil" if v is None else str(v).lower()) for v in _w))
run('SG_NS:OpenOptions("now")')
def nowrow(i, k): return L.eval("SG_NS._optionsUI.biomeRows[%d].%s.text" % (i, k)) or ""
check("Right now: SG's pick and the other active trinket both listed",
      nowrow(1, "name") == "Cleansed Vilebranch Medallion" and nowrow(2, "name") == "Jewel of the Guard Captain"
      and L.eval("SG_NS._optionsUI.biomeRows[2]:IsShown()") is True, (nowrow(1, "name"), nowrow(2, "name")))
check("...the reason reads like the item", nowrow(1, "bonus") == "Attack power tripled in Forest & Grassland", nowrow(1, "bonus"))
# both trinket slots hold forest trinkets that beat the jewel: the jewel is still listed, marked
run('SETUP("HUNTER", { [13] = 19120, [14] = 270275 }, { 270225 }); SG_NS.RefreshRecommendation("t"); SG_NS:RefreshOptions()')
check("Right now: a boosted trinket in your bags is listed even when what you wear is boosted more",
      nowrow(1, "name") == "Jewel of the Guard Captain" and "what you wear is boosted more" in nowrow(1, "bonus")
      and L.eval("#SG_NS.recs.choices") == 0, (nowrow(1, "name"), nowrow(1, "bonus")))
check("Right now: what you're wearing with its bonus on is listed too, marked Equipped with its slot",
      nowrow(2, "name") == "Rune of the Guard Captain" and nowrow(2, "on") == "Equipped · Top trinket"
      and nowrow(3, "name") == "Cleansed Vilebranch Medallion" and nowrow(3, "on") == "Equipped · Bottom trinket"
      and L.eval("SG_NS._optionsUI.biomeRows[2].on:IsShown()") is True and L.eval("SG_NS._optionsUI.biomeRows[2].equip:IsShown()") is False
      and L.eval("SG_NS._optionsUI.biomeRows[1].equip:IsShown()") is True,
      [(nowrow(i, "name"), nowrow(i, "on")) for i in (1, 2, 3)])
n0 = len(L.eval("EQUIPS") or {})
run('CLICK(SG_NS._optionsUI.biomeRows[1].equip)')
check("...and its Equip still puts it on", len(L.eval("EQUIPS") or {}) == n0 + 1, L.eval("EQUIPS"))
run('SETUP("HUNTER", { [13] = 910004 }, { 12930 }); SG_NS.RefreshRecommendation("t"); SG_NS:UpdateLabel()')
check("biome label without forest gear: Mountainous (the most specific)", (L.eval("SituationalGearLabel.text.text") or "") == "Mountainous",
      L.eval("SituationalGearLabel.text.text"))
# wearing the rune (its bonus on), the icon in your bags: the alert counts both and lists the rune under "Already on"
run('INV.items[270276] = { name = "Cleansed Vilebranch Icon", loc = "INVTYPE_TRINKET", tip = { "Unique" } }')
run('SG_NS.db.popupOff = false; SG_NS:HidePopup(true, true); SETUP("HUNTER", { [13] = 19120, [14] = 910004 }, { 270276 }); wipe(SG_NS.swap.dismissed); SG_NS.RefreshRecommendation("t"); SG_NS:CheckPrompt(); RUN_TIMERS()')
P = "SituationalGearPopup"
check("one bag item + worn gear with its bonus on: a group alert, '2 items have a bonus here'",
      pop() and L.eval(P + ".group") is True and L.eval(P + ".sub.text") == "2 items have a bonus here"
      and L.eval(P + ".subTail.text") == "1 in your bags, 1 already on" and L.eval(P + ".swap.text.text") == "Choose",
      (L.eval(P + ".name.text"), L.eval(P + ".sub.text"), L.eval(P + ".subTail.text")))
run('CLICK(SituationalGearPopup.swap)')
LR = P + ".list.rows[%d]"
check("...the list: 'In your bags' then 'Already on'", L.eval(P + ".list.heads[1].text") == "In your bags" and L.eval(P + ".list.heads[2].text") == "Already on"
      and L.eval(P + ".list.heads[2]:IsShown()") is True and L.eval((LR % 1) + ".name.text") == "Cleansed Vilebranch Icon")
check("...the worn rune: green, Equipped, its slot", L.eval((LR % 2) + ".name.text") == "Rune of the Guard Captain" and L.eval((LR % 2) + ".equip.text") == "Equipped"
      and "Top trinket" in (L.eval((LR % 2) + ".sub.text") or "") and L.eval((LR % 2) + ".wornEdge:IsShown()") is True,
      (L.eval((LR % 2) + ".name.text"), L.eval((LR % 2) + ".sub.text")))
n0 = len(L.eval("EQUIPS") or {})
run('CLICK(SituationalGearPopup.list.rows[2])')
check("...clicking the worn row does nothing", len(L.eval("EQUIPS") or {}) == n0)
run('SG_NS:HidePopup(true, true)')

# 14. commands: only the useful ones are left; anything else shows the short help
n0 = L.eval("#OUT")
G.SlashCmdList.SITUATIONALGEAR("items")
helpOut = [re.sub(r"\|c\w{8}|\|r", "", l) for l in list(G.OUT.values())[n0:]]
check("a removed command (/sg items) shows the help instead", any("/sg opens the settings" in l for l in helpOut), helpOut)
check("help lists popup, test, tag, bosses and nothing removed",
      all(any(k in l for l in helpOut) for k in ["/sg popup", "/sg test", "/sg tag", "/sg bosses"])
      and not any(k in " ".join(helpOut) for k in ["/sg items", "/sg best", "/sg move", "/sg ignore", "/sg slot", "/sg auto", "/sg about", "/sg ctx", "/sg debug", "/sg groups", "/sg sets"]), helpOut)
for c in ["", "help", "bosses", "popup", "test", "untag", "tag", "move", "ctx", "items", "best", "nonsense"]:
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
