-- The player's abilities: which the game's ability books hold, through src/track/abilitybook, which the player has
-- unlocked, through src/track/unlocks, which are cooling down or queued, through src/track/cooldowns, and which prayers
-- are on, through src/track/prayers.
local abilitybook = require("src/track/abilitybook")
local adapter = require("src/game/adapter")
local amulets = require("src/track/amulets")
local cooldowns = require("src/track/cooldowns")
local ids = require("src/data/ids")
local prayers = require("src/track/prayers")
local presets = require("src/data/presets")
local unlocks = require("src/track/unlocks")

local abilities = {}

-- What holds the struct of the Bone Shield the player has up, which pressing it again takes down.
local SHIELD, SHIELD_UP = "BONE_SHIELD", "COMBATV2_BUFF_NECROMANCY_BONE_SHIELD_ABILITY_STRUCT"

-- saved is src/settings/settings. Returns the functions below, tracker = the src/track/cooldowns tracker, book = the
-- src/track/abilitybook book and unlocks = the src/track/unlocks of the player.
function abilities.create(saved)
  local essences = amulets.follower()
  -- Read one book a server tick after login.
  local book = abilitybook.create({
    book = adapter.abilityBook,
    struct = adapter.abilityStruct,
    largeIcon = adapter.largeIcon,
    hasCooldown = adapter.hasCooldown,
    weapon = adapter.weaponSpecial,
  })
  local unlocked = unlocks.create({
    level = adapter.skillLevel,
    varbit = adapter.varbit,
    var = adapter.playerVar,
    quest = adapter.quest,
    struct = adapter.abilityStruct,
  })
  local praying = prayers.create({ varbit = adapter.varbit, var = adapter.playerVar })
  local tracker = cooldowns.tracker(function(key)
    return saved.fromEssence(key)
  end, unlocked, praying)
  -- Whether the abilities the player has unlocked are read again on the next server tick: after a login, a level that
  -- changed or an unlock var that changed.
  local unlocksStale = false

  tracker.seed(presets.INFO)
  tracker.seed(saved.known())
  tracker.seed(book.pictures(saved.known()))
  -- The var sends no change until it next differs.
  tracker.onVar("COMBATV2_MAINHAND_STYLE", nil, adapter.playerVar("COMBATV2_MAINHAND_STYLE"))
  -- XP sends a change on every hit, and only a level that changed can unlock an ability.
  Event.SkillTransmit.Subscribe("unlocks", function(e)
    if e.oldGameplayLevel ~= e.newGameplayLevel then
      unlocksStale = true
    end
  end)

  local s = { tracker = tracker, book = book, unlocks = unlocked }

  -- Whether the player can use what model, a src/track/cooldowns tile's, shows while the global cooldown runs, so that
  -- the game's action bars never draw it there: a prayer, an item, a button of the familiar's, an ability such as
  -- Surge, or a Bone Shield that is up.
  function s.offGlobal(model)
    local key = model.key
    return ids.isPrayer(key)
      or ids.isItem(key)
      or ids.isFamiliar(key)
      or adapter.offGlobal(tracker.structOf(model.acting or key, model.icon))
      or key:find(SHIELD, 1, true) ~= nil and (adapter.playerVar(SHIELD_UP) or 0) > 0
  end

  function s.onLogin()
    unlocksStale = true
    praying.forget()
    book.retry()
  end

  function s.onVar(name, old, new)
    if old ~= new and unlocked.watches(name) then
      unlocksStale = true
    end
    tracker.onVar(name, old, new)
  end

  -- Reads the next book, or what is unlocked again once that may have changed.
  local function readBook()
    if book.step() then
      unlocked.read(book.rows())
      tracker.seed(book.info())
      tracker.seed(saved.known())
      -- Cooldowns running since before the plugin loaded send no change until they next fire.
      for _, name in ipairs(cooldowns.loadVars(book.rows())) do
        local value = adapter.playerVar(name)
        if type(value) == "number" then
          tracker.seedVar(name, math.floor(value))
        end
      end
    elseif unlocksStale then
      unlocksStale = false
      unlocked.refresh()
    end
  end

  -- Runs each server tick, reading the books only while loggedIn, and saves an ability used that it did not know.
  function s.tick(loggedIn)
    if loggedIn then
      readBook()
    end
    tracker.wear(adapter.weapons(), essences.update(adapter.amuletChange()))
    local learned = tracker.onTick(adapter.justUsed)
    if learned ~= nil then
      saved.learn(learned.key, learned.name, learned.icon)
    end
  end

  return s
end

return abilities
