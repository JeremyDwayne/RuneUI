-- Draws the plates src/hud/nameplates wants, one src/elements/plate per entry on screen. A plate is built the first
-- time an entry is on screen and used again for another once it leaves.
local platepool = {}

local draw = require("src/ui/draw")
local plateView = require("src/elements/plate")

-- The plates on a layer of their own on root, hidden until hide(false). Returns { zoom, fit, hide, draw, clear, free,
-- destroy }: zoom is the size names draw at for the camera, on top of the HUD's scale.
function platepool.create(root)
  local layer = draw.span(root)
  local width, height
  -- The plates built that no entry holds.
  local spare = {}
  local p = { zoom = 1 }

  -- Reads the size of root, which follows the game window.
  function p.fit()
    width, height = tonumber(root.width) or 4096, tonumber(root.height) or 4096
  end

  function p.hide(hidden)
    draw.set(layer, "hidden", hidden)
  end

  -- Hides entry's plate, which it keeps.
  local function hidePlate(entry)
    if entry.view ~= nil then
      entry.view.hide()
      entry.styled = false
    end
  end

  -- Shows entry's plate with the bottom centre of its name at the pixel entry.x, entry.y while that is on screen, and
  -- hides it otherwise or with no x. look is a kind of name in a src/settings/style look's plates, and rgb its colour,
  -- nil for the look's. Its name, colour and size are written only while entry.styled is not true.
  function p.draw(entry, look, rgb)
    local x, y = entry.x, entry.y
    if x == nil or x < 0 or x > width or y < 0 or y > height then
      hidePlate(entry)
      return
    end
    if entry.view == nil then
      entry.view, entry.styled = table.remove(spare) or plateView.create(layer), false
    end
    if not entry.styled then
      entry.styled = true
      entry.view.show(entry.label or entry.name, look, rgb, p.zoom * (entry.scale or 1))
    end
    entry.view.place(draw.px(layer, x), draw.px(layer, y))
  end

  -- Hides the plates of every entry in list.
  function p.clear(list)
    for _, entry in ipairs(list) do
      hidePlate(entry)
    end
  end

  -- Takes back the plate of an entry that has left.
  function p.free(entry)
    if entry.view ~= nil then
      hidePlate(entry)
      spare[#spare + 1], entry.view = entry.view, nil
    end
  end

  function p.destroy()
    draw.destroy(layer)
  end

  p.fit()
  p.hide(true)
  return p
end

return platepool
