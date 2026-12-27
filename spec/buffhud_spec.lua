-- Loaded before the fake, whose id table holds fewer kinds of names than the game interfaces need.
require("src/game/interfaces")
local fake = require("spec/support/fake_ui")
local fakeStore = require("spec/support/fake_store")
local adapter = require("src/game/adapter")
local buffhud = require("src/hud/buffhud")
local bufftimes = require("src/track/bufftimes")
local cooldowns = require("src/track/cooldowns")
local modules = require("src/data/modules")
local presets = require("src/data/presets")
local settings = require("src/settings/settings")
local showrules = require("src/track/showrules")
local spirits = require("src/data/spirits")
local templates = require("src/settings/templates")
local timerbars = require("src/settings/timerbars")
local unlocks = require("src/track/unlocks")
local view = require("src/elements/view")

local function none()
  return {}
end

-- The rows on a HUD of their own with saved, on and tracker, showing for worn, { style, hands }, main.lua's state and
-- the src/data/modules wants.
local function build(saved, on, tracker, elements, worn, state, wants)
  local root = fake.component()
  local abilities = cooldowns.tracker()
  abilities.seed(presets.INFO)
  return buffhud.create(root, {
    saved = saved,
    on = on,
    wants = wants or {},
    elements = elements,
    tooltip = view.tooltip(root),
    info = none,
    abilities = { unlocks = unlocks.create({}), tracker = abilities },
    combat = { hidden = {}, onTarget = none, targetDebuff = none, readsBuffs = none },
    buffs = tracker,
    effects = { timers = none, debuffs = none },
    plate = { debuffs = none },
    state = state or {},
    rules = function()
      return worn
    end,
    adopt = function(element)
      return element
    end,
  })
end

-- Has element keep how many icons it was last given as element.count, and how many are missing tiles as
-- element.missing.
local function counting(element)
  local update = element.update
  function element.update(models, ...)
    element.count, element.missing = #models, 0
    for _, model in ipairs(models) do
      element.missing = element.missing + (model.missing and 1 or 0)
    end
    return update(models, ...)
  end
end

