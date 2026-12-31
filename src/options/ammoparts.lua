-- The Ammo tab of the Cooldown manager: the ammo or spell in use as an icon and as a line of text, each placed on its
-- own.
local ammoicon = require("src/elements/ammoicon")
local ammopreview = require("src/options/ammopreview")
local rows = require("src/options/rows")
local savedammo = require("src/settings/savedammo")
local showrules = require("src/track/showrules")
local style = require("src/settings/style")
local textrows = require("src/options/textrows")
local tileicon = require("src/settings/tileicon")
local tilelook = require("src/options/tilelook")

local ammoparts = {}

local STACKS = { { id = "off", label = "Off" }, table.unpack(savedammo.STACKS) }

-- One display's settings, id being "icon" or "text": get(field) and set(field, value), with makers of rows for its
-- fields, own, and for its texts, text. role(id) is the src/settings/style role a text draws in.
local function access(ctx, id, role)
  local saved = ctx.saved
  local function get(field)
    return saved.ammo()[id][field]
  end
  local set = ctx.saves("setAmmo", id)
  local text = textrows.over({
    appearance = saved.appearance(),
    get = function(label)
      return get("labels")[label]
    end,
    set = ctx.saves("setAmmoLabel", id),
    points = function(label, step)
      return style.ROLES[role(label)] + step
    end,
    onIcon = id == "icon",
  })
  return { get = get, set = set, own = rows.over(get, set), text = text }
end

local function iconSections(ctx)
  local display = access(ctx, "icon", function(text)
    return ammoicon.ROLES[text]
  end)
  local own, text = display.own, display.text
  -- A row for a text with formats, which field holds. A text drawn beside its icon, or as blocks, has no place, and
  -- blocks no size either.
  local function format(label, id, field, choices, options)
    return text.pick(label, id, choices, function()
      return display.get(field)
    end, function(value)
      display.set(field, value)
    end, options)
  end
  local counts = display.get("stacks") == "number"
  return {
    layout = {
      rows.match(ctx, "ammoIcon"),
      rows.fitted(ctx, "ammoIcon", own.number("Icon size", "size", savedammo.ICON_SIZE)),
    },
    style = {
      own.number("Icon zoom", "zoom", tileicon.ZOOM, {
        gear = function()
          return { own.number("X offset", "x", tileicon.NUDGE), own.number("Y offset", "y", tileicon.NUDGE) }
        end,
      }),
      tilelook.rows({
        hud = ctx.saved.appearance().hudBorder,
        follow = {
          background = { id = "default", label = "Default" },
          border = rows.INHERIT_GLOBAL,
        },
        get = display.get,
        above = function(field)
          return tileicon.default(field, ctx.saved.appearance().hudBorder)
        end,
        set = display.set,
        unset = "default",
      }),
      own.number("Opacity on cooldown", "cooling", savedammo.COOLING),
    },
    text = {
      format("Name text", "name", "name", savedammo.NAMES, { placed = display.get("name") == "on" }),
      own.tick("Abbreviate name", "short"),
      format("Stacks text", "stacks", "stacks", savedammo.STACKS, { placed = counts, styled = counts }),
      text.tick("Duration text", "earned"),
    },
  }
end

local function textSections(ctx)
  local display = access(ctx, "text", function()
    return "body"
  end)
  return {
    layout = { display.own.pick("Text align", "align", savedammo.ALIGNS) },
    text = {
      display.text.alwaysShown("Name text", "name", { placed = false }),
      display.own.tick("Abbreviate name", "short"),
      display.own.pick("Stacks text", "stacks", STACKS),
    },
  }
end

-- What gives the sections of each display but Visibility, by its id.
local SECTIONS = { icon = iconSections, text = textSections }

-- The part for a src/settings/savedammo ELEMENTS display.
local function part(ctx, def)
  local display, name = access(ctx, def.id), def.label:lower()
  local function rule()
    return display.get("rule")
  end
  return {
    id = def.element,
    label = "Ammo " .. name,
    element = def.element,
    enable = display.own.tick("Enable " .. name, "on"),
    fades = true,
    waits = function(state)
      if state.style ~= "ranged" and state.style ~= "magic" then
        return "no ammo or spell in use"
      end
      return showrules.reason(rule(), state)
    end,
    preview = ammopreview.create,
    sections = function()
      local sections = SECTIONS[def.id](ctx)
      sections.visibility = rows.rule(rule, function(value)
        display.set("rule", value)
      end)
      return sections
    end,
  }
end

function ammoparts.create(ctx)
  local parts = {}
  for i, def in ipairs(savedammo.ELEMENTS) do
    parts[i] = part(ctx, def)
  end
  return parts
end

return ammoparts
