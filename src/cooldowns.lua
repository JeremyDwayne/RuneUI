-- Tracks ability cooldown windows from var changes and builds cooldown group tiles.
-- Pure: main.lua feeds it var changes and server ticks, and src/adapter supplies the just-used ability.
local auras = require("src/auras")
local buffmatch = require("src/buffmatch")
local spirits = require("src/spirits")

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
local BARE_HANDED = 7
local NO_FORMS = {}
local NO_STACKS = {}

-- The just-used struct key of an Essence of Finality special, which is also its tile's key. It has no cooldown
-- vars of its own: a stored special with a cooldown starts that special's vars, and one without starts none.
local ESSENCE = "CONSTITUTION_ALCHEMICAL_HYDRIX_AMULET"
local NO_AMULET = {}
local NO_COOLDOWN = {}
-- The slot of a weapon special whose weapon has to be equipped first: no key, and not usable.
local UNWORN = { usable = false }
-- The just-used struct key every worn weapon's special reports, which is also the key of the special attack tile. That
-- tile counts the cooldown of the special of the weapon worn now. Each weapon special also has a tile of its own,
-- keyed WEAPON_<NAME>.
local SPECIAL = "CONSTITUTION_SPECIAL_ATTACK"
local WEAPON = "WEAPON_"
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

-- Abilities with two charges, each recharging on its own timer of RECHARGE_TICKS. The base var pair ends when
-- the first charge returns and the _CHARGE2 pair when the second does.
local CHARGES = { MAGIC_SURGE = true, RANGED_ESCAPE = true }
local RECHARGE_TICKS = 17

-- Abilities cast in stages, by stage count. Each recast opens with COMBATV2_ABILITY_<KEY>_RECAST_<n>_ACTIVE
-- and a short lockout var pair, while the base pair holds the cooldown after the last stage.
local RECASTS = { NECROMANCY_SPECTRAL_SCYTHE = 3, MELEE_DISMEMBER = 3 }

-- Ticks the global cooldown runs after COMBATV2_GLOBAL_COOLDOWN_START, unless COMBATV2_GLOBAL_COOLDOWN_END
-- names a later tick.
local GLOBAL_TICKS = 3

