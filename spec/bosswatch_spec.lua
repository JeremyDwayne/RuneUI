_G.id = require("spec/support/names").id
require("spec/support/globals")
local bossbar = require("src/game/bossbar")
local bosstimer = require("src/game/bosstimer")
local bosswatch = require("src/hud/bosswatch")
local samplefight = require("src/track/samplefight")

local WHITE, RED = 0xffffff, 0xc80000

describe("bosswatch", function()
  local kept = { bar = bossbar.read, timer = bosstimer.read }
  local bar, timer, count, drawn, updates, labels, state, watch

  before_each(function()
    bar, timer, count, drawn, updates = nil, nil, 0, nil, 0
    function bossbar.read()
      return bar
    end
    function bosstimer.read()
      count = count + 1
      return timer
    end
    local frame = {}
    function frame.update(model)
      drawn, updates = model, updates + 1
      return false
    end
    labels, state = { bossTimer = { on = true } }, { sample = false }
    local saved = {
      appearance = function()
        return { bossLifepoints = "short", labels = labels }
      end,
    }
    watch = bosswatch.create({ saved = saved, on = { bossFrame = true }, elements = { boss = frame }, state = state })
  end)

  after_each(function()
    bossbar.read, bosstimer.read = kept.bar, kept.timer
  end)

  -- Runs a server tick and the 30 logic ticks after it, with between(tick) before each, and returns how often the timer
  -- was read in it.
  local function serverTick(between)
    local before = count
    watch.update()
    for tick = 1, 30 do
      if between then
        between(tick)
      end
      watch.step(tick)
    end
    return count - before
  end

  it("draws each second of the timer within 0.2 s of the game, and nothing while it reads the same", function()
    timer = { text = "00:59", rgb = WHITE }
    serverTick()
    assert.are.equal(1, updates)
    serverTick(function(tick)
      if tick == 12 then
        timer = { text = "01:00", rgb = RED }
      elseif tick == 20 then
        assert.are.equal("00:59", drawn.timer.text)
      elseif tick == 21 then
        assert.are.same({ text = "01:00", rgb = RED }, drawn.timer)
      end
    end)
    assert.are.equal(3, updates)
  end)

  it("keeps the timer up once the boss is dead, until the game takes its own away", function()
    bar, timer = samplefight.BOSS, { text = "01:24", rgb = WHITE }
    serverTick()
    assert.are.same({ true, "Nex", "Nex" }, { state.hasBoss, drawn.main.name, watch.model.name })
    bar = nil
    serverTick()
    assert.are.same({ true, false, "01:24" }, { state.hasBoss, drawn.hidden, drawn.timer.text })
    assert.is_nil(watch.model)
    serverTick(function(tick)
      timer = tick < 5 and timer or nil
    end)
    assert.are.same({ true, false }, { drawn.hidden, state.hasBoss })
  end)

  it("shows a time in the sample fight without reading the game's", function()
    state.sample = true
    assert.are.equal(0, serverTick())
    assert.are.equal(samplefight.BOSS_TIMER, drawn.timer)
  end)

  it("reads the timer once a server tick while there is none, and never while its text is off", function()
    assert.are.equal(1, serverTick())
    labels.bossTimer.on = false
    timer = { text = "01:24", rgb = WHITE }
    assert.are.equal(0, serverTick())
    assert.is_true(drawn.hidden)
  end)
end)
