-- The player's combat mode over whether they auto retaliate, each as the symbol the game has for it: nothing for
-- Manual, the game's revolution emblem, and its combat icon for Classic. Auto Revolution's emblem has a letter in its
-- corner, S for a single target and M for multiple ones, as the game's action bar does. The two move as one, and the
-- one that shows alone takes the first place.
local draw = require("src/ui/draw")
local hudparts = require("src/elements/hudparts")
local id = require("src/data/gameids")
local layout = require("src/lib/layout")

local modesymbols = {}

local set = draw.set

-- The sprites of each symbol, each over the last.
local EMBLEM = { id.Sprite.RS3_ICON_COMBAT_MODE_REVOLUTION }
local MODES = { revolution = EMBLEM, auto = EMBLEM, classic = { id.Sprite.STONEMENUSIDEICONS_0 } }
-- The game's auto retaliate button while it is on and off, a ring and the icon on it.
local RETALIATE = {
  [true] = { id.Sprite.RS3_BTN_COMBAT_BAR_ADRENALINE_1, id.Sprite.RS3_HUD_COMBAT_BAR_ICON_AUTOATTACK_ON },
  [false] = { id.Sprite.RS3_BTN_COMBAT_BAR_ADRENALINE_0, id.Sprite.RS3_HUD_COMBAT_BAR_ICON_ADRENALINE },
}
-- The space between the symbols, and the side of the square Auto Revolution's letter is on.
local GAP, BADGE = 1, 12

-- The symbols on root as a src/elements/view element. update(model, on) shows model, a src/track/combatmode one, while
-- on is true, by its look's modes, { size, symbol, retaliate }. With neither symbol to show it keeps the room of one,
-- for edit mode to move it by, and off it has none.
function modesymbols.create(root)
  local layer = draw.new(ui.Layer, root)
  local element = { layer = layer, bounds = { x = 0, y = 0, w = 0, h = 0 }, inUse = false }
  local mode, retaliate = { draw.new(ui.Sprite, layer) }, { draw.new(ui.Sprite, layer), draw.new(ui.Sprite, layer) }
  local badge = draw.rect(layer, draw.COLOURS.border, 0, 0, BADGE, BADGE)
  local letter = draw.text(layer, draw.FONTS.small, ui.AlignMode.CENTRE, 0, 0, BADGE, BADGE)
  set(letter, "isShadowed", false)
  set(layer, "hidden", true)
  local look = hudparts.DEFAULT_LOOK
  local model, fitted = nil, nil

  function element.width()
    return fitted or look.modes.size
  end

  -- Shows a symbol by its sprites on parts, in the place after count others, or hides it for nil and while the client
  -- lacks its first. Returns the new count.
  local function symbol(parts, sprites, count)
    local size = element.width()
    sprites = sprites and sprites[1] and sprites or nil
    for i, part in ipairs(parts) do
      local shown = sprites ~= nil and sprites[i] ~= nil
      set(part, "hidden", not shown)
      if shown then
        draw.icon(part, sprites[i])
        draw.pos(part, 0, count * (size + GAP))
        draw.size(part, size, size)
      end
    end
    return sprites and count + 1 or count
  end

  local function show()
    if model == nil then
      set(layer, "hidden", true)
      return hudparts.setBounds(element, 0, 0, 0, 0)
    end
    local modes, on = look.modes, model.retaliates
    local size, when = element.width(), modes.retaliate
    local emblem = modes.symbol and model.mode and MODES[model.mode] or nil
    local count = symbol(mode, emblem, 0)
    local lettered = count > 0 and model.mode == "auto"
    set(badge, "hidden", not lettered)
    set(letter, "hidden", not lettered)
    if lettered then
      set(letter, "content", model.multiple and "M" or "S")
      draw.pos(badge, size - BADGE, size - BADGE)
      draw.pos(letter, size - BADGE, size - BADGE)
      set(letter, "rgb", look.highlights.revolution.rgb)
    end
    local wanted = on ~= nil and (when == "always" or when == "on" and on)
    count = symbol(retaliate, wanted and RETALIATE[on] or nil, count)
    set(layer, "hidden", count == 0)
    count = math.max(1, count)
    local tall = count * size + (count - 1) * GAP
    draw.size(layer, size, tall)
    return hudparts.setBounds(element, 0, 0, size, tall)
  end

  function element.update(newModel, on)
    model = on and newModel or nil
    element.inUse = on
    return show()
  end

  -- Draws the symbols w wide, or for nil their own size.
  function element.fit(w)
    local size = w and layout.fill(w, 1, 0)
    if size ~= fitted then
      fitted = size
      show()
    end
  end

  function element.setLook(newLook)
    look = newLook
    return show()
  end

  return element
end

return modesymbols
