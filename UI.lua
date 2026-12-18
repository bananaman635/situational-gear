-- UI: the one alert. A slim bar at the top of the screen: item icon, its name, which bonus is on, and Equip.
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

-- what to say under the name: the biome (or creature type) whose bonus is on
local function reasonOf(rec, sit)
  local d = rec.item.data or SG.Items[rec.item.id]
  if rec.item.original then return "Bonus over,", "put your usual item back" end
  for _, k in ipairs(S.ItemBiomes(d)) do
    if sit and sit.conds and sit.conds[k] then return S.BiomeLabel(k) end
  end
  for _, m in ipairs(d and d.mob or {}) do
    for _, id in ipairs(m.c or {}) do
      if sit and sit.types and sit.types[id] then
        local t = SG.CreatureTypes[id] or "Boss"
        return t:sub(1, 1):upper() .. t:sub(2):lower()
      end
    end
  end
  return "Bonus"
end
SG._alertReason = reasonOf

------------------------------------------------------------------ the frame
-- default spot: the alert's centre 382 px right of and 7 px below the screen centre (EllesmereUI's coordinates)
local DEFAULT_X, DEFAULT_Y = 382, -7

local function build()
  f = CreateFrame("Button", "SituationalGearPopup", UIParent)
  f:SetSize(300, 48)
  f:SetFrameStrata("MEDIUM")
  f:RegisterForClicks("LeftButtonUp", "RightButtonUp")
  f:Hide()

  f.icon = f:CreateTexture(nil, "ARTWORK")
  f.icon:SetSize(48, 48)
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

  f.panel = CreateFrame("Frame", nil, f)
  f.panel:SetPoint("TOPLEFT", f.icon, "TOPRIGHT", 2, 0)
  f.panel:SetPoint("BOTTOMRIGHT")
  S.Fill(f.panel, 8 / 255, 6 / 255, 5 / 255, 0.88)

  -- Equip (text button on the right)
  f.swap = CreateFrame("Button", nil, f.panel)
  f.swap:SetPoint("TOPRIGHT", 0, 0)
  f.swap:SetPoint("BOTTOMRIGHT", 0, 0)
  f.swap.text = S.Text(f.swap, 11, C.beige, true)
  f.swap.text:SetPoint("RIGHT", -8, 0)
  -- "Equipped" fades in where "Equip" was
  f.swapFade = f.swap.text:CreateAnimationGroup()
  local fin = f.swapFade:CreateAnimation("Alpha")
  fin:SetFromAlpha(0); fin:SetToAlpha(1); fin:SetDuration(0.32); fin:SetSmoothing("OUT")
  f.swap.hl = S.Fill(f.swap, 1, 1, 1, 0.05, "BORDER"); f.swap.hl:Hide()
  f.swap:SetScript("OnEnter", function(self) if not f.done then self.hl:Show() end end)
  f.swap:SetScript("OnLeave", function(self) self.hl:Hide() end)
  f.swap:SetScript("OnClick", function()
    if f.done or f.sample then return end
    if f.test then SG:PopupResult({ "test" }); return end   -- test alert: show the result, equip nothing
    if IsShiftKeyDown and IsShiftKeyDown() and f.first then SG:Ignore(tostring(f.first.item.id), true); return end
    SG:AcceptPrompt()
  end)

  -- not now: a small x, quiet until you hover the alert
  f.later = CreateFrame("Button", nil, f.panel)
  f.later:SetSize(16, 16)
  f.later:SetPoint("TOPRIGHT", -2, -2)
  f.later.glyph = S.Glyph(f.later, 8)
  f.later.glyph:SetPoint("CENTER")
  S.SetGlyph(f.later.glyph, "CLOSE", false, C.dim)
  f.later:SetAlpha(0)
  f.later:SetScript("OnClick", function()
    if f.sample then return end
    if f.test then SG:HidePopup(true) else SG:DismissPrompt() end
  end)
  f.later:SetScript("OnEnter", function(self) self:SetAlpha(1); S.SetGlyph(self.glyph, "CLOSE", false, C.text) end)
  f.later:SetScript("OnLeave", function(self) S.SetGlyph(self.glyph, "CLOSE", false, C.dim); if not f:IsMouseOver() then self:SetAlpha(0) end end)

  f.name = S.Text(f.panel, 13, C.text, true)
  f.name:SetPoint("TOPLEFT", 8, -5)
  f.name:SetPoint("RIGHT", f.swap, "LEFT", -8, 0)
  -- three lines: item name, the biome (light), and "bonus active" under it (grey), so nothing gets cut
  -- off when Equip turns into the wider "Equipped"
  f.sub = S.Text(f.panel, 11, C.name, true)
  f.sub:SetPoint("TOPLEFT", f.name, "BOTTOMLEFT", 0, -2)
  f.sub:SetPoint("RIGHT", f.swap, "LEFT", -8, 0)
  f.subTail = S.Text(f.panel, 11, C.sub, true)
  f.subTail:SetPoint("TOPLEFT", f.sub, "BOTTOMLEFT", 0, -1)
  f.subTail:SetPoint("RIGHT", f.swap, "LEFT", -8, 0)

  f:SetScript("OnEnter", function(self)
    self.later:SetAlpha(1)
    if self.first and not self.sample and GameTooltip then
      GameTooltip:SetOwner(self, "ANCHOR_BOTTOM", 0, -4)
      if self.first.item.link then GameTooltip:SetHyperlink(self.first.item.link) else GameTooltip:SetItemByID(self.first.item.id) end
      GameTooltip:AddLine("Right-click: not now.  Shift-click: never suggest this item.", C.dim[1], C.dim[2], C.dim[3], true)
      GameTooltip:Show()
    end
  end)
  f:SetScript("OnLeave", function(self)
    if not self.later:IsMouseOver() then self.later:SetAlpha(0) end
    if GameTooltip then GameTooltip:Hide() end
  end)
  f:SetScript("OnClick", function(self, button)
    if self.sample then return end
    if self.test then if button == "RightButton" then SG:HidePopup(true) end return end
    if button == "RightButton" then SG:DismissPrompt()
    elseif IsShiftKeyDown and IsShiftKeyDown() and self.first then SG:Ignore(tostring(self.first.item.id), true) end
  end)

  local function onUnlock(self, on)   -- a sample while moving, so there's something to see and drag
    if on and (not self:IsShown() or self.leaving) then
      stopMotion(); self.leaving = nil
      self.sample = true
      self.icon:SetTexture(134400)
      self.name:SetText("Situational Gear"); self.name:SetTextColor(C.text[1], C.text[2], C.text[3])
      self.sub:SetText("Alert position"); self.subTail:SetText(""); self.swap.text:SetText(""); self.swap:SetWidth(8)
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

