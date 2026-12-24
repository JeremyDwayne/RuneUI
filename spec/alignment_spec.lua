-- That what the player clicks in the options window lines up, on every page and in every popup.
local fake = require("spec/support/fake_ui")
local controls = require("src/ui/controls")
local form = require("src/ui/form")
local rig = require("spec/support/optionsrig")
local samples = require("spec/support/samples")

-- Two edges this near each other look meant to meet.
local NEAR = 5

-- What a component is to the player: a check box, another control, or nil.
local function kindOf(c)
  if c.check then
    return "check box"
  end
  for _, hook in ipairs({ "ONSELECTIONCHANGED", "ONBUTTONPRESSED", "ONCONTENTCHANGED", "ONCLICK" }) do
    if fake.hasHook(c, hook) then
      return "control"
    end
  end
end

-- Each shown control made after the first count components, as { kind, side, l, r, t, b }: whether it is on the sidebar
-- or the page, and its edges as drawn on the window. The rows of a list, which are taller, the X of a popup, a picture
-- with clear space round it, and what is clear until the mouse is over it are left out.
local function controlsAfter(count)
  local found, setup = {}, samples.label("Guided setup")
  local sidebarEnd = samples.place(setup).x + setup.width
  for i = count + 1, #fake.created do
    local c = fake.created[i]
    local kind = fake.shown(c) and c.alpha ~= 0 and kindOf(c)
    if kind and c.height > 10 and c.height <= controls.H and c.height ~= controls.CLOSE_SIZE then
      -- The client draws a check box a pixel inside its component.
      local at, inset = samples.place(c), kind == "check box" and 1 or 0
      found[#found + 1] = {
        kind = kind,
        side = at.x < sidebarEnd and "sidebar" or "page",
        l = at.x + inset,
        r = at.x + c.width - inset,
        t = at.y + inset,
        b = at.y + c.height - inset,
      }
    end
  end
  return found
end

-- What is nearly in line among those controls, on the sidebar or on the page: the sides of any two, one above the
-- other, and the tops and bottoms of two on one line.
local function crooked(where, count)
  local found, all = {}, controlsAfter(count)
  local function compare(a, b, side)
    local apart = math.abs(a[side] - b[side])
    if apart > 0 and apart <= NEAR then
      found[#found + 1] = ("%s: a %s at %d,%d and a %s at %d,%d are %d apart at %s"):format(
        where,
        a.kind,
        a.l,
        a.t,
        b.kind,
        b.l,
        b.t,
        apart,
        side
      )
    end
  end
  for i, a in ipairs(all) do
    for j = i + 1, #all do
      local b = all[j]
      local together, apart = a.side == b.side, a.b <= b.t or b.b <= a.t
      if together and apart then
        compare(a, b, "l")
        compare(a, b, "r")
      elseif together and a.kind == b.kind and math.abs(a.t + a.b - b.t - b.b) <= 2 * NEAR then
        compare(a, b, "t")
        compare(a, b, "b")
      end
    end
  end
  return found
end

local function clickable(c)
  return fake.hasHook(c, "ONCLICK")
end

describe("the options window", function()
  it("lines up the controls of every page and popup, or sets them well apart", function()
    fake.reset()
    local parts, context = rig.open(rig.create(), "global")
    local found, opened = {}, {}
    local function look(where, count)
      table.move(crooked(where, count), 1, 100, #found + 1, found)
    end
    for _, each in ipairs(parts) do
      context.open(each.page.id, each.tab.id, each.part.id)
      rig.frame()
      look(each.page.id .. " " .. each.part.id, 0)
      for _, rows in pairs(each.part.sections()) do
        for _, row in ipairs(form.live(rows)) do
          -- A gear behind a text that is off does not show.
          local opens = (row.gear ~= nil or row.kind == "colour") and samples.onRow(row.label, clickable)[1]
          if opens and not opened[row.label] then
            opened[row.label] = true
            local count = #fake.created
            fake.hook(opens, "ONCLICK")
            rig.frame()
            look(each.page.id .. " " .. row.label, count)
            rig.escape()
          end
        end
      end
    end
    assert.are.same({}, found)
  end)
end)
