-- The icon chosen on the Buffs page as the HUD draws it, with a sample time and stacks, at the top of its panel.
local draw = require("src/ui/draw")
local labeldefs = require("src/lib/labeldefs")
local labels = require("src/settings/labels")
local style = require("src/settings/style")
local tileicon = require("src/settings/tileicon")
local tooltip = require("src/ui/tooltip")
local view = require("src/elements/view")

local buffpreview = {}

-- The preview's side, which cuts off what reaches past it, and the largest icon it holds.
buffpreview.SIDE = 60
local ICON = 44
local SAMPLE = { text = "12", left = 12, full = 30, fill = 0.4, stacks = "3", highlight = false }

-- The preview at x, y on parent, tab being src/options/buffspage's tab shown. Returns show(t), t the icon's
-- src/options/bufficons tile.
function buffpreview.create(parent, x, y, tab)
  local saved, side = tab.saved, buffpreview.SIDE
  local clip = draw.new(ui.Layer, parent)
  draw.pos(clip, x, y)
  draw.size(clip, side, side)
  -- What the row draws by: the size and labels the entry's own row gives it, and the sample in its icon.
  local record = { size = ICON, labels = labeldefs.defaults(tileicon.AURA_LABELS) }
  local model = setmetatable({}, { __index = SAMPLE })
  local timers, models, held = { show = "icons", iconGrow = "right", iconsPer = 1 }, { model }, {}
  local row = view.auraRow(
    clip,
    { name = "preview", align = "left", own = record },
    tooltip.NONE,
    function()
      return tab.info(held[1])
    end,
    nil,
    function()
      return saved.auraIcon(held[1])
    end
  )

  -- The labels the icon draws in look, as labels.strip takes them.
  local function drawn(t, size, look)
    local out = {}
    for i, def in ipairs(tileicon.AURA_LABELS) do
      local setting = tab.label(t, def.id)
      local points = def.id == "Time" and labels.timePoints(setting, look, size)
        or labels.points(setting, look, "small")
      out[i] = { setting = setting, points = points }
      record.labels[def.id] = setting
    end
    return out
  end

  return function(t, kind)
    local look = style.look(saved.appearance(), nil, saved.bars())
    local size = math.min(ICON, tab.iconSize(tab.rowOf(t)))
    local above, below
    record.size, above, below = labels.strip(drawn(t, size, look), size, side)
    held[1], model.sprite, model.kind = t.sprite, tab.icon(t.sprite), kind ~= "buffs" and kind or nil
    timers.background, timers.border =
      tab.rowLook(t.sprite, t.def, "background"), tab.rowLook(t.sprite, t.def, "border")
    row.setLook(look)
    row.update(model.sprite and models or {}, false, timers, held)
    local b, o = row.bounds, row.origin
    local top = above + (side - above - below - b.h) // 2
    draw.pos(row.layer, (side - b.w) // 2 - b.x - o.x, top - b.y - o.y)
  end
end

return buffpreview
