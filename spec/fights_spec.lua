local fights = require("src/track/fights")

local RICOCHET = { key = "RANGED_GREATER_RICOCHET", name = "Greater Ricochet", icon = 1 }
local GALESHOT = { key = "RANGED_GALESHOT", name = "Galeshot", icon = 2 }

-- A tracker with tick(reads) and cast(info): cast sends the just-used var for info, as the game does right after a
-- server tick, and tick runs one server tick with reads over the last ones given.
local function harness()
  local tracker = fights.tracker()
  local reads = { inCombat = false, shown = true }
  local used = nil
  local h = { tracker = tracker }
  function h.tick(changes)
    for key, value in pairs(changes or {}) do
      reads[key] = value
    end
    return tracker.onTick(reads, function()
      return used
    end)
  end
  function h.ticks(count, changes)
    local finished = nil
    for _ = 1, count do
      finished = h.tick(changes) or finished
    end
    return finished
  end
  function h.cast(info)
    used = info
    tracker.onVar("COMBATV2_JUST_USED_ABILITY", 1, 1)
  end
  return h
end

describe("fights.parseTotal", function()
  it("reads the game's rounded and precise totals", function()
    assert.are.equal(0, (fights.parseTotal("0")))
    assert.are.equal(3200, (fights.parseTotal("3.2K")))
    assert.are.equal(983000, (fights.parseTotal("983K")))
    assert.are.equal(1200000, (fights.parseTotal("1.2M")))
    assert.are.equal(101813, (fights.parseTotal("101,813")))
    assert.are.same({ 3200, "rounded" }, { fights.parseTotal("3.2K") })
    assert.are.same({ 101813, "precise" }, { fights.parseTotal("101,813") })
    assert.are.same({ 950 }, { fights.parseTotal("950") })
    assert.is_nil(fights.parseTotal("-"))
    assert.is_nil(fights.parseTotal(nil))
  end)
end)

describe("fights text", function()
  it("shortens a number and gives ticks as minutes and seconds", function()
    assert.are.equal("950", fights.short(950))
    assert.are.equal("12.3K", fights.short(12345))
    assert.are.equal("612K", fights.short(612000))
    assert.are.equal("1.6M", fights.short(1600000))
    -- Rounded down, so a number never overstates or runs to four figures.
    assert.are.equal("1.9K", fights.short(1960))
    assert.are.equal("99.9K", fights.short(99960))
    assert.are.equal("999K", fights.short(999999))
    assert.are.equal("1.0M", fights.short(1000000))
    assert.are.equal("999M", fights.short(999999999))
    assert.are.equal("2:10", fights.clock(217))
    assert.are.equal("0:00", fights.clock(0))
  end)
end)

