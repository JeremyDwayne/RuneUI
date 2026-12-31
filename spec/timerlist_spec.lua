local fake = require("spec/support/fake_ui")
local draw = require("src/ui/draw")
local hudparts = require("src/elements/hudparts")
local samples = require("spec/support/samples")
local layout = require("src/lib/layout")
local tileborder = require("src/settings/tileborder")
local tileicon = require("src/settings/tileicon")
local timerbars = require("src/settings/timerbars")
local timerlist = require("src/elements/timerlist")
local util = require("src/lib/util")

local look = hudparts.DEFAULT_LOOK
local FONT = { font = look.fonts.small, points = 10, on = true }
local TEXT = { name = FONT, time = FONT, stacks = FONT }

-- Settings for a src/settings/timerbars record with changes.
local function settings(changes)
  local t = timerbars.read(changes)
  local border = tileborder.HUD.square
  return { t = t, look = look, text = TEXT, rgb = 0x2a5fa8, border = border, x = 0, y = 0, capacity = 10, since = 0 }
end

local function entries()
  return {
    { icon = 1, name = "Vulnerability", text = "54", left = 54, full = 60, rank = 1 },
    { icon = 2, name = "Death Mark", text = "7", stacks = "3", left = 7, full = 10, rank = 2 },
    { icon = 3, name = "Bloated", text = "11", left = 11, full = 20, rank = 3 },
  }
end

-- A HUD element to draw a list on.
local function host()
  return { layer = fake.component(), bounds = {}, origin = {} }
end

local function label(content)
  return fake.find(function(_, d)
    return d.content == content
  end)
end

local function iconOf(sprite)
  return fake.find(function(_, d)
    return d.sprite == sprite
  end)
end

