local fake = require("spec/support/fake_ui")
local savedcooldownbars = require("src/settings/savedcooldownbars")
local fakeStore = require("spec/support/fake_store")
local cooldownbars = require("src/hud/cooldownbars")
local cooldowns = require("src/track/cooldowns")
local draw = require("src/ui/draw")
local editmode = require("src/editmode/editmode")
local presets = require("src/data/presets")
local samples = require("spec/support/samples")
local savedappearance = require("src/settings/savedappearance")
local settings = require("src/settings/settings")
local showrules = require("src/track/showrules")
local spirits = require("src/data/spirits")
local style = require("src/settings/style")
local unlocks = require("src/track/unlocks")
local view = require("src/elements/view")

local KEYS = { "MAGIC_A", "MAGIC_B", "MAGIC_C", "MAGIC_D", "MAGIC_E", "MAGIC_F", "MAGIC_G", "MAGIC_H", "MAGIC_I" }

-- The bars of a store holding only empty built-in ones, with the element table, settings, root, tile models built,
-- abilities the game no longer has and abilities the player has not unlocked.
local function setup()
  local h = { root = fake.component(), elements = {}, built = 0, gone = {}, bookVersion = 0, locked = {} }
  h.saved = settings.load(fakeStore({ bars = { names = {} } }))
  local unlocked = unlocks.create({})
  function unlocked.unlocked(key)
    return not h.locked[key]
  end
  local tracker = cooldowns.tracker(nil, unlocked)
  h.tracker = tracker
  local tooltip = view.tooltip(h.root)
  h.on = { cooldownBars = true }
  h.bars = cooldownbars.create({
    elements = h.elements,
    saved = h.saved,
    on = h.on,
    tracker = {
      tiles = function(keys, slots, stacks, queued, models, buffs, debuffs)
        if h.tiles ~= nil then
          return h.tiles
        end
        local before = {}
        for key in pairs(models) do
          before[key] = true
        end
        local tiles = tracker.tiles(keys, slots, stacks, queued, models, buffs, debuffs)
        for key in pairs(models) do
          h.built = h.built + (before[key] and 0 or 1)
        end
        return tiles
      end,
      onBar = tracker.onBar,
      held = tracker.held,
    },
    book = {
      version = function()
        return h.bookVersion
      end,
      available = function(key)
        return not h.gone[key]
      end,
    },
    create = function()
      local bar = view.cooldownBar(h.root, tooltip)
      view.hudLayers({ bar })
      return bar
    end,
  })
  h.state = { style = "magic", hands = "two", inCombat = false, hasTarget = false }
  function h.update(buffs, inUse, debuffs)
    local reads = { since = 0, slots = h.slots or {}, buffs = buffs, ammo = inUse, debuffs = debuffs }
    reads.sample, reads.auto, reads.global = h.sample, h.auto, h.global
    function reads.offGlobal(model)
      return h.offGlobal == model.key
    end
    function reads.slotOf(model)
      return h.pressed and h.pressed[model.key]
    end
    return h.bars.update(h.state, reads)
  end
  return h
end

-- The number of tiles name's bar shows.
local function shownTiles(h, name)
  local count = 0
  for _, c in ipairs(fake.created) do
    if fake.under(c, h.elements[name].layer) and fake.shown(c) and c.content ~= nil and #c.content == 1 then
      count = count + 1
    end
  end
  return count
end

