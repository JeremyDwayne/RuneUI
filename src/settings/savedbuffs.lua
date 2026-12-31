-- Saved choices about buffs and debuffs: which row, order and bars each icon shows with, and what is tracked and kept
-- up, with src/settings/savedbuffrows' functions among its own. Pure: reads and writes go through a store with get(key)
-- and set(key, table), so specs use a fake. The store's keys, such as "auras", keep the names they were first saved
-- under.
local buffrows = require("src/data/buffrows")
local buffstyle = require("src/track/buffstyle")
local edits = require("src/settings/edits")
local families = require("src/data/families")
local fields = require("src/settings/fields")
local savedbuffrows = require("src/settings/savedbuffrows")
local showrules = require("src/track/showrules")
local spirits = require("src/data/spirits")
local style = require("src/settings/style")
local tileicons = require("src/settings/tileicons")
local timerbars = require("src/settings/timerbars")
local util = require("src/lib/util")

local savedbuffs = {}

-- What a buff icon can be sorted into: a row, out of sight, or taken off the list of those out of sight.
local CATEGORIES = { combat = true, upkeep = true, hidden = true, removed = true }
-- Saved keys of each debuff row's tracked choices, by kind.
local TRACKED_KEYS = { target = "trackedTarget", player = "trackedPlayer" }
-- The row of each kind of debuff.
local DEBUFF_ROWS = {}
for _, row in ipairs(buffrows) do
  if row.debuff then
    DEBUFF_ROWS[row.tracks] = row.name
  end
end
-- Saved keys of each kind's icon order.
local ORDER_KEYS = { buffs = "orderBuffs", target = "orderTarget", player = "orderPlayer" }

-- The kind the settings of an added row's entry save under, "buffs", "player" or "target", as its own row's do, and
-- what they save by: its icon, or an ability's key.
function savedbuffs.kindOf(entry)
  local kind, sprite = savedbuffrows.debuffOf(entry)
  return kind or "buffs", sprite or entry
end

-- An icon map, { [tostring(sprite)] = value }, keeping entries whose key is a whole number, a sprite id or minus an
-- item id, or with keys an ability key such as DEFENCE_RESONANCE, and whose value passes valid.
local function readMap(saved, valid, keys)
  local out = {}
  for sprite, value in pairs(util.tableOr(saved)) do
    local n = math.tointeger(tonumber(sprite))
    local key = n and tostring(n) or keys and type(sprite) == "string" and sprite:match("^%u[%u%d_]*$")
    if key and valid(value) then
      out[key] = value
    end
  end
  return out
end

-- The style colours saved, { [style] = rgb }, keeping only the styles src/settings/style colours.
local function readStyleColours(saved)
  saved = util.tableOr(saved)
  local out = {}
  for name in pairs(style.STYLE_COLOURS) do
    out[name] = fields.rgb(saved[name])
  end
  return out
end

local function isChoice(value)
  return type(value) == "boolean" or value == "seen"
end

local function isTable(value)
  return type(value) == "table"
end

local function isText(value)
  return type(value) == "string"
end

local function isTrue(value)
  return value == true
end

local function isCategory(value)
  return CATEGORIES[value] ~= nil
end

