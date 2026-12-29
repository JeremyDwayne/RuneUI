-- The game's books of spells, prayers and abilities that RuneUI can filter, in the order the options list them. Each is
-- { id, label, pages }, and a page, one of the tabs along the top of the game's window or either kind of prayer, is
--
-- { id, label, noun,     noun is what the page holds, in words
--   book,                its book's id
--   field,               the src/settings/savedappearance field that turns its filter on
--   enum,                the game's own list that it is a part of
--   holds(entry),        whether an entry of src/game/adapter's bookEntries is on it, or nil where the list is no more
--                        than the page
--   spellbooks }         for spells, the spellbooks they come from, each { id, label }, whose id is the game's number
--                        for it
--
-- books.PAGES lists every page.
--
-- books.WINDOWS lists every window that shows one, { icons, overlays, scroller, pages, mode, legacy }: icons is the
-- layer of its icons and overlays the layers of what the game draws over each, all with an icon and its overlays at the
-- number its enum gives it, and scroller the layer that scrolls them. A window that turns to several pages has them in
-- order and mode, the varbit that says which it shows, from 0. The first is left out in legacy combat for one with
-- legacy.
--
-- books.BY_INTERFACE gives a window by its interface's id, and books.FILTER_BUTTONS is the set of the prayer windows'
-- own filter buttons, which open no menu, by combined id.
local id = require("src/data/gameids")

local MAGIC = "COMBATV2_ABILITIES_MAGIC"
local NECROMANCY = "COMBATV2_ABILITIES_NECROMANCY"

local ANCIENT = { id = 1, label = "Ancient Magicks" }
local STANDARD = { id = 0, label = "Standard spells" }
local LUNAR = { id = 2, label = "Lunar spells" }
local EVERY = { id = 3, label = "In every spellbook" }
local DUNGEONEERING = { id = 4, label = "Dungeoneering" }

-- What COMBATV2_TYPE_OF_SPELL and COMBATV2_SPELL_CLASSIFICATION read for an ability.
local MAGIC_ABILITY, NECROMANCY_ABILITY = 5, 11

local books = {
  {
    id = "magic",
    label = "Magic",
    pages = {
      {
        id = "abilities",
        label = "Abilities",
        noun = "abilities",
        field = "filterMagicAbilities",
        enum = MAGIC,
        holds = function(entry)
          return entry.kind == MAGIC_ABILITY
        end,
      },
      {
        id = "combat",
        label = "Combat spells",
        noun = "combat spells",
        field = "filterMagicCombat",
        enum = MAGIC,
        holds = function(entry)
          return entry.kind == 0
        end,
        spellbooks = { ANCIENT, STANDARD, LUNAR, EVERY },
      },
      {
        id = "teleports",
        label = "Teleports",
        noun = "teleports",
        field = "filterMagicTeleports",
        enum = MAGIC,
        -- The home teleport has a kind of its own.
        holds = function(entry)
          return entry.kind == 1 or entry.kind == 4
        end,
        spellbooks = { ANCIENT, STANDARD, LUNAR, EVERY, DUNGEONEERING },
      },
      {
        id = "skilling",
        label = "Skilling spells",
        noun = "skilling spells",
        field = "filterMagicSkilling",
        enum = MAGIC,
        holds = function(entry)
          return entry.kind == 2 or entry.kind == 3
        end,
        spellbooks = { ANCIENT, STANDARD, LUNAR, EVERY },
      },
    },
  },
  {
    id = "prayer",
    label = "Prayer",
    pages = {
      {
        id = "prayers",
        label = "Prayers",
        noun = "prayers",
        field = "filterPrayers",
        enum = "COMBATV2_PRAYER_ORDER_BY_LEVEL",
      },
      {
        id = "curses",
        label = "Curses",
        noun = "curses",
        field = "filterCurses",
        enum = "COMBATV2_CURSE_ORDER_BY_LEVEL",
      },
    },
  },
  {
    id = "melee",
    label = "Melee",
    pages = {
      { id = "melee", label = "Melee", noun = "abilities", field = "filterMelee", enum = "COMBATV2_ABILITIES_MELEE" },
    },
  },
  {
    id = "ranged",
    label = "Ranged",
    pages = {
      {
        id = "ranged",
        label = "Ranged",
        noun = "abilities",
        field = "filterRanged",
        enum = "COMBATV2_ABILITIES_RANGED",
      },
    },
  },
  {
    id = "necromancy",
    label = "Necromancy",
    pages = {
      {
        id = "abilities",
        label = "Abilities",
        noun = "abilities",
        field = "filterNecromancyAbilities",
        enum = NECROMANCY,
        holds = function(entry)
          return entry.classification == NECROMANCY_ABILITY
        end,
      },
      {
        id = "incantations",
        label = "Incantations",
        noun = "incantations",
        field = "filterIncantations",
        enum = NECROMANCY,
        holds = function(entry)
          return entry.classification ~= NECROMANCY_ABILITY
        end,
      },
    },
  },
  {
    id = "defensive",
    label = "Defensive",
    pages = {
      {
        id = "defence",
        label = "Defence",
        noun = "abilities",
        field = "filterDefence",
        enum = "COMBATV2_ABILITIES_DEFENCE",
      },
      {
        id = "constitution",
        label = "Constitution",
        noun = "abilities",
        field = "filterConstitution",
        enum = "COMBATV2_ABILITIES_CONSTITUTION",
      },
    },
  },
  PAGES = {},
  WINDOWS = {},
  BY_INTERFACE = {},
  FILTER_BUTTONS = {},
}
for _, book in ipairs(books) do
  for _, page in ipairs(book.pages) do
    page.book = book.id
    table.insert(books.PAGES, page)
  end
