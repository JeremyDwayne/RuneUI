local fake = require("spec/support/fake_ui")
local draw = require("src/ui/draw")
local hudshot = require("spec/support/hudshot")
local paint = require("src/ui/paint")

-- What a shown component draws, as one string.
local function drawn(c)
  local parts = { c.x or 0, c.y or 0, c.width or "", c.height or "", c.font or "", c.content or "", c.rgb or "" }
  for _, r in ipairs(c.rects or {}) do
    parts[#parts + 1] = table.concat({ r.x, r.y, r.w, r.h, r.rgba }, ",")
  end
  for _, t in ipairs(c.texts or {}) do
    parts[#parts + 1] = table.concat({ t.x, t.y, t.h, t.text }, ",")
  end
  return table.concat(parts, " ")
end

-- drawn of every component shown, sorted, as a live rescale can build one in another order.
local function picture()
  local out = {}
  for _, c in ipairs(fake.created) do
    if fake.shown(c) then
      out[#out + 1] = drawn(c)
    end
  end
  table.sort(out)
  return out
end

-- Runs check(scale) at some of the scales the slider gives.
local function atEach(check)
  for _, percent in ipairs({ 50, 75, 90, 125, 150, 200 }) do
    check(percent / 100)
  end
end

describe("draw.scale", function()
  before_each(fake.reset)

  it("draws the HUD as one built at that scale once it is redrawn, whatever scale it had", function()
    for name, data in pairs(hudshot.FIXTURES) do
      for _, scale in ipairs({ 0.75, 1.5 }) do
        hudshot.draw(data, hudshot.MEMBERS[name], scale)
        local built = picture()
        local _, root, redraw = hudshot.draw(data, hudshot.MEMBERS[name])
        draw.scale(root, scale)
        redraw()
        assert.are.same(built, picture())
      end
    end
  end)

  it("puts everything on whole pixels", function()
    atEach(function(scale)
      hudshot.draw(hudshot.FIXTURES.defaults, nil, scale)
      for _, c in ipairs(fake.created) do
        for _, box in ipairs({ { c.x, c.y, c.width, c.height }, table.unpack(c.rects or {}) }) do
          for _, value in pairs({ box[1] or box.x, box[2] or box.y, box[3] or box.w, box[4] or box.h }) do
            assert.are.equal(math.floor(value), value)
          end
        end
      end
    end)
  end)

  it("keeps two boxes that touch touching, and their sizes in scale", function()
    atEach(function(scale)
      local root = fake.component()
      draw.scale(root, scale)
      local x = 7
      local last = nil
      for _, w in ipairs({ 13, 1, 30, 7 }) do
        local box = draw.rect(root, 0, x, 0, w, 10)
        assert.is_true(last == nil or last.x + last.width == box.x or box.width == 1)
        assert.is_true(math.abs(box.width - w * scale) <= 1)
        last, x = box, x + w
      end
    end)
  end)

  it("keeps borders as wide as they are at 100%", function()
    atEach(function(scale)
      local root = fake.component()
      draw.scale(root, scale)
      local outline = draw.outline(root, 0, 2)
      draw.placeOutline(outline, 11, 5, 33, 21)
      assert.are.same({ 2, 2, 2, 2 }, { outline[1].height, outline[2].height, outline[3].width, outline[4].width })
      local canvas = draw.new(ui.Canvas, root)
      draw.size(canvas, 33, 21)
      paint.frame(canvas, 0, 0, 33, 21, 3, 0)
      local r, w, h = canvas.rects, canvas.width, canvas.height
      assert.are.same({ 3, 3, 3, 3 }, { r[1].h, r[2].h, r[3].w, r[4].w })
      assert.are.same({ h, w }, { r[2].y + r[2].h, r[4].x + r[4].w })
    end)
  end)

  it("draws text in the largest font of its family that fits the scale, and in 9 pt at the least", function()
    local root = fake.component()
    local label = draw.text(root, id.Font.MUSEO_SANS_15PT_BOLD, 0, 0, 0, 80, 20)
    local fonts = {}
    for i, scale in ipairs({ 1.2, 0.9, 0.5, 1 }) do
      draw.scale(root, scale)
      fonts[i] = label.font
    end
    assert.are.same({ "MUSEO_SANS_17PT_BOLD", "MUSEO_SANS_13PT_BOLD", "NOTOSANS_9", "MUSEO_SANS_15PT_BOLD" }, fonts)
  end)

  it("builds text and what is written on a canvas in a font the client lacks, at any scale", function()
    local root = fake.component()
    draw.scale(root, 1.2)
    local canvas = draw.new(ui.Canvas, root)
    assert.is_nil(draw.text(root, nil, 0, 0, 0, 80, 20).font)
    assert.is_nil(draw.configOn(canvas, draw.textConfig(nil, 0, 0)).font)
  end)

  it("leaves a layer with a scale of its own as it is", function()
    local root = fake.component()
    local layer = draw.span(root)
    local own, other = draw.rect(layer, 0, 10, 10, 20, 20), draw.rect(root, 0, 10, 10, 20, 20)
    draw.scale(layer, 1)
    draw.scale(root, 1.5)
    assert.are.same({ 10, 20, 15, 30 }, { own.x, own.width, other.x, other.width })
    draw.scale(layer, 2)
    assert.are.same({ 20, 40, 15, 30 }, { own.x, own.width, other.x, other.width })
  end)

  it("writes nothing for the scale it has, and no more on a redraw than at 100%", function()
    local counts = {}
    for i, scale in ipairs({ 1, 1.25 }) do
      local _, root, redraw = hudshot.draw(hudshot.FIXTURES.defaults, nil, scale)
      redraw()
      fake.writes = 0
      draw.scale(root, scale)
      assert.are.equal(0, fake.writes)
      redraw()
      counts[i] = fake.writes
    end
    assert.are.equal(counts[1], counts[2])
  end)
end)
