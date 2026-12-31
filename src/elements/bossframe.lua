-- The boss frame, which shows all that the game's boss bar does: the boss's health on a src/elements/unitframe bar with
-- phase marks, a second boss's bar and any extra ones under it, then its name, health, phase and enrage and the kill
-- timer as text and the icons of what it is doing, on the bar or round it where src/lib/bosslayout puts them.
local bosslayout = require("src/lib/bosslayout")
local buffrow = require("src/elements/buffrow")
local draw = require("src/ui/draw")
local hudparts = require("src/elements/hudparts")
local icontile = require("src/elements/icontile")
local labeldefs = require("src/lib/labeldefs")
local labels = require("src/settings/labels")
local ordernumber = require("src/elements/ordernumber")
local outerborder = require("src/settings/outerborder")
local style = require("src/settings/style")
local textfit = require("src/lib/textfit")
local unitframe = require("src/elements/unitframe")
local util = require("src/lib/util")

local bossframe = {}

local set = draw.set

-- The space between two bars, and between the last and what is under it.
local GAP = bosslayout.GAP
-- How tall a second boss's bar and an extra one are beside the boss's own, and the least they take past their text.
local SECOND, EXTRA = 0.45, 0.35
local TEXT_ROOM = 5
-- How far in from the end of the title bar the timer on it is.
local TITLE_PAD = 6
-- How far under the size of the text on the boss's own bar the text of the rest is.
local SMALLER = style.ROLES.body - style.ROLES.small
-- The texts of the frame by the id of each one's setting, from the top where they share a place, with its text role.
-- The bar itself draws those with onBar set while they are on it.
local TEXTS = {
  { id = "bossName", role = "body", onBar = true },
  { id = "bossValue", role = "body", onBar = true },
  { id = "bossPhase", role = "small" },
  { id = "bossEnrage", role = "small" },
  { id = "bossTimer", role = "body" },
}
local HIDDEN = { hidden = true, bars = {}, icons = {} }

-- A label at place for a bar smaller than the boss's own: setting's colour, at a size under its.
local function smaller(setting, look, place, on)
  local small = labeldefs.new("small", place, on).default
  small.size, small.colour = labels.points(setting, look, "body") - SMALLER, setting.colour
  return small
end

-- look for a bar share as tall as the boss's own, or as its text needs, with name and value as its labels.
local function barLook(look, share, name, value)
  local own = util.copy(look)
  local boss = look.frames.boss
  local height = math.max(name.size + TEXT_ROOM, math.floor(boss.height * share))
  own.frames = { boss = { width = boss.width, height = height, border = boss.border, reversed = boss.reversed } }
  own.labels = { bossName = name, bossValue = value }
  own.outers = { boss = {} }
  return own
end

-- look for the boss's own bar, without the texts that go outside it.
local function mainLook(look)
  local own = util.copy(look)
  own.labels = {}
  for _, id in ipairs({ "bossName", "bossValue" }) do
    local setting = look.labels[id]
    own.labels[id] = labels.with(setting, "on", setting.on and not setting.outside)
  end
  return own
end

