local buffstyle = require("src/buffstyle")
local showrules = require("src/showrules")

describe("buffstyle", function()
  it("gives a buff's combat style from its ability, else from a weapons rule of one style, else none", function()
    assert.are.same({ "magic", "melee", "defensive" }, {
      buffstyle.of(id.Sprite.COMBAT_ABILITY_ICON_MAGIC_SUNSHINE),
      buffstyle.of(id.Sprite.AIF_ATTRIB_STRENGTH_ICONS_1_9),
      buffstyle.of(id.Sprite.AIF_ATTRIB_DEFENCE_ICONS_1_3),
    })
    local antifire = 30093
    assert.is_nil(buffstyle.of(antifire, showrules.read(nil)))
    assert.are.equal("ranged", buffstyle.of(antifire, showrules.read({ styles = { ranged = true } })))
    assert.is_nil(buffstyle.of(antifire, showrules.read({ styles = { ranged = true, magic = true } })))
  end)
end)
