-- Every entry RuneUI adds to the game's right click menu. Picking one runs RuneUI's own code and sends the game
-- nothing:
--   Set role, over a group member
--   Hide nameplate and Show nameplate, over an NPC or player
--   Hide, over a buff or debuff on the HUD while Shift shows its tooltip
--   Edit mode and the ribbon's switches, over the minimap button
--   RuneUI's own filter and Choose prayers, over the prayer window's filter button
--
-- The client builds the menu again on every frame the mouse rests on something, so an entry seen before allocates
-- nothing. Each part below returns entry, which takes each of the game's entries as it is added, ready, which adds to
-- the menu once they are all in, or both.
local buffrows = require("src/data/buffrows")

local menus = {}

-- The most names one menu gets a nameplate entry for, so a crowd under the mouse cannot fill it.
menus.MAX_NAMES = 5

-- Each entry's text by its first words and the name after them.
local texts = {}
local function entryText(words, name)
  local byName = texts[words]
  if byName == nil then
    byName = {}
    texts[words] = byName
  end
  if byName[name] == nil then
    byName[name] = words .. " " .. name
  end
  return byName[name]
end

-- Set role, which opens src/hud/rolepicker. Anyone in the group gets it, as tags show only to the player who sets
-- them. deps: { row(e) = the member whose Set team entry e carries, or nil, hovered() = the member whose party cell
-- the mouse is over, or nil, pick(name), add }. It sits under Set team where the game gives the row one, else at the
-- bottom.
function menus.role(deps)
  local added = false
  return {
    entry = function(e)
      local name = deps.row(e)
      if name ~= nil then
        deps.add(e, entryText("Set role", name), deps.pick, name)
        added = true
      end
    end,
    ready = function(e)
      local name = not added and deps.hovered() or nil
      added = false
      if name ~= nil then
        deps.add(e, entryText("Set role", name), deps.pick, name)
      end
    end,
  }
end

-- Hide nameplate and Show nameplate, one for each name among the NPCs and players under the mouse. deps: { read(e) =
-- the kind, "npc" or "player", and uid an entry is for, find(kind, uid) = its name and whether it is hidden, or nil
-- for one that gets no entry, toggle = { npc(name), player(name) }, add }.
function menus.plates(deps)
  local kinds, names, hidden = {}, {}, {}
  local count = 0

  local function noted(kind, name)
    for i = 1, count do
      if kinds[i] == kind and names[i] == name then
        return true
      end
    end
    return false
  end

  return {
    entry = function(e)
      local kind, uid = deps.read(e)
      if kind == nil or count >= menus.MAX_NAMES then
        return
      end
      local name, isHidden = deps.find(kind, uid)
      if name ~= nil and not noted(kind, name) then
        count = count + 1
        kinds[count], names[count], hidden[count] = kind, name, isHidden
      end
    end,
    ready = function(e)
      for i = 1, count do
        local words = hidden[i] and "Show nameplate" or "Hide nameplate"
        deps.add(e, entryText(words, names[i]), deps.toggle[kinds[i]], names[i])
      end
      count = 0
    end,
  }
end

-- Hide, which hides a buff in its row as the Buffs and debuffs page does, stops tracking a debuff, or takes a buff out
-- of a row the player added. deps: { saved = src/settings/settings, elements = the HUD's elements by name, added =
-- src/hud/addedbuffrows, info(sprite, kind) = { name }, changed() redrawing the HUD, add }.
function menus.hide(deps)
  local saved = deps.saved
  -- Each row's action by name, an added one's made on its first use.
  local actions = {}
  for _, entry in ipairs(buffrows) do
    actions[entry.name] = function(sprite)
      if entry.tracks == "buffs" then
        saved.setBuffCategory(sprite, "hidden")
      else
        saved.setTracked(entry.tracks, sprite, false)
      end
      deps.changed()
    end
  end

  local function addedAction(name)
    if actions[name] == nil then
      actions[name] = function(entry)
        saved.setInBuffRow(name, entry, false)
        deps.changed()
      end
    end
    return actions[name]
  end

  local function add(e, model, kind, action, arg)
    deps.add(e, entryText("Hide", deps.info(model.sprite, kind).name or "this buff"), action, arg)
  end

  return {
    ready = function(e)
      for _, entry in ipairs(buffrows) do
        local row = deps.elements[entry.name]
        local model = row.inUse and row.hovered()
        -- A missing Keep up buff's tile is set on the Buffs and debuffs page.
        if model and not model.missing then
          add(e, model, entry.tracks, actions[entry.name], model.sprite)
          return
        end
      end
      local name, entry, model = deps.added.hovered()
      if name ~= nil and not model.missing then
        add(e, model, model.kind or "buffs", addedAction(name), entry)
      end
    end,
  }
end

-- Edit mode and the ribbon's switches: out of combat fading, action bar fading and hiding the button. deps: { icon =
-- src/elements/minimapicon, options = src/options/options, ribbon = src/options/ribbon, saved =
-- src/settings/settings, add }.
function menus.minimap(deps)
  return {
    ready = function(e)
      if not deps.icon.hovered then
        return
      end
      if not deps.options.editing() then
        deps.add(e, "Edit mode", deps.options.edit)
      end
      local appearance = deps.saved.appearance()
      for _, switch in ipairs(deps.ribbon.SWITCHES) do
        deps.add(e, deps.ribbon.menuText(switch, appearance), deps.options.flip, switch)
      end
    end,
  }
end

-- RuneUI's own filter of prayers or curses, and Choose with which of them, which opens their list in the options. Both
-- go over the prayer window's filter button, as that opens no menu for src/hud/bookmenu to add rows to. deps: { page(e)
-- = the src/data/abilitybooks page whose filter button e's entry is for, or false or nil, isOn(page), flip(page),
-- list(page), add }.
function menus.bookFilter(deps)
  local over = nil
  return {
    entry = function(e)
      over = over or deps.page(e)
    end,
    ready = function(e)
      if over then
        deps.add(e, deps.isOn(over) and "Turn off RuneUI filter" or "Turn on RuneUI filter", deps.flip, over)
        deps.add(e, entryText("Choose", over.noun), deps.list, over)
        over = nil
      end
    end,
  }
end

-- Subscribes parts, a list, to the menu's events in order, each apart so one that raises leaves the others.
function menus.subscribe(parts)
  for i, part in ipairs(parts) do
    if part.entry ~= nil then
      Event.MiniMenuEntryAdded.Subscribe("menu" .. i, part.entry)
    end
    Event.MiniMenuReady.Subscribe("menu" .. i, part.ready)
  end
end

return menus
