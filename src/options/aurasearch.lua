-- The search popup the Buffs page finds effects in and the Cooldown manager abilities: a header with a title, a
-- search field and a close button over a column of sources and the chosen source's rows, each with a button that
-- picks it or puts it back. Both columns are src/ui/rowlist lists; a click lands only where its row shows. It draws
-- on open and on a query, scroll, source or choice, never on a page redraw.
local controls = require("src/ui/controls")
local draw = require("src/ui/draw")
local rowlist = require("src/ui/rowlist")
local search = require("src/options/search")
local tileicon = require("src/settings/tileicon")
local util = require("src/lib/util")

local aurasearch = {}

local set = draw.set
local rect = draw.rect
local text = draw.windowText
local hitArea = draw.hitArea
local on = draw.on
local FONTS = draw.FONTS
local COLOURS = draw.WINDOW

local HEAD = 40
local CLOSE = controls.CLOSE_SIZE
local TITLE_W = 160
local SOURCE_W = 196
local SOURCE_ROW = 28
local LIST_HEAD = 30
local EFFECT_ROW = 45
local ICON = 28
local BUTTON_W = 92
local BUTTON_H = 24
local BAR_SPACE = rowlist.BAR_SPACE
-- Widths of the columns deps.where and deps.length add before the button.
local WHERE_W = 160
local LENGTH_W = 58
-- The width that surely fits one character of a row's second line.
local INFO_CHAR_W = 7
-- The height of the where column on a row whose second line says what it needs, which runs under it.
local WHERE_H = 28

