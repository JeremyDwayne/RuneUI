local fake = require("spec/support/fake_ui")
local form = require("src/ui/form")
local samples = require("spec/support/samples")
local showrules = require("src/track/showrules")

local results = ui.InputFieldActionResult
local SIZES = { { id = "s", label = "Small" }, { id = "l", label = "Large" } }

-- Popups that open nothing, for a form to ask.
local function popups()
  local asked = { open = nil }
  function asked.shows(cell)
    return asked.open == cell
  end
  function asked.colour(cell)
    asked.open = cell
  end
  function asked.gear(cell)
    asked.behind = cell.row.label
  end
  return asked
end

-- Rows over held, a table of values by label: each of list is { kind, label, the row's other keys }.
local function over(held, list)
  local rows = {}
  for i, each in ipairs(list) do
    local kind, label, more = table.unpack(each)
    rows[i] = { kind = kind, label = label }
    rows[i].get = function()
      return held[label]
    end
    rows[i].set = function(value)
      held[label] = value
    end
    for key, value in pairs(more or {}) do
      rows[i][key] = value
    end
  end
  return rows
end

-- A form of rows 340 wide on a new root, with the popups it asks.
local function build(rows, found)
  local asked = popups()
  return form.create(fake.component(), 0, 0, 340, rows, asked, found), asked
end

-- The shown field reading text.
local function field(text)
  return fake.find(function(c, d)
    return d.content == text and fake.hasHook(c, "ONCONTENTCHANGED")
  end)
end

describe("form", function()
  before_each(fake.reset)

  it("shows the value of each kind of row and saves what the player changes", function()
    local held = {
      ["Show icon"] = false,
      Width = 200,
      Size = "s",
      ["Custom name"] = "Zuk",
      Position = 1,
    }
    local pressed = 0
    local rows = over(held, {
      { "tick", "Show icon" },
      { "number", "Width", { limits = { min = 100, max = 300 } } },
      { "pick", "Size", { choices = SIZES } },
      { "field", "Custom name", { max = 24, empty = "Its own" } },
      { "places", "Position", { picker = "inside" } },
      { "note", "Docked", { text = "Yes" } },
    })
    rows[#rows + 1] = {
      kind = "button",
      label = "Icon",
      text = "Choose",
      press = function()
        pressed = pressed + 1
      end,
    }
    build(rows)
    assert.are.equal(
      "Small",
      fake.chosen(samples.onRow("Size", function(c)
        return c.entries ~= nil
      end)[1])
    )
    fake.tick(fake.tickBeside("Show icon"))
    fake.press("+")
    fake.press("Large")
    fake.hook(field("Zuk"), "ONCONTENTCHANGED", results.CONTENT_CHANGE, "TzKal")
    fake.press("Choose")
    assert.are.same({ true, 201, "l", "TzKal", 1 }, {
      held["Show icon"],
      held.Width,
      held.Size,
      held["Custom name"],
      pressed,
    })
    assert.is_truthy(samples.label("Yes"))
  end)

  it("lights the combat styles a rule shows in inside their frames, and flips one with a click", function()
    local held = { ["Combat styles"] = showrules.withStyle(showrules.read(nil), "magic", false) }
    local rows = over(held, { { "styles", "Combat styles" } })
    local built = build(rows)
    local toggles = samples.onRow("Combat styles", function(c)
      return fake.hasHook(c, "ONCLICK")
    end)
    local icons = samples.onRow("Combat styles", function(c)
      return c.sprite ~= nil
    end)
    for i, style in ipairs(showrules.STYLES) do
      assert.are.equal(style == "magic" and 0.35 or 1, icons[i].alpha)
      if style == "magic" then
        fake.hook(toggles[i], "ONCLICK")
      end
    end
    assert.is_true(showrules.hasStyle(held["Combat styles"], "magic"))
    local frame = toggles[2].rgb
    built.show(rows)
    assert.are.same({ 1, frame }, { icons[2].alpha, toggles[2].rgb })
  end)

  it("shows a gear only while there is something behind it and its text is not off", function()
    local held, behind = { ["Name text"] = "off" }, over({}, { { "tick", "Bold" } })
    local more = { choices = { { id = "off", label = "Off" }, { id = "on", label = "On" } } }
    function more.gear()
      return behind
    end
    local rows = over(held, { { "pick", "Name text", more } })
    local built, asked = build(rows)
    local gear = samples.onRow("Name text", function(c)
      return fake.hasHook(c, "ONCLICK")
    end)
    assert.are.equal(0, #gear)
    fake.press("On")
    built.show(rows)
    gear = samples.onRow("Name text", function(c)
      return fake.hasHook(c, "ONCLICK")
    end)
    fake.hook(gear[1], "ONCLICK")
    assert.are.equal("Name text", asked.behind)
    behind = {}
    built.show(rows)
    assert.is_false(fake.shown(gear[1]))
  end)

  it("fits rows that differ in value alone, and none of another name, kind, choice or number", function()
    local size = { "pick", "Size", { choices = SIZES } }
    local built = build(over({ Size = "s" }, { size }))
    assert.is_true(built.fits(over({ Size = "l" }, { size })))
    for _, others in ipairs({
      { { "pick", "Width", { choices = SIZES } } },
      { { "tick", "Size" } },
      { { "pick", "Size", { choices = { SIZES[1] } } } },
      { { "pick", "Size", { choices = SIZES, gear = function() end } } },
      { size, { "tick", "Show icon" } },
    }) do
      assert.is_false(built.fits(over({}, others)))
    end
  end)

  it("keeps a field as it is typed in, and saves nothing it reports once the form is closed", function()
    local held = { ["Custom name"] = "" }
    local rows = over(held, { { "field", "Custom name", { max = 24, empty = "Its own" } } })
    -- What is kept has no spaces round it.
    rows[1].set = function(typed)
      held["Custom name"] = typed:match("^%s*(.-)%s*$")
    end
    local built = build(rows)
    local typed = field("")
    fake.hook(typed, "ONCONTENTCHANGED", results.CONTENT_CHANGE, "Zuk ")
    built.show(rows)
    assert.are.same({ "Zuk", "Zuk " }, { held["Custom name"], typed.content })
    held["Custom name"] = "Telos"
    built.show(rows)
    assert.are.equal("Telos", typed.content)
    built.close()
    fake.hook(typed, "ONCONTENTCHANGED", results.CONTENT_CHANGE, "Solak")
    assert.are.equal("Telos", held["Custom name"])
  end)

  it("names a colour by its choice, its opacity, its hex, what its row says or that health changes it", function()
    local held = {}
    local function rgbOf(value)
      return type(value) == "number" and value or 0x5fd3ff
    end
    local choices = { { id = "style", label = "Combat style" } }
    local rows = over(held, { { "colour", "Text colour", { choices = choices, rgbOf = rgbOf } } })
    held["Text colour"] = "style"
    local built = build(rows)
    local function says(value, changes)
      held["Text colour"] = value
      rows[1].summary, rows[1].health = nil, nil
      for key, with in pairs(changes or {}) do
        rows[1][key] = with
      end
      built.show(rows)
      return samples.onRow("Text colour", function(c)
        return c.content ~= nil
      end)[1].content
    end
    assert.are.same({ "Combat style", "#112233", "Marching" }, {
      says("style"),
      says(0x112233),
      says("style", { summary = "Marching" }),
    })
    local health = samples.byHealth({ { 100, "style" }, { 20, 0x112233 } })
    assert.are.equal(
      "By health",
      says("style", {
        health = {
          get = function()
            return health
          end,
        },
      })
    )
  end)

  it("builds each list after the rows under it, so it opens over them", function()
    build(over({}, {
      { "pick", "Font", { choices = SIZES } },
      { "tick", "Bold" },
      { "pick", "Font outline", { choices = SIZES } },
      { "number", "Text size", { limits = { min = 1, max = 2 } } },
    }))
    local upper, lower = fake.created[#fake.created], fake.created[#fake.created - 1]
    assert.are.same({ true, true }, { upper.entries ~= nil, lower.entries ~= nil })
    assert.is_true(upper.y < lower.y)
  end)

  it("marks the row a search found", function()
    build(over({}, { { "tick", "Bold" }, { "tick", "Show icon" } }), "Show icon")
    assert.is_false(samples.chosen(samples.label("Bold")))
    assert.is_true(samples.chosen(samples.label("Show icon")))
  end)
end)
