-- Saved stack bars group: the order of its bars and which bars are out of it, each with a place of its own, under one
-- key. Where the group sits is src/savedlayout's. Pure: reads and writes go through a store with get(key) and
-- set(key, table), so specs use a fake.
local bardefs = require("src/bardefs")
local util = require("src/util")

local savedstacks = {}

savedstacks.KEY = "stackGroup"

-- order, a list of names, as every stack bar's once: an unknown or repeated name is left out, and a missing one goes
-- after the bar it follows in bardefs.STACKS.
function savedstacks.complete(order)
  local out, listed = {}, {}
  for _, name in ipairs(order) do
    if util.indexOf(bardefs.STACKS, name) ~= nil and not listed[name] then
      out[#out + 1] = name
      listed[name] = true
    end
  end
  for i, name in ipairs(bardefs.STACKS) do
    if not listed[name] then
      table.insert(out, i == 1 and 1 or util.indexOf(out, bardefs.STACKS[i - 1]) + 1, name)
      listed[name] = true
    end
  end
  return out
end

-- Loads the group from store, dropping unknown names.
function savedstacks.load(store)
  local saved = store.get(savedstacks.KEY)
  saved = type(saved) == "table" and saved or {}
  local order = savedstacks.complete(type(saved.order) == "table" and saved.order or {})
  local alone = {}
  for _, name in ipairs(order) do
    alone[name] = type(saved.alone) == "table" and saved.alone[name] == true or nil
  end
  local grouped

  local function regroup()
    grouped = {}
    for _, name in ipairs(order) do
      if not alone[name] then
        grouped[#grouped + 1] = name
      end
    end
  end
  regroup()

  local function save()
    regroup()
    store.set(savedstacks.KEY, { order = order, alone = alone })
  end

  local s = {}

  -- Every stack bar's name, top to bottom, in the group or out of it. Read only.
  function s.stackOrder()
    return order
  end

  -- The names of the bars in the group, top to bottom. Read only.
  function s.groupedStacks()
    return grouped
  end

  -- Whether name is a stack bar out of the group.
  function s.stackAlone(name)
    return alone[name] == true
  end

  -- Moves name next to beside in the order, before it or else after.
  function s.moveStack(name, beside, before)
    if name == beside then
      return
    end
    table.remove(order, util.indexOf(order, name))
    table.insert(order, util.indexOf(order, beside) + (before and 0 or 1), name)
    save()
  end

  -- Takes name out of the group, or puts it back where the order has it.
  function s.setStackAlone(name, out)
    alone[name] = out or nil
    save()
  end

  -- Puts every bar in the group, in the order a new one has.
  function s.resetStacks()
    order, alone = savedstacks.complete({}), {}
    save()
  end

  return s
end

return savedstacks
