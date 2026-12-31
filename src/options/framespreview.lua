-- The previews of the Unit frames page: the player's frame and the target's side by side, the one being set in a ring,
-- the boss's on its own, and the symbols of each combat mode.
local bossmodel = require("src/track/bossmodel")
local frames = require("src/track/frames")
local layout = require("src/lib/layout")
local previewstage = require("src/options/previewstage")
local samplefight = require("src/track/samplefight")
local tooltip = require("src/ui/tooltip")

local framespreview = {}

local GAP = 14
-- Every combat mode as src/track/combatmode gives it, with auto retaliate off in the last.
local MODES = {
  { mode = "auto", multiple = false, retaliates = true },
  { mode = "auto", multiple = true, retaliates = true },
  { mode = "revolution", retaliates = true },
  { mode = "classic", retaliates = true },
  { mode = nil, retaliates = false },
}

-- The names of the elements framespreview.pair makes.
framespreview.PAIR = { "player", "target" }

-- Both frames on layer, for view, src/elements/view. Returns { player, target } and show(ctx), which draws them by the
-- settings of ctx, a src/options/context.
function framespreview.pair(layer, view)
  local both = { view.playerFrame(layer), view.targetFrame(layer) }
  local function show(ctx)
    local appearance = ctx.saved.appearance()
    view.setLook(both, ctx.hudLook())
    both[1].fit(ctx.fitOf("player"))
    both[2].fit(ctx.fitOf("target"))
    both[1].update(frames.player(samplefight.PLAYER, appearance.playerLifepoints, appearance.prayerText))
    both[2].update(frames.target(samplefight.TARGET, appearance.targetLifepoints))
  end
  return both, show
end

function framespreview.create(layer, stage)
  local both, showBoth = framespreview.pair(layer, stage.ctx.view)
  local ring = previewstage.ring(layer)
  return {
    show = function()
      showBoth(stage.ctx)
      previewstage.borders(both, framespreview.PAIR, stage.ctx.saved)
      previewstage.line(both, stage, GAP, true, ring, stage.part.id == "player" and 1 or 2)
    end,
  }
end

-- The boss's frame in the sample fight, narrower where the strip has less room than it takes.
function framespreview.boss(layer, stage)
  local view, saved = stage.ctx.view, stage.ctx.saved
  local frame, model = view.bossFrame(layer, tooltip.NONE), bossmodel.create()
  return {
    show = function()
      frame.setLook(stage.ctx.hudLook())
      frame.fit(stage.ctx.fitOf("boss"))
      frame.update(model.update(samplefight.BOSS, saved.appearance().bossLifepoints, samplefight.BOSS_TIMER))
      local function past()
        previewstage.borders({ frame }, { "boss" }, saved)
        return layout.boxOf(frame).w - stage.w
      end
      local over = past()
      if over > 0 then
        frame.fit(frame.lead.w - over)
        past()
      end
      previewstage.line({ frame }, stage, 0, false)
    end,
  }
end

-- The combat mode's symbols, once for each mode.
function framespreview.modes(layer, stage)
  local shown = {}
  for i in ipairs(MODES) do
    shown[i] = stage.ctx.view.combatMode(layer)
  end
  return {
    show = function()
      for i, symbols in ipairs(shown) do
        symbols.setLook(stage.ctx.hudLook())
        symbols.fit(stage.ctx.fitOf("combatMode"))
        symbols.update(MODES[i], true)
      end
      previewstage.line(shown, stage, 3 * GAP, true)
      stage.say(
        "Auto Revolution on single or multiple targets, Revolution, Classic, Manual with auto retaliate off",
        "Auto, Auto on many, Revolution, Classic, Manual"
      )
    end,
  }
end

return framespreview
