-- Client stand-ins for specs that drive src/elements/view, src/options/options and src/editmode/editmode. require()
-- sets the ui, Event, Mouse, MiniMenu, GameKey, id and log globals and returns the fake: writes counts property writes
-- and Set, Add, Align, Clear and MoveToFront calls, and each component's clears counts its Clear calls; component()
-- builds a root; fire(name, payload) runs Event handlers, and Event.<name>.Unsubscribe(ref) drops one; hook(c, name)
-- runs a component's hook; find(predicate) returns the first created component that is shown and matches; press(label)
-- clicks the hit area under a shown label, presses a game Button or ticks a game Check reading label, picks a game
-- List's entry reading it, or ticks the Check on a label's row; pressText(text) clicks the hit area under a canvas's
-- text, which textHit(text) returns; reset() forgets every component and handler, for a before_each. MoveToFront marks
-- a shown component fronted and a hidden one undrawn, along with each hidden direct child, as the client stops drawing
-- those for good. Destroy marks a component destroyed, and with it everything under it; live(root) counts the
-- components under root not destroyed. Setting limit makes a create raise, as the client's does, once that many live
-- components sit under the create's top root. While global is true a component reads xyGlobal, its place on the screen.
-- A component whose data a spec marks dead raises on a property write, as one the client destroyed does.
local fake = { writes = 0, mouse = { x = 0, y = 0 }, created = {}, handlers = {}, limit = nil }

local dataOf = setmetatable({}, { __mode = "k" })

