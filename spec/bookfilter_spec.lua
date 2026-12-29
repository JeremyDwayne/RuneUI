require("spec/support/globals")
_G.log = function() end
local gamepart = require("spec/support/gamepart")
local util = require("src/lib/util")
local component = gamepart.create

-- The struct params src/game/adapter reads a list with, each standing for itself.
local params = setmetatable({}, {
  __index = function(_, name)
    return name
  end,
})

local function struct(name, values)
  return {
    configName = name,
    HasParam = function(_, param)
      return values[param] ~= nil
    end,
    GetParamValue = function(_, param)
      return values[param]
    end,
  }
end
local function ability(name, level)
  return struct(name, {
    COMBATV2_ABILITY_NAME = name,
    COMBATV2_ABILITY_ICON = 1,
    COMBATV2_ABILITY_LEVEL_REQ = level,
  })
end

-- A spell that the game sorts as kind.
local function spell(name, kind)
  return struct(name, { COMBATV2_ABILITY_NAME = name, COMBATV2_ABILITY_ICON = 1, COMBATV2_TYPE_OF_SPELL = kind })
end

local lists = {
  COMBATV2_ABILITIES_MAGIC = {
    { 2, spell("SURGE", 5) },
    { 5, spell("ICE_RUSH", 0) },
    { 7, spell("HOME_TELEPORT", 4) },
    { 8, spell("VARROCK_TELEPORT", 1) },
    { 9, spell("LOW_ALCHEMY", 2) },
  },
  COMBATV2_ABILITIES_MELEE = {
    { 1, ability("DISMEMBER", 1) },
    { 2, ability("FURY", 1) },
    { 5, ability("ASSAULT", 3) },
    { 9, ability("SEVER", 9) },
  },
  COMBATV2_ABILITIES_DEFENCE = { { 2, ability("BASH", 1) } },
  COMBATV2_ABILITIES_CONSTITUTION = { { 2, ability("SIPHON", 1) } },
  COMBATV2_PRAYER_ORDER_BY_LEVEL = { { 0, ability("SMITE", 1) }, { 1, ability("PIETY", 70) } },
  COMBATV2_CURSE_ORDER_BY_LEVEL = { { 0, ability("SAP", 1) }, { 1, ability("TURMOIL", 95) } },
}
local enums = {}
for name, values in pairs(lists) do
  enums[name] = { values = values }
end
_G.config = { Param = params, Enum = enums, Struct = {} }
-- What each of the vars that say which page a window is turned to reads, 0 for one not here.
local vars
-- The loaded components by combined id, each layer's children under children, and how many times the client was asked
-- for one or for a var, with the set of the numbers it was asked for.
local parts, lookups, asked
_G.var = {
  VarPlayer = setmetatable({}, {
    __index = function(_, name)
      lookups = lookups + 1
      return { value = vars[name] or 0 }
    end,
  }),
}
local bookfilter = require("src/game/bookfilter")
local Component = id.Component

_G.ui = {
  Interfaces = {
    GetComponent = function(_, interfaceID, staticID, _, dynamicID)
      lookups = lookups + 1
      local layer = parts[interfaceID << 16 | staticID]
      if dynamicID == nil or layer == nil then
        return layer
      end
      asked[dynamicID] = true
      return layer.children[dynamicID]
    end,
  },
}

local OVERLAYS = { "SLOT_BORDER_LAYER", "COOLDOWN_LAYER" }

