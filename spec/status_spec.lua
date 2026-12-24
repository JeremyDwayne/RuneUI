local savedappearance = require("src/settings/savedappearance")
local status = require("src/options/status")

-- What the corner of a preview says of a part that waits for a target and has an icon that waits for magic, in a fight
-- with a target and magic. changes: { page and part, false while each is off; fades; state; outOfCombat; icon }.
local function says(changes)
  local function switch(on)
    return {
      get = function()
        return on ~= false
      end,
    }
  end
  local state = { style = "magic", inCombat = true, hasTarget = true }
  for name, value in pairs(changes.state or {}) do
    state[name] = value
  end
  local appearance = savedappearance.defaults()
  appearance.outOfCombat, appearance.showWithTarget = changes.outOfCombat or "show", false
  local ctx = {
    state = function()
      return state
    end,
    saved = {
      appearance = function()
        return appearance
      end,
    },
  }
  local part = {
    enable = switch(changes.part),
    fades = changes.fades ~= false,
    waits = function(now)
      return not now.hasTarget and "no target" or nil
    end,
    icons = {
      waits = function(_, now)
        return now.style ~= "magic" and "not using magic" or nil
      end,
    },
  }
  return status.of(ctx, { label = "Unit frames", switch = switch(changes.page) }, part, changes.icon)
end

describe("status", function()
  it("says the first thing that keeps a part off the screen", function()
    assert.are.equal("Showing", says({ icon = 1 }))
    assert.are.equal("Hidden: no target", says({ state = { hasTarget = false }, outOfCombat = "hide" }))
    assert.are.equal("Hidden: turned off", says({ part = false, state = { hasTarget = false } }))
    assert.are.equal("Hidden: Unit frames is off", says({ page = false, part = false }))
    assert.are.equal("Hidden: not using magic", says({ state = { style = "melee" }, icon = 1 }))
    assert.are.equal("Showing", says({ state = { style = "melee" } }))
  end)

  it("says when a part hides or fades out of combat, unless it does not follow that", function()
    local idle = { inCombat = false }
    assert.are.equal("Hidden: out of combat", says({ state = idle, outOfCombat = "hide" }))
    assert.are.equal("Faded: out of combat", says({ state = idle, outOfCombat = "fade" }))
    assert.are.equal("Showing", says({ state = idle, outOfCombat = "show" }))
    assert.are.equal("Showing", says({ state = idle, outOfCombat = "hide", fades = false }))
  end)

  it("says nothing of a part with no say in when it shows", function()
    assert.are.equal("", status.of({}, {}, {}))
  end)
end)
