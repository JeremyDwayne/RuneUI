local fake = require("spec/support/fake_ui")
local fakeStore = require("spec/support/fake_store")
local draw = require("src/ui/draw")
local gameframe = require("src/elements/gameframe")
local id = require("src/data/gameids")
local outerborder = require("src/settings/outerborder")
local samples = require("spec/support/samples")
local settings = require("src/settings/settings")
local style = require("src/settings/style")
local tileborder = require("src/settings/tileborder")
local view = require("src/elements/view")

local GAP = 6

describe("the outer borders of the HUD", function()
  local root, saved, elements

  -- The bars of a small HUD, all of them on the screen: Rotation, adrenaline under it with the global cooldown over
  -- that, and the cast bar.
  before_each(function()
    fake.reset()
    root = fake.component()
    root.width, root.height = 1920, 1080
    draw.setBack(root, draw.span(root))
    saved = settings.load(fakeStore(), 1080, 1920)
    elements = { rotation = samples.cooldownBar(40, 9, nil, root), player = view.playerFrame(root) }
    for _, name in ipairs({ "resource", "globalbar", "castbar" }) do
      elements[name] = view.resourceBar(root, name)
      draw.set(elements[name].layer, "hidden", false)
    end
    elements.rotation.update(samples.readyTiles(9))
    saved.setAnchor("rotation", nil)
    for _, each in ipairs({ { "resource", "rotation", "bottom", GAP }, { "globalbar", "resource", "top", 0 } }) do
      saved.setAnchor(each[1], { target = each[2], side = each[3], align = "center", gap = each[4], offset = 0 })
    end
    saved.setAnchor("castbar", { target = "resource", side = "bottom", align = "center", gap = 1, offset = 0 })
    saved.setAnchor("player", { target = "castbar", side = "bottom", align = "center", gap = GAP, offset = 0 })
  end)

  local function arrange(outer)
    saved.setAppearance("hudBorder", outer and tileborder.OUTER[outer])
    view.setLook(elements, style.look(saved.appearance(), nil, saved.resourceBars()))
    view.arrange(elements, saved)
  end

  -- The box name's element shows in, from the top left of the screen.
  local function boxOf(name)
    local element = elements[name]
    local at, b, origin = fake.place(element.layer), element.bounds, element.origin or { x = 0, y = 0 }
    return { x = at.x + b.x + origin.x, y = at.y + b.y + origin.y, w = b.w, h = b.h }
  end

  -- The space between the foot of upper and the top of lower.
  local function between(upper, lower)
    local a, b = boxOf(upper), boxOf(lower)
    return b.y - a.y - a.h
  end

  local function shownBorders()
    local out = {}
    for name, element in pairs(elements) do
      out[#out + 1] = element.frame and fake.shown(element.frame.layer) and name or nil
    end
    table.sort(out)
    return out
  end

  it("go behind bars stacked at one width as one, with what hangs from them clear of it", function()
    local function spaces()
      return { between("rotation", "globalbar"), between("globalbar", "resource"), between("resource", "castbar") }
    end
    arrange()
    local before, under = spaces(), between("castbar", "player")
    assert.are.same({}, shownBorders())
    arrange("gilded")
    local reach = outerborder.reach(tileborder.OUTER.gilded).side
    assert.are.same({ "player", "rotation" }, shownBorders())
    assert.are.same(before, spaces())
    assert.are.equal(under + 2 * reach, between("castbar", "player"))
    -- The border goes from over the first bar to under the last.
    local layer = elements.rotation.frame.layer
    local at, first, last = fake.place(layer), boxOf("rotation"), boxOf("castbar")
    assert.are.equal(first.y - reach, at.y)
    assert.is_true(at.y + layer.height >= last.y + last.h + reach)
    arrange()
    assert.are.same({}, shownBorders())
    assert.are.equal(under, between("castbar", "player"))
  end)

  it("shrink to the bars that show and grow as one does, with no bar moved", function()
    local reach = outerborder.reach(tileborder.OUTER.window).side
    arrange("window")
    local places = { boxOf("rotation"), boxOf("castbar"), boxOf("player") }
    -- Checks that Rotation's border goes from first to last.
    local function goesRound(first, last)
      local layer, top, foot = elements.rotation.frame.layer, boxOf(first), boxOf(last)
      local y = fake.place(layer).y
      assert.are.same({ top.y - reach, foot.y + foot.h + reach }, { y, y + layer.height }, first .. " to " .. last)
    end
    goesRound("rotation", "castbar")
    elements.castbar.update(nil)
    goesRound("rotation", "resource")
    draw.set(elements.rotation.layer, "hidden", true)
    goesRound("globalbar", "resource")
    elements.globalbar.setGlobal(0, nil)
    goesRound("resource", "resource")
    elements.castbar.update({ start = 1, ticksLeft = 4, duration = 2.4, name = "Snipe" })
    goesRound("resource", "castbar")
    assert.are.same(places, { boxOf("rotation"), boxOf("castbar"), boxOf("player") })
  end)

  it("keep to the bars that show while the world map hides them all", function()
    view.hudLayers(elements)
    elements.castbar.update(nil)
    arrange("window")
    local layer = elements.rotation.frame.layer
    local height = layer.height
    draw.hideHud(true, true)
    assert.are.same({ {}, height }, { shownBorders(), layer.height })
    elements.castbar.update({ start = 1, ticksLeft = 4, duration = 2.4, name = "Snipe" })
    draw.hideHud(false)
    assert.are.same({ "player", "rotation" }, shownBorders())
    assert.is_true(layer.height > height)
    -- Edit mode can hide one that lies over another.
    draw.conceal(elements.castbar.layer, true)
    assert.are.equal(height, layer.height)
    draw.conceal(elements.castbar.layer, false)
  end)

  it("clear what bars of another width hang from, by the bar between the two as well", function()
    for _, name in ipairs({ "resource", "globalbar", "castbar" }) do
      saved.setMatch(name, false)
      elements[name].fit(240)
    end
    arrange()
    local before = between("rotation", "globalbar")
    arrange("gilded")
    assert.are.same({ "player", "resource", "rotation" }, shownBorders())
    assert.are.equal(before + 2 * outerborder.reach(tileborder.OUTER.gilded).side, between("rotation", "globalbar"))
  end)

  it("keep a bar in line as far off as its gap says, in one border until it has room for its own", function()
    local room = 2 * outerborder.reach(tileborder.OUTER.gilded).side
    for _, each in ipairs({ { 0, 1 }, { 5, 1 }, { room, 1 }, { room + 1, 2 }, { 40, 2 } }) do
      local gap, borders = table.unpack(each)
      saved.setAnchor("castbar", { target = "resource", side = "bottom", align = "center", gap = gap, offset = 0 })
      arrange("gilded")
      assert.are.equal(gap, between("resource", "castbar"))
      assert.are.equal(borders + 1, #shownBorders(), gap)
    end
  end)

  it("leave a bar with another border out, and share none past it", function()
    saved.setResourceBar("resource", "border", tileborder.NONE)
    arrange("gilded")
    assert.are.same({ "castbar", "globalbar", "player", "rotation" }, shownBorders())
  end)

  it("leave out a part with nothing in it now", function()
    elements.player.bare = true
    arrange("gilded")
    assert.are.same({ "rotation" }, shownBorders())
  end)

  it("stay with the bars that stay, once the stack bars between them are dragged away or hide", function()
    for _, name in ipairs({ "souls", "necrosis" }) do
      elements[name] = view.resourceBar(root, name)
      elements[name].show({ count = 1, max = 3, gold = 0 })
    end
    elements.stacks = view.stackGroup(root, function()
      return { "souls", "necrosis" }
    end)
    saved.setAnchor("stacks", { target = "resource", side = "bottom", align = "center", gap = 1, offset = 0 })
    saved.setAnchor("castbar", { target = "stacks", side = "bottom", align = "center", gap = 1, offset = 0 })
    arrange("gilded")
    assert.are.same({ "player", "rotation" }, shownBorders())
    saved.setPosition("stacks", { x = -900, y = -700, anchorX = 0.5, anchorY = 1 })
    saved.setAnchor("stacks", nil)
    arrange("gilded")
    assert.are.same({ "player", "rotation", "stacks" }, shownBorders())
    assert.is_true(elements.rotation.frame.layer.width < 500)
    -- One that hides by its show rule keeps its room, but none in the border.
    local layer = elements.stacks.frame.layer
    local height, room = layer.height, boxOf("necrosis").y - boxOf("souls").y
    elements.souls.conceal(true)
    assert.are.equal(height - room, layer.height)
    elements.necrosis.conceal(true)
    assert.are.same({ "player", "rotation" }, shownBorders())
  end)

  it("hide once all they go round is hidden, and write nothing while nothing changes", function()
    arrange("silver")
    draw.set(elements.rotation.layer, "hidden", true)
    assert.are.same({ "player", "rotation" }, shownBorders())
    for _, name in ipairs({ "resource", "globalbar", "castbar" }) do
      draw.set(elements[name].layer, "hidden", true)
    end
    assert.are.same({ "player" }, shownBorders())
    fake.writes = 0
    assert.is_false(view.bordersChanged(elements, saved))
    view.arrange(elements, saved)
    assert.are.equal(0, fake.writes)
    saved.setAppearance("playerBorder", "game")
    assert.is_true(view.bordersChanged(elements, saved))
  end)

  it("are shared by bars whose borders have one colour and size", function()
    saved.setResourceBar("resource", "border", tileborder.outer("gilded", 6, 0xff0000))
    local shown = {}
    for i, each in ipairs({ { 6, 0xff0000 }, { 6 }, { 3, 0xff0000 } }) do
      saved.setResourceBar("castbar", "border", tileborder.outer("gilded", each[1], each[2]))
      arrange()
      shown[i] = #shownBorders()
    end
    assert.are.same({ 1, 2, 2 }, shown)
  end)

  it("lay their colour over the art alone, less where its corners are cut", function()
    local layer = draw.new(ui.Layer, root)
    local frame = gameframe.create(layer)
    local function painted(tint)
      frame.fit({ x = 0, y = 0, w = 203, h = 61 }, tileborder.outer("gilded", 3, tint))
      local canvas, tints = nil, {}
      for _, c in ipairs(fake.created) do
        if fake.parentOf(c) == layer then
          canvas = c.painted and c or canvas
          tints[c.sprite or 0] = c.rgb
        end
      end
      return canvas, tints[id.Sprite.RS3_MODAL_WINDOW_1_SIDE_TILE], tints[id.Sprite.RS3_MODAL_WINDOW_CONTENT_TILE]
    end
    assert.are.same({ nil, 0xffffff, nil }, { painted() })
    local canvas, art, fill = painted(0x3b82f6)
    assert.are.same({ 0x3b82f6, nil }, { art, fill })
    -- How many rects are at a place from the top left of the box, whose art starts 2 pixels in.
    local function at(x, y)
      local count = 0
      for _, r in ipairs(canvas.rects) do
        count = count + (x >= r.x and x < r.x + r.w and y >= r.y and y < r.y + r.h and 1 or 0)
      end
      return count
    end
    local w, h, middle = canvas.width, canvas.height, canvas.width // 2
    local bare = { { 2, 2 }, { 4, 0 }, { w - 3, 2 }, { 2, h - 5 }, { 1, 30 }, { 5, 3 }, { middle, h // 2 } }
    for _, each in ipairs(bare) do
      assert.are.equal(0, at(table.unpack(each)), table.concat(each, " "))
    end
    local coloured = { { 2, 3 }, { 5, 0 }, { 4, 30 }, { w - 3, 3 }, { middle, 2 }, { middle, h - 3 }, { 5, h - 3 } }
    for _, each in ipairs(coloured) do
      assert.are.equal(1, at(table.unpack(each)), table.concat(each, " "))
    end
    -- The same again paints nothing, and with no colour it is away.
    local clears = canvas.clears
    painted(0x3b82f6)
    assert.are.equal(clears, canvas.clears)
    painted()
    assert.is_true(canvas.hidden)
  end)

  it("fill their box with no gap, and colour no pixel twice, at any size and HUD scale", function()
    -- Whether a piece is at x, y, both from the top left of the layer they are on.
    local function covered(pieces, x, y)
      for _, c in ipairs(pieces) do
        if x >= c.x and x < c.x + c.width and y >= c.y and y < c.y + c.height then
          return true
        end
      end
      return false
    end
    local function overlap(rects)
      for i, a in ipairs(rects) do
        for k = 1, i - 1 do
          local b = rects[k]
          if a.x < b.x + b.w and b.x < a.x + a.w and a.y < b.y + b.h and b.y < a.y + a.h then
            return true
          end
        end
      end
      return false
    end
    local tried =
      { { 0.5, 1 }, { 0.8, 2 }, { 0.85 }, { 1 }, { 1.35 }, { 1.95 }, { 1, 1 }, { 1, 7 }, { 1, 8 }, { 1.35, 8 } }
    for _, border in ipairs(outerborder.LIST) do
      local plain = tileborder.OUTER[border.id]
      for _, each in ipairs(tried) do
        local scale, size = each[1], each[2] or plain.size
        for _, titled in ipairs({ false, true }) do
          local layer = draw.new(ui.Layer, root)
          draw.scale(layer, scale)
          local coloured = tileborder.outer(border.id, size, 0xff0000)
          gameframe.create(layer).fit({ x = 0, y = 0, w = 203, h = 61 }, coloured, titled)
          local pieces, xs, ys = {}, { 0, layer.width - 1 }, { 0, layer.height - 1 }
          for _, c in ipairs(fake.created) do
            if fake.parentOf(c) == layer and c.painted then
              assert.is_false(overlap(c.rects), table.concat({ border.id, scale, size }, " "))
            elseif fake.parentOf(c) == layer then
              pieces[#pieces + 1] = c
              for _, x in ipairs({ c.x - 1, c.x + c.width }) do
                xs[#xs + 1] = x >= 0 and x < layer.width and x or nil
              end
              for _, y in ipairs({ c.y - 1, c.y + c.height }) do
                ys[#ys + 1] = y >= 0 and y < layer.height and y or nil
              end
            end
          end
          for _, x in ipairs(xs) do
            for _, y in ipairs(ys) do
              assert.is_true(covered(pieces, x, y), table.concat({ border.id, scale, size, x, y }, " "))
            end
          end
        end
      end
    end
  end)
end)
