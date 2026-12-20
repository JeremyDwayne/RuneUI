local fake = require("spec/support/fake_ui")
local fakeStore = require("spec/support/fake_store")
local samples = require("spec/support/samples")
local savedgroups = require("src/savedgroups")
local settings = require("src/settings")
local view = require("src/view")

local readyTiles = samples.readyTiles
local group = samples.group
local look = samples.look
local label = samples.label
local setLook = view.setLook

-- Every HUD element on one root, with the built-in groups at their default display settings.
local function hud()
  local root = fake.component()
  local tooltip = view.tooltip(root)
  local elements = {
    player = view.playerFrame(root),
    target = view.targetFrame(root),
    resource = view.resourceBar(root),
    castbar = view.castBar(root),
  }
  for _, default in ipairs(savedgroups.GROUPS) do
    elements[default.name] = group(default.size, default.perRow, default.grow, root, tooltip)
  end
  return elements
end

-- Every HUD element and a combat buffs row, each showing text, styled with the default look. Returns them and
-- a tick that redraws each from the same models.
local function shownHud()
  local elements = hud()
  elements.combatBuffs = samples.auraRow()
  setLook(elements, look())
  local tiles = readyTiles(3)
  tiles[1].keybind = "V"
  tiles[2].remaining = 7.2
  tiles[2].ready = false
  local function tick()
    elements.player.update({
      hidden = false,
      name = "Jeremy",
      valueText = "13.1K | 78%",
      fill = 0.78,
      prayerText = "960",
      prayerFill = 0.9,
    })
    elements.target.update({ hidden = false, name = "Aviansie", valueText = "6,800 | 58%", fill = 0.58 })
    elements.resource.update({ hidden = false, fill = 0.8, text = "80%", markers = {}, spenders = {} })
    elements.castbar.update(samples.asphyxiate())
    elements.major.update(tiles, 0)
    elements.combatBuffs.update(samples.incite(10), false)
  end
  tick()
  return elements, tick
end

-- Shown components reading content.
local function shownWith(content)
  local n = 0
  for _, c in ipairs(fake.created) do
    if c.content == content and fake.shown(c) then
      n = n + 1
    end
  end
  return n
end

