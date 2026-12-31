local bardefs = require("src/settings/bardefs")
local fakeStore = require("spec/support/fake_store")
local outerborder = require("src/settings/outerborder")
local settings = require("src/settings/settings")
local tileborder = require("src/settings/tileborder")

local OUTER = tileborder.OUTER

describe("outerborder", function()
  local store, saved
  before_each(function()
    store = fakeStore()
    saved = settings.load(store)
  end)

  local function outerOf(name)
    return (outerborder.ofElement(saved, name, "party"))
  end

  it("goes round every part with a plain border once Global settings has one", function()
    local parts = { "player", "target", "boss", "meter", "major", "upkeepBuffs", "castbar", "party", "ammoIcon" }
    for _, name in ipairs(parts) do
      assert.is_nil(outerOf(name), name)
    end
    saved.setAppearance("hudBorder", OUTER.gilded)
    for _, name in ipairs(parts) do
      assert.are.equal("gilded", outerOf(name), name)
    end
    -- The group of stack bars has one for all of them.
    assert.are.same({ "gilded", nil }, { outerOf(bardefs.GROUP), outerOf(saved.groupedStacks()[1]) })
  end)

  it("gives way to a border the player picked for a part, and is there for one part alone", function()
    saved.setAppearance("hudBorder", OUTER.gilded)
    for _, own in ipairs({ "game", tileborder.NONE, tileborder.new(0xff0000, 2, false, false) }) do
      saved.setAppearance("playerBorder", own)
      assert.is_nil(outerOf("player"))
    end
    saved.setAppearance("meterMatchWindows", true)
    assert.is_nil(outerOf("meter"))
    saved.setAppearance("hudBorder", nil)
    saved.setCooldownBar("major", "border", OUTER.silver)
    assert.are.same({ "silver", nil }, { outerOf("major"), outerOf("rotation") })
  end)

  it("is saved as itself, and one no version knows reads as the default", function()
    saved.setAppearance("hudBorder", OUTER.stone)
    assert.are.equal(OUTER.stone, settings.load(store).appearance().hudBorder)
    store.data.appearance.hudBorder = { outer = "marble" }
    assert.are.equal(tileborder.HUD.rounded, settings.load(store).appearance().hudBorder)
  end)

  it("holds names on title bars for the boss and the meter, or for every frame", function()
    saved.setAppearance("hudBorder", OUTER.window)
    local titled = { none = {}, boss = { "boss", "meter" }, all = { "boss", "meter", "player", "target" } }
    for titles, names in pairs(titled) do
      saved.setAppearance("titles", titles)
      local found = {}
      for _, name in ipairs({ "boss", "meter", "player", "target", "targetPlate" }) do
        found[#found + 1] = select(2, outerborder.ofFrame(saved.appearance(), name)) and name
      end
      assert.are.same(names, found, titles)
    end
  end)

  it("puts back what a theme set once another is picked, but not what the player changed since", function()
    local function now()
      local appearance = saved.appearance()
      return { outerborder.theme(appearance).id, appearance.hudBorder, appearance.titles, appearance.font }
    end
    local first = now()
    saved.setTheme("stone")
    assert.are.same({ "stone", OUTER.stone, "boss", "runescape" }, now())
    saved.setTheme("gilded")
    assert.are.same({ "gilded", OUTER.gilded, "all", "museo" }, now())
    saved.setTheme("default")
    assert.are.same(first, now())
    saved.setTheme("stone")
    saved.setAppearance("font", "noto")
    saved.setTheme("default")
    assert.are.same({ first[1], first[2], first[3], "noto" }, now())
  end)
end)
