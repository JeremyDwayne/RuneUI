local fake = require("spec/support/fake_ui")
local fakeStore = require("spec/support/fake_store")
local savedgroups = require("src/savedgroups")
local settings = require("src/settings")
local style = require("src/style")
local view = require("src/view")

-- The default HUD's bars under a Rotation of 45 px icons, adrenaline matching its anchored parent. Returns { saved,
-- elements, icons(count), width(name), place() }: icons shows count icons in Rotation, place redraws after a change of
-- settings or bounds, and width is what name draws at, 0 with no room.
local function hud()
  local root = fake.component()
  local h = { saved = settings.load(fakeStore()), elements = view.resourceBars(root) }
  local e = h.elements
  e.stacks = view.stackGroup(root, h.saved.groupedStacks)
  local tooltip = view.tooltip(root)
  for _, group in ipairs({ savedgroups.GROUPS[1], savedgroups.GROUPS[2] }) do
    e[group.name] = view.cooldownGroup(root, tooltip)
    e[group.name].configure(savedgroups.bar(group))
  end
  function h.place()
    for _, name in ipairs({ "resource", "souls", "castbar", "globalbar" }) do
      e[name].setLook(style.look(h.saved.appearance(), nil, h.saved.bars()))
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
      bar.setLook(style.look(h.saved.appearance(), nil, h.saved.bars()))
    end
    if bar.conceal ~= nil and name ~= "major" and name ~= "rotation" then
      bar.conceal(false)
    end
  end
  e.resource.show({ fill = 0.5, text = "50%" })
  e.souls.show({ count = 1, max = 5, gold = 0 })
  e.castbar.conceal(true)
  e.globalbar.conceal(true)
  h.saved.setBar("resource", "match", "parent")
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
    assert.are.same({ 233, 233, 233, 233, 233 }, widths())
    h.icons(6)
    assert.are.same({ 280, 280, 280, 280, 280 }, widths())
    assert.are.equal(h.elements.rotation.layer.x + h.elements.rotation.bounds.x, h.elements.resource.layer.x)
    fake.writes = 0
    h.place()
    assert.are.equal(0, fake.writes)
    h.saved.setBar("resource", "match", false)
    h.place()
    assert.are.same({ 280, 278, 278, 278, 278 }, widths())
  end)

  it("passes a parent's width down through the bars, those that take no room, and the stack bars group", function()
    local h = hud()
    for _, name in ipairs({ "castbar", "souls" }) do
      h.saved.setBar(name, "match", "parent")
    end
    h.place()
    assert.are.same({ 233, 233 }, { h.width("souls"), h.width("castbar") })
    h.saved.setBar("souls", "match", false)
    h.saved.setBar("souls", "width", 200)
    h.place()
    assert.are.same({ 200, 200 }, { h.width("souls"), h.width("castbar") })
    h.elements.souls.conceal(false)
    h.place()
    assert.are.equal(233, h.width("castbar"))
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
      h.saved.setBar(name, "match", false)
      h.saved.setBar(name, "width", 200)
    end
    h.elements.souls.conceal(false)
    h.place()
    assert.are.same({ 200, 0 }, { h.width("stacks"), h.elements.stacks.bounds.h })
  end)

  it("reaches the row through a bar that matches adrenaline, as the global cooldown between them does", function()
    local h = hud()
    h.saved.setAnchor("globalbar", { target = "rotation", side = "bottom", align = "center", gap = 0, offset = 0 })
    h.saved.setAnchor("resource", { target = "globalbar", side = "bottom", align = "center", gap = 0, offset = 0 })
    h.place()
    assert.are.same({ 233, 233 }, { h.width("resource"), h.width("globalbar") })
  end)

  it("keeps its own width where bars match each other around a loop", function()
    local h = hud()
    h.saved.setBar("castbar", "match", "parent")
    h.saved.setAnchor("castbar", { target = "major", side = "bottom", align = "center", gap = 0, offset = 0 })
    h.saved.setAnchor("resource", { target = "castbar", side = "bottom", align = "center", gap = 0, offset = 0 })
    h.saved.setBar("castbar", "match", true)
    h.place()
    assert.are.same({ 278, 278 }, { h.width("resource"), h.width("castbar") })
  end)
end)
