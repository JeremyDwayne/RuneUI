-- The outer borders: frames of the game's own art that go round a part of the HUD, where a src/settings/tileborder is
-- inside its edge. A part has one while its border, or Global settings' for a part that follows that, is one of
-- tileborder.OUTER, and src/elements/gameframe draws it. One round a player, target or boss frame or the damage meter
-- can hold that part's name on a title bar. The themes set these with the font that goes with them. Pure.
local bardefs = require("src/settings/bardefs")
local tileborder = require("src/settings/tileborder")

local outerborder = {}

local OUTER = tileborder.OUTER
-- Each as a choice of border, by its id in tileborder.OUTER, with the colour its art reads as.
outerborder.LIST = {
  { id = "window", label = "Game window", rgb = 0x665a3a },
  { id = "gilded", label = "Stone and gold", rgb = 0x9a7e4e },
  { id = "stone", label = "Old school", rgb = 0x60614c },
  { id = "silver", label = "Silver", rgb = 0x959595 },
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

-- Which parts have their name on a title bar, for those whose own setting, such as bossTitle, follows that.
outerborder.TITLES = {
  { id = "none", label = "None" },
  { id = "boss", label = "Boss and meter" },
  { id = "all", label = "All" },
}
-- The first of those that each has it with, and its name's label with the place that has to be at.
local TITLED = {
  boss = { by = "boss", label = "bossName", place = 4 },
  meter = { by = "boss", label = "meterName", place = 1 },
  player = { by = "all", label = "playerName", place = 4 },
  target = { by = "all", label = "targetName", place = 4 },
}
-- What each border's title bar is: where its text goes, as how far up from what the border holds that starts and how
-- tall it is, the colour of a name with none of its own, and its font family, nil for the HUD's.
local TITLE = {
  window = { up = 23, h = 20, rgb = 0xf2c66d, family = "cinzel" },
  gilded = { up = 23, h = 20, rgb = 0xf2c66d, family = "cinzel" },
  stone = { up = 23, h = 20, rgb = 0xffff00 },
  silver = { up = 23, h = 20, rgb = 0xffa940 },
}
-- How many pixels a title bar adds to a border's top.
local RISE = 22
-- How far a border of each size goes past what it holds, with a pixel of its dark fill between, and does with a title
-- bar.
local REACH, TITLED_REACH = {}, {}
for size = tileborder.SIZE.min, tileborder.SIZE.max do
  local reach = size + 1
  REACH[size] = { side = reach, top = reach, foot = reach }
  TITLED_REACH[size] = { side = reach, top = reach + RISE, foot = reach }
end

-- How far border, a tileborder.outer, goes past what it holds, as { side, top, foot }.
function outerborder.reach(border, titled)
  return (titled and TITLED_REACH or REACH)[border.size]
end

-- Whether a part whose saved border is own has the outer border of hud, Global settings' own: while it follows that, or
-- has plain, the line it starts with, nil for the black one that most do.
function outerborder.follows(own, hud, plain)
  local follows = own == nil or own == "hud" or own == "default" or own == (plain or tileborder.HUD.square)
  return follows and hud ~= nil and hud.outer ~= nil
end

-- The outer border of a part whose saved border is own and Global settings' is hud, a tileborder.outer, or nil for
-- none. plain is as outerborder.follows has it.
function outerborder.of(own, hud, plain)
  if outerborder.follows(own, hud, plain) then
    return hud
  end
  return own ~= nil and own ~= "game" and own.outer and own or nil
end

-- The border of the part called name, as outerborder.ofFrame gives it.
local function borderOf(appearance, name)
  if name == "meter" and appearance.meterMatchWindows then
    return nil
  end
  local plain = name == "meter" and tileborder.METER or nil
  return outerborder.of(appearance[BORDERS[name]], appearance.hudBorder, plain)
end

-- Whether the part called name can have a title bar: with a border that holds one, and its name on and where it starts.
function outerborder.canTitle(appearance, name)
  local titled = TITLED[name]
  if titled == nil or borderOf(appearance, name) == nil then
    return false
  end
  local label = appearance.labels[titled.label]
  return label.on and not label.outside and label.place == titled.place
end

-- Whether that part is to have it, by its own setting or Global settings'.
local function wantsTitle(appearance, name)
  local own, titles = appearance[name .. "Title"], appearance.titles
  return own == "on" or own == "hud" and (titles == "all" or titles == TITLED[name].by)
end

-- The border of the part called name, such as "player" or "targetPlate", in a src/settings/savedappearance, nil for
-- none, and its TITLE, nil while the name has no title bar. A meter that matches the game's windows has theirs alone.
function outerborder.ofFrame(appearance, name)
  local border = borderOf(appearance, name)
  local titled = outerborder.canTitle(appearance, name) and wantsTitle(appearance, name)
  return border, titled and TITLE[border.outer] or nil
end

-- Whether any part has a border that can hold a title bar.
function outerborder.titles(appearance)
  for name in pairs(TITLED) do
    if borderOf(appearance, name) ~= nil then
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
