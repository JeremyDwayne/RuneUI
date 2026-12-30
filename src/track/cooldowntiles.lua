-- What a cooldown bar's tile shows of an ability: its name, icon and key, its cooldown, charges or stage, and its buff
-- or debuff. Pure: adds its functions to a src/track/cooldowns tracker, which follows what is cooling down.
local buffmatch = require("src/track/buffmatch")
local bufftimes = require("src/track/bufftimes")
local ids = require("src/data/ids")
local presets = require("src/data/presets")
local spirits = require("src/data/spirits")
local util = require("src/lib/util")

local cooldowntiles = {}

local NONE = {}
local SPECIAL, ESSENCE = ids.SPECIAL_KEY, ids.ESSENCE_KEY
-- The icons the action bar shows for the Weapon Special Attack and Essence of Finality abilities, whatever weapon or
-- stored special they use.
local SPECIAL_SLOT, ESSENCE_SLOT = presets.INFO[SPECIAL].icon, presets.INFO[ESSENCE].icon
-- The slot of a weapon special whose weapon has to be equipped first: no key, and not usable.
local UNWORN = { usable = false }
-- Each spirit's conjure and command keys, by either: the action bar's slot holds the conjure until the spirit is up,
-- and the command while it is.
local SPIRITS = {}
for _, spirit in ipairs(spirits.LIST) do
  SPIRITS[spirit.conjure], SPIRITS[spirit.command] = spirit, spirit
end
-- The names on item tiles too long for one.
local SHORT = { [SPECIAL] = "Spec", ITEM_VULNERABILITY_BOMB = "Vuln" }

