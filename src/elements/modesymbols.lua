-- The player's combat mode over whether they auto retaliate, each as the symbol the game has for it: nothing for
-- Manual, the game's revolution emblem, and its combat icon for Classic. Auto Revolution's emblem has a letter in its
-- corner, S for a single target and M for multiple ones, as the game's action bar does. The two move as one, and the
-- one that shows alone takes the first place.
local badge = require("src/elements/badge")
local buffrow = require("src/elements/buffrow")
local draw = require("src/ui/draw")
local hudparts = require("src/elements/hudparts")
local icontile = require("src/elements/icontile")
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

-- The symbols on root as a src/elements/view element. update(model, on) shows model, a src/track/combatmode one, while
-- on is true, by its look's modes. With neither symbol to show it keeps the room of one, for edit mode to move it by,
-- and off it has none.
function modesymbols.create(root)
  local layer = draw.new(ui.Layer, root)
  local element = { layer = layer, bounds = { x = 0, y = 0, w = 0, h = 0 }, origin = { x = 0, y = 0 }, inUse = false }
  local mode, retaliate = icontile.create(layer), icontile.create(layer)
  retaliate.over = icontile.add(retaliate, draw.new(ui.Sprite, layer))
  set(layer, "hidden", true)
  local look = hudparts.DEFAULT_LOOK
  local model, fitted = nil, nil
  -- The badge.style of the letter, its setting in a list, and how far in the layer the symbols start, for what is drawn
  -- past them.
  local letter, texts, out = nil, nil, 0

  function element.width()
    return fitted or look.modes.size
  end

  -- Draws sprite, nil for none, as part of the placed tile.
  local function picture(tile, part, sprite)
    set(part, "hidden", sprite == nil)
    if sprite ~= nil then
      draw.icon(part, sprite)
      draw.pos(part, tile.x + tile.inset, tile.y + tile.inset)
      draw.size(part, tile.size - 2 * tile.inset, tile.size - 2 * tile.inset)
    end
  end

  -- Shows a symbol by its sprites on tile, in the place after count others, or hides it for nil and while the client
  -- lacks its first. Returns the new count.
  local function symbol(tile, sprites, count, step)
    if sprites == nil or sprites[1] == nil then
      icontile.hide(tile)
      return count
    end
    icontile.place(tile, out, out + count * step, element.width(), look.modes.background, look.modes.border)
    picture(tile, tile.icon, sprites[1])
    if tile.over ~= nil then
      picture(tile, tile.over, sprites[2])
    end
    return count + 1
  end

  local function show()
    if model == nil then
      set(layer, "hidden", true)
      return hudparts.setBounds(element, 0, 0, 0, 0)
    end
    local modes, on = look.modes, model.retaliates
    local size, when = element.width(), modes.retaliate
    local border = icontile.borderWidth(layer, modes.border, size)
    local reach = icontile.reach(layer, modes.border, size)
    local spill = hudparts.spill(letter.text, letter.side, size - border)
    out = math.max(hudparts.whole(layer, reach), hudparts.margin(layer, texts, spill))
    local step = size + buffrow.gaps(modes.gap, reach)
    local count = symbol(mode, modes.symbol and MODES[model.mode] or nil, 0, step)
    if count > 0 then
      badge.show(mode, "letter", model.mode == "auto" and (model.multiple and "M" or "S") or nil, letter, look)
    end
    local wanted = on ~= nil and (when == "always" or when == "on" and on)
    count = symbol(retaliate, wanted and RETALIATE[on] or nil, count, step)
    set(layer, "hidden", count == 0)
    local tall = (math.max(1, count) - 1) * step + size
    draw.size(layer, size + 2 * out, tall + 2 * out)
    local moved = hudparts.setOrigin(element, out, out)
    return hudparts.setBounds(element, 0, 0, size, tall) or moved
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
    letter = badge.style(layer, look, look.labels.combatModeLetter, look.modes.letter)
    texts = { letter.text.setting }
    return show()
  end

  element.setLook(look)
  return element
end

return modesymbols
