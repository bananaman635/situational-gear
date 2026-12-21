-- Mover: moving SG's frames (the alert and the biome label).
--  * With EllesmereUI: both are registered in EllesmereUI's own Unlock Mode (grid, snap guides, anchoring to
--    other elements, coordinates), under "Situational Gear". "Move frames" opens that mode.
--  * Without it: SG's own move mode with the same basics. A grid from the screen centre, snapping (hold Shift
--    to drag freely), the anchor point marked on each frame with its coordinates, and an editor for the
--    selected frame: anchor point picker, X / Y boxes, arrow keys nudge 1 px (Shift: 10).
-- Positions are saved per frame as { point, relativePoint, x, y } against UIParent, in UIParent's units. SG's
-- Size setting scales the frames themselves, so offsets are divided by the frame's scale when they're applied.
local _, SG = ...
local S = SG.Style
local C = S.C
local M = {}
SG.Mover = M

local GRID = 16
local entries, byKey = {}, {}     -- { f, key, label, default }
local active = false              -- SG's own move mode is open
local selected

local function round(v) return math.floor((v or 0) + 0.5) end

------------------------------------------------------------------ positions
local function scaleOf(f) local s = f.GetScale and f:GetScale(); return (type(s) == "number" and s > 0) and s or 1 end

local function setPos(f, point, rel, x, y)
  local s = scaleOf(f)
  f:ClearAllPoints()
  f:SetPoint(point, UIParent, rel, x / s, y / s)
end

-- a default anchor is written in screen units: divide its offset by the frame's scale too
local function applyDefault(e)
  e.f:ClearAllPoints()
  e.default(e.f)
  local s = scaleOf(e.f)
  if s ~= 1 and e.f.GetNumPoints and e.f:GetNumPoints() == 1 then
    local p, rel, rp, x, y = e.f:GetPoint(1)
    if p then e.f:ClearAllPoints(); e.f:SetPoint(p, rel, rp, (x or 0) / s, (y or 0) / s) end
  end
end

local function save(e, point, rel, x, y)
  SG.db.pos = SG.db.pos or {}
  SG.db.pos[e.key] = { point, rel or point, round(x), round(y) }
end

function M.Restore(e)
  local p = SG.db and SG.db.pos and SG.db.pos[e.key]
  if p then setPos(e.f, p[1], p[2], p[3], p[4]) else applyDefault(e) end
end

function M.Reset(e)
  if SG.db and SG.db.pos then SG.db.pos[e.key] = nil end
  M.Restore(e)
  if e.mover then M.UpdateMover(e) end
end

-- a frame's (or the screen's) x, y at one of the nine points, in UIParent's units
local function pointXY(fr, p)
  local l, r, t, b = fr:GetLeft(), fr:GetRight(), fr:GetTop(), fr:GetBottom()
  if not (l and r and t and b) then return 0, 0 end
  local x = p:find("LEFT") and l or p:find("RIGHT") and r or (l + r) / 2
  local y = p:find("TOP") and t or p:find("BOTTOM") and b or (t + b) / 2
  local s = fr == UIParent and 1 or scaleOf(fr)
  return x * s, y * s
end

local function currentPoint(e)
  local p = SG.db.pos and SG.db.pos[e.key]
  if p then return p[1] end
  local point = e.f:GetPoint(1)
  return point or "CENTER"
end

-- keep the frame where it is on screen, but measure it from point p of the frame to point p of the screen
function M.Reanchor(e, p)
  local fx, fy = pointXY(e.f, p)
  local ux, uy = pointXY(UIParent, p)
  local x, y = round(fx - ux), round(fy - uy)
  setPos(e.f, p, p, x, y)
  save(e, p, p, x, y)
end

local function setOffset(e, x, y)
  local p = currentPoint(e)
  setPos(e.f, p, p, x, y)
  save(e, p, p, x, y)
  M.UpdateMover(e)
end

------------------------------------------------------------------ EllesmereUI's Unlock Mode
local function eui()
  local E = rawget(_G, "EllesmereUI")
  return type(E) == "table" and type(E.RegisterUnlockElements) == "function" and E or nil
end
M.EUI = eui

