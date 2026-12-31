-- The damage meter: follows the player's fights through src/track/fights, draws the one running or last ended in
-- src/elements/meter's element, saves each boss fight and what a drag of the meter changes, and opens the quick list
-- and the history window that show the fights.
local adapter = require("src/game/adapter")
local draw = require("src/ui/draw")
local fightlist = require("src/hud/fightlist")
local fights = require("src/track/fights")
local historywindow = require("src/hud/historywindow")
local savedfights = require("src/settings/savedfights")
local view = require("src/elements/view")

local damagemeter = {}

-- hud is the layer the meter draws on, over the one its quick list opens on, both at the HUD's scale, and top the one
-- the history window opens on. deps: { saved = src/settings/settings, store = the store fights are saved in, character
-- = whose fights to list, a src/settings/profiles characterKey or nil, placeAll() placing the HUD's elements,
-- refresh() redrawing the HUD }. Returns the functions below, element = the src/elements/meter element and
-- openHistory(id) = src/hud/historywindow's open.
function damagemeter.create(hud, over, top, deps)
  local saved = deps.saved
  -- The character's saved boss fights, empty and saving nothing while the character is nil.
  local character = deps.character
  local log = savedfights.load(deps.store, character)
  local tracker = fights.tracker()
  local reads = { inCombat = false, total = nil, shown = false, open = false, boss = nil, target = nil }
  -- Whether the game's Metrics window shows precise values, read again on the tick after its settings change.
  local precise = false
  local preciseStale = true
  -- Whether the meter followed fights when last drawn, and the appearance version and precise setting it drew from.
  local wasOn = false
  local drawnVersion = nil
  local drawnPrecise = nil
  local element, list, history

  -- Opens the quick list under the meter, or closes it.
  local function toggleList()
    local at = element.layer.xyGlobal
    if list.isOpen() or at == nil then
      list.close()
      return
    end
    local x, y, bounds = draw.px(over, at.x), draw.px(over, at.y), element.bounds
    list.open({ x = x, y = y, w = bounds.w, h = bounds.h }, log.list(), saved.appearance().meterRate)
  end

  -- A drag of the meter's place, as src/elements/meter takes one: how far the place is from where the drag found the
  -- meter, in whole pixels, now and as the drag began, when an edge of the game window can keep the meter from it. The
  -- drag moves the place in the settings as it goes, for all that draws from there, and saves where the meter ends up.
  local move, goneX, goneY, fromX, fromY = {}, 0, 0, 0, 0
  function move.start()
    fromX, fromY = -element.heldX, -element.heldY
    goneX, goneY = fromX, fromY
  end
  function move.by(dx, dy)
    dx, dy = math.floor(dx + 0.5), math.floor(dy + 0.5)
    if dx == goneX and dy == goneY then
      return false
    end
    saved.moveElement("meter", dx - goneX, dy - goneY)
    goneX, goneY = dx, dy
    return true
  end
  function move.finish()
    if goneX ~= fromX or goneY ~= fromY then
      saved.moveElement("meter", element.heldX, element.heldY)
      deps.placeAll()
      saved.saveLayout()
    end
  end
  function move.cancel()
    return move.by(fromX, fromY)
  end

  element = view.meter(hud, {
    fights = toggleList,
    move = move,
    moved = deps.placeAll,
    resized = function(width, rows)
      if width ~= nil then
        saved.setAppearance("meterWidth", width)
        saved.setMatch("meter", false)
      end
      saved.setAppearance("meterRows", rows)
      deps.refresh()
    end,
    setLocked = function(locked)
      saved.setAppearance("meterLocked", locked)
      deps.refresh()
    end,
  })
  history = historywindow.create(top, {
    fights = function()
      return log
    end,
    rate = function()
      return saved.appearance().meterRate
    end,
  })
  list = fightlist.create(over, { pick = history.open, changed = element.setListOpen })

  local s = { element = element, openHistory = history.open }

  -- Lists the fights saved for the character that entered from now on, and starts from no fight unless it is the one
  -- that left.
  function s.setCharacter(entered)
    if entered ~= character then
      tracker, drawnVersion = fights.tracker(), nil
    end
    character = entered
    log = savedfights.load(deps.store, character)
  end

  function s.onLogin()
    preciseStale = true
  end

  -- Takes a changed var by name. TELEMETRY_SETUP is the base var of the Metrics window's settings.
  function s.onVar(name)
    if name == "TELEMETRY_SETUP" then
      preciseStale = true
    end
    tracker.onVar(name)
  end

  -- Whether the meter follows fights: while it is on, and on through a profile without it that is only being tried.
  function s.follows()
    return saved.appearance().meter or wasOn and saved.trying()
  end

  -- Feeds the fight one server tick, saving a boss fight on the tick it ends. The Metrics total and the boss bar are
  -- read only while a fight runs or still waits for its total.
  function s.tick(inCombat)
    if preciseStale then
      preciseStale = false
      precise = adapter.preciseValues()
    end
    reads.inCombat = inCombat
    if inCombat or tracker.wantsTotal() then
      reads.total, reads.shown, reads.open = adapter.metricsDamage()
      reads.boss = adapter.bossName()
    else
      reads.total, reads.shown, reads.open, reads.boss = nil, false, false, nil
    end
    local finished = tracker.onTick(reads, adapter.justUsed)
    -- A fight is saved when a boss bar showed in it and its damage was read.
    if finished ~= nil and finished.boss and finished.damage ~= nil then
      log.add(finished, adapter.clockText())
    end
  end

  -- Redraws the meter when its fight, the appearance or the precise values setting changed, and keeps the target's
  -- name for the next tick. Returns whether its bounds changed.
  function s.update(appearance, target)
    reads.target = target
    -- Turning the meter on starts from no fight, since casts and damage went untracked while it was off.
    if appearance.meter and not wasOn then
      tracker = fights.tracker()
    end
    wasOn = s.follows()
    local changed = tracker.changed()
    local version = saved.appearanceVersion()
    if not changed and version == drawnVersion and precise == drawnPrecise then
      return false
    end
    drawnVersion, drawnPrecise = version, precise
    return element.update(appearance, tracker.model(), precise)
  end

  -- Takes Esc: closes the quick list, or else the history window. Returns whether there was one.
  function s.escape()
    local open = list.isOpen() and list or history.isOpen() and history
    if open then
      open.close()
    end
    return open ~= false
  end

  function s.destroy()
    list.close()
    history.close()
    element.destroy()
  end

  return s
end

return damagemeter
