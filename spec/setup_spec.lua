local fake = require("spec/support/fake_ui")
local fakeStore = require("spec/support/fake_store")
local modules = require("src/data/modules")
local options = require("src/options/options")
local rig = require("spec/support/optionsrig")
local samples = require("spec/support/samples")
local settings = require("src/settings/settings")
local setuplooks = require("src/settings/setuplooks")
local setupwindow = require("src/options/setupwindow")
local templates = require("src/settings/templates")
local view = require("src/elements/view")
local windows = require("spec/support/gamewindows")

local SCREEN = { w = 1710, h = 1041 }

local function shows(content)
  return fake.find(function(_, d)
    return d.content == content or d.label == content
  end) ~= nil
end

-- Whether a label on the screen holds words.
local function says(words)
  return fake.find(function(_, d)
    return d.content ~= nil and tostring(d.content):find(words, 1, true) ~= nil
  end) ~= nil
end

local function title(step)
  return "Set up RuneUI, " .. step .. " of 3"
end

local function esc()
  fake.fire("KeyDown", { gameKey = GameKey.ESCAPE })
end

-- The text field holding content.
local function field(content)
  return fake.find(function(c, d)
    return d.content == content and fake.hasHook(c, "ONCONTENTCHANGED")
  end)
end

-- Types percent in the box beside the HUD scale's slider.
local function scale(percent)
  local box = fake.find(function(c, d)
    return tostring(d.content):find("^%d+%%$") ~= nil and fake.hasHook(c, "ONCONTENTCHANGED")
  end)
  fake.hook(box, "ONCONTENTCHANGED", ui.InputFieldActionResult.CONTENT_CHANGE, tostring(percent))
  fake.hook(box, "ONCONTENTCHANGED", ui.InputFieldActionResult.SUBMIT, tostring(percent))
end

-- The options over a player and target frame and a Major bar on a screen of size, SCREEN when nil, with data saved, a
-- new install's when nil. login(name) has a character enter the game, and tick() runs a server tick, both as main.lua
-- does. drawn holds what the HUD was last drawn with, and combat whether the player is in a fight. open holds the boxes
-- of the game's windows, none when nil.
local function start(data, size, open)
  local h = { store = fakeStore(data), combat = false, redraws = 0 }
  local root = fake.component()
  root.width, root.height = (size or SCREEN).w, (size or SCREEN).h
  templates.install(h.store, root.height, root.width)
  h.windows = open or {}
  local saved = settings.load(h.store, root.height, root.width, function()
    return h.windows
  end)
  local elements = view.resourceBars(root)
  elements.player, elements.target = view.playerFrame(root), view.targetFrame(root)
  elements.boss = view.bossFrame(root, view.tooltip(root))
  elements.combatMode = view.combatMode(root)
  elements.major = view.cooldownBar(root, view.tooltip(root))
  elements.stacks = view.stackGroup(root, saved.groupedStacks)
  local window
  local function draw()
    local appearance = saved.appearance()
    h.redraws = h.redraws + 1
    h.drawn = { colour = appearance.playerColour, font = appearance.font, step = appearance.textStep }
    h.drawn.meter, h.drawn.sample, h.drawn.scale = appearance.meter, window.sampling(), saved.hudScale()
  end
  window = options.create(
    root,
    rig.deps(root, saved, {
      elements = elements,
      inCombat = function()
        return h.combat
      end,
      refresh = draw,
      reloadHud = draw,
    })
  )
  h.root, h.saved, h.window, h.elements = root, saved, window, elements
  h.idle = fake.live(root)
  function h.login(name)
    window.changeCharacter()
    if saved.setCharacter(name) then
      draw()
    end
  end
  h.tick = window.setupTick
  return h
end

-- start with a new character on it and the setup open.
local function opened(...)
  local h = start(...)
  h.login("Main")
  h.tick()
  assert.is_true(shows(title(1)))
  return h
end

