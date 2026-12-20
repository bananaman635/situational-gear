-- Bank: when you open the bank, a panel docks beside the bank window with two tabs.
--  * Gear sets: for each of your sets, where every item is (worn, bags, bank, or missing); "Take out" moves that
--    set's bank items into your bags. Hovering a bank item lights up its slot in the bank window when SG can find it.
--  * Deposit: the bonus gear in your bags, all ticked; untick what you keep, "Deposit N" puts the rest in the bank.
-- Turn it off under Display.
local _, SG = ...
local S = SG.Style
local C = S.C
local Safe = SG.Safe

local W, HEAD, TABS_H, SUM_H, CARD_H, ROW_H, GAP, FOOT = 400, 48, 44, 28, 40, 36, 2, 52
local LIST_H = 380                    -- the mouse wheel scrolls the rest
local STAGGER = 0.15                  -- seconds between moves, so the game doesn't drop any

local f
local state = { open = false, offset = 0, closed = nil, tab = 1, keep = {} }
SG.bank = state

local TAG = { worn = { "Worn", C.green }, bags = { "Bags", C.name }, bank = { "Bank", C.bronze }, missing = { "Missing", C.red } }

local function canMove() return state.open and not InCombatLockdown() end

------------------------------------------------------------------ taking things out
-- the bank items of these sets, once each: { { bag, slot, id }, ... }
local function bankMoves(sets)
  local seen, out = {}, {}
  for _, set in ipairs(sets) do
    for _, it in ipairs(set.items or {}) do
      if not seen[it.id] then
        local where, bag, slot = SG:ItemLocation(it.id)
        if where == "bank" and bag then seen[it.id] = true; out[#out + 1] = { bag, slot, it.id } end
      end
    end
  end
  return out
end

-- moves the sets' bank items into your bags, as many as fit. Returns how many it started moving.
function SG:BankTakeOut(sets)
  if not canMove() then return 0 end
  local moves, free = bankMoves(sets), SG.FreeBagSlots()
  local n = 0
  for i, m in ipairs(moves) do
    if i > free then break end
    C_Timer.After((i - 1) * STAGGER, function()
      if not canMove() then return end
      local info = C_Container.GetContainerItemInfo(m[1], m[2])
      if info and Safe(info.itemID) == m[3] then C_Container.UseContainerItem(m[1], m[2]) end
    end)
    n = n + 1
  end
  return n
end

------------------------------------------------------------------ putting things away
local function freeBankSlots()
  local n = 0
  for _, bag in ipairs(SG.BankBags()) do
    local free, family = C_Container.GetContainerNumFreeSlots(bag)
    if (Safe(family) or 0) == 0 then n = n + (Safe(free) or 0) end   -- general bags only
  end
  return n
end
SG.FreeBankSlots = freeBankSlots

-- the first of your sets this item is in, for the Deposit list
local function setOf(id)
  for _, set in ipairs(SG.Sets()) do if SG.SetHas(set, id) then return set.name ~= "" and set.name or "New set" end end
end

-- bonus gear in your bags, and the ones ticked to go in the bank
local function depositList()
  local all, picked = SG:BonusGear("bags"), {}
  for _, it in ipairs(all) do if not state.keep[it.id] then picked[#picked + 1] = it end end
  return all, picked
end

-- moves the ticked bonus gear from your bags into the bank, as many as fit. Returns how many it started moving.
function SG:BankDeposit()
  if not canMove() then return 0 end
  local _, picked = depositList()
  local free, n = freeBankSlots(), 0
  for i, it in ipairs(picked) do
    if i > free then break end
    local bag, slot, id = it.where.bag, it.where.slot, it.id
    C_Timer.After((i - 1) * STAGGER, function()
      if not canMove() then return end
      local info = C_Container.GetContainerItemInfo(bag, slot)
      if info and Safe(info.itemID) == id then C_Container.UseContainerItem(bag, slot) end
    end)
    n = n + 1
  end
  return n
end

------------------------------------------------------------------ where the bank window is
-- the top-level frame (a child of UIParent) that holds this button
local function topFrame(btn)
  local fr, guard = btn, 0
  while fr and fr.GetParent and guard < 20 do
    local p = fr:GetParent()
    if not p or p == UIParent then return fr end
    fr, guard = p, guard + 1
  end
end

-- the bank window: found through a bank item's button (works with bag addons), else Blizzard's BankFrame
-- bank windows SG knows by name (atrocityEssentials bags), checked before looking through the item buttons
local KNOWN_BANKS = { "AE_BankFrame" }

local function bankWindow()
  for _, name in ipairs(KNOWN_BANKS) do
    local fr = rawget(_G, name)
    if fr and fr.IsVisible and fr:IsVisible() then return fr end
  end
  for _, bag in ipairs(SG.BankBags()) do
    for slot = 1, (C_Container.GetContainerNumSlots(bag) or 0) do
      local btn = SG.ContainerButton(bag, slot)
      if btn then
        local top = topFrame(btn)
        if top and top ~= f then return top end
      end
    end
  end
  local bank = rawget(_G, "BankFrame")
  if bank and bank.IsShown and bank:IsShown() then return bank end
end

local function place()
  f:ClearAllPoints()
  local win = bankWindow()
  if win then f:SetPoint("TOPLEFT", win, "TOPRIGHT", 0, 0); state.docked = true
  else f:SetPoint("TOPLEFT", UIParent, "TOPLEFT", 480, -160); state.docked = false end
end

------------------------------------------------------------------ the bank slot under your mouse
local mark
local function markSlot(bag, slot)
  local btn = bag and SG.ContainerButton(bag, slot)
  if not btn then if mark then mark:Hide() end return end
  if not mark then
    mark = CreateFrame("Frame", nil, UIParent)
    mark:SetFrameStrata("TOOLTIP")
    mark.border = S.Border(mark, C.bronze[1], C.bronze[2], C.bronze[3], 1, "OVERLAY")
    mark.fill = S.Fill(mark, C.bronze[1], C.bronze[2], C.bronze[3], 0.18)
  end
  mark:ClearAllPoints()
  mark:SetAllPoints(btn)
  mark:Show()
end

------------------------------------------------------------------ the panel
local function itemTip(owner, id, link)
  if not GameTooltip then return end
  GameTooltip:SetOwner(owner, "ANCHOR_RIGHT", 4, 0)
  if link and link:find("|H") then GameTooltip:SetHyperlink(link) else GameTooltip:SetItemByID(id) end
  GameTooltip:Show()
end

local function scroll(_, delta) state.offset = state.offset - (delta or 0); SG:RefreshBank() end

-- one line of the list: either a set's header (name, status, Take out) or one of its items
local function makeRow(parent)
  local r = CreateFrame("Button", nil, parent)
  r:SetWidth(W - 16)
  r.bg = S.Fill(r, 1, 1, 1, 0.03, "BACKGROUND")
  -- set header
  r.title = S.Text(r, 14, C.text)
  r.title:SetPoint("LEFT", 12, 0)
  r.title:SetWordWrap(false)
  r.status = S.Text(r, 13, C.sub)
  r.status:SetPoint("LEFT", r.title, "RIGHT", 8, 0)
  r.take = S.Button(r, "Take out", 104)
  r.take:SetPoint("RIGHT", -6, 0)
  r.take:SetScript("OnClick", function(self)
    local set = self:GetParent().set
    if set then SG:BankTakeOut({ set }) end
  end)
  -- item
  r.icon = r:CreateTexture(nil, "ARTWORK")
  r.icon:SetSize(24, 24)
  r.icon:SetPoint("LEFT", 8, 0)
  r.icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
  r.tag = S.Text(r, 13, C.text)
  r.tag:SetPoint("RIGHT", -12, 0)
  r.dot = r:CreateTexture(nil, "ARTWORK")
  r.dot:SetTexture(S.WHITE); r.dot:SetSize(6, 6)
  r.dot:SetPoint("RIGHT", r.tag, "LEFT", -6, 0)
  r.name = S.Text(r, 14, C.text)
  r.name:SetPoint("LEFT", 40, 0)
  r.name:SetPoint("RIGHT", r.dot, "LEFT", -8, 0)
  r.name:SetWordWrap(false)
  r.note = S.Text(r, 13, C.dim)
  r.note:SetPoint("RIGHT", r.dot, "LEFT", -8, 0)
  -- deposit: tick box, bonus glyph, the set it's in
  r.box = CreateFrame("Frame", nil, r)
  r.box:SetSize(16, 16)
  r.box:SetPoint("LEFT", 8, 0)
  r.box.fill = S.Fill(r.box, C.bronze[1], C.bronze[2], C.bronze[3], 0.35)
  r.box.border = S.Border(r.box, 1, 1, 1, 0.22)
  r.box.tick = S.Glyph(r.box, 12, "OVERLAY")
  r.box.tick:SetPoint("CENTER")
  r.box:Hide()
  r.glyph = S.Glyph(r, 12)
  r.glyph:SetPoint("RIGHT", -12, 0)
  r.inSet = S.Text(r, 13, C.dim)
  r.inSet:SetPoint("RIGHT", -32, 0)
  r:SetScript("OnClick", function(self)
    if state.tab ~= 2 or not self.item then return end
    state.keep[self.item.id] = (not state.keep[self.item.id]) or nil
    SG:RefreshBank()
  end)
  r:SetScript("OnEnter", function(self)
    if not self.item then return end
    self.bg:SetVertexColor(1, 1, 1, 0.07)
    itemTip(self, self.item.id, self.item.link)
    if self.where == "bank" and state.open then markSlot(self.bag, self.slot) end
  end)
  r:SetScript("OnLeave", function(self)
    if self.item then self.bg:SetVertexColor(1, 1, 1, 0.03) end
    if GameTooltip then GameTooltip:Hide() end
    if mark then mark:Hide() end
  end)
  r:EnableMouseWheel(true)
  r:SetScript("OnMouseWheel", scroll)
  r:Hide()
  return r
end

local function build()
  f = CreateFrame("Frame", "SituationalGearBank", UIParent)
  f:SetSize(W, HEAD + TABS_H + SUM_H + LIST_H + 8 + FOOT)
  f:SetFrameStrata("HIGH")
  f:EnableMouse(true)
  f:SetClampedToScreen(true)
  S.Scaled(f, 0.75, 1.3)          -- a panel beside the bank window: kept usable
  f:Hide()
  S.Fill(f, 18 / 255, 15 / 255, 12 / 255, 0.96)
  S.Border(f, 1, 1, 1, 0.05)

  f.title = S.Text(f, 16, C.text)
  f.title:SetPoint("TOPLEFT", 16, -16)
  f.title:SetText("Gear sets")
  f.close = CreateFrame("Button", nil, f)
  f.close:SetSize(28, 28)
  f.close:SetPoint("TOPRIGHT", -10, -10)
  f.close.glyph = S.Glyph(f.close, 12)
  f.close.glyph:SetPoint("CENTER")
  S.SetGlyph(f.close.glyph, "CLOSE", false, C.sub)
  f.close:SetScript("OnEnter", function(self) S.SetGlyph(self.glyph, "CLOSE", false, C.text) end)
  f.close:SetScript("OnLeave", function(self) S.SetGlyph(self.glyph, "CLOSE", false, C.sub) end)
  f.close:SetScript("OnClick", function() state.closed = true; f:Hide() end)   -- until the bank is opened again
  local line = S.Hairline(f)
  line:SetPoint("TOPLEFT", 0, -HEAD); line:SetPoint("TOPRIGHT", 0, -HEAD)

  f.tabs = S.Segmented(f, { "Gear sets", "Deposit 00" },   -- sized for the count filled in later
    function(i) state.tab, state.offset = i, 0; SG:RefreshBank() end)
  f.tabs:SetPoint("TOPLEFT", 16, -HEAD - 12)

  f.summary = S.Text(f, 13, C.sub)
  f.summary:SetPoint("TOPLEFT", 16, -HEAD - TABS_H - 8)
  f.summary:SetPoint("RIGHT", -16, 0)
  f.summary:SetWordWrap(false)

  f.list = CreateFrame("Frame", nil, f)
  f.list:SetPoint("TOPLEFT", 8, -HEAD - TABS_H - SUM_H)
  f.list:SetSize(W - 16, LIST_H)
  f.list:EnableMouseWheel(true)
  f.list:SetScript("OnMouseWheel", scroll)
  f.rows = {}
  for i = 1, 16 do f.rows[i] = makeRow(f.list) end
  f.empty = S.Text(f.list, 13, C.dim)
  f.empty:SetPoint("TOPLEFT", 8, -4)
  f.empty:SetWidth(W - 32)
  f.empty:SetWordWrap(true)
  f.make = S.Button(f.list, "Make a set", 112)
  f.make:SetPoint("TOPLEFT", f.empty, "BOTTOMLEFT", 0, -12)
  f.make:SetScript("OnClick", function() SG:OpenNewSet() end)

  local fl = S.Hairline(f)
  fl:SetPoint("BOTTOMLEFT", 0, FOOT); fl:SetPoint("BOTTOMRIGHT", 0, FOOT)
  f.free = S.Text(f, 13, C.sub)
  f.free:SetPoint("BOTTOMLEFT", 16, 20)
  f.all = S.Button(f, "Take out all", 128)
  f.all:SetPoint("BOTTOMRIGHT", -12, 12)
  f.new = S.Button(f, "New set", 88)
  f.new:SetPoint("RIGHT", f.all, "LEFT", -8, 0)
  f.new:SetScript("OnClick", function(self) if self:IsEnabled() ~= false then SG:OpenNewSet() end end)
  f.free:SetPoint("RIGHT", f.new, "LEFT", -8, 0)
  f.free:SetWordWrap(false)
  f.all:SetScript("OnClick", function()
    if state.tab == 2 then SG:BankDeposit() else SG:BankTakeOut(SG.Sets()) end
  end)
end

local function plural(n, word) return n .. " " .. word .. (n == 1 and "" or "s") end

local function enable(btn, on)
  if on then btn:Enable() else btn:Disable() end
  btn:SetAlpha(on and 1 or 0.4)
end

-- lays out one item row the way the Gear sets tab shows it, or the Deposit tab
local function itemLayout(row, deposit)
  row.icon:ClearAllPoints(); row.name:ClearAllPoints()
  row.icon:SetPoint("LEFT", deposit and 32 or 8, 0)
  row.name:SetPoint("LEFT", deposit and 64 or 40, 0)
  row.box:SetShown(deposit); row.glyph:SetShown(deposit); row.inSet:SetShown(deposit)
  if deposit then row.tag:Hide(); row.dot:Hide(); row.note:Hide() end
end

local function itemName(it, d) return (it.link and it.link:match("%[(.-)%]")) or it.name or (d and d.n) or ("item " .. it.id) end
local function itemQuality(id, d) return C_Item.GetItemQualityByID and Safe(C_Item.GetItemQualityByID(id)) or (d and d.q) end

local function refreshDeposit()
  local all, picked = depositList()
  local free = freeBankSlots()
  local n = #picked
  if #all == 0 then f.summary:SetText("No bonus gear in your bags.")
  elseif n == 0 then f.summary:SetText(#all == 1 and "Keeping the last bonus item in your bags." or "Keeping the bonus gear in your bags.")
  elseif n < #all then f.summary:SetText(string.format("%d bonus items in your bags. Keeping %d.", #all, #all - n))
  else f.summary:SetText(#all == 1 and "1 bonus item in your bags." or string.format("%d bonus items in your bags. Untick any you want to keep.", #all)) end
  f.summary:SetTextColor(C.sub[1], C.sub[2], C.sub[3])

  local rows = math.floor(LIST_H / (ROW_H + GAP))
  state.offset = math.max(0, math.min(state.offset, #all - rows))
  for _, row in ipairs(f.rows) do row:Hide(); row.item, row.set = nil, nil end
  for i = 1, math.min(rows, #f.rows) do
    local it = all[state.offset + i]
    if not it then break end
    local row, d = f.rows[i], it.data
    row:ClearAllPoints()
    row:SetPoint("TOPLEFT", 0, -(i - 1) * (ROW_H + GAP))
    row:SetHeight(ROW_H)
    row.item, row.where, row.bag, row.slot = it, "bags", it.where.bag, it.where.slot
    row.title:Hide(); row.status:Hide(); row.take:Hide()
    itemLayout(row, true)
    local kept = state.keep[it.id]
    row.box.fill:SetShown(not kept)
    if kept then row.box.tick:Hide() else S.SetGlyph(row.box.tick, "CHECK", false, C.text) end
    row.bg:Show(); row.bg:SetVertexColor(1, 1, 1, 0.03)
    row.icon:SetTexture(it.icon or (C_Item.GetItemIconByID and Safe(C_Item.GetItemIconByID(it.id))) or 134400)
    row.icon:SetDesaturated(false); row.icon:Show()
    row.name:SetText(itemName(it, d))
    row.name:SetTextColor(S.QualityColor(itemQuality(it.id, d)))
    row.name:SetAlpha(kept and 0.55 or 1)
    row.name:Show()
    local g, colored = SG.BonusLabel(d)
    if g then S.SetGlyph(row.glyph, g, colored, C.beige) else row.glyph:Hide() end
    local sn = setOf(it.id)
    row.inSet:SetText(sn or "")
    row.name:SetPoint("RIGHT", row, "RIGHT", sn and -((row.inSet:GetStringWidth() or 0) + 44) or -36, 0)
    row:Show()
  end
  f.empty:SetShown(false); f.make:SetShown(false)

  local short = n > free
  f.free:SetText(short and string.format("Room for %d · %s", free, (free == 1 and "1 free bank slot" or free .. " free bank slots"))
    or (free == 1 and "1 free bank slot" or free .. " free bank slots"))
  local c = short and C.red or C.sub
  f.free:SetTextColor(c[1], c[2], c[3])
  f.all:SetLabel(n > 0 and ("Deposit " .. math.min(n, free)) or "Deposit")
  f.all:SetWidth(112)
  if n > 0 and free > 0 and state.open then f.all:Enable(); f.all:SetAlpha(1) else f.all:Disable(); f.all:SetAlpha(0.4) end
end

function SG:RefreshBank()
  if not f or not f:IsShown() then return end
  local bonusInBags = #SG:BonusGear("bags")
  f.tabs[2].text:SetText(bonusInBags > 0 and ("Deposit " .. bonusInBags) or "Deposit")
  f.tabs:Select(state.tab)
  f.new:SetShown(state.tab ~= 2)
  f.free:SetPoint("RIGHT", state.tab ~= 2 and f.new or f.all, "LEFT", -8, 0)
  if state.tab == 2 then return refreshDeposit() end
  f.all:SetWidth(128)
  local sets = SG.Sets()
  local free = SG.FreeBagSlots()

  -- the summary: how many bank items, for how many sets
  local moves = bankMoves(sets)
  local withBank = 0
  for _, set in ipairs(sets) do if SG:SetStatus(set).bank > 0 then withBank = withBank + 1 end end
  if #sets == 0 then f.summary:SetText("")
  elseif #moves == 0 then f.summary:SetText("Nothing from your sets is in your bank.")
  else f.summary:SetText(string.format("%s for %s %s in your bank.", plural(#moves, "item"), plural(withBank, "set"),
    #moves == 1 and "is" or "are")) end

  -- the list: each set's header, then its items
  local entries = {}
  for _, set in ipairs(sets) do
    entries[#entries + 1] = { set = set }
    for _, it in ipairs(set.items or {}) do entries[#entries + 1] = { item = it, set = set } end
  end
  local maxOff
  do  -- the furthest offset that still fills the list
    local h, i = 0, #entries
    while i > 0 do
      h = h + (entries[i].item and ROW_H or CARD_H) + GAP
      if h > LIST_H then break end
      i = i - 1
    end
    maxOff = math.max(0, i)
  end
  state.offset = math.max(0, math.min(state.offset, maxOff))

  for _, row in ipairs(f.rows) do row:Hide(); row.item, row.set = nil, nil end
  local y, used = 0, 0
  for i = state.offset + 1, #entries do
    local e = entries[i]
    local h = e.item and ROW_H or CARD_H
    if y + h > LIST_H then break end
    used = used + 1
    local row = f.rows[used]
    if not row then break end
    row:ClearAllPoints()
    row:SetPoint("TOPLEFT", 0, -y)
    row:SetHeight(h)
    row.set = e.set
    if e.item then
      local it, d = e.item, SG.ItemData(e.item.id)
      local where, bag, slot = SG:ItemLocation(it.id)
      row.item, row.where, row.bag, row.slot = it, where, bag, slot
      row.title:Hide(); row.status:Hide(); row.take:Hide()
      itemLayout(row, false)
      row.name:SetAlpha(1)
      row.bg:Show(); row.bg:SetVertexColor(1, 1, 1, 0.03)
      row.icon:SetTexture((C_Item.GetItemIconByID and Safe(C_Item.GetItemIconByID(it.id))) or 134400)
      row.icon:SetDesaturated(where == "missing"); row.icon:Show()
      row.name:SetText((it.link and it.link:match("%[(.-)%]")) or (d and d.n) or ("item " .. it.id))
      local q = C_Item.GetItemQualityByID and Safe(C_Item.GetItemQualityByID(it.id)) or (d and d.q)
      local r, g, b = S.QualityColor(q)
      if where == "missing" then row.name:SetTextColor(C.dim[1], C.dim[2], C.dim[3]) else row.name:SetTextColor(r, g, b) end
      row.name:Show()
      local t = TAG[where]
      row.tag:SetText(t[1]); row.tag:SetTextColor(t[2][1], t[2][2], t[2][3]); row.tag:Show()
      row.dot:SetVertexColor(t[2][1], t[2][2], t[2][3], 1); row.dot:Show()
      row.note:SetText(where == "missing" and "not in bank or bags" or "")
      row.note:Show()
      row.name:SetPoint("RIGHT", row.dot, "LEFT", where == "missing" and -((row.note:GetStringWidth() or 0) + 16) or -8, 0)
    else
      local c = SG:SetStatus(e.set)
      row.icon:Hide(); row.name:Hide(); row.tag:Hide(); row.dot:Hide(); row.note:Hide()
      row.box:Hide(); row.glyph:Hide(); row.inSet:Hide()
      row.bg:Show(); row.bg:SetVertexColor(1, 1, 1, 0.06)
      row.title:SetText(e.set.name ~= "" and e.set.name or "New set"); row.title:Show()
      local st, col
      if c.bank > 0 then st, col = c.bank .. " in bank", C.bronze
      elseif c.missing > 0 then st, col = c.missing .. " missing", C.red
      elseif #(e.set.items or {}) == 0 then st, col = "No items", C.dim
      else st, col = "Ready", C.green end
      row.status:SetText(st); row.status:SetTextColor(col[1], col[2], col[3]); row.status:Show()
      row.take:SetShown(c.bank > 0)
      row.take:SetLabel("Take out " .. c.bank)
      enable(row.take, state.open and free > 0)
      row.title:SetPoint("RIGHT", row, "RIGHT", c.bank > 0 and -176 or -96, 0)
    end
    row:Show()
    y = y + h + GAP
  end

  f.empty:SetShown(#sets == 0)
  f.make:SetShown(false)   -- New set sits in the footer
  f.empty:SetText("No gear sets yet. Click New set to make one, and SG shows here which of its items are in your bank.")

  local short = #moves > free
  f.free:SetText(short and string.format("Room for %d · %s", free, plural(free, "free bag slot")) or plural(free, "free bag slot"))
  local c = short and C.red or C.sub
  f.free:SetTextColor(c[1], c[2], c[3])
  f.all:SetLabel(#moves > 0 and ("Take out all " .. math.min(#moves, free)) or "Take out all")
  enable(f.new, #sets < SG.MAX_SETS)
  enable(f.all, state.open and #moves > 0 and free > 0)
end

function SG:BankShown() return f and f:IsShown() and true or false end

------------------------------------------------------------------ events
local function show()
  if not SG.db or SG.db.bankPanel == false or state.closed or not state.open or InCombatLockdown() then return end
  if not f then build() end
  place()
  f:Show()
  SG:RefreshBank()
end

SG:On("BANKFRAME_OPENED", function()
  state.open, state.closed, state.offset, state.tab = true, nil, 0, 1
  wipe(state.keep)
  C_Timer.After(0, show)              -- after the bag addon has drawn its bank window
  for _, t in ipairs({ 0.3, 1, 2 }) do                              -- bag addons that draw their bank window late
    C_Timer.After(t, function() if f and f:IsShown() and not state.docked then place() end end)
  end
  for _, name in ipairs(KNOWN_BANKS) do                            -- and dock again whenever it appears
    local fr = rawget(_G, name)
    if fr and fr.HookScript and not state.hooked then
      state.hooked = true
      fr:HookScript("OnShow", function() if f and f:IsShown() then place() end end)
    end
  end
end)
SG:On("BANKFRAME_CLOSED", function()
  state.open = false
  if f then f:Hide() end
  if mark then mark:Hide() end
end)
local function refresh() if f and f:IsShown() then SG:RefreshBank() end end
SG:On("BAG_UPDATE_DELAYED", refresh)
SG:On("PLAYERBANKSLOTS_CHANGED", refresh)
SG:On("PLAYER_EQUIPMENT_CHANGED", refresh)
SG:Listen("SETS_CHANGED", refresh)
SG:Listen("BANK_CHANGED", refresh)
SG:Listen("INVENTORY_CHANGED", refresh)
SG:On("PLAYER_REGEN_DISABLED", function() if f then f:Hide() end if mark then mark:Hide() end end)
SG:On("PLAYER_REGEN_ENABLED", function() if state.open and not state.closed then show() end end)
