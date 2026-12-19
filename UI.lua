-- UI: the one alert. A bar beside the screen centre: item icon, its name, which bonus is on, and Equip.
-- Shown only out of combat, only when something changed. Click Equip, right-click (or the x) for "not now",
-- shift-click to never suggest that item again. Drag it anywhere while frames are unlocked (/sg > Display).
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
-- size: 360x64. A 64 icon, then the panel 4 to its right: text 12 in from its edge, three lines (16 / 14 / 13)
local W, H, GAP, PAD = 360, 64, 4, 12
SG.ALERT_SIZE = { w = W, h = H, gap = GAP, pad = PAD }   -- the raid banner and pull prompt match it (RaidUI.lua)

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
  local iconFrame = CreateFrame("Frame", nil, f)
  iconFrame:SetAllPoints(f.icon)
  S.Border(iconFrame, 0, 0, 0, 1, "OVERLAY")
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
  f.swap.hl = S.Fill(f.swap, 1, 1, 1, 0.05, "BORDER"); f.swap.hl:Hide()
  -- the x shows while the mouse is anywhere on the alert, Equip included (it takes the mouse from the alert)
  f.swap:SetScript("OnEnter", function(self) if not f.done then self.hl:Show() end f.later:SetAlpha(1) end)
  f.swap:SetScript("OnLeave", function(self) self.hl:Hide(); if not f:IsMouseOver() then f.later:SetAlpha(0) end end)
  f.swap:SetScript("OnClick", function()
    if f.done or f.sample then return end
    if f.note then SG:UndoNote(); return end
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
    if self.first and not self.sample and GameTooltip then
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
    if self.test or self.note then if button == "RightButton" then SG:HidePopup(true) end return end
    if button == "RightButton" then SG:DismissPrompt()
    elseif IsShiftKeyDown and IsShiftKeyDown() and self.first then SG:Ignore(tostring(self.first.item.id), true) end
  end)

  local function onUnlock(self, on)   -- a sample while moving, so there's something to see and drag
    if on and (not self:IsShown() or self.leaving) then
      stopMotion(); self.leaving = nil
      self.sample = true
      self.icon:SetTexture(134400)
      self.name:SetText("Situational Gear"); self.name:SetTextColor(C.text[1], C.text[2], C.text[3])
      self.sub:SetText("Alert position"); self.subTail:SetText(""); self.swap.text:SetText(""); self.swap:SetWidth(PAD)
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
function SG:ShowPopup(recs)
  if not f then build() end
  local list = recs and recs.list or {}
  local first = list[1]
  if not first then SG:HidePopup(); return end
  local wasShown = f:IsShown() and not f.sample and not f.leaving
  if f.sample then stopMotion(); f:Hide() end
  f.sample, f.done, f.first, f.test = nil, nil, first, recs.test
  SG._clearNote()
  if SG._hideRaidBanner then SG._hideRaidBanner() end   -- a bonus that is on goes before the raid boss banner

  f.icon:SetTexture(iconOf(first.item.id))
  f.name:SetText(itemName(first.item))
  f.name:SetTextColor(S.QualityColor(qualityOf(first.item)))

  local label, extra = reasonOf(first, recs.situation)
  local tail = extra or "bonus active"
  if #list > 1 then tail = tail .. string.format(" · +%d more", #list - 1) end
  f.sub:SetText(label)
  f.subTail:SetText(tail)

  f.swap.text:SetText(#list > 1 and "Equip all" or "Equip")
  f.swap.text:SetTextColor(C.beige[1], C.beige[2], C.beige[3])
  f.swap:SetWidth(math.floor((f.swap.text:GetStringWidth() or 32) + PAD * 2 + 0.5))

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
  f.swap.hl:Hide()
  if f.swapFade then f.swapFade:Stop(); f.swapFade:Play() end
  if f.flashAnim then f.flashAnim:Stop(); f.flashAnim:Play() end
  C_Timer.After(1.6, function() if f.done then f.done, f.test = nil, nil; leave() end end)
end

-- force: close it even while it shows "Equipped" or a test. instant: no motion (entering combat)
function SG:HidePopup(force, instant)
  if not f or f.sample then return end
  if (f.done or f.test or f.note) and not force then return end   -- "Equipped", tests and notes close themselves
  f.done, f.test = nil, nil
  SG._clearNote()
  leave(instant)
end

function SG:PopupShown() return f and f:IsShown() and not f.sample and not f.done and not f.leaving and true or false end

function SG:ResetPopupPosition()
  if SG.db then SG.db.popupPos = nil end   -- where 1.0.0-rc3 and older saved it
  if not f then build() end
  S.ResetPos(f)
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
  f.done, f.first = nil, { item = note.items[1] }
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
    f.swap.hl:Hide()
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
  for i = 1, (testN % 3 == 0 and math.min(2, #ids) or 1) do       -- every third test shows "+1 more"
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
