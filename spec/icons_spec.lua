local icons = require("src/data/icons")

local NAMES = {
  [30098] = { name = "Bloated", struct = "COMBATV2_NECROMANCY_BLOAT" },
  [26104] = { name = "Stun Immune", struct = "COMBATV2_STUN_IMMUNITY" },
  [-52303] = { name = "Deathspore stacks", info = "Its stacks, then the free ability they earn" },
}
local SPRITES = { [14766] = "BUFF_ICON_INCITE_FEAR", [26104] = "COMBAT_ICON_BUFF_11" }
local INFOS = { COMBATV2_NECROMANCY_BLOAT = "Swollen." }
local STRUCTS = {
  SPRITE_FOCUS = "Sprite focus",
  WISE = "Wise - Grants you extra experience per rank.",
  DOUBLE_XP = "You are earning Double XP. All rules and caveats apply.",
  INCENSE = "Guam Incense:",
  JUJU = "Juju Mining Potion Active",
  STATIC = "<col=f91b1b>Static:<col=ffffff> Your damage taken is increased by the percentage shown.",
  PORTER = "Your sign of the porter is active, banking specific items, using a charge each time.",
  BLANK = "",
}
local ITEMS = { [29293] = "Sign of the porter VII", [49039] = "Elder overload salve (6)", [52303] = "", [53055] = "" }

-- The client lookups icons.index takes, counting description reads.
local described = 0
local client = {
  spriteName = function(sprite)
    return SPRITES[sprite]
  end,
  itemName = function(objID)
    return ITEMS[objID]
  end,
  describe = function(struct)
    described = described + 1
    return INFOS[struct]
  end,
  structName = function(struct)
    return STRUCTS[struct]
  end,
}

describe("icons.spriteLabel", function()
  it("drops the icon prefix and a leading combat style, and title cases the rest", function()
    assert.are.equal("Haunted", icons.spriteLabel("DEBUFF_ICON_NECROMANCY_HAUNTED"))
    assert.are.equal("Corruption Shot", icons.spriteLabel("COMBAT_ABILITY_ICON_RANGED_CORRUPTION_SHOT"))
    assert.are.equal("Adrenaline Reduced", icons.spriteLabel("DEBUFF_ICON_COMBAT_ADRENALINE_REDUCED"))
    assert.are.equal("Buff 11", icons.spriteLabel("COMBAT_ICON_BUFF_11"))
    assert.are.equal("Smoke Cloud", icons.spriteLabel("SPELL_ANCIENT_MAGICKS_ICON_SMOKE_CLOUD"))
    assert.is_nil(icons.spriteLabel("BUFF_ICON_MAGIC"))
  end)
end)

describe("icons.split", function()
  it("reads a non-breaking space tag as a space, so the name matches a typed search", function()
    assert.are.equal("Basic Attack", icons.split("Basic<nbsp>Attack"))
  end)

  it("splits a name of the form Name - text into the name and the text", function()
    assert.are.same({ "Drenched", "Each stack slows you." }, { icons.split("Drenched - Each stack slows you.") })
    assert.are.same({ "Delirium", "Poison grows - fast." }, { icons.split("Delirium - Poison grows - fast.") })
    assert.are.same(
      { "Flames of Zamorak", "Melts shields." },
      { icons.split("Flames of Zamorak<br><br>Melts shields.") }
    )
    assert.are.same({ "Warp Time", "Takes a snapshot of you." }, { icons.split("Warp Time: Takes a snapshot of you.") })
    assert.are.same({ "Imbue: Shadows" }, { icons.split("Imbue: Shadows") })
    assert.are.same({ "Blue stream", "Gaining adrenaline." }, { icons.split("Blue stream - gaining adrenaline.") })
    assert.are.same({ "Stun Immune" }, { icons.split("Stun Immune") })
    assert.are.same({ "Anti-poison" }, { icons.split("Anti-poison") })
  end)
end)