end

-- Adds a window whose interface is called name, unless the game lacks its icons. The first of overlays is the one the
-- game hides along with an icon it leaves out.
local function add(name, icons, overlays, scroller, pages, mode, legacy)
  local parts = id.Component
  local window = {
    icons = parts[name .. "__" .. icons],
    overlays = {},
    scroller = parts[name .. "__" .. scroller],
    pages = pages,
    mode = mode,
    legacy = legacy,
  }
  for _, layer in ipairs(overlays) do
    window.overlays[#window.overlays + 1] = parts[name .. "__" .. layer]
  end
  if window.icons ~= nil and window.scroller ~= nil and #window.overlays == #overlays then
    table.insert(books.WINDOWS, window)
    books.BY_INTERFACE[window.icons >> 16] = window
  end
end

-- The two of each window: its own, and the one the ribbon's Powers button opens. The flash that ends a cooldown has a
-- layer too, left out here as the game never puts it over an icon.
local function addBoth(name, pages, turns, legacy)
  for kind, start in pairs({
    WINDOW = "TOPLEVEL_V2_WINDOW_ABILITY_BOOK_",
    SUBOVERLAY = "TOPLEVEL_V2_PARENT_SUBOVERLAY_ABILITY_BOOK_",
  }) do
    local mode = turns and ("ABILITY_BOOK_%s_%s_CATEGORY"):format(kind, name) or nil
    add(
      start .. name,
      "ABILITIES_LAYER",
      { "SLOT_BORDER_LAYER", "COOLDOWN_LAYER" },
      "SCROLLING_LAYER",
      pages,
      mode,
      legacy
    )
  end
end

local magic, prayer, melee, ranged, necromancy, defensive = table.unpack(books)
addBoth("MAGIC", magic.pages, true, true)
addBoth("MAGIC_ABILITY", { magic.pages[1] })
addBoth("MAGIC_COMBAT", { magic.pages[2] })
addBoth("MAGIC_TELEPORT", { magic.pages[3] })
addBoth("MAGIC_SKILLING", { magic.pages[4] })
addBoth("MELEE", melee.pages)
addBoth("RANGED", ranged.pages)
addBoth("NECROMANCY", necromancy.pages, true)
addBoth("NECROMANCY_ABILITIES", { necromancy.pages[1] })
addBoth("NECROMANCY_SPELLS", { necromancy.pages[2] })
addBoth("DEFCON", defensive.pages, true)
addBoth("DEFENCE", { defensive.pages[1] })
addBoth("CONSTITUTION", { defensive.pages[2] })

for _, name in ipairs({ "TOPLEVEL_V2_PRAYER", "TOPLEVEL_V2_PARENT_SUBOVERLAY_PRAYER" }) do
  add(name, "PRAYER_BUTTONS", { "GLOW" }, "PRAYER_AND_GLOW_LAYER", prayer.pages, "PRAYER_MODE")
  local filter = id.Component[name .. "__PRAYER_FILTER_BUTTON_CLICK_ICON"]
  if filter ~= nil then
    books.FILTER_BUTTONS[filter] = true
  end
end

return books
