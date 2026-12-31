local fake = require("spec/support/fake_ui")
local bufftimes = require("src/track/bufftimes")
local draw = require("src/ui/draw")
local extraaction = require("src/hud/extraaction")
local extraactionpreview = require("src/options/extraactionpreview")
local gamepart = require("spec/support/gamepart")
local samples = require("spec/support/samples")

-- The first of the 139 pictures of the game's swipe, the pictures of buttons by their cooldown in server ticks, and
-- the icon of the buff Kerapac's gives.
local SWIPE = id.Sprite.COMBATV2_COOLDOWN_ANIMATION_0
local BUTTONS = {
  [50] = id.Sprite.ELDER_DUNGEON_BUTTON_ACTION_JAS_ACTIVE,
  [100] = id.Sprite.EXTRA_ACTION_BUTTON_ELIDINIS,
  [200] = id.Sprite.ELDER_DUNGEON_BUTTON_ACTION_NEX_ACTIVE,
  [300] = id.Sprite.ELDER_DUNGEON_BUTTON_ACTION_HELWYR_HOVER,
}
local WARP_TIME = id.Sprite.ELDER_DUNGEON_ICON_BUFF_ACTION_JAS

-- A client with the extra action button on, and the time on it. All it gives of a cooldown is the swipe, one picture
-- after the other: no var changes as one starts. client.press(ticks) uses a button whose cooldown is that long, and
-- client.tick(n) runs n server ticks. client.box, client.picture and client.swipe are its parts, client.on the modules,
-- client.buff the label of Warp Time on the game's buff bar and client.looks the looks at the game so far. scale is the
-- HUD's, 100% for nil.
local function create(scale)
  local box = gamepart.create({ xyGlobal = { x = 500, y = 300 }, width = 38, height = 38 })
  local picture = gamepart.create({ spriteID = BUTTONS[50] }, box)
  local swipe = gamepart.create({ spriteID = -1 }, box)
  swipe.byGame(true)
  local client = { box = box, picture = picture, swipe = swipe, on = { extraAction = true }, looks = 0 }
  local length, gone = 50, 50
  _G.ui.Interfaces = {
    GetComponent = function(_, interfaceID, staticID)
      client.looks = client.looks + 1
      return interfaceID == 743 and ({ [7] = box, [8] = picture, [9] = swipe })[staticID] or nil
    end,
  }
  local over = fake.component()
  draw.scale(over, scale or 1)
  local buffs = bufftimes.tracker()
  local time = extraaction.create(over, client.on, buffs)
  time.setLook(samples.look())
  local function redraw()
    swipe.byGame(gone >= length)
    swipe.spriteID = SWIPE + 138 * gone // length
    local running = client.buff and { { sprite = WARP_TIME, label = client.buff, slot = 1 } }
    buffs.onTick({ buffs = running or {}, debuffs = {} })
    time.update()
    time.step(0)
  end
  function client.press(ticks)
    length, gone, picture.spriteID = ticks, 0, BUTTONS[ticks]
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
    for _, length in ipairs({ 50, 100, 200, 300 }) do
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

  it("shows the seconds of the buff the button gave, marked as a running buff, then those of the cooldown", function()
    local client, time = create()
    local labels = samples.labels({ extraAction = { colour = 0xffcc00 } })
    time.setLook(samples.look({ labels = labels, runColour = 0x00ccff }))
    -- The colour of the number content, and the box of the border round the button's picture under it, or none.
    local function marks(content)
      local border = fake.find(function(_, d)
        return d.rects ~= nil
      end)
      local at = border and fake.place(border)
      for _, made in ipairs(border and fake.created or {}) do
        assert.is_true(made == border or made.content ~= content)
        if made == border then
          break
        end
      end
      return { select(2, middle(content)).rgb, at and { at.x, at.y, border.width, border.height } or "none" }
    end
    client.buff = "10"
    client.tick(1)
    assert.are.equal(10, shown())
    assert.are.same({ 0x00ccff, { 500, 300, 38, 38 } }, marks("10"))
    client.buff = "9"
    client.tick(1)
    assert.are.equal(9, shown())
    time.setLook(samples.look({ labels = labels, runColour = 0xff00ff }))
    assert.are.equal(0xff00ff, marks("9")[1])
    client.buff = nil
    client.press(50)
    assert.are.equal(30, shown())
    assert.are.same({ 0xffcc00, "none" }, marks("30"))
  end)

  it("shows no time while the game hides the button, or once it closes it, also with its buff running", function()
    local client = create()
    client.buff = "10"
    client.tick(1)
    client.box.byGame(true)
    client.tick(1)
    assert.is_nil(shown())
    client.box.byGame(false)
    client.buff = nil
    client.press(50)
    client.box.byGame(true)
    client.tick(1)
    assert.is_nil(shown())
    client.box.byGame(false)
    client.tick(1)
    assert.are.equal(29, shown())
    client.box.close()
    client.tick(1)
    assert.is_nil(shown())
  end)

  it("shows no time for a button it does not know, or once the swipe is over", function()
    local client, time = create()
    client.press(50)
    -- What the client gives of the button's picture and swipe, and the seconds shown.
    local function read(picture, swipe)
      client.picture.spriteID, client.swipe.spriteID = picture, swipe
      time.update()
      time.step(0)
      return shown()
    end
    assert.is_nil(read(id.Sprite.EXTRA_ACTION_BUTTON_ELIDINIS + 1, SWIPE))
    assert.are.equal(30, read(id.Sprite.ELDER_DUNGEON_BUTTON_ACTION_JAS_HOVER, SWIPE))
    assert.is_nil(read(BUTTONS[50], -1))
    assert.is_nil(read(BUTTONS[50], SWIPE + 138))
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

  it("puts the number beside the button on the side picked, its border staying round the button", function()
    local client, time = create()
    client.buff = "8"
    client.press(50)
    -- By place, how far the middle of the number's box is from that of the button, across and down.
    for place, away in pairs({ [2] = { 0, -1 }, [8] = { 0, 1 }, [4] = { -1, 0 }, [6] = { 1, 0 } }) do
      local labels = samples.labels({ extraAction = { outside = true, place = place, size = 14 } })
      time.setLook(samples.look({ labels = labels }))
      local at, text = middle("8")
      local gap = away[1] ~= 0 and math.abs(at[1] - 519) - text.width / 2 or math.abs(at[2] - 319) - text.height / 2
      assert.are.same({ away[1] * (at[1] - 519) >= 0, away[2] * (at[2] - 319) >= 0 }, { true, true })
      assert.are.equal(19 + 2, gap, "place " .. place)
    end
    local border = fake.find(function(_, d)
      return d.rects ~= nil
    end)
    assert.are.same({ x = 500, y = 300 }, fake.place(border))
  end)

  it("draws at the size set in the HUD's font, or in Noto Sans where that has none so large", function()
    local client, time = create()
    client.press(50)
    local text = select(2, middle("30"))
    -- The font the number draws in with the HUD's font from family, at size points.
    local function font(family, size)
      local labels = samples.labels({ extraAction = { size = size } })
      time.setLook(samples.look({ labels = labels, font = family }))
      return text.font
    end
    assert.are.equal("NOTOSANS_BOLD_24", font("verdana", 24))
    assert.are.equal("VERDANA_13PT_BOLD", font("verdana", 13))
    assert.are.equal("MUSEO_SANS_24PT_BOLD", font("museo", 24))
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
