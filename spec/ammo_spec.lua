local ammo = require("src/track/ammo")
local bufftimes = require("src/track/bufftimes")

local DEATHSPORE = id.Obj.EGWD_BIK_CRITICAL_ARROW
local CHILL = id.Sprite.BUFF_ICON_WEN_ICY_CHILL
local SPORE_BUFF = -id.Obj.EGWD_BIK_CRITICAL_ARROW_5

-- A buff lookup over the src/track/bufftimes models given by sprite.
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
    assert.are.equal(0, ammo.model(reads, bar({}), bar({})).count)
  end)

  it("reads Deathspore's count, free cast and cooldown from the game's buff and debuff bar labels", function()
    local reads = { item = DEATHSPORE, name = "Deathspore arrows" }
    local tracker = bufftimes.tracker()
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
    tick({}, spore("28"))
    local row = ammo.rows(tracker.buff, tracker.debuff).ammoStacks
    assert.are.same({ "Spore wait 28s", "cooldown" }, { row.text, row.timer })
    tick({}, spore("1"))
    tick({}, {})
    local building = tick(spore("30<br>(1)"), {})
    assert.are.same({ 1, nil }, { building.count, building.cooldown })
  end)

  it("gives each ammo's stacks bar a row, gold at full, marked kept while its ammo is not in use", function()
    local rows = ammo.rows(
      bar({ [SPORE_BUFF] = { text = "30", stacks = "7" }, [CHILL] = { text = "30", stacks = "10" } }),
      bar({}),
      "ammoStacks"
    )
    assert.are.same({
      ammoStacks = { key = "ammoStacks", count = 7, max = 12, gold = 0, name = "Spore" },
      wenStacks = { key = "wenStacks", count = 10, max = 10, gold = 10, name = "Wen", kept = true },
    }, rows)
    rows = ammo.rows(bar({}), bar({}))
    assert.are.same({ 0, 0 }, { rows.ammoStacks.count, rows.wenStacks.count })
  end)

  it("drains a bar over its earned buff's time and over its cooldown", function()
    local rows = ammo.rows(
      bar({ [id.Sprite.BUFF_ICON_WEN_PRECISION] = { text = "7", fill = 7 / 9 } }),
      bar({ [SPORE_BUFF] = { text = "18", fill = 18 / 30 } }),
      "wenStacks"
    )
    assert.are.same({
      ammoStacks = {
        key = "ammoStacks",
        count = 8,
        max = 12,
        gold = 0,
        timer = "cooldown",
        text = "Spore wait 18s",
        kept = true,
      },
      wenStacks = { key = "wenStacks", count = 8, max = 10, gold = 0, timer = "buff", text = "Icy 7s" },
    }, rows)
    local free = bar({ [SPORE_BUFF] = { text = "9" } })
    local row = ammo.rows(free, free).ammoStacks
    assert.are.same({ 12, "buff", "Free cast 9s" }, { row.count, row.timer, row.text })
  end)

  it("drains Deathspore's free cast over its own 9 s, though its 30 s stacks showed on the same icon", function()
    local tracker = bufftimes.tracker()
    local function count(label)
      tracker.onTick({ buffs = { { sprite = SPORE_BUFF, label = label } }, debuffs = {} })
      return ammo.rows(tracker.buff, tracker.debuff).ammoStacks.count
    end
    for _ = 1, 6 do
      count("30<br>(11)")
    end
    assert.are.same({ 12, 8, 2 }, { count("9"), count("6"), count("1") })
  end)

  it("becomes the earned buff with its time while it runs", function()
    local reads = { item = DEATHSPORE, name = "Deathspore arrows" }
    local earned = { sprite = SPORE_BUFF, text = "9", left = 9, full = 9, fill = 1 }
    local model =
      ammo.model(reads, bar({ [SPORE_BUFF] = earned }), bar({ [SPORE_BUFF] = { sprite = SPORE_BUFF, text = "30" } }))
    assert.are.same({ "Free ability", "Free", "9" }, { model.name, model.short, model.earned.text })
  end)

  it("shows ammo with no stacks and a spell by name alone", function()
    local ful = ammo.model({ item = id.Obj.DINARROW_FUL, name = "Ful arrows" }, bar({}))
    assert.are.same({ "Ful", nil }, { ful.short, ful.count })
    local bolts = ammo.model({ item = 9244, name = "Ruby bolts (e)" }, bar({}))
    assert.are.equal("Ruby", bolts.short)
    local spell = ammo.model({ icon = 14738, name = "Fire Surge" }, bar({}))
    assert.are.same({ 14738, "Fire" }, { spell.icon, spell.short })
    assert.is_nil(ammo.model(nil, bar({})))
  end)

  it(
    "makes the Ammo in use tile: stacks as its count, the earned buff as its buff, cooling as stacks wait, or empty",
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
      assert.are.same({ false, 28, 30 }, { waiting.ready, waiting.remaining, waiting.cooldown })
      assert.are.same({ -DEATHSPORE }, { waiting.icon, waiting.buff, waiting.count })
      local none = ammo.tile(nil)
      assert.are.same({ ammo.KEY, nil, true, true }, { none.key, none.icon, none.ready, none.empty })
    end
  )
end)
