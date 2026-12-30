-- Loaded before the fake, whose id table holds fewer kinds of names than the game interfaces need.
require("src/game/interfaces")
local fake = require("spec/support/fake_ui")
local adapter = require("src/game/adapter")
local draw = require("src/ui/draw")
local fakeStore = require("spec/support/fake_store")
local grouphud = require("src/hud/grouphud")
local party = require("src/track/party")
local settings = require("src/settings/settings")
local view = require("src/elements/view")

describe("grouphud", function()
  local groupReads, groupRowEntry = adapter.groupReads, adapter.groupRowEntry

  before_each(fake.reset)
  after_each(function()
    adapter.groupReads, adapter.groupRowEntry = groupReads, groupRowEntry
  end)

  it("reads the group for the names over heads and adds nothing to its window while Party frames is off", function()
    adapter.groupReads = function()
      return { open = true, title = "Oakhelm's group", rows = { { name = "Oakhelm", lifepoints = "9400/12000" } } }
    end
    adapter.groupRowEntry = function()
      return 1
    end
    local root, on, tracker = fake.component(), { party = true }, party.tracker()
    local group = grouphud.create(draw.span(root), draw.span(root), view.tooltip(root, true), {
      saved = settings.load(fakeStore()),
      on = on,
      wants = { group = true },
      tracker = tracker,
    })
    group.update({})
    assert.are.equal("Oakhelm", group.menuMember({}))
    on.party = false
    group.update({})
    assert.is_true(tracker.inGroup("oakhelm"))
    assert.is_nil(group.menuMember({}))
  end)
end)
