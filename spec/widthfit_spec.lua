local fake = require("spec/support/fake_ui")
local bardefs = require("src/settings/bardefs")
local fakeStore = require("spec/support/fake_store")
local savedcooldownbars = require("src/settings/savedcooldownbars")
local settings = require("src/settings/settings")
local style = require("src/settings/style")
local timerbars = require("src/settings/timerbars")
local view = require("src/elements/view")
local widthfit = require("src/elements/widthfit")

-- The default HUD's bars under a Rotation of 40 px icons. Returns { saved, elements, icons(count), width(name),
-- place() }: icons shows count icons in Rotation, place redraws after a change of settings or bounds, and width is what
-- name draws at, 0 with no room.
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
    local look = style.look(h.saved.appearance(), nil, h.saved.resourceBars())
    for _, def in ipairs(bardefs.BARS) do
      e[def.name].setLook(look)
    end
    if e.player ~= nil then
      e.player.setLook(look)
    end
    view.arrange(e, h.saved)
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
  for _, def in ipairs(bardefs.BARS) do
    e[def.name].conceal(false)
  end
  e.resource.show({ fill = 0.5, text = "50%" })
  e.souls.show({ count = 1, max = 5, gold = 0 })
  e.castbar.conceal(true)
  e.globalbar.conceal(true)
  h.icons(5)
  return h
end

