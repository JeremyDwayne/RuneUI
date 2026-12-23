-- Tracks ability cooldown windows from var changes and builds cooldown group tiles.
-- Pure: src/hud/abilities feeds it var changes and server ticks, and src/game/adapter supplies the just-used ability.
local auras = require("src/track/auras")
local buffmatch = require("src/track/buffmatch")
local ids = require("src/data/ids")
local presets = require("src/data/presets")
local specials = require("src/track/specials")
local spirits = require("src/data/spirits")
local unlocks = require("src/track/unlocks")
local util = require("src/lib/util")

local cooldowns = {}

-- The combat style of the word a cooldown key starts with. Melee abilities go by skill, such as STRENGTH_ASSAULT, but
-- Dismember's cooldown is MELEE_DISMEMBER. DEFENCE and CONSTITUTION abilities belong to no style.
cooldowns.STYLES = {
  MAGIC = "magic",
  NECROMANCY = "necromancy",
  RANGED = "ranged",
  ATTACK = "melee",
  STRENGTH = "melee",
  MELEE = "melee",
}

-- Combat style by COMBATV2_MAINHAND_STYLE, the main-hand weapon's attack type: 1 magic, 5 and 6 melee, 8 to 10
-- ranged, 37 necromancy. 7, an empty main hand, keeps the current style, since it shows for a tick between two
-- weapons.
local ATTACK_STYLES =
  { [1] = "magic", [5] = "melee", [6] = "melee", [8] = "ranged", [9] = "ranged", [10] = "ranged", [37] = "necromancy" }
local NO_FORMS = {}
local NO_STACKS = {}

-- The just-used struct key of an Essence of Finality special, which is also its tile's key. It has no cooldown
-- vars of its own: a stored special with a cooldown starts that special's vars, and one without starts none.
local ESSENCE = ids.ESSENCE_KEY
local NO_COOLDOWN = {}
-- The slot of a weapon special whose weapon has to be equipped first: no key, and not usable.
local UNWORN = { usable = false }
-- The just-used struct key every worn weapon's special reports, which is also the key of the special attack tile.
-- That tile counts the cooldown of the special of the weapon worn now. Each weapon special also has a tile of its
-- own, keyed WEAPON_<NAME>.
local SPECIAL = "CONSTITUTION_SPECIAL_ATTACK"
local WEAPON = ids.WEAPON_KEY
-- Each spirit's conjure and command keys, by either: the action bar's slot holds the conjure until the spirit is up,
-- and the command while it is.
local SPIRITS = {}
for _, spirit in ipairs(spirits.LIST) do
  SPIRITS[spirit.conjure], SPIRITS[spirit.command] = spirit, spirit
end
-- The start of the key of an item's tile, which shows the action bar slot the item sits in.
local ITEM = "ITEM_"
-- The names on item tiles too long for one.
local SHORT = { [SPECIAL] = "Spec", ITEM_VULNERABILITY_BOMB = "Vuln" }
local NECRO_WEAPON = "WEAPON_NECRO_"
-- The icons the action bar shows for the Weapon Special Attack and Essence of Finality abilities, whatever weapon or
-- stored special they use.
local SPECIAL_SLOT = id.Sprite.AIF_ATTRIB_CONSTITUTION_ICONS_1_7
local ESSENCE_SLOT = id.Sprite.COMBAT_ABILITY_ICON_CONSTITUTION_HYDRIX

-- Abilities with two charges once the player has unlocked the second, each recharging on its own timer. The base var
-- pair ends when the first charge returns and the _CHARGE2 pair when the second does.
local CHARGES = { MAGIC_SURGE = true, RANGED_ESCAPE = true }

-- Abilities cast in stages. Each recast opens with COMBATV2_ABILITY_<KEY>_RECAST_<n>_ACTIVE and a short lockout var
-- pair, while the base pair holds the cooldown after the last stage.
local STAGES = ids.STAGES

-- Ticks the global cooldown runs after COMBATV2_GLOBAL_COOLDOWN_START, unless COMBATV2_GLOBAL_COOLDOWN_END
-- names a later tick.
local GLOBAL_TICKS = 3

