-- The strip at the top of the options window's pages that preview the HUD: a Dark or Light backdrop, which the player
-- picks, under the elements a page draws on it, and the player and target frames as the Style page and the Player and
-- target page show them, with sample lifepoints.
local colourpicker = require("src/options/colourpicker")
local controls = require("src/ui/controls")
local draw = require("src/ui/draw")
local form = require("src/ui/form")
local frames = require("src/track/frames")
local style = require("src/settings/style")

local previewstrip = {}

-- Preview backdrops: black or light lilac.
local BACKDROPS = {
  { id = "dark", label = "Dark", rgb = 0x15120f },
  { id = "light", label = "Light", rgb = 0xd8c6da },
}
-- A global cooldown partway through, held still, for the swipe over a preview's icons.
previewstrip.GLOBAL = { start = 0, remaining = 1.2, length = 1.8, still = true }
-- The backdrop's two buttons at the strip's top right.
local PICK = { w = 78, h = 52, edge = 8 }
-- How far in from the strip's right end they start, and the lowest they reach down it.
previewstrip.PICK_W = PICK.w + PICK.edge
previewstrip.PICK_H = PICK.h + PICK.edge

local SAMPLE_PLAYER = {
  available = true,
  name = "Player",
  lifepoints = 12242,
  lifepointsLabel = "12,242/15,695",
  prayerValue = 640,
  prayerLabel = "64/99",
}
local SAMPLE_TARGET = { target = 1, name = "Rasial", lifepointsLabel = "58,000", healthPercent = 58, bossMax = 100000 }

-- A strip w by h at page's top left. Returns { layer, show() }: the layer the page's elements go on, and the redraw of
-- the backdrop.
function previewstrip.create(page, w, h)
  local backdrop = draw.hitArea(draw.rect(page, draw.WINDOW.panel, 0, 0, w, h))
  local layer = draw.new(ui.Layer, page)
  draw.size(layer, w, h)
  draw.rect(page, draw.WINDOW.border, 0, h, w, 1)
  local chosen = "dark"
  local radio
  local function show()
    draw.set(backdrop, "rgb", style.find(BACKDROPS, chosen).rgb)
    radio.show(chosen)
  end
  radio = controls.radio(page, w - previewstrip.PICK_W, PICK.edge, PICK.w, PICK.h, BACKDROPS, 1, function(id)
    chosen = id
    show()
  end)
  return { layer = layer, show = show }
end

-- The player and target frames on layer. Returns show(look, appearance, x, y, gap), which draws them in look side by
-- side from x, y, gap apart.
function previewstrip.frames(layer, view)
  local player, target = view.playerFrame(layer), view.targetFrame(layer)
  local both = { player, target }
  return function(look, appearance, x, y, gap)
    view.setLook(both, look)
    local format = appearance.lifepoints
    player.update(frames.player(SAMPLE_PLAYER, format, appearance.prayerText, appearance.playerPercentFirst))
    target.update(frames.target(SAMPLE_TARGET, format, nil, appearance.targetPercentFirst))
    draw.pos(player.layer, x, y)
    draw.pos(target.layer, x + player.bounds.w + gap, y)
  end
end

-- A src/options/pageset page of src/ui/form rows over a preview strip h tall. deps: { saved = src/settings/settings,
-- tracker = src/track/cooldowns tracker, refresh() redrawing the HUD }. define(b) builds the page and returns its
-- redraw from the look and the appearance, and what to run each server tick while the page shows, if anything. b is {
-- layer, popup, field, changed(), redraw() }: the strip's layer, the colour popup, form.appearance's rows, what runs
-- after a change, and the page's redraw.
function previewstrip.page(page, width, height, h, deps, define)
  local saved = deps.saved
  local b = {}
  local show, tick
  function b.redraw()
    local appearance = saved.appearance()
    show(style.look(appearance, deps.tracker.style()), appearance)
    b.popup.redraw()
  end
  function b.changed()
    b.redraw()
    deps.refresh()
  end
  b.popup = colourpicker.create(page, width, height, saved, b.redraw)
  local strip = previewstrip.create(page, width, h)
  b.layer = strip.layer
  b.field = form.appearance(saved, b.changed)
  show, tick = define(b)
  return {
    open = function()
      strip.show()
      b.redraw()
    end,
    restyle = b.redraw,
    tick = tick,
    closePopups = b.popup.close,
    popupOpen = b.popup.isOpen,
    follow = b.popup.follow,
    destroy = b.popup.destroy,
  }
end

return previewstrip
