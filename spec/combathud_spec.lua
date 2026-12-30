-- Loaded before the fake, whose id table holds fewer kinds of names than the game interfaces need.
require("src/game/interfaces")
local fake = require("spec/support/fake_ui")
local fakeStore = require("spec/support/fake_store")
local adapter = require("src/game/adapter")
local bossbar = require("src/game/bossbar")
local bosstimer = require("src/game/bosstimer")
local bufftimes = require("src/track/bufftimes")
local combathud = require("src/hud/combathud")
local cooldowns = require("src/track/cooldowns")
local samplefight = require("src/track/samplefight")
local samples = require("spec/support/samples")
local settings = require("src/settings/settings")
local styling = require("src/settings/style")
local targeteffects = require("src/track/targeteffects")
local unlocks = require("src/track/unlocks")
local view = require("src/elements/view")

local function none()
  return {}
end
local function zero()
  return 0
end

describe("combathud", function()
  before_each(function()
    fake.reset()
    -- The game has no kill timer up.
    bosstimer.read = function() end
  end)

  -- A combat HUD for saved with the modules in on, its cooldown tracker, main.lua's state and its buff tracker, for a
  -- player with what unlocked, a src/track/unlocks, says, with the action bars read, or everything. state.followed is
  -- the target it last had followed for its death, and state.effects its src/track/targeteffects.
  local function hud(saved, on, unlocked)
    local root = fake.component()
    local elements = {
      player = view.playerFrame(root),
      target = view.targetFrame(root),
      boss = view.bossFrame(root, view.tooltip(root), none),
      combatMode = view.combatMode(root),
      ammoIcon = view.ammoIcon(root),
      ammoText = view.ammoText(root),
    }
    for name, bar in pairs(view.resourceBars(root)) do
      elements[name] = bar
    end
    elements.stacks = view.stackGroup(root, saved.groupedStacks)
    local wants = { slots = unlocked ~= nil, resources = on.resourceBars, channel = on.castBar }
    local state = { effects = targeteffects.tracker(function() end) }
    unlocked = unlocked or unlocks.create({})
    local tracker, buffs = cooldowns.tracker(none, unlocked), bufftimes.tracker()
    local combat = combathud.create(root, {
      saved = saved,
      on = on,
      wants = wants,
      elements = elements,
      tooltip = view.tooltip(root),
      abilities = {
        tracker = tracker,
        unlocks = unlocked,
        book = { version = zero, available = zero },
        offGlobal = none,
      },
      buffs = buffs,
      effects = state.effects,
      plate = { update = none, step = none },
      followDeath = function(target)
        state.followed = target
      end,
      state = state,
      rules = function()
        return { style = tracker.style() }
      end,
      adopt = function(element)
        return element
      end,
      look = function()
        return styling.look(saved.appearance(), nil, saved.resourceBars())
      end,
    })
    return combat, tracker, state, buffs
  end

  it("says what a locked ability needs until an action bar holds it", function()
    local barSlots = adapter.barSlots
    finally(function()
      adapter.barSlots = barSlots
    end)
    local unlocked = unlocks.create({})
    function unlocked.needsFor(key)
      return key == "MAGIC_TSUNAMI" and "level 81 Magic" or nil
    end
    function unlocked.unlocked(key)
      return key ~= "MAGIC_TSUNAMI"
    end
    local combat, tracker = hud(settings.load(fakeStore()), {}, unlocked)
    tracker.seed({ MAGIC_TSUNAMI = { name = "Tsunami", icon = 7 } })
    local function needs()
      return { combat.needsFor("MAGIC_TSUNAMI"), combat.needsFor("MAGIC_CHAIN") }
    end
    assert.are.same({ "level 81 Magic" }, needs())
    function adapter.barSlots()
      return { [7] = { keybind = "Q" } }
    end
    combat.tick()
    combat.update()
    assert.are.same({}, needs())
  end)

  it("draws the game's boss bar on the boss frame each server tick while that is on, and tells of a boss", function()
    local read = bossbar.read
    finally(function()
      bossbar.read = read
    end)
    local reads, count = nil, 0
    function bossbar.read()
      count = count + 1
      return reads
    end
    local on = { bossFrame = true }
    local combat, _, state = hud(settings.load(fakeStore()), on)
    combat.update()
    assert.are.same({ false, nil }, { state.hasBoss, samples.label("Nex") })
    reads = samplefight.BOSS
    assert.is_true(select(3, combat.update()))
    assert.is_true(state.hasBoss)
    assert.is_truthy(samples.label("Nex"))
    -- A var that changes between two server ticks redraws the bars without it.
    combat.onVar("COMBATV2_MAINHAND_STYLE", 1, 2)
    combat.redrawChanged()
    assert.are.equal(2, count)
    on.bossFrame = false
    combat.update()
    assert.are.same({ 2, false, nil }, { count, state.hasBoss, samples.label("Nex") })
  end)

  it("counts the target's debuffs down while nothing on shows them, without reading the backpack", function()
    local combat, _, state = hud(settings.load(fakeStore()), {})
    local called = {}
    for _, name in ipairs({ "onTick", "onPack" }) do
      state.effects[name] = function()
        called[name] = true
      end
    end
    combat.tick()
    assert.are.same({ onTick = true }, called)
  end)

  it("has the target followed for its death each server tick", function()
    local targetReads = adapter.targetReads
    finally(function()
      adapter.targetReads = targetReads
    end)
    function adapter.targetReads()
      return { target = 7, name = "Aviansie", lifepointsLabel = "0" }
    end
    local combat, _, state = hud(settings.load(fakeStore()), {})
    combat.redrawChanged()
    assert.is_nil(state.followed)
    combat.update()
    assert.are.same({ 7, 0 }, { state.followed.id, state.followed.lifepoints })
  end)

  it("reads the boss bar once more within a tick, with the icons the game fills after its first frame", function()
    local read = bossbar.read
    finally(function()
      bossbar.read = read
    end)
    local reads, settled = nil, nil
    function bossbar.read(whole)
      settled[#settled + 1] = whole == true
      return reads
    end
    local combat = hud(settings.load(fakeStore()), { bossFrame = true })
    -- Whether each read of the bar in a server tick takes in its icons, its first frame late logic ticks after it.
    local function readsInTick(late)
      settled = {}
      combat.tick()
      for _ = 1, late do
        combat.step()
      end
      combat.update()
      for _ = 1, 30 do
        combat.step()
      end
      return settled
    end
    assert.are.same({ false }, readsInTick(1))
    reads = samplefight.BOSS
    assert.are.same({ false, true }, readsInTick(1))
    assert.are.same({ false, true }, readsInTick(12))
  end)

  it("draws a sample fight that stands still and saves nothing, and the client's own once it ends", function()
    local store = fakeStore()
    local saved = settings.load(store)
    local on = { playerFrame = true, targetFrame = true, bossFrame = true, resourceBars = true, castBar = true }
    local combat, _, state = hud(saved, on)
    -- Which of the sample's names, adrenaline and channel show.
    local function shown()
      local out = {}
      for _, text in ipairs({ "Player", "Rasial", "Nex", "82%", "Assault", "1.2s" }) do
        out[#out + 1] = samples.label(text) and text
      end
      return out
    end
    combat.update()
    assert.are.same({}, shown())
    local writes = store.writes
    state.sample = true
    combat.update()
    for _ = 1, 40 do
      combat.step()
    end
    assert.are.same({ "Player", "Rasial", "Nex", "82%", "Assault", "1.2s" }, shown())
    fake.writes = 0
    combat.tick()
    combat.step()
    combat.update()
    combat.step()
    assert.are.same({ 0, writes, false }, { fake.writes, store.writes, state.hasTarget })
    -- Hovering the cast bar names the sample's channel, as every other part's tooltip does.
    local name = samples.label("Assault")
    local cover = fake.find(function(c)
      return fake.parentOf(c) == fake.parentOf(name) and fake.hasHook(c, "ONMOUSEOVER")
    end)
    fake.hook(cover, "ONMOUSEOVER")
    assert.is_truthy(samples.label("1.2s"))
    fake.hook(cover, "ONMOUSELEAVE")
    state.sample = false
    combat.update()
    assert.are.same({}, shown())
    -- A fight between two samples leaves nothing out of the second.
    state.sample = true
    combat.update()
    assert.are.same({ "Player", "Rasial", "Nex", "82%", "Assault", "1.2s" }, shown())
  end)

  it("says the cast bar has nothing to show between casts alone", function()
    local combat, _, state = hud(settings.load(fakeStore()), { resourceBars = true, castBar = true })
    local out = {}
    for i, casting in ipairs({ false, true, false }) do
      state.sample = casting
      combat.update()
      out[i] = combat.barAway("castbar")
    end
    assert.are.same({ true, false, true }, out)
  end)

  -- What the upkeep buffs hang from depends on the player frame, which keeps its bounds while hidden.
  it("asks for the HUD to be placed again as the player frame goes off or on, and not on a steady tick", function()
    local on = { playerFrame = true }
    local combat = hud(settings.load(fakeStore()), on)
    local function moved()
      return (select(3, combat.update())) == true
    end
    moved()
    local out = { moved() }
    on.playerFrame = false
    out[2], out[3] = moved(), moved()
    on.playerFrame = true
    out[4], out[5] = moved(), moved()
    assert.are.same({ false, true, false, true, false }, out)
  end)

  it(
    "shows a combat mode and auto retaliate the client changed without a var change on the next server tick",
    function()
      local kept = { playerVar = adapter.playerVar, barSlots = adapter.barSlots, abilityKind = adapter.abilityKind }
      finally(function()
        for name, read in pairs(kept) do
          adapter[name] = read
        end
      end)
      local vars = { OPTION_NODEF = 0, COMBATV2_COMBAT_MODE = 0, COMBATV2_CONSERVATION_LENGTH = 9 }
      function adapter.playerVar(name)
        return vars[name]
      end
      function adapter.barSlots()
        return { [500] = { usable = true, main = 2 } }
      end
      function adapter.abilityKind()
        return 1
      end
      local saved = settings.load(fakeStore())
      local bar = saved.addCooldownBar()
      saved.addAbility(bar, "magic", "MAGIC_A")
      saved.addAbility(bar, "magic", "MAGIC_B")
      local on = { cooldownBars = true, combatMode = true }
      local combat, tracker, state = hud(saved, on, unlocks.create({}))
      tracker.seed({ MAGIC_A = { name = "A", icon = 500 }, MAGIC_B = { name = "B", icon = 501 } })
      tracker.onVar("COMBATV2_MAINHAND_STYLE", 0, 1)
      -- Whether the emblem, auto retaliate's symbol for on and a loop on an icon show.
      local function shown()
        local emblem = fake.find(function(_, d)
          return d.sprite == id.Sprite.RS3_ICON_COMBAT_MODE_REVOLUTION
        end)
        local retaliate = fake.find(function(c, d)
          return d.sprite == id.Sprite.RS3_HUD_COMBAT_BAR_ICON_AUTOATTACK_ON and fake.shown(c)
        end)
        local loop = fake.find(function(_, d)
          return d.sprite == id.Sprite.RS3_ICON_LOBBY_REFRESH_1
        end)
        return { emblem ~= nil, retaliate ~= nil, loop ~= nil }
      end
      combat.update()
      assert.are.same({ false, true, false }, shown())
      vars.COMBATV2_COMBAT_MODE, vars.OPTION_NODEF = 1, 1
      combat.update()
      assert.are.same({ true, false, true }, shown())
      -- Auto Revolution greys out what it leaves on no action bar, but not in the sample fight.
      local function off()
        return fake.find(function(_, d)
          return d.sprite == 501
        end).rgb
      end
      assert.are.equal(0xffffff, off())
      vars.COMBATV2_AUTO_REVOLUTION_ENABLED = 1
      combat.update()
      assert.are.equal(0x333333, off())
      state.sample = true
      combat.update()
      assert.are.equal(0xffffff, off())
    end
  )

  it("leaves a buff read between server ticks to its cooldown icon at once, with the ammo in use shown too", function()
    local spell, hands = adapter.spell, adapter.hands
    finally(function()
      adapter.spell, adapter.hands = spell, hands
    end)
    adapter.spell, adapter.hands = none, none
    local saved = settings.load(fakeStore())
    saved.setAmmo("icon", "on", true)
    saved.addAbility(saved.addCooldownBar(), "magic", "MAGIC_A")
    local combat, tracker, _, buffs = hud(saved, { cooldownBars = true })
    tracker.seed({ MAGIC_A = { name = "A", icon = 500 } })
    tracker.onVar("COMBATV2_MAINHAND_STYLE", 0, 1)
    combat.update()
    assert.is_nil(combat.hidden[500])
    buffs.onTick({ buffs = { { sprite = 500, label = "9" } }, debuffs = {} }, true)
    combat.buffsChanged()
    assert.is_true(combat.hidden[500])
  end)

  it("draws the changes a server tick brings once, on its first frame, and counts on until then", function()
    local saved = settings.load(fakeStore())
    saved.addAbility(saved.addCooldownBar(), "magic", "MAGIC_A")
    local combat, tracker = hud(saved, { cooldownBars = true })
    local function cooldown(from, to)
      tracker.onVar("COMBATV2_COOLDOWN_MAGIC_A_START", 0, from)
      tracker.onVar("COMBATV2_COOLDOWN_MAGIC_A_END", 0, to)
    end
    -- A server tick's vars and logic ticks before its first frame, then the time on the icon.
    local function untilFrame(...)
      combat.tick()
      tracker.onTick(none)
      cooldown(...)
      for _ = 1, 2 do
        combat.step()
        combat.redrawChanged()
      end
      return samples.label("12"), samples.label("30")
    end
    tracker.seed({ MAGIC_A = { name = "A", icon = 500 } })
    tracker.onVar("COMBATV2_MAINHAND_STYLE", 0, 1)
    cooldown(100, 120)
    combat.update()
    assert.is_truthy(samples.label("12"))
    fake.writes = 0
    local before, after = untilFrame(101, 151)
    assert.are.same({ true, false, 0 }, { before ~= nil, after ~= nil, fake.writes })
    combat.update()
    assert.is_truthy(samples.label("30"))
    -- Between two server ticks the next logic tick shows it.
    cooldown(101, 121)
    combat.step()
    assert.is_truthy(samples.label("12"))
  end)

  it("shows a change of ammo, spell or weapon on the ammo icon and its cooldown tile on the next logic tick", function()
    local ammo, spell, hands, varbit = adapter.ammo, adapter.spell, adapter.hands, adapter.varbit
    finally(function()
      adapter.ammo, adapter.spell, adapter.hands, adapter.varbit = ammo, spell, hands, varbit
    end)
    function adapter.varbit(name)
      return name == "AUTOCAST_SPELL" and { base = "LASTCASTSPELL", mask = 0x1fffe } or varbit(name)
    end
    local arrows, cast = 9001, 9101
    function adapter.ammo()
      return { item = arrows, name = "Arrows" }
    end
    function adapter.spell()
      return { icon = cast, name = "Spell" }
    end
    adapter.hands = none
    local saved = settings.load(fakeStore())
    saved.setAmmo("icon", "on", true)
    local name = saved.addCooldownBar()
    saved.setCooldownBar(name, "shared", false)
    saved.addAbility(name, "ranged", "AMMO_IN_USE")
    saved.addAbility(name, "magic", "AMMO_IN_USE")
    for _, style in ipairs({ "ranged", "magic" }) do
      saved.removeAbility("major", style, "AMMO_IN_USE")
    end
    local combat, tracker = hud(saved, { cooldownBars = true })
    -- How many icons show the item or sprite after a var changes and one logic tick runs.
    local function after(var, old, new, field, shown)
      tracker.onVar(var, old, new)
      combat.onVar(var, old, new)
      combat.step()
      combat.redrawChanged()
      local count = 0
      for _, c in ipairs(fake.created) do
        count = count + (fake.shown(c) and c[field] == shown and 1 or 0)
      end
      return count
    end
    tracker.onVar("COMBATV2_MAINHAND_STYLE", 0, 8)
    combat.update()
    arrows = 9002
    assert.are.equal(2, after("QUIVER_ACTIVE_AMMO", 9001, 9002, "object", 9002))
    assert.are.equal(2, after("COMBATV2_MAINHAND_STYLE", 8, 1, "sprite", 9101))
    cast = 9102
    assert.are.equal(2, after("COMBATV2_LAST_MAGIC_SPELL", 1, 2, "sprite", 9102))
    cast = 9103
    assert.are.equal(2, after("LASTCASTSPELL", 1, 2, "sprite", 9103))
  end)
end)
