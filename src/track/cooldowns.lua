-- Tracks which abilities are cooling down, queued or in a stage from var changes, and src/track/cooldowntiles builds
-- the tiles of cooldown bars from it. Pure: src/hud/abilities feeds it var changes and server ticks, and
-- src/game/adapter supplies the just-used ability.
local cooldowntiles = require("src/track/cooldowntiles")
local ids = require("src/data/ids")
local presets = require("src/data/presets")
local specials = require("src/track/specials")
local unlocks = require("src/track/unlocks")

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

-- The just-used struct key of an Essence of Finality special, which is also its tile's key. It has no cooldown
-- vars of its own: a stored special with a cooldown starts that special's vars, and one without starts none.
local ESSENCE = ids.ESSENCE_KEY
-- The just-used struct key every worn weapon's special reports, which is also the key of the special attack tile.
-- That tile counts the cooldown of the special of the weapon worn now. Each weapon special also has a tile of its
-- own, keyed WEAPON_<NAME>.
local SPECIAL = ids.SPECIAL_KEY
local WEAPON = ids.WEAPON_KEY
local NECRO_WEAPON = "WEAPON_NECRO_"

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
    if ids.CHARGES[row.key] then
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

-- Returns a tracker, with the functions of src/track/cooldowntiles. onVar takes every numeric var change and onTick
-- runs once per server tick. changed() reports once whether a cooldown, the global cooldown, the queued ability, the
-- weapon style or a prayer changed since the last call. fromEssence(key), which may be left out, says whether the
-- player uses a weapon special from an Essence of Finality rather than from its weapon, unlocked is what they have
-- unlocked, a src/track/unlocks, or everything for nil, and praying is the src/track/prayers that says which prayers
-- are on, or nil.
function cooldowns.tracker(fromEssence, unlocked, praying)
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

  -- What is known of the ability with key, made on the first ask. Each field is nil until known:
  -- start, finish           the ticks its last cooldown started and ends on
  -- chargedStart, charged   the same for its second charge
  -- stage, lockout          the recast it is ready for, and the tick the player can no longer use that from
  -- item                    for a weapon's special, the item last worn that has it
  -- name, icon, forms, struct, weapon   as tracker.seed takes them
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
    changed = praying ~= nil and praying.onVar(name) or changed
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

  -- Sets the worn weapons, as src/game/adapter weapons reads them, and the Essence of Finality src/track/amulets says
  -- is worn, or nil before one is. The same list and amulet again, as they stay until the gear changes, change nothing.
  function tracker.wear(weapons, essence)
    changed = special.wear(weapons, essence) or changed
  end

  -- The worn weapon's combat style as a STYLES value, else that of the latest started cooldown that has one,
  -- or nil before either.
  function tracker.style()
    return weaponStyle or abilityStyle
  end

  -- Restores names and icons, { [key] = { name, icon, large, forms, weapon, struct } }. A missing field keeps the one
  -- seeded before, so learned names can follow src/data/presets. large is a larger picture of icon, forms lists { name,
  -- icon, struct } for every form the ability's bar slot can show, such as Greater Sunshine, weapon names a weapon
  -- special's weapon, and struct what describes the ability where key does not.
  function tracker.seed(saved)
    special.renamed()
    for key, info in pairs(saved) do
      local a = ability(key)
      a.name = info.name or a.name
      a.icon = info.icon or a.icon
      a.large = info.large or a.large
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

  cooldowntiles.add(tracker, abilities, special, ticksTo, fromEssence, unlocked, praying)
  return tracker
end

return cooldowns