local registered = false
local function registerEUI()
  local E = eui()
  if not E or registered then return end
  registered = true
  local list = {}
  for i, e in ipairs(entries) do
    local spec = {
      key = "SG_" .. e.key, label = e.label, group = "Situational Gear", order = 900 + i, noResize = true,
      getFrame = function() return e.f end,
      getSize = function() local s = scaleOf(e.f); return (e.f:GetWidth() or 0) * s, (e.f:GetHeight() or 0) * s end,
      isHidden = function() return e.isHidden and e.isHidden() or false end,
      savePos = function(_, point, rel, x, y)
        save(e, point, rel, x, y)
        if not E._unlockActive then M.Restore(e) end
      end,
      loadPos = function()
        local p = SG.db.pos and SG.db.pos[e.key]
        if not p then return nil end
        return { point = p[1], relPoint = p[2] or p[1], x = p[3] or 0, y = p[4] or 0 }
      end,
      clearPos = function() if SG.db.pos then SG.db.pos[e.key] = nil end end,
      applyPos = function() M.Restore(e) end,
    }
    list[#list + 1] = E.MakeUnlockElement and E.MakeUnlockElement(spec) or spec
  end
  pcall(E.RegisterUnlockElements, E, list, "SituationalGear")
  if E.RegisterUnlockModeListener then
    pcall(E.RegisterUnlockModeListener, E, "SituationalGear", function(on)
      for _, e in ipairs(entries) do if e.onUnlock then e.onUnlock(e.f, on) end end
      SG:Fire("UNLOCK_CHANGED", on)
    end)
  end
end
SG:On("PLAYER_LOGIN", function() C_Timer.After(0, registerEUI) end)

------------------------------------------------------------------ SG's own move mode: grid
local grid
local function buildGrid()
  grid = CreateFrame("Frame", "SituationalGearGrid", UIParent)
  grid:SetAllPoints(UIParent)
  grid:SetFrameStrata("BACKGROUND")
  grid:EnableMouse(false)
  grid.lines = {}
  S.Fill(grid, 0, 0, 0, 0.35)
end

local function drawGrid()
  if not grid then buildGrid() end
  for _, t in ipairs(grid.lines) do t:Hide() end
  local w, h = UIParent:GetWidth() or 0, UIParent:GetHeight() or 0
  local n = 0
  local function line(vertical, at, center)
    n = n + 1
    local t = grid.lines[n]
    if not t then t = grid:CreateTexture(nil, "ARTWORK"); t:SetTexture(S.WHITE); grid.lines[n] = t end
    t:ClearAllPoints()
    if vertical then t:SetPoint("TOPLEFT", at, 0); t:SetPoint("BOTTOMLEFT", at, 0); t:SetWidth(1)
    else t:SetPoint("TOPLEFT", 0, -at); t:SetPoint("TOPRIGHT", 0, -at); t:SetHeight(1) end
    if center then t:SetVertexColor(C.bronze[1], C.bronze[2], C.bronze[3], 0.6) else t:SetVertexColor(1, 1, 1, 0.07) end
    t:Show()
  end
  local cx, cy = w / 2, h / 2
  for k = 0, math.ceil(cx / GRID) do
    line(true, cx + k * GRID, k == 0)
    if k > 0 then line(true, cx - k * GRID) end
  end
  for k = 0, math.ceil(cy / GRID) do
    line(false, cy + k * GRID, k == 0)
    if k > 0 then line(false, cy - k * GRID) end
  end
end

-- snap the frame's anchor point to the nearest grid line (lines run out from the screen centre)
local function snap(e, x, y)
  if not SG.db.snap or (IsShiftKeyDown and IsShiftKeyDown()) then return round(x), round(y) end
  local p = currentPoint(e)
  local ux, uy = pointXY(UIParent, p)
  local cx, cy = (UIParent:GetWidth() or 0) / 2, (UIParent:GetHeight() or 0) / 2
  local ax = cx + round((ux + x - cx) / GRID) * GRID
  local ay = cy + round((uy + y - cy) / GRID) * GRID
  return round(ax - ux), round(ay - uy)
end
M.Snap = snap

------------------------------------------------------------------ movers
local editor
local POINTS = { "TOPLEFT", "TOP", "TOPRIGHT", "LEFT", "CENTER", "RIGHT", "BOTTOMLEFT", "BOTTOM", "BOTTOMRIGHT" }
local POINT_NAMES = { TOPLEFT = "Top left", TOP = "Top", TOPRIGHT = "Top right", LEFT = "Left", CENTER = "Centre",
  RIGHT = "Right", BOTTOMLEFT = "Bottom left", BOTTOM = "Bottom", BOTTOMRIGHT = "Bottom right" }

function M.UpdateMover(e)
  local m = e.mover
  if not m then return end
  local p = SG.db.pos and SG.db.pos[e.key]
  local point = currentPoint(e)
  local x, y
  if p then x, y = p[3], p[4] else local _, _, _, px, py = e.f:GetPoint(1); local s = scaleOf(e.f); x, y = round((px or 0) * s), round((py or 0) * s) end
  m.dot:ClearAllPoints()
  m.dot:SetPoint("CENTER", m, point, 0, 0)
  m.coords:SetText(string.format("%s  %d, %d", POINT_NAMES[point] or point, x, y))
  local sel = selected == e
  m.border:SetColor(C.bronze[1], C.bronze[2], C.bronze[3], sel and 1 or 0.6)
  m.bg:SetVertexColor(C.bronze[1], C.bronze[2], C.bronze[3], sel and 0.28 or 0.16)
  if sel and editor then editor:Fill(e, x, y, point) end
end

local function select(e)
  local prev = selected
  selected = e
  if prev and prev ~= e then M.UpdateMover(prev) end
  M.ShowEditor(e)
  M.UpdateMover(e)
end

local function buildMover(e)
  local m = CreateFrame("Button", nil, UIParent)
  m:SetFrameStrata("DIALOG")
  m:SetAllPoints(e.f)
  m:RegisterForClicks("LeftButtonUp")
  m.bg = S.Fill(m, C.bronze[1], C.bronze[2], C.bronze[3], 0.16)
  m.border = S.Border(m, C.bronze[1], C.bronze[2], C.bronze[3], 0.6)
  m.name = S.Text(m, 13, C.text, true)
  m.name:SetPoint("CENTER")
  m.name:SetText(e.label)
  m.dot = m:CreateTexture(nil, "OVERLAY")
  m.dot:SetTexture(S.WHITE); m.dot:SetSize(6, 6)
  m.dot:SetVertexColor(C.bronze[1], C.bronze[2], C.bronze[3], 1)
  m.coords = S.Text(m, 13, C.beige, true)
  m.coords:SetPoint("BOTTOMLEFT", m, "TOPLEFT", 0, 4)

  m:SetScript("OnMouseDown", function(self, button)
    if button ~= "LeftButton" then return end
    select(e)
    local point = currentPoint(e)
    M.Reanchor(e, point)
    local p = SG.db.pos[e.key]
    local scale = UIParent:GetEffectiveScale() or 1
    local cx, cy = GetCursorPosition()
    self.drag = { x = p[3], y = p[4], cx = (cx or 0) / scale, cy = (cy or 0) / scale, scale = scale }
    self:SetScript("OnUpdate", function(me)
      local d = me.drag
      if not d then return end
      local nx, ny = GetCursorPosition()
      local x, y = snap(e, d.x + (nx or 0) / d.scale - d.cx, d.y + (ny or 0) / d.scale - d.cy)
      setOffset(e, x, y)
    end)
  end)
  m:SetScript("OnMouseUp", function(self)
    self.drag = nil
    self:SetScript("OnUpdate", nil)
    M.UpdateMover(e)
  end)
  -- arrow keys nudge the selected frame; every other key goes on to the game
  m:SetScript("OnKeyDown", function(self, key)
    local step = (IsShiftKeyDown and IsShiftKeyDown()) and 10 or 1
    local dx = (key == "LEFT" and -step) or (key == "RIGHT" and step) or 0
    local dy = (key == "DOWN" and -step) or (key == "UP" and step) or 0
    if selected == e and (dx ~= 0 or dy ~= 0) then
      self:SetPropagateKeyboardInput(false)
      local p = SG.db.pos and SG.db.pos[e.key]
      if not p then M.Reanchor(e, currentPoint(e)); p = SG.db.pos[e.key] end
      setOffset(e, p[3] + dx, p[4] + dy)
    elseif key == "ESCAPE" then
      self:SetPropagateKeyboardInput(false)
      SG:SetUnlocked(false)
    else
      self:SetPropagateKeyboardInput(true)
    end
  end)
  m:Hide()
  e.mover = m
end

------------------------------------------------------------------ editor for the selected frame
local function numberBox(parent, label)
  local holder = CreateFrame("Frame", nil, parent)
  holder:SetSize(84, 28)
  holder.label = S.Text(holder, 13, C.sub)
  holder.label:SetPoint("LEFT", 0, 0)
  holder.label:SetText(label)
  local b = CreateFrame("EditBox", nil, holder)
  b:SetPoint("LEFT", 20, 0)
  b:SetSize(64, 28)
  b:SetAutoFocus(false)
  b:SetJustifyH("CENTER")
  b:SetFont(STANDARD_TEXT_FONT or "Fonts\\FRIZQT__.TTF", 13, "")
  b:SetTextColor(C.text[1], C.text[2], C.text[3])
  S.Fill(b, 1, 1, 1, 0.04)
  S.Border(b, 1, 1, 1, 0.10)
  b:SetScript("OnEscapePressed", function(self) self:ClearFocus() end)
  holder.box = b
  return holder
end

local function buildEditor()
  editor = CreateFrame("Frame", "SituationalGearMoveEditor", UIParent)
  editor:SetSize(272, 184)
  editor:SetFrameStrata("FULLSCREEN_DIALOG")
  editor:SetClampedToScreen(true)
  editor:EnableMouse(true)
  S.Scaled(editor, 0.75, 1.3)     -- like the settings window: always usable
  S.Fill(editor, 18 / 255, 15 / 255, 12 / 255, 0.96)
  S.Border(editor, 1, 1, 1, 0.05)

  editor.title = S.Text(editor, 14, C.text)
  editor.title:SetPoint("TOPLEFT", 16, -16)

  -- anchor point picker: the nine points as a 3x3 grid of small squares
  editor.points = {}
  local pick = CreateFrame("Frame", nil, editor)
  pick:SetSize(44, 44)
  pick:SetPoint("TOPLEFT", 16, -44)
  S.Fill(pick, 1, 1, 1, 0.03)
  for i, p in ipairs(POINTS) do
    local b = CreateFrame("Button", nil, pick)
    b:SetSize(12, 12)
    b:SetPoint("TOPLEFT", ((i - 1) % 3) * 16, -math.floor((i - 1) / 3) * 16)
    b.fill = S.Fill(b, 1, 1, 1, 0.12)
    b.point = p
    b:SetScript("OnClick", function() if selected then M.Reanchor(selected, p); M.UpdateMover(selected) end end)
    b:SetScript("OnEnter", function(self)
      if GameTooltip then GameTooltip:SetOwner(self, "ANCHOR_TOP"); GameTooltip:SetText("Anchor: " .. POINT_NAMES[p]); GameTooltip:Show() end
    end)
    b:SetScript("OnLeave", function() if GameTooltip then GameTooltip:Hide() end end)
    editor.points[p] = b
  end
  editor.anchorName = S.Text(editor, 13, C.sub)
  editor.anchorName:SetPoint("TOPLEFT", pick, "BOTTOMLEFT", 0, -6)

  editor.x = numberBox(editor, "X")
  editor.x:SetPoint("TOPLEFT", 100, -40)
  editor.y = numberBox(editor, "Y")
  editor.y:SetPoint("TOPLEFT", 100, -72)
  for _, h in ipairs({ editor.x, editor.y }) do
    h.box:SetScript("OnEnterPressed", function(self)
      self:ClearFocus()
      if not selected then return end
      local x, y = tonumber(editor.x.box:GetText()), tonumber(editor.y.box:GetText())
      local p = SG.db.pos and SG.db.pos[selected.key]
      if not p then M.Reanchor(selected, currentPoint(selected)); p = SG.db.pos[selected.key] end
      setOffset(selected, round(x or p[3]), round(y or p[4]))
    end)
  end

  editor.snapSw = S.Switch(editor, function(v) SG.db.snap = v end)
  editor.snapSw:SetPoint("TOPLEFT", 16, -116)
  local sl = S.Text(editor, 13, C.sub); sl:SetPoint("LEFT", editor.snapSw, "RIGHT", 8, 0); sl:SetText("Snap")
  editor.gridSw = S.Switch(editor, function(v) SG.db.grid = v; if grid then grid:SetShown(v) end end)
  editor.gridSw:SetPoint("TOPLEFT", 112, -116)
  local gl = S.Text(editor, 13, C.sub); gl:SetPoint("LEFT", editor.gridSw, "RIGHT", 8, 0); gl:SetText("Grid")

  editor.reset = S.Button(editor, "Reset", 64)
  editor.reset:SetPoint("BOTTOMRIGHT", -88, 16)
  editor.reset:SetScript("OnClick", function() if selected then M.Reset(selected) end end)
  editor.done = S.Button(editor, "Done", 64)
  editor.done:SetPoint("BOTTOMRIGHT", -16, 16)
  editor.done:SetScript("OnClick", function() SG:SetUnlocked(false) end)
  local hint = S.Text(editor, 13, C.dim)
  hint:SetPoint("BOTTOMLEFT", 16, 24)
  hint:SetText("Shift: free drag")

  function editor:Fill(e, x, y, point)
    self.title:SetText(e.label)
    self.anchorName:SetText(POINT_NAMES[point] or point)
    if not self.x.box:HasFocus() then self.x.box:SetText(tostring(x)) end
    if not self.y.box:HasFocus() then self.y.box:SetText(tostring(y)) end
    for p, b in pairs(self.points) do
      if p == point then b.fill:SetVertexColor(C.bronze[1], C.bronze[2], C.bronze[3], 1) else b.fill:SetVertexColor(1, 1, 1, 0.12) end
    end
    self.snapSw:SetChecked(SG.db.snap)
    self.gridSw:SetChecked(SG.db.grid)
  end
  editor:Hide()
end

function M.ShowEditor(e)
  if not editor then buildEditor() end
  editor:ClearAllPoints()
  local _, fy = pointXY(e.f, "CENTER")
  if fy > (UIParent:GetHeight() or 0) / 2 then editor:SetPoint("TOP", e.mover, "BOTTOM", 0, -12)
  else editor:SetPoint("BOTTOM", e.mover, "TOP", 0, 28) end
  editor:Show()
  for _, o in ipairs(entries) do if o.mover then o.mover:EnableKeyboard(o == e) end end
end

------------------------------------------------------------------ public
-- f: frame, key: saved-position key, label: name shown while moving, default(f): sets the default anchor
-- opts.onUnlock(f, on): show a sample while unlocked; opts.isHidden(): switched off by the user
function M.Register(f, key, label, default, opts)
  local e = { f = f, key = key, label = label, default = default }
  if opts then e.onUnlock, e.isHidden = opts.onUnlock, opts.isHidden end
  entries[#entries + 1] = e
  byKey[key] = e
  f:SetMovable(true)
  f:SetClampedToScreen(true)
  S.Scaled(f)                                    -- Display > Size
  M.Restore(e)
  return e
end

-- anchored to another element in EllesmereUI's Unlock Mode: EllesmereUI places it, so a reset here would only
-- move it for a moment before EllesmereUI puts it back. Left alone; remove the anchor there instead.
function M.AnchoredInEUI(key)
  local E = registered and eui()
  if not (E and type(E.IsUnlockAnchored) == "function") then return false end
  local ok, on = pcall(E.IsUnlockAnchored, "SG_" .. key)
  return ok and on and true or false
end

-- true when it went back to its default; false, label when it's anchored in EllesmereUI (left where it is)
local function resetEntry(e)
  if M.AnchoredInEUI(e.key) then return false, e.label end
  M.Reset(e)
  return true
end

function M.ResetKey(key) local e = byKey[key]; if e then return resetEntry(e) end end

-- after a Size change: every frame back on its spot, measured in screen units
function M.RestoreAll()
  for _, e in ipairs(entries) do
    M.Restore(e)
    if e.mover and e.mover:IsShown() then M.UpdateMover(e) end
  end
end

-- wrappers kept for UI.lua / Label.lua
function S.Movable(f, key, default, label, opts) return M.Register(f, key, label or key, default, opts) end
function S.ResetPos(f) for _, e in ipairs(entries) do if e.f == f then return resetEntry(e) end end end

function SG:Unlocked()
  local E = registered and eui()
  if E then
    if E.IsUnlockModeActive then local ok, on = pcall(E.IsUnlockModeActive, E); if ok then return on and true or false end end
    return E._unlockActive and true or false
  end
  return active
end

function SG:SetUnlocked(on)
  on = on and true or false
  if on and InCombatLockdown() then SG:Print("can't move frames in combat"); return end
  local E = registered and eui()
  if E then                                      -- EllesmereUI's Unlock Mode does the moving
    if on ~= SG:Unlocked() then
      if SG._optionsWindow and SG._optionsWindow() then SG._optionsWindow():Hide() end
      if on and E.OpenUnlockMode then pcall(E.OpenUnlockMode, E)
      elseif not on and E.ToggleUnlockMode then pcall(E.ToggleUnlockMode, E) end
    end
    return
  end
  if on == active then return end
  active = on
  if on then
    if SG.db.snap == nil then SG.db.snap = true end
    if SG.db.grid == nil then SG.db.grid = true end
    drawGrid()
    grid:SetShown(SG.db.grid)
  elseif grid then
    grid:Hide()
  end
  for _, e in ipairs(entries) do
    if e.onUnlock then e.onUnlock(e.f, on) end
    if on then
      if not e.mover then buildMover(e) end
      e.mover:SetAllPoints(e.f)
      e.mover:Show()
      M.UpdateMover(e)
    elseif e.mover then
      e.mover:Hide()
      e.mover:EnableKeyboard(false)
    end
  end
  if on then select(entries[1]) else selected = nil; if editor then editor:Hide() end end
  SG:Fire("UNLOCK_CHANGED", on)
end

SG:On("PLAYER_REGEN_DISABLED", function() if active then SG:SetUnlocked(false) end end)
