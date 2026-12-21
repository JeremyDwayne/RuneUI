local fakeStore = require("spec/support/fake_store")
local modules = require("src/modules")
local profiles = require("src/profiles")
local profilestring = require("src/profilestring")
local settings = require("src/settings")
local templates = require("src/templates")

-- The settings of a profile written from the template named name, loaded as the game loads them.
local function loaded(name)
  local store = fakeStore()
  for _, template in ipairs(templates.LIST) do
    if template.name == name then
      templates.write(store, template)
    end
  end
  return settings.load(store), store
end

local ENDGAME =
  { "overload", "prayerRenewal", "weaponPoison", "antifire", "antisanguine", "antipoison", "aura", "familiar" }

describe("templates", function()
  it("keeps up the upkeep families in Endgame and the combat potions too in Leveling, with a target", function()
    local defaults = settings.load(fakeStore())
    local endgame = loaded("Endgame")
    assert.are.same({ families = ENDGAME, always = false }, endgame.missingBuffs())
    assert.are.same(defaults.appearance(), endgame.appearance())
    assert.are.same(defaults.bars(), endgame.bars())
    local leveling = loaded("Leveling").missingBuffs()
    assert.are.same({ "combat", false }, { leveling.families[#leveling.families], leveling.always })
    assert.are.equal(#ENDGAME + 7, #leveling.families)
  end)

  it("makes a Defensives buff group of the damage reduction abilities above the combat buffs in Endgame", function()
    for _, name in ipairs({ "Endgame", "Leveling" }) do
      local s = loaded(name)
      local group = s.buffGroup(s.buffGroupNames()[1])
      assert.are.same({ "Defensives", 36 }, { group.title, group.size }, name)
      assert.are.same({
        "DEFENCE_RESONANCE",
        "DEFENCE_REFLECT",
        "DEFENCE_BARRICADE",
        "DEFENCE_DEVOTION",
        "DEFENCE_DIVERT",
        "DEFENCE_ANTICIPATION",
        "MAGIC_DISRUPTION_SHIELD",
        "NECROMANCY_DARKNESS",
      }, group.sprites, name)
      local anchor = s.anchors()[group.name]
      assert.are.same({ "combatBuffs", "top", "center" }, { anchor.target, anchor.side, anchor.align }, name)
    end
    assert.are.same({}, loaded("Skilling").buffGroupNames())
  end)

  it("hides the combat HUD in Skilling, keeping the player and familiar, and keeps up skilling boosts", function()
    local defaults = settings.load(fakeStore())
    local s = loaded("Skilling")
    local missing = s.missingBuffs()
    assert.are.same(
      { { "porter", "aura", "juju", "perfectPlus", "familiar" }, true },
      { missing.families, missing.always }
    )
    local on = {}
    for name, bar in pairs(s.bars()) do
      on[name] = bar.on or nil
    end
    assert.are.same({ familiarLife = true, familiarPoints = true }, on)
    local state = modules.state(s, {})
    local off = {}
    for _, module in ipairs(modules.LIST) do
      off[#off + 1] = not state[module.id] and module.id or nil
    end
    assert.are.same({
      "playerFrame",
      "targetFrame",
      "cooldownBars",
      "castBar",
      "ammo",
      "playerDebuffs",
      "targetDebuffs",
      "meter",
    }, off)
    local look = s.appearance()
    for _, id in ipairs({ "playerFrame", "targetFrame", "cooldownBars", "playerDebuffs", "targetDebuffs" }) do
      look[id] = true
    end
    assert.are.same(defaults.appearance(), look)
  end)

  it("keeps each Skilling bar as it starts, so turning the cooldown bars on shows the defaults", function()
    local defaults = settings.load(fakeStore())
    local s = loaded("Skilling")
    assert.are.same(defaults.groupNames(), s.groupNames())
    for _, name in ipairs(defaults.groupNames()) do
      assert.are.same(defaults.group(name), s.group(name))
    end
  end)

  it("exports each template within a text field's length", function()
    for _, template in ipairs(templates.LIST) do
      local _, store = loaded(template.name)
      local text = profiles.load(store).export(profiles.DEFAULT)
      assert.is_true(text ~= nil and #text <= profilestring.MAX, template.name)
    end
  end)
end)

describe("templates.install", function()
  it("gives a new install the three templates with Endgame in use", function()
    local store = fakeStore()
    assert.is_true(templates.install(store))
    local s = settings.load(store)
    local list = s.profiles()
    local names = {}
    for i, entry in ipairs(list.list()) do
      names[i] = entry.name
    end
    assert.are.same({ "Endgame", "Leveling", "Skilling" }, names)
    assert.are.same({ profiles.DEFAULT, ENDGAME }, { list.active(), s.missingBuffs().families })
    s.useProfile(list.list()[3].id)
    assert.is_true(s.missingBuffs().always)
    assert.is_false(templates.install(store))
  end)

  it("leaves an install that has loaded before as it is", function()
    for _, data in ipairs({ { upgraded = { version = 6 } }, { profiles = { active = 1 } } }) do
      local store = fakeStore(data)
      assert.is_false(templates.install(store))
      assert.are.equal(0, store.writes)
    end
  end)
end)
