local fake = require("spec/support/fake_ui")
local draw = require("src/ui/draw")
local extraaction = require("src/hud/extraaction")
local extraactionpreview = require("src/options/extraactionpreview")
local gamepart = require("spec/support/gamepart")
local samples = require("spec/support/samples")

-- The first of the 139 pictures of the game's swipe, and the row of the game's table that Kerapac's button has.
local SWIPE = id.Sprite.COMBATV2_COOLDOWN_ANIMATION_0
local ROW = 4382

-- A client with the extra action button on, and the time on it. All it gives of a cooldown is the swipe, one picture
-- after the other: no var changes as one starts. client.press(ticks) uses a button whose cooldown is that long, and
-- client.tick(n) runs n server ticks. client.part is the swipe, client.on the modules, client.row what the var for the
-- button's row holds and client.looks the looks at the game so far. scale is the HUD's, 100% for nil.
local function create(scale)
  local part = gamepart.create({ xyGlobal = { x = 500, y = 300 }, width = 38, height = 38, spriteID = -1 })
  part.byGame(true)
  local client = { part = part, on = { extraAction = true }, row = { value = ROW }, looks = 0 }
  local length, gone = 50, 50
  _G.ui.Interfaces = {
    GetComponent = function(_, interfaceID, staticID)
      client.looks = client.looks + 1
      return interfaceID == 743 and staticID == 9 and part or nil
    end,
  }
  _G.var.VarClient = { TOPLEVEL_V2_EXTRA_ACTION_BUTTON_ID_CLIENT = client.row }
  local button = {
    GetColumnValues = function(_, column)
      return column == 7 and { length } or {}
    end,
  }
  client.button = button
  _G.config = {
    DBRow = {
      FromID = function(row)
        return row == ROW and button or nil
      end,
    },
  }
  local over = fake.component()
  draw.scale(over, scale or 1)
  local time = extraaction.create(over, client.on)
  time.setLook(samples.look())
  local function redraw()
    part.byGame(gone >= length)
    part.spriteID = SWIPE + 138 * gone // length
    time.update()
    time.step(0)
  end
  function client.press(ticks)
    length, gone = ticks, 0
    redraw()
  end
  function client.tick(n)
    for _ = 1, n do
      gone = gone + 1
      time.tick()
      redraw()
    end
  end
  return client, time
end

-- The number shown, or nil.
local function shown()
  local c = fake.find(function(_, d)
    return type(d.content) == "string" and d.content:find("^%d+$")
  end)
  return c and tonumber(c.content)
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
  before_each(fake.reset)

  it("counts down the seconds of a cooldown over the button, and goes as it ends", function()
    local client, time = create()
    client.press(50)
    assert.are.equal(30, shown())
    time.step(0.3)
    assert.are.equal(30, shown())
    client.tick(5)
    assert.are.equal(27, shown())
    client.tick(44)
    assert.are.equal(1, shown())
    client.tick(1)
    assert.is_nil(shown())
    client.press(100)
    assert.are.equal(60, shown())
  end)

  it("never counts up, although each picture of a long swipe stays for more than a tick", function()
    for _, length in ipairs({ 40, 50, 200, 300 }) do
      local client, time = create()
      client.press(length)
      local last = shown()
      assert.are.equal(length * 0.6, last)
      for _ = 1, length - 1 do
        time.step(0.55)
        assert.is_true(shown() <= last)
        last = shown()
        client.tick(1)
        assert.is_true(shown() <= last)
        last = shown()
      end
      assert.are.equal(1, last)
      fake.reset()
    end
  end)

  it("picks up a cooldown that runs already, and one the game starts over", function()
    local client, time = create()
    client.on.extraAction = false
    client.press(50)
    client.tick(20)
    assert.are.same({ true, 0 }, { time.layer.hidden, client.looks })
    client.on.extraAction = true
    client.tick(1)
    assert.are.equal(18, shown())
    client.press(50)
    assert.are.equal(30, shown())
  end)

  it("shows no time while the game hides the button, or once it closes it", function()
    local client, time = create()
    client.press(50)
    client.part.byGame(true)
    time.update()
    time.step(0)
    assert.is_nil(shown())
    client.tick(1)
    assert.are.equal(30, shown())
    client.part.close()
    client.tick(1)
    assert.is_nil(shown())
  end)

  it("shows no time where the client gives no cooldown or the swipe is over, and reads the row as one too", function()
    local client, time = create()
    client.row.value = -1
    client.press(50)
    assert.is_nil(shown())
    client.row.value = client.button
    client.tick(1)
    assert.are.equal(30, shown())
    for _, picture in ipairs({ -1, SWIPE + 138 }) do
      client.part.spriteID = picture
      time.update()
      time.step(0)
      assert.is_nil(shown())
    end
  end)

  it("looks at the game once a tick with no cooldown, and writes nothing while its seconds stay", function()
    local client, time = create()
    client.tick(5)
    assert.are.same({ 5, true }, { client.looks, time.layer.hidden })
    client.press(50)
    time.step(0.1)
    fake.writes = 0
    time.update()
    time.step(0.2)
    assert.are.equal(0, fake.writes)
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
