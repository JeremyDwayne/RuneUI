local bufflists = require("src/track/bufflists")

local BLOATED = 30098
local STUN_IMMUNE = 26104
local STUNNED = 26103
local BONE_SHIELD = 30099
local ANTIFIRE = 30093
local VULNERABILITY = 14395
local DEATH_MARK = 30100
local HAUNTED = 30212

describe("bufflists.tracked", function()
  it("tracks a default debuff with no saved choice and leaves others untracked", function()
    assert.is_true(bufflists.tracked("target", {}, BLOATED))
    assert.is_false(bufflists.tracked("target", {}, STUN_IMMUNE))
    assert.is_true(bufflists.tracked("player", {}, STUNNED))
    assert.is_false(bufflists.tracked("player", {}, BLOATED))
    assert.is_true(bufflists.tracked("player", {}, -id.Obj.DIV_SIGN_LIFE))
  end)

  it("takes a saved choice over the default either way", function()
    local choices = { [tostring(BLOATED)] = false, [tostring(STUN_IMMUNE)] = true }
    assert.is_false(bufflists.tracked("target", choices, BLOATED))
    assert.is_true(bufflists.tracked("target", choices, STUN_IMMUNE))
  end)
end)

describe("bufflists.firstRow", function()
  -- A sprite and items the catalog lacks, the second item a book.
  local FISHING, URN, BOOK = 900001, -900001, -900002
  local function first(sprite, byTime, showsOthers)
    return bufflists.firstRow(sprite, byTime, showsOthers, function(objID)
      return objID == -BOOK
    end)
  end

  it("puts a buff in its own row, however little time it shows, else in the one its time gives", function()
    assert.are.equal("upkeep", first(BONE_SHIELD, "combat", true))
    assert.are.equal("combat", first(id.Sprite.BUFF_ICON_RANGED_SEARING_WINDS, "combat", false))
  end)

  it("hides skilling and event buffs unless they are to show, and never something worn", function()
    assert.are.same({ "hidden", "hidden", "upkeep" }, {
      first(FISHING, "upkeep", false),
      first(URN, "upkeep", false),
      first(BOOK, "upkeep", false),
    })
    assert.are.same({ "upkeep", "upkeep" }, { first(FISHING, "upkeep", true), first(URN, "upkeep", true) })
  end)

  it("puts a skilling buff it knows in the upkeep row with the others, and hides it with them", function()
    local focus = id.Sprite.SKILL_BUFF_ICON_ARCH_EXCAVATION_FOCUS
    assert.are.same({ "upkeep", "hidden" }, { first(focus, "hidden", true), first(focus, "upkeep", false) })
  end)
end)

describe("bufflists.build", function()
  it("lists buffs by row and each debuff kind by tracked or not, with defaults once", function()
    local lists = bufflists.build(
      { [tostring(ANTIFIRE)] = "upkeep", [tostring(BONE_SHIELD)] = "hidden", ["14766"] = "combat" },
      { target = { [tostring(STUN_IMMUNE)] = "seen", [tostring(BLOATED)] = true }, player = { ["555"] = "seen" } },
      {}
    )
    assert.are.same({ { 14766 }, { ANTIFIRE }, { BONE_SHIELD } }, { lists.combat, lists.upkeep, lists.hidden })
    assert.are.same({ STUN_IMMUNE }, lists.target.untracked)
    assert.are.equal(#bufflists.TARGET_DEFAULTS, #lists.target.tracked)
    assert.are.same({ 555 }, lists.player.untracked)
  end)

  it("orders each kind by its saved order, then default importance, then sprite id", function()
    local categories = { ["27432"] = "combat", ["14766"] = "combat", ["20184"] = "combat" }
    local choices = { target = { [tostring(STUN_IMMUNE)] = true, ["555"] = true }, player = {} }
    local lists = bufflists.build(categories, choices, { buffs = { 27432 }, target = { HAUNTED, BLOATED } })
    assert.are.same({ 27432, 14766, 20184 }, lists.combat)
    local tracked = lists.target.tracked
    assert.are.same({ HAUNTED, BLOATED, VULNERABILITY, DEATH_MARK }, { tracked[1], tracked[2], tracked[3], tracked[4] })
    assert.are.same({ 555, STUN_IMMUNE }, { tracked[#tracked - 1], tracked[#tracked] })
    assert.are.equal(27432, lists.order.buffs[1])
  end)
end)

describe("bufflists.drop", function()
  local A = 1
  local B = 2
  local C = 3
  local D = 4

  it("inserts an icon between two others in its own group", function()
    local moved = bufflists.drop({ A, B, C, D }, { A, B, C }, A, { kind = "insert", index = 3 })
    assert.are.same({ order = { B, A, C, D } }, moved)
  end)

  it("inserts an icon into another group before the icon at the index, or after its last", function()
    local first = bufflists.drop({ A, B, C, D }, { B, C }, D, { kind = "insert", index = 1 })
    local last = bufflists.drop({ A, D, B, C }, { B, C }, D, { kind = "insert", index = 3 })
    assert.are.same({ { order = { A, D, B, C } }, { order = { A, B, C, D } } }, { first, last })
  end)

  it("swaps an icon with the one it is dropped on, and ignores a drop on itself", function()
    assert.are.same(
      { order = { C, B, A, D }, other = C },
      bufflists.drop({ A, B, C, D }, { C, D }, A, { kind = "swap", index = 1 })
    )
    assert.is_nil(bufflists.drop({ A, B }, { A, B }, A, { kind = "swap", index = 1 }))
  end)

  it("keeps the order when inserting into an empty group", function()
    assert.are.same({ order = { A, B } }, bufflists.drop({ A, B }, {}, B, { kind = "insert", index = 1 }))
  end)
end)
