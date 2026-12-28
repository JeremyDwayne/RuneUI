-- That what the options window and the guided setup show lines up, on every page and in every popup and dialog.
local fake = require("spec/support/fake_ui")
local controls = require("src/ui/controls")
local draw = require("src/ui/draw")
local form = require("src/ui/form")
local grid = require("src/options/grid")
local previewstage = require("src/options/previewstage")
local rig = require("spec/support/optionsrig")
local samples = require("spec/support/samples")

-- How far apart two edges have to be so as not to look meant to meet: as far as two controls are, and in the sidebar,
-- whose check boxes are inside its rows, or for the starts of two texts, as a row's inset.
local APART, INSET = grid.GAP, controls.ROW_PAD
-- The height of a row of settings.
local ROW_H = form.height({ {} })

-- Whether c is in the picture of a page's preview, whose texts are the HUD's.
local function pictured(c)
  while c ~= nil and c.height ~= previewstage.H - 2 do
    c = fake.parentOf(c)
  end
  return c ~= nil
end

-- What a component is to the player: a check box, another control, a mark, which is a small picture that takes a click
-- such as the X of a popup, a text that starts at its left edge, or nil. The rows of a list, which are taller, and the
-- icons of a preview are left out.
local function kindOf(c)
  if c.check then
    return "check box"
  end
  for _, hook in ipairs({ "ONSELECTIONCHANGED", "ONBUTTONPRESSED", "ONCONTENTCHANGED", "ONCLICK" }) do
    if fake.hasHook(c, hook) then
      if c.width == c.height and (c.alpha == 0 or c.height == controls.CLOSE_SIZE) then
        return "mark"
      end
      local isIcon = pictured(c) and c.height ~= previewstage.CONTROL_H
      return c.height <= controls.H and not isIcon and "control" or nil
    end
  end
  local starts = (c.content or "") ~= "" and c.alignHorizontal == ui.AlignMode.TOPLEFT
  return starts and not pictured(c) and "text" or nil
end

-- Each shown one made after the first count components, as { kind, name, side, layer, h, l, r, t, b, middle }: whether
-- it is on the sidebar or the page, the layer it is on, its height, and its edges and its middle as drawn on the
-- window.
local function shownAfter(count)
  local found, setup = {}, samples.label("Guided setup")
  local sidebarEnd = setup and fake.place(setup).x + setup.width or 0
  for i = count + 1, #fake.created do
    local c = fake.created[i]
    local kind = fake.shown(c) and kindOf(c)
    if kind then
      -- The client draws a check box a pixel inside its component.
      local at, inset = fake.place(c), kind == "check box" and 1 or 0
      found[#found + 1] = {
        kind = kind,
        name = c.label or c.content or "",
        side = at.x < sidebarEnd and "sidebar" or "page",
        layer = fake.parentOf(c),
        h = c.height,
        l = at.x + inset,
        r = at.x + c.width - inset,
        t = at.y + inset,
        b = at.y + c.height - inset,
        middle = at.y + c.height / 2,
      }
    end
  end
  return found
end

