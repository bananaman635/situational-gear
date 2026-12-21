-- UI: the one alert. A bar beside the screen centre: item icon, its name, which bonus is on, and Equip.
-- Shown only out of combat, only when something changed. Click Equip, right-click (or the x) for "not now",
-- shift-click to never suggest that item again. Drag it anywhere while frames are unlocked (/sg > Display).
-- Several items with a bonus on ("Forest & Grassland, 2 items have a bonus here"): Choose opens a list under
-- the alert, one row per item, each with its own Equip.
local _, SG = ...
local S = SG.Style
local C = S.C

local f
local stopMotion   -- motion helpers, defined further down

local function iconOf(id)
  local icon = (C_Item and C_Item.GetItemIconByID and C_Item.GetItemIconByID(id)) or (GetItemIcon and GetItemIcon(id))
  return SG.Safe(icon) or 134400
end

local function qualityOf(item)
  local q = C_Item and C_Item.GetItemQualityByID and SG.Safe(C_Item.GetItemQualityByID(item.id))
  if type(q) == "number" then return q end
  local d = item.data or SG.Items[item.id]
  return d and d.q
end

local function itemName(item)
  return (item.link and item.link:match("%[(.-)%]")) or item.name or (item.data and item.data.n) or "?"
end
SG._alertItem = { icon = iconOf, name = itemName, quality = qualityOf }   -- for the raid boss list (RaidUI.lua)

-- what to say under the name: the biome (or creature type) whose bonus is on
local function reasonOf(rec, sit)
  local d = rec.item.data or SG.Items[rec.item.id]
  if rec.item.original then return "Bonus over,", "put your usual item back" end
  for _, k in ipairs(S.ItemBiomes(d)) do
    if sit and sit.conds and sit.conds[k] then return S.BiomeLabel(k) end
  end
  local function typeName(id)
    local t = SG.CreatureTypes[id] or "Boss"
    return t:sub(1, 1):upper() .. t:sub(2):lower()
  end
  for _, m in ipairs(d and d.mob or {}) do
    for _, id in ipairs(m.c or {}) do
      if sit and sit.types and sit.types[id] then return typeName(id) end
    end
  end
  -- effects without a number (procs, "doubled against Dragonkin", city-only bonuses) are listed in conds / mobs
  for _, k in ipairs(d and d.conds or {}) do
    if sit and sit.conds and sit.conds[k] then return S.BiomeLabel(k) end
  end
  for _, id in ipairs(d and d.mobs or {}) do
    if sit and sit.types and sit.types[id] then return typeName(id) end
  end
  return "Bonus"
end
SG._alertReason = reasonOf

------------------------------------------------------------------ the frame
-- default spot: the alert's centre 382 px right of and 7 px below the screen centre (EllesmereUI's coordinates)
local DEFAULT_X, DEFAULT_Y = 382, -7
-- size: 360x64, flush: a 64 icon at the left edge, the panel right against it (text 12 in, three lines
-- 16 / 14 / 13), a dark line between the two and one hairline round the whole box
local W, H, GAP, PAD = 360, 64, 0, 12
SG.ALERT_SIZE = { w = W, h = H, gap = GAP, pad = PAD }   -- the raid banner and pull prompt match it (RaidUI.lua)

-- The look every SG alert shares (this one and its notes, the pull prompt in RaidUI.lua; the raid banner's
-- picture is drawn the same way by tools/make_raid_media.py): a dark line down the icon's right edge, and a
-- hairline round the whole box drawn above everything in it.
function SG.FlushChrome(frame, icon)
  local sep = CreateFrame("Frame", nil, frame)
  sep:SetAllPoints(icon)
  local e = S.Border(sep, 0, 0, 0, 0.8, "OVERLAY")
  e[1]:Hide(); e[2]:Hide(); e[3]:Hide()           -- only the right edge: [1] top, [2] bottom, [3] left, [4] right
  local edge = CreateFrame("Frame", nil, frame)
  edge:SetAllPoints(frame)
  edge:SetFrameLevel((frame:GetFrameLevel() or 0) + 10)
  edge.lines = S.Border(edge, 1, 1, 1, 0.07, "OVERLAY")
  return sep, edge
end

