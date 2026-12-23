-- The src/ui/form rows that edit a src/track/showrules rule, which the Cooldown manager, its Ammo entry and the
-- Resource bars page share: a dropdown for when it shows, a check box for each combat style and a dropdown for the
-- hands the weapon takes.
local form = require("src/ui/form")
local showrules = require("src/track/showrules")

local ruleform = {}

-- The showrules.SHOWS a setting beside a tick box offers, whose box stands for Never.
ruleform.SHOWS = {}
for _, show in ipairs(showrules.SHOWS) do
  if show.id ~= "never" then
    ruleform.SHOWS[#ruleform.SHOWS + 1] = show
  end
end

-- The rows for the rule get() gives, set(rule) saving another. title labels the first row, which offers shows, all of
-- showrules.SHOWS or ruleform.SHOWS.
function ruleform.rows(title, shows, get, set)
  local field = form.fields(function(name)
    return get()[name]
  end, function(name, value)
    set(showrules.with(get(), name, value))
  end)
  local rows = { field("dropdown", title, "show", { choices = shows }) }
  for _, style in ipairs(showrules.STYLES) do
    rows[#rows + 1] = field("check", showrules.STYLE_LABELS[style], nil, {
      get = function()
        return showrules.hasStyle(get(), style)
      end,
      set = function(ticked)
        set(showrules.withStyle(get(), style, ticked))
      end,
    })
  end
  rows[#rows + 1] = field("dropdown", "Hands", "hands", { choices = showrules.HANDS })
  return rows
end

return ruleform
