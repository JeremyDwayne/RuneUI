-- The Hidden tab of the Buffs and debuffs page: the buffs and debuffs taken off their bars, each with a button that
-- puts it back, a buff on Combat buffs, where a new one starts. A buff has another that takes it off the list and
-- leaves it hidden.
local bufficons = require("src/options/bufficons")
local controls = require("src/ui/controls")
local draw = require("src/ui/draw")
local grid = require("src/options/grid")
local labels = require("src/settings/labels")
local rowlist = require("src/ui/rowlist")

local hiddenlists = {}

local W = draw.WINDOW
local LEFT = ui.AlignMode.TOPLEFT
local PAD, HEAD_H, ROW_H, ICON, BUTTON_W, BUTTON_GAP = controls.ROW_PAD, 24, 34, 24, 64, 6

-- The hidden buffs and the hidden debuffs, each as { kind, sprite } for src/options/bufficons setHome.
local function hidden(saved)
  local lists = bufficons.lists(saved)
  local buffs, debuffs = {}, {}
  for i, sprite in ipairs(lists.hidden) do
    buffs[i] = { kind = "buffs", sprite = sprite }
  end
  for _, kind in ipairs({ "player", "target" }) do
    for _, sprite in ipairs(lists[kind].untracked) do
      debuffs[#debuffs + 1] = { kind = kind, sprite = sprite }
    end
  end
  return { buffs, debuffs }
end

-- Draws both lists on parent, w by h, as the body of a src/options/pages part.
function hiddenlists.create(parent, w, h, ctx)
  local listW, rows = (w - grid.GAP) // 2, (h - HEAD_H) // ROW_H
  local columns = {}

  local function build(row, rowW)
    row.bg = draw.hitArea(draw.rect(row.layer, W.row, 0, 0, rowW, ROW_H))
    draw.rect(row.layer, W.rowAlt, 0, ROW_H - 1, rowW, 1)
    row.icon = draw.new(ui.Sprite, row.layer)
    draw.pos(row.icon, PAD, (ROW_H - ICON) // 2)
    draw.size(row.icon, ICON, ICON)
    local function button(label, x, press)
      return controls.button(row.layer, label, x, (ROW_H - controls.H) // 2, BUTTON_W, controls.H, "dark", press)
    end
    local x, showX = PAD + ICON + 10, rowW - BUTTON_W
    local removeX = showX - BUTTON_GAP - BUTTON_W
    row.nameW = removeX - PAD - x
    row.name = draw.windowText(row.layer, draw.FONTS.body, LEFT, x, 0, row.nameW, ROW_H)
    button("Show", showX, function()
      local item = row.item
      bufficons.setHome(ctx, item.kind, item.sprite, item.kind == "buffs" and "combat" or true)
    end)
    row.remove = button("Remove", removeX, function()
      bufficons.setHome(ctx, row.item.kind, row.item.sprite, "removed")
    end)
  end
  local function fill(row, item)
    draw.icon(row.icon, item.sprite)
    draw.set(row.name, "content", labels.windowCut(bufficons.name(ctx, item.sprite), row.nameW, draw.POINTS.body))
    row.remove.group.set("hidden", item.kind ~= "buffs")
  end

  for i, name in ipairs({ "Hidden buffs", "Hidden debuffs" }) do
    local x = (i - 1) * (listW + grid.GAP)
    local heading = draw.windowText(parent, draw.FONTS.body, LEFT, x + PAD, 0, listW, HEAD_H)
    draw.set(heading, "content", name)
    draw.set(heading, "rgb", W.accent)
    local none = draw.windowText(parent, draw.FONTS.body, LEFT, x + PAD, HEAD_H, listW, ROW_H)
    draw.set(none, "content", "None")
    local list = rowlist.create(parent, { x = x, y = HEAD_H, w = listW, rows = rows }, ROW_H, true, build, fill)
    columns[i] = { list = list, none = none }
  end

  local body = {}

  function body.show()
    for i, items in ipairs(hidden(ctx.saved)) do
      columns[i].list.show(items)
      draw.set(columns[i].none, "hidden", #items > 0)
    end
  end

  function body.follow()
    for _, column in ipairs(columns) do
      column.list.follow()
    end
  end

  function body.cancel()
    local first, second = columns[1].list.cancel(), columns[2].list.cancel()
    return first or second
  end

  function body.close()
    body.cancel()
    for _, column in ipairs(columns) do
      column.list.destroy()
    end
  end

  return body
end

return hiddenlists
