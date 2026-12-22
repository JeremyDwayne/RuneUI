-- How the player changed an ability's icon: { icon, zoom, x, y, background }, icon the sprite id, or minus the item id,
-- shown in place of its own or nil, zoom a percent of the tile, x and y a nudge in percent of the tile, and background
-- the 0xRRGGBB behind it in place of its bar's or nil. Pure.
local tileicon = {}

tileicon.ZOOM = { min = 100, max = 300, step = 10 }
tileicon.NUDGE = { min = -50, max = 50, step = 5 }

-- The background behind every icon until the player picks another: a light stone, so the dark icons of potions, weapons
-- and ammo show on it.
tileicon.BACKGROUND = 0x8f8674

local DEFAULT = { zoom = 100, x = 0, y = 0 }

local function within(value, limits)
  return type(value) == "number" and math.floor(clamp(value, limits.min, limits.max) + 0.5) or nil
end

-- value as field holds it, or nil when it is not one.
function tileicon.check(field, value)
  if field == "icon" then
    value = type(value) == "number" and math.tointeger(value) or nil
    return value ~= 0 and value or nil
  end
  if field == "background" then
    value = type(value) == "number" and math.tointeger(value) or nil
    return value and value >= 0 and value <= 0xFFFFFF and value or nil
  end
  return within(value, field == "zoom" and tileicon.ZOOM or tileicon.NUDGE)
end

-- A record from saved, a stored table, dropping malformed fields, or nil when it changes nothing.
function tileicon.read(saved)
  if type(saved) ~= "table" then
    return nil
  end
  local art = { icon = tileicon.check("icon", saved.icon), background = tileicon.check("background", saved.background) }
  local changed = art.icon ~= nil or art.background ~= nil
  for field, default in pairs(DEFAULT) do
    art[field] = tileicon.check(field, saved[field]) or default
    changed = changed or art[field] ~= default
  end
  return changed and art or nil
end

-- art, a record or nil, with field set to value, or nil when that leaves nothing changed.
function tileicon.with(art, field, value)
  local copy = {}
  for name, held in pairs(art or copy) do
    copy[name] = held
  end
  copy[field] = value
  return tileicon.read(copy)
end

-- Whether art, a record or nil, draws its icon at another size or place than the whole tile, which needs a clip.
function tileicon.clips(art)
  return art ~= nil and (art.zoom ~= 100 or art.x ~= 0 or art.y ~= 0)
end

-- Where art, or nil for none, puts its icon in a tile side pixels square: its left, top and size.
function tileicon.box(side, art)
  art = art or DEFAULT
  local size = (side * art.zoom + 50) // 100
  return (side - size) // 2 + side * art.x // 100, (side - size) // 2 + side * art.y // 100, size
end

return tileicon
