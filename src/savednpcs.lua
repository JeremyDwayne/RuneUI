-- Saved nameplate choices: the names of the NPCs whose nameplates the player hid from the right click menu. Only
-- NPC names come here, since RuneUI saves nothing about other players. Pure: reads and writes go through a store
-- with get(key) and set(key, table), so specs use a fake.
local util = require("src/util")

local savednpcs = {}

-- The most names kept, and the longest one read.
savednpcs.MAX = 200
savednpcs.NAME_MAX = 60

-- Loads the hidden names from store, dropping malformed and repeated ones.
function savednpcs.load(store)
  local list = {}
  local hidden = {}

  local function add(name)
    if type(name) ~= "string" or name == "" or #name > savednpcs.NAME_MAX then
      return false
    end
    if hidden[name] or #list >= savednpcs.MAX then
      return false
    end
    list[#list + 1] = name
    hidden[name] = true
    return true
  end

  local saved = store.get("hiddenNpcs")
  for _, name in ipairs(type(saved) == "table" and saved or {}) do
    add(name)
  end

  local s = {}

  -- Whether the player hid the nameplates of NPCs called name.
  function s.npcHidden(name)
    return hidden[name] == true
  end

  -- How many NPC names are hidden.
  function s.hiddenNpcCount()
    return #list
  end

  -- Hides or shows the nameplates of every NPC called name, saving a change.
  function s.setNpcHidden(name, hide)
    if hide then
      if not add(name) then
        return
      end
    elseif hidden[name] then
      table.remove(list, util.indexOf(list, name))
      hidden[name] = nil
    else
      return
    end
    store.set("hiddenNpcs", list)
  end

  -- Shows every hidden NPC's nameplate again.
  function s.showNpcs()
    list = {}
    hidden = {}
    store.set("hiddenNpcs", list)
  end

  return s
end

return savednpcs
