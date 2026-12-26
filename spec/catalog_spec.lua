local bossicons = require("src/data/bossicons")
local buffhomes = require("src/data/buffhomes")
local catalog = require("src/data/catalog")
local debuffs = require("src/data/debuffs")

-- The characters the Buffs page search shows of a row's line.
local LINE = 64

describe("catalog", function()
  it("names every search row and keeps its own line short enough to read whole", function()
    assert.is_true(#catalog.rows > 400)
    for _, row in ipairs(catalog.rows) do
      assert.is_true(row.name ~= "", row.struct)
      assert.is_true(row.info == nil or #row.info <= LINE and not row.info:find("\u{2014}"), row.name)
    end
  end)

  it("names every buff src/data/buffhomes files that shows as a sprite, which the client names badly", function()
    for _, buff in ipairs(buffhomes.LIST) do
      assert.is_true(buff.sprite < 0 or catalog.names[buff.sprite] ~= nil, buff.sprite)
    end
  end)

  it("names an icon a buff and a debuff share by what each is", function()
    local kinds, sprite = catalog.kinds, id.Sprite.AIF_MAGIC_LUNAR_ICONS_21
    assert.are.equal("Vengeance", kinds.buffs[sprite].name)
    assert.are.equal("Vengeance cooldown", kinds.player[sprite].name)
    assert.are.equal("Pulverised", kinds.target[id.Sprite.AIF_ATTRIB_STRENGTH_ICONS_1_11].name)
    assert.are.equal("Crystal Mask", kinds.buffs[id.Sprite.MAGIC_ICON_ANCIENT_MAGICKS_31].name)
    assert.are.equal("Toxic", catalog.structs.COMBATV2_DINO_SLAYER_TOXIC_EFFECT.name)
  end)

  it("calls a cooldown by the game's name for it, with cooldown after one a buff has too", function()
    local structs = catalog.structs
    assert.are.equal("Enhanced Excalibur", structs.COMBATV2_EXCALIBUR_ACTIVE.name)
    assert.are.equal("Power of Darkness", structs.COMBATV2_STAFF_OF_DARKNESS.name)
    assert.are.equal("Power of Darkness cooldown", structs.COMBATV2_ABILITY_WEAPON_POWER_OF_DARKNESS_COOLDOWN.name)
    local buffs = {}
    for _, row in ipairs(catalog.rows) do
      buffs[row.name] = buffs[row.name] or row.kind == "buff"
    end
    for _, row in ipairs(catalog.rows) do
      assert.is_true(row.source ~= "Cooldowns" or not buffs[row.name], row.name)
    end
  end)

  it("tells the effects of Zamorak's runes apart where two share an icon", function()
    local structs, rune = catalog.structs, "COMBATV2_EGWD_ZAMORAK_BOSS_BUFF_RUNE_"
    assert.are.equal("Haste", structs[rune .. "HASTE"].name)
    assert.are.equal("Balance of Power", structs[rune .. "BALANCE_OF_POWER"].name)
    assert.are.equal("Guardian's Triumph", structs[rune .. "GUARDIANS_TRIUMPH"].name)
    assert.are.equal("Guardian's Triumph cooldown", structs[rune .. "GUARDIANS_TRIUMPH_COOLDOWN"].name)
  end)

  it("names the combat effects the game only describes, by one name on the bars and on the boss frame", function()
    local structs = catalog.structs
    assert.are.equal("Zamorak healer", structs.COMBATV2_EGWD_ZAMORAK_BOSS_BUFF_HEX_HEALER.name)
    assert.are.equal("Zamorak shielder", structs.COMBATV2_EGWD_ZAMORAK_BOSS_BUFF_HEX_SHIELDER.name)
    assert.are.equal("Acid pool", structs.COMBATV2_BOSS_BUFF_SB_ACID.name)
    assert.are.equal("Acid pool", bossicons.NAMES[id.Sprite.AIF_CLAN_AVATAR_BUFF_ICONS_9].name)
  end)

  it("lists one row for an icon effects of one kind share under near names", function()
    local named = {}
    for _, row in ipairs(catalog.rows) do
      local key = row.kind .. row.sprite .. row.source
      for _, other in ipairs(named[key] or {}) do
        local a, b = row.name:lower(), other:lower()
        assert.is_false(a:find(b, 1, true) == 1 or b:find(a, 1, true) == 1, row.name .. " and " .. other)
      end
      named[key] = named[key] or {}
      table.insert(named[key], row.name)
    end
  end)

  it("says a target debuff comes from the kinds of spells src/data/debuffs times it by", function()
    local kinds = {}
    for _, debuff in ipairs(debuffs) do
      for cause in pairs(debuff.causes or {}) do
        kinds[debuff.sprite] = (kinds[debuff.sprite] or "") .. cause .. ","
      end
    end
    for _, row in ipairs(catalog.rows) do
      local spells = row.kind == "target" and kinds[row.sprite] and row.cause:match("^%a+, (.*) spells$")
      for kind in (spells or ""):gmatch("%u%a+") do
        assert.is_truthy(kinds[row.sprite]:find(kind .. " %a+,"), row.name .. " from " .. kind)
      end
    end
  end)
end)
