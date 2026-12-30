-- Hides and restores the game's own interfaces: the target panel, boss bar and timer, buff bars and cast bar while
-- RuneUI replaces them, the action bars faded through src/game/actionbars, the ribbon through src/game/gameribbon,
-- every window frame coloured through src/game/windowskin, the group window through src/game/groupwindow, and what the
-- player filters out of the ability books through src/game/bookfilter. The client rebuilds parts of each between server
-- ticks, so onFrame reads a few watched components each rendered frame and writes them back, and reads nothing while no
-- interface is held. Every change has a restore path: apply with the option off, or restore on shutdown.
local actionbars = require("src/game/actionbars")
local bookfilter = require("src/game/bookfilter")
local bossbar = require("src/game/bossbar")
local bosstimer = require("src/game/bosstimer")
local buffbars = require("src/game/buffbars")
local gameribbon = require("src/game/gameribbon")
local groupwindow = require("src/game/groupwindow")
local hovertips = require("src/game/hovertips")
local interfaces = require("src/game/interfaces")
local transparency = require("src/game/transparency")
local windowskin = require("src/game/windowskin")

local gameui = {}

-- The target panel, held transparent because hidden stops it filling its debuff slots, which src/game/adapter's
-- targetReads falls back to. It rebuilds its frame sprites opaque between server ticks. A visible name label
-- means the panel reloaded, and a visible background means its frame was rebuilt.
local targetPanel = transparency.hold({
  id = interfaces.TARGET_PANEL,
  last = interfaces.TARGET_LAST_STATIC,
  watched = { { interfaces.TARGET_WHOLE }, { interfaces.TARGET_NAME }, { interfaces.TARGET_BACKGROUND, 0, 0 } },
  -- Every part of it, since one with a tooltip can take the mouse without the panel's root seeing it.
  tips = { 0, interfaces.TARGET_LAST_STATIC },
})

-- The game's cast bar, held transparent so the client's own showing and hiding of it is left alone and
-- restoring never shows a bar the client hid. A visible root or time label means the client rebuilt it. The
-- client fades the glow of the bar's moving spark in from opaque each tick, so the glow takes hidden.
local castBar = transparency.hold({
  id = interfaces.CAST_BAR,
  last = interfaces.CAST_BAR_LAST_STATIC,
  watched = { { 0 }, { interfaces.CAST_BAR_DURATION } },
  hides = function(staticID, category)
    return staticID == interfaces.CAST_BAR_GLOW and category == nil
  end,
})

-- The interfaces RuneUI stands in for, by the name src/data/modules gives each.
local HELD = {
  targetPanel = targetPanel,
  bossBar = bossbar.hold(),
  bossTimer = bosstimer.hold(),
  buffs = buffbars.hold(interfaces.BUFF_BARS.buffs),
  debuffs = buffbars.hold(interfaces.BUFF_BARS.debuffs),
  castBar = castBar,
}

-- Whether each window RuneUI holds with its frame is held now, by the frame's name in src/data/windowframes.
local heldFrames = {}

-- Hides each interface that hides holds, for hidden true, or shows each that it does not, for false.
local function holdWhere(hides, hidden)
  for name, held in pairs(HELD) do
    if (hides[name] or false) == hidden then
      held.hide(hidden)
    end
  end
end

-- Runs each server tick with the appearance settings and hides, a src/data/modules hides result saying which game
-- interfaces RuneUI stands in for, hiding or showing each, the windows with a style of their own as
-- src/settings/savedwindows gives them, the worn weapon's combat style, which can colour the windows, and whether the
-- player can move the game's windows.
function gameui.apply(appearance, windowStyles, hides, equippedStyle, unlocked)
  hovertips.set(appearance.hideTooltips)
  targetPanel.leave(not hides.targetLock and interfaces.TARGET_LOCK or nil)
  -- The timer's frame is part of what is held, so its skin comes off before the hold and goes on after it, for the hold
  -- to put back the alphas the game gave it.
  holdWhere(hides, false)
  actionbars.fade(appearance, unlocked)
  gameribbon.fade(appearance, unlocked)
  heldFrames.GROUP_LIST_WINDOW, heldFrames.BOSS_TIMER_WINDOW = groupwindow.isHeld(), hides.bossTimer == true
  windowskin.apply(appearance, windowStyles, equippedStyle, heldFrames)
  holdWhere(hides, true)
end

-- Watches the held buff bars, the boss bar's icons among them, for a slot filling. Runs on whatever the client can fill
-- one after: each server tick and var change, and through pressed.
function gameui.watch()
  HELD.buffs.watch()
  HELD.debuffs.watch()
  HELD.bossBar.watch()
end

-- Runs on each key press and click, which can use an ability or open one of the books.
function gameui.pressed()
  gameui.watch()
  bookfilter.watch()
end

-- Whether a held buff bar has filled a slot since the last call.
function gameui.filled()
  local buffs, debuffs = HELD.buffs.filled(), HELD.debuffs.filled()
  return buffs or debuffs
end

-- Runs on every rendered frame, with its Event.Draw payload, putting back whatever the client rebuilt on a held
-- interface.
function gameui.onFrame(e)
  for _, held in pairs(HELD) do
    held.keep(e.timeDeltaSecs)
  end
  groupwindow.keep()
  actionbars.keepFaded()
  gameribbon.keep()
  windowskin.onFrame()
  bookfilter.keep()
end

-- Puts every game interface back as the client drew it, on shutdown.
function gameui.restore()
  local steps = {
    groupwindow.restore,
    actionbars.restore,
    gameribbon.restore,
    windowskin.restore,
    bookfilter.restore,
  }
  for _, held in pairs(HELD) do
    steps[#steps + 1] = function()
      held.hide(false)
    end
  end
  interfaces.runAll(steps)
end

return gameui
