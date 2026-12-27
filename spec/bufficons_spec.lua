-- The icons of the buff and debuff bars in the options window: src/options/bufficons and src/options/hiddenlists, with
-- three buffs the player has met on Combat buffs.
local fake = require("spec/support/fake_ui")
local rig = require("spec/support/optionsrig")
local samples = require("spec/support/samples")
local savedbuffrows = require("src/settings/savedbuffrows")

describe("buff icons", function()
  local r, saved, room

  before_each(function()
    fake.reset()
    room = true
    r = rig.create({
      buffInfo = function(sprite)
        return { name = "Buff " .. sprite }
      end,
      room = function()
        return room
      end,
    })
    saved = r.saved
    for _, sprite in ipairs({ 101, 102, 103 }) do
      saved.setBuffCategory(sprite, "combat")
    end
    r.window.open("buffs")
    rig.frame()
  end)

  it("moves a buff to another bar from its Bar list, and shows the settings of the one it left", function()
    rig.drag(rig.icons()[2], 0, 0)
    assert.is_true(rig.shows("Buff 102", "Custom name"))
    rig.pick("Bar", "Upkeep buffs")
    assert.are.equal("upkeep", saved.buffCategories()["102"])
    assert.are.equal(2, #rig.icons())
    assert.is_true(rig.shows("All icons", "Icon size"))
  end)

  it("turns a buff's name on as one is typed, unless its bar shows as timer bars that name every buff", function()
    for _, mode in ipairs({ "bars", "icons" }) do
      saved.setBuffTimer("combatBuffs", "show", mode)
      r.window.open("buffs")
      rig.drag(rig.icons()[2], 0, 0)
      rig.type(mode == "bars" and "Buff 102" or "Boo", mode == "bars" and "Boo" or "Bah")
      local art = saved.buffIcon(102)
      assert.are.same({ mode == "bars" and "Boo" or "Bah", mode == "icons" }, { art.text, art.labels ~= nil })
    end
  end)

  it("hides a buff or debuff taken off its bar, which the Hidden tab lists and puts back", function()
    saved.setTracked("player", 201, true)
    rig.drag(rig.icons()[1], 0, 0)
    rig.press("Remove")
    rig.press("Debuffs")
    -- Those the player has met come after the ones RuneUI knows of.
    rig.drag(rig.icons()[#rig.icons()], 0, 0)
    rig.press("Remove")
    assert.are.same({ "hidden", false }, { saved.buffCategories()["101"], saved.tracked("player")["201"] })
    rig.press("Hidden")
    assert.is_true(rig.shows("Buff 101", "Buff 201"))
    rig.press("Show")
    rig.press("Show")
    assert.are.same({ "combat", true }, { saved.buffCategories()["101"], saved.tracked("player")["201"] })
    assert.is_true(rig.shows("None"))
  end)

  it("takes a hidden buff off the Hidden list, which keeps it off its bar", function()
    saved.setBuffCategory(101, "hidden")
    saved.setTracked("player", 201, false)
    rig.press("Hidden")
    rig.press("Remove")
    assert.are.same({ false, true }, { rig.shows("Buff 101"), rig.shows("Buff 201") })
    -- A debuff can only be shown again.
    assert.is_false(rig.shows("Remove"))
    rig.press("Buffs")
    assert.are.equal(2, #rig.icons())
  end)

  it("saves the order a buff is dropped in", function()
    local step = rig.icons()[2].x - rig.icons()[1].x
    rig.drag(rig.icons()[1], step + step // 2, 0)
    assert.are.same({ 102, 101, 103 }, saved.orders().buffs)
    rig.drag(rig.icons()[1], step, 0)
    assert.are.same({ 101, 102, 103 }, saved.orders().buffs)
  end)

  it("finds a buff on another bar, says which, and moves it", function()
    saved.setBuffCategory(102, "upkeep")
    rig.press("+")
    rig.type("Find by name", "buff 102")
    assert.is_true(rig.shows("In Upkeep buffs"))
    rig.press("Add")
    assert.are.equal("combat", saved.buffCategories()["102"])
    rig.press("Added")
    assert.are.equal("hidden", saved.buffCategories()["102"])
  end)

  it("fills a bar of the player's own with buffs, debuffs and abilities, each with the settings of its kind", function()
    rig.press("Combat buffs")
    rig.press("+ New bar")
    local name = saved.addedBuffRowNames()[1]
    rig.press("+")
    for _, typed in ipairs({ "buff 101", "vulnerability", "resonance" }) do
      rig.type("Find by name", typed)
      rig.press("Add")
    end
    rig.escape()
    local entries = saved.addedBuffRow(name).sprites
    local debuff = savedbuffrows.debuffOf(entries[2])
    assert.are.same({ 101, "target", "DEFENCE_RESONANCE" }, { entries[1], debuff, entries[3] })
    -- The buff stays on its own bar.
    assert.are.equal("combat", saved.buffCategories()["101"])
    local kept = {}
    for i, icon in ipairs(rig.icons()) do
      rig.drag(icon, 0, 0)
      kept[i] = rig.shows("Show when missing")
      rig.drag(icon, 0, 0)
    end
    assert.are.same({ true, false, true }, kept)
  end)

  it("adds nothing to one while the game has no room for its icon, and says so", function()
    local name = saved.addBuffRow()
    room = false
    r.window.open("buffs")
    rig.press("Combat buffs")
    rig.press("Buff bar 1")
    rig.press("+")
    rig.type("Find by name", "buff 101")
    rig.press("Add")
    assert.is_true(rig.shows("The game has no room for more icons"))
    assert.are.same({}, saved.addedBuffRow(name).sprites)
  end)

  -- The names on the Bar list of the icon whose settings show, and the one it is on.
  local function bars()
    local list = samples.onRow("Bar", function(c)
      return c.entries ~= nil
    end)[1]
    local names = {}
    for i, entry in ipairs(list.entries) do
      names[i] = entry.label
    end
    return names, fake.chosen(list)
  end

  it("moves a buff to a bar of the player's own from its Bar list, and from there to any other", function()
    local first, second = saved.addBuffRow(), saved.addBuffRow()
    saved.setBuffRow(second, "title", "Bossing")
    r.window.open("buffs")
    rig.drag(rig.icons()[2], 0, 0)
    local all = { "Combat buffs", "Upkeep buffs", "Buff bar 1", "Bossing", "Hidden" }
    assert.are.same({ all, "Combat buffs" }, { bars() })
    rig.pick("Bar", "Buff bar 1")
    assert.are.same({ { 102 }, "hidden" }, { saved.addedBuffRow(first).sprites, saved.buffCategories()["102"] })
    assert.are.equal(2, #rig.icons())
    -- It is on the HUD, so nothing on the Hidden tab.
    rig.press("Hidden")
    assert.is_false(rig.shows("Buff 102"))
    rig.press("Buffs")
    rig.press("Combat buffs")
    rig.press("Buff bar 1")
    rig.drag(rig.icons()[1], 0, 0)
    assert.are.same({ all, "Buff bar 1" }, { bars() })
    rig.pick("Bar", "Bossing")
    assert.are.same({ {}, { 102 } }, { saved.addedBuffRow(first).sprites, saved.addedBuffRow(second).sprites })
    rig.press("Buff bar 1")
    rig.press("Bossing")
    rig.drag(rig.icons()[1], 0, 0)
    rig.pick("Bar", "Upkeep buffs")
    assert.are.same({ {}, "upkeep" }, { saved.addedBuffRow(second).sprites, saved.buffCategories()["102"] })
  end)

  it("moves a debuff to a bar of the player's own and hides it from there", function()
    local name = saved.addBuffRow()
    saved.setTracked("player", 201, true)
    r.window.open("buffs")
    rig.press("Debuffs")
    rig.drag(rig.icons()[#rig.icons()], 0, 0)
    assert.are.same({ { "Player debuffs", "Buff bar 1", "Hidden" }, "Player debuffs" }, { bars() })
    rig.pick("Bar", "Buff bar 1")
    assert.are.same({ { "player:201" }, false }, { saved.addedBuffRow(name).sprites, saved.tracked("player")["201"] })
    rig.press("Buffs")
    rig.press("Combat buffs")
    rig.press("Buff bar 1")
    rig.drag(rig.icons()[1], 0, 0)
    rig.pick("Bar", "Hidden")
    assert.are.same({ {}, false }, { saved.addedBuffRow(name).sprites, saved.tracked("player")["201"] })
    rig.press("Hidden")
    assert.is_true(rig.shows("Buff 201"))
  end)

  it("leaves a buff on its bar, and says why, when the game has no room for it on the one picked", function()
    local name = saved.addBuffRow()
    room = false
    r.window.open("buffs")
    rig.drag(rig.icons()[2], 0, 0)
    rig.pick("Bar", "Buff bar 1")
    assert.are.same({ {}, "combat" }, { saved.addedBuffRow(name).sprites, saved.buffCategories()["102"] })
    assert.is_true(rig.shows("The game has no room for more icons"))
    assert.are.equal("Combat buffs", select(2, bars()))
    -- The bars the game has are built already.
    rig.pick("Bar", "Upkeep buffs")
    assert.are.equal("upkeep", saved.buffCategories()["102"])
  end)
end)
