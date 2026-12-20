local fake = require("spec/support/fake_ui")
local fakeStore = require("spec/support/fake_store")
local ammopage = require("src/ammopage")
local cooldowns = require("src/cooldowns")
local settings = require("src/settings")
local view = require("src/view")

-- The page open over a new install's settings. Returns { page, saved, root, edits, refreshed }.
local function openPage()
  local h = { root = fake.component(), saved = settings.load(fakeStore()), edits = 0, refreshed = 0 }
  h.page = ammopage.create(h.root, 896, 596, {
    saved = h.saved,
    tracker = cooldowns.tracker(),
    view = view,
    refresh = function()
      h.refreshed = h.refreshed + 1
    end,
    edit = function()
      h.edits = h.edits + 1
    end,
  })
  h.page.open()
  return h
end

local function shows(content)
  return fake.find(function(_, d)
    return d.content == content
  end) ~= nil
end

-- The shown check boxes, top to bottom.
local function checks()
  local out = {}
  for _, c in ipairs(fake.created) do
    if c.check ~= nil and fake.shown(c) then
      out[#out + 1] = c
    end
  end
  return out
end

-- Picks name from the shown dropdown that lists it.
local function pick(name)
  for _, c in ipairs(fake.created) do
    for _, entry in ipairs(c.entries or {}) do
      if entry.label == name and fake.shown(c) then
        fake.hook(c, "ONSELECTIONCHANGED", entry.id, ui.SelectionChangeEvent.SELECTED)
        return
      end
    end
  end
  error("no dropdown lists " .. name)
end

describe("ammopage", function()
  before_each(fake.reset)

  it("turns the icon on and sets where its name goes, noting it in the list", function()
    local h = openPage()
    assert.is_true(shows("Off"))
    fake.tick(checks()[1], true)
    pick("Under the icon")
    local icon = h.saved.ammo().icon
    assert.are.same({ true, "under" }, { icon.on, icon.name })
    assert.is_true(shows("Always"))
    assert.is_true(h.refreshed >= 2)
  end)

  it("shows the text's own settings, its size stepping its name label's until it matches the HUD again", function()
    local h = openPage()
    fake.press("Text")
    assert.is_true(shows("Show text"))
    assert.is_false(shows("Icon size"))
    fake.press("+")
    assert.are.equal(14, h.saved.ammo().text.labels.name.size)
    fake.tick(checks()[2], true)
    assert.are.equal("hud", h.saved.ammo().text.labels.name.size)
  end)

  it("puts the icon's labels back from Reset labels, and enters edit mode", function()
    local h = openPage()
    h.saved.setAmmoLabel("icon", "name", "place", 2)
    fake.press("Reset labels")
    assert.are.equal(8, h.saved.ammo().icon.labels.name.place)
    fake.press("Place it in edit mode")
    assert.are.equal(1, h.edits)
  end)

  it("writes nothing on a steady frame, and builds at most 700 components with both visited", function()
    local h = openPage()
    fake.press("Text")
    fake.press("Icon")
    fake.writes = 0
    h.page.follow()
    assert.are.equal(0, fake.writes)
    assert.is_true(fake.live(h.root) <= 700, fake.live(h.root))
  end)
end)
