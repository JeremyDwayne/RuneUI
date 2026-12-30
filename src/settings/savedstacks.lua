-- Saved stack bars group: the order of its bars and which bars are out of it, each with a place of its own, under one
-- key. Where the group sits is src/settings/savedlayout's. Pure: reads and writes go through a store with get(key)
-- and set(key, table), so specs use a fake.
local bardefs = require("src/settings/bardefs")
local util = require("src/lib/util")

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
  local saved = util.tableOr(store.get(savedstacks.KEY))
  local order = savedstacks.complete(util.tableOr(saved.order))
  local alone = {}
  for _, name in ipairs(order) do
    alone[name] = util.tableOr(saved.alone)[name] == true or nil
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

  -- The element whose place and anchor name has: the group's for a bar in it, else its own.
  function s.placedAs(name)
    return util.indexOf(grouped, name) ~= nil and bardefs.GROUP or name
  end

  -- Puts the bars in order, a list of every name, saving it unless preview, which shows it until the next change.
  function s.setStackOrder(names, preview)
    order = savedstacks.complete(names)
    if preview then
      regroup()
    else
      save()
    end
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
