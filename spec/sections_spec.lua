-- The settings of a part once they are too tall for its page.
local fake = require("spec/support/fake_ui")
local draw = require("src/ui/draw")
local form = require("src/ui/form")
local grid = require("src/options/grid")
local mouse = require("spec/support/mouse")
local rig = require("spec/support/optionsrig")
local samples = require("spec/support/samples")
local sections = require("src/options/sections")

local LIMITS = { min = 0, max = 100, step = 1 }
-- How many rows show, a heading being one.
local ROWS = 5

describe("sections", function()
  local built, opened, scrolled

  -- Draws n rows, one of each of KINDS by turns, on a page with room for ROWS, starting as from says.
  local KINDS = { "number", "slider", "colour", "field" }
  local function build(n, from)
    fake.reset()
    opened, scrolled = {}, nil
    local root = fake.component()
    root:SetSize(1400, 800)
    local page = draw.new(ui.Layer, root)
    draw.pos(page, 40, 30)
    draw.size(page, 1200, ROWS * form.ROW_H + 9)
    local rows = {}
    for i = 1, n do
      rows[i] = {
        kind = KINDS[(i - 1) % #KINDS + 1],
        label = "Row " .. i,
        limits = LIMITS,
        choices = {},
        rgbOf = function()
          return 0
        end,
        get = function()
          return i
        end,
        set = function() end,
        gear = function()
          return { { kind = "note", label = "Behind it", text = "" } }
        end,
      }
    end
    local popups = {
      shows = function() end,
      colour = function(cell, _, y)
        opened[cell.row.label] = y
      end,
      gear = function(cell, _, y)
        opened[cell.row.label] = y
      end,
    }
    built = sections.create(page, 1, grid.width(3), page.height, { layout = rows }, popups, from or {}, function(to)
      scrolled = to
    end)
  end

  -- The rows whose names show whole.
  local function shown()
    local list = {}
    for _, c in ipairs(rig.all(rig.inView)) do
      list[#list + 1] = tostring(c.content):match("^Row (%d+)$")
    end
    return table.concat(list, " ")
  end

  -- Turns the wheel by delta over the nth row, across from its left.
  local function wheel(n, across, delta)
    local at = fake.place(samples.label("Row " .. n))
    mouse.to(at.x + across, at.y + form.ROW_H // 2)
    mouse.wheel(delta)
  end

  -- What the fields that show read.
  local function fields()
    local list = {}
    for i, c in
      ipairs(rig.all(function(c)
        return fake.hasHook(c, "ONCONTENTCHANGED")
      end))
    do
      list[i] = tostring(c.content)
    end
    return table.concat(list, " ")
  end

  it("has a scrollbar only when its rows are too tall for the page", function()
    for n, has in pairs({ [ROWS - 1] = false, [ROWS] = true }) do
      build(n)
      assert.are.equal(has, fake.find(function(c)
        return fake.hasHook(c, "ONSCROLLWHEEL")
      end) ~= nil)
    end
  end)

  it("scrolls by whole rows with the wheel over names and controls, and hides the fields that scroll away", function()
    build(12)
    assert.are.same({ "1 2 3 4", "1 2% 4" }, { shown(), fields() })
    wheel(1, 0, 1)
    assert.are.same({ "2 3 4 5 6", "2% 4 5 6%" }, { shown(), fields() })
    assert.are.equal(2 * form.ROW_H, scrolled)
    -- Over a colour, then over a slider, whose grab area then goes with it.
    wheel(3, 200, 1)
    assert.are.equal("4 5 6 7 8", shown())
    wheel(6, 300, 1)
    assert.are.equal("6 7 8 9 10", shown())
    wheel(8, 0, 20)
    assert.are.same({ "8 9 10 11 12", "8 9 10% 12" }, { shown(), fields() })
    wheel(8, 0, -20)
    assert.are.equal("1 2 3 4", shown())
  end)

  it("opens a colour, and what is behind a gear, from where the row is scrolled to", function()
    build(12)
    wheel(1, 0, 1)
    rig.click("Row 3")
    rig.click("Row 5")
    -- A colour opens from its box, a pixel down the row.
    assert.are.same({ ["Row 3"] = form.ROW_H + 1, ["Row 5"] = 3 * form.ROW_H }, opened)
  end)

  it("shows all of its scrollbar, and nothing of what takes the wheel behind its rows", function()
    build(12)
    local wheeled = rig.all(function(c)
      return fake.hasHook(c, "ONSCROLLWHEEL")
    end)
    assert.are.equal(0, wheeled[1].alpha)
    for _, c in ipairs(wheeled) do
      assert.is_true(c.x + c.width <= (fake.parentOf(c).width or math.huge))
    end
  end)

  it("starts where it is told, or where the row marked shows", function()
    build(12, { marked = "Row 9" })
    assert.are.equal("5 6 7 8 9", shown())
    build(12, { marked = "Row 9", scroll = 0 })
    assert.are.equal("1 2 3 4", shown())
  end)

  it("puts each section in its column of a page as wide, on whole rows under one with words of two lines", function()
    local names = { "Layout", "Visibility", "Style", "Glows", "Text" }
    local wanted = { { 1, 1, 1, 1, 1 }, { 1, 1, 2, 2, 2 }, { 1, 1, 2, 2, 3 }, { 1, 2, 3, 3, 4 } }
    for count, columns in ipairs(wanted) do
      fake.reset()
      local page = draw.new(ui.Layer, fake.component())
      draw.size(page, 1600, 600)
      local bySection, found = {}, {}
      for i, name in ipairs(names) do
        bySection[name:lower()] = { { kind = "help", label = "Row " .. i } }
      end
      built = sections.create(page, 0, grid.width(count), 600, bySection, {}, {}, function() end)
      for i, name in ipairs(names) do
        local at = fake.place(samples.label(name))
        found[i] = at.x // (grid.COLUMN_W + grid.GAP) + 1
        assert.are.equal(0, (at.y - sections.TOP) % form.ROW_H)
      end
      assert.are.same(columns, found)
    end
  end)

  it("frees what reaches past the page as it closes", function()
    build(12)
    built.close()
    draw.destroy(fake.parentOf(fake.parentOf(samples.label("Row 1"))))
    assert.are.equal(1, #rig.all(function(c)
      return c.height ~= nil
    end) - 1)
  end)
end)
