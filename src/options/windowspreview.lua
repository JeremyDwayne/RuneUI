-- The preview of the Window skins page: a small window of the game's in RuneUI's frame and background, with a few items
-- in it.
local draw = require("src/ui/draw")
local presets = require("src/data/presets")
local style = require("src/settings/style")

local windowspreview = {}

local WINDOW_W, WINDOW_H, TITLE_H, SLOT, SLOT_GAP = 250, 84, 22, 30, 7
local EDGE, BACK = style.GAME_WINDOW.frame, style.GAME_WINDOW.background
-- About what the game draws a window's title in.
local TITLE = 0xe8c67c
-- What shows through a see-through window, in place of the game world.
local BEHIND = 0x5d7a62

function windowspreview.create(layer, stage)
  local ctx, part = stage.ctx, stage.part
  local x, y = (stage.w - WINDOW_W) // 2, (stage.h - WINDOW_H) // 2
  draw.rect(layer, BEHIND, x, y, WINDOW_W, WINDOW_H)
  local back = draw.rect(layer, BACK, x, y, WINDOW_W, WINDOW_H)
  local wash = draw.rect(layer, BACK, x, y, WINDOW_W, WINDOW_H)
  local lines = { draw.outline(layer, EDGE, 2), draw.outline(layer, EDGE, 1) }
  draw.placeOutline(lines[1], x + 2, y + 2, WINDOW_W - 4, WINDOW_H - 4)
  draw.placeOutline(lines[2], x + 2, y + TITLE_H, WINDOW_W - 4, 0)
  local title = draw.windowText(layer, draw.FONTS.body, ui.AlignMode.CENTRE, x, y + 2, WINDOW_W, TITLE_H - 2)
  draw.set(title, "rgb", TITLE)
  draw.set(title, "content", part.id == "all" and "Backpack" or part.label)
  local slots = presets.STYLES.magic.rotation
  local left = x + (WINDOW_W - 6 * SLOT - 5 * SLOT_GAP) // 2
  for i = 1, 6 do
    local icon = draw.new(ui.Sprite, layer)
    draw.pos(icon, left + (i - 1) * (SLOT + SLOT_GAP), y + TITLE_H + (WINDOW_H - TITLE_H - SLOT) // 2)
    draw.size(icon, SLOT, SLOT)
    draw.icon(icon, presets.INFO[slots[i]].icon)
  end
  return {
    show = function()
      local own = ctx.saved.windowStyles()[part.id]
      local line, tint, alpha, opacity = style.windowLook(ctx.saved.appearance(), ctx.style(), own)
      for _, outline in ipairs(lines) do
        for _, side in ipairs(outline) do
          draw.set(side, "rgb", line or EDGE)
        end
      end
      draw.set(back, "alpha", opacity / 100)
      local tinted = tint ~= nil and not part.covered
      draw.set(wash, "hidden", not tinted)
      if tinted then
        draw.set(wash, "rgb", tint)
        draw.set(wash, "alpha", alpha)
      end
    end,
  }
end

return windowspreview