-- The cooldown var stem of an ability key: COMBATV2_COOLDOWN_<KEY>, but COMBATV2_ABILITY_WEAPON_COOLDOWN_<NAME> for a
-- weapon special keyed WEAPON_<NAME> other than the necromancy armguards'.
local function varStem(key)
  if key:sub(1, #WEAPON) == WEAPON and key:sub(1, #NECRO_WEAPON) ~= NECRO_WEAPON then
    return "COMBATV2_ABILITY_WEAPON_COOLDOWN_" .. key:sub(#WEAPON + 1)
  end
  return "COMBATV2_COOLDOWN_" .. key
end

-- The cooldown vars to read at load for rows, src/abilitybook rows: each ability's _START and _END, and a second
-- charge's. One marked untimed has none.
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

-- "MAGIC_SURGE_CHARGE2" -> "MAGIC_SURGE", "MELEE_DISMEMBER_RECAST_1" -> "MELEE_DISMEMBER": the ability a second
-- charge's or recast stage's cooldown key belongs to. Other keys come back unchanged.
function cooldowns.baseKey(key)
  return key:match("^(.+)_CHARGE2$") or key:match("^(.+)_RECAST_%d+$") or key
end

-- "MAGIC_DRAGON_BREATH" -> "Dragon Breath": drops the combat style and title-cases the rest.
local function nameFromKey(key)
  local words = {}
  for word in key:gmatch("[^_]+") do
    words[#words + 1] = word:sub(1, 1) .. word:sub(2):lower()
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

-- Returns a tracker. onVar takes every numeric var change, onTick runs once per server tick with a
-- function returning the just-used ability as { key, name, icon } or nil, and returns what it learned.
-- changed() reports once whether a cooldown, the global cooldown, the queued ability or the weapon style changed
-- since the last call. fromEssence(key), which may be left out, says whether the player uses a weapon special from an
-- Essence of Finality rather than from its weapon.
function cooldowns.tracker(fromEssence)
  local abilities = {}
  local order = {}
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

  -- By Essence of Finality, as src/amulets follows them, then by weapon style, the cooldown key its last special
  -- started, or false for a special that started none. A use before the style is known is filed under ESSENCE, which a
  -- style with no use of its own falls back to.
  local essenceStored = setmetatable({}, { __mode = "k" })
  -- The Essence of Finality worn, or last worn under another necklace, or NO_AMULET before one reads.
  local amulet = NO_AMULET
  -- The one worn before it, when it was put on this tick, or nil.
  local takenOff = nil
  -- The worn weapons as { id, name } with the name in lower case, the list wear last took them from, and by weapon id
  -- the cooldown key its last special started, or false for a special that started none.
  local worn = {}
  local wornFrom = nil
  -- The keys of the worn weapons' specials, or nil until next asked for.
  local wornSpecials = nil
  local specialOf = {}

  local fired = {}

  local function ability(key)
    abilities[key] = abilities[key] or {}
    if not fired[key] then
      fired[key] = true
      order[#order + 1] = key
    end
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

  -- A _START var holds the server tick its ability fired, which also moves the clock on. One behind the clock is a
  -- running cooldown another ability shortened, as Piercing Shot does Snipe's, so nothing started. Weapon
  -- specials such as Instability use COMBATV2_ABILITY_WEAPON_COOLDOWN_<NAME> vars and take the key
  -- WEAPON_<NAME>. A second charge's and a recast stage's vars fold into their ability's key, and a stage's
  -- start does not count as the ability starting. COMBATV2_MAINHAND_STYLE sets the weapon's style. The global
  -- cooldown's START sets the clock, back as well as on, since another world's ticks can be behind. A START of 0, as
  -- a cooldown reset sends, ends the global cooldown and leaves the clock where it was.
  -- COMBATV2_QUEUED_BAR and _SLOT name the queued ability. seeding marks a value read at load, which sets its
  -- cooldown but neither moves the clock nor counts as the ability firing.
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
      if new ~= BARE_HANDED then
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
      key = key and "WEAPON_" .. key
    end
    if edge ~= "START" and edge ~= "END" then
      return
    end
    changed = true
    local base = cooldowns.baseKey(key)
    local recast = key:match("_RECAST_%d+$") ~= nil
    local a
    if seeding then
      a = abilities[base] or {}
      abilities[base] = a
    else
      a = ability(base)
    end
    if edge == "START" then
      if key == base then
        a.start = new
      end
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

  -- The cooldown that started this tick for the just-used ability: the only one, or the one whose key
  -- matches the struct's when an ability starts several, such as a conjure and its command.
  local function startedBy(info)
    if #startedThisTick == 1 then
      return startedThisTick[1]
    end
    for _, key in ipairs(startedThisTick) do
      if key == info.key then
        return key
      end
    end
  end

  -- The weapon special cooldown that started this tick, or false for a special that starts none. Another ability's
  -- cooldown, such as Surge's, can start on the same tick.
  local function specialStarted()
    for _, key in ipairs(startedThisTick) do
      if key:sub(1, #WEAPON) == WEAPON then
        return key
      end
    end
    return false
  end

  -- The Essence of Finality whose special, which started the cooldown special or false for none, was used this tick in
  -- style. On the tick one amulet replaces another, that is the one taken off when either's last special says so.
  local function essenceUser(special, style)
    if takenOff ~= nil then
      local before = (essenceStored[takenOff] or NO_COOLDOWN)[style]
      local after = (essenceStored[amulet] or NO_COOLDOWN)[style]
      if after ~= special and (before == special or before == nil and after ~= nil) then
        return takenOff
      end
    end
    return amulet
  end

  -- Files special, which user's special started in style or false for none, under user. When another amulet of its
  -- colour is the one known for it and user for another, the two were swapped unseen, as beside other gear on one
  -- tick, so what is known of each goes to the other.
  local function fileEssence(user, special, style)
    local known = essenceStored[user]
    if known ~= nil and known[style] ~= nil and known[style] ~= special then
      for other, stored in pairs(essenceStored) do
        if other ~= user and other.item == user.item and stored[style] == special then
          essenceStored[user], essenceStored[other] = stored, known
          return
        end
      end
    end
    essenceStored[user] = known or {}
    essenceStored[user][style] = special
  end

  -- Names a cooldown that started this tick from the just-used ability, read here because it can be sent after the
  -- _START change. A just-used var not sent this tick is stale, so the cooldown keeps its earlier name. An Essence of
  -- Finality special takes the name on its own key, and the cooldown it started, if any, becomes its tile's for the
  -- amulet worn in the worn weapon's style. A worn weapon's special names nothing, since every special reports the
  -- same struct, and the cooldown it started, if any, becomes the special attack tile's while that weapon is worn.
  -- Returns { key, name, icon } when it named one, for saving.
  function tracker.onTick(readJustUsed)
    local info = justUsedSent and readJustUsed() or nil
    local key = nil
    if info ~= nil and info.key == ESSENCE then
      local special, style = specialStarted(), tracker.style() or ESSENCE
      fileEssence(essenceUser(special, style), special, style)
      key = ESSENCE
      ability(ESSENCE)
      changed = true
    elseif info ~= nil and info.key == SPECIAL then
      if worn[1] ~= nil then
        specialOf[worn[1].id] = specialStarted()
      end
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
    takenOff = nil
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

  -- Sets the worn weapons, a list of { id, name } with the main hand first, as src/adapter weapons reads them, and the
  -- Essence of Finality src/amulets says is worn, or nil before one is. The same list and amulet again, as they stay
  -- until the gear changes, change nothing.
  function tracker.wear(weapons, essence)
    if essence ~= nil and essence ~= amulet then
      takenOff, amulet = amulet, essence
      changed = true
    end
    if weapons == wornFrom then
      return
    end
    wornFrom = weapons
    worn = {}
    for i, weapon in ipairs(weapons or {}) do
      worn[i] = { id = weapon.id, name = weapon.name:lower() }
    end
    wornSpecials = nil
    changed = true
  end

  -- The worn weapon's combat style as a STYLES value, else that of the latest started cooldown that has one,
  -- or nil before either.
  function tracker.style()
    return weaponStyle or abilityStyle
  end

  -- Restores names and icons, { [key] = { name, icon, forms, weapon } }, without adding to known(). A missing field
  -- keeps the one seeded before, so learned names can follow src/presets. forms lists { name, icon } for
  -- every form the ability's bar slot can show, such as Greater Sunshine, and weapon names a weapon special's weapon.
  function tracker.seed(saved)
    wornSpecials = nil
    for key, info in pairs(saved) do
      local a = abilities[key] or {}
      abilities[key] = a
      a.name = info.name or a.name
      a.icon = info.icon or a.icon
      a.forms = info.forms or a.forms
      a.weapon = info.weapon and info.weapon:lower() or a.weapon
    end
  end

  -- Ability keys such as "MAGIC_DRAGON_BREATH" in the order they first fired.
  function tracker.known()
    return { table.unpack(order) }
  end

  -- Ticks from now until tick, 0 before the clock starts or with no tick.
  local function ticksTo(tick)
    return (now ~= nil and tick ~= nil) and tick - now or 0
  end

  -- Seconds left and length of the global cooldown at the current server tick, and the tick it started on, or nil while
  -- none runs.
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

  -- The keys of the specials whose weapon's name is in a worn weapon's name, so an augmented one matches too.
  local function specialsWorn()
    if wornSpecials == nil then
      wornSpecials = {}
      for _, weapon in ipairs(worn) do
        for key, a in pairs(abilities) do
          if a.weapon ~= nil and key:sub(1, #WEAPON) == WEAPON and weapon.name:find(a.weapon, 1, true) then
            wornSpecials[#wornSpecials + 1] = key
          end
        end
      end
    end
    return wornSpecials
  end

  -- The weapon special cooldown the special attack tile counts: the one a worn weapon's last special started, or
  -- before its first special, such as after a reload, that of the special found by its weapon's name. A weapon whose
  -- special has no cooldown counts none.
  local function specialCooldown()
    for _, weapon in ipairs(worn) do
      local stored = specialOf[weapon.id]
      if stored ~= nil then
        return stored and abilities[stored] or NO_COOLDOWN
      end
    end
    return abilities[specialsWorn()[1]] or NO_COOLDOWN
  end

  -- The running buff of the ability with key and icon, found by src/buffmatch through buffs(sprite), or nil. The
  -- special attack's is that of a worn weapon's special.
  local function runningBuff(key, icon, buffs)
    if key == SPECIAL then
      for _, special in ipairs(specialsWorn()) do
        local a = abilities[special]
        local buff = buffmatch.find(buffs, special, a.icon, a.forms)
        if buff ~= nil then
          return buff
        end
      end
      return nil
    end
    return buffmatch.find(buffs, key, icon, abilities[key] and abilities[key].forms)
  end

  -- The item id of the worn weapon whose name holds name, in lower case, or nil with none worn.
  local function wearing(name)
    for _, weapon in ipairs(worn) do
      if weapon.name:find(name, 1, true) then
        return weapon.id
      end
    end
  end

  -- The action bar slot of the special attack tile, the Weapon Special Attack slot, or of the Essence of Finality's.
  -- A weapon special's is the Essence of Finality slot when the player uses it from one, and else the Weapon Special
  -- Attack slot while its weapon is worn. UNWORN while it is not, false when no bar holds the slot, and nil for any
  -- other tile.
  local function specialSlot(key, slots)
    if key == ESSENCE then
      return slots[ESSENCE_SLOT]
    elseif key:sub(1, #WEAPON) == WEAPON then
      if fromEssence ~= nil and fromEssence(key) then
        return slots[ESSENCE_SLOT] or false
      end
      local weapon = abilities[key] and abilities[key].weapon
      if weapon ~= nil and not wearing(weapon) then
        return UNWORN
      end
      return slots[SPECIAL_SLOT] or false
    elseif key == SPECIAL then
      return slots[SPECIAL_SLOT]
    end
  end

  -- Whether the tile with key shows for slots, as tracker.tiles takes them: the special attack's, the Essence of
  -- Finality's and an item's only while an action bar holds them, as no level or unlock says the player has them.
  function tracker.onBar(key, slots)
    if key:sub(1, #ITEM) == ITEM then
      local a = abilities[key]
      return a ~= nil and slots[a.icon] ~= nil
    end
    return key ~= SPECIAL and key ~= ESSENCE or specialSlot(key, slots) ~= nil
  end

  -- The key of the ability the tile with key stands for: for a conjure or its command, the one the action bar's slot
  -- holds, or with neither on a bar, the command while the spirit's buff runs and else the conjure.
  local function standsFor(key, slots, buffs)
    local keys = SPIRITS[key]
    local conjure = keys and abilities[keys.conjure] or NO_COOLDOWN
    local command = keys and abilities[keys.command] or NO_COOLDOWN
    if conjure.icon == nil or command.icon == nil then
      return key
    end
    local up = slots[command.icon] ~= nil
    if not up and slots[conjure.icon] == nil and buffs ~= nil then
      up = buffmatch.find(buffs, keys.conjure) ~= nil
    end
    return up and keys.command or keys.conjure
  end

  -- The tile model of the ability with key, as tracker.tiles describes it.
  local function tile(key, slots, stacks, queuedIcon, buffs, debuffs)
    local acting = standsFor(key, slots, buffs)
    local a = abilities[acting] or {}
    local name = a.name or nameFromKey(key)
    local icon = a.icon
    -- A weapon special with only the shared icon takes its weapon's item, once that weapon has been worn.
    if icon == SPECIAL_SLOT and a.weapon ~= nil then
      a.item = wearing(a.weapon) or a.item
      icon = a.item and -a.item or icon
    end
    local timed = a
    if key == SPECIAL then
      timed = specialCooldown()
    elseif key == ESSENCE then
      local byStyle = essenceStored[amulet] or NO_COOLDOWN
      local stored = byStyle[tracker.style() or ESSENCE]
      if stored == nil then
        stored = byStyle[ESSENCE]
      end
      timed = abilities[stored] or NO_COOLDOWN
    end
    local left = ticksTo(timed.finish)
    local cooldown = (timed.start ~= nil and timed.finish ~= nil and timed.finish > timed.start)
        and secondsLeft(timed.finish - timed.start)
      or nil
    local count = nil
    local charges = nil
    local recharge = nil
    local spender = stacks[key]
    if spender ~= nil then
      count = tostring(spender.count)
    elseif CHARGES[key] then
      local second = ticksTo(a.charged)
      charges = 2
      if left > 0 then
        charges = 0
      elseif second > 0 then
        charges = 1
      end
      count = tostring(charges)
      if charges < 2 then
        local returning = charges == 0 and left or second
        recharge = { remaining = returning * 6 / 10, length = RECHARGE_TICKS * 6 / 10 }
      end
      cooldown = secondsLeft(RECHARGE_TICKS)
    elseif RECASTS[key] and a.stage ~= nil then
      left = ticksTo(a.lockout)
      count = (a.stage + 1) .. "/" .. RECASTS[key]
    end
    local slot = specialSlot(key, slots)
    if slot == nil then
      slot = icon and slots[icon]
    end
    for _, form in ipairs(slot == nil and a.forms or NO_FORMS) do
      if slots[form.icon] ~= nil then
        name = form.name
        icon = form.icon
        slot = slots[form.icon]
        break
      end
    end
    local buff = buffs and runningBuff(acting, icon, buffs)
    local kept = debuffs and buffmatch.DEBUFFS[key]
    local debuff = kept and debuffs(kept) or nil
    local upkeep = nil
    if buffs and icon == spirits.ARMY then
      upkeep = auras.upkeep(buff)
    elseif kept and (debuff or left <= 0) then
      upkeep = auras.upkeep(debuff)
    end
    if buff ~= nil and buff.text == nil then
      buff = nil
    end
    return {
      key = key,
      acting = acting,
      name = name,
      initials = initials(name),
      item = key == SPECIAL or key:sub(1, #WEAPON) == WEAPON or key:sub(1, #ITEM) == ITEM,
      short = SHORT[key],
      buff = buff,
      debuff = debuff,
      upkeep = upkeep,
      recast = RECASTS[key] ~= nil,
      icon = icon,
      keybind = slot and slot.keybind or nil,
      usable = not slot or slot.usable,
      ready = left <= 0,
      remaining = left > 0 and left * 6 / 10 or nil,
      cooldown = cooldown,
      count = count,
      charges = charges,
      recharge = recharge,
      stacks = spender,
      queued = queuedIcon ~= nil and icon == queuedIcon,
    }
  end

  -- The src/auras model of the running buff of the ability with key, found by src/buffmatch through buffs(sprite),
  -- or nil while none runs. A custom buff group shows an ability's buff through this.
  function tracker.buff(key, buffs)
    return runningBuff(key, abilities[key] and abilities[key].icon, buffs)
  end

  -- keys: ability keys in display order. slots: { [iconSpriteID] = { keybind, usable } } from the native
  -- bars. A tile whose icon no slot shows takes the name, icon and slot of the first form a slot does show.
  -- A tile with no matching slot counts as usable. A conjure's tile and its command's are both the one of the two
  -- that can be cast, whose key is acting, which for any other tile is its own key. A charge ability's tile is ready
  -- while a charge is left, with charges and count its charges left and, below two, recharge = { remaining, length }
  -- in seconds for the next charge. A recast ability's tile counts down its stage lockout while a stage is open, with
  -- count such as "2/3". stacks: a src/frames resource model's byAbility, whose row a spender ability's tile shows as
  -- count and stacks.
  -- queuedIcon: the icon of the action bar slot whose ability is queued, which marks its tile queued.
  -- The Essence of Finality's tile counts the cooldown the worn amulet's special started in the worn weapon's style.
  -- built: the models already built for this update by key, so bars that share an ability share its model.
  -- buffs(sprite): the src/auras buff model of a running buff on the game's buff bar, or nil. A tile whose ability's
  -- buff runs with a time or a count carries that model as buff, found by src/buffmatch.
  -- debuffs(sprite): the src/auras model of a debuff on the target, or nil, which a tile whose ability leaves one
  -- carries as debuff; left out with no target. A tile whose ability's effect is to be kept up, the spirits or such a
  -- debuff, carries its src/auras upkeep state as upkeep, a debuff missing only once the ability is off cooldown.
  -- recast marks an ability cast in stages.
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
