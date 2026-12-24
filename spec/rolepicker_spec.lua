local fake = require("spec/support/fake_ui")
local samples = require("spec/support/samples")
local draw = require("src/ui/draw")
local party = require("src/track/party")
local rolepicker = require("src/hud/rolepicker")

local label = samples.label

local BOSSES = {
  { name = "Vorago", tags = { "BT", "TL5", "Bomb", "Vit", "PT" } },
  { name = "Raids", tags = { "NT", "CPR" } },
}

-- A picker on a 1000 by 800 root for a group holding Oakhelm. Returns it, the root, the src/track/party tracker it
-- tags through and a table counting HUD redraws.
local function create()
  local root = fake.component()
  root.width, root.height = 1000, 800
  local tracker = party.tracker()
  tracker.read({ open = true, rows = { { name = "Oakhelm" } } })
  local state = { refreshes = 0 }
  local picker = rolepicker.create(root, {
    tags = tracker.tags,
    toggleTag = tracker.toggleTag,
    clearTags = tracker.clearTags,
    bosses = BOSSES,
    refresh = function()
      state.refreshes = state.refreshes + 1
    end,
  })
  return picker, root, tracker, state
end

-- The open picker's tag field.
local function field()
  return fake.find(function(_, d)
    return d.hooks.ONCONTENTCHANGED ~= nil
  end)
end

describe("rolepicker.layout", function()
  it("puts the chosen tags' line and the field first, then Base tank and None, then each boss's tags", function()
    local layout = rolepicker.layout(BOSSES)
    assert.are.same({ 196, 212, 32 }, { layout.w, layout.h, layout.chips })
    assert.are.same({ x = 8, y = 52, w = 180, h = 24 }, layout.field)
    assert.are.same({ x = 8, y = 80, w = 42, h = 20, label = "BT", tag = "BT" }, layout.tiles[1])
    assert.are.same({ x = 54, y = 80, w = 42, h = 20, label = "None", tag = false }, layout.tiles[2])
    assert.are.same(
      { { text = "Vorago", x = 8, y = 104, w = 180, h = 16 }, { text = "Raids", x = 8, y = 168, w = 180, h = 16 } },
      layout.heads
    )
    assert.are.same({ 146, 120, "Vit" }, { layout.tiles[6].x, layout.tiles[6].y, layout.tiles[6].tag })
    assert.are.same({ 8, 144, "PT" }, { layout.tiles[7].x, layout.tiles[7].y, layout.tiles[7].tag })
    assert.are.same({ 54, 184, "CPR" }, { layout.tiles[9].x, layout.tiles[9].y, layout.tiles[9].tag })
  end)

  it("lists the chosen tags whole, starting a line when one is full", function()
    local chips, extra = rolepicker.chips({ "BT", "Bomb" })
    assert.are.same({ { text = "BT", x = 8, y = 0, w = 32 }, { text = "Bomb", x = 44, y = 0, w = 46 } }, chips)
    assert.are.equal(0, extra)
    local lines = {}
    chips, extra = rolepicker.chips({ "Chinner", "Bomb", "BT", "Protector" })
    for i, chip in ipairs(chips) do
      lines[i] = chip.y // 20
      assert.is_true(chip.x + chip.w <= 188)
    end
    assert.are.same({ { 0, 0, 0, 1 }, 20 }, { lines, extra })
  end)
end)

