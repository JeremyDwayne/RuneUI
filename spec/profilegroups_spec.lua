-- The groups the player sorts profiles into, as src/settings/profiles keeps them.
local fakeStore = require("spec/support/fake_store")
local profiles = require("src/settings/profiles")
local samples = require("spec/support/samples")

describe("profile groups", function()
  local store, p, groups

  local function rows()
    return samples.profiles(groups)
  end

  local function load()
    p = profiles.load(store)
    groups = p.groups
  end

  local function start()
    store = fakeStore()
    load()
    groups.add("Bossing")
    groups.add("Skills")
    for _, each in ipairs({ { "Zuk", "Bossing" }, { "Mining", "Skills" }, { "Raksha", "Bossing" }, { "Croesus" } }) do
      p.add(each[1], each[2])
    end
  end
  before_each(start)

  -- The profile or group called name.
  local function named(name)
    for _, row in ipairs(groups.rows()) do
      if row.name == name then
        return row
      end
    end
  end

  -- What the list shows, and again after a reload, once the row reading name is let go at rows down it, for each {
  -- name, at } from the start. prepare(), optional, runs before.
  local function dropped(cases, prepare)
    local out = {}
    for i, case in ipairs(cases) do
      start()
      if prepare ~= nil then
        prepare()
      end
      local entry = named(case[1])
      groups.move(entry, groups.landing(entry, case[2]))
      out[i] = rows()
      load()
      assert.are.equal(out[i], rows())
    end
    return out
  end

  it("lists the profiles, new ones above the groups, and each group over its own, the same after a reload", function()
    assert.are.equal("Default Croesus [Bossing Zuk Raksha] [Skills Mining]", rows())
    load()
    assert.are.equal("Default Croesus [Bossing Zuk Raksha] [Skills Mining]", rows())
  end)

  it("lists a closed group without its profiles, which stay in the list of them all", function()
    groups.fold(named("Bossing"))
    load()
    assert.are.equal("Default Croesus [Bossing] [Skills Mining]", rows())
    assert.are.equal(5, #p.list())
    groups.fold(named("Bossing"))
    assert.are.equal("Default Croesus [Bossing Zuk Raksha] [Skills Mining]", rows())
  end)

  it("puts a profile in a group on the group's row or beside one in it, and in none above or past those", function()
    assert.are.same(
      {
        "Default Croesus [Bossing Zuk Raksha] [Skills Mining]",
        "Default [Bossing Croesus Zuk Raksha] [Skills Mining]",
        "Default [Bossing Croesus Zuk Raksha] [Skills Mining]",
        "Default [Bossing Zuk Croesus Raksha] [Skills Mining]",
        "Default [Bossing Zuk Raksha Croesus] [Skills Mining]",
        "Default [Bossing Zuk Raksha] Croesus [Skills Mining]",
        "Default [Bossing Zuk Raksha] [Skills Mining Croesus]",
        "Default [Bossing Zuk Raksha] [Skills Mining] Croesus",
        "Default Croesus Raksha [Bossing Zuk] [Skills Mining]",
      },
      dropped({
        { "Croesus", 2.1 },
        { "Croesus", 2.4 },
        { "Croesus", 3.4 },
        { "Croesus", 3.6 },
        { "Croesus", 4.6 },
        { "Croesus", 5.1 },
        { "Croesus", 6.9 },
        { "Croesus", 7 },
        { "Raksha", 1.6 },
      })
    )
  end)

  it("puts a profile in a closed group on its row, and beside it at the edges of that", function()
    local function close()
      groups.fold(named("Bossing"))
    end
    assert.are.same({
      "Default Croesus [Bossing] [Skills Mining]",
      "Default [Bossing] [Skills Mining]",
      "Default [Bossing] Croesus [Skills Mining]",
    }, dropped({ { "Croesus", 2.1 }, { "Croesus", 2.5 }, { "Croesus", 2.9 } }, close))
    start()
    close()
    groups.move(named("Croesus"), groups.landing(named("Croesus"), 2.5))
    close()
    assert.are.equal("Default [Bossing Zuk Raksha Croesus] [Skills Mining]", rows())
  end)

  it("moves a group with its profiles, to anywhere but among those of another, which it goes past whole", function()
    assert.are.same(
      {
        "Default Croesus [Bossing Zuk Raksha] [Skills Mining]",
        "Default Croesus [Skills Mining] [Bossing Zuk Raksha]",
        "Default Croesus [Skills Mining] [Bossing Zuk Raksha]",
        "[Skills Mining] Default Croesus [Bossing Zuk Raksha]",
        "Default Croesus [Bossing Zuk Raksha] [Skills Mining]",
        "Default Croesus [Skills Mining] [Bossing Zuk Raksha]",
        "Default [Bossing Zuk Raksha] Croesus [Skills Mining]",
      },
      dropped({
        { "Skills", 5.1 },
        { "Skills", 4.9 },
        { "Skills", 2.1 },
        { "Skills", 0 },
        -- The profiles of the one dragged are not among the rows.
        { "Bossing", 2.9 },
        { "Bossing", 3.1 },
        { "Bossing", 1.9 },
      })
    )
  end)

  it("puts a copy of a profile in its group, and any in the group picked, or in none with the others", function()
    p.copy(named("Zuk").id)
    assert.are.equal("Default Croesus [Bossing Zuk Raksha Zuk copy] [Skills Mining]", rows())
    groups.put(named("Default"), "Skills")
    groups.put(named("Zuk"), nil)
    load()
    assert.are.equal("Croesus Zuk [Bossing Raksha Zuk copy] [Skills Mining Default]", rows())
  end)

  it("gives each group a name of its own, and leaves its profiles where they are as it goes", function()
    assert.are.same({ false, false }, { groups.add("bossing"), groups.add(" ") })
    local first = named("Bossing")
    assert.are.same({ false, true }, { groups.rename(first, "skills"), groups.rename(first, "BOSSING") })
    load()
    assert.are.equal("Default Croesus [BOSSING Zuk Raksha] [Skills Mining]", rows())
    groups.move(named("Croesus"), nil)
    groups.delete(named("BOSSING"))
    load()
    assert.are.equal("Default Zuk Raksha [Skills Mining] Croesus", rows())
    -- One can share the name of a profile.
    assert.is_true(groups.add("Zuk"))
    assert.are.same({ false, "Zuk" }, { p.rename(named("Raksha").id, "zuk"), p.name(named("Zuk").id) })
  end)

  it("brings back a group the saved list has only on its profiles", function()
    local list =
      { { id = 1, name = "Default" }, { id = 2, name = "Zuk", group = "Bossing" }, { id = 3, name = "Solo" } }
    store = fakeStore({ profiles = { list = list } })
    load()
    assert.are.equal("Default [Bossing Zuk] Solo", rows())
  end)
end)
