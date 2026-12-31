local fake = require("spec/support/fake_ui")
local draw = require("src/ui/draw")
local fakeStore = require("spec/support/fake_store")
local addedbuffrows = require("src/hud/addedbuffrows")
local savedbuffrows = require("src/settings/savedbuffrows")
local settings = require("src/settings/settings")
local tileborder = require("src/settings/tileborder")
local view = require("src/elements/view")

-- A HUD of no elements but the custom rows, made on root, with saved settings.
local function hud()
  local root = fake.component()
  local saved = settings.load(fakeStore())
  local elements = {}
  local tooltip = view.tooltip(root)
  local rows = addedbuffrows.create({
    elements = elements,
    saved = saved,
    create = function(name, record)
      local def = { name = name, align = "left", kind = "Buff", added = record }
      local row = view.buffRow(root, def, tooltip, function()
        return { name = "Barricade" }
      end)
      view.hudLayers({ row })
      return row
    end,
  })
  return rows, saved, elements, root
end

local BARRICADE = { sprite = 14228, text = "12", left = 12, full = 20 }

local function running(sprite)
  return sprite == BARRICADE.sprite and BARRICADE or nil
end

local function always()
  return true
end

local BUFFS = { shows = always, buff = running }

describe("addedbuffrows", function()
  before_each(fake.reset)

  it("builds nothing for a row until it holds a buff, and frees it once it holds none", function()
    local rows, saved, elements, root = hud()
    local name = saved.addBuffRow()
    local before = fake.live(root)
    rows.update(BUFFS, true)
    assert.are.same({ nil, before }, { elements[name], fake.live(root) })
    saved.setInBuffRow(name, BARRICADE.sprite, true)
    assert.is_true(rows.update(BUFFS, true))
    assert.is_not_nil(elements[name])
    assert.is_not_nil(fake.find(function(_, d)
      return d.sprite == BARRICADE.sprite
    end))
    saved.setInBuffRow(name, BARRICADE.sprite, false)
    assert.is_true(rows.update(BUFFS, true))
    assert.is_nil(elements[name])
    assert.are.equal(before, fake.live(root))
    -- The world map's hold and the out of combat fade leave the freed row alone.
    fake.writes = 0
    draw.hideHud(true, false)
    draw.hideHud(false, false)
    draw.fade(0.5)
    draw.fade(1)
    assert.are.equal(0, fake.writes)
  end)

  it("shows an ability's buff by its key, whichever sprite the buff bar gives it, and tells it hovered", function()
    local rows, saved, elements = hud()
    local name = saved.addBuffRow()
    saved.setInBuffRow(name, "DEFENCE_BARRICADE", true)
    rows.update({
      shows = always,
      ability = function(key)
        return key == "DEFENCE_BARRICADE" and BARRICADE or nil
      end,
    }, true)
    assert.is_not_nil(elements[name])
    assert.is_not_nil(fake.find(function(_, d)
      return d.sprite == BARRICADE.sprite
    end))
    assert.is_nil(rows.hovered())
    local clip = fake.find(function(_, d)
      return d.sprite == BARRICADE.sprite
    end).parent
    fake.hook(
      fake.find(function(c, d)
        return fake.hasHook(c, "ONMOUSEOVER") and d.x == clip.x - 1 and d.y == clip.y - 1
      end),
      "ONMOUSEOVER"
    )
    assert.are.same({ name, "DEFENCE_BARRICADE", BARRICADE }, { rows.hovered() })
  end)

  it("shows debuffs on you and on your target beside a buff of the same icon, edged as debuffs", function()
    local rows, saved, elements = hud()
    local name = saved.addBuffRow()
    local bound = id.Sprite.AIF_MAGIC_STANDARD_ICONS_60
    saved.setInBuffRow(name, savedbuffrows.debuffEntry("player", bound), true)
    saved.setInBuffRow(name, savedbuffrows.debuffEntry("target", bound), true)
    saved.setInBuffRow(name, bound, true)
    local asked = {}
    local function model(kind)
      return function(sprite)
        asked[#asked + 1] = kind or "buff"
        return { sprite = sprite, kind = kind }
      end
    end
    local find = { shows = always, buff = model(nil), player = model("player"), target = model("target") }
    rows.update(find, true)
    assert.are.same({ "player", "target", "buff" }, asked)
    local rings = 0
    fake.find(function(c, d)
      if d.parent == elements[name].layer and d.width == 28 and d.rgb == tileborder.DEBUFF.colour and fake.shown(c) then
        rings = rings + 1
      end
      return false
    end)
    assert.are.equal(2, rings)
  end)

  it("shows only its running buffs, in its size and as bars when set, steady when unchanged", function()
    local rows, saved, elements = hud()
    local name = saved.addBuffRow()
    saved.setInBuffRow(name, 26466, true)
    saved.setInBuffRow(name, BARRICADE.sprite, true)
    rows.update(BUFFS, true)
    saved.setBuffRow(name, "size", 44)
    assert.is_true(rows.update(BUFFS, true))
    assert.are.same({ w = 44, h = 44 }, { w = elements[name].bounds.w, h = elements[name].bounds.h })
    fake.writes = 0
    rows.update(BUFFS, true)
    assert.are.equal(0, fake.writes)
    saved.setBuffTimer(name, "show", "bars")
    rows.update(BUFFS, true)
    assert.is_not_nil(fake.find(function(_, d)
      return d.content == "Barricade"
    end))
    -- With its module off, or itself, it shows nothing and takes no place in edit mode.
    rows.update(BUFFS, false)
    assert.is_false(elements[name].inUse)
    assert.is_nil(fake.find(function(_, d)
      return d.content == "Barricade"
    end))
    rows.update(BUFFS, true)
    saved.setBuffRow(name, "on", false)
    rows.update(BUFFS, true)
    assert.is_false(elements[name].inUse)
    assert.is_nil(fake.find(function(_, d)
      return d.content == "Barricade"
    end))
  end)
end)