describe("buffhud", function()
  before_each(fake.reset)

  -- Edit mode outlines every element but one whose inUse is false.
  it("puts a row out of use while it is off", function()
    local saved = settings.load(fakeStore())
    local elements, on = {}, modules.state(saved, {})
    local rows = build(saved, on, bufftimes.tracker(), elements, {})
    local function inUse()
      rows.update()
      local out = {}
      for _, name in ipairs({ "targetDebuffs", "playerDebuffs", "upkeepBuffs", "combatBuffs" }) do
        out[#out + 1] = elements[name].inUse
      end
      return out
    end
    assert.are.same({ true, true, true, true }, inUse())
    on.targetDebuffs, on.combatBuffs = false, false
    assert.are.same({ false, true, true, false }, inUse())
  end)

  it("shows a row's running buffs, its missing ones or both, as its setting says", function()
    local saved = settings.load(fakeStore())
    local elements, tracker = {}, bufftimes.tracker()
    local rows = build(saved, modules.state(saved, {}), tracker, elements, {})
    local overload, prayer = id.Sprite.COMBAT_ICON_BUFF_0, presets.INFO.DEFENCE_BARRICADE.icon
    local group = saved.addBuffRow()
    for _, sprite in ipairs({ overload, prayer }) do
      saved.setKeepUp(sprite, true)
      saved.seeBuff(sprite)
      saved.setBuffCategory(sprite, "upkeep")
      saved.setInBuffRow(group, sprite, true)
    end
    tracker.onTick({ buffs = { { sprite = overload, label = "30" } }, debuffs = {} })
    rows.update()
    counting(elements.upkeepBuffs)
    counting(elements[group])
    local counts = {}
    for _, choice in ipairs(timerbars.SHOWN) do
      saved.setBuffTimer("upkeepBuffs", "shown", choice.id)
      saved.setBuffTimer(group, "shown", choice.id)
      rows.update()
      local row, own = elements.upkeepBuffs, elements[group]
      counts[choice.id] = { row.count, row.missing, own.count, own.missing }
    end
    assert.are.same({ all = { 2, 1, 2, 1 }, active = { 1, 0, 1, 0 }, missing = { 1, 1, 1, 1 } }, counts)
  end)

  it("files each buff the first time the game shows it, a book by its time and a skilling buff hidden", function()
    local reads, readItem = adapter.buffReads, adapter.readItem
    finally(function()
      adapter.buffReads, adapter.readItem = reads, readItem
    end)
    local URN, BOOK, OVERLOAD = -900001, -900002, id.Sprite.COMBAT_ICON_BUFF_0
    function adapter.readItem(objID)
      return "Item", objID == -BOOK
    end
    function adapter.buffReads()
      local buffs = {}
      for i, sprite in ipairs({ URN, BOOK, OVERLOAD }) do
        buffs[i] = { sprite = sprite, label = "5m" }
      end
      return { buffs = buffs, debuffs = {} }
    end
    local saved = settings.load(fakeStore())
    saved.setOtherBuffs(false)
    saved.setBuffCategory(OVERLOAD, "combat")
    local rows = build(saved, modules.state(saved, {}), bufftimes.tracker(), {}, {}, nil, { buffs = true })
    rows.read()
    assert.are.same(
      { [tostring(URN)] = "hidden", [tostring(BOOK)] = "upkeep", [tostring(OVERLOAD)] = "combat" },
      saved.buffCategories()
    )
  end)

  it("shows what the game calls a count as one from the first read, not as a time", function()
    local buffReads, slotEffect = adapter.buffReads, adapter.slotEffect
    finally(function()
      adapter.buffReads, adapter.slotEffect = buffReads, slotEffect
    end)
    function adapter.buffReads()
      return { buffs = { { sprite = 5, label = "40", slot = 1 } }, debuffs = {} }
    end
    function adapter.slotEffect()
      return "DIVINATION_PORTER_ACTIVE", true
    end
    local saved, tracker = settings.load(fakeStore()), bufftimes.tracker()
    build(saved, modules.state(saved, {}), tracker, {}, {}, nil, { buffs = true }).read()
    assert.are.same({ sprite = 5, text = "40", highlight = false }, tracker.buff(5))
  end)

  it("counts the spirits up against those the player can have out", function()
    local saved, tracker, out = settings.load(fakeStore()), bufftimes.tracker(), nil
    function tracker.setConjures(n)
      out = n
    end
    build(saved, modules.state(saved, {}), tracker, {}, {}).update()
    assert.are.equal(#spirits.LIST, out)
  end)

  it("shows a sample's buffs and debuffs with the missing tile a profile keeps, and saves none of them", function()
    local store = fakeStore()
    local saved = settings.load(store)
    saved.setKeptFamilies({ "overload" })
    local elements, state = {}, { sample = true }
    local rows = build(saved, modules.state(saved, {}), bufftimes.tracker(), elements, {}, state)
    local names = { "targetDebuffs", "playerDebuffs", "upkeepBuffs", "combatBuffs" }
    for _, name in ipairs(names) do
      counting(elements[name])
    end
    local function read()
      local shown = {}
      for _, name in ipairs(names) do
        shown[name] = elements[name].count
      end
      return shown
    end
    local writes = store.writes
    rows.update()
    assert.are.same({ targetDebuffs = 2, playerDebuffs = 2, upkeepBuffs = 3, combatBuffs = 3 }, read())
    fake.writes = 0
    rows.update()
    rows.step(0, 0.02)
    assert.are.same({ 0, writes }, { fake.writes, store.writes })
    state.sample = false
    rows.update()
    assert.are.same({ targetDebuffs = 0, playerDebuffs = 0, upkeepBuffs = 0, combatBuffs = 0 }, read())
  end)

  it("samples porter charges and sprite focus on the Skilling template's bar, beside its missing familiar", function()
    local saved = settings.load(fakeStore())
    saved.tryTemplate(templates.named("Skilling"))
    local elements = {}
    local rows = build(saved, modules.state(saved, {}), bufftimes.tracker(), elements, {}, { sample = true })
    rows.update()
    local skilling, upkeep = elements[saved.addedBuffRowNames()[1]], elements.upkeepBuffs
    counting(skilling)
    counting(upkeep)
    rows.update()
    -- The bar also holds Anticipation, which every template's sample has.
    assert.are.same({ 3, 1, 1 }, { skilling.count, upkeep.count, upkeep.missing })
  end)

  it("fills a new character's combat row and Defensives with the sample's buffs, until it ends", function()
    local saved = settings.load(fakeStore())
    saved.tryTemplate(templates.START)
    local elements, state = {}, { sample = true }
    local rows = build(saved, modules.state(saved, {}), bufftimes.tracker(), elements, { style = "melee" }, state)
    rows.update()
    local combat, defensives = elements.combatBuffs, elements[saved.addedBuffRowNames()[1]]
    counting(combat)
    counting(defensives)
    local function counts()
      rows.update()
      return { combat.count, defensives.count }
    end
    assert.are.same({ 1, 2 }, counts())
    state.sample = false
    assert.are.same({ 0, 0 }, counts())
  end)

  it("shows a buff and a debuff that come between server ticks, and files them as a tick's read does", function()
    local buffReads = adapter.buffReads
    finally(function()
      adapter.buffReads = buffReads
    end)
    local reads = { buffs = {}, debuffs = {} }
    function adapter.buffReads()
      return reads
    end
    local saved, elements = settings.load(fakeStore()), {}
    local rows = build(saved, modules.state(saved, {}), bufftimes.tracker(), elements, {})
    rows.read()
    rows.update()
    counting(elements.combatBuffs)
    counting(elements.playerDebuffs)
    local cease, burn = id.Sprite.COMBAT_ABILITY_ICON_DEFENCE_STOP_ATTACK, id.Sprite.DEBUFF_ICON_DRAGONFIRE
    reads = { buffs = { { sprite = cease, label = "6" } }, debuffs = { { sprite = burn, label = "4" } } }
    rows.read(true)
    rows.update()
    assert.are.same({ 1, 1 }, { elements.combatBuffs.count, elements.playerDebuffs.count })
    assert.are.equal("combat", saved.buffCategories()[tostring(cease)])
  end)

  it("saves which effect an icon stands for as it appears, asking the client only then", function()
    local buffReads, slotEffect = adapter.buffReads, adapter.slotEffect
    finally(function()
      adapter.buffReads, adapter.slotEffect = buffReads, slotEffect
    end)
    local asked, up = {}, true
    function adapter.buffReads()
      return {
        buffs = up and { { sprite = 5, label = "4%", slot = 1 }, { sprite = 6, label = "9", slot = 2 } } or {},
        debuffs = { { sprite = 5, label = "9", slot = 7 } },
      }
    end
    function adapter.slotEffect(bar, slot)
      asked[#asked + 1] = bar .. slot
      return slot ~= 2 and "EFFECT_" .. slot .. #asked or nil
    end
    local saved = settings.load(fakeStore())
    local rows = build(saved, modules.state(saved, {}), bufftimes.tracker(), {}, {}, nil, { buffs = true })
    rows.read()
    rows.read()
    assert.are.same({ "buffs1", "buffs2", "debuffs7" }, asked)
    local function effects()
      return {
        saved.buffEffect("buffs", 5) or "none",
        saved.buffEffect("buffs", 6) or "none",
        saved.buffEffect("player", 5),
      }
    end
    assert.are.same({ "EFFECT_11", "none", "EFFECT_73" }, effects())
    for _, now in ipairs({ false, true }) do
      up = now
      rows.read()
    end
    assert.are.same({ "EFFECT_14", "none", "EFFECT_73" }, effects())
  end)

  it("shows an added row's icons by the weapons and Keep up set for each, as the rows show theirs", function()
    local saved = settings.load(fakeStore())
    local elements, worn = {}, { style = "magic", hands = "two" }
    local tracker = bufftimes.tracker()
    local rows = build(saved, modules.state(saved, {}), tracker, elements, worn)
    local overload = id.Sprite.COMBAT_ICON_BUFF_0
    local name = saved.addBuffRow()
    saved.setInBuffRow(name, overload, true)
    saved.setInBuffRow(name, "DEFENCE_BARRICADE", true)
    -- How many icons element shows, and how many of them are missing tiles.
    local function shown(element)
      rows.update()
      return element.count, element.missing
    end
    local function run(...)
      local reads = {}
      for _, sprite in ipairs({ ... }) do
        reads[#reads + 1] = { sprite = sprite, label = "30" }
      end
      tracker.onTick({ buffs = reads, debuffs = {} })
    end
    run(overload, presets.INFO.DEFENCE_BARRICADE.icon)
    rows.update()
    local group, upkeep = elements[name], elements.upkeepBuffs
    counting(group)
    counting(upkeep)
    assert.are.same({ 2, 0 }, { shown(group) })

    saved.setBuffRule("buffs", "DEFENCE_BARRICADE", showrules.read({ styles = { melee = true } }))
    assert.are.same({ 1, 0 }, { shown(group) })
    worn.style = "melee"
    assert.are.same({ 2, 0 }, { shown(group) })

    run()
    assert.are.same({ 0, 0 }, { shown(group) })
    saved.setKeepUp("DEFENCE_BARRICADE", true)
    saved.setKeepUp(overload, true)
    saved.seeBuff(overload)
    assert.are.same({ 2, 2 }, { shown(group) })
    assert.are.same({ 1, 1 }, { shown(upkeep) })
    -- On the Hidden tab, or taken off it, the added row alone keeps its tile.
    for _, category in ipairs({ "removed", "hidden" }) do
      saved.setBuffCategory(overload, category)
      assert.are.same({ 0, 0 }, { shown(upkeep) })
    end
    saved.setBuffRow(name, "on", false)
    assert.are.same({ 1, 1 }, { shown(upkeep) })
    saved.setBuffRow(name, "on", true)
    worn.style = "magic"
    assert.are.same({ 1, 1 }, { shown(group) })
  end)
end)