describe("widthfit", function()
  before_each(fake.reset)

  it("draws adrenaline and the bars around it as wide as the icons of the row it is anchored to", function()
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
    h.saved.setMatch("resource", false)
    h.place()
    assert.are.same({ 250, 278, 278, 278, 278 }, widths())
  end)

  it("passes a width down through the bars, those that take no room, and the stack bars group", function()
    local h = hud()
    h.saved.setMatch("souls", false)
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

  it("follows a part anchored to at a side, and adrenaline for a bar anchored to nothing", function()
    local h = hud()
    h.saved.setAnchor("resource", { target = "rotation", side = "right", align = "top", gap = 0, offset = 0 })
    h.saved.setAnchor("globalbar", nil)
    h.place()
    assert.are.same({ 208, 208 }, { h.width("resource"), h.width("globalbar") })
    h.saved.setAnchor("resource", nil)
    h.place()
    assert.are.same({ 278, 278 }, { h.width("resource"), h.width("globalbar") })
  end)

  it("keeps the cast bar's width under a stack bars group moved away or free", function()
    local h = hud()
    h.saved.setMatch("souls", false)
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

  it("gives a bar under a stack bars group that is beside a part adrenaline's width", function()
    local h = hud()
    h.elements.major.update({ { key = "A", name = "A", initials = "A", ready = true } })
    h.saved.setAnchor("stacks", { target = "major", side = "right", align = "top", gap = 0, offset = 0 })
    h.place()
    assert.are.same({ 120, 208, 208 }, { h.width("souls"), h.width("castbar"), h.width("resource") })
  end)

  it("goes on to what an empty row is anchored to", function()
    local h = hud()
    h.elements.major.update({ { key = "A", name = "A", initials = "A", ready = true } })
    h.icons(0)
    assert.are.equal(120, h.width("resource"))
  end)

  it("keeps an empty stack bars group as wide as its bars", function()
    local h = hud()
    for _, name in ipairs(h.saved.groupedStacks()) do
      h.saved.setMatch(name, false)
      h.saved.setResourceBar(name, "width", 210)
    end
    h.elements.souls.conceal(false)
    h.place()
    assert.are.same({ 210, 0 }, { h.width("stacks"), h.elements.stacks.bounds.h })
  end)

  it("holds the width picked from the stack bars group while its bars hide", function()
    local h = hud()
    for _, name in ipairs(h.saved.groupedStacks()) do
      h.saved.setMatch(name, false)
      h.saved.setResourceBar(name, "width", 210)
    end
    h.saved.setMatch("castbar", "stacks")
    h.place()
    assert.are.equal(210, h.width("castbar"))
    h.elements.souls.conceal(false)
    h.place()
    assert.are.equal(210, h.width("castbar"))
  end)

  it("fits a frame to a row it is not anchored to, and a row's icons to a frame", function()
    local h = hud()
    local e, saved = h.elements, h.saved
    e.player = view.playerFrame(fake.component())
    saved.setAppearance("playerWidth", 300)
    saved.setAnchor("player", { target = "major", side = "bottom", align = "center", gap = 0, offset = 0 })
    saved.setMatch("player", "rotation")
    h.place()
    assert.are.equal(208, h.width("player"))
    h.icons(6)
    assert.are.equal(250, h.width("player"))
    saved.setMatch("player", false)
    saved.setMatch("rotation", "player")
    h.place()
    local own = h.width("player")
    -- Six icons with the 2 px between each, and what is over between them.
    local size = (own - 5 * 2) // 6
    assert.are.same({ 300, 300, size, size }, { own, h.width("rotation"), e.rotation.width(), e.rotation.box(1).h })
    local first, last = e.rotation.box(1), e.rotation.box(6)
    assert.are.equal(300, last.x + last.w - first.x)
    saved.setMatch("rotation", false)
    h.place()
    assert.are.equal(250, h.width("rotation"))
  end)

  it("keeps a part's own size while the one it follows is empty", function()
    local h = hud()
    local e = h.elements
    e.player = view.playerFrame(fake.component())
    h.saved.setMatch("player", "rotation")
    h.icons(0)
    assert.are.equal(250, h.width("player"))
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
    h.saved.setAnchor("targetDebuffs", nil)
    assert.are.same({ 180, 250 }, widths(180))
  end)

  it("settles bars that follow each other around a loop, each at adrenaline's own width", function()
    local h = hud()
    h.saved.setAnchor("castbar", { target = "major", side = "bottom", align = "center", gap = 0, offset = 0 })
    h.saved.setAnchor("resource", { target = "castbar", side = "bottom", align = "center", gap = 0, offset = 0 })
    h.saved.setMatch("castbar", "resource")
    h.place()
    assert.are.same({ 278, 278 }, { h.width("resource"), h.width("castbar") })
  end)

  it("takes adrenaline's new width at once by a stack bars group with no bars in it", function()
    local h = hud()
    for _, name in ipairs(h.saved.stackOrder()) do
      h.saved.setStackAlone(name, true)
      h.saved.setMatch(name, false)
    end
    h.saved.setMatch("castbar", "stacks")
    h.place()
    h.icons(6)
    assert.are.same({ 250, 250 }, { h.width("resource"), h.width("castbar") })
  end)

  it("settles a loop through an empty stack bars group alike whatever else follows adrenaline", function()
    local h = hud()
    for _, name in ipairs(h.saved.stackOrder()) do
      h.saved.setStackAlone(name, true)
      h.saved.setMatch(name, false)
    end
    h.saved.setResourceBar("resource", "width", 200)
    h.saved.setResourceBar("castbar", "width", 300)
    h.saved.setAnchor("castbar", nil)
    h.saved.setAnchor("resource", { target = "castbar", side = "bottom", align = "center", gap = 0, offset = 0 })
    h.saved.setMatch("castbar", "stacks")
    h.place()
    local before = { h.width("resource"), h.width("castbar") }
    h.saved.setMatch("bow", "resource")
    h.place()
    assert.are.same(before, { h.width("resource"), h.width("castbar") })
  end)

  it("settles every loop by the same one of its parts", function()
    local elements, anchors = {}, {}
    local function part(name, own, target)
      local bounds = { w = own }
      elements[name] = {
        bounds = bounds,
        fit = function(w)
          bounds.w = w or own
        end,
      }
      anchors[name] = { target = target, side = "bottom" }
    end
    for i = 1, 20 do
      part("a" .. i, 100, "b" .. i)
      part("b" .. i, 200, "a" .. i)
    end
    widthfit.fit(elements, anchors, {}, function()
      return "anchor"
    end)
    for i = 1, 20 do
      assert.are.same({ 200, 200 }, { elements["a" .. i].bounds.w, elements["b" .. i].bounds.w })
    end
  end)
end)
