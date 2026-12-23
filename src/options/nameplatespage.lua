-- The options window's Nameplates page: a src/options/platepreview over two columns, the names over heads and their
-- text on the left, and what shows over the player's target on the right.
local form = require("src/ui/form")
local draw = require("src/ui/draw")
local frames = require("src/track/frames")
local labels = require("src/settings/labels")
local platepreview = require("src/options/platepreview")
local previewstrip = require("src/options/previewstrip")
local savedappearance = require("src/settings/savedappearance")
local style = require("src/settings/style")

local nameplatespage = {}

local MARGIN = 14
local ROWS_Y = platepreview.H + 10
local ROW_H = 34
-- The width of a name's colour, and how far in from its row's end the box that shows the name sits.
local COLOUR_W = 150
local CHECK_IN = COLOUR_W + 10
local OVER_W = 172
local NOTE_LINE_H = 18

-- What can show over the target, each with the appearance fields it saves.
local OVER = {
  { id = "nameplate", label = "RuneUI's nameplate", saves = { hideTargetPanel = true, targetPlate = true } },
  { id = "name", label = "Name only", saves = { hideTargetPanel = true, targetPlate = false } },
  { id = "panel", label = "Game's panel", saves = { hideTargetPanel = false } },
}
-- Where the nameplate's debuffs can go: along its top or its bottom, from its left, middle or right, or beside it.
local DEBUFFS = {}
for _, side in ipairs(savedappearance.PLATE_SIDES) do
  if side.id == "left" or side.id == "right" then
    DEBUFFS[#DEBUFFS + 1] = { id = side.id, label = side.label, saves = { targetPlateSide = side.id } }
  else
    for _, align in ipairs(labels.ALIGNS) do
      DEBUFFS[#DEBUFFS + 1] = {
        id = side.id .. " " .. align.id,
        label = align.id == "center" and side.label or side.label .. " " .. align.label:lower(),
        saves = { targetPlateSide = side.id, targetPlateAlign = align.id },
      }
    end
  end
end

-- What shows under the target's settings: how to dock the game's panel to the target or give it a window of its own,
-- with its padlock hidden while it is docked, or how to turn on the frame that shows in the panel's place.
local DOCK_STEPS = {
  "To put it over your target, right click its padlock and",
  "pick Dock Combat Target.",
}
local UNDOCK_STEPS = {
  "To move it off your target, pick Game's panel above and",
  "right click its padlock.",
}
local FRAME_OFF = {
  "RuneUI's target frame is off, so the game's panel shows.",
  "Turn the frame on in Player and target.",
}

-- The first of choices whose saves appearance holds.
local function saved(appearance, choices)
  for _, choice in ipairs(choices) do
    local holds = true
    for name, value in pairs(choice.saves) do
      holds = holds and appearance[name] == value
    end
    if holds then
      return choice.id
    end
  end
end

-- Lines of small text on page at x, y, w wide. Returns the layer they are on.
local function note(page, x, y, w, lines)
  local layer = draw.new(ui.Layer, page)
  draw.pos(layer, x, y)
  draw.size(layer, w, #lines * NOTE_LINE_H)
  for i, line in ipairs(lines) do
    local top = (i - 1) * NOTE_LINE_H
    local t = draw.windowText(layer, draw.FONTS.small, ui.AlignMode.TOPLEFT, 0, top, w, NOTE_LINE_H)
    draw.set(t, "content", line)
  end
  return layer
end

-- A src/options/pageset page. deps: { saved = src/settings/settings, auraInfo(sprite) naming an icon, tracker =
-- src/track/cooldowns tracker, targetDocked() saying whether the player has the game's target panel docked to the
-- target, refresh() redrawing the HUD }.
function nameplatespage.create(page, width, height, deps)
  return previewstrip.page(page, width, height, platepreview.H, deps, function(b)
    local field = b.field
    local preview = platepreview.create(b.layer, width, deps)
    local docked = true

    -- Reads whether the panel is docked. Returns whether that changed.
    local function readDock()
      local before = docked
      docked = deps.targetDocked() ~= false
      return docked ~= before
    end

    -- Whether RuneUI's nameplate does not show for a target.
    local function notPlated()
      local a = deps.saved.appearance()
      return not a.targetFrame or saved(a, OVER) ~= "nameplate"
    end

    -- A name's colour. shows is the field of the box beside it that shows the name, or nil for none.
    local function name(label, colour, shows)
      return field("colour", label, colour, {
        choices = style.PLATE_COLOURS,
        rgbOf = function(value)
          return style.colourRgb(value, style.DEFAULT_COLOURS[colour], nil)
        end,
        boxW = COLOUR_W,
        beside = shows and field("check", nil, shows, { inset = CHECK_IN }),
      })
    end

    -- A dropdown of choices that each save several fields.
    local function several(label, choices, boxW, faded)
      return {
        kind = "dropdown",
        label = label,
        choices = choices,
        boxW = boxW,
        faded = faded,
        get = function()
          return saved(deps.saved.appearance(), choices)
        end,
        set = function(id)
          local changed = false
          for one, value in pairs(style.find(choices, id).saves) do
            changed = deps.saved.setAppearance(one, value) or changed
          end
          if changed then
            b.changed()
          end
        end,
      }
    end

    local dockSteps, undockSteps, frameOff
    local box = { x = MARGIN, y = ROWS_Y, w = width - 2 * MARGIN, rowH = ROW_H }
    local columns = form.columns(page, box, b.popup, {
      { kind = "heading", label = "Names" },
      name("Other players", "plateNameColour", "nameplates"),
      name("Enemies", "plateEnemyColour", "enemyNames"),
      name("Bosses", "plateBossColour"),
      field("check", "Short boss names", "shortBossNames"),
      -- The enemies hidden from the right click menu, all shown again by the button.
      {
        kind = "button",
        label = "Hidden enemies",
        get = function()
          local count = deps.saved.hiddenNpcCount()
          return count > 0 and "Show " .. count .. " hidden" or "None hidden"
        end,
        set = function()
          deps.saved.showNpcs()
          b.changed()
        end,
      },
      { kind = "heading", label = "Text" },
      field("dropdown", "Font", "plateFont", { choices = style.FAMILIES }),
      field("stepper", "Text size", "plateTextSize", { limits = savedappearance.TEXT_SIZE }),
      field("dropdown", "Text edge", "plateEdge", { choices = style.EDGES }),
    }, {
      { kind = "heading", label = "Your target" },
      several("Over your target", OVER, OVER_W, function()
        return not deps.saved.appearance().targetFrame
      end),
      {
        kind = "status",
        label = "Game's target panel",
        get = function()
          return docked and "Docked" or "Undocked"
        end,
      },
      field("dropdown", "Lifepoints text", "targetPlateHealth", {
        choices = frames.PLATE_LIFEPOINTS,
        faded = notPlated,
      }),
      several("Debuffs", DEBUFFS, nil, notPlated),
      field("stepper", "Debuffs per row", "targetPlatePer", { limits = savedappearance.PLATE_PER, faded = notPlated }),
      field("stepper", "Debuff size", "targetPlateIcon", { limits = savedappearance.AURA_ICON, faded = notPlated }),
      {
        kind = "foot",
        build = function(y)
          local w = form.columnW(box.w) - 2 * form.PAD
          local x = box.x + box.w - form.PAD - w
          dockSteps = note(page, x, y + 8, w, DOCK_STEPS)
          undockSteps = note(page, x, y + 8, w, UNDOCK_STEPS)
          frameOff = note(page, x, y + 8, w, FRAME_OFF)
        end,
      },
    })

    local function show(look, appearance)
      readDock()
      preview.dock(docked)
      preview.show(look, appearance)
      columns.show()
      -- An undocked panel's padlock is hidden with it for the name alone.
      local locked = not appearance.targetFrame or saved(appearance, OVER) == "name"
      draw.set(dockSteps, "hidden", docked or locked)
      draw.set(undockSteps, "hidden", not docked or not appearance.targetFrame)
      draw.set(frameOff, "hidden", appearance.targetFrame)
    end
    -- Follows the player docking the panel while the page shows.
    local function tick()
      if readDock() then
        b.redraw()
      end
    end
    return show, tick
  end)
end

return nameplatespage