local function build()
  f = CreateFrame("Button", "SituationalGearPopup", UIParent)
  f:SetSize(W, H)
  f:SetFrameStrata("MEDIUM")
  f:RegisterForClicks("LeftButtonUp", "RightButtonUp")
  f:Hide()

  f.icon = f:CreateTexture(nil, "ARTWORK")
  f.icon:SetSize(H, H)
  f.icon:SetPoint("LEFT")
  f.icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
  f.sep, f.edge = SG.FlushChrome(f, f.icon)
  -- a green edge that flashes on the icon when the swap is confirmed
  f.flash = CreateFrame("Frame", nil, f)
  f.flash:SetAllPoints(f.icon)
  S.Border(f.flash, C.green[1], C.green[2], C.green[3], 1, "OVERLAY")
  f.flash:SetAlpha(0)
  f.flashAnim = f.flash:CreateAnimationGroup()
  local up = f.flashAnim:CreateAnimation("Alpha")
  up:SetFromAlpha(0); up:SetToAlpha(1); up:SetDuration(0.27); up:SetOrder(1); up:SetSmoothing("OUT")
  local down = f.flashAnim:CreateAnimation("Alpha")
  down:SetFromAlpha(1); down:SetToAlpha(0); down:SetDuration(0.63); down:SetOrder(2); down:SetSmoothing("IN_OUT")

  -- notes: what happened, in the icon's corner (tick, back arrow, cross) or "+1" for several items
  f.mark = CreateFrame("Frame", nil, f)
  f.mark:SetSize(20, 20)
  f.mark:SetPoint("BOTTOMRIGHT", f.icon, "BOTTOMRIGHT", 0, 0)
  f.mark:SetFrameLevel((f.flash:GetFrameLevel() or 1) + 1)
  S.Fill(f.mark, 0, 0, 0, 0.85)
  f.mark.glyph = S.Glyph(f.mark, 12, "OVERLAY")
  f.mark.glyph:SetPoint("CENTER")
  f.mark.more = S.Text(f.mark, 13, C.text, true, "OVERLAY")
  f.mark.more:SetPoint("CENTER")
  f.mark:Hide()

  f.panel = CreateFrame("Frame", nil, f)
  f.panel:SetPoint("TOPLEFT", f.icon, "TOPRIGHT", GAP, 0)
  f.panel:SetPoint("BOTTOMRIGHT")
  S.Fill(f.panel, 8 / 255, 6 / 255, 5 / 255, 0.88)
  -- notes leave on their own: this line along the bottom shows the time left (hover pauses it)
  f.timer = f.panel:CreateTexture(nil, "OVERLAY")
  f.timer:SetTexture(S.WHITE)
  f.timer:SetVertexColor(C.bronze[1], C.bronze[2], C.bronze[3], 0.55)
  f.timer:SetPoint("BOTTOMLEFT")
  f.timer:SetHeight(2)
  f.timer:Hide()

  -- Equip (text button on the right)
  f.swap = CreateFrame("Button", nil, f.panel)
  f.swap:SetPoint("TOPRIGHT", 0, 0)
  f.swap:SetPoint("BOTTOMRIGHT", 0, 0)
  f.swap.text = S.Text(f.swap, 14, C.beige, true)
  f.swap.text:SetPoint("RIGHT", -PAD, 0)
  -- "Equipped" fades in where "Equip" was
  f.swapFade = f.swap.text:CreateAnimationGroup()
  local fin = f.swapFade:CreateAnimation("Alpha")
  fin:SetFromAlpha(0); fin:SetToAlpha(1); fin:SetDuration(0.32); fin:SetSmoothing("OUT")
  -- the button's column: a faint fill and a hairline down its left edge at rest; pointed at (or while the Choose
  -- list is open) it fills with soft bronze and the word lightens. "Equipped" / "Undone" keep the resting column.
  f.swap.bg = S.Fill(f.swap, 1, 1, 1, 0.03, "BACKGROUND")
  f.swap.hl = S.Fill(f.swap, C.bronze[1], C.bronze[2], C.bronze[3], 0.16, "BORDER"); f.swap.hl:Hide()
  f.swap.edge = f.swap:CreateTexture(nil, "ARTWORK")
  f.swap.edge:SetTexture(S.WHITE)
  f.swap.edge:SetPoint("TOPLEFT"); f.swap.edge:SetPoint("BOTTOMLEFT")
  f.swap.edge:SetWidth(1)
  function f.swap:Paint()
    local live = (self.text:GetText() or "") ~= ""
    local on = live and not f.done and not f.sample and (self.over or (f.group and f.list and f.list:IsShown())) and true or false
    self.bg:SetShown(live and not on)
    self.hl:SetShown(on)
    self.edge:SetShown(live)
    if on then
      self.edge:SetVertexColor(C.bronze[1], C.bronze[2], C.bronze[3], 0.5)
      self.text:SetTextColor(C.bronzeHi[1], C.bronzeHi[2], C.bronzeHi[3])
    else
      self.edge:SetVertexColor(1, 1, 1, 0.09)
      if live and not f.done then self.text:SetTextColor(C.beige[1], C.beige[2], C.beige[3]) end
    end
  end
  -- the x shows while the mouse is anywhere on the alert, Equip included (it takes the mouse from the alert)
  f.swap:SetScript("OnEnter", function(self) self.over = true; self:Paint(); f.later:SetAlpha(1) end)
  f.swap:SetScript("OnLeave", function(self) self.over = nil; self:Paint(); if not f:IsMouseOver() then f.later:SetAlpha(0) end end)
  f.swap:SetScript("OnClick", function()
    if f.done or f.sample then return end
    if f.note then SG:UndoNote(); return end
    if f.group then SG:ToggleAlertList(); return end
    if f.test then SG:PopupResult({ "test" }); return end   -- test alert: show the result, equip nothing
    if IsShiftKeyDown and IsShiftKeyDown() and f.first then SG:Ignore(tostring(f.first.item.id), true); return end
    SG:AcceptPrompt()
  end)

  -- not now: an x (12) in a 20 px target, quiet until you hover the alert
  f.later = CreateFrame("Button", nil, f.panel)
  f.later:SetSize(20, 20)
  f.later:SetPoint("TOPRIGHT", -4, -4)
  f.later:SetFrameLevel((f.swap:GetFrameLevel() or 1) + 2)   -- above Equip, which shares its corner
  f.later.glyph = S.Glyph(f.later, 12)
  f.later.glyph:SetPoint("CENTER")
  S.SetGlyph(f.later.glyph, "CLOSE", false, C.sub)
  f.later:SetAlpha(0)
  f.later:SetScript("OnClick", function()
    if f.sample then return end
    if f.test or f.note then SG:HidePopup(true) else SG:DismissPrompt() end
  end)
  f.later:SetScript("OnEnter", function(self) self:SetAlpha(1); S.SetGlyph(self.glyph, "CLOSE", false, C.text) end)
  f.later:SetScript("OnLeave", function(self) S.SetGlyph(self.glyph, "CLOSE", false, C.sub); if not f:IsMouseOver() then self:SetAlpha(0) end end)

  f.name = S.Text(f.panel, 16, C.text, true)
  f.name:SetPoint("TOPLEFT", PAD, -8)
  f.name:SetPoint("RIGHT", f.swap, "LEFT", -8, 0)
  -- three lines: item name, the biome (light), and "bonus active" under it (grey), so nothing gets cut
  -- off when Equip turns into the wider "Equipped"
  f.sub = S.Text(f.panel, 14, C.name, true)
  f.sub:SetPoint("TOPLEFT", f.name, "BOTTOMLEFT", 0, -4)
  f.sub:SetPoint("RIGHT", f.swap, "LEFT", -8, 0)
  f.subTail = S.Text(f.panel, 13, C.sub, true)
  f.subTail:SetPoint("TOPLEFT", f.sub, "BOTTOMLEFT", 0, -2)
  f.subTail:SetPoint("RIGHT", f.swap, "LEFT", -8, 0)

  f:SetScript("OnEnter", function(self)
    self.later:SetAlpha(1)
    if self.group and not self.sample and GameTooltip then
      GameTooltip:SetOwner(self, "ANCHOR_BOTTOM", 0, -4)
      GameTooltip:AddLine("Click: choose what to equip.  Right-click: not now.", C.dim[1], C.dim[2], C.dim[3], true)
      GameTooltip:Show()
    elseif self.first and not self.sample and GameTooltip then
      GameTooltip:SetOwner(self, "ANCHOR_BOTTOM", 0, -4)
      if self.first.item.link then GameTooltip:SetHyperlink(self.first.item.link) else GameTooltip:SetItemByID(self.first.item.id) end
      GameTooltip:AddLine(self.note and "Right-click: close." or "Right-click: not now.  Shift-click: never suggest this item.", C.dim[1], C.dim[2], C.dim[3], true)
      GameTooltip:Show()
    end
  end)
  f:SetScript("OnLeave", function(self)
    if not self.later:IsMouseOver() then self.later:SetAlpha(0) end
    if GameTooltip then GameTooltip:Hide() end
  end)
  f:SetScript("OnClick", function(self, button)
    if self.sample then return end
    if self.test or self.note then
      if button == "RightButton" then SG:HidePopup(true) elseif self.group then SG:ToggleAlertList() end
      return
    end
    if button == "RightButton" then SG:DismissPrompt()
    elseif self.group then SG:ToggleAlertList()
    elseif IsShiftKeyDown and IsShiftKeyDown() and self.first then SG:Ignore(tostring(self.first.item.id), true) end
  end)

  local function onUnlock(self, on)   -- a sample while moving, so there's something to see and drag
    if on and (not self:IsShown() or self.leaving) then
      stopMotion(); self.leaving = nil
      self.sample = true
      self.group, self.picked = nil, nil
      if self.list then self.list:Hide() end
      self.icon:SetTexture(134400)
      self.name:SetText("Situational Gear"); self.name:SetTextColor(C.text[1], C.text[2], C.text[3])
      self.sub:SetText("Alert position"); self.subTail:SetText(""); self.swap.text:SetText(""); self.swap:SetWidth(PAD); self.swap:Paint()
      self:SetAlpha(1)
      self:Show()
    elseif not on and self.sample then
      self.sample = nil
      self:Hide()
    end
  end
  S.Movable(f, "alert", function(self)
    self:SetPoint("CENTER", UIParent, "CENTER", SG.Style.FromPixels(DEFAULT_X), SG.Style.FromPixels(DEFAULT_Y))
  end, "Alert", { onUnlock = onUnlock })
