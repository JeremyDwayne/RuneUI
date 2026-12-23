-- Saved cooldown bars: each one's settings and ability lists under a key of its own, "bar/" and its name, and what
-- they share, the added bars, the tile colours and the icons changed, under "bars". The name and icon learned for
-- each ability are kept too. Pure: reads and writes go through a store with get(key), set(key, table) and
-- delete(key), so specs use a fake.
local buffmatch = require("src/track/buffmatch")
local edits = require("src/settings/edits")
local fields = require("src/settings/fields")
local ids = require("src/data/ids")
local labeldefs = require("src/lib/labeldefs")
local labels = require("src/settings/labels")
local presets = require("src/data/presets")
local showrules = require("src/track/showrules")
local tileicon = require("src/settings/tileicon")
local timerbars = require("src/settings/timerbars")
local util = require("src/lib/util")

local savedgroups = {}

local whole = util.whole
local indexOf = util.indexOf

-- Combat styles a cooldown bar keeps a separate ability list for, and the directions a bar grows in.
savedgroups.STYLES = showrules.STYLES
-- The hands a per-style bar can keep a style's own list for, beside the list it shows with any hands.
local HANDS = { "two", "dual" }

-- The id of style's list for hands: its own for "two" or "dual", else the style's.
function savedgroups.listId(style, hands)
  return (hands == "two" or hands == "dual") and style .. "." .. hands or style
end
savedgroups.GROWS = { "up", "down", "left", "right" }
-- Which of a bar's abilities show: all of them, those ready to use or those on cooldown.
savedgroups.ABILITIES = {
  { id = "all", label = "All" },
  { id = "ready", label = "Ready" },
  { id = "cooling", label = "On cooldown" },
}
-- The ranges of a bar's icon size, icons per row, spacing and cooling opacity in percent, and its title length.
savedgroups.SIZE_MIN = 24
savedgroups.SIZE_MAX = 56
savedgroups.PER_ROW_MAX = 40
savedgroups.GAP_MAX = 20
local TITLE_MAX = 20
-- The store key of the added bars' names, and what a bar's name follows in its own key.
savedgroups.INDEX = "bars"
savedgroups.PREFIX = "bar/"
-- Built-in cooldown bars in list order, with their default title and display settings. A shared bar
-- shows one ability list with every style; the others keep one list per style.
savedgroups.GROUPS = {
  { name = "major", title = "Major", size = 35, perRow = 9, grow = "down", shared = false },
  { name = "rotation", title = "Rotation", size = 40, perRow = 9, grow = "down", shared = false },
  { name = "utility", title = "Utility", size = 30, perRow = 8, grow = "down", shared = true },
}
-- The added bars a new install starts with: the defensive abilities, and the conjures with a necromancy weapon.
local DEFENSIVES = { name = "custom1", title = "Defensives", size = 30, perRow = 10, grow = "down", shared = true }
local CONJURES = { name = "custom2", title = "Conjures", size = 40, perRow = 8, grow = "down", shared = true }
local LABEL_DEFAULTS = labeldefs.defaults(tileicon.LABELS)
-- How an icon shows its ability's running buff: its time large in the running buff highlight's colour, with the
-- highlight's border or over a bar that empties as it runs, or not at all.
savedgroups.BUFF_STYLES = {
  { id = "large", label = "Time and border" },
  { id = "bar", label = "Time and bar" },
  { id = "off", label = "Off" },
}
-- Tile colours: a bar's "all" follows the colour for every bar, whose "default" is the one here.
savedgroups.TILE_COLOURS = { background = tileicon.BACKGROUND, border = 0x000000 }
local EVERY_BAR =
  { background = fields.colour({ "default" }, "default"), border = fields.colour({ "default" }, "default") }

-- The rgb of a bar's tile colour field, from the bar's own colour, all, the colour for every bar, or the default.
function savedgroups.tileRgb(group, all, field)
  local own = group[field]
  if type(own) == "number" then
    return own
  end
  local every = all and all[field]
  return type(every) == "number" and every or savedgroups.TILE_COLOURS[field]
