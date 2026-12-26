-- The Action bars page: how each of the game's own action bars fades until the mouse is over it, all on one part.
local actionbarspreview = require("src/options/actionbarspreview")
local rows = require("src/options/rows")
local savedappearance = require("src/settings/savedappearance")
local style = require("src/settings/style")

local actionbarspage = {}

local UNLOCKED = "Faded bars show in full while the game's interface is unlocked or in its edit mode."

-- When a bar shows at full, with whether it fades and whether the mouse over it brings it back.
local MODES = {
  { id = "always", label = "Always", fade = false },
  { id = "faded", label = "Faded", fade = true, hover = false },
  { id = "mouseover", label = "Mouseover", fade = true, hover = true },
}

-- The MODES id of action bar n, 1 being the main bar, in appearance.
local function modeOf(appearance, n)
  return appearance["fadeBar" .. n] and (appearance["hoverBar" .. n] and "mouseover" or "faded") or "always"
end

-- When each bar shows, beside how see-through each that fades gets, a line to a bar.
local function sections(ctx)
  local saved, hudRows = ctx.saved, ctx.hudRows
  local modes, opacities, anyHovers = {}, {}, false
  for n = 1, savedappearance.ACTION_BARS do
    local name = n == 1 and "Main bar" or "Action bar " .. n
    local mode = modeOf(saved.appearance(), n)
    anyHovers = anyHovers or mode == "mouseover"
    modes[n] = {
      kind = "pick",
      label = name,
      choices = MODES,
      get = function()
        return modeOf(saved.appearance(), n)
      end,
      set = function(id)
        local picked, set = style.find(MODES, id), ctx.saves("setAppearance")
        set("fadeBar" .. n, picked.fade)
        set("hoverBar" .. n, picked.hover ~= false)
      end,
    }
    opacities[n] = rows.when(name, mode ~= "always", {
      hudRows.number(name .. " opacity", "barOpacity" .. n, savedappearance.OPACITY),
    })
  end
  return {
    visibility = {
      modes,
      rows.when("Main bar", anyHovers, { hudRows.tick("Show all bars on mouseover", "hoverAllBars") }),
      { kind = "help", label = UNLOCKED },
    },
    style = opacities,
  }
end

function actionbarspage.create(ctx)
  local part = {
    id = "bars",
    label = "All action bars",
    enable = ctx.hudRows.tick("Enable fading", "fadeBars"),
    preview = actionbarspreview.create,
    sections = function()
      return sections(ctx)
    end,
  }
  return {
    id = "actionbars",
    label = "Action bars",
    switch = ctx.hudRows.tick("Action bars", "fadeBars"),
    tabs = { { id = "actionbars", label = "Action bars", parts = { part } } },
  }
end

return actionbarspage
