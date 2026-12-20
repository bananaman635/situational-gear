-- CharPanel: a Gear sets tab on the character panel, after the game's own tabs (stats, equipment manager, titles).
-- Its page takes the place of the stats column while it's open:
--  * the list: each set with where its items are and an Equip button; hovering a set marks the slots it changes
--    on your character (bronze: from your bags, green: already worn, faint: still in the bank)
--  * New set: a name and the bonus gear you're wearing (ticked), carrying or keeping in the bank
--  * Edit sets: rename, remove items, add gear, delete a set
-- Clicking one of the game's tabs, or closing the panel, puts the game's page back. Turn it off under Display.
-- The tab and header use atrocityEssentials' own skin when it skins the panel, SG's look otherwise.
local _, SG = ...
local S = SG.Style
local C = S.C
local Safe = SG.Safe
local wipe = wipe or function(t) for k in pairs(t) do t[k] = nil end return t end

local state = { active = false, view = "list", open = nil, hover = nil, offset = 0, tick = {}, apSet = nil, apTab = "bags",
                apTick = {}, flash = nil, confirm = nil, msg = nil, msgSet = nil }
SG.charSets = state

local HEAD, FOOT, PAD, WHEEL = 28, 28, 4, 24
-- row heights for SG's type (nothing below 12)
local H = { set = 40, item = 24, note = 18, sec = 24, pick = 24, ehead = 32, eitem = 24, add = 24, segs = 24, padd = 28, empty = 52 }
local TAG = { worn = { "Worn", C.green }, bags = { "Bags", C.name }, bank = { "Bank", C.bronze }, missing = { "Missing", C.red } }
local SLOT_FRAME = { [1] = "CharacterHeadSlot", [2] = "CharacterNeckSlot", [3] = "CharacterShoulderSlot", [15] = "CharacterBackSlot",
  [5] = "CharacterChestSlot", [9] = "CharacterWristSlot", [10] = "CharacterHandsSlot", [6] = "CharacterWaistSlot",
  [7] = "CharacterLegsSlot", [8] = "CharacterFeetSlot", [11] = "CharacterFinger0Slot", [12] = "CharacterFinger1Slot",
  [13] = "CharacterTrinket0Slot", [14] = "CharacterTrinket1Slot", [16] = "CharacterMainHandSlot",
  [17] = "CharacterSecondaryHandSlot", [18] = "CharacterRangedSlot" }

local pane, tab
local pools = {}
SG._charPools = pools

------------------------------------------------------------------ atrocityEssentials' skin, when it's there
local function AES()
  local ae = rawget(_G, "atrocityEssentials")
  local ns = type(ae) == "table" and rawget(ae, "NS")
  local sk = type(ns) == "table" and rawget(ns, "Skins")
  return type(sk) == "table" and sk or nil
end

local function setFont(fs, size)
  local A = AES()
  if A and A.SetFont then pcall(A.SetFont, fs, size, "OUTLINE") end
  if not (fs.GetFont and fs:GetFont()) then fs:SetFont(S.FontPath(), size, "OUTLINE") end
end

local function text(parent, size, color, layer)
  local fs = parent:CreateFontString(nil, layer or "OVERLAY")
  setFont(fs, math.max(size, S.MIN_TEXT or 12))
  fs:SetTextColor(color[1], color[2], color[3], 1)
  fs:SetJustifyH("LEFT")
  fs:SetWordWrap(false)
  return fs
end

local function color(fs, c, a) fs:SetTextColor(c[1], c[2], c[3], a or 1) end

-- a small button: plain, or primary (bronze), 24 tall
local function button(parent, label, primary)
  local b = CreateFrame("Button", nil, parent)
  b:SetHeight(24)
  b.bg = S.Fill(b, 1, 1, 1, 0, "BACKGROUND")
  b.border = S.Border(b, 1, 1, 1, 0.14)
  b.text = text(b, 11, C.text)
  b.text:SetPoint("CENTER")
  b.text:SetJustifyH("CENTER")
  b.text:SetText(label)
  function b:SetPrimary(on)
    self.primary = on
    if on then
      self.bg:SetVertexColor(C.bronze[1], C.bronze[2], C.bronze[3], 0.26)
      self.border:SetColor(C.bronze[1], C.bronze[2], C.bronze[3], 0.6)
    else
      self.bg:SetVertexColor(0.06, 0.055, 0.05, 1)
      self.border:SetColor(1, 1, 1, 0.14)
    end
  end
  function b:SetLabel(t) self.text:SetText(t) end
  function b:SetUsable(on)
    self.usable = on and true or false
    self:SetAlpha(on and 1 or 0.4)
  end
  b:SetScript("OnEnter", function(self)
    if self.usable == false then return end
    if self.primary then self.bg:SetVertexColor(C.bronze[1], C.bronze[2], C.bronze[3], 0.42)
    else self.bg:SetVertexColor(0.1, 0.095, 0.09, 1) end
  end)
  b:SetScript("OnLeave", function(self) self:SetPrimary(self.primary); if self.after then self.after(self) end end)
  b:SetPrimary(primary)
  b.usable = true
  return b
end

local function itemName(it, d) return (it.link and it.link:match("%[(.-)%]")) or it.name or (d and d.n) or ("item " .. it.id) end
local function itemQuality(id, d) return (C_Item.GetItemQualityByID and Safe(C_Item.GetItemQualityByID(id))) or (d and d.q) end
local function itemIcon(it) return it.icon or (C_Item.GetItemIconByID and Safe(C_Item.GetItemIconByID(it.id))) or 134400 end
local function shortBonus(d)
  local _, _, t = SG.BonusLabel(d)
  return (t or ""):match("^(.-) · ") or (t or ""):match("^(.-) [%+%-]%d") or t or ""
end
local function plural(n, word) return n .. " " .. word .. (n == 1 and "" or "s") end

local function itemTip(owner, id, link)
  if not GameTooltip then return end
  GameTooltip:SetOwner(owner, "ANCHOR_RIGHT", 4, 0)
  if link and link:find("|H") then GameTooltip:SetHyperlink(link) else GameTooltip:SetItemByID(id) end
  GameTooltip:Show()
