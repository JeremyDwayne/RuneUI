local savedbooks = require("src/settings/savedbooks")
local settings = require("src/settings/settings")
local fakeStore = require("spec/support/fake_store")
local util = require("src/lib/util")

-- A src/game/adapter bookEntries entry, as much of it as is saved.
local function entry(struct)
  return { hash = util.hash(struct) }
end
local FURY, ASSAULT = entry("FURY"), entry("ASSAULT")

describe("savedbooks", function()
  it("saves what is hidden, and only a change, in a new table each time", function()
    local store = fakeStore()
    local saved = savedbooks.load(store)
    local before = saved.hiddenAbilities()
    saved.setAbilitiesHidden({ FURY, ASSAULT }, true)
    assert.are.same({ [ASSAULT.hash] = true, [FURY.hash] = true }, saved.hiddenAbilities())
    assert.are_not.equal(before, saved.hiddenAbilities())
    local after = saved.hiddenAbilities()
    assert.is_false(saved.setAbilitiesHidden({ FURY }, true))
    assert.are.equal(after, saved.hiddenAbilities())
    saved.setAbilitiesHidden({ FURY }, false)
    assert.are.same({ ASSAULT.hash }, store.get("hiddenAbilities"))
    assert.are.same({ [ASSAULT.hash] = true }, savedbooks.load(store).hiddenAbilities())
  end)

  it("reads a name as its hash, and drops malformed entries", function()
    local store = fakeStore()
    store.set("hiddenAbilities", { "FURY", ASSAULT.hash + 0.0, 0.5, {}, true })
    assert.are.same({ [FURY.hash] = true, [ASSAULT.hash] = true }, savedbooks.load(store).hiddenAbilities())
  end)

  it("takes little room in an exported profile with everything the books hold hidden, and all of it imports", function()
    local saved = settings.load(fakeStore())
    local function exported()
      return (saved.profiles().export(saved.profiles().active()))
    end
    local before, entries = #exported(), {}
    for i = 1, 450 do
      entries[i] = entry("COMBATV2_ABILITY_" .. i)
    end
    saved.setAbilitiesHidden(entries, true)
    local text = exported()
    assert.is_true(#text - before < 1500, #text - before)
    local other = settings.load(fakeStore())
    other.importProfile(text)
    assert.are.same(saved.hiddenAbilities(), other.hiddenAbilities())
  end)
end)
