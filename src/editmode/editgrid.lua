-- The grid edit mode draws over the HUD while snapping is on, and src/editmode/editdrag snaps to. Its lines are as far
-- apart as the player has them, counted from the middle of the window, where two teal ones cross.
local draw = require("src/ui/draw")
local paint = require("src/ui/paint")

local editgrid = {}

-- Every MAJOR lines one is brighter. Canvas colours are 0xRRGGBBAA.
local MAJOR = 4
local RGBA, MAJOR_RGBA, MIDDLE_RGBA = 0xFFFFFF12, 0xFFFFFF24, 0x0AA87E99

-- The middle of a window w by h, in whole units from its top left.
local function middle(w, h)
  return w // 2, h // 2
end

-- edit is what src/editmode/editmode shares with its parts. Returns { show(), lines() }: show draws the grid for the
-- window and spacing there are now, unless it stands so already, or hides it while snapping is off, and lines gives
-- it as src/lib/layout's snap takes it.
function editgrid.create(edit)
  local saved = edit.saved
  local canvas = draw.new(ui.Canvas, edit.hud)
  local grid = {}
  -- The window and spacing last drawn.
  local drawn = {}

  local function redraw(w, h, step)
    local x, y = middle(w, h)
    local line = draw.px(canvas, 1)
    draw.size(canvas, w, h)
    canvas:Clear()
    for i = 1, x // step do
      local rgba = i % MAJOR == 0 and MAJOR_RGBA or RGBA
      paint.rect(canvas, x - i * step, 0, line, h, rgba)
      paint.rect(canvas, x + i * step, 0, line, h, rgba)
    end
    for i = 1, y // step do
      local rgba = i % MAJOR == 0 and MAJOR_RGBA or RGBA
      paint.rect(canvas, 0, y - i * step, w, line, rgba)
      paint.rect(canvas, 0, y + i * step, w, line, rgba)
    end
    paint.rect(canvas, x - line, 0, 2 * line, h, MIDDLE_RGBA)
    paint.rect(canvas, 0, y - line, w, 2 * line, MIDDLE_RGBA)
  end

  function grid.show()
    local on, w, h, step = saved.snap(), edit.w, edit.h, saved.gridStep()
    draw.set(canvas, "hidden", not on)
    if on and (w ~= drawn.w or h ~= drawn.h or step ~= drawn.step) then
      drawn = { w = w, h = h, step = step }
      redraw(w, h, step)
    end
  end

  function grid.lines()
    local _, y = middle(edit.w, edit.h)
    return { step = saved.gridStep(), x = 0, y = y - edit.h }
  end

  return grid
end

return editgrid
