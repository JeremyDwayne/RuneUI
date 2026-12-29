-- Saved cooldown bars: each one's settings and ability lists under a key of its own, "bar/" and its name, and what
-- they share, the added bars, their order and the icons changed, under "bars". Pure: reads and writes go through a
-- store with get(key), set(key, table) and delete(key), so specs use a fake.
local buffmatch = require("src/track/buffmatch")
local edits = require("src/settings/edits")
local fields = require("src/settings/fields")
local grows = require("src/lib/grows")
local labeldefs = require("src/lib/labeldefs")
local labels = require("src/settings/labels")
local presets = require("src/data/presets")
local showrules = require("src/track/showrules")
local tileborder = require("src/settings/tileborder")
local tileicon = require("src/settings/tileicon")
local tileicons = require("src/settings/tileicons")
local timerbars = require("src/settings/timerbars")
local util = require("src/lib/util")

local savedcooldownbars = {}

local indexOf = util.indexOf

-- Combat styles a cooldown bar keeps a separate ability list for.
savedcooldownbars.STYLES = showrules.STYLES
-- The hands a per-style bar can keep a style's own list for, beside the list it shows with any hands.
local HANDS = { "two", "dual" }

-- The id of style's list for hands: its own for "two" or "dual", else the style's.
function savedcooldownbars.listId(style, hands)
  return (hands == "two" or hands == "dual") and style .. "." .. hands or style
end
-- Which of a bar's abilities show: all of them, those ready to use or those on cooldown.
savedcooldownbars.ABILITIES = {
  { id = "all", label = "All" },
  { id = "ready", label = "Ready" },
  { id = "cooling", label = "On cooldown" },
}
-- What a bar does, in Auto Revolution, with an ability that no action bar holds.
savedcooldownbars.OFF_BAR = {
  { id = "grey", label = "Grey out" },
  { id = "hide", label = "Hide" },
  { id = "show", label = "Show" },
}
-- The ranges of a bar's icon size, icons per row and spacing, of its icons' opacity on cooldown and of the global
-- cooldown wipe's, both in percent, and the longest title.
savedcooldownbars.SIZE = { min = 24, max = 56 }
savedcooldownbars.PER_ROW = { min = 1, max = 40 }
savedcooldownbars.GAP = { min = 0, max = 20 }
savedcooldownbars.COOLING = { min = 0, max = 100, step = 2 }
savedcooldownbars.SWIPE_OPACITY = { min = 10, max = 100, step = 5 }
savedcooldownbars.TITLE_MAX = 20
local TITLE_MAX = savedcooldownbars.TITLE_MAX
-- The store key of the added bars' names, and what a bar's name follows in its own key.
savedcooldownbars.INDEX = "bars"
savedcooldownbars.PREFIX = "bar/"
-- Built-in cooldown bars in list order, with their default title and display settings. A shared bar
-- shows one ability list with every style; the others keep one list per style.
savedcooldownbars.BUILT_IN = {
  { name = "major", title = "Major", size = 35, perRow = 9, grow = "centerdown", shared = false },
  { name = "rotation", title = "Rotation", size = 40, perRow = 9, grow = "centerdown", shared = false },
  { name = "utility", title = "Utility", size = 30, perRow = 8, grow = "centerdown", shared = true },
}
-- The added bars a new install starts with: the defensive abilities, and the conjures with a necromancy weapon.
local DEFENSIVES =
  { name = "custom1", title = "Defensives", size = 30, perRow = 10, grow = "centerdown", shared = true }
