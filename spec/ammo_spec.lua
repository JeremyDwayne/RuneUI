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
      ammo.model(reads, bar({ [SPORE_BUFF] = { sprite = SPORE_BUFF, text = "30", stacks = "7", left = 30 } }), bar({}))
    assert.are.same({ -DEATHSPORE, "Spore", 7, 12 }, { building.icon, building.short, building.count, building.max })
    assert.are.same({ key = "ammoStacks", count = 7, max = 12, gold = 0 }, ammo.row(building))
    assert.are.equal(0, ammo.model(reads, bar({}), bar({})).count)
  end)

  it("reads Deathspore's count, free cast and cooldown from the game's buff and debuff bar labels", function()
    local reads = { item = DEATHSPORE, name = "Deathspore arrows" }
    local tracker = auras.tracker()
    local function tick(buffs, debuffs)
      tracker.onTick({ buffs = buffs, debuffs = debuffs })
      return ammo.model(reads, tracker.buff, tracker.debuff)
    end
    local function spore(label)
      return { { sprite = SPORE_BUFF, label = label } }
    end
    for _ = 1, 4 do
      assert.are.equal(5, tick(spore("30<br>(5)"), {}).count)
    end
    for _, labels in ipairs({ { "10", "31" }, { "9", "30" }, { "9", "29" }, { "9", "29" }, { "9", "29" } }) do
      local free = tick(spore(labels[1]), spore(labels[2]))
      assert.are.same({ "Free", labels[1], nil }, { free.short, free.earned.text, free.cooldown })
    end
    tick({}, spore("29"))
    local waiting = tick({}, spore("29"))
    assert.are.same({ "Spore", 0, "29", nil }, { waiting.short, waiting.count, waiting.cooldown, waiting.earned })
    local row = ammo.row(tick({}, spore("28")))
    assert.are.same({ "28", true }, { row.text, row.cooling })
    tick({}, spore("1"))
    tick({}, {})
    local building = tick(spore("30<br>(1)"), {})
    assert.are.same({ 1, nil }, { building.count, building.cooldown })
  end)

  it("shows the cooldown as red blocks for the time left of its full length, with its seconds", function()
    local reads = { item = DEATHSPORE, name = "Deathspore arrows" }
    local function row(text, fill)
      local waiting = { sprite = SPORE_BUFF, text = text, left = fill * 30, full = 30, fill = fill }
      return ammo.row(ammo.model(reads, bar({}), bar({ [SPORE_BUFF] = waiting })))
    end
    assert.are.same(
      { key = "ammoStacks", count = 8, max = 12, gold = 0, cooling = true, text = "20" },
      row("20", 20 / 30)
    )
    assert.are.equal(1, row("1", 1 / 30).count)
  end)

  it("becomes the earned buff with its time while it runs, the stacks bar full with words", function()
    local reads = { item = DEATHSPORE, name = "Deathspore arrows" }
    local earned = { sprite = SPORE_BUFF, text = "9", left = 9, full = 9, fill = 1 }
    local model =
      ammo.model(reads, bar({ [SPORE_BUFF] = earned }), bar({ [SPORE_BUFF] = { sprite = SPORE_BUFF, text = "30" } }))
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

  it(
    "makes the Ammo in use tile: stacks as its count, the earned buff or cooldown as its buff, empty with none",
    function()
      local reads = { item = DEATHSPORE, name = "Deathspore arrows" }
      local building =
        ammo.tile(ammo.model(reads, bar({ [SPORE_BUFF] = { sprite = SPORE_BUFF, stacks = "7" } }), bar({})))
      assert.are.same(
        { ammo.KEY, -DEATHSPORE, "7", true, nil, true, "Spore" },
        { building.key, building.icon, building.count, building.ready, building.buff, building.item, building.short }
      )
      local earned = { sprite = SPORE_BUFF, text = "9", fill = 1 }
      local free = ammo.tile(ammo.model(reads, bar({ [SPORE_BUFF] = earned }), bar({})))
      assert.are.same({ SPORE_BUFF, "9", 1 }, { free.buff.sprite, free.buff.text, free.buff.fill })
      assert.is_nil(free.count)
      local waiting =
        ammo.tile(ammo.model(reads, bar({}), bar({ [SPORE_BUFF] = { sprite = SPORE_BUFF, text = "28" } })))
      assert.are.same({ "28", nil }, { waiting.buff.text, waiting.count })
      local none = ammo.tile(nil)
      assert.are.same({ ammo.KEY, nil, true, true }, { none.key, none.icon, none.ready, none.empty })
    end
  )
end)