describe("fights.tracker", function()
  it("shows nothing before a fight", function()
    local h = harness()
    h.tick({ total = "500" })
    assert.is_nil(h.tracker.model())
  end)

  it("counts a fight's damage from the total before it, with its time and damage per second", function()
    local h = harness()
    h.tick({ total = "1,000" })
    h.tick({ inCombat = true, target = "Training dummy" })
    h.ticks(9, { total = "7,000" })
    local model = h.tracker.model()
    assert.are.equal("Training dummy", model.name)
    assert.is_true(model.active)
    assert.are.equal(10, model.ticks)
    assert.are.equal(6000, model.damage)
    assert.are.equal(1000, model.dps)
    assert.are.equal(60000, model.dpm)
  end)

  it("ends a fight after 10 ticks out of combat, timed to its last hit, and keeps showing it", function()
    local h = harness()
    h.tick({ total = "0" })
    h.tick({ inCombat = true, target = "Vorago", boss = "Vorago" })
    h.ticks(4, { total = "3,000" })
    assert.is_nil(h.ticks(9, { inCombat = false, boss = false }))
    local finished = h.tick()
    assert.are.same({ name = "Vorago", boss = true, ticks = 2, damage = 3000, casts = {}, abilities = {} }, finished)
    local model = h.tracker.model()
    assert.is_false(model.active)
    assert.are.equal(3000, model.damage)
    assert.are.equal(2, model.ticks)
  end)

  it("carries a fight on when combat comes back inside 10 ticks or its boss bar still shows", function()
    local h = harness()
    h.tick({ total = "0" })
    h.tick({ inCombat = true, boss = "Vorago" })
    h.ticks(9, { inCombat = false, boss = false })
    assert.is_nil(h.tick({ inCombat = true }))
    assert.is_nil(h.ticks(30, { inCombat = false, boss = "Vorago" }))
    assert.is_true(h.tracker.model().active)
    assert.is_truthy(h.ticks(10, { boss = false }))
  end)

  it("keeps the damage counted when the total is reset mid fight", function()
    local h = harness()
    h.tick({ total = "10,000" })
    h.tick({ inCombat = true })
    h.tick({ total = "14,000" })
    h.tick({ total = "0" })
    h.tick({ total = "2,500" })
    assert.are.equal(6500, h.tracker.model().damage)
  end)

  it("counts on from a total that changes between precise and rounded values, mid fight or between fights", function()
    local h = harness()
    h.tick({ total = "5,000,000" })
    h.tick({ inCombat = true })
    h.tick({ total = "5,010,000" })
    assert.are.equal(10000, h.tracker.model().damage)
    -- Precise values goes off: the total reads lower, and is no reset.
    h.tick({ total = "5.0M" })
    assert.are.equal(10000, h.tracker.model().damage)
    h.tick({ total = "5.1M" })
    assert.are.equal(110000, h.tracker.model().damage)
    -- And on again, reading higher than the rounded total did.
    h.tick({ total = "5,163,000" })
    assert.are.equal(110000, h.tracker.model().damage)
    local finished = h.ticks(fights.GRACE, { inCombat = false })
    assert.are.equal(110000, finished.damage)
    -- The setting changes between fights, and the next fight counts none of the difference.
    h.tick({ inCombat = true, total = "5.2M" })
    h.tick({ total = "5.3M" })
    assert.are.equal(100000, h.tracker.model().damage)
  end)

  it("gives no number while the total is not shown, and counts what catches up before the next fight", function()
    local h = harness()
    h.tick({ inCombat = true, total = "1,000" })
    h.tick({ shown = false })
    h.ticks(3)
    local model = h.tracker.model()
    assert.is_nil(model.damage)
    local finished = h.ticks(10, { inCombat = false })
    assert.is_nil(finished.damage)
    h.tick({ shown = true, total = "9,000" })
    assert.are.equal(8000, h.tracker.model().damage)
  end)

  it("gives no damage for a fight that ends with the total hidden, and keeps it out of the next fight's", function()
    local h = harness()
    h.tick({ total = "1,000" })
    h.tick({ inCombat = true, boss = "Vorago" })
    h.tick({ total = "5,000" })
    h.tick({ shown = false })
    local finished = h.ticks(10, { inCombat = false, boss = false })
    assert.is_nil(finished.damage)
    assert.is_nil(h.tracker.model().damage)
    h.ticks(fights.CATCH_UP)
    h.tick({ inCombat = true, shown = true, total = "9,000" })
    h.tick({ total = "9,500" })
    assert.are.equal(500, h.tracker.model().damage)
  end)

  it("counts a fight from when Metrics opens mid fight, and ends it without a full damage", function()
    local h = harness()
    h.tick({ inCombat = true, shown = false })
    h.ticks(5)
    h.tick({ shown = true, total = "50,000" })
    h.tick({ total = "52,000" })
    local model = h.tracker.model()
    assert.are.same({ 8, 2000, fights.dps(2000, 2) }, { model.ticks, model.damage, model.dps })
    assert.is_nil(h.ticks(10, { inCombat = false }).damage)
    assert.are.same({ 2000, fights.dps(2000, 2) }, { model.damage, model.dps })
    assert.is_false(h.tracker.wantsTotal())
    h.tick({ inCombat = true })
    h.tick({ total = "53,000" })
    assert.are.equal(1000, h.tracker.model().damage)
  end)

  it("says why a fight has no damage: Metrics closed, its damage column missing, or closed until the end", function()
    local h = harness()
    h.tick({ inCombat = true, shown = false, open = false })
    local model = h.tracker.model()
    assert.are.equal("closed", model.missing)
    h.tick({ open = true })
    assert.are.equal("column", model.missing)
    h.tick({ shown = true, total = "50,000" })
    assert.is_nil(model.missing)

    local closed = harness()
    closed.tick({ inCombat = true, shown = false, open = false })
    closed.ticks(10, { inCombat = false })
    assert.are.equal("missed", closed.tracker.model().missing)
  end)

  it("logs every send of the just-used ability as a cast and ranks abilities by casts", function()
    local h = harness()
    h.tick({ inCombat = true })
    h.cast(GALESHOT)
    h.tick()
    h.cast(RICOCHET)
    h.tick()
    h.cast(RICOCHET)
    h.tick()
    local model = h.tracker.model()
    assert.are.equal(3, model.casts)
    assert.are.same({
      { key = RICOCHET.key, name = "Greater Ricochet", icon = 1, casts = 2, first = 1 },
      { key = GALESHOT.key, name = "Galeshot", icon = 2, casts = 1, first = 0 },
    }, model.abilities)
    local finished = h.ticks(10, { inCombat = false })
    assert.are.same({ { 0, GALESHOT.key }, { 1, RICOCHET.key }, { 2, RICOCHET.key } }, finished.casts)
    assert.are.same({ name = "Galeshot", icon = 2 }, finished.abilities[GALESHOT.key])
  end)

  it("ranks every ability cast, however many", function()
    local h = harness()
    h.tick({ inCombat = true })
    for i = 1, 7 do
      h.cast({ key = "ABILITY_" .. i, name = "Ability " .. i })
      h.tick()
    end
    local abilities = h.tracker.model().abilities
    assert.are.same({ 7, "ABILITY_1", "ABILITY_7" }, { #abilities, abilities[1].key, abilities[7].key })
  end)

  it("keeps a fight's first 600 casts", function()
    local h = harness()
    h.tick({ inCombat = true })
    for _ = 1, 605 do
      h.cast(GALESHOT)
      h.tick()
    end
    assert.are.equal(600, h.tracker.model().casts)
  end)

  it(
    "wants the total during a fight and after one that ended without it, for a while, and not once out of combat",
    function()
      local h = harness()
      h.tick({ total = "0" })
      assert.is_false(h.tracker.wantsTotal())
      h.tick({ inCombat = true })
      assert.is_true(h.tracker.wantsTotal())
      h.ticks(10, { inCombat = false })
      assert.is_false(h.tracker.wantsTotal())
      h.tick({ inCombat = true, shown = false })
      h.ticks(10, { inCombat = false })
      assert.is_true(h.tracker.wantsTotal())
      h.ticks(fights.CATCH_UP)
      assert.is_false(h.tracker.wantsTotal())
    end
  )

  it("reports a change once, and none on a tick out of combat", function()
    local h = harness()
    h.tick({ inCombat = true })
    assert.is_true(h.tracker.changed())
    assert.is_false(h.tracker.changed())
    h.ticks(10, { inCombat = false })
    h.tracker.changed()
    h.tick()
    assert.is_false(h.tracker.changed())
  end)
end)

describe("fights.best and fights.compare", function()
  local function saved(boss, ticks, damage)
    return { boss = boss, ticks = ticks, damage = damage, abilities = { RICOCHET, GALESHOT } }
  end

  it("finds the kill of a boss with the most damage per second", function()
    local slow = saved("Vorago", 600, 4000000)
    local fast = saved("Vorago", 500, 4000000)
    local other = saved("Raksha", 100, 4000000)
    assert.are.equal(fast, fights.best({ slow, other, fast }, "Vorago"))
    assert.is_nil(fights.best({ other }, "Vorago"))
  end)

  it("sets a fight against another: time, damage, casts and casts by ability", function()
    local now = saved("Vorago", 570, 4100000)
    local best = saved("Vorago", 500, 4300000)
    local nowLog = { { 0, GALESHOT.key }, { 3, RICOCHET.key }, { 6, RICOCHET.key } }
    local bestLog = { { 0, GALESHOT.key }, { 3, GALESHOT.key } }
    assert.are.same({
      ticks = { 570, 500 },
      damage = { 4100000, 4300000 },
      casts = { 3, 2 },
      abilities = {
        { key = RICOCHET.key, name = "Greater Ricochet", icon = 1, now = 2, best = 0 },
        { key = GALESHOT.key, name = "Galeshot", icon = 2, now = 1, best = 2 },
      },
    }, fights.compare(now, nowLog, best, bestLog))
  end)
end)