-- The name beside each radio button that is on.
local function picked()
  local out = {}
  for _, dot in ipairs(fake.created) do
    if dot.sprite == id.Sprite.RS3_BTN_RADIO_ON and fake.shown(dot) then
      local name = fake.find(function(c, d)
        return c.parent == dot.parent and d.content ~= nil and d.x > dot.x and math.abs(d.y - dot.y) < 20
      end)
      out[#out + 1] = name.content
    end
  end
  return out
end

local function names(saved)
  local out = {}
  for i, entry in ipairs(saved.profiles().list()) do
    out[i] = entry.name
  end
  return out
end

describe("setup", function()
  before_each(fake.reset)

  it("opens by itself on a new character out of combat, and never again once closed", function()
    local h = start()
    h.combat = true
    h.login("Main")
    h.tick()
    assert.is_false(shows(title(1)))
    h.combat = false
    h.tick()
    assert.is_true(shows(title(1)))
    fake.press("Not now")
    h.tick()
    assert.are.same({ false, h.idle }, { shows(title(1)), fake.live(h.root) })
    h.login("Alt")
    h.tick()
    assert.is_true(shows(title(1)))
    h.login("Main")
    h.tick()
    assert.is_false(shows(title(1)))
  end)

  it("opens again at the next login when the character left the game with it open", function()
    local h = opened()
    fake.press("Endgame")
    h.window.changeCharacter()
    assert.are.same({ false, false, false }, { shows(title(1)), h.drawn.meter, h.window.sampling() })
    h.login("Main")
    h.tick()
    assert.are.same({ true, false }, { shows(title(1)), h.drawn.meter })
  end)

  it("draws the HUD again with a sample fight on each pick, saving nothing", function()
    local h = opened()
    local writes = h.store.writes
    local function after(pick)
      local before = h.redraws
      pick()
      assert.is_true(h.redraws > before)
      assert.is_true(h.drawn.sample)
      return h.drawn
    end
    local function press(label)
      return function()
        fake.press(label)
      end
    end
    assert.is_true(after(press("Endgame")).meter)
    assert.is_false(after(press("Essentials")).meter)
    fake.press("Next")
    for _, look in ipairs(setuplooks.LIST) do
      local wanted = look.id == "own" and setuplooks.OWN or look.player or "default"
      assert.are.equal(wanted, after(press(look.label)).colour)
    end
    -- Custom opened the colour popup beside it.
    fake.hook(samples.chip("Gold"), "ONCLICK")
    assert.are.equal("gold", h.drawn.colour)
    esc()
    assert.is_true(shows(title(2)))
    assert.are.equal(
      "noto",
      after(function()
        samples.pick("Noto Sans")
      end).font
    )
    assert.are.equal(1, after(press("+")).step)
    assert.are.equal(writes, h.store.writes)
    -- Another template keeps the look picked.
    fake.press("Back")
    local drawn = after(press("Endgame"))
    assert.are.same({ true, "gold", "noto", 1 }, { drawn.meter, drawn.colour, drawn.font, drawn.step })
  end)

  it("lists the fullest preset first, and turns on the radio button of the one choice picked", function()
    local h = opened()
    local listed = {}
    for i, template in ipairs(templates.LIST) do
      listed[i] = template.name
    end
    assert.are.same({ "Endgame", "Leveling", "Essentials", "Skilling", "Blank" }, listed)
    assert.are.same({ "Leveling" }, picked())
    fake.press("Endgame")
    assert.are.same({ "Endgame" }, picked())
    fake.press("Next")
    assert.are.same({ "Game" }, picked())
    fake.press("Combat style")
    assert.are.same({ "Combat style" }, picked())
    fake.press("Not now")
    assert.are.equal(h.idle, fake.live(h.root))
  end)

  it("colours the party and nameplate with the look, and only the player's frame with a colour of their own", function()
    local h = opened()
    fake.press("Next")
    local function colours()
      local a = h.saved.appearance()
      assert.are.equal(a.targetColour, a.targetPlateColour)
      return { a.playerColour, a.targetColour, a.prayerColour, h.saved.partyTiers().raid.colour }
    end
    fake.press("Blue and orange")
    assert.are.same({ "blue", 0xc56a1a, 0xc8ccd2, "blue" }, colours())
    -- A party in a combat style's colour would read as the player's own frame.
    fake.press("Combat style")
    assert.are.same({ "style", "default", 0xc8ccd2, "default" }, colours())
    fake.press("Custom")
    assert.are.same({ setuplooks.OWN, "default", "default", "default" }, colours())
    esc()
    fake.press("Game")
    assert.are.same({ "default", "default", "default", "default" }, colours())
  end)

  it("saves over a new install's profile under the name typed, then draws the player's own fight", function()
    local h = opened()
    fake.press("Endgame")
    fake.press("Next")
    fake.hook(field("Endgame"), "ONCONTENTCHANGED", ui.InputFieldActionResult.CONTENT_CHANGE, "Bossing")
    fake.press("Save and next")
    assert.are.same({ { "Bossing" }, true, false }, { names(h.saved), h.drawn.meter, h.drawn.sample })
    fake.press("Skip tour")
    fake.press("Done")
    assert.are.equal(h.idle, fake.live(h.root))
    h.tick()
    assert.is_false(shows(title(1)))
    assert.is_true(settings.load(h.store).appearance().meter)
  end)

  it("adds a profile for the next character, and opens edit mode with its tour once it is saved", function()
    local h = opened()
    fake.press("Not now")
    h.login("Alt")
    h.tick()
    fake.press("Next")
    fake.press("Save and next")
    assert.are.same({ { "Leveling", "Leveling 2" }, true, true }, {
      names(h.saved),
      h.window.editing(),
      shows("Drag a part to move it"),
    })
  end)

  it("opens the options once Blank is saved, which has no part to move yet", function()
    local h = opened()
    fake.press("Blank")
    fake.press("Next")
    fake.press("Save")
    assert.are.same({ { "Blank" }, false, true }, { names(h.saved), h.window.editing(), shows("Guided setup") })
  end)

  it("puts the settings back on Not now, the X, Esc, the options, edit mode and another profile", function()
    local ways = {
      function()
        fake.press("Not now")
      end,
      esc,
      function(h)
        h.window.open()
      end,
      function(h)
        h.window.edit()
      end,
    }
    for i, close in ipairs(ways) do
      fake.reset()
      local h = start()
      h.saved.setAppearance("playerWidth", 180)
      h.login("Main")
      h.tick()
      fake.press("Endgame")
      assert.are.equal(220, h.saved.appearance().playerWidth)
      close(h)
      assert.are.same({ i, false, false, 180, false, { "Leveling" } }, {
        i,
        shows(title(1)),
        h.window.sampling(),
        h.saved.appearance().playerWidth,
        h.saved.profiles().isNew(),
        names(h.saved),
      })
    end
  end)

  it("steps aside for a fight, keeping what was picked on the HUD, and comes back to the same step", function()
    local h = opened()
    fake.press("Endgame")
    fake.press("Next")
    h.combat = true
    h.tick()
    assert.are.same({ false, false, true }, { shows(title(2)), h.window.sampling(), h.saved.appearance().meter })
    assert.are.equal(h.idle, fake.live(h.root))
    -- Esc is the game's again.
    esc()
    h.combat = false
    h.tick()
    assert.are.same({ true, true, true }, { shows(title(2)), h.window.sampling(), h.drawn.meter })
  end)

  it(
    "opens from the options' list of pages, in a fight too, with the player's own fight on the HUD until it ends",
    function()
      local h = opened()
      fake.press("Not now")
      h.combat = true
      h.window.open()
      fake.press("Guided setup")
      assert.are.same({ true, false, false }, { shows(title(1)), shows("Manage profiles"), h.window.sampling() })
      h.tick()
      assert.are.same({ true, false }, { shows(title(1)), says("sample fight.") })
      h.combat = false
      h.tick()
      assert.are.same({ true, true }, { h.window.sampling(), says("sample fight.") })
    end
  )

  it("leaves edit mode as it opens from the options over it", function()
    local h = opened()
    fake.press("Not now")
    h.window.edit()
    h.window.open()
    fake.press("Guided setup")
    assert.are.same({ true, false }, { shows(title(1)), h.window.editing() })
  end)

  it("offers the profiles there are once a character has one, and puts the one picked in use", function()
    local h = opened()
    assert.is_false(shows("Existing profile"))
    fake.press("Not now")
    h.saved.newProfile(templates.named("Skilling"))
    h.login("Alt")
    h.tick()
    fake.press("Existing profile")
    samples.pick("Skilling")
    assert.is_false(modules.shows(h.saved, "targetFrame"))
    fake.press("Use profile")
    local list = h.saved.profiles()
    assert.are.same({ "Skilling", false, false }, { list.name(list.active()), list.isNew(), shows(title(1)) })
  end)

  it("goes back to the profile its list names, and to a template once that profile is deleted", function()
    local h = opened()
    fake.press("Not now")
    local list = h.saved.profiles()
    h.saved.newProfile(templates.named("Skilling"))
    local skilling = list.active()
    h.login("Alt")
    h.tick()
    samples.pick("Skilling")
    fake.press("Endgame")
    fake.press("Existing profile")
    assert.is_false(modules.shows(h.saved, "targetFrame"))
    fake.press("Not now")
    h.saved.deleteProfile(skilling)
    h.window.open()
    fake.press("Guided setup")
    assert.are.same({ true, true, 220 }, { shows("Next"), h.drawn.sample, h.saved.appearance().playerWidth })
  end)

  it("takes no text size typed but not entered as the window goes, which the client reports after it", function()
    local ways = {
      function()
        fake.press("Not now")
      end,
      esc,
      function(h)
        h.combat = true
        h.tick()
      end,
    }
    for i, close in ipairs(ways) do
      fake.reset()
      local h = opened()
      fake.press("Next")
      local size = field("13")
      fake.hook(size, "ONCONTENTCHANGED", ui.InputFieldActionResult.CONTENT_CHANGE, "1")
      close(h)
      local writes = h.store.writes
      fake.hook(size, "ONCONTENTCHANGED", ui.InputFieldActionResult.SUBMIT_ON_FOCUS_LOSS, "1")
      assert.are.same({ i, writes, 0 }, { i, h.store.writes, h.saved.appearance().textStep })
    end
  end)

  it("names the profile after the template last picked until a name is typed", function()
    opened()
    fake.press("Next")
    fake.hook(field("Leveling"), "ONCONTENTCHANGED", ui.InputFieldActionResult.SUBMIT_ON_FOCUS_LOSS, "Leveling")
    fake.press("Back")
    fake.press("Endgame")
    fake.press("Next")
    assert.is_true(field("Endgame") ~= nil)
  end)

  it("keeps the ribbon's switches to the settings loaded", function()
    local h = opened()
    fake.fire("ContentLayerReady", { component = fake.component() })
    local box = fake.tickBeside("Out of combat")
    fake.tick(box)
    assert.are_not.equal("show", h.saved.appearance().outOfCombat)
    fake.press("Not now")
    assert.are.same({ "show", false }, { h.saved.appearance().outOfCombat, box.value })
  end)

  it("sits in the middle of the screen, higher where that would cover the HUD", function()
    for _, size in ipairs({ { w = 2463, h = 1388 }, { w = 1280, h = 720 } }) do
      fake.reset()
      local h = start(nil, size)
      h.elements.major.update(samples.readyTiles(7))
      h.login("Main")
      h.tick()
      local window = fake.find(function(c)
        return c.width == setupwindow.W and c.height == setupwindow.H
      end)
      local middle = (size.h - setupwindow.H) // 2
      local top = size.h + h.saved.positions().major.y * h.saved.hudScale() / 100
      assert.are.equal((size.w - setupwindow.W) // 2, window.x)
      assert.is_true(window.y == middle or window.y + setupwindow.H < top and window.y < middle)
      assert.is_true(window.y + setupwindow.H < top)
    end
  end)

  it("says when the HUD is too large for the screen at the scale picked", function()
    opened(nil, { w = 800, h = 1041 })
    assert.is_false(says("Too large for your screen"))
    scale(200)
    assert.is_true(says("Too large for your screen"))
  end)

  it("starts a new install at the scale that clears the game's windows, and says so until one is covered", function()
    local size = { w = 1536, h = 864 }
    local h = start(nil, size, windows.boxes(windows.DEFAULT, size.h, size.w))
    assert.are.equal(85, h.saved.hudScale())
    h.login("Main")
    h.tick()
    assert.are.same({ 70, true, false }, { h.drawn.scale, says("Fits around"), says("Covers an open window") })
    h.windows = windows.boxes({ "tall" }, size.h, size.w)
    fake.press("Endgame")
    assert.are.same({ false, true }, { says("Fits around"), says("Covers an open window") })
    -- Not now keeps the size it started at, and a later character's setup leaves it as it is.
    fake.press("Not now")
    h.saved.setHudScale(90)
    h.login("Alt")
    h.tick()
    assert.are.same({ true, 90 }, { shows(title(1)), h.saved.hudScale() })
  end)

  it("draws the sample fight at the scale picked, which Save and Use profile keep and Not now puts back", function()
    local h = opened()
    scale(150)
    assert.are.same({ 150, true, 100 }, { h.drawn.scale, h.drawn.sample, settings.load(h.store).hudScale() })
    fake.press("Endgame")
    assert.are.equal(150, h.drawn.scale)
    fake.press("Not now")
    assert.are.equal(100, h.drawn.scale)
    h.window.open()
    fake.press("Guided setup")
    scale(75)
    fake.press("Next")
    fake.press("Save and next")
    assert.are.same({ 75, 75 }, { h.drawn.scale, settings.load(h.store).hudScale() })
    h.window.open()
    fake.press("Guided setup")
    scale(125)
    fake.press("Existing profile")
    fake.press("Use profile")
    assert.are.same({ 125, 125 }, { h.drawn.scale, settings.load(h.store).hudScale() })
  end)

  it("makes no writes on a steady tick or frame with each step open", function()
    local h = opened()
    for step = 1, 2 do
      fake.writes = 0
      h.tick()
      fake.fire("Draw", {})
      assert.are.same({ step, 0 }, { step, fake.writes })
      if step < 2 then
        fake.press("Next")
      end
    end
  end)

  it("gives up until the next start when the client refuses to draw it", function()
    local h = start()
    h.login("Main")
    fake.limit = h.idle + 40
    h.tick()
    assert.are.same({ false, false, h.idle }, { shows(title(1)), h.window.sampling(), fake.live(h.root) })
    local redraws = h.redraws
    h.tick()
    assert.are.equal(redraws, h.redraws)
  end)
end)
