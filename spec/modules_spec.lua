local fakeStore = require("spec/support/fake_store")
local modules = require("src/data/modules")
local settings = require("src/settings/settings")

-- A modules.state result with each part named on and the rest off.
local function only(...)
  local on = { runningBuffs = false }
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
  it("turns each part on and off through the setting it mirrors, saving only a change", function()
    local store = fakeStore()
    local saved = settings.load(store)
    for _, module in ipairs(modules.LIST) do
      local writes, was = store.writes, module.get(saved)
      modules.set(saved, module.id, was)
      assert.are.equal(writes, store.writes, module.id)
      modules.set(saved, module.id, not was)
      assert.are.equal(not was, module.get(saved), module.id)
    end
    assert.are.same({ true, false, false, false }, {
      saved.appearance().meter,
      saved.appearance().plates,
      saved.sidebar().on,
      saved.resourceBars().castbar.on,
    })
  end)

  it("hides a module's parts while it is off, and keeps the switch each has", function()
    local saved = settings.load(fakeStore())
    modules.set(saved, "targetFrame", false)
    modules.set(saved, "unitFrames", false)
    local on = modules.state(saved, {})
    assert.are.same({ false, false, false }, { on.unitFrames, on.playerFrame, on.targetFrame })
    modules.set(saved, "unitFrames", true)
    modules.state(saved, on)
    assert.are.same({ true, true, false }, { on.unitFrames, on.playerFrame, on.targetFrame })
  end)

  it(
    "counts Combat and Upkeep as showing the buffs running, not missing buffs alone or a bar of the player's",
    function()
      local saved = settings.load(fakeStore())
      local function shows(...)
        local switches = { ... }
        for i, id in ipairs({ "buffRows", "combatBuffs", "upkeepBuffs" }) do
          modules.set(saved, id, switches[i])
        end
        return modules.state(saved, {}).runningBuffs
      end
      assert.are.same({ true, true, false }, {
        shows(true, true, false),
        shows(true, false, true),
        shows(true, false, false),
      })
      saved.setBuffTimer("upkeepBuffs", "shown", "missing")
      saved.addBuffRow()
      assert.are.same({ false, false }, { shows(true, false, true), shows(false, true, true) })
    end
  )

  it("reads for bars only while one of them is on, as the ammo, cast bar and target debuffs need none of it", function()
    local saved = settings.load(fakeStore())
    for _, module in ipairs(modules.LIST) do
      modules.set(saved, module.id, false)
    end
    for _, name in ipairs(saved.cooldownBarNames()) do
      saved.setCooldownBar(name, "on", false)
    end
    for name in pairs(saved.resourceBars()) do
      saved.setResourceBar(name, "on", name == "castbar")
    end
    local function reads(id)
      modules.set(saved, id, true)
      local names = wanted(modules.reads(modules.state(saved, {}), {}))
      modules.set(saved, id, false)
      return names
    end
    assert.are.same({ {}, { "channel" }, {} }, { reads("cooldownBars"), reads("resourceBars"), reads("buffRows") })
    saved.setCooldownBar("major", "on", true)
    saved.setResourceBar("resource", "on", true)
    saved.addBuffRow()
    assert.are.same(
      { { "buffs", "resources", "slots" }, { "channel", "resources" }, { "buffs" } },
      { reads("cooldownBars"), reads("resourceBars"), reads("buffRows") }
    )
  end)

  it("reads nothing from the client for a module that is off", function()
    assert.are.same({}, wanted(modules.reads(only(), {})))
    assert.are.same({ "group", "player", "players" }, wanted(modules.reads(only("party"), {})))
    assert.are.same({ "group", "player", "players" }, wanted(modules.reads(only("nameplates"), {})))
    assert.are.same({ "channel" }, wanted(modules.reads(only("castBar"), {})))
    for _, module in ipairs({ "combatBuffs", "upkeepBuffs", "playerDebuffs", "extraAction" }) do
      assert.are.same({ "buffs" }, wanted(modules.reads(only(module), {})), module)
    end
    assert.are.same({ "effects", "target" }, wanted(modules.reads(only("targetDebuffs"), {})))
    assert.are.same({ "effects", "target" }, wanted(modules.reads(only("buffRows"), {}, true)))
    assert.are.same({ "effects", "target" }, wanted(modules.reads(only("cooldownBars"), {}, false, true)))
    assert.are.same({}, wanted(modules.reads(only(), {}, true, true)))
    assert.are.same({ "target" }, wanted(modules.reads(only("targetFrame"), {})))
    assert.are.same({ "effects", "npcs", "target" }, wanted(modules.reads(only("targetPlate"), {})))
    -- The target's own name over its head goes while the game's panel names it.
    assert.are.same({ "npcs", "target" }, wanted(modules.reads(only("enemyNames"), {})))
  end)

  it("holds a game interface only while the module standing in for it and the setting that hides it are on", function()
    local look = { hideTargetPanel = true, hideCastBar = true, hideBuffBars = true, hideDebuffBars = true }
    look.hideBossBar, look.hideBossTimer, look.labels = true, true, { bossTimer = { on = true } }
    local all = modules.state(settings.load(fakeStore()), {})
    local held = { targetPanel = true, targetLock = true, castBar = true, buffs = true, debuffs = true }
    held.bossBar, held.bossTimer = true, true
    assert.are.same(held, modules.hides(all, look, {}))
    local none = { targetPanel = false, targetLock = true, castBar = false, buffs = false, debuffs = false }
    none.bossBar, none.bossTimer = false, false
    assert.are.same(none, modules.hides(only(), look, {}))
    local mixed = { targetPanel = false, targetLock = true, castBar = false, buffs = false, debuffs = true }
    mixed.bossBar, mixed.bossTimer = false, false
    assert.are.same(mixed, modules.hides(only("playerDebuffs"), look, {}))
    look.hideDebuffBars = false
    assert.are.same(none, modules.hides(only("playerDebuffs"), look, {}))
    assert.is_true(modules.hides(only("runningBuffs"), look, {}).buffs)
    -- The target's frame and its nameplate each stand in for its panel, whether or not the other is on.
    for _, id in ipairs({ "targetFrame", "targetPlate" }) do
      assert.is_true(modules.hides(only(id), look, {}).targetPanel)
    end
    -- The boss frame stands in for the game's timer only while it shows one, and not for its button.
    assert.is_false(modules.hides(all, look, {}, nil, true).bossTimer)
    look.labels.bossTimer.on = false
    assert.is_false(modules.hides(all, look, {}).bossTimer)
  end)

  it("leaves an undocked target panel's padlock in sight while RuneUI's nameplate stands beside it", function()
    local look = { hideTargetPanel = true, labels = { bossTimer = { on = true } } }
    local function hidesLock(on, docked)
      return modules.hides(on, look, {}, docked).targetLock
    end
    local both = only("targetFrame", "targetPlate")
    assert.are.same({ true, false, true }, { hidesLock(both, true), hidesLock(both, false), hidesLock(both, nil) })
    assert.is_true(hidesLock(only("targetFrame"), false))
  end)
end)
