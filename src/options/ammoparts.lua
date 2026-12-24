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

-- What the rows of display id, "icon" or "text", read and save by: its fields, and the texts it draws in role(id).
local function access(ctx, id, role)
  local saved = ctx.saved
  local function get(field)
    return saved.ammo()[id][field]
  end
  local source = textrows.source(
    saved.appearance(),
    function(text)
      return get("labels")[text]
    end,
    ctx.saves("setAmmoLabel", id),
    function(text, step)
      return style.ROLES[role(text)] + step
    end,
    id == "icon"
  )
  local set = ctx.saves("setAmmo", id)
  return { get = get, set = set, own = rows.over(get, set), text = textrows.over(source) }
end

local function iconSections(ctx)
  local at = access(ctx, "icon", function(text)
    return ammoicon.ROLES[text]
  end)
  local own, text = at.own, at.text
  -- A row for a text with formats, which field holds. A text drawn beside its icon, or as blocks, has no place, and
  -- blocks no size either.
  local function format(label, id, field, choices, more)
    return text.pick(label, id, choices, function()
      return at.get(field)
    end, function(value)
      at.set(field, value)
    end, more)
  end
  local counts = at.get("stacks") == "number"
  return {
    layout = { own.number("Icon size", "size", savedammo.ICON_SIZE) },
    style = {
      own.number("Icon zoom", "zoom", tileicon.ZOOM, {
        gear = function()
          return { own.number("X offset", "x", tileicon.NUDGE), own.number("Y offset", "y", tileicon.NUDGE) }
        end,
      }),
      tilelook.rows({
        follow = {
          background = { id = "default", label = "Default" },
          border = { id = "default", label = "Inherit (Global)" },
        },
        get = at.get,
        above = function(field)
          return tileicon.default(field, ctx.saved.appearance().hudBorder)
        end,
        set = function(field, value, unsaved)
          at.set(field, value or "default", unsaved)
        end,
      }),
      own.number("Opacity on cooldown", "cooling", savedammo.COOLING),
    },
    text = {
      format("Name text", "name", "name", savedammo.NAMES, { placed = at.get("name") == "on" }),
      own.tick("Abbreviate name", "short"),
      format("Stacks text", "stacks", "stacks", savedammo.STACKS, { placed = counts, styled = counts }),
      text.tick("Duration text", "earned"),
    },
  }
end

local function textSections(ctx)
  local at = access(ctx, "text", function()
    return "body"
  end)
  return {
    layout = { at.own.pick("Text align", "align", savedammo.ALIGNS) },
    text = {
      at.text.more("Name text", "name", { placed = false }),
      at.own.tick("Abbreviate name", "short"),
      at.own.pick("Stacks text", "stacks", STACKS),
    },
  }
end

-- The part for display id, whose sections but for Visibility rowsOf(ctx) gives.
local function part(ctx, id, label, rowsOf)
  local saved = ctx.saved
  local element = "ammo" .. label
  local own = access(ctx, id).own
  local function rule()
    return saved.ammo()[id].rule
  end
  return {
    id = element,
    label = "Ammo " .. label:lower(),
    element = element,
    enable = own.tick("Enable " .. label:lower(), "on"),
    fades = true,
    waits = function(state)
      if state.style ~= "ranged" and state.style ~= "magic" then
        return "no ammo or spell in use"
      end
      return showrules.reason(rule(), state)
    end,
    preview = ammopreview.create,
    sections = function()
      local sections = rowsOf(ctx)
      sections.visibility = rows.rule(rule, function(value)
        ctx.saves("setAmmo", id)("rule", value)
      end)
      return sections
    end,
  }
end

function ammoparts.create(ctx)
  return { part(ctx, "icon", "Icon", iconSections), part(ctx, "text", "Text", textSections) }
end

return ammoparts
