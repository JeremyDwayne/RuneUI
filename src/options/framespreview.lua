-- The preview of the Unit frames page: the player's frame and the target's side by side, the one being set in a ring.
local frames = require("src/track/frames")
local previewstage = require("src/options/previewstage")
local samplefight = require("src/track/samplefight")

local framespreview = {}

local GAP = 14

-- Both frames on layer, for view, src/elements/view. Returns { player, target } and show(ctx), which draws them by the
-- settings of ctx, a src/options/context.
function framespreview.pair(layer, view)
  local both = { view.playerFrame(layer), view.targetFrame(layer) }
  local function show(ctx)
    local appearance = ctx.saved.appearance()
    view.setLook(both, ctx.hudLook())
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
      previewstage.line(both, stage, GAP, true, ring, stage.part.id == "player" and 1 or 2)
    end,
  }
end

return framespreview
