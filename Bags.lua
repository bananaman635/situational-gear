-- Bags: marks items with a biome bonus, so you don't vendor or delete them by accident.
--  * a small badge in the bottom-left of the item's slot: its biome (the biome you're in gets a coloured edge), or
--    for creature-type gear the creature type (a bronze edge while your target counts as that type)
--      - Baganator: through its corner-widget API (move or turn it off in Baganator's own icon settings too)
--      - Blizzard bags and bag addons built on the standard container buttons (EllesmereUI Bags): found and badged
--      - atrocityEssentials bags: through its slot painter
--  * a line in the item's tooltip, which works with every bag addon
--  * a "Bonus gear" button: click it to light up everything with a bonus (biome, creature, time of day...) in your
--    bags and the bank, and dim the rest.
--      - atrocityEssentials bags: an icon in its header, made with its own icon-button builder
--      - EllesmereUI Bags: a round icon in its header row, built like its own
--      - Baganator: an icon button in its bottom button row (its own template, styled by its current skin)
--      - other bags: a small tab on top of the bag window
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

-- any bonus at all (biome, creature, enemy group, time of day...), bank items included
local function hasBonus(id)
  if not id then return false end
  if dataOf(id) then return true end
  for _, it in ipairs(SG.char and SG.char.bank and SG.char.bank.items or {}) do
    if it.id == id and it.data then return true end
  end
  return false
end
SG.HasBonus = hasBonus

SG.highlight = false     -- the Bonus gear tab is on (this session only)

-- the glyph to show on an item: the biome you're in if the item is boosted there, else its first biome
local function badgeBiome(id)
  local list = S.ItemBiomes(dataOf(id))
  if #list == 0 then return nil end
  local here = SG.ctx and SG.ctx.biomes or {}
  for _, k in ipairs(list) do if here[k] then return k, true end end
  return list[1], false
end
SG.BadgeBiome = badgeBiome

-- the icon to show on an item: its biome (as above); for gear with a creature-type bonus instead, that creature
-- type (Beast, Undead...), with the coloured edge while SG counts your target as that type
local function badgeKey(id)
  local k, here = badgeBiome(id)
  if k then return k, here, true end
  local d = dataOf(id)
  if not d then return nil end
  local types = SG.recs and SG.recs.situation and SG.recs.situation.types or {}
  local first
  for _, m in ipairs(d.mob or {}) do
    for _, t in ipairs(m.c or {}) do
      local key = SG.CreatureTypes and SG.CreatureTypes[t]
      if key then
        if types[t] then return key, true, false end
        first = first or key
      end
    end
  end
  for _, t in ipairs(d.mobs or {}) do
    local key = SG.CreatureTypes and SG.CreatureTypes[t]
    if key then first = first or key end
  end
  if first then return first, false, false end
end
SG.BadgeKey = badgeKey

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
  local key, here, biome = badgeKey(id)
  if not key or not SG.db or not SG.db.bagBadges then b:Hide(); return false end
  S.SetGlyph(b.glyph, key, biome)
  if here then
    local c = biome and S.BIOME[key] or C.bronze
    b.edge:SetColor(c[1], c[2], c[3], 1); b.edge:Show()
  else
    b.edge:Hide()
  end
  b:Show()
  return true
end

------------------------------------------------------------------ the highlight on one item button
-- bronze edge on bonus gear, the rest dimmed; nothing when the highlight is off or the slot is empty
-- host: the frame to draw over (the item button, or EllesmereUI Bags' text overlay on it). The marks are kept in
-- SG's own table, never written onto the (secure) item button.
local marks = setmetatable({}, { __mode = "k" })   -- host -> { edge = frame, dim = frame }
SG._marks = marks
local function applyMark(host, id, noDim)
  local on = SG.highlight and id ~= nil
  local bonus = on and hasBonus(id)
  local m = marks[host]
  if (bonus or on) and not m then m = {}; marks[host] = m end
  if bonus and not m.edge then
    m.edge = CreateFrame("Frame", nil, host)
    m.edge:SetAllPoints()
    m.edge:SetFrameLevel((host:GetFrameLevel() or 1) + 4)
    S.Border(m.edge, C.bronze[1], C.bronze[2], C.bronze[3], 1, "OVERLAY")
  end
  if m and m.edge then m.edge:SetShown(bonus and true or false) end
  local dim = on and not bonus and not noDim
  if dim and not m.dim then
    m.dim = CreateFrame("Frame", nil, host)
    m.dim:SetAllPoints()
    m.dim:SetFrameLevel((host:GetFrameLevel() or 1) + 3)
    S.Fill(m.dim, 0, 0, 0, 0.68, "OVERLAY")
  end
  if m and m.dim then m.dim:SetShown(dim and true or false) end
end

------------------------------------------------------------------ Baganator
local BAGANATOR_ID = "situationalgear_biome"
local function hasBaganator() return type(rawget(_G, "Baganator")) == "table" and Baganator.API and Baganator.API.RegisterCornerWidget end

if hasBaganator() then
  pcall(Baganator.API.RegisterCornerWidget, "Biome bonus (Situational Gear)", BAGANATOR_ID,
    function(badge, details)
      local btn = badge.sgButton   -- the item button (Baganator moves the badge between parents to hide it)
      if btn then pcall(applyMark, btn, details and details.itemID) end   -- Baganator calls this for every item button
      if not details or not details.itemID then return nil end
      if SG.highlight and hasBonus(details.itemID) and not badgeKey(details.itemID) then
        local g, colored = SG.BonusLabel(dataOf(details.itemID) or {})
        S.SetGlyph(badge.glyph, g or "CHECK", colored, C.bronze)
        badge.edge:SetColor(C.bronze[1], C.bronze[2], C.bronze[3], 1); badge.edge:Show()
        badge:Show()
        return true
      end
      local shown = paint(badge, details.itemID)
      if shown and SG.highlight then badge.edge:SetColor(C.bronze[1], C.bronze[2], C.bronze[3], 1); badge.edge:Show() end
      return shown
    end,
    function(button)
      local b = makeBadge(button)
      b.sgButton = button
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

------------------------------------------------------------------ EllesmereUI Bags
-- Its public overlay hook runs for every slot it paints (bags, bank, grid and list). Badges and the highlight are
-- drawn on the button's text overlay and tracked here, as its notes ask.
local function euiBags() return type(rawget(_G, "EUI_Bags")) == "table" and type(EUI_Bags.RegisterItemOverlayIcon) == "function" end
local euiBadges = setmetatable({}, { __mode = "k" })   -- host -> badge
local euiShown = setmetatable({}, { __mode = "k" })    -- host -> itemID or false, from the last paint
local function euiPaint(btn, data)
  local host = btn and rawget(btn, "_textOverlay")
  if not host then return end
  local id = data and data.info and Safe(data.info.itemID)
  euiShown[host] = id or false
  local b = euiBadges[host]
  if id and badgeKey(id) then
    if not b then
      b = makeBadge(host)
      b:SetPoint("BOTTOMLEFT", 2, 2)
      b:SetFrameLevel((host:GetFrameLevel() or 1) + 5)
      euiBadges[host] = b
    end
    paint(b, id)
  elseif b then
    b:Hide()
  end
  applyMark(host, id or nil)
end
local function euiRepaint()   -- after the highlight or the biome changes: redo what's on screen from the last paint
  for host, id in pairs(euiShown) do
    if id and euiBadges[host] and badgeKey(id) then paint(euiBadges[host], id) end
    applyMark(host, id or nil)
  end
end
if euiBags() then pcall(EUI_Bags.RegisterItemOverlayIcon, "SituationalGear", euiPaint) end
SG.EUIPaint = euiPaint

------------------------------------------------------------------ atrocityEssentials bags
-- Its item buttons sit in a plain holder frame per slot. SG hooks its slot painter and draws the highlight on the
-- holder, and the badge on its overlay frame (rec.ov: a plain frame over the icon that carries its own item level,
-- border and quest marks), so the badge is always drawn above the icon. Nothing goes on its (secure) item buttons.
local function aeBags()
  local ae = rawget(_G, "atrocityEssentials")
  if type(ae) ~= "table" or type(ae.GetModule) ~= "function" then return nil end
  local ok, bg = pcall(ae.GetModule, ae, "Bags", true)
  if ok and type(bg) == "table" and type(bg.Owns) == "function" and bg:Owns() then return bg end
end
SG.AEBags = aeBags
local aeButtons = setmetatable({}, { __mode = "k" })   -- its item buttons: the walker leaves them alone
local aeBadges = setmetatable({}, { __mode = "k" })    -- holder -> badge
local aeShown = setmetatable({}, { __mode = "k" })     -- holder -> itemID or false, from its last paint
local aeFaded = setmetatable({}, { __mode = "k" })     -- holders SG faded (gear without a bonus)
local AE_FADE = 0.25                                     -- the same fade its search gives items that don't match
-- gear without a bonus fades as a whole (icon, quality border, count), like a search miss in its own bags
local function aeFade(holder, id)
  local fade = SG.highlight and id and not hasBonus(id)
  if fade then
    holder:SetAlpha(AE_FADE)
    aeFaded[holder] = true
  elseif aeFaded[holder] then
    aeFaded[holder] = nil
    holder:SetAlpha(1)               -- its next paint puts its own search fade back if one is on
  end
end
local function aePaint(view, rec)
  local holder = type(rec) == "table" and rec.holder
  if not holder then return end
  if rec.btn then aeButtons[rec.btn] = true end
  local r = rec.si and view.slots and view.slots[rec.si]
  local id = r and r.bag == rec.bag and r.slot == rec.slot and Safe(r.itemID) or nil
  aeShown[holder] = id or false
  local b = aeBadges[holder]
  if id and badgeKey(id) then
    local over = rawget(rec, "ov") or holder
    if not b then
      b = makeBadge(over)
      b:SetPoint("BOTTOMLEFT", 2, 2)
      aeBadges[holder] = b
    end
    b:SetFrameLevel((over:GetFrameLevel() or 1) + 2)   -- re-checked each paint: it may re-level its buttons
    paint(b, id)
  elseif b then
    b:Hide()
  end
  applyMark(holder, id, true)
  aeFade(holder, id)
end
SG.AEPaint = aePaint
local aeHooked
local function hookAE()
  local bg = aeBags()
  if aeHooked or not bg or type(bg.PaintSlot) ~= "function" then return end
  aeHooked = true
  hooksecurefunc(bg, "PaintSlot", function(view, rec) pcall(aePaint, view, rec) end)   -- the bank view uses it too
end
local function aeRepaint()
  local unfaded = false
  for holder, id in pairs(aeShown) do
    if id and aeBadges[holder] and badgeKey(id) then paint(aeBadges[holder], id) end
    applyMark(holder, id or nil, true)
    if aeFaded[holder] and not SG.highlight then unfaded = true end
    aeFade(holder, id or nil)
  end
  if unfaded then   -- let it repaint, so a search it has running fades its own misses again
    local bg = aeBags()
    for _, v in ipairs({ bg, bg and rawget(bg, "bank") }) do
      if v and type(v.RequestSearch) == "function" then pcall(v.RequestSearch, v) end
    end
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
  if not id or not badgeKey(id) then
    if btn.sgBadge then btn.sgBadge:Hide() end
    return
  end
  local sit = SG.recs and SG.recs.situation
  local sig = id .. ":" .. tostring(S.CurrentBiome()) .. ":" .. tostring(SG.db.bagBadges) .. ":" .. tostring(sit and sit.label)
  if btn.sgBadge and btn.sgSig == sig and btn.sgBadge:IsShown() then return end
  btn.sgSig = sig
  if not btn.sgBadge then
    btn.sgBadge = makeBadge(btn)
    btn.sgBadge:SetPoint("BOTTOMLEFT", 2, 2)
    btn.sgBadge:SetFrameLevel((btn:GetFrameLevel() or 1) + 5)
  end
  paint(btn.sgBadge, id)
end

-- the Bonus gear highlight on a standard container button
local function markButton(btn)
  local id
  if SG.highlight and btn:IsVisible() then
    local bag, slot = bagSlotOf(btn)
    local info = bag and C_Container.GetContainerItemInfo(bag, slot)
    id = info and Safe(info.itemID)
    if id and not iconMatches(btn, info) then id = nil end
  end
  applyMark(btn, id)
end

local refreshTab   -- defined below
local function refreshButtons(find)
  if find then findButtons() end
  local eui = euiBags()
  for btn in pairs(buttons) do
    if not (eui and rawget(btn, "_textOverlay")) and not aeButtons[btn] then pcall(badgeButton, btn); pcall(markButton, btn) end
  end
  if eui then euiRepaint() end
  if aeHooked then aeRepaint() end
  if refreshTab then pcall(refreshTab) end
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

-- the visible item button showing bag/slot (Blizzard and standard-button bag addons; nil for Baganator's own)
local function visibleButton(bag, slot)
  for btn in pairs(buttons) do
    if btn.IsVisible and btn:IsVisible() then
      local b, s = bagSlotOf(btn)
      if b == bag and s == slot then return btn end
    end
  end
end
function SG.ContainerButton(bag, slot)
  findButtons()
  return visibleButton(bag, slot)
end

------------------------------------------------------------------ the Bonus gear tab on the bag window
-- the top-level frame (a child of UIParent) holding this button
local function topFrame(btn)
  local fr, guard = btn, 0
  while fr and fr.GetParent and guard < 20 do
    local p = fr:GetParent()
    if not p or p == UIParent then return fr end
    fr, guard = p, guard + 1
  end
end
SG.TopFrame = topFrame

-- your bag window: found through one of your bag slots' buttons, else the default bags
local function bagWindow()
  for bag = 0, (NUM_BAG_SLOTS or 4) do
    for slot = 1, (Safe(C_Container.GetContainerNumSlots(bag)) or 0) do
      local btn = visibleButton(bag, slot)
      if btn then return topFrame(btn) end
    end
  end
  for _, name in ipairs({ "ContainerFrameCombinedBags", "ContainerFrame1" }) do
    local fr = rawget(_G, name)
    if fr and fr.IsVisible and fr:IsVisible() then return fr end
  end
end

local tab, bagButton, euiButton, aeButton
function SG:SetHighlight(on)
  SG.highlight = on and true or false
  if tab then tab:Paint() end
  if aeButton then aeButton:Paint() end
  if bagButton then bagButton:Paint() end
  if euiButton then euiButton:Paint() end
  refreshButtons(false)
  refreshBaganator()
end

local function makeTab()
  tab = CreateFrame("Button", "SituationalGearBagTab", UIParent)
  tab:SetHeight(28)
  tab:SetFrameStrata("HIGH")
  tab.bg = S.Fill(tab, 18 / 255, 15 / 255, 12 / 255, 0.97, "BACKGROUND")
  tab.hl = S.Fill(tab, 1, 1, 1, 0.05, "BORDER"); tab.hl:Hide()
  tab.border = S.Border(tab, 1, 1, 1, 0.08)
  tab.glyph = S.Glyph(tab, 14)
  tab.glyph:SetPoint("LEFT", 12, 0)
  tab.text = S.Text(tab, 13, C.name)
  tab.text:SetPoint("LEFT", tab.glyph, "RIGHT", 8, 0)
  tab.text:SetText("Bonus gear")
  tab:SetWidth(math.floor((tab.text:GetStringWidth() or 60) + 56 + 0.5))
  function tab:Paint()
    local on = SG.highlight
    if on then
      self.bg:SetVertexColor(C.bronze[1], C.bronze[2], C.bronze[3], 0.28)
      self.border:SetColor(C.bronze[1], C.bronze[2], C.bronze[3], 0.6)
    else
      self.bg:SetVertexColor(18 / 255, 15 / 255, 12 / 255, 0.97)
      self.border:SetColor(1, 1, 1, 0.08)
    end
    local c = on and { 1, 1, 1 } or C.name
    self.text:SetTextColor(c[1], c[2], c[3])
    S.SetGlyph(self.glyph, "NIGHT", false, c)
  end
  tab:SetScript("OnClick", function() SG:SetHighlight(not SG.highlight) end)
  tab:SetScript("OnEnter", function(self)
    self.hl:Show()
    if GameTooltip then
      GameTooltip:SetOwner(self, "ANCHOR_TOPRIGHT")
      GameTooltip:SetText("Bonus gear")
      GameTooltip:AddLine("Light up gear with a biome, creature or time of day bonus", C.sub[1], C.sub[2], C.sub[3], true)
      GameTooltip:Show()
    end
  end)
  tab:SetScript("OnLeave", function(self) self.hl:Hide(); if GameTooltip then GameTooltip:Hide() end end)
  tab:Paint()
  tab:Hide()
end

-- Baganator: an icon button in its bottom row, made from its own template so its skin styles it like the others
------------------------------------------------------------------ atrocityEssentials bags: an icon in its header
-- Made with its own icon-button builder (same plate, size, hover and tooltip as its view / bags / keyring icons),
-- placed after them on the left; tinted in its accent colour while on, like its keyring icon.
local function aeAccent()
  local ae = rawget(_G, "atrocityEssentials")
  local ns = ae and ae.NS
  if ns and type(ns.ResolveAccent) == "function" then
    local ok, r, g, b = pcall(ns.ResolveAccent, ns)
    if ok and r then return r, g, b end
  end
  return C.bronze[1], C.bronze[2], C.bronze[3]
end

local function placeAEButton()
  local bg, b = aeBags(), aeButton
  if not bg or not b then return end
  local want = SG.db and SG.db.bagTab ~= false
  b:SetShown(want)
  local anchor
  for _, k in ipairs({ "keyringBtn", "reagentBtn", "bagsBtn", "viewBtn" }) do
    local f = rawget(bg, k)
    if f and f.IsShown and f:IsShown() then anchor = f; break end
  end
  if not anchor then return end
  b:ClearAllPoints()
  b:SetPoint("LEFT", anchor, "RIGHT", 3, 0)
end

function SG.SetupAEButton()
  local bg = aeBags()
  if aeButton or not bg or type(bg.IconButton) ~= "function" or not rawget(bg, "header") then return aeButton end
  local ok, b = pcall(bg.IconButton, bg.header, S.MEDIA .. "NIGHT", "Bonus gear", function() SG:SetHighlight(not SG.highlight) end)
  if not ok or not b then return nil end
  b._tip = function(self)
    GameTooltip:SetText("Bonus gear", 1, 1, 1)
    GameTooltip:AddLine(SG.highlight and "Click to show everything again."
      or "Light up gear with a biome, creature or time of day bonus.", 0.68, 0.68, 0.68, true)
  end
  function b:Paint()
    self._on = SG.highlight or nil
    if self.tex then
      if SG.highlight then self.tex:SetVertexColor(aeAccent()) else self.tex:SetVertexColor(0.85, 0.85, 0.85) end
    end
  end
  b:Paint()
  aeButton = b
  for _, fn in ipairs({ "UpdateKeyringButton", "UpdateReagentButton", "UpdateViewButton" }) do
    if type(bg[fn]) == "function" then hooksecurefunc(bg, fn, placeAEButton) end
  end
  if bg.win and bg.win.HookScript then
    bg.win:HookScript("OnShow", placeAEButton)
    bg.win:HookScript("OnHide", function() if SG.highlight then SG:SetHighlight(false) end end)   -- bags closed
  end
  placeAEButton()
  return b
end

------------------------------------------------------------------ EllesmereUI Bags: an icon in its header row
-- Built like its own header icons on Forever (Protect, Keyring): a dark disc, the icon, the gold bag-slot rim;
-- tinted in your EllesmereUI accent while on. Placed left of its other icons after each of its header layouts.
local function placeEuiButton()
  local b, header = euiButton, EUI_Bags._bagsBtn and EUI_Bags._bagsBtn:GetParent()
  if not b or not header then return end
  local want = SG.db and SG.db.bagTab ~= false
  b:SetShown(want)
  if not want then return end
  local search = EUI_Bags._searchBox
  local edge
  if search and search.GetNumPoints and search:GetNumPoints() >= 2 then
    local _, rel = search:GetPoint(2)          -- Forever: the search box runs up to the leftmost icon
    edge = rel
  end
  edge = edge or rawget(EUI_Bags, "_hdrEdge") or EUI_Bags._bagsBtn
  if edge == b then return end
  b:ClearAllPoints()
  b:SetPoint("RIGHT", edge, "LEFT", -6, 0)
  if search and search.GetNumPoints and search:GetNumPoints() >= 2 then
    search:SetPoint("RIGHT", b, "LEFT", -6, 0)
  else
    EUI_Bags._hdrEdge = b
    if EUI_Bags.FitHeaderText then pcall(EUI_Bags.FitHeaderText, EUI_Bags) end
  end
end

function SG.SetupEllesmereButton()
  if euiButton or not euiBags() or not EUI_Bags._bagsBtn or type(EUI_Bags.SyncHeaderIcons) ~= "function" then return euiButton end
  local EUI = rawget(_G, "EllesmereUI")
  local b = CreateFrame("Button", "SituationalGearEUIButton", EUI_Bags._bagsBtn:GetParent())
  b:SetSize(22, 22)
  b:SetAlpha(0.9)
  local disc = b:CreateTexture(nil, "BACKGROUND")
  disc:SetColorTexture(0.26, 0.23, 0.2)
  disc:SetSize(18, 18)
  disc:SetPoint("CENTER", -1, 1)
  local mask = b.CreateMaskTexture and b:CreateMaskTexture()
  if mask then
    mask:SetTexture("Interface\\CharacterFrame\\TempPortraitAlphaMask", "CLAMPTOBLACKADDITIVE", "CLAMPTOBLACKADDITIVE")
    mask:SetAllPoints(disc)
    disc:AddMaskTexture(mask)
  end
  b.icon = b:CreateTexture(nil, "ARTWORK")
  b.icon:SetTexture(S.MEDIA .. "NIGHT")
  b.icon:SetSize(12, 12)
  b.icon:SetPoint("CENTER", -1, 1)
  local rim = b:CreateTexture(nil, "OVERLAY")
  rim:SetAtlas("bag-border")
  rim:SetSize(24, 24)
  rim:SetPoint("CENTER")
  function b:Paint()
    if SG.highlight and EUI and EUI.GetAccentColor then self.icon:SetVertexColor(EUI.GetAccentColor())
    else self.icon:SetVertexColor(1, 1, 1) end
  end
  local tip = "Bonus gear: light up gear with a biome, creature or time of day bonus. Click again to turn it off."
  b:SetScript("OnEnter", function(self)
    self:SetAlpha(1)
    if EUI and EUI.ShowWidgetTooltip then EUI.ShowWidgetTooltip(self, tip) end
  end)
  b:SetScript("OnLeave", function(self)
    self:SetAlpha(0.9)
    if EUI and EUI.HideWidgetTooltip then EUI.HideWidgetTooltip() end
  end)
  b:SetScript("OnClick", function()
    if EUI and EUI.HideWidgetTooltip then EUI.HideWidgetTooltip() end
    SG:SetHighlight(not SG.highlight)
  end)
  b:SetScript("OnDoubleClick", function() end)   -- a double-click is one press, like its own icons
  b:Paint()
  euiButton = b
  hooksecurefunc(EUI_Bags, "SyncHeaderIcons", placeEuiButton)
  EUI_Bags:HookScript("OnHide", function() if SG.highlight then SG:SetHighlight(false) end end)   -- bags closed
  if not InCombatLockdown() then pcall(EUI_Bags.SyncHeaderIcons, EUI_Bags) end
  placeEuiButton()
  return b
end

function SG.SetupBaganatorButton()
  if euiBags() or aeBags() then return nil end            -- EllesmereUI Bags draws the bags: its own header gets the button
  if bagButton or not hasBaganator() or type(Baganator.API.RegisterRegion) ~= "function" then return bagButton end
  local ok, b = pcall(CreateFrame, "Button", "SituationalGearBaganatorButton", UIParent, "BaganatorTooltipIconButtonTemplate")
  if not ok or not b then return nil end
  b.Icon = b:CreateTexture(nil, "ARTWORK")
  b.Icon:SetSize(14, 14)
  b.Icon:SetPoint("CENTER")
  b.Icon:SetTexture(S.MEDIA .. "NIGHT")
  b.tooltipHeader = "Bonus gear"
  b.tooltipText = "Light up gear with a biome, creature or time of day bonus. Click again to turn it off."
  function b:Paint()
    local on = SG.highlight
    local c = on and C.bronze or { 1, 1, 1 }
    self.Icon:SetVertexColor(c[1], c[2], c[3], 1)
    if on then self:LockHighlight() else self:UnlockHighlight() end
  end
  b:SetScript("OnClick", function() SG:SetHighlight(not SG.highlight) end)
  b:HookScript("OnHide", function() if SG.highlight then SG:SetHighlight(false) end end)   -- bags closed: start fresh
  if Baganator.Skins and Baganator.Skins.AddFrame then pcall(Baganator.Skins.AddFrame, "IconButton", b, { "situationalgear" }) end
  b:Paint()
  b:SetShown(SG.db and SG.db.bagTab ~= false)
  if not pcall(Baganator.API.RegisterRegion, "Situational Gear", "situationalgear_bonus", "backpack", "bottom_left", b) then
    b:Hide(); return nil
  end
  bagButton = b
  if Baganator.API.RequestLayoutUpdate then pcall(Baganator.API.RequestLayoutUpdate) end
  return b
end

-- shows the tab on top of the bag window while it's open (bags other than Baganator)
function refreshTab()
  if aeBags() then
    hookAE()
    if not aeButton then pcall(SG.SetupAEButton) end
    if aeButton and aeButton:IsShown() ~= (SG.db and SG.db.bagTab ~= false) then placeAEButton() end
    if tab then tab:Hide() end
    return
  end
  if euiBags() then
    if not euiButton and EUI_Bags._bagsBtn and not InCombatLockdown() then pcall(SG.SetupEllesmereButton) end
    if euiButton and euiButton:IsShown() ~= (SG.db and SG.db.bagTab ~= false) and not InCombatLockdown() then
      if SG.db.bagTab ~= false then placeEuiButton() else euiButton:Hide(); pcall(EUI_Bags.SyncHeaderIcons, EUI_Bags) end
    end
    if tab then tab:Hide() end
    return
  end
  if bagButton then   -- Baganator has its own button; follow the Display switch
    local want = SG.db and SG.db.bagTab ~= false
    if bagButton:IsShown() ~= want then
      bagButton:SetShown(want)
      if Baganator.API.RequestLayoutUpdate then pcall(Baganator.API.RequestLayoutUpdate) end
    end
    if tab then tab:Hide() end
    return
  end
  if not SG.db or SG.db.bagTab == false or InCombatLockdown() then if tab then tab:Hide() end return end
  local win = bagWindow()
  if not win then
    if tab then tab:Hide() end
    if SG.highlight and not (SG.bank and SG.bank.open) then SG.highlight = false end   -- bags closed: start fresh next time
    return
  end
  if not tab then makeTab() end
  if tab.win ~= win then
    tab:ClearAllPoints()
    tab:SetPoint("BOTTOMRIGHT", win, "TOPRIGHT", -8, 0)
    tab.win = win
  end
  tab:Paint()
  tab:Show()
end
SG.RefreshBagTab = function() refreshTab() end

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
  C_Timer.After(0, function() pcall(SG.SetupBaganatorButton) end)
  C_Timer.After(0.5, function() if not InCombatLockdown() then pcall(SG.SetupEllesmereButton) end end)
  C_Timer.After(0.5, function() hookAE(); pcall(SG.SetupAEButton) end)
  -- bag addons re-lay their slots without an event (search, sorting, categories): a cheap look once a second
  if C_Timer.NewTicker then
    C_Timer.NewTicker(1, function()
      if InCombatLockdown() or not SG.db then return end
      if SG.db.bagBadges or SG.highlight then refreshButtons(false) else pcall(refreshTab) end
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
SG:On("PLAYER_REGEN_DISABLED", function() if tab then tab:Hide() end end)

------------------------------------------------------------------ tooltip line (any bag addon, links, character pane)
local function glyphTag(key)
  local c = S.BIOME[key] or C.text
  return string.format("|T%s%s:12:12:0:0:32:32:0:32:0:32:%d:%d:%d|t", S.MEDIA, key, c[1] * 255, c[2] * 255, c[3] * 255)
end

-- conditions that aren't biomes: heading and "where" wording
local COND_HEAD = { NIGHT = "At night", DAY = "During the day", WATER = "In or on water", SPRING = "In spring",
  SUMMER = "In summer", AUTUMN = "In autumn", WINTER = "In winter" }
local COND_WHERE = { NIGHT = "at night", DAY = "during the day", WATER = "while in or on water", SPRING = "in spring",
  SUMMER = "in summer", AUTUMN = "in autumn", WINTER = "in winter" }
local function condHead(c)
  if S.BIOME[c] then return glyphTag(c) .. " " .. S.BiomeLabel(c) end
  local g = (c == "NIGHT" or c == "DAY") and string.format("|T%s%s:12:12|t ", S.MEDIA, c) or ""
  return g .. (COND_HEAD[c] or c)
end
local function condWhere(c)
  if S.BIOME[c] then return "while you're in " .. S.BiomeLabel(c):lower() .. " areas" end
  return COND_WHERE[c] or ("when " .. c:lower())
end
local FAM_PLURAL = { DWARF = "Dwarves", ELF = "Elves", WOLF = "Wolves", UNDEAD = "Undead", NAGA = "Naga", SWINE = "Swine",
  WORGEN = "Worgen", AQUATIC = "Aquatic enemies" }
local function famName(f)            -- "EARTH_ELEMENTAL" -> "Earth elementals"
  if FAM_PLURAL[f] then return FAM_PLURAL[f] end
  local s = f:lower():gsub("_", " ")
  return (s:gsub("^%l", string.upper)) .. "s"
end
local function joinAnd(t)
  if #t <= 1 then return t[1] or "" end
  return table.concat(t, ", ", 1, #t - 1) .. " and " .. t[#t]
end

-- a proc with known numbers that grows against creature types (Draconic Infused Emblem): only what grows, since the
-- item's own tooltip already says what the proc does: "its proc's spell damage is doubled to +70 against dragonkin"
local function procSummary(d)
  for _, fx in ipairs(d.fx or {}) do
    if fx.s and fx.xon and fx.x and fx.s[fx.xon] then
      local mult, ids = nil, {}
      for t, m in pairs(fx.x) do ids[#ids + 1] = t; mult = mult or m end
      table.sort(ids)
      local amt = fx.s[fx.xon]
      return string.format("its %s %s is %s to +%s against %s", fx.trig == "use" and "on-use" or "proc's",
        SG.StatName(fx.xon), SG.MultWord(mult), tostring(amt * mult), (SG.TypesPlural(ids)):lower())
    end
  end
end

function SG.TooltipLines(id)
  local d = dataOf(id)
  local out = {}
  if not d then return out end
  local sit = SG.recs and SG.recs.situation or {}
  local here = SG.ctx and SG.ctx.biomes or {}
  local function on(c) return here[c] or (sit.conds and sit.conds[c]) end
  local seen = {}
  for _, a in ipairs(d.area or {}) do
    if (S.BIOME[a.c] or COND_HEAD[a.c]) and not seen[a.c] then
      seen[a.c] = true
      local bonus = SG.BonusLong and SG.BonusLong(a.s or {}, d.b, d.guessed) or nil
      local tail = (bonus and (bonus .. " " .. condWhere(a.c)) or ("bonus " .. condWhere(a.c)))
        .. (on(a.c) and " · active now" or "")
      out[#out + 1] = { condHead(a.c), tail }
    end
  end
  local types = sit.types or {}   -- what SG counts right now (Raids only / Open world too)
  for _, m in ipairs(d.mob or {}) do
    local bonus = SG.BonusLong and SG.BonusLong(m.s or {}, d.b, d.guessed) or nil
    local who = SG.TypesPlural and SG.TypesPlural(m.c) or "?"
    local on = false
    for _, t in ipairs(m.c or {}) do if types[t] then on = true end end
    if bonus then
      out[#out + 1] = { "Against " .. who, bonus .. " against " .. who:lower() .. (on and " · active now" or "") }
    end
  end
  -- bonuses that aren't a fixed stat (a proc, an on-use, "this chance is doubled in Wasteland and Haunted areas"):
  -- the game's own sentence (Data/Effects.lua), or a proc's numbers, or at least where it works
  local proc = procSummary(d)
  local sentence = SG.Effects and SG.Effects[id]
  if #out == 0 or proc or (sentence and d.fx) then
    local head, active, where
    local biomes, others, heads = {}, {}, {}
    for _, c in ipairs(d.conds or {}) do
      if S.BIOME[c] or COND_HEAD[c] then
        if #heads == 0 then heads[1] = condHead(c) else heads[#heads + 1] = S.BIOME[c] and S.BiomeLabel(c) or COND_HEAD[c] end
        if S.BIOME[c] then biomes[#biomes + 1] = S.BiomeLabel(c):lower() else others[#others + 1] = COND_WHERE[c] end
        active = active or on(c)
      end
    end
    if #heads > 0 then
      head = table.concat(heads, " · ")
      local w = {}
      if #biomes > 0 then w[1] = "in " .. joinAnd(biomes) .. " areas" end
      if #others == 4 and d.conds and #d.conds == 4 then others = { "in every season" } end
      for _, o in ipairs(others) do w[#w + 1] = o end
      where = table.concat(w, " or ")
      if #others == 1 and others[1] == "in every season" then head = "Every season" end
    end
    if not head and d.mobs and #d.mobs > 0 then
      local who = SG.TypesPlural(d.mobs)
      head, where = "Against " .. who, "against " .. who:lower()
      for _, t in ipairs(d.mobs) do if types[t] then active = true end end
    end
    if not head and d.fams and #d.fams > 0 then
      local n = {}
      for _, f in ipairs(d.fams) do n[#n + 1] = famName(f); if sit.fams and sit.fams[f] then active = true end end
      head, where = "Against " .. table.concat(n, " / "), "against " .. joinAnd(n):lower()
    end
    if head then
      local tail = proc or sentence or ("its bonus works " .. where)
      out[#out + 1] = { head, tail:sub(1, 1):upper() .. tail:sub(2) .. (active and " · active now" or "") }
    end
  end
  return out
end

------------------------------------------------------------------ the bonus written into the game's own green line
-- "Equip: Increases damage and healing ... by up to 8. This effect is tripled in Forest and Grassland areas." becomes
-- "Equip: ... by up to 8. 24 in Forest and Grassland areas. (Inactive)" with the second part grey, or, in a forest,
-- "Equip: ... by up to 24 in Forest and Grassland areas. 8 elsewhere. (Active)" with the 24 in white.
-- Only the line's text changes: the font and size stay the tooltip's own. A wording SG doesn't recognise keeps the
-- game's sentence, with the part that isn't on in grey.
local GREY, WHITE = "|cff808080", "|cffffffff"
local MULT = { doubled = 2, tripled = 3, quadrupled = 4 }
local PREFIXES = { ["Equip"] = true, ["Use"] = true, ["Chance on hit"] = true }
-- words the game uses for each condition (lower case)
local COND_WORDS = {
  FOREST = { "forest" }, SNOWY = { "snowy" }, MOUNTAIN = { "mountainous" }, SWAMP = { "swamp" }, HAUNTED = { "haunted" },
  CAVERN = { "cavern", "underground" }, STRONGHOLD = { "stronghold", "cities" }, WASTELAND = { "wasteland" },
  DESERT = { "desert" }, VOLCANIC = { "volcanic" }, NIGHT = { "night" }, DAY = { "during the day" }, WATER = { "water" },
  SPRING = { "spring" }, SUMMER = { "summer" }, AUTUMN = { "autumn" }, WINTER = { "winter" },
}
local ELSEWHERE = { NIGHT = "during the day", DAY = "at night", WATER = "out of water" }

local function fmtNum(v)
  if v == math.floor(v) then return tostring(math.floor(v)) end
  return (string.format("%.1f", v):gsub("%.0$", ""))
end

-- every number in the text: { s, e (incl. a "%"), v, pct, after }
local function numbers(text)
  local t, i = {}, 1
  while true do
    local s, e = text:find("%d+", i)
    if not s then break end
    if text:sub(e + 1, e + 1) == "." and text:sub(e + 2, e + 2):match("%d") then e = select(2, text:find("^%d+", e + 2)) end
    local v = tonumber(text:sub(s, e))
    local pct = text:sub(e + 1, e + 1) == "%"
    if pct then e = e + 1 end
    t[#t + 1] = { s = s, e = e, v = v, pct = pct, after = text:sub(e + 1):lower() }
    i = e + 1
  end
  return t
end
local function isTime(n)
  local a = n.after
  return n.pct == false and (a:find("^%s*sec") or a:find("^%s*min") or a:find("^%s*yd") or a:find("^%s*yard") or a:find("^%s*hour")) and true or false
end
local function isDamage(n)
  local a = n.after
  return (a:find("^%s+[%a%-]*%s*damage") or a:find("^%s+to%s+%d+%s+[%a%-]*%s*damage") or a:find("^%s+life")) and true or false
end
local function show(n, v) return fmtNum(v) .. (n.pct and "%" or "") end

-- the values as words: "24", "44 and 14", "168 to 252"
local function listOf(text, picked, vals)
  local w = {}
  for k, n in ipairs(picked) do
    w[#w + 1] = vals[k]
    if k < #picked then
      local between = text:sub(n.e + 1, picked[k + 1].s - 1)
      w[#w + 1] = between:match("^%s+to%s+$") and " to " or " and "
    end
  end
  return table.concat(w)
end

-- the text with the picked numbers replaced (white when asked)
local function swapNums(text, picked, vals, white)
  local out = text
  for k = #picked, 1, -1 do
    local n = picked[k]
    local v = white and (WHITE .. vals[k] .. "|r") or vals[k]
    out = out:sub(1, n.s - 1) .. v .. out:sub(n.e + 1)
  end
  return out
end

-- main: the sentence(s) that always apply; picked numbers grow to boosted values "where" (in X areas / to Undead)
local function grown(main, picked, boosted, where, elsewhere)
  local base = {}
  for k, n in ipairs(picked) do base[k] = show(n, n.v) end
  local againstWhere = where:gsub("^to ", "against ")
  local onMain = swapNums(main, picked, boosted, true):gsub("%.$", "") .. " " .. againstWhere .. "."
  return {
    off = { main, listOf(main, picked, boosted) .. " " .. where .. "." },
    on = { onMain, listOf(main, picked, base) .. " " .. elsewhere .. "." },
  }
end

local function pick(main, kind, noun)
  local p = {}
  for _, n in ipairs(numbers(main)) do
    if kind == "chance" then if n.pct then p[1] = n; break end
    elseif kind == "damage" then if isDamage(n) then p[#p + 1] = n end
    elseif kind == "additional" then if isDamage(n) and main:sub(1, n.s - 1):find("additional%s+$") then p[#p + 1] = n end
    elseif kind == "noun" then
      if n.after:find("^%s+" .. noun) or n.after:find("^%s+to%s+%d+%s+" .. noun) then p[#p + 1] = n end
    elseif not isTime(n) then p[#p + 1] = n end
  end
  return p
end

local function multiplied(main, kind, mult, where, elsewhere, noun)
  local p = pick(main, kind, noun)
  if #p == 0 or not mult then return nil end
  local b = {}
  for k, n in ipairs(p) do b[k] = show(n, n.v * mult) end
  return grown(main, p, b, where, elsewhere)
end

local function added(main, extra, stat, where, elsewhere)
  local key = stat:match("(%a+)%s*$")
  if not key or not main:lower():find(key:lower(), 1, true) then return nil end
  local p = pick(main, "all")
  if #p == 0 then return nil end
  return grown(main, { p[1] }, { show(p[1], p[1].v + extra) }, where, elsewhere)
end

-- the body split into sentences ("2.5%" and "$d." stay whole)
local function sentences(body)
  local t, rest = {}, body
  while true do
    local s, r = rest:match("^(.-[%.!])%s+(%S.*)$")
    if not s then t[#t + 1] = rest; break end
    t[#t + 1] = s; rest = r
  end
  return t
end

-- a bonus for one stat only, added after the main text: "70 spell damage against Dragonkin."
local function appended(main, value, stat, where)
  local tail = value .. " " .. stat .. " " .. where .. "."
  return { off = { main, tail }, on = { main .. " " .. WHITE .. value .. "|r " .. stat .. " " .. where .. "." } }
end

-- one condition sentence after the main text: "This effect is tripled in Forest and Grassland areas."
local function condRule(main, c, elsewhere)
  -- "This spell damage increase is doubled against Dragonkin." (up to 35 -> 70 spell damage)
  local st, mw, wh = c:match("^This (.-) increase is (%a+) (against .-)%.$")
  if st and MULT[mw] then
    local p = pick(main, "all")[1]
    if p then return appended(main, show(p, p.v * MULT[mw]), st, wh) end
  end
  -- "Grants an additional 18 spell damage against Demons." (up to 18 -> 36 spell damage)
  local ex
  ex, st, wh = c:match("^Grants an additional (%d+) (.-) (against .-)%.$")
  if ex then
    local p = pick(main, "all")[1]
    if p then return appended(main, show(p, p.v + tonumber(ex)), st, wh) end
  end
  local w, where = c:match("^This effect is (%a+) (.-)%.$")
  if w then return multiplied(main, "all", MULT[w], where, elsewhere) end
  w, where = c:match("^Effect and duration are (%a+) (.-)%.$")
  if w then return multiplied(main, "all", MULT[w], where, elsewhere) end
  w, where = c:match("^This chance is (%a+) (.-)%.$")
  if w then return multiplied(main, "chance", MULT[w], where, elsewhere) end
  for _, pat in ipairs({ "^Deals (%d+) times as much damage (to .-)%.$", "^This effect deals (%d+) times as much damage (to .-)%.$",
      "^Inflicts (%d+) times as much damage (to .-)%.$" }) do
    w, where = c:match(pat)
    if w then return multiplied(main, "damage", tonumber(w), where, elsewhere) end
  end
  local who
  w, who = c:match("^This additional .- deals (%d+) times as much damage (to .-)%.$")
  if w then return multiplied(main, "additional", tonumber(w), who, elsewhere) end
  who, w = c:match("^(.-) targets take (%d+)x damage%.$")
  if who then return multiplied(main, "damage", tonumber(w), "to " .. who .. " targets", elsewhere) end
  who, w = c:match("^(.-) take (%d+) times as much damage")
  if who then return multiplied(main, "damage", tonumber(w), "to " .. who, elsewhere) end
  local phrase
  phrase, where = c:match("^Number of (.-) is halved (in .-)%.$")
  if phrase then
    local r = multiplied(main, "noun", 0.5, where, elsewhere, (phrase:match("^%a+") or ""):lower())
    if r then                                   -- "3 to 4 spells or attacks in Snowy areas."
      r.off[2] = r.off[2]:gsub("^([%d%.%% toand]-) (in )", "%1 " .. phrase .. " %2", 1)
      r.on[2] = r.on[2]:gsub("^([%d%.%% toand]-) (elsewhere)", "%1 " .. phrase .. " %2", 1)
    end
    return r
  end
  w, where = c:match("^Restores (%d+) times as much (if attacking .-)%.$")
  if w then return multiplied(main, "all", tonumber(w), where, elsewhere) end
  w, where = c:match("^Damage is (%a+) (against .-)%.$")
  if w then return multiplied(main, "damage", MULT[w], where, elsewhere) end
  local extra, stat
  extra, stat, where = c:match("^Gain an additional (%d+) (.-) (in .-)%.$")
  if extra then return added(main, tonumber(extra), stat, where, elsewhere) end
  extra, where = c:match("^Restores an additional (%d+) Mana per 5 sec (in .-)%.$")
  if extra then return added(main, tonumber(extra), "Mana", where, elsewhere) end
  local place
  place, extra, stat = c:match("^In (.-) areas, gain an additional (%d+) (.-)%.$")
  if place then return added(main, tonumber(extra), stat, "in " .. place .. " areas", elsewhere) end
end

-- body without its "Equip:" -> { off = { main, other }, on = { main, other } } or nil. Sentences before the
-- condition are the main text; sentences after it stay with the main text, before the grey part.
local function rewrite(body, elsewhere)
  local ss = sentences(body)
  for j = 1, #ss do
    local r
    if j >= 2 then r = condRule(table.concat(ss, " ", 1, j - 1), ss[j], elsewhere) end
    if not r then                                  -- "Attack Power by 100, and Attack Power against Undead by an additional 100"
      local st, who, ex = ss[j]:match("([%a][%a ]-) against ([%a][%a%-]*) by an additional (%d+)")
      local base
      if st then st = st:gsub("^and ", ""); base = ss[j]:match(st .. " by (%d+)") end
      if not st then                               -- "30 Attack Power, and 36 additional Attack Power against Dragonkin"
        ex, st, who = ss[j]:match("(%d+) additional ([%a][%a ]-) against ([%a][%a%-]*)")
        if st then base = ss[j]:match("(%d+) " .. st) end
      end
      if st and base then
        r = appended(table.concat(ss, " ", 1, j), fmtNum(tonumber(base) + tonumber(ex)), st, "against " .. who)
      end
    end
    if not r then                                  -- "+12 Attack Power, doubled against Undead targets."
      local m, w, where = ss[j]:match("^(.-), (%a+) (against .-)%.$")
      if m and MULT[w] then
        r = multiplied(m .. ".", "all", MULT[w], where, elsewhere)
        if r and j > 1 then
          local head = table.concat(ss, " ", 1, j - 1) .. " "
          r.off[1], r.on[1] = head .. r.off[1], head .. r.on[1]
        end
      end
    end
    if r then
      if j < #ss then
        local tail = " " .. table.concat(ss, " ", j + 1)
        r.off[1], r.on[1] = r.off[1] .. tail, r.on[1] .. tail
      end
      return r
    end
  end
end

-- which of the item's conditions a line talks about: { keys = {...}, on = bool, elsewhere = "..." } or nil
local function lineConds(d, text)
  local low = text:lower()
  local sit = SG.recs and SG.recs.situation or {}
  local here = SG.ctx and SG.ctx.biomes or {}
  local types = sit.types or {}
  local hit, on, elsewhere = false, false, nil
  for _, c in ipairs(d.conds or {}) do
    for _, word in ipairs(COND_WORDS[c] or {}) do
      if low:find(word, 1, true) then
        hit = true
        on = on or (here[c] or (sit.conds and sit.conds[c])) and true or false
        elsewhere = elsewhere or ELSEWHERE[c] or "elsewhere"
        break
      end
    end
  end
  for _, t in ipairs(d.mobs or {}) do
    local word = SG.TypesPlural and SG.TypesPlural({ t }):lower():gsub("s$", "")
    if word and word ~= "" and word ~= "?" and low:find(word, 1, true) then
      hit = true; on = on or (types[t] and types[t] ~= 0) and true or false
      elsewhere = elsewhere or "against others"
    end
  end
  for _, f in ipairs(d.fams or {}) do
    local word = famName(f):lower():gsub("s$", ""):gsub(" enemie$", "")
    if low:find(word, 1, true) then
      hit = true; on = on or (sit.fams and sit.fams[f]) and true or false
      elsewhere = elsewhere or "against others"
    end
  end
  if hit then return { on = on, elsewhere = elsewhere or "elsewhere" } end
end

-- the new text for one tooltip line, or nil to leave it alone
function SG.BonusLineText(id, text)
  local d = dataOf(id)
  if not d or type(text) ~= "string" or text:find("|c", 1, true) then return nil end
  local prefix, body = text:match("^([%a ]+):%s*(.+)$")
  if not prefix or not PREFIXES[prefix] then return nil end
  local cond = lineConds(d, body)
  if not cond then return nil end
  local cd = ""
  local b2, c2 = body:match("^(.-)(%s*%([^()]*Cooldown%))$")
  if b2 then body, cd = b2, c2 end
  local r = rewrite(body, cond.elsewhere)
  local main, other
  if r then
    main, other = r[cond.on and "on" or "off"][1], r[cond.on and "on" or "off"][2]
  elseif #sentences(body) == 1 and not body:lower():find("additional", 1, true) then
    -- one sentence, all of it depends on the condition ("Increases mount speed by 7% in Desert areas.")
    if cond.on then
      local p = pick(body, "all")
      local v = {}
      for k, n in ipairs(p) do v[k] = show(n, n.v) end
      main = swapNums(body, p, v, true)
    else
      other = body
    end
  else
    -- a wording SG doesn't know, or only part of a sentence depends on it: the game's text, with the sentences
    -- about the condition grey (in place) while it isn't on
    if cond.on or #sentences(body) == 1 then
      main = body
    else
      local w = {}
      for _, s in ipairs(sentences(body)) do w[#w + 1] = lineConds(d, s) and (GREY .. s .. "|r") or s end
      main = table.concat(w, " ")
    end
  end
  local out = prefix .. ":"
  if main then out = out .. " " .. main end
  if other then out = out .. " " .. GREY .. other .. "|r" end
  out = out .. " " .. (cond.on and (WHITE .. "(Active)|r") or (GREY .. "(Inactive)|r"))
  return out .. cd
end

-- rewrite the item's bonus lines in a tooltip; true if any changed
local function rewriteLines(tt, id)
  local name = tt.GetName and tt:GetName()
  if type(name) ~= "string" or not tt.NumLines then return false end
  local changed = false
  for i = 2, tonumber(Safe(tt:NumLines())) or 0 do
    local fs = _G[name .. "TextLeft" .. i]
    local text = fs and fs.GetText and Safe(fs:GetText())
    local new = type(text) == "string" and SG.BonusLineText(id, text)
    if new then fs:SetText(new); changed = true end
  end
  return changed
end

------------------------------------------------------------------ the label on the right of the item's name
-- "Forest & Grassland", "Wasteland Â· Haunted", "Night", "Undead": every place or creature type the item's bonus
-- works in, in its colour. Three or more show as icons, with their names while Shift is held.
local SEASONS = { SPRING = "Spring", SUMMER = "Summer", AUTUMN = "Autumn", WINTER = "Winter" }
local LABEL_SEP = "|cff5e5a56 \194\183 |r"
local function hexOf(c) return string.format("%02x%02x%02x", c[1] * 255, c[2] * 255, c[3] * 255) end

-- { { icon = "|T...|t" or nil, name = "Forest & Grassland", color = "6cc48c" } ... }
function SG.TooltipTags(id)
  local d = dataOf(id)
  local out = {}
  if not d then return out end
  local seasons = {}
  for _, c in ipairs(d.conds or {}) do
    if S.BIOME[c] then
      out[#out + 1] = { icon = glyphTag(c), name = S.BiomeLabel(c), color = hexOf(S.BIOME[c]) }
    elseif c == "NIGHT" or c == "DAY" then
      out[#out + 1] = { icon = string.format("|T%s%s:12:12|t", S.MEDIA, c), name = c == "NIGHT" and "Night" or "Day", color = hexOf(C.text) }
    elseif c == "WATER" then
      out[#out + 1] = { name = "Water", color = hexOf(C.text) }
    elseif SEASONS[c] then
      seasons[#seasons + 1] = SEASONS[c]
    end
  end
  if #seasons == 4 then out[#out + 1] = { name = "Every season", color = hexOf(C.text) }
  else for _, n in ipairs(seasons) do out[#out + 1] = { name = n, color = hexOf(C.text) } end end
  for _, t in ipairs(d.mobs or {}) do
    local key = SG.CreatureTypes and SG.CreatureTypes[t]
    if key then
      local c = C.text
      out[#out + 1] = { icon = string.format("|T%s%s:12:12:0:0:32:32:0:32:0:32:%d:%d:%d|t", S.MEDIA, key, c[1] * 255, c[2] * 255, c[3] * 255),
        name = SG.TypesPlural({ t }), color = hexOf(c) }
    end
  end
  return out
end

function SG.TooltipTagText(id, names)
  local tags = SG.TooltipTags(id)
  if #tags == 0 then return nil end
  local icons = #tags >= 3 and not names
  local w = {}
  for _, t in ipairs(tags) do
    if icons and t.icon then w[#w + 1] = t.icon
    else w[#w + 1] = (t.icon and (t.icon .. " ") or "") .. "|cff" .. t.color .. t.name .. "|r" end
  end
  return table.concat(w, icons and " " or LABEL_SEP), icons
end

local function shiftDown() return IsShiftKeyDown and IsShiftKeyDown() and true or false end

-- put the label on the name line's right, unless something already sits there
local function setTag(tt, id)
  local name = tt.GetName and tt:GetName()
  local fs = type(name) == "string" and _G[name .. "TextRight1"]
  if not fs or not fs.SetText then return end
  local cur = fs.GetText and Safe(fs:GetText())
  if cur and cur ~= "" and cur ~= tt.sgTagText then return end
  local text, icons = SG.TooltipTagText(id, shiftDown())
  if not text then return end
  fs:SetText(text)
  if fs.Show then fs:Show() end
  tt.sgTagText, tt.sgTagId, tt.sgTagIcons = text, id, #SG.TooltipTags(id) >= 3
end

-- Shift pressed or let go: swap icons and names on any open tooltip that has three or more
SG:On("MODIFIER_STATE_CHANGED", function(_, key)
  if key ~= "LSHIFT" and key ~= "RSHIFT" then return end
  for _, n in ipairs({ "GameTooltip", "ItemRefTooltip", "ShoppingTooltip1", "ShoppingTooltip2" }) do
    local tt = rawget(_G, n)
    if tt and tt.sgTagIcons and tt.sgTagId and tt.IsShown and tt:IsShown() then
      pcall(setTag, tt, tt.sgTagId)
      if tt.Show then pcall(tt.Show, tt) end
    end
  end
end)

local function addLines(tt, id)
  if not SG.db or not SG.db.tooltipLine or not id or tt.sgDone == id then return end
  pcall(setTag, tt, id)
  -- the bonus goes into the game's own line; SG's own block only when no line of the item names it
  if rewriteLines(tt, id) then
    tt.sgDone = id
    if tt.Show then tt:Show() end            -- re-measure: the rewritten line can be longer
    return
  end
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

local function clear(tt) tt.sgDone, tt.sgTagText, tt.sgTagId, tt.sgTagIcons = nil, nil, nil, nil end

-- Every tooltip SG writes in needs its "done" mark wiped when the game empties it, or the same item never gets
-- SG's lines again in that tooltip (the "Equipped" comparison tooltips show the same worn item over and over).
local function hookClear(tt)
  if tt.sgClearHooked or not tt.HookScript then return end
  tt.sgClearHooked = true
  tt:HookScript("OnTooltipCleared", clear)
end

if TooltipDataProcessor and TooltipDataProcessor.AddTooltipPostCall and Enum and Enum.TooltipDataType then
  TooltipDataProcessor.AddTooltipPostCall(Enum.TooltipDataType.Item, function(tt, data)
    local name = tt.GetName and tt:GetName()
    if tt == GameTooltip or tt == ItemRefTooltip or (type(name) == "string" and name:find("ShoppingTooltip")) then
      pcall(hookClear, tt)
      pcall(addLines, tt, idFromTooltip(tt, data))
    end
  end)
  for _, tt in ipairs({ rawget(_G, "GameTooltip"), rawget(_G, "ItemRefTooltip") }) do
    if tt then hookClear(tt) end
  end
else
  for _, tt in ipairs({ rawget(_G, "GameTooltip"), rawget(_G, "ItemRefTooltip") }) do
    if tt and tt.HookScript then
      tt:HookScript("OnTooltipSetItem", function(self) pcall(addLines, self, idFromTooltip(self)) end)
      tt:HookScript("OnTooltipCleared", clear)
    end
  end
end
