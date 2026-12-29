-- The game's books of spells, prayers and abilities that RuneUI can filter, in the order the options list them. Each is
--
-- { id, label, noun,     noun is what the book holds, in words
--   field,               the src/settings/savedappearance field that turns its filter on
--   lists }              what the options pick from, each { id, label, enum }: enum is the game's own list of what
--                        that part of the book holds. The magic lists share one, which spellbook and abilities split:
--                        the number the game gives a spellbook, and whether the list holds abilities or spells
--
-- books.lists(list, entry) says whether an entry of src/game/adapter's bookEntries is in one of those lists.
--
-- books.WINDOWS lists every window that shows one, { book, icons, overlays, scroller, enums, mode }: icons is the layer
-- of its icons and overlays the layers of what the game draws over each, all with an icon and its overlays at the
-- number its enum gives it, and scroller the layer that scrolls them. A window of two lists has two enums, and mode is
-- the varbit that says which it shows, from 0.
--
-- books.BY_INTERFACE gives the book of a window by its interface's id, and books.FILTER_BUTTONS that of a prayer
-- window's own filter button, which opens no menu, by its combined id.
local id = require("src/data/gameids")

local MAGIC = "COMBATV2_ABILITIES_MAGIC"
local NECROMANCY = "COMBATV2_ABILITIES_NECROMANCY"
local DEFENCE, CONSTITUTION = "COMBATV2_ABILITIES_DEFENCE", "COMBATV2_ABILITIES_CONSTITUTION"
local PRAYERS, CURSES = "COMBATV2_PRAYER_ORDER_BY_LEVEL", "COMBATV2_CURSE_ORDER_BY_LEVEL"

local magic = {
  id = "magic",
  label = "Magic",
  noun = "spells",
  field = "filterMagic",
  lists = {
    { id = "ancient", label = "Ancient Magicks", enum = MAGIC, spellbook = 1 },
    { id = "standard", label = "Standard spells", enum = MAGIC, spellbook = 0 },
    { id = "lunar", label = "Lunar spells", enum = MAGIC, spellbook = 2 },
    { id = "every", label = "Every spellbook", enum = MAGIC, spellbook = 3, abilities = false },
    { id = "abilities", label = "Abilities", enum = MAGIC, spellbook = 3, abilities = true },
    { id = "dungeoneering", label = "Dungeoneering", enum = MAGIC, spellbook = 4 },
  },
}
local prayer = {
  id = "prayer",
  label = "Prayer",
  noun = "prayers",
  field = "filterPrayer",
  lists = {
    { id = "prayers", label = "Prayers", enum = PRAYERS },
    { id = "curses", label = "Curses", enum = CURSES },
  },
}
local melee = {
  id = "melee",
  label = "Melee",
  noun = "abilities",
  field = "filterMelee",
  lists = { { id = "melee", label = "Melee", enum = "COMBATV2_ABILITIES_MELEE" } },
}
local ranged = {
  id = "ranged",
  label = "Ranged",
  noun = "abilities",
  field = "filterRanged",
  lists = { { id = "ranged", label = "Ranged", enum = "COMBATV2_ABILITIES_RANGED" } },
}
local necromancy = {
  id = "necromancy",
  label = "Necromancy",
  noun = "abilities",
  field = "filterNecromancy",
  lists = { { id = "necromancy", label = "Necromancy", enum = NECROMANCY } },
}
local defensive = {
  id = "defensive",
  label = "Defensive",
  noun = "abilities",
  field = "filterDefensive",
  lists = {
    { id = "defence", label = "Defence", enum = DEFENCE },
    { id = "constitution", label = "Constitution", enum = CONSTITUTION },
  },
}

local books =
  { magic, prayer, melee, ranged, necromancy, defensive, WINDOWS = {}, BY_INTERFACE = {}, FILTER_BUTTONS = {} }

function books.lists(list, entry)
  return (list.spellbook == nil or entry.spellbook == list.spellbook)
    and (list.abilities == nil or entry.isAbility == list.abilities)
end

-- The two of each window: its own, and the one the ribbon's Powers button opens.
local WINDOW, POWERS = "TOPLEVEL_V2_WINDOW_ABILITY_BOOK_", "TOPLEVEL_V2_PARENT_SUBOVERLAY_ABILITY_BOOK_"

-- Adds a window whose interface is called name, unless the game lacks its icons. The first of overlays is the one the
-- game hides along with an icon it leaves out.
local function add(book, name, icons, overlays, scroller, enums, mode)
  local parts = id.Component
  local window = {
    book = book,
    icons = parts[name .. "__" .. icons],
    overlays = {},
    scroller = parts[name .. "__" .. scroller],
    enums = enums,
    mode = mode,
  }
  for _, layer in ipairs(overlays) do
    window.overlays[#window.overlays + 1] = parts[name .. "__" .. layer]
  end
  if window.icons ~= nil and window.scroller ~= nil and #window.overlays == #overlays then
    table.insert(books.WINDOWS, window)
    books.BY_INTERFACE[window.icons >> 16] = book
  end
end

-- The flash that ends a cooldown has a layer too, left out here as the game never puts it over an icon.
local OVERLAYS = { "SLOT_BORDER_LAYER", "COOLDOWN_LAYER" }
local SCROLLER = "SCROLLING_LAYER"
for _, shown in ipairs({
  { magic, "MAGIC", { MAGIC } },
  { magic, "MAGIC_ABILITY", { MAGIC } },
  { magic, "MAGIC_COMBAT", { MAGIC } },
  { magic, "MAGIC_SKILLING", { MAGIC } },
  { magic, "MAGIC_TELEPORT", { MAGIC } },
  { melee, "MELEE", { melee.lists[1].enum } },
  { ranged, "RANGED", { ranged.lists[1].enum } },
  { necromancy, "NECROMANCY", { NECROMANCY } },
  { necromancy, "NECROMANCY_ABILITIES", { NECROMANCY } },
  { necromancy, "NECROMANCY_SPELLS", { NECROMANCY } },
  { defensive, "DEFENCE", { DEFENCE } },
  { defensive, "CONSTITUTION", { CONSTITUTION } },
}) do
  local book, name, enums = table.unpack(shown)
  add(book, WINDOW .. name, "ABILITIES_LAYER", OVERLAYS, SCROLLER, enums)
  add(book, POWERS .. name, "ABILITIES_LAYER", OVERLAYS, SCROLLER, enums)
end

-- The window that shows Defence or Constitution.
local BOTH = { DEFENCE, CONSTITUTION }
add(defensive, WINDOW .. "DEFCON", "ABILITIES_LAYER", OVERLAYS, SCROLLER, BOTH, "ABILITY_BOOK_WINDOW_DEFCON_CATEGORY")
local MODE = "ABILITY_BOOK_SUBOVERLAY_DEFCON_CATEGORY"
add(defensive, POWERS .. "DEFCON", "ABILITIES_LAYER", OVERLAYS, SCROLLER, BOTH, MODE)

for _, name in ipairs({ "TOPLEVEL_V2_PRAYER", "TOPLEVEL_V2_PARENT_SUBOVERLAY_PRAYER" }) do
  add(prayer, name, "PRAYER_BUTTONS", { "GLOW" }, "PRAYER_AND_GLOW_LAYER", { PRAYERS, CURSES }, "PRAYER_MODE")
  local filter = id.Component[name .. "__PRAYER_FILTER_BUTTON_CLICK_ICON"]
  if filter ~= nil then
    books.FILTER_BUTTONS[filter] = prayer
  end
end

return books
