-- The Window skins page: the frame and background RuneUI gives the game's own windows, with a part for all of them and
-- one for each window that has a style of its own.
local rows = require("src/options/rows")
local savedappearance = require("src/settings/savedappearance")
local style = require("src/settings/style")
local windowframes = require("src/data/windowframes")
local windowspreview = require("src/options/windowspreview")

local windowspage = {}

-- About what the game draws each in, for the swatch of Game.
local GAME = { windowFrameColour = style.GAME_WINDOW.frame, windowBackgroundColour = 0x3a2f1f }
local OPEN, CLOSED = "Open now", "Closed"

function windowspage.create(ctx)
  local saved, hudRows = ctx.saved, ctx.hudRows

  local function part(id, label, styleRows)
    return {
      id = id,
      label = label,
      enable = hudRows.tick("Enable skins", "restyleWindows"),
      preview = windowspreview.create,
      sections = function()
        return { style = styleRows() }
      end,
    }
  end

  -- What the appearance's field called name draws as where value is saved for it.
  local function drawn(name, value)
    return style.ownOr(value, saved.appearance()[name])
  end

  -- The rows of one window's style, or of the one all windows share. over is the src/options/rows makers for its fields
  -- and choices the colours it can have. A colour has a brightness, but for the game's own and one that follows all
  -- windows. covered is a src/data/windowframes window's, whose background keeps the game's colour.
  local function styleRows(over, choices, covered)
    local function percent(label, field)
      return over.number(label, field, savedappearance.OPACITY, {
        get = function()
          return drawn(field, over.get(field))
        end,
        raw = {
          get = function()
            return over.get(field)
          end,
          set = function(value)
            over.set(field, value)
          end,
        },
      })
    end
    local function painted(label, piece)
      local field = piece .. "Colour"
      local picked = over.get(field)
      return {
        over.colour(label .. " colour", field, choices, function(value)
          return style.windowRgb(field, drawn(field, value), ctx.style()) or GAME[field]
        end),
        rows.when(label .. " colour", picked ~= "game" and picked ~= "hud", {
          percent(label .. " brightness", piece .. "Brightness"),
        }),
      }
    end
    return {
      painted("Frame", "windowFrame"),
      not covered and painted("Background", "windowBackground"),
      percent("Background opacity", "windowOpacity"),
    }
  end

  local function window(frame)
    local over = rows.over(function(field)
      return saved.windowStyles()[frame.name][field]
    end, ctx.saves("setWindowStyle", frame.name))
    local own = part(frame.name, frame.label, function()
      return {
        styleRows(over, style.OWN_WINDOW_COLOURS, frame.covered),
        over.tick("Inherit opacity from All", "windowOpacity", {
          get = function()
            return over.get("windowOpacity") == "hud"
          end,
          set = function(follows)
            over.set("windowOpacity", follows and "hud" or saved.appearance().windowOpacity)
          end,
          raw = false,
        }),
      }
    end)
    own.covered = frame.covered
    own.remove = {
      run = function()
        ctx.saves("removeWindow", frame.name)()
      end,
    }
    return own
  end

  local function parts()
    local list = {
      part("all", "All windows", function()
        return styleRows(hudRows, style.WINDOW_COLOURS)
      end),
    }
    for _, frame in ipairs(windowframes) do
      if saved.windowStyles()[frame.name] ~= nil then
        list[#list + 1] = window(frame)
      end
    end
    return list
  end

  -- Gives the window called name a style of its own.
  local function add(name)
    ctx.saves("addWindow", name)()
    return name
  end

  -- What src/options/finder lists to add a window by.
  local function find()
    local listed, windows = {}, ctx.windows()
    for source, frames in pairs({ [OPEN] = windows.open, [CLOSED] = windows.closed }) do
      for _, frame in ipairs(frames) do
        listed[#listed + 1] = { key = frame.name, name = frame.label, source = source }
      end
    end
    return {
      title = "Add a window",
      empty = "Find a window",
      groups = { OPEN, CLOSED },
      rows = listed,
      picked = function(row)
        return saved.windowStyles()[row.key] ~= nil
      end,
      pick = function(row, on)
        if on then
          ctx.open("windows", "windows", add(row.key))
        else
          ctx.saves("removeWindow", row.key)()
        end
      end,
    }
  end

  return {
    id = "windows",
    label = "Window skins",
    switch = hudRows.tick("Window skins", "restyleWindows"),
    tabs = {
      { id = "windows", label = "Windows", parts = parts, add = { label = "Add window", run = add, find = find } },
    },
  }
end

return windowspage
