local fake = require("spec/support/fake_ui")
local finder = require("src/options/finder")
local samples = require("spec/support/samples")

local ROOM = { w = 1000, h = 600 }
local ROWS = {
  { key = "TUSKA", name = "Tuska's Wrath", source = "Constitution", subtitle = "Slayer ability" },
  { key = "SUNSHINE", name = "Sunshine", source = "Magic", sprite = 1 },
  { key = "WILD", name = "Wild Magic", source = "Magic", sprite = 2 },
}

-- A finder over a window, open on ROWS with changes, and what is picked by key.
local function open(changes)
  local root, picked = fake.component(), {}
  root:SetSize(1000, 600)
  local what = {
    title = "Add an ability",
    empty = "Find by name",
    groups = { "Magic", "Constitution" },
    rows = ROWS,
    about = function(row)
      return row.subtitle or ""
    end,
    picked = function(row)
      return picked[row.key] == true
    end,
    pick = function(row, on)
      picked[row.key] = on or nil
    end,
  }
  for name, value in pairs(changes or {}) do
    what[name] = value
  end
  local f = finder.create(root, ROOM)
  f.open(what)
  return f, picked
end

local function field()
  return fake.find(function(_, d)
    return d.emptyText == "Find by name"
  end)
end

local function type_(text)
  fake.hook(field(), "ONCONTENTCHANGED", ui.InputFieldActionResult.CONTENT_CHANGE, text)
end

local function shows(...)
  for _, words in ipairs({ ... }) do
    if samples.label(words) == nil then
      return false
    end
  end
  return true
end

describe("finder", function()
  before_each(fake.reset)

  it("lists what is typed in the group picked, and picks a row or puts it back with its button", function()
    local _, picked = open()
    assert.is_true(shows("Tuska's Wrath", "Slayer ability", "Sunshine", "Wild Magic"))
    fake.press("Magic")
    assert.are.same({ true, false }, { shows("Sunshine", "Wild Magic"), shows("Tuska's Wrath") })
    type_("wild")
    assert.are.same({ true, false }, { shows("Wild Magic"), shows("Sunshine") })
    fake.press("Add")
    assert.are.same({ true, true }, { picked.WILD, shows("Added") })
    fake.press("Added")
    assert.are.same({ nil, true }, { picked.WILD, shows("Add") })
    -- A group with nothing in it gives way to All.
    type_("tuska")
    assert.is_true(shows("Tuska's Wrath"))
    type_("zzz")
    assert.is_true(shows("Nothing by that name"))
  end)

  it("has a line over the rows of a group that asks for one, whose button closes the popup and runs", function()
    local pressed = 0
    local f = open({
      over = function(group)
        return group == "Magic"
            and {
              text = "Copy both",
              label = "Replace",
              press = function()
                pressed = pressed + 1
              end,
            }
          or nil
      end,
    })
    assert.is_false(shows("Copy both"))
    local before = fake.place(samples.label("Sunshine")).y
    fake.press("Magic")
    assert.is_true(shows("Copy both", "Sunshine", "Wild Magic"))
    -- The rows start under it.
    local line = samples.label("Copy both")
    assert.is_true(fake.place(samples.label("Sunshine")).y >= fake.place(line).y + line.height)
    fake.press("All")
    assert.are.same({ false, before }, { shows("Copy both"), fake.place(samples.label("Sunshine")).y })
    fake.press("Magic")
    fake.press("Replace")
    assert.are.same({ 1, false }, { pressed, f.isOpen() })
  end)

  it("picks a row clicked anywhere, and closes on it when there is one to pick", function()
    local f, picked = open({ once = true, action = "Use" })
    fake.press("Use")
    assert.are.same({ true, false }, { picked.SUNSHINE, f.isOpen() })
    f, picked = open({ once = true })
    fake.press("Wild Magic")
    assert.are.same({ true, false }, { picked.WILD, f.isOpen() })
  end)

  it("lists under a box of its owner's, who gives it what is typed and hears it close", function()
    local root, closed = fake.component(), 0
    root:SetSize(1000, 600)
    local f = finder.create(root, ROOM, function()
      closed = closed + 1
    end)
    local function none() end
    f.open({ rows = ROWS, picked = none, pick = none }, { x = 300, y = 40, w = 400, h = 26 }, "Wild")
    assert.are.same({ true, false, nil }, { shows("Wild Magic"), shows("Sunshine"), field() })
    local at = fake.place(samples.label("Wild Magic"))
    assert.is_true(at.x > 300 and at.x < 700 and at.y > 66)
    f.type("sun")
    assert.are.same({ true, 0 }, { shows("Sunshine"), closed })
    f.close()
    assert.are.equal(1, closed)
  end)

  it("says on its row why something cannot be picked, and what the player has yet to unlock", function()
    open({
      once = true,
      needs = function(row)
        return row.key == "WILD" and "Needs level 85 Magic" or nil
      end,
      pick = function()
        return "The game has no room for more icons"
      end,
    })
    assert.is_true(shows("Needs level 85 Magic"))
    fake.press("Add")
    assert.is_true(shows("The game has no room for more icons"))
    type_("sun")
    assert.is_false(shows("The game has no room for more icons"))
  end)

  it("finds the game's items from three characters, and more of them once all are read", function()
    local reading, items = true, {}
    local f = open({
      more = function()
        return items
      end,
      reading = function()
        return reading
      end,
    })
    type_("sto")
    assert.is_true(shows("Still reading the game's items"))
    reading, items = false, { { sprite = 9, name = "Stormstone", source = "Items" } }
    f.frame()
    assert.is_true(shows("Stormstone"))
    type_("st")
    assert.is_false(shows("Stormstone"))
  end)

  it("ignores what its field reports once it has closed", function()
    local f = open()
    local typed = field()
    f.close()
    assert.has_no.errors(function()
      fake.hook(typed, "ONCONTENTCHANGED", ui.InputFieldActionResult.CONTENT_CHANGE, "wild")
    end)
  end)
end)