local CONJURES = { name = "custom2", title = "Conjures", size = 40, perRow = 8, grow = "centerdown", shared = true }
local LABEL_DEFAULTS = labeldefs.defaults(tileicon.LABELS)
-- How an icon shows its ability's running buff: its time large in the running buff highlight's colour, with the
-- highlight's border or over a bar that empties as it runs, or not at all.
savedcooldownbars.BUFF_STYLES = {
  { id = "large", label = "Inherit (Global)" },
  { id = "bar", label = "Duration bar" },
  { id = "off", label = "Off" },
}
-- The edge of an icon the bars of its charges, its stacks and its running buff's time are on.
savedcooldownbars.INDICATORS = {
  { id = "top", label = "Top" },
  { id = "bottom", label = "Bottom" },
  { id = "left", label = "Left" },
  { id = "right", label = "Right" },
}
-- The list a per-style bar shows before any combat style is known.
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
-- shows the time its ability's debuff has left on the target, revolution whether one has a mark while revolution
-- presses its ability, offBar what one does while Auto Revolution leaves its ability on no action bar, and swipe
-- whether the global cooldown runs as a clock wipe over each ready icon.
local SETTINGS = {
  on = fields.bool(true),
  title = {
    check = function(value)
      return util.title(value, TITLE_MAX)
    end,
  },
  size = fields.number(savedcooldownbars.SIZE),
  perRow = fields.number(savedcooldownbars.PER_ROW),
  gap = fields.number(savedcooldownbars.GAP, 2),
  grow = fields.option(grows.ALL),
  shared = fields.bool(),
  cooling = fields.number(savedcooldownbars.COOLING, 38),
  rule = { check = showrules.read },
  abilities = fields.option(savedcooldownbars.ABILITIES, "all"),
  offBar = fields.option(savedcooldownbars.OFF_BAR, "grey"),
  readyBorder = fields.bool(false),
  readyFlash = fields.bool(false),
  revolution = fields.bool(true),
  buffStyle = fields.option(savedcooldownbars.BUFF_STYLES, "large"),
  indicators = fields.option(savedcooldownbars.INDICATORS, "top"),
  buffRow = fields.bool(false),
  targetTime = fields.bool(true),
  swipe = fields.bool(true),
  swipeOpacity = fields.strict(savedcooldownbars.SWIPE_OPACITY, 45),
  background = fields.colour({ "default" }, "default"),
  border = tileborder.field("default"),
}

-- A bar's record from saved, a stored table or nil, with default's or SETTINGS' value for anything missing or
-- malformed: every SETTINGS field, labels, timers, its src/settings/timerbars record, keys and styles = { [list] = {
-- key } }, a list for each style and one for each style and HANDS, by savedcooldownbars.listId. keys is the shared
-- list.
local function readBar(saved, default)
  saved = util.tableOr(saved)
  local styles = util.tableOr(saved.styles)
  local bar = fields.read(SETTINGS, saved, default)
  bar.keys, bar.styles, bar.timers = stringsOnly(saved.keys), {}, timerbars.read(saved.timers)
  -- A bar saved before labels had settings kept whether it showed two of them under these.
  local older = { seconds = { on = saved.seconds }, keybind = { on = saved.keybinds } }
  bar.labels = labels.read(saved.labels, labels.read(older, LABEL_DEFAULTS))
  for _, style in ipairs(savedcooldownbars.STYLES) do
    bar.styles[style] = stringsOnly(styles[style])
    for _, hands in ipairs(HANDS) do
      local id = savedcooldownbars.listId(style, hands)
      bar.styles[id] = stringsOnly(styles[id])
    end
  end
  return bar
end

-- Whether one of a bar's lists holds an ability with a debuff in src/track/buffmatch.
local function holdsDebuff(bar)
  local lists = { bar.keys }
  for _, list in pairs(bar.styles) do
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
function savedcooldownbars.customNumber(name)
  return type(name) == "string" and math.tointeger(tonumber(name:match("^custom(%d+)$"))) or nil
end

-- An added bar's title and settings to start with.
local function customDefault(name)
  local number = savedcooldownbars.customNumber(name)
  return { title = "Bar " .. number, size = 36, perRow = 8, grow = "centerdown", shared = true }
end

-- The record of a bar with settings, and an added bar's default for each one left out.
function savedcooldownbars.bar(settings)
  return readBar(settings, customDefault("custom1"))
end

