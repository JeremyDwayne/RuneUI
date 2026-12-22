-- Tracks the weapon specials the player can use: those of the worn weapons, and the one each Essence of Finality
-- stores. Pure: src/track/cooldowns tells it what started and what is worn, and asks which cooldown its special attack
-- and Essence of Finality tiles count.
local ids = require("src/data/ids")

local specials = {}

local NO_AMULET = {}
local NO_COOLDOWN = {}
-- What a use before the weapon's style is known is filed under, which a style with no use of its own falls back to.
local ANY_STYLE = "any"

-- abilities is what src/track/cooldowns knows of each ability by key, its weapon the lower case name of the weapon a
-- special is of. Returns the functions below.
function specials.tracker(abilities)
  -- By Essence of Finality, as src/track/amulets follows them, then by weapon style, the cooldown key its last special
  -- started, or false for a special that started none.
  local stored = setmetatable({}, { __mode = "k" })
  -- The Essence of Finality worn, or last worn under another necklace, or NO_AMULET before one reads.
  local amulet = NO_AMULET
  -- The one worn before it, when it was put on this tick, or nil.
  local takenOff = nil
  -- The worn weapons as { id, name } with the name in lower case, the list wear last took them from, and by weapon id
  -- the cooldown key its last special started, or false for a special that started none.
  local worn = {}
  local wornFrom = nil
  local specialOf = {}
  -- The keys of the worn weapons' specials, or nil until next asked for.
  local wornKeys = nil

  local s = {}

  -- Sets what is worn, as the cooldown tracker's wear takes it. Returns whether that changed anything.
  function s.wear(weapons, essence)
    local changed = false
    if essence ~= nil and essence ~= amulet then
      takenOff, amulet = amulet, essence
      changed = true
    end
    if weapons == wornFrom then
      return changed
    end
    wornFrom = weapons
    worn = {}
    for i, weapon in ipairs(weapons or {}) do
      worn[i] = { id = weapon.id, name = weapon.name:lower() }
    end
    wornKeys = nil
    return true
  end

  -- Looks the worn weapons' specials up again, as after abilities gained a weapon's name.
  function s.renamed()
    wornKeys = nil
  end

  -- Ends the server tick.
  function s.tick()
    takenOff = nil
  end

  -- The weapon special in started, the keys of the cooldowns that started this tick, or false for a special that
  -- starts none. Another ability's cooldown, such as Surge's, can start on the same tick.
  local function specialIn(started)
    for _, key in ipairs(started) do
      if ids.isWeapon(key) then
        return key
      end
    end
    return false
  end

  -- Files the special in started as the main-hand weapon's.
  function s.weaponUsed(started)
    if worn[1] ~= nil then
      specialOf[worn[1].id] = specialIn(started)
    end
  end

  -- The Essence of Finality whose special, which started the cooldown special or false for none, was used this tick
  -- in style. On the tick one amulet replaces another, that is the one taken off when either's last special says so.
  local function essenceUser(special, style)
    if takenOff ~= nil then
      local before = (stored[takenOff] or NO_COOLDOWN)[style]
      local after = (stored[amulet] or NO_COOLDOWN)[style]
      if after ~= special and (before == special or before == nil and after ~= nil) then
        return takenOff
      end
    end
    return amulet
  end

  -- Files the special in started as the one stored for the weapon style, nil before one is known, in the Essence of
  -- Finality that used it. When another amulet of its colour is the one known for that special and it for another, the
  -- two were swapped unseen, as beside other gear on one tick, so what is known of each goes to the other.
  function s.essenceUsed(started, style)
    style = style or ANY_STYLE
    local special = specialIn(started)
    local user = essenceUser(special, style)
    local known = stored[user]
    if known ~= nil and known[style] ~= nil and known[style] ~= special then
      for other, theirs in pairs(stored) do
        if other ~= user and other.item == user.item and theirs[style] == special then
          stored[user], stored[other] = theirs, known
          return
        end
      end
    end
    stored[user] = known or {}
    stored[user][style] = special
  end

  -- The keys of the specials whose weapon's name is in a worn weapon's name, so an augmented one matches too.
  function s.worn()
    if wornKeys == nil then
      wornKeys = {}
      for _, weapon in ipairs(worn) do
        for key, a in pairs(abilities) do
          if a.weapon ~= nil and ids.isWeapon(key) and weapon.name:find(a.weapon, 1, true) then
            wornKeys[#wornKeys + 1] = key
          end
        end
      end
    end
    return wornKeys
  end

  -- The item id of the worn weapon whose name holds name, in lower case, or nil with none worn.
  function s.wearing(name)
    for _, weapon in ipairs(worn) do
      if weapon.name:find(name, 1, true) then
        return weapon.id
      end
    end
  end

  -- The entry of abilities whose cooldown the special attack tile counts, an empty one for none: the one a worn
  -- weapon's last special started, or before its first special, such as after a reload, that of the special found by
  -- its weapon's name.
  function s.weaponCooldown()
    for _, weapon in ipairs(worn) do
      local last = specialOf[weapon.id]
      if last ~= nil then
        return last and abilities[last] or NO_COOLDOWN
      end
    end
    return abilities[s.worn()[1]] or NO_COOLDOWN
  end

  -- The entry of abilities whose cooldown the Essence of Finality tile counts, an empty one for none: the one the
  -- worn amulet's last special started in the weapon style.
  function s.essenceCooldown(style)
    local byStyle = stored[amulet] or NO_COOLDOWN
    local last = byStyle[style or ANY_STYLE]
    if last == nil then
      last = byStyle[ANY_STYLE]
    end
    return abilities[last] or NO_COOLDOWN
  end

  return s
end

return specials
