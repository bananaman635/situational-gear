-- Bags: marks items with a biome bonus, so you don't vendor or delete them by accident.
--  * a small biome badge in the bottom-left of the item's slot (the biome you're in gets a coloured edge)
--      - Baganator: through its corner-widget API (move or turn it off in Baganator's own icon settings too)
--      - Blizzard bags and bag addons built on the standard container buttons (EllesmereUI Bags): found and badged
--  * a line in the item's tooltip, which works with every bag addon
local _, SG = ...
local S = SG.Style
local C = S.C
local Safe = SG.Safe

------------------------------------------------------------------ which biomes an item is boosted in
local byID = {}   -- itemID -> data, for items only known from their tooltip (not in Data/Items.lua)
SG:Listen("INVENTORY_CHANGED", function(inv)
  wipe(byID)
  for _, it in ipairs(inv.list or {}) do if it.data and not SG.Items[it.id] then byID[it.id] = it.data end end
end)

local function dataOf(id) return id and (SG.Items[id] or byID[id]) end

-- the glyph to show on an item: the biome you're in if the item is boosted there, else its first biome
local function badgeBiome(id)
  local list = S.ItemBiomes(dataOf(id))
  if #list == 0 then return nil end
  local here = SG.ctx and SG.ctx.biomes or {}
  for _, k in ipairs(list) do if here[k] then return k, true end end
  return list[1], false
end
SG.BadgeBiome = badgeBiome

------------------------------------------------------------------ the badge
local function makeBadge(parent)
  local b = CreateFrame("Frame", nil, parent)
  b:SetSize(16, 16)
  S.Fill(b, 0, 0, 0, 0.82)
  b.glyph = S.Glyph(b, 11)
  b.glyph:SetPoint("CENTER")
  b.edge = S.Border(b, 1, 1, 1, 1, "OVERLAY")
  b:Hide()
  return b
end

-- returns true when a badge is shown
local function paint(b, id)
  local key, here = badgeBiome(id)
  if not key or not SG.db or not SG.db.bagBadges then b:Hide(); return false end
  S.SetGlyph(b.glyph, key, true)
  if here then local c = S.BIOME[key]; b.edge:SetColor(c[1], c[2], c[3], 1); b.edge:Show() else b.edge:Hide() end
  b:Show()
  return true
end

------------------------------------------------------------------ Baganator
local BAGANATOR_ID = "situationalgear_biome"
local function hasBaganator() return type(rawget(_G, "Baganator")) == "table" and Baganator.API and Baganator.API.RegisterCornerWidget end

if hasBaganator() then
  pcall(Baganator.API.RegisterCornerWidget, "Biome bonus (Situational Gear)", BAGANATOR_ID,
    function(badge, details)
      if not details or not details.itemID then return nil end
      return paint(badge, details.itemID)
    end,
    function(button)
      local b = makeBadge(button)
      b.padding = 0.5
      return b
    end,
    { corner = "bottom_left", priority = 1 })
end

local function refreshBaganator()
  if hasBaganator() and Baganator.API.RequestItemButtonsRefresh then
    local reason = Baganator.Constants and Baganator.Constants.RefreshReason and Baganator.Constants.RefreshReason.ItemWidgets
    pcall(Baganator.API.RequestItemButtonsRefresh, reason and { reason } or nil)
  end
end

------------------------------------------------------------------ standard container buttons (Blizzard, EllesmereUI Bags, ...)
local buttons = setmetatable({}, { __mode = "k" })   -- container item buttons found so far

local function bagSlotOf(btn)
  local bag = btn.GetBagID and Safe(btn:GetBagID())
  if type(bag) ~= "number" then
    local p = btn:GetParent()
    bag = p and p.GetID and p:GetID()
  end
  local slot = btn.GetID and btn:GetID()
  if type(bag) == "number" and type(slot) == "number" and slot > 0 then return bag, slot end
end

-- ContainerFrameItemButtonTemplate (Blizzard bags, EllesmereUI Bags and most others); Baganator's own are skipped
local function isContainerButton(fr)
  return type(fr) == "table" and type(fr.BGR) ~= "table" and type(fr.GetBagID) == "function" and type(fr.GetID) == "function"
end

local queue   -- defined below
local function adopt(btn)
  if buttons[btn] then return end
  buttons[btn] = true
  if btn.HookScript then pcall(btn.HookScript, btn, "OnShow", function() queue(false) end) end
end

-- walk the visible frames for container buttons not known yet (a bag window just opened)
local function walk(fr, depth)
  if depth > 10 or (fr.IsForbidden and fr:IsForbidden()) then return end
  for _, c in ipairs({ fr:GetChildren() }) do
    if not (c.IsForbidden and c:IsForbidden()) and c.IsShown and c:IsShown() then
      if isContainerButton(c) then adopt(c) else walk(c, depth + 1) end
    end
  end
end

local function findButtons()
  if UIParent and UIParent.GetChildren then pcall(walk, UIParent, 0) end
end

local function iconMatches(btn, info)
  local name = btn.GetName and btn:GetName()
  local tex = rawget(btn, "icon") or rawget(btn, "Icon") or (name and rawget(_G, name .. "IconTexture"))
  if type(tex) ~= "table" or type(tex.GetTextureFileID) ~= "function" then return true end
  local shown, want = tex:GetTextureFileID(), Safe(info.iconFileID)
  return not (shown and want) or shown == want
end

local function badgeButton(btn)
  if not btn:IsVisible() then return end
  local bag, slot = bagSlotOf(btn)
  local info = bag and C_Container.GetContainerItemInfo(bag, slot)
  local id = info and Safe(info.itemID)
  if id and not iconMatches(btn, info) then id = nil end            -- not the item this button shows: leave it alone
  if not id or not badgeBiome(id) then
    if btn.sgBadge then btn.sgBadge:Hide() end
    return
  end
  local sig = id .. ":" .. tostring(S.CurrentBiome()) .. ":" .. tostring(SG.db.bagBadges)
  if btn.sgBadge and btn.sgSig == sig and btn.sgBadge:IsShown() then return end
  btn.sgSig = sig
  if not btn.sgBadge then
    btn.sgBadge = makeBadge(btn)
    btn.sgBadge:SetPoint("BOTTOMLEFT", 2, 2)
    btn.sgBadge:SetFrameLevel((btn:GetFrameLevel() or 1) + 5)
  end
  paint(btn.sgBadge, id)
end

local function refreshButtons(find)
  if find then findButtons() end
  for btn in pairs(buttons) do pcall(badgeButton, btn) end
end

------------------------------------------------------------------ keeping badges current
local pending
function queue(find)
  if pending then pending.find = pending.find or find; return end
  pending = { find = find }
  C_Timer.After(0.1, function()
    local p = pending
    pending = nil
    refreshButtons(p.find)
    refreshBaganator()
  end)
end

function SG:RefreshBadges() queue(true) end

SG:On("BAG_UPDATE_DELAYED", function() queue(false) end)
SG:Listen("INVENTORY_CHANGED", function() queue(false) end)
SG:Listen("CONTEXT_CHANGED", function() queue(false) end)   -- the coloured edge follows the biome you're in

-- bags opening: look for (new) buttons
local function hookOpeners()
  if not hooksecurefunc then return end
  for _, fn in ipairs({ "ToggleAllBags", "OpenAllBags", "ToggleBackpack", "OpenBackpack", "ToggleBag", "OpenBag" }) do
    if type(rawget(_G, fn)) == "function" then hooksecurefunc(fn, function() queue(true) end) end
  end
  if rawget(_G, "ContainerFrame1") and ContainerFrame1.HookScript then
    ContainerFrame1:HookScript("OnShow", function() queue(true) end)
  end
end
SG:On("PLAYER_LOGIN", function()
  C_Timer.After(1, hookOpeners)
  -- bag addons re-lay their slots without an event (search, sorting, categories): a cheap look once a second
  if C_Timer.NewTicker then
    C_Timer.NewTicker(1, function()
      if not InCombatLockdown() and SG.db and SG.db.bagBadges then refreshButtons(false) end
    end)
  end
end)
-- new container buttons as the game makes them
do
  local mixin = rawget(_G, "ContainerFrameItemButtonMixin")
  if hooksecurefunc and type(mixin) == "table" and type(mixin.OnLoad) == "function" then
    pcall(hooksecurefunc, mixin, "OnLoad", function(self) adopt(self) end)
  end
end
SG:On("BANKFRAME_OPENED", function() queue(true) end)

------------------------------------------------------------------ tooltip line (any bag addon, links, character pane)
local function glyphTag(key)
  local c = S.BIOME[key] or C.text
  return string.format("|T%s%s:12:12:0:0:32:32:0:32:0:32:%d:%d:%d|t", S.MEDIA, key, c[1] * 255, c[2] * 255, c[3] * 255)
end

function SG.TooltipLines(id)
  local d = dataOf(id)
  local out = {}
  if not d then return out end
  local here = SG.ctx and SG.ctx.biomes or {}
  local seen = {}
  for _, a in ipairs(d.area or {}) do
    if S.BIOME[a.c] and not seen[a.c] then
      seen[a.c] = true
      local bonus = SG.BonusText and SG.BonusText(a.s or {}) or nil
      local label = S.BiomeLabel(a.c)
      local tail = (bonus and (bonus .. " while you're in " .. label:lower() .. " areas") or ("bonus in " .. label:lower() .. " areas"))
        .. (here[a.c] and " · active now" or "")
      out[#out + 1] = { glyphTag(a.c) .. " " .. label, tail }
    end
  end
  return out
end

local function addLines(tt, id)
  if not SG.db or not SG.db.tooltipLine or not id or tt.sgDone == id then return end
  local lines = SG.TooltipLines(id)
  if #lines == 0 then return end
  tt.sgDone = id
  tt:AddLine(" ")
  for _, l in ipairs(lines) do
    tt:AddLine(l[1], C.text[1], C.text[2], C.text[3])
    tt:AddLine(l[2], C.sub[1], C.sub[2], C.sub[3], true)
  end
end

local function idFromTooltip(tt, data)
  if type(data) == "table" and type(Safe(data.id)) == "number" then return Safe(data.id) end
  if tt.GetItem then
    local _, link = tt:GetItem()
    link = Safe(link)
    return type(link) == "string" and tonumber(link:match("item:(%d+)")) or nil
  end
end

local function clear(tt) tt.sgDone = nil end

if TooltipDataProcessor and TooltipDataProcessor.AddTooltipPostCall and Enum and Enum.TooltipDataType then
  TooltipDataProcessor.AddTooltipPostCall(Enum.TooltipDataType.Item, function(tt, data)
    if tt == GameTooltip or tt == ItemRefTooltip or (tt.GetName and tt:GetName() and tt:GetName():find("^ShoppingTooltip")) then
      pcall(addLines, tt, idFromTooltip(tt, data))
    end
  end)
  for _, tt in ipairs({ rawget(_G, "GameTooltip"), rawget(_G, "ItemRefTooltip") }) do
    if tt and tt.HookScript then tt:HookScript("OnTooltipCleared", clear) end
  end
else
  for _, tt in ipairs({ rawget(_G, "GameTooltip"), rawget(_G, "ItemRefTooltip") }) do
    if tt and tt.HookScript then
      tt:HookScript("OnTooltipSetItem", function(self) pcall(addLines, self, idFromTooltip(self)) end)
      tt:HookScript("OnTooltipCleared", clear)
    end
  end
end
