local id = require("src/data/gameids")
local ids = require("src/data/ids")
local slotrows = require("src/options/slotrows")

local SPECIAL_ICON = id.Sprite.AIF_ATTRIB_CONSTITUTION_ICONS_1_7
-- What src/track/abilitybook names, by name: two forms of one ability, a weapon's special under the icon the special
-- attack has, and the row that stands for Flurry or Hurricane under Hurricane's.
local NAMED = {
  { key = "WEAPON_BACKSTAB", name = "Bone dagger", sprite = SPECIAL_ICON, weapon = "Bone dagger", source = "Weapons" },
  { key = ids.FLURRY_HURRICANE_KEY, name = "Flurry or Hurricane", sprite = 8, source = "Melee" },
  { key = "MAGIC_SUNSHINE", name = "Greater Sunshine", sprite = 2, source = "Magic", findOnly = true },
  { key = "ATTACK_WHIRLWIND", name = "Hurricane", sprite = 8, source = "Melee" },
  { key = "PRAYER_PIETY", name = "Piety", sprite = 3, source = "Prayers" },
  { key = "MAGIC_SUNSHINE", name = "Sunshine", sprite = 1, source = "Magic" },
  { key = ids.SPECIAL_KEY, name = "Weapon Special Attack", sprite = SPECIAL_ICON, source = "Constitution" },
}
local RESTORE = { key = "ITEM_SUPER_RESTORE", name = "Super restore" }

local function described(rows, group)
  local out = {}
  for _, row in ipairs(rows) do
    if row.source == group then
      out[#out + 1] = ("%s %s %s %s"):format(row.key, row.name, row.sprite, row.subtitle)
    end
  end
  return out
end

describe("slotrows", function()
  local BARS = {
    { { icon = 2, keybind = "Q" }, { icon = 8 }, { icon = 99, keybind = "E" }, { icon = SPECIAL_ICON, keybind = "R" } },
    {},
    { { icon = -3024, keybind = "s-1", item = RESTORE }, { icon = 3 }, { icon = -3026, item = RESTORE }, { icon = 2 } },
  }

  it(
    "lists each bar's slots in order, under the names of what their icons stand for, and every bar's together",
    function()
      local rows, groups = slotrows.read(BARS, NAMED)
      assert.are.same({ slotrows.ALL, "Main bar", "Action bar 3" }, groups)
      assert.are.same({
        "MAGIC_SUNSHINE Greater Sunshine 2 Key Q",
        "ATTACK_WHIRLWIND Hurricane 8 nil",
        ("%s Weapon Special Attack %d Key R"):format(ids.SPECIAL_KEY, SPECIAL_ICON),
      }, described(rows, "Main bar"))
      -- A potion in two doses is one item, and an ability on two bars is there once, as on the first.
      assert.are.same({
        "MAGIC_SUNSHINE Greater Sunshine 2 Main bar, Key Q",
        "ATTACK_WHIRLWIND Hurricane 8 Main bar",
        ("%s Weapon Special Attack %d Main bar, Key R"):format(ids.SPECIAL_KEY, SPECIAL_ICON),
        "ITEM_SUPER_RESTORE Super restore -3024 Action bar 3, Key s-1",
        "PRAYER_PIETY Piety 3 Action bar 3",
      }, described(rows, slotrows.ALL))
      for i = 2, #rows do
        assert.is_true(rows[i - 1].order < rows[i].order)
      end
      -- A form only found by typing it shows without that once a bar holds it.
      assert.is_nil(rows[1].findOnly)
    end
  )

  it("gives the rows of each bar with how many of its slots hold something, as one it cannot name does", function()
    local _, _, held = slotrows.read(BARS, NAMED)
    assert.are.same({ 3, 4 }, { #held["Main bar"].rows, held["Main bar"].filled })
    assert.are.equal("PRAYER_PIETY", held["Action bar 3"].rows[2].key)
    assert.is_nil(held["Action bar 2"])
  end)

  it("has no group with nothing on any bar", function()
    assert.are.same({ {}, {}, {} }, { slotrows.read({ {}, {} }, NAMED) })
  end)
end)
