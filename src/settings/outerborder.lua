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

-- The setting that holds the border of each part whose border is in a src/settings/savedappearance.
local BORDERS = {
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
  { id = "all", label = "Every frame" },
}
local TITLED = { boss = "boss", meter = "boss", player = "all", target = "all" }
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

-- The borders that Global settings' outer one goes round: those that follow it, and the plain lines that parts start
-- with, one of which is inside every outer border anyway.
local FOLLOWS = { hud = true, default = true, [tileborder.HUD.square] = true, [tileborder.METER] = true }

-- The outer border of a part whose saved border is own and Global settings' is hud, or nil for none.
function outerborder.of(own, hud)
  if own == nil or FOLLOWS[own] then
    own = hud
  end
  return own ~= nil and own ~= "game" and own.outer or nil
end

-- The border of the part called name, such as "player" or "targetPlate", in a src/settings/savedappearance, nil for
-- none, and its TITLE, nil while the name has no title bar. A meter that matches the game's windows has theirs alone.
function outerborder.ofFrame(appearance, name)
  if name == "meter" and appearance.meterMatchWindows then
    return nil
  end
  local own = outerborder.of(appearance[BORDERS[name]], appearance.hudBorder)
  local titles = appearance.titles
  local titled = TITLED[name] ~= nil and (titles == "all" or titles == TITLED[name])
  return own, titled and TITLE[own] or nil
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

-- The theme in use, the one whose border Global settings has.
function outerborder.theme(appearance)
  for _, theme in ipairs(outerborder.THEMES) do
    if theme.sets.hudBorder == appearance.hudBorder then
      return theme
    end
  end
  return outerborder.THEMES[1]
end

return outerborder
