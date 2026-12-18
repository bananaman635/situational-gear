-- Secret-value guards. The game can hide unit and other values from addons ("secret values").
-- Comparing, doing math on, or using a secret as a table key throws an error, so every value
-- from a unit/zone API goes through SG.Safe() before the addon uses it.
local _, SG = ...

local issecret = issecretvalue

function SG.IsSecret(v)
  return issecret ~= nil and issecret(v) == true
end

-- Returns v, or nil if the game has hidden it.
function SG.Safe(v)
  if issecret ~= nil and issecret(v) == true then return nil end
  return v
end

-- Calls fn(...) and returns its first two results with secrets replaced by nil.
-- Also returns a third value: true if anything was secret.
function SG.SafeCall2(fn, ...)
  if type(fn) ~= "function" then return nil, nil, false end
  local ok, a, b = pcall(fn, ...)
  if not ok then return nil, nil, false end
  local hidden = SG.IsSecret(a) or SG.IsSecret(b)
  return SG.Safe(a), SG.Safe(b), hidden
end
