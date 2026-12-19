-- Style: shared look for everything SG draws (alert, biome label, settings window, bag badges).
-- Flat near-black panels, sharp corners, hairlines, small text in your UI's font (EllesmereUI's when it's loaded).
local ADDON, SG = ...
local S = {}
SG.Style = S

local WHITE = "Interface\\Buttons\\WHITE8X8"
S.MEDIA = "Interface\\AddOns\\" .. ADDON .. "\\Media\\"
S.WHITE = WHITE

------------------------------------------------------------------ colours (r, g, b in 0..1)
local function hex(h) return tonumber(h:sub(1, 2), 16) / 255, tonumber(h:sub(3, 4), 16) / 255, tonumber(h:sub(5, 6), 16) / 255 end
S.hex = hex
S.C = {
  text = { hex("e8e4de") }, sub = { hex("8a8580") }, dim = { hex("5e5a56") }, beige = { hex("b8a68c") },
  bronze = { hex("dca77f") }, green = { hex("9bd27f") }, name = { hex("d8d4cf") }, red = { hex("d9746a") },
}
S.BIOME = {
  CAVERN = { hex("e39a5a") }, SWAMP = { hex("93bf6a") }, SNOWY = { hex("9fd3f0") }, HAUNTED = { hex("b89be6") },
  FOREST = { hex("6cc48c") }, MOUNTAIN = { hex("b7b2a6") }, WASTELAND = { hex("d9b25e") }, STRONGHOLD = { hex("d9746a") },
  DESERT = { hex("e0c48a") }, VOLCANIC = { hex("e0704a") },
}
-- biomes from the most specific place to the broadest: where a zone counts as several (Orgrimmar is desert,
-- wasteland and a city), the specific one leads in the label and on badges
S.BIOME_ORDER = { "CAVERN", "STRONGHOLD", "HAUNTED", "VOLCANIC", "SWAMP", "SNOWY", "MOUNTAIN", "WASTELAND", "DESERT", "FOREST" }

function S.QualityColor(q)
  local c = q and ITEM_QUALITY_COLORS and ITEM_QUALITY_COLORS[q]
  if c then return c.r, c.g, c.b end
  return S.C.text[1], S.C.text[2], S.C.text[3]
end

------------------------------------------------------------------ physical pixels -> UI units
-- EllesmereUI shows positions in screen pixels; this converts them the same way it does
function S.FromPixels(px)
  local E = rawget(_G, "EllesmereUI")
  local PP = type(E) == "table" and E.PP
  if type(PP) == "table" and type(PP.mult) == "number" and PP.mult > 0 then return px * PP.mult end
  local _, h = nil, nil
  if GetPhysicalScreenSize then _, h = GetPhysicalScreenSize() end
  local uh = UIParent and UIParent:GetHeight()
  if type(h) == "number" and h > 0 and type(uh) == "number" and uh > 0 then return px * uh / h end
  return px
end

------------------------------------------------------------------ font
local font = { path = STANDARD_TEXT_FONT or "Fonts\\FRIZQT__.TTF", flags = "", shadow = true }
local fontStrings = {}   -- every font string SG made, so a late font change (EUI loading) reaches them all

local function readUIFont()
  local E = rawget(_G, "EllesmereUI")
  if type(E) == "table" and type(E.GetFontPath) == "function" then
    local ok, p = pcall(E.GetFontPath)
    if ok and type(p) == "string" and p ~= "" then
      font.path = p
      local ok2, f = pcall(E.GetFontOutlineFlag or function() return "" end)
      font.flags = ok2 and type(f) == "string" and f or ""
      local ok3, sh = pcall(E.GetFontUseShadow or function() return true end)
      font.shadow = not ok3 or sh ~= false
    end
  end
end

local function applyFont(fs)
  local d = fontStrings[fs]
  local hud = d.hud and font.flags == ""            -- HUD text sits on the game world: always outline it
  fs:SetFont(font.path, d.size, hud and "OUTLINE" or font.flags)
  if not fs:GetFont() then fs:SetFont(STANDARD_TEXT_FONT or "Fonts\\FRIZQT__.TTF", d.size, hud and "OUTLINE" or "") end
  if font.shadow and not hud then fs:SetShadowOffset(1, -1); fs:SetShadowColor(0, 0, 0, 1) else fs:SetShadowOffset(0, 0) end
end

-- S.Text(parent, size, color, hud) -> FontString. hud = drawn over the game world (outlined).
-- SG's type: 16 titles and item names, 14 body, 13 meta. Nothing below 12.
S.MIN_TEXT = 12
function S.Text(parent, size, color, hud, layer)
  local fs = parent:CreateFontString(nil, layer or "OVERLAY")
  fontStrings[fs] = { size = math.max(size or 14, S.MIN_TEXT), hud = hud }
  applyFont(fs)
  fs:SetJustifyH("LEFT")
  fs:SetWordWrap(false)
  local c = color or S.C.text
  fs:SetTextColor(c[1], c[2], c[3], c[4] or 1)
  return fs
