-- The fight history window: every saved boss fight, newest first, with its date, length, damage and rate, and
-- "best" on the best kill of each boss. A click on a fight opens it under its row: its time, damage, rate and
-- casts against the best kill of its boss, its casts by ability, or every cast in order, and a button that
-- deletes it. The list is one canvas in a clipping layer that the wheel and a src/ui/scrollbar move, redrawn on a
-- click and never on a tick. The window is built as it opens and destroyed as it closes.
local controls = require("src/ui/controls")
local draw = require("src/ui/draw")
local fights = require("src/track/fights")
local popupwindow = require("src/ui/popupwindow")
local savedfights = require("src/settings/savedfights")
local scrollbar = require("src/ui/scrollbar")

local historywindow = {}

local set = draw.set
local rect = draw.rect
local opaque = draw.opaque
local FONTS = draw.FONTS
local COLOURS = draw.WINDOW

local W = 660
local H = 560
local CONTENT_W = W - 2 * popupwindow.BORDER
local CONTENT_H = H - popupwindow.TITLE_H - popupwindow.BORDER
-- The strip over the list with the count and Clear all.
local HEAD = 34
local CLEAR_W = 120
local LIST_H = CONTENT_H - HEAD - 1
local ROW_W = CONTENT_W - scrollbar.WIDTH - 4
local ROW = 26
local LINE = 22
local PAD = 12
-- The accent bar down the left of the open fight.
local BAR = 4
-- A fight row's columns, right to left: rate, damage and length.
local RATE_W = 96
local DAMAGE_W = 56
local TIME_W = 50
local BOSS_X = 30
local BOSS_W = 170
-- The open fight's tables: the label column, this kill's, the best kill's and the difference.
local TABLE_X = BAR + PAD
local TABLE_W = ROW_W - TABLE_X - PAD
local LABEL_W = TABLE_W * 30 // 100
local THIS_W = TABLE_W * 16 // 100
local BEST_W = TABLE_W * 24 // 100
local DIFF_X = TABLE_X + LABEL_W + THIS_W + BEST_W + 16
-- Abilities listed before All abilities is pressed, and the cast order's columns and line height.
local TOP_ABILITIES = 8
local LOG_COLUMNS = 3
local LOG_LINE = 18
local BUTTON_H = 24
local BUTTONS = { { id = "abilities", w = 116 }, { id = "order", w = 136 }, { id = "delete", w = 124 } }

historywindow.NONE = "No boss fights saved yet. A fight with a boss bar saves when it ends."

local RATE_LABELS = { dps = "DPS", dpm = "DPM" }

-- How now differs from best as text, such as "0:23 slower", and which way: 1 over, -1 under and 0 the same.
local function difference(now, best, format, over, under)
  if now == best then
    return "same", 0
  end
  return format(math.abs(now - best)) .. " " .. (now > best and over or under), now > best and 1 or -1
end

local function dateTime(fight)
  local date = savedfights.dateText(fight.day) or ""
  return fight.time and (date .. " " .. fight.time) or date
end

