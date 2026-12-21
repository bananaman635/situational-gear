-- Label: a small strip under the minimap naming every biome you're in, on SG's dark panel so it reads on snow and
-- sand as well as at night. The one your gear has a bonus for comes first (otherwise the most specific), with its
-- glyph in the biome's colour; the others follow after a dot, each with its own glyph: "Forest & Grassland ·
-- Snowy · Mountainous". Hidden when you're in no biome. Move it with /sg > Display > Move frames; switch it off there too.
local _, SG = ...
local S = SG.Style
local C = S.C

local f
local PAD, H = 8, 24

local function build()
  f = CreateFrame("Frame", "SituationalGearLabel", UIParent)
  f:SetSize(140, H)
  f:SetFrameStrata("LOW")
  -- never eat clicks meant for the world or the minimap
  f:EnableMouse(false)
  f.bg = S.Fill(f, 8 / 255, 6 / 255, 5 / 255, 0.82)
  f.border = S.Border(f, 1, 1, 1, 0.07)
  f.glyph = S.Glyph(f, 16)
  f.glyph:SetPoint("LEFT", PAD, 0)
  f.text = S.Text(f, 14, C.text)
  f.text:SetPoint("LEFT", f.glyph, "RIGHT", 4, 0)
  f.rest = S.Text(f, 13, C.name)                 -- the other biomes, glyphs inline
  f.rest:SetPoint("LEFT", f.text, "RIGHT", 6, 0)

  local mm = rawget(_G, "Minimap")
  S.Movable(f, "label", function(self)
    if mm then self:SetPoint("TOPLEFT", mm, "BOTTOMLEFT", 0, -8) else self:SetPoint("TOP", UIParent, "TOP", 0, -24) end
  end, "Biome label", { onUnlock = function() SG:UpdateLabel() end, isHidden = function() return not SG.db.showLabel end })
end

function SG:UpdateLabel()
  if not SG.db then return end
  if not f then build() end
  local list = S.BiomesHere()
  if not SG.db.showLabel and not SG:Unlocked() then f:Hide(); return end
  local w
  f.text:ClearAllPoints()
  if list[1] then
    S.SetGlyph(f.glyph, list[1], true)
    f.text:SetPoint("LEFT", f.glyph, "RIGHT", 4, 0)
    f.text:SetText(S.BiomeLabel(list[1]))
    f.rest:SetText(S.BiomeLine(list, 13, 2))
    w = PAD + 16 + 4 + (f.text:GetStringWidth() or 100) + (#list > 1 and (6 + (f.rest:GetStringWidth() or 100)) or 0) + PAD
  elseif SG:Unlocked() then
    f.glyph:Hide()
    f.text:SetPoint("LEFT", PAD, 0)
    f.text:SetText("Biome")
    f.rest:SetText("")
    w = PAD + (f.text:GetStringWidth() or 40) + PAD
  else
    f:Hide(); return
  end
  f:SetWidth(math.max(40, math.floor(w + 0.5)))
  f:Show()
end

function SG:ResetLabelPosition()
  if not f then build() end
  return S.ResetPos(f)
end

SG:Listen("CONTEXT_CHANGED", function() SG:UpdateLabel() end)
SG:Listen("UNLOCK_CHANGED", function() SG:UpdateLabel() end)
SG:Listen("INVENTORY_CHANGED", function() SG:UpdateLabel() end)   -- gear with a bonus here moves its biome to the front
SG:Listen("LOADED", function() SG:UpdateLabel() end)
