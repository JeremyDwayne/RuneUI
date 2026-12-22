local families = require("src/data/families")

local SALVE = -49039
local ANTIFIRE = 30093
local PRAYER_RENEWAL = 14695
local ANTIPOISON = 30094

describe("families", function()
  it("lists the icons seen on the buff bar in their families, and an elder overload salve in four", function()
    local function has(familyID, member)
      for _, each in ipairs(families.BY_ID[familyID].members) do
        if each == member then
          return true
        end
      end
      return false
    end
    assert.is_true(has("antifire", ANTIFIRE))
    assert.is_true(has("prayerRenewal", PRAYER_RENEWAL))
    assert.is_true(has("antipoison", ANTIPOISON))
    assert.are.same({ "overload", "prayerRenewal", "antifire", "antipoison" }, families.of(SALVE))
    assert.are.same({}, families.of(1))
  end)

  it("gives every family members, each a whole number, with no name the client lacks", function()
    for _, family in ipairs(families.LIST) do
      assert.is_true(#family.members > 0, family.id)
      for i, member in ipairs(family.members) do
        assert.are.equal("integer", math.type(member), family.id .. " " .. i)
      end
    end
  end)

  it("holds a family up while any one of its members is present", function()
    assert.is_true(families.up("antifire", { [SALVE] = {} }))
    assert.is_true(families.up("antifire", { [ANTIFIRE] = {} }))
    assert.is_false(families.up("antifire", { [ANTIPOISON] = {} }))
  end)
end)