-- An icon order: a list of whole numbers, each once.
local function readOrder(saved)
  local out = {}
  local seen = {}
  for _, sprite in ipairs(util.tableOr(saved)) do
    local n = math.tointeger(sprite)
    if n ~= nil and not seen[n] then
      seen[n] = true
      out[#out + 1] = n
    end
  end
  return out
end

-- The rules of each kind's icons and of abilities by key, { [kind] = { [tostring(sprite)] = rule } }, leaving out
-- those that show with any weapon.
local function readRules(saved)
  saved = util.tableOr(saved)
  local out = {}
  for kind in pairs(ORDER_KEYS) do
    out[kind] = readMap(saved[kind], isTable, true)
    for sprite, rule in pairs(out[kind]) do
      rule = showrules.with(showrules.read(rule), "show", "always")
      out[kind][sprite] = not showrules.anyWeapon(rule) and rule or nil
    end
  end
  return out
end

-- The ids of list that src/data/families has, each once.
local function readFamilies(list)
  local out = {}
  for _, familyID in ipairs(util.tableOr(list)) do
    if families.BY_ID[familyID] ~= nil and util.indexOf(out, familyID) == nil then
      out[#out + 1] = familyID
    end
  end
  return out
end

-- The member of each family seen, { [family] = member }, keeping only members of their family.
local function readSeen(saved)
  local out = {}
  for familyID, member in pairs(util.tableOr(saved)) do
    for _, of in ipairs(families.of(math.tointeger(member))) do
      if of == familyID then
        out[familyID] = math.tointeger(member)
      end
    end
  end
  return out
end

-- Each src/data/buffrows row's src/settings/timerbars record from saved.
local function readTimers(saved)
  saved = util.tableOr(saved)
  local out = {}
  for _, row in ipairs(buffrows) do
    out[row.name] = timerbars.read(saved[row.name])
  end
  return out
end

-- The bar colours saved in store by key: get(key) gives the one shown or nil, and set(key, rgb, preview) saves one, as
-- setBuffColour does, and returns whether it changed.
local function readColours(store)
  local colours, previews = readMap(store.get("auraColours"), fields.rgb, true), {}
  local function get(key)
    return previews[key] or colours[key]
  end
  return get,
    function(key, rgb, preview)
      if rgb ~= nil and not fields.rgb(rgb) then
        return false
      end
      if preview then
        local shown = get(key)
        previews[key] = rgb
        return get(key) ~= shown
      end
      if colours[key] == rgb and previews[key] == nil then
        return false
      end
      colours[key], previews[key] = rgb, nil
      store.set("auraColours", colours)
      return true
    end
end

-- The src/settings/tileicons of the buffs and debuffs, each by the key of its bar colour, saved in store.
local function readIcons(store)
  local icons
  icons = tileicons.load(readMap(store.get("auraIcons"), isTable, true), {}, function(preview)
    if not preview then
      store.set("auraIcons", icons.saving())
    end
  end)
  return icons
end

-- Gives s the effects the game showed each kind's icons for, saved in store. Every profile shares them.
local function addEffects(s, store)
  -- written holds the icons of each kind saved since the plugin loaded.
  local saved, effects, written = util.tableOr(store.get("buffEffects")), {}, {}
  for kind in pairs(ORDER_KEYS) do
    effects[kind], written[kind] = readMap(saved[kind], isText), {}
  end

  -- The config name of the struct for the effect the game showed sprite for as kind, "buffs", "target" or "player", or
  -- nil.
  function s.buffEffect(kind, sprite)
    return effects[kind][tostring(sprite)]
  end

  -- Records struct as that effect, and saves only the first change since the plugin loaded, as effects that share an
  -- icon take turns.
  function s.setBuffEffect(kind, sprite, struct)
    local key = tostring(sprite)
    if effects[kind][key] ~= struct then
      effects[kind][key] = struct
      if not written[kind][key] then
        written[kind][key] = true
        store.set("buffEffects", effects)
      end
    end
  end
end

-- Loads the choices from store, dropping malformed entries.
function savedbuffs.load(store)
  local categories = readMap(store.get("auras"), isCategory)
  local tracked = {}
  for kind, key in pairs(TRACKED_KEYS) do
    tracked[kind] = readMap(store.get(key), isChoice)
  end
  local keepUp = readMap(store.get("keepUp"), isTrue, true)
  local orders = {}
  for kind, key in pairs(ORDER_KEYS) do
    orders[kind] = readOrder(store.get(key))
  end
  local rules = readRules(store.get("auraRules"))
  local styleColours = readStyleColours(store.get("styleColours"))
  -- The families kept up, saved under a key named for the tiles they show while missing.
  local kept = readFamilies(util.tableOr(store.get("missingBuffs")).families)
  local seen = readSeen(store.get("seenFamilies"))
  -- A Keep up saved on a family's member before Keep up kept up whole families keeps up its family, under that
  -- member until another shows, and is saved so at once.
  local moved = false
  for key in pairs(keepUp) do
    local sprite = math.tointeger(tonumber(key))
    local family = families.of(sprite)[1]
    if family ~= nil then
      keepUp[key] = nil
      moved = true
      seen[family] = seen[family] or sprite
      if util.indexOf(kept, family) == nil then
        kept[#kept + 1] = family
      end
    end
  end
  if moved then
    store.set("keepUp", keepUp)
    store.set("missingBuffs", { families = kept })
    store.set("seenFamilies", seen)
  end
  local showsOthers = util.tableOr(store.get("otherBuffs")).hidden ~= true
  local timers = readTimers(store.get("auraTimers"))
  local anyWeapon = showrules.read(nil)
  -- Counts changes to categories, tracking and order, so callers rebuild what depends on them only after one.
  local buffsVersion = edits.next()

  local s = savedbuffrows.load(store)
  addEffects(s, store)

  -- { [tostring(sprite)] = "combat" | "upkeep" | "hidden" | "removed" }: the row each buff icon seen so far joins, or
  -- removed for one taken off Hidden, which stays off the HUD and the Buffs and debuffs page until tracked again.
  function s.buffCategories()
    return categories
  end

  -- Whether a new skilling buff, or one that src/data/catalog lacks, such as an event's, joins a row rather than
  -- starting hidden.
  function s.showsOtherBuffs()
    return showsOthers
  end

  function s.setOtherBuffs(on)
    showsOthers = on
    store.set("otherBuffs", { hidden = not on })
  end

  -- Files a buff icon under a category, which the first showing of one gives it.
  function s.setBuffCategory(sprite, category)
    categories[tostring(sprite)] = category
    buffsVersion = edits.next()
    store.set("auras", categories)
  end

  -- Files the one tracker for the necromancy spirits in the upkeep row, kept up while a necromancy weapon is worn.
  function s.trackArmy()
    s.setBuffCategory(spirits.ARMY, "upkeep")
    s.setKeepUp(spirits.ARMY, true)
    s.setBuffRule("buffs", spirits.ARMY, showrules.read({ styles = { necromancy = true } }))
  end

  -- { [tostring(sprite)] = true | false | "seen" }: the debuffs of kind, "target" or "player", seen or chosen.
  function s.tracked(kind)
    return tracked[kind]
  end

  -- Lists a debuff of kind seen for the first time, with no choice. No-op once listed.
  function s.seeDebuff(kind, sprite)
    if tracked[kind][tostring(sprite)] == nil then
      s.setTracked(kind, sprite, "seen")
    end
  end

  function s.setTracked(kind, sprite, on)
    tracked[kind][tostring(sprite)] = on
    buffsVersion = edits.next()
    store.set(TRACKED_KEYS[kind], tracked[kind])
  end

  -- { buffs, target, player }: each kind's icons in the order sorted on the Buffs and debuffs page.
  function s.orders()
    return orders
  end

  function s.setOrder(kind, list)
    orders[kind] = list
    buffsVersion = edits.next()
    store.set(ORDER_KEYS[kind], list)
  end

  -- A number that changes with every change of a category, of tracking or of an order.
  function s.buffsVersion()
    return buffsVersion
  end

  -- { [tostring(sprite)] = true } for each buff of no src/data/families family, or ability by key, that keeps a tile
  -- while missing.
  function s.keepUp()
    return keepUp
  end

  -- Whether sprite, or an added row's entry, keeps a tile while missing: its family, the first it belongs to, such as
  -- Overload for an elder overload salve, or for a buff of no family the buff itself.
  function s.keepsUp(sprite)
    local family = families.of(sprite)[1]
    if family ~= nil then
      return util.indexOf(kept, family) ~= nil
    end
    return keepUp[tostring(sprite)] == true
  end

  -- Keeps up sprite's family, or sprite itself for a buff of no family, or stops.
  function s.setKeepUp(sprite, on)
    local family = families.of(sprite)[1]
    if family == nil then
      keepUp[tostring(sprite)] = on or nil
      store.set("keepUp", keepUp)
      return
    end
    local list = {}
    for _, familyID in ipairs(kept) do
      if familyID ~= family then
        list[#list + 1] = familyID
      end
    end
    if on then
      list[#list + 1] = family
    end
    s.setKeptFamilies(list)
  end

  -- The src/data/families ids kept up, each with a tile in the upkeep row while missing, once seen. Read only.
  function s.keptFamilies()
    return kept
  end

  function s.setKeptFamilies(list)
    kept = readFamilies(list)
    store.set("missingBuffs", { families = kept })
  end

  -- { [family] = member }: the member of each src/data/families family that showed last, by family id. Read only.
  function s.seenFamilies()
    return seen
  end

  -- Records sprite, a buff icon that just appeared, as the member seen of each family it keeps up. A member that
  -- keeps up several, such as an elder overload salve, is taken only by those with none seen, so each family
  -- keeps the icon of its own. Saves only a change.
  function s.seeBuff(sprite)
    local of = families.of(sprite)
    local changed = false
    for _, familyID in ipairs(of) do
      if seen[familyID] ~= sprite and (#of == 1 or seen[familyID] == nil) then
        seen[familyID] = sprite
        changed = true
      end
    end
    if changed then
      store.set("seenFamilies", seen)
    end
  end

  -- The src/track/showrules rule of kind's icon for sprite, "buffs", "target" or "player", or of an ability by key,
  -- which names the weapons it shows with. Read only.
  function s.buffRule(kind, sprite)
    return rules[kind][tostring(sprite)] or anyWeapon
  end

  function s.setBuffRule(kind, sprite, rule)
    rules[kind][tostring(sprite)] = not showrules.anyWeapon(rule) and rule or nil
    store.set("auraRules", rules)
  end

  local colourOf, setColour = readColours(store)
  -- Bar colours shown while a colour drag previews them, by style, until the next save.
  local previewStyles = {}

  -- The key the bar colour of a sprite, an ability key or a debuffEntry is saved under: a debuff's is its icon's, so
  -- an added row shares it with the debuff's own row.
  local function colourKey(entry)
    local _, key = savedbuffs.kindOf(entry)
    return tostring(key)
  end

  -- The bar colour picked for the buff under sprite, 0xRRGGBB, or nil for none. Read only.
  function s.buffColour(sprite)
    return colourOf(colourKey(sprite))
  end

  -- The colour of a buff's timer bar in a row whose src/settings/timerbars colourBy is by: the buff's own, or by combat
  -- style its style's, else nil for the row's. entry is the key an added row holds it by, when not its sprite.
  function s.buffTimerColour(sprite, by, entry)
    local own = s.buffColour(entry or sprite)
    if own ~= nil or by ~= "style" then
      return own
    end
    local styleID = buffstyle.of(sprite, s.buffRule(savedbuffs.kindOf(entry or sprite)))
    return styleID and s.styleColour(styleID)
  end

  -- Saves the bar colour of the buff under sprite, nil for the row's, or with preview shows it until the next save
  -- without saving it, as a colour drag does before its release, a nil preview showing the saved one again. Returns
  -- whether it changed.
  function s.setBuffColour(sprite, rgb, preview)
    return setColour(colourKey(sprite), rgb, preview)
  end

  local changedIcons = readIcons(store)

  -- How the player changed the icon of an entry, or nil. The HUD asks for each icon on each tick. Read only.
  function s.buffIcon(entry)
    return changedIcons.any() and changedIcons.get(colourKey(entry)) or nil
  end

  -- Saves a src/settings/tileicon field of an entry's icon, such as its "border", or setting as its own for label id, a
  -- tileicon BUFF_LABELS one, nil for its row's or its game name, or with preview shows it. Both return whether it
  -- changed.
  function s.setBuffIcon(entry, field, value, preview)
    return changedIcons.set(colourKey(entry), field, value, preview)
  end
  function s.setBuffIconLabel(entry, id, setting, preview)
    return changedIcons.setLabel(colourKey(entry), id, setting, preview)
  end

  -- The bar colour of a combat style, one of src/settings/style's STYLE_COLOURS names: the one saved or the game's.
  function s.styleColour(name)
    return previewStyles[name] or styleColours[name] or style.STYLE_COLOURS[name]
  end

  -- Saves a combat style's bar colour, or with preview shows it until the next save. Returns whether it changed.
  function s.setStyleColour(name, rgb, preview)
    if style.STYLE_COLOURS[name] == nil or not fields.rgb(rgb) then
      return false
    end
    if s.styleColour(name) == rgb and (preview or previewStyles[name] == nil) then
      return false
    end
    previewStyles[name] = preview and rgb or nil
    if not preview then
      styleColours[name] = rgb
      store.set("styleColours", styleColours)
    end
    return true
  end

  -- Saves each row's src/settings/timerbars record, keeping only what differs from the defaults.
  local rowEdit = edits.new(function()
    local out = {}
    for _, row in ipairs(buffrows) do
      out[row.name] = timerbars.saving(timers[row.name])
    end
    store.set("auraTimers", out)
  end)

  -- The src/settings/timerbars record of the row called name, built in or added, or nil for none. Read only.
  function s.buffTimers(name)
    local added = s.addedBuffRow(name)
    return added and added.timers or timers[name]
  end

  -- The background or border, by field, of an icon in row, or in none for nil, that has none of its own. kind is
  -- "player" or "target" for a debuff's icon, which takes the border of its kind's row where an added row sets none.
  function s.rowTile(row, field, kind)
    local record, home = s.buffTimers(row), DEBUFF_ROWS[kind]
    if home ~= nil and field == "border" and (record == nil or record.border == "default") then
      record = timers[home]
    end
    return timerbars.tile(record, field, home ~= nil)
  end

  -- Saves one field of row's src/settings/timerbars record, or with preview shows it, and returns whether it changed,
  -- as edits.put.
  function s.setBuffTimer(row, field, value, preview)
    if s.addedBuffRow(row) ~= nil then
      return s.setBuffRowTimer(row, field, value, preview)
    end
    return rowEdit.put("timers", timers[row], field, timerbars.check(field, value), preview)
  end

  return s
end

return savedbuffs
