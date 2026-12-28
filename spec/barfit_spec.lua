local fake = require("spec/support/fake_ui")
local fakeStore = require("spec/support/fake_store")
local savedcooldownbars = require("src/settings/savedcooldownbars")
local settings = require("src/settings/settings")
local style = require("src/settings/style")
local timerbars = require("src/settings/timerbars")
local view = require("src/elements/view")

-- The default HUD's bars under a Rotation of 40 px icons. Returns { saved,
-- elements, icons(count), width(name), place() }: icons shows count icons in Rotation, place redraws after a change
-- of settings or bounds, and width is what name draws at, 0 with no room.
local function hud()
  local root = fake.component()
  local h = { saved = settings.load(fakeStore()), elements = view.resourceBars(root) }
  local e = h.elements
  e.stacks = view.stackGroup(root, h.saved.groupedStacks)
  local tooltip = view.tooltip(root)
  for _, default in ipairs({ savedcooldownbars.BUILT_IN[1], savedcooldownbars.BUILT_IN[2] }) do
    e[default.name] = view.cooldownBar(root, tooltip)
    e[default.name].configure(savedcooldownbars.bar(default))
  end
  function h.place()
    for _, name in ipairs({ "resource", "souls", "castbar", "globalbar" }) do
      e[name].setLook(style.look(h.saved.appearance(), nil, h.saved.resourceBars()))
    end
    view.arrange(e, h.saved.positions(), h.saved.anchors(), h.saved.homes())
  end
  function h.icons(count)
    local tiles = {}
    for i = 1, count do
      tiles[i] = { key = "K" .. i, name = "K", initials = "K", ready = true }
    end
    e.rotation.update(tiles)
    h.place()
  end
  function h.width(name)
    return e[name].bounds.w
  end
  for name, bar in pairs(e) do
    if bar.setLook ~= nil and name ~= "major" and name ~= "rotation" then
      bar.setLook(style.look(h.saved.appearance(), nil, h.saved.resourceBars()))
    end
    if bar.conceal ~= nil and name ~= "major" and name ~= "rotation" then
      bar.conceal(false)
    end
  end
  e.resource.show({ fill = 0.5, text = "50%" })
  e.souls.show({ count = 1, max = 5, gold = 0 })
  e.castbar.conceal(true)
  e.globalbar.conceal(true)
  h.icons(5)
  return h
end

