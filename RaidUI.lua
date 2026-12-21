-- RaidUI: what SG draws for raid bosses (Raid.lua decides when).
--
-- Inside raids the game hides a boss's creature type from addons, but a font string may still SHOW it. SG
-- puts the hidden type ID into a picture's file name: "k%d-7" becomes "k7-7" for a Humanoid boss. Only
-- <kind><T>-<T> files exist (Media/Raid, made by tools/make_raid_media.py), so a picture draws only when the
-- boss's type is T. SG never learns the type and can't tell whether a picture showed. So everything that
-- should appear only on a match is a picture, and everything you click is the same on every boss.
--
--  * Raid button: a small square, there in raids while you carry gear or potions with a creature-type bonus.
--    It lights green on a boss you carry something for. Click: the pick list. Right-click: hide the banner
--    until the fight ends. Movable like the alert ("Move frames").
--  * Banner: in the alert's spot. "<Type> boss, you carry gear for it". Its x closes it.
--  * Pick list: your best gear for each creature type, and your slaying potions. The match is marked green.
--  * Potion bar: your slaying potions beside the raid button. They're the game's own item buttons, so they
--    work in combat.
--  * At the pull: the game names the encounter, so SG knows the boss's type (Data/RaidBosses.lua or /sg boss). The alert
--    spot names the potion to drink and it glows on the bar. Off with "Potions at the pull".
-- The raid button and potion bar are only shown, hidden or moved out of combat (the game's rule for item
-- buttons, which the bar is anchored to). In combat only their pictures, counts and glow change.
local _, SG = ...
local S = SG.Style
local C = S.C
local Safe = SG.Safe

local DIR = S.MEDIA .. "Raid\\"
local PIC = { [1] = true, [2] = true, [3] = true, [4] = true, [5] = true, [6] = true, [7] = true, [9] = true }
local POTION_PIC = { [1] = true, [3] = true, [4] = true }   -- banner variants with a potion: "p" potion only, "b" gear and potion
local BTN, ROW_H, ROW_ICON, LIST_PAD, LIST_W = 36, 40, 28, 4, 360
local AW, AH, AGAP, APAD = 360, 64, 0, 12   -- the alert's size and flush look (UI.lua): the banner and pull prompt match it
local PULL_TIME = 20
-- default spot: the button's centre 826 px right of and 342 px above the screen centre (top right)
local DEFAULT_X, DEFAULT_Y = 826, 342

local btn, banner, list, prompt
local potions = {}            -- [itemID] = the potion's button on the bar
local state = { pending = false, test = nil, sample = false, marking = false, markId = nil }

local typeLabel = SG.TypeLabel

local function item() return SG._alertItem end   -- icon, name and quality helpers from UI.lua

------------------------------------------------------------------ pictures picked by the hidden type
-- sizes match tools/make_raid_media.py: banner 360x64 (drawn at 2x), lit button 52x52 around the 36 button,
-- list row mark 360x40 (2x)
local function bannerFmt(kind, t) return "|T" .. DIR .. "b" .. kind .. "%d-" .. t .. ":64:360:0:0:1024:128:0:720:0:128|t" end
local function buttonFmt(t) return "|T" .. DIR .. "k%d-" .. t .. ":52:52|t" end
local function rowFmt(t) return "|T" .. DIR .. "r%d-" .. t .. ":40:360:0:0:1024:128:0:720:0:80|t" end

-- a font string that only ever holds one picture (no shadow: it would draw a dark copy of the picture)
local function picString(parent, layer, w, h)
  local fs = parent:CreateFontString(nil, layer or "ARTWORK")
  fs:SetFont(STANDARD_TEXT_FONT or "Fonts\\FRIZQT__.TTF", 12, "")
  fs:SetShadowOffset(0, 0)
  fs:SetWordWrap(false)
  fs:SetSize(w, h)        -- wider than the picture, so it's never cut off with "..."
  fs:SetJustifyV("MIDDLE")
  return fs
end