describe("timerlist", function()
  before_each(fake.reset)

  it("zooms a changed icon on its bar under its border and stacks, and writes nothing when steady", function()
    local list = timerlist.create(host())
    local shown = entries()
    local rounded = settings({ height = 22 })
    rounded.border = tileborder.HUD.rounded
    list.update(shown, 3, rounded)
    shown[2].art = { zoom = 200, x = 0, y = 0 }
    list.update(shown, 3, rounded)
    local icon = fake.find(function(c)
      return c.sprite == 2
    end)
    assert.are.same({ 36, 18 }, { icon.width, icon.parent.width })
    local border = fake.find(function(_, d)
      return d.rects ~= nil and d.width == 22 and d.height == 22 and d.y == icon.parent.y - 2
    end)
    local order = {}
    for i, c in ipairs({ icon, border, label("3") }) do
      order[i] = util.indexOf(fake.created, c)
    end
    assert.is_true(order[1] < order[2] and order[2] < order[3])
    fake.writes = 0
    list.update(shown, 3, rounded)
    assert.are.equal(0, fake.writes)
  end)

  it("writes a name whole where it fits its bar and cut with dots where it does not, with room for stacks", function()
    local list = timerlist.create(host())
    local shown = { { icon = 1, name = "Enhanced Excalibur", stacks = "12", left = 120, full = 300, rank = 1 } }
    list.update(shown, 1, settings({ width = 220, height = 20 }))
    assert.is_not_nil(label("Enhanced Excalibur"))
    list.update(shown, 1, settings({ width = 150, height = 20 }))
    assert.is_not_nil(label("Enhanced Exc.."))
    list.update(shown, 1, settings({ width = 150, height = 20, icon = false }))
    assert.is_not_nil(label("Enhanced E.. (12)"))
  end)

  it("gives each bar its icon's border, a square one sharing the line between the two", function()
    local list = timerlist.create(host())
    local own = settings({ height = 22, width = 200 })
    -- The first bar's border as { x, width, the colour of its outer line }, and where its fill starts.
    local function first(border)
      own.border = border
      list.update(entries(), 3, own)
      local line = fake.find(function(c, d)
        return d.rects ~= nil and d.width > 100 and fake.shown(c)
      end)
      local fill = fake.find(function(c, d)
        return d.rgb == own.rgb and fake.shown(c)
      end)
      return { line.x, line.width, line.rects[1].rgba >> 8 }, fill.x
    end
    assert.are.same({ { 21, 179, 0x000000 }, 22 }, { first(tileborder.HUD.square) })
    assert.are.same({ { 19, 181, 0xff0000 }, 22 }, { first(tileborder.new(0xff0000, 3, false)) })
    assert.are.same({ { 22, 178, 0x000000 }, 26 }, { first(tileborder.new(0xff0000, 3, false, true)) })
  end)

  it("lays its texture over each fill, as wide as that is, at a scale that rounds", function()
    local element = host()
    draw.scale(element.layer, 1.05)
    local list = timerlist.create(element)
    local own = settings({ width = 250, height = 20, style = "thin", barTexture = "worn" })
    local full = { { icon = 1, name = "Vulnerability", text = "60", left = 60, full = 60, rank = 1 } }
    list.update(full, 1, own)
    local canvas = fake.find(function(_, d)
      return d.painted ~= nil and d.painted[1]:match("^AddSprite")
    end)
    local fill = fake.find(function(c, d)
      return d.rgb == own.rgb and fake.shown(c)
    end)
    local clip = canvas.parent
    assert.are.same({ fill.x, fill.y, fill.width, fill.height }, { clip.x, clip.y, clip.width, clip.height })
    local before = clip.width
    list.step(6)
    assert.is_true(clip.width < before)
    assert.are.equal(fill.width, clip.width)
  end)

  it("backs a bar's icon with the icon's own background, else the bar's, else the default", function()
    local list = timerlist.create(host())
    local shown = entries()
    shown[2].art = { background = 0xffffff, zoom = 100, x = 0, y = 0 }
    local function filled(rgb)
      return fake.find(function(_, d)
        return d.rgb == rgb and d.width == 20 and d.height == 20
      end) ~= nil
    end
    local own = settings({ height = 22 })
    list.update(shown, 3, own)
    assert.are.same({ true, true }, { filled(tileicon.BACKGROUND), filled(0xffffff) })
    own.background = 0x445566
    list.update(shown, 3, own)
    assert.are.same({ false, true, true }, { filled(tileicon.BACKGROUND), filled(0x445566), filled(0xffffff) })
  end)

  it("draws a debuff's border inside a black line round its icon, so its bar keeps one outline", function()
    local list = timerlist.create(host(), nil, true)
    local shown = entries()
    shown[2].edge, shown[2].debuff = tileborder.new(0xf08a24, 1, false), true
    -- The second bar's part that match picks, as its box, or false.
    local function box(match)
      local c = fake.find(function(c, d)
        return match(d, c) and c.y >= 22 and c.y < 26 and fake.shown(c)
      end)
      return c ~= nil and { c.x, c.y, c.width, c.height }
    end
    local function boxes()
      return {
        box(function(d)
          return d.rgb == draw.COLOURS.border and d.x == 0
        end),
        box(function(d)
          return d.rgb == 0xf08a24
        end),
        box(function(d)
          return d.rgb == tileicon.BACKGROUND
        end),
        box(function(_, c)
          return c == iconOf(2).parent
        end),
      }
    end
    list.update(shown, 3, settings({ height = 20 }))
    assert.are.same({ { 0, 22, 20, 20 }, { 1, 23, 18, 18 }, { 2, 24, 16, 16 }, { 2, 24, 16, 16 } }, boxes())
    -- The same bar holding a buff next has the list's border alone.
    shown[2].edge, shown[2].debuff = nil, false
    list.update(shown, 3, settings({ height = 20 }))
    assert.are.same({ { 0, 22, 20, 20 }, false, { 1, 23, 18, 18 }, { 1, 23, 18, 18 } }, boxes())
  end)

  it("sorts by time left, longest at the bottom or the top in either grow, untimed as the longest", function()
    local list = entries()
    list[4] = { icon = 4, text = "", rank = 4 }
    local function names(sorted)
      local out = {}
      for i, e in ipairs(sorted) do
        out[i] = e.icon
      end
      return out
    end
    assert.are.same({ 2, 3, 1, 4 }, names(timerlist.order(list, 4, true, "down", {})))
    assert.are.same({ 4, 1, 3, 2 }, names(timerlist.order(list, 4, true, "up", {})))
    assert.are.same({ 4, 1, 3, 2 }, names(timerlist.order(list, 4, false, "down", {})))
    assert.are.same({ 2, 1 }, names(timerlist.order(list, 2, true, "down", { 9, 9, 9, 9 })))
  end)

  it("keeps a list growing up still at its bottom edge, and one growing down at its top", function()
    local down1 = timerlist.layout(1, 10, 250, 20, "down", 0, 0, 5).bounds
    local down3 = timerlist.layout(3, 10, 250, 20, "down", 0, 0, 5).bounds
    assert.are.same({ x = 0, y = 0, w = 250, h = 20 }, down1)
    assert.are.same({ x = 0, y = 0, w = 250, h = 64 }, down3)
    local up1 = timerlist.layout(1, 10, 250, 20, "up", 0, 3, 5)
    local up3 = timerlist.layout(3, 10, 250, 20, "up", 0, 3, 5)
    assert.are.equal(up1.bounds.y + up1.bounds.h, up3.bounds.y + up3.bounds.h)
    assert.are.same({ x = 0, y = -41, w = 250, h = 64 }, up3.bounds)
    -- The first bar sits at the place's y in the layer, and the rest above it.
    local _, y1 = layout.at(up3, 1)
    local _, y3 = layout.at(up3, 3)
    assert.are.same({ up3.originY + 3, y1 - 44 }, { y1, y3 })
    assert.are.equal(0, up3.originY + 3 - 9 * 22)
  end)

  it("starts another column or row of bars past the most in one, held by the first bar", function()
    local g = timerlist.layout(5, 10, 250, 20, "downright", 0, 0, 2)
    assert.are.same({ { 0, 22 }, { 258, 0 }, { 516, 0 } }, {
      { layout.at(g, 2) },
      { layout.at(g, 3) },
      { layout.at(g, 5) },
    })
    assert.are.same({ x = 0, y = 0, w = 766, h = 42 }, g.bounds)
    assert.are.same({ x = 0, y = 0, w = 250, h = 20 }, g.first)
    local row = timerlist.layout(3, 10, 250, 20, "left", 0, 0, 2)
    assert.are.same({ x = -516, y = 0, w = 766, h = 20 }, row.bounds)
    -- Down and up keep the whole list clear of what it is anchored to.
    assert.is_nil(timerlist.layout(3, 10, 250, 20, "down", 0, 0, 2).hold)
  end)

  it("draws a thick bar's name and time inside it beside the icon, with stacks on the icon", function()
    local list = timerlist.create(host())
    local sorted = timerlist.order(entries(), 3, true, "down", {})
    list.update(sorted, 3, settings())
    local name = label("Death Mark")
    assert.are.same({ 24, 0, 188, 20 }, { name.x, name.y, name.width, name.height })
    local time = label("7")
    assert.are.same({ 212, 0, 34, 20 }, { time.x, time.y, time.width, time.height })
    local stacks = label("3")
    assert.are.same({ 1, 8 }, { stacks.x, stacks.y })
    -- Death Mark's 7 of 10 seconds fills 7 tenths of the 229 pixels right of its icon.
    assert.is_not_nil(fake.find(function(_, d)
      return d.rgb == 0x2a5fa8 and d.x == 20 and d.y == 1 and d.width == 160 and d.height == 18
    end))
    assert.is_not_nil(label("Bloated"))
    assert.are.equal(22, label("Bloated").y)
  end)

  it("draws a thin bar under the name and time, and stacks after the name with no icon", function()
    local list = timerlist.create(host())
    local sorted = timerlist.order(entries(), 3, true, "down", {})
    list.update(sorted, 3, settings({ style = "thin", icon = false }))
    local name = label("Death Mark (3)")
    assert.are.same({ 0, 0, 216, 14 }, { name.x, name.y, name.width, name.height })
    assert.is_nil(label("3"))
    assert.is_nil(fake.find(function(_, d)
      return d.sprite ~= nil and not d.hidden
    end))
    -- The thin bar is 5 pixels under the text, its fill inset by one.
    assert.is_not_nil(fake.find(function(_, d)
      return d.rects ~= nil and d.x == 0 and d.y == 15 and d.width == 250 and d.height == 5
    end))
    assert.is_not_nil(fake.find(function(_, d)
      return d.rgb == 0x2a5fa8 and d.x == 1 and d.y == 16 and d.width == 173 and d.height == 3
    end))
  end)

  it("makes no writes on an unchanged update or an idle step, and drains a timed bar on the Logic tick", function()
    local list = timerlist.create(host())
    local untimed = { { icon = 5, name = "Prayer", text = "", rank = 1 } }
    list.update(untimed, 1, settings())
    fake.writes = 0
    list.update(untimed, 1, settings())
    list.step(0.3)
    assert.are.equal(0, fake.writes)

    local timed = { { icon = 1, name = "Vulnerability", text = "6", left = 6, full = 6, floor = 5, rank = 1 } }
    list.update(timed, 1, settings())
    local fill = fake.find(function(_, d)
      return d.rgb == 0x2a5fa8
    end)
    assert.are.equal(229, fill.width)
    list.step(0.3)
    assert.are.equal(217, fill.width)
    -- Past the next server tick the bar waits for that tick's time, and never below the label's least time.
    list.step(0.9)
    assert.are.equal(206, fill.width)
    timed[1].left = 5.4
    list.update(timed, 1, settings())
    fake.writes = 0
    list.update(timed, 1, settings())
    assert.are.equal(0, fake.writes)
    list.step(0.6)
    assert.are.equal(190, fill.width)
  end)

  it("fills a cooling ability's bar as it comes back and counts its seconds down", function()
    local list = timerlist.create(host())
    local cooling = { { icon = 1, name = "Sunshine", left = 48, full = 60, cooling = true, rank = 1 } }
    list.update(cooling, 1, settings())
    local fill = fake.find(function(_, d)
      return d.rgb == 0x2a5fa8
    end)
    assert.are.equal(45, fill.width)
    assert.is_not_nil(label("48"))
    list.step(1.1)
    assert.is_not_nil(label("47"))
    assert.are.equal(49, fill.width)
  end)

  it("shows a slot with no icon for an ability whose own is not known", function()
    local list = timerlist.create(host())
    list.update({ { icon = 1, name = "Sunshine", left = 48, full = 60, rank = 1 } }, 1, settings())
    list.update({ { name = "Impact", left = 5, full = 10, rank = 1 } }, 1, settings())
    assert.is_not_nil(label("Impact"))
    assert.is_nil(fake.find(function(_, d)
      return d.sprite == 1
    end))
  end)

  it("shadows a name whose font has no outline, where the look asks for one", function()
    local list = timerlist.create(host())
    local outlined = settings()
    outlined.look = samples.look({ font = "museo", edge = "outline" })
    list.update({ { icon = 1, name = "Sunshine", left = 48, full = 60, rank = 1 } }, 1, outlined)
    assert.is_true(label("Sunshine").isShadowed)
  end)
end)