local function place(dy)
  local b = motion.base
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
    return
  end
  if f.leaving then return end
  f.leaving = true
  startMotion("out", function() f:Hide(); f:SetAlpha(1); f.leaving = nil end)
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
  f.swap:SetWidth(math.floor((f.swap.text:GetStringWidth() or 32) + 16 + 0.5))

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
  f.swap:SetWidth(math.floor((f.swap.text:GetStringWidth() or 48) + 16 + 0.5))
  f.swap.hl:Hide()
  if f.swapFade then f.swapFade:Stop(); f.swapFade:Play() end
  if f.flashAnim then f.flashAnim:Stop(); f.flashAnim:Play() end
  C_Timer.After(1.6, function() if f.done then f.done, f.test = nil, nil; leave() end end)
end

-- force: close it even while it shows "Equipped" or a test. instant: no motion (entering combat)
function SG:HidePopup(force, instant)
  if not f or f.sample then return end
  if (f.done or f.test) and not force then return end   -- "Equipped" and test alerts close themselves
  f.done, f.test = nil, nil
  leave(instant)
end

function SG:PopupShown() return f and f:IsShown() and not f.sample and not f.done and not f.leaving and true or false end

function SG:ResetPopupPosition()
  if SG.db then SG.db.popupPos = nil end   -- where 1.0.0-rc3 and older saved it
  if not f then build() end
  S.ResetPos(f)
end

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

-- built at load (hidden), so "Move frames" can show it before the first real alert
SG:Listen("LOADED", function() if not f then build() end end)
-- the pixel size is only final once the UI scale is set: place the default again then (a saved spot wins)
SG:On("PLAYER_ENTERING_WORLD", function()
  if f and not (SG.db.pos and SG.db.pos.alert) and not f.leaving and not SG:Unlocked() then S.ResetPos(f) end
end)
