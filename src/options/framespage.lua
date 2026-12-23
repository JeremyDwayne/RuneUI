-- The options window's Player and target page: a preview of the two frames over two tabs, Settings, with whether each
-- shows, its colour and size, the prayer bar and what both share, and Labels, with the table of their labels.
local form = require("src/ui/form")
local frames = require("src/track/frames")
local labeltable = require("src/options/labeltable")
local previewstrip = require("src/options/previewstrip")
local savedappearance = require("src/settings/savedappearance")
local style = require("src/settings/style")
local tabs = require("src/ui/tabs")

local framespage = {}

local STRIP_H = 148
local MARGIN = 14
local TABS_Y = STRIP_H + 10
local TAB_W = 140
local TABS = { { id = "settings", label = "Settings" }, { id = "labels", label = "Labels" } }
local ROWS_Y = TABS_Y + 36
local ROW_H = 34
-- The space between the preview's frames.
local GAP = 30

-- Where the preview's frames start in a strip w wide: in the middle, under the backdrop's buttons when they reach them.
local function previewAt(w, appearance)
  local across = appearance.playerWidth + GAP + appearance.targetWidth
  local x = (w - across) // 2
  local top = x < previewstrip.PICK_W and previewstrip.PICK_H or 0
  return x, top + (STRIP_H - top - math.max(appearance.playerHeight, appearance.targetHeight)) // 2
end

-- A src/options/pageset page. deps: { saved = src/settings/settings, view = src/elements/view, tracker =
-- src/track/cooldowns tracker, refresh() redrawing the HUD }. state keeps the tab chosen.
function framespage.create(page, width, height, deps, state)
  return previewstrip.page(page, width, height, STRIP_H, deps, function(b)
    local saved, popup, field = deps.saved, b.popup, b.field
    local showFrames = previewstrip.frames(b.layer, deps.view)

    -- A bar's colour, which healthField, when given, lets change with health.
    local function colour(label, name, healthField)
      return field("colour", label, name, {
        choices = style.BAR_COLOURS,
        rgbOf = function(value)
          return style.barRgb(name, value, deps.tracker.style())
        end,
        health = healthField and field(nil, nil, healthField),
      })
    end
    -- Whether what each frame's lifepoints text shows can have a percent beside the lifepoints. A target's most is not
    -- always known, and its percent stands in.
    local BESIDE = { player = { short = true }, target = { short = true, full = true, max = true } }

    -- The rows every frame has. frame starts the names of its fields, "player" or "target".
    local function frameRows(frame)
      return {
        field("check", "Show", frame .. "Frame"),
        colour("Colour", frame .. "Colour", frame .. "HealthColour"),
        field("stepper", "Width", frame .. "Width", { limits = savedappearance.FRAME_WIDTH }),
        field("stepper", "Height", frame .. "Height", { limits = savedappearance.FRAME_HEIGHT }),
        field("check", "Drain left to right", frame .. "Reversed"),
        field("check", "Percent first", frame .. "PercentFirst", {
          faded = function()
            return not BESIDE[frame][saved.appearance().lifepoints]
          end,
        }),
      }
    end

    local BUILD = {}

    function BUILD.settings(layer)
      local box = { x = MARGIN, y = ROWS_Y, w = width - 2 * MARGIN, rowH = ROW_H }
      return form.columns(layer, box, popup, {
        { kind = "heading", label = "Player frame" },
        frameRows("player"),
        colour("Prayer colour", "prayerColour"),
        field("stepper", "Prayer bar height", "prayerHeight", { limits = savedappearance.PRAYER_HEIGHT }),
        field("dropdown", "Prayer text", "prayerText", { choices = frames.PRAYER }),
      }, {
        { kind = "heading", label = "Target frame" },
        frameRows("target"),
        { kind = "heading", label = "Both frames" },
        field("dropdown", "Frame border", "border", { choices = style.FRAME_BORDERS }),
        field("dropdown", "Lifepoints text", "lifepoints", { choices = frames.LIFEPOINTS }),
      }).show
    end

    function BUILD.labels(layer)
      return labeltable.element(layer, MARGIN, ROWS_Y, width - 2 * MARGIN, savedappearance.LABEL_GROUPS.frames, {
        popup = popup,
        saved = saved,
        changed = b.changed,
        roles = { playerPrayer = "small" },
      })
    end

    local showTab = tabs.create(
      page,
      { x = MARGIN, y = TABS_Y, w = TAB_W },
      width,
      height,
      TABS,
      state,
      BUILD,
      function()
        popup.close()
        b.redraw()
      end
    )

    return function(look, appearance)
      local x, y = previewAt(width, appearance)
      showFrames(look, appearance, x, y, GAP)
      showTab()
    end
  end)
end

return framespage
