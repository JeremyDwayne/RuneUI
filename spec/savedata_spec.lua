local colour = require("src/lib/colour")
local fakeDb = require("spec/support/fake_db")
local savedata = require("src/game/savedata")
local util = require("src/lib/util")

describe("savedata.store", function()
  local db, store
  before_each(function()
    db = fakeDb()
    _G.PersistentDB = db
    store = savedata.store()
  end)
  after_each(function()
    _G.PersistentDB = nil
  end)

  it("keeps every see-through colour exact, which the client's save would round, and all else as it is", function()
    local colours = {}
    for opacity = 0, 100 do
      colours[opacity + 1] = { line = colour.with(0xFFFFFF, opacity), fill = colour.with(0x66AAFD, opacity) }
    end
    local look = { colours = colours, name = util.title("<268134812", 24), size = 40, on = false }
    store.set("appearance", look)
    assert.are.same(look, store.get("appearance"))
  end)

  it("reads a number an earlier version saved, and nothing for a key not saved or deleted", function()
    db:SetStructuredData("bars", { rgb = colour.with(0x202020, 85) })
    assert.are.same({ rgb = colour.with(0x202020, 85) }, store.get("bars"))
    store.delete("bars")
    assert.is_nil(store.get("bars"))
  end)

  it("says which table the client refused to save, and nothing about one it took", function()
    local said = {}
    _G.log = function(...)
      said[#said + 1] = table.concat({ ... }, " ")
    end
    store.set("bars", {})
    db.SetStructuredData = function()
      return false
    end
    store.set("windows", {})
    _G.log = function() end
    assert.are.same({ "could not save windows" }, said)
  end)
end)