-- the game fills in the type (v may be hidden from SG; it's handed on, never looked at). No type: nothing.
local function put(fs, fmt, v)
  fs:SetText("")
  pcall(fs.SetFormattedText, fs, fmt, v)
end

------------------------------------------------------------------ potion bar
local function cooldown(id)   -- start, duration of the potion's cooldown (0, 0 when ready)
  local fn = (C_Container and C_Container.GetItemCooldown) or GetItemCooldown
  if type(fn) ~= "function" then return 0, 0 end
  local ok, start, dur = pcall(fn, id)
  start, dur = ok and Safe(start) or nil, ok and Safe(dur) or nil
  if type(start) ~= "number" or type(dur) ~= "number" then return 0, 0 end
  return start, dur
end

local function cooldownLeft(id)
  local start, dur = cooldown(id)
  if start <= 0 or dur <= 1.5 then return 0 end      -- 1.5: the global cooldown isn't the potion's
  return math.max(0, start + dur - GetTime())
end

local function refreshPotion(b)
  local n = SG.ItemCount(b.id)
  b.count:SetText(n ~= 1 and tostring(n) or "")
  b.icon:SetDesaturated(n == 0)
  local start, dur = cooldown(b.id)
  if b.cd and b.cd.SetCooldown then pcall(b.cd.SetCooldown, b.cd, start, dur) end
end

local function setGlow(b, on)
  if not b then return end
  b.glowing = on and true or false
  if on then b.glow:Show(); b.glowBg:Show() else b.glow:Hide(); b.glowBg:Hide() end
  b.glowBg:SetAlpha(1)
end

local function potionButton(id)
  if potions[id] then return potions[id] end
  local b = CreateFrame("Button", "SituationalGearPotion" .. id, UIParent, "SecureActionButtonTemplate")
  b.id = id
  b:SetSize(BTN, BTN)
  b:SetFrameStrata("MEDIUM")
  b:RegisterForClicks("AnyUp", "AnyDown")   -- the game picks up or down from your "cast on key down" setting
  b:SetAttribute("type", "item")
  b:SetAttribute("item", "item:" .. id)
  S.Scaled(b)                                -- Display > Size (made out of combat only, like the bar)
  b.glowBg = b:CreateTexture(nil, "BACKGROUND")
  b.glowBg:SetTexture(S.WHITE)
  b.glowBg:SetVertexColor(C.green[1], C.green[2], C.green[3], 0.35)
  b.glowBg:SetPoint("TOPLEFT", -4, 4); b.glowBg:SetPoint("BOTTOMRIGHT", 4, -4)
  b.icon = b:CreateTexture(nil, "ARTWORK")
  b.icon:SetAllPoints()
  b.icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
  b.icon:SetTexture(item().icon(id))
  S.Border(b, 0, 0, 0, 1, "OVERLAY")
  S.Fill(b, 1, 1, 1, 0.10, "HIGHLIGHT")
  b.cd = CreateFrame("Cooldown", nil, b, "CooldownFrameTemplate")
  b.cd:SetAllPoints()
  -- above the cooldown swipe: the count and the green edge (textures only, so they can change in combat)
  b.over = CreateFrame("Frame", nil, b)
  b.over:SetAllPoints()
  b.over:SetFrameLevel((b:GetFrameLevel() or 1) + 3)
  b.glow = S.Border(b.over, C.green[1], C.green[2], C.green[3], 1, "OVERLAY")
  b.count = S.Text(b.over, 13, C.text, true, "OVERLAY")
  b.count:SetPoint("BOTTOMRIGHT", -2, 2)
  b.count:SetJustifyH("RIGHT")
  b:SetScript("OnEnter", function(self)
    if not GameTooltip then return end
    GameTooltip:SetOwner(self, "ANCHOR_TOP")
    GameTooltip:SetItemByID(self.id)
    GameTooltip:AddLine("Click to drink. Works in combat.", C.dim[1], C.dim[2], C.dim[3], true)
    GameTooltip:Show()
  end)
  b:SetScript("OnLeave", function() if GameTooltip then GameTooltip:Hide() end end)
  setGlow(b, false)
  b:Hide()
  potions[id] = b
  refreshPotion(b)
  return b
end

------------------------------------------------------------------ raid button
local function onUnlock(self, on)   -- shown while moving frames, so you can place it outside raids too
  state.sample = on and true or false
  SG:UpdateRaidButton()
end

local function buildButton()
  btn = CreateFrame("Button", "SituationalGearRaidButton", UIParent)
  btn:SetSize(BTN, BTN)
  btn:SetFrameStrata("MEDIUM")
  btn:RegisterForClicks("LeftButtonUp", "RightButtonUp")
  S.Fill(btn, 8 / 255, 6 / 255, 5 / 255, 0.88)
  S.Border(btn, 1, 1, 1, 0.10)
  btn.hl = S.Fill(btn, 1, 1, 1, 0.05, "BORDER"); btn.hl:Hide()
  btn.glyph = S.Glyph(btn, 20)
  btn.glyph:SetPoint("CENTER")
  S.SetGlyph(btn.glyph, "HUMANOID", false, C.dim)
  btn.lit = {}
  btn:SetScript("OnEnter", function(self)
    self.hl:Show()
    if not GameTooltip or (list and list:IsShown()) then return end
    GameTooltip:SetOwner(self, "ANCHOR_BOTTOMLEFT")
    GameTooltip:AddLine("Situational Gear: raid bosses", C.text[1], C.text[2], C.text[3])
    GameTooltip:AddLine("Lights up green when your target is a boss you carry gear or a potion for. The game hides the boss's type from SG, so only your screen shows the match.", C.sub[1], C.sub[2], C.sub[3], true)
    GameTooltip:AddLine("Click: your gear and potions for each creature type.  Right-click: hide the banner until this fight ends.", C.dim[1], C.dim[2], C.dim[3], true)
    GameTooltip:Show()
  end)
  btn:SetScript("OnLeave", function(self) self.hl:Hide(); if GameTooltip then GameTooltip:Hide() end end)
  btn:SetScript("OnClick", function(_, button)
    if state.sample then return end
    if button == "RightButton" then SG:DismissRaidPick() else SG:ToggleRaidList() end
  end)
  btn:Hide()
  S.Movable(btn, "raidButton", function(self)
    self:SetPoint("CENTER", UIParent, "CENTER", S.FromPixels(DEFAULT_X), S.FromPixels(DEFAULT_Y))
  end, "Raid button", {
    onUnlock = onUnlock,
    isHidden = function() return SG.db.raidBoss == "off" and SG.db.pullPotions == false end,
  })
end

local function litPic(t)
  if not btn.lit[t] then
    local fs = picString(btn, "OVERLAY", 72, 72)
    fs:SetPoint("CENTER")
    fs:SetJustifyH("CENTER")
    btn.lit[t] = fs
  end
  return btn.lit[t]
end

-- Shows or hides the raid button and the potion bar beside it. Out of combat only (in combat it waits).
-- o: SG.RaidOwned() when the caller has it
function SG:UpdateRaidButton(o)
  if not btn or not SG.db then return end
  if InCombatLockdown() then state.pending = true; return end
  state.pending = false
  if state.test then o = state.test
  elseif SG.InRaid() then o = o or SG.RaidOwned()
  else o = nil end
  local types = o and o.types or {}
  local bar = {}
  if o and SG.db.pullPotions ~= false then
    for _, p in ipairs(o.pots) do bar[#bar + 1] = p end
  end
  local want = state.sample or state.test ~= nil
  if not want and o then want = (SG.db.raidBoss ~= "off" and types[1] ~= nil) or bar[1] ~= nil end
  S.SetGlyph(btn.glyph, (types[1] and SG.CreatureTypes[types[1]]) or "HUMANOID", false, C.dim)
  btn:SetShown(want and true or false)
  if not want then
    if list then list:Hide() end
    for _, b in pairs(potions) do b:Hide() end
    return
  end
  -- the bar grows away from the screen's edge: leftwards when the button sits on the right half
  local cx, ux = btn:GetCenter(), UIParent:GetCenter()
  local left = type(cx) == "number" and type(ux) == "number" and cx > ux
  local on, prev = {}, btn
  for _, p in ipairs(bar) do
    local b = potionButton(p.id)
    on[p.id] = true
    b:ClearAllPoints()
    local gap = 4
    if left then b:SetPoint("RIGHT", prev, "LEFT", -gap, 0) else b:SetPoint("LEFT", prev, "RIGHT", gap, 0) end
    refreshPotion(b)
    b:Show()
    prev = b
  end
  for id, b in pairs(potions) do if not on[id] then b:Hide() end end
end

------------------------------------------------------------------ pick list
local function buildList()
  list = CreateFrame("Frame", "SituationalGearPickList", UIParent)
  list:SetWidth(LIST_W)
  list:SetFrameStrata("HIGH")
  S.Scaled(list)
  S.Fill(list, 8 / 255, 6 / 255, 5 / 255, 0.94)
  S.Border(list, 1, 1, 1, 0.06)
  list.rows = {}
  list:Hide()
end

local function slotLabel(slot)
  local n = SG.SLOTNAME and SG.SLOTNAME[slot]
  return n and (n:sub(1, 1):upper() .. n:sub(2)) or ""
end

local function listRow(i)
  if list.rows[i] then return list.rows[i] end
  local r = CreateFrame("Button", nil, list)
  r:SetHeight(ROW_H)
  r:SetPoint("TOPLEFT", 0, -LIST_PAD - (i - 1) * ROW_H)
  r:SetPoint("RIGHT", 0, 0)
  r.hl = S.Fill(r, 1, 1, 1, 0.05, "BORDER"); r.hl:Hide()
  r.mark = picString(r, "BORDER", 390, 48)
  r.mark:SetPoint("LEFT", 0, 0)
  r.mark:SetJustifyH("LEFT")             -- the picture starts at the row's left edge (centred it overhung the list)
  r.icon = r:CreateTexture(nil, "ARTWORK")
  r.icon:SetSize(ROW_ICON, ROW_ICON)
  r.icon:SetPoint("LEFT", 12, 0)
  r.icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
  r.right = S.Text(r, 13, C.dim, true)
  r.right:SetPoint("RIGHT", -12, 0)
  r.right:SetJustifyH("RIGHT")
  r.name = S.Text(r, 14, C.text, true)
  r.name:SetPoint("TOPLEFT", r.icon, "TOPRIGHT", 8, 1)
  r.name:SetPoint("RIGHT", r.right, "LEFT", -8, 0)
  r.sub = S.Text(r, 13, C.sub, true)
  r.sub:SetPoint("BOTTOMLEFT", r.icon, "BOTTOMRIGHT", 8, -1)
  r.sub:SetPoint("RIGHT", r.right, "LEFT", -8, 0)
  r:SetScript("OnEnter", function(self)
    local e = self.entry
    if not e then return end
    if e.row and not e.row.worn then self.hl:Show() end
    if GameTooltip then
      GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
      local it = e.row and e.row.item
      if it and it.link then GameTooltip:SetHyperlink(it.link) else GameTooltip:SetItemByID(it and it.id or e.pot.id) end
      if e.pot then GameTooltip:AddLine("Drink it from the SG potion bar.", C.dim[1], C.dim[2], C.dim[3], true) end
      GameTooltip:Show()
    end
  end)
  r:SetScript("OnLeave", function(self) self.hl:Hide(); if GameTooltip then GameTooltip:Hide() end end)
  -- slot: for a ring or trinket, which of the two to take off (nil: SG's pick)
  local function pick(slot)
    local row = r.entry and r.entry.row
    if not row or row.worn or InCombatLockdown() then return end
    local c = row.choice
    if slot and c and slot ~= c.slot then
      local old = SG.Safe(GetInventoryItemID("player", slot))
      c = { slot = slot, item = c.item, replaces = old, replacesLink = old and SG.Safe(GetInventoryItemLink("player", slot)),
            gain = c.gain, why = c.why }
      row = { type = row.type, label = row.label, item = row.item, bonus = row.bonus, slot = slot, choice = c, recs = { c } }
    end
    if state.test then SG:RaidPickResult(row, row.recs, {}, true) else SG:RaidPick(row) end
  end
  r:SetScript("OnClick", function() pick() end)
  -- rings and trinkets: your two worn ones on the right, click the one to take off (UI.lua's buttons)
  r.slots = { SG.SlotPair.button(r, 22), SG.SlotPair.button(r, 22) }
  r.slots[2]:SetPoint("RIGHT", -12, 6)
  r.slots[1]:SetPoint("RIGHT", r.slots[2], "LEFT", -18, 0)   -- room for "Top" and "Bottom" side by side
  r.onSlot = function(slot) pick(slot) end
  r.repaint = function()
    local e = r.entry
    local c = e and e.row and e.row.choice
    local slots, g
    if c then slots, g = SG.SlotPair.slots(c) end
    if slots then SG.SlotPair.paint(r, c, slots, g, nil) end
  end
  list.rows[i] = r
  return r
end

local function markRows()
  if not list then return end
  for _, r in ipairs(list.rows) do
    if r.entry and state.marking then put(r.mark, rowFmt(r.entry.t), state.markId) else r.mark:SetText("") end
  end
end

local function fillList(o)
  local entries = {}
  for _, t in ipairs(o.types) do        -- per creature type: each item (worn ones first), then your potion
    local g = o.gear[t]
    if g then
      for _, sub in ipairs(g.items or { g }) do entries[#entries + 1] = { t = t, row = sub } end
    end
    if o.potion[t] then entries[#entries + 1] = { t = t, pot = o.potion[t] } end
  end
  local it = item()
  for i, e in ipairs(entries) do
    local r = listRow(i)
    r.entry = e
    r.hl:Hide()
    if e.row then
      local row = e.row
      r.icon:SetTexture(it.icon(row.item.id))
      r.name:SetText(it.name(row.item))
      r.name:SetTextColor(S.QualityColor(it.quality(row.item)))
      local more = not row.choice and row.recs and #row.recs > 1 and string.format(" · +%d more", #row.recs - 1) or ""
      r.sub:SetText(row.label .. " · " .. (row.bonus or "bonus") .. more)
      local slots, g
      if row.choice then slots, g = SG.SlotPair.slots(row.choice) end
      r.choice, r.done = row.choice, row.worn
      if slots then
        r.right:SetText(""); r.right:Hide()
        SG.SlotPair.paint(r, row.choice, slots, g, nil)
      else
        for _, b in ipairs(r.slots) do b:Hide() end
        local c = row.worn and C.green or C.dim
        r.right:SetText(row.worn and ("Equipped · " .. slotLabel(row.slot)) or slotLabel(row.slot))
        r.right:SetTextColor(c[1], c[2], c[3]); r.right:Show()
      end
      r.name:SetPoint("RIGHT", slots and r.slots[1] or r.right, "LEFT", -8, 0)
      r.sub:SetPoint("RIGHT", slots and r.slots[1] or r.right, "LEFT", -8, 0)
    else
      local p = e.pot
      r.icon:SetTexture(it.icon(p.id))
      r.name:SetText(p.n)
      r.name:SetTextColor(S.QualityColor(1))
      r.sub:SetText(typeLabel(p.t) .. " · " .. p.bonus .. " · potion")
      r.right:SetText("x" .. SG.ItemCount(p.id))
      r.right:SetTextColor(C.dim[1], C.dim[2], C.dim[3]); r.right:Show()
      r.choice, r.done = nil, nil
      for _, b in ipairs(r.slots) do b:Hide() end
      r.name:SetPoint("RIGHT", r.right, "LEFT", -8, 0); r.sub:SetPoint("RIGHT", r.right, "LEFT", -8, 0)
    end
    r:Show()
  end
  for i = #entries + 1, #list.rows do list.rows[i]:Hide(); list.rows[i].entry = nil end
  markRows()
  local h = LIST_PAD * 2 + #entries * ROW_H
  list:SetHeight(h)
  -- against the button, no gap: under it (or above when there's no room), lined up with its outer edge
  list:ClearAllPoints()
  local cx, ux = btn:GetCenter(), UIParent:GetCenter()
  local right = type(cx) == "number" and type(ux) == "number" and cx > ux
  local bottom = btn:GetBottom()
  local below = not (type(bottom) == "number" and bottom - h < 0)
  local p1 = (below and "TOP" or "BOTTOM") .. (right and "RIGHT" or "LEFT")
  local p2 = (below and "BOTTOM" or "TOP") .. (right and "RIGHT" or "LEFT")
  list:SetPoint(p1, btn, p2, 0, 0)
  return #entries
end

function SG:ToggleRaidList()
  if not btn or not btn:IsShown() or InCombatLockdown() then return end
  if not list then buildList() end
  if list:IsShown() then list:Hide(); return end
  local o = state.test or SG.RaidOwned()
  if not o.types[1] then SG:Print("none of your gear or potions has a bonus against a creature type"); return end
  if GameTooltip then GameTooltip:Hide() end
  fillList(o)
  list:Show()
end

------------------------------------------------------------------ the green light (raid button and list marks)
-- o: what you carry (nil: lights off). v: the target's type as the game gives it (may be hidden from SG)
function SG:LightRaidButton(o, v)
  if not btn then return end
  for _, fs in pairs(btn.lit) do fs:SetText("") end
  state.marking, state.markId = o ~= nil, v
  if o then
    for _, t in ipairs(o.types) do
      if PIC[t] then put(litPic(t), buttonFmt(t), v) end
    end
  end
  if list and list:IsShown() then markRows() end
end

------------------------------------------------------------------ banner (in the alert's spot)
local function buildBanner()
  banner = CreateFrame("Frame", "SituationalGearRaidBanner", UIParent)
  banner:SetSize(AW, AH)
  banner:SetFrameStrata("MEDIUM")
  S.Scaled(banner)
  banner:SetPoint("CENTER", _G.SituationalGearPopup or UIParent, "CENTER", 0, 0)
  banner:EnableMouse(false)          -- see-through to clicks, except its x
  banner.pics = {}
  -- the x is part of the picture; this is the button on top of it (there on every boss, a 20 px square)
  banner.close = CreateFrame("Button", nil, banner)
  banner.close:SetSize(20, 20)
  banner.close:SetPoint("TOPRIGHT", -4, -4)
  banner.close:RegisterForClicks("LeftButtonUp", "RightButtonUp")
  banner.close:SetScript("OnClick", function() SG:DismissRaidPick() end)
  banner.fade = banner:CreateAnimationGroup()
  local a = banner.fade:CreateAnimation("Alpha")
  a:SetFromAlpha(0); a:SetToAlpha(1); a:SetDuration(0.28); a:SetSmoothing("OUT")
  banner:Hide()
end

local function bannerPic(kind, t)
  local k = kind .. t
  if not banner.pics[k] then
    local fs = picString(banner, "ARTWORK", AW + 30, AH + 16)
    fs:SetPoint("LEFT", banner, "LEFT", 0, 0)
    fs:SetJustifyH("LEFT")
    banner.pics[k] = fs
  end
  return banner.pics[k]
end

-- o: what you carry. v: the target's type as the game gives it (may be hidden from SG)
function SG:ShowRaidPick(o, v)
  if not o or not o.types[1] then return false end
  if not banner then buildBanner() end
  for _, fs in pairs(banner.pics) do fs:SetText("") end
  for _, t in ipairs(o.types) do
    if PIC[t] then
      local kind = "g"
      if POTION_PIC[t] and o.potion[t] then kind = o.gear[t] and "b" or "p" end
      put(bannerPic(kind, t), bannerFmt(kind, t), v)
    end
  end
  if not banner:IsShown() then
    banner:SetAlpha(1)
    banner:Show()
    banner.fade:Stop(); banner.fade:Play()
  end
  return true
end

function SG:HideRaidPick()
  if banner and banner:IsShown() then
    banner:Hide()
    for _, fs in pairs(banner.pics) do fs:SetText("") end
  end
end
SG._hideRaidBanner = function() SG:HideRaidPick() end   -- the normal alert and notes go first (UI.lua)

function SG:RaidPickShown() return banner and banner:IsShown() and true or false end
function SG:RaidPickTest() return state.test ~= nil end

-- after a pick: a note in the alert's spot says what went on and what came off
function SG:RaidPickResult(row, okRecs, failedRecs, test)
  -- the list stays open (picked items move to the top as Equipped); a pick from the banner closes it
  -- (a test equips nothing, so its list closes)
  local fromList = list and list:IsShown() and not test
  if list and not InCombatLockdown() then
    if fromList then fillList(SG.RaidOwned()) else list:Hide() end
  end
  if GameTooltip then GameTooltip:Hide() end
  SG:HideRaidPick()
  local note
  if okRecs and okRecs[1] then
    note = { kind = "swap", items = {}, removed = {}, label = row.label, test = test }
    for _, r in ipairs(okRecs) do
      note.items[#note.items + 1] = r.item
      if r.replaces then note.removed[#note.removed + 1] = { id = r.replaces, link = r.replacesLink } end
    end
  elseif failedRecs and failedRecs[1] then
    note = { kind = "fail", items = {}, reason = "the game refused it", test = test }
    for _, r in ipairs(failedRecs) do note.items[#note.items + 1] = r.item end
  end
  if not note then return end
  local mode = SG.db.notes
  if test then SG.db.notes = "all" end          -- a test always shows, whatever the setting
  SG:ShowNote(note)
  SG.db.notes = mode
  if test and not fromList then SG:EndRaidTest(true) end
end

------------------------------------------------------------------ /sg test raid
-- The raid button, banner and list as they look on a boss of your first creature type (a plain ID here, so
-- the same pictures show). Picking shows the note, equips nothing.
function SG:TestRaidPick()
  if InCombatLockdown() or not btn then return false end
  local o = SG.RaidOwned()
  if not o.types[1] then return false end
  if state.test then SG:EndRaidTest(true) end
  state.test = o
  SG:UpdateRaidButton()
  local t = o.types[1]
  SG:LightRaidButton(o, t)
  if SG:AlertBusy() then SG:HidePopup(true, true) end
  SG:ShowRaidPick(o, t)
  return t
end

-- keepNote: a pick note is showing, leave the alert spot alone
function SG:EndRaidTest(keepNote)
  if not state.test then return end
  state.test = nil
  if not keepNote then SG:HideRaidPick() end
  SG:LightRaidButton(nil)
  if list and not InCombatLockdown() then list:Hide() end
  SG:UpdateRaidButton()
  if SG.ScheduleRaidPick then SG.ScheduleRaidPick() end
end

------------------------------------------------------------------ at the pull: which potion to drink
local function buildPrompt()
  prompt = CreateFrame("Button", "SituationalGearPullPrompt", UIParent)
  prompt:SetSize(AW, AH)
  prompt:SetFrameStrata("MEDIUM")
  S.Scaled(prompt)
  prompt:SetPoint("CENTER", _G.SituationalGearPopup or UIParent, "CENTER", 0, 0)
  prompt:RegisterForClicks("RightButtonUp")
  prompt.icon = prompt:CreateTexture(nil, "ARTWORK")
  prompt.icon:SetSize(AH, AH)
  prompt.icon:SetPoint("LEFT")
  prompt.icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
  local iconFrame = CreateFrame("Frame", nil, prompt)
  iconFrame:SetAllPoints(prompt.icon)
  prompt.count = S.Text(iconFrame, 13, C.text, true, "OVERLAY")
  prompt.count:SetPoint("BOTTOMRIGHT", -4, 4)
  prompt.count:SetJustifyH("RIGHT")
  local panel = CreateFrame("Frame", nil, prompt)
  panel:SetPoint("TOPLEFT", prompt.icon, "TOPRIGHT", AGAP, 0)
  panel:SetPoint("BOTTOMRIGHT")
  S.Fill(panel, 8 / 255, 6 / 255, 5 / 255, 0.88)
  prompt.later = CreateFrame("Button", nil, panel)
  prompt.later:SetSize(20, 20)
  prompt.later:SetPoint("TOPRIGHT", -4, -4)
  prompt.later.glyph = S.Glyph(prompt.later, 12)
  prompt.later.glyph:SetPoint("CENTER")
  S.SetGlyph(prompt.later.glyph, "CLOSE", false, C.sub)
  prompt.later:SetAlpha(0)
  prompt.later:SetScript("OnClick", function() SG:HidePullPrompt() end)
  prompt.later:SetScript("OnEnter", function(self) self:SetAlpha(1); S.SetGlyph(self.glyph, "CLOSE", false, C.text) end)
  prompt.later:SetScript("OnLeave", function(self) S.SetGlyph(self.glyph, "CLOSE", false, C.sub); if not prompt:IsMouseOver() then self:SetAlpha(0) end end)
  prompt.name = S.Text(panel, 16, C.text, true)
  prompt.name:SetPoint("TOPLEFT", APAD, -8)
  prompt.name:SetPoint("RIGHT", -28, 0)
  prompt.sub = S.Text(panel, 14, C.name, true)
  prompt.sub:SetPoint("TOPLEFT", prompt.name, "BOTTOMLEFT", 0, -4)
  prompt.sub:SetPoint("RIGHT", -APAD, 0)
  prompt.tail = S.Text(panel, 13, C.sub, true)
  prompt.tail:SetPoint("TOPLEFT", prompt.sub, "BOTTOMLEFT", 0, -2)
  prompt.tail:SetPoint("RIGHT", -APAD, 0)
  SG.FlushChrome(prompt, prompt.icon)              -- the same flush look as the alert
  prompt:SetScript("OnEnter", function(self) self.later:SetAlpha(1) end)
  prompt:SetScript("OnLeave", function(self) if not self.later:IsMouseOver() then self.later:SetAlpha(0) end end)
  prompt:SetScript("OnClick", function() SG:HidePullPrompt() end)
  prompt.fade = prompt:CreateAnimationGroup()
  local a = prompt.fade:CreateAnimation("Alpha")
  a:SetFromAlpha(0); a:SetToAlpha(1); a:SetDuration(0.28); a:SetSmoothing("OUT")
  prompt:SetScript("OnUpdate", function(self, elapsed)
    elapsed = elapsed or 0
    if not self:IsMouseOver() then self.left = self.left - elapsed end   -- hovering keeps it
    self.tick = (self.tick or 0) + elapsed
    local b = potions[self.potion]
    if b and b.glowing then                              -- the glow on the bar breathes
      self.phase = (self.phase or 0) + elapsed
      b.glowBg:SetAlpha(0.45 + 0.55 * math.abs(math.sin(self.phase * 2.6)))
    end
    if self.tick >= 0.25 then
      self.tick = 0
      local start = cooldown(self.potion)
      if start > 0 and start >= self.shownAt - 0.5 then SG:HidePullPrompt(); return end   -- drunk
      SG._pullTail()
    end
    if self.left <= 0 then SG:HidePullPrompt() end
  end)
  prompt:Hide()
end

function SG._pullTail()
  if not prompt or not prompt.potion then return end
  local left = cooldownLeft(prompt.potion)
  local b = potions[prompt.potion]
  if left > 0 then
    prompt.tail:SetText(string.format("Potions on cooldown, %d:%02d left", math.floor(left / 60), math.floor(left % 60)))
  elseif b and b:IsShown() then
    prompt.tail:SetText("Click it on your SG potion bar")
  else
    prompt.tail:SetText("Drink it from your bags")
  end
end

-- info = { id = potion itemID, t = creature type, name = encounter name (shown as the game gives it), test }
function SG:ShowPullPrompt(info)
  local d = info and SG.Consumables[info.id]
  if not d then return false end
  if not prompt then buildPrompt() end
  if SG:AlertBusy() then SG:HidePopup(true, true) end
  SG:HideRaidPick()
  for _, b in pairs(potions) do setGlow(b, false) end
  prompt.icon:SetTexture(item().icon(info.id))
  local n = SG.ItemCount(info.id)
  prompt.count:SetText(n > 1 and tostring(n) or "")
  prompt.name:SetText("Boss pulled")
  pcall(prompt.name.SetFormattedText, prompt.name, "%s pulled", info.name)
  prompt.sub:SetText(typeLabel(info.t) .. " boss · " .. d.n)
  prompt.potion, prompt.test = info.id, info.test
  prompt.shownAt, prompt.left, prompt.tick, prompt.phase = GetTime(), PULL_TIME, 0, 0
  SG._pullTail()
  local b = potions[info.id]
  if b and b:IsShown() then setGlow(b, true) end
  if not prompt:IsShown() then
    prompt:SetAlpha(1)
    prompt:Show()
    prompt.fade:Stop(); prompt.fade:Play()
    if SG.db.sound and PlaySound then pcall(PlaySound, (SOUNDKIT and SOUNDKIT.TELL_MESSAGE) or 3081) end
  end
  return true
end

function SG:HidePullPrompt()
  for _, b in pairs(potions) do setGlow(b, false) end
  if prompt then prompt:Hide(); prompt.potion = nil end
end

function SG:PullPromptShown() return prompt and prompt:IsShown() and true or false end

-- the potion for this boss, or nil (Potions at the pull off, unknown boss, none in your bags)
function SG.PullPotion(encounterID)
  -- a type you gave before the pull is already saved: Raid.lua's ENCOUNTER_START runs first (it loads first)
  if not SG.db or SG.db.pullPotions == false or not SG.InRaid() then return nil end
  local t = SG.BossType(encounterID)
  if not t then return nil end
  for _, id in ipairs(SG.CONSUMABLE_ORDER or {}) do
    local d = SG.Consumables[id]
    if d and d.t == t and SG.ItemCount(id) > 0 then return id, t end
  end
end

-- /sg test pull: the prompt with your first slaying potion (or Beast Slaying if you have none)
function SG:TestPullPrompt()
  local id
  for _, pid in ipairs(SG.CONSUMABLE_ORDER or {}) do if SG.ItemCount(pid) > 0 then id = pid; break end end
  id = id or (SG.CONSUMABLE_ORDER and SG.CONSUMABLE_ORDER[1])
  if not id then return nil end
  SG:ShowPullPrompt({ id = id, t = SG.Consumables[id].t, name = "Boss name (test)", test = true })
  return id
end

------------------------------------------------------------------ events
SG:Listen("LOADED", function() if not btn then buildButton() end end)
-- gear changed while the list is open (a pick going on): show it as it is now
SG:Listen("INVENTORY_CHANGED", function()
  if list and list:IsShown() and not state.test and not InCombatLockdown() then
    local o = SG.RaidOwned()
    if o.types[1] then fillList(o) else list:Hide() end
  end
end)
-- the pixel size is only final once the UI scale is set: place the default again then (a saved spot wins)
SG:On("PLAYER_ENTERING_WORLD", function()
  if btn and not (SG.db.pos and SG.db.pos.raidButton) and not SG:Unlocked() and not InCombatLockdown() then S.ResetPos(btn) end
end)
SG:Listen("UNLOCK_CHANGED", function(on)
  if not on then SG:UpdateRaidButton() end                 -- moved: the bar may now grow the other way
end)
SG:Listen("SIZE_CHANGED", function()                       -- out of combat (Style.lua waits for it)
  if list then list:Hide() end
  SG:UpdateRaidButton()
end)
SG:On("ENCOUNTER_START", function(_, encounterID, encounterName)
  local id, t = SG.PullPotion(Safe(encounterID))
  if id then SG:ShowPullPrompt({ id = id, t = t, name = encounterName }) end
end)
SG:On("ENCOUNTER_END", function() if prompt and not prompt.test then SG:HidePullPrompt() end end)
-- last moment before combat locks the bar in place: close the list and the test
SG:On("PLAYER_REGEN_DISABLED", function()
  if list then list:Hide() end
  if state.test then SG:EndRaidTest() end
  SG:LightRaidButton(nil)
  SG:HideRaidPick()
end)
SG:On("PLAYER_REGEN_ENABLED", function() if state.pending then SG:UpdateRaidButton() end end)
SG:On("BAG_UPDATE_DELAYED", function() for _, b in pairs(potions) do refreshPotion(b) end end)
SG:On("BAG_UPDATE_COOLDOWN", function() for _, b in pairs(potions) do refreshPotion(b) end end)
