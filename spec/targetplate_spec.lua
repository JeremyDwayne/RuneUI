local fake = require("spec/support/fake_ui")
local draw = require("src/ui/draw")
local fakeStore = require("spec/support/fake_store")
local labels = require("src/settings/labels")
local outerborder = require("src/settings/outerborder")
local samples = require("spec/support/samples")
local settings = require("src/settings/settings")
local style = require("src/settings/style")
local targetplate = require("src/hud/targetplate")
local tileborder = require("src/settings/tileborder")
local tileicon = require("src/settings/tileicon")

local label = samples.label

local function target(changes)
  local model = { hidden = false, id = 7, name = "Aviansie", fill = 0.62, percent = "62%" }
  for field, value in pairs(changes or {}) do
    model[field] = value
  end
  return model
end

-- A nameplate with the middle of the game's panel's foot at client.at, { x, y }, docked to the target while
-- client.docked, over client.on and client.hides, counting reads of that place. client.covered is the name left out of
-- the names over heads, client.head where that name goes, { x, y }, nil for no such NPC in view, and client.dying
-- its ticks left while it dies. The game window is 1000 by 800. scale is the HUD's, 100% for nil.
local function create(scale)
  local client = { at = { 500, 300 }, docked = true, reads = 0 }
  client.on, client.hides = { targetPlate = true, enemyNames = true }, { targetPanel = true }
  client.saved = settings.load(fakeStore())
  local root = fake.component()
  root.width, root.height = 1000, 800
  draw.scale(root, scale or 1)
  local plate = targetplate.create(root, {
    saved = client.saved,
    on = client.on,
    hides = client.hides,
    info = function()
      return {}
    end,
    place = function()
      client.reads = client.reads + 1
      if client.at ~= nil then
        return client.at[1] - 100, client.at[2] - 67, 200, 67, client.docked
      end
    end,
    standIn = function(name, _, _, cover)
      client.covered = cover ~= "none" and name or nil
      if name ~= nil and client.head ~= nil then
        return client.head[1], client.head[2], client.dying
      end
    end,
  })
  return plate, client
end

