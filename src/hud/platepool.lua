-- Draws the plates src/hud/nameplates wants, one src/elements/plate per entry on screen. A plate is built the first
-- time an entry is on screen and used again for another once it leaves.
local platepool = {}

local draw = require("src/ui/draw")
local hudparts = require("src/elements/hudparts")
local plateView = require("src/elements/plate")

-- The plates on a layer of their own on root, hidden until hide(false). Returns { look, zoom, fit, hide, setLook, draw,
-- clear, free, destroy }: look is a src/settings/style look's plates and zoom the scale names draw at.
function platepool.create(root)
  local layer = draw.new(ui.Layer, root)
  local width, height
  -- Every plate built, and those no entry holds.
  local built, spare = {}, {}
  local p = { look = hudparts.DEFAULT_LOOK.plates, zoom = 1 }

  -- Sizes the layer to root, which follows the game window.
  function p.fit()
    width, height = tonumber(root.width) or 4096, tonumber(root.height) or 4096
    draw.size(layer, width, height)
  end

  function p.hide(hidden)
    draw.set(layer, "hidden", hidden)
  end

  function p.setLook(look)
    p.look = look
    for _, view in ipairs(built) do
      view.setLook(look)
    end
  end

  -- An entry's plate for it to hold, a spare one while there is any.
  local function take()
    local view = table.remove(spare)
    if view == nil then
      view = plateView.create(layer)
      view.setLook(p.look)
      built[#built + 1] = view
    end
    return view
  end

  -- Hides entry's plate, which it keeps.
  local function hidePlate(entry)
    if entry.view ~= nil then
      entry.view.hide()
      entry.styled = false
    end
  end

  -- Shows entry's plate with the bottom centre of its name at entry.x, entry.y while that is on screen, and hides it
  -- otherwise or with no x. rgb is its colour, nil for the look's. Its name, colour and size are written only while
  -- entry.styled is not true.
  function p.draw(entry, rgb)
    local x, y = entry.x, entry.y
    if x == nil or x < 0 or x > width or y < 0 or y > height then
      hidePlate(entry)
      return
    end
    if entry.view == nil then
      entry.view, entry.styled = take(), false
    end
    if not entry.styled then
      entry.styled = true
      entry.view.show(entry.label or entry.name, rgb, p.zoom * (entry.scale or 1))
    end
    entry.view.place(x, y)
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
    layer:Destroy()
  end

  p.fit()
  p.hide(true)
  return p
end

return platepool
