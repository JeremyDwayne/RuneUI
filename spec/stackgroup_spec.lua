local fake = require("spec/support/fake_ui")
local fakeStore = require("spec/support/fake_store")
local settings = require("src/settings/settings")
local style = require("src/settings/style")
local view = require("src/elements/view")

-- An element w by h whose bounds start at x, y inside its layer.
local function element(root, w, h, x, y)
  return { layer = ui.Layer.new(root), bounds = { x = x or 0, y = y or 0, w = w, h = h }, fit = function() end }
end

-- The HUD's bars as boxes: an adrenaline bar, two stack bars showing, one with room for a label over it, and the cast
-- bar, over store's settings. Returns { saved, elements, arrange(), at(name) }, at giving where an element draws.
local function hud(store)
  local root = fake.component()
  local h = { saved = settings.load(store or fakeStore()) }
  h.elements = { resource = element(root, 278, 14), castbar = element(root, 278, 18) }
  for _, name in ipairs(h.saved.stackOrder()) do
    h.elements[name] = element(root, 0, 0)
  end
  h.elements.souls, h.elements.necrosis = element(root, 278, 6), element(root, 200, 8, 0, 3)
  h.elements.stacks = view.stackGroup(root, h.saved.groupedStacks)
  function h.elements.resource.look()
    return style.look(h.saved.appearance(), nil, h.saved.resourceBars())
  end
  function h.arrange()
    view.arrange(h.elements, h.saved.positions(), h.saved.anchors(), h.saved.homes())
  end
  function h.at(name)
    local e = h.elements[name]
    return { e.layer.x + e.bounds.x, e.layer.y + e.bounds.y }
  end
  h.arrange()
  return h
end

