local fake = require("spec/support/fake_ui")
local fakeStore = require("spec/support/fake_store")
local bardefs = require("src/settings/bardefs")
local frames = require("src/track/frames")
local resourcebars = require("src/hud/resourcebars")
local settings = require("src/settings/settings")
local style = require("src/settings/style")
local view = require("src/elements/view")

local NECROSIS = "COMBATV2_BUFF_NECROMANCY_NECROSIS_STACKS"
local BOW = "COMBATV2_BUFF_PERFECT_EQUILIBRIUM_STACKS"
local CORRUPTION = "COMBATV2_BUFF_MAGIC_DEVOURER_T95_PASSIVE_STACKS"
local FAMILIAR = { life = 50, lifeMax = 100, points = 30 }

-- The bars over store's settings, a new install's when nil. Returns { saved, bars, elements, update(state, reads) };
-- update returns whether bounds changed.
local function hud(store)
  local h = { saved = settings.load(store or fakeStore()), elements = view.resourceBars(fake.component()) }
  h.elements.stacks = view.stackGroup(fake.component(), h.saved.groupedStacks)
  h.on = { resourceBars = true }
  h.bars = resourcebars.create({ elements = h.elements, saved = h.saved, on = h.on })
  local look, version
  function h.update(state, reads)
    reads = reads or {}
    reads.adrenaline = reads.adrenaline or 500
    reads.spenders = reads.spenders or {}
    if version ~= h.saved.resourceBarsVersion() then
      version = h.saved.resourceBarsVersion()
      look = style.look(h.saved.appearance(), state.style, h.saved.resourceBars())
    end
    view.setLook(h.elements, look)
    return h.bars.update(frames.resources(reads, h.saved.markers()), state)
  end
  return h
end