describe("targetplate", function()
  before_each(fake.reset)

  it("shows the name at the left and the health left at the right of a bar whose foot is the panel's", function()
    local plate, client = create()
    plate.update(target())
    plate.follow()
    local name, health = label("Aviansie"), label("62%")
    assert.are.same(
      { ui.AlignMode.TOPLEFT, ui.AlignMode.BOTTOMRIGHT },
      { name.alignHorizontal, health.alignHorizontal }
    )
    local box = name.parent
    assert.are.same({ 400, 300 }, { box.x, box.y + box.height })
    client.at = { 520, 290 }
    plate.follow()
    assert.are.same({ 420, 290 }, { box.x, box.y + box.height })
    assert.are.equal("Aviansie", client.covered)
  end)

  it("wears the texture Global settings give every bar", function()
    local plate = create()
    plate.setLook(samples.look({ barTexture = "worn" }))
    plate.update(target())
    plate.follow()
    local canvas = fake.find(function(c, d)
      return d.painted ~= nil and d.painted[1]:match("^AddSprite") and fake.shown(c)
    end)
    assert.is_not_nil(canvas)
  end)

  it("fills in colours of its own, which can change with the health left, and not in the target frame's", function()
    local plate = create()
    local changes = { texture = "flat", targetColour = "gold", targetPlateColour = "blue" }
    changes.targetHealthColour = samples.byHealth({ { 100, "gold" } })
    -- Whether the bar is filled in rgb.
    local function filled(rgb)
      plate.setLook(samples.look(changes))
      plate.update(target())
      plate.follow()
      return fake.find(function(c, d)
        return d.fill and d.rgb == rgb and fake.shown(c)
      end) ~= nil
    end
    local gold, blue, red = 0xf2c66d, 0x3a8dde, 0xc8281c
    assert.are.same({ true, false }, { filled(blue), filled(gold) })
    changes.targetPlateHealthColour = samples.byHealth({ { 100, "blue" }, { 62, "red" } })
    assert.are.same({ true, false }, { filled(red), filled(blue) })
  end)

  it("comes down to where the target's name goes when the panel is over that, and stays in the game window", function()
    local plate, client = create()
    plate.update(target())
    -- Where the middle of the bar's foot is, with the panel's at x, y.
    local function footAt(x, y)
      client.at = { x, y }
      plate.follow()
      local box = label("Aviansie").parent
      return { box.x + box.width / 2, box.y + box.height }
    end
    client.head = { 500, 280 }
    assert.are.same({ 505, 300 }, footAt(505, 300))
    -- The game keeps its panel in the window, so one far over a large boss ends at the window's top.
    client.head = { 440, 520 }
    assert.are.same({ 440, 520 }, footAt(180, 67))
    client.head = { -40, 900 }
    assert.are.same({ 100, 800 }, footAt(100, 67))
    client.head = { 1040, 520 }
    assert.are.same({ 900, 520 }, footAt(900, 67))
  end)

  it("keeps the middle of the bar's foot on the panel's at any HUD scale", function()
    for _, scale in ipairs({ 0.5, 1.5, 2 }) do
      local plate = create(scale)
      plate.update(target())
      plate.follow()
      local box = label("Aviansie").parent
      assert.are.same({ 200 * scale, 500, 300 }, { box.width, box.x + box.width / 2, box.y + box.height })
      fake.reset()
    end
  end)

  it(
    "runs the debuffs from the chosen end or side of the bar, always as icons, with each new row further from it",
    function()
      local plate, client = create()
      local models = {}
      for i, sprite in ipairs({ 30098, 30212, 30100 }) do
        models[i] = { sprite = sprite, text = "9", left = 9, fill = 1 }
      end
      client.saved.setAppearance("targetPlatePer", 2)
      -- Where each icon's top left is, 2 px out from its picture for its border and ring, two to a row, with the bar
      -- 200 by 22 and the middle of its foot at 500, 300 while the panel is docked.
      local function icons(side, align)
        client.saved.setAppearance("targetPlateSide", side)
        client.saved.setAppearance("targetPlateAlign", align or "left")
        plate.setLook(style.look(client.saved.appearance()))
        plate.update(target())
        plate.debuffs(models)
        plate.follow()
        local out = {}
        for i, model in ipairs(models) do
          -- The layer that clips the icon.
          local clip = fake.find(function(_, d)
            return d.sprite == model.sprite
          end).parent
          out[i] = { clip.parent.x + clip.x - 2, clip.parent.y + clip.y - 2 }
        end
        return out
      end
      assert.are.same({ { 400, 245 }, { 432, 245 }, { 400, 213 } }, icons("top", "left"))
      assert.are.same({ { 469, 245 }, { 501, 245 }, { 485, 213 } }, icons("top", "center"))
      assert.are.same({ { 570, 245 }, { 538, 245 }, { 570, 213 } }, icons("top", "right"))
      assert.are.same({ { 400, 303 }, { 432, 303 }, { 400, 335 } }, icons("bottom", "left"))
      assert.are.same({ { 469, 303 }, { 501, 303 }, { 485, 335 } }, icons("bottom", "center"))
      assert.are.same({ { 570, 303 }, { 538, 303 }, { 570, 335 } }, icons("bottom", "right"))
      -- Beside the bar they run away from it, the first row level with it and the next over that.
      assert.are.same({ { 367, 274 }, { 335, 274 }, { 367, 242 } }, icons("left"))
      assert.are.same({ { 603, 274 }, { 635, 274 }, { 603, 242 } }, icons("right"))
      -- An undocked panel's padlock is at 400, 233, with the bar beside it.
      client.docked = false
      assert.are.same({ 367, 226 }, icons("left")[1])
      assert.are.same({ 621, 226 }, icons("right")[1])
      client.docked = true
      -- Their own size, whatever the row's is.
      client.saved.setAppearance("targetPlateIcon", 20)
      client.saved.setAppearance("targetDebuffsIcon", 50)
      assert.are.same({ { 400, 303 }, { 422, 303 }, { 400, 325 } }, icons("bottom", "left"))
      client.saved.setAppearance("targetPlateIconGap", 6)
      assert.are.same({ { 400, 303 }, { 426, 303 }, { 400, 329 } }, icons("bottom", "left"))
      -- A border outside the icons keeps clear of the bar.
      client.saved.setAppearance("targetPlateIconBorder", tileborder.new(0xffffff, 4, true))
      assert.is_true(icons("bottom", "left")[1][2] >= 300 + 4)
    end
  )

  it("shows only while RuneUI hides the panel, the panel shows and there is a target", function()
    local plate, client = create()
    local function shown(model)
      plate.update(model or target())
      plate.follow()
      return label("Aviansie") ~= nil
    end
    assert.is_true(shown())
    client.at = nil
    assert.are.same({ false, nil }, { shown(), client.covered })
    client.at = { 500, 300 }
    client.hides.targetPanel = false
    assert.is_false(shown())
    client.hides.targetPanel, client.on.targetPlate = true, false
    assert.is_false(shown())
    client.on.targetPlate = true
    local reads = client.reads
    assert.is_false(shown({ hidden = true }))
    assert.are.equal(reads, client.reads)
    assert.is_true(shown())
  end)

  it("goes while its target dies, and comes back to one that lives", function()
    local plate, client = create()
    client.head = { 500, 280 }
    plate.update(target())
    local hidden = {}
    for i, dying in ipairs({ false, 10, false }) do
      client.dying = dying or nil
      plate.follow()
      hidden[i] = plate.layer.hidden
    end
    assert.are.same({ false, true, false }, hidden)
  end)

  it("shows beside the padlock of an undocked panel, leaving the name over the target's head", function()
    local plate, client = create()
    client.docked = false
    plate.update(target())
    plate.follow()
    local bar = label("Aviansie").parent
    -- The padlock is 16 px square at the panel's corner, at 400, 233.
    assert.are.same({ 418, 241 }, { bar.x, bar.y + bar.height // 2 })
    assert.is_nil(client.covered)
    -- It keeps clear of the padlock at the game window's edge too.
    client.at = { 950, 300 }
    plate.follow()
    assert.are.equal(868, bar.x)
    client.at, client.docked = { 500, 300 }, true
    plate.follow()
    assert.are.same({ 400, 300, "Aviansie" }, { bar.x, bar.y + bar.height, client.covered })
  end)

  it("leaves the target's own name to the game's panel while that shows over it", function()
    local plate, client = create()
    client.hides.targetPanel = false
    plate.update(target())
    plate.follow()
    assert.are.same({ "Aviansie", nil }, { client.covered, label("Aviansie") })
    client.docked = false
    plate.follow()
    assert.is_nil(client.covered)
    client.docked, client.hides.targetPanel, client.on.targetPlate = true, true, false
    plate.update(target())
    plate.follow()
    assert.is_nil(client.covered)
  end)

  it(
    "names a boss as the names over heads do, by its short name where its own does not fit, and cuts others",
    function()
      local plate, client = create()
      plate.update(target({ name = "Kerapac, the bound" }))
      plate.follow()
      assert.is_truthy(label("Kerapac"))
      assert.are.equal("Kerapac, the bound", client.covered)
      client.saved.setAppearance("shortBossNames", false)
      plate.setLook(style.look(client.saved.appearance()))
      plate.update(target({ name = "Kerapac, the bound" }))
      assert.is_truthy(label("Kerapac, the bound"))
      plate.update(target({ name = "Rasial, the First Necromancer" }))
      assert.is_truthy(label("Rasial"))
      plate.update(target({ name = "Wandering warden of the Wilderness" }))
      assert.is_nil(label("Wandering warden of the Wilderness"))
      assert.is_truthy(fake.find(function(_, d)
        return type(d.content) == "string" and d.content:find("^Wandering w") ~= nil
      end))
    end
  )

  it("leaves the percent room for 100% at every text size, and the name what is left", function()
    local plate = create()
    for size, room in pairs({ [13] = 42, [19] = 61 }) do
      plate.setLook(samples.look({ targetPlateTextSize = size }))
      plate.update(target({ percent = "100%" }))
      plate.follow()
      local name, health = label("Aviansie"), label("100%")
      assert.are.equal(room, health.width)
      assert.is_true(name.x + name.width <= health.x)
    end
  end)

  it("writes the health in the format chosen, leaving a name that no longer fits beside it cut", function()
    local plate, client = create()
    local model = target({ name = "Spiritual warrior", lifepoints = 12242, max = 15695 })
    for format, text in pairs({ percent = "62%", amount = "12.2K", short = "12.2K | 62%", max = "12.2K / 15.6K" }) do
      client.saved.setAppearance("targetPlateHealth", format)
      plate.setLook(style.look(client.saved.appearance()))
      plate.update(model)
      plate.follow()
      local health = label(text)
      assert.is_truthy(health, format)
      local name = fake.find(function(_, d)
        return type(d.content) == "string" and d.content:find("^Spirit") ~= nil
      end)
      assert.are.equal(format == "percent" or format == "amount", name.content == "Spiritual warrior", format)
      assert.is_true(name.x + name.width <= health.x, format)
    end
  end)

  it("draws the debuffs by settings of its own, with the texts outside them clear of the bar", function()
    local plate, client = create()
    local models = { { sprite = 30098, text = "9", stacks = "4", left = 9, fill = 1 } }
    -- The top and foot of the text reading content, from the top of the bar, which is 22 tall.
    local function text(content)
      plate.setLook(style.look(client.saved.appearance()))
      plate.update(target())
      plate.debuffs(models)
      plate.follow()
      local c = label(content)
      local y = fake.place(c).y - 278
      return { y, y + c.height }
    end
    assert.is_true(text("9")[2] <= 0)
    for side, place in pairs({ top = 8, bottom = 2 }) do
      client.saved.setAppearance("targetPlateSide", side)
      client.saved.setElementLabel("targetPlateTime", "outside", true)
      client.saved.setElementLabel("targetPlateTime", "place", place)
      client.saved.setElementLabel("targetPlateTime", "size", 14)
      local time = text("9")
      assert.is_true(side == "top" and time[2] <= 0 or side == "bottom" and time[1] >= 22, side)
      assert.are.equal(16, time[2] - time[1])
    end
    assert.is_truthy(label("4"))
    client.saved.setElementLabel("targetPlateStacks", "on", false)
    text("9")
    assert.is_nil(label("4"))
  end)

  it("keeps the icons where they are as a debuff with a text of its own outside comes and goes", function()
    local plate, client = create()
    local time = tileicon.BUFF_LABELS[1]
    client.saved.setBuffIconLabel(30099, time.id, labels.setting({ outside = true, place = 8 }, time.default))
    plate.setLook(style.look(client.saved.appearance()))
    plate.update(target())
    local function top(models)
      plate.debuffs(models)
      plate.follow()
      return fake.place(fake.find(function(c, d)
        return d.sprite == 30098 and fake.shown(c)
      end)).y
    end
    local one, two =
      { sprite = 30098, text = "9", left = 9, fill = 1 }, { sprite = 30099, text = "8", left = 8, fill = 1 }
    assert.are.equal(top({ one }), top({ one, two }))
  end)

  it("shows a debuff's own name by its own settings, also where the Target debuffs bar has that alone on", function()
    local plate, client = create()
    local own = labels.setting({ on = true, size = 20 }, tileicon.BUFF_LABELS[3].default)
    client.saved.setBuffIcon(30098, "text", "Vuln")
    client.saved.setBuffIconLabel(30098, "Name", own)
    local function named(on)
      client.saved.setElementLabel("targetPlateName", "on", on)
      client.saved.setElementLabel("targetPlateName", "outside", true)
      plate.setLook(style.look(client.saved.appearance()))
      plate.update(target())
      plate.debuffs({ { sprite = 30098, text = "9", left = 9, fill = 1 } })
      plate.follow()
      return label("Vuln")
    end
    assert.is_nil(named(false))
    assert.is_true(named(true).height < 20)
  end)

  it("marks a debuff running out by settings of its own, its flash ending", function()
    local plate, client = create()
    client.saved.setAppearance("targetPlateIconAlertBorder", tileborder.new(0x5fd3ff, 3, false))
    client.saved.setAppearance("targetPlateIconAlertFlash", 0x3a8dde)
    plate.setLook(style.look(client.saved.appearance()))
    plate.update(target())
    plate.follow()
    plate.debuffs({ { sprite = 30098, text = "12", left = 12, fill = 1, highlight = false } })
    plate.debuffs({ { sprite = 30098, text = "2", left = 2, fill = 0.1, highlight = true } })
    local flash = fake.find(function(_, d)
      return d.fill and d.rgb == 0x3a8dde
    end)
    assert.is_not_nil(flash)
    local edge = fake.find(function(c, d)
      return d.rects and d.rects[1] and d.rects[1].rgba >> 8 == 0x5fd3ff and fake.shown(c)
    end)
    assert.are.equal(3, edge.rects[1].h)
    plate.step(0.5, 0.5)
    assert.is_false(fake.shown(flash))
  end)

  it("has the border Global settings has until it has its own", function()
    local plate, client = create()
    -- The colour of the line its fill starts after, and how far in that is.
    local function border(field, value)
      client.saved.setAppearance(field, value)
      plate.setLook(style.look(client.saved.appearance()))
      plate.update(target())
      plate.follow()
      local canvas = fake.find(function(c, d)
        return d.rects ~= nil and d.width == targetplate.W and fake.shown(c)
      end)
      return canvas.rects[#canvas.rects].rgba >> 8
    end
    assert.are.equal(0x3a8dde, border("hudBorder", tileborder.new(0x3a8dde, 2, false)))
    assert.are.equal(0xffffff, border("targetPlateBorder", tileborder.new(0xffffff, 4, false, true)))
  end)

  it("keeps its icons clear of an outer border, which goes round the bar", function()
    local plate, client = create()
    client.saved.setAppearance("targetPlateSide", "bottom")
    -- How far under the bar its icons start, and how far its border goes past it on the left, nil for none.
    local function past(border)
      client.saved.setAppearance("targetPlateBorder", border)
      plate.setLook(style.look(client.saved.appearance()))
      plate.update(target())
      plate.debuffs({ { sprite = 30098, text = "12", left = 12, fill = 1 } }, client.saved.buffTimers("targetDebuffs"))
      plate.follow()
      local bar, icons = label("Aviansie").parent, label("12").parent
      local corner = fake.find(function(c, d)
        return d.sprite == id.Sprite.RS3_LEGACY_MAIN_MODAL_TOP_CORNER and fake.shown(c)
      end)
      return fake.place(icons).y - bar.y - bar.height, corner and bar.x - fake.place(corner).x
    end
    local plain = past(tileborder.HUD.square)
    local reach = outerborder.reach(tileborder.OUTER.stone).side
    assert.are.same({ plain + reach, reach }, { past(tileborder.OUTER.stone) })
    assert.are.same({ plain }, { past(tileborder.HUD.square) })
  end)

  it("writes nothing on a steady tick and frame", function()
    local plate = create()
    local models = { { sprite = 30098, text = "12", left = 12, fill = 1 } }
    local function tick()
      plate.update(target())
      plate.debuffs(models)
      plate.step(0.02, 0.02)
      plate.follow()
    end
    tick()
    fake.writes = 0
    tick()
    assert.are.equal(0, fake.writes)
  end)
end)
