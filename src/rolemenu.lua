-- The Set role entry in the game's right click menu over a party member, which opens src/rolepicker. Anyone in the
-- group gets it, as tags show only to the player who sets them. The client builds the menu again on every rendered
-- frame the mouse rests on something, so entry runs for each of the game's entries and ready once they are all in,
-- and neither allocates for a member seen before.
local rolemenu = {}

-- deps: { row(e) = the name of the member whose Set team entry an Event.MiniMenuEntryAdded payload carries, or nil,
-- hovered() = the name of the member whose party cell the mouse is over, or nil, pick(name) opening the picker, add(e,
-- text, action, arg) = src/adapter's addMenuEntry }. Returns { entry(e), ready(e) }: entry puts Set role under Set team
-- where the game gives the row one, and ready puts it at the bottom of the menu over any other cell.
function rolemenu.create(deps)
  local labels = {}
  -- Whether the menu being built has its entry.
  local added = false
  local menu = {}

  local function add(e, name)
    local label = labels[name]
    if label == nil then
      label = "Set role " .. name
      labels[name] = label
    end
    deps.add(e, label, deps.pick, name)
  end

  function menu.entry(e)
    local name = deps.row(e)
    if name ~= nil then
      add(e, name)
      added = true
    end
  end

  function menu.ready(e)
    local name = not added and deps.hovered() or nil
    added = false
    if name ~= nil then
      add(e, name)
    end
  end

  return menu
end

return rolemenu