describe("bossroles", function()
  it("holds only tags short enough for a picker tile", function()
    for _, boss in ipairs(require("src/data/bossroles")) do
      for _, tag in ipairs(boss.tags) do
        assert.is_true(#tag >= 1 and #tag <= 4, boss.name .. " " .. tag)
        assert.is_nil(tag:find("%s"))
      end
    end
  end)
end)

describe("rolepicker", function()
  before_each(fake.reset)

  -- Whether the tile reading tag is marked as chosen.
  local function marked(tag)
    return samples.chosen(fake.find(function(_, d)
      return d.content == tag and d.font == draw.FONTS.body
    end))
  end

  it("opens at the place given, kept on the screen, names the member and marks each of their tags", function()
    local picker, _, tracker = create()
    tracker.toggleTag("Oakhelm", "TL5")
    tracker.toggleTag("Oakhelm", "NT")
    picker.open("Oakhelm", 990, 100)
    assert.is_true(picker.isOpen())
    assert.is_truthy(label("Oakhelm"))
    assert.are.equal(1000 - 196, label("Oakhelm").parent.x)
    assert.are.same({ true, true, false, false }, { marked("TL5"), marked("NT"), marked("Bomb"), marked("None") })
  end)

  it("gives each pressed tag and takes off one pressed again, staying open, and None takes them all off", function()
    local picker, _, tracker, state = create()
    picker.open("Oakhelm", 100, 100)
    assert.is_true(marked("None"))
    fake.press("Bomb")
    fake.press("TL5")
    assert.are.same({ "Bomb", "TL5" }, tracker.tags("Oakhelm"))
    assert.are.same({ 2, true, false }, { state.refreshes, picker.isOpen(), marked("None") })
    fake.press("Vit")
    fake.press("Vit")
    assert.are.same({ "Bomb", "TL5" }, tracker.tags("Oakhelm"))
    fake.press("x")
    assert.are.same({ "TL5" }, tracker.tags("Oakhelm"))
    fake.press("None")
    assert.are.same({}, tracker.tags("Oakhelm"))
  end)

  it("does nothing on the x of a tag whose member has just left the group", function()
    local picker, _, tracker, state = create()
    tracker.toggleTag("Oakhelm", "Bomb")
    picker.open("Oakhelm", 100, 100)
    for _ = 1, party.LEFT_READS do
      tracker.read({ open = true, rows = { { name = "Mirelle" } } })
    end
    fake.press("x")
    assert.are.equal(0, state.refreshes)
  end)

  it("takes any number of tags, growing upward for each line of them so the tiles stay under the mouse", function()
    local picker, _, tracker = create()
    picker.open("Oakhelm", 100, 100)
    local layer, body = label("Oakhelm").parent, label("Vorago").parent
    local tiles = layer.y + body.y
    for _, tag in ipairs({ "BT", "TL5", "Vit", "NT", "CPR", "PT" }) do
      fake.press(tag)
      assert.are.equal(tiles, layer.y + body.y)
    end
    assert.are.same({ "BT", "TL5", "Vit", "NT", "CPR", "PT" }, tracker.tags("Oakhelm"))
    assert.are.same({ 80, 232 }, { layer.y, layer.height })
    -- Of the chosen tags, the base tank's alone is on dark gold.
    local function gold(tag)
      return samples.chosen(fake.find(function(_, d)
        return d.content == tag and d.parent == layer
      end))
    end
    assert.are.same({ true, false }, { gold("BT"), gold("TL5") })
    -- With no room over it, it grows down instead.
    picker.open("Oakhelm", 100, 0)
    assert.are.equal(0, label("Oakhelm").parent.y)
  end)

  it("gives a typed tag on Enter, once, and clears the field, leaving it alone as it is typed", function()
    local picker, _, tracker, state = create()
    picker.open("Oakhelm", 100, 100)
    local results = ui.InputFieldActionResult
    fake.hook(field(), "ONCONTENTCHANGED", results.CONTENT_CHANGE, "Kite")
    assert.are.same({ {}, 0 }, { tracker.tags("Oakhelm"), state.refreshes })
    fake.hook(field(), "ONCONTENTCHANGED", results.SUBMIT, "Kite")
    assert.are.same({ { "Kite" }, "", true }, { tracker.tags("Oakhelm"), field().content, picker.isOpen() })
    fake.hook(field(), "ONCONTENTCHANGED", results.SUBMIT, "Kite")
    fake.hook(field(), "ONCONTENTCHANGED", results.SUBMIT, " ")
    fake.hook(field(), "ONCONTENTCHANGED", results.SUBMIT_ON_FOCUS_LOSS, "Other")
    assert.are.same({ "Kite" }, tracker.tags("Oakhelm"))
  end)

  it("closes on a click elsewhere on the screen, holding nothing and leaving the tags", function()
    local picker, root, tracker = create()
    tracker.toggleTag("Oakhelm", "NT")
    picker.open("Oakhelm", 100, 100)
    local catcher = fake.find(function(c, d)
      return d.hooks.ONCLICK ~= nil and c.width == 1000 and c.height == 800
    end)
    fake.hook(catcher, "ONCLICK")
    assert.is_false(picker.isOpen())
    assert.are.equal(0, fake.live(root))
    assert.are.same({ "NT" }, tracker.tags("Oakhelm"))
  end)
end)
