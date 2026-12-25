local cooldowns = require("src/track/cooldowns")
local presets = require("src/data/presets")
local savedcooldownbars = require("src/settings/savedcooldownbars")

describe("presets", function()
  it(
    "fills each style's Rotation with nine of its abilities, melee's with eight, and Major with no more than a row",
    function()
      local shared = {
        AMMO_IN_USE = true,
        CONSTITUTION_SPECIAL_ATTACK = true,
        CONSTITUTION_ALCHEMICAL_HYDRIX_AMULET = true,
      }
      local rows = {}
      for _, bar in ipairs(savedcooldownbars.BUILT_IN) do
        rows[bar.name] = bar.perRow
      end
      for style, lists in pairs(presets.STYLES) do
        local seen = {}
        assert.are.equal(style == "melee" and 8 or 9, #lists.rotation, style)
        assert.is_true(#lists.rotation <= rows.rotation and #lists.major <= rows.major, style)
        for _, keys in pairs(lists) do
          for _, key in ipairs(keys) do
            assert.are.equal(not shared[key] and style or nil, cooldowns.styleOf(key), key)
            assert.is_nil(seen[key], key)
            seen[key] = true
          end
        end
      end
    end
  )

  it("starts Major with the ammo or spell in use for the two styles that have one", function()
    local first = {}
    for style, lists in pairs(presets.STYLES) do
      first[style] = lists.major[1] == "AMMO_IN_USE" or nil
    end
    assert.are.same({ magic = true, ranged = true }, first)
  end)

  it("holds Flurry and Hurricane as one tile on melee's Rotation, each still named for a bar of its own", function()
    local held = {}
    for _, key in ipairs(presets.STYLES.melee.rotation) do
      held[key] = true
    end
    assert.are.same({ true }, { held.MELEE_FLURRY_OR_HURRICANE, held.ATTACK_FLURRY, held.ATTACK_WHIRLWIND })
    for _, key in pairs(presets.BY_HANDS.MELEE_FLURRY_OR_HURRICANE) do
      assert.is_not_nil(presets.INFO[key], key)
    end
  end)

  it("gives every ability and form a name and an icon", function()
    for key, info in pairs(presets.INFO) do
      for _, form in ipairs(info.forms or { info }) do
        assert.are.equal("string", type(form.name), key)
        assert.are.equal("number", type(form.icon), key)
      end
    end
  end)
end)
