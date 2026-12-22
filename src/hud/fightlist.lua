-- The damage meter's quick list: a src/ui/popup of the newest saved boss fights under the meter, each with its date,
-- damage and rate, and a last row that opens them all. A click on a fight picks it.
local draw = require("src/ui/draw")
local fights = require("src/track/fights")
local popup = require("src/ui/popup")
local savedfights = require("src/settings/savedfights")

local fightlist = {}

local opaque = draw.opaque

-- Fights listed.
fightlist.SHOWN = 6
local ROW = 22
local PAD = 8
local DATE_W = 48
local DAMAGE_W = 44
local RATE_W = 48
local PANEL = 0x111417
local LINE = 0x3a4047
local GOLD = 0xffd24a

fightlist.NONE = "No boss fights saved yet"

-- deps: { pick = function(id) run by a click on a fight, with nil for the row that opens them all, changed =
-- function(open) run as the list opens or closes }. Returns { open(at, list, per), close(), isOpen() }: open
-- shows the src/settings/savedfights list under at, the meter's { x, y, w, h } on parent, or over it when there is no
-- room below, with each fight's rate per "dps" or "dpm".
function fightlist.create(parent, deps)
  local box = popup.create(parent, PANEL, GOLD, function()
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

    local left = draw.textConfig(draw.FONTS.small, ui.AlignMode.TOPLEFT, draw.COLOURS.text)
    local right = draw.textConfig(draw.FONTS.small, ui.AlignMode.BOTTOMRIGHT, draw.COLOURS.text)
    local gold = draw.textConfig(draw.FONTS.small, ui.AlignMode.TOPLEFT, GOLD)
    local inner = at.w - 2 * PAD
    for i, fight in ipairs(rows) do
      local rowY = 1 + (i - 1) * ROW
      local x = at.w - PAD - RATE_W
      canvas:AddText(x, rowY, RATE_W, ROW, fights.short(fights[per](fight.damage, fight.ticks)), right)
      x = x - DAMAGE_W
      canvas:AddText(x, rowY, DAMAGE_W, ROW, fights.short(fight.damage), right)
      x = x - DATE_W
      canvas:AddText(x, rowY, DATE_W, ROW, savedfights.dateText(fight.day) or "", right)
      canvas:AddText(PAD, rowY, x - PAD, ROW, fight.boss, left)
      canvas:AddRectangle(1, rowY + ROW - 1, at.w - 2, 1, opaque(LINE))
    end
    local lastY = 1 + #rows * ROW
    local last = count == 0 and fightlist.NONE or ("All " .. count .. " fights")
    canvas:AddText(PAD, lastY, inner, ROW, last, count == 0 and left or gold)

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