describe("icons.index", function()
  before_each(function()
    described = 0
  end)

  it("names a catalogued icon and reads its description from its struct once", function()
    local index = icons.index({ names = NAMES }, client)
    assert.are.same({ name = "Bloated", info = "Swollen." }, index.info(30098))
    assert.are.same({ name = "Stun Immune" }, index.info(26104))
    index.info(30098)
    assert.are.equal(2, described)
  end)

  it("says what a catalogued icon counts, where that is not stacks", function()
    local porter = { name = "Sign of the porter", unit = "charges" }
    assert.are.same(porter, icons.index({ names = { [-29293] = porter } }, client).info(-29293))
  end)

  it("labels an icon the catalog lacks from its sprite name, or names nothing", function()
    local index = icons.index({ names = NAMES }, client)
    assert.are.same({ name = "Incite Fear" }, index.info(14766))
    assert.are.same({}, index.info(99999))
    assert.are.equal(0, described)
  end)

  it("names an item icon from its item without its dose", function()
    local index = icons.index({ names = NAMES }, client)
    assert.are.same({ name = "Elder overload salve" }, index.info(-49039))
    assert.are.same({}, index.info(-1))
  end)

  it("names an item icon the game leaves blank by RuneUI's own name, or nothing", function()
    local index = icons.index({ names = NAMES }, client)
    assert.are.same(
      { name = "Deathspore stacks", info = "Its stacks, then the free ability they earn" },
      index.info(-52303)
    )
    assert.are.same({}, index.info(-53055))
  end)

  it("names an icon by the kind that shows it, and by any name it has for a kind with none", function()
    local buff, debuff = { name = "Vengeance" }, { name = "Vengeance cooldown" }
    local catalog = {
      names = { [1] = buff, [2] = debuff },
      kinds = { buffs = { [1] = buff }, player = { [1] = debuff } },
    }
    local index = icons.index(catalog, client, function() end)
    assert.are.equal("Vengeance", index.info(1, "buffs").name)
    assert.are.equal("Vengeance cooldown", index.info(1, "player").name)
    assert.are.equal("Vengeance cooldown", index.info(2, "buffs").name)
  end)

  it("names an icon by the effect the game shows it for, in the catalog's words where it has that effect", function()
    local effects = {}
    local catalog = {
      names = NAMES,
      kinds = { buffs = { [30098] = NAMES[30098] } },
      structs = { TOXIC = { name = "Toxic" } },
    }
    local index = icons.index(catalog, client, function(_, sprite)
      return effects[sprite]
    end)
    local function name(sprite)
      return index.info(sprite, "buffs").name
    end
    assert.are.equal("Incite Fear", name(14766))
    effects = { [14766] = "SPRITE_FOCUS", [26104] = "WISE", [5] = "DOUBLE_XP", [6] = "INCENSE" }
    assert.are.same(
      { "Sprite focus", "Wise", "You are earning Double XP", "Guam Incense" },
      { name(14766), name(26104), name(5), name(6) }
    )
    effects = { [14766] = "BLANK", [30098] = "WISE" }
    assert.are.same({ "Incite Fear", "Wise" }, { name(14766), name(30098) })
    effects[30098] = "PORTER"
    assert.are.equal("Bloated", name(30098))
    effects[30098] = "BLANK"
    assert.are.equal("Bloated", name(30098))
    effects[7], effects[8] = "JUJU", "STATIC"
    assert.are.same({ "Juju Mining Potion", "Static" }, { name(7), name(8) })
    effects[-49039] = "BLANK"
    assert.are.equal("Elder overload salve", name(-49039))
    effects[30098] = "TOXIC"
    assert.are.equal("Toxic", name(30098))
  end)

  it("gives an item its own name over a sentence, which it keeps for one with none", function()
    local index = icons.index({ names = {}, kinds = { buffs = {} }, structs = {} }, client, function()
      return "PORTER"
    end)
    assert.are.equal("Sign of the porter VII", index.info(-29293, "buffs").name)
    local sentence = "Your sign of the porter is active, banking specific items, using a charge each time"
    assert.are.equal(sentence, index.info(-52303, "buffs").name)
    assert.are.equal(sentence, index.info(8, "buffs").name)
  end)
end)
