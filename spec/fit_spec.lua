local fakeStore = require("spec/support/fake_store")
local fit = require("src/settings/fit")
local layout = require("src/lib/layout")
local presets = require("src/data/presets")
local savedcooldownbars = require("src/settings/savedcooldownbars")
local settings = require("src/settings/settings")
local templates = require("src/settings/templates")
local windows = require("spec/support/gamewindows")

describe("fit", function()
  it("raises the Major bar over the windows under it, and no higher than leaves the character clear", function()
    -- Of five action bars the middle of the HUD clears the top by 6, and of two it does where it starts.
    assert.are.same({ 406, true }, { fit.major(1041, windows.boxes({ "bars5" }, 1041, 2560)) })
    assert.are.same({ 327.915, true }, { fit.major(1041, windows.boxes({ "bars2", "minimap" }, 1041, 2560)) })
    -- One 4 under the bars where they start is too close, and the HUD goes up to 6 over it.
    assert.are.same({ 330, true }, { fit.major(1041, { { x = -50, y = -152, w = 100, h = 152 } }) })
    -- The chat reaches under the player frame in a narrow window.
    assert.are.same({ 396, true }, { fit.major(1041, windows.boxes({ "chat" }, 1041, 1709)) })
    assert.are.same({ 436.5, false }, { fit.major(1041, windows.boxes({ "tall" }, 1041, 1709)) })
    -- One that hangs from the top reaches past the middle, and the HUD starts clear under it.
    assert.are.same({ 327.915, true }, { fit.major(1041, windows.boxes({ "bars2", "hanging" }, 1041, 1709)) })
  end)

  it("starts at the scale that suits the window's size, or the largest that clears the windows open", function()
    local function scale(width, height, open)
      return fit.scale(height, width, windows.boxes(open, height, width))
    end
    assert.are.equal(105, scale(1920, 1080, {}))
    assert.are.equal(105, scale(1920, 1080, windows.DEFAULT))
    assert.are.equal(70, scale(1536, 864, windows.DEFAULT))
    -- Nothing smaller clears these either, and text under 70% does not read.
    assert.are.equal(70, scale(1366, 768, windows.DEFAULT))
    assert.are.equal(50, scale(400, 300, {}))
  end)

  it("leaves room for all that hangs from the Major bar in every template and style", function()
    -- The room for the bars, for the player frame's side and for the target's, by element.
    local ROOM = { major = 1, rotation = 1, castbar = 1, familiarPoints = 1, combatBuffs = 1, buffs1 = 1 }
    ROOM.player, ROOM.playerDebuffs, ROOM.upkeepBuffs, ROOM.custom2, ROOM.combatMode = 2, 2, 2, 2, 2
    ROOM.target, ROOM.targetDebuffs, ROOM.utility, ROOM.custom1 = 3, 3, 3, 3
    for _, name in ipairs({ "Endgame", "Leveling", "Essentials" }) do
      for _, style in ipairs(savedcooldownbars.STYLES) do
        local store = fakeStore()
        templates.write(store, templates.named(name), 1041, 1710)
        local s = settings.load(store, 1041, 1710)
        local bounds = {}
        for _, bar in ipairs(s.cooldownBarNames()) do
          local b, count = s.cooldownBar(bar), 0
          for _, key in ipairs(b.on and s.barAbilities(bar, style) or {}) do
            count = count + ((presets.NEEDS_STYLE[key] or style) == style and 1 or 0)
          end
          bounds[bar] = layout.grid(count, b.size, b.gap, b.perRow, b.grow, 20).bounds
        end
        local function box(w, h)
          return { x = 0, y = 0, w = w, h = h }
        end
        local wide = bounds.rotation.w
        bounds.player, bounds.target, bounds.combatMode = box(220, 40), box(220, 40), box(24, 49)
        bounds.playerDebuffs, bounds.targetDebuffs = box(220, 43), box(220, 43)
        bounds.upkeepBuffs, bounds.combatBuffs, bounds.buffs1 = box(190, 30), box(100, 32), box(73, 36)
        bounds.resource, bounds.stacks, bounds.castbar = box(wide, 14), box(wide, 23), box(wide, 20)
        bounds.familiarLife, bounds.familiarPoints = box(wide, 10), box(wide, 10)
        local positions = s.positions()
        local at = layout.resolve(positions, s.anchors(), bounds)
        local rooms = fit.around(-positions.major.y)
        for element, side in pairs(ROOM) do
          local r, room = layout.rect(at[element], bounds[element]), rooms[side]
          -- A shorter Rotation draws the frames in over the room of the bars, which is deeper.
          local inside = r.x >= rooms[2].x and r.x + r.w <= rooms[3].x + rooms[3].w
          inside = inside and r.y >= room.y and r.y + r.h <= room.y + room.h
          assert.is_true(r.w == 0 or inside, name .. " " .. style .. " " .. element)
        end
      end
    end
  end)
end)
