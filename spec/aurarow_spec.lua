local fake = require("spec/support/fake_ui")
local samples = require("spec/support/samples")
local alerts = require("src/settings/alerts")
local draw = require("src/ui/draw")
local labels = require("src/settings/labels")
local style = require("src/settings/style")
local tileborder = require("src/settings/tileborder")
local tileicon = require("src/settings/tileicon")
local timerbars = require("src/settings/timerbars")
local view = require("src/elements/view")

local auraRow = samples.auraRow
local incite = samples.incite

-- The shown canvas an outline round one of row's icons is painted on, or nil.
local function outlineOf(row)
  return fake.find(function(_, d)
    return d.parent == row.layer and d.rects ~= nil and d.height > 2
  end)
end

describe("aurarow", function()
  before_each(fake.reset)

  it("draws every outline inside its icon, so a row lines up with the frame it hangs from", function()
    local ended = incite(2)[1]
    local marked = {
      { model = { sprite = 1, missing = true, highlight = false } },
      { model = { sprite = 1, text = "31", stacks = "3/4", partial = true, highlight = false } },
      { model = ended },
      { model = ended, bars = true },
    }
    for _, case in ipairs(marked) do
      fake.reset()
      local row = auraRow(nil, nil, "upkeepBuffs")
      row.update({ case.model }, case.bars == true)
      local b = row.bounds
      -- The outline leaves the icon's black edge showing round it.
      local o = outlineOf(row)
      assert.are.same({ b.x + 1, b.y + 1, b.w - 2, b.w - 2 }, { o.x, o.y, o.width, o.height })
      assert.is_nil(fake.find(function(_, d)
        return d.parent == row.layer
          and d.content == nil
          and (d.width or 0) > 0
          and (d.x < b.x or d.y < b.y or d.x + d.width > b.x + b.w or d.y + d.height > b.y + b.h)
      end))
    end
  end)

  it("draws outside stacks beside the icon and an outside time under it, clear of a bar there", function()
    local row = auraRow()
    local look = samples.look()
    look.labels.combatBuffsTime.outside = true
    look.labels.combatBuffsStacks.outside, look.labels.combatBuffsStacks.place = true, 1
    row.setLook(look)
    local models = { { sprite = 1, text = "31", left = 31, fill = 0.5, stacks = "3" } }
    row.update(models, false)
    local time, stacks = samples.label("31"), samples.label("3")
    local float, b, reach = draw.float(row.layer), row.bounds, draw.FLOAT
    assert.are.same({ float, float }, { fake.parentOf(time), fake.parentOf(stacks) })
    assert.are.same({ b.x - 2, b.y }, { stacks.x + stacks.width - reach.x, stacks.y - reach.y })
    -- The time found is a copy its outline draws, 1 px up.
    local below = b.y + b.h + 2 - 1
    assert.are.equal(below, time.y - reach.y)
    row.update(models, true)
    assert.are.equal(below + 5, time.y - reach.y)
    fake.writes = 0
    row.update(models, true)
    assert.are.equal(0, fake.writes)
    row.update({}, true)
    assert.is_nil(samples.label("3"))
  end)

  it("hides an icon's outline as the row empties or shows as bars", function()
    local row = auraRow(nil, nil, "upkeepBuffs")
    local missing = { { sprite = 1, missing = true, highlight = false } }
    row.update(missing, false)
    row.update({}, false)
    assert.is_nil(outlineOf(row))
    row.update(missing, false)
    row.update(missing, false, timerbars.read({ show = "bars", icon = false }))
    assert.is_nil(outlineOf(row))
  end)

  it("marks a buff missing or near its end on its timer bar's icon as on its own, in the upkeep row only", function()
    local gold = alerts.DEFAULTS.alertBorder.colour
    local bars = timerbars.read({ show = "bars", height = 22 })
    local missing = { { sprite = 1, missing = true, highlight = false } }
    local ending = { { sprite = 1, text = "8", left = 8, full = 600, highlight = true } }
    local row = auraRow(nil, nil, "upkeepBuffs")
    row.update(missing, false, bars)
    local mark = outlineOf(row)
    assert.are.same({ 20, 20, true }, { mark.width, mark.height, #mark.rects > 4 })
    row.update(ending, false, bars)
    assert.are.same({ 4, gold }, { #outlineOf(row).rects, samples.label("8").rgb })
    fake.writes = 0
    row.update(ending, false, bars)
    assert.are.equal(0, fake.writes)
    row.update({}, false, bars)
    assert.is_nil(outlineOf(row))
    row.setLook(samples.look({ alertBorder = alerts.OFF.alertBorder }))
    row.update(ending, false, bars)
    assert.is_nil(outlineOf(row))
    local combat = auraRow()
    combat.update(ending, false, bars)
    assert.is_nil(outlineOf(combat))
  end)

  it("hides a debuff's tooltip when the target debuffs row empties under it", function()
    local tooltip = view.tooltip(fake.component())
    local looked = {}
    local row = view.auraRow(fake.component(), view.AURA_STYLES.targetDebuffs, tooltip, function(sprite)
      looked[#looked + 1] = sprite
      return { name = "Bloated" }
    end)
    row.update({ { sprite = 30098 } }, false)
    fake.hook(
      fake.find(function(c)
        return fake.hasHook(c, "ONMOUSEOVER")
      end),
      "ONMOUSEOVER"
    )
    assert.is_not_nil(samples.label("Bloated"))
    assert.is_not_nil(samples.label("Debuff on target"))

    row.update({}, false)
    assert.is_nil(fake.find(function(_, d)
      return d.content == "Bloated" or d.content == "Unknown debuff"
    end))
    assert.are.same({ 30098 }, looked)
  end)

  it("builds an aura row's tiles as auras appear and keeps them hidden once gone", function()
    local row = auraRow()
    local empty = #fake.created
    row.update({}, false)
    assert.are.equal(empty, #fake.created)
    row.update({ incite(12)[1], incite(12)[1] }, false)
    local two = #fake.created
    assert.is_true(two > empty)
    row.update({}, false)
    row.update({ incite(12)[1] }, false)
    assert.are.equal(two, #fake.created)
  end)

  it("makes no client writes when an aura row redraws unchanged icons, with or without bars", function()
    for _, bars in ipairs({ false, true }) do
      local row = auraRow()
      row.update(incite(12), bars)
      fake.writes = 0
      row.update(incite(12), bars)
      assert.are.equal(0, fake.writes)
    end
  end)

  it("dims an icon under its time, which is outlined, follows the icon's size and shrinks for a long one", function()
    local row = auraRow()
    row.update({ { sprite = 1, text = "24" }, { sprite = 2, text = "12m" }, { sprite = 3 } }, false)
    local function icon(sprite)
      return fake.find(function(_, d)
        return d.sprite == sprite
      end).alpha
    end
    assert.are.same({ 0.65, 0.65, 1 }, { icon(1), icon(2), icon(3) })
    local copies, fonts = 0, {}
    for _, c in ipairs(fake.created) do
      if (c.content == "24" or c.content == "12m") and fake.shown(c) then
        copies = copies + 1
        fonts[c.content] = c.font
      end
    end
    assert.are.equal(10, copies)
    assert.are_not.equal(fonts["24"], fonts["12m"])
  end)

  it(
    "outlines the spirits' tracker dashed while one is missing, and solid near its end with its time in that colour",
    function()
      local row = auraRow(nil, nil, "upkeepBuffs")
      local gold = alerts.DEFAULTS.alertBorder.colour
      local army = { sprite = 1, text = "31", stacks = "3/4", partial = true, highlight = false }
      -- How many rectangles the outline is painted with: four sides for a ring, more for dashes.
      local function outline()
        return #outlineOf(row).rects
      end
      row.update({ army }, false)
      assert.is_true(outline() > 4)
      assert.are.equal(0xffffff, samples.label("3/4").rgb)
      fake.writes = 0
      row.update({ army }, false)
      assert.are.equal(0, fake.writes)
      army.partial, army.stacks, army.text, army.highlight = false, "4/4", "8", true
      row.update({ army }, false)
      assert.are.equal(4, outline())
      local time = fake.find(function(_, d)
        return d.content == "8" and d.rgb == gold
      end)
      assert.are.same({ true, 0xffffff }, { time ~= nil, samples.label("4/4").rgb })
    end
  )

  it("draws no outline round any icon with the borders turned off", function()
    local row = auraRow(nil, nil, "upkeepBuffs")
    row.setLook(samples.look({ alertBorder = alerts.OFF.alertBorder }))
    for _, model in ipairs({
      { sprite = 1, missing = true, highlight = false },
      { sprite = 1, text = "31", stacks = "3/4", partial = true, highlight = false },
      incite(2)[1],
    }) do
      row.update({ model }, false)
      assert.is_nil(outlineOf(row))
    end
  end)

  it("flashes a buff in upkeep or kept up as it nears its end and as it then goes, and no other", function()
    local cases = { { "upkeepBuffs", true }, { "combatBuffs", false }, { "combatBuffs", true, kept = true } }
    for _, case in ipairs(cases) do
      local name, flashes = case[1], case[2]
      fake.reset()
      local row = view.auraRow(fake.component(), view.AURA_STYLES[name], view.tooltip(fake.component()), function()
        return {}
      end)
      local function flashed(model)
        model.kept = case.kept
        row.update({ { sprite = 1, text = "9m", highlight = false }, model }, false)
        local flash = fake.find(function(c, d)
          return c.parent == row.layer and d.fill and d.rgb == 0xffffff and (d.alpha or 1) < 1
        end)
        row.step(1, 1)
        fake.writes = 0
        row.step(1.02, 0.02)
        assert.are.equal(0, fake.writes)
        return flash ~= nil
      end
      assert.is_false(flashed({ sprite = 2, text = "1m", highlight = false }))
      assert.are.equal(flashes, flashed({ sprite = 2, text = "30", highlight = true }))
      assert.is_false(flashed({ sprite = 2, text = "29", highlight = true }))
      assert.are.equal(flashes, flashed({ sprite = 2, missing = true, highlight = false }))
      assert.is_false(flashed({ sprite = 2, missing = true, highlight = false }))
      -- A buff its weapon rule left out comes back as if first seen.
      assert.is_false(flashed({ sprite = 2, text = "1m", highlight = false }))
      assert.are.equal(flashes, flashed({ sprite = 2, text = "30", highlight = true }))
      row.update({}, false)
      assert.is_false(flashed({ sprite = 2, missing = true, highlight = false }))
    end
  end)

  it("marks a row's icons its own way, kept up or not, and one icon its own way again", function()
    local art = {}
    local row = auraRow(nil, function(sprite)
      return art[sprite]
    end)
    local ending = { { sprite = 1, text = "8", highlight = true } }
    -- The outline's width and colour, and whether the time is in that colour.
    local function mark(timers)
      row.update(ending, false, timers and timerbars.read(timers))
      local o = outlineOf(row)
      local rgb = o and o.rects[1].rgba >> 8
      return o
        and {
          o.rects[1].h,
          rgb,
          fake.find(function(_, d)
            return d.content == "8" and d.rgb == rgb
          end) ~= nil,
        }
    end
    assert.is_nil(mark())
    local wide = { alertBorder = tileborder.new(0x5fd3ff, 3, false) }
    assert.are.same({ 3, 0x5fd3ff, true }, mark(wide))
    art[1] = tileicon.read({ alertBorder = tileborder.new(0xff8a1f, 1, false) })
    assert.are.same({ 1, 0xff8a1f, true }, mark(wide))
    art[1] = tileicon.read({ alertBorder = alerts.OFF.alertBorder })
    assert.is_nil(mark(wide))
  end)

  it("draws an icon's labels over its running out border, whatever it first showed", function()
    for _, show in ipairs({ "icons", "bars" }) do
      fake.reset()
      local row = auraRow()
      local timers = timerbars.read({ show = show, alertBorder = tileborder.new(0x5fd3ff, 8, false) })
      row.update({ { sprite = 1, text = "1m", stacks = "3", left = 60, full = 90, highlight = false } }, false, timers)
      row.update({ { sprite = 1, text = "8", stacks = "3", left = 8, full = 90, highlight = true } }, false, timers)
      local outline, stacks
      for i, c in ipairs(fake.created) do
        outline = c.rects and c.rects[1] and c.rects[1].rgba >> 8 == 0x5fd3ff and i or outline
        stacks = c.content == "3" and i or stacks
      end
      assert.is_true(outline < stacks, show)
    end
  end)

  it("flashes in the colour its row or its icon has, on timer bars too, and not with None", function()
    local art = {}
    local function flashed(timers)
      local row = auraRow(nil, function(sprite)
        return art[sprite]
      end)
      timers = timerbars.read(timers)
      row.update({ { sprite = 1, text = "1m", left = 60, full = 90, highlight = false } }, false, timers)
      row.update({ { sprite = 1, text = "8", left = 8, full = 90, highlight = true } }, false, timers)
      local flash = fake.find(function(_, d)
        return d.parent == row.layer and d.fill and d.alpha == 0.8
      end)
      row.step(1, 1)
      return flash and { flash.rgb, fake.shown(flash) }
    end
    for _, show in ipairs({ "icons", "bars" }) do
      art[1] = nil
      assert.is_nil(flashed({ show = show }))
      assert.are.same({ 0xff8a1f, false }, flashed({ show = show, alertFlash = 0xff8a1f }))
      art[1] = tileicon.read({ alertFlash = "none" })
      assert.is_nil(flashed({ show = show, alertFlash = 0xff8a1f }))
      art[1] = tileicon.read({ alertFlash = 0x5fd3ff })
      assert.are.same({ 0x5fd3ff, false }, flashed({ show = show }))
    end
  end)

  it("draws a missing Keep up tile at full strength with a dashed outline and no time, steady after", function()
    local row = auraRow(nil, nil, "upkeepBuffs")
    local missing = { { sprite = 30093, missing = true, highlight = false } }
    row.update(missing, false)
    local icon = fake.find(function(_, d)
      return d.sprite == 30093
    end)
    assert.are.equal(1, icon.alpha)
    assert.is_not_nil(outlineOf(row))
    assert.is_nil(fake.find(function(_, d)
      return d.parent == row.layer and (d.content or "") ~= ""
    end))
    fake.writes = 0
    row.update(missing, false)
    assert.are.equal(0, fake.writes)
  end)

  it("bounds an aura row by its shown icons and at least one, reporting when they change", function()
    local row = auraRow()
    assert.are.same({ x = 192, y = 3, w = 40, h = 40 }, row.bounds)
    assert.is_false(row.update(incite(12), false))
    local two = incite(12)
    two[2] = { sprite = 30093, text = "6m" }
    assert.is_true(row.update(two, false))
    assert.are.same({ x = 171, y = 3, w = 82, h = 40 }, row.bounds)
    assert.is_true(row.update({}, true))
    assert.are.same({ x = 192, y = 3, w = 40, h = 45 }, row.bounds)
  end)

  it("keeps the room under its icons while no bar shows there, so a label moved down is not cut off", function()
    local row = auraRow()
    row.update(incite(12), true)
    local held = row.layer.height
    row.update(incite(12), false)
    assert.are.equal(held, row.layer.height)
  end)

  it("grows its icons the way its setting says, the first and the row's place staying still, steady after", function()
    local two = incite(12)
    two[2] = { sprite = 30093, text = "6m", left = 360, fill = 0.5 }
    -- The place on the HUD of the icon of model i, from the row's.
    local function placeOf(row, i)
      local icon = fake.find(function(_, d)
        return d.parent == row.layer and d.sprite == two[i].sprite
      end)
      return { icon.x - 1 - row.origin.x, icon.y - 1 - row.origin.y }
    end
    -- By direction, how far the second icon is from the first, bars being on under each.
    for grow, step in pairs({ right = { 42, 0 }, left = { -42, 0 }, down = { 0, 47 }, up = { 0, -47 } }) do
      fake.reset()
      local row, timers = auraRow(), timerbars.read({ iconGrow = grow })
      row.update({ two[1] }, true, timers)
      assert.are.same({ 192, 3 }, placeOf(row, 1))
      local origin = { row.origin.x, row.origin.y }
      assert.is_true(row.update(two, true, timers))
      assert.are.same({ { 192, 3 }, { 192 + step[1], 3 + step[2] } }, { placeOf(row, 1), placeOf(row, 2) })
      assert.are.same(origin, { row.origin.x, row.origin.y })
      fake.writes = 0
      assert.is_false(row.update(two, true, timers))
      assert.are.equal(0, fake.writes)
      -- Its anchor places the first icon, so a change of direction alone places the row again.
      assert.are.same({ x = 192, y = 3, w = row.bounds.hold.w, h = row.bounds.hold.h }, row.bounds.hold)
      row.update({ two[1] }, true, timers)
      assert.is_true(row.update({ two[1] }, true, timerbars.read({})))
      assert.is_nil(row.bounds.hold)
    end
  end)

  it("starts another line of icons past the most in one, a row growing right five then up", function()
    local models = {}
    for i = 1, 7 do
      models[i] = { sprite = 30000 + i, text = i .. "m", left = 60 * i, fill = 0.5 }
    end
    local row = auraRow()
    row.update(models, true, timerbars.read({ iconGrow = "rightup", iconsPer = 5 }))
    local function placeOf(i)
      local icon = fake.find(function(_, d)
        return d.parent == row.layer and d.sprite == models[i].sprite
      end)
      return { icon.x - 1 - row.origin.x, icon.y - 1 - row.origin.y }
    end
    assert.are.same({ { 192, 3 }, { 360, 3 }, { 192, -44 }, { 234, -44 } }, {
      placeOf(1),
      placeOf(5),
      placeOf(6),
      placeOf(7),
    })
  end)

  it("sizes an aura row's tiles and text from its look, reporting the bounds that moved", function()
    local row = auraRow()
    row.update(incite(12), false)
    local appearance = samples.appearance()
    appearance.combatBuffsIcon = 48
    appearance.labels.combatBuffsTime.size = 16
    local look = style.look(appearance, nil)
    assert.is_true(row.setLook(look))
    assert.are.same({ x = 228, y = 3, w = 48, h = 48 }, row.bounds)
    assert.is_not_nil(fake.find(function(_, d)
      return d.sprite == 14766 and d.width == 46 and d.height == 46
    end))
    assert.is_not_nil(fake.find(function(_, d)
      return d.content == "12" and d.width == 48 and d.height == 48 and d.font == id.Font.MUSEO_SANS_17PT_BOLD
    end))
    fake.writes = 0
    assert.is_false(row.setLook(look))
    row.update(incite(12), false)
    assert.are.equal(0, fake.writes)
  end)

  it("places, aligns and colours each label as the row's settings say, and hides one turned off", function()
    local row = auraRow()
    row.update(incite(12), false)
    local appearance = samples.appearance()
    appearance.labels.combatBuffsStacks = { on = true, place = 7, x = 1, y = 0, size = "hud", colour = "yellow" }
    appearance.labels.combatBuffsTime.on = false
    row.setLook(style.look(appearance, nil))
    local stacks = fake.find(function(c, d)
      return d.content == "5" and fake.shown(c)
    end)
    assert.are.same({ 195, 30, 37, 12, ui.AlignMode.TOPLEFT, 0xffea00 }, {
      stacks.x,
      stacks.y,
      stacks.width,
      stacks.height,
      stacks.alignHorizontal,
      stacks.rgb,
    })
    assert.is_nil(fake.find(function(c, d)
      return d.content == "12" and fake.shown(c)
    end))
  end)

  it("draws aura icons over the light icon background, a debuff in its row's border inside a dark line", function()
    local row = view.auraRow(
      fake.component(),
      view.AURA_STYLES.targetDebuffs,
      view.tooltip(fake.component()),
      function() end
    )
    local function box(rgb, size)
      local c = fake.find(function(c, d)
        return d.parent == row.layer and d.rgb == rgb and d.width == size and d.height == size and fake.shown(c)
      end)
      return c and { c.x - row.bounds.x, c.y - row.bounds.y }
    end
    row.update({ { sprite = 30098 } }, false, timerbars.read(nil))
    assert.are.same({ 0, 0 }, box(draw.COLOURS.border, 30))
    assert.are.same({ 1, 1 }, box(0xff8a1f, 28))
    assert.are.same({ 2, 2 }, box(tileicon.BACKGROUND, 26))
    row.update({ { sprite = 30098 } }, false, timerbars.read({ border = 0xffffff }))
    assert.are.same({ 1, 1 }, box(0xffffff, 28))
    -- The bar under a debuff's icon drains in its border's colour, or in grey for one too dark to see.
    local function drains(rgb)
      row.update({ { sprite = 30098, left = 5, fill = 1 } }, true, timerbars.read({ border = rgb }))
      return fake.find(function(c, d)
        return d.parent == row.layer and c.height == 2 and c.width == 28 and fake.shown(c)
      end).rgb
    end
    assert.are.same({ 0x3a8dde, draw.COLOURS.dimText }, { drains(0x3a8dde), drains(0x1a1a1a) })
  end)

  it("makes a line of its bars as wide as asked while they match, across those side by side", function()
    local row = auraRow()
    local two = incite(12)
    two[2] = { sprite = 30093, text = "6m", left = 360, full = 360 }
    local bars = timerbars.read({ show = "bars", width = 100, match = true })
    assert.is_true(row.update(two, false, bars))
    assert.are.same({ 100, 100 }, { row.matching(), row.width() })
    row.fit(520)
    assert.are.same({ 520, 520 }, { row.width(), row.bounds.w })
    assert.is_false(row.update(two, false, bars))
    -- Two to a line share the width, less the 8 between them.
    bars.grow, bars.barsPer = "rightdown", 2
    row.update(two, false, bars)
    assert.are.equal(208, row.matching())
    row.fit(520)
    assert.are.same({ 256, 520 }, { row.width(), row.bounds.w })
    -- Turned off it takes its own width again, which moves what is anchored to it.
    bars.match = false
    assert.is_true(row.update(two, false, bars))
    assert.are.same({ 100 }, { row.width(), row.matching() })
    row.update(two, false, nil)
    assert.is_nil(row.matching())
  end)

  it("draws its icons on the row's background in the row's border, and one the player changed on its own", function()
    local two = incite(12)
    two[2] = { sprite = 30093, text = "6m", left = 360, fill = 0.5 }
    local own = tileicon.read({ background = 0x778899, border = 0x111111 })
    local row = view.auraRow(
      fake.component(),
      view.AURA_STYLES.combatBuffs,
      view.tooltip(fake.component()),
      function()
        return {}
      end,
      nil,
      function(sprite)
        return sprite == 30093 and own or nil
      end
    )
    local timers = timerbars.read({ background = 0x445566, border = { colour = 0xffffff, width = 4, outside = true } })
    local function squares(rgb)
      local out = {}
      for _, c in ipairs(fake.created) do
        if c.parent == row.layer and c.rgb == rgb and c.width == c.height and fake.shown(c) then
          out[#out + 1] = c
        end
      end
      return out
    end
    row.update(two, true, timers)
    local edge, first, second = squares(0xffffff)[1], squares(0x445566)[1], squares(0x778899)[1]
    local size = first.width
    assert.are.same({ size + 8, size - 2 }, { edge.width, second.width })
    -- Two borders fit between the icons, and the first has room above it in the layer.
    assert.are.same({ size + 9, true }, { second.x - first.x, edge.x >= 0 and edge.y >= 0 })
    fake.writes = 0
    row.update(two, true, timers)
    assert.are.equal(0, fake.writes)
    timers.show = "bars"
    row.update(two, true, timers)
    assert.are.same({ 1, 1 }, { #squares(0xffffff), #squares(0x778899) })
    fake.writes = 0
    row.update(two, true, timers)
    assert.are.equal(0, fake.writes)
  end)

  it("shows the name an icon was given and the labels it has of its own, the rest as the row's", function()
    local function label(id, field, value)
      return labels.with(tileicon.AURA_LABELS[id].default, field, value)
    end
    local arts = {
      [1] = tileicon.read({ text = "Vuln", labels = { Name = label(3, "on", true) } }),
      [2] = tileicon.read({ labels = { Time = label(1, "colour", "yellow"), Stacks = label(2, "on", false) } }),
    }
    local row = samples.auraRow(function()
      return { name = "Vulnerability" }
    end, function(sprite)
      return arts[sprite]
    end)
    local models = {}
    for i = 1, 3 do
      models[i] = { sprite = i, text = tostring(10 + i), stacks = tostring(i), left = 9, fill = 0.5 }
    end
    row.update(models, false)
    local function shown(content)
      return fake.find(function(c, d)
        return d.content == content and fake.shown(c)
      end)
    end
    -- Along the bottom of its own icon alone.
    local name, b = shown("Vuln"), row.bounds
    assert.is_true(name.y + name.height <= b.y + b.h and name.y > b.y + b.h // 2)
    assert.is_nil(shown("Vulnerability"))
    local function yellow(content)
      return fake.find(function(c, d)
        return d.content == content and d.rgb == 0xffea00 and fake.shown(c)
      end) ~= nil
    end
    assert.are.same({ true, false }, { yellow("12"), yellow("13") })
    assert.are.same({ true, false, true }, { shown("1") ~= nil, shown("2") ~= nil, shown("3") ~= nil })
    -- The time sits higher over the name, as it does over stacks at the bottom.
    assert.is_true(shown("11").y < shown("13").y)
    fake.writes = 0
    row.update(models, false)
    assert.are.equal(0, fake.writes)
    -- A timer bar reads the name in place of the game's.
    row.update(models, false, timerbars.read({ show = "bars" }))
    assert.are.same({ true, true, false }, {
      shown("Vuln") ~= nil,
      shown("Vulnerability") ~= nil,
      shown("2") ~= nil,
    })
    arts[1] = nil
    row.update(models, false)
    assert.is_nil(shown("Vuln"))
  end)

  it("shows as timer bars lined up with its icons, steady when unchanged, and as icons again", function()
    local row = auraRow()
    local bars = timerbars.read({ show = "bars" })
    local two = incite(12)
    two[2] = { sprite = 30093, text = "6m", left = 360, full = 360 }
    assert.is_true(row.update(two, false, bars))
    -- The combat row centres its 250 wide bars where its 40 pixel icons centre.
    assert.are.same({ x = 87, y = 3, w = 250, h = 42 }, row.bounds)
    assert.is_nil(fake.find(function(_, d)
      return d.parent == row.layer and d.width == 38 and d.height == 38
    end))
    fake.writes = 0
    assert.is_false(row.update(two, false, bars))
    row.step(0)
    assert.are.equal(0, fake.writes)
    assert.is_true(row.update(two, false, nil))
    assert.are.same({ x = 171, y = 3, w = 82, h = 40 }, row.bounds)
    assert.are.same({ x = 0, y = 0 }, row.origin)
  end)

  it("fills each bar in the colour its buff or style gives, the row's where it gives none", function()
    local two = incite(12)
    two[2] = { sprite = 30093, text = "6m", left = 360, full = 360 }
    local asked = nil
    local row = view.auraRow(fake.component(), view.AURA_STYLES.combatBuffs, view.tooltip(fake.component()), function()
      return {}
    end, function(sprite, by)
      asked = by
      return sprite == two[1].sprite and 0xaa0000 or nil
    end)
    local function filled(rgb)
      return fake.find(function(_, d)
        return d.rgb == rgb and d.width ~= nil and d.width > 20 and not d.hidden
      end) ~= nil
    end
    local bars = timerbars.read({ show = "bars", colourBy = "style" })
    row.update(two, false, bars)
    assert.are.same({ "style", true, true }, { asked, filled(0xaa0000), filled(timerbars.DEFAULT_RGB.aura) })
    fake.writes = 0
    row.update(two, false, bars)
    assert.are.equal(0, fake.writes)
    row.update(two, false, timerbars.read({ show = "bars", colourBy = "row" }))
    assert.is_false(filled(0xaa0000))
    -- A custom group's bar asks by the entry it holds the buff by.
    local held = {}
    local group = view.auraRow(
      fake.component(),
      view.AURA_STYLES.combatBuffs,
      view.tooltip(fake.component()),
      function()
        return {}
      end,
      function(_, _, entry)
        held[#held + 1] = entry
      end
    )
    group.update(two, false, bars, { "DEFENCE_RESONANCE", 30093 })
    assert.are.same({ "DEFENCE_RESONANCE", 30093 }, held)
  end)

  it("keeps a free placed row of bars still at its bottom edge as it grows up", function()
    local row = auraRow()
    local bars = timerbars.read({ show = "bars", grow = "up" })
    row.update(incite(12), false, bars)
    local bottom = row.bounds.y + row.bounds.h
    local origin = row.origin.y
    local two = incite(12)
    two[2] = { sprite = 30093, text = "6m", left = 360, full = 360 }
    assert.is_true(row.update(two, false, bars))
    assert.are.equal(bottom, row.bounds.y + row.bounds.h)
    assert.are.equal(origin, row.origin.y)
    -- The longest sits at the bottom, nearest the place the list grows up from.
    local incite12 = fake.find(function(_, d)
      return d.content == "12"
    end)
    local sixMinutes = fake.find(function(_, d)
      return d.content == "6m"
    end)
    assert.is_true(sixMinutes.y > incite12.y)
  end)

  it("tells the icon or bar under the mouse while Shift shows its tooltip, as icons and as bars", function()
    local tooltip = view.tooltip(fake.component(), true)
    local row = view.auraRow(fake.component(), view.AURA_STYLES.combatBuffs, tooltip, function()
      return { name = "Incite Fear" }
    end)
    local two = incite(12)
    two[2] = { sprite = 30093, text = "6m", left = 360, full = 360 }
    -- Moves the mouse onto the edge round sprite's icon.
    local function hover(sprite)
      local icon = fake.find(function(c, d)
        return d.sprite == sprite and fake.shown(c)
      end)
      -- A bar's icon sits in a layer that clips it.
      icon = icon.x == 0 and icon.parent or icon
      fake.hook(
        fake.find(function(c, d)
          return fake.hasHook(c, "ONMOUSEOVER") and d.x == icon.x - 1 and d.y == icon.y - 1
        end),
        "ONMOUSEOVER"
      )
    end
    row.update(two, false)
    hover(30093)
    assert.is_nil(row.hovered())
    tooltip.shift(true)
    assert.are.same({ two[2], 2 }, { row.hovered() })
    row.update(two, false, timerbars.read({ show = "bars" }))
    assert.is_nil(row.hovered())
    hover(30093)
    assert.are.same({ two[2], 2 }, { row.hovered() })
    assert.is_not_nil(samples.label("Incite Fear"))
    tooltip.shift(false)
    assert.is_nil(row.hovered())
    -- The world map hides the row under a mouse that never left it.
    view.holdable({ row })
    draw.hold(true)
    tooltip.shift(true)
    assert.is_nil(samples.label("Incite Fear"))
    draw.hold(false)
  end)
end)