local function call(method)
  return function(c, a, b, ...)
    local counted = method:match("^Set") or method:match("^Add") or method:match("^Align")
    if counted or method == "Clear" or method == "MoveToFront" or method == "Start" then
      fake.writes = fake.writes + 1
    end
    local data = dataOf[c]
    -- AlignTo(both) or AlignTo(horizontal, vertical) makes the alignment readable as alignHorizontal and
    -- alignVertical, as on the client.
    if method == "AlignTo" then
      -- The client has no overload for a nil alignment, such as an AlignMode it lacks.
      assert(a ~= nil, "sol: no matching function call takes this number of arguments and the specified types")
      data.alignHorizontal = a
      data.alignVertical = b or a
    end
    if method == "SetPos" then
      -- It may refuse a nil anchor as it does a nil alignment.
      assert(select("#", ...) == 0 or (...) ~= nil, "sol: no matching function call takes these arguments")
      data.x, data.y = a, b
      data.anchorX, data.anchorY = ...
    end
    if method == "SetSize" then
      data.width = a
      data.height = b
      local wide, high = ...
      data.shares = wide and { width = wide, height = high }
    end
    if method == "SetWidth" then
      data.width = a
    end
    if method == "SetHeight" then
      data.height = a
    end
    if method == "Clear" then
      data.clears = (data.clears or 0) + 1
      data.texts = nil
      data.rects = nil
      data.gradients = nil
      data.painted = nil
      data.entries = nil
    end
    -- All a canvas has, in order, each as its call with a text's config as its colour.
    if method:match("^Add") then
      data.painted = data.painted or {}
      local made = { method }
      for _, value in ipairs({ a, b, ... }) do
        made[#made + 1] = tostring(type(value) == "table" and value.rgba or value)
      end
      data.painted[#data.painted + 1] = table.concat(made, " ")
    end
    if method == "AddRectangle" then
      data.rects = data.rects or {}
      local w, h, rgba = ...
      data.rects[#data.rects + 1] = { x = a, y = b, w = w, h = h, rgba = rgba }
    end
    if method == "AddGradientV" or method == "AddGradientH" then
      data.gradients = data.gradients or {}
      data.gradients[#data.gradients + 1] = { x = a, y = b, w = (...) }
    end
    if method == "AddText" then
      data.texts = data.texts or {}
      data.texts[#data.texts + 1] = { x = a, y = b, h = select(2, ...), text = select(3, ...) }
    end
    -- A RadialProgressOverlay's Start(from, to, flags).
    if method == "Start" then
      data.runs = (data.runs or 0) + 1
      data.length, data.flags = b, ...
    end
    if method == "SetModel" then
      data.model = b
    end
    if method == "Destroy" then
      data.destroyed = true
    end
    if method == "SetAssociatedObject" then
      data.object = a
    end
    -- A List's SetEntries numbers its labels from 0 and chooses the first.
    if method == "SetEntries" then
      data.entries = {}
      for i, label in ipairs(a) do
        data.entries[i] = { id = i - 1, label = label }
      end
      data.selected = { [0] = true }
    end
    if method == "SetEntrySelected" then
      data.selected = b and { [a] = true } or {}
    end
    -- An InputField's Setup(visibility, filter, maxLength) makes maxLength readable, as on the client.
    if method == "Setup" then
      data.maxLength = select(1, ...)
    end
    if method == "MoveToFront" then
      if fake.shown(c) then
        data.fronted = true
        for _, other in ipairs(fake.created) do
          if dataOf[other].parent == c and dataOf[other].hidden then
            dataOf[other].undrawn = true
          end
        end
      else
        data.undrawn = true
      end
    end
  end
end

local function subscribe(c, hook, fn)
  dataOf[c].hooks[hook] = fn
end

-- Whether c or any parent it has is destroyed.
local function destroyed(c)
  while c ~= nil do
    if dataOf[c].destroyed then
      return true
    end
    c = dataOf[c].parent
  end
  return false
end

-- Whether root is c or a layer c is on, however deep.
function fake.under(c, root)
  while c ~= nil do
    if c == root then
      return true
    end
    c = dataOf[c].parent
  end
  return false
end

function fake.live(root)
  local n = 0
  for _, c in ipairs(fake.created) do
    if c ~= root and fake.under(c, root) and not destroyed(c) then
      n = n + 1
    end
  end
  return n
end

-- The width or height of the component d holds the data of, with the share of its parent's that SetSize gave it.
local function sizeOf(d, size)
  if d == nil then
    return 0
  end
  local share = d.shares and d.shares[size] or 0
  return (d[size] or 0) + (share > 0 and share * sizeOf(dataOf[d.parent], size) or 0)
end

-- c's place on the screen, { x, y }. Each layer it is in adds the share of its size that what is on it is anchored at.
function fake.place(c)
  local x, y, d = 0, 0, dataOf[c]
  while d ~= nil do
    local on = dataOf[d.parent]
    x = x + d.x + (d.anchorX or 0) * sizeOf(on, "width")
    y = y + d.y + (d.anchorY or 0) * sizeOf(on, "height")
    d = on
  end
  return { x = x, y = y }
end

-- What Lua holds of the component whose data is data. Two of one component are equal, but not the same table key.
local function handle(data)
  local c = setmetatable({}, {
    __index = function(self, key)
      if key == "Subscribe" then
        return subscribe
      end
      if data[key] ~= nil then
        return data[key]
      end
      if key == "xyGlobal" and fake.global then
        return fake.place(self)
      end
      if type(key) == "string" and key:match("^%u") then
        return call(key)
      end
      return nil
    end,
    __newindex = function(self, key, value)
      if data.dead then
        error("component destroyed")
      end
      fake.writes = fake.writes + 1
      data[key] = value
      -- The client reports a write to an InputField's text as an edit.
      if key == "content" and data.hooks.ONCONTENTCHANGED ~= nil then
        data.hooks.ONCONTENTCHANGED(self, ui.InputFieldActionResult.CONTENT_CHANGE, value)
      end
    end,
    __eq = function(a, b)
      return dataOf[a] == dataOf[b]
    end,
  })
  dataOf[c] = data
  return c
end

-- Has Lua collect what the plugin holds nothing of. The client keeps a component that is still in its parent, but the
-- plugin's own weak tables lose it.
function fake.collect()
  local anew = {}
  for i, c in ipairs(fake.created) do
    local data = dataOf[c]
    anew[data] = handle(data)
    fake.created[i] = anew[data]
  end
  for data in pairs(anew) do
    data.parent = anew[dataOf[data.parent]]
  end
  collectgarbage()
  collectgarbage()
end

function fake.component(parent)
  if parent ~= nil and fake.limit ~= nil then
    local top = parent
    while dataOf[top].parent ~= nil do
      top = dataOf[top].parent
    end
    if fake.live(top) >= fake.limit then
      error("Failed to create component (category=0 ID=4096) - invalid dynamic ID")
    end
  end
  local c = handle({ hooks = {}, parent = parent, x = 0, y = 0 })
  fake.created[#fake.created + 1] = c
  return c
end

function fake.reset()
  fake.writes = 0
  fake.created = {}
  fake.handlers = {}
  fake.limit = nil
  fake.global = false
  fake.mouse.x, fake.mouse.y = 0, 0
  fake.mouse.held, fake.mouse.over, fake.mouse.menu = nil, nil, nil
  require("src/ui/draw").held = nil
end

-- Whether c and every parent it has are shown and not destroyed, with every layer among them given a size.
function fake.shown(c)
  while c ~= nil do
    local d = dataOf[c]
    if d.hidden or d.destroyed or (d.clips and d.width == nil) then
      return false
    end
    c = dataOf[c].parent
  end
  return true
end

function fake.find(predicate)
  for _, c in ipairs(fake.created) do
    if fake.shown(c) and predicate(c, dataOf[c]) then
      return c
    end
  end
end

function fake.hook(c, name, x, y)
  -- What the player types into an InputField is its text by the time it is reported.
  if name == "ONCONTENTCHANGED" then
    dataOf[c].content = y
  end
  dataOf[c].hooks[name](c, x or 0, y or 0)
end

-- The last shown ONCLICK component under shown text t, as the client passes a click through a label to the hit
-- area below it, or failing that the shown Check on its row nearest t, one inside t's own box first.
local function under_(text)
  local t = dataOf[text]
  local hit = nil
  for _, c in ipairs(fake.created) do
    local d = dataOf[c]
    if
      c ~= text
      and d.parent == t.parent
      and d.hooks.ONCLICK
      and fake.shown(c)
      and d.width
      and t.x >= d.x
      and t.x < d.x + d.width
      and t.y >= d.y
      and t.y < d.y + d.height
    then
      hit = c
    end
  end
  if hit ~= nil then
    return function()
      fake.hook(hit, "ONCLICK")
    end
  end
  local check, nearest = nil, math.huge
  for _, c in ipairs(fake.created) do
    local d = dataOf[c]
    if d.parent == t.parent and d.check and fake.shown(c) and t.y + (t.height or 0) > d.y and t.y < d.y + d.height then
      local inside = d.x >= t.x and d.x < t.x + (t.width or 0)
      local away = math.abs(d.x - t.x) + (inside and 0 or 10000)
      if away < nearest then
        check, nearest = c, away
      end
    end
  end
  if check ~= nil then
    return function()
      fake.tick(check)
    end
  end
end

-- Ticks or unticks a game Check, as a click on it does.
function fake.tick(c)
  local d = dataOf[c]
  d.value = not d.value
  d.hooks.ONBUTTONPRESSED(c, d.value and 1 or 0, d.value and 0 or 1)
end

-- The shown check box on the row whose label reads text.
function fake.tickBeside(text)
  local label = fake.find(function(_, d)
    return d.content == text
  end)
  return fake.find(function(_, d)
    local middle = d.y + (d.height or 0) // 2
    -- Centring an odd height in an even row rounds down.
    return d.check and d.parent == dataOf[label].parent and math.abs(middle - label.y - label.height // 2) <= 1
  end)
end

-- Picks a game List's entry id, as a click on it does: the old entry reports (id, 0), then the new (id, 1), each once
-- the selection has moved. A click on the chosen entry reports nothing.
local function pick(c, entryID)
  local d = dataOf[c]
  if d.selected[entryID] then
    return
  end
  local old = next(d.selected)
  d.selected = { [entryID] = true }
  d.hooks.ONSELECTIONCHANGED(c, old, 0)
  d.hooks.ONSELECTIONCHANGED(c, entryID, 1)
end

-- Presses the nth shown control reading label, default the first, counting in the order each was made: a label
-- over a hit area or on a Check's row, a game Button or Check, or a game List's entry.
function fake.press(label, nth)
  local seen = 0
  for _, c in ipairs(fake.created) do
    local d = dataOf[c]
    if fake.shown(c) then
      local found, action = false, nil
      if d.content == label then
        found, action = true, under_(c)
      elseif d.label == label and d.hooks.ONBUTTONPRESSED then
        found = true
        action = function()
          if d.check then
            fake.tick(c)
          else
            d.hooks.ONBUTTONPRESSED(c, 0, 1)
          end
        end
      else
        for _, entry in ipairs(d.entries or {}) do
          if entry.label == label then
            found = true
            action = function()
              pick(c, entry.id)
            end
          end
        end
      end
      if found then
        seen = seen + 1
        if seen == (nth or 1) then
          assert(action, "nothing to press under " .. label)
          return action()
        end
      end
    end
  end
  error("no shown control reading " .. label)
end

-- The label of the entry chosen on game List c, or nil when none is.
function fake.chosen(c)
  local d = dataOf[c]
  for _, entry in ipairs(d.entries or {}) do
    if (d.selected or {})[entry.id] then
      return entry.label
    end
  end
end

-- The shown hit area at the spot of the shown canvas text reading text.
function fake.textHit(text)
  for _, c in ipairs(fake.created) do
    local d = dataOf[c]
    for _, t in ipairs(d.texts or {}) do
      if t.text == text and fake.shown(c) then
        for _, hit in ipairs(fake.created) do
          local h = dataOf[hit]
          if h.parent == d.parent and h.hooks.ONCLICK and h.x == d.x + t.x and h.y == d.y + t.y and fake.shown(hit) then
            return hit
          end
        end
      end
    end
  end
  error("no canvas text " .. text)
end

-- Clicks the hit area textHit finds, as press does for a label.
function fake.pressText(text)
  fake.hook(fake.textHit(text), "ONCLICK")
end

-- The parent c was built on, or nil for a root.
function fake.parentOf(c)
  return dataOf[c].parent
end

-- Whether the client draws a over b, two components of one root: what is built later draws over what is beside it, with
-- all it holds.
function fake.above(a, b)
  local function path(c)
    local out = {}
    while c ~= nil do
      table.insert(out, 1, c)
      c = dataOf[c].parent
    end
    return out
  end
  local one, other = path(a), path(b)
  local at = 1
  while one[at] == other[at] do
    at = at + 1
  end
  local later = nil
  for _, c in ipairs(fake.created) do
    later = (c == one[at] or c == other[at]) and c or later
  end
  return later == one[at]
end

function fake.hasHook(c, name)
  return dataOf[c].hooks[name] ~= nil
end

function fake.fire(name, payload)
  for _, fn in pairs(fake.handlers[name] or {}) do
    fn(payload)
  end
end

-- A kind of component of its own, as the client's are.
local function constructor()
  return { new = fake.component }
end
-- A game control holds how it writes its text in part, a table of its own, and has no font itself.
local function control(part)
  return {
    new = function(parent)
      local c = fake.component(parent)
      dataOf[c][part] = {}
      return c
    end,
  }
end
-- A layer clips what it holds to its size, so one never given a size shows nothing.
local layer = {
  new = function(parent)
    local c = fake.component(parent)
    dataOf[c].clips = true
    return c
  end,
}
-- A game Check, which press and tick tell apart from a Button by this mark. The client draws its box at the right end
-- of it, buttonSize tall with a pixel round the frame, which is 18 whatever the size of the Check unless it is set.
local check = {
  new = function(parent)
    local c = fake.component(parent)
    dataOf[c].check, dataOf[c].buttonSize = true, 18
    return c
  end,
}
_G.ui = {
  Layer = layer,
  Rectangle = constructor(),
  Text = constructor(),
  Sprite = constructor(),
  Canvas = constructor(),
  RadialProgressOverlay = constructor(),
  RadialProgressOverlayFlag = { AUTOMATIC = 1, REVERSE = 2, FLIP_HORIZONTAL = 4 },
  InputField = control("text"),
  Button = control("text"),
  Check = check,
  List = control("entryText"),
  Model = constructor(),
  ModelType = { PLAYER_MODEL = 5, NPC_MODEL = 6 },
  TextDataConfig = {
    new = function()
      return {}
    end,
  },
  TextContentVisibilityMode = { VISIBLE = 0 },
  InputFieldFilterMode = { NONE = 0 },
  InputFieldActionResult = { NONE = 0, CONTENT_CHANGE = 2, SUBMIT = 3, SUBMIT_ON_FOCUS_LOSS = 5 },
  SelectionChangeEvent = { DESELECTED = 0, SELECTED = 1 },
  Hook = setmetatable({}, {
    __index = function(_, name)
      return name
    end,
  }),
  AlignMode = { TOPLEFT = 0, CENTRE = 1, BOTTOMRIGHT = 2 },
}
_G.Event = setmetatable({}, {
  __index = function(_, name)
    return {
      Subscribe = function(ref, fn)
        fake.handlers[name] = fake.handlers[name] or {}
        fake.handlers[name][ref] = fn
      end,
      Unsubscribe = function(ref)
        if fake.handlers[name] ~= nil then
          fake.handlers[name][ref] = nil
        end
      end,
    }
  end,
})
_G.Mouse = {
  GetX = function()
    return fake.mouse.x
  end,
  GetY = function()
    return fake.mouse.y
  end,
}
-- The game's right click menu is open while fake.mouse.menu is true.
_G.MiniMenu = {
  IsOpen = function()
    return fake.mouse.menu == true
  end,
}
_G.GameKey = {
  F5 = 5,
  ESCAPE = 13,
  _1 = 16,
  Q = 32,
  E = 34,
  H = 55,
  J = 56,
  K = 57,
  L = 58,
  SHIFT = 81,
  CONTROL = 82,
  ENTER = 84,
  ALT = 86,
  LEFT = 96,
  RIGHT = 97,
  UP = 98,
  DOWN = 99,
  HOME = 102,
  PAGE_DOWN = 105,
}
-- Each font and sprite id is its name, so specs can read which font a label holds or which sprite shows, except
-- the data modules' sprites, which keep the ids spec/support/globals gives them. A name that is not a string fails,
-- as the client's tables do.
local names = require("spec/support/names").id
local function byName(ids)
  return setmetatable({}, {
    __index = function(_, name)
      assert(type(name) == "string", "stack index 2, expected string, received " .. type(name))
      return rawget(ids, name) or name
    end,
  })
end
_G.id = {
  Font = byName({}),
  Sprite = byName(names.Sprite),
  NPC = byName({}),
  Seq = byName({}),
  Interface = names.Interface,
  Component = names.Component,
  Inv = names.Inv,
  Obj = names.Obj,
  StyleSheet = {},
}
_G.log = function() end

-- How tall the client draws a line, by font.
local LINE_HEIGHTS = { [id.Font.NOTOSANS_14] = 16 }

-- Where the client starts the text of c, a label of one line in one of those fonts, on its parent: at the top of its
-- box, or centred down it.
function fake.lineTop(c)
  local data = dataOf[c]
  if data.alignVertical == ui.AlignMode.TOPLEFT then
    return data.y
  end
  return data.y + (data.height - LINE_HEIGHTS[data.font]) / 2
end

return fake