-- The names of the bars that take room, and of those drawn, in list order.
local function shown(h)
  local roomy, drawn = {}, {}
  for _, def in ipairs(bardefs.BARS) do
    local element = h.elements[def.name]
    if element.bounds.h > 0 then
      roomy[#roomy + 1] = def.name
    end
    if not element.layer.hidden then
      drawn[#drawn + 1] = def.name
    end
  end
  return roomy, drawn
end

describe("resourcebars", function()
  before_each(fake.reset)

  it("shows each stack bar in its own style alone, with no room kept after a swap, also while configuring", function()
    local h = hud()
    h.update({})
    assert.are.same({ "globalbar", "resource", "castbar" }, (shown(h)))
    h.update({ style = "necromancy" })
    assert.are.same({ "globalbar", "resource", "souls", "necrosis", "castbar" }, (shown(h)))
    for _, configuring in ipairs({ false, true }) do
      assert.is_true(h.update({ style = "melee", configuring = configuring }))
      local names = table.concat(shown(h), " ")
      assert.is_truthy(names:find("bloodlust", 1, true))
      assert.is_nil(names:find("souls", 1, true) or names:find("necrosis", 1, true))
      h.update({ style = "necromancy" })
    end
    h.saved.setResourceBar("bloodlust", "rule", { styles = { melee = true, necromancy = true } })
    h.update({ style = "necromancy" })
    assert.are.same({ "globalbar", "resource", "souls", "necrosis", "bloodlust", "castbar" }, (shown(h)))
  end)

  it("hides every bar with no room while the Resource bars module is off", function()
    local h = hud()
    h.update({ style = "necromancy" })
    h.on.resourceBars = false
    assert.is_true(h.update({ style = "necromancy" }))
    assert.are.same({}, (shown(h)))
    assert.are.same({ false, false }, { h.elements.resource.inUse, h.elements.castbar.inUse })
    h.on.resourceBars = true
    h.update({ style = "necromancy" })
    assert.are.same({ "globalbar", "resource", "souls", "necrosis", "castbar" }, (shown(h)))
  end)

  it(
    "boxes the group alone for its bars, a bar out of it on its own, and an empty group only while configuring",
    function()
      local h = hud()
      local function boxes()
        return { h.elements.stacks.inUse, h.elements.souls.inUse, h.elements.necrosis.inUse }
      end
      h.update({ style = "necromancy" })
      assert.are.same({ true, false, false }, boxes())
      h.saved.setStackAlone("souls", true)
      h.update({ style = "necromancy" })
      assert.are.same({ true, true, false }, boxes())
      h.update({ style = "magic" })
      assert.are.same({ false, false, false }, boxes())
      assert.is_true(h.update({ style = "magic", configuring = true }))
      assert.are.same({ true, false, false }, boxes())
      h.elements.stacks.fit(278)
      h.elements.stacks.pack(h.elements)
      assert.are.same({ 278, 10 }, { h.elements.stacks.bounds.w, h.elements.stacks.bounds.h })
    end
  )

  it(
    "shows the bars of a style edit mode edits, empty and in its place, with those whose weapon has been worn",
    function()
      local h = hud()
      h.saved.setStacksPerStyle(true)
      h.saved.seeBar("sparks")
      local reads = { spenders = { [CORRUPTION] = 40 }, wearing = { corruption = true } }
      h.update({ style = "magic", configuring = true }, reads)
      assert.are.same({ false, true }, { h.bars.away("corruption"), h.bars.away("sparks") })
      h.update({ style = "magic", stackStyle = "necromancy", configuring = true }, reads)
      local bars =
        { "globalbar", "resource", "souls", "necrosis", "sparks", "familiarLife", "familiarPoints", "castbar" }
      assert.are.same(bars, (shown(h)))
      assert.are.equal("necromancy", h.saved.stackStyle())
      h.update({ style = "magic" }, reads)
      assert.are.same({ "globalbar", "resource", "corruption", "castbar" }, (shown(h)))
      assert.are.equal("magic", h.saved.stackStyle())
    end
  )

  it("reports a move as a bar leaves the group or changes its place in it, and not after", function()
    local h = hud()
    local state = { style = "necromancy" }
    h.update(state)
    for _, change in ipairs({
      function()
        h.saved.setStackAlone("souls", true)
      end,
      function()
        h.saved.setStackOrder({ "necrosis", "souls" })
      end,
    }) do
      change()
      assert.are.same({ true, false }, { h.update(state), h.update(state) })
    end
  end)

  it("lists a weapon's bar from its stacks too, which show after a swap made before RuneUI loaded", function()
    local h = hud()
    h.update({ style = "magic" }, { spenders = { [CORRUPTION] = 40 } })
    assert.are.same({ "globalbar", "resource", "corruption", "castbar" }, (shown(h)))
    assert.are.same({ corruption = true }, h.saved.seenBars())
  end)

  it("gives a weapon's bar room only while the weapon is worn, and lists it for every profile from then on", function()
    local store = fakeStore()
    local h = hud(store)
    local reads = { spenders = { [BOW] = 2 }, wearing = { bow = true } }
    h.update({ style = "ranged", configuring = true })
    assert.are.same({ 0, false }, { h.elements.bow.bounds.h, h.elements.bow.inUse })
    h.update({ style = "ranged" }, reads)
    assert.are.same({ 10, false }, { h.elements.bow.bounds.h, h.elements.bow.layer.hidden })
    h.update({ style = "ranged" }, { spenders = { [BOW] = 2 } })
    assert.are.equal(0, h.elements.bow.bounds.h)
    assert.is_true(settings.load(store).seenBars().bow)
  end)

  it("keeps a weapon's bar after a swap while it has stacks, in its style, only with Keep after swapping", function()
    local h = hud()
    local function height(wielded, count)
      h.update({ style = wielded }, { spenders = { [CORRUPTION] = count } })
      return h.elements.corruption.bounds.h
    end
    assert.are.same({ 10, 0, 0 }, { height("magic", 40), height("magic", 0), height("melee", 40) })
    h.saved.setResourceBar("corruption", "keep", false)
    assert.are.equal(0, height("magic", 40))
  end)

  it("keeps an ammo bar while other ammo is in use the same way, and shows its own at 0", function()
    local h = hud()
    h.saved.setResourceBar("ammoStacks", "on", true)
    local function height(count, kept)
      local row = { key = "ammoStacks", count = count, max = 12, gold = 0, name = "Spore", kept = kept }
      h.update({ style = "ranged" }, { ammo = { ammoStacks = row } })
      return h.elements.ammoStacks.bounds.h
    end
    assert.are.same({ 14, 14, 0 }, { height(0), height(3, true), height(0, true) })
    h.saved.setResourceBar("ammoStacks", "keep", false)
    assert.are.equal(0, height(3, true))
  end)

  it("gives familiar bars room while a familiar is out, and full ones while configuring without it", function()
    local h = hud()
    local with = { "globalbar", "resource", "familiarLife", "familiarPoints", "castbar" }
    h.update({}, { familiar = FAMILIAR })
    assert.are.same(with, (shown(h)))
    assert.is_true(h.update({}))
    assert.are.same({ "globalbar", "resource", "castbar" }, (shown(h)))
    assert.is_true(h.update({ configuring = true }))
    assert.are.same(with, (shown(h)))
    assert.is_true(h.elements.familiarLife.inUse)
    assert.is_truthy(fake.find(function(c, d)
      return d.content == "100%" and c.parent == h.elements.familiarPoints.layer
    end))
  end)

  it("shows a bar for another weapon, and a bar out of the group whose weapon is off, while configuring", function()
    local h = hud()
    h.saved.setResourceBar("resource", "rule", { styles = { magic = true } })
    h.saved.seeBar("sparks")
    h.saved.setStackAlone("sparks", true)
    h.update({ style = "necromancy" })
    assert.are.same({ false, false }, { h.elements.resource.inUse, h.elements.sparks.inUse })
    h.update({ style = "necromancy", configuring = true })
    assert.are.same({ true, true }, { h.elements.resource.inUse, h.elements.sparks.inUse })
  end)

  it("takes a bar that is off out, keeping its settings for when it is on again", function()
    local h = hud()
    h.saved.setResourceBar("resource", "height", 30)
    h.saved.setResourceBar("resource", "on", false)
    h.update({ configuring = true })
    assert.are.same({ 0, false }, { h.elements.resource.bounds.h, h.elements.resource.inUse })
    h.saved.setResourceBar("resource", "on", true)
    h.update({})
    assert.are.same({ 30, true }, { h.elements.resource.bounds.h, h.elements.resource.inUse })
  end)

  it("hides a bar out of combat in place, and shows it while configuring", function()
    local h = hud()
    h.saved.setResourceBar("resource", "rule", { show = "combat" })
    assert.is_true(h.bars.usesCombat())
    h.update({ style = "ranged", inCombat = false })
    local roomy, drawn = shown(h)
    assert.are.same({ { "globalbar", "resource", "castbar" }, { "globalbar" } }, { roomy, drawn })
    h.update({ style = "ranged", inCombat = false, configuring = true })
    assert.is_false(h.elements.resource.layer.hidden)
    h.update({ style = "ranged", inCombat = true })
    assert.is_false(h.elements.resource.layer.hidden)
  end)

  it("keeps a channel hidden while the cast bar's rule rules it out", function()
    local h = hud()
    local cast = h.elements.castbar
    h.saved.setResourceBar("castbar", "rule", { show = "target" })
    h.update({ hasTarget = false })
    cast.update({ start = 1, name = "Snipe", duration = 3, ticksLeft = 5 })
    assert.is_true(cast.layer.hidden)
    h.update({ hasTarget = true })
    assert.is_false(cast.layer.hidden)
  end)

  it("gives up an empty stack bar's room only with Hide at 0 stacks", function()
    local h = hud()
    h.update({ style = "necromancy" })
    assert.are.equal(10, h.elements.necrosis.bounds.h)
    h.saved.setResourceBar("necrosis", "hideEmpty", true)
    h.update({ style = "necromancy" })
    assert.are.equal(0, h.elements.necrosis.bounds.h)
    h.update({ style = "necromancy" }, { spenders = { [NECROSIS] = 2 } })
    assert.are.equal(10, h.elements.necrosis.bounds.h)
  end)

  it("makes no writes on a steady tick with every bar that is on shown or keeping its room", function()
    local h = hud()
    local function tick()
      h.update({ style = "necromancy", configuring = true }, { familiar = FAMILIAR, spenders = { [NECROSIS] = 4 } })
    end
    tick()
    assert.are.equal(7, #shown(h))
    fake.writes = 0
    tick()
    assert.are.equal(0, fake.writes)
  end)
end)
