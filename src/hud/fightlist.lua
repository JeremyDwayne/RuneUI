-- The damage meter's quick list: a src/ui/popup of the newest saved boss fights under the meter, each with its
-- damage and rate, and a last row that opens them all. A click on a fight picks it.
local draw = require("src/ui/draw")
local fights = require("src/track/fights")
local paint = require("src/ui/paint")
local popup = require("src/ui/popup")

local fightlist = {}

local opaque = draw.opaque

-- Fights listed.
fightlist.SHOWN = 6
local ROW = 22
local PAD = 8
local DAMAGE_W = 44
local RATE_W = 48
local LINE = 0x3a4047

fightlist.NONE = "No boss fights saved yet"

-- deps: { pick = function(id) run by a click on a fight, with nil for the row that opens them all, changed =
-- function(open) run as the list opens or closes }. Returns { open(at, saved, per), close(), isOpen() }: open shows
-- saved, the src/settings/savedfights list, under at, the meter's { x, y, w, h } on parent, or over it when there is
-- no room below, with each fight's rate per "dps" or "dpm".
function fightlist.create(parent, deps)
  local box = popup.create(parent, draw.COLOURS.hudPanel, draw.COLOURS.gold, function()
    deps.changed(false)
  end)
  local list = { isOpen = box.isOpen, close = box.close }

  function list.open(at, saved, per)
    -- The fights listed and how many are saved, as the list opens: a fight that saves meanwhile moves none.
    local count = #saved
    local rows = table.move(saved, 1, math.min(count, fightlist.SHOWN), 1, {})
    local h = (#rows + 1) * ROW + 2
    local layer, edge = box.open()
    box.place(at, at.w, h)
    local canvas = draw.new(ui.Canvas, layer)
    draw.size(canvas, at.w, h)
    local line = draw.px(canvas, 1)

    local left = draw.textConfig(draw.FONTS.small, ui.AlignMode.TOPLEFT, draw.COLOURS.text)
    local right = draw.textConfig(draw.FONTS.small, ui.AlignMode.BOTTOMRIGHT, draw.COLOURS.text)
    local gold = draw.textConfig(draw.FONTS.small, ui.AlignMode.TOPLEFT, draw.COLOURS.gold)
    local inner = at.w - 2 * PAD
    for i, fight in ipairs(rows) do
      local rowY = 1 + (i - 1) * ROW
      local x = at.w - PAD - RATE_W
      paint.text(canvas, x, rowY, RATE_W, ROW, fights.short(fights[per](fight.damage, fight.ticks)), right)
      x = x - DAMAGE_W
      paint.text(canvas, x, rowY, DAMAGE_W, ROW, fights.short(fight.damage), right)
      paint.text(canvas, PAD, rowY, x - PAD, ROW, fight.boss, left)
      paint.rect(canvas, line, rowY + ROW - line, at.w - 2 * line, line, opaque(LINE))
    end
    local lastY = 1 + #rows * ROW
    local last = count == 0 and fightlist.NONE or ("All " .. count .. " fights")
    paint.text(canvas, PAD, lastY, inner, ROW, last, count == 0 and left or gold)

    draw.on(edge, "ONCLICK", function(_, _, cy)
      local fight = rows[(cy - 1) // ROW + 1]
      list.close()
      if fight ~= nil then
        deps.pick(fight.id)
      elseif count > 0 then
        deps.pick(nil)
      end
    end)
    deps.changed(true)
  end

  return list
end

return fightlist