end
local function hideTip() if GameTooltip then GameTooltip:Hide() end end

------------------------------------------------------------------ marks on the character's slots
local marks = {}
local function clearMarks() for _, m in pairs(marks) do m:Hide() end end

local function showMarks(set, done)
  clearMarks()
  if not set then return end
  for _, s in ipairs(SG:SetSlots(set)) do
    local btn = SLOT_FRAME[s.slot] and rawget(_G, SLOT_FRAME[s.slot])
    if btn and s.where ~= "missing" then
      local m = marks[s.slot]
      if not m then
        m = CreateFrame("Frame", nil, btn)
        m:SetFrameLevel(((btn.GetFrameLevel and btn:GetFrameLevel()) or 1) + 6)
        m.edge = S.Border(m, 1, 1, 1, 1, "OVERLAY")
        m.edge2 = S.Border(m, 1, 1, 1, 1, "OVERLAY")   -- 2px: an outer and an inner line
        marks[s.slot] = m
      end
      m:ClearAllPoints()
      m:SetPoint("TOPLEFT", btn, "TOPLEFT", -2, 2)
      m:SetPoint("BOTTOMRIGHT", btn, "BOTTOMRIGHT", 2, -2)
      local c, a = C.bronze, 1
      if done or s.where == "worn" then c = C.green elseif s.where == "bank" then a = 0.4 end
      m.edge:SetColor(c[1], c[2], c[3], a)
      m.edge2:SetColor(c[1], c[2], c[3], a * 0.7)
      m:Show()
    end
  end
end
SG._charMarks = marks

local function markFor()
  if state.view == "list" then showMarks(state.hover or state.open) else clearMarks() end
end

------------------------------------------------------------------ what each page lists
local function status(set)
  local n = #(set.items or {})
  if n == 0 then return "No items yet", C.dim end
  local c = SG:SetStatus(set)
  if c.bags > 0 then return c.bags .. " to put on", C.sub end
  if c.bank > 0 then return c.bank .. " in your bank", C.bronze end
  if c.missing > 0 then return c.missing .. " missing", C.red end
  return "Wearing all " .. n, C.green
end

