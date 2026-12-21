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

SG.FreeBagSlots = freeBagSlots

local VERIFY_DELAY = 0.5   -- the game moves the item a moment after the call

-- Equips every swap in recs, then checks a moment later that each one actually went on
-- (the game doesn't say when it refuses). done(okNames, failedNames, okRecs, failedRecs) is called after the check.
-- Returns how many it tried (0 in combat or when nothing could be tried). What it skipped, and why, is in
-- SG.swap.skipped = { { rec = r, reason = "bags full" } }. quiet: no chat lines (Swap mode shows a note instead).
function SG:ApplyRecommendation(recs, done, quiet)
  local say = quiet and function() end or function(...) SG:Print(...) end
  SG.swap.skipped = {}
  local function skipAll(reason)
    for _, r in ipairs(recs or {}) do SG.swap.skipped[#SG.swap.skipped + 1] = { rec = r, reason = reason } end
    return 0
  end
  if InCombatLockdown() then say("can't change gear in combat - try again after the fight"); return skipAll("combat started") end
  if CursorHasItem and Safe(CursorHasItem()) then say("put down the item on your cursor first, then try again"); return skipAll("item on your cursor") end
  local fn = equipFn()
  if not fn then return 0 end
  local free, tried = freeBagSlots(), {}
  for _, r in ipairs(recs or {}) do
    local link = r.item.link or r.item.id
    -- a two-hander pushes your off hand into your bags, which needs a free slot
    local needsRoom = r.slot == 16 and r.item.equipLoc == "INVTYPE_2HWEAPON" and Safe(GetInventoryItemID("player", 17)) ~= nil
    if needsRoom and free < 1 then
      say("can't equip %s: your off hand needs a free bag slot and your bags are full", r.item.link or "?")
      SG.swap.skipped[#SG.swap.skipped + 1] = { rec = r, reason = "bags full" }
    else
      if needsRoom then free = free - 1 end
      if r.set then
        swappedOut()[r.slot] = nil      -- a gear set you put on yourself: nothing to offer back later
      elseif r.replaces and not swappedOut()[r.slot] then
        swappedOut()[r.slot] = { id = r.replaces, link = r.replacesLink }  -- remember the original only once
      end
      if swappedOut()[r.slot] and swappedOut()[r.slot].id == r.item.id then swappedOut()[r.slot] = nil end -- swapping back
      pcall(fn, link, r.slot)
      tried[#tried + 1] = r
    end
  end
  if #tried > 0 then
    C_Timer.After(VERIFY_DELAY, function()
      local ok, failed, okRecs, failedRecs = {}, {}, {}, {}
      for _, r in ipairs(tried) do
        local name = r.item.link or tostring(r.item.id)
        if Safe(GetInventoryItemID("player", r.slot)) == r.item.id then
          ok[#ok + 1] = name; okRecs[#okRecs + 1] = r
        else
          failed[#failed + 1] = name; failedRecs[#failedRecs + 1] = r
        end
      end
      if #failed > 0 then
        SG.SwapBackCandidates()   -- forgets "what SG took off" for slots where the original is still on
        say("couldn't equip %s - the game refused it (moved, sold, or not equippable right now?)", table.concat(failed, ", "))
      end
      if done then done(ok, failed, okRecs, failedRecs) end
    end)
  end
  return #tried
end

------------------------------------------------------------------ when to prompt
SG.swap = { dismissed = {}, token = 0, current = nil, skipped = {} }

------------------------------------------------------------------ notes after Swap mode acts (shown by UI.lua)
local function biomeOf(id)
  local d = SG.Items[id]
  local k = d and SG.Style.ItemBiomes(d)[1]
  return k and SG.Style.BiomeLabel(k)
end

-- the reverse of what was done: each slot gets back what was in it. nil when a slot was empty before
-- (taking an item off into your bags isn't something SG does), so that note has no Undo.
local function reverse(recs)
  local out = {}
  for _, r in ipairs(recs) do
    if not r.replaces then return nil end
    out[#out + 1] = { slot = r.slot, item = { id = r.replaces, link = r.replacesLink, data = SG.Items[r.replaces] },
                      replaces = r.item.id, replacesLink = r.item.link }
  end
  return out
end

local function undoFor(recs, key)
  local back = reverse(recs)
  if not back then return nil end
  return function(result)
    if InCombatLockdown() then result(false); return end
    SG.swap.dismissed[key] = true            -- don't swap it right back in
    local tried = SG:ApplyRecommendation(back, function(ok) result(#ok == #back) end, true)
    if tried == 0 then result(false) end
  end
end

function SG:NoteSwapped(okRecs, sit, key)
  local swaps, backs = {}, {}
  for _, r in ipairs(okRecs) do if r.item.original then backs[#backs + 1] = r else swaps[#swaps + 1] = r end end
  local list = #swaps > 0 and swaps or backs
  local note = { kind = #swaps > 0 and "swap" or "back", items = {}, removed = {}, undo = undoFor(okRecs, key) }
  for _, r in ipairs(list) do
    note.items[#note.items + 1] = r.item
    if r.replaces then note.removed[#note.removed + 1] = { id = r.replaces, link = r.replacesLink } end
  end
  if note.kind == "swap" then
    note.label = SG._alertReason(list[1], sit)
  else
    note.label = biomeOf(list[1].replaces)   -- the biome you left (where the item that came off was boosted); nil: "bonus over"
  end
  return SG:ShowNote(note)
end

function SG:NoteFailed(recs, reason, retry)
  if not recs or not recs[1] then return end
  local note = { kind = "fail", items = {}, reason = reason, retry = retry }
  for _, r in ipairs(recs) do note.items[#note.items + 1] = r.item end
  return SG:ShowNote(note)
end

function SG.RecsKey(recs, sit)
  local parts = {}
  for _, r in ipairs(recs or {}) do parts[#parts + 1] = r.slot .. "=" .. r.item.id end
  return table.concat(parts, ",") .. "|" .. ((sit and sit.label) or "")
end

------------------------------------------------------------------ items you took off yourself
-- Take off a bonus item while its bonus is on and SG won't alert about it again until you move on: another
-- zone, another biome (or night turning to day), or a target of a different creature type. Clearing your
-- target doesn't count. It's still listed in Right now and the raid button's list. Session only.
local takenOff = {}       -- id -> { where = zone and conditions, ttype = target's creature type or nil }
local lastWorn            -- slot -> id, as of the last inventory scan

local function whereNow(sit)
  local keys = {}
  for k in pairs(sit and sit.conds or {}) do keys[#keys + 1] = tostring(k) end
  table.sort(keys)
  return tostring(SG.ctx and (SG.ctx.mapID or SG.ctx.zone) or "") .. "|" .. table.concat(keys, ",")
end

-- what the bonus was against: the target's creature type, or the enemy group you tagged it as
local function targetType(sit)
  local t = sit and sit.types and next(sit.types)
  if t then return t end
  local g = sit and sit.fams and next(sit.fams)
  return g and ("group:" .. g) or nil
end

-- true while id was taken off here; forgets it once you've moved on
function SG.TakenOffHere(id, sit)
  local m = takenOff[id]
  if not m then return false end
  local t = targetType(sit)
  if m.where ~= whereNow(sit) or (m.ttype and t and t ~= m.ttype) then takenOff[id] = nil; return false end
  return true
end

function SG.ForgetTakenOff() wipe(takenOff); lastWorn = nil end

-- moving on is noticed when it happens, even when no alert would show (a target of another type, say)
local function prune()
  if next(takenOff) == nil then return end
  local sit = SG:Situation()
  for id in pairs(takenOff) do SG.TakenOffHere(id, sit) end
end
SG:Listen("CONTEXT_CHANGED", prune)          -- (a target change fires it too)

SG:Listen("INVENTORY_CHANGED", function(inv)
  local now = inv and inv.equipped or {}
  if lastWorn and not InCombatLockdown() then
    local worn = {}
    for _, id in pairs(now) do worn[id] = true end
    local sit
    for _, id in pairs(lastWorn) do
      if not worn[id] then                 -- came off (into your bags, or another slot's item took its place)
        sit = sit or SG:Situation()
        if (SG:ActiveBonus(SG.ItemData(id), sit)) > 0 then
          takenOff[id] = { where = whereNow(sit), ttype = targetType(sit) }
        end
      end
    end
  end
  lastWorn = {}
  for slot, id in pairs(now) do lastWorn[slot] = id end
end)

-- what the alert offers: SG.recs without what you took off here
local function alertRecs(recs)
  local sit = recs.situation
  local function keep(list)
    local out = {}
    for _, r in ipairs(list or {}) do if not SG.TakenOffHere(r.item.id, sit) then out[#out + 1] = r end end
    return out
  end
  local list, choices = keep(recs.list), keep(recs.choices or recs.list)
  if #list == 0 then      -- the best one for its slot came off: the next best is what to offer
    for _, c in ipairs(choices) do if not c.item.original then list[1] = c; break end end
  end
  return { list = list, choices = choices, situation = sit }
end
SG._alertRecs = alertRecs

-- When the alert appears: only when a bonus turns on (a bag item's bonus switches on: you walked into its biome,
-- targeted its creature type in a raid, or picked one up there) or turns off on gear SG put on (the offer to put
-- your usual item back). An alert that's up follows every change; one that's gone (closed, equipped, hidden by a
-- fight) doesn't come back on its own. Nothing is checked in combat or on a flight path, so what changed during
-- one is compared with how it was before: a bonus that came on mid-fight shows once afterwards, and landing
-- in the biome you took off from shows nothing.
local seen = {}           -- what was on offer at the last check: on = { [id] = true } bonus items, back = put-back items

local function offerSets(recs)
  local on, back = {}, {}
  for _, c in ipairs(recs and (recs.choices or recs.list) or {}) do
    if c.item.original then back[c.item.id] = true else on[c.item.id] = true end
  end
  return on, back
end

local function anyNew(now, before)
  for id in pairs(now) do if not (before and before[id]) then return true end end
  return false
end

local function onTaxi() return type(UnitOnTaxi) == "function" and Safe(UnitOnTaxi("player")) == true end
SG.OnTaxi = onTaxi

function SG.ForgetOffers() wipe(seen) end

-- Decide what the popup should show right now. Called after the debounce, after combat and after a flight.
-- force: show it whatever changed (/sg popup asks for it)
function SG:CheckPrompt(force)
  SG.swap.waiting = nil
  if InCombatLockdown() then SG:HidePopup(true, true); return end
  if onTaxi() then return end                                  -- looked at again when you land
  local recs = SG.recs and alertRecs(SG.recs)
  local on, back = offerSets(recs)
  local fresh = anyNew(on, seen.on) or anyNew(back, seen.back)
  seen.on, seen.back = on, back
  if not recs or #recs.list == 0 then SG.swap.current = nil; SG:HidePopup(); return end
  -- keyed on every choice, so "not now" covers the whole list, and another item turning up asks again
  local key = SG.RecsKey(recs.choices or recs.list, recs.situation)
  if fresh then SG.swap.dismissed[key] = nil end               -- closing it lasts until its bonus comes on again
  if SG.swap.dismissed[key] then SG:HidePopup(); return end
  SG.swap.current = { recs = recs, key = key }
  if SG.char.autoSwap then
    SG:HidePopup()
    local quiet = (SG.db.notes or "all") ~= "off"
    local tried = SG:ApplyRecommendation(recs.list, function(ok, failed, okRecs, failedRecs)
      if #ok > 0 and not SG:NoteSwapped(okRecs, recs.situation, key) and not quiet then
        SG:Print("swapped in %s", table.concat(ok, ", "))
      end
      if #failed > 0 then
        SG.swap.dismissed[key] = true    -- don't retry the same failing swap over and over
        if #ok == 0 then SG:NoteFailed(failedRecs, "the game refused it", "Moved, sold or can't be worn now?") end
      end
    end, quiet)
    if tried == 0 then
      SG.swap.dismissed[key] = true
      local skipped = SG.swap.skipped or {}
      if skipped[1] then
        local recsOut = {}
        for _, s in ipairs(skipped) do recsOut[#recsOut + 1] = s.rec end
        SG:NoteFailed(recsOut, skipped[1].reason, skipped[1].reason == "bags full" and "Free a bag slot for your off hand" or nil)
      end
    end
    return
  end
  if SG.db.popupOff then SG:HidePopup(); return end
  if fresh or force or SG:PopupShown() then SG:ShowPopup(recs) end
end

local function schedule()
  SG.swap.waiting = true
  SG.swap.token = SG.swap.token + 1
  local my = SG.swap.token
  C_Timer.After(DEBOUNCE, function() if my == SG.swap.token then SG:CheckPrompt() end end)
end
SG.SchedulePrompt = schedule

function SG:DismissPrompt()
  if SG.swap.current then SG.swap.dismissed[SG.swap.current.key] = true end
  SG:HidePopup(nil, nil, true)       -- you closed it: it goes, even mid-way through picking from a group
end

function SG:AcceptPrompt()
  local cur = SG.swap.current
  if not cur then SG:HidePopup(); return end
  local tried = SG:ApplyRecommendation(cur.recs.list, function(ok) SG:PopupResult(ok) end)
  if tried == 0 then SG:HidePopup() end
end

SG:Listen("RECOMMENDATION_CHANGED", function() schedule() end)
-- a Swap-mode swap that was about to happen when the pull started: say so (it runs again after combat)
local function pendingAuto()
  local recs = SG.recs and alertRecs(SG.recs)
  if not (SG.swap.waiting and SG.char.autoSwap and recs and #recs.list > 0) then return nil end
  if SG.swap.dismissed[SG.RecsKey(recs.choices or recs.list, recs.situation)] then return nil end
  return recs
end

SG:On("PLAYER_REGEN_DISABLED", function()
  local missed = pendingAuto()
  SG.swap.waiting = nil
  SG.swap.token = SG.swap.token + 1
  SG:HidePopup(true, true)
  if missed then SG:NoteFailed(missed.list, "combat started", "Tries again after combat") end
end)
SG:On("PLAYER_REGEN_ENABLED", function()
  if SG.RefreshRecommendation then SG.RefreshRecommendation("combat ended") end
  schedule()
end)
-- landed (a flight path ends by giving you control back)
SG:On("PLAYER_CONTROL_GAINED", function() if not onTaxi() then schedule() end end)