describe("the stack bars group", function()
  before_each(fake.reset)

  it("packs its bars centred under adrenaline in their order, with the cast bar under the last that shows", function()
    local h = hud()
    local left, top = h.at("resource")[1], h.at("resource")[2] + 14 + 2
    assert.are.same({ left, top }, h.at("souls"))
    assert.are.same({ left + 39, top + 8 }, h.at("necrosis"))
    assert.are.equal(top + 16 + 2, h.at("castbar")[2])
    h.saved.setStackOrder({ "necrosis", "souls" })
    h.arrange()
    assert.are.same({ top, top + 10 }, { h.at("necrosis")[2], h.at("souls")[2] })
    fake.writes = 0
    h.arrange()
    assert.are.equal(0, fake.writes)
  end)

  it("moves its bars with it, and leaves the cast bar under adrenaline once dragged away", function()
    local h = hud()
    local top = h.at("resource")[2] + 14 + 2
    local anchor = h.saved.anchors().stacks
    h.saved.setAnchor(
      "stacks",
      { target = "resource", side = "bottom", align = "center", gap = 7, offset = anchor.offset }
    )
    h.arrange()
    assert.are.same({ top + 5, top + 16 + 5 + 2 }, { h.at("souls")[2], h.at("castbar")[2] })
    h.saved.setAnchor("stacks", { target = "resource", side = "bottom", align = "center", gap = -200, offset = 0 })
    h.arrange()
    assert.are.same({ top - 202, top }, { h.at("souls")[2], h.at("castbar")[2] })
  end)

  it("puts each style's bars in a place of its own, starting where the shared one was", function()
    local store = fakeStore()
    local h = hud(store)
    h.saved.useStackStyle("magic")
    h.saved.setPosition("stacks", { x = 10, y = -500, anchorX = 0.5, anchorY = 1 })
    h.saved.setAnchor("stacks", nil)
    h.saved.setStacksPerStyle(true)
    assert.is_true(h.saved.useStackStyle("melee"))
    assert.are.equal(10, h.saved.positions().stacks.x)
    h.saved.setPosition("stacks", { x = 90, y = -500, anchorX = 0.5, anchorY = 1 })
    local later = settings.load(store)
    later.useStackStyle("magic")
    assert.are.equal(10, later.positions().stacks.x)
    later.useStackStyle("melee")
    assert.are.equal(90, later.positions().stacks.x)
    later.setStacksPerStyle(false)
    later.useStackStyle("magic")
    assert.are.same({ 90, false }, { later.positions().stacks.x, later.stacksPerStyle() })
  end)

  it("stays where it is in a style whose place hangs from something that now hangs from the group", function()
    local h = hud()
    h.saved.useStackStyle("magic")
    h.saved.setStacksPerStyle(true)
    h.saved.setAnchor("castbar", { target = "major", side = "bottom", align = "center", gap = 0, offset = 0 })
    h.saved.setAnchor("stacks", { target = "castbar", side = "bottom", align = "center", gap = 0, offset = 0 })
    h.saved.useStackStyle("melee")
    h.saved.setAnchor("castbar", { target = "stacks", side = "bottom", align = "center", gap = 0, offset = 0 })
    assert.is_false(h.saved.useStackStyle("magic"))
    assert.are.equal("resource", h.saved.anchors().stacks.target)
  end)

  it("takes every bar out clear of the others, and puts each back where the order has it, by either way", function()
    local store = fakeStore()
    local s = settings.load(store)
    local order = table.concat(s.stackOrder(), " ")
    local function takeOut()
      for _, name in ipairs(s.stackOrder()) do
        s.setStackAlone(name, true)
      end
      s = settings.load(store)
      assert.are.same({}, s.groupedStacks())
    end
    takeOut()
    local anchors = s.anchors()
    assert.are.same({ "stacks", 0, 14 }, { anchors.souls.target, anchors.souls.offset, anchors.necrosis.offset })
    s.setAnchor("castbar", { target = "souls", side = "bottom", align = "center", gap = 0, offset = 0 })
    for _, name in ipairs(s.stackOrder()) do
      s.setStackAlone(name, false)
    end
    assert.are.equal(order, table.concat(s.groupedStacks(), " "))
    assert.are.same({ nil, "stacks" }, { s.anchors().souls, s.anchors().castbar.target })
    takeOut()
    s.regroupStacks()
    assert.are.equal(order, table.concat(settings.load(store).groupedStacks(), " "))
    takeOut()
    s.setStackOrder({ "bow", "souls" })
    s.resetPositions()
    assert.are.equal(order, table.concat(settings.load(store).groupedStacks(), " "))
    assert.is_nil(s.anchors().souls)
  end)

  -- An anchor under target.
  local function under(target)
    return { target = target, side = "bottom", align = "center", gap = 0, offset = 0 }
  end

  it("puts a bar taken out of it at its own side, wherever it has been dragged from what it hangs from", function()
    local h = hud()
    for _, gap in ipairs({ 0, 80 }) do
      h.saved.setAnchor("stacks", { target = "resource", side = "right", align = "center", gap = gap, offset = 0 })
    end
    h.saved.setStackAlone("necrosis", true)
    h.arrange()
    assert.are.equal(h.at("stacks")[1] + h.elements.stacks.bounds.w + 4, h.at("necrosis")[1])
  end)

  it("goes back under adrenaline as the bar it hangs from is put in it, with the cast bar still under it", function()
    local h = hud()
    local before = { h.at("stacks"), h.at("castbar") }
    h.saved.setStackAlone("bow", true)
    h.saved.setAnchor("bow", nil)
    h.saved.setPosition("bow", { x = 300, y = -700, anchorX = 0.5, anchorY = 1 })
    h.saved.setAnchor("stacks", under("bow"))
    h.saved.setStackAlone("bow", false)
    h.arrange()
    assert.are.same(before, { h.at("stacks"), h.at("castbar") })
  end)

  it("keeps the cast bar under it as the added bar it hangs from is deleted", function()
    local h = hud()
    local name = h.saved.addCooldownBar()
    h.elements[name] = element(fake.component(), 40, 40)
    h.saved.setAnchor("stacks", under(name))
    h.arrange()
    local drop = h.at("castbar")[2] - h.at("stacks")[2]
    h.saved.deleteCooldownBar(name)
    h.elements[name] = nil
    h.arrange()
    assert.are.equal(drop, h.at("castbar")[2] - h.at("stacks")[2])
  end)

  it("starts under adrenaline in a style whose place hung from a bar that has gone", function()
    local h = hud()
    h.saved.useStackStyle("magic")
    h.saved.setStacksPerStyle(true)
    local name = h.saved.addCooldownBar()
    h.saved.setAnchor("stacks", under(name))
    h.saved.useStackStyle("melee")
    h.saved.deleteCooldownBar(name)
    h.saved.useStackStyle("magic")
    assert.are.same({ "resource", "resource" }, { h.saved.anchors().stacks.target, h.saved.homes().stacks.target })
  end)

  -- Empties every stack bar, as a style with none does.
  local function empty(h)
    for _, name in ipairs(h.saved.stackOrder()) do
      h.elements[name].bounds.w, h.elements[name].bounds.h = 0, 0
    end
    h.arrange()
  end

  it("keeps its place with no bars, for what is anchored to it, and takes no room where it started", function()
    local h = hud()
    empty(h)
    assert.are.equal(h.at("resource")[2] + 14 + 2, h.at("castbar")[2])
    h = hud()
    h.saved.setStackAlone("bow", true)
    h.elements.bow.bounds.w, h.elements.bow.bounds.h = 278, 6
    h.saved.setPosition("stacks", { x = 40, y = -600, anchorX = 0.5, anchorY = 1 })
    h.saved.setAnchor("stacks", nil)
    h.arrange()
    local alone = h.at("bow")
    h.elements.souls.bounds.h, h.elements.necrosis.bounds.h = 0, 0
    h.arrange()
    assert.are.same(alone, h.at("bow"))
  end)

  it("keeps under it what was anchored there once it had moved", function()
    local h = hud()
    h.saved.setPosition("stacks", { x = 40, y = -600, anchorX = 0.5, anchorY = 1 })
    h.saved.setAnchor("stacks", nil)
    h.arrange()
    assert.are.equal(h.at("resource")[2] + 14 + 2, h.at("castbar")[2])
    local anchor = under("stacks")
    anchor.follow = true
    h.saved.setAnchor("castbar", anchor)
    h.arrange()
    assert.are.equal(-600 + 16, h.at("castbar")[2])
  end)

  it("follows its home no further than itself, as when adrenaline is hung from what hangs from it", function()
    local h = hud()
    h.saved.setPosition("stacks", { x = 40, y = -600, anchorX = 0.5, anchorY = 1 })
    h.saved.setAnchor("stacks", nil)
    h.saved.setAnchor("resource", under("castbar"))
    h.arrange()
    assert.are.same({ -582, -564 }, { h.at("castbar")[2], h.at("resource")[2] })
  end)

  it("saves the one place it goes back to", function()
    local store = fakeStore()
    local s = settings.load(store)
    s.useStackStyle("melee")
    s.setStacksPerStyle(true)
    s.setAnchor("stacks", under("major"))
    s.useStackStyle("magic")
    s.setStacksPerStyle(false)
    assert.are.equal("resource", settings.load(store).anchors().stacks.target)
  end)

  it("keeps a style's free place as the bar it once hung from is deleted", function()
    local h = hud()
    h.saved.useStackStyle("magic")
    h.saved.setStacksPerStyle(true)
    local name = h.saved.addCooldownBar()
    h.saved.setAnchor("stacks", under(name))
    h.saved.setPosition("stacks", { x = 300, y = -700, anchorX = 0.5, anchorY = 1 })
    h.saved.setAnchor("stacks", nil)
    h.saved.useStackStyle("melee")
    h.saved.deleteCooldownBar(name)
    h.saved.useStackStyle("magic")
    assert.are.same({ 300, nil }, { h.saved.positions().stacks.x, h.saved.anchors().stacks })
  end)

  it("starts each bar taken out clear of those already out", function()
    local s = settings.load(fakeStore())
    s.setStackAlone("souls", true)
    s.setStackAlone("ammoStacks", true)
    s.setStackAlone("souls", false)
    s.setStackAlone("wenStacks", true)
    local spore, wen = s.anchors().ammoStacks, s.anchors().wenStacks
    assert.are.same({ "top", "top", true }, { spore.align, wen.align, wen.offset >= spore.offset + 14 })
  end)

  it("lines its bars up as it is aligned to its anchor", function()
    local h = hud()
    local anchor = under("resource")
    anchor.align = "left"
    h.saved.setAnchor("stacks", anchor)
    h.arrange()
    assert.are.equal(h.at("souls")[1], h.at("necrosis")[1])
  end)
end)