describe("cooldownbars", function()
  before_each(fake.reset)

  it("builds one model for each ability however many bars hold it, and writes nothing on a steady tick", function()
    local h = setup()
    for _ = 1, 40 do
      local name = h.saved.addCooldownBar()
      for _, key in ipairs(KEYS) do
        h.saved.addAbility(name, "magic", key)
      end
    end
    h.update()
    assert.are.equal(#KEYS, h.built)
    fake.writes = 0
    local created = #fake.created
    h.update()
    h.bars.step(0.02, 0.02)
    h.bars.press(nil)
    assert.are.same({ 0, created }, { fake.writes, #fake.created })
  end)

  it("marks the tiles revolution presses on every bar set to, but for the sample fight's", function()
    local h = setup()
    -- How many loops show.
    local function marks()
      local count = 0
      for _, c in ipairs(fake.created) do
        if c.sprite == id.Sprite.RS3_ICON_LOBBY_REFRESH_1 and fake.shown(c) then
          count = count + 1
        end
      end
      return count
    end
    local last
    for _ = 1, 2 do
      last = h.saved.addCooldownBar()
      h.saved.addAbility(last, "magic", KEYS[1])
      h.saved.addAbility(last, "magic", KEYS[2])
    end
    h.update()
    assert.are.equal(0, marks())
    h.pressed = { [KEYS[1]] = 2 }
    h.update()
    assert.are.equal(2, marks())
    fake.writes = 0
    h.update()
    assert.are.equal(0, fake.writes)
    h.saved.setCooldownBar(last, "revolution", false)
    h.update()
    assert.are.equal(1, marks())
    -- A new look draws each bar again from the models they share.
    for _, element in pairs(h.elements) do
      element.setLook(style.look(savedappearance.defaults()))
    end
    assert.are.equal(1, marks())
    h.sample = function() end
    h.update()
    assert.are.equal(0, marks())
  end)

  it("greys out or hides what no action bar holds, only in Auto Revolution, as each bar is set to", function()
    local h = setup()
    h.tracker.seed({ MAGIC_A = { name = "A", icon = 501 }, MAGIC_B = { name = "B", icon = 502 } })
    h.slots = { [501] = { keybind = "1", usable = true } }
    local names = {}
    for _, off in ipairs({ "grey", "hide", "show" }) do
      names[off] = h.saved.addCooldownBar()
      h.saved.addAbility(names[off], "magic", "MAGIC_A")
      h.saved.addAbility(names[off], "magic", "MAGIC_B")
    end
    h.saved.setCooldownBar(names.hide, "offBar", "hide")
    h.saved.setCooldownBar(names.show, "offBar", "show")
    -- The icons each bar shows, greyed ones as 0.
    local function icons()
      local shown = {}
      for off, name in pairs(names) do
        shown[off] = {}
        for _, c in ipairs(fake.created) do
          if (c.sprite == 501 or c.sprite == 502) and fake.under(c, h.elements[name].layer) and fake.shown(c) then
            table.insert(shown[off], c.rgb == 0x333333 and 0 or c.sprite)
          end
        end
      end
      return shown
    end
    local both = { 501, 502 }
    h.update()
    assert.are.same({ grey = both, hide = both, show = both }, icons())
    h.auto = true
    h.update()
    assert.are.same({ grey = { 501, 0 }, hide = { 501 }, show = both }, icons())
    fake.writes = 0
    h.update()
    assert.are.equal(0, fake.writes)
    -- A bar its rule hides keeps only the room it takes when it shows.
    local width = h.elements[names.hide].bounds.w
    h.saved.setCooldownBar(names.hide, "rule", showrules.with(h.saved.cooldownBar(names.hide).rule, "show", "combat"))
    h.update()
    assert.are.equal(width, h.elements[names.hide].bounds.w)
    h.slots[502] = { keybind = "2", usable = true }
    h.update()
    assert.are.same({ grey = both, hide = {}, show = both }, icons())
  end)

  it("leaves a buff out of the buff rows only while a bar that says so shows its time", function()
    local h = setup()
    h.tracker.seed({ MAGIC_A = { name = "A", icon = 500 } })
    local name = h.saved.addCooldownBar()
    h.saved.addAbility(name, "magic", "MAGIC_A")
    h.saved.setCooldownBar(name, "buffRow", true)
    local function running(sprite)
      return sprite == 500 and { sprite = 500, text = "9", left = 9, full = 30, fill = 0.3 } or nil
    end
    h.update(running)
    assert.is_nil(h.bars.hidden[500])
    h.saved.setCooldownBar(name, "buffRow", false)
    h.update(running)
    assert.is_true(h.bars.hidden[500])
    h.saved.setCooldownBar(name, "buffStyle", "off")
    h.update(running)
    assert.is_nil(h.bars.hidden[500])
  end)

  it("takes the spirits' tracker out of the buff rows while the army's icon shows them, up or missing", function()
    local h = setup()
    h.tracker.seed(presets.INFO)
    local name = h.saved.addCooldownBar()
    h.saved.addAbility(name, "magic", "NECROMANCY_CONJURE_UNDEAD_ARMY")
    local army = { sprite = spirits.ARMY, text = "52", stacks = "4/4", partial = false, highlight = false }
    for _, running in ipairs({ army, false }) do
      h.update(function(sprite)
        return running and sprite == spirits.ARMY and running or nil
      end)
      assert.is_true(h.bars.hidden[spirits.ARMY])
    end
    h.saved.setCooldownBar(name, "buffRow", true)
    h.update(function() end)
    assert.is_nil(h.bars.hidden[spirits.ARMY])
  end)

  it("runs the global cooldown over the abilities that wait for it", function()
    local h = setup()
    local name = h.saved.addCooldownBar()
    h.saved.addAbility(name, "magic", "MAGIC_A")
    h.saved.addAbility(name, "magic", "MAGIC_B")
    h.global = { start = 1000, remaining = 1.8, length = 1.8 }
    local function wipes()
      h.update()
      local count = 0
      for _, c in ipairs(fake.created) do
        count = count + (c.runs ~= nil and fake.shown(c) and 1 or 0)
      end
      return count
    end
    assert.are.equal(2, wipes())
    h.offGlobal = "MAGIC_B"
    assert.are.equal(1, wipes())
  end)

  it("marks a debuff missing only while the player has a target", function()
    local h = setup()
    h.tracker.seed(presets.INFO)
    local name = h.saved.addCooldownBar()
    h.saved.addAbility(name, "magic", "NECROMANCY_BLOAT")
    local function marked()
      h.update(nil, nil, function() end)
      return fake.find(function(c, d)
        return fake.under(c, h.elements[name].layer) and d.rects ~= nil
      end) ~= nil
    end
    assert.is_false(marked())
    h.state.hasTarget = true
    assert.is_true(marked())
    -- A debuff missing takes nothing from the buff rows.
    assert.is_nil(next(h.bars.hidden))
    h.state.hasTarget = false
    assert.is_false(marked())
  end)

  it("shows the special attacks and an item only while an action bar holds them, closing up without them", function()
    local h = setup()
    h.tracker.seed(presets.INFO)
    local name = h.saved.addCooldownBar()
    for _, key in ipairs({ "CONSTITUTION_SPECIAL_ATTACK", "MAGIC_A", "ITEM_VULNERABILITY_BOMB" }) do
      h.saved.addAbility(name, "magic", key)
    end
    h.saved.addAbility(name, "magic", "CONSTITUTION_ALCHEMICAL_HYDRIX_AMULET")
    local record = h.saved.cooldownBar(name)
    local function shown()
      h.update()
      return (h.elements[name].bounds.w + record.gap) // (record.size + record.gap)
    end
    assert.are.equal(1, shown())
    h.slots = { [presets.INFO.CONSTITUTION_SPECIAL_ATTACK.icon] = { usable = true } }
    assert.are.equal(2, shown())
    h.slots[-id.Obj.HERB_VULNERABILITY_BOMB] = { usable = true }
    h.slots[presets.INFO.CONSTITUTION_ALCHEMICAL_HYDRIX_AMULET.icon] = { usable = true }
    assert.are.equal(4, shown())
    h.slots = {}
    h.saved.setCooldownBar(name, "rule", showrules.with(record.rule, "show", "combat"))
    h.update()
    assert.are.equal(1, shown())
  end)

  it("shows a sample with a padlock on each locked ability, and frees what only it needed as it ends", function()
    local h = setup()
    h.locked = { MAGIC_B = true, MAGIC_C = true }
    for _, key in ipairs({ "MAGIC_A", "MAGIC_B", "MAGIC_C", "ITEM_VULNERABILITY_BOMB" }) do
      h.saved.addAbility("major", "magic", key)
    end
    h.update()
    local before = fake.live(h.root)
    local function padlocks()
      local count = 0
      for _, c in ipairs(fake.created) do
        count = count + (fake.shown(c) and c.rects ~= nil and 1 or 0)
      end
      return count
    end
    function h.sample(key)
      return h.locked[key] and "level 50 Magic" or nil
    end
    h.update()
    assert.are.same({ 3, 2 }, { shownTiles(h, "major"), padlocks() })
    fake.writes = 0
    h.update()
    h.bars.step(0, 0.02)
    assert.are.equal(0, fake.writes)
    h.sample = nil
    h.update()
    assert.are.same({ 1, 0, before }, { shownTiles(h, "major"), padlocks(), fake.live(h.root) })
  end)

  it("shows the ammo in use on a bar that holds its tile, and says a bar holds it for the style", function()
    local h = setup()
    local name = h.saved.addCooldownBar()
    h.saved.setCooldownBar(name, "shared", false)
    assert.is_false(h.bars.holdsAmmo("magic"))
    h.saved.addAbility(name, "magic", "AMMO_IN_USE")
    assert.are.same({ true, false }, { h.bars.holdsAmmo("magic"), h.bars.holdsAmmo("ranged") })
    h.update(nil, { icon = -52299, name = "Deathspore arrows", short = "Spore", count = 7, max = 12 })
    local count = fake.find(function(c, d)
      return fake.under(c, h.elements[name].layer) and fake.shown(c) and d.content == "7"
    end)
    assert.is_not_nil(count)
    h.update(nil, nil)
    assert.is_false(fake.shown(count))
  end)

  it("dims the ammo in use while its stacks wait, with no running buff's border or lit time", function()
    local h = setup()
    local name = h.saved.addCooldownBar()
    h.saved.addAbility(name, nil, "AMMO_IN_USE")
    local waiting = { icon = -52299, name = "Deathspore arrows", short = "Spore", count = 0, max = 12 }
    waiting.cooldown, waiting.cooldownSeconds = "21", 30
    h.update(nil, waiting)
    h.elements[name].setLook(samples.look({ runColour = 0x5fd3ff }))
    local function drawn(match)
      return fake.find(function(c, d)
        return fake.under(c, h.elements[name].layer) and fake.shown(c) and match(d)
      end)
    end
    assert.is_not_nil(drawn(function(d)
      return d.content == "21"
    end))
    assert.is_nil(drawn(function(d)
      return d.rgb == 0x5fd3ff
    end))
    assert.is_not_nil(drawn(function(d)
      return d.fill and d.alpha == 1 - h.saved.cooldownBar(name).cooling / 100
    end))
    assert.is_nil(h.elements[name].shownBuffs[-52299])
  end)

  it("shows a style's list for the hands wielded while it holds any, else the style's own", function()
    local h = setup()
    local name = h.saved.addCooldownBar()
    h.saved.setCooldownBar(name, "shared", false)
    for i = 1, 3 do
      h.saved.addAbility(name, "magic", KEYS[i])
    end
    h.saved.addAbility(name, savedcooldownbars.listId("magic", "dual"), KEYS[4])
    h.update()
    assert.are.equal(3, shownTiles(h, name))
    h.state.hands = "dual"
    h.update()
    assert.are.equal(1, shownTiles(h, name))
  end)

  it("shows Flurry or Hurricane on one tile by the hands wielded, once, and only once it is unlocked", function()
    local h = setup()
    h.tracker.seed(presets.INFO)
    local name = h.saved.addCooldownBar()
    h.saved.addAbility(name, nil, "MELEE_FLURRY_OR_HURRICANE")
    local FLURRY, HURRICANE = presets.INFO.ATTACK_FLURRY.icon, presets.INFO.ATTACK_WHIRLWIND.icon
    h.slots = { [FLURRY] = { keybind = "Q", usable = true }, [HURRICANE] = { keybind = "W", usable = true } }
    h.tracker.onVar("COMBATV2_COOLDOWN_ATTACK_FLURRY_START", 0, 100)
    h.tracker.onVar("COMBATV2_COOLDOWN_ATTACK_FLURRY_END", 0, 130)
    h.tracker.onTick(100)
    -- The bar's icons, keybinds and seconds left with hands, in the order they were built.
    local function drawn(hands)
      h.state.hands = hands
      h.update()
      local out = {}
      for _, c in ipairs(fake.created) do
        if fake.under(c, h.elements[name].layer) and fake.shown(c) then
          out[#out + 1] = c.sprite or c.content
        end
      end
      return out
    end
    assert.are.same({ HURRICANE, "W" }, drawn("two"))
    assert.are.same({ FLURRY, "Q", "18" }, drawn("dual"))
    -- Neither can be cast with one weapon and no other.
    assert.are.same({ HURRICANE, "W" }, drawn("one"))
    h.saved.addAbility(name, nil, "ATTACK_FLURRY")
    assert.are.same({ FLURRY, "Q", "18" }, drawn("dual"))
    h.saved.removeAbility(name, nil, "ATTACK_FLURRY")
    h.locked.ATTACK_FLURRY, h.slots[FLURRY] = true, nil
    assert.are.same({}, drawn("dual"))
    assert.are.same({ HURRICANE, "W" }, drawn("two"))
  end)

  it("makes a bar's element as it is added and frees it as it is deleted", function()
    local h = setup()
    h.update()
    local empty = fake.live(h.root)
    local name = h.saved.addCooldownBar()
    h.saved.addAbility(name, "magic", "MAGIC_A")
    h.bars.press("Q")
    h.update()
    assert.is_true(fake.live(h.root) > empty)
    local tile = fake.find(function(c)
      return fake.under(c, h.elements[name].layer) and fake.hasHook(c, "ONMOUSEOVER")
    end)
    fake.hook(tile, "ONMOUSEOVER")
    draw.fade(0.3)
    local mode = editmode.create(fake.component(), {
      saved = h.saved,
      elements = h.elements,
      view = view,
      label = function() end,
      changed = function() end,
      minimap = { mark = function() end },
    })
    mode.open()
    mode.destroy()
    h.saved.deleteCooldownBar(name)
    h.update()
    draw.fade(1)
    h.bars.press(nil)
    h.bars.step(0.02, 0.02)
    assert.are.same({ empty, nil }, { fake.live(h.root), h.elements[name] })
  end)

  it("hides a bar its rule does not pass but keeps its room, and gives it up while the bar is off", function()
    local h = setup()
    h.saved.addAbility("major", "magic", "MAGIC_A")
    h.update()
    local major = h.elements.major
    local width = major.bounds.w
    h.saved.setCooldownBar("major", "rule", showrules.with(h.saved.cooldownBar("major").rule, "show", "combat"))
    h.update()
    assert.are.same({ true, width, true }, { major.layer.hidden, major.bounds.w, h.bars.usesCombat() })
    h.state.inCombat = true
    h.update()
    assert.is_false(major.layer.hidden)
    h.saved.setCooldownBar("major", "on", false)
    assert.is_true(h.update())
    assert.are.same({ true, 0, false }, { major.layer.hidden, major.bounds.w, h.bars.usesCombat() })
  end)

  it("gives a bar with no icon to show the room of one while configuring", function()
    local h = setup()
    h.update()
    local major = h.elements.major
    assert.are.equal(0, major.bounds.w)
    h.state.configuring = true
    assert.is_true(h.update())
    assert.are.same({ 35, 35 }, { major.bounds.w, major.bounds.h })
    h.state.configuring = nil
    assert.is_true(h.update())
    assert.are.equal(0, major.bounds.w)
  end)

  it("hides every bar with no room and no combat read while the Cooldown manager is off", function()
    local h = setup()
    h.saved.addAbility("major", "magic", "MAGIC_A")
    h.saved.setCooldownBar("major", "rule", showrules.with(h.saved.cooldownBar("major").rule, "show", "combat"))
    h.state.inCombat = true
    h.update()
    local major = h.elements.major
    local width = major.bounds.w
    h.on.cooldownBars = false
    assert.is_true(h.update())
    assert.are.same({ true, 0, false, false }, { major.layer.hidden, major.bounds.w, major.inUse, h.bars.usesCombat() })
    h.on.cooldownBars = true
    h.update()
    assert.are.same({ false, width, true }, { major.layer.hidden, major.bounds.w, h.bars.usesCombat() })
  end)

  it("shows Barge on a bar every style shares only with a melee weapon, and on a style's own list with it", function()
    local h = setup()
    h.saved.addAbility("utility", nil, KEYS[1])
    h.saved.addAbility("utility", nil, "ATTACK_CHARGE")
    h.saved.addAbility("major", "magic", "ATTACK_CHARGE")
    h.update()
    assert.are.same({ 1, 1 }, { shownTiles(h, "utility"), shownTiles(h, "major") })
    h.state.style = "melee"
    h.update()
    assert.are.equal(2, shownTiles(h, "utility"))
    h.state.style = nil
    h.update()
    assert.are.equal(1, shownTiles(h, "utility"))
  end)

  it("leaves out an ability once the books say the game no longer has it", function()
    local h = setup()
    h.saved.addAbility("major", "magic", "MAGIC_A")
    h.saved.addAbility("major", "magic", "MAGIC_B")
    h.update()
    assert.are.equal(2, shownTiles(h, "major"))
    h.gone.MAGIC_B = true
    h.bookVersion = 1
    h.update()
    assert.are.equal(1, shownTiles(h, "major"))
    assert.are.same({ "MAGIC_A", "MAGIC_B" }, h.saved.barAbilities("major", "magic"))
  end)

  it("leaves out an ability the player has not unlocked, and shows it once they have", function()
    local h = setup()
    h.saved.addAbility("major", "magic", "MAGIC_A")
    h.saved.addAbility("major", "magic", "MAGIC_B")
    h.locked.MAGIC_B = true
    h.update()
    assert.are.equal(1, shownTiles(h, "major"))
    h.locked.MAGIC_B = nil
    h.update()
    assert.are.equal(2, shownTiles(h, "major"))
    assert.are.same({ "MAGIC_A", "MAGIC_B" }, h.saved.barAbilities("major", "magic"))
  end)

  it("keeps Rotation as wide as four icons while its abilities are locked, or with a shorter list", function()
    local h = setup()
    for _, name in ipairs({ "major", "rotation" }) do
      for i, key in ipairs(KEYS) do
        h.saved.addAbility(name, "magic", key)
        h.locked[key] = i > 1 or nil
      end
    end
    h.update()
    local bounds, record = h.elements.rotation.bounds, h.saved.cooldownBar("rotation")
    local step = record.size + record.gap
    local middle = bounds.x + bounds.w / 2
    assert.are.same({ 1, 4 * step - record.gap }, { shownTiles(h, "rotation"), bounds.w })
    assert.are.equal(h.saved.cooldownBar("major").size, h.elements.major.bounds.w)
    -- Hidden by its rule, it keeps the same room.
    h.saved.setCooldownBar("rotation", "rule", showrules.with(record.rule, "show", "combat"))
    assert.is_false(h.update())
    h.saved.setCooldownBar("rotation", "rule", showrules.with(record.rule, "show", "always"))
    -- A fifth ability widens it by one icon about the same middle.
    for i = 2, 5 do
      h.locked[KEYS[i]] = nil
    end
    h.update()
    assert.are.equal(5 * step - record.gap, bounds.w)
    assert.is_near(middle, bounds.x + bounds.w / 2, 0.5)
    for i = 3, #KEYS do
      h.saved.removeAbility("rotation", "magic", KEYS[i])
    end
    h.update()
    assert.are.same({ 2, 4 * step - record.gap }, { shownTiles(h, "rotation"), bounds.w })
    -- In columns those four are its height, which moves what is under it, so it is as tall as its list.
    h.saved.setCooldownBar("rotation", "grow", "middleright")
    h.update()
    assert.are.same({ record.size, 2 * step - record.gap }, { bounds.w, bounds.h })
  end)

  it("reports a move as a bar is deleted, so what was anchored to it is placed again", function()
    local h = setup()
    local name = h.saved.addCooldownBar()
    h.saved.addAbility(name, "magic", "MAGIC_A")
    h.update()
    h.saved.deleteCooldownBar(name)
    assert.is_true(h.update())
    assert.is_false(h.update())
  end)

  it("flashes nothing on a weapon swap, when one ability's cooldown differs by style", function()
    local h = setup()
    h.saved.setCooldownBar("major", "shared", true)
    h.saved.setCooldownBar("major", "readyFlash", true)
    h.saved.addAbility("major", nil, "MAGIC_A")
    local tile = { key = "MAGIC_A", name = "A", initials = "A", remaining = 5 }
    h.tiles = { tile }
    h.update()
    h.state.style = "ranged"
    h.tiles = { { key = "MAGIC_A", name = "A", initials = "A", ready = true } }
    h.update()
    assert.is_nil(fake.find(function(c, d)
      return fake.under(c, h.elements.major.layer) and d.rgb == draw.COLOURS.highlight and d.width == d.height
    end))
  end)

  it("draws the icons the game refused once a deleted bar makes room", function()
    local h = setup()
    local name = h.saved.addCooldownBar()
    for _, key in ipairs(KEYS) do
      h.saved.addAbility(name, "magic", key)
    end
    h.update()
    h.saved.addAbility("major", "magic", "MAGIC_A")
    h.saved.addAbility("major", "magic", "MAGIC_B")
    fake.limit = fake.live(h.root) + 9
    h.update()
    assert.is_true(shownTiles(h, "major") < 2)
    h.saved.deleteCooldownBar(name)
    h.update()
    h.update()
    assert.are.equal(2, shownTiles(h, "major"))
  end)
end)
