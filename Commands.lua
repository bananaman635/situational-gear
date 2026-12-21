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
  SG:Print("/sg opens the options. Commands:")
  SG:PrintMore("  /sg sets  - open your gear sets")
  SG:PrintMore("  /sg ctx  - show where you are and what you're targeting")
  SG:PrintMore("  /sg debug  - print every context change to chat (toggle)")
  SG:PrintMore("  /sg tag <group>  - remember your target's enemy group (e.g. /sg tag troll)")
  SG:PrintMore("  /sg untag  - forget your target's enemy group")
  SG:PrintMore("  /sg groups  - list enemy groups items care about")
  SG:PrintMore("  /sg items  - list the situational items you're wearing or carrying")
  SG:PrintMore("  /sg best  - what to swap to right now (and why)")
  SG:PrintMore("  /sg popup  - show the alert again (/sg popup reset puts it back at the top of the screen)")
  SG:PrintMore("  /sg test  - show a test alert (again for another biome); /sg test note - a test swap note; /sg test raid - the raid boss banner and button; /sg test pull - the potion at the pull")
  SG:PrintMore("  /sg move  - unlock the alert and biome label to drag them (again to lock)")
  SG:PrintMore("  /sg ignore <item>  - never suggest that item (shift-click Equip on the alert does the same); /sg unignore <item>")
  SG:PrintMore("  /sg slot trinket top|bottom|auto  - which trinket comes off when SG swaps one in (same for ring)")
  SG:PrintMore("  /sg auto on|off  - let SG equip the best gear itself, out of combat (default off)")
  SG:PrintMore("  /sg bosses  - raid bosses you pulled whose type SG doesn't know yet (/sg bosses clear empties it)")
  SG:PrintMore("  /sg about  - version, data build and credits")
end

SLASH_SITUATIONALGEAR1 = "/sg"
SlashCmdList.SITUATIONALGEAR = function(msg)
  msg = (msg or ""):match("^%s*(.-)%s*$")
  local cmd, rest = msg:match("^(%S*)%s*(.-)$")
  cmd = (cmd or ""):lower()

  if cmd == "" or cmd == "options" or cmd == "config" then
    SG:OpenOptions()
  elseif cmd == "sets" then
    SG:OpenOptions("sets")
  elseif cmd == "help" then
    help()
  elseif cmd == "ctx" then
    SG:Print(SG:DescribeContext(false))
  elseif cmd == "debug" then
    SG.db.debug = not SG.db.debug
    SG:Print(SG.db.debug and "debug on until you log out or /reload (/sg debug again to stop)" or "debug off")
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
  elseif cmd == "items" then
    SG:ListItems()
  elseif cmd == "best" then
    SG:PrintBest()
  elseif cmd == "ignore" then
    SG:Ignore(rest, true)
  elseif cmd == "unignore" then
    SG:Ignore(rest, false)
  elseif cmd == "slot" then
    local what, pos = rest:lower():match("^(%a*)%s*(%w*)$")
    local group = (what == "trinket" or what == "trinkets") and "TRINKET" or (what == "ring" or what == "rings") and "FINGER" or nil
    local n = ({ top = 1, ["1"] = 1, bottom = 2, ["2"] = 2, auto = 0, automatic = 0 })[pos or ""]
    if group and n then
      SG:SetReplaceSlot(group, n)
      SG:Print("swapping in a %s now takes off %s.", SG.PAIR_NAMES[group], SG:ReplaceText(group))
      if SG.RefreshOptions then SG:RefreshOptions() end
    else
      SG:Print("swapping in a trinket takes off %s.", SG:ReplaceText("TRINKET"))
      SG:Print("swapping in a ring takes off %s.", SG:ReplaceText("FINGER"))
      SG:PrintMore("  change it with /sg slot trinket top|bottom|auto (or ring), or in the options (/sg)")
    end
  elseif cmd == "auto" then
    local a = rest:lower()
    if a == "on" then SG.char.autoSwap = true; SG:Print("auto-swap on: SG equips the best gear itself before pulls (never in combat). /sg auto off to stop.")
    elseif a == "off" then SG.char.autoSwap = nil; SG:Print("auto-swap off: SG asks with the alert.")
    else SG:Print("auto-swap is %s. /sg auto on or /sg auto off", SG.char.autoSwap and "on" or "off") end
  elseif cmd == "popup" then
    if rest:lower() == "reset" then
      if SG:ResetPopupPosition() == false then SG:Print("the alert is anchored in EllesmereUI, so it stays where EllesmereUI puts it. Remove its anchor in EllesmereUI's Unlock Mode to move it.")
      else SG:Print("alert moved back to its default spot") end
    else
      wipe(SG.swap.dismissed)
      if SG.RefreshRecommendation then SG.RefreshRecommendation("popup") end
      SG:CheckPrompt(true)
      if not SG:PopupShown() then SG:Print("nothing to swap right now") end
    end
  elseif cmd == "move" or cmd == "unlock" or cmd == "lock" then
    local on = cmd == "unlock" or (cmd == "move" and not SG:Unlocked())
    SG:SetUnlocked(on)
    SG:Print(on and "frames unlocked: drag the alert, biome label and raid button, then Done (or /sg move) to lock" or "frames locked")
  elseif cmd == "test" then
    if rest:lower() == "note" then
      if not SG:TestNote() then SG:Print("no biome items in the data to show") end
    elseif rest:lower() == "raid" then
      local t = not InCombatLockdown() and SG:TestRaidPick()
      if InCombatLockdown() then SG:Print("try the test after combat")
      elseif t then SG:Print("a %s boss as it would look: the raid button, the banner and (click the button) the list. Picking equips nothing.", SG.TypeLabel(t):lower())
      else SG:Print("none of your gear or potions has a bonus against a creature type, so raid bosses get no banner") end
    elseif rest:lower() == "pull" then
      if not SG:TestPullPrompt() then SG:Print("no slaying potions in the data to show") end
    elseif not SG:TestAlert() then SG:Print("no biome items in the data to show") end
  elseif cmd == "bosses" then
    if rest:lower() == "clear" then
      wipe(SG.db.bossLog)
      SG:Print("boss log emptied")
    else
      SG:PrintBossLog()
    end
  elseif cmd == "groups" then
    SG:Print("enemy groups: %s", groupList())
  elseif cmd == "about" then
    local d = SG.DataVersion
    SG:Print("Situational Gear %s - data for build %s (generated %s)", tostring(SG.version), d.build, d.generated)
    SG:PrintMore("  Biome and area data: WoW: Forever game files. Item data: wowsims/forever (MIT), https://github.com/wowsims/forever")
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
