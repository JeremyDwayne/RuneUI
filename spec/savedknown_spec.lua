local fakeStore = require("spec/support/fake_store")
local savedknown = require("src/settings/savedknown")

describe("savedknown", function()
  it("saves a learned ability once a session, and only when its name or icon changed", function()
    local store = fakeStore()
    local s = savedknown.load(store)
    s.learn("MAGIC_DRAGON_BREATH", "Dragon Breath", 14730)
    local writes = store.writes
    s.learn("MAGIC_DRAGON_BREATH", "Dragon Breath", 14730)
    assert.are.equal(writes, store.writes)
    s.learn("MAGIC_DRAGON_BREATH", "Chain", 14731)
    assert.are.same({ writes, "Chain" }, { store.writes, s.known().MAGIC_DRAGON_BREATH.name })
  end)

  it("reads a learned ability's name saved with the game's markup without it", function()
    local s =
      savedknown.load(fakeStore({ known = { MELEE_BASIC_ATTACK = { name = "Basic<nbsp>Attack", icon = 21235 } } }))
    assert.are.same({ name = "Basic Attack", icon = 21235 }, s.known().MELEE_BASIC_ATTACK)
  end)

  it("drops a basic attack's name saved for another ability", function()
    local basic = { name = "Basic Attack", icon = 21235 }
    local s = savedknown.load(fakeStore({ known = { MELEE_DISMEMBER = basic, MELEE_BASIC_ATTACK = basic } }))
    assert.are.same({ MELEE_BASIC_ATTACK = basic }, s.known())
  end)
end)
