local bufftimes = require("src/track/bufftimes")

local ANTIFIRE = 30093
local INCITE = 14766
local SONIC = 27432
local AFTERSHOCK = 26466
local STUN = 14695
local BLOODLUST = 23876
local PORTER = -29293

local function buffs(...)
  local list = {}
  for i = 1, select("#", ...), 2 do
    list[#list + 1] = { sprite = select(i, ...), label = select(i + 1, ...) }
  end
  return { buffs = list, debuffs = {} }
end

local NO_RANK = {}
-- Row filters that show every debuff, mark no buff Keep up and rank nothing.
local ALL = {
  tracked = function()
    return true
  end,
  shows = function()
    return true
  end,
  keepUp = {},
  rank = function()
    return NO_RANK
  end,
}

-- The row model for sprite in row, or nil.
local function shown(tracker, row, sprite, categories)
  for _, model in ipairs(tracker.rows(categories or {}, {}, ALL)[row]) do
    if model.sprite == sprite then
      return model
    end
  end
end

describe("bufftimes.parse", function()
  it("reads seconds, minutes to the top of the minute, hours, days and stacks", function()
    assert.are.same({ seconds = 20, low = 19, text = "20", stacks = "5" }, bufftimes.parse("20<br>(5)"))
    assert.are.same({ seconds = 20, low = 19, text = "20", stacks = "5" }, bufftimes.parse("20(5)"))
    assert.are.same({ seconds = 419, low = 360, text = "6m" }, bufftimes.parse("6m"))
    assert.are.same({ seconds = 419, low = 360, text = "6m", stacks = "5" }, bufftimes.parse("6m (5)"))
    assert.are.same({ seconds = 21599, low = 18000, text = "5hr" }, bufftimes.parse("5hr"))
    assert.are.same({ seconds = 259199, low = 172800, text = "2d" }, bufftimes.parse("2d"))
  end)

  it("reads any other value as the game writes it, with no timer", function()
    for _, label in ipairs({ "47%", "247/1 K", "1.2K", "47% xp" }) do
      assert.are.same({ text = label }, bufftimes.parse(label))
    end
    assert.are.same({ seconds = 20, low = 19, text = "20", stacks = "47%" }, bufftimes.parse("20<br>((47)%)"))
    assert.are.same({}, bufftimes.parse(""))
    assert.are.same({}, bufftimes.parse(nil))
  end)
end)

describe("bufftimes.tracker", function()
  it("sorts a new buff by its first time left: combat up to a minute, upkeep above, hidden with no timer", function()
    local tracker = bufftimes.tracker()
    local new = tracker.onTick(buffs(SONIC, "60", ANTIFIRE, "6m", AFTERSHOCK, "47%"))
    assert.are.same({
      { sprite = SONIC, category = "combat" },
      { sprite = ANTIFIRE, category = "upkeep" },
      { sprite = AFTERSHOCK, category = "hidden" },
    }, new)
    assert.are.same({}, tracker.onTick(buffs(SONIC, "59", ANTIFIRE, "6m", AFTERSHOCK, "47%")))
    assert.is_not_nil(shown(tracker, "combatBuffs", SONIC))
    assert.is_not_nil(shown(tracker, "upkeepBuffs", ANTIFIRE))
    assert.is_nil(shown(tracker, "combatBuffs", AFTERSHOCK) or shown(tracker, "upkeepBuffs", AFTERSHOCK))
  end)

  it("takes in a buff between server ticks without counting the others down a tick", function()
    local tracker = bufftimes.tracker()
    tracker.onTick(buffs(SONIC, "20", INCITE, "9"))
    local new = tracker.onTick(buffs(SONIC, "20", STUN, "6"), true)
    assert.are.same({ { sprite = STUN, category = "combat" } }, new)
    assert.are.same({ 20, 6 }, { tracker.buff(SONIC).left, tracker.buff(STUN).left })
    assert.is_nil(tracker.buff(INCITE))
    tracker.onTick(buffs(SONIC, "20", STUN, "4"), true)
    tracker.onTick(buffs(SONIC, "20", STUN, "6"), true)
    assert.are.equal(6, tracker.buff(STUN).left)
    tracker.onTick(buffs(SONIC, "20", STUN, "6"))
    assert.are.same({ 19.4, 5.4 }, { tracker.buff(SONIC).left, tracker.buff(STUN).left })
  end)

  it("places a buff by its saved category over its first time left", function()
    local tracker = bufftimes.tracker()
    tracker.onTick(buffs(SONIC, "20"))
    assert.is_not_nil(shown(tracker, "upkeepBuffs", SONIC, { [tostring(SONIC)] = "upkeep" }))
    assert.is_nil(shown(tracker, "combatBuffs", SONIC, { [tostring(SONIC)] = "hidden" }))
  end)

  it("tracks an icon with an empty label as a buff with no timer", function()
    local tracker = bufftimes.tracker()
    for _ = 1, 2 do
      tracker.onTick(buffs(AFTERSHOCK, nil))
    end
    local model = shown(tracker, "combatBuffs", AFTERSHOCK, { [tostring(AFTERSHOCK)] = "combat" })
    assert.are.same({ sprite = AFTERSHOCK, highlight = false }, model)
  end)

  it("keeps Death Spark in its row under its ready icon, which the game swaps in at 5 stacks", function()
    local STACKING = id.Sprite.BUFF_ICON_NECROMANCY_NECRO_RASIAL_ARMGUARD_T95_INACTIVE
    local READY = id.Sprite.BUFF_ICON_NECROMANCY_NECRO_RASIAL_ARMGUARD_T95
    local tracker = bufftimes.tracker()
    local filed = { [tostring(STACKING)] = "combat" }
    tracker.onTick(buffs(STACKING, "4"))
    assert.is_nil(shown(tracker, "combatBuffs", STACKING, filed).icon)
    tracker.onTick(buffs(READY, ""))
    assert.are.same(
      { sprite = STACKING, icon = READY, highlight = false },
      shown(tracker, "combatBuffs", STACKING, filed)
    )
    assert.are.equal(READY, tracker.buff(STACKING).icon)
    tracker.onTick(buffs(STACKING, "1"))
    assert.is_nil(tracker.buff(STACKING).icon)
  end)

  describe("the spirits' tracker", function()
    local ARMY = id.Sprite.COMBAT_ABILITY_ICON_NECROMANCY_CONJURE_GROUP
    local SKELETON = id.Sprite.BUFF_ICON_NECROMANCY_SPIRIT_SKELETON_WARRIOR
    local ZOMBIE = id.Sprite.BUFF_ICON_NECROMANCY_SPIRIT_PUTRID_ZOMBIE
    local filed = { [tostring(ARMY)] = "upkeep" }

    it("shows the spirits up as one icon with the shortest time and how many are up, in place of theirs", function()
      local tracker = bufftimes.tracker()
      tracker.setConjures(2)
      tracker.onTick(buffs(SKELETON, "48", ZOMBIE, "31"))
      local rows = tracker.rows(filed, {}, ALL)
      assert.are.same({ 1, 0 }, { #rows.upkeepBuffs, #rows.combatBuffs })
      local army = rows.upkeepBuffs[1]
      assert.are.same({ ARMY, "31", "2/2", false, false }, {
        army.sprite,
        army.text,
        army.stacks,
        army.partial,
        army.highlight,
      })
      tracker.onTick(buffs(SKELETON, "10"))
      army = tracker.buff(ARMY)
      assert.are.same({ "10", "1/2", true, true }, { army.text, army.stacks, army.partial, army.highlight })
      -- Left out of the rows, each spirit shows for itself.
      assert.is_nil(shown(tracker, "upkeepBuffs", ARMY, { [tostring(ARMY)] = "hidden" }))
      assert.is_not_nil(shown(tracker, "combatBuffs", SKELETON, { [tostring(ARMY)] = "hidden" }))
    end)

    it("keeps its tile while no spirit is up, for a player with one to conjure", function()
      local tracker = bufftimes.tracker()
      local filters = setmetatable({ keepUp = { [tostring(ARMY)] = true } }, { __index = ALL })
      local function missing()
        local army = tracker.rows(filed, {}, filters).upkeepBuffs[1]
        return army and army.missing
      end
      tracker.onTick(buffs())
      assert.is_true(missing())
      tracker.setConjures(0)
      assert.is_nil(missing())
      tracker.setConjures(4)
      tracker.onTick(buffs(ZOMBIE, "60"))
      assert.is_nil(missing())
    end)
  end)

  it("shows the label's time and stacks, and drops a buff the bar no longer shows", function()
    local tracker = bufftimes.tracker()
    tracker.onTick(buffs(INCITE, "20<br>(5)"))
    local model = shown(tracker, "combatBuffs", INCITE)
    assert.are.same({ "20", "5" }, { model.text, model.stacks })
    tracker.onTick(buffs())
    assert.is_nil(shown(tracker, "combatBuffs", INCITE))
  end)

  it("keeps the full length while time falls and raises it when a refresh raises the time left", function()
    local tracker = bufftimes.tracker()
    tracker.onTick(buffs(INCITE, "20"))
    tracker.onTick(buffs(INCITE, "19"))
    tracker.onTick(buffs(INCITE, "12"))
    local falling = shown(tracker, "combatBuffs", INCITE)
    assert.are.same({ 20, 12 }, { falling.full, falling.left })

    tracker.onTick(buffs(INCITE, "30"))
    local refreshed = shown(tracker, "combatBuffs", INCITE)
    assert.are.same({ 30, 30 }, { refreshed.full, refreshed.left })
  end)

  it("highlights an icon in the last 10% of its full length, or its last 3 seconds when that is longer", function()
    local tracker = bufftimes.tracker()
    tracker.onTick(buffs(SONIC, "50"))
    tracker.onTick(buffs(SONIC, "6"))
    assert.is_false(shown(tracker, "combatBuffs", SONIC).highlight)
    tracker.onTick(buffs(SONIC, "5"))
    assert.is_true(shown(tracker, "combatBuffs", SONIC).highlight)
    tracker.onTick(buffs(INCITE, "20"))
    tracker.onTick(buffs(INCITE, "4"))
    assert.is_false(shown(tracker, "combatBuffs", INCITE).highlight)
    tracker.onTick(buffs(INCITE, "3"))
    assert.is_true(shown(tracker, "combatBuffs", INCITE).highlight)
    tracker.onTick(buffs(AFTERSHOCK, "47%"))
    assert.is_false(shown(tracker, "combatBuffs", AFTERSHOCK, { [tostring(AFTERSHOCK)] = "combat" }).highlight)
  end)

  it("highlights a long buff in its last 30 seconds, and a debuff on the target in its last 5", function()
    local tracker = bufftimes.tracker()
    tracker.onTick(buffs(ANTIFIRE, "12m"))
    for _, case in ipairs({ { "1m", false }, { "31", false }, { "30", true } }) do
      tracker.onTick(buffs(ANTIFIRE, case[1]))
      assert.are.equal(case[2], shown(tracker, "upkeepBuffs", ANTIFIRE).highlight, case[1])
    end
    local BLOATED = id.Sprite.BUFF_ICON_NECROMANCY_BLOATED
    for _, case in ipairs({ { 9, false }, { 8, true } }) do
      local timers = { [BLOATED] = { left = case[1], full = 35 } }
      assert.are.equal(case[2], tracker.targetDebuff(BLOATED, { BLOATED }, timers).highlight, case[1])
    end
  end)

  it("highlights a short time only once it has fallen", function()
    local tracker = bufftimes.tracker()
    tracker.onTick(buffs(INCITE, "3"))
    assert.is_false(shown(tracker, "combatBuffs", INCITE).highlight)
    tracker.onTick(buffs(INCITE, "2"))
    assert.is_true(shown(tracker, "combatBuffs", INCITE).highlight)
  end)

  it("shows a seconds label that holds for 4 ticks as a count, with no timer or highlight", function()
    local tracker = bufftimes.tracker()
    tracker.onTick(buffs(BLOODLUST, "5"))
    tracker.onTick(buffs(BLOODLUST, "4"))
    for _ = 1, 2 do
      tracker.onTick(buffs(BLOODLUST, "4"))
    end
    assert.is_not_nil(shown(tracker, "combatBuffs", BLOODLUST).left)
    tracker.onTick(buffs(BLOODLUST, "4"))
    local count = shown(tracker, "combatBuffs", BLOODLUST)
    assert.are.same({ "4", nil, nil, false }, { count.text, count.left, count.fill, count.highlight })
    tracker.onTick(buffs(BLOODLUST, "2"))
    assert.is_nil(shown(tracker, "combatBuffs", BLOODLUST).left)
  end)

  it("takes the game's word for a count at once", function()
    local tracker = bufftimes.tracker()
    tracker.onTick(buffs(PORTER, "40"))
    tracker.setCount("buffs", PORTER)
    assert.are.same({ sprite = PORTER, text = "40", highlight = false }, shown(tracker, "combatBuffs", PORTER))
  end)

  it("counts a minute label down by ticks inside its minute and resyncs when the label changes", function()
    local tracker = bufftimes.tracker()
    tracker.onTick(buffs(ANTIFIRE, "6m"))
    assert.are.equal(419, shown(tracker, "upkeepBuffs", ANTIFIRE).left)
    for _ = 1, 10 do
      tracker.onTick(buffs(ANTIFIRE, "6m"))
    end
    assert.are.equal(413, shown(tracker, "upkeepBuffs", ANTIFIRE).left)
    for _ = 1, 200 do
      tracker.onTick(buffs(ANTIFIRE, "6m"))
    end
    assert.are.equal(360, shown(tracker, "upkeepBuffs", ANTIFIRE).left)
    assert.is_false(shown(tracker, "upkeepBuffs", ANTIFIRE).highlight)
    tracker.onTick(buffs(ANTIFIRE, "5m"))
    local model = shown(tracker, "upkeepBuffs", ANTIFIRE)
    assert.are.same({ 359, 419, "5m" }, { model.left, model.full, model.text })
  end)

  it("shows every player debuff in bar order and every target debuff without a timer", function()
    local tracker = bufftimes.tracker()
    tracker.onTick({ buffs = {}, debuffs = { { sprite = STUN, label = "4" }, { sprite = 26402, label = "" } } })
    local rows = tracker.rows({}, { 30098, 30212 }, ALL)
    assert.are.same({ STUN, 26402 }, { rows.playerDebuffs[1].sprite, rows.playerDebuffs[2].sprite })
    assert.are.same({ "4", nil }, { rows.playerDebuffs[1].text, rows.playerDebuffs[2].text })
    assert.are.same({ { sprite = 30098 }, { sprite = 30212 } }, rows.targetDebuffs)
  end)

  it("gives an added row the debuffs on you and on your target one at a time, each saying which", function()
    local tracker = bufftimes.tracker()
    tracker.onTick({ buffs = {}, debuffs = { { sprite = STUN, label = "4" } } })
    assert.are.same({ "player", "4" }, { tracker.debuff(STUN).kind, tracker.debuff(STUN).text })
    local timers = { [30098] = { left = 33, full = 33 } }
    local bloated = tracker.targetDebuff(30098, { 30098, 30212 }, timers)
    assert.are.same({ "target", "20" }, { bloated.kind, bloated.text })
    assert.are.same({ sprite = 30212, kind = "target" }, tracker.targetDebuff(30212, { 30098, 30212 }, timers))
    assert.is_nil(tracker.targetDebuff(STUN, { 30098 }, timers))
  end)

  it("counts a target debuff's stacks, with its time when it has one", function()
    local timers = { [30098] = { left = 33, full = 33 } }
    local rows = bufftimes.tracker().rows({}, { 30098, 30212, 30100 }, ALL, timers, { [30098] = 4, [30212] = 212 })
    local both, counted, neither = table.unpack(rows.targetDebuffs)
    assert.are.same({ "20", "4" }, { both.text, both.stacks })
    assert.are.same({ nil, "212" }, { counted.text, counted.stacks })
    assert.is_nil(neither.stacks)
  end)

  it("times a target debuff from its timer in ticks, as the game's bars show a time", function()
    local timers =
      { [30098] = { left = 33, full = 33 }, [30212] = { left = 4, full = 50 }, [14771] = { left = 200, full = 200 } }
    local rows = bufftimes.tracker().rows({}, { 30098, 30212, 14771, 30100 }, ALL, timers)
    local bloated, haunted, smoke, mark = table.unpack(rows.targetDebuffs)
    assert.are.same(
      { "20", 19.8, 19.8, 1.0, false },
      { bloated.text, bloated.left, bloated.full, bloated.fill, bloated.highlight }
    )
    assert.are.same({ "3", true }, { haunted.text, haunted.highlight })
    assert.are.equal("2m", smoke.text)
    assert.are.same({ sprite = 30100 }, mark)
  end)

  it("holds every debuff on you and on the target, however many", function()
    local tracker = bufftimes.tracker()
    local reads = { buffs = {}, debuffs = {} }
    for i = 1, 12 do
      reads.debuffs[i] = { sprite = 1000 + i, label = "9" }
    end
    tracker.onTick(reads)
    local targets = {}
    for i = 1, 12 do
      targets[i] = 2000 + i
    end
    local rows = tracker.rows({}, targets, ALL)
    assert.are.same({ 12, 12 }, { #rows.playerDebuffs, #rows.targetDebuffs })
  end)

  it("drops debuffs their row does not track", function()
    local tracker = bufftimes.tracker()
    tracker.onTick({ buffs = {}, debuffs = { { sprite = STUN, label = "4" }, { sprite = 26402, label = "9" } } })
    local function tracked(kind, sprite)
      return kind == "player" and sprite == STUN or sprite == 30098
    end
    local filters = { tracked = tracked, keepUp = {}, shows = ALL.shows, rank = ALL.rank }
    local rows = tracker.rows({}, { 30098, 26104 }, filters)
    assert.are.same({ { STUN }, { 30098 } }, {
      { rows.playerDebuffs[1].sprite, rows.playerDebuffs[2] and rows.playerDebuffs[2].sprite },
      { rows.targetDebuffs[1].sprite, rows.targetDebuffs[2] and rows.targetDebuffs[2].sprite },
    })
  end)

  it("keeps a missing Keep up buff's tile after the active upkeep buffs, with or without a target", function()
    local tracker = bufftimes.tracker()
    tracker.onTick(buffs(14695, "5m"))
    local categories = { [tostring(ANTIFIRE)] = "upkeep", ["14695"] = "upkeep" }
    local keepUp = { [tostring(ANTIFIRE)] = true, ["14695"] = true }
    local filters = { tracked = ALL.tracked, keepUp = keepUp, shows = ALL.shows, rank = ALL.rank }
    local upkeep = tracker.rows(categories, {}, filters).upkeepBuffs
    assert.are.same({ 14695, ANTIFIRE }, { upkeep[1].sprite, upkeep[2].sprite })
    assert.are.same({ nil, true }, { upkeep[1].missing, upkeep[2].missing })
    assert.is_nil(upkeep[2].text)
  end)

  it("keeps a family up with any of its members, and shows a missing family's tile under its member seen", function()
    local tracker = bufftimes.tracker()
    local salve = -49039
    tracker.onTick(buffs(salve, "6m"))
    local filters = {
      tracked = ALL.tracked,
      shows = ALL.shows,
      keepUp = {},
      rank = ALL.rank,
      families = { "overload", "antifire", "antipoison", "familiar" },
      seen = { overload = salve, antifire = ANTIFIRE, antipoison = salve },
    }
    assert.are.equal(1, #tracker.rows({}, {}, filters).upkeepBuffs)
    tracker.onTick(buffs())
    local upkeep = tracker.rows({}, {}, filters).upkeepBuffs
    assert.are.same(
      { salve, true, ANTIFIRE, true },
      { upkeep[1].sprite, upkeep[1].missing, upkeep[2].sprite, upkeep[2].missing }
    )
    assert.are.equal(2, #upkeep)
  end)

  it("calls a buff down once neither it nor another of its family runs", function()
    local tracker = bufftimes.tracker()
    local salve = -49039
    tracker.onTick(buffs(salve, "6m"))
    assert.are.same({ false, false, true }, { tracker.down(salve), tracker.down(ANTIFIRE), tracker.down(30099) })
    tracker.onTick(buffs(30099, "20"))
    assert.are.same({ true, true, false }, { tracker.down(salve), tracker.down(ANTIFIRE), tracker.down(30099) })
  end)

  it("shows a missing family's tile with no target, from any row", function()
    local tracker = bufftimes.tracker()
    tracker.onTick(buffs())
    local filters = {
      tracked = ALL.tracked,
      shows = ALL.shows,
      keepUp = {},
      rank = ALL.rank,
      families = { "antifire" },
      seen = { antifire = ANTIFIRE },
    }
    assert.are.equal(1, #tracker.rows({}, {}, filters).upkeepBuffs)
    assert.are.equal(1, #tracker.rows({ [tostring(ANTIFIRE)] = "hidden" }, {}, filters).upkeepBuffs)
  end)

  it("orders each row by the sorted rank, after which unranked icons keep the bar's order", function()
    local tracker = bufftimes.tracker()
    local reads = buffs(SONIC, "30", INCITE, "20", 20184, "10")
    reads.debuffs = { { sprite = STUN, label = "4" }, { sprite = 26402, label = "9" } }
    tracker.onTick(reads)
    local ranks = { buffs = { [20184] = 1 }, target = { [30212] = 1, [30098] = 2 }, player = { [26402] = 1 } }
    local filters = {
      shows = ALL.shows,
      tracked = ALL.tracked,
      keepUp = {},
      rank = function(kind)
        return ranks[kind] or NO_RANK
      end,
    }
    local rows = tracker.rows({}, { 30098, 26104, 30212 }, filters)
    local function sprites(row)
      local out = {}
      for i, m in ipairs(row) do
        out[i] = m.sprite
      end
      return out
    end
    assert.are.same({ 20184, SONIC, INCITE }, sprites(rows.combatBuffs))
    assert.are.same({ 30212, 30098, 26104 }, sprites(rows.targetDebuffs))
    assert.are.same({ 26402, STUN }, sprites(rows.playerDebuffs))
  end)

  it("puts a missing Keep up buff's tile in its ranked place among the active upkeep buffs", function()
    local tracker = bufftimes.tracker()
    tracker.onTick(buffs(14695, "5m"))
    local categories = { [tostring(ANTIFIRE)] = "upkeep", ["14695"] = "upkeep" }
    local ranks = { [ANTIFIRE] = 1, [14695] = 2 }
    local filters = {
      tracked = ALL.tracked,
      shows = ALL.shows,
      keepUp = { [tostring(ANTIFIRE)] = true },
      rank = function()
        return ranks
      end,
    }
    local upkeep = tracker.rows(categories, {}, filters).upkeepBuffs
    assert.are.same({ ANTIFIRE, true, 14695 }, { upkeep[1].sprite, upkeep[1].missing, upkeep[2].sprite })
  end)

  it("leaves out icons the weapon worn does not show, with the tile a missing Keep up buff would take", function()
    local tracker = bufftimes.tracker()
    tracker.onTick({
      buffs = { { sprite = BLOODLUST, label = "20" }, { sprite = SONIC, label = "20" } },
      debuffs = { { sprite = STUN, label = "5" } },
    })
    local hidden =
      { buffs = { [BLOODLUST] = true, [ANTIFIRE] = true }, player = { [STUN] = true }, target = { [1] = true } }
    local rows = tracker.rows({ [tostring(ANTIFIRE)] = "upkeep" }, { 1, 2 }, {
      tracked = ALL.tracked,
      shows = function(kind, sprite)
        return not hidden[kind][sprite]
      end,
      keepUp = { [tostring(ANTIFIRE)] = true },
      rank = ALL.rank,
    })
    assert.are.same({ SONIC, 2, 0, 0 }, {
      rows.combatBuffs[1].sprite,
      rows.targetDebuffs[1].sprite,
      #rows.playerDebuffs,
      #rows.upkeepBuffs,
    })
  end)

  it("gives a running buff's model by its sprite, and nothing once it leaves the bar", function()
    local tracker = bufftimes.tracker()
    tracker.onTick(buffs(INCITE, "20<br>(3)"))
    assert.are.same(
      { "20", 20, "3" },
      { tracker.buff(INCITE).text, tracker.buff(INCITE).left, tracker.buff(INCITE).stacks }
    )
    tracker.onTick(buffs())
    assert.is_nil(tracker.buff(INCITE))
  end)
end)
