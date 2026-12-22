-- The role picker: a popup that sets one group member's tags. The tags they have sit at the top, each with an x that
-- takes it off, over a field for a typed one, then Base tank and None, then each boss's tags as tiles under its name.
-- It stays open as tags are picked. It sits on the plugin layer that draws over game windows, builds as it opens and
-- is destroyed on the tick after it closes, so it holds none of that layer's ids while closed.
local controls = require("src/controls")
local draw = require("src/draw")
local party = require("src/party")
local util = require("src/util")

local rolepicker = {}

local PAD = 8
local GAP = 4
local COLUMNS = 4
local TILE_W = 42
local TILE_H = 20
local INNER = COLUMNS * TILE_W + (COLUMNS - 1) * GAP
local TITLE_H = 20
local FIELD_H = 24
local HEAD_H = 16
-- A chosen tag's height and one character's width, the padding round its text, and its x's width.
local CHIP_H = 16
local CHAR_W = 7
local CHIP_PAD = 6
local X_W = 12

-- Lays the picker out for bosses, a list of { name, tags }. Returns { w, h, chips, field, tiles, heads }: chips is the
-- top of the line of chosen tags, field the tag field's box, tiles each { x, y, w, h, label, tag } with tag false for
-- None, and heads each boss name's { text, x, y, w, h }.
function rolepicker.layout(bosses)
  local tiles, heads = {}, {}
  local chips = PAD + TITLE_H + GAP
  local y = chips + CHIP_H + GAP
  local field = { x = PAD, y = y, w = INNER, h = FIELD_H }
  y = y + FIELD_H + GAP
  -- Adds a tile per tag, COLUMNS to a row, and moves y below them.
  local function rows(tags)
    for i, tag in ipairs(tags) do
      local column = (i - 1) % COLUMNS
      if i > 1 and column == 0 then
        y = y + TILE_H + GAP
      end
      local x = PAD + column * (TILE_W + GAP)
      tiles[#tiles + 1] = { x = x, y = y, w = TILE_W, h = TILE_H, label = tag or "None", tag = tag }
    end
    y = y + TILE_H + GAP
  end
  rows({ party.BASE_TANK, false })
  for _, boss in ipairs(bosses) do
    heads[#heads + 1] = { text = boss.name, x = PAD, y = y, w = INNER, h = HEAD_H }
    y = y + HEAD_H
    rows(boss.tags)
  end
  return { w = INNER + 2 * PAD, h = y - GAP + PAD, chips = chips, field = field, tiles = tiles, heads = heads }
end

-- The chosen tags on their line, each { text, x, w }, w taking in its x: whole, or each cut to the most characters
-- with which the line fits.
function rolepicker.chips(tags)
  for most = party.MAX_TAG, 1, -1 do
    local out, x = {}, PAD
    for i, tag in ipairs(tags) do
      local text = tag:sub(1, most)
      local w = CHAR_W * math.max(2, #text) + CHIP_PAD + X_W
      out[i] = { text = text, x = x, w = w }
      x = x + w + GAP
    end
    if x - GAP <= PAD + INNER or most == 1 then
      return out
    end
  end
end

-- root is the plugin layer that draws over game windows. deps: { tags(name), toggleTag(name, tag) and clearTags(name) =
-- a src/party tracker's, bosses = the list rolepicker.layout takes, refresh = function redrawing the HUD }. Returns
-- { open(name, x, y), close(), isOpen(), tick() }: open shows the picker for the member called name with its corner at
-- x, y on the screen, moved to stay on it. A click on a tile gives that tag or takes it off, and one on None takes
-- them all off. Enter gives the typed tag and clears the field. Its X or a click anywhere else closes it. close hides
-- it, since it runs inside the picker's own hooks, and tick, run each server tick, destroys what close hid.
function rolepicker.create(root, deps)
  local layout = rolepicker.layout(deps.bosses)
  local W = draw.WINDOW
  -- The open picker's layer and the screen-wide hit area under it, or nil, and the closed one's until a tick
  -- destroys them.
  local shown = nil
  local closed = nil
  local picker = {}

  function picker.isOpen()
    return shown ~= nil
  end

  function picker.tick()
    if closed ~= nil then
      closed.layer:Destroy()
      closed.catcher:Destroy()
      closed = nil
    end
  end

  function picker.close()
    if shown ~= nil then
      draw.set(shown.layer, "hidden", true)
      draw.set(shown.catcher, "hidden", true)
      closed, shown = shown, nil
    end
  end

  function picker.open(name, x, y)
    picker.close()
    picker.tick()
    local rootW, rootH = tonumber(root.width) or 0, tonumber(root.height) or 0
    local catcher = draw.hitArea(draw.rect(root, W.border, 0, 0, rootW, rootH))
    draw.set(catcher, "alpha", 0)
    draw.on(catcher, "ONCLICK", picker.close)
    local layer = draw.new(ui.Layer, root)
    draw.pos(layer, clamp(x, 0, math.max(0, rootW - layout.w)), clamp(y, 0, math.max(0, rootH - layout.h)))
    draw.size(layer, layout.w, layout.h)
    shown = { layer = layer, catcher = catcher }
    -- The edge takes the clicks between tiles, so they do not close the picker.
    draw.hitArea(draw.rect(layer, W.bronze, 0, 0, layout.w, layout.h))
    draw.rect(layer, W.popup, 1, 1, layout.w - 2, layout.h - 2)
    local title = draw.windowText(layer, draw.FONTS.body, ui.AlignMode.TOPLEFT, PAD, PAD, INNER, TITLE_H)
    draw.set(title, "content", name)
    controls.closeButton(layer, layout.w - PAD - controls.CLOSE_SIZE, PAD, picker.close)
    for _, head in ipairs(layout.heads) do
      local text = draw.windowText(layer, draw.FONTS.small, ui.AlignMode.TOPLEFT, head.x, head.y, head.w, head.h)
      draw.set(text, "content", head.text)
    end

    local group = controls.optionGroup(layer)
    local options, chips = {}, {}
    -- Shows the member's tags on their line and marks each one's tile, or None with none. With all they can hold, the
    -- other tags' tiles dim.
    local function mark()
      local tags = deps.tags(name)
      local shownChips = rolepicker.chips(tags)
      for i, chip in ipairs(chips) do
        local model = shownChips[i]
        draw.hideAll(chip.parts, model == nil)
        if model ~= nil then
          local gold = tags[i] == party.BASE_TANK
          draw.pos(chip.edge, model.x, layout.chips)
          draw.size(chip.edge, model.w - X_W, CHIP_H)
          draw.pos(chip.face, model.x + 1, layout.chips + 1)
          draw.size(chip.face, model.w - X_W - 2, CHIP_H - 2)
          draw.pos(chip.text, model.x, layout.chips)
          draw.size(chip.text, model.w - X_W, CHIP_H)
          draw.pos(chip.x, model.x + model.w - X_W, layout.chips)
          draw.pos(chip.hit, model.x, layout.chips)
          draw.size(chip.hit, model.w, CHIP_H)
          draw.set(chip.edge, "rgb", gold and W.accent or W.text)
          draw.set(chip.face, "rgb", gold and W.accent or W.border)
          draw.set(chip.text, "rgb", gold and W.accentText or W.text)
          draw.set(chip.text, "content", model.text)
        end
      end
      local full = #tags >= party.MAX_TAGS
      for i, tile in ipairs(layout.tiles) do
        local chosen = tile.tag == false and #tags == 0 or util.indexOf(tags, tile.tag) ~= nil
        controls.showOption(options[i], chosen)
        if full and not chosen and tile.tag then
          draw.set(options[i].label, "rgb", W.mutedText)
        end
      end
    end
    local function toggle(tag)
      deps.toggleTag(name, tag)
      deps.refresh()
      mark()
    end
    for i = 1, party.MAX_TAGS do
      local chip = {
        edge = draw.rect(layer, W.text, 0, 0, 0, 0),
        face = draw.rect(layer, W.border, 0, 0, 0, 0),
        text = draw.windowText(layer, draw.FONTS.small, ui.AlignMode.CENTRE, 0, 0, 0, 0),
        x = draw.windowText(layer, draw.FONTS.body, ui.AlignMode.CENTRE, 0, 0, X_W, CHIP_H),
        hit = draw.hitArea(draw.rect(layer, W.border, 0, 0, 0, 0)),
      }
      draw.set(chip.text, "isShadowed", false)
      draw.set(chip.x, "content", "x")
      draw.set(chip.hit, "alpha", 0)
      draw.on(chip.hit, "ONCLICK", function()
        -- The tags go with a member who leaves while the picker is open.
        local tag = deps.tags(name)[i]
        if tag ~= nil then
          toggle(tag)
        end
      end)
      chip.parts = { chip.edge, chip.face, chip.text, chip.x, chip.hit }
      chips[i] = chip
    end
    for i, tile in ipairs(layout.tiles) do
      options[i] = controls.option(layer, tile.label, tile.x, tile.y, tile.w, tile.h, function()
        if tile.tag then
          toggle(tile.tag)
        else
          deps.clearTags(name)
          deps.refresh()
          mark()
        end
      end, group)
    end
    mark()

    local f = layout.field
    local field = controls.inputField(layer, f.x, f.y, f.w, f.h, party.MAX_TAG)
    draw.set(field, "emptyText", "Type a tag, then Enter")
    controls.onEdit(field, function(_, reason, contents)
      local tag = reason == ui.InputFieldActionResult.SUBMIT and (contents or ""):match("^%s*(.-)%s*$") or ""
      if tag ~= "" and util.indexOf(deps.tags(name), tag) == nil and #deps.tags(name) < party.MAX_TAGS then
        toggle(tag)
        field.content = ""
      end
    end)
  end

  return picker
end

return rolepicker
