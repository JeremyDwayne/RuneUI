local hudshot = require("spec/support/hudshot")
local record = require("spec/support/hudrecord")

-- The buff and debuff rows' time in the sample, which draws large in the middle for every save.
local ROW_TIME = "10"
local ROWS = { combatBuffs = true, upkeepBuffs = true, playerDebuffs = true, targetDebuffs = true }

-- What the sample's cooldown icons have a label for that moved up or down for what else its icon showed: the seconds of
-- the one that cools, and the counts of those with charges and stacks. Each now stays where its setting puts it.
local MOVED = { ["8"] = true, ["1"] = true, ["4"] = true }

-- An element's record without a row's time, or how far down a label that moved is, and with a centred label's middle in
-- place of its box, which can take more room now.
local function kept(element, drawn)
  local labels = {}
  for _, label in ipairs(drawn.labels) do
    if MOVED[label.content] then
      label.y = nil
    end
    if label.alignH == ui.AlignMode.CENTRE then
      label.x, label.w = label.x + label.w / 2, nil
    end
    if not (ROWS[element] and label.content == ROW_TIME) then
      labels[#labels + 1] = label
    end
  end
  return { at = drawn.at, labels = labels }
end

describe("the HUD from an earlier save", function()
  for name, data in pairs(hudshot.FIXTURES) do
    it("places every element, and every label but times and counts, as before label settings, for " .. name, function()
      local shot = hudshot.take(data, hudshot.MEMBERS[name])
      for element, expected in pairs(record[name]) do
        assert.are.same(kept(element, expected), kept(element, shot[element]), element)
      end
    end)
  end
end)