-- The frame on root, showing nothing until its first update. Hovering an icon shows its src/ui/tooltip, with what
-- info(sprite), a src/data/icons index, says of it. The place of the frame is that of the boss's own bar, so what comes
-- and goes round it moves nothing.
function bossframe.create(root, tooltip, info)
  local layer = draw.new(ui.Layer, root)
  -- The origin moves in as the layer makes room for what is left of the bar and over it.
  local frame = { layer = layer, bounds = { x = 0, y = 0, w = 0, h = 0 }, origin = { x = 0, y = 0 } }
  -- The boss's own bar, then the others by what they show, "second" or an extra one's number, each built as it is first
  -- needed, as the icons and the texts by id are.
  local main = unitframe.boss(layer)
  frame.framed = { x = 0, y = 0, w = 0, h = 0 }
  frame.lead, frame.width = main.bounds, main.width
  local bars, tiles, lines = {}, {}, {}
  -- The model shown, the look, the width frame.fit gave its bars or nil for the look's, and what each bar, each text by
  -- id, and an icon's stacks and order number draw by.
  local model = HIDDEN
  local shown, fitted = nil, nil
  local looks, texts = {}, {}
  local stacks, order = nil, nil
  -- The hudparts.margin the icons' labels need.
  local margin = 0
  -- The most room each text by id has taken in its font for the bar whose model.id is widestID. Keeping it holds what
  -- is beside a number still as the number gets shorter.
  local widest, widestID = {}, nil

  local function showTooltip(i)
    local icon, tile = model.icons[i], tiles[i]
    if icon == nil or layer.hidden then
      tooltip.hide()
      return
    end
    local found = info(icon.sprite)
    tooltip.show({
      icon = icon.sprite,
      title = icon.name or found.name or "Boss status",
      left = "Boss",
      right = icon.label or icon.order and "Order: " .. icon.order,
      info = icon.info or found.info,
    }, layer, tile.x, tile.y, tile.size)
  end
  local hover = tooltip.hover(tiles, showTooltip)

  -- Shows barModel, nil for none, as the bar called key in look, y under the top of the boss's own. Returns where the
  -- next goes.
  local function showBar(key, look, barModel, y)
    local bar = bars[key]
    if bar == nil then
      if barModel == nil then
        return y
      end
      bar = unitframe.boss(layer)
      bars[key] = bar
    end
    bar.setLook(look)
    bar.fit(fitted)
    bar.update(barModel or HIDDEN)
    if barModel == nil then
      return y
    end
    bar.y = y
    return y + bar.bounds.h + GAP
  end

  -- The texts to draw round the bar or over it, as bosslayout takes them. The timer keeps the game's colours, which say
  -- how the kill compares with the player's best, until its setting has one.
  local function textsNow()
    local out, bar, timer = {}, model.main or HIDDEN, model.timer or {}
    local reads = { bossName = bar.name, bossValue = bar.valueText, bossPhase = model.phase, bossEnrage = model.enrage }
    reads.bossTimer = timer.text
    if bar.id ~= widestID then
      widest, widestID = {}, bar.id
    end
    for _, text in ipairs(TEXTS) do
      local r, content = texts[text.id], reads[text.id]
      if r.on and content and content ~= "" and (r.outside or not text.onBar) then
        local w = math.max(textfit.width(content, r.points), textfit.numberWidth(content, r.points, shown.family))
        widest[text.id] = math.max(w, widest[text.id] or 0)
        out[#out + 1] = {
          id = text.id,
          content = content,
          rgb = r.rgb or text.id == "bossTimer" and timer.rgb or nil,
          place = labels.barPlace(r.setting),
          w = widest[text.id],
          h = r.points + 3,
          dx = r.setting.x,
          dy = r.setting.y,
        }
      end
    end
    return out
  end

  -- Shows each of placed, textsNow's once laid out, and hides the other texts.
  local function showTexts(placed)
    for _, line in pairs(lines) do
      line.used = false
    end
    for _, text in ipairs(placed) do
      local line = lines[text.id]
      if line == nil then
        line = { label = draw.edgedText(layer, draw.FONTS.small, ui.AlignMode.CENTRE, 0, 0, 0, 0) }
        lines[text.id] = line
      end
      line.used = true
      hudparts.styleFont(line.label, texts[text.id].font, shown, false, text.rgb)
      set(line.label, "content", text.content)
      draw.pos(line.label, frame.origin.x + text.x, frame.origin.y + text.y)
      draw.size(line.label, text.w, text.h)
      draw.align(line.label, draw.COLUMNS[text.column])
    end
    for _, line in pairs(lines) do
      set(line.label, "hidden", not line.used)
    end
  end

  local function newTile()
    local tile = icontile.create(layer)
    tiles[#tiles + 1] = tile
    hover.add(tile)
    return tile
  end

  -- Shows icon's stacks or time on its placed tile.
  local function countIcon(tile, icon)
    local label = icontile.placeLabel(tile, "count", stacks)
    set(label, "content", icon.label or "")
    set(label, "hidden", icon.label == nil or not stacks.on)
    hudparts.styleFont(label, stacks.font, shown, false, stacks.rgb)
  end

  -- What bosslayout takes of the icons, or nil with none.
  local function iconsNow()
    local boss = shown.frames.boss
    if #model.icons == 0 then
      return nil
    end
    local reach = icontile.reach(layer, boss.iconBorder, boss.icon)
    return {
      place = boss.iconPlace,
      count = #model.icons,
      per = boss.iconPer,
      size = boss.icon,
      step = boss.icon + buffrow.gaps(reach),
      reach = reach,
    }
  end

  -- Shows an icon at each of placed, iconsNow's once laid out, and hides the other tiles.
  local function showIcons(placed)
    local boss = shown.frames.boss
    for i, icon in ipairs(model.icons) do
      local tile, at = tiles[i] or newTile(), placed[i]
      local x, y = frame.origin.x + draw.trim(layer, at.x), frame.origin.y + at.y
      icontile.place(tile, x, y, boss.icon, boss.iconBackground, boss.iconBorder)
      draw.icon(tile.icon, icon.sprite)
      set(tile.icon, "hidden", false)
      ordernumber.show(tile, icon.order, order, shown)
      countIcon(tile, icon)
    end
    for i = #model.icons + 1, #tiles do
      icontile.hide(tiles[i])
    end
    if hover.index ~= nil then
      showTooltip(hover.index)
    end
  end

  -- Takes the timer out of placed, textsNow's, and puts it on the title bar of the outer border, at its right. Returns
  -- it for showTexts, and how far its nudge has it past the bar, or nil and 0 while it has no place there.
  local function takeTimer(placed)
    local title = hudparts.titleOf(shown, "boss", "bossTimer")
    for i, text in ipairs(placed) do
      if title ~= nil and text.id == "bossTimer" then
        text.column = 2
        text.x, text.y, text.h = main.bounds.w - TITLE_PAD - text.w + text.dx, text.dy - title.up, title.h
        return table.remove(placed, i), math.max(0, -text.y, text.x + text.w - main.bounds.w)
      end
    end
    return nil, 0
  end

  -- Draws the model in the look. Returns whether the bounds or origin changed.
  local function show()
    local boss = shown.frames.boss
    main.setLook(looks.main)
    main.fit(fitted)
    main.update(model.main or HIDDEN)
    local foot = showBar("second", looks.second, model.second, boss.height + GAP)
    for i = 1, math.max(#model.bars, #bars) do
      foot = showBar(i, looks.extra, model.bars[i], foot)
    end
    local outer, bare = shown.outers.boss.outer, model.main == nil
    local placed, icons = textsNow(), iconsNow()
    local timer, spill = takeTimer(placed)
    local size = { w = main.bounds.w, h = boss.height, foot = foot }
    size.reach = outer and outerborder.reach(outer, shown.outers.boss.title ~= nil)
    local x, y, w, h = bosslayout.arrange(size, placed, icons)
    placed[#placed + 1] = timer
    -- On whole pixels, so the bar stays where it is as what is round it comes and goes.
    local out = math.max(margin, main.origin.x, spill)
    local originX, originY = out + hudparts.whole(layer, -x), out + hudparts.whole(layer, -y)
    local moved = hudparts.setOrigin(frame, originX, originY)
    -- The outer border goes round the bars alone, and is away while only the timer shows.
    local framed = frame.framed
    moved = moved or framed.w ~= main.bounds.w or framed.h ~= foot - GAP or frame.bare ~= bare
    framed.w, framed.h, frame.bare = main.bounds.w, foot - GAP, bare
    draw.pos(main.layer, originX - main.origin.x, originY - main.origin.y)
    for _, bar in pairs(bars) do
      draw.pos(bar.layer, originX, originY + bar.y)
    end
    showTexts(placed)
    showIcons(icons)
    draw.size(layer, originX + x + w + out, originY + y + h + out)
    return hudparts.setBounds(frame, x, y, w, h, main.bounds) or moved
  end

  -- Shows a src/track/bossmodel, or hides the frame for a hidden one. Returns whether its bounds changed.
  function frame.update(newModel)
    set(layer, "hidden", newModel.hidden)
    if newModel.hidden and model == HIDDEN then
      return false
    end
    model = newModel.hidden and HIDDEN or newModel
    return show()
  end

  -- Moves the bars on by seconds, doing nothing while they are still.
  function frame.ease(seconds)
    main.ease(seconds)
    for _, bar in pairs(bars) do
      bar.ease(seconds)
    end
  end

  -- Draws the bars w wide, or for nil as wide as the look says.
  function frame.fit(w)
    if w ~= fitted then
      fitted = w
      show()
    end
  end

  -- Restyles the frame for a src/settings/style look. Returns whether its bounds changed.
  function frame.setLook(look)
    if look == shown then
      return false
    end
    shown = look
    local name, value = look.labels.bossName, look.labels.bossValue
    looks.second = barLook(look, SECOND, smaller(name, look, 4, name.on), smaller(value, look, 6, value.on))
    looks.extra = barLook(look, EXTRA, smaller(value, look, 5, true), smaller(value, look, 6, false))
    looks.main = mainLook(look)
    for _, text in ipairs(TEXTS) do
      local was, now = texts[text.id], hudparts.resolve(look.labels[text.id], look, text.role)
      if was == nil or was.font ~= now.font then
        widest[text.id] = nil
      end
      texts[text.id] = now
    end
    local boss = look.frames.boss
    stacks = hudparts.resolve(look.labels.bossStacks, look, "small")
    order = ordernumber.style(layer, look)
    stacks.spot = { w = boss.icon - 3, h = math.max(12, stacks.points + 2), padX = 2, padY = 1 }
    -- How far past an icon a label on it reaches that is tall high, as the icon's border takes it in from the edge.
    local border = icontile.borderWidth(layer, boss.iconBorder, boss.icon)
    local function spill(text, tall)
      return text.on and not text.outside and math.max(0, tall + border - boss.icon) or 0
    end
    local most = math.max(spill(stacks, stacks.spot.h + stacks.spot.padY), spill(order.text, order.side))
    margin = hudparts.margin(layer, { stacks.setting, order.text.setting }, most)
    return show()
  end

  frame.setLook(hudparts.DEFAULT_LOOK)
  return frame
end

return bossframe
