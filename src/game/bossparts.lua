-- Where the game's boss bar keeps what src/game/bossbar reads and hides: its health bar, the extra bars, text and
-- second health bar under it, the icons that say what the boss is doing, and the overlays a few bosses have. Then the
-- same of its kill timer, for src/game/bosstimer. Unlike src/game/interfaces, a name the client lacks stops nothing:
-- what needs it is left out.
local id = require("src/data/gameids")
local ids = require("src/data/ids")

local bossparts = {}

-- What build(at) returns with id set to that of the interface called name, or nil when the client lacks a name it
-- uses. at(part) gives the static id of the interface's component called part.
local function within(name, build)
  local found, part = pcall(build, function(component)
    return id.Component[name .. "__" .. component] & 0xFFFF
  end)
  if not found or id.Interface[name] == nil then
    return nil
  end
  part.id = id.Interface[name]
  return part
end

-- A health bar:
-- - fill, which the game tints, underlay, the colour behind it, hidden unless the boss has one, and name
-- - marks, its first and last phase mark, on markLayer, which is as wide as the bar
-- - faded, the statics the game fades in with the bar, plate, those of them that the name is on, and trail, the red it
--   shows after damage, see-through the rest of the time
-- - root, which reads opaque once the client loads the interface again, and last, the interface's highest static
local function healthBar(at, last)
  local fill = at("PROGRESS_BAR_FILL")
  return {
    fill = fill,
    underlay = at("PROGRESS_BAR_FILL_UNDERLAY"),
    name = at("ACTIVITY_NAME_TEXT"),
    marks = { at("MARKER1"), at("MARKER5") },
    markLayer = at("PROGRESS_MARKERS"),
    trail = at("PROGRESS_BAR_RED"),
    faded = {
      fill,
      at("PROGRESS_BAR_FILL_UNDERLAY"),
      at("PROGRESS_BAR_END"),
      at("PROG_BG_LEFT"),
      at("PROG_BG_MID"),
      at("PROG_BG_RIGHT"),
      at("PROGRESS_DIAMOND_LEFT"),
      at("PROGRESS_DIAMOND_RIGHT"),
      at("ACTIVITY_BACKING_LEFT"),
      at("ACTIVITY_BACKING_TILE"),
      at("ACTIVITY_BACKING_RIGHT"),
      at("ACTIVITY_NAME_TEXT"),
      at("TOOLTIP_PROGRESS_AMOUNT"),
    },
    plate = {
      at("ACTIVITY_BACKING_LEFT"),
      at("ACTIVITY_BACKING_TILE"),
      at("ACTIVITY_BACKING_RIGHT"),
      at("ACTIVITY_NAME_TEXT"),
    },
    root = at("CONTAINER"),
    last = last,
  }
end

-- The boss's health bar, and that of a second boss in the same fight.
bossparts.MAIN = within("ACTIVITY_PROGRESS_BAR", function(at)
  return healthBar(at, at("PROGRESS_BAR_FILL_RED"))
end)
bossparts.SECOND = within("ACTIVITY_PROGRESS_BAR_EXTENSION", function(at)
  return healthBar(at, at("PROGRESS_BAR_2_TEXT"))
end)

-- What the four bosses with an overlay of their own show on it. root shows while the overlay does.
local TELOS = within("GWD2_SOLO_ANIMABAR", function(at)
  return {
    root = at("CONTAINER"),
    phase = at("PHASE_TEXT"),
    enrage = at("ENRAGE_TEXT"),
    fill = at("FILL_BAR"),
    last = at("ENRAGE_TEXT"),
  }
end)
local SOLAK = within("NATURE_BOSS_HEALTHBAR_SECOND_BAR", function(at)
  return {
    root = at("CONTAINER"),
    fill = at("HEALTH_BAR"),
    tint = at("HEALTH_BAR_FILL"),
    text = at("TOOLTIP_HEALTHAMOUNT"),
    last = at("TOOLTIP_HEALTHAMOUNT"),
  }
end)
local DURZAG = within("RAID1_BEASTMASTER_BUFFBAR", function(at)
  return {
    root = at("RAID1_BEASTMASTER_PARENT"),
    icons = {
      { icon = at("RAID1_BEASTMASTER_DISTANCE"), text = at("RAID1_BEASTMASTER_DISTANCE_TEXT") },
      { icon = at("RAID1_BEASTMASTER_ATTACKSPEED") },
      { icon = at("RAID1_BEASTMASTER_PET1_DEAD") },
      { icon = at("RAID1_BEASTMASTER_PET2_DEAD") },
    },
    last = at("RAID1_BEASTMASTER_DISTANCE_TEXT"),
  }
end)
local YAKAMARU = within("RAID1_WATERBOSS_BUFFBAR", function(at)
  return {
    root = at("RAID1_WATERBOSS_PARENT"),
    icons = {
      { icon = at("RAID1_WATERBOSS_POISONED") },
      { icon = at("RAID1_WATERBOSS_POOL1") },
      { icon = at("RAID1_WATERBOSS_POOL2") },
      { icon = at("RAID1_WATERBOSS_POOL3") },
      { icon = at("RAID1_WATERBOSS_POOL4") },
    },
    last = at("RAID1_WATERBOSS_POISONED"),
  }
end)
bossparts.OVERLAYS = ids.list(TELOS, SOLAK, DURZAG, YAKAMARU)

