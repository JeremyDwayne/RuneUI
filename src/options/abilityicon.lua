-- Changing one ability's icon on the Cooldown manager: its picture in the src/options/iconeditor popup, its
-- background in the colour popup, and the right click menu's entries over its tile.
local colourpicker = require("src/options/colourpicker")
local iconeditor = require("src/options/iconeditor")
local ids = require("src/data/ids")
local savedgroups = require("src/settings/savedgroups")
local style = require("src/settings/style")

local abilityicon = {}

abilityicon.W = iconeditor.W
-- What an icon's background can be: its bar's, a named colour or a picked one.
local BACKGROUNDS = {
  { id = "bar", label = "Bar default" },
  { id = "white", label = "White", rgb = 0xffffff },
  table.unpack(style.COLOURS),
}

-- The icon editor at x, y on page, for bar, src/options/cooldownpage's chosen bar. mark() runs as an icon starts or
-- stops being changed. Returns the functions below, with isOpen, close, redraw, follow and destroy of the icon
-- editor.
function abilityicon.create(page, x, y, bar, mark)
  local saved, popup = bar.saved, bar.popup
  local editor = iconeditor.create(page, x, y, {
    art = function(key)
      return saved.tileIcon(key)
    end,
    set = function(...)
      saved.setTileIcon(...)
      bar.changed()
    end,
    reset = function(key)
      saved.resetTileIcon(key)
      bar.changed()
    end,
    find = function(query)
      return bar.findIcons(query), bar.readingItems()
    end,
    reading = bar.readingItems,
    closed = mark,
  })
  local icons = {
    isOpen = editor.isOpen,
    close = editor.close,
    redraw = editor.redraw,
    follow = editor.follow,
    destroy = editor.destroy,
  }

  -- The background the bar gives its icons.
  local function barBackground()
    return savedgroups.tileRgb(bar.group(), saved.tileColours(), "background")
  end

  -- The background a tile model's icon shows on: its own, or else the bar's.
  function icons.background(model)
    local art = saved.tileIcon(model.key)
    return art and art.background or barBackground()
  end

  -- A tile model's icon as the player changed it, or its initials, for draw.iconOrInitials.
  function icons.shown(model)
    local art = saved.tileIcon(model.key)
    return { icon = art and art.icon or model.icon, initials = model.initials }
  end

  -- The colour popup's setting for the background of the ability colouredKey.
  local colouredKey = nil
  local background = {
    choices = BACKGROUNDS,
    get = function()
      local art = saved.tileIcon(colouredKey)
      local rgb = art and art.background
      for _, choice in ipairs(BACKGROUNDS) do
        if choice.rgb == rgb then
          return choice.id
        end
      end
      return rgb
    end,
    rgbOf = function(value)
      local choice = style.find(BACKGROUNDS, value)
      return choice == nil and value or choice.rgb or barBackground()
    end,
    set = function(value, unsaved)
      local choice = style.find(BACKGROUNDS, value)
      if saved.setTileBackground(colouredKey, choice == nil and value or choice.rgb, unsaved) then
        bar.changed()
      end
    end,
  }

  -- Whether the icon of the ability key is being changed.
  function icons.editing(key)
    return editor.shows(key) or key == colouredKey and popup.shows(background)
  end

  -- Opens the icon editor on the ability key.
  function icons.open(key)
    bar.closePopups()
    local model = bar.tiles({ key })[1]
    editor.open({
      key = key,
      name = model.name or key,
      icon = model.icon,
      size = bar.group().size,
      rgb = icons.background(model),
    })
    mark()
  end

  local function openBackground(t)
    bar.closePopups()
    colouredKey = t.key
    popup.openBeside(t.x + colourpicker.W, t.y, t.y + t.size, background)
    mark()
  end

  local function remove(key)
    saved.remove(bar.state.bar, bar.listId(), key)
    bar.closePopups()
    bar.changed()
  end

  local function switchEssence(key)
    saved.setFromEssence(key, not saved.fromEssence(key))
    bar.changed()
  end

  -- Each ability's Remove entry by key, as the client builds the menu every frame.
  local removeLabels = {}

  -- Adds the right click menu's entries for the ability on tile t to e through add(e, text, action, arg).
  function icons.menuEntries(e, add, t)
    if removeLabels[t.key] == nil then
      removeLabels[t.key] = "Remove " .. (bar.tiles({ t.key })[1].name or t.key)
    end
    add(e, "Change icon", icons.open, t.key)
    add(e, "Background colour", openBackground, t)
    add(e, removeLabels[t.key], remove, t.key)
    if ids.isWeapon(t.key) then
      local use = saved.fromEssence(t.key) and "Use from equipped weapon" or "Use from Essence of Finality"
      add(e, use, switchEssence, t.key)
    end
  end

  return icons
end

return abilityicon
