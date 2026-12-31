-- The profiles a player can start from: Endgame, Leveling and Essentials, each showing less of the HUD than the one
-- before, Skilling, which shows src/data/skilling in place of the combat HUD and reminds of a familiar, and Blank, with
-- nothing on. The guided setup starts from one, and the Profiles page adds a profile from any of them. A new install
-- starts on Leveling until the setup is saved.
-- Pure: reads and writes go through a store with get(key), set(key, table) and delete(key).
local alerts = require("src/settings/alerts")
local buffhomes = require("src/data/buffhomes")
local buffmatch = require("src/track/buffmatch")
local buffrows = require("src/data/buffrows")
local fit = require("src/settings/fit")
local id = require("src/data/gameids")
local ids = require("src/data/ids")
local labels = require("src/settings/labels")
local modules = require("src/data/modules")
local presets = require("src/data/presets")
local profiles = require("src/settings/profiles")
local savedammo = require("src/settings/savedammo")
local savedappearance = require("src/settings/savedappearance")
local savedbuffrows = require("src/settings/savedbuffrows")
local savedbuffs = require("src/settings/savedbuffs")
local savedcooldownbars = require("src/settings/savedcooldownbars")
local savedlayout = require("src/settings/savedlayout")
local savedparty = require("src/settings/savedparty")
local savedresourcebars = require("src/settings/savedresourcebars")
local savedscale = require("src/settings/savedscale")
local savedupgrade = require("src/settings/savedupgrade")
local skilling = require("src/data/skilling")
local tileborder = require("src/settings/tileborder")
local util = require("src/lib/util")

local templates = {}

-- The src/data/families ids kept up, whose tiles show while missing. The other potions only show while they run.
local COMBAT_KEPT = { "overload" }
local SKILLING_KEPT = { "familiar" }
-- The src/data/modules switches Skilling turns off.
local SKILLING_OFF = { "unitFrames", "cooldownBars", "resourceBars", "targetDebuffs", "targetPlate" }

-- The abilities on the templates' cooldown bars whose buff the buff bar shows, which their icons show in its place,
-- and the defensive abilities, which the Defensives buff row shows, by cooldown key: hidden from the rows.
local SHOWN_ELSEWHERE = {
  "MAGIC_SUNSHINE",
  "MAGIC_SONIC_BOOM",
  "MAGIC_CHOKE",
  "RANGED_DEATHS_SWIFTNESS",
  "RANGED_IMBUE_SHADOWS",
  "RANGED_GALESHOT",
  "NECROMANCY_LIVING_DEATH",
  "NECROMANCY_SPLIT_SOUL",
  "NECROMANCY_INVOKE_DEATH",
  "NECROMANCY_THREADS_OF_FATE",
  "STRENGTH_BERSERK",
  "ATTACK_METEOR_STRIKE",
  "STRENGTH_CHAOS_ROAR",
  "MELEE_DISMEMBER",
  table.unpack(presets.DAMAGE_REDUCTION),
}
-- What stands for a familiar, which Skilling reminds of.
local FAMILIAR = id.Sprite.COMBAT_ICON_BUFF_2
local ELDER_OVERLOAD = ids.item(id.Obj._6DOSECOMBOELDEROVERLOAD)

-- The icon backgrounds a template gives buffs and debuffs, and the cooldown icons in ON_DARK.
local GREY, DARK = 0x3a3a3a, 0x1a1a1a

-- Adds a buff row called title with larger icons, holding entries as src/settings/savedbuffrows keeps them. The first
-- one's place in src/settings/savedlayout is over the combat buffs.
local ADDED_SIZE = 36
local function addBuffRow(s, title, entries)
  local name = s.addBuffRow()
  s.setBuffRow(name, "title", title)
  s.setBuffRow(name, "size", ADDED_SIZE)
  for _, entry in ipairs(entries) do
    s.setInBuffRow(name, entry, true)
  end
  return name
end

