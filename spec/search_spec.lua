local search = require("src/options/search")

-- Stunned is a General debuff on you that Telos also applies, and 1517 is the icon of two effects of one name.
local ROWS = {
  { sprite = 26103, name = "Stunned", source = "General" },
  { sprite = 26103, name = "Stunned", source = "Telos", cause = "Double Tap" },
  { sprite = 800, name = "Red virus", source = "Telos" },
  { sprite = 14235, name = "Flames of Zamorak", source = "Zamorak" },
  { sprite = 1517, name = "Demon Slayer", source = "General", info = "As after Tsunami" },
  { sprite = 1517, name = "Demon slayer", source = "General" },
  { sprite = -51856, name = "Fractured Staff of Armadyl", subtitle = "Instability", source = "Weapons and items" },
}

-- The names of what query finds among rows, ROWS when nil, under group, All when nil.
local function names(query, rows, group)
  local out = {}
  for i, row in ipairs(search.inGroup(search.find(rows or ROWS, query), group or search.ALL)) do
    out[i] = row.name
  end
  return out
end

describe("search", function()
  it("lists what says each word typed, those starting with the query first and then by name", function()
    assert.are.same({ "Flames of Zamorak" }, names("ZAM flames"))
    assert.are.same({ "Red virus", "Fractured Staff of Armadyl" }, names("r", { ROWS[7], ROWS[3] }))
    assert.are.same({ "Red virus", "Stunned" }, names("telos"))
    assert.are.same({ "Stunned" }, names("double"))
    assert.are.same({ "Demon Slayer" }, names("tsunami"))
    assert.are.same({ "Fractured Staff of Armadyl" }, names("instab"))
  end)

  it("lists an effect under each of its sources and once under All, and effects of one name and icon once", function()
    assert.are.same({ "Demon Slayer", "Stunned" }, names("", nil, "General"))
    assert.are.same({ "Red virus", "Stunned" }, names("", nil, "Telos"))
    assert.are.same(
      { "Demon Slayer", "Flames of Zamorak", "Fractured Staff of Armadyl", "Red virus", "Stunned" },
      names("")
    )
  end)

  it("lists a group whose rows have an order in that, and by name under All", function()
    local rows = {
      { key = "A", name = "Anticipation", source = "Main bar", order = 2 },
      { key = "S", name = "Sunshine", source = "Main bar", order = 1 },
      { key = "S", name = "Sunshine", source = "Magic" },
    }
    assert.are.same({ "Sunshine", "Anticipation" }, names("", rows, "Main bar"))
    assert.are.same({ "Anticipation", "Sunshine" }, names("", rows))
    -- All has one row for the two of one name, that with an order.
    assert.are.equal(rows[2], search.inGroup(search.find(rows, ""), search.ALL)[2])
  end)

  it("counts what each group lists: All, then the groups in their order, then the rest by name", function()
    local counts = {}
    for i, group in ipairs(search.groups(search.find(ROWS, ""), search.GROUPS)) do
      counts[i] = group.name .. " " .. group.count
    end
    assert.are.same({ "All 5", "General 2", "Weapons and items 1", "Telos 2", "Zamorak 1" }, counts)
  end)

  it("finds what a nickname or a g before an ability's name stands for", function()
    local book = {
      { key = "CB", name = "Concentrated Blast", source = "Magic" },
      { key = "CB", name = "Greater Concentrated Blast", source = "Magic" },
      { key = "RS", name = "Greater Ricochet", source = "Ranged" },
      { key = "BD", name = "Bladed Dive", source = "Ranged" },
      { key = "EOF", name = "Essence of Finality", source = "Weapons" },
    }
    assert.are.same({ "Greater Concentrated Blast" }, names("gconc", book))
    assert.are.same({ "Essence of Finality" }, names("EOF", book))
    -- The word after the g names the ability, not its style, and only one with a greater form.
    assert.are.same({}, names("gran", book))
    assert.are.same({}, names("gdive", book))
  end)

  it("lists a wearable item only once the query has three characters", function()
    local items = { { sprite = -51814, name = "Scripture of Jas", source = "Items", findOnly = true } }
    assert.are.same({ {}, {}, { "Scripture of Jas" } }, { names("", items), names("ja", items), names("jas", items) })
  end)

  it("adds effects the player has met that the catalog lacks, leaving out one with no name", function()
    local catalog = {
      { sprite = 26103, name = "Stunned", source = "General", kind = "debuff" },
      { sprite = 20000, name = "Soul Split", source = "Curses", kind = "buff" },
    }
    local function info(sprite)
      return ({ [26103] = { name = "Stunned" }, [30098] = { name = "Bloated", info = "Rots" }, [9] = {} })[sprite]
    end
    local debuffs = search.withSeen(catalog, "debuff", { 9, 26103, 30098 }, info)
    assert.are.same({ "Stunned", "Bloated" }, { debuffs[1].name, debuffs[2].name })
    assert.are.same({ 30098, "Rots", "General" }, { debuffs[2].sprite, debuffs[2].info, debuffs[2].source })
    -- The debuffs a player inflicts are listed by combat style.
    assert.are.equal("Any style", search.withSeen(catalog, "target", { 30098 }, info)[1].source)
  end)
end)