end

------------------------------------------------------------------ motion: "Drop"
-- Arriving: fades in over 0.28 s while settling down 12 px over 0.48 s, so it glides the last few pixels.
-- Leaving: lifts 8 px and fades over 0.32 s. Driven per frame so the curves match the approved mockup
-- (WoW's own animation smoothing only has plain in / out curves).
local IN_FADE, IN_MOVE, IN_DROP = 0.28, 0.48, 12
local OUT_FADE, OUT_MOVE, OUT_LIFT, OUT_DELAY = 0.28, 0.32, 8, 0.04
local function outQuint(t) return 1 - (1 - t) ^ 5 end            -- the long soft settle
local function outCubic(t) return 1 - (1 - t) ^ 3 end
local function inOut(t) if t < 0.5 then return 4 * t * t * t end return 1 - ((-2 * t + 2) ^ 3) / 2 end
local function clamp(t) return t < 0 and 0 or (t > 1 and 1 or t) end

local motion = { }
local driver = CreateFrame("Frame", "SituationalGearAlertMotion")
driver:Hide()

-- Moves in whole screen pixels only. Textures can sit between pixels but text snaps to them, so during the
-- long soft settle (the last moments move less than a pixel) the text used to drop its last pixel on its own,
-- after the panel had already stopped. Whole-pixel steps keep panel and text moving together.
local function place(dy)
  local b = motion.base
  local px = SG.Style.FromPixels(1) / (f:GetScale() or 1)   -- one screen pixel in the alert's own units (Size)
  if px and px > 0 then dy = math.floor(dy / px + 0.5) * px end
  f:ClearAllPoints()
  f:SetPoint(b[1], b[2], b[3], b[4], b[5] + dy)
end

stopMotion = function()
  if motion.base then place(0) end
  motion.mode, motion.base, motion.done = nil, nil, nil
  driver:Hide()
end

local function startMotion(mode, done)
  stopMotion()
  local p, rel, rp, x, y = f:GetPoint(1)
  if not p then if done then done() end return end
  motion.base = { p, rel or UIParent, rp or p, x or 0, y or 0 }
  motion.mode, motion.t, motion.done = mode, 0, done
  if mode == "in" then place(IN_DROP) end   -- the very first frame already starts above its spot
  driver:Show()
end

driver:SetScript("OnUpdate", function(_, elapsed)
  if not motion.mode then driver:Hide(); return end
  motion.t = motion.t + (elapsed or 0)
  local t, alpha, dy, finished = motion.t
  if motion.mode == "in" then
    alpha = outCubic(clamp(t / IN_FADE))
    dy = IN_DROP * (1 - outQuint(clamp(t / IN_MOVE)))
    finished = t >= IN_MOVE
  else
    alpha = 1 - inOut(clamp((t - OUT_DELAY) / OUT_FADE))
    dy = OUT_LIFT * inOut(clamp(t / OUT_MOVE))
    finished = t >= math.max(OUT_MOVE, OUT_DELAY + OUT_FADE)
  end
  f:SetAlpha(alpha)
  place(dy)
  if finished then
    local done = motion.done
    stopMotion()
    if done then done() end
  end
end)

local function appear()
  f:SetAlpha(0)
  f:Show()
  startMotion("in", function() f:SetAlpha(1) end)
end

-- instant: no motion (entering combat)
local function leave(instant)
  if f.list then f.list:Hide() end
  f.picked = nil                               -- what was equipped from this group
  if instant or not f:IsShown() then
    stopMotion(); f:Hide(); f:SetAlpha(1); f.leaving = nil
    SG:Fire("ALERT_GONE")
    return
  end
  if f.leaving then return end
  f.leaving = true
  startMotion("out", function() f:Hide(); f:SetAlpha(1); f.leaving = nil; SG:Fire("ALERT_GONE") end)
end

------------------------------------------------------------------ public API (used by Swap.lua and Commands.lua)
------------------------------------------------------------------ the list of choices (several items with a bonus on)
-- Under the alert (above it when the alert sits near the bottom of the screen). One row per item: icon, name,
-- its bonus and slot, and Equip. Equipping one leaves the rest: SG works the choices out again afterwards.
-- Items with two slots to go in (rings, trinkets, a one-hander when you dual wield) show what you're wearing in
-- both instead of Equip: click the one to take off. SG's own pick is outlined; clicking the row picks that one.
local ROW, ROW_GAP, LIST_PAD = 56, 4, 4
local SLOT_BTN = 28
local PAIR_SLOTS = { TRINKET = { 13, 14 }, FINGER = { 11, 12 } }
local PAIR_CAPS = { TRINKET = { "Top", "Bottom" }, FINGER = { "Top", "Bottom" }, WEAPON = { "Main", "Off" } }
local PAIR_WHAT = { TRINKET = "trinket", FINGER = "ring", WEAPON = "hand" }

local function equipLocOf(id)
  if not id then return nil end
  local _, _, _, loc = C_Item.GetItemInfoInstant(id)
  return loc
end

-- the two slots an item could go in, or nil when it has one (a head, a cloak, a two-hander, a shield...)
local function pairOf(c)
  if not c or c.item.original then return nil end      -- "Put back" goes where it came from
  local it = c.item
  local g = it.group or (it.data and it.data.slot)
  if PAIR_SLOTS[g] then return PAIR_SLOTS[g], g end
  if g == "WEAPON" and (it.equipLoc or equipLocOf(it.id)) == "INVTYPE_WEAPON" then
    local off = equipLocOf(SG.Safe(GetInventoryItemID("player", 17)))
    if off == "INVTYPE_WEAPON" or off == "INVTYPE_WEAPONOFFHAND" then return { 16, 17 }, "WEAPON" end  -- you dual wield
  end
end

local function slotName(slot)
  local n = SG.SLOTNAME and SG.SLOTNAME[slot]
  return n and (n:sub(1, 1):upper() .. n:sub(2)) or ""
end

local function paintEquip(r, text, c)
  r.equip:SetText(text)
  r.equip:SetTextColor(c[1], c[2], c[3])
end

-- Picks stay in the list as "Equipped" (f.picked) while the rest can still be put on. A group alert stays up
-- until you close it (the x or right-click): equipping, the refresh each equip causes, even the bonus ending
-- don't take it away. Only combat (and a raid boss banner) hides it.
local function markPicked(c)
  f.picked = f.picked or {}
  for _, p in ipairs(f.picked) do if p.item.id == c.item.id then return end end
  f.picked[#f.picked + 1] = c
end

local function isPicked(id)
  for _, p in ipairs(f.picked or {}) do if p.item.id == id then return true end end
  return false
end

-- picked and still worn (a later pick for the same slot takes it off again): returns the slot it's in
local function isOn(c)
  if not isPicked(c.item.id) then return nil end
  if f.test then
    for _, p in ipairs(f.picked) do if p.item.id == c.item.id then return p.slot end end
  end
  for _, s in ipairs(pairOf(c) or { c.slot }) do
    if SG.Safe(GetInventoryItemID("player", s)) == c.item.id then return s end
  end
  return nil
end

-- gear you're wearing whose bonus is on, other than what's in the list (asked fresh each time: equipping from the
-- list can take one of them off). Tests leave your real gear out.
local function wornNow()
  if f.test or not SG.WornActive then return {} end
  local ok, worn = pcall(SG.WornActive, SG, f.sit)
  if not ok then return {} end
  local inList = {}
  for _, c in ipairs(f.choices or {}) do inList[c.item.id] = true end
  local out = {}
  for _, w in ipairs(worn) do if not inList[w.item.id] then out[#out + 1] = w end end
  return out
end

-- the group's second line: how many have a bonus, or how many of them you've put on; the third: where they are
local function groupSub()
  local choices, on = f.choices or {}, 0
  for _, c in ipairs(choices) do if isOn(c) then on = on + 1 end end
  local worn = wornNow()
  f.sub:SetText(on > 0 and string.format("%d of %d equipped", on, #choices)
    or string.format("%d items have a bonus %s", #choices + #worn, f.groupHere and "here" or "now"))
  if #worn > 0 then
    f.subTail:SetText(string.format("%d in your bags, %d already on", #choices, #worn))
  else
    local names = {}
    for _, c in ipairs(choices) do names[#names + 1] = itemName(c.item) end
    f.subTail:SetText(table.concat(names, ", "))
  end
  if f.mark and f.mark.more then f.mark.more:SetText(tostring(#choices + #worn)) end
end

local fillList

-- slot: where to put it (one of its two slots); nil: where SG would (c.slot)
local function equipChoice(r, slot)
  local c = r.choice
  if not c or r.done or f.sample or f.done then return end
  local slots = pairOf(c)
  if slots and not slot then slot = (c.slot == slots[1] or c.slot == slots[2]) and c.slot or slots[1] end  -- the row: SG's pick
  local pick = c
  if slot and slot ~= c.slot then              -- you chose the other one to take off
    local old = SG.Safe(GetInventoryItemID("player", slot))
    pick = { slot = slot, item = c.item, replaces = old, replacesLink = old and SG.Safe(GetInventoryItemLink("player", slot)),
             gain = c.gain, why = c.why, note = c.note }
  end
  if f.test then                               -- a test equips nothing
    markPicked(pick); r.hl:Hide(); groupSub(); fillList()
    return
  end
  if InCombatLockdown() then return end
  markPicked(pick)                             -- before the equip: the refresh it causes keeps the group open
  local function failed()
    for i, p in ipairs(f.picked or {}) do if p == pick then table.remove(f.picked, i); break end end
    if r.choice == c then r.failed = true; fillList() end
  end
  local tried = SG:ApplyRecommendation({ pick }, function(ok)
    if #ok > 0 then
      r.hl:Hide()
      if f.group then groupSub(); fillList() end
    else
      failed()
    end
  end)
  if tried == 0 then failed() end
end

local function slotTooltip(b)   -- the worn item, and what clicking does
  local r = b.row
  local c, id = r.choice, SG.Safe(GetInventoryItemID("player", b.slot))
  if not (c and GameTooltip) then return end
  GameTooltip:SetOwner(b, "ANCHOR_RIGHT", 4, 0)
  if id then
    local link = SG.Safe(GetInventoryItemLink("player", b.slot))
    if link then GameTooltip:SetHyperlink(link) else GameTooltip:SetItemByID(id) end
  else
    GameTooltip:AddLine("Empty", C.text[1], C.text[2], C.text[3])
  end
  if r.done then
    GameTooltip:AddLine(id == c.item.id and "Equipped here." or "", C.green[1], C.green[2], C.green[3], true)
  else
    GameTooltip:AddLine(string.format("Click to put %s here%s.", itemName(c.item), id and " instead" or ""), C.beige[1], C.beige[2], C.beige[3], true)
  end
  GameTooltip:Show()
end

-- one of a row's two worn-item buttons. The row supplies .choice, .done, .onSlot(slot) and .repaint()
-- (the alert's list here, the raid button's list in RaidUI.lua).
local function slotButton(r, size)
  local b = CreateFrame("Button", nil, r)
  b.row = r
  b:SetSize(size or SLOT_BTN, size or SLOT_BTN)
  b.bg = S.Fill(b, 1, 1, 1, 0.04, "BACKGROUND")
  b.icon = b:CreateTexture(nil, "ARTWORK")
  b.icon:SetPoint("TOPLEFT", 1, -1); b.icon:SetPoint("BOTTOMRIGHT", -1, 1)
  b.icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
  b.edge = S.Border(b, C.beige[1], C.beige[2], C.beige[3], 1, "OVERLAY")
  b.cap = S.Text(b, 12, C.sub, true)
  b.cap:SetPoint("TOP", b, "BOTTOM", 0, -2)
  b:RegisterForClicks("LeftButtonUp")
  b:SetScript("OnEnter", function(self)
    if not self.row.done then self.edge:Show(); self.edge:SetColor(C.beige[1], C.beige[2], C.beige[3], 1); self.icon:SetAlpha(1) end
    slotTooltip(self)
  end)
  b:SetScript("OnLeave", function(self) if GameTooltip then GameTooltip:Hide() end; if self.row.repaint then self.row.repaint() end end)
  b:SetScript("OnClick", function(self) if not self.row.done and self.row.onSlot then self.row.onSlot(self.slot) end end)
  return b
end

-- the two worn-item buttons on a row: what's in each slot, SG's pick outlined, where it went green
-- on: the slot it's worn in (nil: not on)
local function paintSlots(r, c, slots, g, on)
  for i, b in ipairs(r.slots) do
    local s = slots[i]
    b.slot = s
    local id = SG.Safe(GetInventoryItemID("player", s))
    if on == s then id = c.item.id end          -- (a test equips nothing: show it there anyway)
    b.icon:SetTexture(id and iconOf(id) or nil)
    b.icon:SetShown(id ~= nil)
    b.cap:SetText(PAIR_CAPS[g][i])
    if on == s then
      b.edge:Show(); b.edge:SetColor(C.green[1], C.green[2], C.green[3], 1); b.icon:SetAlpha(1)
      b.cap:SetTextColor(C.green[1], C.green[2], C.green[3])
    elseif on then
      b.edge:Hide(); b.icon:SetAlpha(0.35); b.cap:SetTextColor(C.dim[1], C.dim[2], C.dim[3])
    else
      local auto = s == c.slot
      if auto then b.edge:Show(); b.edge:SetColor(C.beige[1], C.beige[2], C.beige[3], 0.7) else b.edge:Hide() end
      b.icon:SetAlpha(auto and 1 or 0.6)
      b.cap:SetTextColor(C.sub[1], C.sub[2], C.sub[3])
    end
    b:Show()
  end
end

local function listRow(i)
  local l = f.list
  if l.rows[i] then return l.rows[i] end
  local r = CreateFrame("Button", nil, l)
  r:SetHeight(ROW)                             -- placed by fillList (the sections move rows down)
  r:RegisterForClicks("LeftButtonUp")
  r.bg = S.Fill(r, 1, 1, 1, 0.03, "BACKGROUND")
  r.hl = S.Fill(r, 1, 1, 1, 0.05, "BORDER"); r.hl:Hide()
  r.icon = r:CreateTexture(nil, "ARTWORK")
  r.icon:SetSize(32, 32)
  r.icon:SetPoint("LEFT", 8, 0)
  r.icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
  r.wornEdge = CreateFrame("Frame", nil, r)    -- a green frame round the icon of gear you're wearing
  r.wornEdge:SetPoint("TOPLEFT", r.icon, "TOPLEFT", -1, 1); r.wornEdge:SetPoint("BOTTOMRIGHT", r.icon, "BOTTOMRIGHT", 1, -1)
  S.Border(r.wornEdge, C.green[1], C.green[2], C.green[3], 1, "OVERLAY")
  r.wornEdge:Hide()
  r.equip = S.Text(r, 14, C.beige, true)
  r.equip:SetPoint("RIGHT", -PAD, 0)
  r.equip:SetJustifyH("RIGHT")
  r.slots = { slotButton(r), slotButton(r) }   -- [top][bottom] at the right, 12 apart, nudged up for their captions
  r.onSlot = function(slot) equipChoice(r, slot) end
  r.repaint = function() fillList() end
  r.slots[2]:SetPoint("RIGHT", -PAD, 6)
  r.slots[1]:SetPoint("RIGHT", r.slots[2], "LEFT", -12, 0)
  r.name = S.Text(r, 14, C.text, true)
  r.name:SetPoint("TOPLEFT", r.icon, "TOPRIGHT", 12, 1)
  r.sub = S.Text(r, 13, C.sub, true)
  r.sub:SetPoint("BOTTOMLEFT", r.icon, "BOTTOMRIGHT", 12, -1)
  r:SetScript("OnEnter", function(self)
    if self.worn then                          -- gear you're wearing: its tooltip, nothing to click
      local it = self.worn.item
      if GameTooltip then
        GameTooltip:SetOwner(self, "ANCHOR_RIGHT", 4, 0)
        if it.link then GameTooltip:SetHyperlink(it.link) else GameTooltip:SetItemByID(it.id) end
        GameTooltip:AddLine("You're wearing it, and its bonus is on.", C.green[1], C.green[2], C.green[3], true)
        GameTooltip:Show()
      end
      return
    end
    if not self.done then self.hl:Show() end
    local it = self.choice and self.choice.item
    if it and GameTooltip then
      GameTooltip:SetOwner(self, "ANCHOR_RIGHT", 4, 0)
      if it.link then GameTooltip:SetHyperlink(it.link) else GameTooltip:SetItemByID(it.id) end
      local _, g = pairOf(self.choice)
      GameTooltip:AddLine(g and string.format("Click a %s on the right to choose which comes off, or here for the outlined one.", PAIR_WHAT[g])
        or "Click to equip it.", C.dim[1], C.dim[2], C.dim[3], true)
      GameTooltip:Show()
    end
  end)
  r:SetScript("OnLeave", function(self) self.hl:Hide(); if GameTooltip then GameTooltip:Hide() end end)
  r:SetScript("OnClick", function(self) if not self.worn then equipChoice(self) end end)
  l.rows[i] = r
  return r
end

local HEAD_H = 22                              -- a section heading ("In your bags", "Already on")
local function heading(i)
  local l = f.list
  l.heads = l.heads or {}
  if not l.heads[i] then l.heads[i] = S.Text(l, 12, C.sub, true) end
  return l.heads[i]
end

function fillList()
  local l, choices = f.list, f.choices or {}
  local worn = wornNow()
  local sections = #worn > 0
  local y = LIST_PAD
  local function place(r)
    r:ClearAllPoints()
    r:SetPoint("TOPLEFT", LIST_PAD, -y); r:SetPoint("RIGHT", -LIST_PAD, 0)
    y = y + ROW + ROW_GAP
  end
  local function head(i, text)
    local h = heading(i)
    h:SetText(text); h:ClearAllPoints(); h:SetPoint("TOPLEFT", LIST_PAD + 8, -(y + 6)); h:Show()
    y = y + HEAD_H
  end
  if sections then head(1, "In your bags") elseif l.heads then for _, h in ipairs(l.heads) do h:Hide() end end
  for i, c in ipairs(choices) do
    local r = listRow(i)
    place(r)
    r.worn = nil; r.wornEdge:Hide(); r.bg:SetColorTexture(1, 1, 1, 0.03)
    if r.choice ~= c or (r.choice and r.choice.item.id ~= c.item.id) then r.done, r.failed = nil, nil end
    local on = isOn(c)
    r.done = on and true or nil
    r.choice = c
    r.icon:SetTexture(iconOf(c.item.id))
    r.name:SetText(itemName(c.item))
    r.name:SetTextColor(S.QualityColor(qualityOf(c.item)))
    local slots, g = pairOf(c)
    local right = slots and r.slots[1] or r.equip
    r.name:SetPoint("RIGHT", right, "LEFT", -12, 0)
    r.sub:SetPoint("RIGHT", right, "LEFT", -12, 0)
    local why = c.item.original and "Your usual item, bonus over" or ((c.why and c.why[1]) or "Bonus active")
    if slots then
      r.equip:Hide()
      paintSlots(r, c, slots, g, on)
      if on then
        r.sub:SetText(string.format("Equipped · %s", slotName(on))); r.sub:SetTextColor(C.green[1], C.green[2], C.green[3])
      elseif r.failed then
        r.sub:SetText("Can't equip"); r.sub:SetTextColor(C.red[1], C.red[2], C.red[3])
      else
        r.sub:SetText(why:sub(1, 1):upper() .. why:sub(2)); r.sub:SetTextColor(C.sub[1], C.sub[2], C.sub[3])
      end
    else
      for _, b in ipairs(r.slots) do b:Hide() end
      r.equip:Show()
      r.sub:SetText(why:sub(1, 1):upper() .. why:sub(2) .. " · " .. slotName(c.slot)); r.sub:SetTextColor(C.sub[1], C.sub[2], C.sub[3])
      if on then paintEquip(r, "Equipped", C.green)
      elseif r.failed then paintEquip(r, "Can't equip", C.red)
      else paintEquip(r, c.item.original and "Put back" or "Equip", C.beige) end
    end
    r:Show()
  end
  -- what you're wearing whose bonus is on: shown, not clickable
  if sections then
    y = y - ROW_GAP + 4
    head(2, "Already on")
  end
  for j, w in ipairs(worn) do
    local r = listRow(#choices + j)
    place(r)
    r.choice, r.done, r.failed, r.worn = nil, true, nil, w
    r.hl:Hide()
    r.bg:SetColorTexture(155 / 255, 210 / 255, 127 / 255, 0.06)
    r.wornEdge:Show()
    r.icon:SetTexture(iconOf(w.item.id))
    r.name:SetText(itemName(w.item))
    r.name:SetTextColor(S.QualityColor(qualityOf(w.item)))
    for _, b in ipairs(r.slots) do b:Hide() end
    r.equip:Show()
    r.name:SetPoint("RIGHT", r.equip, "LEFT", -12, 0)
    r.sub:SetPoint("RIGHT", r.equip, "LEFT", -12, 0)
    local why = (w.why and w.why[1]) or "Bonus active"
    r.sub:SetText(why:sub(1, 1):upper() .. why:sub(2) .. " · " .. slotName(w.slot)); r.sub:SetTextColor(C.sub[1], C.sub[2], C.sub[3])
    paintEquip(r, "Equipped", C.green)
    r:Show()
  end
  local n = #choices + #worn
  for i = n + 1, #l.rows do l.rows[i]:Hide(); l.rows[i].choice, l.rows[i].done, l.rows[i].worn = nil, nil, nil end
  local h = y - ROW_GAP + LIST_PAD
  l:SetHeight(h)
  -- right under the alert (no gap, one piece with it), or right above it when there's no room below
  l:ClearAllPoints()
  local bottom = f:GetBottom()                 -- in the alert's own units, like h
  local below = not (type(bottom) == "number" and bottom - h < 0)
  if below then l:SetPoint("TOPLEFT", f, "BOTTOMLEFT", 0, 0) else l:SetPoint("BOTTOMLEFT", f, "TOPLEFT", 0, 0) end
  l.edge[1]:SetShown(not below); l.edge[2]:SetShown(below)
end

local function buildList()
  local l = CreateFrame("Frame", nil, f)       -- a child of the alert: it moves, fades and scales with it
  l:SetWidth(W)
  l:EnableMouse(true)
  S.Fill(l, 8 / 255, 6 / 255, 5 / 255, 0.94)
  l.edge = S.Border(l, 1, 1, 1, 0.06)          -- [1] top, [2] bottom: the side touching the alert is left off
  l.rows = {}
  l:Hide()
  -- Choose stays lit while its list is open
  l:SetScript("OnShow", function() f.swap:Paint() end)
  l:SetScript("OnHide", function() f.swap:Paint() end)
  f.list = l
end

-- shared with the raid button's list (RaidUI.lua): which two slots an item fits, and the worn-item buttons
SG.SlotPair = { slots = pairOf, button = slotButton, paint = paintSlots }

function SG:ToggleAlertList()
  if not f or not f.group or f.sample then return end
  if not f.list then buildList() end
  if f.list:IsShown() then f.list:Hide(); f.swap:Paint(); return end
  if GameTooltip then GameTooltip:Hide() end
  fillList()
  f.list:Show()
  f.swap:Paint()
end

function SG:AlertListShown() return f and f.list and f.list:IsShown() and f:IsShown() and true or false end

-- what the choices are about: "Forest & Grassland" (or two labels), and "here" when it's all biomes
local function groupTitle(choices, sit)
  local labels, seen, here = {}, {}, true
  for _, c in ipairs(choices) do
    local label = c.item.original and "Put back" or reasonOf(c, sit)
    if not seen[label] then seen[label] = true; labels[#labels + 1] = label end
  end
  if sit and ((sit.types and next(sit.types)) or (sit.fams and next(sit.fams))) then here = false end
  return table.concat(labels, " · ", 1, math.min(#labels, 2)), here
end

function SG:ShowPopup(recs)
  if not f then build() end
  local list = recs and recs.list or {}
  local choices = recs and recs.choices or list
  local first = list[1] or choices[1]
  if not first then SG:HidePopup(); return end
  local wasShown = f:IsShown() and not f.sample and not f.leaving
  if f.sample then stopMotion(); f:Hide() end
  -- a group alert keeps its rows while it's up (picked ones say Equipped), with the newest offer for each item
  if wasShown and f.group then
    local merged, seen = {}, {}
    local function add(c) if not seen[c.item.id] then seen[c.item.id] = true; merged[#merged + 1] = c end end
    local fresh = {}
    for _, c in ipairs(choices) do fresh[c.item.id] = c end
    for _, c in ipairs(f.choices or {}) do
      if isOn(c) then add(c) else add(fresh[c.item.id] or c) end
    end
    for _, c in ipairs(choices) do add(c) end
    choices = merged
  else
    f.picked = nil
  end
  f.sample, f.done, f.first, f.test = nil, nil, first, recs.test
  SG._clearNote()
  if SG._hideRaidBanner then SG._hideRaidBanner() end   -- a bonus that is on goes before the raid boss banner

  f.icon:SetTexture(iconOf(first.item.id))
  f.sit = recs.situation
  f.choices = choices                          -- (wornNow leaves these out)
  local worn = wornNow()
  -- several items, or one plus gear you're wearing whose bonus is on too: a group, with the worn ones under "Already on"
  f.group = (#choices > 1 or (#worn > 0 and not first.item.original)) or nil
  f.choices = f.group and choices or nil
  if f.group then
    local all = {}
    for _, c in ipairs(choices) do all[#all + 1] = c end
    for _, w in ipairs(worn) do all[#all + 1] = w end
    local title, here = groupTitle(all, recs.situation)
    f.name:SetText(title)
    f.name:SetTextColor(C.text[1], C.text[2], C.text[3])
    f.groupHere = here
    f.mark:Show()
    groupSub()
    f.swap.text:SetText("Choose")
    if f.list and f.list:IsShown() then fillList() end
  else
    if f.list then f.list:Hide() end
    f.name:SetText(itemName(first.item))
    f.name:SetTextColor(S.QualityColor(qualityOf(first.item)))
    local label, extra = reasonOf(first, recs.situation)
    f.sub:SetText(label)
    f.subTail:SetText(extra or "bonus active")
    f.swap.text:SetText("Equip")
  end
  f.swap.text:SetTextColor(C.beige[1], C.beige[2], C.beige[3])
  f.swap:SetWidth(math.floor((f.swap.text:GetStringWidth() or 32) + PAD * 2 + 0.5))
  f.swap:Paint()

  if not wasShown and SG.db.sound and PlaySound then   -- one soft ping, only when it first appears
    pcall(PlaySound, (SOUNDKIT and SOUNDKIT.TELL_MESSAGE) or 3081)
  end
  if wasShown then return end                 -- already up: just the new content, no second entrance
  if f.leaving then stopMotion(); f.leaving = nil end
  appear()
end

-- after Equip: a moment of green "Equipped" before it goes away (Swap.lua calls this once the swap is verified)
function SG:PopupResult(ok)
  if not f or not f:IsShown() or f.sample then return end
  if #ok == 0 then f.done = nil; leave(); return end
  f.done = true
  f.swap.text:SetText("Equipped")
  f.swap.text:SetTextColor(C.green[1], C.green[2], C.green[3])
  f.swap:SetWidth(math.floor((f.swap.text:GetStringWidth() or 48) + PAD * 2 + 0.5))
  f.swap:Paint()
  if f.swapFade then f.swapFade:Stop(); f.swapFade:Play() end
  if f.flashAnim then f.flashAnim:Stop(); f.flashAnim:Play() end
  C_Timer.After(1.6, function() if f.done then f.done, f.test = nil, nil; leave() end end)
end

-- force: close it even while it shows "Equipped" or a test. instant: no motion (entering combat).
-- byUser: you closed it (the x, right-click): the only thing that closes a group alert, apart from force.
function SG:HidePopup(force, instant, byUser)
  if not f or f.sample then return end
  if (f.done or f.test or f.note) and not force then return end   -- "Equipped", tests and notes close themselves
  if not force and not byUser and f.group and f:IsShown() and not f.leaving then return end   -- a group waits for the x
  f.done, f.test = nil, nil
  SG._clearNote()
  leave(instant)
end

function SG:PopupShown() return f and f:IsShown() and not f.sample and not f.done and not f.leaving and true or false end

function SG:ResetPopupPosition()
  if SG.db then SG.db.popupPos = nil end   -- where 1.0.0-rc3 and older saved it
  if not f then build() end
  return S.ResetPos(f)
end

------------------------------------------------------------------ notes: what an automatic swap did
-- After Swap mode changes gear (or puts your usual item back, or can't), the alert frame shows a short note
-- in the same spot: what went on, what came off, and Undo. It leaves on its own after NOTE_TIME seconds.
-- note = { kind = "swap" | "back" | "fail", items = { item, ... }, removed = { item, ... },
--          label = "Haunted", reason = "bags full", undo = function() ... end (optional) }
local NOTE_TIME = 6
local noteDriver = CreateFrame("Frame", "SituationalGearNoteTimer")
noteDriver:Hide()
noteDriver:SetScript("OnUpdate", function(_, elapsed)
  if not f or not f.note or f.done then noteDriver:Hide(); return end
  if not f:IsMouseOver() then f.noteLeft = f.noteLeft - (elapsed or 0) end   -- hovering pauses it
  local w = f.panel:GetWidth() or 0
  f.timer:SetWidth(math.max(0.01, w * math.max(0, f.noteLeft) / NOTE_TIME))
  if f.noteLeft <= 0 then
    noteDriver:Hide()
    f.note = nil
    SG._clearNote()
    leave()
  end
end)

function SG._clearNote()
  if not f then return end
  f.note = nil
  noteDriver:Hide()
  f.mark:Hide(); f.mark.more:SetText(""); f.mark.glyph:Hide()
  f.timer:Hide()
  f.icon:SetDesaturated(false); f.icon:SetVertexColor(1, 1, 1)
end

local function names(list)
  local out = {}
  for _, it in ipairs(list or {}) do out[#out + 1] = itemName(it) end
  return table.concat(out, ", ")
end

local MARK = { swap = { "CHECK", "green" }, back = { "UNDO", "text" }, fail = { "CROSS", "red" } }

function SG:ShowNote(note)
  if not note or not note.items or not note.items[1] then return end
  local mode = SG.db.notes or "all"
  if mode == "off" or (mode == "problems" and note.kind ~= "fail") then return false end
  if not f then build() end
  if f.sample then return end
  if f.leaving then stopMotion(); f.leaving = nil; f:Hide() end
  local wasShown = f:IsShown()
  f.done, f.first, f.group, f.choices, f.picked = nil, { item = note.items[1] }, nil, nil, nil
  if f.list then f.list:Hide() end
  SG._clearNote()
  if SG._hideRaidBanner then SG._hideRaidBanner() end   -- the note takes the alert's spot
  f.note, f.test = note, note.test

  local first, n = note.items[1], #note.items
  f.icon:SetTexture(iconOf(first.id))
  local label = note.label
  if note.kind == "fail" then
    f.name:SetText(itemName(first)); f.name:SetTextColor(S.QualityColor(qualityOf(first)))
    f.sub:SetText("Not swapped, |cffd9746a" .. (note.reason or "the game refused it") .. "|r")
    f.subTail:SetText(note.retry or "")
    f.icon:SetDesaturated(true); f.icon:SetVertexColor(0.6, 0.6, 0.6)
  elseif n > 1 then
    f.name:SetText(string.format(note.kind == "back" and "Put back %d items" or "Swapped in %d items", n))
    f.name:SetTextColor(C.text[1], C.text[2], C.text[3])
    if note.kind == "back" then f.sub:SetText(label and ("Left " .. label) or "Bonus over")
    else f.sub:SetText("For " .. (label or "this bonus")) end
    f.subTail:SetText(names(note.items))
  else
    f.name:SetText(itemName(first)); f.name:SetTextColor(S.QualityColor(qualityOf(first)))
    if note.kind == "back" then f.sub:SetText(label and ("Put back, left " .. label) or "Put back, bonus over")
    else f.sub:SetText("Swapped in for " .. (label or "this bonus")) end
    local off = names(note.removed)
    f.subTail:SetText(off ~= "" and ("Took off " .. off) or "")
  end

  if n > 1 and note.kind ~= "fail" then
    f.mark.more:SetText("+" .. (n - 1))
  else
    local m = MARK[note.kind] or MARK.swap
    S.SetGlyph(f.mark.glyph, m[1], false, C[m[2]])
  end
  f.mark:Show()

  f.swap.text:SetText(note.undo and "Undo" or "")
  f.swap.text:SetTextColor(C.beige[1], C.beige[2], C.beige[3])
  f.swap:SetWidth(note.undo and math.floor((f.swap.text:GetStringWidth() or 28) + PAD * 2 + 0.5) or PAD)
  f.swap:Paint()

  f.noteLeft = NOTE_TIME
  f.timer:SetWidth(f.panel:GetWidth() or 250)
  f.timer:Show()
  noteDriver:Show()
  if not wasShown then appear() end
  return true
end

-- Undo on a note: put things back the way they were, then a moment of green "Undone"
function SG:UndoNote()
  local note = f and f.note
  if not note or not note.undo or f.done then return end
  local function result(ok)
    if not f or f.note ~= note then return end
    noteDriver:Hide(); f.timer:Hide()
    f.done = true
    f.swap.text:SetText(ok and "Undone" or "Can't undo")
    local c = ok and C.green or C.red
    f.swap.text:SetTextColor(c[1], c[2], c[3])
    f.swap:SetWidth(math.floor((f.swap.text:GetStringWidth() or 48) + PAD * 2 + 0.5))
    f.swap:Paint()
    if f.swapFade then f.swapFade:Stop(); f.swapFade:Play() end
    C_Timer.After(1.6, function() if f.note == note then f.done = nil; SG._clearNote(); leave() end end)
  end
  if note.test then result(true); return end
  note.undo(result)
end

function SG:NoteShown() return f and f.note and f:IsShown() and not f.leaving and true or false end

-- the normal alert, a note, "Equipped" or the frame-moving sample is up: the raid boss banner waits (RaidUI.lua)
function SG:AlertBusy() return f and f:IsShown() and not f.leaving and true or false end

------------------------------------------------------------------ test alerts
-- Shows what the alert looks like with real item data, one biome after another (yours first).
-- Equip only shows the "Equipped" result: nothing is equipped. Items from your bags are used when you have them.
local testN = 0
local byBiome
local function itemsFor(key)
  if not byBiome then
    byBiome = {}
    for id, d in pairs(SG.Items) do
      for _, k in ipairs(S.ItemBiomes(d)) do
        byBiome[k] = byBiome[k] or {}
        table.insert(byBiome[k], id)
      end
    end
    for _, list in pairs(byBiome) do
      table.sort(list, function(a, b)
        local da, db = SG.Items[a], SG.Items[b]
        if (da.q or 0) ~= (db.q or 0) then return (da.q or 0) > (db.q or 0) end
        if (da.ilvl or 0) ~= (db.ilvl or 0) then return (da.ilvl or 0) > (db.ilvl or 0) end
        return a < b
      end)
    end
  end
  local mine, out = {}, {}
  for _, it in ipairs(SG.inv and SG.inv.list or {}) do
    for _, k in ipairs(S.ItemBiomes(it.data)) do if k == key and not mine[it.id] then mine[it.id] = true; out[#out + 1] = it.id end end
  end
  for _, id in ipairs(byBiome[key] or {}) do if not mine[id] then out[#out + 1] = id end end
  return out
end

function SG:TestAlert()
  local order, cur = {}, S.CurrentBiome()
  if cur then order[1] = cur end
  for _, k in ipairs(S.BIOME_ORDER) do if k ~= cur and #itemsFor(k) > 0 then order[#order + 1] = k end end
  if #order == 0 then return end
  testN = testN + 1
  local key = order[(testN - 1) % #order + 1]
  local ids = itemsFor(key)
  local list = {}
  for i = 1, (testN % 3 == 0 and math.min(2, #ids) or 1) do       -- every third test shows a group of two
    local id = ids[i]
    local d = SG.Items[id] or {}
    list[#list + 1] = { slot = 0, item = { id = id, name = d.n, data = d }, why = {} }
  end
  if #list == 0 then return end
  SG:ShowPopup({ list = list, situation = { conds = { [key] = true }, types = {} }, test = true })
  return key, list[1].item.id
end

-- One of each note in turn (swap, two at once, put back, failed), with real items. Nothing is equipped.
local noteN = 0
local NOTE_KINDS = { "swap", "two", "back", "fail" }
function SG:TestNote()
  local key = S.CurrentBiome()
  if not key or #itemsFor(key) == 0 then
    for _, k in ipairs(S.BIOME_ORDER) do if #itemsFor(k) > 1 then key = k; break end end
  end
  local ids = itemsFor(key or "")
  if #ids == 0 then return end
  noteN = noteN + 1
  local kind = NOTE_KINDS[(noteN - 1) % #NOTE_KINDS + 1]
  if kind == "two" and #ids < 2 then          -- needs two items from one biome
    for _, k in ipairs(S.BIOME_ORDER) do if #itemsFor(k) > 1 then key, ids = k, itemsFor(k); break end end
  end
  local function item(id) local d = SG.Items[id] or {}; return { id = id, name = d.n, data = d } end
  -- what you'd normally wear there: whatever is in that slot now
  local function usual(id)
    local d = SG.Items[id] or {}
    local slot = ({ TRINKET = 13, FINGER = 11, NECK = 2, HEAD = 1, SHOULDER = 3, BACK = 15, CHEST = 5, WRIST = 9,
                    HANDS = 10, WAIST = 6, LEGS = 7, FEET = 8, WEAPON = 16, RANGED = 18 })[d.slot or ""]
    local cur = slot and SG.Safe(GetInventoryItemID("player", slot))
    if cur and cur ~= id then return { id = cur, link = SG.Safe(GetInventoryItemLink("player", slot)) } end
    return { id = 0, name = "your usual item" }
  end
  local note = { kind = kind, label = S.BiomeLabel(key), test = true, undo = function() end }
  if kind == "swap" then note.items, note.removed = { item(ids[1]) }, { usual(ids[1]) }
  elseif kind == "two" then
    note.kind = "swap"
    note.items = { item(ids[1]), ids[2] and item(ids[2]) or nil }
    note.removed = { usual(ids[1]) }
  elseif kind == "back" then note.items, note.removed = { usual(ids[1]) }, { item(ids[1]) }
  else
    note.items, note.undo = { item(ids[1]) }, nil
    note.reason, note.retry = "combat started", "Tries again after combat"
  end
  local mode = SG.db.notes
  SG.db.notes = "all"          -- a test always shows, whatever the setting
  SG:ShowNote(note)
  SG.db.notes = mode
  return kind
end

-- built at load (hidden), so "Move frames" can show it before the first real alert
SG:Listen("LOADED", function() if not f then build() end end)
-- the pixel size is only final once the UI scale is set: place the default again then (a saved spot wins)
SG:On("PLAYER_ENTERING_WORLD", function()
  if f and not (SG.db.pos and SG.db.pos.alert) and not f.leaving and not SG:Unlocked() then S.ResetPos(f) end
end)