-- Writes text small and low on the icon of entry, clear of the time or count in the middle.
local function nameIcon(s, entry, text)
  if entry ~= nil then
    s.setBuffIcon(entry, "text", text)
    s.setBuffIconLabel(entry, "Name", { on = true, size = labels.SIZE.min, y = 1 })
  end
end

-- Files every buff of src/data/buffhomes in the row that rowOf(buff) gives, in their order there, and hides those of
-- SHOWN_ELSEWHERE.
local function fileBuffs(s, rowOf)
  local order = {}
  for _, buff in ipairs(buffhomes.LIST) do
    local row = rowOf(buff)
    s.setBuffCategory(buff.sprite, row)
    if row ~= "hidden" then
      order[#order + 1] = buff.sprite
    end
  end
  s.setOrder("buffs", order)
  for _, key in ipairs(SHOWN_ELSEWHERE) do
    local info = presets.INFO[key]
    for _, sprite in ipairs(buffmatch.sprites(key, info.icon, info.forms)) do
      s.setBuffCategory(sprite, "hidden")
    end
  end
end

-- Skilling: the unit frames, cooldown, resource and cast bars and target debuffs off, keeping up its families with no
-- target too. A Skilling buff row shows what src/data/skilling marks for it, with the porter's icons saying whether it
-- is on, and the Upkeep buffs and Player debuffs, as icons under them, show the rest of that list. Other combat buffs
-- are hidden.
local function skillingProfile(s)
  for _, module in ipairs(SKILLING_OFF) do
    modules.set(s, module, false)
  end
  s.setKeptFamilies(SKILLING_KEPT)
  local shared = skilling.SHARED
  local bar, upkeep, debuffs = {}, { FAMILIAR }, util.copy(shared.debuffs)
  for _, row in ipairs(skilling.ROWS) do
    local sprite, isDebuff = row.sprite, row.kind == "debuff"
    if sprite ~= nil and row.bar then
      bar[#bar + 1] = isDebuff and savedbuffrows.debuffEntry("player", sprite) or sprite
    elseif sprite ~= nil then
      local list = isDebuff and debuffs or upkeep
      list[#list + 1] = sprite
    end
  end
  table.move(shared.bar, 1, #shared.bar, #bar + 1, bar)
  table.move(shared.upkeep, 1, #shared.upkeep, #upkeep + 1, upkeep)
  s.setBuffRowTimer(addBuffRow(s, "Skilling", bar), "background", GREY)
  nameIcon(s, skilling.PORTER_ON, "On")
  nameIcon(s, skilling.PORTER_OFF and savedbuffrows.debuffEntry("player", skilling.PORTER_OFF), "Off")
  fileBuffs(s, function()
    return "hidden"
  end)
  for _, entry in ipairs(bar) do
    if type(entry) == "number" then
      s.setBuffCategory(entry, "hidden")
    end
  end
  for _, sprite in ipairs(upkeep) do
    s.setBuffCategory(sprite, "upkeep")
  end
  s.setOrder("buffs", upkeep)
  for _, sprite in ipairs(debuffs) do
    s.setTracked("player", sprite, true)
  end
  s.setOrder("player", debuffs)
  s.setBuffTimer("playerDebuffs", "show", "icons")
end

-- The cooldown icons a template puts on DARK, whose art is light.
local ON_DARK = {
  ids.AMMO_KEY,
  "ITEM_VULNERABILITY_BOMB",
  "NECROMANCY_INVOKE_DEATH",
  "NECROMANCY_SPLIT_SOUL",
  "NECROMANCY_THREADS_OF_FATE",
}
local BLACK_LINE = tileborder.HUD.square

-- What every template for combat has: every buff in the row that rowOf(buff) gives, new skilling and event buffs
-- hidden, a Defensives buff row of the defensive abilities' buffs, and prayer on the player frame.
local function combat(s, rowOf)
  addBuffRow(s, "Defensives", presets.DAMAGE_REDUCTION)
  s.trackArmy()
  s.setOtherBuffs(false)
  fileBuffs(s, rowOf)
  s.setElementLabel("playerPrayer", "on", true)
end

-- Endgame: everything, with the damage meter and a tile while no overload runs, whose boosts it hides.
local function endgame(s)
  combat(s, function(buff)
    return buff.boost and "hidden" or buff.row
  end)
  s.setKeptFamilies(COMBAT_KEPT)
  s.setAppearance("meter", true)
end

-- Leveling: Endgame without what a new character has no use for yet, and with the potions for one stat.
local function leveling(s)
  combat(s, function(buff)
    return buff.row
  end)
  modules.set(s, "nameplates", false)
  modules.set(s, "enemyNames", false)
end

-- Essentials: Leveling with only the unit frames, the main resource bars, the Major and Rotation bars and the target's
-- debuffs, which leaves the game its own buff bars and group window.
local ESSENTIALS_OFF = { "party", "combatBuffs", "upkeepBuffs", "playerDebuffs" }
-- The Utility, Defensives and Conjures cooldown bars.
local ESSENTIALS_COOLDOWN_BARS_OFF = { "utility", "custom1", "custom2" }
local function essentials(s)
  leveling(s)
  for _, module in ipairs(ESSENTIALS_OFF) do
    modules.set(s, module, false)
  end
  for _, name in ipairs(ESSENTIALS_COOLDOWN_BARS_OFF) do
    s.setCooldownBar(name, "on", false)
  end
  for _, name in ipairs(s.addedBuffRowNames()) do
    s.setBuffRow(name, "on", false)
  end
end

-- Blank: every module, part and bar off but the minimap button, which opens the options. The cooldown bars that cannot
-- be deleted hold no ability.
local function blank(s)
  for _, module in ipairs(modules.LIST) do
    modules.set(s, module.id, module.id == "minimapButton")
  end
  s.setAppearance("fadeBars", false)
  for name in pairs(s.resourceBars()) do
    s.setResourceBar(name, "on", false)
  end
  for _, name in ipairs(s.cooldownBarNames()) do
    if not s.deleteCooldownBar(name) then
      s.setCooldownBar(name, "on", false)
      for _, style in ipairs(savedcooldownbars.STYLES) do
        s.setAbilities(name, style, {})
      end
    end
  end
end

-- The look every template starts with: Verdana for the HUD, which its bars, party frames and labels follow, and for
-- names over heads, unit frames as tall as the rotation's icons and smaller combat buff icons.
local FRAME = { w = 220, h = 40 }
local LOOK = { font = "verdana", combatBuffsIcon = 32 }
LOOK.targetPlateIconBackground = GREY
LOOK.targetPlateFont, LOOK.playerPlateFont, LOOK.enemyPlateFont = "verdana", "verdana", "verdana"
LOOK.playerWidth, LOOK.playerHeight, LOOK.targetWidth, LOOK.targetHeight = FRAME.w, FRAME.h, FRAME.w, FRAME.h

-- The cooldown bars and ammo icon of every template: a black line round each icon, ON_DARK's backgrounds, and a flash
-- with no border as what an icon shows runs out.
local function cooldownBars(s)
  for _, name in ipairs(s.cooldownBarNames()) do
    s.setCooldownBar(name, "border", BLACK_LINE)
    s.setCooldownBarTimer(name, "alertBorder", alerts.OFF.alertBorder)
  end
  s.setAmmo("icon", "border", BLACK_LINE)
  for _, key in ipairs(ON_DARK) do
    s.setTileIcon(key, "background", DARK)
  end
end

-- What every template anchors away from its default place, so that little sits under the cast bar: Utility over the
-- target frame, as the upkeep buffs are over the player's, with Defensives beside it and the ammo in use over it, and
-- the familiar's bars under the cast bar.
local ANCHORS = {
  player = { target = "rotation", side = "left", align = "center", gap = 2, offset = 0 },
  target = { target = "rotation", side = "right", align = "center", gap = 2, offset = 0 },
  utility = { target = "target", side = "top", align = "left", gap = 4, offset = 0 },
  custom1 = { target = "utility", side = "right", align = "bottom", gap = 6, offset = 0 },
  ammoIcon = { target = "utility", side = "top", align = "left", gap = 4, offset = 0 },
  ammoText = { target = "ammoIcon", side = "right", align = "bottom", gap = 4, offset = 0 },
  familiarLife = { target = "castbar", side = "bottom", align = "center", gap = 3, offset = 0 },
}
-- How many icons of Defensives fit in a row beside Utility.
local DEFENSIVES_ROW = 5
-- The most that each part with a place of its own takes, but for the meter. The boss frame's w is that of the kill
-- timer beside it, on top of the width in the appearance's field named wide.
local FREE = {
  { name = "sidebar", w = 80, h = 260 },
  { name = "boss", wide = "bossWidth", w = 54, h = 70 },
  { name = "party", w = 120, h = 292 },
}
-- The damage meter's height, and where it sits, right of the target frame, in a window with room for it there.
local METER_H = 172
local METER = { x = 729, y = -476 }

-- Puts what every template has away from its default place there, by ANCHORS, and in a game window windowHeight by
-- windowWidth, nil when unknown, clear of windows, a list of rects as src/settings/fit takes them or nil: what hangs
-- from the Major bar higher, each part of FREE as near to its default place as there is room, and the meter at the
-- right edge where METER has none. Defensives gets rows of DEFENSIVES_ROW where it has longer ones. Reset positions
-- does the same.
function templates.place(s, windowHeight, windowWidth, windows)
  for name, anchor in pairs(ANCHORS) do
    s.setAnchor(name, anchor)
  end
  -- Once Defensives is deleted, a bar the player adds can have its name.
  local bar = s.cooldownBar("custom1")
  if bar ~= nil and bar.title == "Defensives" and bar.perRow > DEFENSIVES_ROW then
    s.setCooldownBar("custom1", "perRow", DEFENSIVES_ROW)
  end
  if windowHeight == nil or windowWidth == nil then
    return
  end
  windows = windows or {}
  local up = fit.major(windowHeight, windows)
  s.startAt(up)
  local taken = fit.around(up)
  table.move(windows, 1, #windows, #taken + 1, taken)
  -- Puts name where box is, or else near toward, and saves that unless it is the default place.
  local function put(name, box, toward)
    local x, y = fit.free(box, toward, taken, windowHeight, windowWidth)
    local default = s.positions()[name]
    if x == nil then
      return
    end
    taken[#taken + 1] = { x = x, y = y, w = box.w, h = box.h }
    if x ~= default.x or y ~= default.y then
      s.setPosition(name, { x = math.floor(x), y = math.floor(y), anchorX = 0.5, anchorY = 1 })
    end
  end
  for _, part in ipairs(FREE) do
    local at, w = s.positions()[part.name], part.w + (s.appearance()[part.wide] or 0)
    local box = { x = at.x, y = at.y, w = w, h = part.h }
    put(part.name, box, { x = at.x + w / 2, y = at.y + part.h / 2 })
  end
  local meter = { x = METER.x, y = METER.y, w = s.appearance().meterWidth, h = METER_H }
  put("meter", meter, { x = windowWidth / 2, y = -windowHeight / 2 })
end

-- What every template starts from before its own changes: LOOK, the cooldown bars, the familiar's bars off, and once on
-- shaded as the HUD's with its special move points green, dark buff icons, the elder overload's named, the debuffs on
-- the player and the target as timer bars as wide as their frames, and every party size showing the player's own cell.
local function base(s)
  for field, value in pairs(LOOK) do
    s.setAppearance(field, value)
  end
  cooldownBars(s)
  for _, name in ipairs({ "familiarLife", "familiarPoints" }) do
    s.setResourceBar(name, "on", false)
    s.setResourceBar(name, "texture", "hud")
  end
  s.setResourceBar("familiarPoints", "colour", "green")
  for _, row in ipairs(buffrows) do
    s.setBuffTimer(row.name, "background", GREY)
  end
  s.setBuffTimer("upkeepBuffs", "border", BLACK_LINE)
  if ELDER_OVERLOAD ~= nil then
    s.setBuffIcon(ELDER_OVERLOAD, "background", GREY)
    nameIcon(s, ELDER_OVERLOAD, "OVL")
  end
  for _, row in ipairs({ "playerDebuffs", "targetDebuffs" }) do
    s.setBuffTimer(row, "show", "bars")
    s.setBuffTimer(row, "width", FRAME.w)
  end
  for tier in pairs(s.partyTiers()) do
    s.setPartyTier(tier, "showSelf", true)
  end
end

-- Each template as { name, about, build(s) }: about is what a player reads of it, and build makes its changes from the
-- base through the saved parts' setters.
templates.LIST = {
  {
    name = "Endgame",
    about = "Leveling plus damage meter, nameplates and overload reminder",
    build = endgame,
  },
  {
    name = "Leveling",
    about = "Essentials plus buffs, debuffs, defensives, movement and party",
    build = leveling,
  },
  {
    name = "Essentials",
    about = "Your frame, your target, adrenaline and your main abilities",
    build = essentials,
  },
  {
    name = "Skilling",
    about = "Porter charges, sprite focus and other buffs, for any skill",
    build = skillingProfile,
  },
  {
    name = "Blank",
    about = "Everything off and nothing set up",
    build = blank,
  },
}

-- The template called name.
function templates.named(name)
  for _, template in ipairs(templates.LIST) do
    if template.name == name then
      return template
    end
  end
end

-- The template a new character starts from, and the one with nothing on.
templates.START, templates.BLANK = templates.named("Leveling"), templates.named("Blank")

-- What a profile started from template saves in a game window windowHeight by windowWidth, or nil when unknown, with
-- windows open, as templates.place takes them, in the HUD's units: a store holding it, and its table of values by key.
function templates.made(template, windowHeight, windowWidth, windows)
  local memory, data = profiles.memory()
  local s = {}
  local parts =
    { savedcooldownbars, savedresourcebars, savedappearance, savedbuffs, savedparty, savedlayout, savedammo }
  for _, part in ipairs(parts) do
    for name, fn in pairs(part.load(memory, windowHeight, windowWidth)) do
      s[name] = fn
    end
  end
  base(s)
  templates.place(s, windowHeight, windowWidth, windows)
  template.build(s)
  return memory, data
end

-- Writes template's settings, as templates.made has them, to store, a profile's src/settings/profiles store, marked as
-- needing no upgrade so it keeps the current default sizes.
function templates.write(store, template, windowHeight, windowWidth, windows)
  local _, data = templates.made(template, windowHeight, windowWidth, windows)
  for key, value in pairs(data) do
    store.set(key, value)
  end
  savedupgrade.markCurrent(store)
end

-- On a new install, names the first profile after templates.START, writes it there and saves the HUD scale that fits
-- the game window, windowHeight by windowWidth. Returns whether it did. An install that has run before keeps its
-- profiles and its scale as they are.
function templates.install(store, windowHeight, windowWidth)
  -- A profile that ever loaded holds at least its upgrade mark.
  if store.get("profiles") ~= nil or profiles.used(store) then
    return false
  end
  local list = profiles.load(store)
  list.countCharacters()
  list.rename(profiles.DEFAULT, templates.START.name)
  templates.write(list.store(profiles.DEFAULT), templates.START, savedscale.start(store, windowHeight, windowWidth))
  return true
end

-- On an install no character has played on, puts the HUD at the scale at which it clears the game windows open and its
-- parts around them. There were none to read as the plugin loaded, before the player was in the game. s is
-- src/settings/settings.
function templates.fitInstall(s)
  local height, width = s.window()
  if height ~= nil and width ~= nil and s.profiles().untouched() then
    s.setHudScale(fit.scale(height, width, s.openWindows()))
    s.resetPositions()
  end
end

return templates