describe("view", function()
  before_each(fake.reset)

  it("turns the adrenaline bar's strip toward the nearest cooldown group, keeping anchors flush", function()
    local bar = view.resourceBar(fake.component())
    bar.update({ hidden = false, fill = 0.6, text = "60%", markers = {}, spenders = {} })
    local rotation = group(36)
    rotation.update(readyTiles(5))
    local elements = { resource = bar, rotation = rotation }
    local track = samples.strip(bar)
    local function at(x, y)
      return { x = x, y = y, anchorX = 0.5, anchorY = 1 }
    end
    view.arrange(elements, { rotation = at(-100, -400), resource = at(-139, -300) }, {})
    assert.are.equal(bar.bounds.y + 2, track.y)
    view.arrange(elements, { rotation = at(-100, -200), resource = at(-139, -300) }, {})
    assert.are.equal(bar.bounds.y + bar.bounds.h - 7, track.y)
    view.arrange(elements, { rotation = at(-100, -400), resource = at(-139, -300) }, {})
    local anchor = { target = "rotation", side = "top", align = "center", gap = 0, offset = 0 }
    view.arrange(elements, { rotation = at(-100, -400) }, { resource = anchor })
    assert.are.equal(bar.bounds.y + bar.bounds.h - 7, track.y)
    local barBottom = bar.layer.y + bar.bounds.y + bar.bounds.h
    assert.are.equal(rotation.layer.y + rotation.bounds.y, barBottom)
  end)

  it("keeps the adrenaline bar still when arranged again between a group above it and one as near below", function()
    local bar = view.resourceBar(fake.component())
    bar.update({ hidden = false, fill = 0.6, text = "60%", markers = {}, spenders = {} })
    local rotation, utility = group(36), group(36)
    rotation.update(readyTiles(5))
    utility.update(readyTiles(5))
    local elements = { resource = bar, rotation = rotation, utility = utility }
    local function at(x, y)
      return { x = x, y = y, anchorX = 0.5, anchorY = 1 }
    end
    local positions = { rotation = at(-100, -400), utility = at(-100, -340) }
    local anchors = { resource = { target = "rotation", side = "bottom", align = "center", gap = 0, offset = 0 } }
    view.arrange(elements, positions, anchors)
    local y = bar.layer.y
    fake.writes = 0
    view.arrange(elements, positions, anchors)
    assert.are.equal(y, bar.layer.y)
    assert.are.equal(0, fake.writes)
  end)

  it("moves anchored frames on the tick the rotation group gains a tile, and makes no writes when steady", function()
    local elements = hud()
    local saved = settings.load(fakeStore())
    local function tick(count)
      local moved = elements.rotation.update(readyTiles(count))
      if moved then
        view.arrange(elements, saved.positions(), saved.anchors())
      end
    end
    view.arrange(elements, saved.positions(), saved.anchors())
    tick(4)
    local x = elements.player.layer.x
    tick(5)
    assert.are.equal(x - 24, elements.player.layer.x)
    fake.writes = 0
    tick(5)
    assert.are.equal(0, fake.writes)
  end)

  it("writes each HUD label's font once when the font changes, and nothing else", function()
    local elements = shownHud()
    fake.writes = 0
    setLook(elements, look({ font = "noto" }))
    local changed = 0
    for _, c in ipairs(fake.created) do
      local font = c.font
      if font == "NOTOSANS_BOLD_13" or font == "NOTOSANS_BOLD_15" or font == "NOTOSANS_BOLD_17" then
        changed = changed + 1
      end
    end
    assert.are.equal(changed, fake.writes)
    assert.are.equal("NOTOSANS_BOLD_13", label("Jeremy").font)
    assert.are.equal("NOTOSANS_BOLD_15", label("8").font)
  end)

  it("shows four outline copies under each label while Outline is on, or the native outline font", function()
    local elements = shownHud()
    setLook(elements, look({ edge = "outline" }))
    assert.are.same({ 5, 5, 5 }, { shownWith("Jeremy"), shownWith("V"), shownWith("10") })
    setLook(elements, look({ edge = "none" }))
    assert.are.same({ 1, 1, 1 }, { shownWith("Jeremy"), shownWith("V"), shownWith("10") })
    setLook(elements, look({ edge = "outline", font = "noto" }))
    assert.are.equal(1, shownWith("Jeremy"))
    assert.are.equal("NOTO_SANS_13PT_BOLD_OUTLINE", label("Jeremy").font)
  end)

  it("makes no writes on a steady tick with Outline on", function()
    local elements, tick = shownHud()
    local outlined = look({ edge = "outlineShadow" })
    setLook(elements, outlined)
    tick()
    fake.writes = 0
    setLook(elements, outlined)
    tick()
    assert.are.equal(0, fake.writes)
  end)

  it("grows the adrenaline bar's bounds by its spender rows below or above it, or the player frame's", function()
    local elements = shownHud()
    local bar = elements.resource
    local player = elements.player
    local spenders =
      { { key = "souls", count = 1, max = 3, gold = 0 }, { key = "necrosis", count = 4, max = 12, gold = 0 } }
    local model = { hidden = false, fill = 0.4, text = "40%", markers = {}, spenders = spenders }
    local function boxes()
      return { bar.bounds.y, bar.bounds.h, player.bounds.h }
    end
    local barY = bar.bounds.y
    local barH = bar.bounds.h
    assert.is_true(bar.update(model))
    player.showSpenders(spenders)
    assert.are.same({ barY, barH + 20, 45 }, boxes())
    setLook(elements, look({ spenders = "above" }))
    assert.are.same({ barY - 20, barH + 20, 45 }, boxes())
    setLook(elements, look({ spenders = "player" }))
    assert.are.same({ barY, barH, 65 }, boxes())
    fake.writes = 0
    assert.are.same({ false, false }, { bar.update(model), player.showSpenders(spenders) })
    assert.are.equal(0, fake.writes)
  end)
end)

-- A src/fights model of a fight on Vorago, 130 s in with 1.6M dealt and count abilities cast, 2 unless given.
local function fightModel(count, changes)
  local model = {
    name = "Vorago",
    active = true,
    ticks = 217,
    damage = 1600000,
    dps = 12289,
    dpm = 737327,
    casts = 3,
    abilities = {
      { key = "RANGED_GREATER_RICOCHET", name = "Greater Ricochet", icon = 14670, casts = 20 },
      { key = "RANGED_GALESHOT", name = "Galeshot", casts = 19 },
    },
  }
  for i = 3, count or 2 do
    model.abilities[i] = { key = "ABILITY_" .. i, name = "Ability " .. i, casts = 21 - i }
  end
  for key, value in pairs(changes or {}) do
    model[key] = value
  end
  return model
end