-- A w by h popup at x, y on parent, hidden until opened. deps: { describe(struct) giving a description or nil,
-- choose(row, on), picking a src/options/search row or putting it back and returning why not when it cannot, words =
-- { pick, picked, none }, the button's two labels and the line for no match, sources, the order the sources list in,
-- and optionally where(row) and length(row), the text of a column before the button or nil, and needs(row), a line for
-- a row the player has not unlocked or nil }. Returns { open(view), refill, close, isOpen, follow, destroy }:
-- refill draws an open search's rows again, and destroy frees its scrollbars.
function aurasearch.create(parent, x, y, w, h, deps)
  local layer = draw.new(ui.Layer, parent)
  draw.pos(layer, x, y)
  draw.size(layer, w, h)
  hitArea(rect(layer, COLOURS.edge, 0, 0, w, h))
  rect(layer, COLOURS.border, 1, 1, w - 2, h - 2)
  rect(layer, COLOURS.popup, 2, 2, w - 4, h - 4)

  local view = nil
  local query = ""
  local source = "All"
  -- First lines by struct id, false for a struct with no description.
  local infos = {}
  local close

  local title = text(layer, FONTS.body, ui.AlignMode.TOPLEFT, 14, 2, TITLE_W, HEAD - 2)
  local fieldX = TITLE_W + 22
  local field = controls.inputField(layer, fieldX, 9, w - fieldX - CLOSE - 20, 24, 30, true)
  controls.closeButton(layer, w - CLOSE - 10, 11, function()
    close()
  end)
  rect(layer, COLOURS.line, 2, HEAD, w - 4, 1)

  local top = HEAD + 1
  local bodyH = h - top - 2
  local listX = 2 + SOURCE_W + 1
  local listW = w - listX - 2
  local listY = top + LIST_HEAD + 1
  local listH = bodyH - LIST_HEAD - 1
  rect(layer, COLOURS.line, 2 + SOURCE_W, top, 1, bodyH)
  local heading = text(layer, FONTS.body, ui.AlignMode.TOPLEFT, listX + 12, top, 120, LIST_HEAD)
  set(heading, "rgb", COLOURS.accent)
  local count = text(layer, FONTS.small, ui.AlignMode.BOTTOMRIGHT, listX + 134, top, listW - 146 - BAR_SPACE, LIST_HEAD)
  set(count, "rgb", COLOURS.mutedText)
  rect(layer, COLOURS.line, listX, top + LIST_HEAD, listW, 1)

  local fillEffects
  -- Why the last row picked was refused, shown until the next choice or source.
  local refusal = nil

  -- Source column ---------------------------------------------------------------------------------------

  local sourceCol
  sourceCol = rowlist.create(layer, 2, top, SOURCE_W, bodyH, SOURCE_ROW, COLOURS.panel, function(row)
    row.bg = hitArea(rect(row.layer, COLOURS.panel, 0, 0, SOURCE_W - BAR_SPACE, SOURCE_ROW))
    row.name = text(row.layer, FONTS.body, ui.AlignMode.TOPLEFT, 12, 0, SOURCE_W - BAR_SPACE - 52, SOURCE_ROW)
    row.count = text(row.layer, FONTS.small, ui.AlignMode.BOTTOMRIGHT, 0, 0, SOURCE_W - BAR_SPACE - 8, SOURCE_ROW)
    on(row.bg, "ONCLICK", function(_, _, cy)
      if row.item == nil or not sourceCol.shows(row, cy) then
        return
      end
      source = row.item.name
      refusal = nil
      sourceCol.refill()
      fillEffects()
    end)
  end, function(row, item)
    set(row.name, "content", item.name)
    set(row.count, "content", tostring(item.count))
    controls.paintChosen(row.bg, { row.name, row.count }, item.name == source, COLOURS.panel)
  end)

  -- Effect list -----------------------------------------------------------------------------------------

  -- The most characters of a row's second line, set with the columns below.
  local infoChars
  -- A row's second line after its tag: its subtitle, what causes it, its own line or its struct's description, read
  -- once.
  local function lineOf(item)
    if item.subtitle ~= nil then
      return util.cut(item.subtitle, infoChars)
    end
    if item.cause ~= nil then
      return util.cut("From " .. item.cause, infoChars)
    end
    if item.info ~= nil then
      return util.cut(util.firstLine(item.info), infoChars)
    end
    if item.struct == nil then
      return ""
    end
    if infos[item.struct] == nil then
      local info = deps.describe(item.struct)
      infos[item.struct] = info and util.cut(util.firstLine(info), infoChars) or false
    end
    return infos[item.struct] or ""
  end

  -- The whole second line, as "Debuff on you. From Flames of Zamorak".
  local function infoOf(item)
    local line = lineOf(item)
    if item.tag == nil then
      return line
    end
    return util.cut(line == "" and item.tag or item.tag .. ". " .. line, infoChars)
  end

  local effectCol
  local function chooseFrom(row, track, cy)
    if row.item == nil or not effectCol.shows(row, (EFFECT_ROW - BUTTON_H) // 2 + cy) then
      return
    end
    refusal = deps.choose(row.item, track)
    fillEffects(true)
  end

  local rowW = listW - BAR_SPACE
  local buttonX = rowW - BUTTON_W - 12
  local buttonY = (EFFECT_ROW - BUTTON_H) // 2
  -- The columns before the button, right to left, each { name, x, w, text(row) }, and where they leave the text.
  local columns = {}
  local textRight = buttonX - 10
  for _, entry in ipairs({ { deps.length, LENGTH_W }, { deps.where, WHERE_W } }) do
    if entry[1] ~= nil then
      textRight = textRight - entry[2]
      columns[#columns + 1] = { x = textRight, w = entry[2] - 10, text = entry[1] }
    end
  end
  infoChars = (textRight - 50) // INFO_CHAR_W
  -- The width of a second line that says what the row needs, which runs under the where column.
  local needsW = textRight - 50 + (deps.where ~= nil and WHERE_W or 0)
  effectCol = rowlist.create(layer, listX, listY, listW, listH, EFFECT_ROW, COLOURS.popup, function(row)
    row.bg = hitArea(rect(row.layer, COLOURS.popup, 0, 0, rowW, EFFECT_ROW))
    rect(row.layer, COLOURS.rowAlt, 0, EFFECT_ROW - 1, rowW, 1)
    rect(row.layer, COLOURS.border, 12, (EFFECT_ROW - ICON) // 2, ICON, ICON)
    rect(row.layer, tileicon.BACKGROUND, 13, (EFFECT_ROW - ICON) // 2 + 1, ICON - 2, ICON - 2)
    row.icon = draw.new(ui.Sprite, row.layer)
    draw.pos(row.icon, 13, (EFFECT_ROW - ICON) // 2 + 1)
    draw.size(row.icon, ICON - 2, ICON - 2)
    if deps.needs ~= nil then
      row.lock = draw.padlock(row.layer, 12, (EFFECT_ROW - ICON) // 2, ICON)
    end
    row.name = text(row.layer, FONTS.body, ui.AlignMode.TOPLEFT, 50, 5, textRight - 50, 18)
    row.info = text(row.layer, FONTS.small, ui.AlignMode.TOPLEFT, 50, 23, needsW, 16)
    set(row.info, "rgb", COLOURS.mutedText)
    row.columns = {}
    for i, col in ipairs(columns) do
      row.columns[i] = text(row.layer, FONTS.small, ui.AlignMode.BOTTOMRIGHT, col.x, 0, col.w, EFFECT_ROW)
      set(row.columns[i], "rgb", COLOURS.mutedText)
    end
    row.track = controls.button(
      row.layer,
      deps.words.pick,
      buttonX,
      buttonY,
      BUTTON_W,
      BUTTON_H,
      "gold",
      function(_, cy)
        chooseFrom(row, true, cy)
      end
    )
    row.tracked = controls.button(
      row.layer,
      deps.words.picked,
      buttonX,
      buttonY,
      BUTTON_W,
      BUTTON_H,
      "dark",
      function(_, cy)
        chooseFrom(row, false, cy)
      end
    )
  end, function(row, item)
    draw.icon(row.icon, item.sprite)
    set(row.name, "content", item.name)
    local needs = deps.needs ~= nil and deps.needs(item) or nil
    set(row.info, "content", needs or infoOf(item))
    if row.lock ~= nil then
      set(row.info, "rgb", needs and COLOURS.accent or COLOURS.mutedText)
      set(row.icon, "alpha", needs and draw.LOCKED_ALPHA or 1)
      set(row.lock, "hidden", needs == nil)
    end
    for i, col in ipairs(columns) do
      set(row.columns[i], "content", col.text(item) or "")
      draw.size(row.columns[i], col.w, needs and col.text == deps.where and WHERE_H or EFFECT_ROW)
    end
    row.track.group.set("hidden", item.tracked)
    row.tracked.group.set("hidden", not item.tracked)
  end)
  local empty = text(layer, FONTS.body, ui.AlignMode.CENTRE, listX, listY, listW, 60)
  set(empty, "rgb", COLOURS.mutedText)
  set(empty, "content", deps.words.none)

  -- Lists the chosen source's effects, keeping the scroll when keep is true, as after a choice.
  function fillEffects(keep)
    local effects = search.rows(view.rows, view.kind, source, query, view.tracked)
    local tracked = 0
    for _, item in ipairs(effects) do
      if item.tracked then
        tracked = tracked + 1
      end
    end
    set(heading, "content", source)
    set(count, "content", refusal or view.count(tracked, #effects))
    set(empty, "hidden", #effects > 0)
    if keep then
      effectCol.items = effects
      effectCol.refill()
    else
      effectCol.show(effects)
    end
  end

  -- Lists the sources matching the query, choosing All while one is typed.
  local function fillSources()
    if query ~= "" then
      source = "All"
    end
    sourceCol.show(search.sources(view.rows, view.kind, query, deps.sources))
    fillEffects()
  end

  -- The field also reports its contents on Enter, Esc and focus loss, which can come after the popup closed.
  controls.onEdit(field, function(_, _, contents)
    if view == nil then
      return
    end
    local typed = (contents or ""):lower()
    if typed == query then
      return
    end
    query = typed
    fillSources()
  end)

  local lists = { sourceCol, effectCol }
  for _, col in ipairs(lists) do
    col.bar.grip(layer, col.barX, col.barY)
  end
  set(layer, "hidden", true)

  function close()
    if view == nil then
      return
    end
    view = nil
    for _, col in ipairs(lists) do
      col.bar.cancel()
    end
    set(layer, "hidden", true)
  end

  return {
    -- v: { title, empty, the field's placeholder, rows, src/options/search rows, kind, the src/options/search kind
    -- listed, all when nil, tracked(row), whether a row is picked now, count(picked, all), the line over the rows,
    -- source, the one to start on, All when nil }.
    open = function(v)
      view = v
      set(title, "content", v.title)
      set(field, "emptyText", v.empty)
      if query ~= "" then
        query = ""
        set(field, "content", "")
      end
      source = v.source or "All"
      refusal = nil
      fillSources()
      set(layer, "hidden", false)
    end,
    refill = function()
      if view ~= nil then
        effectCol.refill()
      end
    end,
    close = close,
    isOpen = function()
      return view ~= nil
    end,
    follow = function()
      for _, col in ipairs(lists) do
        col.bar.follow()
      end
    end,
    destroy = function()
      for _, col in ipairs(lists) do
        col.bar.destroy()
      end
    end,
  }
end

return aurasearch