end

-- The list a per-style group shows before any combat style is known.
local NO_KEYS = {}

-- The ability keys in a saved list, each kept once, in order.
local function stringsOnly(list)
  local out = {}
  for _, key in ipairs(util.tableOr(list)) do
    if type(key) == "string" and indexOf(out, key) == nil then
      out[#out + 1] = key
    end
  end
  return out
end

-- Each of a bar's settings, a title, size, icons per row, grow and shared starting at the bar's own. buffRow says
-- whether the buff rows still show a buff while one of the bar's icons shows its time, targetTime whether an icon
-- shows the time its ability's debuff has left on the target, and warn whether an icon marks an effect kept up that
-- is missing or running out.
local SETTINGS = {
  title = {
    check = function(value)
      return util.title(value, TITLE_MAX)
    end,
  },
  size = fields.number({ min = savedgroups.SIZE_MIN, max = savedgroups.SIZE_MAX }),
  perRow = fields.number({ min = 1, max = savedgroups.PER_ROW_MAX }),
  gap = fields.number({ min = 0, max = savedgroups.GAP_MAX }, 2),
  grow = fields.option(savedgroups.GROWS),
  shared = fields.bool(),
  cooling = fields.number({ min = 0, max = 100 }, 38),
  rule = { check = showrules.read },
  abilities = fields.option(savedgroups.ABILITIES, "all"),
  readyBorder = fields.bool(false),
  readyFlash = fields.bool(false),
  buffStyle = fields.option(savedgroups.BUFF_STYLES, "large"),
  buffRow = fields.bool(false),
  targetTime = fields.bool(true),
  warn = fields.bool(true),
  background = fields.colour({ "all" }, "all"),
  border = fields.colour({ "all" }, "all"),
}

-- A bar's record from saved, a stored table or nil, with default's or SETTINGS' value for anything missing or
-- malformed: every SETTINGS field, labels, timers, its src/settings/timerbars record, keys and styles = { [list] = {
-- key } }, a list for each style and one for each style and HANDS, by savedgroups.listId. keys is the shared list.
local function readGroup(saved, default)
  saved = util.tableOr(saved)
  local styles = util.tableOr(saved.styles)
  local group = fields.read(SETTINGS, saved, default)
  group.keys, group.styles, group.timers = stringsOnly(saved.keys), {}, timerbars.read(saved.timers)
  -- A bar saved before labels had settings kept whether it showed two of them under these.
  local older = { seconds = { on = saved.seconds }, keybind = { on = saved.keybinds } }
  group.labels = labels.read(saved.labels, labels.read(older, LABEL_DEFAULTS))
  for _, style in ipairs(savedgroups.STYLES) do
    group.styles[style] = stringsOnly(styles[style])
    for _, hands in ipairs(HANDS) do
      local id = savedgroups.listId(style, hands)
      group.styles[id] = stringsOnly(styles[id])
    end
  end
  return group
end

-- Whether one of a bar's lists holds an ability with a debuff in src/track/buffmatch.
local function holdsDebuff(group)
  local lists = { group.keys }
  for _, list in pairs(group.styles) do
    lists[#lists + 1] = list
  end
  for _, list in ipairs(lists) do
    for _, key in ipairs(list) do
      if buffmatch.DEBUFFS[key] ~= nil then
        return true
      end
    end
  end
  return false
end

-- The number in an added bar's name, such as 7 for "custom7", or nil for any other name.
function savedgroups.customNumber(name)
  return type(name) == "string" and math.tointeger(tonumber(name:match("^custom(%d+)$"))) or nil
end

-- An added bar's title and settings to start with.
local function customDefault(name)
  local number = savedgroups.customNumber(name)
  return { title = "Bar " .. number, size = 36, perRow = 8, grow = "down", shared = true }
end

-- The record of a bar with settings, and an added bar's default for each one left out.
function savedgroups.bar(settings)
  return readGroup(settings, customDefault("custom1"))
end

-- The names of every bar store holds, or with added those names in place of the saved ones: the built-in ones, then
-- the added ones in saved order.
function savedgroups.saved(store, added)
  local names = {}
  for _, default in ipairs(savedgroups.GROUPS) do
    names[#names + 1] = default.name
  end
  local saved = added or util.tableOr(util.tableOr(store.get(savedgroups.INDEX)).names)
  for _, name in ipairs(saved) do
    if savedgroups.customNumber(name) ~= nil and indexOf(names, name) == nil then
      names[#names + 1] = name
    end
  end
  return names
end

-- The bars a new install starts with: the built-in ones holding their src/data/presets lists, Defensives and
-- Conjures.
local function presetGroups()
  local groups = {}
  for _, default in ipairs(savedgroups.GROUPS) do
    groups[default.name] = readGroup(nil, default)
  end
  for style, lists in pairs(presets.STYLES) do
    for name, keys in pairs(lists) do
      groups[name].styles[style] = { table.unpack(keys) }
    end
  end
  groups.utility.keys = { table.unpack(presets.UTILITY) }
  groups[DEFENSIVES.name] = readGroup({ keys = presets.DEFENSIVES }, DEFENSIVES)
  local necromancy = { styles = { necromancy = true } }
  groups[CONJURES.name] = readGroup({ keys = presets.CONJURES, rule = necromancy }, CONJURES)
  return groups, { DEFENSIVES.name, CONJURES.name }
end

-- The list order of the bars names holds: a saved order of those same names, or names as they are.
local function readOrder(saved, names)
  if type(saved) ~= "table" or #saved ~= #names then
    return { table.unpack(names) }
  end
  for _, name in ipairs(names) do
    if indexOf(saved, name) == nil then
      return { table.unpack(names) }
    end
  end
  return { table.unpack(saved) }
end

-- { [name] = record } of the bars store holds, the added ones' names in order, whether any were saved, and every
-- bar's name in list order.
local function readGroups(store)
  local index = store.get(savedgroups.INDEX)
  if type(index) ~= "table" then
    local groups, added = presetGroups()
    return groups, added, false, readOrder(nil, savedgroups.saved(store, added))
  end
  local groups, added = {}, {}
  for i, name in ipairs(savedgroups.saved(store)) do
    local default = savedgroups.GROUPS[i]
    groups[name] = readGroup(store.get(savedgroups.PREFIX .. name), default or customDefault(name))
    if default == nil then
      added[#added + 1] = name
    end
  end
  return groups, added, true, readOrder(index.order, savedgroups.saved(store))
end

local ESSENCE = presets.INFO[ids.ESSENCE_KEY]
-- The end of the key of each style's basic attack, and the icons of the four.
local BASIC_ATTACK = "_BASIC_ATTACK$"
local BASIC_ICONS = {}
for key, info in pairs(presets.INFO) do
  if key:match(BASIC_ATTACK) and info.icon ~= nil then
    BASIC_ICONS[info.icon] = true
  end
end

-- Saved names and icons by ability key. A stored special saved under the Essence of Finality's name is left
-- out, as the amulet has its own key, and so are a weapon special's, which took the shared special attack icon, and a
-- basic attack's saved for another ability, whose tile would show the basic attack's icon and keybind.
local function readKnown(saved)
  local known = {}
  for key, info in pairs(util.tableOr(saved)) do
    local stale = type(info) == "table" and info.name == ESSENCE.name and key ~= ids.ESSENCE_KEY
      or type(key) == "string" and ids.isWeapon(key)
      or type(info) == "table" and BASIC_ICONS[info.icon] and not tostring(key):match(BASIC_ATTACK)
    if type(key) == "string" and type(info) == "table" and not stale then
      local icon = type(info.icon) == "number" and whole(info.icon) or nil
      known[key] = { name = type(info.name) == "string" and util.plain(info.name) or nil, icon = icon }
    end
  end
  return known
end

-- Loads the bars and known abilities from store, dropping malformed values.
function savedgroups.load(store)
  local groups, added, stored, order = readGroups(store)
  local known = readKnown(store.get("known"))
  local savedIndex = util.tableOr(store.get(savedgroups.INDEX))
  local all = fields.read(EVERY_BAR, savedIndex)
  -- The weapon specials used from an Essence of Finality.
  local essence = stringsOnly(savedIndex.essence)
  -- How the player changed abilities' icons, src/settings/tileicon records by key.
  local icons = {}
  for key, art in pairs(tileicon.START) do
    icons[key] = art
  end
  for key, art in pairs(util.tableOr(savedIndex.icons)) do
    if type(key) == "string" then
      icons[key] = tileicon.read(art)
    end
  end

  -- Saves the added bars' names, the tile colours for every bar, the specials used from an Essence of Finality and
  -- the changed icons.
  local function saveIndex()
    local art = {}
    for key in pairs(tileicon.START) do
      art[key] = tileicon.UNCHANGED
    end
    for key, record in pairs(icons) do
      art[key] = record ~= tileicon.START[key] and tileicon.saving(record) or nil
    end
    store.set(savedgroups.INDEX, {
      names = added,
      order = order,
      background = all.background,
      border = all.border,
      essence = essence,
      icons = art,
    })
  end

  local function saveBar(name)
    local out = labels.saving(groups[name], LABEL_DEFAULTS)
    out.timers = timerbars.saving(groups[name].timers)
    -- A hands list left empty shows the style's, so it is not saved.
    out.styles = {}
    for id, list in pairs(groups[name].styles) do
      if #list > 0 or not id:find(".", 1, true) then
        out.styles[id] = list
      end
    end
    store.set(savedgroups.PREFIX .. name, out)
  end

  -- Saves the bar an id names, or for any other id the index, and all of them the first time anything is saved.
  local edit = edits.new(function(id)
    if stored and groups[id] then
      saveBar(id)
      return
    end
    saveIndex()
    if not stored then
      stored = true
      for name in pairs(groups) do
        saveBar(name)
      end
    end
  end)

  -- The list of name's bar that shows with style: its shared list, or style's own.
  local function listFor(name, style)
    local group = groups[name]
    return group.shared and group.keys or group.styles[style]
  end

  -- Adds group as a new bar after every other and returns its name.
  local function addNew(group)
    local number = 0
    for _, name in ipairs(added) do
      number = math.max(number, savedgroups.customNumber(name))
    end
    local name = "custom" .. number + 1
    groups[name] = group or readGroup(nil, customDefault(name))
    added[#added + 1] = name
    order[#order + 1] = name
    saveIndex()
    edit.changed(name)
    return name
  end

  local s = {}

  -- The tile colours every bar follows until it has its own: { background, border }, each "default" or 0xRRGGBB.
  -- Read only.
  function s.tileColours()
    return all
  end

  -- Saves the tile colour field, "background" or "border", for every bar, "default" or 0xRRGGBB, or with preview
  -- shows it, and returns whether it changed, as edits.put.
  function s.setTileColour(field, value, preview)
    local def = EVERY_BAR[field]
    return edit.put("all", all, field, def and def.check(value), preview)
  end

  s.groupsVersion = edit.version

  -- Names of the bars in use, in the order the player put them in, a new one last.
  function s.groupNames()
    return { table.unpack(order) }
  end

  -- Moves name's bar to index in the list. Returns whether it moved.
  function s.moveGroup(name, index)
    local from = indexOf(order, name)
    index = from and whole(clamp(index, 1, #order))
    if from == nil or index == from then
      return false
    end
    table.remove(order, from)
    table.insert(order, index, name)
    edit.changed("order")
    return true
  end

  -- name's bar as its SETTINGS fields, or nil for one not in use. Read only.
  function s.group(name)
    return groups[name]
  end

  -- Saves one of name's settings as its SETTINGS check takes it, or with preview shows it, and returns whether it
  -- changed, as edits.put.
  function s.setGroup(name, field, value, preview)
    local group = groups[name]
    if group == nil or SETTINGS[field] == nil then
      return false
    end
    value = SETTINGS[field].check(value)
    if field == "rule" and showrules.same(value, group.rule) then
      value = group.rule
    end
    return edit.put(name, group, field, value, preview)
  end

  -- Saves one field of name's label id, or with preview shows it, and returns whether it changed, as edits.put.
  function s.setLabel(name, id, field, value, preview)
    local group = groups[name]
    return edit.put(name, group and group.labels[id], field, labels.check(field, value), preview)
  end

  -- Saves one field of name's src/settings/timerbars record, or with preview shows it, and returns whether it
  -- changed, as edits.put.
  function s.setGroupTimer(name, field, value, preview)
    local group = groups[name]
    return edit.put(name, group and group.timers, field, timerbars.check(field, value), preview)
  end

  -- Gives every other bar name's label settings and buff style, saving the bars that change.
  function s.copyLabels(name)
    local source = groups[name]
    for other, group in pairs(groups) do
      local same = group.buffStyle == source.buffStyle
      for id, setting in pairs(source.labels) do
        same = same and labels.same(setting, group.labels[id])
      end
      if not same then
        group.labels = labels.read(source.labels, LABEL_DEFAULTS)
        group.buffStyle = source.buffStyle
        edit.changed(other)
      end
    end
  end

  -- Puts name's labels and buff style back to their defaults.
  function s.resetLabels(name)
    local group = groups[name]
    group.labels = labels.read(nil, LABEL_DEFAULTS)
    group.buffStyle = SETTINGS.buffStyle.default
    edit.changed(name)
  end

  -- Adds an empty bar and returns its name.
  function s.addGroup()
    return addNew()
  end

  -- Adds a copy of name's bar, abilities and settings included, and returns its name.
  function s.duplicateGroup(name)
    local group = groups[name]
    local copy = readGroup(group, group)
    copy.title = util.title(group.title:sub(1, TITLE_MAX - 5) .. " copy", TITLE_MAX)
    return addNew(copy)
  end

  -- Deletes an added bar with its abilities. Built-in bars stay. Returns whether it was deleted.
  function s.deleteGroup(name)
    local at = indexOf(added, name)
    if at == nil then
      return false
    end
    table.remove(added, at)
    table.remove(order, indexOf(order, name))
    groups[name] = nil
    store.delete(savedgroups.PREFIX .. name)
    edit.changed("order")
    return true
  end

  -- The keys name's group shows with style, empty for a per-style group while style is nil, or nil when name
  -- is not in use. Read only.
  function s.keys(name, style)
    local group = groups[name]
    if group == nil then
      return nil
    end
    if not group.shared and style == nil then
      return NO_KEYS
    end
    return listFor(name, style)
  end

  -- The keys name's bar shows with style and hands, as src/game/adapter.hands reads them: the style's list for those
  -- hands while it holds any, else the style's own. nil when name is not in use. Read only.
  function s.shownKeys(name, style, hands)
    local own = style ~= nil and s.keys(name, savedgroups.listId(style, hands))
    if own and #own > 0 then
      return own
    end
    return s.keys(name, style)
  end

  -- Whether a bar holds an ability whose debuff's time it shows, which needs the target read, worked out once for
  -- each change to the bars.
  local readsTarget, targetVersion = false, nil
  function s.groupsReadTarget()
    if targetVersion ~= edit.version() then
      targetVersion, readsTarget = edit.version(), false
      for _, group in pairs(groups) do
        readsTarget = readsTarget or group.targetTime and holdsDebuff(group)
      end
    end
    return readsTarget
  end

  -- Adds key to the end of name's list for style, leaving every other bar as it is. Returns false, changing nothing,
  -- when the list holds it already.
  function s.add(name, style, key)
    local list = listFor(name, style)
    if indexOf(list, key) ~= nil then
      return false
    end
    table.insert(list, key)
    edit.changed(name)
    return true
  end

  -- Takes key out of name's list for style, leaving every other bar as it is.
  function s.remove(name, style, key)
    local list = listFor(name, style)
    local at = indexOf(list, key)
    if at ~= nil then
      table.remove(list, at)
      edit.changed(name)
    end
  end

  -- Moves key to index within name's list for style.
  function s.move(key, name, style, index)
    local list = listFor(name, style)
    local from = indexOf(list, key)
    if from == nil then
      return
    end
    table.remove(list, from)
    table.insert(list, whole(clamp(index, 1, #list + 1)), key)
    edit.changed(name)
  end

  -- Swaps keys a and b within name's list for style.
  function s.swap(a, b, name, style)
    local list = listFor(name, style)
    local i = indexOf(list, a)
    local j = indexOf(list, b)
    if i == nil or j == nil then
      return
    end
    list[i], list[j] = b, a
    edit.changed(name)
  end

  -- Whether the weapon special with key is used from an Essence of Finality rather than from its weapon, on every
  -- bar.
  function s.fromEssence(key)
    return indexOf(essence, key) ~= nil
  end

  function s.setFromEssence(key, on)
    local at = indexOf(essence, key)
    if on == (at ~= nil) then
      return
    end
    if on then
      essence[#essence + 1] = key
    else
      table.remove(essence, at)
    end
    edit.changed("essence")
  end

  -- How the player changed the icon of the ability with key on every bar, a src/settings/tileicon record, or nil.
  -- Read only.
  function s.tileIcon(key)
    return icons[key]
  end

  -- Puts art, a src/settings/tileicon record or nil, on the ability with key and saves it, or with preview shows it
  -- until the next save. same says whether it is what the ability has. Returns whether it changed, or saved a
  -- previewed one.
  local previewed = false
  local function putIcon(key, art, same, preview)
    if same and (preview or not previewed) then
      return false
    end
    icons[key], previewed = art, preview
    edit.changed("icons", preview)
    return true
  end

  -- Saves one field of the ability's record, nil for its own or its bar's, or with preview shows it. A value its check
  -- refuses changes nothing. Returns whether it changed, as edits.put.
  function s.setTileIcon(key, field, value, preview)
    local art = icons[key]
    local checked = tileicon.check(field, value)
    if value ~= nil and checked == nil then
      return false
    end
    return putIcon(key, tileicon.with(art, field, checked), checked == (art and art[field]), preview)
  end

  -- Saves setting, a src/settings/labels setting, as the ability's own for label id, nil for its bar's, or with
  -- preview shows it. Returns whether it changed, as edits.put.
  function s.setTileLabel(key, id, setting, preview)
    local art = icons[key]
    local own = art and art.labels and art.labels[id]
    local same = own == setting or own ~= nil and setting ~= nil and labels.same(own, setting)
    return putIcon(key, tileicon.withLabel(art, id, setting), same, preview)
  end

  -- Puts the ability's icon back as it started, for most their own, whole and in place, drawn as its bars' others are.
  function s.resetTileIcon(key)
    putIcon(key, tileicon.START[key], icons[key] == tileicon.START[key])
  end

  -- { [key] = { name, icon } } for every ability whose struct has been seen.
  function s.known()
    return known
  end

  -- Saves an ability's name and icon when either changed.
  function s.learn(key, name, icon)
    local info = known[key]
    if info ~= nil and info.name == name and info.icon == icon then
      return
    end
    known[key] = { name = name, icon = icon }
    store.set("known", known)
  end

  return s
end

return savedgroups
