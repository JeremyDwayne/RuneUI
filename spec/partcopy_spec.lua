-- Setting many settings of a part at once, over the parts of src/options/pages in a profile as a new profile has it.
local bardefs = require("src/settings/bardefs")
local fake = require("spec/support/fake_ui")
local fakeStore = require("spec/support/fake_store")
local partcopy = require("src/options/partcopy")
local rig = require("spec/support/optionsrig")
local sections = require("src/options/sections")
local templates = require("src/settings/templates")
local tileborder = require("src/settings/tileborder")
local util = require("src/lib/util")

-- The ids of every section.
local ALL = {}
for _, section in ipairs(sections.LIST) do
  ALL[section.id] = true
end

-- Runs visit(row, name, shown) for each setting of part that can be copied, or of its icon called icon. Those behind a
-- gear come after the one that has it, and so does what a colour has by health. name says where the row is, its
-- section first, and shown whether the page has it.
local function each(part, icon, visit)
  local function all(list, place, shown)
    for _, row in ipairs(util.flat(list)) do
      local name, live = place .. "/" .. (row.id or row.label), shown and not row.idle
      if row.get ~= nil and row.raw ~= false then
        visit(row, name, live)
      end
      if row.health ~= nil then
        visit({ kind = "health", get = row.health.get, set = row.health.set }, name .. "/health", live)
      end
      if row.gear ~= nil then
        all(row.gear(), name, live)
      end
    end
  end
  for _, section in ipairs(sections.LIST) do
    all(part.sections(icon)[section.id] or {}, section.id, true)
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

