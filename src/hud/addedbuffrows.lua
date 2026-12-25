-- The buff rows the player added, on the HUD: one src/elements/buffrow element for each saved row that holds a buff or
-- debuff, made as it gets its first and destroyed as it loses its last or is deleted, showing which of them run, as
-- icons or bars. The elements sit in the HUD's element table under the rows' names, so view.arrange and edit mode place
-- them like any other.
local savedbuffrows = require("src/settings/savedbuffrows")
local view = require("src/elements/view")

local addedbuffrows = {}

local NONE = {}

-- deps: { elements = the HUD's elements by name, saved = src/settings/settings, create(name, record) returning a new
-- src/elements/buffrow in the current look for the src/settings/savedbuffrows record }. Returns { update, hovered,
-- step }.
function addedbuffrows.create(deps)
  local elements, saved = deps.elements, deps.saved
  -- The names of the rows shown, and the version of the saved rows they were matched to.
  local names, matched = {}, nil
  -- Each row's models, the entry each came from and the borders of its debuffs by kind, by the row's name, reused.
  local models, entries, borders = {}, {}, {}

  -- Makes the elements match the saved rows that hold buffs. Returns whether one came, went or changed its bounds.
  local function match()
    if matched == saved.addedBuffRowsVersion() then
      return false
    end
    matched = saved.addedBuffRowsVersion()
    local wanted = {}
    for _, name in ipairs(saved.addedBuffRowNames()) do
      if #saved.addedBuffRow(name).sprites > 0 then
        wanted[#wanted + 1] = name
      end
    end
    local moved = view.match(elements, names, wanted, function(name)
      models[name], entries[name], borders[name] = {}, {}, {}
      return deps.create(name, saved.addedBuffRow(name))
    end)
    names = wanted
    for _, name in ipairs(names) do
      moved = elements[name].configure(saved.addedBuffRow(name)) or moved
    end
    return moved
  end

  -- The model of entry, one of a saved row's, from the find functions rows.update takes, or nil. shown is the row's
  -- src/settings/timerbars SHOWN id.
  local function modelOf(find, entry, shown)
    if not find.shows(entry) then
      return nil
    end
    local kind, sprite = savedbuffrows.debuffOf(entry)
    if kind ~= nil then
      return find[kind](sprite)
    end
    local model = find[type(entry) == "string" and "ability" or "buff"](entry)
    if saved.keepsUp(entry) then
      if model == nil and shown ~= "active" then
        model = find.missing(entry)
      end
      if model ~= nil then
        model.kept = true
      end
    end
    if shown == "missing" and model ~= nil and not model.missing then
      return nil
    end
    return model
  end

  local rows = {}

  -- Redraws every row from find's functions, each giving a src/track/bufftimes model, or nil for one not running:
  --
  -- - buff(sprite) one on the game's buff bar, and ability(key) an ability's.
  -- - player(sprite) a debuff on you, and target(sprite) one on your target.
  -- - missing(entry) the tile of a kept up buff that is not running.
  --
  -- find.shows(entry) says whether the weapon worn shows entry. A row shows nothing while it is turned off, or while
  -- on, whether every buff row is, is false. Returns whether a row's bounds changed.
  function rows.update(find, on)
    local moved = match()
    for _, name in ipairs(names) do
      local list, from = models[name], entries[name]
      for i = #list, 1, -1 do
        list[i], from[i] = nil, nil
      end
      local record, element = saved.addedBuffRow(name), elements[name]
      element.inUse = on and record.on
      for _, entry in ipairs(element.inUse and record.sprites or NONE) do
        local model = modelOf(find, entry, record.timers.shown)
        if model then
          list[#list + 1] = model
          from[#list] = entry
        end
      end
      local edges = borders[name]
      edges.player, edges.target = saved.rowTile(name, "border", "player"), saved.rowTile(name, "border", "target")
      moved = element.update(list, record.timers, from, edges) or moved
    end
    return moved
  end

  -- The name of the row whose icon or bar the mouse is over while its tooltip shows, the entry, a sprite or key, that
  -- icon shows, and its model, or nil.
  function rows.hovered()
    for _, name in ipairs(names) do
      local model, i = elements[name].hovered()
      if model ~= nil then
        return name, entries[name][i], model
      end
    end
  end

  -- Drains every row's timer bars, since seconds after the server tick, and plays flashes on by seconds.
  function rows.step(since, seconds)
    for _, name in ipairs(names) do
      elements[name].step(since, seconds)
    end
  end

  return rows
end

return addedbuffrows
