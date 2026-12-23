local fake = require("spec/support/fake_ui")
local fakeStore = require("spec/support/fake_store")
local draw = require("src/ui/draw")
local profilepage = require("src/options/profilepage")
local profiles = require("src/settings/profiles")
local samples = require("spec/support/samples")
local settings = require("src/settings/settings")

-- Builds the page over saved. Returns what its deps saw: the profile picked, switches counted, and the last
-- confirm's options.
local function open(saved)
  local seen = { switched = 0, changed = 0 }
  seen.page = profilepage.create(fake.component(fake.component()), 884, 548, {
    saved = saved,
    pickProfile = function(id)
      seen.picked = id
    end,
    profileSwitched = function()
      seen.switched = seen.switched + 1
    end,
    profileMoved = function()
      seen.moved = (seen.moved or 0) + 1
    end,
    refresh = function()
      seen.changed = seen.changed + 1
    end,
    confirm = function(options)
      seen.confirm = options
    end,
  }, {})
  seen.page.open()
  return seen
end

-- The page's text fields in order: name, export, import and the imported profile's name.
local function fields()
  local found = {}
  for _, c in ipairs(fake.created) do
    if c.maxLength ~= nil and fake.shown(c) then
      found[#found + 1] = c
    end
  end
  return found
end

-- The list's shown grips, from the top.
local function grips()
  local found = {}
  for _, c in ipairs(fake.created) do
    if fake.shown(c) and fake.hasHook(c, "ONRELEASE") and c.width == 20 then
      found[#found + 1] = c
    end
  end
  return found
end

-- The list's shown row naming a profile name.
local function row(name)
  return fake.find(function(_, d)
    return d.content == name and d.maxLength == nil
  end)
end

local function says(message)
  return fake.find(function(_, d)
    return d.content == message
  end) ~= nil
end

describe("profilepage", function()
  before_each(fake.reset)

  it("lists every profile with the one in use chosen, and asks for the one picked", function()
    local saved = settings.load(fakeStore())
    saved.newProfile()
    local seen = open(saved)
    assert.are.same({ true, false }, { samples.chosen(row("Profile 2")), samples.chosen(row("Default")) })
    -- Its name and the dots of its grip stand out on its fill.
    local grip = grips()[2]
    local dots = fake.find(function(_, d)
      return d.rects ~= nil and d.x == grip.x and d.y == grip.y
    end)
    for _, rgb in ipairs({ row("Profile 2").rgb, dots.rects[1].rgba >> 8 }) do
      assert.is_true(samples.contrast(rgb, draw.WINDOW.pick) >= 4.5)
    end
    fake.press("Default")
    assert.are.equal(profiles.DEFAULT, seen.picked)
  end)

  it("drags a profile by its grip to another place in the list, and leaves the order on a cancel", function()
    local saved = settings.load(fakeStore())
    saved.newProfile()
    saved.newProfile()
    local seen = open(saved)
    local list = saved.profiles()
    local function order()
      local names = {}
      for i, entry in ipairs(list.list()) do
        names[i] = entry.name
      end
      return names
    end
    assert.are.equal(3, #grips())
    local grip = grips()[1]
    local function hold(dy)
      fake.mouse.x, fake.mouse.y = 40, 100
      fake.hook(grip, "ONCLICK", 10, 10)
      fake.mouse.y = 100 + dy
      seen.page.follow()
    end
    hold(200)
    seen.page.close()
    assert.are.same({ { "Default", "Profile 2", "Profile 3" } }, { order(), seen.moved })
    hold(200)
    fake.hook(grip, "ONRELEASE")
    assert.are.same({ { "Profile 2", "Profile 3", "Default" }, 1 }, { order(), seen.moved })
    -- Each row now picks the profile it shows.
    fake.press("Default")
    assert.are.same({ profiles.DEFAULT, 3 }, { seen.picked, list.active() })
  end)

  it("opens a list longer than it shows scrolled to the profile in use", function()
    local saved = settings.load(fakeStore())
    for _ = 1, 20 do
      saved.newProfile()
    end
    open(saved)
    -- The scrollbar narrows its row, edge and all.
    assert.is_true(samples.chosen(row("Profile 21")))
    assert.is_false(says("Default"))
  end)

  it("renames the profile in use, refusing a name another profile has", function()
    local saved = settings.load(fakeStore())
    saved.newProfile()
    local seen = open(saved)
    local name = fields()[1]
    assert.are.equal("Profile 2", name.content)
    name.content = "default"
    fake.press("Rename")
    assert.is_true(says("Pick a name no other profile has."))
    name.content = "Bossing"
    fake.press("Rename")
    assert.are.equal("Bossing", saved.profiles().name(saved.profiles().active()))
    assert.are.equal(1, seen.switched)
  end)

  it("adds profiles, deletes one after a confirm, and refuses to delete Default", function()
    local saved = settings.load(fakeStore())
    local seen = open(saved)
    fake.press("Delete")
    assert.is_true(says("Default cannot be deleted."))
    assert.is_nil(seen.confirm)
    fake.press("New")
    fake.press("New")
    assert.are.equal(3, #saved.profiles().list())
    assert.are.equal(2, seen.switched)

    fake.reset()
    seen = open(saved)
    fake.press("Delete")
    seen.confirm.onConfirm()
    assert.are.equal(2, #saved.profiles().list())
    assert.are.equal(profiles.DEFAULT, saved.profiles().active())
  end)

  it("adds a profile from each template, named after it, and puts it in use", function()
    local saved = settings.load(fakeStore())
    local seen = open(saved)
    fake.press("New Skilling")
    fake.press("New Endgame")
    fake.press("New Endgame")
    local list = saved.profiles()
    assert.are.same({ "Endgame 2", 3 }, { list.name(list.active()), seen.switched })
    assert.are.same({ "overload" }, saved.missingBuffs().families)
    saved.useProfile(list.list()[2].id)
    assert.are.same({ "Skilling", "familiar" }, { list.name(list.active()), saved.missingBuffs().families[1] })
  end)

  it("ticks each Enabled Modules box as the setting it mirrors stands, and turns that setting on and off", function()
    local saved = settings.load(fakeStore())
    local seen = open(saved)
    local function ticked()
      local boxes = {}
      for _, c in ipairs(fake.created) do
        if c.check and fake.shown(c) then
          boxes[#boxes + 1] = c.value == true
        end
      end
      return boxes
    end
    assert.is_true(says("Enabled Modules"))
    local defaults = ticked()
    assert.are.same({ 16, false, false }, { #defaults, defaults[7], defaults[12] })
    fake.press("Damage meter")
    fake.press("Party frames")
    fake.press("Enemy names")
    assert.are.same(
      { true, false, false },
      { saved.appearance().meter, saved.sidebar().on, saved.appearance().enemyNames }
    )
    assert.are.equal(3, seen.changed)
    saved.setAppearance("meter", false)
    saved.setAmmo("text", "on", true)
    seen.page.open()
    local now = ticked()
    assert.are.same({ false, true, false, false }, { now[3], now[7], now[12], now[14] })
  end)

  it("exports the profile in use and imports a pasted string under the name its field holds", function()
    local saved = settings.load(fakeStore())
    saved.setMarker("threshold", 60)
    local seen = open(saved)
    local _, exported, pasted = table.unpack(fields())
    fake.press("Export")
    assert.are.equal("RuneUI:2:", exported.content:sub(1, 9))
    pasted.content = "not a profile"
    fake.press("Import", 2)
    assert.is_true(says("That is not a RuneUI profile string."))
    -- Pasting fills the name field from the string, and the name typed there is the one taken.
    local importName = fields()[4]
    pasted.content = exported.content
    fake.hook(pasted, "ONCONTENTCHANGED", ui.InputFieldActionResult.CONTENT_CHANGE, exported.content)
    assert.are.equal("Default", importName.content)
    importName.content = "Bossing"
    fake.press("Import", 2)
    assert.are.equal("Bossing", saved.profiles().name(saved.profiles().active()))
    assert.are.equal(60, saved.markers().threshold)
    assert.are.equal(1, seen.switched)
  end)
end)
