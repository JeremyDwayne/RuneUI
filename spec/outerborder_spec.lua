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
      assert.are.equal(OUTER.gilded, outerOf(name), name)
    end
    -- The group of stack bars has one for all of them.
    assert.are.same({ OUTER.gilded, nil }, { outerOf(bardefs.GROUP), outerOf(saved.groupedStacks()[1]) })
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
    assert.are.same({ OUTER.silver, nil }, { outerOf("major"), outerOf("rotation") })
  end)

  it("is saved with its colour and size, and one no version knows reads as the default", function()
    for _, border in ipairs({ OUTER.stone, tileborder.outer("stone", 8, 0x3b82f6) }) do
      saved.setAppearance("hudBorder", border)
      assert.are.equal(border, settings.load(store).appearance().hudBorder)
    end
    for stored, border in pairs({
      [{ outer = "stone" }] = OUTER.stone,
      [{ outer = "stone", size = 9, tint = "red" }] = OUTER.stone,
      [{ outer = "marble" }] = tileborder.HUD.rounded,
    }) do
      store.data.appearance.hudBorder = stored
      assert.are.equal(border, settings.load(store).appearance().hudBorder)
    end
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

  it("has a title bar or not by a frame's own setting before Global settings'", function()
    saved.setTheme("window")
    saved.setAppearance("bossTitle", "off")
    saved.setAppearance("playerTitle", "on")
    saved = settings.load(store)
    local found = {}
    for _, name in ipairs({ "boss", "meter", "player", "target" }) do
      found[#found + 1] = select(2, outerborder.ofFrame(saved.appearance(), name)) and name
    end
    assert.are.same({ "meter", "player" }, found)
  end)

  it("leaves out the title bar of a frame whose name is off or somewhere else", function()
    saved.setTheme("gilded")
    local function titled()
      return select(2, outerborder.ofFrame(saved.appearance(), "player")) ~= nil
    end
    assert.is_true(titled())
    saved.setElementLabel("playerName", "place", 2)
    assert.is_false(titled())
    saved.setElementLabel("playerName", "place", nil)
    saved.setElementLabel("playerName", "on", false)
    assert.is_false(titled())
  end)

  it("puts back the player's own look once a theme goes, but for what the player changed since", function()
    local function now()
      local appearance = saved.appearance()
      return { appearance.theme, appearance.hudBorder, appearance.titles, appearance.font }
    end
    saved.setAppearance("hudBorder", tileborder.new(0x3366ff, 2, false, false))
    saved.setAppearance("font", "verdana")
    local first = now()
    saved.setTheme("stone")
    assert.are.same({ "stone", OUTER.stone, "boss", "runescape" }, now())
    saved.setTheme("gilded")
    assert.are.same({ "gilded", OUTER.gilded, "all", "verdana" }, now())
    saved = settings.load(store)
    saved.setTheme("default")
    assert.are.same(first, now())
    -- Its border in another colour is still the theme's.
    saved.setTheme("stone")
    saved.setAppearance("hudBorder", tileborder.outer("stone", 6, 0xff0000))
    saved.setTheme("default")
    assert.are.same(first, now())
    saved.setTheme("stone")
    saved.setAppearance("hudBorder", tileborder.NONE)
    assert.are.same({ "stone", tileborder.NONE, "boss", "runescape" }, now())
    saved.setTheme("default")
    assert.are.same({ "default", tileborder.NONE, "none", "verdana" }, now())
  end)
end)
