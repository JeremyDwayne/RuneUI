local fake = require("spec/support/fake_ui")
local fakeStore = require("spec/support/fake_store")
local samples = require("spec/support/samples")
local colour = require("src/lib/colour")
local draw = require("src/ui/draw")
local labels = require("src/settings/labels")
local savedammo = require("src/settings/savedammo")
local tileborder = require("src/settings/tileborder")
local tileicon = require("src/settings/tileicon")
local view = require("src/elements/view")

local label = samples.label
local SPORE = { icon = -52299, name = "Deathspore arrows", short = "Spore", bar = "ammoStacks", count = 7, max = 12 }
local FREE = {
  icon = -52303,
  name = "Free ability",
  short = "Free",
  count = 12,
  max = 12,
  earned = { text = "9", fill = 1 },
}

-- The icon over a new install's settings with changes. Returns the element and its settings.
local function icon(changes)
  local settings = savedammo.load(fakeStore()).ammo().icon
  for field, value in pairs(changes or {}) do
    settings[field] = value
  end
  local element = view.ammoIcon(fake.component())
  element.setLook(samples.look())
  return element, settings
end

describe("ammoicon", function()
  before_each(fake.reset)

  it("puts its name on the icon shortened to fit, whole under or beside it, or nowhere", function()
    local element, settings = icon()
    element.update(SPORE, settings, true, true)
    assert.are.same({ 45, 45 }, { element.bounds.w, element.bounds.h })
    assert.is_not_nil(label("Spore"))
    settings.short = false
    element.update(SPORE, settings, true, true)
    assert.is_not_nil(label("Da"))
    settings.name = "under"
    element.update(SPORE, settings, true, true)
    local under = label("Deathspore arrows")
    assert.are.same({ 0, 47 }, { under.x, under.y })
    assert.is_true(element.bounds.w > 45 and element.bounds.h > 45)
    settings.name = "beside"
    element.update(SPORE, settings, true, true)
    assert.are.same({ 51, 0 }, { under.x, under.y })
    assert.are.equal(45, element.bounds.h)
    settings.name = "none"
    element.update(SPORE, settings, true, true)
    assert.is_nil(label("Deathspore arrows"))
  end)

  it("draws outside stacks left of the icon and an outside name whole, and back on it", function()
    local element, settings = icon({ short = false, name = "on" })
    settings.labels.stacks.outside, settings.labels.stacks.place = true, 1
    settings.labels.name.outside = true
    element.update(SPORE, settings, true, true)
    local float, reach = draw.float(element.layer), draw.FLOAT
    local stacks, name = label("7"), label("Deathspore arrows")
    assert.are.same({ float, float }, { fake.parentOf(stacks), fake.parentOf(name) })
    assert.are.same({ -2, 0 }, { stacks.x + stacks.width - reach.x, stacks.y - reach.y })
    assert.are.same({ 45, 45 }, { element.bounds.w, element.bounds.h })
    settings.labels.stacks.outside = false
    settings.name = "under"
    element.update(SPORE, settings, true, true)
    assert.are.same(
      { element.layer, element.layer },
      { fake.parentOf(label("7")), fake.parentOf(label("Deathspore arrows")) }
    )
  end)

  it("counts its stacks as a number at the top right or as blocks under the icon", function()
    local element, settings = icon()
    element.update(SPORE, settings, true, true)
    assert.is_not_nil(label("7"))
    settings.stacks = "blocks"
    element.update(SPORE, settings, true, true)
    assert.is_nil(label("7"))
    local blocks = fake.find(function(_, d)
      return d.rects ~= nil and #d.rects == 24
    end)
    assert.is_not_nil(blocks)
    assert.are.equal(45 + 2 + 6, element.bounds.h)
  end)

  it("shows the earned buff's time inside the next hit highlight, its name on a plate, and no stacks", function()
    local element, settings = icon({ name = "under" })
    element.update(FREE, settings, true, true)
    assert.is_not_nil(label("9"))
    assert.is_nil(label("12"))
    local name = label("Free")
    local plate = fake.find(function(_, d)
      return d.rgb == 0xf2c66d and d.y == name.y and d.width == name.width
    end)
    assert.is_not_nil(plate)
    fake.writes = 0
    element.update(FREE, settings, true, true)
    assert.are.equal(0, fake.writes)
  end)

  it("has a black edge like every other icon, with its picture and the next hit highlight inside it", function()
    local element, settings = icon({ name = "none" })
    element.update(FREE, settings, true, true)
    local function box(match)
      local c = fake.find(function(c, d)
        return match(d) and fake.shown(c)
      end)
      local at = fake.place(c)
      return { at.x, at.y, c.width, c.height }
    end
    local inside = { 1, 1, 43, 43 }
    assert.are.same(
      { 0, 0, 45, 45 },
      box(function(d)
        return d.fill and d.rgb == draw.COLOURS.border
      end)
    )
    assert.are.same(
      inside,
      box(function(d)
        return d.rects ~= nil
      end)
    )
    assert.are.same(
      inside,
      box(function(d)
        return d.object == 52303
      end)
    )
  end)

  it("draws on the default background until it has its own, with room for a border outside it", function()
    local element, settings = icon({ name = "none" })
    -- How wide the icon's background in rgb is, nil when none shows.
    local function background(rgb)
      local c = fake.find(function(_, d)
        return d.parent == element.layer and d.fill and d.rgb == rgb
      end)
      return c and c.width
    end
    element.update(SPORE, settings, true, true)
    assert.are.equal(43, background(tileicon.BACKGROUND))
    settings.background, settings.border = 0x202020, tileborder.new(0xffffff, 3, true, false)
    element.update(SPORE, settings, true, true)
    assert.are.equal(45, background(0x202020))
    -- The icon stays as big and where it was, and its layer holds the border round it.
    assert.are.same({ 0, 0, 45, 45 }, { element.bounds.x, element.bounds.y, element.bounds.w, element.bounds.h })
    assert.are.same({ 3, 3, 51 }, { element.origin.x, element.origin.y, element.layer.width })
    local edge = fake.find(function(_, d)
      return d.fill and d.rgb == 0xffffff and d.width == 51
    end)
    assert.are.same({ 0, 0 }, { edge.x, edge.y })
    -- A name goes past the border.
    for mode, at in pairs({ under = { x = 3, y = 45 + 6 + 2 }, beside = { x = 45 + 6 + 6, y = 3 } }) do
      settings.name = mode
      element.update(SPORE, settings, true, true)
      local name = label("Spore")
      assert.are.same({ at.x, at.y }, { name.x, name.y }, mode)
    end
    settings.name = "none"
    element.update(SPORE, settings, true, true)
    fake.writes = 0
    element.update(SPORE, settings, true, true)
    assert.are.equal(0, fake.writes)
  end)

  it("keeps its stacks clear of a wide border, inside the icon and outside it", function()
    local element, settings = icon({ name = "none" })
    local function stacksAt(outside, border)
      settings.labels.stacks = labels.with(labels.with(settings.labels.stacks, "outside", outside), "place", 2)
      settings.border = border
      element.update(SPORE, settings, true, true)
      return label("7").y - element.origin.y
    end
    for _, outside in ipairs({ false, true }) do
      local thin = stacksAt(outside, tileborder.new(0xffffff, 1, outside, false))
      local wide = stacksAt(outside, tileborder.new(0xffffff, 8, outside, false))
      assert.are.equal(outside and -7 or 7, wide - thin)
    end
  end)

  it("zooms and moves its picture inside the icon, but not an earned buff's", function()
    local element, settings = icon({ name = "none", zoom = 200, x = 10 })
    local function picture(object)
      local c = fake.find(function(c, d)
        return d.object == object and fake.shown(c)
      end)
      return { c.x, c.y, c.width }
    end
    element.update(SPORE, settings, true, true)
    assert.are.same({ -18, -22, 86 }, picture(52299))
    element.update(FREE, settings, true, true)
    assert.are.same({ 0, 0, 43 }, picture(52303))
  end)

  it("darkens its picture in place of a square over it while it cools on a clear background", function()
    local element, settings = icon({ name = "none", cooling = 40, background = colour.with(0x000000, 0) })
    element.update(setmetatable({ count = 0, cooldown = "28" }, { __index = SPORE }), settings, true, true)
    local picture = fake.find(function(_, d)
      return d.object == 52299
    end)
    assert.are.equal(0x666666, picture.rgb)
    assert.is_nil(fake.find(function(c, d)
      return d.fill and d.alpha == 0.6 and fake.shown(c)
    end))
  end)

  it("dims under its cooldown's time, which shows where the earned time goes, with no stacks or highlight", function()
    local element, settings = icon()
    local waiting = setmetatable({ count = 0, cooldown = "28" }, { __index = SPORE })
    -- Whether a shade shows over the icon.
    local function dimmed()
      return fake.find(function(c, d)
        return d.fill and d.alpha ~= nil and d.alpha < 1 and fake.shown(c)
      end) ~= nil
    end
    element.update(SPORE, settings, true, true)
    assert.is_false(dimmed())
    element.update(waiting, settings, true, true)
    assert.is_true(dimmed())
    assert.is_not_nil(label("28"))
    assert.is_nil(label("0"))
    assert.is_nil(fake.find(function(_, d)
      return d.rgb == 0xf2c66d
    end))
    fake.writes = 0
    element.update(waiting, settings, true, true)
    assert.are.equal(0, fake.writes)
    element.update(FREE, settings, true, true)
    assert.is_false(dimmed())
  end)

  it("takes no room while off and keeps its room while it has nothing to show", function()
    local element, settings = icon()
    element.update(SPORE, settings, true, true)
    element.update(nil, settings, true, true)
    assert.are.same({ true, 45, true }, { element.layer.hidden, element.bounds.w, element.inUse })
    settings.size = settings.size + 20
    assert.is_true(element.update(nil, settings, true, true))
    assert.are.equal(settings.size, element.bounds.w)
    element.update(SPORE, settings, false, true)
    assert.are.same({ true, 0, false }, { element.layer.hidden, element.bounds.w, element.inUse })
  end)
end)
