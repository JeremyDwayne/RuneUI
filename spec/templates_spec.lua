local fakeStore = require("spec/support/fake_store")
local labels = require("src/labels")
local modules = require("src/modules")
local presets = require("src/presets")
local profiles = require("src/profiles")
local profilestring = require("src/profilestring")
local settings = require("src/settings")
local style = require("src/style")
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

local ENDGAME = { "overload" }

describe("templates", function()
  it("keeps up the upkeep families in Endgame and the combat potions too in Leveling, with a target", function()
    local defaults = settings.load(fakeStore())
    local endgame = loaded("Endgame")
    assert.are.same({ families = ENDGAME }, endgame.missingBuffs())
    local look = defaults.appearance()
    look.playerWidth, look.playerHeight, look.targetWidth, look.targetHeight = 220, 45, 220, 45
    look.combatBuffsIcon, look.font, look.plateFont = 32, "verdana", "verdana"
    assert.are.same(look, endgame.appearance())
    assert.are.same(defaults.bars(), endgame.bars())
    local leveling = loaded("Leveling").missingBuffs()
    assert.are.equal("combat", leveling.families[#leveling.families])
    assert.are.equal(#ENDGAME + 7, #leveling.families)
  end)

  it(
    "puts both special attacks on Endgame's Major bar in every style, and the vulnerability bomb on Utility",
    function()
      local s = loaded("Endgame")
      for _, combat in ipairs({ "magic", "ranged", "melee", "necromancy" }) do
        local keys = s.keys("major", combat)
        assert.are.same(
          { "CONSTITUTION_SPECIAL_ATTACK", "CONSTITUTION_ALCHEMICAL_HYDRIX_AMULET" },
          { keys[#keys - 1], keys[#keys] },
          combat
        )
        assert.is_true(#keys <= s.group("major").perRow, combat)
      end
      assert.are.same(
        { "ATTACK_BLADED_DIVE", "MAGIC_SURGE", "RANGED_ESCAPE", "ITEM_VULNERABILITY_BOMB" },
        s.keys("utility", nil)
      )
      assert.are.same(presets.UTILITY, loaded("Leveling").keys("utility", nil))
    end
  )

  it("writes every template in Verdana, its bars, party sizes, labels and nameplates too", function()
    for _, template in ipairs(templates.LIST) do
      local s = loaded(template.name)
      local look = style.look(s.appearance(), nil, s.bars(), s.partyTiers())
      local percent = look.bars.resource
      assert.are.same({
        "VERDANA_13PT_BOLD",
        "VERDANA_11PT_BOLD",
        "verdana",
        "verdana",
        "VERDANA_11PT_BOLD",
      }, {
        look.fonts.body,
        labels.font(percent.labels.value, look, "body", percent.family),
        look.party.duo.family,
        look.plates.family,
        style.plateFont(look.plates, 1),
      }, template.name)
    end
    assert.are.equal("museo", settings.load(fakeStore({ upgraded = { version = 8 } })).appearance().font)
  end)

  it("fills a duo and a party by columns and shows your own frame in every group size", function()
    for _, template in ipairs(templates.LIST) do
      local tiers = loaded(template.name).partyTiers()
      local shown = {}
      for id, tier in pairs(tiers) do
        shown[id] = tier.showSelf
      end
      assert.are.same({ "columns", "columns" }, { tiers.duo.fill, tiers.party.fill }, template.name)
      assert.are.same({ duo = true, party = true, large = true, raid = true }, shown, template.name)
    end
    local earlier = settings.load(fakeStore({ upgraded = { version = 8 } })).partyTiers()
    assert.are.same({ "rows", false }, { earlier.duo.fill, earlier.duo.showSelf })
  end)

  it(
    "starts every template with 220 by 45 frames, the global cooldown on adrenaline and the party grid free",
    function()
      for _, template in ipairs(templates.LIST) do
        local s = loaded(template.name)
        local look, anchors = s.appearance(), s.anchors()
        assert.are.same({ 220, 45, 220, 45 }, {
          look.playerWidth,
          look.playerHeight,
          look.targetWidth,
          look.targetHeight,
        }, template.name)
        assert.are.same({ 3, "resource", "top", "rotation" }, {
          s.bars().globalbar.height,
          anchors.globalbar.target,
          anchors.globalbar.side,
          anchors.resource.target,
        }, template.name)
        assert.are.same({ nil, s.positions().party }, { anchors.party, settings.load(fakeStore()).positions().party })
      end
    end
  )

  it("makes a Defensives buff group of the defensive abilities above the combat buffs in every template", function()
    for _, template in ipairs(templates.LIST) do
      local name = template.name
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
        "DEFENCE_FREEDOM",
        "DEFENCE_PREPARATION",
        "DEFENCE_HEROISM",
        "DEFENCE_NATURAL_INSTINCT",
        "MAGIC_DISRUPTION_SHIELD",
      }, group.sprites, name)
      local anchor = s.anchors()[group.name]
      assert.are.same({ "combatBuffs", "top", "center" }, { anchor.target, anchor.side, anchor.align }, name)
    end
  end)

  it("fills the Buffs page lists from the start, hiding what the cooldown icons, bars and Defensives show", function()
    local S, O = id.Sprite, id.Obj
    local function rows(name, sprites)
      local auras = loaded(name).auras()
      local out = {}
      for i, sprite in ipairs(sprites) do
        out[i] = auras[tostring(sprite)] or "none"
      end
      return out
    end
    local sprites = {
      S.BUFF_ICON_BALANCE_BY_FORCE,
      S.BUFF_ICON_ANCIENT_MAGICKS_INCITE_FEAR,
      S.BUFF_ICON_ANCIENT_MAGICKS_EXSANGUINATE,
      S.COMBAT_ABILITY_ICON_MAGIC_SOLAR_CHARGE,
      S.BUFF_ICON_MELEE_BLOODLUST,
      S.AIF_ATTRIB_DEFENCE_ICONS_1_3,
      S.AIF_ATTRIB_DEFENCE_ICONS_1_1,
      S.AIF_ATTRIB_DEFENCE_ICONS_1_12,
      -O._6DOSECOMBOELDEROVERLOAD,
      S.BUFF_ICON_NECROMANCY_DARKNESS,
      S.BUFF_ICON_SPELL_STANDARD_COMBAT_PENANCE,
      S.BUFF_ICON_ANCIENT_MAGICKS_VAMPYRISM,
      S.BUFF_ICON_SPELL_STANDARD_COMBAT_TEMPORAL_ANOMALY,
      S.COMBAT_ICON_BUFF_2,
    }
    -- Each sprite's row in Endgame. Leveling leaves out the endgame gear, and Skilling hides all but the familiar.
    local endgame = { "combat", "combat", "combat", "hidden", "hidden", "hidden", "hidden", "hidden" }
    for _ = 1, 6 do
      endgame[#endgame + 1] = "upkeep"
    end
    local leveling = { "none", table.unpack(endgame, 2) }
    local skilling = {}
    for i = 1, #sprites do
      skilling[i] = i == #sprites and "upkeep" or "hidden"
    end
    assert.are.same(endgame, rows("Endgame", sprites))
    -- Darkness and Vampyrism show on the buff bar under their buff icons, not their spellbook icons.
    local spellIcons = { S.SPELL_ICON_NECROMANCY_DARKNESS, S.SPELL_ANCIENT_MAGICKS_ICON_VAMPYRISM }
    assert.are.same({ "none", "none" }, rows("Endgame", spellIcons))
    assert.are.same(leveling, rows("Leveling", sprites))
    assert.are.same(skilling, rows("Skilling", sprites))
  end)

  it("hides the combat HUD in Skilling, keeping the player and familiar, and keeps up skilling boosts", function()
    local defaults = settings.load(fakeStore())
    local s = loaded("Skilling")
    local missing = s.missingBuffs()
    assert.are.same({ "porter", "juju", "perfectPlus", "familiar" }, missing.families)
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
    local sized = defaults.appearance()
    sized.playerWidth, sized.playerHeight, sized.targetWidth, sized.targetHeight = 220, 45, 220, 45
    sized.combatBuffsIcon, sized.font, sized.plateFont = 32, "verdana", "verdana"
    assert.are.same(sized, look)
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
    assert.are.equal("porter", s.missingBuffs().families[1])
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