end

------------------------------------------------------------------ size (Display > Size)
-- Everything SG draws can be drawn larger: 100, 115 or 130 %. Frames that follow it are registered here; the
-- frames you can move (Mover.lua) keep their spot on screen when it changes. Not in combat: the raid button's
-- potion bar is made of the game's item buttons, which can't change size then.
S.SIZES = { 100, 115, 130 }
local scaled = {}
function S.Scale()
  local v = SG.db and tonumber(SG.db.size) or 100
  for _, n in ipairs(S.SIZES) do if v == n then return n / 100 end end
  return 1
end
function S.Scaled(frame)
  scaled[frame] = true
  frame:SetScale(S.Scale())
  return frame
end
-- returns false when it has to wait for combat to end
function S.ApplyScale()
  if InCombatLockdown() then S.scalePending = true; return false end
  S.scalePending = nil
  local s = S.Scale()
  for fr in pairs(scaled) do fr:SetScale(s) end
  if SG.Mover and SG.Mover.RestoreAll then SG.Mover.RestoreAll() end
  SG:Fire("SIZE_CHANGED", s)
  return true
end
SG:On("PLAYER_REGEN_ENABLED", function() if S.scalePending then S.ApplyScale() end end)

function S.FontPath() return font.path end   -- for edit boxes (they aren't tracked like font strings)

function S.RefreshFonts()
  readUIFont()
  for fs in pairs(fontStrings) do applyFont(fs) end
end
SG:On("PLAYER_LOGIN", function() S.RefreshFonts() end)

------------------------------------------------------------------ surfaces
function S.Fill(frame, r, g, b, a, layer)
  local t = frame:CreateTexture(nil, layer or "BACKGROUND")
  t:SetTexture(WHITE)
  t:SetVertexColor(r, g, b, a)
  t:SetAllPoints()
  return t
end

-- 1px border drawn inside the frame's edges
function S.Border(frame, r, g, b, a, layer)
  local e = {}
  for i, p in ipairs({ { "TOPLEFT", "TOPRIGHT", 0, 1 }, { "BOTTOMLEFT", "BOTTOMRIGHT", 0, 1 }, { "TOPLEFT", "BOTTOMLEFT", 1, 0 }, { "TOPRIGHT", "BOTTOMRIGHT", 1, 0 } }) do
    local t = frame:CreateTexture(nil, layer or "BORDER")
    t:SetTexture(WHITE)
    t:SetVertexColor(r, g, b, a)
    t:SetPoint(p[1]); t:SetPoint(p[2])
    if p[3] == 1 then t:SetWidth(1) else t:SetHeight(1) end
    e[i] = t
  end
  e.SetColor = function(_, r2, g2, b2, a2) for i = 1, 4 do e[i]:SetVertexColor(r2, g2, b2, a2) end end
  e.Show = function() for i = 1, 4 do e[i]:Show() end end
  e.Hide = function() for i = 1, 4 do e[i]:Hide() end end
  return e
end

function S.Hairline(parent, layer)
  local t = parent:CreateTexture(nil, layer or "ARTWORK")
  t:SetTexture(WHITE)
  t:SetVertexColor(1, 1, 1, 0.06)
  t:SetHeight(1)
  return t
end

------------------------------------------------------------------ biome glyphs
function S.Glyph(parent, size, layer)
  local t = parent:CreateTexture(nil, layer or "ARTWORK")
  t:SetSize(size, size)
  return t
end

-- colored: tint the glyph in the biome's colour (otherwise it stays the given colour, default text)
function S.SetGlyph(tex, key, colored, color)
  if not key then tex:Hide(); return end
  tex:SetTexture(S.MEDIA .. key)
  local c = (colored and S.BIOME[key]) or color or S.C.text
  tex:SetVertexColor(c[1], c[2], c[3], 1)
  tex:Show()
end

function S.BiomeLabel(key)
  return SG.Biomes and SG.Biomes[key] and SG.Biomes[key].label or (key and key:sub(1, 1) .. key:sub(2):lower()) or ""
end

-- biomes an item is boosted in, in display order: { "CAVERN", ... }
function S.ItemBiomes(data)
  local set, out = {}, {}
  for _, a in ipairs(data and data.area or {}) do if S.BIOME[a.c] then set[a.c] = true end end
  for _, k in ipairs(S.BIOME_ORDER) do if set[k] then out[#out + 1] = k end end
  return out
end

-- the biome to feature right now: the first one you're in, in display order
function S.CurrentBiome()
  local b = SG.ctx and SG.ctx.biomes or {}
  for _, k in ipairs(S.BIOME_ORDER) do if b[k] then return k end end
end

------------------------------------------------------------------ controls (settings window)
local function hover(btn, on) if btn.hl then btn.hl:SetShown(on and btn:IsEnabled() ~= false) end end

-- plain text button: 28 tall, hairline border, quiet hover
function S.Button(parent, label, width)
  local b = CreateFrame("Button", nil, parent)
  b:SetSize(width or 80, 28)
  b.bg = S.Fill(b, 1, 1, 1, 0, "BACKGROUND")
  b.hl = S.Fill(b, 1, 1, 1, 0.05, "BORDER"); b.hl:Hide()
  b.border = S.Border(b, 1, 1, 1, 0.10)
  b.text = S.Text(b, 13, S.C.text)
  b.text:SetPoint("CENTER")
  b.text:SetText(label)
  b:SetScript("OnEnter", function(self) hover(self, true) end)
  b:SetScript("OnLeave", function(self) hover(self, false) end)
  function b:SetLabel(t) self.text:SetText(t) end
  return b
end

-- on/off switch: 40x20 track, 14px square knob
function S.Switch(parent, onChange)
  local s = CreateFrame("Button", nil, parent)
  s:SetSize(40, 20)
  s.track = S.Fill(s, 1, 1, 1, 0.08)
  s.border = S.Border(s, 1, 1, 1, 0.10)
  s.knob = s:CreateTexture(nil, "ARTWORK")
  s.knob:SetTexture(WHITE)
  s.knob:SetSize(14, 14)
  function s:SetChecked(v)
    self.checked = v and true or false
    self.knob:ClearAllPoints()
    if self.checked then
      self.knob:SetPoint("RIGHT", -3, 0); self.knob:SetVertexColor(S.C.bronze[1], S.C.bronze[2], S.C.bronze[3], 1)
      self.track:SetVertexColor(S.C.bronze[1], S.C.bronze[2], S.C.bronze[3], 0.35)
    else
      self.knob:SetPoint("LEFT", 3, 0); self.knob:SetVertexColor(0.55, 0.53, 0.5, 1)
      self.track:SetVertexColor(1, 1, 1, 0.08)
    end
  end
  function s:GetChecked() return self.checked end
  s:SetScript("OnClick", function(self)
    self:SetChecked(not self.checked)
    if onChange then onChange(self.checked) end
  end)
  s:SetChecked(false)
  return s
end

-- segmented control: one row of joined choices, exactly one selected. onSelect(index)
function S.Segmented(parent, labels, onSelect)
  local g = CreateFrame("Frame", nil, parent)
  g:SetHeight(28)
  local x = 0
  for i, label in ipairs(labels) do
    local b = CreateFrame("Button", nil, g)
    b.index = i
    b.sel = S.Fill(b, S.C.bronze[1], S.C.bronze[2], S.C.bronze[3], 0.22, "BACKGROUND"); b.sel:Hide()
    b.hl = S.Fill(b, 1, 1, 1, 0.05, "BORDER"); b.hl:Hide()
    b.text = S.Text(b, 13, S.C.sub)
    b.text:SetPoint("CENTER")
    b.text:SetText(label)
    local w = math.max(56, math.floor((b.text:GetStringWidth() or 0) + 28 + 0.5))
    b:SetSize(w, 28)
    b:SetPoint("LEFT", x, 0)
    x = x + w - 1                           -- neighbours share their 1px edge
    function b:SetChecked(v)
      self.checked = v and true or false
      self.sel:SetShown(self.checked)
      local c = self.checked and { 1, 1, 1 } or S.C.sub
      self.text:SetTextColor(c[1], c[2], c[3], 1)
    end
    function b:GetChecked() return self.checked end
    b:SetScript("OnEnter", function(self) if not self.checked then self.hl:Show() end end)
    b:SetScript("OnLeave", function(self) self.hl:Hide() end)
    b:SetScript("OnClick", function(self)
      self.hl:Hide()
      g:Select(self.index)
      if onSelect then onSelect(self.index) end
    end)
    g[i] = b
  end
  g:SetWidth(x + 1)
  g.border = S.Border(g, 1, 1, 1, 0.10, "OVERLAY")
  for i = 2, #labels do                       -- dividers between choices
    local d = g:CreateTexture(nil, "OVERLAY")
    d:SetTexture(WHITE); d:SetVertexColor(1, 1, 1, 0.10); d:SetWidth(1)
    d:SetPoint("TOP", g[i], "TOPLEFT", 0, 0); d:SetPoint("BOTTOM", g[i], "BOTTOMLEFT", 0, 0)
  end
  function g:Select(n) for i = 1, #labels do self[i]:SetChecked(i == n) end end
  return g
end

