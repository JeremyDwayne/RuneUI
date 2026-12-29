-- The game's boss kill timer, the window that counts how long a boss in an instance has been fought: read gives the
-- time it shows, in the colour it shows it in, for RuneUI's boss frame, and hold keeps the window out of sight while
-- that frame stands in for it.
local bossparts = require("src/game/bossparts")
local interfaces = require("src/game/interfaces")
local transparency = require("src/game/transparency")
local util = require("src/lib/util")

local bosstimer = {}

local TIMER = bossparts.TIMER

-- What the timer shows as { text, rgb }, or nil while the game shows none: the time, the text for a new best time, or
-- both. rgb is the colour the game has it in now. It turns the time from white through orange to red as that gets to
-- the player's best, and has the text for a new best in white, which both take while that shows.
function bosstimer.read()
  if TIMER == nil then
    return nil
  end
  local time, timeLabel = interfaces.shownText(TIMER.id, TIMER.time)
  local record, recordLabel = interfaces.shownText(TIMER.id, TIMER.record)
  local label = recordLabel or timeLabel
  if label == nil then
    return nil
  end
  return { text = table.concat({ time or record, time and record }, " "), rgb = interfaces.read(label, "rgb") }
end

-- Whether the window stays as it is: while the game has it closed, and while it shows the button that brings the time
-- up, which the player needs in sight.
function bosstimer.stays()
  local root = TIMER and interfaces.component(TIMER.id, TIMER.root)
  return root ~= nil and (not interfaces.isOpen(root) or interfaces.shown(TIMER.id, TIMER.showTime) ~= nil)
end

-- What holds the timer's window out of sight, still counting, as src/game/transparency gives it, or nil when the
-- client lacks a name it needs.
function bosstimer.hold()
  return TIMER
    and transparency.hold({
      id = TIMER.id,
      last = TIMER.last,
      watched = { { TIMER.root }, { TIMER.background, 0, 0 } },
      hides = function(staticID)
        return util.indexOf(TIMER.hides, staticID) ~= nil
      end,
      tips = { 0, TIMER.last },
    })
end

return bosstimer
