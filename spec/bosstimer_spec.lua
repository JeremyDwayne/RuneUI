_G.id = require("spec/support/names").id
require("spec/support/globals")
local bosstimer = require("src/game/bosstimer")
local gameui = require("src/game/gameui")

local TIMER = id.Interface.TIMED_KILL
local WHITE, ORANGE = 0xffffff, 0xe65000

-- The timer's window by static id, nil while the client has not loaded it.
local window

_G.ui = {
  Interfaces = {
    GetComponent = function(_, interfaceID, staticID, categoryID)
      local static = interfaceID == TIMER and window and window[staticID] or nil
      return static and categoryID and static.sprite or categoryID == nil and static or nil
    end,
  },
}

-- The static called name.
local function part(name)
  return window[id.Component["TIMED_KILL__" .. name] & 0xFFFF]
end

-- Gives every part as the interface starts out, all of it reading as shown, with frame, nil for none, holding its
-- layer. The client goes on giving these once the game has closed the window, with nothing holding them.
local function close(frame)
  window = {}
  local root = id.Component.TIMED_KILL__CONTAINER_LAYER & 0xFFFF
  window[root] = { parent = frame }
  for staticID = 0, id.Component.TIMED_KILL__BESPOKE_WINDOW_BORDER & 0xFFFF do
    local c = window[staticID] or { parent = window[root] }
    c.interfaceID, c.alpha, c.hidden, c.visibleGlobal = TIMER, 1, false, true
    c.IterateDynamicComponents = function() end
    window[staticID] = c
  end
  part("TIME_TEXT").content, part("TIME_TEXT").rgb = "00:00:00", WHITE
end

-- Opens the window as the game does: the time counting, no button in its place and no new record.
local function open()
  close({ interfaceID = id.Interface.TOPLEVEL_V2 })
  local background = part("BESPOKE_WINDOW_BACKGROUND")
  background.sprite = { alpha = 1, spriteID = 1, rgb = WHITE, categoryID = 0, dynamicID = 0 }
  function background.IterateDynamicComponents(_, fn)
    fn(background.sprite)
  end
  part("TIME_TEXT").content, part("TIME_TEXT").rgb = "01:24", WHITE
  part("NEW_RECORD").content, part("NEW_RECORD").rgb = "New Record!", WHITE
  part("NEW_RECORD").visibleGlobal = false
  part("POSITIVE_BUTTON_LAYER").visibleGlobal = false
end

describe("bosstimer", function()
  before_each(function()
    window = nil
  end)

  it("reads the time in the colour the game has it in now, and nothing while the timer is not up", function()
    assert.is_nil(bosstimer.read())
    open()
    assert.are.same({ text = "01:24", rgb = WHITE }, bosstimer.read())
    part("TIME_TEXT").content, part("TIME_TEXT").rgb = "01:25", ORANGE
    assert.are.same({ text = "01:25", rgb = ORANGE }, bosstimer.read())
    part("TIME_TEXT").visibleGlobal = false
    assert.is_nil(bosstimer.read())
  end)

  it("reads what the game says of a new record in its colour, with the time or in its place", function()
    open()
    part("TIME_TEXT").rgb = ORANGE
    part("NEW_RECORD").visibleGlobal = true
    assert.are.same({ text = "01:24 New Record!", rgb = WHITE }, bosstimer.read())
    part("TIME_TEXT").visibleGlobal = false
    assert.are.same({ text = "New Record!", rgb = WHITE }, bosstimer.read())
  end)

  it("reads nothing once the game has closed the window", function()
    open()
    close()
    assert.is_nil(bosstimer.read())
  end)

  -- The alpha of the time and of the window, and whether the icon that can be pressed and the record's model are
  -- hidden.
  local function look()
    local icon, model = part("ICON_BUTTON_LAYER").hidden, part("NEW_RECORD_MODEL").hidden
    return { part("TIME_TEXT").alpha, part("CONTAINER_LAYER").alpha, icon, model }
  end

  it("holds the window out of sight with nothing on it to press, also once it opens again, and puts it back", function()
    local held = bosstimer.hold()
    held.hide(true)
    open()
    held.keep()
    assert.are.same({ 0, 0, true, true }, look())
    assert.are.same({ text = "01:24", rgb = WHITE }, bosstimer.read())
    open()
    held.keep()
    assert.are.same({ 0, 0, true, true }, look())
    held.hide(false)
    assert.are.same({ 1, 1, false, false }, look())
  end)

  -- The alpha of the window's background through a hold of a window at 60% opacity and after a restore, with the window
  -- in sight as the hold starts or not.
  local function alphasThrough(inSight)
    open()
    local faded = { windowFrameColour = "game", windowBackgroundColour = "game", windowOpacity = 60 }
    local alphas = {}
    local function tick(held, shown)
      part("CONTAINER_LAYER").visibleGlobal = shown
      gameui.apply(faded, nil, { bossTimer = held })
      gameui.onFrame({ timeDeltaSecs = 0.03 })
      alphas[#alphas + 1] = part("BESPOKE_WINDOW_BACKGROUND").sprite.alpha
    end
    tick(false, true)
    tick(true, inSight)
    tick(true, true)
    tick(false, true)
    gameui.restore()
    alphas[#alphas + 1] = part("BESPOKE_WINDOW_BACKGROUND").sprite.alpha
    return alphas
  end

  it("takes the window's opacity off while it is held, and puts it back as it was", function()
    assert.are.same({ 0.6, 0, 0, 0.6, 1 }, alphasThrough(true))
    assert.are.same({ 0.6, 0, 0, 0.6, 1 }, alphasThrough(false))
  end)

  it("stays as it is while the time waits behind a button, and once the game has closed it", function()
    assert.is_false(bosstimer.stays())
    open()
    assert.is_false(bosstimer.stays())
    part("POSITIVE_BUTTON_LAYER").visibleGlobal = true
    assert.is_true(bosstimer.stays())
    close()
    part("POSITIVE_BUTTON_LAYER").visibleGlobal = false
    assert.is_true(bosstimer.stays())
  end)
end)