-- An ability book as the game has it: every icon and overlay numbered in ids made as the window loads, at the top left
-- corner. draw(shown, locked) draws it again, hiding all of them, then showing the icons and overlays numbered in shown
-- in one row, 34 apart, with a lock on locked. open(isOpen) opens or closes the window, which stays loaded, and close()
-- closes its interface.
local function book(name, ids)
  local base = component({})
  local function layer(called)
    local c = component({ children = {} }, base)
    parts[Component[name .. "__" .. called]] = c
    return c
  end
  local icons, layers = layer("ABILITIES_LAYER"), {}
  for i, overlay in ipairs(OVERLAYS) do
    layers[i] = layer(overlay)
  end
  layer("SCROLLING_LAYER")
  for _, index in ipairs(ids) do
    icons.children[index] = component({}, icons)
    for _, over in ipairs(layers) do
      over.children[index] = component({ alpha = 0.8 }, over)
    end
  end
  local b = { icons = icons.children, borders = layers[1].children, cooldowns = layers[2].children }
  function b.draw(shown, locked)
    for _, index in ipairs(ids) do
      icons.children[index].byGame(true)
      icons.children[index + 1000] = nil
      for _, over in ipairs(layers) do
        over.children[index].byGame(true)
      end
    end
    for i, index in ipairs(shown) do
      icons.children[index].byGame(false)
      icons.children[index]:SetPos(34 * (i - 1), 0)
      for _, over in ipairs(layers) do
        over.children[index]:SetPos(34 * (i - 1), 0)
        over.children[index].byGame(false)
      end
    end
    if locked ~= nil then
      icons.children[locked + 1000] = component({}, icons)
    end
    gamepart.writes = 0
  end
  function b.open(isOpen)
    base.byGame(not isOpen)
  end
  b.close = base.close
  -- How far across the icon numbered index is.
  function b.across(index)
    return icons.children[index].position.x
  end
  -- The numbers of the icons in sight.
  function b.seen()
    local seen = {}
    for _, index in ipairs(ids) do
      if icons.children[index].visibleGlobal then
        seen[#seen + 1] = index
      end
    end
    return seen
  end
  b.draw(ids)
  return b
end

local MELEE = { filterMelee = true }

-- What the player hides, as src/settings/savedbooks gives it, by struct names.
local function hashes(...)
  local hidden = {}
  for _, name in ipairs({ ... }) do
    hidden[util.hash(name)] = true
  end
  return hidden
end

describe("bookfilter", function()
  before_each(function()
    parts, lookups, asked, vars = {}, 0, {}, {}
  end)
  after_each(bookfilter.restore)

  it("hides what the player filters out in a book and its twin, and leaves the rest and other books alone", function()
    local window = book("TOPLEVEL_V2_WINDOW_ABILITY_BOOK_MELEE", { 2, 5, 9 })
    local twin = book("TOPLEVEL_V2_PARENT_SUBOVERLAY_ABILITY_BOOK_MELEE", { 2, 5, 9 })
    local defence = book("TOPLEVEL_V2_WINDOW_ABILITY_BOOK_DEFENCE", { 2 })
    window.draw({ 2, 5, 9 }, 5)
    twin.draw({ 2, 5, 9 })
    defence.draw({ 2 })
    bookfilter.apply(MELEE, hashes("FURY", "ASSAULT"))
    assert.are.same({ { 9 }, { 9 }, { 2 } }, { window.seen(), twin.seen(), defence.seen() })
    assert.is_true(window.icons[1005].hidden)
    assert.are.same({ 0, 0, 0.8 }, { window.borders[2].alpha, window.cooldowns[5].alpha, window.borders[9].alpha })
  end)

  it("puts every icon, lock and overlay back once the filter is off", function()
    local window = book("TOPLEVEL_V2_WINDOW_ABILITY_BOOK_MELEE", { 2, 5, 9 })
    local hidden = hashes("FURY", "ASSAULT")
    window.draw({ 2, 5, 9 }, 5)
    bookfilter.apply(MELEE, hidden)
    bookfilter.apply({}, hidden)
    assert.are.same({ 2, 5, 9 }, window.seen())
    assert.is_false(window.icons[1005].hidden)
    assert.are.same({ 0.8, 0.8 }, { window.borders[2].alpha, window.cooldowns[5].alpha })
  end)

  it("closes the gaps, again after the game draws the book anew, and opens them once the filter is off", function()
    local window = book("TOPLEVEL_V2_WINDOW_ABILITY_BOOK_MELEE", { 2, 5, 9 })
    local hidden = hashes("FURY", "ASSAULT")
    window.draw({ 2, 5, 9 })
    bookfilter.apply(MELEE, hidden)
    assert.are.same({ 0, 0 }, { window.across(9), window.borders[9].position.x })
    window.draw({ 2, 5, 9 })
    bookfilter.keep()
    assert.are.same({ 0, 0 }, { window.across(9), window.borders[9].position.x })
    bookfilter.apply(MELEE, hashes("FURY"))
    assert.are.same({ 0, 34 }, { window.across(5), window.across(9) })
    window.draw({ 5, 2, 9 })
    bookfilter.apply({}, hidden)
    assert.are.same({ 0, 34, 68 }, { window.across(5), window.across(2), window.across(9) })
  end)

  it("gives no place to an icon the game leaves out, which stays where it was last drawn", function()
    local window = book("TOPLEVEL_V2_WINDOW_ABILITY_BOOK_MELEE", { 1, 2, 5, 9 })
    window.draw({ 2, 5, 9 })
    bookfilter.apply(MELEE, hashes("FURY"))
    assert.are.same({ 0, 34 }, { window.across(5), window.across(9) })
    window.draw({ 2, 9 })
    bookfilter.keep()
    assert.are.same({ { 9 }, 0 }, { window.seen(), window.across(9) })
  end)

  it("keeps a closed book as it is, and closes the gaps of one drawn again meanwhile as it opens", function()
    local window = book("TOPLEVEL_V2_WINDOW_ABILITY_BOOK_MELEE", { 2, 5, 9 })
    local hidden = hashes("FURY")
    bookfilter.apply(MELEE, hidden)
    bookfilter.apply(MELEE, hidden)
    window.open(false)
    gamepart.writes, lookups = 0, 0
    bookfilter.keep()
    assert.are.equal(1, lookups)
    bookfilter.apply(MELEE, hidden)
    assert.are.equal(0, gamepart.writes)
    window.open(true)
    bookfilter.keep()
    assert.are.same({ 0, 34 }, { window.across(5), window.across(9) })
    window.open(false)
    window.draw({ 2, 5, 9 })
    window.open(true)
    bookfilter.keep()
    assert.are.same({ { 5, 9 }, 0, 34 }, { window.seen(), window.across(5), window.across(9) })
  end)

  it(
    "shows one the filter hid again when the game does, also when the game had left it out as the filter went off",
    function()
      local window = book("TOPLEVEL_V2_WINDOW_ABILITY_BOOK_MELEE", { 2, 5, 9 })
      local hidden = hashes("FURY")
      window.draw({ 2, 5, 9 })
      bookfilter.apply(MELEE, hidden)
      window.draw({ 5, 9 })
      bookfilter.keep()
      bookfilter.apply({}, hidden)
      window.draw({ 2, 5, 9 })
      assert.are.same({ 2, 5, 9 }, window.seen())
    end
  )

  it("looks through no icons of a book whose interface the game has closed, which still reads as shown", function()
    book("TOPLEVEL_V2_WINDOW_ABILITY_BOOK_MELEE", { 2, 5, 9 }).close()
    bookfilter.apply(MELEE, hashes("FURY"))
    assert.are.same({}, asked)
  end)

  it("never shows an icon the game has hidden since", function()
    local window = book("TOPLEVEL_V2_WINDOW_ABILITY_BOOK_MELEE", { 2, 5, 9 })
    window.draw({ 2, 5, 9 })
    bookfilter.apply(MELEE, hashes("FURY", "ASSAULT"))
    window.draw({ 5, 9 })
    bookfilter.keep()
    assert.are.same({ 9 }, window.seen())
    bookfilter.restore()
    assert.are.same({ 5, 9 }, window.seen())
    assert.are.equal(0.8, window.borders[2].alpha)
  end)

  it("hides them again on the next frame after the game draws the book anew, and writes nothing between", function()
    local window = book("TOPLEVEL_V2_WINDOW_ABILITY_BOOK_MELEE", { 2, 5, 9 })
    window.draw({ 5, 9 })
    local hidden = hashes("FURY", "ASSAULT")
    bookfilter.apply(MELEE, hidden)
    for _, shown in ipairs({ { 2, 5, 9 }, { 2, 9 }, { 5, 9 } }) do
      window.draw(shown)
      bookfilter.keep()
      assert.are.same({ 9 }, window.seen())
      -- The tick after looks through it once more.
      bookfilter.apply(MELEE, hidden)
      gamepart.writes, lookups = 0, 0
      bookfilter.keep()
      bookfilter.apply(MELEE, hidden)
      assert.are.equal(0, gamepart.writes)
    end
    -- The window, one icon and its border, and the ribbon's window, which is not loaded.
    assert.are.equal(4, lookups)
  end)

  it(
    "looks at a book with nothing hidden in it on the frames after a click, which can turn it to another tab",
    function()
      local window = book("TOPLEVEL_V2_WINDOW_ABILITY_BOOK_MELEE", { 2, 5, 9 })
      window.draw({ 9 })
      bookfilter.apply(MELEE, hashes("FURY"))
      window.draw({ 2, 9 })
      bookfilter.watch()
      bookfilter.keep()
      assert.are.same({ 9 }, window.seen())
      bookfilter.keep()
      bookfilter.keep()
      window.draw({ 9 })
      bookfilter.keep()
      lookups = 0
      bookfilter.keep()
      assert.are.equal(0, lookups)
    end
  )

  it("follows the window that shows either defensive book", function()
    local window = book("TOPLEVEL_V2_WINDOW_ABILITY_BOOK_DEFCON", { 2 })
    local on, hidden = { filterConstitution = true }, hashes("SIPHON")
    window.draw({ 2 })
    bookfilter.apply(on, hidden)
    assert.are.same({ 2 }, window.seen())
    vars.ABILITY_BOOK_WINDOW_DEFCON_CATEGORY = 1
    window.draw({ 2 })
    bookfilter.apply(on, hidden)
    assert.are.same({}, window.seen())
    vars.ABILITY_BOOK_WINDOW_DEFCON_CATEGORY = 0
    window.draw({ 2 })
    bookfilter.keep()
    assert.are.same({ { 2 }, 0.8 }, { window.seen(), window.borders[2].alpha })
  end)

  it("filters each page of a book by a switch of its own, also in legacy combat, which has no abilities", function()
    local window = book("TOPLEVEL_V2_WINDOW_ABILITY_BOOK_MAGIC", { 2, 5, 7, 8, 9 })
    local hidden = hashes("SURGE", "ICE_RUSH", "HOME_TELEPORT", "LOW_ALCHEMY")
    -- What shows once the game has turned the window to the page numbered category, which holds shown.
    local function turn(category, shown)
      vars.ABILITY_BOOK_WINDOW_MAGIC_CATEGORY = category
      window.draw(shown)
      bookfilter.watch()
      bookfilter.keep()
      return window.seen()
    end
    bookfilter.apply({ filterMagicTeleports = true }, hidden)
    assert.are.same(
      { { 2 }, { 5 }, { 8 }, { 9 } },
      { turn(0, { 2 }), turn(1, { 5 }), turn(2, { 7, 8 }), turn(3, { 9 }) }
    )
    assert.are.equal(0, window.across(9))
    assert.are.same({ true, nil }, { asked[7], asked[2] })
    vars.TOPLEVEL_V2_LEGACY_COMBAT = 1
    assert.are.same({ { 5 }, { 8 }, { 9 } }, { turn(0, { 5 }), turn(1, { 7, 8 }), turn(2, { 9 }) })
    bookfilter.apply({ filterMagicCombat = true, filterMagicSkilling = true }, hidden)
    assert.are.same({ {}, { 7, 8 }, {} }, { turn(0, { 5 }), turn(1, { 7, 8 }), turn(2, { 9 }) })
  end)

  it("tells which page a window is turned to, and reads nothing while no page has its filter on", function()
    local window = Component.TOPLEVEL_V2_WINDOW_ABILITY_BOOK_NECROMANCY__ABILITIES_LAYER >> 16
    vars.ABILITY_BOOK_WINDOW_NECROMANCY_CATEGORY = 1
    assert.are.equal("incantations", bookfilter.page(window).id)
    assert.is_nil(bookfilter.page(1))
    bookfilter.apply({}, hashes("FURY"))
    lookups = 0
    bookfilter.apply({}, hashes("FURY"))
    bookfilter.keep()
    assert.are.equal(0, lookups)
  end)

  it("hides prayers and curses, which the game makes anew each time it draws them", function()
    local icons, glows = component({ children = {} }), component({ children = {} })
    parts[Component.TOPLEVEL_V2_PRAYER__PRAYER_BUTTONS], parts[Component.TOPLEVEL_V2_PRAYER__GLOW] = icons, glows
    local function draw(hiddenByGame)
      for index = 0, 1 do
        icons.children[index] = component({}, icons, 34 * index)
        icons.children[index].byGame(index == hiddenByGame)
        glows.children[index] = component({ alpha = 1 }, glows)
      end
    end
    local function seen()
      return { icons.children[0].visibleGlobal, icons.children[1].visibleGlobal }
    end
    local on, hidden = { filterPrayers = true, filterCurses = true }, hashes("PIETY", "SAP", "TURMOIL")
    draw()
    bookfilter.apply(on, hidden)
    assert.are.same({ { true, false }, 0 }, { seen(), glows.children[1].alpha })
    draw(0)
    bookfilter.keep()
    assert.are.same({ false, false }, seen())
    vars.PRAYER_MODE = 1
    draw(0)
    bookfilter.keep()
    assert.are.same({ false, false }, seen())
    bookfilter.restore()
    assert.are.same({ { false, true }, 1 }, { seen(), glows.children[1].alpha })
  end)
end)
