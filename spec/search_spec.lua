local search = require("src/options/search")

-- Catalog rows: Stunned is a General debuff on you that Telos also applies and a debuff you inflict with any
-- style, and 14235 is the sprite of Flames of Zamorak and Shadow Tear.
local ROWS = {
  { sprite = 26103, name = "Stunned", struct = "STRUCT_100", source = "General", kind = "debuff" },
  { sprite = 26103, name = "Stunned", struct = "STRUCT_100", source = "Telos", kind = "debuff", cause = "Double Tap" },
  { sprite = 800, name = "Red virus", struct = "STRUCT_33657", source = "Telos", kind = "debuff" },
  { sprite = 14235, name = "Flames of Zamorak", struct = "STRUCT_41806", source = "Zamorak", kind = "debuff" },
  { sprite = 14235, name = "Shadow Tear", struct = "STRUCT_51850", source = "Amascut", kind = "debuff" },
  { sprite = 20000, name = "Soul Split", struct = "STRUCT_200", source = "Curses", kind = "buff" },
  { sprite = 26103, name = "Stunned", struct = "STRUCT_100", source = "Any style", kind = "target", cause = "Stuns" },
  {
    sprite = 14395,
    name = "Vulnerability",
    struct = "STRUCT_300",
    source = "Magic",
    kind = "target",
    cause = "Vulnerability",
  },
}

