-- Every setting of src/options/pages, found by walking the rows its parts give.
local fake = require("spec/support/fake_ui")
local form = require("src/ui/form")
local rig = require("spec/support/optionsrig")
local samples = require("spec/support/samples")
local sections = require("src/options/sections")
local util = require("src/lib/util")

-- Runs check(row, value, section, icon) for each setting of part, with those that would change nothing, and each of its
-- others, putting it back after each. Those behind a gear come after the one that has it, turned on. A part with icons
-- goes twice, the second time as timer bars, and both times with the settings of its first icon after its own.
local function try(part, check)
  local function visit(row, ...)
    local by = row.raw or row
    local was = by.get()
    for _, value in ipairs(rig.others(row)) do
      check(row, value, ...)
      by.set(was)
    end
  end
  local function all(list, ...)
    for _, row in ipairs(util.flat(list)) do
      local was = row.get and row.get()
      if row.get ~= nil then
        visit(row, ...)
      end
      if row.health ~= nil then
        visit({ kind = "health", label = row.label, get = row.health.get, set = row.health.set }, ...)
      end
      if row.gear ~= nil then
        if was == false or was == "off" then
          row.set(row.kind == "tick" or row.choices[2].id)
        end
        all(row.gear(), ...)
        if row.get ~= nil and row.get() ~= was then
          row.set(was)
        end
      end
    end
  end
  for _, mode in ipairs(part.icons and { "icons", "bars" } or { false }) do
    if mode then
      part.sections().layout[1].set(mode)
    end
    for _, icon in ipairs({ false, part.icons and part.icons.list()[1] }) do
      for _, section in ipairs(sections.LIST) do
        all(part.sections(icon or nil)[section.id] or {}, section.id, icon or nil)
      end
    end
  end
end

-- The settings whose change a preview does not show, on every part or on the one named, besides those for when a part
-- shows: flashes, where things go on the HUD, and what the samples have no case of.
local UNSEEN = {}
for _, name in ipairs({
  "Expiring flash",
  "Ready flash",
  "Frames per column",
  "combatBuffs Grow direction",
  "major Grow direction",
  "Group with stack bars",
  "Icons per row",
  "Match width",
  "Rows",
  "Sort by time",
  "Wrap",
  "ammoText Text align",
  "Colour",
  "Colour by",
  "Target debuff duration",
  "Necromancy",
  "Ranged",
  "Magic",
  "Melee",
  "Defensive",
}) do
  UNSEEN[name] = true
end

