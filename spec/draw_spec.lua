local fake = require("spec/support/fake_ui")
local colour = require("src/lib/colour")
local draw = require("src/ui/draw")

-- A component stand-in that counts property writes and SetPos calls.
local function fakeComponent()
  local writes = { props = 0, pos = 0 }
  local c = { writes = writes }
  function c.SetPos()
    writes.pos = writes.pos + 1
  end
  return setmetatable(c, {
    __newindex = function()
      writes.props = writes.props + 1
    end,
  })
end

describe("draw", function()
  it("skips a property write or move when the value is unchanged", function()
    local c = fakeComponent()
    draw.set(c, "hidden", true)
    draw.set(c, "hidden", true)
    draw.set(c, "hidden", false)
    draw.pos(c, 4, 8)
    draw.pos(c, 4, 8)
    draw.pos(c, 5, 8)
    draw.place(c, 5, 8, 0.5, 1)
    draw.place(c, 5, 8, 0.5, 1)
    draw.place(c, 5, 8, 0.5, 0)
    assert.are.same({ props = 2, pos = 4 }, c.writes)
  end)

  it("shows a buff icon as a sprite, or as an item for minus its id, skipping an unchanged icon", function()
    local calls = {}
    local c = setmetatable({
      SetAssociatedObject = function(_, objID)
        calls[#calls + 1] = "object=" .. objID
      end,
    }, {
      __newindex = function(_, k, v)
        calls[#calls + 1] = k .. "=" .. v
      end,
    })
    draw.icon(c, 30099)
    draw.icon(c, -49039)
    draw.icon(c, -49039)
    draw.icon(c, 30099)
    assert.are.same({ "sprite=30099", "object=49039", "object=-1", "sprite=30099" }, calls)
  end)

  it("retries a write the client refused", function()
    local attempts = 0
    local c = setmetatable({}, {
      __newindex = function()
        attempts = attempts + 1
        error("refused")
      end,
    })
    draw.set(c, "rgb", 1)
    draw.set(c, "rgb", 1)
    assert.are.equal(2, attempts)
  end)

  it("mirrors a changed label to its edge copies only while the edge is on", function()
    fake.reset()
    local parent = fake.component()
    local label = draw.edgedText(parent, draw.FONTS.body, ui.AlignMode.TOPLEFT, 10, 20, 50, 16)
    local function copies(predicate)
      local n = 0
      for _, c in ipairs(fake.created) do
        if c ~= label and c.parent == parent and fake.shown(c) and predicate(c) then
          n = n + 1
        end
      end
      return n
    end
    fake.writes = 0
    draw.set(label, "content", "1")
    assert.are.equal(1, fake.writes)
    assert.are.equal(
      0,
      copies(function()
        return true
      end)
    )

    draw.setEdge(label, 0x000000)
    assert.are.equal(
      4,
      copies(function(c)
        return c.content == "1" and c.rgb == 0x000000
      end)
    )
    assert.are.equal(
      1,
      copies(function(c)
        return c.x == 9 and c.y == 19
      end)
    )
    fake.writes = 0
    draw.set(label, "content", "2")
    draw.set(label, "content", "2")
    draw.setEdge(label, 0x000000)
    assert.are.equal(5, fake.writes)
    draw.pos(label, 30, 40)
    assert.are.equal(
      1,
      copies(function(c)
        return c.content == "2" and c.x == 31 and c.y == 41
      end)
    )

    draw.setEdge(label, nil)
    assert.are.equal(
      0,
      copies(function()
        return true
      end)
    )
    fake.writes = 0
    draw.set(label, "content", "3")
    assert.are.equal(1, fake.writes)
  end)

  it("draws a see-through colour at its opacity, over the component's own alpha and until a solid one", function()
    local part = draw.rect(fake.component(), 0xffffff, 0, 0, 10, 10)
    draw.set(part, "alpha", 0.5)
    draw.set(part, "rgb", colour.with(0x112233, 40))
    assert.are.same({ 0x112233, 0.2 }, { part.rgb, part.alpha })
    draw.set(part, "alpha", 1)
    assert.are.equal(0.4, part.alpha)
    fake.writes = 0
    draw.set(part, "rgb", colour.with(0x112233, 40))
    draw.set(part, "alpha", 1)
    assert.are.equal(0, fake.writes)
    draw.set(part, "rgb", 0x112233)
    assert.are.equal(1, part.alpha)
    assert.are.same({ 0x112233ff, 0x11223300 }, { draw.rgba(0x112233), draw.rgba(colour.with(0x112233, 0)) })
  end)

  it("hides the HUD's layers and then gives each its own state back", function()
    local shown, empty, other = {}, {}, {}
    draw.set(empty, "hidden", true)
    draw.hudLayer(shown)
    draw.hudLayer(empty)
    draw.set(shown, "hidden", false)
    draw.hideHud(true)
    assert.is_true(shown.hidden)
    assert.is_true(empty.hidden)
    draw.set(other, "hidden", false)
    assert.is_false(other.hidden)
    -- An element showing a layer while it is held leaves it hidden until the release, as does one built since.
    draw.set(empty, "hidden", false)
    assert.is_true(empty.hidden)
    local late = {}
    draw.hudLayer(late)
    assert.is_true(late.hidden)
    draw.hideHud(false)
    assert.is_false(shown.hidden)
    assert.is_false(empty.hidden)
    assert.is_false(late.hidden)
  end)

  it(
    "keeps a steady layer shown through a hold and at full through a fade, hiding it only when all are held",
    function()
      fake.reset()
      local layer = fake.component(fake.component())
      draw.hudLayer(layer, true)
      draw.set(layer, "hidden", false)
      local rect = draw.rect(layer, 0, 0, 0, 10, 10)
      local full = rect.alpha
      draw.set(rect, "alpha", 0.5)
      draw.hideHud(true)
      draw.fade(0.3)
      assert.is_false(layer.hidden)
      assert.are.equal(0.5, rect.alpha)
      local late = draw.rect(layer, 0, 0, 0, 10, 10)
      assert.are.equal(full, late.alpha)
      draw.set(late, "alpha", 0.8)
      assert.are.equal(0.8, late.alpha)
      draw.hideHud(true, true)
      assert.is_true(layer.hidden)
      draw.hideHud(false)
      draw.fade(1)
      assert.is_false(layer.hidden)
    end
  )

  it("writes nothing while the hold is unchanged", function()
    local c = fakeComponent()
    draw.hudLayer(c)
    draw.set(c, "hidden", false)
    draw.hideHud(true)
    draw.hideHud(true)
    draw.set(c, "hidden", false)
    draw.hideHud(false)
    draw.hideHud(false)
    assert.are.same({ props = 3, pos = 0 }, c.writes)
  end)

  it("keeps a layer's float round it on the front layer as it moves, sizes, hides and goes", function()
    fake.reset()
    local root = fake.component()
    local front, reach = draw.span(root), draw.FLOAT
    draw.setFront(root, front)
    local layer = draw.new(ui.Layer, draw.new(ui.Layer, root))
    draw.place(layer, 10, -20, 0.5, 1)
    draw.size(layer, 36, 30)
    draw.set(layer, "hidden", true)
    local float = draw.float(layer)
    local function at()
      return { float.x + reach.x, float.y + reach.y, float.width - 2 * reach.x, float.height - 2 * reach.y }
    end
    assert.are.same({ front, float }, { fake.parentOf(float), draw.float(layer) })
    assert.are.same({ { 10, -20, 36, 30 }, true }, { at(), float.hidden })
    draw.hudLayer(layer)
    draw.set(layer, "hidden", false)
    draw.place(layer, 11, -21, 0.5, 1)
    draw.size(layer, 72, 30)
    assert.are.same({ { 11, -21, 72, 30 }, false }, { at(), float.hidden })
    draw.hideHud(true)
    assert.is_true(float.hidden)
    draw.hideHud(false)
    draw.conceal(layer, true)
    assert.is_true(float.hidden)
    draw.conceal(layer, false)
    local label = draw.rect(float, 0, 0, 0, 10, 10)
    draw.fade(0.3)
    assert.is_near(0.3, label.alpha, 1e-9)
    draw.fade(1)
    local before = fake.live(root)
    draw.destroy(layer)
    assert.are.equal(before - 3, fake.live(root))
  end)

  it("keeps what is behind a layer on the back layer, showing while any layer it goes with does", function()
    fake.reset()
    local root = fake.component()
    local back = draw.span(root)
    draw.setBack(root, back)
    local first, second = draw.new(ui.Layer, root), draw.new(ui.Layer, root)
    draw.hudLayer(first)
    local behind = draw.behind(first)
    assert.are.same({ back, behind }, { fake.parentOf(behind), draw.behind(first) })
    draw.showWith(behind, { first, second })
    draw.set(first, "hidden", true)
    assert.is_false(behind.hidden)
    draw.set(second, "hidden", true)
    assert.is_true(behind.hidden)
    draw.set(first, "hidden", false)
    assert.is_false(behind.hidden)
    draw.showWith(behind, {})
    assert.is_true(behind.hidden)
    draw.showWith(behind, { first, second })
    draw.destroy(first)
    assert.are.equal(0, fake.live(back))
    fake.writes = 0
    draw.set(second, "hidden", false)
    assert.are.equal(1, fake.writes)
  end)

  -- Lua collects a component no code holds, and the client still draws it.
  it("reaches what no other code holds, until it is destroyed", function()
    local root = fake.component()
    local layer = draw.new(ui.Layer, root)
    draw.hudLayer(layer)
    draw.rect(layer, draw.COLOURS.border, 0, 0, 10, 10)
    fake.collect()
    draw.fade(0.5)
    draw.scale(root, 2)
    assert.are.same({ 0.5, 20 }, { fake.created[#fake.created].alpha, fake.created[#fake.created].width })
    draw.fade(1)
    local held = setmetatable({}, { __mode = "k" })
    local function watched(c)
      held[c] = true
      return c
    end
    watched(draw.rect(layer, draw.COLOURS.border, 0, 0, 10, 10))
    local before = #fake.created
    draw.drop(draw.edgedText(root, draw.FONTS.body, ui.AlignMode.CENTRE, 0, 0, 10, 10))
    for i = before + 1, #fake.created do
      watched(fake.created[i])
    end
    draw.destroy(layer)
    fake.reset()
    collectgarbage()
    assert.is_nil(next(held))
  end)

  it("lets go of what the callbacks of what it destroys hold, as the client keeps the callbacks", function()
    local root = fake.component()
    draw.setFront(root, draw.span(root))
    local layer = draw.new(ui.Layer, root)
    local kept, held = {}, setmetatable({}, { __mode = "k" })
    local function hooked(parent)
      local c = draw.rect(parent, 0, 0, 0, 10, 10)
      held[c] = true
      rawset(c, "Subscribe", function(_, _, callback)
        kept[#kept + 1] = callback
      end)
      for _, hook in ipairs({ "ONCLICK", "ONMOUSEOVER" }) do
        local rows = {}
        held[rows] = true
        draw.on(c, hook, function()
          rows[1] = true
        end)
      end
      return c
    end
    hooked(layer)
    hooked(draw.float(layer))
    draw.drop(hooked(root))
    -- Only the client holds the components now, as it does a button's hit area.
    fake.reset()
    collectgarbage()
    draw.destroy(layer)
    collectgarbage()
    for _, callback in ipairs(kept) do
      callback()
    end
    assert.are.same({ 6, nil }, { #kept, next(held) })
  end)

  it("puts a float beside its layer where nothing gave their root a front, as on a preview", function()
    local stage = fake.component()
    local layer = draw.new(ui.Layer, stage)
    draw.pos(layer, 4, 5)
    local float = draw.float(layer)
    assert.are.same({ stage, 4 - draw.FLOAT.x, 5 - draw.FLOAT.y }, { fake.parentOf(float), float.x, float.y })
  end)

  describe("fade", function()
    after_each(function()
      draw.fade(1)
    end)

    -- A HUD layer on a root, with a rect at alpha 0.5 and a label on a layer under it, and a rect on
    -- another layer of the root.
    local function layers()
      fake.reset()
      local root = fake.component()
      local layer = fake.component(root)
      draw.hudLayer(layer)
      local rect = draw.rect(layer, 0, 0, 0, 10, 10)
      draw.set(rect, "alpha", 0.5)
      local label = draw.text(draw.new(ui.Layer, layer), draw.FONTS.body, ui.AlignMode.TOPLEFT, 0, 0, 10, 10)
      local outside = draw.rect(fake.component(root), 0, 0, 0, 10, 10)
      return rect, label, outside
    end

    it("fades every component built on a HUD layer by its own alpha, and restores it at full", function()
      local rect, label, outside = layers()
      draw.fade(0.3)
      assert.is_near(0.15, rect.alpha, 1e-9)
      assert.is_near(0.3, label.alpha, 1e-9)
      assert.is_nil(outside.alpha)
      -- An element setting an alpha while faded gets it scaled.
      draw.set(rect, "alpha", 0.8)
      assert.is_near(0.24, rect.alpha, 1e-9)
      draw.set(outside, "alpha", 0.8)
      assert.are.equal(0.8, outside.alpha)
      draw.fade(1)
      assert.are.same({ 0.8, 1, 0.8 }, { rect.alpha, label.alpha, outside.alpha })
    end)

    it("fades a component built on a HUD layer while faded, as a tile's queued border is", function()
      local _, label = layers()
      draw.fade(0.3)
      local late = draw.rect(label, 0, 0, 0, 10, 10)
      local outside = draw.rect(fake.component(), 0, 0, 0, 10, 10)
      assert.is_near(0.3, late.alpha, 1e-9)
      assert.is_nil(outside.alpha)
      draw.fade(1)
      assert.are.equal(1, late.alpha)
    end)

    it("writes nothing while the fade is unchanged and an element sets the same alpha again", function()
      local rect = layers()
      draw.fade(0.3)
      fake.writes = 0
      draw.fade(0.3)
      draw.set(rect, "alpha", 0.5)
      assert.are.equal(0, fake.writes)
    end)

    it("fades a label's edge copies by the label's own alpha, as the edge turns on while faded", function()
      fake.reset()
      local layer = fake.component(fake.component())
      draw.hudLayer(layer)
      local label = draw.edgedText(layer, draw.FONTS.body, ui.AlignMode.TOPLEFT, 0, 0, 10, 10)
      draw.set(label, "alpha", 0.5)
      draw.fade(0.5)
      draw.setEdge(label, 0x000000)
      draw.set(label, "content", "1")
      local copies = {}
      for _, c in ipairs(fake.created) do
        if c ~= label and c.content == "1" then
          copies[#copies + 1] = c
        end
      end
      assert.are.equal(4, #copies)
      for _, copy in ipairs(copies) do
        assert.are.equal(0.25, copy.alpha)
      end
      draw.set(label, "alpha", 1)
      draw.fade(1)
      for _, copy in ipairs(copies) do
        assert.are.equal(1, copy.alpha)
      end
      assert.are.equal(1, label.alpha)
    end)
  end)

  it("builds a stand-in for a refused create, which takes writes, calls and children without the client", function()
    fake.reset()
    local logged = 0
    local realLog = _G.log
    _G.log = function()
      logged = logged + 1
    end
    local root = fake.component()
    fake.limit = 1
    local function first()
      draw.new(ui.Layer, root)
    end
    assert.is_true(draw.whole(first))
    local held = setmetatable({}, { __mode = "k" })
    local whole = draw.whole(function()
      local layer = draw.new(ui.Layer, root)
      draw.set(layer, "hidden", true)
      layer:SetPos(4, 8)
      local child = draw.rect(layer, draw.COLOURS.border, 0, 0, 10, 10)
      draw.on(child, "ONCLICK", function() end)
      held[child] = true
      draw.new(ui.Rectangle, root)
    end)
    _G.log = realLog
    collectgarbage()
    assert.is_nil(next(held))
    assert.is_false(whole)
    assert.are.equal(1, fake.live(root))
    assert.are.equal(1, logged)
  end)

  it("tells a build of a create refused in one it ran, and not of one refused before it", function()
    fake.reset()
    local root = fake.component()
    fake.limit = 1
    local function two()
      draw.new(ui.Layer, root)
      draw.new(ui.Layer, root)
    end
    assert.is_false(draw.whole(function()
      assert.is_false(draw.whole(two))
      assert.is_true(draw.whole(function() end))
    end))
    assert.is_true(draw.whole(function() end))
  end)
end)

describe("draw.fadeLayer", function()
  it("fades what one steady layer holds on its own, new alphas included, and puts it back", function()
    fake.reset()
    local layer = draw.new(ui.Layer, fake.component())
    local part = draw.rect(layer, 0xffffff, 0, 0, 10, 10)
    local clear = draw.rect(layer, 0xffffff, 0, 0, 10, 10)
    draw.hudLayer(layer, true)
    draw.fadeLayer(layer, 0.5)
    assert.are.equal(0.5, part.alpha)
    draw.set(clear, "alpha", 0.4)
    assert.are.equal(0.2, clear.alpha)
    assert.are.equal(0.5, draw.rect(layer, 0xffffff, 0, 0, 10, 10).alpha)
    fake.writes = 0
    draw.fadeLayer(layer, 0.5)
    assert.are.equal(0, fake.writes)
    draw.fadeLayer(layer, nil)
    assert.are.same({ 1, 0.4 }, { part.alpha, clear.alpha })
  end)

  it("conceals a layer over what its element and draw.hideHud set, giving it back their state", function()
    fake.reset()
    local layer = draw.new(ui.Layer, fake.component())
    draw.hudLayer(layer)
    draw.conceal(layer, true)
    draw.set(layer, "hidden", false)
    draw.hideHud(false)
    assert.is_true(layer.hidden)
    draw.set(layer, "hidden", true)
    draw.conceal(layer, false)
    assert.is_true(layer.hidden)
    draw.set(layer, "hidden", false)
    assert.is_false(layer.hidden)
  end)

  it("says whether a layer has room for more components, leaving none behind", function()
    local root = fake.component()
    fake.limit = 10
    assert.are.same({ true, false, 0 }, { draw.room(root, 10), draw.room(root, 11), fake.live(root) })
  end)
end)