-- The damage meter's settings as saved by default, turned on, with changes.
local function meterSettings(changes)
  local shown = { meter = true, meterRate = "dps", meterAbilities = true, meterWidth = 272, meterRows = 5 }
  for key, value in pairs(changes or {}) do
    shown[key] = value
  end
  return shown
end

-- The text every shown canvas under layer holds, in the order drawn.
local function canvasTexts(layer)
  local texts = {}
  for _, c in ipairs(fake.created) do
    if c.parent == layer and fake.shown(c) then
      for _, t in ipairs(c.texts or {}) do
        texts[#texts + 1] = t.text
      end
    end
  end
  return texts
end

-- The shown label on meter reading content, or nil.
local function meterLabel(meter, content)
  return fake.find(function(_, d)
    return d.parent == meter.layer and d.content == content
  end)
end

-- The meter's hit areas taking hook, shown or not: its edge, then its corner, on its layer, and far, on root.
local function meterHits(meter, root, hook)
  local hits = {}
  for _, c in ipairs(fake.created) do
    if (c.parent == meter.layer or c.parent == root) and c ~= meter.layer and fake.hasHook(c, hook) then
      hits[#hits + 1] = c
    end
  end
  return hits
end

describe("view.meter", function()
  it("stays hidden and out of edit mode while it is off", function()
    local meter = view.meter(fake.component())
    meter.update(meterSettings({ meter = false }), fightModel(), true)
    assert.is_false(fake.shown(meter.layer))
    assert.is_false(meter.inUse)
  end)

  it("hides while it is put away and stays in use", function()
    local meter = view.meter(fake.component())
    meter.update(meterSettings(), fightModel(), true)
    meter.setAway(true)
    assert.are.same({ false, true }, { fake.shown(meter.layer), meter.inUse })
    meter.update(meterSettings(), fightModel(2, { ticks = 218 }), true)
    assert.is_false(fake.shown(meter.layer))
    meter.setAway(false)
    assert.is_true(fake.shown(meter.layer))
  end)

  it("says no fight has run yet, at the size of five ability rows", function()
    local meter = view.meter(fake.component())
    assert.is_true(meter.update(meterSettings(), nil, true))
    assert.is_truthy(meterLabel(meter, "Damage meter"))
    assert.is_truthy(meterLabel(meter, "No fight yet"))
    assert.are.same({ 272, 171 }, { meter.bounds.w, meter.bounds.h })
  end)

  it("shows a fight's name, time, rate, total and abilities without changing size", function()
    local meter = view.meter(fake.component())
    meter.update(meterSettings(), nil, true)
    assert.is_false(meter.update(meterSettings(), fightModel(), true))
    assert.is_truthy(meterLabel(meter, "Vorago"))
    assert.is_truthy(meterLabel(meter, "2:10"))
    assert.is_truthy(meterLabel(meter, "12.2K dps"))
    assert.is_truthy(meterLabel(meter, "1.6M total"))
    assert.are.same({ "Greater Ricochet", "20", "Ga", "Galeshot", "19" }, canvasTexts(meter.layer))
    meter.update(meterSettings({ meterRate = "dpm" }), fightModel(2, { active = false }), true)
    assert.is_truthy(meterLabel(meter, "2:10, last fight"))
    assert.is_truthy(meterLabel(meter, "737K dpm"))
  end)

  it("makes no writes for a model it already shows, scrolled or not", function()
    local root = fake.component()
    local meter = view.meter(root)
    local shown = meterSettings()
    local model = fightModel(9)
    meter.update(shown, model, true)
    fake.hook(meterHits(meter, root, "ONSCROLLWHEEL")[1], "ONSCROLLWHEEL", 1)
    fake.writes = 0
    assert.is_false(meter.update(shown, model, true))
    meter.follow()
    assert.are.equal(0, fake.writes)
  end)

  it("scrolls past the rows that fit by the wheel, a row at a time, and stops at the last", function()
    local root = fake.component()
    local meter = view.meter(root)
    meter.update(meterSettings(), fightModel(7), true)
    local edge = meterHits(meter, root, "ONSCROLLWHEEL")[1]
    local function firstRow()
      return canvasTexts(meter.layer)[1]
    end
    assert.are.equal("Greater Ricochet", firstRow())
    fake.hook(edge, "ONSCROLLWHEEL", 20 / 48)
    assert.are.equal("Ga", firstRow())
    fake.hook(edge, "ONSCROLLWHEEL", 10)
    assert.are.same({ "Ab", "Ability 3", "18" }, { table.unpack(canvasTexts(meter.layer), 1, 3) })
    fake.hook(edge, "ONSCROLLWHEEL", -10)
    assert.are.equal("Greater Ricochet", firstRow())
  end)

  it("keeps the scrollbar thumb's grab under the cursor as a fight's time counts up", function()
    fake.global = true
    local root = fake.component()
    local meter = view.meter(root)
    local shown = meterSettings()
    meter.update(shown, fightModel(9), true)
    local thumb = fake.find(function(c, d)
      return d.parent ~= nil and d.parent.parent == meter.layer and d.alpha == 0 and fake.hasHook(c, "ONMOUSEOVER")
    end)
    fake.hook(thumb, "ONMOUSEOVER")
    local function grabs()
      local count = 0
      for _, c in ipairs(fake.created) do
        if c.parent == root and c.alpha == 0 and fake.shown(c) then
          count = count + 1
        end
      end
      return count
    end
    assert.are.equal(1, grabs())
    meter.update(shown, fightModel(9, { ticks = 218 }), true)
    assert.are.equal(1, grabs())
    fake.global = false
  end)

  it("hides the abilities when they are turned off, leaving the numbers", function()
    local meter = view.meter(fake.component())
    meter.update(meterSettings(), fightModel(), true)
    assert.is_true(meter.update(meterSettings({ meterAbilities = false }), fightModel(), true))
    assert.are.same({ 272, 64 }, { meter.bounds.w, meter.bounds.h })
    assert.are.same({}, canvasTexts(meter.layer))
    assert.is_truthy(meterLabel(meter, "12.2K dps"))
  end)

  it("drags wider and taller by whole rows from its grip, saving on release and going back on Esc", function()
    fake.global = true
    local root = fake.component()
    root.width, root.height = 1710, 1041
    local saved = {}
    local moves = 0
    local meter = view.meter(root, {
      resized = function(width, rows)
        saved = { width, rows }
      end,
      moved = function()
        moves = moves + 1
      end,
    })
    meter.update(meterSettings(), fightModel(), true)
    local corner = meterHits(meter, root, "ONMOUSEOVER")[2]
    local far = meterHits(meter, root, "ONRELEASE")[1]
    local function dragBy(dx, dy)
      fake.hook(corner, "ONMOUSEOVER")
      -- The press lands 2 px into far, which sits on the corner at 260.
      fake.mouse.x, fake.mouse.y = 262, 500
      fake.hook(far, "ONCLICK", 2, 2)
      fake.mouse.x, fake.mouse.y = 262 + dx, 500 + dy
      meter.follow()
    end
    dragBy(48, 45)
    assert.are.same({ 320, 211, 1 }, { meter.bounds.w, meter.bounds.h, moves })
    fake.writes = 0
    meter.follow()
    assert.are.equal(0, fake.writes)
    fake.hook(far, "ONRELEASE")
    assert.are.same({ 320, 7 }, saved)
    assert.is_false(fake.shown(far))

    saved = {}
    dragBy(-400, 2000)
    assert.are.same({ 240, 311 }, { meter.bounds.w, meter.bounds.h })
    assert.is_true(meter.cancel())
    assert.are.same({ 272, 171, {} }, { meter.bounds.w, meter.bounds.h, saved })
    assert.is_false(meter.cancel())
    fake.global = false
  end)

  it(
    "asks for Metrics in place of the numbers, and for precise values on the first row or under the numbers",
    function()
      local meter = view.meter(fake.component())
      local unmeasured = fightModel()
      unmeasured.damage, unmeasured.dps, unmeasured.dpm = nil, nil, nil
      meter.update(meterSettings({ meterAbilities = false }), unmeasured, true)
      assert.is_nil(meterLabel(meter, "1.6M total"))
      assert.are.same({ "Open Metrics to measure" }, canvasTexts(meter.layer))
      assert.is_true(meter.update(meterSettings({ meterAbilities = false }), fightModel(), false))
      assert.is_truthy(meterLabel(meter, "1.6M total"))
      assert.are.same({ "Turn on precise values in Metrics" }, canvasTexts(meter.layer))
      assert.are.equal(90, meter.bounds.h)
      meter.update(meterSettings({ meterRows = 2 }), fightModel(), false)
      assert.are.same({ 111, { "Turn on precise values in Metrics", "Greater Ricochet", "20" } }, {
        meter.bounds.h,
        canvasTexts(meter.layer),
      })
    end
  )
end)
