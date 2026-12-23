-- Loaded before the fake, whose id table holds fewer kinds of names than the game interfaces need.
require("src/game/interfaces")
local fake = require("spec/support/fake_ui")
local fakeStore = require("spec/support/fake_store")
local auras = require("src/track/auras")
local buffhud = require("src/hud/buffhud")
local cooldowns = require("src/track/cooldowns")
local modules = require("src/data/modules")
local presets = require("src/data/presets")
local settings = require("src/settings/settings")
local showrules = require("src/track/showrules")
local spirits = require("src/data/spirits")
local unlocks = require("src/track/unlocks")
local view = require("src/elements/view")

local function none()
  return {}
end

-- The rows on a HUD of their own with saved, on and tracker, showing for worn, { style, hands }.
local function build(saved, on, tracker, elements, worn)
  local root = fake.component()
  local abilities = cooldowns.tracker()
  abilities.seed(presets.INFO)
  return buffhud.create(root, {
    saved = saved,
    on = on,
    wants = {},
    elements = elements,
    tooltip = view.tooltip(root),
    info = none,
    abilities = { unlocks = unlocks.create({}), tracker = abilities },
    combat = { hidden = {}, onTarget = none, targetDebuff = none },
    buffs = tracker,
    effects = { timers = none, debuffs = none },
    plate = { debuffs = none },
    rules = function()
      return worn
    end,
    adopt = function(element)
      return element
    end,
  })
end

describe("buffhud", function()
  before_each(fake.reset)

  -- Edit mode outlines every element but one whose inUse is false.
  it("puts a row out of use with its module, and keeps the upkeep row for the missing buffs alone", function()
    local saved = settings.load(fakeStore())
    local elements, on = {}, modules.state(saved, {})
    local rows = build(saved, on, auras.tracker(), elements, {})
    local function inUse()
      rows.update()
      local out = {}
      for _, name in ipairs({ "targetDebuffs", "playerDebuffs", "upkeepBuffs", "combatBuffs" }) do
        out[#out + 1] = elements[name].inUse
      end
      return out
    end
    assert.are.same({ true, true, true, true }, inUse())
    on.targetDebuffs, on.playerDebuffs, on.buffRows = false, false, false
    assert.are.same({ false, false, true, false }, inUse())
    on.missingBuffs = false
    assert.are.same({ false, false, false, false }, inUse())
  end)

  it("counts the spirits up against those the player can have out", function()
    local saved, tracker, out = settings.load(fakeStore()), auras.tracker(), nil
    function tracker.setConjures(n)
      out = n
    end
    build(saved, modules.state(saved, {}), tracker, {}, {}).update()
    assert.are.equal(#spirits.LIST, out)
  end)

  it("shows a custom group's icons by the weapons and Keep up set for each, as the rows show theirs", function()
    local saved = settings.load(fakeStore())
    local elements, on, worn = {}, modules.state(saved, {}), { style = "magic", hands = "two" }
    local tracker = auras.tracker()
    local rows = build(saved, on, tracker, elements, worn)
    local overload = id.Sprite.COMBAT_ICON_BUFF_0
    local name = saved.addBuffGroup()
    saved.setInBuffGroup(name, overload, true)
    saved.setInBuffGroup(name, "DEFENCE_BARRICADE", true)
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
    for _, element in ipairs({ group, upkeep }) do
      local update = element.update
      element.update = function(models, ...)
        element.count, element.missing = #models, 0
        for _, model in ipairs(models) do
          element.missing = element.missing + (model.missing and 1 or 0)
        end
        return update(models, ...)
      end
    end
    assert.are.same({ 2, 0 }, { shown(group) })

    saved.setAuraRule("buffs", "DEFENCE_BARRICADE", showrules.read({ styles = { melee = true } }))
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
    -- Hidden from the rows, the group alone keeps its tile.
    saved.setAuraCategory(overload, "hidden")
    assert.are.same({ 0, 0 }, { shown(upkeep) })
    saved.setBuffGroupOn(name, false)
    assert.are.same({ 1, 1 }, { shown(upkeep) })
    saved.setBuffGroupOn(name, true)
    worn.style = "magic"
    assert.are.same({ 1, 1 }, { shown(group) })
    on.missingBuffs = false
    assert.are.same({ 0, 0 }, { shown(group) })
  end)
end)
