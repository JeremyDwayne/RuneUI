local fake = require("spec/support/fake_ui")
local grows = require("src/lib/grows")
local samples = require("spec/support/samples")
local alerts = require("src/settings/alerts")
local ammo = require("src/track/ammo")
local bardefs = require("src/settings/bardefs")
local colour = require("src/lib/colour")
local draw = require("src/ui/draw")
local samplefight = require("src/track/samplefight")
local savedappearance = require("src/settings/savedappearance")
local savedcooldownbars = require("src/settings/savedcooldownbars")
local style = require("src/settings/style")
local tileborder = require("src/settings/tileborder")
local tileicon = require("src/settings/tileicon")
local view = require("src/elements/view")

local readyTiles = samples.readyTiles
local cooldownBar = samples.cooldownBar
local label = samples.label
-- The game's arrows that mark what revolution presses.
local LOOP = require("spec/support/names").id.Sprite.RS3_ICON_LOBBY_REFRESH_1
-- A charge ready to use, as src/track/cooldowns gives it.
local FULL = { remaining = 0, length = 10.2 }

-- The canvases shown with a border painted 2 px wide in rgb, such as a queued tile's.
local function bandsOf(rgb)
  local out = {}
  for _, c in ipairs(fake.created) do
    local first = c.rects ~= nil and c.rects[1]
    if first and fake.shown(c) and first.h == 2 and first.rgba == draw.opaque(rgb) then
      out[#out + 1] = c
    end
  end
  return out
end

describe("cooldownbar", function()
  before_each(fake.reset)

  it("makes no client writes when a cooldown bar redraws unchanged tiles", function()
    local tiles = readyTiles(9)
    tiles[6].queued = true
    tiles[2] = { key = "MAGIC_BLAST", name = "Blast", initials = "BLA", icon = 13309, keybind = "Q", remaining = 3.6 }
    tiles[3].count = "8"
    tiles[3].stacks = { key = "necrosis", count = 8, max = 12, gold = 6, notch = 6 }
    tiles[4].count = "1"
    tiles[4].charges = { FULL, { remaining = 6, length = 10.2 } }
    tiles[5].count = "2/3"
    for _, way in ipairs(grows.ALL) do
      local grow = way.id
      local g = cooldownBar(36, 7, grow)
      g.update(tiles)
      fake.writes = 0
      g.configure(savedcooldownbars.bar({ perRow = 7, grow = grow }))
      g.update(tiles)
      assert.are.equal(0, fake.writes, grow)
    end
  end)

  it(
    "shows the icon the player chose, zoomed under its labels, while its buff runs, with no writes when steady",
    function()
      local art = {}
      local root = fake.component()
      local g = view.cooldownBar(root, view.tooltip(fake.component()), nil, function(key)
        return art[key]
      end)
      g.configure(savedcooldownbars.bar({ size = 42, perRow = 7 }))
      local tiles = readyTiles(2)
      tiles[1].buff = { sprite = 77, text = "9", left = 9, full = 10, fill = 0.9 }
      tiles[2].buff = tiles[1].buff
      g.update(tiles)
      local before = fake.live(root)
      art[tiles[1].key] = { icon = 555, zoom = 200, x = 0, y = 0 }
      art[tiles[2].key] = { zoom = 200, x = 0, y = 0 }
      g.update(tiles)
      assert.are.equal(before + 2, fake.live(root))
      local function icon(sprite)
        return fake.find(function(c)
          return c.sprite == sprite
        end)
      end
      local chosen, whole = icon(555), icon(77)
      assert.are.same({ 80, -20, 40, 40 }, { chosen.width, chosen.x, chosen.parent.width, whole.width })
      fake.writes = 0
      g.update(tiles)
      assert.are.equal(0, fake.writes)
    end
  )

  it("draws an icon's own background in place of its bar's, and the bar's again once it has none", function()
    local art = {}
    local g = view.cooldownBar(fake.component(), view.tooltip(fake.component()), nil, function(key)
      return art[key]
    end)
    g.configure(savedcooldownbars.bar({ size = 36, perRow = 7, background = 0x445566 }))
    local tiles = readyTiles(2)
    -- The two tiles' backgrounds, both solid.
    local function backgrounds()
      local out = {}
      for _, c in ipairs(fake.created) do
        if c.width == 34 and fake.shown(c) and (c.alpha or 1) == 1 and (c.rgb == 0x445566 or c.rgb == 0xffffff) then
          out[#out + 1] = c.rgb
        end
      end
      return out
    end
    art[tiles[1].key] = { background = 0xffffff, zoom = 100, x = 0, y = 0 }
    g.update(tiles)
    assert.are.same({ 0xffffff, 0x445566 }, backgrounds())
    fake.writes = 0
    g.update(tiles)
    assert.are.equal(0, fake.writes)
    art[tiles[1].key] = nil
    g.update(tiles)
    assert.are.same({ 0x445566, 0x445566 }, backgrounds())
  end)

  -- A bar of two ready tiles bound to Q and W, art giving each key's record. Returns the bar, its tiles and art.
  local function owned(changes)
    local art = {}
    local g = view.cooldownBar(fake.component(), view.tooltip(fake.component()), nil, function(key)
      return art[key]
    end)
    changes.size = 36
    g.configure(savedcooldownbars.bar(changes))
    local tiles = readyTiles(2)
    tiles[1].keybind, tiles[2].keybind = "Q", "W"
    return g, tiles, art
  end

  local function setting(changes)
    local out = { on = true, place = 1, x = 0, y = 0, size = "hud", colour = "hud" }
    for field, value in pairs(changes) do
      out[field] = value
    end
    return out
  end

  it("makes room for an icon's own label moved past it", function()
    local g, tiles, art = owned({})
    g.update(tiles)
    local before = g.origin.x
    art[tiles[1].key] = tileicon.read({ labels = { keybind = setting({ x = -20 }) } })
    g.update(tiles)
    assert.are.equal(before + 21, g.origin.x)
    assert.is_true(label("Q").x >= 0)
  end)

  it("draws an icon's own labels, name and border in place of its bar's, and the bar's on every other icon", function()
    local g, tiles, art = owned({ border = 0x445566, labels = { name = { on = false } } })
    art[tiles[1].key] = tileicon.read({
      border = 0xffffff,
      text = "Staff",
      labels = { keybind = setting({ place = 3, size = 15, colour = 0x9fd3ee }), name = setting({ place = 8 }) },
    })
    g.update(tiles)
    local first, second = label("Q"), label("W")
    assert.are.same({ ui.AlignMode.BOTTOMRIGHT, 0x9fd3ee, "MUSEO_SANS_15PT_BOLD" }, {
      first.alignHorizontal,
      first.rgb,
      first.font,
    })
    assert.are.equal(ui.AlignMode.TOPLEFT, second.alignHorizontal)
    assert.is_not_nil(label("Staff"))
    assert.is_nil(label("Tile 2"))
    local edges = {}
    for _, c in ipairs(fake.created) do
      edges[#edges + 1] = c.width == 36 and c.height == 36 and fake.shown(c) and c.rgb or nil
    end
    assert.are.same({ 0xffffff, 0x445566 }, edges)
    fake.writes = 0
    g.update(tiles)
    assert.are.equal(0, fake.writes)
    art[tiles[1].key] = nil
    g.update(tiles)
    assert.are.same({ ui.AlignMode.TOPLEFT, nil }, { label("Q").alignHorizontal, label("Staff") })
  end)

  it("hides a label on the one icon it is off for, which leaves its buff to the buff rows", function()
    local g, tiles, art = owned({})
    tiles[1].buff, tiles[2].buff = { sprite = 11, text = "9" }, { sprite = 12, text = "8" }
    art[tiles[1].key] =
      tileicon.read({ labels = { buff = setting({ on = false }), keybind = setting({ on = false }) } })
    g.update(tiles)
    assert.are.same({}, { label("9"), label("Q") })
    assert.is_not_nil(label("8") and label("W"))
    assert.are.same({ [12] = true }, g.shownBuffs)
  end)

  it("draws a timer bar by its icon's own labels, with its name unless that or its bar's is off", function()
    local g, tiles, art = owned({ timers = { show = "bars" } })
    art[tiles[1].key] = tileicon.read({
      text = "Mine",
      labels = { name = setting({ on = true }), seconds = setting({ colour = 0x112233 }) },
    })
    art[tiles[2].key] = tileicon.read({ labels = { name = setting({ on = false }) } })
    for i, tile in ipairs(tiles) do
      tile.name, tile.ready, tile.remaining, tile.cooldown = "Ability", false, 10 * i, 60
    end
    g.update(tiles)
    assert.are.equal(0x112233, label("10").rgb)
    assert.are_not.equal(0x112233, label("20").rgb)
    assert.are.same({ true, false }, { label("Mine") ~= nil, label("Ability") ~= nil })
    fake.writes = 0
    g.update(tiles)
    assert.are.equal(0, fake.writes)
    g.configure(savedcooldownbars.bar({ size = 36, timers = { show = "bars", name = false } }))
    g.update(tiles)
    assert.is_nil(label("Mine"))
  end)

  it("shows an icon's own label as its bar's shows until it is turned on or off for the icon alone", function()
    local g, tiles, art = owned({})
    art[tiles[1].key] = tileicon.read({ text = "Mine", labels = { name = setting({ on = "bar", colour = 0x112233 }) } })
    local function named(changes)
      changes.size = 36
      g.configure(savedcooldownbars.bar(changes))
      tiles[1].ready, tiles[1].remaining, tiles[1].cooldown = false, 10, 60
      g.update(tiles)
      return label("Mine") ~= nil and label("Mine").rgb
    end
    assert.is_false(named({}))
    assert.are.equal(0x112233, named({ labels = { name = { on = true } } }))
    assert.are.equal(0x112233, named({ timers = { show = "bars" } }))
    assert.is_false(named({ timers = { show = "bars", name = false }, labels = { name = { on = true } } }))
  end)

  it("follows a change to its bar in the labels an icon has not set, and outlines a size only it uses", function()
    -- Noto Sans at these sizes has outlined copies, and none at 26.
    local g, tiles, art = owned({})
    local bar = savedcooldownbars.bar({ size = 36 })
    for _, shown in pairs(bar.labels) do
      shown.size = 11
    end
    g.configure(bar)
    g.setLook(samples.look({ font = "noto", textStep = 1, edge = "outline" }))
    g.update(tiles)
    -- Whether a shown label reading content has copies of its text round it.
    local function copied(content)
      return fake.find(function(c, d)
        return d.content == content and draw.takesEdge(c)
      end) ~= nil
    end
    assert.is_false(copied("Q"))
    art[tiles[1].key] = tileicon.read({ labels = { count = setting({ size = 26 }) } })
    tiles[1].count = "3"
    g.update(tiles)
    local built = #fake.created
    fake.writes = 0
    g.update(tiles)
    assert.are.same({ built, 0 }, { #fake.created, fake.writes })
    assert.is_true(copied("3"))
    bar.labels.keybind.place = 7
    g.configure(bar)
    g.update(tiles)
    assert.are.equal(label("W").y, label("Q").y)
    assert.are.equal(ui.AlignMode.TOPLEFT, label("Q").alignHorizontal)
  end)

  it("fades a held cooldown bar by each part's own alpha, and redraws unchanged tiles with no writes", function()
    local tiles = readyTiles(3)
    tiles[2] = { key = "MAGIC_BLAST", name = "Blast", initials = "BLA", icon = 13309, keybind = "Q", remaining = 3.6 }
    local g = cooldownBar()
    view.hudLayers({ g })
    g.update(tiles)
    local alphas = {}
    for _, c in ipairs(fake.created) do
      alphas[c] = c.alpha or 1
    end
    draw.fade(0.3)
    g.update(tiles)
    fake.writes = 0
    g.update(tiles)
    draw.fade(0.3)
    assert.are.equal(0, fake.writes)
    local faded = 0
    for c, alpha in pairs(alphas) do
      if fake.under(c, g.layer) then
        assert.is_near(alpha * 0.3, c.alpha, 1e-9)
        faded = faded + 1
      end
    end
    assert.is_true(faded > 10)
    draw.fade(1)
    for c, alpha in pairs(alphas) do
      if fake.under(c, g.layer) then
        assert.is_near(alpha, c.alpha, 1e-9)
      end
    end
  end)

  it("counts a cooling tile's whole seconds down between server ticks, writing only when they change", function()
    local g = cooldownBar()
    g.update({ { key = "MAGIC_BLAST", name = "Blast", initials = "BLA", icon = 13309, remaining = 4.2 } }, 0)
    assert.is_not_nil(label("5"))
    g.step(0.2)
    assert.is_not_nil(label("4"))
    fake.writes = 0
    g.step(0.58)
    assert.are.equal(0, fake.writes)
  end)

  it("writes a tile's count once when it changes", function()
    local g = cooldownBar()
    local tile = { key = "MAGIC_SURGE", name = "Surge", initials = "S", icon = 14233, ready = true, count = "2" }
    tile.charges = { FULL, FULL }
    g.update({ tile })
    tile.count = "1"
    fake.writes = 0
    g.update({ tile })
    local writes = fake.writes
    assert.is_not_nil(label("1"))
    assert.is_true(writes > 0)
    fake.writes = 0
    g.update({ tile })
    assert.are.equal(0, fake.writes)
  end)

  it("writes a tile's count in the 13 pt body font on a small tile", function()
    local g = cooldownBar(30)
    g.update({
      { key = "MAGIC_SURGE", name = "Surge", initials = "S", icon = 14233, ready = true, count = "1" },
    })
    local look = style.look(samples.appearance(), nil)
    local body = look.outline and style.outlineFont(look.fonts.body) or look.fonts.body
    assert.are.equal(body, label("1").font)
  end)

  it("fills a spender's tile bar to its count in the row colour, growing it with whole casts gold", function()
    local g = cooldownBar(36)
    local tile = { key = "NECROMANCY_FINGER_OF_DEATH", name = "Finger of Death", initials = "FOD", icon = 30077 }
    tile.ready = true
    tile.count = "5"
    tile.stacks = { key = "necrosis", count = 5, max = 12, gold = 0, notch = 6 }
    g.update({ tile })
    local function shownRect(rgb)
      return fake.find(function(_, d)
        return d.rgb == rgb and d.height ~= nil and d.height <= 8
      end)
    end
    local fill = shownRect(bardefs.BY_NAME.necrosis.rgb)
    assert.are.same({ 14, 3 }, { fill.width, fill.height })
    assert.is_nil(shownRect(bardefs.GOLD))
    local notch = shownRect(draw.COLOURS.highlight)
    assert.are.same({ 2, 3 }, { notch.width, notch.height })
    tile.count = "6"
    tile.stacks = { key = "necrosis", count = 6, max = 12, gold = 6, notch = 6 }
    g.update({ tile })
    local gold = shownRect(bardefs.GOLD)
    assert.are.same({ 17, 5, 5, 5 }, { gold.width, gold.height, fill.height, notch.height })
    fake.writes = 0
    g.update({ tile })
    assert.are.equal(0, fake.writes)
  end)

  it("shows a white bar for each charge, filling between server ticks as it returns", function()
    local g = cooldownBar(36)
    local tile = { key = "MAGIC_SURGE", name = "Surge", initials = "S", icon = 14233, ready = true }
    -- The place across and width of each bar shown.
    local function bars()
      local out = {}
      for _, c in ipairs(fake.created) do
        if fake.shown(c) and c.rgb == draw.COLOURS.highlight and c.height == 3 then
          out[#out + 1] = { c.x - g.bounds.x, c.width }
        end
      end
      return out
    end
    tile.charges = { FULL, { remaining = 6, length = 10.2 } }
    g.update({ tile }, 0)
    assert.are.same({ { 1, 16 }, { 19, 6 } }, bars())
    g.step(0.45)
    assert.are.same({ { 1, 16 }, { 19, 7 } }, bars())
    fake.writes = 0
    g.step(0.46)
    assert.are.equal(0, fake.writes)
    tile.charges = { { remaining = 3, length = 10.2 }, { remaining = 6, length = 10.2 } }
    g.update({ tile }, 0)
    assert.are.same({ { 1, 11 }, { 19, 6 } }, bars())
    -- With both back nothing is left to move.
    tile.charges = { FULL, FULL }
    g.update({ tile }, 0)
    assert.are.same({ { 1, 16 }, { 19, 16 } }, bars())
    fake.writes = 0
    g.step(0.5)
    assert.are.equal(0, fake.writes)
    -- One charge takes the whole width, and an ability with none has no bar.
    tile.charges = { FULL }
    g.update({ tile }, 0)
    assert.are.same({ { 1, 34 } }, bars())
    tile.charges = nil
    g.update({ tile }, 0)
    assert.are.same({}, bars())
  end)

  -- The box { x, y, w, h } in a 36 px tile's border of each shown part whose colour is rgb.
  local function boxes(g, rgb)
    local out = {}
    for _, c in ipairs(fake.created) do
      if fake.shown(c) and c.rgb == rgb and c.width ~= nil and math.min(c.width, c.height) <= 5 then
        out[#out + 1] = { c.x - g.bounds.x - 1, c.y - g.bounds.y - 1, c.width, c.height }
      end
    end
    return out
  end

  it("draws the bars along the edge the bar is set to, up from the bottom on a side", function()
    local charged = { key = "MAGIC_SURGE", name = "Surge", initials = "S", icon = 14233, ready = true }
    charged.charges = { FULL, { remaining = 5.1, length = 10.2 } }
    local stacked = { key = "NECROMANCY_FINGER_OF_DEATH", name = "Finger", initials = "F", icon = 30077, ready = true }
    stacked.stacks = { key = "necrosis", count = 6, max = 12, gold = 0 }
    local buffed = { key = "MAGIC_SUNSHINE", name = "Sunshine", initials = "S", icon = 14233, ready = true }
    buffed.buff = { sprite = 1, text = "20", left = 20, full = 40, fill = 0.5 }
    local white, necrosis = draw.COLOURS.highlight, bardefs.BY_NAME.necrosis.rgb
    local run = samples.appearance()
    run = style.look(run, nil).highlights.run.rgb
    local drawn = {}
    for _, edge in ipairs(savedcooldownbars.INDICATORS) do
      fake.reset()
      local g = view.cooldownBar(fake.component(), view.tooltip(fake.component()))
      g.configure(savedcooldownbars.bar({ size = 36, buffStyle = "bar", indicators = edge.id }))
      drawn[edge.id] = {}
      for i, tile in ipairs({ charged, stacked, buffed }) do
        g.update({ tile }, 0)
        drawn[edge.id][i] = boxes(g, ({ white, necrosis, run })[i])
        fake.writes = 0
        g.update({ tile }, 0)
        assert.are.equal(0, fake.writes)
      end
    end
    assert.are.same({
      top = { { { 0, 0, 16, 3 }, { 18, 0, 8, 3 } }, { { 0, 0, 17, 3 } }, { { 1, 1, 16, 3 } } },
      bottom = { { { 0, 31, 16, 3 }, { 18, 31, 8, 3 } }, { { 0, 31, 17, 3 } }, { { 1, 30, 16, 3 } } },
      left = { { { 0, 18, 3, 16 }, { 0, 8, 3, 8 } }, { { 0, 17, 3, 17 } }, { { 1, 17, 3, 16 } } },
      right = { { { 31, 18, 3, 16 }, { 31, 8, 3, 8 } }, { { 31, 17, 3, 17 } }, { { 30, 17, 3, 16 } } },
    }, drawn)
  end)

  it("keeps each text where its setting puts it and at one size, whatever else its icon shows", function()
    local stacks = { key = "necrosis", count = 6, max = 12, gold = 6 }
    local buff = { sprite = 1, text = "20", left = 20, full = 40, fill = 0.5 }
    local cooling = { remaining = 6, keybind = "s-F8", count = "2/3", charges = { FULL, FULL }, stacks = stacks }
    local running = { ready = true, keybind = "s-F8", count = "2/3", buff = buff, stacks = stacks }
    for _, edge in ipairs(savedcooldownbars.INDICATORS) do
      local g = view.cooldownBar(fake.component(), view.tooltip(fake.component()))
      g.configure(savedcooldownbars.bar({ size = 30, buffStyle = "bar", indicators = edge.id }))
      -- Where the text reading content is, and its font, on an icon that shows what shows holds.
      local function drawn(content, shows)
        local tile = { key = "RANGED_ESCAPE", name = "Escape", initials = "E", icon = 14233 }
        for field, value in pairs(shows) do
          tile[field] = value
        end
        g.update({ tile }, 0)
        local text = label(content)
        return { text.x, text.y, text.width, text.height, text.font }
      end
      assert.are.same(drawn("6", { remaining = 6 }), drawn("6", cooling), edge.id)
      assert.are.same(drawn("20", { ready = true, buff = buff }), drawn("20", running), edge.id)
      for _, field in ipairs({ "keybind", "count" }) do
        local alone = drawn(cooling[field], { ready = true, [field] = cooling[field] })
        assert.are.same(alone, drawn(cooling[field], cooling), edge.id)
        assert.are.same(alone, drawn(cooling[field], running), edge.id)
      end
      g.conceal(nil)
    end
  end)

  it("stacks what a tile draws the same way, whichever shows first", function()
    local shows = {
      { ready = true },
      { queued = true },
      { charges = { FULL, FULL } },
      { stacks = { key = "necrosis", count = 6, max = 12, gold = 6 } },
      { buff = { sprite = 1, text = "20", left = 20, full = 40, fill = 0.5 } },
      { name = "Rend" },
      { count = "2/3" },
    }
    local look = samples.appearance()
    look.readyBorder = "double"
    local record = { size = 36, readyBorder = true, buffStyle = "bar", labels = { name = setting({ on = true }) } }
    for _, order in ipairs({ { 1, #shows, 1 }, { #shows, 1, -1 } }) do
      fake.reset()
      local g = cooldownBar(36)
      g.setLook(style.look(look, nil))
      g.configure(savedcooldownbars.bar(record))
      local tile = { key = "MELEE_REND", icon = 14233, keybind = "Q" }
      for i = order[1], order[2], order[3] do
        for field, value in pairs(shows[i]) do
          tile[field] = value
        end
        g.update({ tile }, 0)
        g.press("Q")
      end
      -- From the lowest up: the border, the bars along an edge, the time, the name, the keybind and count, and the
      -- lit key.
      local levels = { {}, {}, { label("20") }, { label("Rend") }, { label("Q"), label("2/3") }, {} }
      for _, c in ipairs(fake.created) do
        local level = c.texts and 6
          or c.rects and c.width == 34 and 1
          or c.rgb and (c.height == 3 or c.height == 5) and 2
        if level and fake.shown(c) then
          table.insert(levels[level], c)
        end
      end
      assert.are.same({ 1, true, 1 }, { #levels[1], #levels[2] > 6, #levels[6] })
      for i = 2, #levels do
        for _, over in ipairs(levels[i]) do
          for _, under in ipairs(levels[i - 1]) do
            assert.is_true(fake.above(over, under), "level " .. i .. ", from " .. order[1])
          end
        end
      end
    end
  end)

  it("gives a tile one border: queued, or else its running buff's, or else ready's, whichever showed first", function()
    local look = { queuedColour = 0x111111, runColour = 0x222222, readyColour = 0x333333 }
    look.runBorder, look.readyBorder = "solid", "solid"
    local shows = { queued = true, buff = { sprite = 1, text = "20", left = 20, full = 40, fill = 0.5 }, ready = true }
    local function bands()
      return { #bandsOf(0x111111), #bandsOf(0x222222), #bandsOf(0x333333) }
    end
    for first in pairs(shows) do
      fake.reset()
      local g = cooldownBar(36)
      g.setLook(samples.look(look))
      g.configure(savedcooldownbars.bar({ size = 36, readyBorder = true }))
      local tile = { key = "MELEE_REND", name = "Rend", icon = 14233, [first] = shows[first] }
      g.update({ tile }, 0)
      tile.queued, tile.buff, tile.ready = true, shows.buff, true
      g.update({ tile }, 0)
      assert.are.same({ 1, 0, 0 }, bands(), first)
      tile.queued = false
      g.update({ tile }, 0)
      assert.are.same({ 0, 1, 0 }, bands(), first)
      tile.buff = nil
      g.update({ tile }, 0)
      assert.are.same({ 0, 0, 1 }, bands(), first)
    end
  end)

  it("shows its tiles once there is room, built with room for only some of its layers", function()
    for left = 1, 7 do
      fake.reset()
      local root = fake.component()
      fake.limit = left
      local g = cooldownBar(36, 10, "down", root)
      g.update(readyTiles(1))
      fake.limit = nil
      g.retry()
      g.update(readyTiles(1))
      assert.is_not_nil(label("T1"), left .. " left")
    end
  end)

  it("borders the queued tile in gold with a light segment once round each tick, and drops it once fired", function()
    local g = cooldownBar(38)
    local tiles = readyTiles(2)
    g.update(tiles, 0)
    local built = #fake.created
    tiles[2].queued = true
    g.update(tiles, 0)
    assert.are.equal(built + 4, #fake.created)
    local function shownOf(rgb)
      local list = {}
      for _, c in ipairs(fake.created) do
        if fake.shown(c) and c.rgb == rgb then
          list[#list + 1] = c
        end
      end
      return list
    end
    local band = bandsOf(bardefs.GOLD)
    local x = band[1].x
    local firstEdge = fake.find(function(_, d)
      return d.width == 38 and d.rgb == draw.COLOURS.border
    end)
    -- The band is inside the tile's black edge.
    assert.are.same({ 1, 41 }, { #band, x - firstEdge.x })
    -- At the tick the segment, 30% of the way round, covers the top and the first 6 px of the right side.
    local chase = shownOf(0xfff1c4)
    assert.are.same({ x, 1, 36, 2 }, { chase[1].x, chase[1].y, chase[1].width, chase[1].height })
    assert.are.same({ x + 34, 1, 2, 8 }, { chase[2].x, chase[2].y, chase[2].width, chase[2].height })
    -- A quarter of a tick later it covers the right side and the first 6 px of the bottom.
    g.step(0.15)
    chase = shownOf(0xfff1c4)
    assert.are.same({ x + 34, 1, 2, 36 }, { chase[1].x, chase[1].y, chase[1].width, chase[1].height })
    assert.are.same({ x + 28, 35, 8, 2 }, { chase[2].x, chase[2].y, chase[2].width, chase[2].height })
    fake.writes = 0
    g.step(0.151)
    assert.are.equal(0, fake.writes)
    tiles[2].queued = false
    g.update(tiles, 0)
    assert.are.same({ 0, 0 }, { #bandsOf(bardefs.GOLD), #shownOf(0xfff1c4) })
    fake.writes = 0
    g.step(0.3)
    assert.are.equal(0, fake.writes)
    tiles[2].queued = true
    built = #fake.created
    g.update(tiles, 0)
    assert.are.same({ built, 1 }, { #fake.created, #bandsOf(bardefs.GOLD) })
  end)

  it("borders every ability its queued slot stands for, and one that has two tiles once", function()
    local g = cooldownBar(38)
    local tiles = readyTiles(3)
    for i, acting in ipairs({ "CONSTITUTION_SPECIAL_ATTACK", "WEAPON_INSTABILITY", "WEAPON_INSTABILITY" }) do
      tiles[i].acting, tiles[i].queued = acting, true
    end
    g.update(tiles, 0)
    assert.are.equal(2, #bandsOf(bardefs.GOLD))
  end)

  it("makes no writes stepping a bar with no cooling tile", function()
    local g = cooldownBar()
    g.update(readyTiles(3))
    fake.writes = 0
    g.step(0.3)
    assert.are.equal(0, fake.writes)
  end)

  -- The shown wipes on g's tiles, left to right.
  local function wipes(g)
    local out = {}
    for _, c in ipairs(fake.created) do
      if fake.under(c, g.layer) and c.runs ~= nil and fake.shown(c) then
        out[#out + 1] = c
      end
    end
    return out
  end

  it("runs the global cooldown once over each ready tile, left lit, and writes nothing as it runs", function()
    local g = cooldownBar()
    local tiles = readyTiles(4)
    tiles[2].ready, tiles[2].remaining = false, 7.2
    tiles[3].passive = true
    g.update(tiles, 0)
    assert.are.equal(0, #wipes(g))
    g.update(tiles, 0.1, { start = 1000, remaining = 1.8, length = 1.8 })
    local shown = wipes(g)
    assert.are.equal(2, #shown)
    assert.are.same({ 1.8, 0.1, 7 }, { shown[1].length, math.floor(shown[1].curValue * 10 + 0.5) / 10, shown[1].flags })
    -- Only the cooling tile is dimmed.
    local dims = 0
    for _, c in ipairs(fake.created) do
      dims = dims + (fake.shown(c) and c.fill and c.rgb == 0 and c.width == 34 and 1 or 0)
    end
    assert.are.equal(1, dims)
    fake.writes = 0
    g.update(tiles, 0, { start = 1000, remaining = 1.2, length = 1.8 })
    assert.are.equal(0, fake.writes)
    g.update(tiles, 0, { start = 1003, remaining = 1.8, length = 1.8 })
    assert.are.equal(2, shown[1].runs)
    g.update(tiles, 0)
    assert.are.equal(0, #wipes(g))
  end)

  it("runs no global cooldown over a tile that is off it, nor in the sample fight", function()
    local g = cooldownBar()
    local tiles = readyTiles(3)
    tiles[2].offGlobal = true
    g.update(tiles, 0, { start = 1000, remaining = 1.8, length = 1.8 })
    assert.are.equal(2, #wipes(g))
    -- The sample fight runs it over the second of every three.
    local function sampled()
      g.update(samplefight.tiles(tiles, function() end), 0, samplefight.GLOBAL)
      return #wipes(g)
    end
    assert.are.equal(0, sampled())
    tiles[2].offGlobal = false
    assert.are.equal(1, sampled())
  end)

  it("greys out a ready ability on no action bar, with no border, wipe or flash, until its buff runs", function()
    local g = view.cooldownBar(fake.component(), view.tooltip(fake.component()))
    g.setLook(samples.look({ readyColour = 0x123456, readyBorder = "solid" }))
    local tiles = readyTiles(1)
    local tile = tiles[1]
    tile.icon = 101
    -- The tile's tint, wipes, ready borders and flashes as its ability comes off cooldown on a bar with settings.
    local function seen(settings)
      settings.size, settings.readyBorder, settings.readyFlash = 36, true, true
      g.configure(savedcooldownbars.bar(settings))
      tile.ready, tile.remaining = false, 3
      g.update(tiles)
      tile.ready, tile.remaining = true, nil
      g.update(tiles, 0, { start = 1000, remaining = 1.8, length = 1.8 })
      local icon = fake.find(function(c, d)
        return fake.under(c, g.layer) and d.sprite == 101
      end)
      local flash = fake.find(function(c, d)
        return fake.under(c, g.layer) and d.fill and d.rgb == draw.COLOURS.highlight and d.width == 34
      end)
      return { icon.rgb, #wipes(g), #bandsOf(0x123456), flash and 1 or 0 }
    end
    tile.offBar = true
    assert.are.same({ 0x333333, 0, 0, 0 }, seen({}))
    fake.hook(
      fake.find(function(c)
        return fake.hasHook(c, "ONMOUSEOVER")
      end),
      "ONMOUSEOVER"
    )
    assert.is_not_nil(label("Not on an action bar"))
    assert.are.same({ 0xffffff, 1, 1, 1 }, seen({ offBar = "show" }))
    tile.buff = { sprite = 101, text = "24", left = 24, full = 30, fill = 0.8 }
    assert.are.equal(0xffffff, seen({})[1])
  end)

  it("draws no wipe while its bar turns it off, and one again at the bar's opacity as it turns on", function()
    local g = cooldownBar()
    local global = { start = 1000, remaining = 1.8, length = 1.8 }
    g.update(readyTiles(2), 0, global)
    g.configure(savedcooldownbars.bar({ swipe = false }))
    assert.are.equal(0, #wipes(g))
    g.configure(savedcooldownbars.bar({}))
    assert.are.same({ 2, 0.45 }, { #wipes(g), wipes(g)[1].alpha })
    g.configure(savedcooldownbars.bar({ swipeOpacity = 70 }))
    g.update(readyTiles(2), 0, global)
    assert.are.same({ 0.7, 1 }, { wipes(g)[1].alpha, wipes(g)[1].runs })
  end)

  it("tints a tile's icon and keybind as the native bar does while its ability can't be cast", function()
    local g = cooldownBar()
    local tile = {
      key = "MAGIC_WILD_MAGIC",
      name = "Wild Magic",
      initials = "WM",
      icon = 14385,
      keybind = "W",
      ready = true,
      usable = false,
    }
    g.update({ tile })
    local icon = fake.find(function(_, d)
      return d.sprite == 14385
    end)
    local keybind = label("W")
    assert.are.same({ 0x333333, 0xa5a5a5, 0.6 }, { icon.rgb, keybind.rgb, keybind.alpha })
    tile.usable = true
    g.update({ tile })
    assert.are.same({ 0xffffff, 1 }, { icon.rgb, keybind.alpha })
  end)

  it("keeps a tile the action bar marks unusable lit while its ability's buff runs", function()
    local g = cooldownBar(36)
    g.configure(savedcooldownbars.bar({ size = 36, buffStyle = "bar" }))
    local tile = {
      key = "RANGED_DEATHS_SWIFTNESS",
      name = "Death's Swiftness",
      initials = "DS",
      icon = 20186,
      keybind = "V",
      remaining = 50,
      usable = false,
      buff = { sprite = 20185, text = "24", left = 24, full = 30, fill = 0.8 },
    }
    g.update({ tile })
    -- The tile shows the buff's icon while it runs, the same component as its own.
    local icon = fake.find(function(_, d)
      return d.sprite == 20185
    end)
    assert.are.same({ 0xffffff, 1 }, { icon.rgb, label("V").alpha })
    tile.buff = nil
    g.update({ tile })
    assert.are.equal(0x333333, icon.rgb)
  end)

  it("places, sizes and colours each label from its bar's settings, and shows the name once on", function()
    local g = cooldownBar(36)
    local tiles = readyTiles(1)
    tiles[1].keybind = "Q"
    tiles[1].name = "Tile"
    g.update(tiles)
    assert.is_nil(label("Tile"))
    local settings = savedcooldownbars.bar({ size = 36, perRow = 7 })
    settings.labels.keybind = { on = true, place = 9, x = 2, y = -1, size = 15, colour = 0x9fd3ee }
    settings.labels.name.on = true
    g.configure(settings)
    g.update(tiles)
    local name = label("Tile")
    local x, y = name.x, name.y - 2
    assert.are.same({ 36, ui.AlignMode.CENTRE }, { name.width, name.alignHorizontal })
    local keybind = label("Q")
    assert.are.same(
      { x + 36 - 3 - 30 + 2, y + 36 - 2 - 17 - 1, 30, 17, ui.AlignMode.BOTTOMRIGHT, 0x9fd3ee },
      { keybind.x, keybind.y, keybind.width, keybind.height, keybind.alignHorizontal, keybind.rgb }
    )
    assert.are.equal("MUSEO_SANS_15PT_BOLD", keybind.font)
    g.configure(settings)
    settings.labels.keybind.on = false
    g.configure(settings)
    g.update(tiles)
    assert.is_nil(label("Q"))
  end)

  it("names an item tile by its short name, or its weapon's initials, by default, and no ability tile", function()
    local g = cooldownBar(35)
    local tiles = {
      { key = "WEAPON_X", name = "Ek-ZekKil", initials = "E", icon = 1, ready = true, item = true },
      { key = "AMMO_IN_USE", name = "Deathspore arrows", short = "Spore", icon = 2, ready = true, item = true },
      { key = "MAGIC_SURGE", name = "Surge", initials = "S", icon = 3, ready = true },
      { key = "SPECIAL", name = "Weapon Special Attack", short = "Spec", icon = 4, ready = true, item = true },
    }
    g.update(tiles)
    assert.are.same({ true, true, false }, { label("EZK") ~= nil, label("Spore") ~= nil, label("Surge") ~= nil })
    assert.is_not_nil(label("Spec"))
    local settings = savedcooldownbars.bar({ size = 35, perRow = 7 })
    settings.labels.itemName.on = false
    g.configure(settings)
    g.update(tiles)
    assert.is_nil(label("Spore"))
  end)

  it("shortens each name to its initials on a 45 px tile, at 9 pt in the 9 pt font", function()
    local g = cooldownBar(45)
    local settings = savedcooldownbars.bar({ size = 45, perRow = 7 })
    settings.labels.name.on = true
    g.configure(settings)
    local tiles = {
      { key = "A", name = "Fractured Staff of Armadyl", initials = "F", icon = 1, ready = true },
      { key = "B", name = "Ek-ZekKil", initials = "E", icon = 2, ready = true },
    }
    g.update(tiles)
    assert.is_not_nil(label("FSoA"))
    assert.is_not_nil(label("EZK"))
    settings.labels.name.size = 9
    g.configure(settings)
    g.update(tiles)
    assert.are.equal("NOTOSANS_9", label("FSoA").font)
    fake.writes = 0
    g.update(tiles)
    assert.are.equal(0, fake.writes)
  end)

  it("fills every tile, a weapon special's too, in the one default background until the bar has its own", function()
    local g = cooldownBar(36)
    local tiles = readyTiles(2)
    tiles[2].item = true
    g.update(tiles)
    local function filled(rgb)
      local n = 0
      fake.find(function(_, d)
        n = n + ((d.rgb == rgb and d.width == 34 and d.height == 34) and 1 or 0)
        return false
      end)
      return n
    end
    assert.are.equal(2, filled(tileicon.BACKGROUND))
    g.configure(savedcooldownbars.bar({ size = 36, perRow = 7, background = 0x445566 }))
    g.update(tiles)
    assert.are.equal(2, filled(0x445566))
  end)

  it("fills and edges its tiles in the bar's own colours, and writes nothing on a steady tick", function()
    local g = cooldownBar(36)
    g.update(readyTiles(1))
    local function shownRect(rgb)
      return fake.find(function(_, d)
        return d.rgb == rgb and d.width ~= nil and d.width >= 34 and d.height == d.width
      end)
    end
    assert.is_not_nil(shownRect(tileicon.BACKGROUND))
    local border = tileborder.new(0x112233, 1, false)
    local settings = savedcooldownbars.bar({ size = 36, perRow = 7, background = 0x445566, border = border })
    g.configure(settings)
    g.update(readyTiles(1))
    assert.are.same({ 34, 36 }, { shownRect(0x445566).width, shownRect(0x112233).width })
    fake.writes = 0
    g.configure(settings)
    g.update(readyTiles(1))
    assert.are.equal(0, fake.writes)
  end)

  it("gives an outside border room in the layer without moving the bar, and one icon a border of its own", function()
    local own = { border = tileborder.new(0x778899, 2, false), zoom = 100, x = 0, y = 0 }
    local root = fake.component()
    local g = view.cooldownBar(root, view.tooltip(root), nil, function(key)
      return key == readyTiles(2)[2].key and own or nil
    end)
    g.setLook(samples.look())
    local function edge(rgb)
      return fake.find(function(_, d)
        return d.rgb == rgb and d.width == d.height and d.width >= 36
      end)
    end
    g.configure(savedcooldownbars.bar({ size = 36, perRow = 7 }))
    g.update(readyTiles(2), 0)
    local before = { edge(0x000000).x - g.origin.x, edge(0x000000).y - g.origin.y, g.bounds.x, g.bounds.w }
    g.configure(savedcooldownbars.bar({ size = 36, perRow = 7, border = tileborder.new(0x112233, 3, true) }))
    g.update(readyTiles(2), 0)
    local outside, inside = edge(0x112233), edge(0x778899)
    assert.are.same({ 42, 36, true }, { outside.width, inside.width, outside.y >= 0 })
    assert.are.same(before, { outside.x + 3 - g.origin.x, outside.y + 3 - g.origin.y, g.bounds.x, g.bounds.w })
    fake.writes = 0
    g.update(readyTiles(2), 0)
    assert.are.equal(0, fake.writes)
  end)

  it("darkens a cooling icon itself over a clear background, with no dark square over the game", function()
    local g = cooldownBar(36)
    g.configure(savedcooldownbars.bar({ size = 36, perRow = 7, background = colour.with(0x8f8674, 0), cooling = 50 }))
    local tiles = readyTiles(1)
    tiles[1].ready, tiles[1].remaining, tiles[1].icon = false, 5, 13309
    g.update(tiles, 0)
    local icon = fake.find(function(_, d)
      return d.sprite == 13309
    end)
    assert.are.equal(0x808080, icon.rgb)
    assert.is_nil(fake.find(function(_, d)
      return d.rgb == 0x000000 and d.width == 34 and d.alpha ~= 0
    end))
  end)

  it("makes no writes on a steady tick with every label on, moved, resized and coloured", function()
    local g = cooldownBar(36)
    local settings = savedcooldownbars.bar({ size = 36, perRow = 7 })
    for _, def in ipairs(tileicon.LABELS) do
      settings.labels[def.id] = { on = true, place = 1, x = 1, y = 1, size = 15, colour = "yellow" }
    end
    g.configure(settings)
    local tiles = readyTiles(3)
    tiles[2] = { key = "MAGIC_BLAST", name = "Blast", initials = "BLA", icon = 13309, keybind = "Q", remaining = 3.6 }
    tiles[3].count = "2"
    tiles[3].charges = { FULL, { remaining = 6, length = 100 } }
    g.update(tiles, 0)
    g.step(0.1, 0.1)
    fake.writes = 0
    g.configure(settings)
    g.update(tiles, 0.1)
    g.step(0.2, 0.1)
    assert.are.equal(0, fake.writes)
  end)

  -- The loop shown on g's only tile, the game's arrows, or nil, and the black square of 14 behind them.
  local function loopOf(g)
    local function shown(matches)
      return fake.find(function(c)
        return fake.under(c, g.layer) and fake.shown(c) and matches(c)
      end)
    end
    local arrows = shown(function(c)
      return c.sprite == LOOP
    end)
    local square = shown(function(c)
      return c.fill and c.width == 14 and c.height == 14 and c.rgb == draw.COLOURS.border
    end)
    return arrows, square
  end

  it("marks what revolution presses with a loop in its colour, naming the slot in the tooltip", function()
    local root = fake.component()
    local g = view.cooldownBar(root, view.tooltip(root))
    local pressed = readyTiles(1)
    pressed[1].revolution = 4
    g.configure(savedcooldownbars.bar({}))
    g.update(readyTiles(1))
    assert.are.same({}, { loopOf(g) })
    g.update(pressed)
    local gold = loopOf(g).rgb
    fake.hook(
      fake.find(function(c, d)
        return fake.under(c, g.layer) and d.fill and fake.hasHook(c, "ONMOUSEOVER")
      end),
      "ONMOUSEOVER"
    )
    assert.is_not_nil(label("Revolution presses it, slot 4"))
    g.setLook(style.look(setmetatable({ revolutionColour = 0x5fd3ff }, { __index = savedappearance.defaults() })))
    g.update(pressed)
    assert.is_true(loopOf(g).rgb & 0xff > gold & 0xff)
    fake.writes = 0
    g.update(pressed)
    assert.are.equal(0, fake.writes)
    g.update(readyTiles(1))
    assert.are.same({}, { loopOf(g) })
  end)

  it("puts that loop in the first corner without a label, clear of a charge bar along its edge", function()
    local tiles = readyTiles(1)
    tiles[1].revolution = 1
    -- Where the loop is on a 40 px icon with the labels in places, with a charge bar along edge, and with art its own.
    local function spot(places, edge, art)
      local g = view.cooldownBar(fake.component(), view.tooltip(fake.component()), nil, function()
        return art
      end)
      local record = savedcooldownbars.bar({ size = 40, perRow = 1, indicators = edge })
      for id, own in pairs(record.labels) do
        own.on, own.outside = places[id] ~= nil, false
        own.place = places[id] or own.place
      end
      g.configure(record)
      tiles[1].charges = edge and { FULL, FULL } or nil
      g.update(tiles)
      local loop, square = loopOf(g)
      -- The arrows' sprite is clear along its edges, which reach a pixel past each side of the square.
      assert.are.same({ square.x - 1, square.y - 1, 16, 16 }, { loop.x, loop.y, loop.width, loop.height })
      return { square.x, square.y }
    end
    local near, far = 1, 39 - 14
    assert.are.same({ near, near }, spot({}))
    assert.are.same({ far, near }, spot({ keybind = 1 }))
    assert.are.same({ far, far }, spot({ keybind = 1, count = 3 }))
    assert.are.same({ near, far }, spot({ keybind = 1, count = 3, seconds = 9 }))
    assert.are.same({ near, near }, spot({ keybind = 1, count = 3, seconds = 9, buff = 7 }))
    assert.are.same({ far, near }, spot({ buff = 1 }))
    assert.are.same({ far, near }, spot({}, nil, tileicon.read({ labels = { keybind = setting({ place = 1 }) } })))
    assert.are.same({ far, far }, spot({ name = 2 }))
    assert.are.same({ near, near + 5 }, spot({}, "top"))
    assert.are.same({ near + 5, near }, spot({}, "left"))
    assert.are.same({ far - 5, near }, spot({ keybind = 1 }, "right"))
    assert.are.same({ far, far - 5 }, spot({ keybind = 1, count = 3 }, "bottom"))
  end)

  it("shows an ability's icon, key, time left, cooldown and description in its tooltip", function()
    local tooltip = view.tooltip(fake.component())
    local g = view.cooldownBar(fake.component(), tooltip, function(model)
      return model.key == "K1" and "Inflict searing pain on the target." or nil
    end)
    g.configure(savedcooldownbars.bar())
    local tiles = readyTiles(1)
    tiles[1].icon, tiles[1].keybind, tiles[1].cooldown = 101, "F", 60
    g.update(tiles)
    fake.hook(
      fake.find(function(c)
        return fake.hasHook(c, "ONMOUSEOVER")
      end),
      "ONMOUSEOVER"
    )
    assert.is_not_nil(label("Key F") and label("60s cooldown") and label("Inflict searing pain on the target."))
    assert.is_not_nil(fake.find(function(_, d)
      return d.sprite == 101 and d.width == 40
    end))
    -- The hourglass goes beside a time and not beside Ready.
    local function hourglass()
      return fake.find(function(_, d)
        return d.sprite == id.Sprite.RS3_ICON_SAND_TIMER
      end) ~= nil
    end
    assert.are.same({ true, false }, { label("Ready") ~= nil, hourglass() })
    tiles[1].ready, tiles[1].remaining = false, 27
    g.update(tiles)
    assert.are.same({ true, true }, { label("27s") ~= nil, hourglass() })
  end)

  it("says a locked ability's tile is not unlocked, in place of Ready", function()
    local g = view.cooldownBar(fake.component(), view.tooltip(fake.component()))
    g.configure(savedcooldownbars.bar())
    local tiles = readyTiles(1)
    tiles[1].locked = true
    g.update(tiles)
    fake.hook(
      fake.find(function(c)
        return fake.hasHook(c, "ONMOUSEOVER")
      end),
      "ONMOUSEOVER"
    )
    assert.are.same({ true, false }, { label("Not unlocked") ~= nil, label("Ready") ~= nil })
  end)

  it("bounds a cooldown bar by its shown tiles, meeting at its axis when empty", function()
    local g = cooldownBar(36, 7, "centerdown")
    assert.is_true(g.update(readyTiles(9)))
    assert.are.same({ x = 0, y = 0, w = 264, h = 74 }, g.bounds)
    assert.is_false(g.update(readyTiles(9)))
    g.update({})
    assert.are.same({ x = 132, y = 0, w = 0, h = 36 }, g.bounds)
  end)

  it("keeps the last tile of a bar growing up on its bottom row and of one growing left on its right column", function()
    local up = cooldownBar(36, 7, "centerup")
    local left = cooldownBar(30, 2, "middleleft")
    up.update(readyTiles(3))
    left.update(readyTiles(3))
    assert.are.same({ x = 76, y = 76, w = 112, h = 36 }, up.bounds)
    assert.are.same({ x = 256, y = 0, w = 62, h = 62 }, left.bounds)
  end)

  it("resizes its tiles in place, building more only as the bar grows", function()
    local g = cooldownBar(36, 7, "down")
    g.update(readyTiles(3))
    local built = #fake.created
    g.configure(savedcooldownbars.bar({ perRow = 7, size = 44 }))
    g.update(readyTiles(3))
    assert.are.equal(built, #fake.created)
    assert.is_not_nil(fake.find(function(_, d)
      return d.width == 44 and d.height == 44
    end))
    g.update(readyTiles(20))
    g.update(readyTiles(25))
    local full = #fake.created
    g.update(readyTiles(2))
    assert.are.equal(full, #fake.created)
  end)

  it("lights the tile bound to the key pressed, wherever it moves, until the key is let go", function()
    local g = cooldownBar(38)
    local tiles = readyTiles(3)
    tiles[2].keybind = "c-E"
    g.update(tiles, 0)
    local function lit()
      return fake.find(function(_, d)
        return d.texts ~= nil and d.texts[1].text == "c-E"
      end)
    end
    local firstX = fake.find(function(_, d)
      return d.width == 38 and d.rgb == draw.COLOURS.border
    end).x
    g.press("Q")
    assert.is_nil(lit())
    g.press("c-E")
    assert.are.same({ 41, 36 }, { lit().x - firstX, lit().width })
    -- Its box covers the keybind.
    local box, key = lit().texts[#lit().texts], label("c-E")
    local x, y = key.x - lit().x, key.y - lit().y
    assert.is_true(box.x < x and box.y < y and box.y + 1 + box.h >= y + key.height)
    fake.writes = 0
    g.press("c-E")
    g.update(tiles, 0)
    assert.are.equal(0, fake.writes)
    tiles[2], tiles[3] = tiles[3], tiles[2]
    g.update(tiles, 0)
    assert.are.equal(81, lit().x - firstX)
    g.press(nil)
    assert.is_nil(lit())
    g.press("c-E")
    g.conceal(nil)
    assert.is_nil(lit())
  end)

  it("hides in place of an update, keeping its tiles' room or giving it up", function()
    local g = cooldownBar()
    g.update(readyTiles(9))
    local full = { g.bounds.w, g.bounds.h }
    assert.is_false(g.conceal(9))
    assert.is_true(g.layer.hidden)
    assert.are.same(full, { g.bounds.w, g.bounds.h })
    fake.writes = 0
    g.conceal(9)
    assert.are.equal(0, fake.writes)
    assert.is_true(g.conceal(nil))
    assert.are.same({ 0, 0, false }, { g.bounds.w, g.bounds.h, g.inUse })
    assert.is_true(g.update(readyTiles(9)))
    assert.is_false(g.layer.hidden)
  end)

  it("builds a plain tile from 14 components or fewer, and one the client refuses not at all", function()
    local root = fake.component()
    local g = cooldownBar(36, 10, "down", root)
    local tiles = readyTiles(20)
    for _, tile in ipairs(tiles) do
      tile.icon = 13309
    end
    g.update({ tiles[1] })
    local one = fake.live(root)
    g.update({ table.unpack(tiles, 1, 11) })
    local each = (fake.live(root) - one) / 10
    assert.is_true(each <= 14, "a tile takes " .. each)
    local eleven = fake.live(root)
    fake.limit = eleven + math.floor(each * 3.5)
    g.update(tiles)
    assert.are.equal(eleven + 3 * each, fake.live(root))
    fake.writes = 0
    g.update(tiles)
    assert.are.equal(0, fake.writes)
  end)

  it("keeps the first tiles of a bar that grows up or left in place as it grows past 20", function()
    for grow, axis in pairs({ centerup = "y", middleleft = "x", up = "y", rightup = "y", downleft = "x" }) do
      local g = cooldownBar(36, 7, grow)
      local function firstEdge()
        return fake.find(function(c, d)
          return fake.under(c, g.layer) and d.width == 36 and d.rgb == draw.COLOURS.border
        end)[axis] - g.origin[axis]
      end
      g.update(readyTiles(20))
      local at, far = firstEdge(), g.bounds[axis] + g.bounds[axis == "x" and "w" or "h"]
      assert.is_true(g.update(readyTiles(40)))
      assert.are.same({ at, far }, { firstEdge(), g.bounds[axis] + g.bounds[axis == "x" and "w" or "h"] }, grow)
    end
  end)

  it("shows only its ready or its cooling abilities in their own places, and hides with none of them", function()
    local tiles = readyTiles(3)
    tiles[2] = { key = "MAGIC_BLAST", name = "Blast", initials = "BLA", icon = 13309, remaining = 3.6 }
    local function shownAt(abilities)
      local g = cooldownBar()
      g.configure(savedcooldownbars.bar({ abilities = abilities }))
      g.update(tiles)
      local count = 0
      for _, c in ipairs(fake.created) do
        if fake.under(c, g.layer) and fake.shown(c) and c.rgb == draw.COLOURS.border and c.width == 36 then
          count = count + 1
        end
      end
      assert.are.equal(count == 0, g.layer.hidden)
      return count
    end
    assert.are.same({ 3, 2, 1 }, { shownAt("all"), shownAt("ready"), shownAt("cooling") })
    tiles = readyTiles(3)
    assert.are.same({ 3, 0 }, { shownAt("ready"), shownAt("cooling") })
  end)

  it("flashes a tile once as its ability comes off cooldown, and not when its tiles change", function()
    local g = cooldownBar()
    g.configure(savedcooldownbars.bar({ readyFlash = true }))
    local cooling = { key = "MAGIC_BLAST", name = "Blast", initials = "BLA", icon = 13309, remaining = 0.6 }
    local ready = { key = "MAGIC_BLAST", name = "Blast", initials = "BLA", icon = 13309, ready = true }
    local function flash()
      return fake.find(function(c, d)
        return fake.under(c, g.layer) and d.fill and d.rgb == draw.COLOURS.highlight and d.width == 34
      end)
    end
    g.update({ cooling })
    g.update(readyTiles(1))
    assert.is_nil(flash())
    g.update({ ready })
    assert.is_nil(flash())
    g.update({ cooling })
    g.update({ ready })
    local first = flash().alpha
    g.step(0.2, 0.2)
    assert.is_true(flash().alpha < first)
    g.step(0.5, 0.3)
    assert.is_nil(flash())
    fake.writes = 0
    g.step(0.52, 0.02)
    g.update({ ready })
    assert.are.equal(0, fake.writes)
  end)

  it("does not flash Ammo in use for other ammo picked while the last one's cooldown runs", function()
    local g = cooldownBar()
    g.configure(savedcooldownbars.bar({ readyFlash = true }))
    local function flashes()
      return fake.find(function(c, d)
        return fake.under(c, g.layer) and d.fill and d.rgb == draw.COLOURS.highlight and d.width == 34
      end) ~= nil
    end
    local function show(name, cooldown)
      g.update({ ammo.tile({ name = name, short = name, icon = 1, cooldown = cooldown, cooldownSeconds = 30 }) })
      return flashes()
    end
    show("Deathspore arrows", "20")
    assert.is_false(show("Ful arrows"))
    show("Deathspore arrows", "1")
    assert.is_true(show("Deathspore arrows"))
  end)

  it("keeps a recharge bar moving past the flash on its tile", function()
    local g = cooldownBar()
    g.configure(savedcooldownbars.bar({ readyFlash = true }))
    local surge = { key = "MAGIC_SURGE", name = "Surge", initials = "S", icon = 13309, remaining = 0.6 }
    g.update({ surge })
    surge = { key = "MAGIC_SURGE", name = "Surge", initials = "S", icon = 13309, ready = true }
    surge.charges = { { remaining = 10, length = 20 } }
    g.update({ surge })
    g.step(0.5, 0.5)
    fake.writes = 0
    g.step(5, 0.02)
    assert.is_true(fake.writes > 0)
  end)

  it("hides a hovered tile's tooltip as its ability leaves a bar of ready ones", function()
    local root = fake.component()
    local g = cooldownBar(36, 7, "down", root, view.tooltip(root))
    g.configure(savedcooldownbars.bar({ abilities = "ready" }))
    g.update({ { key = "A", name = "Blast", initials = "B", ready = true } })
    local tile = fake.find(function(c)
      return fake.under(c, g.layer) and fake.hasHook(c, "ONMOUSEOVER")
    end)
    fake.hook(tile, "ONMOUSEOVER")
    assert.is_not_nil(samples.label("Blast"))
    g.update({ { key = "A", name = "Blast", initials = "B", remaining = 5 } })
    assert.is_nil(samples.label("Blast"))
  end)

  it("drops a hovered tile's tooltip as a zoomed icon has the tiles built again", function()
    local art = {}
    local root = fake.component()
    local g = view.cooldownBar(root, view.tooltip(root), nil, function(key)
      return art[key]
    end)
    g.configure(savedcooldownbars.bar({ size = 42, perRow = 7 }))
    g.update({ { key = "A", name = "Blast", initials = "B", ready = true } })
    fake.hook(
      fake.find(function(c)
        return fake.under(c, g.layer) and fake.hasHook(c, "ONMOUSEOVER")
      end),
      "ONMOUSEOVER"
    )
    art.Z = { zoom = 200, x = 0, y = 0 }
    g.update({ { key = "Z", name = "Other", initials = "Z", ready = true } })
    assert.is_nil(samples.label("Blast"))
  end)

  it("keeps a cooling tile's countdown going once its flash for a lost effect ends", function()
    local g = cooldownBar(36)
    local function army(upkeep)
      return {
        { key = "ARMY", name = "Army", initials = "A", icon = 30001, remaining = 20.1, cooldown = 60, upkeep = upkeep },
      }
    end
    g.update(army("ending"), 0)
    g.update(army("missing"), 0)
    g.step(0.41, 0.41)
    g.step(1.2, 0.79)
    assert.is_not_nil(samples.label("19"))
  end)

  it("shows no tooltip on Shift for a tile under the mouse while the HUD is held hidden", function()
    local tooltip = view.tooltip(fake.component(), true)
    local g = cooldownBar(36, 7, "down", fake.component(), tooltip)
    view.hudLayers({ g })
    g.update({ { key = "A", name = "Blast", initials = "B", ready = true } })
    fake.hook(
      fake.find(function(c)
        return fake.under(c, g.layer) and fake.hasHook(c, "ONMOUSEOVER")
      end),
      "ONMOUSEOVER"
    )
    draw.hideHud(true)
    tooltip.shift(true)
    assert.is_nil(samples.label("Blast"))
    draw.hideHud(false)
  end)

  it("draws the ready, queued, pressed and whole cast highlights in the look's colours and borders", function()
    local g = cooldownBar(36)
    g.configure(savedcooldownbars.bar({ size = 36, readyBorder = true }))
    local tiles = readyTiles(2)
    tiles[2].queued = true
    tiles[2].keybind = "Q"
    tiles[1].count = "6"
    tiles[1].stacks = { key = "necrosis", count = 6, max = 12, gold = 6, notch = 6 }
    g.update(tiles, 0)
    g.press("Q")
    local custom = { readyColour = 0x5fd3ff, readyBorder = "corners", queuedColour = 0xffffff, nextColour = 0xc8281c }
    g.setLook(samples.look(custom))
    local frames = {}
    for _, c in ipairs(fake.created) do
      if fake.under(c, g.layer) and c.rects ~= nil and fake.shown(c) then
        frames[#frames + 1] = c
      end
    end
    -- The ready tile's four corners, the queued one's band in place of its own, and the pressed one's frame, wash and
    -- key box, all inside the black edge.
    assert.are.equal(3, #frames)
    for _, frame in ipairs(frames) do
      assert.are.same({ 1, 34, 34 }, { frame.y, frame.width, frame.height })
    end
    assert.are.equal(1, #bandsOf(0xffffff))
    assert.is_not_nil(fake.find(function(_, d)
      return d.rgb == 0xc8281c and d.height == 5
    end))
    fake.writes = 0
    g.update(tiles, 0)
    assert.are.equal(0, fake.writes)
  end)

  it("dims an empty tile, such as Ammo in use with none, and draws no ready border round it", function()
    local g = cooldownBar(36)
    g.configure(savedcooldownbars.bar({ size = 36, readyBorder = true }))
    g.update({ { key = "AMMO_IN_USE", name = "Ammo in use", initials = "", ready = true, empty = true } }, 0)
    local function shown(test)
      return fake.find(function(c, d)
        return fake.under(c, g.layer) and fake.shown(c) and test(d)
      end)
    end
    assert.is_not_nil(shown(function(d)
      return d.fill and d.rgb == 0 and d.alpha ~= nil and d.alpha < 1 and d.width == 34
    end))
    assert.is_nil(shown(function(d)
      return d.rects ~= nil
    end))
  end)

  -- What runs on the tiles of bar g in a highlight colour that is not gold, as { border, light, drain }: whether a
  -- border's canvas shows, the light's shown pieces, and the drain's width.
  local BLUE = 0x5fd3ff
  local function running(g)
    local out = { border = false, light = {}, drain = nil }
    for _, c in ipairs(fake.created) do
      if fake.under(c, g.layer) and fake.shown(c) then
        if c.rects ~= nil and c.width == 34 and c.height == 34 then
          out.border = true
        elseif c.rgb == colour.mix(BLUE, 0xffffff, 0.75) then
          out.light[#out.light + 1] = c.x .. "," .. c.y
        elseif c.rgb == BLUE and c.height == 3 then
          out.drain = c.width
        end
      end
    end
    return out
  end

  -- Sunshine cooling, with its buff running for withBuff.
  local function sunshine(withBuff, recast)
    return {
      {
        key = "MAGIC_SUNSHINE",
        name = "Sunshine",
        initials = "S",
        icon = 20183,
        remaining = 52,
        count = recast and "2/3" or nil,
        recast = recast,
        buff = withBuff,
      },
    }
  end
  local SUN = { sprite = 20184, text = "22", left = 22, full = 30, fill = 0.5 }

  it("shows a running buff's time large in place of the cooldown, in a border with a light round it", function()
    local g = cooldownBar(36)
    g.setLook(samples.look({ runColour = BLUE }))
    g.update(sunshine(SUN), 0)
    local time = fake.find(function(_, d)
      return d.content == "22" and d.rgb == BLUE
    end)
    assert.are.equal(id.Font.MUSEO_SANS_19PT_BOLD, time.font)
    assert.is_true(g.shownBuffs[20184])
    assert.is_nil(label("52"))
    local first = running(g)
    assert.is_true(first.border and #first.light > 0 and first.drain == nil)
    -- The light moves with the seconds passed, and a tick with none writes nothing.
    g.step(0.02, 0.5)
    assert.are_not.same(first.light, running(g).light)
    fake.writes = 0
    g.update(sunshine(SUN), 0)
    g.step(0, 0)
    assert.are.equal(0, fake.writes)
    g.update(sunshine(nil), 0)
    assert.are.same({ border = false, light = {} }, running(g))
    assert.is_not_nil(label("52"))
    assert.is_nil(g.shownBuffs[20184])
  end)

  it("draws a running buff over a draining bar with no border in the bar style, and for a staged ability", function()
    for _, case in ipairs({ { "bar", false }, { "large", true } }) do
      fake.reset()
      local g = cooldownBar(36)
      g.setLook(samples.look({ runColour = BLUE }))
      g.configure(savedcooldownbars.bar({ size = 36, buffStyle = case[1] }))
      g.update(sunshine(SUN, case[2]), 0)
      assert.are.same({ border = false, light = {}, drain = 16 }, running(g))
      assert.is_not_nil(label("22"))
      -- The stages stay in sight.
      assert.are.equal(case[2], label("2/3") ~= nil)
      fake.writes = 0
      g.update(sunshine(SUN, case[2]), 0)
      g.step(0.3, 0.3)
      assert.are.equal(0, fake.writes)
    end
  end)

  it("keeps a running buff's border still with another border picked", function()
    local g = cooldownBar(36)
    g.setLook(samples.look({ runColour = BLUE, runBorder = "solid" }))
    g.update({ { key = "A", name = "A", initials = "A", icon = 1, ready = true, buff = SUN } }, 0)
    assert.are.same({ true, 0 }, { running(g).border, #running(g).light })
    fake.writes = 0
    g.step(0.3, 0.3)
    assert.are.equal(0, fake.writes)
  end)

  -- The rectangles the highlight on g's first tile is painted with, four for a solid border and more for a dashed
  -- one, and its colour, or 0 with none.
  local function borderOf(g)
    local canvas = fake.find(function(c, d)
      return fake.under(c, g.layer) and d.rects ~= nil and d.width == 34 and d.height == 34
    end)
    return canvas and #canvas.rects or 0
  end

  -- The conjures' tile with buff running, in upkeep, a src/track/bufftimes upkeep state.
  local function army(upkeep, text, stacks)
    local buff = text and { sprite = 30001, text = text, left = 9, full = 60, fill = 0.2, stacks = stacks }
    if buff then
      buff.partial = stacks ~= "4/4"
    end
    return { { key = "ARMY", name = "Army", initials = "A", icon = 30001, ready = true, buff = buff, upkeep = upkeep } }
  end

  it(
    "shows an effect kept up plainly while on, in a solid border while ending and a dashed one while missing",
    function()
      local g = cooldownBar(36)
      g.setLook(samples.look({ alertBorder = tileborder.new(BLUE, 1, false) }))
      local function shows(text, rgb)
        return fake.find(function(_, d)
          return d.content == text and d.rgb == rgb
        end) ~= nil
      end
      g.update(army("on", "52", "4/4"), 0)
      assert.are.same(
        { 0, 0, true, false },
        { borderOf(g), #running(g).light, shows("52", 0xffffff), label("4/4") ~= nil }
      )
      fake.writes = 0
      g.update(army("on", "52", "4/4"), 0)
      g.step(0.1, 0.1)
      assert.are.equal(0, fake.writes)
      -- The count shows only while one is missing.
      g.update(army("missing", "52", "3/4"), 0)
      assert.are.same({ true, true, true }, { borderOf(g) > 4, shows("52", 0xffffff), label("3/4") ~= nil })
      g.update(army("ending", "8", "4/4"), 0)
      assert.are.same({ 4, true }, { borderOf(g), shows("8", BLUE) })
      -- With none up the bar still stands in for the tracker in the buff rows.
      g.update(army("missing"), 0)
      assert.are.same({ true, true }, { borderOf(g) > 4, g.shownBuffs[30001] })
      g.configure(savedcooldownbars.bar({ size = 36, buffStyle = "off" }))
      g.update(army("missing"), 0)
      assert.are.same({ 0, nil }, { borderOf(g), g.shownBuffs[30001] })
    end
  )

  it("marks no effect kept up once its bar or the whole HUD turns that off, and still shows its time", function()
    local none = { alertBorder = alerts.OFF.alertBorder }
    for _, off in ipairs({ { bar = { size = 36, timers = none } }, { look = none } }) do
      fake.reset()
      local g = cooldownBar(36)
      g.configure(savedcooldownbars.bar(off.bar or { size = 36 }))
      g.setLook(samples.look(off.look or {}))
      for _, case in ipairs({ { "ending", "8", "4/4" }, { "missing", "52", "3/4" }, { "missing" } }) do
        g.update(army(table.unpack(case)), 0)
        assert.are.equal(0, borderOf(g))
        local time = fake.find(function(_, d)
          return case[2] ~= nil and d.content == case[2] and d.rgb == 0xffffff
        end)
        assert.are.equal(case[2] ~= nil, time ~= nil)
        -- The spirits' tracker stays out of its row, whose own mark would take this one's place.
        assert.is_true(g.shownBuffs[30001])
      end
    end
  end)

  it("flashes a tile as its effect nears its end and as it then goes, and at no other change", function()
    local g = cooldownBar(36)
    local function flashes()
      local flash = fake.find(function(c, d)
        return fake.under(c, g.layer) and d.fill and d.rgb == draw.COLOURS.highlight and d.width == 34
      end)
      g.step(1, 1)
      return flash ~= nil
    end
    local function shown(...)
      g.update(army(...), 0)
      return flashes()
    end
    assert.is_false(shown("ending", "8", "4/4"))
    assert.is_false(shown("on", "60", "4/4"))
    assert.is_true(shown("ending", "10", "4/4"))
    assert.is_false(shown("ending", "9", "4/4"))
    assert.is_true(shown("missing"))
    assert.is_false(shown("on", "60", "4/4"))
    -- Swapping to a target without it is not a loss, nor is one that ended with its target.
    assert.is_false(shown("missing"))
    assert.is_false(shown("on", "60", "4/4"))
    assert.is_true(shown("ending", "10", "4/4"))
    assert.is_false(shown(nil))
    assert.is_false(shown("missing"))
    -- A bar its show rule hid, one settled by a weapon swap or a tile that left comes back as if first seen.
    for _, away in ipairs({
      g.conceal,
      g.settle,
      function()
        g.update({}, 0)
      end,
    }) do
      assert.is_false(shown("on", "60", "4/4"))
      assert.is_true(shown("ending", "10", "4/4"))
      away()
      assert.is_false(shown("missing"))
    end
    g.setLook(samples.look({ alertFlash = "none" }))
    assert.is_false(shown("on", "60", "4/4"))
    assert.is_false(shown("ending", "10", "4/4"))
    g.setLook(samples.look())
    g.configure(savedcooldownbars.bar({ size = 36, timers = { alertFlash = "none" } }))
    assert.is_false(shown("on", "60", "4/4"))
    assert.is_false(shown("ending", "10", "4/4"))
  end)

  it("marks one icon's effect its own way, whatever its bar has", function()
    local own = tileicon.read({ alertBorder = tileborder.new(BLUE, 2, false), alertFlash = 0x3a8dde })
    local g = view.cooldownBar(fake.component(), view.tooltip(fake.component()), nil, function(key)
      return key == "ARMY" and own or nil
    end)
    g.configure(
      savedcooldownbars.bar({ size = 36, timers = { alertBorder = alerts.OFF.alertBorder, alertFlash = "none" } })
    )
    g.update(army("on", "60", "4/4"), 0)
    assert.are.equal(0, borderOf(g))
    g.update(army("ending", "8", "4/4"), 0)
    assert.are.equal(4, borderOf(g))
    assert.is_not_nil(fake.find(function(c, d)
      return fake.under(c, g.layer) and d.fill and d.rgb == 0x3a8dde
    end))
  end)

  -- A bar of two abilities whose labels take settings, over the defaults, by id. Returns the bar and a function giving
  -- the shown label reading content and whether it draws over the HUD, outside its tile.
  local function outsideBar(settings)
    local g = cooldownBar(36)
    local bar = savedcooldownbars.bar({ size = 36, perRow = 7, labels = settings })
    g.configure(bar)
    local float = draw.float(g.layer)
    return g,
      function(content)
        local c = label(content)
        return c, c ~= nil and fake.parentOf(c) == float
      end,
      bar
  end

  it("cuts a name above or below its tile short of the next tile's, or shows it whole", function()
    local tiles = readyTiles(2)
    tiles[1].name = "Greater Concentrated Blast"
    local below = { on = true, place = 8, outside = true, size = 10 }
    local g, find, bar = outsideBar({ name = below })
    g.update(tiles)
    assert.is_nil(find("Greater Concentrated Blast"))
    assert.is_not_nil(find("Greate"))
    bar.perRow = 1
    g.configure(bar)
    g.update(tiles)
    assert.is_not_nil(find("Greater Concentrated Blast"))
  end)

  it("draws an outside label over the HUD beside its icon, a name whole, and back on the icon", function()
    local g, find, bar = outsideBar({
      name = { on = true, place = 8, outside = true, full = true },
      count = { place = 1, outside = true },
    })
    local tiles = readyTiles(2)
    tiles[1].name, tiles[1].count, tiles[1].keybind = "Greater Concentrated Blast", "7", "Q"
    g.update(tiles)
    local left, reach = g.origin.x + g.bounds.x, draw.FLOAT
    local name, count = find("Greater Concentrated Blast"), find("7")
    assert.are.same({ true, true, false }, {
      select(2, find("Greater Concentrated Blast")),
      select(2, find("7")),
      select(2, find("Q")),
    })
    assert.are.same({ left + 18, 38 }, { name.x + name.width // 2 - reach.x, name.y - reach.y })
    assert.are.same({ left - 2, 0 }, { count.x + count.width - reach.x, count.y - reach.y })
    -- Nothing moves to make room.
    assert.are.same({ 2 * 36 + 2, 36 }, { g.bounds.w, g.bounds.h })
    fake.writes = 0
    g.update(tiles)
    assert.are.equal(0, fake.writes)

    bar.labels.name.outside, bar.labels.count.outside = false, false
    g.configure(bar)
    g.update(tiles)
    assert.is_nil(find("Greater Concentrated Blast"))
    assert.are.same({ false, false }, { select(2, find("GCB")), select(2, find("7")) })
    bar.labels.count.outside = true
    g.configure(bar)
    g.update(tiles)
    assert.are.equal(count, (find("7")))
    g.conceal(1)
    assert.is_nil(find("7"))
  end)

  it("counts a cooldown down in an outside label", function()
    local g, find = outsideBar({ seconds = { place = 2, outside = true, align = "left" } })
    local tiles = { { key = "A", name = "Blast", initials = "B", icon = 5, count = "3", remaining = 9.6 } }
    g.update(tiles, 0)
    assert.is_true(select(2, find("10")))
    g.step(1.2, 0.6)
    local seconds, over = find("9")
    assert.is_true(over)
    local left = g.origin.x + g.bounds.x
    assert.are.same({ left + draw.FLOAT.x, draw.FLOAT.y - 2 }, { seconds.x, seconds.y + seconds.height })
  end)

  it("hides an item's name while a time shows over its icon", function()
    local g = cooldownBar(30)
    local bomb = { key = "ITEM_VULNERABILITY_BOMB", name = "Vulnerability bomb", initials = "V", icon = -48951 }
    bomb.short, bomb.item, bomb.ready = "Vuln", true, true
    bomb.debuff, bomb.upkeep = { sprite = 30098, text = "47", kind = "target" }, "on"
    g.update({ bomb }, 0)
    assert.are.same({ true, false }, { label("47") ~= nil, label("Vuln") ~= nil })
    bomb.debuff, bomb.upkeep = nil, "missing"
    g.update({ bomb }, 0)
    assert.is_not_nil(label("Vuln"))
    -- With the time's label off nothing needs the room.
    g.configure(savedcooldownbars.bar({ size = 30, labels = { buff = { on = false } } }))
    bomb.upkeep, bomb.buff = nil, { sprite = 1, text = "9" }
    g.update({ bomb }, 0)
    assert.are.same({ false, true }, { label("9") ~= nil, label("Vuln") ~= nil })
  end)

  it("puts the game's ring round a prayer's icon, smaller while it is on, and draws its larger picture", function()
    local root = fake.component()
    local g = cooldownBar(36, 7, nil, root)
    local plain = { width = 0, colour = 0x000000 }
    g.configure(savedcooldownbars.bar({ size = 36, perRow = 7, border = plain }))
    local split =
      { key = "CURSE_SOULSPLIT", name = "Soul Split", initials = "SS", icon = 26033, large = 3719, ready = true }
    local RING, x = id.Sprite.COMBATV2_PRAYERGLOW, nil
    local function shown(sprite, dark)
      return fake.find(function(c)
        return c.sprite == sprite and fake.shown(c) and (dark == nil or (c.rgb == 0x000000) == dark)
      end)
    end
    -- How far a sprite starts from the icon's place while the prayer is off, and its size.
    local function box(c)
      return c and { c.x - x, c.y - g.origin.y, c.width, c.height } or nil
    end
    split.on = false
    g.update({ split })
    x = shown(3719).x
    assert.are.same({ 0, 0, 36, 36 }, box(shown(3719)))
    assert.is_nil(shown(RING))
    split.on = true
    g.update({ split })
    local icon, ring, edge = shown(3719), shown(RING, false), shown(RING, true)
    assert.are.same({ { 3, 3, 30, 30 }, { 0, 0, 36, 36 }, { -1, -1, 38, 38 } }, { box(icon), box(ring), box(edge) })
    assert.are.same({ true, true }, { fake.above(icon, ring), fake.above(ring, edge) })
    -- The bar's layer, which cuts off what reaches past it, has room for the edge.
    assert.is_true(edge.x >= 0 and edge.y >= 0)
    fake.writes = 0
    g.update({ split })
    assert.are.equal(0, fake.writes)
    -- A border keeps all of it inside.
    g.configure(savedcooldownbars.bar({ size = 36, perRow = 7, border = { width = 1, colour = 0xf2c66d } }))
    g.update({ split })
    assert.are.same({ { 1, 34 }, { 2, 32 } }, { { edge.x - x, edge.width }, { ring.x - x, ring.width } })
    g.configure(savedcooldownbars.bar({ size = 36, perRow = 7, border = plain, buffStyle = "off" }))
    g.update({ split })
    assert.is_nil(shown(RING))
    assert.are.same({ 0, 0, 36, 36 }, box(shown(3719)))
    g.destroy()
    assert.are.equal(0, fake.live(root))
  end)

  it("keeps a prayer that is on lit where a bar greys out what is on no action bar in Auto Revolution", function()
    local g = cooldownBar(36)
    g.configure(savedcooldownbars.bar({ size = 36, offBar = "grey" }))
    local split = { key = "CURSE_SOULSPLIT", name = "Soul Split", initials = "SS", icon = 26033, ready = true }
    split.offBar = true
    local function tint(on)
      split.on = on
      g.update({ split })
      return fake.find(function(c)
        return c.sprite == 26033
      end).rgb
    end
    local lit = tint(true)
    assert.are_not.equal(lit, tint(false))
    split.offBar = false
    assert.are.equal(lit, tint(false))
  end)

  it("marks what is on as a running buff where its icon would cover the ring, and an item that is on", function()
    local art = {}
    local g = view.cooldownBar(fake.component(), view.tooltip(fake.component()), nil, function(key)
      return art[key]
    end)
    g.configure(savedcooldownbars.bar({ size = 36, perRow = 7 }))
    g.setLook(samples.look({ runBorder = "solid", runColour = 0x3366ff }))
    local split = { key = "CURSE_SOULSPLIT", name = "Soul Split", initials = "SS", icon = 26033, ready = true }
    split.on = true
    local function marked(model)
      g.update({ model })
      return #bandsOf(0x3366ff) == 1
    end
    assert.is_false(marked(split))
    art.CURSE_SOULSPLIT = { icon = 555, zoom = 100, x = 0, y = 0 }
    assert.is_true(marked(split))
    art.CURSE_SOULSPLIT = { zoom = 120, x = 0, y = 0 }
    assert.is_true(marked(split))
    local book = { key = "ITEM_SCRIPTURE_OF_JAS", name = "Scripture of Jas", initials = "S", icon = -7, item = true }
    book.ready = true
    assert.is_false(marked(book))
    book.on = true
    assert.is_true(marked(book))
  end)

  it("keeps a potion's own icon while its buff's time shows on it, and leaves the buff to the buff rows too", function()
    local g = cooldownBar(36)
    local potion = { key = "ITEM_OVERLOAD", name = "Overload", initials = "O", icon = -7, item = true, ready = true }
    potion.buff = { sprite = 26093, text = "3m" }
    g.update({ potion })
    assert.is_not_nil(label("3m"))
    assert.is_nil(fake.find(function(c)
      return c.sprite == 26093
    end))
    assert.are.same({}, g.shownBuffs)
  end)

  it("shows a debuff's time on the target in place of the cooldown, until its bar says not to", function()
    local g = cooldownBar(36)
    local bloat = {
      key = "NECROMANCY_BLOAT",
      name = "Bloat",
      initials = "B",
      icon = 30085,
      remaining = 17,
      debuff = { sprite = 30098, text = "4", kind = "target" },
      upkeep = "ending",
    }
    g.update({ bloat }, 0)
    assert.are.same({ true, true, false }, { label("4") ~= nil, running(g).border, label("17") ~= nil })
    fake.writes = 0
    g.update({ bloat }, 0)
    assert.are.equal(0, fake.writes)
    -- Another target without it shows the cooldown.
    local debuff = bloat.debuff
    bloat.debuff, bloat.upkeep = nil, nil
    g.update({ bloat }, 0)
    assert.are.same({ false, false, true }, { label("4") ~= nil, running(g).border, label("17") ~= nil })
    bloat.debuff, bloat.upkeep = debuff, "ending"
    g.configure(savedcooldownbars.bar({ size = 36, targetTime = false }))
    g.update({ bloat }, 0)
    assert.are.same({ false, false, true }, { label("4") ~= nil, running(g).border, label("17") ~= nil })
  end)

  it("shows a running buff's own icon on its tile in place of its ability's, and the ability's once it ends", function()
    local g = cooldownBar(38)
    local function shows(sprite)
      return fake.find(function(c, d)
        return fake.under(c, g.layer) and d.sprite == sprite
      end) ~= nil
    end
    local model = { key = "MAGIC_SUNSHINE", name = "Sunshine", initials = "S", icon = 20183, ready = true }
    model.buff = { sprite = 20184, text = "22" }
    g.update({ model })
    assert.are.same({ true, false }, { shows(20184), shows(20183) })
    model.buff = nil
    g.update({ model })
    assert.are.same({ false, true }, { shows(20184), shows(20183) })
  end)

  -- Galeshot cooling with Searing Winds' count of abilities left running.
  local function galeshot()
    return {
      {
        key = "RANGED_GALESHOT",
        name = "Galeshot",
        initials = "G",
        icon = 23731,
        remaining = 20,
        buff = { sprite = 23877, text = "5" },
      },
    }
  end

  it("shows a running buff's count with no drain over a bar, writing nothing when unchanged", function()
    local g = cooldownBar(36)
    g.setLook(samples.look({ runColour = 0x5fd3ff }))
    g.configure(savedcooldownbars.bar({ size = 36, buffStyle = "bar" }))
    g.update(galeshot(), 0)
    assert.is_not_nil(label("5"))
    assert.is_nil(fake.find(function(_, d)
      return d.rgb == 0x5fd3ff and d.height == 3
    end))
    assert.is_true(g.shownBuffs[23877])
    fake.writes = 0
    g.update(galeshot(), 0)
    assert.are.equal(0, fake.writes)
  end)

  it("leaves a running buff to the buff rows while its time label is off", function()
    local g = cooldownBar(36)
    g.configure(savedcooldownbars.bar({ size = 36, labels = { buff = { on = false } } }))
    g.update(galeshot(), 0)
    assert.is_nil(label("5"))
    assert.is_nil(g.shownBuffs[23877])
  end)

  it("frames ready tiles in gold when asked to, and frees every component on destroy", function()
    local root = fake.component()
    local g = cooldownBar(36, 7, "down", root)
    g.configure(savedcooldownbars.bar({ readyBorder = true }))
    g.update(readyTiles(2))
    local frames = 0
    for _, c in ipairs(fake.created) do
      if fake.under(c, g.layer) and c.rects ~= nil and fake.shown(c) then
        frames = frames + 1
      end
    end
    assert.are.equal(2, frames)
    g.destroy()
    assert.are.equal(0, fake.live(root))
  end)

  it("lists only its cooling abilities as bars, soonest ready on top, filling, steady unchanged and idle", function()
    local g = view.cooldownBar(fake.component(), view.tooltip(fake.component()))
    g.configure(savedcooldownbars.bar({ size = 36, timers = { show = "bars" } }))
    local tiles = readyTiles(4)
    tiles[2] = { key = "SUN", name = "Sunshine", icon = 20183, remaining = 48, cooldown = 60 }
    tiles[4] = { key = "ASPHYX", name = "Asphyxiate", icon = 14237, remaining = 6, cooldown = 20 }
    assert.is_true(g.update(tiles, 0))
    assert.is_nil(label("Tile 1"))
    local asphyx, sun = label("Asphyxiate"), label("Sunshine")
    assert.is_true(asphyx.y < sun.y)
    assert.are.same({ w = 250, h = 42 }, { w = g.bounds.w, h = g.bounds.h })
    -- Sunshine's 12 of 60 seconds back fills a fifth of the 229 pixels right of its icon.
    assert.is_not_nil(fake.find(function(_, d)
      return d.rgb == 0x8a96a3 and d.y == sun.y + 1 and d.width == 45
    end))
    fake.writes = 0
    assert.is_false(g.update(tiles, 0))
    g.step(0, 0.02)
    assert.are.equal(0, fake.writes)
    g.step(1.1, 0.02)
    assert.is_not_nil(label("47"))
    -- Asphyxiate comes off cooldown and leaves the list.
    tiles[4] = readyTiles(4)[4]
    assert.is_true(g.update(tiles, 0))
    assert.is_nil(label("Asphyxiate"))
    assert.are.same({ w = 250, h = 20 }, { w = g.bounds.w, h = g.bounds.h })
    -- With nothing cooling the list hides, keeps one bar's room, and its steps write nothing.
    tiles[2] = readyTiles(2)[2]
    assert.is_false(g.update(tiles, 0))
    assert.is_true(g.layer.hidden)
    fake.writes = 0
    g.step(0.3, 0.02)
    assert.are.equal(0, fake.writes)
  end)

  it("keeps the middle of its timer bars where it is as they take another's width", function()
    local g = view.cooldownBar(fake.component(), view.tooltip(fake.component()))
    g.configure(savedcooldownbars.bar({ size = 36, perRow = 7, timers = { show = "bars" } }))
    g.update({ { key = "SUN", name = "Sunshine", icon = 20183, remaining = 48, cooldown = 60 } }, 0)
    local x = g.bounds.x
    g.fit(250)
    assert.are.same({ x = x, w = 250 }, { x = g.bounds.x, w = g.bounds.w })
    g.fit(300)
    assert.are.same({ x = x - 25, w = 300 }, { x = g.bounds.x, w = g.bounds.w })
  end)

  it("goes back to its icons when shown as icons again", function()
    local g = view.cooldownBar(fake.component(), view.tooltip(fake.component()))
    g.configure(savedcooldownbars.bar({ size = 36, perRow = 7, timers = { show = "bars" } }))
    local tiles = readyTiles(2)
    g.update(tiles, 0)
    g.configure(savedcooldownbars.bar({ size = 36, perRow = 7 }))
    assert.is_true(g.update(tiles, 0))
    assert.are.same({ x = 95, y = 0, w = 74, h = 36 }, g.bounds)
    assert.are.same({ x = 0, y = 0 }, g.origin)
  end)

  it(
    "hides its bars with no room while concealed, as with its module off, moving nothing when concealed again",
    function()
      local g = view.cooldownBar(fake.component(), view.tooltip(fake.component()))
      g.configure(savedcooldownbars.bar({ timers = { show = "bars" } }))
      g.update({ { key = "SUN", name = "Sunshine", icon = 20183, remaining = 48, cooldown = 60 } }, 0)
      assert.is_true(g.conceal(nil))
      assert.is_nil(label("Sunshine"))
      assert.are.same({ x = 151, y = 0, w = 0, h = 0 }, g.bounds)
      assert.is_false(g.conceal(nil))
      fake.writes = 0
      g.step(1, 0.02)
      assert.are.equal(0, fake.writes)
    end
  )

  it("draws its bars at the time they were read mid tick, as a step from the server tick would", function()
    local tiles = { { key = "SUN", name = "Sunshine", icon = 20183, remaining = 4.2, cooldown = 60 } }
    local function shown(since)
      fake.reset()
      local g = view.cooldownBar(fake.component(), view.tooltip(fake.component()))
      g.configure(savedcooldownbars.bar({ timers = { show = "bars" } }))
      g.update(tiles, since)
      if since == 0 then
        g.step(0.3, 0.02)
      end
      local fill = fake.find(function(_, d)
        return d.rgb == 0x8a96a3
      end)
      local writes = fake.writes
      g.step(0.3, 0.02)
      return { label("4") ~= nil, fill.width, fake.writes - writes }
    end
    assert.are.same(shown(0), shown(0.3))
    assert.are.same({ true, 214, 0 }, shown(0.3))
  end)
end)
