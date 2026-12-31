local fake = require("spec/support/fake_ui")
local fakeStore = require("spec/support/fake_store")
local mouse = require("spec/support/mouse")
local samples = require("spec/support/samples")
local colour = require("src/lib/colour")
local draw = require("src/ui/draw")
local grab = require("src/ui/grab")
local labels = require("src/settings/labels")
local layout = require("src/lib/layout")
local savedammo = require("src/settings/savedammo")
local savedappearance = require("src/settings/savedappearance")
local savedcooldownbars = require("src/settings/savedcooldownbars")
local settings = require("src/settings/settings")
local style = require("src/settings/style")
local tileborder = require("src/settings/tileborder")
local view = require("src/elements/view")

local readyTiles = samples.readyTiles
local cooldownBar = samples.cooldownBar
local look = samples.look
local label = samples.label
local setLook = view.setLook

-- Every HUD element on one root, with the built-in cooldown bars at their default display settings.
local function hud()
  local root = fake.component()
  local tooltip = view.tooltip(root)
  local elements = {
    player = view.playerFrame(root),
    target = view.targetFrame(root),
    boss = view.bossFrame(root, tooltip),
  }
  for name, bar in pairs(view.resourceBars(root)) do
    elements[name] = bar
  end
  for _, default in ipairs(savedcooldownbars.BUILT_IN) do
    elements[default.name] = cooldownBar(default.size, default.perRow, default.grow, root, tooltip)
  end
  return elements
end

