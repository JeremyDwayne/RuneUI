-- The Window skins page: the frame and background RuneUI gives the game's own windows, with a part for all of them and
-- one for each window that has a background opacity of its own.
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

  -- The colour of one piece of every window, and how bright it is, which the game's own colour takes no notice of.
  local function painted(label, piece)
    local field = piece .. "Colour"
    return {
      hudRows.colour(label .. " colour", field, style.WINDOW_COLOURS, function(value)
        return style.windowRgb(field, value, ctx.style()) or GAME[field]
      end),
      rows.when(label .. " colour", saved.appearance()[field] ~= "game", {
        hudRows.number(label .. " brightness", piece .. "Brightness", savedappearance.OPACITY),
      }),
    }
  end

  local function window(frame)
    local set = ctx.saves("setWindowOpacity", frame.name)
    local own = part(frame.name, frame.label, function()
      return {
        {
          kind = "number",
          label = "Background opacity",
          limits = savedappearance.OPACITY,
          get = function()
            return saved.windowOpacities()[frame.name] or saved.appearance().windowOpacity
          end,
          set = set,
        },
      }
    end)
    own.remove = {
      run = function()
        set(nil)
      end,
    }
    return own
  end

  local function parts()
    local list = {
      part("all", "All windows", function()
        return {
          painted("Frame", "windowFrame"),
          painted("Background", "windowBackground"),
          hudRows.number("Background opacity", "windowOpacity", savedappearance.OPACITY),
        }
      end),
    }
    for _, frame in ipairs(windowframes) do
      if saved.windowOpacities()[frame.name] ~= nil then
        list[#list + 1] = window(frame)
      end
    end
    return list
  end

  -- Gives the window called name a background opacity of its own, which starts as that of all of them.
  local function add(name)
    ctx.saves("setWindowOpacity", name)(saved.appearance().windowOpacity)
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
        return saved.windowOpacities()[row.key] ~= nil
      end,
      pick = function(row, on)
        if on then
          ctx.open("windows", "windows", add(row.key))
        else
          ctx.saves("setWindowOpacity", row.key)(nil)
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
