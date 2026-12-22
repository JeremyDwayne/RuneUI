local fakeStore = require("spec/support/fake_store")
local savednpcs = require("src/settings/savednpcs")

describe("savednpcs", function()
  it("reads the hidden names, dropping malformed and repeated ones", function()
    local s = savednpcs.load(fakeStore({ hiddenNpcs = { "Araxxor", 7, "", "Araxxor", ("x"):rep(61), "Vorkath" } }))
    assert.are.same({ 2, true, true, false }, {
      s.hiddenNpcCount(),
      s.npcHidden("Araxxor"),
      s.npcHidden("Vorkath"),
      s.npcHidden("Mirrorback spider"),
    })
  end)

  it("saves a name as it is hidden or shown, and shows every name again", function()
    local store = fakeStore()
    local s = savednpcs.load(store)
    s.setNpcHidden("Araxxor", true)
    s.setNpcHidden("Araxxor", true)
    s.setNpcHidden("Vorkath", true)
    s.setNpcHidden("Araxxor", false)
    s.setNpcHidden("Araxxor", false)
    assert.are.equal(3, store.writes)
    local reloaded = savednpcs.load(store)
    assert.are.same({ false, true }, { reloaded.npcHidden("Araxxor"), reloaded.npcHidden("Vorkath") })
    reloaded.showNpcs()
    assert.are.equal(0, savednpcs.load(store).hiddenNpcCount())
  end)
end)
