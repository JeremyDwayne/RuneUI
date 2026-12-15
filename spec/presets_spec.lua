local cooldowns = require("src/cooldowns")
local presets = require("src/presets")

describe("presets", function()
  it("fills each style with abilities of that style, once each, in rows of six at most", function()
    for style, lists in pairs(presets.STYLES) do
      local seen = {}
      for name, keys in pairs(lists) do
        assert.is_true(#keys <= 6, style .. " " .. name)
        for _, key in ipairs(keys) do
          assert.are.equal(style, cooldowns.styleOf(key), key)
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
