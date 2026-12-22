local cooldowns = require("src/track/cooldowns")
local presets = require("src/data/presets")

describe("presets", function()
  it("fills each style's Rotation with nine of its abilities and Major with seven tiles, once each", function()
    local shared = {
      AMMO_IN_USE = true,
      CONSTITUTION_SPECIAL_ATTACK = true,
      CONSTITUTION_ALCHEMICAL_HYDRIX_AMULET = true,
    }
    for style, lists in pairs(presets.STYLES) do
      local seen = {}
      assert.are.same({ 9, 7 }, { #lists.rotation, #lists.major }, style)
      for _, keys in pairs(lists) do
        for _, key in ipairs(keys) do
          assert.are.equal(not shared[key] and style or nil, cooldowns.styleOf(key), key)
          assert.is_nil(seen[key], key)
          seen[key] = true
        end
      end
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
