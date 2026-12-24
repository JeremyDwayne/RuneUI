-- Loaded before the fake, whose id table holds fewer kinds of names than the game interfaces need.
require("src/game/interfaces")
local fake = require("spec/support/fake_ui")
local adapter = require("src/game/adapter")
local entities = require("src/hud/entities")
local nameplates = require("src/hud/nameplates")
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

  it("colours a friend within six ticks of their list opening, until the character leaves the game", function()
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
    })
    -- The colour of the friend's name after some server ticks.
    local function colourAfter(ticks)
      for _ = 1, ticks do
        nearby.tick()
      end
      nearby.show(false)
      nearby.names.frame()
      return samples.label("Oakhelm").rgb
    end
    local plain = colourAfter(20)
    assert.are_not.equal(nameplates.COLOURS.friend, plain)
    friends = { "Oakhelm" }
    assert.are.equal(nameplates.COLOURS.friend, colourAfter(6))
    friends = nil
    assert.are.equal(nameplates.COLOURS.friend, colourAfter(120))
    nearby.changeCharacter()
    assert.are.equal(plain, colourAfter(1))
    friends = { "Oakhelm" }
    assert.are.equal(nameplates.COLOURS.friend, colourAfter(6))
  end)
end)