-- Every HUD element and a combat buffs row, each showing text, styled with the default look. Returns them and
-- a tick that redraws each from the same models.
local function shownHud()
  local elements = hud()
  elements.combatBuffs = samples.buffRow()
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
    elements.resource.show({ fill = 0.8, text = "80%", markers = {} })
    elements.souls.show({ key = "souls", count = 2, max = 3, gold = 0 })
    elements.castbar.update(samples.asphyxiate())
    elements.major.update(tiles, 0)
    elements.combatBuffs.update(samples.incite(10))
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

  it("moves anchored frames on the tick the Rotation bar gains a tile, and makes no writes when steady", function()
    local elements = hud()
    local saved = settings.load(fakeStore())
    local function tick(count)
      local moved = elements.rotation.update(readyTiles(count))
      if moved then
        view.arrange(elements, saved)
      end
    end
    view.arrange(elements, saved)
    tick(4)
    local x = elements.player.layer.x
    tick(5)
    assert.are.equal(x - 21, elements.player.layer.x)
    fake.writes = 0
    tick(5)
    assert.are.equal(0, fake.writes)
  end)

  local W, H = 1710, 1041
  local TWELVE = {}
  for i = 1, 12 do
    TWELVE[i] = { sprite = 30000 + i, text = i .. "m", left = 60 * i, full = 720, fill = 0.5 }
  end

  local function hangs(target, side, gap)
    return { target = target, side = side, align = "center", gap = gap or 4, offset = 0 }
  end

  -- hud() with the buff rows of names in a window W by H.
  local function hudWith(names)
    local elements = hud()
    for _, name in ipairs(names) do
      elements[name] = samples.buffRow(nil, nil, name)
      local root = draw.screen(elements[name].layer)
      root.width, root.height = W, H
    end
    return elements
  end

  it("keeps every part inside the game window with what hangs from it, and puts it back once that has room", function()
    local elements = hud()
    local saved = settings.load(fakeStore(), H, W)
    elements.rotation.update(readyTiles(4))
    elements.major.update(readyTiles(3))
    local function at(x, y)
      return { x = x, y = y, anchorX = 0.5, anchorY = 1 }
    end
    saved.setAnchor("rotation", nil)
    saved.setAnchor("major", nil)
    saved.setPosition("rotation", at(W, -H))
    saved.setPosition("major", at(-W, 0))
    saved.setAnchor("boss", hangs("major", "bottom"))
    -- Where each part shows in a window h by w, all of it inside.
    local function boxes(h, w)
      saved.setWindow(h, w)
      local resolved, all = view.arrange(elements, saved), {}
      for name, element in pairs(elements) do
        all[name] = layout.rect(resolved[name], layout.boxOf(element))
        if all[name].w > 0 then
          assert.are.same({ 0, 0 }, { layout.inside(all[name], w, h) }, name)
        end
      end
      return all
    end
    local rotation = boxes(H, W).rotation
    assert.are.equal(W / 2, rotation.x + rotation.w)
    -- One more icon keeps it at the edge, and a steady tick writes nothing.
    elements.rotation.update(readyTiles(5))
    local before = boxes(H, W)
    local wider = before.rotation
    assert.is_true(wider.w > rotation.w)
    assert.are.equal(W / 2, wider.x + wider.w)
    fake.writes = 0
    boxes(H, W)
    assert.are.equal(0, fake.writes)
    boxes(400, 700)
    assert.are.same(before, boxes(H, W))
  end)

  it("keeps a buff row's first ten icons still, and its next line in sight and clear of what it hangs from", function()
    -- By row, what it hangs from or its height over the window's bottom, and whether its next line goes up.
    local cases = {
      { "upkeepBuffs", hangs("player", "top"), true },
      { "upkeepBuffs", hangs("player", "bottom"), false },
      { "playerDebuffs", hangs("player", "top"), true },
      { "combatBuffs", hangs("player", "left"), true },
      -- Dragged far from what it hangs from, to the window's top, and from over the frame to under it.
      { "upkeepBuffs", hangs("player", "top", 720), false },
      { "upkeepBuffs", hangs("player", "top", -72), false },
      { "upkeepBuffs", -H, false },
      { "playerDebuffs", -40, true },
    }
    for i, case in ipairs(cases) do
      fake.reset()
      local name, at, up = table.unpack(case)
      local elements = hudWith({ name })
      local saved = settings.load(fakeStore(), H, W)
      saved.setAnchor(name, type(at) == "table" and at or nil)
      if type(at) == "number" then
        saved.setPosition(name, { x = -800, y = at, anchorX = 0.5, anchorY = 1 })
      end
      -- Where icon n of count is on the screen.
      local function placeOf(n, count)
        elements[name].update({ table.unpack(TWELVE, 1, count) }, saved.buffTimers(name))
        view.arrange(elements, saved)
        local layer, box = elements[name].layer, elements[name].box(n)
        return { layer.x + box.x, layer.y + box.y }
      end
      local first = placeOf(1, 10)
      assert.are.same({ first, first }, { placeOf(1, 12), placeOf(1, 10) }, i)
      assert.are.equal(up, placeOf(11, 12)[2] < first[2], i)
    end
  end)

  it("puts a buff row's next line on the same side with a border of the game's round what it hangs from", function()
    local elements, saved = hudWith({ "upkeepBuffs" }), settings.load(fakeStore(), H, W)
    elements.upkeepBuffs.update(TWELVE, saved.buffTimers("upkeepBuffs"))
    saved.setAnchor("player", nil)
    saved.setPosition("player", { x = 0, y = -700, anchorX = 0.5, anchorY = 1 })
    for gap = 0, 160, 4 do
      saved.setAnchor("upkeepBuffs", hangs("player", "top", gap))
      local firsts = {}
      for i, theme in ipairs({ "default", "gilded" }) do
        saved.setTheme(theme)
        view.arrange(elements, saved)
        firsts[i] = elements.upkeepBuffs.bounds.first.y - elements.upkeepBuffs.bounds.y
      end
      assert.are.equal(firsts[1], firsts[2], gap)
    end
  end)

  it("places what hangs from a buff row at once as the row's lines turn", function()
    local elements, saved = hudWith({ "upkeepBuffs", "combatBuffs" }), settings.load(fakeStore(), H, W)
    local function arrange()
      view.arrange(elements, saved)
      return elements.combatBuffs.layer.y
    end
    elements.upkeepBuffs.update(TWELVE, saved.buffTimers("upkeepBuffs"))
    elements.combatBuffs.update(TWELVE, saved.buffTimers("combatBuffs"))
    saved.setAnchor("combatBuffs", hangs("upkeepBuffs", "bottom"))
    for _, side in ipairs({ "top", "bottom", "top" }) do
      saved.setAnchor("upkeepBuffs", hangs("player", side))
      assert.are.equal(arrange(), arrange(), side)
    end
  end)

  it("writes each HUD label's font once when the font changes, and nothing else", function()
    local elements = shownHud()
    fake.writes = 0
    setLook(elements, look({ font = "noto" }))
    local changed = 0
    for _, c in ipairs(fake.created) do
      local font = c.font
      -- 20 points is a buff icon's time.
      if font == "NOTOSANS_BOLD_13" or font == "NOTOSANS_BOLD_15" or font == "NOTOSANS_BOLD_20" then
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
    -- A buff's time on its icon keeps its outline.
    assert.are.same({ 1, 1, 5 }, { shownWith("Jeremy"), shownWith("V"), shownWith("10") })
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
end)

