-- Loaded before the fake, whose id table holds fewer kinds of names than the game interfaces need.
require("src/game/interfaces")
local fake = require("spec/support/fake_ui")
local fakeStore = require("spec/support/fake_store")
local mouse = require("spec/support/mouse")
local adapter = require("src/game/adapter")
local damagemeter = require("src/hud/damagemeter")
local grab = require("src/ui/grab")
local settings = require("src/settings/settings")
local style = require("src/settings/style")
local templates = require("src/settings/templates")
local view = require("src/elements/view")

-- The meter placed on a HUD of its own beside a 100 wide player frame, over store's settings, which know the game
-- window's size only as height by width gives it. Returns it, those and what places the HUD.
local function onHud(store, height, width)
  local saved = settings.load(store, height, width)
  local root = fake.component()
  root.width, root.height = 1710, 1041
  local elements = { player = { layer = fake.component(root), bounds = { x = 0, y = 0, w = 100, h = 40 } } }
  local meter
  local function placeAll()
    view.arrange(elements, saved)
  end
  meter = damagemeter.create(root, root, root, {
    saved = saved,
    store = fakeStore(),
    placeAll = placeAll,
    refresh = function()
      meter.update(saved.appearance())
    end,
  })
  elements.meter = meter.element
  meter.update(saved.appearance())
  placeAll()
  return meter, saved, placeAll, elements.player
end

