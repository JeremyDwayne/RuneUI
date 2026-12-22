local fakeStore = require("spec/support/fake_store")
local savedammo = require("src/settings/savedammo")

describe("savedammo", function()
  it("starts the icon and the text off, reading malformed settings as their defaults", function()
    local store =
      fakeStore({ ammo = { icon = { on = "yes", size = 500, name = "over", labels = { name = { place = 2 } } } } })
    local icon = savedammo.load(store).ammo().icon
    assert.are.same({ false, 80, "on", "number", true }, { icon.on, icon.size, icon.name, icon.stacks, icon.short })
    assert.are.same({ 2, 3, 5 }, { icon.labels.name.place, icon.labels.stacks.place, icon.labels.earned.place })
    assert.are.same(
      { false, false },
      { savedammo.load(fakeStore()).ammo().text.on, savedammo.load(fakeStore()).ammo().text.short }
    )
  end)

  it("saves a setting or a label once it changes, refusing what its check refuses, and resets the labels", function()
    local store = fakeStore()
    local s = savedammo.load(store)
    s.setAmmo("icon", "name", "sideways")
    assert.are.equal("on", savedammo.load(store).ammo().icon.name)
    s.setAmmo("icon", "name", "beside")
    s.setAmmo("text", "align", "middle")
    assert.are.equal("left", savedammo.load(store).ammo().text.align)
    s.setAmmo("text", "align", "right")
    assert.are.equal("right", savedammo.load(store).ammo().text.align)
    s.setAmmo("text", "on", true)
    assert.is_true(s.setAmmoLabel("icon", "stacks", "size", 9))
    assert.is_false(s.setAmmoLabel("icon", "stacks", "size", 9))
    local loaded = savedammo.load(store).ammo()
    assert.are.same({ "beside", true, 9 }, { loaded.icon.name, loaded.text.on, loaded.icon.labels.stacks.size })
    s.resetAmmoLabels("icon")
    assert.are.equal("hud", savedammo.load(store).ammo().icon.labels.stacks.size)
  end)

  it("saves a label colour shown while dragging once the drag lets go on it", function()
    local store = fakeStore()
    local s = savedammo.load(store)
    assert.is_true(s.setAmmoLabel("text", "name", "colour", 0x123456, true))
    assert.are.equal(0, store.writes)
    assert.is_true(s.setAmmoLabel("text", "name", "colour", 0x123456))
    assert.are.equal(0x123456, savedammo.load(store).ammo().text.labels.name.colour)
  end)
end)