-- A src/track/fights model of a fight on Vorago, 130 s in with 1.6M dealt and count abilities cast, 2 unless given.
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
  local shown = savedappearance.defaults()
  shown.meter, shown.meterRate = true, "dps"
  for key, value in pairs(changes or {}) do
    shown[key] = value
  end
  return shown
end

-- A meter with its top left at 500, 300 in a 1710 by 1041 window and more abilities than it has rows, with changes to
-- its settings.
local function placedMeter(deps, changes)
  local root = fake.component()
  root.width, root.height = 1710, 1041
  local meter = view.meter(root, deps)
  meter.update(meterSettings(changes), fightModel(9), true)
  view.place(meter, { x = 500, y = 300, anchorX = 0, anchorY = 0 })
  return meter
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

-- The meter's hit area, under all it draws, which takes the wheel, the hover and each press that no button on it does.
local function panelOf(meter)
  for _, c in ipairs(fake.created) do
    if c.parent == fake.parentOf(meter.layer) and fake.hasHook(c, "ONSCROLLWHEEL") then
      return c
    end
  end
end

-- The shown canvas on meter drawn with count rectangles, or nil: 6 are its grip and 9 its padlock.
local function meterMark(meter, count)
  return fake.find(function(_, d)
    return d.parent == meter.layer and d.rects ~= nil and #d.rects == count
  end)
end

-- Whether every layer c is on, up to the root, is big enough to show all of it.
local function whole(c)
  local at, layer = fake.place(c), fake.parentOf(c)
  while fake.parentOf(layer) ~= nil do
    local on = fake.place(layer)
    local right, foot = on.x + layer.width, on.y + layer.height
    if at.x < on.x or at.y < on.y or at.x + c.width > right or at.y + c.height > foot then
      return false
    end
    layer = fake.parentOf(layer)
  end
  return true
end

