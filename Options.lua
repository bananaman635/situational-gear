-- Options: SG's own settings window (type /sg, or the button in Esc > Options > AddOns).
-- Four pages: Right now (what's boosted where you are), Alerts, Display, Ignored items. Nothing needs typed commands.
local _, SG = ...
local S = SG.Style
local C = S.C

local W, H, SIDEBAR, HEADER = 640, 420, 160, 40
local PAD_X, PAD_Y = 20, 16
local CONTENT_W = W - SIDEBAR - PAD_X * 2
local MAX_ROWS, MAX_IGNORED = 4, 8

local win            -- the window, built on first open
local ui = {}        -- controls the refresh (and the offline tests) reach
local pages, tabs = {}, {}
SG._optionsUI = ui

------------------------------------------------------------------ building blocks
local function title(parent, text, size, color)
  local fs = S.Text(parent, size or 12, color or C.text)
  fs:SetText(text)
  return fs
end

local function wrapText(parent, text, width)
  local fs = S.Text(parent, 11, C.sub)
  fs:SetWordWrap(true)
  fs:SetWidth(width)
  fs:SetSpacing(4)
  fs:SetText(text)
  return fs
end

-- one settings row: title, a line of description, control on the right; hairline under it. Returns the next y.
local function row(page, y, heading, desc, control)
  local r = CreateFrame("Frame", nil, page)
  r:SetPoint("TOPLEFT", 0, y)
  r:SetSize(CONTENT_W, 48)
  local cw = control and (control:GetWidth() or 0) or 0
  r.title = title(r, heading)
  r.title:SetPoint("TOPLEFT", 0, -8)
  r.desc = wrapText(r, desc, CONTENT_W - cw - 16)
  r.desc:SetPoint("TOPLEFT", r.title, "BOTTOMLEFT", 0, -4)
  if control then
    control:SetParent(r)
    control:ClearAllPoints()
    control:SetPoint("RIGHT", 0, 0)
  end
  local line = S.Hairline(r)
  line:SetPoint("BOTTOMLEFT"); line:SetPoint("BOTTOMRIGHT")
  return y - 48, r
end

local function pageTitle(page, text)
  local fs = title(page, text, 14)
  fs:SetPoint("TOPLEFT", 0, 0)
  return -14 - 12
end

local function iconOf(id)
  local icon = (C_Item and C_Item.GetItemIconByID and C_Item.GetItemIconByID(id)) or (GetItemIcon and GetItemIcon(id))
  return SG.Safe(icon) or 134400
end

------------------------------------------------------------------ page: Right now
local function itemRow(parent)
  local r = CreateFrame("Frame", nil, parent)
  r:SetSize(CONTENT_W, 32)
  r.icon = r:CreateTexture(nil, "ARTWORK")
  r.icon:SetSize(24, 24)
  r.icon:SetPoint("LEFT", 0, 0)
  r.icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
  r.equip = S.Button(r, "Equip", 64)
  r.equip:SetPoint("RIGHT", 0, 0)
  r.name = S.Text(r, 12, C.text)
  r.name:SetPoint("TOPLEFT", r.icon, "TOPRIGHT", 8, 1)
  r.name:SetPoint("RIGHT", r.equip, "LEFT", -12, 0)
  r.bonus = S.Text(r, 11, C.sub)
  r.bonus:SetPoint("BOTTOMLEFT", r.icon, "BOTTOMRIGHT", 8, -1)
  r.bonus:SetPoint("RIGHT", r.equip, "LEFT", -12, 0)
  r.equip:SetScript("OnClick", function(self)
    if r.rec then SG:ApplyRecommendation({ r.rec }, function() SG:RefreshOptions() end) end
  end)
  r:Hide()
  return r
end

local function buildNow(page)
  local y = pageTitle(page, "Right now")
  -- where you are
  local b = CreateFrame("Frame", nil, page)
  b:SetPoint("TOPLEFT", 0, y)
  b:SetSize(CONTENT_W, 48)
  S.Fill(b, 1, 1, 1, 0.03)
  b.glyph = S.Glyph(b, 24)
  b.glyph:SetPoint("LEFT", 12, 0)
  b.name = title(b, "", 12)
  b.name:SetPoint("TOPLEFT", 48, -9)
  b.zone = S.Text(b, 11, C.sub)
  b.zone:SetPoint("BOTTOMLEFT", 48, 9)
  ui.biome = b
  y = y - 48 - 16

  local function section(heading)
    local h = title(page, heading, 12)
    h:SetPoint("TOPLEFT", 0, y)
    y = y - 12 - 8
    local rows = {}
    for i = 1, MAX_ROWS do
      rows[i] = itemRow(page)
      rows[i]:SetPoint("TOPLEFT", 0, y - (i - 1) * 32)
    end
    local empty = S.Text(page, 11, C.dim)
    empty:SetPoint("TOPLEFT", 0, y - 4)
    return h, rows, empty
  end
  ui.biomeHead, ui.biomeRows, ui.biomeEmpty = section("Boosted in this biome")
  ui.targetHead, ui.targetRows, ui.targetEmpty = section("Boosted against your target")
end

-- which recommendations come from the biome and which from the target
local function splitRecs()
  local recs = SG.recs and SG.recs.list or {}
  local sit = SG.recs and SG.recs.situation or {}
  local biome, target = {}, {}
  for _, r in ipairs(recs) do
    local d = r.item.data or SG.Items[r.item.id]
    local inBiome = false
    for _, k in ipairs(S.ItemBiomes(d)) do if sit.conds and sit.conds[k] then inBiome = true end end
    if inBiome or r.item.original then biome[#biome + 1] = r else target[#target + 1] = r end
  end
  return biome, target
end

local function fillRows(rows, list, empty, emptyText)
  for i, r in ipairs(rows) do
    local rec = list[i]
    r.rec = rec
    if rec then
      local it = rec.item
      r.icon:SetTexture(iconOf(it.id))
      r.name:SetText((it.link and it.link:match("%[(.-)%]")) or it.name or "?")
      local d = it.data or SG.Items[it.id]
      local q = (C_Item and C_Item.GetItemQualityByID and SG.Safe(C_Item.GetItemQualityByID(it.id))) or (d and d.q)
      r.name:SetTextColor(S.QualityColor(q))
      local why = rec.why and rec.why[1] or ""
      r.bonus:SetText(why:sub(1, 1):upper() .. why:sub(2))
      r:Show()
    else
      r:Hide()
    end
  end
  empty:SetText(emptyText or "")
  empty:SetShown(#list == 0)
end

local function refreshNow()
  local ctx = SG.ctx or {}
  local key = S.CurrentBiome()
  local b = ui.biome
  if key then
    S.SetGlyph(b.glyph, key, true)
    b.name:SetText(S.BiomeLabel(key))
  else
    b.glyph:Hide()
    b.name:SetText(ctx.ready and "No biome here" or "Finding out where you are")
  end
  local zone = ctx.subzone and ctx.subzone ~= "" and ctx.subzone ~= ctx.zone and (ctx.zone .. ", " .. ctx.subzone) or ctx.zone
  b.zone:SetText(zone or "")
  b.name:ClearAllPoints(); b.zone:ClearAllPoints()
  local x = key and 48 or 12
  b.name:SetPoint("TOPLEFT", x, -9); b.zone:SetPoint("BOTTOMLEFT", x, 9)

  local biome, target = splitRecs()
  fillRows(ui.biomeRows, biome, ui.biomeEmpty, key and "Nothing in your bags is boosted here." or "Nothing to swap.")
  local why
  if ctx.inInstance then why = "Inside dungeons and raids only biome bonuses count. The game hides your target until the pull."
  elseif not ctx.target then why = "No target. Boss bonuses only show in the open world."
  else why = "Nothing in your bags is boosted against this target." end
  -- the target section sits under however many biome rows there are
  local shown = math.max(1, math.min(#biome, MAX_ROWS))
  local top = -26 - 48 - 16 - 20 - shown * 32 - 16
  ui.targetHead:ClearAllPoints(); ui.targetHead:SetPoint("TOPLEFT", 0, top)
  for i, r in ipairs(ui.targetRows) do r:ClearAllPoints(); r:SetPoint("TOPLEFT", 0, top - 20 - (i - 1) * 32) end
  ui.targetEmpty:ClearAllPoints(); ui.targetEmpty:SetPoint("TOPLEFT", 0, top - 24)
  ui.targetEmpty:SetWidth(CONTENT_W); ui.targetEmpty:SetWordWrap(true)
  fillRows(ui.targetRows, target, ui.targetEmpty, why)
end

------------------------------------------------------------------ page: Alerts
local WHEN = { "Ask", "Swap", "Off" }
local function whenIndex()
  if SG.char.autoSwap then return 2 elseif SG.db.popupOff then return 3 end
  return 1
end

local function pairDesc(group)
  local n = SG.char.replace and SG.char.replace[group]
  local what = SG.PAIR_NAMES[group]
  if not n then return "Auto picks the one with no active bonus." end
  local slots = group == "TRINKET" and { 13, 14 } or { 11, 12 }
  local name = SG:EquippedName(slots[n])
  return string.format("Always takes off your %s %s%s.", SG.PAIR_POS[n], what, name and (": " .. name) or " (empty right now)")
end

local function buildAlerts(page)
  local y = pageTitle(page, "Alerts")
  ui.when = S.Segmented(page, WHEN, function(i)
    SG.char.autoSwap = (i == 2) or nil
    SG.db.popupOff = (i == 3)
    if i ~= 1 then SG:HidePopup() end
    if SG.swap then wipe(SG.swap.dismissed) end
    if SG.CheckPrompt then SG:CheckPrompt() end
    SG:RefreshOptions()
  end)
  y = row(page, y, "When a bonus turns on", "Ask shows the alert. Swap equips it for you before the pull.", ui.when)

  local function pair(group, heading)
    local seg = S.Segmented(page, { "Auto", "Top", "Bottom" }, function(i)
      SG:SetReplaceSlot(group, i - 1)
      SG:RefreshOptions()
    end)
    local r
    y, r = row(page, y, heading, pairDesc(group), seg)
    seg.desc = r.desc
    r.desc:SetWordWrap(false)          -- item names can be long: one line, cut with ...
    return seg
  end
  ui.trinket = pair("TRINKET", "Trinket to take off")
  ui.ring = pair("FINGER", "Ring to take off")

  ui.sound = S.Switch(page, function(v) SG.db.sound = v and true or false end)
  y = row(page, y, "Sound", "A short chime when the alert appears.", ui.sound)

  ui.test = S.Button(page, "Show test", 80)
  ui.test:SetScript("OnClick", function() SG:TestAlert() end)
  y = row(page, y, "Test alert", "Preview the alert with real items. Click again for another biome.", ui.test)
end

------------------------------------------------------------------ page: Display
local function buildDisplay(page)
  local y = pageTitle(page, "Display")
  ui.label = S.Switch(page, function(v) SG.db.showLabel = v; if SG.UpdateLabel then SG:UpdateLabel() end end)
  y = row(page, y, "Biome under minimap", "Shows the biome you're in. Drag it anywhere.", ui.label)
  ui.badges = S.Switch(page, function(v) SG.db.bagBadges = v; if SG.RefreshBadges then SG:RefreshBadges() end end)
  y = row(page, y, "Biome icons on bag items", "So you don't sell or delete them. Baganator and the default bags.", ui.badges)
  ui.tooltip = S.Switch(page, function(v) SG.db.tooltipLine = v end)
  y = row(page, y, "Biome line in tooltips", "Works with every bag addon.", ui.tooltip)

  local ctl = CreateFrame("Frame", nil, page)
  ctl:SetSize(64 + 8 + 64, 24)
  ui.unlock = S.Button(ctl, "Unlock", 64)
  ui.unlock:SetPoint("RIGHT")
  ui.unlock:SetScript("OnClick", function() SG:SetUnlocked(not SG:Unlocked()); SG:RefreshOptions() end)
  ui.resetPos = S.Button(ctl, "Reset", 64)
  ui.resetPos:SetPoint("RIGHT", ui.unlock, "LEFT", -8, 0)
  ui.resetPos:SetScript("OnClick", function()
    SG:ResetPopupPosition()
    if SG.ResetLabelPosition then SG:ResetLabelPosition() end
  end)
  local r
  y, r = row(page, y, "Move frames", "Grid, snapping and coordinates. Esc or Done to finish.", ctl)
  ui.moveDesc = r.desc
end

------------------------------------------------------------------ page: Ignored items
local function buildIgnored(page)
  local y = pageTitle(page, "Ignored items")
  local d = wrapText(page, "SG never suggests these. Shift-click Equip on the alert to add one.", CONTENT_W)
  d:SetPoint("TOPLEFT", 0, y)
  y = y - 16 - 12
  ui.ign = {}
  for i = 1, MAX_IGNORED do
    local r = CreateFrame("Frame", nil, page)
    r:SetSize(CONTENT_W, 32)
    r:SetPoint("TOPLEFT", 0, y - (i - 1) * 32)
    r.text = S.Text(r, 12, C.text)
    r.text:SetPoint("LEFT", 0, 0)
    r.remove = S.Button(r, "Allow again", 88)
    r.remove:SetPoint("RIGHT", 0, 0)
    r.remove:SetScript("OnClick", function()
      if r.itemID and SG.char.ignore then SG.char.ignore[r.itemID] = nil end
      if SG.RefreshRecommendation then SG.RefreshRecommendation("unignore") end
      SG:RefreshOptions()
    end)
    local line = S.Hairline(r)
    line:SetPoint("BOTTOMLEFT"); line:SetPoint("BOTTOMRIGHT")
    r:Hide()
    ui.ign[i] = r
  end
  ui.ignNone = S.Text(page, 11, C.dim)
  ui.ignNone:SetPoint("TOPLEFT", 0, y - 4)
  ui.ignNone:SetText("Nothing ignored.")
end

------------------------------------------------------------------ the window
local PAGES = {
  { key = "now", label = "Right now", build = buildNow, refresh = refreshNow },
  { key = "alerts", label = "Alerts", build = buildAlerts },
  { key = "display", label = "Display", build = buildDisplay },
  { key = "ignored", label = "Ignored items", build = buildIgnored },
}

local function selectPage(key)
  ui.page = key
  for _, p in ipairs(PAGES) do
    local on = p.key == key
    pages[p.key]:SetShown(on)
    local t = tabs[p.key]
    t.bg:SetShown(on); t.bar:SetShown(on)
    local c = on and C.beige or C.dim
    t.text:SetTextColor(c[1], c[2], c[3])
  end
  SG:RefreshOptions()
end
ui.select = selectPage

local function build()
  win = CreateFrame("Frame", "SituationalGearWindow", UIParent)
  win:SetSize(W, H)
  win:SetPoint("CENTER")
  win:SetFrameStrata("DIALOG")
  win:SetToplevel(true)
  win:EnableMouse(true)
  win:SetMovable(true)
  win:SetClampedToScreen(true)
  win:Hide()
  S.Fill(win, 18 / 255, 15 / 255, 12 / 255, 0.96)
  S.Border(win, 1, 1, 1, 0.05)
  if UISpecialFrames then table.insert(UISpecialFrames, "SituationalGearWindow") end   -- Esc closes it

  -- header: drag to move
  local head = CreateFrame("Frame", nil, win)
  head:SetPoint("TOPLEFT"); head:SetPoint("TOPRIGHT")
  head:SetHeight(HEADER)
  head:EnableMouse(true)
  head:RegisterForDrag("LeftButton")
  head:SetScript("OnDragStart", function() win:StartMoving() end)
  head:SetScript("OnDragStop", function() win:StopMovingOrSizing() end)
  local t = title(head, "Situational Gear", 14)
  t:SetPoint("LEFT", 16, 0)
  ui.version = S.Text(head, 11, C.dim)
  ui.version:SetPoint("LEFT", t, "RIGHT", 8, 0)
  ui.version:SetText((tostring(SG.version):gsub("%-.*$", "")))
  local close = CreateFrame("Button", nil, head)
  close:SetSize(24, 24)
  close:SetPoint("RIGHT", -8, 0)
  close.glyph = S.Glyph(close, 12)
  close.glyph:SetPoint("CENTER")
  S.SetGlyph(close.glyph, "CLOSE", false, C.sub)
  close:SetScript("OnEnter", function(self) S.SetGlyph(self.glyph, "CLOSE", false, C.text) end)
  close:SetScript("OnLeave", function(self) S.SetGlyph(self.glyph, "CLOSE", false, C.sub) end)
  close:SetScript("OnClick", function() win:Hide() end)
  ui.close = close
  local line = S.Hairline(win)
  line:SetPoint("TOPLEFT", 0, -HEADER); line:SetPoint("TOPRIGHT", 0, -HEADER)

  -- sidebar
  local side = CreateFrame("Frame", nil, win)
  side:SetPoint("TOPLEFT", 0, -HEADER - 1)
  side:SetPoint("BOTTOMLEFT")
  side:SetWidth(SIDEBAR)
  local vline = win:CreateTexture(nil, "ARTWORK")
  vline:SetTexture(S.WHITE); vline:SetVertexColor(1, 1, 1, 0.06); vline:SetWidth(1)
  vline:SetPoint("TOPLEFT", side, "TOPRIGHT"); vline:SetPoint("BOTTOMLEFT", side, "BOTTOMRIGHT")

  -- content area
  local main = CreateFrame("Frame", nil, win)
  main:SetPoint("TOPLEFT", SIDEBAR + PAD_X, -HEADER - 1 - PAD_Y)
  main:SetPoint("BOTTOMRIGHT", -PAD_X, PAD_Y)

  for i, p in ipairs(PAGES) do
    local b = CreateFrame("Button", nil, side)
    b:SetSize(SIDEBAR, 32)
    b:SetPoint("TOPLEFT", 0, -8 - (i - 1) * 34)
    b.bg = S.Fill(b, 1, 1, 1, 0.05)
    b.bar = b:CreateTexture(nil, "ARTWORK")
    b.bar:SetTexture(S.WHITE); b.bar:SetVertexColor(C.bronze[1], C.bronze[2], C.bronze[3], 1)
    b.bar:SetWidth(2); b.bar:SetPoint("TOPLEFT", 0, -8); b.bar:SetPoint("BOTTOMLEFT", 0, 8)
    b.text = S.Text(b, 12, C.dim)
    b.text:SetPoint("LEFT", 16, 0)
    b.text:SetText(p.label)
    b:SetScript("OnEnter", function(self) if ui.page ~= p.key then self.text:SetTextColor(C.text[1], C.text[2], C.text[3]) end end)
    b:SetScript("OnLeave", function(self) if ui.page ~= p.key then self.text:SetTextColor(C.dim[1], C.dim[2], C.dim[3]) end end)
    b:SetScript("OnClick", function() selectPage(p.key) end)
    tabs[p.key] = b

    local page = CreateFrame("Frame", nil, main)
    page:SetAllPoints()
    page:Hide()
    p.build(page)
    pages[p.key] = page
  end
  ui.tabs = tabs

  win:SetScript("OnShow", function() SG:RefreshOptions() end)
  selectPage("now")
end

------------------------------------------------------------------ keeping it current
function SG:OptionsStatus()
  local lines = { SG:DescribeContext(false) }
  local recs = SG.recs and SG.recs.list or {}
  if #recs == 0 then
    lines[#lines + 1] = "Active right now: nothing in your bags"
  else
    for _, r in ipairs(recs) do
      lines[#lines + 1] = string.format("Active right now: %s - %s", r.item.link or r.item.name or "?", table.concat(r.why or {}, ", "))
    end
  end
  return table.concat(lines, "\n")
end

function SG:RefreshOptions()
  if not win or not win:IsShown() then return end
  if ui.page == "now" then refreshNow()
  elseif ui.page == "alerts" then
    ui.when:Select(whenIndex())
    for _, seg in ipairs({ ui.trinket, ui.ring }) do
      local group = seg == ui.trinket and "TRINKET" or "FINGER"
      seg:Select((SG.char.replace and SG.char.replace[group] or 0) + 1)
      seg.desc:SetText(pairDesc(group))
    end
    ui.sound:SetChecked(SG.db.sound)
  elseif ui.page == "display" then
    ui.label:SetChecked(SG.db.showLabel)
    ui.badges:SetChecked(SG.db.bagBadges)
    ui.tooltip:SetChecked(SG.db.tooltipLine)
    ui.unlock:SetLabel(SG:Unlocked() and "Lock" or "Unlock")
    ui.moveDesc:SetText(SG.Mover.EUI() and "Opens EllesmereUI's Unlock Mode, under Situational Gear."
      or "Grid, snapping and coordinates. Esc or Done to finish.")
  elseif ui.page == "ignored" then
    local list = {}
    for id, name in pairs(SG.char.ignore or {}) do list[#list + 1] = { id = id, name = type(name) == "string" and name or tostring(id) } end
    table.sort(list, function(a, b) return a.name < b.name end)
    for i, r in ipairs(ui.ign) do
      local e = list[i]
      r.itemID = e and e.id
      if e then r.text:SetText(e.name); r:Show() else r:Hide() end
    end
    ui.ignNone:SetShown(#list == 0)
  end
end

function SG:OpenOptions(page)
  if not win then build() end
  if SettingsPanel and SettingsPanel.IsShown and SettingsPanel:IsShown() and HideUIPanel then HideUIPanel(SettingsPanel) end
  win:Show()
  if page then selectPage(page) else SG:RefreshOptions() end
end

function SG:ToggleOptions()
  if win and win:IsShown() then win:Hide() else SG:OpenOptions() end
end

SG:Listen("CONTEXT_CHANGED", function() SG:RefreshOptions() end)
SG:Listen("RECOMMENDATION_CHANGED", function() SG:RefreshOptions() end)
SG:Listen("INVENTORY_CHANGED", function() SG:RefreshOptions() end)   -- names in the trinket/ring descriptions
SG:Listen("UNLOCK_CHANGED", function() SG:RefreshOptions() end)

------------------------------------------------------------------ a small entry in Esc > Options > AddOns that opens the window
local stub = CreateFrame("Frame", "SituationalGearOptions")
stub.name = "Situational Gear"
local stubBuilt
stub:SetScript("OnShow", function(self)
  if stubBuilt then return end
  stubBuilt = true
  local t = S.Text(self, 14, C.text)
  t:SetPoint("TOPLEFT", 16, -16)
  t:SetText("Situational Gear")
  local d = S.Text(self, 11, C.sub)
  d:SetPoint("TOPLEFT", t, "BOTTOMLEFT", 0, -8)
  d:SetText("Settings live in their own window. Type /sg to open it any time.")
  local b = S.Button(self, "Open settings", 112)
  b:SetPoint("TOPLEFT", d, "BOTTOMLEFT", 0, -12)
  b:SetScript("OnClick", function() SG:OpenOptions() end)
  ui.stubOpen = b
end)
if Settings and Settings.RegisterCanvasLayoutCategory then
  local category = Settings.RegisterCanvasLayoutCategory(stub, stub.name)
  Settings.RegisterAddOnCategory(category)
elseif InterfaceOptions_AddCategory then
  InterfaceOptions_AddCategory(stub)
end
SG._optionsStub = stub
SG._optionsWindow = function() return win end
