-- The outer borders: frames of the game's own art that go round a part of the HUD, where a src/settings/tileborder is
-- inside its edge. A part has one while its border, or Global settings' for a part that follows that, is one of
-- tileborder.OUTER, and src/elements/gameframe draws it. One round a player, target or boss frame or the damage meter
-- can hold that part's name on a title bar. The themes set these with the font that goes with them. Pure.
local bardefs = require("src/settings/bardefs")
local tileborder = require("src/settings/tileborder")

local outerborder = {}

local OUTER = tileborder.OUTER
-- Each as a choice of border, whose rgb is its art's own and value what is saved for it.
outerborder.LIST = {
  { id = "window", label = "Game window", rgb = 0x6b5334, value = OUTER.window },
  { id = "gilded", label = "Stone and gold", rgb = 0xb08d57, value = OUTER.gilded },
  { id = "stone", label = "Old school", rgb = 0x7a6d5a, value = OUTER.stone },
  { id = "silver", label = "Silver", rgb = 0xb4b8bc, value = OUTER.silver },
}

-- The setting that holds the border of each part whose border is in a src/settings/savedappearance, with Global
-- settings' as "hud".
local BORDERS = {
  hud = "hudBorder",
  player = "playerBorder",
  target = "targetBorder",
  boss = "bossBorder",
  meter = "meterBorder",
  targetPlate = "targetPlateBorder",
}

-- Which parts have their name on a title bar.
outerborder.TITLES = {
  { id = "none", label = "None" },
  { id = "boss", label = "Boss and meter" },
  { id = "all", label = "Unit frames and meter" },
}
-- The first of those that each has it with, and its name's label with the place that has to be at.
local TITLED = {
  boss = { by = "boss", label = "bossName", place = 4 },
  meter = { by = "boss", label = "meterName", place = 1 },
  player = { by = "all", label = "playerName", place = 4 },
  target = { by = "all", label = "targetName", place = 4 },
}
-- What each border's title bar is: how many pixels it adds to the border's top, where its text goes, as how far up from
-- what the border holds that starts and how tall it is, the colour of a name with none of its own, and its font family,
-- nil for the HUD's.
local TITLE = {
  window = { rise = 28, up = 31, h = 24, rgb = 0xf2c66d, family = "cinzel" },
  gilded = { rise = 27, up = 31, h = 24, rgb = 0xf2c66d, family = "cinzel" },
  stone = { rise = 26, up = 28, h = 24, rgb = 0xffff00 },
  silver = { rise = 26, up = 30, h = 24, rgb = 0xffa940 },
}
-- How far each border goes past what it holds, and does with a title bar.
local REACH, TITLED_REACH = {}, {}
for outer, reach in pairs({ window = 7, gilded = 8, stone = 10, silver = 8 }) do
  REACH[outer] = { side = reach, top = reach, foot = reach }
  TITLED_REACH[outer] = { side = reach, top = reach + TITLE[outer].rise, foot = reach }
end

-- How far border outer goes past what it holds, as { side, top, foot }.
function outerborder.reach(outer, titled)
  return (titled and TITLED_REACH or REACH)[outer]
end

-- Whether a part whose saved border is own has the outer border of hud, Global settings' own: while it follows that, or
-- has plain, the line it starts with, nil for the black one that most do.
function outerborder.follows(own, hud, plain)
  local follows = own == nil or own == "hud" or own == "default" or own == (plain or tileborder.HUD.square)
  return follows and hud ~= nil and hud.outer ~= nil
end

-- The outer border of a part whose saved border is own and Global settings' is hud, or nil for none. plain is as
-- outerborder.follows has it.
function outerborder.of(own, hud, plain)
  if outerborder.follows(own, hud, plain) then
    return hud.outer
  end
  return own ~= nil and own ~= "game" and own.outer or nil
end

-- Whether the part called name has a title bar once its border can hold one: not with its name off or somewhere else.
local function isTitled(appearance, name)
  local titled, titles = TITLED[name], appearance.titles
  if titled == nil or titles ~= "all" and titles ~= titled.by then
    return false
  end
  local label = appearance.labels[titled.label]
  return label.on and not label.outside and label.place == titled.place
end

-- The border of the part called name, such as "player" or "targetPlate", in a src/settings/savedappearance, nil for
-- none, and its TITLE, nil while the name has no title bar. A meter that matches the game's windows has theirs alone.
function outerborder.ofFrame(appearance, name)
  if name == "meter" and appearance.meterMatchWindows then
    return nil
  end
  local plain = name == "meter" and tileborder.METER or nil
  local own = outerborder.of(appearance[BORDERS[name]], appearance.hudBorder, plain)
  return own, isTitled(appearance, name) and TITLE[own] or nil
end

-- Whether any part has a border that can hold a title bar.
function outerborder.titles(appearance)
  for name in pairs(TITLED) do
    if outerborder.ofFrame(appearance, name) ~= nil then
      return true
    end
  end
  return false
end

-- The border of the HUD element called name and its TITLE, as outerborder.ofFrame gives them, from saved,
-- src/settings/settings. The stack bars group has that of the first bar in it with one, and a bar in it none. tier is
-- the size of the party grid shown, a src/track/party tier's id.
function outerborder.ofElement(saved, name, tier)
  local appearance, bars = saved.appearance(), saved.resourceBars()
  if BORDERS[name] ~= nil then
    return outerborder.ofFrame(appearance, name)
  elseif name == bardefs.GROUP then
    for _, bar in ipairs(saved.groupedStacks()) do
      local outer = outerborder.of(bars[bar].border, appearance.hudBorder)
      if outer ~= nil then
        return outer
      end
    end
    return nil
  end
  local own
  if name == "party" then
    own = saved.partyTiers()[tier]
  elseif name == "ammoIcon" then
    own = saved.ammo().icon
  elseif saved.placedAs(name) == name then
    own = bars[name] or saved.cooldownBar(name) or saved.buffTimers(name)
  end
  return own and outerborder.of(own.border, appearance.hudBorder)
end

-- The themes, each with the value of every setting that it sets.
outerborder.THEMES = {
  { id = "default", label = "Default", sets = {} },
  { id = "window", label = "Game windows", sets = { hudBorder = OUTER.window, titles = "boss" } },
  { id = "gilded", label = "Stone and gold", sets = { hudBorder = OUTER.gilded, titles = "all" } },
  { id = "stone", label = "Old school", sets = { hudBorder = OUTER.stone, titles = "boss", font = "runescape" } },
  { id = "silver", label = "2012 combat bar", sets = { hudBorder = OUTER.silver, titles = "boss" } },
}

return outerborder