describe("options pages", function()
  local r, saved, parts, ctx

  before_each(function()
    fake.reset()
    r = rig.create({
      state = function()
        return { style = "necromancy", hands = "one", inCombat = false, hasTarget = false }
      end,
      buffInfo = function()
        return { name = "Haunted" }
      end,
    })
    saved = r.saved
    local added = saved.addBuffRow()
    for i, sprite in ipairs({ 101, 102, 103, 104 }) do
      saved.seeBuff(sprite)
      saved.setBuffCategory(sprite, i % 2 == 0 and "upkeep" or "combat")
      saved.setInBuffRow(added, sprite, true)
    end
    parts, ctx = rig.open(r)
  end)

  -- The part called id.
  local function part(id)
    for _, at in ipairs(parts) do
      if at.part.id == id then
        return at.part
      end
    end
  end

  -- The rows of list the player sees, by label, and their labels in order.
  local function listed(list)
    local byLabel, names = {}, {}
    for i, row in ipairs(form.live(list)) do
      byLabel[row.label], names[i] = row, row.label
    end
    return byLabel, names
  end

  it("keeps each value a setting is given", function()
    for _, at in ipairs(parts) do
      try(at.part, function(row, value)
        row.set(value)
        local where = at.page.id .. " " .. at.part.id .. " " .. row.label
        if row.kind == "colour" then
          assert.are.equal(row.rgbOf(value), row.rgbOf(row.get()), where)
        else
          -- A width the HUD has yet to draw is read as it is saved.
          assert.are.same(value, (row.kind == "number" and row.raw or row).get(), where)
        end
      end)
    end
  end)

  it("has a setting for all that is saved, but for what the HUD, a list or an icon strip sets", function()
    local appearance, bars, left = saved.appearance(), saved.resourceBars(), {}
    -- What saves a setting, which of its arguments names it, and tables with every setting it saves.
    for name, saves in pairs({
      setAppearance = { 1, appearance },
      setElementLabel = { 1, appearance.labels },
      setCooldownBar = { 2, saved.cooldownBar("major") },
      setCooldownBarLabel = { 2, saved.cooldownBar("major").labels },
      setCooldownBarTimer = { 2, saved.cooldownBar("major").timers },
      setBuffTimer = { 2, saved.buffTimers("combatBuffs") },
      setBuffRow = { 2, saved.addedBuffRow("buffs1") },
      setResourceBar = { 2, bars.resource, bars.souls, bars.ammoStacks, bars.castbar },
      setPartyTier = { 2, saved.partyTiers().duo },
      setPartyLabel = { 2, saved.partyTiers().duo.labels },
      setAmmo = { 2, saved.ammo().icon, saved.ammo().text },
    }) do
      for i = 2, #saves do
        for field in pairs(saves[i]) do
          left[name .. " " .. field] = true
        end
      end
      local save = saved[name]
      saved[name] = function(...)
        left[name .. " " .. tostring((select(saves[1], ...)))] = nil
        return save(...)
      end
    end
    for _, at in ipairs(parts) do
      try(at.part, function(row, value)
        row.set(value)
      end)
      for _, switch in ipairs({ at.page.switch or at.part.enable, at.part.enable }) do
        switch.set(not switch.get())
      end
    end
    local expected = {
      setAppearance = { "labels", "minimapLock", "minimapSpot", "minimapX", "minimapY", "outOfCombatPick" },
      setCooldownBar = { "keys", "labels", "shared", "styles", "timers", "title" },
      -- What only the timer bars of buffs and debuffs have.
      setCooldownBarTimer = {
        "background",
        "border",
        "colourBy",
        "iconBar",
        "iconGrow",
        "iconsPer",
        "match",
        "shown",
      },
      setBuffRow = { "labels", "name", "sprites", "timers", "title" },
      setResourceBar = { "labels" },
      setPartyTier = { "columns", "labels" },
      setAmmo = { "labels" },
    }
    for name, fields in pairs(expected) do
      for _, field in ipairs(fields) do
        assert.is_true(left[name .. " " .. field], name .. " " .. field)
        left[name .. " " .. field] = nil
      end
    end
    assert.are.same({}, left)
  end)

  it("has a setting of one name in one section on every page", function()
    local homes = {}
    for _, at in ipairs(parts) do
      for _, icon in ipairs({ false, at.part.icons and at.part.icons.list()[1] }) do
        for section, list in pairs(at.part.sections(icon or nil)) do
          for _, row in ipairs(util.flat(list)) do
            homes[row.label] = homes[row.label] or section
            assert.are.equal(homes[row.label], section, at.part.id .. " " .. row.label)
          end
        end
      end
    end
  end)

  it("lists only what changes something as the others stand", function()
    local function names(section)
      local _, out = listed(part("major").sections()[section])
      return out
    end
    local layout = { "Display mode", "Icon size", "Icon spacing", "Grow direction", "Wrap", "Icons per row" }
    assert.are.same(layout, names("layout"))
    saved.setCooldownBarTimer("major", "show", "bars")
    assert.are.same({ "Display mode", "Width", "Height", "Grow direction", "Wrap", "Sort by time" }, names("layout"))
    assert.are.same({}, names("glows"))
  end)

  it("follows what it inherits until it has its own, and again once Inherit is picked", function()
    local function border(icon)
      return (listed(part("combatBuffs").sections(icon).style)).Border
    end
    border().set("red")
    local red = border().rgbOf("red")
    assert.are.equal(red, border(101).rgbOf(border(101).get()))
    border(101).gear()[1].set(4)
    border(101).set("white")
    border().set("gold")
    assert.are.same({ 0xffffff, 4 }, { saved.buffIcon(101).border.colour, saved.buffIcon(101).border.width })
    border(101).set(border(101).choices[1].id)
    assert.are.equal(border().rgbOf("gold"), border(101).rgbOf(border(101).get()))
  end)

  it("shows each change in the preview, or is one of the few it cannot", function()
    local wrong, seen, groups = {}, {}, {}
    for _, at in ipairs(parts) do
      local id, group = at.part.id, at.part.group or at.part.id
      if not groups[group] then
        groups[group] = true
        local picture = at.part.preview(fake.component(), {
          w = 866,
          h = 102,
          ctx = ctx,
          part = at.part,
          say = function() end,
        })
        local function writes(icon)
          fake.writes = 0
          picture.show(icon)
          return fake.writes
        end
        try(at.part, function(row, value, section, icon)
          local name = id .. (icon and " icon " or " ") .. row.label
          -- Trying Text size before it left the text with Global's size as its own.
          local same = row.idle or row.label == "Inherit size from Global"
          if section ~= "visibility" and not same and not seen[name] then
            writes(icon)
            local steady = writes(icon)
            row.set(value)
            seen[name] = writes(icon) ~= steady
            wrong[name] = seen[name] == (UNSEEN[row.label] or UNSEEN[name] or false) or nil
          end
        end)
      end
    end
    assert.are.same({}, wrong)
  end)

  it("has each section at one place across, on every page", function()
    local across = {}
    for _, at in ipairs(parts) do
      ctx.open(at.page.id, at.tab.id, at.part.id)
      rig.frame()
      for _, section in ipairs(sections.with(at.part.sections())) do
        local x = samples.label(section.label).x
        across[section.id] = across[section.id] or x
        assert.are.equal(across[section.id], x, at.part.id .. " " .. section.id)
      end
    end
  end)

  it("builds no more than 1,200 components for a page, and writes nothing while nothing changes", function()
    r.window.shutdown()
    local hud = fake.live(r.root)
    r = rig.create()
    parts, ctx = rig.open(r)
    for _, at in ipairs(parts) do
      ctx.open(at.page.id, at.tab.id, at.part.id)
      rig.frame()
      assert.is_true(fake.live(r.root) - hud <= 1200, at.part.id)
      fake.writes = 0
      rig.frame()
      r.window.checkPage()
      rig.frame()
      assert.are.equal(0, fake.writes, at.part.id)
    end
  end)
end)
