local fake = require("spec/support/fake_ui")
local fakeStore = require("spec/support/fake_store")
local settings = require("src/settings/settings")
local stackpanel = require("src/editmode/stackpanel")

-- The panel open over store's settings with a necromancy weapon in hand, the Omni guard worn once and the Devourer's
-- Guard put away. Returns { saved, panel, changes }, changes counting the HUD's redraws.
local function open(store)
  local h = { saved = settings.load(store or fakeStore()), changes = 0, style = "necromancy" }
  h.saved.seeBar("sparks")
  h.saved.seeBar("reave")
  h.panel = stackpanel.create(fake.component(), 0, 0, {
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
  table.sort(ticks, function(a, b)
    return a.y < b.y
  end)
  for i, tick in ipairs(ticks) do
    local words = {}
    for _, c in ipairs(fake.created) do
      if fake.shown(c) and c.content ~= nil and c.content ~= "" and math.abs(c.y - tick.y) == 3 then
        words[#words + 1] = c.content
      end
    end
    out[i] = table.concat(words, ", ")
  end
  return out, ticks
end

-- Drags the grip of the row at from by down rows, dropping it unless held is true.
local function drag(h, from, down, held)
  local grips = {}
  for _, c in ipairs(fake.created) do
    if fake.shown(c) and fake.hasHook(c, "ONRELEASE") then
      grips[#grips + 1] = c
    end
  end
  fake.mouse.x, fake.mouse.y = 300, 300
  fake.hook(grips[from], "ONCLICK")
  fake.mouse.y = 300 + down * 26 + (down > 0 and 6 or -6)
  h.panel.follow()
  if not held then
    fake.hook(grips[from], "ONRELEASE")
  end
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
    drag(h, 3, -2, true)
    assert.are.same({ "sparks", "souls", "necrosis", "reave" }, order(h.saved))
    assert.is_true(h.panel.cancel())
    assert.are.same({ "souls", "necrosis", "sparks", "reave" }, order(h.saved))
    assert.is_false(h.panel.cancel())
    drag(h, 3, -2)
    assert.are.same({ "sparks", "souls", "necrosis", "reave" }, order(settings.load(store)))
    assert.are.same({ "Death Spark", "Residual souls", "Necrosis", "Soul Reave, not worn" }, (rows()))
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