local function names(rows)
  local out = {}
  for _, r in ipairs(rows) do
    out[#out + 1] = r.name
  end
  return out
end

local function none()
  return false
end

describe("search.sources", function()
  it("lists All first, then the groups, then bosses by name, each with its count of one kind", function()
    assert.are.same({
      { name = "All", count = 4 },
      { name = "General", count = 1 },
      { name = "Amascut", count = 1 },
      { name = "Telos", count = 2 },
      { name = "Zamorak", count = 1 },
    }, search.sources(ROWS, "debuff", "", search.GROUPS))
  end)

  it("lists a debuff you inflict by combat style, styles in their fixed order", function()
    assert.are.same(
      { { name = "All", count = 2 }, { name = "Magic", count = 1 }, { name = "Any style", count = 1 } },
      search.sources(ROWS, "target", "", search.GROUPS)
    )
  end)

  it("counts only matches on effect, source and cause names, ignoring case", function()
    assert.are.same(
      { { name = "All", count = 2 }, { name = "Telos", count = 2 } },
      search.sources(ROWS, "debuff", "TELOS", search.GROUPS)
    )
    assert.are.same(
      { { name = "All", count = 1 }, { name = "Telos", count = 1 } },
      search.sources(ROWS, "debuff", "double", search.GROUPS)
    )
    assert.are.same(
      { { name = "All", count = 1 }, { name = "Zamorak", count = 1 } },
      search.sources(ROWS, "debuff", "flames", search.GROUPS)
    )
  end)

  it("matches a weapon special by the special's name under its weapon's", function()
    local staff = {
      sprite = -51856,
      name = "Fractured Staff of Armadyl",
      subtitle = "Instability",
      struct = "STRUCT_400",
      source = "Weapons",
      kind = "ability",
    }
    assert.are.same(
      { { name = "All", count = 1 }, { name = "Weapons", count = 1 } },
      search.sources({ staff }, "ability", "instab", { "Weapons" })
    )
  end)
end)

describe("search.rows", function()
  it("lists a shared effect under its boss and under General", function()
    assert.are.same({ "Red virus", "Stunned" }, names(search.rows(ROWS, "debuff", "Telos", "", none)))
    assert.are.same({ "Stunned" }, names(search.rows(ROWS, "debuff", "General", "", none)))
    assert.are.equal("Double Tap", search.rows(ROWS, "debuff", "Telos", "", none)[2].cause)
  end)

  it("lists only rows of its kind", function()
    assert.are.same({ "Stunned", "Vulnerability" }, names(search.rows(ROWS, "target", "All", "", none)))
    assert.are.same({ "Soul Split" }, names(search.rows(ROWS, "buff", "All", "", none)))
  end)

  it("lists once an icon that several effects of one name share", function()
    local slayer = {
      { sprite = 1517, name = "Demon Slayer", struct = "STRUCT_500", source = "General", kind = "buff" },
      { sprite = 1517, name = "Demon slayer", struct = "STRUCT_501", source = "General", kind = "buff" },
    }
    assert.are.same({ "Demon Slayer" }, names(search.rows(slayer, "buff", "All", "", none)))
    assert.are.same({ "Demon Slayer" }, names(search.rows(slayer, "buff", "General", "", none)))
    assert.are.same(
      { { name = "All", count = 1 }, { name = "General", count = 1 } },
      search.sources(slayer, "buff", "", search.GROUPS)
    )
  end)

  it("finds a row by the words of its line", function()
    local crit =
      { sprite = 33962, name = "Critical adrenaline", source = "General", kind = "buff", info = "As after Tsunami" }
    assert.are.same({ "Critical adrenaline" }, names(search.rows({ crit }, "buff", "All", "tsunami", none)))
  end)

  it("reads every row of a tracked sprite as tracked", function()
    local rows = search.rows(ROWS, "debuff", "All", "", function(row)
      return row.sprite == 14235
    end)
    local tracked = {}
    for _, r in ipairs(rows) do
      tracked[r.name] = r.tracked
    end
    assert.are.same(
      { ["Flames of Zamorak"] = true, ["Shadow Tear"] = true, Stunned = false, ["Red virus"] = false },
      tracked
    )
  end)
end)

describe("search.withSeen", function()
  it("lists a seen sprite beside a catalogued effect of the same name", function()
    local rows = search.withSeen(ROWS, "buff", { 23875 }, function()
      return "Soul Split"
    end)
    assert.are.same({ "Soul Split", "Soul Split" }, names(search.rows(rows, "buff", "All", "", none)))
  end)

  it("adds seen sprites the catalog lacks for a kind to General, named by name(sprite)", function()
    local rows = search.withSeen(ROWS, "debuff", { 26103, 30098 }, function(sprite)
      return sprite == 30098 and "Bloated" or nil
    end)
    assert.are.same({ "Bloated", "Stunned" }, names(search.rows(rows, "debuff", "General", "", none)))
    assert.are.equal(30098, search.rows(rows, "debuff", "General", "bloat", none)[1].sprite)
  end)

  it("leaves out a seen sprite with no name, and gives a named one its line", function()
    local buffs = search.withSeen(ROWS, "buff", { 26103, -52299, -52303 }, function(sprite)
      if sprite == -52299 then
        return ""
      end
      if sprite == -52303 then
        return "Deathspore stacks", "Its stacks"
      end
    end)
    local rows = search.rows(buffs, "buff", "General", "", none)
    assert.are.same({ "Deathspore stacks" }, names(rows))
    assert.are.equal("Its stacks", rows[1].info)
  end)

  it("adds seen target sprites the catalog lacks to Any style, the target tab having no General", function()
    local rows = search.withSeen(ROWS, "target", { 30098 }, function()
      return "Bloated"
    end)
    assert.are.same({ "Bloated", "Stunned" }, names(search.rows(rows, "target", "Any style", "", none)))
  end)
end)

describe("search finds", function()
  local rows = {
    { sprite = 1, name = "Greater Concentrated Blast", source = "Abilities", kind = "buff" },
    { sprite = 2, name = "Essence of Finality", source = "Abilities", kind = "buff" },
    { sprite = -51814, name = "Scripture of Jas", source = "Items", kind = "buff", findOnly = true },
  }
  local function found(query)
    return names(search.rows(rows, "buff", "All", query, function() end))
  end

  it("what a nickname or a g before an ability's name stands for", function()
    assert.are.same({ "Greater Concentrated Blast" }, found("gconc"))
    assert.are.same({ "Essence of Finality" }, found("EOF"))
    -- The Cooldown manager lists the greater form among its ability's forms.
    local forms = { { name = "Concentrated Blast" }, { name = "Greater Concentrated Blast" } }
    local book = {
      { key = "CB", sprite = 1, name = "Concentrated Blast", kind = "ability", source = "Magic", forms = forms },
      { key = "WM", sprite = 2, name = "Wild Magic", kind = "ability", source = "Magic" },
      {
        key = "BD",
        sprite = 3,
        name = "Bladed Dive",
        kind = "ability",
        source = "Ranged",
        forms = { { name = "Dive" } },
      },
    }
    local function inBook(query)
      return names(search.rows(book, "ability", "All", query, function() end))
    end
    assert.are.same({ "Concentrated Blast" }, inBook("gconc"))
    -- The word after the g names the ability, not its style, and only one with a greater form.
    assert.are.same({}, inBook("gran"))
    assert.are.same({}, inBook("gdive"))
  end)

  it("an item only once the query has three characters", function()
    assert.are.same({ "Essence of Finality", "Greater Concentrated Blast" }, found(""))
    assert.are.same({}, found("ja"))
    assert.are.same({ "Scripture of Jas" }, found("jas"))
  end)
end)
