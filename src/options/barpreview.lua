-- The Resource bars page's preview: the chosen bar in a white ring among the bars that show with it, stacked as on the
-- HUD.
local bardefs = require("src/settings/bardefs")
local controls = require("src/ui/controls")
local draw = require("src/ui/draw")
local frames = require("src/track/frames")
local samplefight = require("src/track/samplefight")
local showrules = require("src/track/showrules")
local style = require("src/settings/style")

local barpreview = {}

local GAP = 3
-- The ring's distance from the bar and its thickness.
local RING_GAP = 2
local RING = 2

-- Puts ring, its four sides, round a bar w by h at x, y.
local function placeRing(ring, x, y, w, h)
  local out = RING_GAP + RING
  x, y, w, h = x - out, y - out, w + 2 * out, h + 2 * out
  for i, box in ipairs({
    { x, y, w, RING },
    { x, y + h - RING, w, RING },
    { x, y, RING, h },
    { x + w - RING, y, RING, h },
  }) do
    draw.pos(ring[i], box[1], box[2])
    draw.size(ring[i], box[3], box[4])
  end
end

-- Every bar as the HUD stacks them, the stack bars in their group's order.
local function inOrder(saved)
  local out, stacks = {}, 0
  for i, def in ipairs(bardefs.BARS) do
    if def.kind == "stacks" then
      stacks = stacks + 1
      def = bardefs.BY_NAME[saved.stackOrder()[stacks]]
    end
    out[i] = def
  end
  return out
end

-- A strip w by h at left, top on page, for bar, src/options/barspage's chosen bar, listed holding true for the name
-- of each bar the list has. Returns its redraw.
function barpreview.create(page, left, top, w, h, bar, listed)
  local saved, state = bar.saved, bar.state
  local stage = controls.stage(page, left, top, w, h)
  local stageW, stageH = w - 2, h - 2
  local preview = bar.view.resourceBars(stage)
  local global = samplefight.GLOBAL
  preview.globalbar.setGlobal(0, global.remaining, global.length)
  preview.castbar.update(samplefight.CASTS.necromancy)
  local ring = {}
  for i = 1, 4 do
    ring[i] = draw.rect(stage, draw.WINDOW.ring, 0, 0, RING, RING)
  end

  -- Stacks the chosen bar and the listed bars that are on with it, those that show with its combat style or, for a
  -- bar of every style, the one in hand, in the middle of the preview. A stack too tall for it scrolls to the chosen
  -- bar.
  return function()
    local bars, order = saved.bars(), inOrder(saved)
    local combat = bardefs.BY_NAME[state.bar].style or state.hand
    local models = frames.resources(samplefight.RESOURCES, saved.markers())
    bar.view.setLook(preview, style.look(saved.appearance(), bar.tracker.style(), bars))
    for name, element in pairs(preview) do
      element.fit(bar.widthOf(name))
    end
    local tall = -GAP
    local chosenY = 0
    for _, def in ipairs(order) do
      local element, record = preview[def.name], bars[def.name]
      local with = record.on and (combat == nil and def.style == nil or showrules.hasStyle(record.rule, combat))
      if listed[def.name] and (with or def.name == state.bar) then
        element.show(models[def.name])
        if def.name == state.bar then
          chosenY = tall + GAP
        end
        tall = tall + GAP + element.bounds.h
      else
        element.conceal(false)
      end
    end
    preview.globalbar.step(0)
    local y = (stageH - tall) // 2
    if tall > stageH - 12 then
      y = math.max(stageH - 6 - tall, math.min(6, stageH // 2 - chosenY))
    end
    for _, def in ipairs(order) do
      local element = preview[def.name]
      local b = element.bounds
      if b.h > 0 then
        local x = (stageW - b.w) // 2
        draw.pos(element.layer, x, y)
        if def.name == state.bar then
          placeRing(ring, x, y, b.w, b.h)
        end
        y = y + b.h + GAP
      end
    end
  end
end

return barpreview
