-- Swap: equips a recommendation (out of combat only), remembers what it took off so it can suggest
-- swapping back later, and decides when the one popup should appear. The popup itself is UI.lua.
local _, SG = ...
local Safe = SG.Safe

local DEBOUNCE = 1.0      -- seconds: wait before prompting so zone borders and target flicker don't spam

------------------------------------------------------------------ swapping back
-- SG.char.swappedOut[invSlot] = { id, link }: what was in that slot before SG swapped it.
local function swappedOut() SG.char.swappedOut = SG.char.swappedOut or {}; return SG.char.swappedOut end

-- Swapped-out items still in your bags, in the same shape as SG.inv.list entries.
function SG.SwapBackCandidates()
  local out, want = {}, {}
  for slot, it in pairs(swappedOut()) do
    if Safe(GetInventoryItemID("player", slot)) == it.id then
      swappedOut()[slot] = nil                        -- it's back on: nothing to remember
    else
      want[it.id] = { id = it.id, link = it.link, slot = slot }
    end
  end
  if next(want) == nil then return out end
  for bag = 0, 4 do
    for slot = 1, (Safe(C_Container.GetContainerNumSlots(bag)) or 0) do
      local info = C_Container.GetContainerItemInfo(bag, slot)
      local id = info and Safe(info.itemID)
      if id and want[id] then
        local _, _, _, loc = C_Item.GetItemInfoInstant(id)
        out[#out + 1] = { id = id, link = Safe(info.hyperlink) or want[id].link, where = { bag = bag, slot = slot },
                          slot = SG.SLOT_OF[loc or ""], data = SG.Items[id], name = want[id].link, original = want[id].slot }
      end
    end
  end
  return out
end

------------------------------------------------------------------ equipping
local function equipFn() return (C_Item and C_Item.EquipItemByName) or EquipItemByName end

-- free slots in your normal bags (special bags like quivers and soul bags can't take gear)
local function freeBagSlots()
  local n = 0
  if not (C_Container and C_Container.GetContainerNumFreeSlots) then return 99 end
  for bag = 0, 4 do
    local free, kind = C_Container.GetContainerNumFreeSlots(bag)
    free, kind = Safe(free), Safe(kind)
    if type(free) == "number" and (kind == nil or kind == 0) then n = n + free end
  end
  return n
end

local VERIFY_DELAY = 0.5   -- the game moves the item a moment after the call

-- Equips every swap in recs, then checks a moment later that each one actually went on
-- (the game doesn't say when it refuses). done(okCount, failedNames) is called after the check.
-- Returns how many it tried (0 in combat or when nothing could be tried).
function SG:ApplyRecommendation(recs, done)
  if InCombatLockdown() then SG:Print("can't change gear in combat - try again after the fight"); return 0 end
  if CursorHasItem and Safe(CursorHasItem()) then SG:Print("put down the item on your cursor first, then try again"); return 0 end
  local fn = equipFn()
  if not fn then return 0 end
  local free, tried = freeBagSlots(), {}
  for _, r in ipairs(recs or {}) do
    local link = r.item.link or r.item.id
    -- a two-hander pushes your off hand into your bags, which needs a free slot
    local needsRoom = r.slot == 16 and r.item.equipLoc == "INVTYPE_2HWEAPON" and Safe(GetInventoryItemID("player", 17)) ~= nil
    if needsRoom and free < 1 then
      SG:Print("can't equip %s: your off hand needs a free bag slot and your bags are full", r.item.link or "?")
    else
      if needsRoom then free = free - 1 end
      if r.replaces and not swappedOut()[r.slot] then
        swappedOut()[r.slot] = { id = r.replaces, link = r.replacesLink }  -- remember the original only once
      end
      if swappedOut()[r.slot] and swappedOut()[r.slot].id == r.item.id then swappedOut()[r.slot] = nil end -- swapping back
      pcall(fn, link, r.slot)
      tried[#tried + 1] = r
    end
  end
  if #tried > 0 then
    C_Timer.After(VERIFY_DELAY, function()
      local ok, failed = {}, {}
      for _, r in ipairs(tried) do
        local name = r.item.link or tostring(r.item.id)
        if Safe(GetInventoryItemID("player", r.slot)) == r.item.id then ok[#ok + 1] = name else failed[#failed + 1] = name end
      end
      if #failed > 0 then
        SG.SwapBackCandidates()   -- forgets "what SG took off" for slots where the original is still on
        SG:Print("couldn't equip %s - the game refused it (moved, sold, or not equippable right now?)", table.concat(failed, ", "))
      end
      if done then done(ok, failed) end
    end)
  end
  return #tried
end

------------------------------------------------------------------ when to prompt
SG.swap = { dismissed = {}, token = 0, current = nil }

function SG.RecsKey(recs, sit)
  local parts = {}
  for _, r in ipairs(recs or {}) do parts[#parts + 1] = r.slot .. "=" .. r.item.id end
  return table.concat(parts, ",") .. "|" .. ((sit and sit.label) or "")
end

-- Decide what the popup should show right now. Called after the debounce, and after combat.
function SG:CheckPrompt()
  if InCombatLockdown() then SG:HidePopup(true, true); return end
  local recs = SG.recs
  if not recs or #recs.list == 0 then SG.swap.current = nil; SG:HidePopup(); return end
  local key = SG.RecsKey(recs.list, recs.situation)
  if SG.swap.dismissed[key] then SG:HidePopup(); return end
  SG.swap.current = { recs = recs, key = key }
  if SG.char.autoSwap then
    SG:HidePopup()
    local tried = SG:ApplyRecommendation(recs.list, function(ok, failed)
      if #ok > 0 then SG:Print("swapped in %s", table.concat(ok, ", ")) end
      if #failed > 0 then SG.swap.dismissed[key] = true end   -- don't retry the same failing swap over and over
    end)
    if tried == 0 then SG.swap.dismissed[key] = true end
    return
  end
  if SG.db.popupOff then SG:HidePopup(); return end
  SG:ShowPopup(recs)
end

local function schedule()
  SG.swap.token = SG.swap.token + 1
  local my = SG.swap.token
  C_Timer.After(DEBOUNCE, function() if my == SG.swap.token then SG:CheckPrompt() end end)
end
SG.SchedulePrompt = schedule

function SG:DismissPrompt()
  if SG.swap.current then SG.swap.dismissed[SG.swap.current.key] = true end
  SG:HidePopup()
end

function SG:AcceptPrompt()
  local cur = SG.swap.current
  if not cur then SG:HidePopup(); return end
  local tried = SG:ApplyRecommendation(cur.recs.list, function(ok) SG:PopupResult(ok) end)
  if tried == 0 then SG:HidePopup() end
end

SG:Listen("RECOMMENDATION_CHANGED", function() schedule() end)
SG:On("PLAYER_REGEN_DISABLED", function() SG.swap.token = SG.swap.token + 1; SG:HidePopup(true, true) end)
SG:On("PLAYER_REGEN_ENABLED", function()
  if SG.RefreshRecommendation then SG.RefreshRecommendation("combat ended") end
  schedule()
end)