describe("damagemeter", function()
  local reads = {}
  before_each(function()
    fake.reset()
    for _, name in ipairs({ "metricsDamage", "bossName", "preciseValues" }) do
      reads[name] = adapter[name]
    end
  end)
  after_each(function()
    for name, read in pairs(reads) do
      adapter[name] = read
    end
  end)

  -- A meter of character c1 that follows fights, with its settings, ticks(n, inCombat), n server ticks with a redraw
  -- after each, and drawn(), the src/track/fights model it last drew.
  local function following()
    local saved = settings.load(fakeStore({ appearance = { meter = true } }))
    local root = fake.component()
    local function none() end
    function adapter.metricsDamage()
      return "12,345", true, true
    end
    adapter.bossName, adapter.preciseValues = none, none
    local meter = damagemeter.create(root, root, root, {
      saved = saved,
      store = fakeStore(),
      character = "c1",
      placeAll = none,
      refresh = none,
    })
    meter.element.setLook(style.look(saved.appearance(), nil, saved.resourceBars()))
    local drawn
    local update = meter.element.update
    function meter.element.update(appearance, model, precise)
      drawn = model
      return update(appearance, model, precise)
    end
    local function ticks(n, inCombat)
      for _ = 1, n do
        meter.tick(inCombat)
        meter.update(saved.appearance(), inCombat and "Goblin" or nil)
      end
    end
    return meter, saved, ticks, function()
      return drawn
    end
  end

  it("keeps following the fight while a profile without the meter is only being tried", function()
    local meter, saved, ticks, drawn = following()
    ticks(10, true)
    ticks(15, false)
    assert.are.equal("Goblin", drawn().name)
    saved.tryTemplate(templates.START)
    ticks(1, false)
    assert.are.same({ false, true }, { saved.appearance().meter, meter.follows() })
    saved.endTrial()
    ticks(1, false)
    assert.are.equal("Goblin", drawn().name)
    -- Another profile put in use without it lets go, and turning it on again starts from no fight.
    saved.setAppearance("meter", false)
    ticks(1, false)
    assert.is_false(meter.follows())
    saved.setAppearance("meter", true)
    ticks(1, false)
    assert.is_nil(drawn())
  end)

  it("starts from no fight as another character enters, not as the same one does", function()
    local meter, _, ticks, drawn = following()
    ticks(10, true)
    meter.setCharacter("c1")
    ticks(1, false)
    assert.are.equal("Goblin", drawn().name)
    meter.setCharacter("c2")
    ticks(1, false)
    assert.is_nil(drawn())
  end)

  it("closes its quick list on Esc, then the fight history, and says when it had neither open", function()
    local root = fake.component()
    root:SetSize(1710, 1041)
    local function none() end
    local saved = settings.load(fakeStore({ appearance = { meter = true } }))
    local meter = damagemeter.create(root, root, root, {
      saved = saved,
      store = fakeStore(),
      character = "c1",
      placeAll = none,
      refresh = none,
    })
    meter.setCharacter("c1")
    meter.update(saved.appearance())
    local closed = fake.live(root)
    meter.openHistory()
    local history = fake.live(root)
    -- The fights button, in the top right corner of the meter.
    mouse.to(272 - 16, 14)
    mouse.down()
    mouse.up()
    assert.is_true(fake.live(root) > history)
    assert.are.same({ true, history }, { meter.escape(), fake.live(root) })
    assert.are.same({ true, closed }, { meter.escape(), fake.live(root) })
    assert.is_false(meter.escape())
  end)

  it("stays inside the game window as it is dragged, and moves back from the edge at once", function()
    local off = { x = 855 - 100, y = -100, anchorX = 0.5, anchorY = 1 }
    local store = fakeStore({ appearance = { meter = true, meterLocked = false }, layout = { meter = off } })
    local meter, saved = onHud(store, 1041, 1710)
    local layer = meter.element.layer
    local corner = { x = 1710 - 272, y = 1041 - 171 }
    local function pull(dx, dy)
      local at = fake.place(layer)
      mouse.pull(at.x + 60, at.y + 60, at.x + 60 + dx, at.y + 60 + dy, grab.follow)
    end
    assert.are.same(corner, fake.place(layer))
    pull(-30, -20)
    assert.are.same({ x = corner.x - 30, y = corner.y - 20 }, fake.place(layer))
    grab.cancel()
    mouse.up()
    assert.are.same({ corner, off }, { fake.place(layer), saved.positions().meter })
    pull(100, 90)
    assert.are.same(corner, fake.place(layer))
    mouse.up()
    assert.are.same({ x = 855 - 272, y = -171, anchorX = 0.5, anchorY = 1 }, saved.positions().meter)
    assert.are.same(saved.positions(), settings.load(store, 1041, 1710).positions())
    pull(-1, -1)
    mouse.up()
    assert.are.same({ x = corner.x - 1, y = corner.y - 1 }, fake.place(layer))
  end)

  it("moves by a drag once its padlock is open, saving its place as it is let go and not on Esc", function()
    local place = { x = 500, y = 300, anchorX = 0, anchorY = 0 }
    -- The same spot from the window's bottom centre, where the place of a part that is anchored to is kept from.
    local under = { x = 500 - 855, y = 300 - 1041, anchorX = 0.5, anchorY = 1 }
    local store = fakeStore({ appearance = { meter = true }, layout = { meter = place, player = under } })
    local meter, saved, placeAll = onHud(store)
    local layer = meter.element.layer
    local function pull(dx, dy)
      local at = fake.place(layer)
      mouse.pull(at.x + 60, at.y + 60, at.x + 60 + dx, at.y + 60 + dy, grab.follow)
    end
    local function savedPlace()
      local s = settings.load(store)
      return s.anchors().meter or s.positions().meter
    end

    pull(80, 25)
    mouse.up()
    assert.are.same({ 500, 300, place }, { layer.x, layer.y, savedPlace() })
    mouse.to(500 + 272 - 32, 300 + 171 - 8)
    mouse.down()
    mouse.up()
    assert.is_false(saved.appearance().meterLocked)
    pull(80.4, 0)
    -- A tick that places the HUD meanwhile keeps it under the cursor, and nothing is saved yet.
    placeAll()
    assert.are.same({ 580, 300, place }, { layer.x, layer.y, savedPlace() })
    mouse.up()
    assert.are.same({ x = 580, y = 300, anchorX = 0, anchorY = 0 }, savedPlace())
    pull(-300, 90)
    assert.is_true(grab.cancel())
    assert.are.same({ 580, 300 }, { layer.x, layer.y })
    mouse.up()
    -- Another mouse button puts it back too.
    pull(-300, 90)
    mouse.down()
    mouse.up()
    assert.are.same({ 580, 300, 580 }, { layer.x, layer.y, savedPlace().x })

    -- One anchored keeps its anchor, by a new gap and offset.
    saved.setAnchor("meter", { target = "player", side = "right", align = "top", gap = 10, offset = 5 })
    placeAll()
    pull(-3, 40)
    mouse.up()
    assert.are.same({ x = 607, y = 345 }, fake.place(layer))
    assert.are.same({ target = "player", side = "right", align = "top", gap = 7, offset = 45 }, savedPlace())
  end)

  it("has a width of its own again once a drag of its corner changes it", function()
    local store = fakeStore({ appearance = { meter = true, meterAbilities = true } })
    local meter, saved, placeAll, player = onHud(store)
    local element = meter.element
    saved.setMatch("meter", "player")
    player.bounds.w = 560
    placeAll()
    local followed = element.bounds.w
    local function drag(dx, dy)
      element.resize.start()
      element.resize.by(dx, dy)
      element.resize.finish()
      placeAll()
      return { saved.matchOf("meter"), element.bounds.w }
    end
    assert.are.same({ "player", 560 }, { drag(0, 60)[1], followed })
    assert.are.same({ false, 440 }, drag(-120, 0))
  end)

  it("gives what is as wide as it no width once it is turned off", function()
    local meter, saved, placeAll = onHud(fakeStore({ appearance = { meter = true } }))
    assert.is_true(meter.element.bounds.w > 0)
    saved.setAppearance("meter", false)
    meter.update(saved.appearance())
    placeAll()
    assert.are.equal(0, meter.element.bounds.w)
  end)
end)
