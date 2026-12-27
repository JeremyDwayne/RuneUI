local fakeStore = require("spec/support/fake_store")
local profiles = require("src/settings/profiles")
local samples = require("spec/support/samples")
local settings = require("src/settings/settings")

-- The names of p's profiles in order.
local function names(p)
  local out = {}
  for _, e in ipairs(p.list()) do
    out[#out + 1] = e.name
  end
  return out
end

describe("profiles", function()
  it("starts with Default on the bare keys, and reads a malformed index as Default alone", function()
    local list = { { id = "x" }, 5, { name = "Bossing" }, { name = "bossing", closed = true }, { name = " " } }
    local store = fakeStore({ profiles = { list = list, active = 9 } })
    local p = profiles.load(store)
    assert.are.same({ "Default" }, names(p))
    assert.are.same({ { name = "Bossing", closed = false } }, p.groups.list())
    assert.are.equal(profiles.DEFAULT, p.active())
    p.store(p.active()).set("layout", { a = 1 })
    p.store(p.active()).set("known", { b = 2 })
    assert.are.same({ a = 1 }, store.data.layout)
    assert.are.same({ b = 2 }, store.data.known)
  end)

  it("adds, copies, renames and deletes profiles, keeping names unique and Default undeletable", function()
    local store = fakeStore()
    local p = profiles.load(store)
    local second = p.add("Zuk")
    p.store(second).set("layout", { x = 1 })
    p.store(second).set("known", { shared = true })
    local copy = p.copy(second)
    assert.are.same({ "Default", "Zuk", "Zuk copy" }, names(p))
    assert.are.same({ x = 1 }, p.store(copy).get("layout"))
    assert.are.same({ shared = true }, store.data.known)

    assert.is_false(p.rename(copy, " zuk "))
    assert.is_false(p.rename(copy, "  "))
    assert.is_true(p.rename(copy, "<Bossing>\n"))
    assert.are.equal("Bossing", p.name(copy))
    assert.are.equal("Bossing 2", p.name(p.add("Bossing")))

    p.use(copy)
    assert.is_false(p.delete(profiles.DEFAULT))
    assert.is_true(p.delete(copy))
    assert.are.equal(profiles.DEFAULT, p.active())
    assert.is_nil(store.data["p" .. copy .. "/layout"])
    assert.are.same({ "Default", "Zuk", "Bossing 2" }, names(profiles.load(store)))
  end)

  it("keeps a new name given to Default through a reload", function()
    local store = fakeStore()
    assert.is_true(profiles.load(store).rename(profiles.DEFAULT, "Main"))
    local p = profiles.load(store)
    assert.are.equal("Main", p.name(profiles.DEFAULT))
    assert.are.equal("Default", p.name(p.add("Default")))
  end)

  it("moves a profile to another place in the list and keeps the order through a reload", function()
    local store = fakeStore()
    local p = profiles.load(store)
    p.rename(profiles.DEFAULT, "Main")
    local second = p.add("Zuk")
    p.add("Bossing")
    p.use(second)
    local before = p.version()
    p.groups.move(p.entry(profiles.DEFAULT), nil)
    assert.are.equal(before + 1, p.version())
    p = profiles.load(store)
    assert.are.same({ "Zuk", "Bossing", "Main" }, names(p))
    assert.are.same({ second, "Main" }, { p.active(), p.name(profiles.DEFAULT) })
    assert.is_false(p.delete(profiles.DEFAULT))
  end)

  it("remembers the profile each character last used, keyed by a hash that saves no name", function()
    local store = fakeStore()
    local p = profiles.load(store)
    local bossing = p.add("Bossing")
    assert.are.equal(profiles.DEFAULT, p.setCharacter("Jeremy Dwayne"))
    p.use(bossing)
    assert.are.equal(profiles.DEFAULT, p.setCharacter("Iron Jeremy"))

    local reloaded = profiles.load(store)
    assert.are.equal(bossing, reloaded.setCharacter("jeremy_dwayne"))
    assert.are.equal(profiles.DEFAULT, reloaded.setCharacter("Iron Jeremy"))
    for key in pairs(store.data.profiles.characters) do
      assert.is_nil(key:lower():find("jeremy"))
    end
  end)

  it("counts a character as new until it has a profile, and one whose profile is deleted as on Default", function()
    local store = fakeStore()
    local p = profiles.load(store)
    p.countCharacters()
    p.setCharacter("Main")
    assert.is_true(p.isNew())
    p.markSeen()
    assert.is_false(p.isNew())
    local bossing = p.add("Bossing")
    p.setCharacter("Alt")
    p.use(bossing, true)
    assert.is_true(p.isNew())
    p.use(bossing)
    p.delete(bossing)
    p = profiles.load(store)
    for name, new in pairs({ Main = false, Alt = false, Other = true }) do
      assert.are.equal(profiles.DEFAULT, p.setCharacter(name))
      assert.are.equal(new, p.isNew(), name)
    end
  end)

  it("takes the first character on an install from before they were counted as set up, and no other", function()
    local p = profiles.load(fakeStore({ profiles = { active = 1, characters = { c1 = 1 } } }))
    p.setCharacter("Main")
    assert.is_false(p.isNew())
    p.setCharacter("Alt")
    assert.is_true(p.isNew())
  end)

  it("exports a profile without shared keys or seen debuffs, and imports it under a free name", function()
    local store = fakeStore()
    local p = profiles.load(store)
    p.store(profiles.DEFAULT).set("layout", { player = { x = 5.0 } })
    p.store(profiles.DEFAULT).set("known", { secret = true })
    p.store(profiles.DEFAULT).set("trackedTarget", { ["1"] = "seen", ["2"] = true, ["3"] = false })
    local text = p.export(profiles.DEFAULT)[1]
    assert.is_nil(text:find("secret"))

    local id = p.import(text)
    assert.are.equal("Default 2", p.name(id))
    assert.are.same({ player = { x = 5 } }, p.store(id).get("layout"))
    assert.are.same({ ["2"] = true, ["3"] = false }, p.store(id).get("trackedTarget"))
    assert.are.same({ nil, "unreadable" }, { p.import("RuneUI:1:{oops") })
    assert.are.equal(2, #p.list())
  end)

  it("adds a profile too long for one text field once the last of its parts is imported", function()
    local p = profiles.load(fakeStore())
    local look = { font = samples.noise(10000) }
    p.store(profiles.DEFAULT).set("appearance", look)
    local parts = p.export(profiles.DEFAULT)
    assert.are.same({ nil, "part", { 2, 2, 1 } }, { p.import(parts[2]) })
    assert.are.equal(1, #p.list())
    assert.are.same(look, p.store(p.import(parts[1])).get("appearance"))
    assert.are.same({ "Default", "Default 2" }, names(p))
  end)

  it(
    "exports a touched look and bars as what differs, under the limit with 100 sorted buffs, and imports them back",
    function()
      local saved = settings.load(fakeStore())
      saved.setAppearance("playerHeight", 50)
      saved.setResourceBar("resource", "height", 20)
      local order = {}
      for sprite = 30000, 30099 do
        saved.setBuffCategory(sprite, "upkeep")
        order[#order + 1] = sprite
      end
      saved.setOrder("buffs", order)
      local p = saved.profiles()
      local text = p.export(p.active())[1]
      assert.is_true(#text < 1500, #text)
      local back = settings.load(fakeStore())
      back.importProfile(text)
      assert.are.same(saved.appearance(), back.appearance())
      assert.are.same(saved.resourceBars(), back.resourceBars())
    end
  )

  it("exports a profile with two full added buff rows and everything as timer bars as one string", function()
    local saved = settings.load(fakeStore())
    for _, row in ipairs({ "combatBuffs", "upkeepBuffs", "playerDebuffs", "targetDebuffs" }) do
      saved.setBuffTimer(row, "show", "bars")
      saved.setBuffTimer(row, "colour", 0x123456)
    end
    for _, name in ipairs(saved.cooldownBarNames()) do
      saved.setCooldownBarTimer(name, "show", "bars")
      saved.setCooldownBarTimer(name, "style", "thin")
    end
    for _ = 1, 2 do
      local name = saved.addBuffRow()
      saved.setBuffRow(name, "title", string.rep("w", 20))
      for sprite = 30000, 30011 do
        saved.setInBuffRow(name, sprite, true)
      end
      saved.setBuffTimer(name, "show", "bars")
      saved.setBuffRowLabel(name, "Stacks", "colour", 0xabcdef)
    end
    assert.are.equal(1, #saved.profiles().export(saved.profiles().active()))
  end)
end)
