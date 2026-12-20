local hudshot = require("spec/support/hudshot")
local record = require("spec/support/hudrecord")

describe("the HUD from an earlier save", function()
  for name, data in pairs(hudshot.FIXTURES) do
    it("places every element and draws every label as before label settings, for " .. name, function()
      local shot = hudshot.take(data, hudshot.MEMBERS[name])
      for element, expected in pairs(record[name]) do
        assert.are.same(expected, shot[element], element)
      end
    end)
  end
end)
