-- Loaded before the fake, whose id table holds fewer kinds of names than the game interfaces need.
require("src/game/interfaces")
local fake = require("spec/support/fake_ui")
local adapter = require("src/game/adapter")
local entities = require("src/hud/entities")
local playernames = require("src/hud/playernames")
local samples = require("spec/support/samples")

describe("entities", function()
  local kept = {}
  -- Has adapter read what fn returns until the test ends.
  local function reads(name, fn)
    kept[name] = adapter[name]
    adapter[name] = fn
  end

  before_each(fake.reset)
  after_each(function()
    for name, fn in pairs(kept) do
      adapter[name], kept[name] = fn, nil
    end
  end)

  it("colours a friend from the tick their list opens, until the character leaves the game", function()
    local root = fake.component()
    root.width, root.height = 1000, 800
    local oakhelm = { entity = { isValid = true }, name = "Oakhelm", uid = 1 }
    -- The names on the friends list while its window is open, nil while it is closed.
    local friends = nil
    local function nothing() end
    reads("nearbyPlayers", function()
      return { oakhelm }
    end)
    reads("headPosition", function()
      return 500, 400
    end)
    reads("place", function()
      return 0, 0
    end)
    reads("selfPlace", function()
      return 0, 0
    end)
    reads("tileWidth", nothing)
    reads("ignoredNames", nothing)
    reads("playerVar", nothing)
    reads("chatColours", function()
      return {}
    end)
    reads("relationNames", function()
      return { friend = friends }
    end)
    local nearby = entities.create(root, {
      saved = {},
      on = { nameplates = true },
      wants = { players = true },
      near = nothing,
      inGroup = nothing,
    })
    -- The colour of the friend's name after some server ticks.
    local function colourAfter(ticks)
      for _ = 1, ticks do
        nearby.tick()
        nearby.show(false)
      end
      nearby.names.frame()
      return samples.label("Oakhelm").rgb
    end
    local plain = colourAfter(20)
    assert.are_not.equal(playernames.COLOURS.friend, plain)
    friends = { "Oakhelm" }
    assert.are.equal(playernames.COLOURS.friend, colourAfter(1))
    friends = nil
    assert.are.equal(playernames.COLOURS.friend, colourAfter(120))
    nearby.changeCharacter()
    assert.are.equal(plain, colourAfter(1))
    friends = { "Oakhelm" }
    assert.are.equal(playernames.COLOURS.friend, colourAfter(1))
  end)

  it("follows the NPCs in view for the target's nameplate while their own names are off", function()
    local arm = { entity = { isValid = true }, name = "Icy Arm (left)", uid = 1, attackable = true }
    reads("nearbyNpcs", function()
      return { arm }
    end)
    reads("headPosition", function()
      return 500, 400
    end)
    local wants = { npcs = true }
    local function place()
      local names = entities.create(fake.component(), { saved = {}, on = {}, wants = wants }).names
      return names.standIn("Icy Arm (left)", 180, 67)
    end
    assert.are.equal(500, (place()))
    wants.npcs = false
    assert.is_nil(place())
  end)
end)