describe("a label nudged past its icon or bar", function()
  before_each(fake.reset)

  -- all, label settings by id, each moved x and y pixels.
  local function nudged(all, x, y)
    local out = {}
    for id, setting in pairs(all) do
      out[id] = labels.with(labels.with(setting, "x", x), "y", y)
    end
    return out
  end

  -- What shows each label that can be nudged, by the text it reads: show(root, x, y) draws it nudged so far, and
  -- returns its element.
  local CASES = {
    Jeremy = function(root, x, y)
      local frame = view.playerFrame(root)
      frame.setLook(look({ labels = nudged(look().labels, x, y) }))
      frame.update({ hidden = false, name = "Jeremy", valueText = "78%", fill = 0.78 })
      return frame
    end,
    Zamorak = function(root, x, y)
      local frame = view.bossFrame(root, view.tooltip(root))
      frame.setLook(look({ labels = nudged(look().labels, x, y) }))
      frame.update({ main = { name = "Zamorak", valueText = "58%", fill = 0.58 }, bars = {}, icons = {} })
      return frame
    end,
    ["80%"] = function(root, x, y)
      local bar = view.resourceBar(root, "resource")
      bar.setLook(look(nil, { resource = { labels = nudged(look().bars.resource.labels, x, y) } }))
      bar.show({ fill = 0.8, text = "80%", markers = {} })
      return bar
    end,
    Asphyxiate = function(root, x, y)
      local bar = view.resourceBar(root, "castbar")
      bar.setLook(look(nil, { castbar = { labels = nudged(look().bars.castbar.labels, x, y) } }))
      bar.update(samples.asphyxiate())
      return bar
    end,
    ["2"] = function(root, x, y)
      local bar = view.resourceBar(root, "souls")
      local own = nudged(look().bars.souls.labels, x, y)
      own.value.on = true
      bar.setLook(look(nil, { souls = { labels = own } }))
      bar.show({ key = "souls", count = 2, max = 3, gold = 0 })
      return bar
    end,
    ["12"] = function(root, x, y)
      local row = view.buffRow(root, view.BUFF_ROWS.combatBuffs, view.tooltip(root), function()
        return {}
      end)
      row.setLook(look({ labels = nudged(look().labels, x, y) }))
      row.update(samples.incite(12))
      return row
    end,
    V = function(root, x, y)
      local bar = view.cooldownBar(root, view.tooltip(root))
      local display = savedcooldownbars.bar({ size = 40 })
      display.labels = nudged(display.labels, x, y)
      bar.configure(display)
      local tiles = readyTiles(1)
      tiles[1].keybind = "V"
      bar.update(tiles)
      return bar
    end,
    ["7"] = function(root, x, y)
      local icon, own = view.ammoIcon(root), savedammo.load(fakeStore()).ammo().icon
      own.labels = nudged(own.labels, x, y)
      icon.update({ icon = -1, name = "Arrows", short = "Arrows", bar = "ammoStacks", count = 7 }, own, true, true)
      return icon
    end,
  }

  it("leaves its icon on the same pixels at any HUD scale", function()
    -- Where the icons of the element show draws are, nudged so far.
    local function icons(show, by, scale)
      fake.reset()
      local root = fake.component()
      draw.scale(root, scale)
      local element = show(root, by, by)
      draw.pos(element.layer, 100 - element.origin.x, 100 - element.origin.y)
      local out = {}
      fake.find(function(c, d)
        if d.sprite ~= nil then
          local at = fake.place(c)
          out[#out + 1] = { at.x, at.y }
        end
      end)
      return out
    end
    for _, text in ipairs({ "12", "V", "7" }) do
      for _, scale in ipairs({ 0.9, 1, 1.1, 1.35 }) do
        local still = icons(CASES[text], 0, scale)
        for _, by in ipairs({ 4, 7, 10 }) do
          assert.are.same(still, icons(CASES[text], by, scale))
        end
      end
    end
  end)

  it("draws a stack bar's words whole with its count off", function()
    local bar = view.resourceBar(fake.component(), "ice")
    local own = nudged(look().bars.ice.labels, 0, -20)
    own.value.on = false
    bar.setLook(look(nil, { ice = { labels = own } }))
    bar.show({ key = "ice", count = 3, max = 5, gold = 0, text = "Icy 7s" })
    assert.is_true(whole(label("Icy 7s")))
  end)

  for text, show in pairs(CASES) do
    it("draws whole, with what it is on where it was, for the one reading " .. text, function()
      -- Where the label is from the place of its element, then all that shows and is not text.
      local function from(element)
        local function place(c)
          local at = fake.place(c)
          return { at.x - element.origin.x, at.y - element.origin.y }
        end
        local others = {}
        fake.find(function(c, d)
          if (d.fill or d.sprite or d.rects) and fake.shown(c) then
            others[#others + 1] = place(c)
          end
        end)
        return place(label(text)), others
      end
      local still = show(fake.component(), 0, 0)
      local at, others = from(still)
      for _, by in ipairs({ -40, 40 }) do
        fake.reset()
        local element = show(fake.component(), by, by)
        assert.is_true(whole(label(text)))
        local moved, held = from(element)
        assert.are.same({ at[1] + by, at[2] + by }, moved)
        assert.are.same(others, held)
        assert.are.same(still.bounds, element.bounds)
      end
    end)
  end
end)

describe("view.meter", function()
  before_each(fake.reset)

  it("stays hidden and out of edit mode while it is off", function()
    local meter = view.meter(fake.component())
    meter.update(meterSettings({ meter = false }), fightModel(), true)
    assert.is_false(fake.shown(meter.layer))
    assert.is_false(meter.inUse)
  end)

  it("draws the border it is given round its panel, and none with no width", function()
    local meter = placedMeter()
    local function drawn(border)
      meter.setLook(look({ meterBorder = border }))
      local line = fake.find(function(_, d)
        return d.parent == meter.layer and d.rects ~= nil and d.rects[1].w == 272
      end)
      return line and { line.x, line.y, line.rects[1].h, line.rects[1].rgba >> 8 } or "none"
    end
    assert.are.same({ 0, 0, 1, tileborder.METER.colour }, drawn())
    assert.are.same({ 0, 0, 4, 0xffffff }, drawn(tileborder.new(0xffffff, 4, false)))
    assert.are.equal("none", drawn(tileborder.new(0xffffff, 0, false)))
  end)

  it("starts under the title bar of an outer border, whose own background and edge show in place of its own", function()
    local meter = placedMeter()
    local h = meter.bounds.h
    meter.setLook(look({ meterBorder = tileborder.OUTER.gilded, titles = "boss" }))
    local framed = meter.framed
    assert.is_true(framed.y > 0)
    assert.are.same({ h, h }, { meter.bounds.h, framed.y + framed.h })
    assert.is_nil(fake.find(function(c, d)
      local panel = d.rects and d.rects[1] and d.rects[1].w == 272 or d.fill and d.width == 272 and d.alpha ~= 0
      return d.parent == meter.layer and panel and fake.shown(c)
    end))
  end)

  it("shows the game through a see-through background, with no black under it", function()
    local meter = placedMeter()
    -- The colour and alpha of what shows behind the meter's middle.
    local function behind(background)
      meter.setLook(look({ meterBackground = background }))
      local out = {}
      for _, c in ipairs(fake.created) do
        if c.parent == meter.layer and c.width == 270 and c.height == 169 and fake.shown(c) and c.alpha ~= 0 then
          out[#out + 1] = { c.rgb, c.alpha or 1 }
        end
      end
      return out
    end
    assert.are.same({ { 0x111417, 1 } }, behind())
    assert.are.same({ { 0x16324f, 0.6 } }, behind(colour.with(0x16324f, 60)))
  end)

  it("hides while it is put away and stays in use", function()
    local meter = view.meter(fake.component())
    meter.update(meterSettings(), fightModel(), true)
    meter.setAway(true)
    assert.are.same({ false, true }, { fake.shown(meter.layer), meter.inUse })
    meter.update(meterSettings(), fightModel(2, { ticks = 218 }), true)
    assert.is_false(fake.shown(meter.layer))
    -- Its grip, shown while the mouse is on the panel, does not come back with it.
    meter.setAway(false)
    fake.hook(panelOf(meter), "ONMOUSEOVER")
    assert.is_truthy(meterMark(meter, 6))
    meter.setAway(true)
    meter.setAway(false)
    assert.are.same({ true, nil }, { fake.shown(meter.layer), meterMark(meter, 6) })
  end)

  it("has its hit area under it wherever it is placed, and hides it with it", function()
    local meter = placedMeter()
    local panel = panelOf(meter)
    local function box()
      return { panel.x, panel.y, panel.width, panel.height }
    end
    assert.are.same({ 500, 300, 272, 171 }, box())
    assert.is_true(fake.above(meter.layer, panel))
    view.place(meter, { x = 20, y = 40, anchorX = 0, anchorY = 0 })
    meter.update(meterSettings({ meterWidth = 400 }), fightModel(9), true)
    assert.are.same({ 20, 40, 400, 171 }, box())
    -- Whether a press at x, y stops at the meter: on its panel, then on its corner.
    local function takes()
      local held = {}
      for i, at in ipairs({ { 200, 100 }, { 416, 207 } }) do
        mouse.to(at[1], at[2])
        mouse.down()
        held[i] = fake.mouse.held ~= nil
        mouse.up()
      end
      return held
    end
    for _, hides in ipairs({
      meter.setAway,
      function(on)
        draw.hideHud(on, on)
      end,
      function(on)
        meter.update(meterSettings({ meter = not on, meterWidth = 400 }), nil, true)
      end,
    }) do
      hides(true)
      assert.are.same({ false, false }, takes())
      hides(false)
      assert.are.same({ true, true }, takes())
    end
  end)

  it("says no fight has run yet, at the size of five ability rows", function()
    local meter = view.meter(fake.component())
    assert.is_true(meter.update(meterSettings(), nil, true))
    assert.is_truthy(meterLabel(meter, "Damage meter"))
    assert.is_truthy(meterLabel(meter, "No fight yet"))
    assert.are.same({ 272, 171 }, { meter.bounds.w, meter.bounds.h })
  end)

  it("says its size changed where a new look draws it at a width just set", function()
    local meter = view.meter(fake.component())
    local appearance = meterSettings()
    meter.update(appearance, nil, true)
    appearance.meterWidth = 400
    assert.are.same({ true, 400 }, { meter.setLook(look()), meter.bounds.w })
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

  it("places, sizes and colours each header label as its setting says, and hides one turned off", function()
    local meter = view.meter(fake.component())
    local moved = samples.labels({
      meterTotal = { place = 3, size = 11, colour = "yellow" },
      meterRate = { place = 5 },
      meterName = { on = false },
    })
    meter.setLook(samples.look({ labels = moved }))
    meter.update(meterSettings(), fightModel(), true)
    local total, rate = meterLabel(meter, "1.6M total"), meterLabel(meter, "12.2K dps")
    assert.are.same({ 164, 8, 100, 28, ui.AlignMode.BOTTOMRIGHT, "NOTOSANS_BOLD_11", 0xffea00 }, {
      total.x,
      total.y,
      total.width,
      total.height,
      total.alignHorizontal,
      total.font,
      total.rgb,
    })
    assert.are.same(
      { 8, 8, 256, 48, ui.AlignMode.CENTRE },
      { rate.x, rate.y, rate.width, rate.height, rate.alignHorizontal }
    )
    assert.is_nil(meterLabel(meter, "Vorago"))
  end)

  it("draws each ability's bar in its combat style's colour under its name and count, as wide as the panel", function()
    local meter = view.meter(fake.component())
    local model = fightModel(2)
    model.abilities[3] = { key = "MAGIC_COMBUST", name = "Combust", casts = 10 }
    model.abilities[4] = { key = "ATTACK_OVERPOWER", name = "Overpower", casts = 5 }
    model.abilities[5] = { key = "DEFENCE_REFLECT", name = "Reflect", casts = 1 }
    meter.update(meterSettings(), model, true)
    local rows = fake.find(function(_, d)
      return d.parent == meter.layer and d.rects ~= nil and d.texts ~= nil and #d.rects == 4 * 5
    end)
    local fills, tracks = {}, {}
    for i = 1, 5 do
      tracks[i], fills[i] = rows.rects[4 * i - 1], rows.rects[4 * i]
    end
    -- From the icon to the panel's padding, the most cast filling it.
    assert.are.same({ 32, 232, 232, 116 }, { tracks[1].x, tracks[1].w, fills[1].w, fills[3].w })
    local colours = style.STYLE_COLOURS
    assert.are.same(
      { colours.ranged, colours.ranged, colours.magic, colours.melee, 0x5c6670 },
      { fills[1].rgba >> 8, fills[2].rgba >> 8, fills[3].rgba >> 8, fills[4].rgba >> 8, fills[5].rgba >> 8 }
    )
    local count = rows.texts[2]
    assert.are.same({ "20", 232 }, { count.text, count.x })
  end)

  it("makes no writes for a model it already shows, scrolled or not", function()
    local meter = view.meter(fake.component())
    local shown = meterSettings()
    local model = fightModel(9)
    meter.update(shown, model, true)
    fake.hook(panelOf(meter), "ONSCROLLWHEEL", 1)
    fake.writes = 0
    assert.is_false(meter.update(shown, model, true))
    grab.follow()
    assert.are.equal(0, fake.writes)
  end)

  it("scrolls past the rows that fit by the wheel, a row at a time, and stops at the last", function()
    local meter = view.meter(fake.component())
    meter.update(meterSettings(), fightModel(7), true)
    local panel = panelOf(meter)
    local function firstRow()
      return canvasTexts(meter.layer)[1]
    end
    assert.are.equal("Greater Ricochet", firstRow())
    fake.hook(panel, "ONSCROLLWHEEL", 20 / 48)
    assert.are.equal("Ga", firstRow())
    fake.hook(panel, "ONSCROLLWHEEL", 10)
    assert.are.same({ "Ab", "Ability 3", "18" }, { table.unpack(canvasTexts(meter.layer), 1, 3) })
    fake.hook(panel, "ONSCROLLWHEEL", -10)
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
        if c.parent == root and c.alpha == 0 and c.fronted and fake.shown(c) then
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
    local saved = {}
    local moves = 0
    local meter = placedMeter({
      resized = function(width, rows)
        saved = { width, rows }
      end,
      moved = function()
        moves = moves + 1
      end,
    })
    -- Pulls the corner of the panel, 272 by 171, and holds it there.
    local function pull(dx, dy)
      mouse.pull(500 + 262, 300 + 161, 500 + 262 + dx, 300 + 161 + dy, grab.follow)
    end
    pull(48, 45)
    assert.are.same({ 320, 211, 1 }, { meter.bounds.w, meter.bounds.h, moves })
    fake.writes = 0
    grab.follow()
    assert.are.equal(0, fake.writes)
    mouse.up()
    assert.are.same({ 320, 7 }, saved)
    meter.update(meterSettings(), fightModel(), true)
    pull(-12, 0)
    mouse.up()
    assert.are.same({ 260, 5 }, saved)

    saved = {}
    meter.update(meterSettings(), fightModel(), true)
    pull(-400, 550)
    assert.are.same({ 240, 311 }, { meter.bounds.w, meter.bounds.h })
    assert.is_true(grab.cancel())
    assert.are.same({ 272, 171, {} }, { meter.bounds.w, meter.bounds.h, saved })
    assert.is_false(grab.cancel())
  end)

  it("moves by a press anywhere on it but its buttons while unlocked, and by none while locked", function()
    local told, places, opened = {}, 0, 0
    local meter = placedMeter({
      fights = function()
        opened = opened + 1
      end,
      move = {
        start = function()
          told = { "start" }
        end,
        by = function(dx, dy)
          told[2], told[3] = dx, dy
          return dx ~= 0 or dy ~= 0
        end,
        finish = function()
          told[4] = "finish"
        end,
        cancel = function()
          told[4] = "cancel"
          return true
        end,
      },
      moved = function()
        places = places + 1
      end,
    }, { meterLocked = false })
    -- Its name, a row, under the fights button, beside the scrollbar, its left edge and its bottom one.
    for _, at in ipairs({ { 30, 14 }, { 130, 150 }, { 262, 45 }, { 268, 100 }, { 0, 90 }, { 100, 170 } }) do
      mouse.drag(500 + at[1], 300 + at[2], 1200, 20, grab.follow, 90)
      assert.are.same({ "start", 700 - at[1], -280 - at[2], "finish" }, told)
    end
    told, places = {}, 0
    -- The fights button, in its top right corner.
    mouse.drag(500 + 272 - 16, 300 + 14, 700, 400, grab.follow, 90)
    assert.are.same({ {}, 1 }, { told, opened })
    mouse.pull(600, 400, 700, 400, grab.follow)
    assert.are.same({ true, { "start", 100, 0, "cancel" }, 2 }, { grab.cancel(), told, places })
    mouse.up()
    -- The client sends no release for a press whose area hid, so what is held goes back as the panel shows again.
    mouse.pull(600, 400, 700, 400, grab.follow)
    meter.setAway(true)
    grab.follow()
    assert.are.same({ "start", 100, 0, "cancel" }, told)
    meter.setAway(false)
    mouse.up()
    told = {}
    meter.update(meterSettings(), fightModel(9), true)
    mouse.drag(600, 400, 900, 20, grab.follow, 90)
    assert.are.same({}, told)
  end)

  it("shows a padlock by its grip with the mouse on it, shut or open, which a click turns", function()
    local locked = true
    local meter
    meter = placedMeter({
      setLocked = function(on)
        locked = on
        meter.update(meterSettings({ meterLocked = on }), fightModel(9), true)
      end,
    })
    -- The shown padlock's width, as an open one's shackle is swung out past its body, and its right edge.
    local function padlock()
      local mark = meterMark(meter, 9)
      return mark and { mark.width, mark.x + mark.width }
    end
    assert.is_nil(padlock())
    mouse.to(600, 400)
    local shut = padlock()
    -- On the padlock itself.
    mouse.to(500 + 272 - 32, 300 + 171 - 8)
    assert.are.same(shut, padlock())
    mouse.down()
    mouse.up()
    local open = padlock()
    assert.are.same({ false, shut[2] }, { locked, open[2] })
    assert.is_true(open[1] > shut[1])
    mouse.to(10, 10)
    assert.is_nil(padlock())
    mouse.to(500 + 272 - 32, 300 + 171 - 8)
    mouse.down()
    mouse.up()
    assert.are.same({ true, shut }, { locked, padlock() })
    mouse.to(10, 10)
    assert.is_nil(padlock())
  end)

  it(
    "asks for Metrics in place of the numbers, and for precise values on the first row or under the numbers",
    function()
      local meter = view.meter(fake.component())
      local unmeasured = fightModel()
      unmeasured.damage, unmeasured.dps, unmeasured.dpm, unmeasured.missing = nil, nil, nil, "closed"
      meter.update(meterSettings({ meterAbilities = false }), unmeasured, true)
      assert.is_nil(meterLabel(meter, "1.6M total"))
      for missing, line in pairs({
        closed = "Open Metrics to measure",
        column = "Add a damage column in Metrics",
        missed = "Metrics was closed for this fight",
      }) do
        unmeasured.missing = missing
        meter.update(meterSettings({ meterAbilities = false }), unmeasured, true)
        assert.are.same({ line }, canvasTexts(meter.layer))
      end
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
