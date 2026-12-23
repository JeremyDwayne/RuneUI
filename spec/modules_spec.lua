local fakeStore = require("spec/support/fake_store")
local modules = require("src/data/modules")
local settings = require("src/settings/settings")

-- Every module's state by id with each module in only on and the rest off, over a new install's settings.
local function only(...)
  local on = {}
  for _, module in ipairs(modules.LIST) do
    on[module.id] = false
  end
  for _, id in ipairs({ ... }) do
    on[id] = true
  end
  return on
end

-- The names of the reads into holds true, sorted.
local function wanted(into)
  local names = {}
  for name, want in pairs(into) do
    if want then
      names[#names + 1] = name
    end
  end
  table.sort(names)
  return names
end

describe("modules", function()
  it("turns each module on and off through the setting it mirrors, saving only a change", function()
    local store = fakeStore()
    local saved = settings.load(store)
    local start = modules.state(saved, {})
    assert.are.same({ false, false }, { start.meter, start.ammo })
    for _, module in ipairs(modules.LIST) do
      local writes = store.writes
      modules.set(saved, module.id, start[module.id])
      assert.are.equal(writes, store.writes, module.id)
      modules.set(saved, module.id, not start[module.id])
      assert.are.equal(not start[module.id], modules.state(saved, {})[module.id], module.id)
    end
    assert.are.same({ true, false, false, false, true, true, false }, {
      saved.appearance().meter,
      saved.appearance().nameplates,
      saved.sidebar().on,
      saved.bars().castbar.on,
      saved.ammo().icon.on,
      saved.ammo().text.on,
      saved.appearance().cooldownBars,
    })
  end)

  it("reads nothing from the client for a module that is off", function()
    assert.are.same({}, wanted(modules.reads(only(), {})))
    assert.are.same({ "group", "player", "players" }, wanted(modules.reads(only("party"), {})))
    assert.are.same({ "channel" }, wanted(modules.reads(only("castBar"), {})))
    assert.are.same({ "resources" }, wanted(modules.reads(only("resourceBars"), {})))
    assert.are.same({ "auras", "resources", "slots" }, wanted(modules.reads(only("cooldownBars"), {})))
    assert.are.same({ "effects", "target" }, wanted(modules.reads(only("targetDebuffs"), {})))
    assert.are.same({ "auras", "effects", "target" }, wanted(modules.reads(only("buffRows"), {}, true)))
    assert.are.same(
      { "auras", "effects", "resources", "slots", "target" },
      wanted(modules.reads(only("cooldownBars"), {}, false, true))
    )
    assert.are.same({}, wanted(modules.reads(only(), {}, true, true)))
    assert.are.same({ "effects", "target" }, wanted(modules.reads(only("targetFrame", "targetPlate"), {})))
    assert.are.same({}, wanted(modules.reads(only("targetPlate"), {})))
    -- The target's own name over its head goes while the game's panel names it.
    assert.are.same({ "target" }, wanted(modules.reads(only("enemyNames"), {})))
  end)

  it("holds a game interface only while the module standing in for it and the setting that hides it are on", function()
    local look = { hideTargetPanel = true, hideCastBar = true, hideBuffBars = true, hideDebuffBars = true }
    local all = modules.state(settings.load(fakeStore()), {})
    local held = { targetPanel = true, targetLock = true, castBar = true, buffs = true, debuffs = true }
    assert.are.same(held, modules.hides(all, look, {}))
    local none = { targetPanel = false, targetLock = true, castBar = false, buffs = false, debuffs = false }
    assert.are.same(none, modules.hides(only(), look, {}))
    local mixed = { targetPanel = false, targetLock = true, castBar = false, buffs = false, debuffs = true }
    assert.are.same(mixed, modules.hides(only("playerDebuffs"), look, {}))
    look.hideDebuffBars = false
    assert.are.same(none, modules.hides(only("playerDebuffs"), look, {}))
    assert.is_true(modules.hides(only("buffRows"), look, {}).buffs)
  end)

  it("leaves an undocked target panel's padlock in sight while RuneUI's nameplate stands beside it", function()
    local look = { hideTargetPanel = true }
    local function hidesLock(on, docked)
      return modules.hides(on, look, {}, docked).targetLock
    end
    local both = only("targetFrame", "targetPlate")
    assert.are.same({ true, false, true }, { hidesLock(both, true), hidesLock(both, false), hidesLock(both, nil) })
    assert.is_true(hidesLock(only("targetFrame"), false))
  end)
end)
