-- The Action bars page: how each of the game's own action bars fades until the mouse is over it.
local actionbarspreview = require("src/options/actionbarspreview")
local rows = require("src/options/rows")
local savedappearance = require("src/settings/savedappearance")
local style = require("src/settings/style")

local actionbarspage = {}

-- When a bar shows at full, with whether it fades and whether the mouse over it brings it back.
local MODES = {
  { id = "always", label = "Always", fade = false },
  { id = "faded", label = "Faded", fade = true, hover = false },
  { id = "mouseover", label = "Mouseover", fade = true, hover = true },
}

-- The part for action bar n, 1 being the main bar.
local function actionBar(ctx, n)
  local saved, hudRows = ctx.saved, ctx.hudRows
  local fade, hover = "fadeBar" .. n, "hoverBar" .. n

  local function mode()
    local appearance = saved.appearance()
    return appearance[fade] and (appearance[hover] and "mouseover" or "faded") or "always"
  end

  return {
    id = "bar" .. n,
    label = n == 1 and "Main bar" or "Action bar " .. n,
    group = "action bars",
    enable = hudRows.tick("Enable fading", "fadeBars"),
    preview = actionbarspreview.create,
    sections = function()
      return {
        visibility = {
          {
            kind = "pick",
            label = "Visibility",
            choices = MODES,
            get = mode,
            set = function(id)
              local picked, set = style.find(MODES, id), ctx.saves("setAppearance")
              set(fade, picked.fade)
              set(hover, picked.hover ~= false)
            end,
          },
          rows.when("Visibility", mode() ~= "always", {
            hudRows.number("Faded opacity", "barOpacity" .. n, savedappearance.OPACITY),
          }),
          rows.when("Visibility", mode() == "mouseover", {
            hudRows.tick("Show all bars on mouseover", "hoverAllBars"),
          }),
        },
      }
    end,
  }
end

function actionbarspage.create(ctx)
  local parts = {}
  for n = 1, savedappearance.ACTION_BARS do
    parts[n] = actionBar(ctx, n)
  end
  return {
    id = "actionbars",
    label = "Action bars",
    switch = ctx.hudRows.tick("Action bars", "fadeBars"),
    tabs = { { id = "actionbars", label = "Action bars", parts = parts } },
  }
end

return actionbarspage
