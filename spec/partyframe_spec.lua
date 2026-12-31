local colour = require("src/lib/colour")
local fake = require("spec/support/fake_ui")
local samples = require("spec/support/samples")
local draw = require("src/ui/draw")
local labels = require("src/settings/labels")
local outerborder = require("src/settings/outerborder")
local party = require("src/track/party")
local style = require("src/settings/style")
local tileborder = require("src/settings/tileborder")
local view = require("src/elements/view")

local label = samples.label
local ME = { name = "Mirelle", lifepoints = 9372, max = 13200 }
local ROWS = samples.rowTiers()
local TIERS = samples.withSelf(ROWS)

-- The default tiers with changes to the Party size's settings, each tier showing the player's cell.
local function partyTiers(changes)
  local tiers = samples.withSelf(ROWS)
  for field, value in pairs(changes) do
    tiers.party[field] = value
  end
  return tiers
end

-- Party labels with changes to the name's and number's default settings.
local function labelsWith(name, number)
  return labels.read({ name = name, number = number }, party.defaultLabels())
end

-- The grid on a root with its tooltip, and a src/track/party tracker with every listed name in view.
local function grid()
  local root = fake.component()
  return view.partyGrid(root, view.tooltip(root)), party.tracker()
end

-- A group window read of names, the first as leader, with lifepoints by name, 9400 unless given.
local function reads(names, lifepoints)
  local rows = {}
  for i, name in ipairs(names) do
    rows[i] = { name = name, rank = 25847, lifepoints = ((lifepoints or {})[name] or 9400) .. "/12000" }
  end
  return { open = true, title = names[1] .. "'s group", rows = rows }
end

-- Reads group into tracker with its members in view, tags Oakhelm the base tank and draws the model on element.
-- Returns update's result.
local function draws(element, tracker, group)
  for _, row in ipairs(group.rows or {}) do
    tracker.near(row.name, true)
    tracker.near(row.name, false)
    tracker.near(row.name, true)
  end
  tracker.read(group)
  if #tracker.tags("Oakhelm") == 0 then
    tracker.toggleTag("Oakhelm", party.BASE_TANK)
  end
  return element.update(tracker.model(ME, TIERS))
end

local PARTY = { "Oakhelm", "Mirelle", "Brunt" }

-- Whether d is a part of a cell or a tag of element's, which its layer holds a layer each for.
local function within(element, d)
  return d.parent ~= nil and d.parent.parent == element.layer
end