describe("barfit", function()
  before_each(fake.reset)

  it("draws adrenaline and the bars that match it as wide as the icons of the row it is anchored to", function()
    local h = hud()
    local function widths()
      return { h.width("rotation"), h.width("resource"), h.width("globalbar"), h.width("souls"), h.width("castbar") }
    end
    assert.are.same({ 208, 208, 208, 208, 208 }, widths())
    h.icons(6)
    assert.are.same({ 250, 250, 250, 250, 250 }, widths())
    local rotation, bar = h.elements.rotation, h.elements.resource
    assert.are.equal(rotation.layer.x + rotation.bounds.x, bar.layer.x + bar.origin.x)
    fake.writes = 0
    h.place()
    assert.are.equal(0, fake.writes)
    h.saved.setResourceBar("resource", "match", false)
    h.place()
    assert.are.same({ 250, 278, 278, 278, 278 }, widths())
  end)

  it("passes a parent's width down through the bars, those that take no room, and the stack bars group", function()
    local h = hud()
    for _, name in ipairs({ "castbar", "souls" }) do
      h.saved.setResourceBar(name, "match", "parent")
    end
    h.place()
    assert.are.same({ 208, 208 }, { h.width("souls"), h.width("castbar") })
    h.saved.setResourceBar("souls", "match", false)
    h.saved.setResourceBar("souls", "width", 210)
    h.place()
    -- The cast bar keeps the column's width, which stays as the stack bars come and go, unless it follows them.
    assert.are.same({ 210, 208 }, { h.width("souls"), h.width("castbar") })
    local under = { target = "stacks", side = "bottom", align = "center", gap = 0, offset = 0, follow = true }
    h.saved.setAnchor("castbar", under)
    h.place()
    assert.are.equal(210, h.width("castbar"))
    h.elements.souls.conceal(false)
    h.place()
    assert.are.equal(208, h.width("castbar"))
  end)

  it("matches adrenaline where a bar has no parent, and under a stack bars group moved away or free", function()
    local h = hud()
    local beside = { target = "major", side = "right", align = "top", gap = 0, offset = 0 }
    h.saved.setAnchor("globalbar", beside)
    h.saved.setStackAlone("souls", true)
    h.place()
    assert.are.same({ 208, 208 }, { h.width("globalbar"), h.width("souls") })
    h.saved.setStackAlone("souls", false)
    h.saved.setResourceBar("souls", "match", false)
    h.saved.setResourceBar("souls", "width", 150)
    h.saved.setAnchor("stacks", { target = "resource", side = "bottom", align = "center", gap = 300, offset = 0 })
    h.place()
    assert.are.same({ 150, 208 }, { h.width("souls"), h.width("castbar") })
    h.saved.setPosition("stacks", { x = 90, y = -700, anchorX = 0.5, anchorY = 1 })
    h.saved.setAnchor("stacks", nil)
    h.place()
    assert.are.same({ 150, 208 }, { h.width("souls"), h.width("castbar") })
    h.elements.souls.conceal(false)
    h.place()
    assert.are.equal(208, h.width("castbar"))
  end)

  it("goes on to what an empty row is anchored to, and keeps its own width with no parent above or below", function()
    local h = hud()
    h.elements.major.update({ { key = "A", name = "A", initials = "A", ready = true } })
    h.icons(0)
    assert.are.equal(120, h.width("resource"))
    h.icons(5)
    h.saved.setAnchor("resource", { target = "rotation", side = "right", align = "top", gap = 0, offset = 0 })
    h.place()
    assert.are.equal(278, h.width("resource"))
    h.saved.setAnchor("resource", nil)
    h.place()
    assert.are.equal(278, h.width("resource"))
  end)

  it("keeps an empty stack bars group as wide as its bars", function()
    local h = hud()
    for _, name in ipairs(h.saved.groupedStacks()) do
      h.saved.setResourceBar(name, "match", false)
      h.saved.setResourceBar(name, "width", 210)
    end
    h.elements.souls.conceal(false)
    h.place()
    assert.are.same({ 210, 0 }, { h.width("stacks"), h.elements.stacks.bounds.h })
  end)

  it("reaches the row through a bar that matches adrenaline, as the global cooldown between them does", function()
    local h = hud()
    h.saved.setAnchor("globalbar", { target = "rotation", side = "bottom", align = "center", gap = 0, offset = 0 })
    h.saved.setAnchor("resource", { target = "globalbar", side = "bottom", align = "center", gap = 0, offset = 0 })
    h.place()
    assert.are.same({ 208, 208 }, { h.width("resource"), h.width("globalbar") })
  end)

  it("fits a debuff row's bars to the unit frame it hangs from, and to one with none keeps their own", function()
    local h = hud()
    local e = h.elements
    local root = fake.component()
    e.target = view.targetFrame(root)
    e.targetDebuffs = view.buffRow(root, view.BUFF_ROWS.targetDebuffs, view.tooltip(root), function()
      return {}
    end)
    local timers = h.saved.buffTimers("targetDebuffs")
    h.saved.setBuffTimer("targetDebuffs", "show", "bars")
    local debuffs = { { sprite = 30098, text = "9", left = 9, full = 20 } }
    local function widths(frameW)
      h.saved.setAppearance("targetWidth", frameW)
      e.target.setLook(style.look(h.saved.appearance(), nil, h.saved.resourceBars()))
      e.targetDebuffs.update(debuffs, timers)
      h.place()
      return { h.width("target"), h.width("targetDebuffs") }
    end
    assert.are.same({ 180, 180 }, widths(180))
    assert.are.same({ 620, 620 }, widths(620))
    -- Narrower than a bar can be.
    assert.are.same({ 40, timerbars.WIDTH.min }, widths(40))
    h.saved.setAnchor("targetDebuffs", { target = "target", side = "right", align = "top", gap = 0, offset = 0 })
    assert.are.same({ 620, 250 }, widths(620))
    h.saved.setAnchor("targetDebuffs", nil)
    assert.are.same({ 180, 250 }, widths(180))
  end)

  it("keeps its own width where bars match each other around a loop", function()
    local h = hud()
    h.saved.setResourceBar("castbar", "match", "parent")
    h.saved.setAnchor("castbar", { target = "major", side = "bottom", align = "center", gap = 0, offset = 0 })
    h.saved.setAnchor("resource", { target = "castbar", side = "bottom", align = "center", gap = 0, offset = 0 })
    h.saved.setResourceBar("castbar", "match", true)
    h.place()
    assert.are.same({ 278, 278 }, { h.width("resource"), h.width("castbar") })
  end)
end)