-- "MAGIC_DRAGON_BREATH" -> "Dragon Breath": drops the combat style and title-cases the rest.
local function nameFromKey(key)
  local words = {}
  for word in key:gmatch("[^_]+") do
    words[#words + 1] = util.sentence(word)
  end
  table.remove(words, 1)
  return table.concat(words, " ")
end

-- "Greater Concentrated Blast" -> "GCB", shown on tiles with no icon. Cached by name, since tiles rebuild
-- every tick.
local initialsOf = {}
local function initials(name)
  local cached = initialsOf[name]
  if cached ~= nil then
    return cached
  end
  local letters = {}
  for word in name:gmatch("%S+") do
    letters[#letters + 1] = word:match("%a")
  end
  cached = table.concat(letters):sub(1, 3):upper()
  initialsOf[name] = cached
  return cached
end

-- The ticks one charge of a, what a tracker knows of an ability in ids.CHARGES, takes to return: from the latest use of
-- either charge to the end of the _CHARGE2 pair, which each use moves. The Mobile perk halves it. nil before a use.
local function rechargeTicks(a)
  local used = math.max(a.start or 0, a.chargedStart or 0)
  return used > 0 and a.charged ~= nil and a.charged > used and a.charged - used or nil
end

-- What a tile shows of the charges of a, an ability in ids.CHARGES. Returns each as { remaining, length } in seconds,
-- the soonest back first and remaining 0 for one ready to use, then how many are left, and the ticks one takes. The
-- number is nil with none left, as the time until the next says so, and for a player with one charge. first and
-- second are the ticks until its base and _CHARGE2 pairs end, second nil for that player, and took the length of the
-- base pair.
local function chargesLeft(a, first, second, took)
  local ends, count = { first }, nil
  if second ~= nil then
    ends[2] = math.max(first, second)
    took = rechargeTicks(a) or took
    count = first <= 0 and (second <= 0 and "2" or "1") or nil
  end
  local charges = {}
  for i, ticks in ipairs(ends) do
    ticks = math.max(ticks, 0)
    charges[i] = { remaining = ticks * 6 / 10, length = math.max(took or 1, ticks) * 6 / 10 }
  end
  return charges, count, took
end

-- The action bar slot in slots showing a by icon, else by the first of its forms one shows, with that form. With no
-- such slot, nil and the form the player has where icon is the other's: greater is a src/track/unlocks greater, true or
-- false only for an ability with a base and a greater form.
local function barSlot(a, icon, slots, greater)
  local slot = icon and slots[icon]
  if slot ~= nil then
    return slot
  end
  for _, form in ipairs(a.forms or NONE) do
    if slots[form.icon] ~= nil then
      return slots[form.icon], form
    end
  end
  if greater ~= nil and a.forms ~= nil then
    local base, better = a.forms[1], a.forms[2]
    local has, other = greater and better or base, greater and base or better
    if other.icon == icon then
      return nil, has
    end
  end
end

-- The name of the struct that describes ability a while its tile shows icon, for src/game/adapter abilityInfo: that of
-- the form with the icon, such as Greater Sunshine's, or for an icon no form has, such as a cosmetic override's, that
-- of the form the player has. greater is as barSlot takes it.
local function structOf(a, icon, greater)
  for _, form in ipairs(a.forms or NONE) do
    if form.icon == icon then
      return form.struct or a.struct
    end
  end
  return greater and a.forms ~= nil and a.forms[2].struct or a.struct
end

-- Adds onBar, held, tiles, structOf, name, buff and buffSprites to tracker. abilities is what it knows of each ability
-- by key, special its src/track/specials tracker, ticksTo(tick) the ticks from now until tick, and fromEssence,
-- unlocked and praying are as src/track/cooldowns tracker takes them.
function cooldowntiles.add(tracker, abilities, special, ticksTo, fromEssence, unlocked, praying)
  -- The running buff of the ability with key and icon, found by src/track/buffmatch through buffs(sprite), or nil.
  -- The special attack's is that of a worn weapon's special.
  local function runningBuff(key, icon, buffs)
    if key == SPECIAL then
      for _, worn in ipairs(special.worn()) do
        local a = abilities[worn]
        local buff = buffmatch.find(buffs, worn, a.icon, a.forms)
        if buff ~= nil then
          return buff
        end
      end
      return nil
    end
    return buffmatch.find(buffs, key, icon, abilities[key] and abilities[key].forms)
  end

  -- The action bar slot of the special attack tile, the Weapon Special Attack slot, or of the Essence of Finality's,
  -- or nil when no bar holds it. A weapon special's is the Essence of Finality slot when the player uses it from one,
  -- and else the Weapon Special Attack slot while its weapon is worn: false when no bar holds it, and UNWORN while the
  -- weapon is not worn. nil for any other tile.
  local function specialSlot(key, slots)
    if key == ESSENCE then
      return slots[ESSENCE_SLOT]
    elseif ids.isWeapon(key) then
      if fromEssence ~= nil and fromEssence(key) then
        return slots[ESSENCE_SLOT] or false
      end
      local weapon = abilities[key] and abilities[key].weapon
      if weapon ~= nil and not special.wearing(weapon) then
        return UNWORN
      end
      return slots[SPECIAL_SLOT] or false
    elseif key == SPECIAL then
      return slots[SPECIAL_SLOT]
    end
  end

  -- The icon of the ability or item with key: an item's is that of the action bar slot in slots that holds it, as each
  -- dose of a potion has its own, or else the one last seen.
  local function iconOf(key, slots)
    return slots[key] or (abilities[key] or NONE).icon
  end

  -- Whether the tile with key shows for slots, as tracker.tiles takes them: an ability's once the player has unlocked
  -- it or while an action bar holds it, and the special attack's, the Essence of Finality's and an item's only while
  -- one does, as no level or unlock says the player has them.
  function tracker.onBar(key, slots)
    if ids.isItem(key) then
      return slots[iconOf(key, slots)] ~= nil
    end
    if key == SPECIAL or key == ESSENCE then
      return specialSlot(key, slots) ~= nil
    end
    local a = abilities[key]
    return unlocked.unlocked(key) or a ~= nil and barSlot(a, a.icon, slots) ~= nil
  end

  -- The key of the ability the tile with key stands for: for a conjure or its command, the one the action bar's slot
  -- holds, or with neither on a bar, the command while the spirit's buff runs, once the player has it, and else the
  -- conjure.
  local function standsFor(key, slots, buffs)
    local keys = SPIRITS[key]
    local conjure = keys and abilities[keys.conjure] or NONE
    local command = keys and abilities[keys.command] or NONE
    if conjure.icon == nil or command.icon == nil then
      return key
    end
    local up = slots[command.icon] ~= nil
    if not up and slots[conjure.icon] == nil and buffs ~= nil and unlocked.unlocked(keys.command) then
      up = buffmatch.find(buffs, keys.conjure) ~= nil
    end
    return up and keys.command or keys.conjure
  end

  -- Whether an action bar holds what the tile with key shows, by slots. True too for a tile with no ability to look
  -- for, as Ammo in use.
  function tracker.held(key, slots)
    local slot = specialSlot(key, slots)
    if slot == UNWORN then
      slot = slots[SPECIAL_SLOT]
    elseif slot == nil then
      local acting = standsFor(key, slots)
      local icon = iconOf(acting, slots)
      slot = icon == nil or barSlot(abilities[acting] or NONE, icon, slots)
    end
    return slot ~= nil and slot ~= false
  end

  -- Fills into with the tile model of the ability with key and returns it. The rest are as tracker.tiles takes them.
  local function tile(into, key, slots, stacks, queuedIcon, buffs, debuffs)
    local acting = standsFor(key, slots, buffs)
    local a = abilities[acting] or {}
    local name = a.name or nameFromKey(key)
    local icon = iconOf(acting, slots)
    -- A weapon special with only the shared icon takes its weapon's item, once that weapon has been worn.
    if icon == SPECIAL_SLOT and a.weapon ~= nil then
      a.item = special.wearing(a.weapon) or a.item
      icon = a.item and -a.item or icon
    end
    local timed = a
    if key == SPECIAL then
      timed = special.weaponCooldown()
    elseif key == ESSENCE then
      timed = special.essenceCooldown(tracker.style())
    end
    local left = ticksTo(timed.finish)
    local took = timed.start ~= nil
        and timed.finish ~= nil
        and timed.finish > timed.start
        and timed.finish - timed.start
      or nil
    local count = nil
    local charges = nil
    local spender = stacks[key]
    if spender ~= nil then
      count = tostring(spender.count)
    elseif ids.CHARGES[key] then
      local second = not unlocked.oneCharge(key) and ticksTo(a.charged) or nil
      charges, count, took = chargesLeft(a, left, second, took)
    elseif ids.STAGES[key] and a.stage ~= nil then
      -- An open stage counts down its own lockout, as "2/3", or "2/2" without the last cast unlocked.
      left = ticksTo(a.lockout)
      count = (a.stage + 1) .. "/" .. math.max(a.stage + 1, unlocked.casts(key))
    end
    local slot = specialSlot(key, slots)
    if slot == nil then
      -- With no slot of its own, the tile takes the first form a slot does show, or with none the one the player has.
      local form
      slot, form = barSlot(a, icon, slots, unlocked.greater(key))
      if form ~= nil then
        name, icon = form.name, form.icon
      end
    end
    -- The queued ability's slot, which a weapon special's tile shares with the special attack's.
    local waiting = slots[queuedIcon]
    local buff = buffs and runningBuff(acting, icon, buffs)
    local kept = debuffs and buffmatch.DEBUFFS[key]
    local debuff = kept and debuffs(kept) or nil
    -- Whether what the ability keeps up is on: the spirits, or a debuff, missing only once the ability is ready.
    local upkeep = nil
    if buffs and icon == spirits.ARMY then
      upkeep = bufftimes.upkeep(buff)
    elseif kept and (debuff or left <= 0) then
      upkeep = bufftimes.upkeep(debuff)
    end
    local on = praying and praying.on(key)
    -- Only a buff with a time, a count or another value shows on the tile. An item's with none, such as a scripture's,
    -- says that the item is on.
    if buff ~= nil and buff.text == nil then
      buff = nil
      if ids.isItem(key) then
        on = true
      end
    end
    into.key, into.name, into.initials, into.short = key, name, initials(name), SHORT[key]
    -- The key of the ability the tile casts now, its own but for a conjure and its command.
    into.acting = acting
    into.item = key == SPECIAL or ids.isWeapon(key) or ids.isItem(key)
    into.buff, into.debuff, into.upkeep = buff, debuff, upkeep
    -- Whether a prayer or a curse is on, and true for an item that is, else nil.
    into.on = on
    -- Whether the ability is cast in stages.
    into.recast = ids.STAGES[key] ~= nil
    -- The icon, and its larger picture to draw in its place, or nil.
    into.icon, into.large = icon, icon == a.icon and a.large or nil
    into.keybind, into.usable = slot and slot.keybind or nil, not slot or slot.usable
    into.ready, into.remaining = left <= 0, left > 0 and left * 6 / 10 or nil
    into.cooldown = took and math.ceil(took * 6 / 10)
    into.count, into.charges, into.stacks = count, charges, spender
    into.queued = waiting ~= nil and slot == waiting
    -- Its slot on the main action bar, which revolution counts by.
    into.main = slot and slot.main or nil
    return into
  end

  -- The name of the struct that describes the ability with key while its tile shows icon, or key with none known.
  function tracker.structOf(key, icon)
    return structOf(abilities[key] or NONE, icon, unlocked.greater(key)) or key
  end

  -- The name of the ability with key itself, where its tile can stand for another, as a command's does for its conjure.
  function tracker.name(key)
    return (abilities[key] or NONE).name or nameFromKey(key)
  end

  -- The src/track/bufftimes model of the running buff of the ability with key, found by src/track/buffmatch through
  -- buffs(sprite), or nil while none runs. An added buff row shows an ability's buff through this.
  function tracker.buff(key, buffs)
    return runningBuff(key, abilities[key] and abilities[key].icon, buffs)
  end

  -- Every icon the buff bar can show the buff of the ability with key under, the likeliest first.
  function tracker.buffSprites(key)
    local a = abilities[key] or {}
    return buffmatch.sprites(key, a.icon, a.forms)
  end

  -- The tile model of each of keys, in order. slots is what src/game/adapter barSlots gives of the native bars, stacks
  -- a src/track/frames model's byAbility, queuedIcon the icon of the queued ability's slot, and built the
  -- models this update has made by key, which bars share. buffs(sprite) gives the src/track/bufftimes model of a
  -- running buff or nil, and debuffs(sprite) of a debuff on the target, left out with no target. spare, optional, holds
  -- models by key that are filled again.
  function tracker.tiles(keys, slots, stacks, queuedIcon, built, buffs, debuffs, spare)
    built = built or {}
    local tiles = {}
    for i, key in ipairs(keys) do
      if built[key] == nil then
        built[key] = tile(spare and spare[key] or {}, key, slots, stacks or NONE, queuedIcon, buffs, debuffs)
      end
      tiles[i] = built[key]
    end
    return tiles
  end
end

return cooldowntiles