-- The marks shown in element's cells, and the cells' borders by place, "x,y". Both are painted on canvases, a mark's
-- one a pixel inside its cell's black border.
local function marksOf(element)
  local marks, edges = {}, {}
  for _, c in ipairs(fake.created) do
    if within(element, c) and fake.shown(c) and c.rects ~= nil then
      edges[c.x .. "," .. c.y] = c
    end
  end
  for at, c in pairs(edges) do
    if edges[(c.x - 1) .. "," .. (c.y - 1)] ~= nil then
      marks[#marks + 1], edges[at] = c, nil
    end
  end
  return marks, edges
end

describe("partyframe", function()
  before_each(fake.reset)

  it(
    "fills every cell in its group size's colour, the game's red until one is picked, in the HUD's bar texture",
    function()
      local element, tracker = grid()
      element.setLook(samples.look({ playerColour = 0x123456, texture = "flat" }))
      draws(element, tracker, reads(PARTY))
      local function shownRgb(rgb)
        return fake.find(function(c, d)
          return d.rgb == rgb and fake.shown(c)
        end)
      end
      assert.are.same({ true, false }, { shownRgb(style.FRAME_COLOURS.player) ~= nil, shownRgb(0x123456) ~= nil })
      element.setLook(samples.look({ texture = "flat" }, nil, partyTiers({ colour = 0x654321 })))
      draws(element, tracker, reads(PARTY))
      assert.are.same({ false, true }, { shownRgb(style.FRAME_COLOURS.player) ~= nil, shownRgb(0x654321) ~= nil })
      element.setLook(samples.look({ texture = "vertical" }))
      draws(element, tracker, reads(PARTY))
      -- The flat fill gives way to the gradient canvas src/ui/draw's bar paints.
      assert.is_nil(shownRgb(style.FRAME_COLOURS.player))
    end
  )

  it("draws Auto text dark over a bright party colour only where the fill reaches past it", function()
    local element, tracker = grid()
    element.setLook(samples.look({}, nil, partyTiers({ colour = 0xffea00 })))
    draws(element, tracker, reads(PARTY, { Oakhelm = 12000, Brunt = 3000 }))
    assert.are.same({ colour.DARK_TEXT, 0xffffff }, { label("Oakhelm").rgb, label("Brunt").rgb })
    draws(element, tracker, reads(PARTY, { Oakhelm = 3000, Brunt = 3000 }))
    assert.are.equal(0xffffff, label("Oakhelm").rgb)
    fake.writes = 0
    draws(element, tracker, reads(PARTY, { Oakhelm = 3000, Brunt = 3000 }))
    assert.are.equal(0, fake.writes)
  end)

  it("marks a dead and a low member dark over bright missing health, and light over dark", function()
    local element, tracker = grid()
    -- The colours the cells' marks are drawn in.
    local function edges(value)
      element.setLook(samples.look({ texture = "flat" }, nil, partyTiers({ healthColour = value })))
      draws(element, tracker, reads(PARTY, { Oakhelm = 0, Brunt = 1000 }))
      local out = {}
      for i, mark in ipairs(marksOf(element)) do
        out[i] = mark.rects[1].rgba
      end
      table.sort(out)
      return out
    end
    local dark = draw.opaque(colour.DARK_TEXT)
    assert.are.same({ dark, dark }, edges(samples.byHealth({ { 100, "red" } }, { { 50, "gold" } })))
    local light = { draw.opaque(draw.COLOURS.dimText), draw.opaque(draw.COLOURS.highlight) }
    table.sort(light)
    assert.are.same(light, edges(samples.byHealth({ { 100, "red" }, { 50, "gold" } })))
  end)

  it("colours each cell by its own member's health, in the part with the marks for it", function()
    local element, tracker = grid()
    -- How many shown flat parts of the cells are in rgb.
    local function count(rgb)
      local n = 0
      for _, c in ipairs(fake.created) do
        n = n + (c.rgb == rgb and c.height == 38 and fake.shown(c) and 1 or 0)
      end
      return n
    end
    local function cells(value)
      element.setLook(samples.look({ texture = "flat" }, nil, partyTiers({ healthColour = value })))
      draws(element, tracker, reads(PARTY, { Oakhelm = 12000, Brunt = 3000 }))
      return { count(0x1a1a1a), count(0xc8281c) }
    end
    assert.are.same({ 1, 1 }, cells(samples.byHealth({ { 100, "black" }, { 50, "red" } })))
    -- Every member's health left stays black, and Brunt's missing health is the cover and the track behind it.
    assert.are.same({ 3, 1 }, cells(samples.byHealth({ { 100, "black" } }, { { 100, "default" }, { 50, "red" } })))
    fake.writes = 0
    draws(element, tracker, reads(PARTY, { Oakhelm = 12000, Brunt = 3000 }))
    assert.are.equal(0, fake.writes)
  end)

  it("draws a group size's own font, label sizes, edge and text colour, and the HUD's until it has them", function()
    local element, tracker = grid()
    local group = reads(PARTY)
    local function text(content)
      local l = label(content)
      return { l.font, l.rgb, l.isShadowed }
    end
    element.setLook(samples.look({ font = "noto", textStep = 1, edge = "none", textColour = "yellow" }))
    draws(element, tracker, group)
    assert.are.same({ "NOTOSANS_BOLD_11", 0xffea00, false }, text("Brunt"))
    local own = {
      font = "verdana",
      labels = labelsWith({ size = 13 }, { size = 11 }),
      edge = "shadow",
      textColour = "white",
      colour = "gold",
    }
    element.setLook(samples.look({ font = "noto", edge = "none", textColour = "yellow" }, nil, partyTiers(own)))
    draws(element, tracker, group)
    assert.are.same({ "VERDANA_13PT_BOLD", 0xffffff, true }, text("Brunt"))
    assert.are.same({ "VERDANA_11PT_BOLD", 0xffffff, true }, text("9,372"))
    draws(element, tracker, reads({ "Brunt", "Mirelle" }))
    assert.are.same({ "NOTOSANS_BOLD_13", 0xffea00, false }, text("Brunt"))
  end)

  it("places, aligns and colours each label as its group size says, and hides one turned off", function()
    local element, tracker = grid()
    local moved = labelsWith({ place = 7, x = 2, colour = "yellow" }, { on = false })
    element.setLook(samples.look({}, nil, partyTiers({ labels = moved })))
    draws(element, tracker, reads(PARTY))
    local name = label("Oakhelm")
    assert.are.same({ 4, 19, 80, 19, ui.AlignMode.TOPLEFT, 0xffea00 }, {
      name.x,
      name.y,
      name.width,
      name.height,
      name.alignHorizontal,
      name.rgb,
    })
    assert.is_nil(fake.find(function(c, d)
      return d.content == "9,400" and fake.shown(c)
    end))
  end)

  it("keeps a label in its own colour light over a bright fill, and darkens Auto text by the label's place", function()
    local element, tracker = grid()
    local tiers = partyTiers({ colour = 0xffea00, labels = labelsWith({ place = 1 }, { colour = "white" }) })
    element.setLook(samples.look({}, nil, tiers))
    draws(element, tracker, reads(PARTY, { Oakhelm = 8400 }))
    assert.are.same({ colour.DARK_TEXT, 0xffffff }, { label("Oakhelm").rgb, label("8,400").rgb })
    element.setLook(samples.look({}, nil, partyTiers({ colour = 0xffea00 })))
    draws(element, tracker, reads(PARTY, { Oakhelm = 8400 }))
    assert.are.equal(0xffffff, label("Oakhelm").rgb)
  end)

  it("makes no writes on a tick where nothing changed", function()
    local element, tracker = grid()
    draws(element, tracker, reads(PARTY, { Brunt = 0 }))
    fake.writes = 0
    draws(element, tracker, reads(PARTY, { Brunt = 0 }))
    assert.are.equal(0, fake.writes)
  end)

  it("builds a cell the first time the group reaches it, and hides it when the group shrinks", function()
    local element, tracker = grid()
    local empty = fake.live(element.layer)
    draws(element, tracker, reads({ "Corwin", "Mirelle" }))
    local two = fake.live(element.layer)
    assert.is_true(two > empty)
    draws(element, tracker, reads({ "Corwin", "Mirelle", "Brunt" }))
    local three = fake.live(element.layer)
    assert.are.equal((two - empty) / 2, three - two)
    assert.is_truthy(label("Brunt"))
    draws(element, tracker, reads({ "Corwin", "Mirelle" }))
    assert.are.equal(three, fake.live(element.layer))
    assert.is_nil(label("Brunt"))
  end)

  it("sizes its bounds to the tier's grid, reports the change once and keeps them while hidden", function()
    local element, tracker = grid()
    assert.are.same({ 120, 233 }, { element.bounds.w, element.bounds.h })
    assert.is_true(draws(element, tracker, reads(PARTY)))
    assert.are.same({ 256, 40 }, { element.bounds.w, element.bounds.h })
    assert.is_false(draws(element, tracker, reads(PARTY)))
    assert.is_true(draws(element, tracker, reads({ "A", "B", "C", "D", "E", "F", "G", "Mirelle" })))
    assert.are.same({ 338, 46 }, { element.bounds.w, element.bounds.h })
    assert.is_false(draws(element, tracker, { open = true, rows = {} }))
    assert.is_true(element.layer.hidden)
    assert.are.same({ 338, 46 }, { element.bounds.w, element.bounds.h })
  end)

  it("gives each cell's screen box by its member's row, with no box for a row that shows no cell", function()
    local element, tracker = grid()
    assert.is_nil(element.rowBoxes())
    element.layer:SetPos(300, 500)
    tracker.read(reads({ "Oakhelm", "Mirelle", "Brunt" }))
    element.update(tracker.model(ME, ROWS))
    assert.are.same(
      { { x = 300, y = 500, w = 84, h = 40 }, false, { x = 386, y = 500, w = 84, h = 40 } },
      element.rowBoxes()
    )
  end)

  it("keeps its bottom right corner in place as a grid growing up and left gains members", function()
    local element, tracker = grid()
    local tiers = samples.withSelf(ROWS, { grow = "leftup" })
    local function corner(group)
      tracker.read(reads(group))
      element.update(tracker.model(ME, tiers))
      local b = element.bounds
      return { b.x + b.w, b.y + b.h }
    end
    assert.are.same(corner({ "Oakhelm", "Mirelle" }), corner({ "A", "B", "C", "D", "E", "F", "G", "Mirelle" }))
  end)

  it("cuts a tag to the characters that fit in half the cell's width, and shows it whole on hover", function()
    local element, tracker = grid()
    tracker.read(reads(PARTY))
    tracker.toggleTag("Oakhelm", "Chinner")
    tracker.toggleTag("Brunt", "NT")
    element.update(tracker.model(ME, TIERS))
    assert.is_truthy(label("Chinn"))
    assert.is_nil(label("Chinner"))
    assert.is_truthy(label("NT"))
    local cover = fake.find(function(_, d)
      return within(element, d) and d.hooks.ONMOUSEOVER ~= nil
    end)
    fake.hook(cover, "ONMOUSEOVER")
    assert.is_truthy(label("Chinner"))
  end)

  it(
    "draws each of a member's tags over the name, number and icon, which stay put, with no writes on a tick",
    function()
      for _, place in ipairs({ "in1", "in5", "in7", "in9" }) do
        fake.reset()
        local element, tracker = grid()
        local tiers = partyTiers({ tagPlace = place, tagGrow = "column" })
        -- Where the name, the number and the leader's icon of the first cell are.
        local function drawn()
          element.update(tracker.model(ME, tiers))
          local icon = fake.find(function(_, d)
            return d.sprite == 25847
          end)
          local out = {}
          for i, part in ipairs({ label("Oakhelm"), label("9,400"), icon }) do
            out[i] = { part.x, part.y, part.width, part.height }
          end
          return out
        end
        tracker.read(reads({ "Oakhelm", "Mirelle" }))
        local alone = drawn()
        for _, tag in ipairs({ "BT", "Bomb", "CPR" }) do
          tracker.toggleTag("Oakhelm", tag)
        end
        assert.are.same(alone, drawn(), place)
        assert.is_truthy(label("CPR"))
        fake.writes = 0
        drawn()
        assert.are.equal(0, fake.writes)
        tracker.toggleTag("Oakhelm", "CPR")
        drawn()
        assert.is_nil(label("CPR"))
      end
    end
  )

  it("draws tags outside the cell in their own text size over every cell, leaving the bounds alone", function()
    local tiers = partyTiers({ tagPlace = "right1", tagSize = 12 })
    local element, tracker = grid()
    element.setLook(samples.look({}, nil, tiers))
    tracker.read(reads(PARTY))
    element.update(tracker.model(ME, tiers))
    assert.is_false(element.update(tracker.model(ME, tiers)))
    tracker.toggleTag("Oakhelm", "NT")
    assert.is_false(element.update(tracker.model(ME, tiers)))
    assert.are.same({ 86, 0, "NOTOSANS_BOLD_12" }, { label("NT").x, label("NT").y, label("NT").font })
    assert.are.equal(3 * 86 - 2, element.bounds.w)
    -- Its layer comes after the cells', which the client draws first.
    local names, tags = label("Brunt").parent, label("NT").parent
    assert.are.equal(element.layer, tags.parent)
    local at = {}
    for i, c in ipairs(fake.created) do
      at[c] = i
    end
    assert.is_true(at[names] < at[tags])
    tiers.party.tagPlace = "left1"
    assert.is_true(element.update(tracker.model(ME, tiers)))
    assert.are.same({ 25, 0, 256 }, { element.origin.x, element.bounds.x, element.bounds.w })
  end)

  it("cuts a name to its cell's width", function()
    local element, tracker = grid()
    tracker.read(reads({ "Wilhelmina", "Mirelle", "Bo" }))
    element.update(tracker.model(ME, partyTiers({ w = 60 })))
    assert.is_nil(label("Wilhelmina"))
    assert.is_truthy(label("Wilhelmi"))
    assert.is_truthy(label("Bo"))
  end)

  it(
    "dims a member who is offline or on another world, saying which, with the window's words in the tooltip",
    function()
      for shown, status in pairs({ Offline = "Offline. Last world: 205", W204 = "On world: 204" }) do
        fake.reset()
        local element, tracker = grid()
        local group = reads(PARTY)
        draws(element, tracker, group)
        group.rows[1].status = status
        tracker.read(group)
        element.update(tracker.model(ME, TIERS))
        assert.are.equal(0.45, label(shown).alpha)
        assert.is_nil(label(status))
        fake.writes = 0
        element.update(tracker.model(ME, TIERS))
        assert.are.equal(0, fake.writes)
        fake.hook(
          fake.find(function(_, d)
            return within(element, d) and d.hooks.ONMOUSEOVER ~= nil
          end),
          "ONMOUSEOVER"
        )
        assert.is_truthy(label(status))
      end
    end
  )

  it("says Far of a member who is away where the group window's words are too wide for the cell", function()
    local element, tracker = grid()
    local group = reads(PARTY)
    group.rows[1].status = "Somewhere else entirely"
    draws(element, tracker, group)
    assert.is_truthy(label("Far"))
    assert.is_nil(label("Somewhere else entirely"))
  end)

  it("shows name, number, tag and leader icon, a dashed edge on a dead cell and a dimmed far cell", function()
    local element, tracker = grid()
    draws(element, tracker, reads(PARTY, { Brunt = 0 }))
    tracker.near("Oakhelm", false)
    element.update(tracker.model(ME, TIERS))
    assert.is_truthy(label("Far"))
    assert.are.equal(0.45, label("Oakhelm").alpha)
    assert.are.equal(1, label("Brunt").alpha)
    assert.is_truthy(label("9,372"))
    assert.is_truthy(label("Dead"))
    assert.are.equal(
      1,
      fake.find(function(_, d)
        return within(element, d) and (d.clears or 0) > 0
      end).clears
    )
    assert.are.equal(
      draw.COLOURS.adrenaline,
      fake.find(function(_, d)
        return within(element, d) and d.width == 20 and d.height == 13 and d.rgb ~= draw.COLOURS.text
      end).rgb
    )
    assert.are.equal(
      25847,
      fake.find(function(_, d)
        return within(element, d) and d.sprite ~= nil
      end).sprite
    )
  end)

  it("draws a low cell's border and a dead cell's dashes inside the black edge every cell keeps", function()
    local element, tracker = grid()
    draws(element, tracker, reads(PARTY, { Brunt = 0, Oakhelm = 100 }))
    local marks, edges = marksOf(element)
    assert.are.equal(2, #marks)
    for _, mark in ipairs(marks) do
      local edge = edges[(mark.x - 1) .. "," .. (mark.y - 1)]
      assert.are.equal(draw.opaque(draw.COLOURS.border), edge.rects[1].rgba)
      assert.are.same({ edge.width - 2, edge.height - 2 }, { mark.width, mark.height })
    end
  end)

  it("shows flat cells and the closed line while the group window is closed", function()
    local element, tracker = grid()
    draws(element, tracker, reads(PARTY))
    assert.is_nil(label("Group window closed"))
    tracker.read({ open = false })
    element.update(tracker.model(ME, TIERS))
    assert.is_truthy(label("Group window closed"))
    assert.is_nil(label("9,400"))
    assert.is_truthy(label("9,372"))
  end)

  it("names no member once the cell under the mouse hides, as the client sends no leave for one", function()
    local element, tracker = view.partyGrid(fake.component(), view.tooltip(fake.component())), party.tracker()
    draws(element, tracker, reads(PARTY))
    local cell = fake.find(function(_, d)
      return within(element, d) and d.hooks.ONMOUSEOVER ~= nil
    end)
    fake.hook(cell, "ONMOUSEOVER")
    element.update({ hidden = true })
    draws(element, tracker, reads(PARTY))
    assert.is_nil(element.hovered())
  end)

  it("names no member once the world map hides the grid under the mouse, nor when it shows again", function()
    local element, tracker = view.partyGrid(fake.component(), view.tooltip(fake.component())), party.tracker()
    view.hudLayers({ element }, true)
    draws(element, tracker, reads(PARTY))
    local cell = fake.find(function(_, d)
      return within(element, d) and d.hooks.ONMOUSEOVER ~= nil
    end)
    fake.hook(cell, "ONMOUSEOVER")
    draw.hideHud(true, true)
    draws(element, tracker, reads(PARTY))
    draw.hideHud(false, false)
    draws(element, tracker, reads(PARTY))
    assert.is_nil(element.hovered())
  end)

  it("gives no label a negative size in the smallest cell with the largest tags", function()
    for _, id in ipairs({ "party", "raid" }) do
      for _, place in ipairs({ "in4", "in5", "in6" }) do
        local element, tracker = grid()
        local names = { "Oakhelm", "Mirelle", "Brunt", "Tamsin" }
        if id == "raid" then
          names = { "Oakhelm", "Mirelle", "Brunt", "Tamsin", "Corvale", "Ysolde", "Hask", "Corwin" }
        end
        local rows = {}
        for i, name in ipairs(names) do
          rows[i] = { name = name, lifepoints = "9400/12000" }
        end
        local group = { open = true, rows = rows }
        tracker.read(group)
        tracker.toggleTag("Oakhelm", "NT")
        local tiers = samples.withSelf(party.TIER_DEFAULTS)
        local tier = tiers[id]
        tier.w, tier.h, tier.tagPlace, tier.tagSize = 40, 16, place, 20
        element.update(tracker.model(ME, tiers))
        for _, c in ipairs(fake.created) do
          assert.is_true((c.width or 0) >= 0 and (c.height or 0) >= 0)
        end
      end
    end
  end)

  it("names the member whose cell the mouse is over, with no Shift held and the group window closed", function()
    local root = fake.component()
    local element, tracker = view.partyGrid(root, view.tooltip(root, true)), party.tracker()
    draws(element, tracker, reads(PARTY))
    draws(element, tracker, { open = false })
    local cell = fake.find(function(_, d)
      return within(element, d) and d.hooks.ONMOUSEOVER ~= nil
    end)
    fake.hook(cell, "ONMOUSEOVER")
    assert.are.equal("Oakhelm", element.hovered())
    local x, y = element.cornerOf("Mirelle")
    assert.are.same({ 2 * TIERS.party.w + party.GAP, 0 }, { x, y })
    fake.hook(cell, "ONMOUSELEAVE")
    assert.is_nil(element.hovered())
    assert.is_nil(element.cornerOf("Nobody"))
  end)

  it("shows a member's name, role and lifepoints on hover, and no tooltip once the grid hides", function()
    local element, tracker = grid()
    draws(element, tracker, reads(PARTY))
    local cover = fake.find(function(_, d)
      return within(element, d) and d.hooks.ONMOUSEOVER ~= nil
    end)
    fake.hook(cover, "ONMOUSEOVER")
    assert.is_truthy(label("Base tank"))
    assert.is_truthy(label("9,400 / 12,000"))
    draws(element, tracker, { open = true, rows = {} })
    assert.is_nil(label("Base tank"))
  end)

  it("has the border of the size it shows, or last showed, and puts the closed window's note under that", function()
    local element, tracker = grid()
    element.setLook(samples.look({ hudBorder = tileborder.OUTER.gilded }))
    draws(element, tracker, reads(PARTY))
    draws(element, tracker, { open = false })
    local foot = element.bounds.y + element.bounds.h + outerborder.reach(tileborder.OUTER.gilded).foot
    assert.is_true(label("Group window closed").y >= foot)
    draws(element, tracker, { open = true, rows = {} })
    assert.is_true(element.layer.hidden)
    assert.are.equal("party", element.tier)
  end)

  it("keeps the tooltip away once the grid shows again after hiding under the mouse", function()
    local element, tracker = grid()
    draws(element, tracker, reads(PARTY))
    fake.hook(
      fake.find(function(_, d)
        return within(element, d) and d.hooks.ONMOUSEOVER ~= nil
      end),
      "ONMOUSEOVER"
    )
    draws(element, tracker, { open = true, rows = {} })
    draws(element, tracker, reads(PARTY))
    assert.is_nil(label("Base tank"))
  end)
end)