-- What is nearly in line among those, on the sidebar or on the page: the sides of two controls, or the starts of two
-- texts, one above the other, and the middles of two controls or marks on one line, unless one of them is in a list's
-- row beside the other.
local function crooked(where, count)
  local found, all = {}, shownAfter(count)
  local function compare(a, b, side, least)
    local apart = math.abs(a[side] - b[side])
    if apart > 0.5 and apart < least then
      local words = "%s: a %s %q at %d,%d and a %s %q at %d,%d are %s apart at %s"
      found[#found + 1] = words:format(where, a.kind, a.name, a.l, a.t, b.kind, b.name, b.l, b.t, apart, side)
    end
  end
  for i, a in ipairs(all) do
    for j = i + 1, #all do
      local b = all[j]
      local stacked, texts = a.b <= b.t or b.b <= a.t, a.kind == "text"
      if a.side == b.side and texts == (b.kind == "text") then
        local least = (texts or a.side == "sidebar") and INSET or APART
        if not stacked then
          if not texts and (a.layer == b.layer or a.h == b.h) then
            compare(a, b, "middle", least)
          end
        elseif a.kind ~= "mark" and b.kind ~= "mark" then
          compare(a, b, "l", least)
          if not texts then
            compare(a, b, "r", least)
          end
        end
      end
    end
  end
  return found
end

local function clickable(c)
  return fake.hasHook(c, "ONCLICK")
end

-- Which of rows are not level with the first, as those of three columns side by side are, or are cut off by the bottom
-- of the page.
local function uneven(where, rows)
  local found, first = {}, nil
  for _, row in ipairs(rows) do
    -- A heading can read the same, in another font.
    local label = fake.find(function(_, d)
      return d.content == row.label and d.font == draw.FONTS.row
    end)
    local y = label and fake.place(label).y
    first = first or y
    if y and (y - first) % ROW_H ~= 0 then
      found[#found + 1] = ("%s: the row %q is %d down"):format(where, row.label, (y - first) % ROW_H)
    end
    local page = label and fake.parentOf(label)
    if page and y + label.height > fake.place(page).y + page.height then
      found[#found + 1] = ("%s: the row %q is past the bottom of the page"):format(where, row.label)
    end
  end
  return found
end

-- The choices of a list that are cut short to fit it.
local function cut(where, count)
  local found = {}
  for i = count + 1, #fake.created do
    local c = fake.created[i]
    for _, entry in ipairs(fake.shown(c) and c.entries or {}) do
      if entry.label:find("%.%.$") then
        found[#found + 1] = ("%s: a list cuts %q"):format(where, entry.label)
      end
    end
  end
  return found
end

describe("what the player sets RuneUI with", function()
  local found

  local function add(list)
    table.move(list, 1, #list, #found + 1, found)
  end

  -- Looks at what was made after the first count components.
  local function look(where, count)
    add(crooked(where, count))
    add(cut(where, count))
  end

  -- Looks at what open opens over the page, and closes it.
  local function lookOver(where, open)
    local count = #fake.created
    open()
    rig.frame()
    look(where, count)
    rig.escape()
    rig.frame()
  end

  before_each(function()
    fake.reset()
    found = {}
  end)

  it("lines up on every page and in every popup, or is well apart", function()
    local parts, context = rig.open(rig.create(), "global")
    local opened = {}
    for _, each in ipairs(parts) do
      local where = each.page.id .. " " .. each.part.id
      local function open(icon)
        context.open(each.page.id, each.tab.id, each.part.id, nil, icon)
        rig.frame()
        look(where, 0)
        for _, rows in pairs(each.part.sections(icon)) do
          rows = form.live(rows)
          add(uneven(where, rows))
          for _, row in ipairs(rows) do
            -- A gear behind a text that is off does not show.
            local opens = (row.gear ~= nil or row.kind == "colour") and samples.onRow(row.label, clickable)[1]
            if opens and not opened[row.label] then
              opened[row.label] = true
              lookOver(where .. " " .. row.label, function()
                fake.hook(opens, "ONCLICK")
              end)
            end
          end
        end
      end
      open()
      if each.part.icons ~= nil and each.part.icons.list()[1] ~= nil then
        open(each.part.icons.list()[1])
      end
    end
    assert.are.same({}, found)
  end)

  it("lines up in every dialog", function()
    local r = rig.create()
    r.saved.profiles().groups.add("Bossing")
    local function press(label, nth)
      return function()
        fake.press(label, nth)
      end
    end
    r.window.open("frames")
    rig.frame()
    lookOver("Apply to", press("Apply to"))
    lookOver("Reset", press("Reset"))
    lookOver("Reset HUD", press("Reset HUD"))
    lookOver("the search", function()
      rig.type("Search settings", "bar")
    end)
    rig.click("Lifepoints colour")
    lookOver("Colour by health", press("Colour by health"))
    r.window.open("cooldowns")
    rig.frame()
    lookOver("the abilities", press("+"))
    lookOver("the bars", press("Major"))
    r.saved.setBuffCategory(101, "hidden")
    r.window.open("buffs")
    rig.frame()
    rig.press("Hidden")
    look("Hidden", 0)
    r.window.open("profiles")
    rig.frame()
    look("Profiles", 0)
    lookOver("New group", press("New group"))
    lookOver("Edit group", press("Edit"))
    rig.press("Guided setup")
    look("the setup, 1", 0)
    rig.press("Next")
    look("the setup, 2", 0)
    rig.press("Next")
    look("the setup, 3", 0)
    assert.are.same({}, found)
  end)
end)
