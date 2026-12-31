-- The icons of a bar over its settings: src/options/iconstrip, on the Major bar with magic in hand.
local fake = require("spec/support/fake_ui")
local mouse = require("spec/support/mouse")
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
    r = rig.create({
      buffInfo = function()
        return { name = "Haunted" }
      end,
    })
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

  it("marks where a dragged icon would land, with a line between two or an outline round one, until then", function()
    local icons = rig.icons()
    local strip, step, size = fake.parentOf(icons[1]), icons[2].x - icons[1].x, icons[1].width
    -- What marks the landing, and how much is faint: the place the icon left and its picture by the mouse.
    local function marks()
      local lines = rig.all(function(c)
        return fake.parentOf(c) == strip and c.rgb == samples.windowRgb("accent") and c.content == nil
      end)
      local faint = rig.all(function(c)
        return fake.parentOf(c) == strip and c.alpha == 0.7
      end)
      return lines, #faint
    end
    rig.hold(icons[1], 2 * step + step // 2, 0)
    local lines, faint = marks()
    assert.are.same({ 1, 2, icons[4].x - 2, size + 8 }, { #lines, faint, lines[1].x, lines[1].height })
    local third = fake.place(icons[3])
    mouse.to(third.x + size // 2, third.y + size // 2)
    rig.frame()
    assert.are.same({ 4, icons[3].x - 2 }, { #marks(), marks()[1].x })
    mouse.up()
    rig.frame()
    assert.are.same({ {}, 0 }, { marks() })
  end)

  it("shows the settings of the icon clicked, and the bar's on another click", function()
    assert.is_true(rig.shows(HINT, "Icon size"))
    rig.drag(rig.icons()[2], 0, 0)
    assert.are.same({ true, false }, { rig.shows(ONE, "Custom name"), rig.shows("Icon size") })
    rig.drag(rig.icons()[2], 0, 0)
    assert.is_true(rig.shows(HINT, "Icon size"))
  end)

  it("draws no text over an icon, whatever its bar and it have on, and names each timer bar", function()
    -- The texts on the picture beside the "+" and the words under the icons, in reading order.
    local function texts(page, icon)
      local _, ctx = rig.open(r, page)
      ctx.pick(icon)
      rig.frame()
      local strip, out = fake.parentOf(samples.label("+")), {}
      for _, c in ipairs(fake.created) do
        if (c.content or "") ~= "" and c.content ~= "+" and fake.shown(c) and fake.under(c, strip) then
          out[#out + 1] = c.content
        end
      end
      return out
    end
    local ability, buff, own = before[2], 301, { on = true }
    saved.setBuffCategory(buff, "combat")
    for _, id in ipairs({ "seconds", "keybind", "count", "name", "buff" }) do
      saved.setCooldownBarLabel("major", id, "on", true)
      saved.setTileLabel(ability, id, own)
    end
    for _, id in ipairs({ "Time", "Stacks", "Name" }) do
      saved.setElementLabel("combatBuffs" .. id, "on", true)
      saved.setBuffIconLabel(buff, id, own)
    end
    assert.are.same({ {}, {} }, { texts("cooldowns", ability), texts("buffs", buff) })
    saved.setCooldownBarTimer("major", "show", "bars")
    saved.setBuffTimer("combatBuffs", "show", "bars")
    assert.are.same({ r.deps.tracker.name(ability), "24" }, { table.unpack(texts("cooldowns", ability), 3, 4) })
    assert.are.same({ "Haunted", "12" }, texts("buffs", buff))
  end)

  it("names the icon under the mouse", function()
    for i = 2, 3 do
      local at = fake.place(rig.icons()[i])
      mouse.to(at.x + 5, at.y + 5)
      assert.is_true(rig.shows(r.deps.tracker.name(before[i])))
    end
    mouse.to(5, 5)
    assert.is_true(rig.shows(HINT))
  end)

  it("puts a dragged icon back on Esc, and writes nothing while one is held still", function()
    rig.hold(rig.icons()[1], 80, 0)
    fake.writes = 0
    rig.frame()
    assert.are.equal(0, fake.writes)
    rig.escape()
    assert.is_true(r.window.configuring())
    mouse.up()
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

  it("keeps the + inside the strip however many icons are on it, a full line too", function()
    for i = #before + 1, 40 do
      saved.addAbility("major", "magic", "MAGIC_K" .. i)
      r.window.open("cooldowns")
      rig.frame()
      assert.is_true(isInside(samples.label("+")), i .. " icons")
    end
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

  it("keeps a bar of 130 buffs and its + inside the strip, more than the Skilling template puts on one", function()
    for i = 1, 130 do
      saved.setBuffCategory(300 + i, "combat")
    end
    r.window.open("buffs")
    rig.frame()
    assert.are.equal(130, #rig.icons())
    for _, icon in ipairs(rig.icons()) do
      assert.is_true(isInside(icon))
    end
    assert.is_true(isInside(samples.label("+")))
  end)

  it("draws many icons closer together than their bar does where they would not fit", function()
    for i = 1, 89 do
      saved.setBuffCategory(300 + i, "combat")
    end
    saved.setBuffTimer("combatBuffs", "iconGap", 20)
    r.window.open("buffs")
    rig.frame()
    assert.are.equal(89, #rig.icons())
    for _, icon in ipairs(rig.icons()) do
      assert.is_true(isInside(icon))
    end
    assert.is_true(isInside(samples.label("+")))
    assert.are.equal(20, saved.buffTimers("combatBuffs").iconGap)
  end)

  it("draws the icons a page of one column has room for, and says how many it leaves", function()
    for i = 1, 100 do
      saved.addAbility("major", "magic", "MAGIC_K" .. i)
    end
    saved.setWindowSize(1, 13)
    r.window.open("cooldowns")
    rig.frame()
    local icons = rig.icons()
    assert.is_true(rig.shows(("Drag to reorder. The list above has %d more."):format(#keys() - #icons)))
    -- Under the bar's lists and the line of buttons, and over the words.
    for _, icon in ipairs(icons) do
      assert.is_true(icon.x >= 10 and icon.x + icon.width <= 316 and icon.y >= 58 and icon.y + icon.height <= 110)
    end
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
