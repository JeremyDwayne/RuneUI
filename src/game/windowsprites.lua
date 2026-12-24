-- The game's own sprites on its window frames, for src/game/windowskin: tints and fades them, keeps each faded one's
-- own alpha to put back, and tells once the game has put new sprites in their place. A combined id is one of a frame's
-- statics, as src/data/windowframes lists them.
local interfaces = require("src/game/interfaces")

local windowsprites = {}

-- Dynamic children of a component number fewer than this, so its combined id * KEY + dynamic keys a sprite.
local KEY = 4096
-- How far an alpha may read from the one written: the client holds an alpha in a byte.
local EPSILON = 0.005

local read = interfaces.read
local write = interfaces.write
local component = interfaces.combined

-- Each faded sprite's own alpha, and the alpha last written on it, by key.
local originals = {}
local written = {}

-- Whether an alpha reads as wanted, or does not read.
local function near(alpha, wanted)
  return alpha == nil or math.abs(alpha - wanted) <= EPSILON
end

-- Writes look, as paint takes it, to child when it is a sprite, which reads a number spriteID, -1 while a lock blanks
-- it.
local function paintChild(_, child, _, dynamic, look)
  local sprite = read(child, "spriteID")
  if type(sprite) ~= "number" then
    return
  end
  if look.rgb ~= nil and read(child, "rgb") ~= look.rgb then
    write(child, "rgb", look.rgb)
  end
  if not look.fades or math.type(dynamic) ~= "integer" then
    return
  end
  -- Only the listed sprites fade, but a restore puts back every one faded, whatever sprite it shows now.
  local key = look.id * KEY + dynamic
  if look.sprites and not look.sprites[sprite] and (look.alpha ~= nil or originals[key] == nil) then
    return
  end
  local alpha = read(child, "alpha")
  local original = originals[key]
  -- A sprite faded for the first time, or one the game wrote its own alpha on since, holds its own alpha now.
  if original == nil or written[key] ~= nil and not near(alpha, written[key]) then
    original = alpha or 1
  end
  local want = original
  if look.alpha == nil then
    originals[key], written[key] = nil, nil
  else
    want = original * look.alpha
    originals[key], written[key] = original, want
  end
  if alpha == nil or not near(alpha, want) then
    write(child, "alpha", want)
  end
end

-- Paints the sprites of look.id, a combined id, in look.rgb, nil to leave the game's. With look.fades each draws at
-- look.alpha of its own alpha, nil to put that back, or only those in look.sprites where it is given.
function windowsprites.paint(look)
  interfaces.eachChild(component(look.id), "", paintChild, look)
end

-- The first sprite of combinedID as a probe for stale to look up again: { id, category, dynamic, rgb, alpha }, with the
-- rgb it was painted in and, when faded, the alpha it reads. nil while combinedID has no sprite.
function windowsprites.probe(combinedID, rgb, faded)
  local found = nil
  interfaces.eachChild(component(combinedID), "", function(_, child, category, dynamic)
    if found == nil and type(read(child, "spriteID")) == "number" then
      local alpha = faded and read(child, "alpha") or nil
      found = { id = combinedID, category = category, dynamic = dynamic, rgb = rgb, alpha = alpha }
    end
  end)
  return found
end

-- Whether probe's sprite reads another look than it was painted in, or awaits, the combined id of a static that had no
-- sprite, has one now.
function windowsprites.stale(probe)
  local c = component(probe.id, probe.category, probe.dynamic)
  return c == nil
    or read(c, "rgb") ~= probe.rgb
    or probe.awaits ~= nil and windowsprites.probe(probe.awaits) ~= nil
    or probe.alpha ~= nil and not near(read(c, "alpha"), probe.alpha)
end

-- Whether child, whose own alpha is given, is on screen. A window the game shows without its frame, such as Metrics in
-- light mode, can keep the frame's sprites.
local function shows(child, alpha)
  local layout = interfaces.layoutOf(child)
  local flat = layout ~= nil
    and (layout.width == 0 and layout.widthParentPc == 0 or layout.height == 0 and layout.heightParentPc == 0)
  return not flat and read(child, "visible") ~= false and alpha > EPSILON
end

-- The first sprite of combinedID on screen that shows one of sprites, { [sprite] = true }, or nil. held says its alpha
-- is RuneUI's, which then does not say whether the game shows it.
function windowsprites.find(combinedID, sprites, held)
  local found = nil
  interfaces.eachChild(component(combinedID), "", function(_, child, _, dynamic)
    if found == nil and sprites[read(child, "spriteID")] then
      local own = math.type(dynamic) == "integer" and originals[combinedID * KEY + dynamic]
      found = shows(child, held and 1 or own or read(child, "alpha") or 1) and child or nil
    end
  end)
  return found
end

return windowsprites