-- Sets each of them to something else.
local function change(part, icon)
  each(part, icon, function(row)
    local others = rig.others(row)
    row.set(others[#others])
  end)
end

-- Has the bar of part show its icons as "icons" or as timer "bars".
local function show(part, mode)
  part.sections().layout[1].set(mode)
end

describe("partcopy", function()
  local r, parts, ctx

  before_each(function()
    fake.reset()
    local store = fakeStore()
    templates.write(store, templates.START)
    -- A stack bar is listed once its weapon has been worn.
    store.data.seenBars = {}
    for _, def in ipairs(bardefs.BARS) do
      store.data.seenBars[def.name] = def.untilWorn
    end
    r = rig.create(nil, store.data)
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

  local function reset(at, icon, sectionIDs)
    partcopy.reset(at.page, at.tab, at.part, icon, ctx, sectionIDs)
  end

  it("puts every part back as a new profile has it", function()
    for _, at in ipairs(parts) do
      local before = values(at.part)
      change(at.part)
      reset(at, nil, ALL)
      assert.are.same(before, values(at.part), at.part.id)
    end
  end)

  it("puts back a ticked section alone, whether its bar shows icons or timer bars", function()
    local before = {}
    for _, at in ipairs(parts) do
      before[at.part.id] = at.part.icons and values(at.part)
    end
    for _, at in ipairs(parts) do
      for _, mode in ipairs(at.part.icons and { "icons", "bars" } or {}) do
        for _, section in ipairs(sections.LIST) do
          change(at.part)
          show(at.part, mode)
          local changed = values(at.part)
          reset(at, nil, { [section.id] = true })
          for name, value in pairs(values(at.part)) do
            local from = name:match("^%a+") == section.id and before[at.part.id] or changed
            assert.are.same(from[name], value, at.part.id .. " " .. mode .. " " .. name)
          end
        end
      end
    end
  end)

  it("puts a bar the player added back as a new one, whatever a new profile has under its name", function()
    for _, name in ipairs({ "custom1", "custom2" }) do
      r.saved.deleteCooldownBar(name)
    end
    r.saved.deleteBuffRow("buffs1")
    local added = { r.saved.addCooldownBar(), r.saved.addCooldownBar(), r.saved.addBuffRow() }
    assert.are.same({ "custom1", "custom2", "buffs1" }, added)
    parts, ctx = rig.open(r)
    for _, name in ipairs(added) do
      local at = part(name)
      local before = values(at.part)
      change(at.part)
      reset(at, nil, ALL)
      assert.are.same(before, values(at.part), name)
    end
  end)

  it("has an icon follow its bar again, and leaves it on the bar", function()
    -- One that no new profile has on the bar.
    r.saved.setTracked("player", 77, true)
    for _, at in ipairs({ part("major"), part("playerDebuffs") }) do
      for _, icon in ipairs(at.part.icons.list()) do
        local before = values(at.part, icon)
        change(at.part, icon)
        reset(at, icon, ALL)
        assert.are.same(before, values(at.part, icon), at.part.id .. " " .. icon)
      end
    end
    assert.is_not_nil(util.indexOf(part("playerDebuffs").part.icons.list(), 77))
  end)

  it("gives the other parts of a kind what one shows of a ticked section", function()
    for _, at in ipairs(parts) do
      local siblings = partcopy.siblings(at.page, at.part)
      for _, mode in ipairs(at.part.icons and { "icons", "bars" } or { "either" }) do
        for _, section in ipairs(#siblings > 0 and sections.LIST or {}) do
          change(at.part)
          if at.part.icons then
            show(at.part, mode)
          end
          partcopy.apply(at.part, siblings, { [section.id] = true })
          local given = {}
          each(at.part, nil, function(row, name, shown)
            given[name] = shown and name:match("^%a+") == section.id and row or nil
          end)
          for _, other in ipairs(siblings) do
            each(other, nil, function(row, name)
              local from, where = given[name], at.part.id .. " to " .. other.id .. " " .. name
              if from ~= nil and row.kind == "colour" then
                local same = from.get() == row.get() or from.rgbOf(from.get()) == row.rgbOf(row.get())
                assert.is_true(same, where)
              elseif from ~= nil then
                local value = (from.raw or from).get()
                if type(value) == "number" and row.kind == "number" then
                  value = clamp(value, row.limits.min, row.limits.max)
                end
                assert.are.same(value, (row.raw or row).get(), where)
              end
            end)
          end
        end
      end
    end
  end)

  it("leaves the other parts what the page of the one copied does not show", function()
    show(part("rotation").part, "bars")
    r.saved.setCooldownBarTimer("rotation", "width", 300)
    r.saved.setCooldownBarTimer("major", "width", 100)
    partcopy.apply(part("major").part, { part("rotation").part }, ALL)
    local timers = r.saved.cooldownBar("rotation").timers
    assert.are.same({ "icons", 300 }, { timers.show, timers.width })
  end)

  it("copies the border of icons to icons, and leaves the one round a frame", function()
    local symbols, boss, player = part("combatMode").part, part("boss").part, part("player").part
    local before, thick = util.copy(r.saved.appearance()), tileborder.new(0xffffff, 4, false, false)
    r.saved.setAppearance("combatModeBorder", thick)
    partcopy.apply(symbols, { player, boss }, ALL)
    local after = r.saved.appearance()
    assert.are.same({ before.playerBorder, before.bossBorder }, { after.playerBorder, after.bossBorder })
    assert.are.same(thick, after.bossIconBorder)
  end)

  it("leaves a text on its frame where it is when the boss's is off its own", function()
    local boss, player = part("boss").part, part("player").part
    local function set(id, place)
      r.saved.setElementLabel(id, "outside", place.outside)
      r.saved.setElementLabel(id, "place", place.place)
    end
    set("playerName", { outside = false, place = 7 })
    set("bossName", { outside = true, place = 4 })
    r.saved.setElementLabel("bossName", "size", 20)
    r.saved.setElementLabel("bossName", "x", 30)
    partcopy.apply(boss, { player }, ALL)
    local name = r.saved.appearance().labels.playerName
    assert.are.same({ false, 7, 0, 20 }, { name.outside, name.place, name.x, name.size })
    set("bossName", { outside = false, place = 3 })
    partcopy.apply(boss, { player }, ALL)
    name = r.saved.appearance().labels.playerName
    assert.are.same({ 3, 30 }, { name.place, name.x })
  end)

  it("lists the sections with a setting to copy", function()
    local function listed(at, icon)
      local ids = {}
      for i, section in ipairs(partcopy.sections(at.part, icon)) do
        ids[i] = section.id
      end
      return ids
    end
    assert.are.same({ "layout", "visibility", "style", "glows", "text" }, listed(part("major")))
    -- When the debuffs on the target show is set on Global settings.
    assert.are.same({ "layout", "style", "glows", "text" }, listed(part("targetDebuffs")))
    -- An icon's Layout is the bar it is on.
    local debuffs = part("playerDebuffs")
    assert.are.same({ "visibility", "style", "glows", "text" }, listed(debuffs, debuffs.part.icons.list()[1]))
  end)
end)
