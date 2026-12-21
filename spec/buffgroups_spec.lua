local fake = require("spec/support/fake_ui")
local fakeStore = require("spec/support/fake_store")
local buffgroups = require("src/buffgroups")
local settings = require("src/settings")
local view = require("src/view")

-- A HUD of no elements but the custom groups, made on root, with saved settings.
local function hud()
  local root = fake.component()
  local saved = settings.load(fakeStore())
  local elements = {}
  local tooltip = view.tooltip(root)
  local groups = buffgroups.create({
    elements = elements,
    saved = saved,
    create = function(name, record)
      local aura = { name = name, align = "left", kind = "Buff", own = record }
      local row = view.auraRow(root, aura, tooltip, function()
        return { name = "Barricade" }
      end)
      view.holdable({ row })
      return row
    end,
  })
  return groups, saved, elements, root
end

local BARRICADE = { sprite = 14228, text = "12", left = 12, full = 20 }

local function running(sprite)
  return sprite == BARRICADE.sprite and BARRICADE or nil
end

describe("buffgroups", function()
  before_each(fake.reset)

  it("builds nothing for a group until it holds a buff, and frees it once it holds none", function()
    local groups, saved, elements, root = hud()
    local name = saved.addBuffGroup()
    local before = fake.live(root)
    groups.update(running, false, true)
    assert.are.same({ nil, before }, { elements[name], fake.live(root) })
    saved.setInBuffGroup(name, BARRICADE.sprite, true)
    assert.is_true(groups.update(running, false, true))
    assert.is_not_nil(elements[name])
    assert.is_not_nil(fake.find(function(_, d)
      return d.sprite == BARRICADE.sprite
    end))
    saved.setInBuffGroup(name, BARRICADE.sprite, false)
    assert.is_true(groups.update(running, false, true))
    assert.is_nil(elements[name])
    assert.are.equal(before, fake.live(root))
    -- The world map's hold and the out of combat fade leave the freed row alone.
    fake.writes = 0
    view.hold(true, false)
    view.hold(false, false)
    view.fade(0.5)
    view.fade(1)
    assert.are.equal(0, fake.writes)
  end)

  it("shows an ability's buff by its key, whichever sprite the buff bar gives it, and tells it hovered", function()
    local groups, saved, elements = hud()
    local name = saved.addBuffGroup()
    saved.setInBuffGroup(name, "DEFENCE_BARRICADE", true)
    groups.update(running, false, true, function(key)
      return key == "DEFENCE_BARRICADE" and BARRICADE or nil
    end)
    assert.is_not_nil(elements[name])
    assert.is_not_nil(fake.find(function(_, d)
      return d.sprite == BARRICADE.sprite
    end))
    assert.is_nil(groups.hovered())
    local icon = fake.find(function(_, d)
      return d.sprite == BARRICADE.sprite
    end)
    fake.hook(
      fake.find(function(c, d)
        return fake.hasHook(c, "ONMOUSEOVER") and d.x == icon.x - 1 and d.y == icon.y - 1
      end),
      "ONMOUSEOVER"
    )
    assert.are.same({ name, "DEFENCE_BARRICADE", BARRICADE }, { groups.hovered() })
  end)

  it("shows only its running buffs, in its size and as bars when set, steady when unchanged", function()
    local groups, saved, elements = hud()
    local name = saved.addBuffGroup()
    saved.setInBuffGroup(name, 26466, true)
    saved.setInBuffGroup(name, BARRICADE.sprite, true)
    groups.update(running, false, true)
    saved.setBuffGroupSize(name, 44)
    assert.is_true(groups.update(running, false, true))
    assert.are.same({ w = 44, h = 44 }, { w = elements[name].bounds.w, h = elements[name].bounds.h })
    fake.writes = 0
    groups.update(running, false, true)
    assert.are.equal(0, fake.writes)
    saved.setAuraTimer(name, "show", "bars")
    groups.update(running, false, true)
    assert.is_not_nil(fake.find(function(_, d)
      return d.content == "Barricade"
    end))
    -- With its module off, or itself, it shows nothing and takes no place in edit mode.
    groups.update(running, false, false)
    assert.is_false(elements[name].inUse)
    assert.is_nil(fake.find(function(_, d)
      return d.content == "Barricade"
    end))
    groups.update(running, false, true)
    saved.setBuffGroupOn(name, false)
    groups.update(running, false, true)
    assert.is_false(elements[name].inUse)
    assert.is_nil(fake.find(function(_, d)
      return d.content == "Barricade"
    end))
  end)
end)
