-- The Hidden tab of the Buffs and debuffs page: the buffs and debuffs taken off their bars, each with a button that
-- puts it back, a buff on Combat buffs, where a new one starts. A buff has another that takes it off the list and
-- leaves it hidden.
local bufficons = require("src/options/bufficons")
local controls = require("src/ui/controls")
local draw = require("src/ui/draw")
local grid = require("src/options/grid")
local rowlist = require("src/ui/rowlist")
local savedbuffrows = require("src/settings/savedbuffrows")
local textfit = require("src/lib/textfit")

local hiddenlists = {}

local W = draw.WINDOW
local LEFT = ui.AlignMode.TOPLEFT
local PAD, HEAD_H, ROW_H, ICON = controls.ROW_PAD, controls.HEAD_H, 34, 24
-- With the space between them, a row's two buttons fill it from the start of a list's third control.
local BUTTON_W = 66

-- The hidden buffs and the hidden debuffs, each as { kind, sprite } for src/options/bufficons setHome, without those on
-- a bar the player added.
local function hidden(saved)
  local lists, added = bufficons.lists(saved), {}
  for _, name in ipairs(saved.addedBuffRowNames()) do
    for _, entry in ipairs(saved.addedBuffRow(name).sprites) do
      added[entry] = true
    end
  end
  local buffs, debuffs = {}, {}
  for _, sprite in ipairs(lists.hidden) do
    buffs[#buffs + 1] = not added[sprite] and { kind = "buffs", sprite = sprite } or nil
  end
  for _, kind in ipairs({ "player", "target" }) do
    for _, sprite in ipairs(lists[kind].untracked) do
      local entry = savedbuffrows.debuffEntry(kind, sprite)
      debuffs[#debuffs + 1] = not added[entry] and { kind = kind, sprite = sprite } or nil
    end
  end
  return { buffs, debuffs }
end

-- Draws both lists on parent, w by h, as the body of a src/options/pages part: side by side, or one under the other on
-- a page of one column.
function hiddenlists.create(parent, w, h, ctx)
  local listW, eachH, stepX, stepY = (w - grid.GAP) // 2, h, (w + grid.GAP) // 2, 0
  if grid.columns(w) == 1 then
    listW, eachH, stepX, stepY = w, h // 2, 0, h // 2
  end
  local rows = (eachH - HEAD_H) // ROW_H
  local columns = {}

  local function build(row, rowW)
    row.bg = draw.hitArea(draw.rect(row.layer, W.row, 0, 0, rowW, ROW_H))
    local lineH = draw.px(row.layer, 1)
    draw.rect(row.layer, W.rowAlt, 0, ROW_H - lineH, rowW, lineH)
    row.icon = draw.new(ui.Sprite, row.layer)
    draw.pos(row.icon, PAD, (ROW_H - ICON) // 2)
    draw.size(row.icon, ICON, ICON)
    local function button(label, x, press)
      return controls.button(row.layer, label, x, (ROW_H - controls.H) // 2, BUTTON_W, controls.H, "dark", press)
    end
    local x, showX = PAD + ICON + 10, rowW - BUTTON_W
    local removeX = showX - grid.GAP - BUTTON_W
    row.nameW = removeX - PAD - x
    row.name = draw.windowText(row.layer, draw.FONTS.body, LEFT, x, 0, row.nameW, ROW_H)
    local function move(home)
      bufficons.setHome(ctx, row.item.kind, row.item.sprite, home)
      ctx.changed()
    end
    button("Show", showX, function()
      move(row.item.kind == "buffs" and "combat" or true)
    end)
    row.remove = button("Remove", removeX, function()
      move("removed")
    end)
  end
  local function fill(row, item)
    draw.icon(row.icon, item.sprite)
    local name = bufficons.name(ctx, item.kind, item.sprite)
    draw.set(row.name, "content", textfit.windowCut(name, row.nameW, draw.POINTS.body))
    row.remove.group.set("hidden", item.kind ~= "buffs")
  end

  for i, name in ipairs({ "Hidden buffs", "Hidden debuffs" }) do
    local x, y = (i - 1) * stepX, (i - 1) * stepY
    controls.heading(parent, name, x + PAD, y, listW)
    local none = draw.windowText(parent, draw.FONTS.body, LEFT, x + PAD, y + HEAD_H, listW, ROW_H)
    draw.set(none, "content", "None")
    local list = rowlist.create(parent, { x = x, y = y + HEAD_H, w = listW, rows = rows }, ROW_H, true, build, fill)
    columns[i] = { list = list, none = none }
  end

  local body = {}

  function body.show()
    for i, items in ipairs(hidden(ctx.saved)) do
      columns[i].list.show(items)
      draw.set(columns[i].none, "hidden", #items > 0)
    end
  end

  function body.cancel()
    for _, column in ipairs(columns) do
      column.list.cancel()
    end
  end

  function body.close()
    for _, column in ipairs(columns) do
      column.list.destroy()
    end
  end

  return body
end

return hiddenlists
