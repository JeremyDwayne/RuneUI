local auralists = require("src/auralists")
local fakeStore = require("spec/support/fake_store")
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

  it("hides the combat HUD in Skilling, keeping the player and familiar, and keeps up skilling boosts", function()
    local defaults = settings.load(fakeStore())
    local s = loaded("Skilling")
    local missing = s.missingBuffs()
    assert.are.same(
      { { "porter", "aura", "juju", "perfectPlus", "familiar" }, true },
      { missing.families, missing.always }
    )
    for _, name in ipairs(defaults.groupNames()) do
      assert.are.equal("never", s.group(name).rule.show, name)
    end
    local on = {}
    for name, bar in pairs(s.bars()) do
      on[name] = bar.on or nil
    end
    assert.are.same({ familiarLife = true, familiarPoints = true }, on)
    local look = s.appearance()
    assert.are.same({ false, false, false, 38 }, { look.playerFrame, look.targetFrame, look.meter, look.frameHeight })
    look.playerFrame, look.targetFrame = true, true
    assert.are.same(defaults.appearance(), look)
    for _, sprite in ipairs(auralists.TARGET_DEFAULTS) do
      assert.is_false(auralists.tracked("target", s.tracked("target"), sprite))
    end
    for _, sprite in ipairs(auralists.PLAYER_DEFAULTS) do
      assert.is_false(auralists.tracked("player", s.tracked("player"), sprite))
    end
    assert.is_false(s.ammo().icon.on or s.ammo().text.on)
  end)

  it("keeps each Skilling bar's abilities, so a bar shown again holds its defaults", function()
    local defaults = settings.load(fakeStore())
    local s = loaded("Skilling")
    assert.are.same(defaults.groupNames(), s.groupNames())
    for _, name in ipairs(defaults.groupNames()) do
      s.setGroup(name, "rule", defaults.group(name).rule)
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
