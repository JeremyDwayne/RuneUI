local ammo = require("src/ammo")
local auras = require("src/auras")

local DEATHSPORE = id.Obj.EGWD_BIK_CRITICAL_ARROW
local SPORE_BUFF = -id.Obj.EGWD_BIK_CRITICAL_ARROW_5

-- A buff lookup over the src/auras models given by sprite.
local function bar(models)
  return function(sprite)
    return models[sprite]
  end
end

describe("ammo", function()
  it("counts Deathspore's stacks from its buff bar label, and none before the first", function()
    local reads = { item = DEATHSPORE, name = "Deathspore arrows" }
    local building =
      ammo.model(reads, bar({ [SPORE_BUFF] = { sprite = SPORE_BUFF, text = "30", stacks = "7", left = 30 } }))
    assert.are.same({ -DEATHSPORE, "Spore", 7, 12 }, { building.icon, building.short, building.count, building.max })
    assert.are.same({ key = "ammoStacks", count = 7, max = 12, gold = 0 }, ammo.row(building))
    assert.are.equal(0, ammo.model(reads, bar({})).count)
  end)

  it("reads Deathspore's count and free cast from the game's buff bar labels", function()
    local reads = { item = DEATHSPORE, name = "Deathspore arrows" }
    local tracker = auras.tracker()
    for _ = 1, 4 do
      tracker.onTick({ buffs = { { sprite = SPORE_BUFF, label = "30<br>(7)" } }, debuffs = {} })
    end
    assert.are.equal(7, ammo.model(reads, tracker.buff).count)
    tracker.onTick({ buffs = { { sprite = SPORE_BUFF, label = "30<br>(8)" } }, debuffs = {} })
    assert.are.equal(8, ammo.model(reads, tracker.buff).count)
    for _ = 1, 4 do
      tracker.onTick({ buffs = { { sprite = SPORE_BUFF, label = "9" } }, debuffs = {} })
    end
    tracker.onTick({ buffs = {}, debuffs = { { sprite = SPORE_BUFF, label = "30" } } })
    assert.are.equal(0, ammo.model(reads, tracker.buff).count)
    tracker.onTick({ buffs = { { sprite = SPORE_BUFF, label = "9" } }, debuffs = {} })
    for _ = 1, 4 do
      tracker.onTick({ buffs = { { sprite = SPORE_BUFF, label = "9" } }, debuffs = {} })
    end
    assert.are.same(
      { "Free", "9" },
      { ammo.model(reads, tracker.buff).short, ammo.model(reads, tracker.buff).earned.text }
    )
  end)

  it("becomes the earned buff with its time while it runs, the stacks bar full with words", function()
    local reads = { item = DEATHSPORE, name = "Deathspore arrows" }
    local earned = { sprite = SPORE_BUFF, text = "9", left = 9, full = 9, fill = 1 }
    local model = ammo.model(reads, bar({ [SPORE_BUFF] = earned }))
    assert.are.same({ "Free ability", "Free", "9" }, { model.name, model.short, model.earned.text })
    assert.are.same({ key = "ammoStacks", count = 12, max = 12, gold = 12, words = "next cast" }, ammo.row(model))
  end)

  it("shows ammo with no stacks and a spell by name alone, with no stacks bar", function()
    local ful = ammo.model({ item = id.Obj.DINARROW_FUL, name = "Ful arrows" }, bar({}))
    assert.are.same({ "Ful", nil }, { ful.short, ful.count })
    assert.is_nil(ammo.row(ful))
    local bolts = ammo.model({ item = 9244, name = "Ruby bolts (e)" }, bar({}))
    assert.are.equal("Ruby", bolts.short)
    local spell = ammo.model({ icon = 14738, name = "Fire Surge" }, bar({}))
    assert.are.same({ 14738, "Fire" }, { spell.icon, spell.short })
    assert.is_nil(ammo.model(nil, bar({})))
  end)
end)
