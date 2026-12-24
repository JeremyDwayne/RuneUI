-- The icons of a bar over its settings: src/options/iconstrip, on the Major bar with magic in hand.
local fake = require("spec/support/fake_ui")
local rig = require("spec/support/optionsrig")
local samples = require("spec/support/samples")
local tileborder = require("src/settings/tileborder")

local ONE = "Changes show on every bar with this icon."
local HINT = "Drag to reorder. Click an icon to change it."

-- Whether c is inside the strip, clear of the buttons over the icons and the words under them.
local function isInside(c)
  return c.x >= 10 and c.x + c.width <= 988 and c.y >= 30 and c.y + c.height <= 82
end

-- How far the "+" is from where the next icon would go, and how much wider and taller it is than the others, by how
-- those are drawn.
local function addIsOff()
  local icons, add = rig.icons(), samples.label("+")
  local last, step = icons[#icons], icons[2].x - icons[1].x
  return { add.x - last.x - step, add.y - last.y, add.width - last.width, add.height - last.height }
end

describe("icon strip", function()
  local r, saved, before

  before_each(function()
    fake.reset()
    r = rig.create()
    saved = r.saved
    before = { table.unpack(saved.barAbilities("major", "magic")) }
    r.window.open("cooldowns")
    rig.frame()
  end)

  local function keys(from, to)
    return { table.unpack(saved.barAbilities("major", "magic"), from, to) }
  end

  it("moves an icon dropped between two others, and swaps it with one it is dropped on", function()
    local step = rig.icons()[2].x - rig.icons()[1].x
    rig.drag(rig.icons()[1], 2 * step + step // 2, 0)
    assert.are.same({ before[2], before[3], before[1] }, keys(1, 3))
    rig.drag(rig.icons()[1], 2 * step, 4)
    assert.are.same({ before[1], before[3], before[2] }, keys(1, 3))
    -- Let go off the strip, it stays where it was.
    rig.drag(rig.icons()[1], 2 * step, 200)
    assert.are.same({ before[1], before[3], before[2] }, keys(1, 3))
  end)

  it("shows the settings of the icon clicked, and the bar's on another click", function()
    assert.is_true(rig.shows(HINT, "Icon size"))
    rig.drag(rig.icons()[2], 0, 0)
    assert.are.same({ true, false }, { rig.shows(ONE, "Custom name"), rig.shows("Icon size") })
    rig.drag(rig.icons()[2], 0, 0)
    assert.is_true(rig.shows(HINT, "Icon size"))
  end)

  it("names the icon under the mouse", function()
    local icon = rig.icons()[2]
    fake.hook(icon, "ONMOUSEOVER")
    assert.is_true(rig.shows(r.deps.tracker.name(before[2])))
    fake.hook(icon, "ONMOUSELEAVE")
    assert.is_true(rig.shows(HINT))
  end)

  it("puts a dragged icon back on Esc, and writes nothing while one is held still", function()
    local icon = rig.icons()[1]
    local x, w = icon.x, icon.width
    rig.hold(icon, 80, 0)
    fake.writes = 0
    rig.frame()
    assert.are.equal(0, fake.writes)
    rig.escape()
    assert.are.same({ x, w, true }, { icon.x, icon.width, r.window.configuring() })
    fake.hook(icon, "ONRELEASE")
    assert.are.same(before, keys())
  end)

  it("shows what changed during a drag once the icon is let go", function()
    local icon = rig.icons()[1]
    rig.hold(icon, 80, 0)
    saved.removeAbility("major", "magic", before[3])
    -- The page draws again as the worn weapon changes style.
    r.deps.tracker.onVar("COMBATV2_MAINHAND_STYLE", nil, 8)
    r.window.checkPage()
    rig.frame()
    assert.are.equal(#before, #rig.icons())
    rig.escape()
    rig.frame()
    assert.are.equal(#before - 1, #rig.icons())
  end)

  it("draws many icons smaller and in two lines, each inside the strip", function()
    for i = 1, 60 do
      saved.addAbility("major", "magic", "MAGIC_K" .. i)
    end
    r.window.open("cooldowns")
    rig.frame()
    local icons, lines = rig.icons(), {}
    assert.are.equal(60 + #before, #icons)
    for _, icon in ipairs(icons) do
      lines[icon.y] = true
      assert.is_true(icon.width >= 20 and isInside(icon))
    end
    local count = 0
    for _ in pairs(lines) do
      count = count + 1
    end
    assert.are.equal(2, count)
  end)

  it("puts the + where the next icon or timer bar would go, as big as the others", function()
    assert.are.same({ 0, 0, 0, 0 }, addIsOff())
    saved.setCooldownBarTimer("major", "show", "bars")
    r.window.open("cooldowns")
    rig.frame()
    assert.are.same({ 0, 0, 0, 0 }, addIsOff())
  end)

  it("keeps every buff inside the strip with borders outside them", function()
    for i = 1, 30 do
      saved.setBuffCategory(300 + i, "combat")
    end
    saved.setBuffTimer("combatBuffs", "border", tileborder.new(0xffffff, 4, true, false))
    r.window.open("buffs")
    rig.frame()
    assert.are.equal(30, #rig.icons())
    for _, icon in ipairs(rig.icons()) do
      assert.is_true(isInside(icon))
    end
    assert.are.same({ 0, 0, 0, 0 }, addIsOff())
  end)

  it("draws the timer bars it has room to name, the one being set among them, and says how many it leaves", function()
    for i = 1, 20 do
      saved.addAbility("major", "magic", "MAGIC_K" .. i)
    end
    saved.setCooldownBarTimer("major", "show", "bars")
    local _, ctx = rig.open(r, "cooldowns")
    rig.frame()
    local bars, all = rig.icons(), keys()
    assert.are.equal(13, #bars)
    for _, bar in ipairs(bars) do
      assert.is_true(bar.width >= 130 and isInside(bar))
    end
    local hint = "Drag to reorder. Click a bar to change it. The list above has %d more."
    assert.is_true(rig.shows(hint:format(#all - 13)))
    -- The last is picked from the list, and shows after the twelve before it.
    ctx.pick(all[#all])
    rig.frame()
    assert.is_true(rig.shows(ONE))
    bars = rig.icons()
    assert.are.equal(13, #bars)
    rig.drag(bars[1], bars[2].x - bars[1].x, 0)
    assert.are.same({ all[#all - 11], all[#all - 12] }, { table.unpack(keys(), #all - 12, #all - 11) })
  end)
end)