-- One of the boxes of text beside the bar, such as "Phase: 2" and "Enrage: 300%", or bars under it, such as Vorkath's
-- power, called name.
local function box(name)
  return within("ACTIVITY_PROGRESS_BAR_EXTENSION", function(at)
    return { text = at(name .. "_TEXT") }
  end)
end
local function extraBar(name, var)
  return within("ACTIVITY_PROGRESS_BAR_EXTENSION", function(at)
    return {
      root = at(name .. "_CONTENT_LAYER"),
      text = at(name .. "_TEXT"),
      tint = at(name .. "_FILL_RECT"),
      value = var .. "_VALUE",
      max = var .. "_MAX",
    }
  end)
end

-- The two texts the game shows in boxes of their own, each where it may be, as { id, text }: the phase, or for some
-- bosses the wave or the edicts active, and the enrage, or the mode or the size of the team.
bossparts.PHASE = ids.list(box("INFO_BOX_1"), TELOS and { id = TELOS.id, text = TELOS.phase })
bossparts.ENRAGE = ids.list(box("INFO_BOX_2"), TELOS and { id = TELOS.id, text = TELOS.enrage })

-- The bars under the health. root shows while the bar does, and text, nil for none, is its label. value and max are the
-- vars it fills by, or fill the component as wide as it is full, up to whole. tint has its colour, shaded when the game
-- draws that as dark as it does a health bar's, and rgb is about that of the one with a picture of its own.
bossparts.BARS = ids.list(
  extraBar("PROGRESS_BAR", "ACTIVITY_PROGRESS_BAR_EXTENSION_PROGRESS_BAR"),
  extraBar("PROGRESS_BAR_2", "ACTIVITY_PROGRESS_BAR_EXTENSION_PROGRESS_BAR_2"),
  TELOS and { id = TELOS.id, root = TELOS.root, fill = TELOS.fill, whole = 160, rgb = 0x2f6f9e },
  SOLAK
    and {
      id = SOLAK.id,
      root = SOLAK.root,
      text = SOLAK.text,
      fill = SOLAK.fill,
      whole = 350,
      tint = SOLAK.tint,
      shaded = true,
    }
)

-- The row of icons, laid out as src/game/interfaces BUFF_BARS are.
bossparts.ICON_BAR = within("ACTIVITY_BUFF_BAR", function(at)
  local last = at("BUFF_10")
  return { first = at("BUFF_1"), last = last, lastStatic = last }
end)

-- The icons on overlays, each hidden until what it says is so, as { id, icon, text }, text nil for none.
bossparts.ICONS = {}
for _, overlay in ipairs(ids.list(DURZAG, YAKAMARU)) do
  for _, icon in ipairs(overlay.icons) do
    icon.id = overlay.id
    bossparts.ICONS[#bossparts.ICONS + 1] = icon
  end
end

-- The kill timer's window, all of it on root and up to static last, with background, what its frame is drawn on:
-- - time, the text that counts, and record, the text the game shows for a new best time
-- - showTime, the button that can stand in the time's place until the player presses it
-- - hides, what does not go out of sight by its alpha alone: the icon, which could still be pressed, and the 3D model
--   behind record
bossparts.TIMER = within("TIMED_KILL", function(at)
  return {
    root = at("CONTAINER_LAYER"),
    time = at("TIME_TEXT"),
    record = at("NEW_RECORD"),
    showTime = at("POSITIVE_BUTTON_LAYER"),
    background = at("BESPOKE_WINDOW_BACKGROUND"),
    hides = { at("ICON_BUTTON_LAYER"), at("NEW_RECORD_MODEL") },
    last = at("BESPOKE_WINDOW_BORDER"),
  }
end)

return bossparts