-- The names of every bar store holds, or with added those names in place of the saved ones: the built-in ones, then
-- the added ones in saved order.
function savedcooldownbars.names(store, added)
  local names = {}
  for _, default in ipairs(savedcooldownbars.BUILT_IN) do
    names[#names + 1] = default.name
  end
  local saved = added or util.tableOr(util.tableOr(store.get(savedcooldownbars.INDEX)).names)
  for _, name in ipairs(saved) do
    if savedcooldownbars.customNumber(name) ~= nil and indexOf(names, name) == nil then
      names[#names + 1] = name
    end
  end
  return names
end

-- The bars a new install starts with: the built-in ones holding their src/data/presets lists, Defensives and
-- Conjures.
local function presetBars()
  local bars = {}
  for _, default in ipairs(savedcooldownbars.BUILT_IN) do
    bars[default.name] = readBar(nil, default)
  end
  for style, lists in pairs(presets.STYLES) do
    for name, keys in pairs(lists) do
      bars[name].styles[style] = { table.unpack(keys) }
    end
  end
  bars.utility.keys = { table.unpack(presets.UTILITY) }
  bars[DEFENSIVES.name] = readBar({ keys = presets.DEFENSIVES }, DEFENSIVES)
  local necromancy = { styles = { necromancy = true } }
  bars[CONJURES.name] = readBar({ keys = presets.CONJURES, rule = necromancy }, CONJURES)
  return bars, { DEFENSIVES.name, CONJURES.name }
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
local function readBars(store)
  local index = store.get(savedcooldownbars.INDEX)
  if type(index) ~= "table" then
    local bars, added = presetBars()
    return bars, added, false, readOrder(nil, savedcooldownbars.names(store, added))
  end
  local bars, added = {}, {}
  for i, name in ipairs(savedcooldownbars.names(store)) do
    local default = savedcooldownbars.BUILT_IN[i]
    bars[name] = readBar(store.get(savedcooldownbars.PREFIX .. name), default or customDefault(name))
    if default == nil then
      added[#added + 1] = name
    end
  end
  return bars, added, true, readOrder(index.order, savedcooldownbars.names(store))
end

-- Loads the bars from store, dropping malformed values.
function savedcooldownbars.load(store)
  local bars, added, stored, order = readBars(store)
  local savedIndex = util.tableOr(store.get(savedcooldownbars.INDEX))
  -- The weapon specials used from an Essence of Finality.
  local essence = stringsOnly(savedIndex.essence)
  local edit
  -- The icons the player changed, by ability key, on every bar.
  local changedIcons = tileicons.load(savedIndex.icons, tileicon.START, function(preview)
    edit.changed("icons", preview)
  end)

  -- Saves the added bars' names, the specials used from an Essence of Finality and the changed icons.
  local function saveIndex()
    store.set(savedcooldownbars.INDEX, {
      names = added,
      order = order,
      essence = essence,
      icons = changedIcons.saving(),
    })
  end

  local function saveBar(name)
    local out = labels.saving(bars[name], LABEL_DEFAULTS)
    out.timers = timerbars.saving(bars[name].timers)
    -- A hands list left empty shows the style's, so it is not saved.
    out.styles = {}
    for id, list in pairs(bars[name].styles) do
      if #list > 0 or not id:find(".", 1, true) then
        out.styles[id] = list
      end
    end
    store.set(savedcooldownbars.PREFIX .. name, out)
  end

  -- Saves the bar an id names, or for any other id the index, and all of them the first time anything is saved.
  edit = edits.new(function(id)
    if stored and bars[id] then
      saveBar(id)
      return
    end
    saveIndex()
    if not stored then
      stored = true
      for name in pairs(bars) do
        saveBar(name)
      end
    end
  end)

  -- The list of name's bar that shows with style: its shared list, or style's own.
  local function listFor(name, style)
    local bar = bars[name]
    return bar.shared and bar.keys or bar.styles[style]
  end

  -- Adds bar, a record or nil for an empty one, after every other and returns its name.
  local function addNew(bar)
    local number = 0
    for _, name in ipairs(added) do
      number = math.max(number, savedcooldownbars.customNumber(name))
    end
    local name = "custom" .. number + 1
    bars[name] = bar or readBar(nil, customDefault(name))
    added[#added + 1] = name
    order[#order + 1] = name
    saveIndex()
    edit.changed(name)
    return name
  end

  local s = {}

  s.cooldownBarsVersion = edit.version

  -- Names of the bars in use, in the order the player put them in, a new one last.
  function s.cooldownBarNames()
    return { table.unpack(order) }
  end

  -- Moves name's bar to index in the list. Returns whether it moved.
  function s.moveCooldownBar(name, index)
    local moved = util.move(order, indexOf(order, name), index)
    if moved then
      edit.changed("order")
    end
    return moved
  end

  -- name's bar as its SETTINGS fields, or nil for one not in use. Read only.
  function s.cooldownBar(name)
    return bars[name]
  end

  -- Saves one of name's settings as its SETTINGS check takes it, or with preview shows it, and returns whether it
  -- changed, as edits.put.
  function s.setCooldownBar(name, field, value, preview)
    local bar = bars[name]
    if bar == nil or SETTINGS[field] == nil then
      return false
    end
    value = SETTINGS[field].check(value)
    if field == "rule" and showrules.same(value, bar.rule) then
      value = bar.rule
    end
    return edit.put(name, bar, field, value, preview)
  end

  -- Saves one field of name's label id, or with preview shows it, and returns whether it changed, as edits.put.
  function s.setCooldownBarLabel(name, id, field, value, preview)
    local bar = bars[name]
    return edit.put(name, bar and bar.labels[id], field, labels.check(field, value), preview)
  end

  -- Saves one field of name's src/settings/timerbars record, or with preview shows it, and returns whether it
  -- changed, as edits.put.
  function s.setCooldownBarTimer(name, field, value, preview)
    local bar = bars[name]
    return edit.put(name, bar and bar.timers, field, timerbars.check(field, value), preview)
  end

  -- Adds an empty bar with its labels, the way it shows a running buff and the edge of its stacks strip as Major's are,
  -- and returns its name.
  function s.addCooldownBar()
    local name = addNew()
    local bar, major = bars[name], bars.major
    bar.labels = labels.read(major.labels, LABEL_DEFAULTS)
    bar.buffStyle, bar.indicators = major.buffStyle, major.indicators
    edit.changed(name)
    return name
  end

  -- Adds a copy of name's bar, abilities and settings included, and returns its name.
  function s.duplicateCooldownBar(name)
    local bar = bars[name]
    local copy = readBar(bar, bar)
    copy.title = util.copyTitle(bar.title, TITLE_MAX)
    return addNew(copy)
  end

  -- Deletes an added bar with its abilities. Built-in bars stay. Returns whether it was deleted.
  function s.deleteCooldownBar(name)
    local at = indexOf(added, name)
    if at == nil then
      return false
    end
    table.remove(added, at)
    table.remove(order, indexOf(order, name))
    bars[name] = nil
    store.delete(savedcooldownbars.PREFIX .. name)
    edit.changed("order")
    return true
  end

  -- The keys name's bar shows with style, empty for a per-style bar while style is nil, or nil when name
  -- is not in use. Read only.
  function s.barAbilities(name, style)
    local bar = bars[name]
    if bar == nil then
      return nil
    end
    if not bar.shared and style == nil then
      return NO_KEYS
    end
    return listFor(name, style)
  end

  -- The keys name's bar shows with style and hands, as src/game/adapter.hands reads them: the style's list for those
  -- hands while it holds any, else the style's own. nil when name is not in use. Read only.
  function s.shownAbilities(name, style, hands)
    local own = style ~= nil and s.barAbilities(name, savedcooldownbars.listId(style, hands))
    if own and #own > 0 then
      return own
    end
    return s.barAbilities(name, style)
  end

  -- Whether a bar is on.
  function s.anyCooldownBar()
    for _, bar in pairs(bars) do
      if bar.on then
        return true
      end
    end
    return false
  end

  -- Whether a bar that is on holds an ability whose debuff's time it shows, which needs the target read, worked out
  -- once for each change to the bars.
  local readsTarget, targetVersion = false, nil
  function s.cooldownBarsReadTarget()
    if targetVersion ~= edit.version() then
      targetVersion, readsTarget = edit.version(), false
      for _, bar in pairs(bars) do
        readsTarget = readsTarget or bar.on and bar.targetTime and holdsDebuff(bar)
      end
    end
    return readsTarget
  end

  -- Adds key to the end of name's list for style, leaving every other bar as it is. Returns false, changing nothing,
  -- when the list holds it already.
  function s.addAbility(name, style, key)
    local list = listFor(name, style)
    if indexOf(list, key) ~= nil then
      return false
    end
    table.insert(list, key)
    edit.changed(name)
    return true
  end

  -- Takes key out of name's list for style, leaving every other bar as it is.
  function s.removeAbility(name, style, key)
    local list = listFor(name, style)
    local at = indexOf(list, key)
    if at ~= nil then
      table.remove(list, at)
      edit.changed(name)
    end
  end

  -- Makes keys, in order and each once, name's list for style.
  function s.setAbilities(name, style, keys)
    local list = listFor(name, style)
    keys = stringsOnly(keys)
    for i = 1, math.max(#list, #keys) do
      list[i] = keys[i]
    end
    edit.changed(name)
  end

  -- Moves key to index within name's list for style.
  function s.moveAbility(name, style, key, index)
    local list = listFor(name, style)
    if util.move(list, indexOf(list, key), index) then
      edit.changed(name)
    end
  end

  -- Swaps keys a and b within name's list for style.
  function s.swapAbilities(name, style, a, b)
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

  s.tileIcon, s.setTileIcon, s.setTileLabel = changedIcons.get, changedIcons.set, changedIcons.setLabel

  return s
end

return savedcooldownbars
