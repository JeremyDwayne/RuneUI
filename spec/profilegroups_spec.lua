-- The groups the player sorts profiles into, as src/settings/profiles keeps them.
local fakeStore = require("spec/support/fake_store")
local profiles = require("src/settings/profiles")

describe("profile groups", function()
  local store, p, groups

  -- What the list shows in order, each group in brackets.
  local function rows()
    local out = {}
    for i, row in ipairs(groups.rows()) do
      out[i] = row.id and row.name or "[" .. row.name .. "]"
    end
    return table.concat(out, " ")
  end

  local function load()
    p = profiles.load(store)
    groups = p.groups
  end

  before_each(function()
    store = fakeStore()
    load()
    groups.add("Bossing")
    groups.add("Skills")
    for _, each in ipairs({ { "Zuk", "Bossing" }, { "Mining", "Skills" }, { "Raksha", "Bossing" }, { "Croesus" } }) do
      p.add(each[1], each[2])
    end
  end)

  it("lists the profiles in no group, then each group over its own, the same after a reload", function()
    assert.are.equal("Default Croesus [Bossing] Zuk Raksha [Skills] Mining", rows())
    load()
    assert.are.equal("Default Croesus [Bossing] Zuk Raksha [Skills] Mining", rows())
  end)

  it("lists a closed group without its profiles, which stay in the list of them all", function()
    groups.fold(groups.list()[1])
    load()
    assert.are.equal("Default Croesus [Bossing] [Skills] Mining", rows())
    assert.are.equal(5, #p.list())
    groups.fold(groups.list()[1])
    assert.are.equal("Default Croesus [Bossing] Zuk Raksha [Skills] Mining", rows())
  end)

  it("puts a profile in the group it is dropped under, last in a closed one, and in none above them all", function()
    groups.move(2, 3)
    assert.are.equal("Default [Bossing] Croesus Zuk Raksha [Skills] Mining", rows())
    groups.move(3, 5)
    assert.are.equal("Default [Bossing] Zuk Raksha Croesus [Skills] Mining", rows())
    groups.move(7, 1)
    assert.are.equal("Mining Default [Bossing] Zuk Raksha Croesus [Skills]", rows())
    groups.fold(groups.list()[1])
    groups.move(2, 3)
    assert.are.equal("Mining [Bossing] [Skills]", rows())
    groups.fold(groups.list()[1])
    assert.are.equal("Mining [Bossing] Zuk Raksha Croesus Default [Skills]", rows())
  end)

  it("moves a group with its profiles, whole, and never above the profiles in none", function()
    groups.move(3, 7)
    assert.are.equal("Default Croesus [Skills] Mining [Bossing] Zuk Raksha", rows())
    groups.move(5, 1)
    assert.are.equal("Default Croesus [Bossing] Zuk Raksha [Skills] Mining", rows())
    -- Among the profiles of another it goes after that one, and among its own it stays.
    groups.move(3, 6)
    assert.are.equal("Default Croesus [Skills] Mining [Bossing] Zuk Raksha", rows())
    groups.move(3, 4)
    assert.are.equal("Default Croesus [Skills] Mining [Bossing] Zuk Raksha", rows())
  end)

  it("puts a copy of a profile in its group, and any in the group picked", function()
    p.copy(p.list()[3].id)
    assert.are.equal("Default Croesus [Bossing] Zuk Raksha Zuk copy [Skills] Mining", rows())
    groups.put(p.list()[1], "Skills")
    groups.put(p.list()[2], nil)
    assert.are.equal("Croesus Zuk [Bossing] Raksha Zuk copy [Skills] Mining Default", rows())
  end)

  it("gives each group a name of its own, and leaves its profiles in none as it goes", function()
    assert.are.same({ false, false }, { groups.add("bossing"), groups.add(" ") })
    local first = groups.list()[1]
    assert.are.same({ false, true }, { groups.rename(first, "skills"), groups.rename(first, "BOSSING") })
    load()
    assert.are.equal("Default Croesus [BOSSING] Zuk Raksha [Skills] Mining", rows())
    groups.delete(groups.list()[1])
    load()
    assert.are.equal("Default Croesus Zuk Raksha [Skills] Mining", rows())
  end)
end)
