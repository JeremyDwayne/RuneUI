local hudshot = require("spec/support/hudshot")
local record = require("spec/support/hudrecord")

-- The buff and debuff rows' time in the sample, which draws large in the middle for every save.
local ROW_TIME = "10"
local ROWS = { combatBuffs = true, upkeepBuffs = true, playerDebuffs = true, targetDebuffs = true }

-- An element's record without a row's time.
local function kept(element, drawn)
  local labels = {}
  for _, label in ipairs(drawn.labels) do
    if not (ROWS[element] and label.content == ROW_TIME) then
      labels[#labels + 1] = label
    end
  end
  return { at = drawn.at, labels = labels }
end

describe("the HUD from an earlier save", function()
  for name, data in pairs(hudshot.FIXTURES) do
    it(
      "places every element and draws every label but the rows' times as before label settings, for " .. name,
      function()
        local shot = hudshot.take(data, hudshot.MEMBERS[name])
        for element, expected in pairs(record[name]) do
          assert.are.same(kept(element, expected), kept(element, shot[element]), element)
        end
      end
    )
  end
end)
