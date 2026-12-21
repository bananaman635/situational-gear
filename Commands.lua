-- Slash commands: /sg
local _, SG = ...

-- Enemy groups that items in the data care about (for /sg tag)
local GROUPS = {}
for _, it in pairs(SG.Items) do
  if it.fams then for _, f in ipairs(it.fams) do GROUPS[f] = true end end
end
-- Creature types the game reports (beast, undead ...)
local TYPES = {}
for _, key in pairs(SG.CreatureTypes) do TYPES[key] = true end
local function typeList()
  local t = {}
  for k in pairs(TYPES) do t[#t + 1] = k:lower() end
  table.sort(t)
  return table.concat(t, ", ")
end

local function groupList()
  local t = {}
  for k in pairs(GROUPS) do t[#t + 1] = k:lower() end
  table.sort(t)
  return table.concat(t, ", ")
end

local function help()
  SG:Print("/sg opens the settings. Commands:")
  SG:PrintMore("  /sg popup  - show the alert again")
  SG:PrintMore("  /sg test  - show a test alert (again for another biome); /sg test raid - the raid boss banner and button; /sg test pull - the potion at the pull")
  SG:PrintMore("  /sg tag <group>  - remember your target's enemy group (e.g. /sg tag troll); /sg untag forgets it")
  SG:PrintMore("  /sg boss <type>  - set a raid boss's type from its tooltip: the boss you're targeting before the pull, or the one you pulled last (e.g. /sg boss demon)")
  SG:PrintMore("  /sg bosses  - raid bosses whose type SG doesn't know yet, and the types you set (/sg bosses clear empties the list)")
end

SLASH_SITUATIONALGEAR1 = "/sg"
SlashCmdList.SITUATIONALGEAR = function(msg)
  msg = (msg or ""):match("^%s*(.-)%s*$")
  local cmd, rest = msg:match("^(%S*)%s*(.-)$")
  cmd = (cmd or ""):lower()

  if cmd == "" then
    SG:OpenOptions()
  elseif cmd == "help" then
    help()
  elseif cmd == "tag" or cmd == "untag" then
    local t = SG.ctx.target
    if not t then SG:Print("target an enemy first"); return end
    if not t.npcID then
      if SG.ctx.inInstance then
        SG:Print("inside dungeons and raids the game hides which mob this is, so tags can't work here. SG only uses biome bonuses inside instances.")
      else
        SG:Print("can't tag this target (the game didn't give an NPC ID)")
      end
      return
    end
    if cmd == "untag" then
      SG.db.enemyTags[t.npcID] = nil
      SG:Print("forgot enemy group for %s", t.name or ("NPC " .. t.npcID))
    else
      local key = rest:upper():gsub("[%s%-]+", "_")
      if TYPES[key] then
        SG:Print("%s is a creature type: SG reads creature types from the game (Alerts > Creature types). Tags are only for enemy groups (%s).", rest:lower(), groupList())
        return
      end
      if not GROUPS[key] then SG:Print("unknown group '%s'. Groups: %s", rest, groupList()); return end
      SG.db.enemyTags[t.npcID] = key
      SG:Print("%s is now tagged as %s (remembered for every %s)", t.name or ("NPC " .. t.npcID), key:lower(), t.name or "of this NPC")
    end
    SG:RefreshContext("tag")
  elseif cmd == "popup" then
    wipe(SG.swap.dismissed)
    if SG.RefreshRecommendation then SG.RefreshRecommendation("popup") end
    SG:CheckPrompt(true)
    if not SG:PopupShown() then SG:Print("nothing to swap right now") end
  elseif cmd == "test" then
    if rest:lower() == "raid" then
      local t = not InCombatLockdown() and SG:TestRaidPick()
      if InCombatLockdown() then SG:Print("try the test after combat")
      elseif t then SG:Print("a %s boss as it would look: the raid button, the banner and (click the button) the list. Picking equips nothing.", SG.TypeLabel(t):lower())
      else SG:Print("none of your gear or potions has a bonus against a creature type, so raid bosses get no banner") end
    elseif rest:lower() == "pull" then
      if not SG:TestPullPrompt() then SG:Print("no slaying potions in the data to show") end
    elseif not SG:TestAlert() then SG:Print("no biome items in the data to show") end
  elseif cmd == "boss" then
    SG:SetBossType(rest)
  elseif cmd == "bosses" then
    if rest:lower() == "clear" then
      wipe(SG.db.bossLog)
      SG:Print("boss log emptied")
    else
      SG:PrintBossLog()
    end
  else
    help()
  end
end

-- warn once if the client build differs from the data build
SG:Listen("LOADED", function()
  local build = select(2, GetBuildInfo())
  local dataBuild = SG.DataVersion.build:match("(%d+)$")
  if build and dataBuild and tostring(build) ~= dataBuild then
    SG:Debug("data was generated for build %s, your client is %s. Biomes may be slightly out of date.", dataBuild, tostring(build))
  end
end)
