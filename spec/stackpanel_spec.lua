local fake = require("spec/support/fake_ui")
local fakeStore = require("spec/support/fake_store")
local mouse = require("spec/support/mouse")
local samples = require("spec/support/samples")
local grab = require("src/ui/grab")
local settings = require("src/settings/settings")
local stackpanel = require("src/editmode/stackpanel")

-- The panel open over store's settings with a necromancy weapon in hand, the Omni guard worn once and the Devourer's
-- Guard put away. Returns { saved, panel, changes }, changes counting the HUD's redraws.
local function open(store)
  local h = { saved = settings.load(store or fakeStore()), changes = 0, style = "necromancy" }
  h.saved.seeBar("sparks")
  h.saved.seeBar("reave")
  local root = fake.component()
  root:SetSize(1710, 1041)
  h.panel = stackpanel.create(root, {
    saved = h.saved,
    style = function()
      return h.style
    end,
    away = function(name)
      return name == "reave"
    end,
    changed = function()
      h.changes = h.changes + 1
      h.panel.show()
    end,
  })
  h.panel.open()
  return h
end

local function shows(content)
  return fake.find(function(c)
    return c.content == content and fake.shown(c)
  end) ~= nil
end

-- What the panel lists, top to bottom, each name with its note, and its tick boxes in the same order.
local function rows()
  local out, ticks = {}, {}
  for _, c in ipairs(fake.created) do
    if fake.shown(c) and fake.hasHook(c, "ONBUTTONPRESSED") then
      ticks[#ticks + 1] = c
    end
  end
  for i, tick in ipairs(ticks) do
    local words = {}
    for _, c in ipairs(fake.created) do
      if fake.shown(c) and fake.parentOf(c) == fake.parentOf(tick) and c.content ~= nil and c.content ~= "" then
        words[#words + 1] = c.content
      end
    end
    out[i] = table.concat(words, ", ")
  end
  return out, ticks
end

-- Presses the dots of the row reading name and moves the mouse down by down rows.
local function hold(name, down)
  local at = fake.place(fake.parentOf(samples.label(name)))
  mouse.pull(at.x + 14, at.y + 13, at.x + 14, at.y + 13 + down * 26, grab.follow)
end

describe("stackpanel", function()
  before_each(fake.reset)

  it("lists the bars of the style in hand, then of the tab picked, until it closes", function()
    local h = open()
    assert.are.same({ "Residual souls", "Necrosis", "Death Spark", "Soul Reave, not worn" }, (rows()))
    h.style = "melee"
    h.panel.show()
    assert.are.same({ "Bloodlust" }, (rows()))
    fake.press("Magic")
    assert.are.same({ {}, true, "magic" }, { rows(), shows("No bar here until you wear its weapon."), h.panel.style() })
    h.panel.close()
    assert.are.same({ nil, 2 }, { h.panel.style(), h.changes })
    h.panel.open()
    assert.are.equal("melee", h.panel.style())
  end)

  it("reorders the HUD as a row is dragged, saving it on the drop and not on a cancel", function()
    local store = fakeStore()
    local h = open(store)
    local function order(saved)
      return { table.unpack(saved.groupedStacks(), 1, 4) }
    end
    hold("Death Spark", -2)
    assert.are.same({ "sparks", "souls", "necrosis", "reave" }, order(h.saved))
    assert.are.same({ "Death Spark", "Residual souls", "Necrosis", "Soul Reave, not worn" }, (rows()))
    assert.is_true(grab.cancel())
    assert.are.same({ "souls", "necrosis", "sparks", "reave" }, order(h.saved))
    assert.are.same(order(h.saved), order(settings.load(store)))
    assert.are.same({ "Residual souls", "Necrosis", "Death Spark", "Soul Reave, not worn" }, (rows()))
    assert.is_false(grab.cancel())
    mouse.up()
    hold("Death Spark", -2)
    mouse.up()
    assert.are.same({ "sparks", "souls", "necrosis", "reave" }, order(settings.load(store)))
    assert.are.same({ "Death Spark", "Residual souls", "Necrosis", "Soul Reave, not worn" }, (rows()))
    -- Closing it puts a held row back too.
    hold("Residual souls", -1)
    h.panel.close()
    assert.are.same({ "sparks", "souls", "necrosis", "reave" }, order(h.saved))
  end)

  it("takes a bar out and puts it back from its tick, and every bar from Put all back", function()
    local h = open()
    local _, ticks = rows()
    assert.is_false(shows("Put all back"))
    fake.tick(ticks[2], false)
    assert.are.same({ true, "Necrosis, on its own" }, { h.saved.stackAlone("necrosis"), rows()[2] })
    fake.tick(ticks[2], true)
    assert.is_false(h.saved.stackAlone("necrosis"))
    h.saved.setStackAlone("bloodlust", true)
    h.panel.show()
    fake.press("Put all back")
    assert.are.same({ 10, false }, { #h.saved.groupedStacks(), shows("Put all back") })
  end)

  it("gives the group one place or one per style, and writes nothing drawn again as it is", function()
    local h = open()
    fake.press("Per style")
    assert.is_true(h.saved.stacksPerStyle())
    fake.writes = 0
    h.panel.show()
    assert.are.equal(0, fake.writes)
    fake.press("One place")
    assert.are.same({ false, 2 }, { h.saved.stacksPerStyle(), h.changes })
  end)
end)