-- The cooldown var stem of an ability key: COMBATV2_COOLDOWN_<KEY>, but COMBATV2_ABILITY_WEAPON_COOLDOWN_<NAME> for a
-- weapon special keyed WEAPON_<NAME> other than the necromancy armguards'.
local function varStem(key)
  if ids.isWeapon(key) and key:sub(1, #NECRO_WEAPON) ~= NECRO_WEAPON then
    return "COMBATV2_ABILITY_WEAPON_COOLDOWN_" .. key:sub(#WEAPON + 1)
  end
  return "COMBATV2_COOLDOWN_" .. key
end

-- The cooldown vars to read at load for rows, src/track/abilitybook rows: each ability's _START and _END, and a
-- second charge's. One marked untimed has none.
function cooldowns.loadVars(rows)
  local names = {}
  for _, row in ipairs(rows) do
    local stem = varStem(row.key)
    if not row.untimed then
      names[#names + 1] = stem .. "_START"
      names[#names + 1] = stem .. "_END"
    end
    if CHARGES[row.key] then
      names[#names + 1] = stem .. "_CHARGE2_START"
      names[#names + 1] = stem .. "_CHARGE2_END"
    end
  end
  return names
end

-- "MAGIC_SUNSHINE" -> "magic": the combat style a cooldown key belongs to, or nil for a style-free one.
function cooldowns.styleOf(key)
  return cooldowns.STYLES[key:match("^(%u+)_")]
end

-- The key of the ability a tile with key shows with hands, "two", "dual", "one" or nil while unknown: its own, or for a
-- src/data/presets BY_HANDS tile its two-handed one unless dual wielding.
function cooldowns.forHands(key, hands)
  local pair = presets.BY_HANDS[key]
  return pair and (pair[hands] or pair.two) or key
end

-- "MAGIC_SURGE_CHARGE2" -> "MAGIC_SURGE", "MELEE_DISMEMBER_RECAST_1" -> "MELEE_DISMEMBER": the ability a second
-- charge's or recast stage's cooldown key belongs to. Other keys come back unchanged.
function cooldowns.baseKey(key)
  return key:match("^(.+)_CHARGE2$") or key:match("^(.+)_RECAST_%d+$") or key
end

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

-- Seconds left, rounded up so a cooling tile never reads 0. Integer maths avoids 0.6 float error.
local function secondsLeft(ticks)
  return math.ceil(ticks * 6 / 10)
end

-- The ticks one charge of a, what a tracker knows of an ability in CHARGES, takes to return: from the latest use of
-- either charge to the end of the _CHARGE2 pair, which each use moves. The Mobile perk halves it. nil before a use.
local function rechargeTicks(a)
  local used = math.max(a.start or 0, a.chargedStart or 0)
  return used > 0 and a.charged ~= nil and a.charged > used and a.charged - used or nil
end

-- What a tile shows of the charges of a, an ability in CHARGES. Returns each as { remaining, length } in seconds, the
-- soonest back first and remaining 0 for one ready to use, then how many are left, and the ticks one takes. The number
-- is nil with none left, as the time until the next says so, and for a player with one charge. first and second are the
-- ticks until its base and _CHARGE2 pairs end, second nil for that player, and took the length of the base pair.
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
  for _, form in ipairs(a.forms or NO_FORMS) do
    if slots[form.icon] ~= nil then
      return slots[form.icon], form
    end
  end
  if greater ~= nil and a.forms ~= nil and a.forms[greater and 1 or 2].icon == icon then
    return nil, a.forms[greater and 2 or 1]
  end
end

-- The name of the struct that describes ability a while its tile shows icon, for src/game/adapter abilityInfo: that of
-- the form with the icon, such as Greater Sunshine's, or for an icon no form has, such as a cosmetic override's, that
-- of the form the player has. greater is as barSlot takes it.
local function structOf(a, icon, greater)
  for _, form in ipairs(a.forms or NO_FORMS) do
    if form.icon == icon then
      return form.struct or a.struct
    end
  end
  return greater and a.forms ~= nil and a.forms[2].struct or a.struct
end

-- Returns a tracker. onVar takes every numeric var change and onTick runs once per server tick. changed() reports
-- once whether a cooldown, the global cooldown, the queued ability or the weapon style changed since the last call.
-- fromEssence(key), which may be left out, says whether the player uses a weapon special from an Essence of Finality
-- rather than from its weapon, and unlocked is what they have unlocked, a src/track/unlocks, or everything for nil.
function cooldowns.tracker(fromEssence, unlocked)
  unlocked = unlocked or unlocks.create({})
  local abilities = {}
  local special = specials.tracker(abilities)
  local now = nil
  local startedThisTick = {}
  local justUsedSent = false
  local changed = false
  -- The style of the latest styled cooldown to start, and of the worn main-hand weapon.
  local abilityStyle = nil
  local weaponStyle = nil
  -- The global cooldown's start and end ticks, and the queued ability's bar and slot as the game sends them.
  local globalStart = nil
  local globalEnd = nil
  local queuedBar = 0
  local queuedSlot = 0

  -- What is known of the ability with key, made on the first ask.
  local function ability(key)
    abilities[key] = abilities[key] or {}
    return abilities[key]
  end

  local function started(key)
    for _, seen in ipairs(startedThisTick) do
      if seen == key then
        return
      end
    end
    startedThisTick[#startedThisTick + 1] = key
  end

  local tracker = {}

  -- Takes the vars of cooldowns, the global cooldown, the queued ability, recast stages and the main-hand style.
  -- seeding marks a value read at load, which sets its cooldown but neither moves the clock nor counts as the ability
  -- firing.
  function tracker.onVar(name, old, new, seeding)
    -- Sent once per use, with old and new equal when the same ability is used twice in a row.
    if name == "COMBATV2_JUST_USED_ABILITY" then
      justUsedSent = true
      return
    end
    if old == new then
      return
    end
    if name == "COMBATV2_GLOBAL_COOLDOWN_START" then
      -- 0, as a cooldown reset sends, leaves the clock where it was. Any other tick sets it, back as well as on,
      -- since another world's ticks can be behind.
      if new == 0 then
        globalStart = nil
      else
        globalStart = new
        now = new
      end
      changed = true
      return
    end
    if name == "COMBATV2_GLOBAL_COOLDOWN_END" then
      globalEnd = new
      changed = true
      return
    end
    if name == "COMBATV2_QUEUED_BAR" or name == "COMBATV2_QUEUED_SLOT" then
      if name == "COMBATV2_QUEUED_BAR" then
        queuedBar = new
      else
        queuedSlot = new
      end
      changed = true
      return
    end
    if name == "COMBATV2_MAINHAND_STYLE" then
      if new ~= ids.BARE_HANDED then
        weaponStyle = ATTACK_STYLES[new]
      end
      changed = true
      return
    end
    local recastKey, stage = name:match("^COMBATV2_ABILITY_(.+)_RECAST_(%d+)_ACTIVE$")
    if recastKey ~= nil then
      local a = ability(recastKey)
      stage = tonumber(stage)
      if new == 1 then
        a.stage = stage
      elseif a.stage == stage then
        a.stage = nil
      end
      changed = true
      return
    end
    local key, edge = name:match("^COMBATV2_COOLDOWN_(.+)_(%u+)$")
    if key == nil then
      key, edge = name:match("^COMBATV2_ABILITY_WEAPON_COOLDOWN_(.+)_(%u+)$")
      key = key and WEAPON .. key
    end
    if edge ~= "START" and edge ~= "END" then
      return
    end
    changed = true
    -- A second charge's and a recast stage's vars are kept under their ability's key.
    local base = cooldowns.baseKey(key)
    local recast = key:match("_RECAST_%d+$") ~= nil
    local a = ability(base)
    if edge == "START" then
      if key == base then
        a.start = new
      elseif not recast then
        a.chargedStart = new
      end
      -- START holds the tick the ability fired. One behind the clock is a running cooldown another ability shortened,
      -- as Piercing Shot does Snipe's.
      if not seeding and new > 0 and (now == nil or new >= now) then
        now = new
        abilityStyle = cooldowns.styleOf(base) or abilityStyle
        if not recast then
          started(base)
        end
      end
    elseif recast then
      a.lockout = new
    elseif key == base then
      a.finish = new
    else
      a.charged = new
    end
  end

  -- Sets the cooldown var name to value as read at load, for a cooldown that may have been running since before it.
  -- The clock starts at the next global cooldown, so until then the cooldown shows ready.
  function tracker.seedVar(name, value)
    tracker.onVar(name, nil, value, true)
  end

  -- The cooldown that started this tick for the just-used ability: the one with its key, as when an ability starts
  -- several, such as a conjure and its command, or else the only one. A basic attack started none, and an ability with
  -- a tile of its own, or a recast of one, did not start another's. Only the cooldown every combat spell shares takes
  -- the name of a spell with its own tile.
  local function startedBy(info)
    local used = ids.COOLDOWN_KEYS[info.key] or info.key
    for _, key in ipairs(startedThisTick) do
      if key == used then
        return key
      end
    end
    if #startedThisTick ~= 1 or ids.isBasicAttack(used) then
      return nil
    end
    local only = startedThisTick[1]
    return (only == ids.SHARED_SPELL_KEY or abilities[cooldowns.baseKey(used)] == nil) and only or nil
  end

  -- Names a cooldown that started this tick from the just-used ability, which readJustUsed gives as { key, name, icon
  -- } or nil. Returns { key, name, icon } when it named one, for saving.
  function tracker.onTick(readJustUsed)
    -- A just-used var not sent this tick is stale, and one that is can come after the _START change.
    local info = justUsedSent and readJustUsed() or nil
    local key = nil
    if info ~= nil and info.key == ESSENCE then
      -- The cooldown the special started becomes the Essence of Finality tile's for this amulet and weapon style.
      special.essenceUsed(startedThisTick, tracker.style())
      key = ESSENCE
      ability(ESSENCE)
      changed = true
    elseif info ~= nil and info.key == SPECIAL then
      -- Every weapon special reports this one struct, so it names nothing. Its cooldown becomes the special attack
      -- tile's while the weapon is worn.
      special.weaponUsed(startedThisTick)
      changed = true
    elseif info ~= nil then
      key = startedBy(info)
    end
    local learned = nil
    if key ~= nil then
      local a = abilities[key]
      a.name = info.name
      a.icon = info.icon
      learned = { key = key, name = a.name, icon = a.icon }
    end
    startedThisTick = {}
    justUsedSent = false
    special.tick()
    if now ~= nil then
      now = now + 1
    end
    return learned
  end

  function tracker.changed()
    local was = changed
    changed = false
    return was
  end

  -- The queued ability's bar and slot as COMBATV2_QUEUED_BAR and _SLOT hold them, or nil with none queued.
  function tracker.queued()
    if queuedSlot == nil or queuedSlot <= 0 then
      return nil
    end
    return queuedBar, queuedSlot
  end

  -- Sets the worn weapons, a list of { id, name } with the main hand first, as src/game/adapter weapons reads them,
  -- and the Essence of Finality src/track/amulets says is worn, or nil before one is. The same list and amulet again,
  -- as they stay until the gear changes, change nothing.
  function tracker.wear(weapons, essence)
    changed = special.wear(weapons, essence) or changed
  end

  -- The worn weapon's combat style as a STYLES value, else that of the latest started cooldown that has one,
  -- or nil before either.
  function tracker.style()
    return weaponStyle or abilityStyle
  end

  -- Restores names and icons, { [key] = { name, icon, forms, weapon, struct } }. A missing field keeps the one seeded
  -- before, so learned names can follow src/data/presets. forms lists { name, icon, struct } for every form the
  -- ability's bar slot can show, such as Greater Sunshine, weapon names a weapon special's weapon, and struct what
  -- describes the ability where key does not.
  function tracker.seed(saved)
    special.renamed()
    for key, info in pairs(saved) do
      local a = ability(key)
      a.name = info.name or a.name
      a.icon = info.icon or a.icon
      a.forms = info.forms or a.forms
      a.struct = info.struct or a.struct
      a.weapon = info.weapon and info.weapon:lower() or a.weapon
    end
  end

  -- Ticks from now until tick, 0 before the clock starts or with no tick.
  local function ticksTo(tick)
    return (now ~= nil and tick ~= nil) and tick - now or 0
  end

  -- Seconds left and length of the global cooldown at the current server tick, and the tick it started on, or nil
  -- while none runs.
  function tracker.globalCooldown()
    if globalStart == nil then
      return nil
    end
    local finish = (globalEnd ~= nil and globalEnd > globalStart) and globalEnd or globalStart + GLOBAL_TICKS
    local left = ticksTo(finish)
    if left <= 0 then
      return nil
    end
    return left * 6 / 10, (finish - globalStart) * 6 / 10, globalStart
  end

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

  -- The action bar slot of the special attack tile, the Weapon Special Attack slot, or of the Essence of Finality's.
  -- A weapon special's is the Essence of Finality slot when the player uses it from one, and else the Weapon Special
  -- Attack slot while its weapon is worn. UNWORN while it is not, false when no bar holds the slot, and nil for any
  -- other tile.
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

  -- Whether the tile with key shows for slots, as tracker.tiles takes them: an ability's once the player has unlocked
  -- it or while an action bar holds it, and the special attack's, the Essence of Finality's and an item's only while
  -- one does, as no level or unlock says the player has them.
  function tracker.onBar(key, slots)
    if key:sub(1, #ITEM) == ITEM then
      local a = abilities[key]
      return a ~= nil and slots[a.icon] ~= nil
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
    local conjure = keys and abilities[keys.conjure] or NO_COOLDOWN
    local command = keys and abilities[keys.command] or NO_COOLDOWN
    if conjure.icon == nil or command.icon == nil then
      return key
    end
    local up = slots[command.icon] ~= nil
    if not up and slots[conjure.icon] == nil and buffs ~= nil and unlocked.unlocked(keys.command) then
      up = buffmatch.find(buffs, keys.conjure) ~= nil
    end
    return up and keys.command or keys.conjure
  end

  -- The tile model of the ability with key. The rest are as tracker.tiles takes them.
  local function tile(key, slots, stacks, queuedIcon, buffs, debuffs)
    local acting = standsFor(key, slots, buffs)
    local a = abilities[acting] or {}
    local name = a.name or nameFromKey(key)
    local icon = a.icon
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
    elseif CHARGES[key] then
      local second = not unlocked.oneCharge(key) and ticksTo(a.charged) or nil
      charges, count, took = chargesLeft(a, left, second, took)
    elseif STAGES[key] and a.stage ~= nil then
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
      upkeep = auras.upkeep(buff)
    elseif kept and (debuff or left <= 0) then
      upkeep = auras.upkeep(debuff)
    end
    -- Only a buff with a time or a count shows on the tile.
    if buff ~= nil and buff.text == nil then
      buff = nil
    end
    return {
      key = key,
      -- The key of the ability the tile casts now, its own but for a conjure and its command.
      acting = acting,
      name = name,
      initials = initials(name),
      item = key == SPECIAL or ids.isWeapon(key) or key:sub(1, #ITEM) == ITEM,
      short = SHORT[key],
      buff = buff,
      debuff = debuff,
      upkeep = upkeep,
      -- Whether the ability is cast in stages.
      recast = STAGES[key] ~= nil,
      icon = icon,
      keybind = slot and slot.keybind or nil,
      usable = not slot or slot.usable,
      ready = left <= 0,
      remaining = left > 0 and left * 6 / 10 or nil,
      cooldown = took and secondsLeft(took),
      count = count,
      charges = charges,
      stacks = spender,
      queued = waiting ~= nil and slot == waiting,
    }
  end

  -- The name of the struct that describes the ability with key while its tile shows icon, or key with none known.
  function tracker.structOf(key, icon)
    return structOf(abilities[key] or NO_COOLDOWN, icon, unlocked.greater(key)) or key
  end

  -- The name of the ability with key itself, where its tile can stand for another, as a command's does for its conjure.
  function tracker.name(key)
    return (abilities[key] or NO_COOLDOWN).name or nameFromKey(key)
  end

  -- The src/track/auras model of the running buff of the ability with key, found by src/track/buffmatch through
  -- buffs(sprite), or nil while none runs. A custom buff group shows an ability's buff through this.
  function tracker.buff(key, buffs)
    return runningBuff(key, abilities[key] and abilities[key].icon, buffs)
  end

  -- Every icon the buff bar can show the buff of the ability with key under, the likeliest first.
  function tracker.buffSprites(key)
    local a = abilities[key] or {}
    return buffmatch.sprites(key, a.icon, a.forms)
  end

  -- The tile model of each of keys, in order. slots is { [icon sprite] = { keybind, usable } } from the native bars,
  -- stacks a src/track/frames model's byAbility, queuedIcon the icon of the queued ability's slot, and built the
  -- models this update has made by key, which bars share. buffs(sprite) gives the src/track/auras model of a running
  -- buff or nil, and debuffs(sprite) of a debuff on the target, left out with no target.
  function tracker.tiles(keys, slots, stacks, queuedIcon, built, buffs, debuffs)
    built = built or {}
    local tiles = {}
    for i, key in ipairs(keys) do
      if built[key] == nil then
        built[key] = tile(key, slots, stacks or NO_STACKS, queuedIcon, buffs, debuffs)
      end
      tiles[i] = built[key]
    end
    return tiles
  end

  return tracker
end

return cooldowns