local function pickGroups(exclude)
  local groups = {}
  for _, g in ipairs({ { "worn", "Wearing", "" }, { "bags", "In your bags", "" }, { "bank", "In your bank", "· last visit" } }) do
    local items = {}
    for _, it in ipairs(SG:BonusGear(g[1])) do
      if not (exclude and SG.SetHas(exclude, it.id)) then items[#items + 1] = it end
    end
    if #items > 0 then groups[#groups + 1] = { where = g[1], label = g[2], sub = g[3], items = items } end
  end
  return groups
end

-- the lines of the current page, top to bottom: { kind, h, gap (space after), ... }
local function lines()
  local out = {}
  local function add(l) out[#out + 1] = l; return l end
  local sets = SG.Sets()
  if state.view == "list" then
    if #sets == 0 then
      add({ kind = "empty", h = H.empty, text = "No sets yet. New set starts from the bonus gear you're wearing." })
    end
    for _, set in ipairs(sets) do
      local open = state.open == set
      add({ kind = "set", h = H.set, set = set, gap = open and 0 or 2 })
      if open then
        local bank
        for _, it in ipairs(set.items or {}) do
          local where = SG:ItemLocation(it.id)
          if where == "bank" then bank = true end
          add({ kind = "item", h = H.item, set = set, item = it, where = where })
        end
        if bank then add({ kind = "note", h = H.note, set = set, text = "Bank items stay put until you take them out" }) end
        out[#out].gap = 2
        out[#out].last = true
      end
    end
  elseif state.view == "new" then
    local groups = pickGroups()
    if #groups == 0 then
      add({ kind = "empty", h = H.empty, text = "No bonus gear found. Gear with a biome, creature type or time of day bonus shows up here." })
    end
    for _, g in ipairs(groups) do
      add({ kind = "sec", h = H.sec, text = g.label, sub = g.sub })
      for _, it in ipairs(g.items) do add({ kind = "pick", h = H.pick, item = it, ticks = state.tick }) end
      out[#out].gap = 4
    end
  else -- edit
    for _, set in ipairs(sets) do
      local folded = state.apSet and state.apSet ~= set
      add({ kind = "ehead", h = H.ehead, set = set, folded = folded })
      if not folded then
        for i, it in ipairs(set.items or {}) do
          add({ kind = "eitem", h = H.eitem, set = set, item = it, index = i, where = (SG:ItemLocation(it.id)) })
        end
        add({ kind = "add", h = H.add, set = set })
        if state.apSet == set then
          add({ kind = "segs", h = H.segs, set = set })
          local list = {}
          for _, it in ipairs(SG:BonusGear(state.apTab)) do if not SG.SetHas(set, it.id) then list[#list + 1] = it end end
          if #list == 0 then add({ kind = "note", h = H.note, text = "Nothing here that isn't in the set" }) end
          for _, it in ipairs(list) do add({ kind = "pick", h = H.pick, item = it, ticks = state.apTick, inset = true }) end
          add({ kind = "padd", h = H.padd, set = set })
        end
      end
      out[#out].gap = 6
    end
  end
  return out
end
SG._charLines = lines

------------------------------------------------------------------ the rows
local refresh

local function rowBase(kind)
  local r = CreateFrame("Button", nil, pane.list)
  r.kind = kind
  r.bg = S.Fill(r, 1, 1, 1, 0.035, "BACKGROUND")
  r:EnableMouseWheel(true)
  r:SetScript("OnMouseWheel", function(_, d) pane.scroll(d) end)
  return r
end

local function iconAndName(r, x)
  r.icon = r:CreateTexture(nil, "ARTWORK")
  r.icon:SetSize(18, 18)
  r.icon:SetPoint("LEFT", x, 0)
  r.icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
  r.name = text(r, 11, C.text)
  r.name:SetPoint("LEFT", r.icon, "RIGHT", 6, 0)
end

local function tagWidgets(r, rightX)
  r.tag = text(r, 10, C.text)
  r.tag:SetPoint("RIGHT", rightX, 0)
  r.dot = r:CreateTexture(nil, "ARTWORK")
  r.dot:SetTexture(S.WHITE); r.dot:SetSize(5, 5)
  r.dot:SetPoint("RIGHT", r.tag, "LEFT", -4, 0)
  r.name:SetPoint("RIGHT", r.dot, "LEFT", -6, 0)
end

local function setTag(r, where)
  local t = TAG[where] or TAG.missing
  r.tag:SetText(t[1]); color(r.tag, t[2])
  r.dot:SetVertexColor(t[2][1], t[2][2], t[2][3], 1)
end

local function cardBg(r, set)
  local on = state.open == set or state.hover == set
  r.bg:SetVertexColor(1, 1, 1, on and 0.07 or 0.035)
  if state.flash == set then r.bg:SetVertexColor(C.bronze[1], C.bronze[2], C.bronze[3], 0.22) end
end

local function equip(set)
  if InCombatLockdown() then state.msg, state.msgSet = "Can't change gear in combat", set; refresh(); return end
  SG:EquipSet(set, function(ok, tried)
    if tried > 0 and ok < tried then state.msg, state.msgSet = string.format("Put on %d of %d", ok, tried), set
    else state.msg, state.msgSet = nil, nil end
    if state.view == "list" and (state.open == set or state.hover == set) then showMarks(set, true) end
    C_Timer.After(1, function() if pane and pane:IsShown() then markFor() end end)
    refresh()
  end)
end

local BUILD = {}
local PAINT = {}

BUILD.set = function()
  local r = rowBase("set")
  r.accent = r:CreateTexture(nil, "ARTWORK")
  r.accent:SetTexture(S.WHITE); r.accent:SetWidth(2)
  r.accent:SetPoint("TOPLEFT", 0, -6); r.accent:SetPoint("BOTTOMLEFT", 0, 6)
  r.accent:SetVertexColor(C.bronze[1], C.bronze[2], C.bronze[3], 1)
  r.title = text(r, 13, C.text)
  r.title:SetPoint("TOPLEFT", 9, -6)
  r.status = text(r, 12, C.sub)
  r.status:SetPoint("TOPLEFT", 9, -23)
  r.equip = button(r, "Equip", true)
  r.equip:SetWidth(60); r.equip:SetHeight(20)
  r.equip:SetPoint("RIGHT", -6, 0)
  r.equip.row = r
  r.title:SetPoint("RIGHT", r.equip, "LEFT", -6, 0)
  r.status:SetPoint("RIGHT", r.equip, "LEFT", -6, 0)
  r.equip:SetScript("OnClick", function(self)
    local set = self.row.set
    if set and self.usable ~= false then equip(set) end
  end)
  r:SetScript("OnClick", function(self)
    state.open = (state.open ~= self.set) and self.set or nil
    refresh()
  end)
  r:SetScript("OnEnter", function(self) state.hover = self.set; cardBg(self, self.set); PAINT.set(self, self.line); markFor() end)
  r:SetScript("OnLeave", function(self)
    if self:IsMouseOver() then return end
    if state.hover == self.set then state.hover = nil end
    cardBg(self, self.set); PAINT.set(self, self.line); markFor()
  end)
  r.equip:HookScript("OnEnter", function() local p = r; state.hover = p.set; cardBg(p, p.set); p.equip:Show(); markFor() end)
  r.equip:HookScript("OnLeave", function() if not r:IsMouseOver() then state.hover = nil; PAINT.set(r, r.line); markFor() end end)
  return r
end
PAINT.set = function(r, l)
  local set = l.set
  r.title:SetText(set.name ~= "" and set.name or "New set")
  local msg = state.msgSet == set and state.msg
  local st, c = status(set)
  r.status:SetText(msg or st); color(r.status, msg and C.red or c)
  r.accent:SetShown(state.open == set)
  cardBg(r, set)
  local counts = SG:SetStatus(set)
  local wearing = #(set.items or {}) > 0 and counts.bags == 0 and counts.bank == 0 and counts.missing == 0
  r.equip:SetLabel(wearing and "Equipped" or "Equip")
  r.equip:SetWidth(wearing and 72 or 60)
  r.equip:SetPrimary(not wearing)
  r.equip.after = wearing and function(b)
    b.text:SetTextColor(C.green[1], C.green[2], C.green[3]); b.border:SetColor(C.green[1], C.green[2], C.green[3], 0.35); b.bg:SetVertexColor(0, 0, 0, 0)
  end or function(b) b.text:SetTextColor(C.text[1], C.text[2], C.text[3]) end
  r.equip.after(r.equip)
  if wearing then r.equip.usable = false; r.equip:SetAlpha(1) else r.equip:SetUsable(counts.bags > 0) end
  r.equip:SetShown(state.open == set or state.hover == set)
end

BUILD.item = function()
  local r = rowBase("item")
  iconAndName(r, 9)
  tagWidgets(r, -8)
  r:SetScript("OnEnter", function(self) itemTip(self, self.line.item.id, self.line.item.link) end)
  r:SetScript("OnLeave", hideTip)
  return r
end
PAINT.item = function(r, l)
  local d = SG.ItemData(l.item.id)
  r.icon:SetTexture(itemIcon(l.item)); r.icon:SetDesaturated(l.where == "missing")
  r.name:SetText(itemName(l.item, d)); r.name:SetTextColor(S.QualityColor(itemQuality(l.item.id, d)))
  setTag(r, l.where)
  cardBg(r, l.set)
end

BUILD.note = function()
  local r = rowBase("note")
  r.text = text(r, 10, C.dim)
  r.text:SetPoint("LEFT", 31, 0); r.text:SetPoint("RIGHT", -6, 0)
  return r
end
PAINT.note = function(r, l)
  r.text:SetText(l.text)
  if l.set then cardBg(r, l.set) else r.bg:SetVertexColor(0, 0, 0, 0) end
  r.text:ClearAllPoints(); r.text:SetPoint("LEFT", l.set and 31 or 9, 0); r.text:SetPoint("RIGHT", -6, 0)
end

BUILD.empty = function()
  local r = rowBase("empty")
  r.text = text(r, 11, C.sub)
  r.text:SetPoint("TOPLEFT", 6, -6); r.text:SetPoint("RIGHT", -6, 0)
  r.text:SetWordWrap(true)
  r.bg:SetVertexColor(0, 0, 0, 0)
  return r
end
PAINT.empty = function(r, l) r.text:SetText(l.text) end

BUILD.sec = function()
  local r = rowBase("sec")
  r.bg:SetVertexColor(0, 0, 0, 0)
  r.text = text(r, 10, C.sub)
  r.text:SetPoint("BOTTOMLEFT", 2, 4)
  r.sub = text(r, 10, C.dim)
  r.sub:SetPoint("LEFT", r.text, "RIGHT", 4, 0)
  return r
end
PAINT.sec = function(r, l) r.text:SetText(l.text); r.sub:SetText(l.sub or "") end

BUILD.pick = function()
  local r = rowBase("pick")
  r.box = CreateFrame("Frame", nil, r)
  r.box:SetSize(12, 12)
  r.box:SetPoint("LEFT", 4, 0)
  r.box.fill = S.Fill(r.box, C.bronze[1], C.bronze[2], C.bronze[3], 1)
  r.box.border = S.Border(r.box, 1, 1, 1, 0.3)
  r.box.tick = S.Glyph(r.box, 9, "OVERLAY")
  r.box.tick:SetPoint("CENTER")
  iconAndName(r, 21)
  r.bonus = text(r, 10, C.sub)
  r.bonus:SetPoint("RIGHT", -6, 0)
  r.name:SetPoint("RIGHT", r.bonus, "LEFT", -6, 0)
  r:SetScript("OnClick", function(self)
    local t, id = self.line.ticks, self.line.item.id
    t[id] = (not t[id]) or nil
    refresh()
  end)
  r:SetScript("OnEnter", function(self) self.bg:SetVertexColor(1, 1, 1, 0.05); itemTip(self, self.line.item.id, self.line.item.link) end)
  r:SetScript("OnLeave", function(self) self.bg:SetVertexColor(1, 1, 1, 0); hideTip() end)
  return r
end
PAINT.pick = function(r, l)
  local it, d = l.item, l.item.data
  local on = l.ticks[it.id] and true or false
  r.bg:SetVertexColor(1, 1, 1, 0)
  r.box.fill:SetShown(on)
  r.box.border:SetColor(1, 1, 1, on and 0 or 0.3)
  if on then S.SetGlyph(r.box.tick, "CHECK", false, { 0.1, 0.07, 0.05 }) else r.box.tick:Hide() end
  r.icon:SetTexture(itemIcon(it)); r.icon:SetAlpha(on and 1 or 0.5)
  r.name:SetText(itemName(it, d)); r.name:SetTextColor(S.QualityColor(itemQuality(it.id, d))); r.name:SetAlpha(on and 1 or 0.55)
  r.bonus:SetText(shortBonus(d))
end

-- Edit sets: the set's name to rename, and Delete (asks once more)
BUILD.ehead = function()
  local r = rowBase("ehead")
  r.box = CreateFrame("EditBox", nil, r)
  r.box:SetHeight(20)
  r.box:SetPoint("LEFT", 6, 0)
  r.box:SetAutoFocus(false)
  r.box:SetMaxLetters(32)
  r.box:SetTextInsets(6, 6, 0, 0)
  setFont(r.box, 11)
  r.box:SetTextColor(1, 1, 1)
  r.box.bg = S.Fill(r.box, 0.03, 0.025, 0.02, 1, "BACKGROUND")
  r.box.border = S.Border(r.box, 1, 1, 1, 0.12)
  r.box:SetScript("OnEditFocusGained", function(self) self.border:SetColor(C.bronze[1], C.bronze[2], C.bronze[3], 1) end)
  r.box:SetScript("OnEditFocusLost", function(self)
    self.border:SetColor(1, 1, 1, 0.12)
    local set, t = self.set, (self:GetText() or ""):gsub("^%s+", ""):gsub("%s+$", "")
    if set and t ~= "" and t ~= set.name then set.name = t; SG:Fire("SETS_CHANGED")
    elseif set then self:SetText(set.name) end
  end)
  r.box:SetScript("OnEscapePressed", function(self) self:ClearFocus() end)
  r.box:SetScript("OnEnterPressed", function(self) self:ClearFocus() end)
  r.del = CreateFrame("Button", nil, r)
  r.del:SetSize(56, 22)
  r.del:SetPoint("RIGHT", -4, 0)
  r.del.text = text(r.del, 10, C.red)
  r.del.text:SetPoint("RIGHT")
  r.del.text:SetJustifyH("RIGHT")
  r.del:SetScript("OnEnter", function(self) color(self.text, { 1, 0.6, 0.55 }) end)
  r.del:SetScript("OnLeave", function(self) color(self.text, C.red, state.confirm == self.set and 1 or 0.8) end)
  r.del:SetScript("OnClick", function(self)
    local set = self.set
    if state.confirm == set then
      state.confirm = nil
      if state.apSet == set then state.apSet = nil end
      if state.open == set then state.open = nil end
      SG:DeleteSet(set)
      SG:Fire("SETS_CHANGED")
    else
      state.confirm = set
      C_Timer.After(3, function() if state.confirm == set then state.confirm = nil; refresh() end end)
      refresh()
    end
  end)
  r.count = text(r, 10, C.dim)
  r.count:SetPoint("RIGHT", -6, 0)
  r.box:SetPoint("RIGHT", r.del, "LEFT", -6, 0)
  return r
end
PAINT.ehead = function(r, l)
  local set = l.set
  r.box.set, r.del.set = set, set
  if not (r.box.HasFocus and r.box:HasFocus()) then r.box:SetText(set.name or "") end
  r.del:SetShown(not l.folded)
  r.count:SetShown(l.folded and true or false)
  r.count:SetText(plural(#(set.items or {}), "item"))
  r.del.text:SetText(state.confirm == set and "Delete?" or "Delete")
  color(r.del.text, C.red, state.confirm == set and 1 or 0.8)
  r.del:SetWidth(state.confirm == set and 60 or 52)
  r.box:SetPoint("RIGHT", l.folded and r.count or r.del, "LEFT", -6, 0)
  r.bg:SetVertexColor(1, 1, 1, 0.035)
end

BUILD.eitem = function()
  local r = rowBase("eitem")
  iconAndName(r, 9)
  r.x = CreateFrame("Button", nil, r)
  r.x:SetSize(16, 16)
  r.x:SetPoint("RIGHT", -6, 0)
  r.x.row = r
  r.x.hl = S.Fill(r.x, C.red[1], C.red[2], C.red[3], 0.16); r.x.hl:Hide()
  r.x.glyph = S.Glyph(r.x, 8)
  r.x.glyph:SetPoint("CENTER")
  S.SetGlyph(r.x.glyph, "CLOSE", false, C.dim)
  r.x:SetScript("OnEnter", function(self) self.hl:Show(); S.SetGlyph(self.glyph, "CLOSE", false, C.red) end)
  r.x:SetScript("OnLeave", function(self) self.hl:Hide(); S.SetGlyph(self.glyph, "CLOSE", false, C.dim) end)
  r.x:SetScript("OnClick", function(self)
    local l = self.row.line
    if l then SG:RemoveFromSet(l.set, l.index) end
  end)
  tagWidgets(r, -28)
  r:SetScript("OnEnter", function(self) itemTip(self, self.line.item.id, self.line.item.link) end)
  r:SetScript("OnLeave", hideTip)
  return r
end
PAINT.eitem = function(r, l)
  PAINT.item(r, l)
  r.bg:SetVertexColor(1, 1, 1, 0.035)
end

BUILD.add = function()
  local r = rowBase("add")
  r.plus = text(r, 12, C.sub)
  r.plus:SetPoint("LEFT", 12, 0)
  r.text = text(r, 11, C.sub)
  r.text:SetPoint("LEFT", 31, 0)
  r.text:SetText("Add gear")
  r:SetScript("OnClick", function(self)
    local set = self.line.set
    if state.apSet == set then state.apSet = nil else state.apSet, state.apTab = set, "bags"; wipe(state.apTick) end
    refresh()
  end)
  r:SetScript("OnEnter", function(self) color(self.text, C.text); color(self.plus, C.text) end)
  r:SetScript("OnLeave", function(self) PAINT.add(self, self.line) end)
  return r
end
PAINT.add = function(r, l)
  local on = state.apSet == l.set
  r.plus:SetText(on and "-" or "+")
  color(r.text, on and C.bronze or C.sub); color(r.plus, on and C.bronze or C.sub)
  r.bg:SetVertexColor(1, 1, 1, 0.035)
end

BUILD.segs = function()
  local r = rowBase("segs")
  r.bg:SetVertexColor(0, 0, 0, 0.35)
  r.b = {}
  local x = 8
  for i, w in ipairs({ "worn", "bags", "bank" }) do
    local b = CreateFrame("Button", nil, r)
    b.where = w
    b.text = text(b, 10, C.dim)
    b.text:SetPoint("LEFT")
    b.text:SetText(TAG[w][1])
    b.line = b:CreateTexture(nil, "ARTWORK")
    b.line:SetTexture(S.WHITE); b.line:SetHeight(1)
    b.line:SetPoint("BOTTOMLEFT", b.text, "BOTTOMLEFT", 0, -2); b.line:SetPoint("BOTTOMRIGHT", b.text, "BOTTOMRIGHT", 0, -2)
    b.line:SetVertexColor(C.bronze[1], C.bronze[2], C.bronze[3], 1)
    b:SetSize(44, 20)
    b:SetPoint("LEFT", x, 0)
    x = x + 48
    b:SetScript("OnClick", function(self) state.apTab = self.where; wipe(state.apTick); refresh() end)
    r.b[i] = b
  end
  return r
end
PAINT.segs = function(r)
  for _, b in ipairs(r.b) do
    local on = b.where == state.apTab
    color(b.text, on and C.text or C.dim)
    b.line:SetShown(on)
  end
end

BUILD.padd = function()
  local r = rowBase("padd")
  r.bg:SetVertexColor(0, 0, 0, 0.35)
  r.go = button(r, "Add", true)
  r.go:SetHeight(20)
  r.go:SetPoint("RIGHT", -6, 0)
  r.go:SetScript("OnClick", function(self)
    if self.usable == false then return end
    local set, list = state.apSet, {}
    if not set then return end
    for _, it in ipairs(SG:BonusGear(state.apTab)) do if state.apTick[it.id] then list[#list + 1] = it end end
    state.apSet = nil
    wipe(state.apTick)
    SG:AddToSet(set, list)
  end)
  return r
end
PAINT.padd = function(r)
  local n = 0
  for _ in pairs(state.apTick) do n = n + 1 end
  r.go:SetLabel(n > 0 and ("Add " .. n) or "Add")
  r.go:SetWidth(n > 0 and 60 or 52)
  r.go:SetUsable(n > 0)
end

local function acquire(kind)
  local p = pools[kind]
  if not p then p = { n = 0 }; pools[kind] = p end
  p.n = p.n + 1
  local r = p[p.n]
  if not r then r = BUILD[kind](); p[p.n] = r end
  return r
end

------------------------------------------------------------------ the page
local function newCount()
  local n = 0
  for _ in pairs(state.tick) do n = n + 1 end
  return n
end

local function trimmed(s) return ((s or ""):gsub("^%s+", ""):gsub("%s+$", "")) end

local function paintFooter()
  local v = state.view
  pane.head.text:SetText(v == "new" and "New set" or v == "edit" and "Edit sets" or "Gear sets")
  pane.name:SetShown(v == "new")
  pane.list:ClearAllPoints()
  pane.list:SetPoint("TOPLEFT", v == "new" and pane.name or pane.head, "BOTTOMLEFT", 0, -6)
  pane.list:SetPoint("BOTTOMRIGHT", pane, "BOTTOMRIGHT", -PAD, PAD + FOOT + 6)
  pane.left:SetShown(v ~= "edit"); pane.right:SetShown(v ~= "edit"); pane.done:SetShown(v == "edit")
  if v == "list" then
    pane.left:SetLabel("New set"); pane.left:SetPrimary(false); pane.left:SetUsable(#SG.Sets() < SG.MAX_SETS)
    pane.right:SetLabel("Edit sets"); pane.right:SetPrimary(false); pane.right:SetUsable(#SG.Sets() > 0)
  elseif v == "new" then
    local n = newCount()
    pane.left:SetLabel("Cancel"); pane.left:SetPrimary(false); pane.left:SetUsable(true)
    pane.right:SetLabel(n > 0 and ("Save set · " .. plural(n, "item")) or "Save set"); pane.right:SetPrimary(true)
    pane.right:SetUsable(n > 0 and trimmed(pane.name:GetText()) ~= "")
  end
end

refresh = function()
  if not (pane and pane:IsShown()) then return end
  for _, p in pairs(pools) do for i = 1, #p do p[i]:Hide(); p[i].line = nil end; p.n = 0 end
  paintFooter()
  local all = lines()
  local listH = (pane.list.GetHeight and pane.list:GetHeight()) or 0
  if listH <= 0 then listH = 300 end
  local total = 0
  for _, l in ipairs(all) do total = total + l.h + (l.gap or 0) end
  state.offset = math.max(0, math.min(state.offset, total - listH))
  local y = -state.offset
  for _, l in ipairs(all) do
    if y >= 0 and y + l.h <= listH + 0.5 then
      local r = acquire(l.kind)
      r.line, r.set = l, l.set
      r:ClearAllPoints()
      r:SetPoint("TOPLEFT", pane.list, "TOPLEFT", l.inset and 4 or 0, -y)
      r:SetPoint("RIGHT", pane.list, "RIGHT", l.inset and -4 or 0, 0)
      r:SetHeight(l.h)
      PAINT[l.kind](r, l)
      r:Show()
    end
    y = y + l.h + (l.gap or 0)
  end
  pane.more:SetShown(total - state.offset > listH + 0.5)
  markFor()
end
SG.RefreshCharSets = function() refresh() end

local function setView(v)
  state.view, state.offset, state.apSet, state.confirm = v, 0, nil, nil
  wipe(state.apTick)
  if pane.name.ClearFocus then pane.name:ClearFocus() end
  if v == "new" then
    wipe(state.tick)
    for _, it in ipairs(SG:BonusGear("worn")) do state.tick[it.id] = true end
    pane.name:SetText("")
    pane.name:SetFocus()
  end
  if v ~= "list" then state.hover = nil end
  refresh()
end
SG.CharSetsView = setView

local function saveNew()
  local name = trimmed(pane.name:GetText())
  if name == "" or newCount() == 0 then return end
  local set = SG:NewSet()
  if not set then return end
  set.name = name
  local list, seen = {}, {}
  for _, g in ipairs(pickGroups()) do
    for _, it in ipairs(g.items) do
      if state.tick[it.id] and not seen[it.id] then seen[it.id] = true; list[#list + 1] = it end
    end
  end
  state.flash = set
  setView("list")
  SG:AddToSet(set, list)
  C_Timer.After(1.2, function() if state.flash == set then state.flash = nil; refresh() end end)
end

local function build()
  local stats = rawget(_G, "CharacterStatsPane")
  local cf = rawget(_G, "CharacterFrame")
  local host = (cf and rawget(cf, "RightPaneHost")) or (stats and stats.GetParent and stats:GetParent()) or cf
  pane = CreateFrame("Frame", "SituationalGearCharSets", host)
  if stats then pane:SetAllPoints(stats) end
  pane:SetFrameLevel(((stats and stats.GetFrameLevel and stats:GetFrameLevel()) or 1) + 2)
  pane:EnableMouse(true)
  pane:EnableMouseWheel(true)
  pane:Hide()
  -- solid, in the panel's own colour: whatever the stats column draws (some skins move its list out of the
  -- stats pane) stays hidden underneath
  do
    local A0 = AES()
    local w = A0 and A0.palette and A0.palette.window
    local r, g, b = 0.05, 0.045, 0.04
    if type(w) == "table" and type(w[1]) == "number" then r, g, b = w[1], w[2], w[3] end
    pane.bg = S.Fill(pane, r, g, b, 1, "BACKGROUND")
  end

  local head = CreateFrame("Frame", nil, pane)
  head:SetHeight(HEAD)
  head:SetPoint("TOPLEFT", PAD, -PAD); head:SetPoint("TOPRIGHT", -PAD, -PAD)
  local A = AES()
  if not (A and A.HeaderPlate and pcall(A.HeaderPlate, head, 0, 0)) then
    S.Fill(head, 12 / 255, 12 / 255, 14 / 255, 1)
    S.Border(head, 1, 1, 1, 0.1)
  end
  head.text = text(head, 14, C.text)
  head.text:SetPoint("CENTER")
  head.text:SetJustifyH("CENTER")
  pane.head = head

  -- New set's name
  local name = CreateFrame("EditBox", nil, pane)
  name:SetHeight(22)
  name:SetPoint("TOPLEFT", head, "BOTTOMLEFT", 0, -6); name:SetPoint("TOPRIGHT", head, "BOTTOMRIGHT", 0, -6)
  name:SetAutoFocus(false)
  name:SetMaxLetters(32)
  name:SetTextInsets(7, 7, 0, 0)
  setFont(name, 11)
  name:SetTextColor(1, 1, 1)
  S.Fill(name, 0.03, 0.025, 0.02, 1, "BACKGROUND")
  name.border = S.Border(name, 1, 1, 1, 0.14)
  name.hint = text(name, 11, C.dim)
  name.hint:SetPoint("LEFT", 7, 0)
  name.hint:SetText("Set name")
  name:SetScript("OnEditFocusGained", function(self) self.border:SetColor(C.bronze[1], C.bronze[2], C.bronze[3], 1) end)
  name:SetScript("OnEditFocusLost", function(self) self.border:SetColor(1, 1, 1, 0.14) end)
  name:SetScript("OnTextChanged", function(self) self.hint:SetShown((self:GetText() or "") == ""); if state.view == "new" then paintFooter() end end)
  name:SetScript("OnEscapePressed", function(self) self:ClearFocus() end)
  name:SetScript("OnEnterPressed", function(self) self:ClearFocus(); saveNew() end)
  name:Hide()
  pane.name = name

  local list = CreateFrame("Frame", nil, pane)
  list:SetPoint("TOPLEFT", head, "BOTTOMLEFT", 0, -6)
  list:SetPoint("BOTTOMRIGHT", pane, "BOTTOMRIGHT", -PAD, PAD + FOOT + 6)
  list:EnableMouseWheel(true)
  pane.list = list
  function pane.scroll(d) state.offset = state.offset - (d or 0) * WHEEL; refresh() end
  list:SetScript("OnMouseWheel", function(_, d) pane.scroll(d) end)
  pane:SetScript("OnMouseWheel", function(_, d) pane.scroll(d) end)
  pane.more = text(pane, 10, C.dim)
  pane.more:SetPoint("BOTTOM", list, "BOTTOM", 0, -4)
  pane.more:SetText("· · ·")
  pane.more:Hide()

  pane.left = button(pane, "New set")
  pane.left:SetPoint("BOTTOMLEFT", PAD, PAD)
  pane.left:SetPoint("RIGHT", pane, "BOTTOM", -2, 0)
  pane.left:SetHeight(FOOT)
  pane.right = button(pane, "Edit sets")
  pane.right:SetPoint("BOTTOMRIGHT", -PAD, PAD)
  pane.right:SetPoint("LEFT", pane, "BOTTOM", 2, 0)
  pane.right:SetHeight(FOOT)
  pane.done = button(pane, "Done", true)
  pane.done:SetPoint("BOTTOMLEFT", PAD, PAD); pane.done:SetPoint("BOTTOMRIGHT", -PAD, PAD)
  pane.done:SetHeight(FOOT)
  pane.done:Hide()
  pane.left:SetScript("OnClick", function(self)
    if self.usable == false then return end
    setView(state.view == "new" and "list" or "new")
  end)
  pane.right:SetScript("OnClick", function(self)
    if self.usable == false then return end
    if state.view == "new" then saveNew() else setView("edit") end
  end)
  pane.done:SetScript("OnClick", function() if GetCurrentKeyBoardFocus and GetCurrentKeyBoardFocus() then GetCurrentKeyBoardFocus():ClearFocus() end setView("list") end)
  pane:SetScript("OnShow", refresh)
  pane:SetScript("OnHide", function() clearMarks(); state.hover = nil end)
  -- names in the new list update the moment you type, so edits made by the Gear sets options page show here too
end

------------------------------------------------------------------ swapping with the game's own pages
local function resolve(v)
  if type(v) == "table" then return v end
  if type(v) ~= "string" then return nil end
  local t = _G
  for part in v:gmatch("[^%.]+") do t = type(t) == "table" and rawget(t, part) or nil end
  return type(t) == "table" and t or nil
end

-- the game's pages in tab order: { [1] = stats, ... }
local function gamePanes()
  local out = {}
  local list = rawget(_G, "PAPERDOLL_SIDEBARS")
  if type(list) == "table" then
    for i, e in ipairs(list) do local fr = type(e) == "table" and resolve(e.frame); if fr and fr.Hide then out[i] = fr end end
  end
  if not next(out) then
    local pdf = rawget(_G, "PaperDollFrame")
    out = { rawget(_G, "CharacterStatsPane"), pdf and rawget(pdf, "EquipmentManagerPane"), pdf and rawget(pdf, "TitleManagerPane") }
  end
  return out
end

local function gameTabs()
  local out = {}
  for i = 1, 6 do local t = rawget(_G, "PaperDollSidebarTab" .. i); if t then out[#out + 1] = t end end
  return out
end

-- the highest frame level inside the character panel (six levels deep), so the page draws over all of it
local function topLevel(root, depth)
  local top = (root.GetFrameLevel and root:GetFrameLevel()) or 1
  local kids = { root.GetChildren and root:GetChildren() }
  for _, c in ipairs(kids) do
    if c ~= pane and type(c) == "table" and not (c.IsForbidden and c:IsForbidden()) then
      local l = c.GetFrameLevel and c:GetFrameLevel()
      if type(l) == "number" and l > top then top = l end
      if depth < 6 then local t = topLevel(c, depth + 1); if t > top then top = t end end
    end
  end
  return top
end

local function raise()
  local cf = rawget(_G, "CharacterFrame")
  if not (cf and pane) then return end
  local ok, top = pcall(topLevel, cf, 1)
  if ok and type(top) == "number" then pane:SetFrameLevel(math.min(top + 5, 9000)) end
end

local prevIndex, guard
local function paintTab()
  if not tab then return end
  local on, hov = state.active, tab.hovered
  tab.icon:SetVertexColor(1, 1, 1, (on or hov) and 1 or 0.5)
  if tab.selEdge then tab.selEdge:SetShown(on and not tab.aes) end
  if tab.hl then tab.hl:SetShown(hov and not on) end
end

local function activate()
  if state.active or not pane then return end
  if InCombatLockdown() and pane.IsProtected and pane:IsProtected() then return end
  prevIndex = nil
  for i, fr in pairs(gamePanes()) do
    if fr.IsShown and fr:IsShown() then prevIndex = prevIndex or i; fr:Hide() end
  end
  state.active = true
  state.view, state.offset, state.apSet, state.confirm = "list", 0, nil, nil
  raise()
  pane:Show()
  if type(rawget(_G, "PaperDollFrame_UpdateSidebarTabs")) == "function" then pcall(PaperDollFrame_UpdateSidebarTabs) end
  local A = AES()
  for _, t in ipairs(gameTabs()) do
    if t.SetChecked then t:SetChecked(false) end
    if A and A.TabDimState then pcall(A.TabDimState, t, rawget(t, "Icon"), false) end
    local hd = rawget(t, "Hider"); if hd and hd.Show then hd:Show() end
  end
  paintTab()
  refresh()
end

-- restore: show the game page that was there before (the panel closed); false when a game tab was clicked
local function deactivate(restore)
  if not state.active then return end
  state.active = false
  if pane then pane:Hide() end
  clearMarks()
  paintTab()
  local panes = gamePanes()
  local prev = prevIndex and panes[prevIndex] or panes[1]
  local function anyShown() for _, fr in pairs(panes) do if fr.IsShown and fr:IsShown() then return true end end end
  local function putBack()
    if anyShown() or not prev then return end
    local setSidebar = rawget(_G, "PaperDollFrame_SetSidebar")
    if type(setSidebar) == "function" and prevIndex then
      guard = true; pcall(setSidebar, rawget(_G, "PaperDollFrame"), prevIndex); guard = false
    end
    if not anyShown() then
      prev:Show()
      if type(rawget(_G, "PaperDollFrame_UpdateSidebarTabs")) == "function" then pcall(PaperDollFrame_UpdateSidebarTabs) end
    end
  end
  local function relight()   -- the game tabs lit from whichever page shows now (atrocity's dimming follows our calls)
    local A = AES()
    if not (A and A.TabDimState) then return end
    for i, t in ipairs(gameTabs()) do
      local fr = panes[i]
      pcall(A.TabDimState, t, rawget(t, "Icon"), fr and fr.IsShown and fr:IsShown() and true or false)
    end
  end
  if restore then putBack(); relight() else C_Timer.After(0, function() putBack(); relight() end) end   -- a tab click shows its page; if it didn't, the old one
end
SG.CharSetsShow = function(on) if on then activate() else deactivate(true) end end

------------------------------------------------------------------ the tab
local function placeTab()
  if not tab then return end
  local tabs = gameTabs()
  local last
  for _, t in ipairs(tabs) do if t.IsShown and t:IsShown() then last = t end end
  last = last or tabs[#tabs]
  if not last then return end
  local w, h = last.GetSize and last:GetSize()
  if type(w) == "number" and w > 0 and type(h) == "number" and h > 0 then tab:SetSize(w, h) else tab:SetSize(32, 32) end
  local gap = 4
  local a, b = tabs[1], tabs[2]
  local ar, bl = a and a.GetRight and a:GetRight(), b and b.GetLeft and b:GetLeft()
  if type(ar) == "number" and type(bl) == "number" and bl > ar and bl - ar < 20 then gap = bl - ar end
  tab:ClearAllPoints()
  tab:SetPoint("LEFT", last, "RIGHT", gap, 0)
end

local function buildTab(parent)
  tab = CreateFrame("Button", "SituationalGearCharTab", parent)
  tab:SetSize(32, 32)
  tab:SetFrameLevel(((parent.GetFrameLevel and parent:GetFrameLevel()) or 1) + 2)
  tab.icon = tab:CreateTexture(nil, "ARTWORK")
  tab.icon:SetTexture(S.MEDIA .. "NIGHT")
  tab.icon:SetPoint("TOPLEFT", 7, -7); tab.icon:SetPoint("BOTTOMRIGHT", -7, 7)
  local A = AES()
  local bd = A and A.Backdrop and A.Backdrop(tab)
  if bd then
    tab.aes = true
    if A.ControlFill then pcall(A.ControlFill, bd) end
    local hov = A.palette and A.palette.hover
    tab.hl = tab:CreateTexture(nil, "HIGHLIGHT")
    tab.hl:SetTexture(S.WHITE)
    tab.hl:SetVertexColor((hov and hov[1]) or 1, (hov and hov[2]) or 1, (hov and hov[3]) or 1, (hov and hov[4]) or 0.08)
    tab.hl:SetAllPoints()
  else
    S.Fill(tab, 0.03, 0.03, 0.03, 0.9)
    tab.edge = S.Border(tab, 1, 1, 1, 0.14)
    tab.selEdge = S.Border(tab, C.bronze[1], C.bronze[2], C.bronze[3], 1, "OVERLAY")
    tab.hl = S.Fill(tab, 1, 1, 1, 0.06, "BORDER")
  end
  tab:SetScript("OnClick", function() if state.active then return end activate() end)
  tab:SetScript("OnEnter", function(self)
    self.hovered = true; paintTab()
    if GameTooltip then
      GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
      GameTooltip:SetText("Gear sets")
      GameTooltip:AddLine("Situational Gear", C.sub[1], C.sub[2], C.sub[3])
      GameTooltip:Show()
    end
  end)
  tab:SetScript("OnLeave", function(self) self.hovered = false; paintTab(); hideTip() end)
  paintTab()
end

local hooked
function SG.SetupCharTab()
  local host = rawget(_G, "PaperDollSidebarTabs")
  local pdf = rawget(_G, "PaperDollFrame")
  if not (host and pdf) then return end
  if SG.db and SG.db.charTab == false then
    if tab then tab:Hide() end
    deactivate(true)
    return tab
  end
  if not pane then build() end
  if not tab then buildTab(host) end
  tab:Show()
  placeTab()
  if not hooked then
    hooked = true
    for _, t in ipairs(gameTabs()) do
      if t.HookScript then t:HookScript("OnClick", function() deactivate(false) end) end
    end
    if type(rawget(_G, "PaperDollFrame_SetSidebar")) == "function" then
      hooksecurefunc("PaperDollFrame_SetSidebar", function() if not guard then deactivate(false) end end)
    end
    for _, fn in ipairs({ "PaperDollFrame_UpdateSidebarTabLayout", "PaperDollFrame_UpdateSidebarTabs" }) do
      if type(rawget(_G, fn)) == "function" then
        hooksecurefunc(fn, function()
          placeTab()
          if state.active then for _, t in ipairs(gameTabs()) do local hd = rawget(t, "Hider"); if hd and hd.Show then hd:Show() end end end
        end)
      end
    end
    if pdf.HookScript then
      pdf:HookScript("OnHide", function() deactivate(true) end)
      pdf:HookScript("OnShow", function() placeTab() end)
    end
  end
  return tab
end

------------------------------------------------------------------ events
local function later() if pane and pane:IsShown() then refresh() end end
SG:On("PLAYER_LOGIN", function()
  SG.SetupCharTab()
  C_Timer.After(1, SG.SetupCharTab)   -- after skins have dressed the panel's own tabs
end)
SG:On("PLAYER_EQUIPMENT_CHANGED", later)
SG:On("BAG_UPDATE_DELAYED", later)
SG:Listen("SETS_CHANGED", later)
SG:Listen("INVENTORY_CHANGED", later)
SG:Listen("BANK_CHANGED", later)
