-- Label: a small line under the minimap naming the biome you're in (glyph in the biome's colour, text in white).
-- Where a place counts as several biomes (Orgrimmar: city, wasteland, desert), only the most specific one is
-- written out (or the one your gear has a bonus for); the others follow as small glyphs, and hovering the label lists them all.
-- Hidden when you're in no biome. Move it with /sg > Display > Move frames; switch it off there too.
local _, SG = ...
local S = SG.Style
local C = S.C

local f
local MAX_EXTRA = 3

local function biomesHere() return S.BiomesHere() end

local function build()
  f = CreateFrame("Frame", "SituationalGearLabel", UIParent)
  f:SetSize(140, 20)
  f:SetFrameStrata("LOW")
  -- hover for the full list, but never eat clicks meant for the world or the minimap
  if f.SetMouseClickEnabled and f.SetMouseMotionEnabled then
    f:SetMouseClickEnabled(false); f:SetMouseMotionEnabled(true)
  else
    f:EnableMouse(false)
  end
  f.glyph = S.Glyph(f, 14)
  f.glyph:SetPoint("LEFT", 0, 0)
  f.text = S.Text(f, 14, C.text, true)
  f.text:SetPoint("LEFT", f.glyph, "RIGHT", 4, 0)
  f.extra = {}
  for i = 1, MAX_EXTRA do
    f.extra[i] = S.Glyph(f, 14)
    f.extra[i]:SetPoint("LEFT", i == 1 and f.text or f.extra[i - 1], "RIGHT", i == 1 and 8 or 4, 0)
    f.extra[i]:Hide()
  end
  f:SetScript("OnEnter", function(self)
    local list = biomesHere()
    if #list < 2 or not GameTooltip then return end
    GameTooltip:SetOwner(self, "ANCHOR_BOTTOMLEFT", 0, -4)
    GameTooltip:AddLine("Biomes here", C.text[1], C.text[2], C.text[3])
    for _, k in ipairs(list) do
      local c = S.BIOME[k]
      GameTooltip:AddLine(string.format("|T%s%s:12:12:0:0:32:32:0:32:0:32:%d:%d:%d|t %s", S.MEDIA, k, c[1] * 255, c[2] * 255, c[3] * 255, S.BiomeLabel(k)),
        C.sub[1], C.sub[2], C.sub[3])
    end
    GameTooltip:Show()
  end)
  f:SetScript("OnLeave", function() if GameTooltip then GameTooltip:Hide() end end)

  local mm = rawget(_G, "Minimap")
  S.Movable(f, "label", function(self)
    if mm then self:SetPoint("TOPLEFT", mm, "BOTTOMLEFT", 0, -8) else self:SetPoint("TOP", UIParent, "TOP", 0, -24) end
  end, "Biome label", { onUnlock = function() SG:UpdateLabel() end, isHidden = function() return not SG.db.showLabel end })
end

function SG:UpdateLabel()
  if not SG.db then return end
  if not f then build() end
  local list = biomesHere()
  if not SG.db.showLabel and not SG:Unlocked() then f:Hide(); return end
  for i = 1, MAX_EXTRA do f.extra[i]:Hide() end
  local w
  if list[1] then
    S.SetGlyph(f.glyph, list[1], true)
    f.text:SetText(S.BiomeLabel(list[1]))
    w = 18 + (f.text:GetStringWidth() or 100)
    for i = 2, math.min(#list, MAX_EXTRA + 1) do
      S.SetGlyph(f.extra[i - 1], list[i], true)
      w = w + (i == 2 and 8 or 4) + 14
    end
  elseif SG:Unlocked() then
    f.glyph:Hide()
    f.text:SetText("Biome")
    w = f.text:GetStringWidth() or 40
  else
    f:Hide(); return
  end
  f.text:ClearAllPoints()
  if f.glyph:IsShown() then f.text:SetPoint("LEFT", f.glyph, "RIGHT", 4, 0) else f.text:SetPoint("LEFT", 0, 0) end
  f:SetWidth(math.max(40, math.floor(w + 0.5)))
  f:Show()
end

function SG:ResetLabelPosition()
  if not f then build() end
  S.ResetPos(f)
end

SG:Listen("CONTEXT_CHANGED", function() SG:UpdateLabel() end)
SG:Listen("UNLOCK_CHANGED", function() SG:UpdateLabel() end)
SG:Listen("INVENTORY_CHANGED", function() SG:UpdateLabel() end)   -- gear with a bonus here moves its biome to the front
SG:Listen("LOADED", function() SG:UpdateLabel() end)
