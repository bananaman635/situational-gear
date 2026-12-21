-- Options: SG's own settings window (type /sg, or the button in Esc > Options > AddOns).
-- Seven pages: Right now (what's boosted where you are), Alerts, Raids, Display, Gear sets (your own sets of bonus gear),
-- Gear guide (every bonus item and where it drops), Ignored items. Nothing needs typed commands.
local _, SG = ...
local S = SG.Style
local C = S.C

-- type: 16 page titles, 14 headings and names, 13 descriptions and meta. Everything on a 4 px grid.
local W, H, SIDEBAR, HEADER = 760, 640, 184, 48
local PAD_X, PAD_Y = 24, 24
local ROW_H = 60                -- one settings row (heading and a line of description)
local LIST_GAP = 8              -- space between the rows of a list (items, sets, the guide)
local CONTENT_W = W - SIDEBAR - PAD_X * 2
local PAGE_H = H - HEADER - 1 - PAD_Y * 2
local MAX_ROWS, MAX_IGNORED = 4, 8

local win            -- the window, built on first open
local ui = {}        -- controls the refresh (and the offline tests) reach
local pages, tabs = {}, {}
SG._optionsUI = ui

------------------------------------------------------------------ building blocks
local function title(parent, text, size, color)
  local fs = S.Text(parent, size or 14, color or C.text)
  fs:SetText(text)
  return fs
end

local function wrapText(parent, text, width)
  local fs = S.Text(parent, 13, C.sub)
  fs:SetWordWrap(true)
  fs:SetWidth(width)
  fs:SetSpacing(3)
  fs:SetText(text)
  return fs
end

-- one settings row: title, a line of description, control on the right; hairline under it. Returns the next y.
local function row(page, y, heading, desc, control, h)
  local r = CreateFrame("Frame", nil, page)
  r:SetPoint("TOPLEFT", 0, y)
  r:SetSize(CONTENT_W, h or ROW_H)
  local cw = control and (control:GetWidth() or 0) or 0
  r.title = title(r, heading)
  r.title:SetPoint("TOPLEFT", 0, -10)
  r.desc = wrapText(r, desc, CONTENT_W - cw - 16)
  r.desc:SetPoint("TOPLEFT", r.title, "BOTTOMLEFT", 0, -4)
  if control then
    control:SetParent(r)
    control:ClearAllPoints()
    control:SetPoint("RIGHT", 0, 0)
  end
  local line = S.Hairline(r)
  line:SetPoint("BOTTOMLEFT"); line:SetPoint("BOTTOMRIGHT")
  return y - (h or ROW_H), r
end

local function pageTitle(page, text)
  local fs = title(page, text, 16)
  fs:SetPoint("TOPLEFT", 0, 0)
  return -16 - 12
end

local function iconOf(id)
  local icon = (C_Item and C_Item.GetItemIconByID and C_Item.GetItemIconByID(id)) or (GetItemIcon and GetItemIcon(id))
  return SG.Safe(icon) or 134400
end

------------------------------------------------------------------ page: Right now
local NOW_ROW, NOW_BLOCK = 48, 56   -- an item row; the "where you are" block
local NOW_STEP = NOW_ROW + LIST_GAP
local function itemRow(parent)
  local r = CreateFrame("Frame", nil, parent)
  r:SetSize(CONTENT_W, NOW_ROW)
  S.Fill(r, 1, 1, 1, 0.03, "BACKGROUND")
  r.icon = r:CreateTexture(nil, "ARTWORK")
  r.icon:SetSize(32, 32)
  r.icon:SetPoint("LEFT", 8, 0)
  r.icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
  r.equip = S.Button(r, "Equip", 72)
  r.equip:SetPoint("RIGHT", -8, 0)
  r.on = S.Text(r, 13, C.green)                -- what you're wearing: "Equipped · Bottom trinket" instead of the button
  r.on:SetPoint("RIGHT", -12, 0)
  r.on:SetJustifyH("RIGHT")
  r.on:Hide()
  r.name = S.Text(r, 14, C.text)
  r.name:SetPoint("TOPLEFT", r.icon, "TOPRIGHT", 12, 1)
  r.name:SetPoint("RIGHT", r.equip, "LEFT", -12, 0)
  r.bonus = S.Text(r, 13, C.sub)
  r.bonus:SetPoint("BOTTOMLEFT", r.icon, "BOTTOMRIGHT", 12, -1)
  r.bonus:SetPoint("RIGHT", r.equip, "LEFT", -12, 0)
  r.equip:SetScript("OnClick", function(self)
    if r.rec then SG:ApplyRecommendation({ r.rec }, function() SG:RefreshOptions() end) end
  end)
  r:Hide()
  return r
end

local function buildNow(page)
  local y = pageTitle(page, "Right now")
  -- where you are
  local b = CreateFrame("Frame", nil, page)
  b:SetPoint("TOPLEFT", 0, y)
  b:SetSize(CONTENT_W, NOW_BLOCK)
  S.Fill(b, 1, 1, 1, 0.03)
  b.glyph = S.Glyph(b, 28)
  b.glyph:SetPoint("LEFT", 16, 0)
  b.name = title(b, "", 14)
  b.name:SetPoint("TOPLEFT", 56, -10)
  b.zone = S.Text(b, 13, C.sub)
  b.zone:SetPoint("BOTTOMLEFT", 56, 10)
  ui.biome = b
  y = y - NOW_BLOCK - 16

  local function section(heading)
    local h = title(page, heading, 14)
    h:SetPoint("TOPLEFT", 0, y)
    y = y - 14 - 12
    local rows = {}
    for i = 1, MAX_ROWS do
      rows[i] = itemRow(page)
      rows[i]:SetPoint("TOPLEFT", 0, y - (i - 1) * NOW_STEP)
    end
    local empty = S.Text(page, 13, C.dim)
    empty:SetPoint("TOPLEFT", 0, y - 4)
    return h, rows, empty
  end
  ui.biomeHead, ui.biomeRows, ui.biomeEmpty = section("Boosted here")
  ui.targetHead, ui.targetRows, ui.targetEmpty = section("Boosted against your target")
end

-- which recommendations come from the biome and which from the target. Every item whose bonus is on is listed:
-- SG's pick per slot first, then the other choices, then the ones what you wear already beats, then what you're
-- wearing (marked Equipped).
local function splitRecs()
  local recs, seen = {}, {}
  local function add(r) if not seen[r.item.id] then seen[r.item.id] = true; recs[#recs + 1] = r end end
  for _, r in ipairs(SG.recs and (SG.recs.choices or SG.recs.list) or {}) do add(r) end
  for _, r in ipairs(SG.recs and SG.recs.more or {}) do add(r) end
  local sit = SG.recs and SG.recs.situation or {}
  if SG.WornActive and SG.recs then
    local ok, worn = pcall(SG.WornActive, SG, sit)
    for _, w in ipairs(ok and worn or {}) do add(w) end
  end
  local biome, target = {}, {}
  for _, r in ipairs(recs) do
    local d = r.item.data or SG.Items[r.item.id]
    local inBiome = false
    for _, k in ipairs(S.ItemBiomes(d)) do if sit.conds and sit.conds[k] then inBiome = true end end
    for _, k in ipairs(d and d.conds or {}) do if sit.conds and sit.conds[k] then inBiome = true end end   -- procs, "doubled in ..." 
    if inBiome or r.item.original then biome[#biome + 1] = r else target[#target + 1] = r end
  end
  return biome, target
end

local function fillRows(rows, list, empty, emptyText, max)
  for i, r in ipairs(rows) do
    local rec = i <= (max or #rows) and list[i] or nil
    r.rec = rec
    if rec then
      local it = rec.item
      r.icon:SetTexture(iconOf(it.id))
      r.name:SetText((it.link and it.link:match("%[(.-)%]")) or it.name or "?")
      local d = it.data or SG.Items[it.id]
      local q = (C_Item and C_Item.GetItemQualityByID and SG.Safe(C_Item.GetItemQualityByID(it.id))) or (d and d.q)
      r.name:SetTextColor(S.QualityColor(q))
      local why = rec.why and rec.why[1] or ""
      if rec.worse then why = why .. " · what you wear is boosted more" end
      r.bonus:SetText(why:sub(1, 1):upper() .. why:sub(2))
      local right = r.equip
      if rec.worn then
        local n = SG.SLOTNAME and SG.SLOTNAME[rec.slot] or ""
        r.on:SetText("Equipped · " .. n:sub(1, 1):upper() .. n:sub(2))
        r.on:Show(); r.equip:Hide(); right = r.on
      else
        r.on:Hide(); r.equip:Show()
      end
      r.name:SetPoint("RIGHT", right, "LEFT", -12, 0)
      r.bonus:SetPoint("RIGHT", right, "LEFT", -12, 0)
      r:Show()
    else
      r:Hide()
    end
  end
  empty:SetText(emptyText or "")
  empty:SetShown(#list == 0)
end

local function refreshNow()
  local ctx = SG.ctx or {}
  local here = S.BiomesHere()
  local key = here[1]
  local b = ui.biome
  if key then
    S.SetGlyph(b.glyph, key, true)
    b.name:SetText(S.BiomeLine(here, 14))
  else
    b.glyph:Hide()
    b.name:SetText(ctx.ready and "No biome here" or "Finding out where you are")
  end
  local zone = ctx.subzone and ctx.subzone ~= "" and ctx.subzone ~= ctx.zone and (ctx.zone .. ", " .. ctx.subzone) or ctx.zone
  b.zone:SetText(zone or "")
  b.name:ClearAllPoints(); b.zone:ClearAllPoints()
  local x = key and 56 or 16
  b.name:SetPoint("TOPLEFT", x, -10); b.zone:SetPoint("BOTTOMLEFT", x, 10)

  local biome, target = splitRecs()
  fillRows(ui.biomeRows, biome, ui.biomeEmpty, key and "Nothing in your bags is boosted here." or "Nothing to swap.")
  local why
  if ctx.inInstance and ctx.instanceType == "raid" then why = "In raids the game hides your target's type. Target a boss: the SG raid button lights up when you carry gear for it."
  elseif ctx.inInstance then why = "In dungeons only biome bonuses count."
  elseif not SG.TargetTypesInWorld() then why = "Creature types count against raid bosses only. Alerts > Creature types turns on the open world."
  elseif not ctx.target then why = "No target. Elites, rares and world bosses count."
  else why = "Nothing in your bags is boosted against this target." end
  -- the target section sits under however many biome rows there are
  local shown = math.max(1, math.min(#biome, MAX_ROWS))
  local top = -28 - NOW_BLOCK - 16 - 26 - shown * NOW_STEP - 16
  ui.targetHead:ClearAllPoints(); ui.targetHead:SetPoint("TOPLEFT", 0, top)
  for i, r in ipairs(ui.targetRows) do r:ClearAllPoints(); r:SetPoint("TOPLEFT", 0, top - 26 - (i - 1) * NOW_STEP) end
  -- only as many target rows as fit on the page
  local fit = math.floor((PAGE_H + top - 26 + LIST_GAP) / NOW_STEP)
  ui.targetEmpty:ClearAllPoints(); ui.targetEmpty:SetPoint("TOPLEFT", 0, top - 30)
  ui.targetEmpty:SetWidth(CONTENT_W); ui.targetEmpty:SetWordWrap(true)
  fillRows(ui.targetRows, target, ui.targetEmpty, why, math.max(1, fit))
end

------------------------------------------------------------------ page: Alerts
local WHEN = { "Ask", "Swap", "Off" }
local function whenIndex()
  if SG.char.autoSwap then return 2 elseif SG.db.popupOff then return 3 end
  return 1
end

local function pairDesc(group)
  local n = SG.char.replace and SG.char.replace[group]
  local what = SG.PAIR_NAMES[group]
  if not n then return "Auto picks the one with no active bonus." end
  local slots = group == "TRINKET" and { 13, 14 } or { 11, 12 }
  local name = SG:EquippedName(slots[n])
  return string.format("Always takes off your %s %s%s.", SG.PAIR_POS[n], what, name and (": " .. name) or " (empty right now)")
end

local NOTES = { "all", "problems", "off" }

local function buildAlerts(page)
  local y = pageTitle(page, "Alerts")
  -- previews, top right beside the title
  ui.testNote = S.Button(page, "Test note", 96)
  ui.testNote:SetPoint("TOPRIGHT", 0, 6)
  ui.testNote:SetScript("OnClick", function() SG:TestNote() end)
  ui.test = S.Button(page, "Test alert", 96)
  ui.test:SetPoint("RIGHT", ui.testNote, "LEFT", -8, 0)
  ui.test:SetScript("OnClick", function() SG:TestAlert() end)

  ui.when = S.Segmented(page, WHEN, function(i)
    SG.char.autoSwap = (i == 2) or nil
    SG.db.popupOff = (i == 3)
    if i ~= 1 then SG:HidePopup(true) end
    if SG.swap then wipe(SG.swap.dismissed) end
    if SG.CheckPrompt then SG:CheckPrompt() end
    SG:RefreshOptions()
  end)
  -- the first row's text runs to two lines
  y = row(page, y, "When a bonus turns on", "Ask shows the alert. Swap equips it for you before the pull.", ui.when, 76)

  ui.targetTypes = S.Segmented(page, { "Raids only", "Open world too" }, function(i)
    SG.db.targetTypes = i == 2 and "world" or "raids"
    if SG.RefreshRecommendation then SG.RefreshRecommendation("creature types setting") end
    SG:RefreshOptions()
  end)
  y = row(page, y, "Creature types", "Raid bosses only, or open-world elites and rares too.", ui.targetTypes)

  ui.putBack = S.Switch(page, function(v)
    SG.db.putBack = v and true or false
    if SG.RefreshRecommendation then SG.RefreshRecommendation("put back setting") end
  end)
  y = row(page, y, "Put my usual gear back", "When the bonus ends, swap back what SG took off.", ui.putBack)

  ui.notes = S.Segmented(page, { "All", "Problems", "Off" }, function(i) SG.db.notes = NOTES[i] end)
  y = row(page, y, "Notes after swaps", "What Swap mode changed, with Undo.", ui.notes)

  local function pair(group, heading)
    local seg = S.Segmented(page, { "Auto", "Top", "Bottom" }, function(i)
      SG:SetReplaceSlot(group, i - 1)
      SG:RefreshOptions()
    end)
    local r
    y, r = row(page, y, heading, pairDesc(group), seg)
    seg.desc = r.desc
    r.desc:SetWordWrap(false)          -- item names can be long: one line, cut with ...
    return seg
  end
  ui.trinket = pair("TRINKET", "Trinket to take off")
  ui.ring = pair("FINGER", "Ring to take off")

  ui.sound = S.Switch(page, function(v) SG.db.sound = v and true or false end)
  y = row(page, y, "Sound", "A short chime when the alert appears.", ui.sound)
end

------------------------------------------------------------------ page: Raids
local function buildRaids(page)
  local y = pageTitle(page, "Raids")
  ui.raid = S.Segmented(page, { "Ask", "Off" }, function(i)
    SG.db.raidBoss = i == 2 and "off" or "ask"
    if i == 2 then SG:HideRaidPick(); SG:LightRaidButton(nil) end
    if SG.ScheduleRaidPick then SG.ScheduleRaidPick() end
  end)
  y = row(page, y, "Raid bosses", "A banner when you carry gear for the boss.", ui.raid)

  ui.pullPotions = S.Switch(page, function(v)
    SG.db.pullPotions = v and true or false
    if not v then SG:HidePullPrompt() end
    SG:UpdateRaidButton()
  end)
  y = row(page, y, "Potions at the pull", "Names the slaying potion to drink when the fight starts.", ui.pullPotions)
end

------------------------------------------------------------------ page: Display
local function buildDisplay(page)
  local y = pageTitle(page, "Display")
  ui.label = S.Switch(page, function(v) SG.db.showLabel = v; if SG.UpdateLabel then SG:UpdateLabel() end end)
  y = row(page, y, "Biome under minimap", "Shows the biome you're in. Drag it anywhere.", ui.label)
  ui.badges = S.Switch(page, function(v) SG.db.bagBadges = v; if SG.RefreshBadges then SG:RefreshBadges() end end)
  y = row(page, y, "Bonus icons on bag items", "The biome or creature type, so you don't sell or delete them. Baganator, atrocityEssentials, EllesmereUI and the default bags.", ui.badges)
  ui.tooltip = S.Switch(page, function(v) SG.db.tooltipLine = v end)
  y = row(page, y, "Bonus numbers in tooltips", "Writes the real numbers into the item's green line, and whether it's active. Works with every bag addon.", ui.tooltip)
  ui.bagTab = S.Switch(page, function(v)
    SG.db.bagTab = v and true or false
    if not v then SG:SetHighlight(false) end
    if SG.RefreshBagTab then SG.RefreshBagTab() end
  end)
  y = row(page, y, "Bonus gear button on bags", "Click it to light up everything with a bonus.", ui.bagTab)
  ui.bank = S.Switch(page, function(v) SG.db.bankPanel = v and true or false end)
  y = row(page, y, "Panel at the bank", "Beside the bank: your sets, and Deposit for bonus gear.", ui.bank)
  ui.charTab = S.Switch(page, function(v)
    SG.db.charTab = v and true or false
    if SG.SetupCharTab then SG.SetupCharTab() end
  end)
  y = row(page, y, "Gear sets tab on the character panel", "Beside the equipment manager: equip, make and edit sets.", ui.charTab)

  local ctl = CreateFrame("Frame", nil, page)
  ctl:SetSize(80 + 8 + 80, 28)
  ui.unlock = S.Button(ctl, "Unlock", 80)
  ui.unlock:SetPoint("RIGHT")
  ui.unlock:SetScript("OnClick", function() SG:SetUnlocked(not SG:Unlocked()); SG:RefreshOptions() end)
  ui.resetPos = S.Button(ctl, "Reset", 80)
  ui.resetPos:SetPoint("RIGHT", ui.unlock, "LEFT", -8, 0)
  -- the alert and label back to their default spots. Anything anchored in EllesmereUI is left where it is
  -- (EllesmereUI would put it straight back).
  ui.resetPos:SetScript("OnClick", function()
    local kept = {}
    for _, fn in ipairs({ SG.ResetPopupPosition, SG.ResetLabelPosition }) do
      local ok, label = fn(SG)
      if ok == false and label then kept[#kept + 1] = label end
    end
    if #kept > 0 then
      SG:Print("%s %s anchored in EllesmereUI, so %s where EllesmereUI puts %s. Remove the anchor in EllesmereUI's Unlock Mode to reset %s.",
        table.concat(kept, " and "), #kept > 1 and "are" or "is", #kept > 1 and "they stay" or "it stays", #kept > 1 and "them" or "it", #kept > 1 and "them" or "it")
    end
  end)
  ui.size = S.Slider(page, S.SIZE_MIN, S.SIZE_MAX, 160, "%d%%", function(v)
    SG.db.size = v
    if not S.ApplyScale() then SG:Print("Size changes when combat ends") end
    if win then win:ClearAllPoints(); win:SetPoint("CENTER") end   -- the window grows from the middle
  end)
  y = row(page, y, "Size", "Alerts, the raid button and labels. This window stays 75% to 130%.", ui.size, 68)   -- two lines

  local r
  y, r = row(page, y, "Move frames", "Grid, snapping and coordinates. Esc or Done to finish.", ctl)
  ui.moveDesc = r.desc
end

------------------------------------------------------------------ page: Gear guide
-- Every item with a biome or creature-type bonus, grouped, with where it comes from (Data\Sources.lua).
local GUIDE_LIST_W, GUIDE_GAP, GUIDE_ROW_H, GUIDE_ROW_GAP = 184, 16, 60, LIST_GAP
local GUIDE_GROUP_H, GUIDE_TOP = 32, -28 - 16   -- a group row; where the lists start (under the switch and search)
local GUIDE_ITEMS_W = CONTENT_W - GUIDE_LIST_W - GUIDE_GAP
local GUIDE_GROUP_ROWS, GUIDE_ITEM_ROWS = 10, 6

local SHORT = { CAVERN = "Caverns", STRONGHOLD = "Strongholds", HAUNTED = "Haunted", VOLCANIC = "Volcanic", SWAMP = "Swamps",
                SNOWY = "Snowy", MOUNTAIN = "Mountains", WASTELAND = "Wasteland", DESERT = "Desert", FOREST = "Forests" }
local MOB_NAME = { BEAST = "Beasts", DEMON = "Demons", DRAGONKIN = "Dragonkin", ELEMENTAL = "Elementals", GIANT = "Giants",
                   HUMANOID = "Humanoids", MECHANICAL = "Mechanicals", UNDEAD = "Undead" }
local GUIDE_STAT = { ATTACK_POWER = "Attack Power", RANGED_ATTACK_POWER = "Ranged Attack Power", SPELL_DAMAGE = "Spell Damage",
  HEALING_POWER = "Healing", M_P5 = "Mana per 5 sec", MP5 = "Mana per 5 sec", SPIRIT = "Spirit", STRENGTH = "Strength",
  AGILITY = "Agility", STAMINA = "Stamina", INTELLECT = "Intellect", SPELL_PIERCING = "Spell Penetration",
  BLOCK_RATING = "Block", CRIT_RATING = "Crit", HIT_RATING = "Hit", DEFENSE_RATING = "Defense", ARMOR = "Armor",
  FIRE_RESISTANCE = "Fire Resistance", FROST_RESISTANCE = "Frost Resistance", NATURE_RESISTANCE = "Nature Resistance",
  SHADOW_RESISTANCE = "Shadow Resistance", ARCANE_RESISTANCE = "Arcane Resistance" }
local SLOT_NAME = { TRINKET = "Trinket", FINGER = "Ring", NECK = "Neck", HEAD = "Head", SHOULDER = "Shoulder", BACK = "Back",
  CHEST = "Chest", WRIST = "Wrist", HANDS = "Hands", WAIST = "Waist", LEGS = "Legs", FEET = "Feet", WEAPON = "Weapon",
  RANGED = "Ranged", OFFHAND = "Off hand", SHIELD = "Shield" }
local SOURCE_KIND = { drop = "Drop", quest = "Quest", vendor = "Vendor", rep = "Reputation", crafted = "Crafted", pvp = "PvP" }

-- groups: { B = { [biome] = { entries } }, M = { [type key] = { entries } } }, entry = { id, d, s = stats or nil }
local guideGroups
local function guideData()
  if guideGroups then return guideGroups end
  local g = { B = {}, M = {} }
  local function add(kind, key, id, d, stats)
    local list = g[kind][key] or {}
    g[kind][key] = list
    for _, e in ipairs(list) do if e.id == id then return end end
    list[#list + 1] = { id = id, d = d, s = stats }
  end
  for id, d in pairs(SG.Items) do
    for _, a in ipairs(d.area or {}) do if S.BIOME[a.c] then add("B", a.c, id, d, a.s) end end
    for _, k in ipairs(d.conds or {}) do if S.BIOME[k] then add("B", k, id, d) end end
    for _, m in ipairs(d.mob or {}) do
      for _, t in ipairs(m.c or {}) do if SG.CreatureTypes[t] then add("M", SG.CreatureTypes[t], id, d, m.s) end end
    end
    for _, t in ipairs(d.mobs or {}) do if SG.CreatureTypes[t] then add("M", SG.CreatureTypes[t], id, d) end end
  end
  for _, kind in pairs(g) do
    for _, list in pairs(kind) do
      table.sort(list, function(a, b)
        if (a.d.ilvl or 0) ~= (b.d.ilvl or 0) then return (a.d.ilvl or 0) > (b.d.ilvl or 0) end
        if a.d.n ~= b.d.n then return (a.d.n or "") < (b.d.n or "") end
        return a.id < b.id
      end)
    end
  end
  guideGroups = g
  return g
end
SG._guideData = guideData

-- "+12 Attack Power, +6 Spell Damage" (melee and ranged attack power of the same size count once)
local function guideBonus(e)
  local s = e.s
  if not s or next(s) == nil then
    local fx = e.d.fx and e.d.fx[1] and e.d.fx[1].text
    return fx or "Effect while here, no stat bonus", true
  end
  local t = SG.BonusText and SG.BonusText(s, e.d.b, e.d.guessed)   -- worded like the item: "Attack power tripled"
  if t then return t:sub(1, 1):upper() .. t:sub(2) end
  local keys = {}
  for k in pairs(s) do keys[#keys + 1] = k end
  table.sort(keys)
  local res, out = 0, {}
  for _, k in ipairs(keys) do if k:find("_RESISTANCE$") then res = res + 1 end end
  local allRes = res == 5 and s.FIRE_RESISTANCE
  if allRes then for _, k in ipairs(keys) do if k:find("_RESISTANCE$") and s[k] ~= allRes then allRes = nil end end end
  for _, k in ipairs(keys) do
    local skip = (k == "RANGED_ATTACK_POWER" and s.ATTACK_POWER == s[k]) or (allRes and k:find("_RESISTANCE$"))
    if not skip then out[#out + 1] = string.format("+%s %s", tostring(s[k]), GUIDE_STAT[k] or k:lower()) end
  end
  if allRes then out[#out + 1] = string.format("+%d all resistances", allRes) end
  return table.concat(out, ", ")
end
SG._guideBonus = guideBonus

local function sourceText(src, colored)
  if not src then return "Source unknown" end
  local kind = SOURCE_KIND[src[1]] or src[1]
  if colored then kind = "|cffb8a68c" .. kind .. "|r" end
  local parts = { kind }
  if src[2] and src[2] ~= "" and src[1] ~= "pvp" then parts[#parts + 1] = src[2] end
  if src[3] and src[3] ~= "" then parts[#parts + 1] = src[3] end
  return table.concat(parts, " · ")
end
SG._sourceText = sourceText

local function ownedMap()
  local m = {}
  for _, it in ipairs(SG.inv and SG.inv.list or {}) do if it.id then m[it.id] = "In bags" end end
  for slot = 1, 19 do
    local id = SG.Safe(GetInventoryItemID("player", slot))
    if id then m[id] = "Equipped" end
  end
  return m
end

local guide = { kind = "B", key = nil, query = "", offset = 0 }
ui.guide = guide

local function groupLabel(kind, key) return kind == "B" and S.BiomeLabel(key) or (MOB_NAME[key] or key) end

local function guideFiltered(kind, key)
  local list = guideData()[kind][key] or {}
  local q = guide.query:lower()
  if q == "" then return list end
  local out = {}
  for _, e in ipairs(list) do
    local hit = (e.d.n or ""):lower():find(q, 1, true)
    for _, src in ipairs(not hit and SG.Sources and SG.Sources[e.id] or {}) do
      if ((src[2] or "") .. " " .. (src[3] or "")):lower():find(q, 1, true) then hit = true; break end
    end
    if hit then out[#out + 1] = e end
  end
  return out
end
SG._guideFiltered = guideFiltered

local function guideKeys(kind)
  local keys = {}
  if kind == "B" then
    for _, k in ipairs(S.BIOME_ORDER) do if guideData().B[k] then keys[#keys + 1] = k end end
  else
    for k in pairs(guideData().M) do keys[#keys + 1] = k end
    table.sort(keys, function(a, b) return (MOB_NAME[a] or a) < (MOB_NAME[b] or b) end)
  end
  return keys
end

local refreshGuide

local function guideTooltip(r)
  local e = r.entry
  if not e or not GameTooltip then return end
  GameTooltip:SetOwner(r, "ANCHOR_RIGHT", 4, 0)
  GameTooltip:SetItemByID(e.id)
  GameTooltip:AddLine(" ")
  local bonus, isText = guideBonus(e)
  local where = guide.kind == "B" and ("in " .. S.BiomeLabel(guide.key) .. " areas") or ("against " .. (MOB_NAME[guide.key] or guide.key))
  GameTooltip:AddLine(isText and bonus or (bonus .. " " .. where), C.green[1], C.green[2], C.green[3], true)
  local srcs = SG.Sources and SG.Sources[e.id]
  if srcs then
    for _, src in ipairs(srcs) do GameTooltip:AddLine(sourceText(src, true), C.name[1], C.name[2], C.name[3], true) end
  else
    GameTooltip:AddLine("Source unknown", C.sub[1], C.sub[2], C.sub[3])
  end
  GameTooltip:Show()
end

local function buildGuide(page)
  -- top: Biomes / Creature types, and search
  ui.guideKind = S.Segmented(page, { "Biomes", "Creature types" }, function(i)
    guide.kind = i == 1 and "B" or "M"
    guide.key, guide.offset = nil, 0
    refreshGuide()
  end)
  ui.guideKind:SetPoint("TOPLEFT", 0, 0)

  local box = CreateFrame("EditBox", nil, page)
  box:SetSize(200, 28)
  box:SetPoint("TOPRIGHT", 0, 0)
  box:SetAutoFocus(false)
  box:SetFont(S.FontPath(), 13, "")
  box:SetTextColor(C.text[1], C.text[2], C.text[3])
  box:SetTextInsets(12, 12, 0, 0)
  box:SetMaxLetters(40)
  box.border = S.Border(box, 1, 1, 1, 0.10)
  box.hint = S.Text(box, 13, C.dim)
  box.hint:SetPoint("LEFT", 12, 0)
  box.hint:SetText("Search items or zones")
  box:SetScript("OnTextChanged", function(self)
    local t = self:GetText() or ""
    self.hint:SetShown(t == "")
    if t ~= guide.query then guide.query, guide.offset = t, 0; refreshGuide() end
  end)
  box:SetScript("OnEscapePressed", function(self) self:ClearFocus() end)
  box:SetScript("OnEnterPressed", function(self) self:ClearFocus() end)
  ui.guideSearch = box

  local top = GUIDE_TOP
  -- left: the groups
  ui.guideGroups = {}
  for i = 1, GUIDE_GROUP_ROWS do
    local b = CreateFrame("Button", nil, page)
    b:SetSize(GUIDE_LIST_W, GUIDE_GROUP_H)
    b:SetPoint("TOPLEFT", 0, top - (i - 1) * (GUIDE_GROUP_H + 4))
    b.sel = S.Fill(b, 1, 1, 1, 0.06, "BACKGROUND"); b.sel:Hide()
    b.hl = S.Fill(b, 1, 1, 1, 0.03, "BORDER"); b.hl:Hide()
    b.glyph = S.Glyph(b, 16)
    b.glyph:SetPoint("LEFT", 12, 0)
    b.count = S.Text(b, 13, C.dim)
    b.count:SetPoint("RIGHT", -12, 0)
    b.here = b:CreateTexture(nil, "ARTWORK")
    b.here:SetTexture(S.WHITE); b.here:SetVertexColor(C.green[1], C.green[2], C.green[3], 1)
    b.here:SetSize(4, 4)
    b.here:SetPoint("RIGHT", b.count, "LEFT", -6, 0)
    b.text = S.Text(b, 14, C.sub)
    b.text:SetPoint("LEFT", b.glyph, "RIGHT", 8, 0)
    b.text:SetPoint("RIGHT", b.here, "LEFT", -4, 0)
    b:SetScript("OnEnter", function(self) if not self.sel:IsShown() then self.hl:Show() end end)
    b:SetScript("OnLeave", function(self) self.hl:Hide() end)
    b:SetScript("OnClick", function(self) guide.key, guide.offset = self.key, 0; refreshGuide() end)
    b:Hide()
    ui.guideGroups[i] = b
  end

  -- right: the items in the picked group
  local x = GUIDE_LIST_W + GUIDE_GAP
  ui.guideGlyph = S.Glyph(page, 20)
  ui.guideGlyph:SetPoint("TOPLEFT", x, top - 4)
  ui.guideTitle = S.Text(page, 16, C.text)
  ui.guideTitle:SetPoint("LEFT", ui.guideGlyph, "RIGHT", 8, 0)
  ui.guideCount = S.Text(page, 13, C.sub)
  ui.guideCount:SetPoint("LEFT", ui.guideTitle, "RIGHT", 8, 0)
  ui.guideNote = S.Text(page, 13, C.sub)
  ui.guideNote:SetPoint("TOPLEFT", x, top - 32)
  ui.guideNote:SetWidth(GUIDE_ITEMS_W)
  ui.guideNote:SetWordWrap(true)

  local list = CreateFrame("Frame", nil, page)
  list:SetPoint("TOPLEFT", x, top - 36)
  list:SetSize(GUIDE_ITEMS_W, PAGE_H + top + 36)
  list:EnableMouseWheel(true)
  list:SetScript("OnMouseWheel", function(_, delta)
    guide.offset = guide.offset - (delta or 0)
    refreshGuide()
  end)
  ui.guideList = list

  ui.guideRows = {}
  for i = 1, GUIDE_ITEM_ROWS do
    local r = CreateFrame("Frame", nil, list)
    r:SetSize(GUIDE_ITEMS_W - 8, GUIDE_ROW_H)
    r.bg = S.Fill(r, 1, 1, 1, 0.03, "BACKGROUND")
    r.icon = r:CreateTexture(nil, "ARTWORK")
    r.icon:SetSize(44, 44)
    r.icon:SetPoint("LEFT", 8, 0)
    r.icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
    r.own = S.Text(r, 13, C.green)
    r.own:SetPoint("TOPRIGHT", -12, -7)
    r.name = S.Text(r, 14, C.text)
    r.name:SetPoint("TOPLEFT", 64, -7)
    r.name:SetPoint("RIGHT", r.own, "LEFT", -8, 0)
    r.bonus = S.Text(r, 13, C.sub)
    r.bonus:SetPoint("TOPLEFT", 64, -25)
    r.bonus:SetPoint("RIGHT", -12, 0)
    r.src = S.Text(r, 13, C.sub)
    r.src:SetPoint("TOPLEFT", 64, -41)
    r.src:SetPoint("RIGHT", -12, 0)
    r:EnableMouse(true)
    r:EnableMouseWheel(true)
    r:SetScript("OnMouseWheel", function(_, delta) guide.offset = guide.offset - (delta or 0); refreshGuide() end)
    r:SetScript("OnEnter", function(self) self.bg:SetVertexColor(1, 1, 1, 0.07); guideTooltip(self) end)
    r:SetScript("OnLeave", function(self) self.bg:SetVertexColor(1, 1, 1, 0.03); if GameTooltip then GameTooltip:Hide() end end)
    r:Hide()
    ui.guideRows[i] = r
  end
  -- scroll position: a 2px bar on the right edge of the list
  ui.guideThumb = list:CreateTexture(nil, "ARTWORK")
  ui.guideThumb:SetTexture(S.WHITE)
  ui.guideThumb:SetVertexColor(1, 1, 1, 0.18)
  ui.guideThumb:SetWidth(2)
  ui.guideEmpty = S.Text(list, 14, C.sub)
  ui.guideEmpty:SetPoint("TOPLEFT", 8, -8)
end

refreshGuide = function()
  if not ui.guideRows then return end
  local kind = guide.kind
  ui.guideKind:Select(kind == "B" and 1 or 2)
  local keys = guideKeys(kind)
  local here = kind == "B" and S.CurrentBiome() or nil
  if not guide.key or not guideData()[kind][guide.key] then
    guide.key = (here and guideData().B[here] and here) or keys[1]
  end
  for i, b in ipairs(ui.guideGroups) do
    local key = keys[i]
    b.key = key
    if key then
      local n = #guideFiltered(kind, key)
      if kind == "B" then S.SetGlyph(b.glyph, key, true) else S.SetGlyph(b.glyph, key, false, C.beige) end
      b.text:SetText(kind == "B" and (SHORT[key] or S.BiomeLabel(key)) or (MOB_NAME[key] or key))
      b.count:SetText(n)
      local on = key == guide.key
      b.sel:SetShown(on)
      local c = on and C.text or C.sub
      b.text:SetTextColor(c[1], c[2], c[3])
      b.here:SetShown(key == here)
      b:SetAlpha((guide.query ~= "" and n == 0) and 0.4 or 1)
      b:Show()
    else
      b:Hide()
    end
  end

  local key = guide.key
  local rows = key and guideFiltered(kind, key) or {}
  local all = key and #(guideData()[kind][key] or {}) or 0
  if kind == "B" then S.SetGlyph(ui.guideGlyph, key, true) else S.SetGlyph(ui.guideGlyph, key, false, C.beige) end
  ui.guideTitle:SetText(key and groupLabel(kind, key) or "")
  ui.guideCount:SetText(guide.query ~= "" and string.format("%d of %d items", #rows, all) or string.format("%d items", all))
  local note = kind == "M" and (SG.TargetTypesInWorld() and "Raid bosses (the SG raid button), and open-world elites, rares and world bosses. Not in dungeons."
    or "Raid bosses only: you pick from the SG raid button. Alerts > Creature types adds the open world.")
    or (key and key == here and "You're here now.") or ""
  ui.guideNote:SetText(note)

  -- the list moves down under the note when there is one
  local top = GUIDE_TOP
  local listTop = top - 36 - (note ~= "" and (kind == "M" and 40 or 24) or 0)
  ui.guideList:ClearAllPoints()
  ui.guideList:SetPoint("TOPLEFT", GUIDE_LIST_W + GUIDE_GAP, listTop)
  local listH = PAGE_H + listTop
  ui.guideList:SetHeight(listH)
  local visible = math.min(GUIDE_ITEM_ROWS, math.floor((listH + GUIDE_ROW_GAP) / (GUIDE_ROW_H + GUIDE_ROW_GAP)))
  local maxOff = math.max(0, #rows - visible)
  guide.offset = math.max(0, math.min(guide.offset, maxOff))

  local owned = ownedMap()
  for i, r in ipairs(ui.guideRows) do
    local e = i <= visible and rows[guide.offset + i]
    r.entry = e or nil
    if e then
      r:ClearAllPoints()
      r:SetPoint("TOPLEFT", 0, -(i - 1) * (GUIDE_ROW_H + GUIDE_ROW_GAP))
      r.icon:SetTexture(iconOf(e.id))
      r.name:SetText(e.d.n or ("item " .. e.id))
      r.name:SetTextColor(S.QualityColor(e.d.q))
      r.own:SetText(owned[e.id] or "")
      local bonus = guideBonus(e)
      r.bonus:SetText(bonus .. " · " .. (SLOT_NAME[e.d.slot or ""] or e.d.slot or ""))
      local srcs = SG.Sources and SG.Sources[e.id]
      local more = srcs and #srcs > 1 and (" |cff5e5a56+" .. (#srcs - 1) .. "|r") or ""
      r.src:SetText(sourceText(srcs and srcs[1], true) .. more)
      r:Show()
    else
      r:Hide()
    end
  end
  ui.guideEmpty:SetText(#rows == 0 and (guide.query ~= "" and ("Nothing here matches \"" .. guide.query .. "\".") or "Nothing here.") or "")
  -- scroll thumb
  if #rows > visible and visible > 0 then
    local h = math.max(16, listH * visible / #rows)
    ui.guideThumb:SetHeight(h)
    ui.guideThumb:ClearAllPoints()
    ui.guideThumb:SetPoint("TOPRIGHT", 0, -(listH - h) * guide.offset / maxOff)
    ui.guideThumb:Show()
  else
    ui.guideThumb:Hide()
  end
end
ui.refreshGuide = function() refreshGuide() end

------------------------------------------------------------------ page: Gear sets
-- Your own sets: a name and the bonus gear you pick for it. Left: the sets. Right: the picked set's items and
-- where each one is (worn, bags, bank, missing), or the picker (Worn / Bags / Bank tabs, bonus gear only).
local SET_LIST_W, SET_GAP, SET_ROW_H, PICK_ROW_H = 184, 16, 48, 40
local SET_ITEM_H = 40           -- a row in the set's item list
local SET_DETAIL_W = CONTENT_W - SET_LIST_W - SET_GAP
local SET_ITEM_ROWS, PICK_ROWS = 7, 6
local PICK_TABS = { "worn", "bags", "bank" }
local setsUI = { sel = 1, offset = 0, picking = false, tab = "worn", ticked = {}, drop = {}, msg = nil }
ui.sets = setsUI
local refreshSets

local function hexOf(c) return string.format("%02x%02x%02x", c[1] * 255, c[2] * 255, c[3] * 255) end
local function col(c, t) return "|cff" .. hexOf(c) .. t .. "|r" end
local TAG = { worn = { "Worn", C.green }, bags = { "In bags", C.name }, bank = { "In bank", C.bronze }, missing = { "Missing", C.red } }

local function currentSet() return SG.Sets()[setsUI.sel] end

-- the short line under a set's name, and the line beside Equip set
local function setSummary(set)
  local c, n = SG:SetStatus(set), #(set.items or {})
  if n == 0 then return col(C.sub, "No items yet") end
  if c.missing > 0 then return col(C.red, c.missing .. " missing") end
  if c.bank > 0 then return col(C.bronze, c.bank .. " in your bank") end
  if c.bags > 0 then return col(C.sub, c.bags .. " in your bags") end
  return col(C.green, "Wearing all " .. n)
end
local function setFooter(set)
  local c = SG:SetStatus(set)
  local extra = {}
  if c.bank > 0 then extra[#extra + 1] = col(C.bronze, c.bank .. " in bank") end
  if c.missing > 0 then extra[#extra + 1] = col(C.red, c.missing .. " missing") end
  local tail = #extra > 0 and (col(C.dim, "  ·  ") .. table.concat(extra, col(C.dim, "  ·  "))) or ""
  if c.bags > 0 then return col(C.text, tostring(c.bags)) .. col(C.sub, " to put on") .. tail, true end
  if c.bank > 0 and c.missing == 0 then return col(C.bronze, c.bank .. " still in your bank"), false end
  if c.missing > 0 or c.bank > 0 then return table.concat(extra, col(C.dim, "  ·  ")), false end
  return col(C.green, "Wearing the whole set"), false
end

local function bonusLine(d, slotGroup)
  local g, colored, text = SG.BonusLabel(d)
  return g, colored, text .. (slotGroup and SLOT_NAME[slotGroup] and ("  ·  " .. SLOT_NAME[slotGroup]) or "")
end

local function nameOf(id, link, d)
  return (link and link:match("%[(.-)%]")) or (d and d.n) or ("item " .. id)
end
local function qualityOf(id, d)
  local q = C_Item.GetItemQualityByID and SG.Safe(C_Item.GetItemQualityByID(id))
  return q or (d and d.q)
end

local function itemTooltip(owner, id, link)
  if not GameTooltip then return end
  GameTooltip:SetOwner(owner, "ANCHOR_RIGHT", 4, 0)
  if link and link:find("|H") then GameTooltip:SetHyperlink(link) else GameTooltip:SetItemByID(id) end
  GameTooltip:Show()
end

-- one row: icon, name, bonus line; extra on the right (a tag, or a tick box in the picker)
local function setRow(parent, h, iconSize)
  local r = CreateFrame("Button", nil, parent)
  r:SetSize(SET_DETAIL_W, h)
  r.bg = S.Fill(r, 1, 1, 1, 0.03, "BACKGROUND")
  r.hl = S.Fill(r, 1, 1, 1, 0.04, "BORDER"); r.hl:Hide()
  r.icon = r:CreateTexture(nil, "ARTWORK")
  r.icon:SetSize(iconSize, iconSize)
  r.icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
  r.name = S.Text(r, 14, C.text)
  r.name:SetWordWrap(false)
  r.glyph = S.Glyph(r, 12)
  r.bonus = S.Text(r, 13, C.sub)
  r.bonus:SetWordWrap(false)
  r:SetScript("OnEnter", function(self) self.hl:Show(); if self.id then itemTooltip(self, self.id, self.link) end end)
  r:SetScript("OnLeave", function(self) self.hl:Hide(); if GameTooltip then GameTooltip:Hide() end end)
  r:EnableMouseWheel(true)
  r:SetScript("OnMouseWheel", function(_, delta) setsUI.offset = setsUI.offset - (delta or 0); refreshSets() end)
  r:Hide()
  return r
end

local function paintRow(r, id, link, d, slotGroup)
  r.id, r.link = id, link
  r.icon:SetTexture(iconOf(id))
  r.name:SetText(nameOf(id, link, d))
  r.name:SetTextColor(S.QualityColor(qualityOf(id, d)))
  local g, colored, text = bonusLine(d, slotGroup)
  if g then S.SetGlyph(r.glyph, g, colored, C.beige) else r.glyph:Hide() end
  r.bonus:ClearAllPoints()
  if g then r.bonus:SetPoint("LEFT", r.glyph, "RIGHT", 4, 0) else r.bonus:SetPoint("TOPLEFT", r.name, "BOTTOMLEFT", 0, -2) end
  r.bonus:SetText(text)
end

local function buildSets(page)
  -- left: the sets, and New set
  setsUI.rows = {}
  for i = 1, SG.MAX_SETS do
    local b = CreateFrame("Button", nil, page)
    b:SetSize(SET_LIST_W, SET_ROW_H)
    b:SetPoint("TOPLEFT", 0, -(i - 1) * (SET_ROW_H + LIST_GAP))
    b.bg = S.Fill(b, 1, 1, 1, 0.03, "BACKGROUND")
    b.bar = b:CreateTexture(nil, "ARTWORK")
    b.bar:SetTexture(S.WHITE); b.bar:SetVertexColor(C.bronze[1], C.bronze[2], C.bronze[3], 1)
    b.bar:SetWidth(2); b.bar:SetPoint("TOPLEFT", 0, -8); b.bar:SetPoint("BOTTOMLEFT", 0, 8)
    b.name = S.Text(b, 14, C.text)
    b.name:SetPoint("TOPLEFT", 12, -8); b.name:SetPoint("RIGHT", -12, 0); b.name:SetWordWrap(false)
    b.what = S.Text(b, 13, C.sub)
    b.what:SetPoint("BOTTOMLEFT", 12, 8); b.what:SetPoint("RIGHT", -12, 0); b.what:SetWordWrap(false)
    b:SetScript("OnClick", function(self)
      setsUI.sel, setsUI.offset, setsUI.picking, setsUI.msg = self.index, 0, false, nil
      refreshSets()
    end)
    b:Hide()
    setsUI.rows[i] = b
  end
  setsUI.new = S.Button(page, "New set", SET_LIST_W)
  setsUI.new:SetScript("OnClick", function() SG:OptionsNewSet() end)

  local x = SET_LIST_W + SET_GAP
  local d = CreateFrame("Frame", nil, page)
  d:SetPoint("TOPLEFT", x, 0)
  d:SetSize(SET_DETAIL_W, PAGE_H)
  setsUI.detail = d

  -- the name
  local box = CreateFrame("EditBox", nil, d)
  box:SetSize(SET_DETAIL_W, 32)
  box:SetPoint("TOPLEFT", 0, 0)
  box:SetAutoFocus(false)
  box:SetFont(S.FontPath(), 16, "")
  box:SetTextColor(1, 1, 1)
  box:SetMaxLetters(32)
  box.line = S.Hairline(box)
  box.line:SetPoint("BOTTOMLEFT"); box.line:SetPoint("BOTTOMRIGHT")
  box.line:SetVertexColor(1, 1, 1, 0.14)
  box.hint = S.Text(box, 16, C.dim)
  box.hint:SetPoint("LEFT", 0, 0)
  box.hint:SetText("Name this set")
  box:SetScript("OnEditFocusGained", function(self) self.line:SetVertexColor(C.beige[1], C.beige[2], C.beige[3], 1) end)
  box:SetScript("OnEditFocusLost", function(self) self.line:SetVertexColor(1, 1, 1, 0.14); refreshSets() end)
  box:SetScript("OnTextChanged", function(self)
    local set, t = currentSet(), (self:GetText() or "")
    self.hint:SetShown(t == "")
    t = t:gsub("^%s+", ""):gsub("%s+$", "")
    if set and t ~= set.name then
      set.name = t
      local b = setsUI.rows[setsUI.sel]
      if b then b.name:SetText(t ~= "" and t or "New set") end
    end
  end)
  box:SetScript("OnEscapePressed", function(self) self:ClearFocus() end)
  box:SetScript("OnEnterPressed", function(self) self:ClearFocus() end)
  setsUI.name = box

  -- the set's items
  local view = CreateFrame("Frame", nil, d)
  view:SetPoint("TOPLEFT", 0, -48)
  view:SetPoint("BOTTOMRIGHT")
  setsUI.view = view
  setsUI.head = S.Text(view, 13, C.sub)
  setsUI.head:SetPoint("TOPLEFT", 0, 0)
  setsUI.head:SetText("Items")
  setsUI.addMore = CreateFrame("Button", nil, view)
  setsUI.addMore:SetSize(80, 20)
  setsUI.addMore:SetPoint("TOPRIGHT", 0, 2)
  setsUI.addMore.text = S.Text(setsUI.addMore, 13, C.beige)
  setsUI.addMore.text:SetPoint("RIGHT")
  setsUI.addMore.text:SetText("Add more")
  setsUI.addMore:SetScript("OnEnter", function(self) self.text:SetTextColor(1, 1, 1) end)
  setsUI.addMore:SetScript("OnLeave", function(self) self.text:SetTextColor(C.beige[1], C.beige[2], C.beige[3]) end)
  setsUI.count = S.Text(view, 13, C.sub)
  setsUI.count:SetPoint("RIGHT", setsUI.addMore.text, "LEFT", -12, 0)
  setsUI.items = {}
  for i = 1, SET_ITEM_ROWS do
    local r = setRow(view, SET_ITEM_H, 28)
    r:SetPoint("TOPLEFT", 0, -24 - (i - 1) * (SET_ITEM_H + LIST_GAP))
    r.icon:SetPoint("LEFT", 6, 0)
    r.remove = CreateFrame("Button", nil, r)
    r.remove:SetSize(24, 24)
    r.remove:SetPoint("RIGHT", -4, 0)
    r.remove.glyph = S.Glyph(r.remove, 10)
    r.remove.glyph:SetPoint("CENTER")
    S.SetGlyph(r.remove.glyph, "CLOSE", false, C.dim)
    r.remove:SetScript("OnEnter", function(self) S.SetGlyph(self.glyph, "CLOSE", false, C.text) end)
    r.remove:SetScript("OnLeave", function(self) S.SetGlyph(self.glyph, "CLOSE", false, C.dim) end)
    r.remove:SetScript("OnClick", function()
      local set = currentSet()
      if set and r.index then SG:RemoveFromSet(set, r.index) end
      refreshSets()
    end)
    r.tag = S.Text(r, 13, C.text)
    r.tag:SetPoint("RIGHT", r.remove, "LEFT", -8, 0)
    r.dot = r:CreateTexture(nil, "ARTWORK")
    r.dot:SetTexture(S.WHITE); r.dot:SetSize(6, 6)
    r.dot:SetPoint("RIGHT", r.tag, "LEFT", -6, 0)
    r.name:SetPoint("TOPLEFT", 44, -4); r.name:SetPoint("RIGHT", r.dot, "LEFT", -8, 0)
    r.glyph:SetPoint("BOTTOMLEFT", 44, 6)
    r.bonus:SetPoint("RIGHT", r.dot, "LEFT", -8, 0)
    setsUI.items[i] = r
  end
  setsUI.empty = CreateFrame("Frame", nil, view)
  setsUI.empty:SetPoint("TOPLEFT", 0, -24)
  setsUI.empty:SetPoint("BOTTOMRIGHT", 0, 40)
  S.Border(setsUI.empty, 1, 1, 1, 0.06)
  setsUI.empty.text = S.Text(setsUI.empty, 13, C.dim)
  setsUI.empty.text:SetPoint("CENTER", 0, 16)
  setsUI.empty.text:SetWidth(SET_DETAIL_W - 48)
  setsUI.empty.text:SetWordWrap(true)
  setsUI.empty.text:SetJustifyH("CENTER")
  setsUI.empty.text:SetText("Pick gear with a biome, creature or time of day bonus, from what you're wearing, your bags or your bank.")
  setsUI.addItems = S.Button(setsUI.empty, "Add items", 104)
  setsUI.addItems:SetPoint("TOP", setsUI.empty.text, "BOTTOM", 0, -12)
  local function openPicker()
    setsUI.picking, setsUI.tab, setsUI.offset, setsUI.msg = true, "worn", 0, nil
    wipe(setsUI.ticked); wipe(setsUI.drop)
    refreshSets()
  end
  setsUI.addItems:SetScript("OnClick", openPicker)
  setsUI.addMore:SetScript("OnClick", openPicker)

  setsUI.status = S.Text(view, 13, C.sub)
  setsUI.status:SetPoint("BOTTOMLEFT", 0, 8)
  setsUI.status:SetPoint("RIGHT", view, "RIGHT", -176, 0)
  setsUI.status:SetWordWrap(false)
  setsUI.equip = S.Button(view, "Equip set", 96)
  setsUI.equip:SetPoint("BOTTOMRIGHT", 0, 0)
  setsUI.equip:SetScript("OnClick", function()
    local set = currentSet()
    if not set then return end
    if InCombatLockdown() then setsUI.msg = col(C.red, "Can't change gear in combat"); refreshSets(); return end
    SG:EquipSet(set, function(ok, tried)
      setsUI.msg = (tried > 0 and ok < tried) and col(C.red, string.format("Put on %d of %d, the game refused the rest", ok, tried)) or nil
      refreshSets()
    end)
  end)
  setsUI.delete = CreateFrame("Button", nil, view)
  setsUI.delete:SetSize(64, 28)
  setsUI.delete:SetPoint("RIGHT", setsUI.equip, "LEFT", -12, 0)
  setsUI.delete.text = S.Text(setsUI.delete, 13, C.dim)
  setsUI.delete.text:SetPoint("RIGHT")
  setsUI.delete.text:SetText("Delete")
  setsUI.delete:SetScript("OnEnter", function(self) self.text:SetTextColor(C.red[1], C.red[2], C.red[3]) end)
  setsUI.delete:SetScript("OnLeave", function(self) self.text:SetTextColor(C.dim[1], C.dim[2], C.dim[3]) end)
  setsUI.delete:SetScript("OnClick", function()
    local set = currentSet()
    if not set then return end
    SG:DeleteSet(set)
    setsUI.sel, setsUI.offset, setsUI.picking, setsUI.msg = math.max(1, setsUI.sel - 1), 0, false, nil
    refreshSets()
  end)

  -- the picker: Worn / Bags / Bank, bonus gear only
  local pick = CreateFrame("Frame", nil, d)
  pick:SetPoint("TOPLEFT", 0, -48)
  pick:SetPoint("BOTTOMRIGHT")
  pick:Hide()
  setsUI.pick = pick
  setsUI.tabs = S.Segmented(pick, { "Worn 00", "Bags 00", "Bank 00" }, function(i)
    setsUI.tab, setsUI.offset = PICK_TABS[i], 0
    refreshSets()
  end)
  setsUI.tabs:SetPoint("TOPLEFT", 0, 0)
  setsUI.hint = S.Text(pick, 13, C.dim)
  setsUI.hint:SetPoint("TOPLEFT", 0, -40)
  setsUI.picks = {}
  for i = 1, PICK_ROWS do
    local r = setRow(pick, PICK_ROW_H, 28)
    r:SetPoint("TOPLEFT", 0, -64 - (i - 1) * (PICK_ROW_H + LIST_GAP))
    r.box = CreateFrame("Frame", nil, r)
    r.box:SetSize(16, 16)
    r.box:SetPoint("LEFT", 8, 0)
    r.box.fill = S.Fill(r.box, C.bronze[1], C.bronze[2], C.bronze[3], 0.35)
    r.box.border = S.Border(r.box, 1, 1, 1, 0.22)
    r.box.tick = S.Glyph(r.box, 12, "OVERLAY")
    r.box.tick:SetPoint("CENTER")
    r.icon:SetPoint("LEFT", 32, 0)
    r.name:SetPoint("TOPLEFT", 72, -4); r.name:SetPoint("RIGHT", -12, 0)
    r.glyph:SetPoint("BOTTOMLEFT", 72, 6)
    r.bonus:SetPoint("RIGHT", -12, 0)
    r.inSet = S.Text(r, 13, C.dim)
    r.inSet:SetPoint("RIGHT", -12, 0)
    r:SetScript("OnClick", function(self)
      if not self.key then return end
      if self.have then   -- already in the set: untick to take it out
        setsUI.drop[self.id] = (not setsUI.drop[self.id]) or nil
      else
        setsUI.ticked[self.key] = (not setsUI.ticked[self.key]) and { id = self.id, link = self.link } or nil
      end
      refreshSets()
    end)
    setsUI.picks[i] = r
  end
  setsUI.pickEmpty = S.Text(pick, 13, C.dim)
  setsUI.pickEmpty:SetPoint("TOPLEFT", 8, -68)
  setsUI.pickEmpty:SetWidth(SET_DETAIL_W - 16)
  setsUI.pickEmpty:SetWordWrap(true)
  setsUI.add = S.Button(pick, "Add", 112)
  setsUI.add:SetPoint("BOTTOMRIGHT", 0, 0)
  setsUI.add:SetScript("OnClick", function()
    local set, list = currentSet(), {}
    if not set then return end
    for _, it in pairs(setsUI.ticked) do list[#list + 1] = it end
    for i = #(set.items or {}), 1, -1 do
      if setsUI.drop[set.items[i].id] then SG:RemoveFromSet(set, i) end
    end
    if #list > 0 then
      table.sort(list, function(a, b) return a.id < b.id end)
      SG:AddToSet(set, list)
    end
    setsUI.picking, setsUI.offset = false, 0
    wipe(setsUI.ticked); wipe(setsUI.drop)
    refreshSets()
  end)
  setsUI.cancel = S.Button(pick, "Cancel", 80)
  setsUI.cancel:SetPoint("RIGHT", setsUI.add, "LEFT", -8, 0)
  setsUI.cancel:SetScript("OnClick", function() setsUI.picking = false; wipe(setsUI.ticked); wipe(setsUI.drop); refreshSets() end)

  setsUI.intro = wrapText(page, "Make a set for whatever you're doing: name it and pick the bonus gear that goes in it. "
    .. "Equip set puts it on, and at the bank SG shows what each set has in there.", SET_DETAIL_W)
  setsUI.intro:SetPoint("TOPLEFT", x, 0)
end

local function tickedCount() local n = 0; for _ in pairs(setsUI.ticked) do n = n + 1 end return n end
local function dropCount() local n = 0; for _ in pairs(setsUI.drop) do n = n + 1 end return n end
local function items(n) return n .. " item" .. (n == 1 and "" or "s") end

refreshSets = function()
  if not setsUI.rows then return end
  local list = SG.Sets()
  setsUI.sel = math.max(1, math.min(setsUI.sel, #list))
  for i, b in ipairs(setsUI.rows) do
    local set = list[i]
    b.index = i
    if set then
      local on = i == setsUI.sel
      b.bg:SetVertexColor(1, 1, 1, on and 0.07 or 0.03)
      b.bar:SetShown(on)
      b.name:SetText(set.name ~= "" and set.name or "New set")
      b.what:SetText(setSummary(set))
      b:Show()
    else
      b:Hide()
    end
  end
  setsUI.new:ClearAllPoints()
  setsUI.new:SetPoint("TOPLEFT", 0, -#list * (SET_ROW_H + LIST_GAP))
  if #list >= SG.MAX_SETS then setsUI.new:Disable(); setsUI.new:SetAlpha(0.4) else setsUI.new:Enable(); setsUI.new:SetAlpha(1) end

  local set = list[setsUI.sel]
  setsUI.detail:SetShown(set ~= nil)
  setsUI.intro:SetShown(set == nil)
  if not set then return end
  if not setsUI.name:HasFocus() then setsUI.name:SetText(set.name or "") end
  setsUI.name.hint:SetShown((set.name or "") == "")
  setsUI.view:SetShown(not setsUI.picking)
  setsUI.pick:SetShown(setsUI.picking)

  if setsUI.picking then
    local gear = {}
    for i, tab in ipairs(PICK_TABS) do
      gear[tab] = SG:BonusGear(tab)
      setsUI.tabs[i].text:SetText((i == 1 and "Worn " or i == 2 and "Bags " or "Bank ") .. #gear[tab])
    end
    for i, tab in ipairs(PICK_TABS) do if tab == setsUI.tab then setsUI.tabs:Select(i) end end
    local rows = gear[setsUI.tab]
    local n, m = tickedCount(), dropCount()
    local changes = {}
    if n > 0 then changes[#changes + 1] = n .. " to add" end
    if m > 0 then changes[#changes + 1] = m .. " to remove" end
    setsUI.hint:SetText(#changes > 0 and table.concat(changes, "  ·  ")
      or (setsUI.tab == "bank" and "From your last bank visit" or "Gear with a bonus · untick to remove"))
    setsUI.offset = math.max(0, math.min(setsUI.offset, #rows - PICK_ROWS))
    for i, r in ipairs(setsUI.picks) do
      local it = rows[setsUI.offset + i]
      if it then
        paintRow(r, it.id, it.link, it.data, it.slot or (it.data and it.data.slot))
        r.key = setsUI.tab .. ":" .. it.id .. ":" .. tostring(it.where.equipped or it.where.bag) .. ":" .. tostring(it.where.slot or "")
        r.have = SG.SetHas(set, it.id)
        local dropping = r.have and setsUI.drop[it.id]
        r.inSet:SetText(dropping and "Removing" or (r.have and "In set" or ""))
        local ic = dropping and C.red or C.dim
        r.inSet:SetTextColor(ic[1], ic[2], ic[3])
        r.bonus:SetPoint("RIGHT", r.have and -88 or -12, 0)
        local on = (r.have and not dropping) or (not r.have and setsUI.ticked[r.key] ~= nil)
        r.box.fill:SetShown(on)
        if on then S.SetGlyph(r.box.tick, "CHECK", false, C.text) else r.box.tick:Hide() end
        r:SetAlpha(1)
        r:Show()
      else
        r.id, r.key = nil, nil
        r:Hide()
      end
    end
    local empty = { worn = "You're not wearing anything with a bonus.", bags = "Nothing with a bonus in your bags.",
      bank = SG.char.bank and "Nothing with a bonus in your bank." or "Open your bank once and SG remembers what's in it." }
    setsUI.pickEmpty:SetText(#rows == 0 and empty[setsUI.tab] or "")
    setsUI.add:SetLabel((n > 0 and m > 0) and "Save changes" or (m > 0 and ("Remove " .. items(m))) or (n > 0 and ("Add " .. items(n))) or "Add")
    setsUI.add:SetWidth(m > 0 and 136 or 112)
    if n + m > 0 then setsUI.add:Enable(); setsUI.add:SetAlpha(1) else setsUI.add:Disable(); setsUI.add:SetAlpha(0.4) end
    return
  end

  local items = set.items or {}
  local n = #items
  setsUI.count:SetText(n > 0 and string.format("%d item%s", n, n == 1 and "" or "s") or "")
  setsUI.addMore:SetShown(n > 0)
  setsUI.empty:SetShown(n == 0)
  setsUI.offset = math.max(0, math.min(setsUI.offset, n - SET_ITEM_ROWS))
  for i, r in ipairs(setsUI.items) do
    local idx = setsUI.offset + i
    local it = items[idx]
    r.index = it and idx or nil
    if it then
      local d = SG.ItemData(it.id)
      paintRow(r, it.id, it.link, d, nil)
      local where = SG:ItemLocation(it.id)
      local t = TAG[where]
      r.tag:SetText(t[1]); r.tag:SetTextColor(t[2][1], t[2][2], t[2][3])
      r.dot:SetVertexColor(t[2][1], t[2][2], t[2][3], 1)
      r.icon:SetDesaturated(where == "missing")
      r:Show()
    else
      r.id = nil
      r:Hide()
    end
  end
  local footer, canEquip = setFooter(set)
  setsUI.status:SetText(setsUI.msg or (n > 0 and footer or ""))
  setsUI.equip:SetShown(n > 0)
  if canEquip then setsUI.equip:Enable(); setsUI.equip:SetAlpha(1) else setsUI.equip:Disable(); setsUI.equip:SetAlpha(0.4) end
end
ui.refreshSets = function() refreshSets() end

------------------------------------------------------------------ page: Ignored items
local function buildIgnored(page)
  local y = pageTitle(page, "Ignored items")
  local d = wrapText(page, "SG never suggests these. Shift-click Equip on the alert to add one.", CONTENT_W)
  d:SetPoint("TOPLEFT", 0, y)
  y = y - 20 - 12
  ui.ign = {}
  for i = 1, MAX_IGNORED do
    local r = CreateFrame("Frame", nil, page)
    r:SetSize(CONTENT_W, 44)
    r:SetPoint("TOPLEFT", 0, y - (i - 1) * (44 + LIST_GAP))
    S.Fill(r, 1, 1, 1, 0.03, "BACKGROUND")
    r.text = S.Text(r, 14, C.text)
    r.text:SetPoint("LEFT", 12, 0)
    r.remove = S.Button(r, "Allow again", 112)
    r.remove:SetPoint("RIGHT", -8, 0)
    r.remove:SetScript("OnClick", function()
      if r.itemID and SG.char.ignore then SG.char.ignore[r.itemID] = nil end
      if SG.RefreshRecommendation then SG.RefreshRecommendation("unignore") end
      SG:RefreshOptions()
    end)
    r:Hide()
    ui.ign[i] = r
  end
  ui.ignNone = S.Text(page, 13, C.dim)
  ui.ignNone:SetPoint("TOPLEFT", 0, y - 4)
  ui.ignNone:SetText("Nothing ignored.")
end

------------------------------------------------------------------ the window
local PAGES = {
  { key = "now", label = "Right now", build = buildNow, refresh = refreshNow },
  { key = "alerts", label = "Alerts", build = buildAlerts },
  { key = "raids", label = "Raids", build = buildRaids },
  { key = "display", label = "Display", build = buildDisplay },
  { key = "sets", label = "Gear sets", build = buildSets },
  { key = "guide", label = "Gear guide", build = buildGuide },
  { key = "ignored", label = "Ignored items", build = buildIgnored },
}

local function selectPage(key)
  ui.page = key
  for _, p in ipairs(PAGES) do
    local on = p.key == key
    pages[p.key]:SetShown(on)
    local t = tabs[p.key]
    t.bg:SetShown(on); t.bar:SetShown(on)
    local c = on and C.beige or C.dim
    t.text:SetTextColor(c[1], c[2], c[3])
  end
  SG:RefreshOptions()
end
ui.select = selectPage

local function build()
  win = CreateFrame("Frame", "SituationalGearWindow", UIParent)
  win:SetSize(W, H)
  win:SetPoint("CENTER")
  S.Scaled(win, 0.75, 1.3)        -- Display > Size, but always readable and on screen
  win:SetFrameStrata("DIALOG")
  win:SetToplevel(true)
  win:EnableMouse(true)
  win:SetMovable(true)
  win:SetClampedToScreen(true)
  win:Hide()
  S.Fill(win, 18 / 255, 15 / 255, 12 / 255, 0.96)
  S.Border(win, 1, 1, 1, 0.05)
  if UISpecialFrames then table.insert(UISpecialFrames, "SituationalGearWindow") end   -- Esc closes it

  -- header: drag to move
  local head = CreateFrame("Frame", nil, win)
  head:SetPoint("TOPLEFT"); head:SetPoint("TOPRIGHT")
  head:SetHeight(HEADER)
  head:EnableMouse(true)
  head:RegisterForDrag("LeftButton")
  head:SetScript("OnDragStart", function() win:StartMoving() end)
  head:SetScript("OnDragStop", function() win:StopMovingOrSizing() end)
  local t = title(head, "Situational Gear", 16)
  t:SetPoint("LEFT", 24, 0)
  ui.version = S.Text(head, 13, C.dim)
  ui.version:SetPoint("LEFT", t, "RIGHT", 8, 0)
  ui.version:SetText((tostring(SG.version):gsub("%-.*$", "")))
  local close = CreateFrame("Button", nil, head)
  close:SetSize(32, 32)
  close:SetPoint("RIGHT", -8, 0)
  close.glyph = S.Glyph(close, 14)
  close.glyph:SetPoint("CENTER")
  S.SetGlyph(close.glyph, "CLOSE", false, C.sub)
  close:SetScript("OnEnter", function(self) S.SetGlyph(self.glyph, "CLOSE", false, C.text) end)
  close:SetScript("OnLeave", function(self) S.SetGlyph(self.glyph, "CLOSE", false, C.sub) end)
  close:SetScript("OnClick", function() win:Hide() end)
  ui.close = close
  local line = S.Hairline(win)
  line:SetPoint("TOPLEFT", 0, -HEADER); line:SetPoint("TOPRIGHT", 0, -HEADER)

  -- sidebar
  local side = CreateFrame("Frame", nil, win)
  side:SetPoint("TOPLEFT", 0, -HEADER - 1)
  side:SetPoint("BOTTOMLEFT")
  side:SetWidth(SIDEBAR)
  local vline = win:CreateTexture(nil, "ARTWORK")
  vline:SetTexture(S.WHITE); vline:SetVertexColor(1, 1, 1, 0.06); vline:SetWidth(1)
  vline:SetPoint("TOPLEFT", side, "TOPRIGHT"); vline:SetPoint("BOTTOMLEFT", side, "BOTTOMRIGHT")

  -- content area
  local main = CreateFrame("Frame", nil, win)
  main:SetPoint("TOPLEFT", SIDEBAR + PAD_X, -HEADER - 1 - PAD_Y)
  main:SetPoint("BOTTOMRIGHT", -PAD_X, PAD_Y)

  for i, p in ipairs(PAGES) do
    local b = CreateFrame("Button", nil, side)
    b:SetSize(SIDEBAR, 36)
    b:SetPoint("TOPLEFT", 0, -12 - (i - 1) * 40)
    b.bg = S.Fill(b, 1, 1, 1, 0.05)
    b.bar = b:CreateTexture(nil, "ARTWORK")
    b.bar:SetTexture(S.WHITE); b.bar:SetVertexColor(C.bronze[1], C.bronze[2], C.bronze[3], 1)
    b.bar:SetWidth(2); b.bar:SetPoint("TOPLEFT", 0, -8); b.bar:SetPoint("BOTTOMLEFT", 0, 8)
    b.text = S.Text(b, 14, C.dim)
    b.text:SetPoint("LEFT", 24, 0)
    b.text:SetText(p.label)
    b:SetScript("OnEnter", function(self) if ui.page ~= p.key then self.text:SetTextColor(C.text[1], C.text[2], C.text[3]) end end)
    b:SetScript("OnLeave", function(self) if ui.page ~= p.key then self.text:SetTextColor(C.dim[1], C.dim[2], C.dim[3]) end end)
    b:SetScript("OnClick", function() selectPage(p.key) end)
    tabs[p.key] = b

    local page = CreateFrame("Frame", nil, main)
    page:SetAllPoints()
    page:Hide()
    p.build(page)
    pages[p.key] = page
  end
  ui.tabs = tabs

  win:SetScript("OnShow", function() SG:RefreshOptions() end)
  selectPage("now")
end

------------------------------------------------------------------ keeping it current
function SG:OptionsStatus()
  local lines = { SG:DescribeContext(false) }
  local recs = SG.recs and SG.recs.list or {}
  if #recs == 0 then
    lines[#lines + 1] = "Active right now: nothing in your bags"
  else
    for _, r in ipairs(recs) do
      lines[#lines + 1] = string.format("Active right now: %s - %s", r.item.link or r.item.name or "?", table.concat(r.why or {}, ", "))
    end
  end
  return table.concat(lines, "\n")
end

function SG:RefreshOptions()
  if not win or not win:IsShown() then return end
  if ui.page == "now" then refreshNow()
  elseif ui.page == "alerts" then
    ui.when:Select(whenIndex())
    for _, seg in ipairs({ ui.trinket, ui.ring }) do
      local group = seg == ui.trinket and "TRINKET" or "FINGER"
      seg:Select((SG.char.replace and SG.char.replace[group] or 0) + 1)
      seg.desc:SetText(pairDesc(group))
    end
    ui.sound:SetChecked(SG.db.sound)
    ui.targetTypes:Select(SG.TargetTypesInWorld() and 2 or 1)
    ui.putBack:SetChecked(SG.db.putBack ~= false)
    local ni = 1
    for i, k in ipairs(NOTES) do if SG.db.notes == k then ni = i end end
    ui.notes:Select(ni)
  elseif ui.page == "raids" then
    ui.raid:Select(SG.db.raidBoss == "off" and 2 or 1)
    ui.pullPotions:SetChecked(SG.db.pullPotions ~= false)
  elseif ui.page == "display" then
    ui.label:SetChecked(SG.db.showLabel)
    ui.badges:SetChecked(SG.db.bagBadges)
    ui.tooltip:SetChecked(SG.db.tooltipLine)
    ui.bank:SetChecked(SG.db.bankPanel ~= false)
    ui.bagTab:SetChecked(SG.db.bagTab ~= false)
    ui.charTab:SetChecked(SG.db.charTab ~= false)
    ui.unlock:SetLabel(SG:Unlocked() and "Lock" or "Unlock")
    ui.size:SetValue(tonumber(SG.db.size) or 100)
    ui.moveDesc:SetText(SG.Mover.EUI() and "Opens EllesmereUI's Unlock Mode, under Situational Gear."
      or "Grid, snapping and coordinates. Esc or Done to finish.")
  elseif ui.page == "guide" then
    refreshGuide()
  elseif ui.page == "sets" then
    refreshSets()
  elseif ui.page == "ignored" then
    local list = {}
    for id, name in pairs(SG.char.ignore or {}) do list[#list + 1] = { id = id, name = type(name) == "string" and name or tostring(id) } end
    table.sort(list, function(a, b) return a.name < b.name end)
    for i, r in ipairs(ui.ign) do
      local e = list[i]
      r.itemID = e and e.id
      if e then r.text:SetText(e.name); r:Show() else r:Hide() end
    end
    ui.ignNone:SetShown(#list == 0)
  end
end

function SG:OpenOptions(page)
  if not win then build() end
  if SettingsPanel and SettingsPanel.IsShown and SettingsPanel:IsShown() and HideUIPanel then HideUIPanel(SettingsPanel) end
  win:Show()
  if page then selectPage(page) else SG:RefreshOptions() end
end

-- a new, empty set selected on the Gear sets page, its name box ready to type in
function SG:OptionsNewSet()
  if not SG:NewSet() then return false end
  setsUI.sel, setsUI.offset, setsUI.picking, setsUI.msg = #SG.Sets(), 0, false, nil
  refreshSets()
  if setsUI.name then setsUI.name:SetFocus() end
  return true
end

-- opens the settings window on Gear sets with a new set started (or just the page when you have the most sets)
function SG:OpenNewSet()
  SG:OpenOptions("sets")
  if #SG.Sets() < SG.MAX_SETS then SG:OptionsNewSet() end
end

function SG:ToggleOptions()
  if win and win:IsShown() then win:Hide() else SG:OpenOptions() end
end

SG:Listen("CONTEXT_CHANGED", function() SG:RefreshOptions() end)
SG:Listen("RECOMMENDATION_CHANGED", function() SG:RefreshOptions() end)
SG:Listen("INVENTORY_CHANGED", function() SG:RefreshOptions() end)   -- names in the trinket/ring descriptions
SG:Listen("UNLOCK_CHANGED", function() SG:RefreshOptions() end)
SG:Listen("SETS_CHANGED", function() SG:RefreshOptions() end)
SG:Listen("BANK_CHANGED", function() SG:RefreshOptions() end)

------------------------------------------------------------------ a small entry in Esc > Options > AddOns that opens the window
local stub = CreateFrame("Frame", "SituationalGearOptions")
stub.name = "Situational Gear"
local stubBuilt
stub:SetScript("OnShow", function(self)
  if stubBuilt then return end
  stubBuilt = true
  local t = S.Text(self, 16, C.text)
  t:SetPoint("TOPLEFT", 16, -16)
  t:SetText("Situational Gear")
  local d = S.Text(self, 13, C.sub)
  d:SetPoint("TOPLEFT", t, "BOTTOMLEFT", 0, -8)
  d:SetText("Settings live in their own window. Type /sg to open it any time.")
  local b = S.Button(self, "Open settings", 128)
  b:SetPoint("TOPLEFT", d, "BOTTOMLEFT", 0, -12)
  b:SetScript("OnClick", function() SG:OpenOptions() end)
  ui.stubOpen = b
end)
if Settings and Settings.RegisterCanvasLayoutCategory then
  local category = Settings.RegisterCanvasLayoutCategory(stub, stub.name)
  Settings.RegisterAddOnCategory(category)
elseif InterfaceOptions_AddCategory then
  InterfaceOptions_AddCategory(stub)
end
SG._optionsStub = stub
SG._optionsWindow = function() return win end
