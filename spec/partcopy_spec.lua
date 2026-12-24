-- Setting many settings of a part at once, over the parts of src/options/pages.
local fake = require("spec/support/fake_ui")
local partcopy = require("src/options/partcopy")
local rig = require("spec/support/optionsrig")
local sections = require("src/options/sections")
local util = require("src/lib/util")

-- The ids of every section.
local ALL = {}
for _, section in ipairs(sections.LIST) do
  ALL[section.id] = true
end

-- Runs visit(row, name) for each setting of part, or of its icon called icon, with those behind a gear after the one
-- that has it. name says where the row is.
local function each(part, icon, visit)
  local function all(list, place)
    for _, row in ipairs(util.flat(list)) do
      local name = place .. "/" .. (row.id or row.label)
      if row.get ~= nil then
        visit(row, name)
      end
      if row.gear ~= nil then
        all(row.gear(), name)
      end
    end
  end
  for _, section in ipairs(sections.LIST) do
    all(part.sections(icon)[section.id] or {}, section.id)
  end
end

-- What every setting of part, or of its icon called icon, holds.
local function values(part, icon)
  local held = {}
  each(part, icon, function(row, name)
    held[name] = (row.raw or row).get()
  end)
  return util.copy(held)
end

-- Sets each of them to something else, but for a text's size to follow Global settings, which draws it as big as its
-- part has it.
local function change(part, icon)
  each(part, icon, function(row)
    local others = rig.others(row)
    if row.label ~= "Inherit size from Global" then
      row.set(others[#others])
    end
  end)
end

describe("partcopy", function()
  local r, parts, ctx

  before_each(function()
    fake.reset()
    r = rig.create()
    parts, ctx = rig.open(r)
  end)

  -- The part called id with what it is on.
  local function part(id)
    for _, at in ipairs(parts) do
      if at.part.id == id then
        return at
      end
    end
  end

  it("puts every part back as a new profile has it", function()
    for _, at in ipairs(parts) do
      local before = values(at.part)
      change(at.part)
      partcopy.reset(at.page, at.tab, at.part, nil, ctx, ALL)
      assert.are.same(before, values(at.part), at.part.id)
    end
  end)

  it("puts back the ticked sections alone, of a bar the player added too", function()
    local name = r.saved.addCooldownBar()
    parts, ctx = rig.open(r)
    local at = part(name)
    local before = values(at.part)
    change(at.part)
    local changed = values(at.part)
    partcopy.reset(at.page, at.tab, at.part, nil, ctx, { style = true })
    for setting, value in pairs(values(at.part)) do
      local from = setting:match("^style") and before or changed
      assert.are.same(from[setting], value, setting)
    end
  end)

  it("has an icon follow its bar again", function()
    local at = part("major")
    local icon = at.part.icons.list()[2]
    local before = values(at.part, icon)
    change(at.part, icon)
    partcopy.reset(at.page, at.tab, at.part, icon, ctx, ALL)
    assert.are.same(before, values(at.part, icon))
  end)

  it("gives the other parts of a kind what one has, each setting by its own name", function()
    for _, at in ipairs(parts) do
      local siblings = partcopy.siblings(at.page, at.part)
      if #siblings > 0 then
        change(at.part)
        partcopy.apply(at.part, siblings, ALL)
        local given = values(at.part)
        for _, other in ipairs(siblings) do
          each(other, nil, function(row, name)
            local value = given[name]
            if row.kind == "number" and value ~= nil then
              value = clamp(value, row.limits.min, row.limits.max)
            end
            if value ~= nil then
              assert.are.same(value, (row.raw or row).get(), at.part.id .. " to " .. other.id .. " " .. name)
            end
          end)
        end
      end
    end
  end)
end)
