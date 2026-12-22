local iconsearch = require("src/options/iconsearch")

local ABILITIES = {
  { sprite = 1, name = "Sunshine" },
  {
    sprite = 2,
    name = "Concentrated Blast",
    forms = { { icon = 2, name = "x" }, { icon = 3, name = "Greater Conc" } },
  },
}
local BUFFS =
  { { sprite = 4, name = "Greater Sunshine", kind = "buff" }, { sprite = 5, name = "Sunken", kind = "target" } }

local function names(rows)
  local out = {}
  for i, row in ipairs(rows) do
    out[i] = row.name .. " " .. row.kind
  end
  return out
end

describe("iconsearch", function()
  it("lists abilities, their forms, buffs and items holding the query, those starting with it first", function()
    local asked = nil
    local items = {
      find = function(query)
        asked = query
        return { { id = 9, name = "Sunspear" } }
      end,
    }
    assert.are.same(
      { "Sunshine Ability", "Sunken Debuff", "Greater Sunshine Buff" },
      names(iconsearch.find("su", ABILITIES, BUFFS, items))
    )
    assert.is_nil(asked)
    local rows = iconsearch.find("sun", ABILITIES, BUFFS, items)
    assert.are.same({ "Sunspear", "Item", -9 }, { rows[3].name, rows[3].kind, rows[3].sprite })
    assert.are.same({ "Greater Conc Ability" }, names(iconsearch.find("greater c", ABILITIES, BUFFS)))
  end)

  it("finds what a nickname stands for", function()
    local query = nil
    iconsearch.find("eof", {}, {}, {
      find = function(q)
        query = q
        return {}
      end,
    })
    assert.are.equal("essence of finality", query)
  end)
end)
