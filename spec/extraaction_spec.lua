local fake = require("spec/support/fake_ui")
local adapter = require("src/game/adapter")
local draw = require("src/ui/draw")
local extraaction = require("src/hud/extraaction")
local extraactionpreview = require("src/options/extraactionpreview")
local samples = require("spec/support/samples")

local label = samples.label
local START = "TOPLEVEL_V2_EXTRA_ACTION_BUTTON_COOLDOWN_START"
local FINISH = "TOPLEVEL_V2_EXTRA_ACTION_BUTTON_COOLDOWN_END"

-- A client, and the time on the extra action button there. client.at is the box of the game's swipe, { x, y, w, h },
-- nil while it shows none, client.on the modules and client.reads the looks for the swipe so far. client.press(ticks)
-- starts a cooldown of that many server ticks and client.tick(n) runs n of them. scale is the HUD's, 100% for nil.
local function create(scale)
  local client = { at = { 500, 300, 38, 38 }, on = { extraAction = true }, reads = 0 }
  adapter.extraActionBox = function()
    client.reads = client.reads + 1
    if client.at ~= nil then
      return table.unpack(client.at)
    end
  end
  local over = fake.component()
  draw.scale(over, scale or 1)
  local time = extraaction.create(over, client.on)
  time.setLook(samples.look())
  local now, start, finish = 227000, 0, 0
  function client.press(ticks)
    time.onVar(START, start, now)
    time.onVar(FINISH, finish, now + ticks)
    start, finish = now, now + ticks
    time.update()
    time.step(0)
  end
  function client.tick(n)
    for _ = 1, n do
      now = now + 1
      time.tick()
      time.update()
    end
    time.step(0)
  end
  return client, time
end

-- The middle of the shown number content on the screen, its component, which is built after the copies of it that draw
-- its edge, and how many of those show.
local function middle(content)
  local c, copies = nil, -1
  for _, made in ipairs(fake.created) do
    if made.content == content and fake.shown(made) then
      c, copies = made, copies + 1
    end
  end
  local at = fake.place(c)
  return { at.x + c.width / 2, at.y + c.height / 2 }, c, copies
end

describe("extraaction", function()
  local readBox = adapter.extraActionBox
  before_each(fake.reset)
  teardown(function()
    adapter.extraActionBox = readBox
  end)

  it("counts down the seconds of a cooldown over the button, and goes as it ends", function()
    local client, time = create()
    client.press(50)
    assert.is_not_nil(label("30"))
    time.step(0.3)
    assert.is_not_nil(label("30"))
    client.tick(5)
    assert.is_not_nil(label("27"))
    client.tick(44)
    assert.is_not_nil(label("1"))
    client.tick(1)
    assert.is_nil(label("1"))
    client.press(100)
    assert.is_not_nil(label("60"))
  end)

  it("shows no time while the game shows no swipe, with the timer off, or once the game clears the cooldown", function()
    local client, time = create()
    client.press(50)
    local at = client.at
    client.at = nil
    client.tick(1)
    assert.is_nil(label("30"))
    client.at = at
    client.tick(1)
    assert.is_not_nil(label("29"))
    client.on.extraAction = false
    client.tick(1)
    assert.is_true(time.layer.hidden)
    client.on.extraAction = true
    client.tick(1)
    assert.is_false(time.layer.hidden)
    time.onVar(START, 227000, 0)
    client.tick(1)
    assert.is_true(time.layer.hidden)
  end)

  it("looks for no button while no cooldown runs, and writes nothing while its seconds stay", function()
    local client, time = create()
    client.tick(5)
    assert.are.same({ 0, true }, { client.reads, time.layer.hidden })
    client.press(50)
    time.step(0.1)
    fake.writes = 0
    time.update()
    time.step(0.2)
    assert.are.equal(0, fake.writes)
    client.tick(50)
    client.reads = 0
    client.tick(5)
    assert.are.equal(0, client.reads)
  end)

  it("starts out large in the middle of the button at any HUD scale, and takes the place and look picked", function()
    for _, scale in ipairs({ 1, 2 }) do
      fake.reset()
      local client, time = create(scale)
      client.press(50)
      local at, text = middle("30")
      assert.are.same({ 519, 319 }, at)
      assert.are.equal("MUSEO_SANS_24PT_BOLD", text.font)
      local labels = samples.labels({ extraAction = { place = 7, colour = 0xffcc00, size = 12 } })
      time.setLook(samples.look({ labels = labels, edge = "none" }))
      local place = fake.place(text)
      assert.are.same({ 502, 323, 15, 0xffcc00 }, { place.x, place.y, text.height, text.rgb })
      assert.are.equal(4, select(3, middle("30")))
    end
  end)

  it("shows its look on a button in the middle of the preview", function()
    local preview = extraactionpreview.create(fake.component(), {
      w = 344,
      h = 102,
      ctx = {
        hudLook = function()
          return samples.look({ labels = samples.labels({ extraAction = { colour = 0xffcc00 } }) })
        end,
      },
    })
    preview.show()
    local at, text = middle("24")
    assert.are.same({ { 172, 51 }, 0xffcc00 }, { at, text.rgb })
    local picture = fake.find(function(_, d)
      return d.sprite ~= nil
    end)
    assert.are.same({ 153, 32, 38, 38 }, { picture.x, picture.y, picture.width, picture.height })
  end)
end)
