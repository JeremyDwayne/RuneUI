-- The damage meter's quick list: the newest saved boss fights under the meter, each with its date, damage and
-- rate, and a last row that opens them all. A click on a fight picks it, and a click anywhere else closes the
-- list. It is built as it opens and destroyed as it closes, so it holds nothing while closed.
local draw = require("src/draw")
local fights = require("src/fights")
local savedfights = require("src/savedfights")

local fightlist = {}

local set = draw.set
local rect = draw.rect
local hitArea = draw.hitArea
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
-- shows the src/savedfights list under at, the meter's { x, y, w, h } on parent, or over it when there is no
-- room below, with each fight's rate per "dps" or "dpm".
function fightlist.create(parent, deps)
  local parts = nil
  local list = {}

  function list.isOpen()
    return parts ~= nil
  end

  function list.close()
    if parts == nil then
      return
    end
    for _, c in ipairs(parts) do
      c:Destroy()
    end
    parts = nil
    deps.changed(false)
  end

  function list.open(at, saved, per)
    list.close()
    -- The fights listed and how many are saved, as the list opens: a fight that saves meanwhile moves none.
    local count = #saved
    local shown = math.min(count, fightlist.SHOWN)
    local rows = table.move(saved, 1, shown, 1, {})
    local h = (shown + 1) * ROW + 2
    local screenW, screenH = tonumber(parent.width) or 0, tonumber(parent.height) or 0
    local y = at.y + at.h
    if y + h > screenH and at.y - h >= 0 then
      y = at.y - h
    end
    -- A clear sheet over the window closes the list on a click outside it.
    local sheet = hitArea(rect(parent, PANEL, 0, 0, screenW, screenH))
    set(sheet, "alpha", 0)
    local layer = draw.new(ui.Layer, parent)
    draw.pos(layer, at.x, y)
    draw.size(layer, at.w, h)
    local edge = hitArea(rect(layer, GOLD, 0, 0, at.w, h))
    rect(layer, PANEL, 1, 1, at.w - 2, h - 2)
    local canvas = draw.new(ui.Canvas, layer)
    draw.size(canvas, at.w, h)
    parts = { sheet, layer }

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
    local lastY = 1 + shown * ROW
    local last = count == 0 and fightlist.NONE or ("All " .. count .. " fights")
    canvas:AddText(PAD, lastY, inner, ROW, last, count == 0 and left or gold)

    draw.on(sheet, "ONCLICK", list.close)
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