-- deps: { fights = function returning the character's src/settings/savedfights, rate = function returning "dps" or
-- "dpm" }. Returns { open(id), close(), isOpen(), follow(), cancel(), destroy() }: open shows the window with fight
-- id open, or as it was left for nil; follow runs every frame to move a held window or scrollbar thumb and returns
-- before reading the mouse unless one is held; cancel puts a held window back, for Esc, and returns whether one was
-- held.
function historywindow.create(parent, deps)
  local window = nil
  local parts = nil
  local lastAt = nil
  -- The open fight's id, whether all its abilities or its cast order show, and the button waiting for a second
  -- click: "clear" or "delete".
  local openId = nil
  local allAbilities = false
  local castOrder = false
  local confirm = nil
  local scroll = 0
  -- Where a click lands: each { x, y, w, h, fn } on the list's canvas, later ones over earlier ones.
  local regions = {}
  local history = {}
  local redraw

  local function scrollTo(to)
    scroll = parts.bar.set(to, parts.height)
    draw.pos(parts.body, 0, -scroll)
  end

  -- Draws the open fight's tables and buttons from y, and returns where they end.
  local function drawOpen(fight, list, y, per)
    local canvas = parts.canvas
    local configs = parts.configs
    local best = fights.best(list, fight.boss)
    local alone = best.id == fight.id
    local log = savedfights.log(fight)
    local compared = fights.compare(fight, log, best, alone and log or savedfights.log(best))
    local bestHead = "Best, " .. dateTime(best)

    local function line(label, now, bestText, diffText, way, config)
      canvas:AddText(TABLE_X, y, LABEL_W, LINE, label, config or configs.left)
      canvas:AddText(TABLE_X + LABEL_W, y, THIS_W, LINE, now, config and configs.goldRight or configs.right)
      if not alone then
        canvas:AddText(
          TABLE_X + LABEL_W + THIS_W,
          y,
          BEST_W,
          LINE,
          bestText,
          config and configs.goldRight or configs.right
        )
        canvas:AddText(DIFF_X + 16, y, TABLE_W - DIFF_X - 16, LINE, diffText, config or configs.left)
        -- A stepped mark beside the difference: wide at the bottom for over the best, at the top for under it.
        for step = 0, 2 do
          if way ~= 0 then
            local width = way > 0 and 2 + 4 * step or 10 - 4 * step
            canvas:AddRectangle(DIFF_X + (10 - width) // 2, y + 8 + 2 * step, width, 2, opaque(COLOURS.text))
          end
        end
      end
      canvas:AddRectangle(TABLE_X, y + LINE - 1, TABLE_W, 1, opaque(COLOURS.line))
      y = y + LINE
    end

    y = y + 8
    line(alone and "Your best kill" or "Against your best", "This kill", bestHead, "Difference", 0, configs.gold)
    local ticks, damage, casts = compared.ticks, compared.damage, compared.casts
    local rate = { fights[per](damage[1], ticks[1]), fights[per](damage[2], ticks[2]) }
    line(
      "Time",
      fights.clock(ticks[1]),
      fights.clock(ticks[2]),
      difference(ticks[1], ticks[2], fights.clock, "slower", "faster")
    )
    line(
      "Damage",
      fights.short(damage[1]),
      fights.short(damage[2]),
      difference(damage[1], damage[2], fights.short, "more", "less")
    )
    line(
      RATE_LABELS[per],
      fights.short(rate[1]),
      fights.short(rate[2]),
      difference(rate[1], rate[2], fights.short, "higher", "lower")
    )
    line("Casts", tostring(casts[1]), tostring(casts[2]), difference(casts[1], casts[2], tostring, "more", "fewer"))

    y = y + 8
    local abilities = compared.abilities
    local note
    if castOrder then
      line("Cast order", "", "", "", 0, configs.gold)
      local names = {}
      for _, ability in ipairs(fight.abilities) do
        names[ability.key] = ability.name or ability.key
      end
      local perColumn = math.max(1, (#log + LOG_COLUMNS - 1) // LOG_COLUMNS)
      local columnW = TABLE_W // LOG_COLUMNS
      for i, cast in ipairs(log) do
        local column = (i - 1) // perColumn
        local x = TABLE_X + column * columnW
        local lineY = y + ((i - 1) % perColumn) * LOG_LINE
        canvas:AddText(x, lineY, 44, LOG_LINE, fights.clock(cast[1]), configs.smallRight)
        canvas:AddText(x + 52, lineY, columnW - 56, LOG_LINE, names[cast[2]] or cast[2], configs.small)
      end
      y = y + math.min(perColumn, #log) * LOG_LINE + 4
      note = #log .. " casts"
    else
      line("Casts by ability", "This kill", bestHead, "Difference", 0, configs.gold)
      local shown = allAbilities and #abilities or math.min(#abilities, TOP_ABILITIES)
      for i = 1, shown do
        local ability = abilities[i]
        local text, way = difference(ability.now, ability.best, tostring, "more", "fewer")
        line(ability.name or ability.key, tostring(ability.now), tostring(ability.best), text, way)
      end
      note = shown .. " of " .. #abilities .. " abilities"
    end

    y = y + 8
    canvas:AddText(TABLE_X, y, 200, BUTTON_H, note, configs.left)
    local labels = {
      abilities = allAbilities and "Top " .. TOP_ABILITIES or "All abilities",
      order = castOrder and "Casts by ability" or "Cast order",
      delete = confirm == "delete" and "Confirm delete" or "Delete fight",
    }
    local actions = {
      abilities = function()
        allAbilities = not allAbilities
        castOrder = false
      end,
      order = function()
        castOrder = not castOrder
      end,
      delete = function(was)
        if was == "delete" then
          deps.fights().delete(fight.id)
          openId = nil
        else
          confirm = "delete"
        end
      end,
    }
    local x = TABLE_X + TABLE_W
    for i = #BUTTONS, 1, -1 do
      local button = BUTTONS[i]
      x = x - button.w
      canvas:AddRectangle(x, y, button.w, BUTTON_H, opaque(COLOURS.bronze))
      canvas:AddRectangle(x + 1, y + 1, button.w - 2, BUTTON_H - 2, opaque(COLOURS.button))
      canvas:AddText(x, y, button.w, BUTTON_H, labels[button.id], configs.centre)
      regions[#regions + 1] = { x = x, y = y, w = button.w, h = BUTTON_H, fn = actions[button.id] }
      x = x - 8
    end
    return y + BUTTON_H + 10
  end

  -- Draws every fight's row, with the open fight's detail under its own, and sizes the list to them. Returns
  -- where the open fight's row sits.
  function redraw()
    local saved = deps.fights()
    local list = saved.list()
    local per = deps.rate()
    local canvas = parts.canvas
    local configs = parts.configs
    regions = {}
    canvas:Clear()
    set(parts.count, "content", #list .. " of " .. savedfights.MAX .. " fights")
    set(parts.clear.label, "content", confirm == "clear" and "Confirm clear" or "Clear all")
    local y = 0
    local openY = 0
    local bests = {}
    if #list == 0 then
      canvas:AddText(PAD, 0, ROW_W - 2 * PAD, 2 * ROW, historywindow.NONE, configs.left)
      y = 2 * ROW
    end
    for _, fight in ipairs(list) do
      local open = fight.id == openId
      bests[fight.boss] = bests[fight.boss] or fights.best(list, fight.boss)
      local best = bests[fight.boss].id == fight.id
      local top = y
      if open then
        openY = y
        canvas:AddRectangle(0, y, ROW_W, ROW, opaque(COLOURS.rowAlt))
      end
      local rate = fights.short(fights[per](fight.damage, fight.ticks))
      local x = ROW_W - PAD - RATE_W
      canvas:AddText(x, y, RATE_W, ROW, best and rate .. " best" or rate, best and configs.goldRight or configs.right)
      x = x - DAMAGE_W
      canvas:AddText(x, y, DAMAGE_W, ROW, fights.short(fight.damage), configs.right)
      x = x - TIME_W
      canvas:AddText(x, y, TIME_W, ROW, fights.clock(fight.ticks), configs.right)
      canvas:AddText(BAR + 8, y, 14, ROW, open and "v" or ">", configs.left)
      canvas:AddText(BOSS_X, y, BOSS_W, ROW, fight.boss, configs.left)
      canvas:AddText(BOSS_X + BOSS_W + 4, y, x - BOSS_X - BOSS_W - 8, ROW, dateTime(fight), configs.left)
      regions[#regions + 1] = {
        x = 0,
        y = y,
        w = ROW_W,
        h = ROW,
        fn = function()
          openId = not open and fight.id or nil
          allAbilities = false
          castOrder = false
        end,
      }
      y = y + ROW
      if open then
        y = drawOpen(fight, list, y, per)
        canvas:AddRectangle(0, top, BAR, y - top, opaque(COLOURS.accent))
      end
      canvas:AddRectangle(0, y - 1, ROW_W, 1, opaque(COLOURS.line))
    end
    parts.height = y
    draw.size(parts.body, ROW_W, math.max(y, 1))
    draw.size(canvas, ROW_W, math.max(y, 1))
    scrollTo(scroll)
    return openY
  end

  -- Runs the region under a click at x, y on the list, then draws the list again. A click anywhere but on a
  -- button waiting for its second click puts that button back.
  local function click(x, y)
    local was = confirm
    confirm = nil
    for i = #regions, 1, -1 do
      local r = regions[i]
      if x >= r.x and x < r.x + r.w and y >= r.y and y < r.y + r.h then
        r.fn(was)
        break
      end
    end
    redraw()
  end

  local function build()
    window = popupwindow.create(parent, "Fight history", W, H, function()
      lastAt = window.at()
      parts.bar.destroy()
      window = nil
      parts = nil
    end, lastAt)
    local content = window.content
    parts = { height = 0 }
    parts.count = draw.windowText(content, FONTS.body, ui.AlignMode.TOPLEFT, PAD, 0, 300, HEAD)
    parts.clear = controls.button(
      content,
      "Clear all",
      CONTENT_W - PAD - CLEAR_W,
      5,
      CLEAR_W,
      BUTTON_H,
      "dark",
      function()
        if confirm == "clear" then
          confirm = nil
          openId = nil
          deps.fights().clear()
        else
          confirm = "clear"
        end
        redraw()
      end
    )
    rect(content, COLOURS.line, 0, HEAD, CONTENT_W, 1)
    local viewport = draw.new(ui.Layer, content)
    draw.pos(viewport, 0, HEAD + 1)
    draw.size(viewport, CONTENT_W, LIST_H)
    local back = draw.hitArea(rect(viewport, COLOURS.row, 0, 0, CONTENT_W, LIST_H))
    parts.body = draw.new(ui.Layer, viewport)
    parts.canvas = draw.new(ui.Canvas, parts.body)
    parts.bar = scrollbar.create(viewport, CONTENT_W - scrollbar.WIDTH - 2, 0, LIST_H, scrollTo)
    parts.bar.wheel(back)
    parts.bar.grip(content, CONTENT_W - scrollbar.WIDTH - 2, HEAD + 1)
    draw.on(back, "ONCLICK", function(_, cx, cy)
      click(cx, cy + scroll)
    end)
    parts.configs = {
      left = draw.textConfig(FONTS.body, ui.AlignMode.TOPLEFT, COLOURS.text),
      right = draw.textConfig(FONTS.body, ui.AlignMode.BOTTOMRIGHT, COLOURS.text),
      centre = draw.textConfig(FONTS.body, ui.AlignMode.CENTRE, COLOURS.text),
      gold = draw.textConfig(FONTS.body, ui.AlignMode.TOPLEFT, COLOURS.accent),
      goldRight = draw.textConfig(FONTS.body, ui.AlignMode.BOTTOMRIGHT, COLOURS.accent),
      small = draw.textConfig(FONTS.small, ui.AlignMode.TOPLEFT, COLOURS.text),
      smallRight = draw.textConfig(FONTS.small, ui.AlignMode.BOTTOMRIGHT, COLOURS.text),
    }
  end

  function history.isOpen()
    return window ~= nil
  end

  function history.open(id)
    if window == nil then
      build()
      scroll = 0
    end
    confirm = nil
    if id ~= nil then
      openId = id
      allAbilities = false
      castOrder = false
    end
    local openY = redraw()
    if id ~= nil then
      scrollTo(openY)
    end
    window.raise()
  end

  function history.close()
    if window ~= nil then
      window.close()
    end
  end

  function history.follow()
    if window ~= nil then
      window.follow()
      parts.bar.follow()
    end
  end

  function history.cancel()
    if window == nil then
      return false
    end
    parts.bar.cancel()
    return window.cancel()
  end

  function history.destroy()
    if window ~= nil then
      parts.bar.destroy()
      window.destroy()
      window = nil
      parts = nil
    end
  end

  return history
end

return historywindow
