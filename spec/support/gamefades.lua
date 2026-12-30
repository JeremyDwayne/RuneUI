-- The game's action bars and ribbon as the client builds them, for the specs of what fades them: every static of each,
-- a child under some, and the background, border and settings button of its window in 1477, each with one child. The
-- result's writes and lookups count every alpha or hidden write and component lookup. load(interfaceID) opens one, or
-- rebuilds it at its first alphas. With roundAlpha set, an alpha written is held in a byte, as the client holds it.
--
-- content is the static of the window that holds the interface, parents the statics with a child, and alphas and hidden
-- what the client gives some statics.
local BAR_PARENTS = { 9, 16, 22, 57 }
local LAYOUTS = {
  [1430] = { last = 282, content = 72, parents = BAR_PARENTS, alphas = { [62] = 0.5 }, hidden = 72 },
  [1670] = { last = 198, content = 77, parents = BAR_PARENTS, alphas = { [62] = 0.5 }, hidden = 72 },
  [1671] = { last = 198, content = 82, parents = BAR_PARENTS, alphas = { [62] = 0.5 }, hidden = 72 },
  [1431] = { last = 10, content = 66, parents = { 0, 9 }, alphas = { [7] = 0.5 } },
}

return function(...)
  local stub = { writes = 0, lookups = 0, bars = {}, window = {}, mouse = { x = 100, y = 100 } }
  local function component(fields)
    local data = fields or {}
    data.alpha = data.alpha or 1
    data.hidden = data.hidden == true
    data.hooks = {}
    data.children = data.children or {}
    function data.IterateDynamicComponents(_, fn)
      for _, child in ipairs(data.children) do
        fn(child)
      end
    end
    function data.Subscribe(_, hook, _, fn)
      data.hooks[hook] = fn
    end
    function data.Unsubscribe(_, hook)
      data.hooks[hook] = nil
    end
    return setmetatable({}, {
      __index = data,
      __newindex = function(_, key, value)
        stub.writes = stub.writes + 1
        if key == "alpha" and stub.roundAlpha then
          value = math.floor(value * 255) / 255
        end
        data[key] = value
      end,
    }),
      data
  end
  stub.top, stub.topData = component()
  function stub.load(interfaceID)
    local layout = LAYOUTS[interfaceID]
    local bar = {}
    for staticID = 0, layout.last do
      bar[staticID] = component()
    end
    rawset(getmetatable(bar[0]).__index, "parentStatic", { interfaceID = 1477, staticID = layout.content })
    for staticID, alpha in pairs(layout.alphas) do
      getmetatable(bar[staticID]).__index.alpha = alpha
    end
    if layout.hidden then
      getmetatable(bar[layout.hidden]).__index.hidden = true
    end
    for _, staticID in ipairs(layout.parents) do
      bar[staticID] = component({ children = { (component({ categoryID = 0, dynamicID = 8 })) } })
    end
    for _, staticID in ipairs({ layout.content - 2, layout.content - 1, layout.content + 1 }) do
      stub.window[staticID] = component({ children = { (component({ categoryID = 0, dynamicID = 0 })) } })
    end
    stub.bars[interfaceID] = bar
    return bar
  end
  -- Fires hook on a bar's static, its root unless given, and sets its isMouseOver, as the client does on mouse over.
  function stub.hook(interfaceID, hook, staticID)
    local data = getmetatable(stub.bars[interfaceID][staticID or 0]).__index
    data.isMouseOver = hook == "ONMOUSEOVER"
    data.hooks[hook]()
  end
  for _, interfaceID in ipairs({ ... }) do
    stub.load(interfaceID)
  end
  _G.Mouse = {
    GetX = function()
      return stub.mouse.x
    end,
    GetY = function()
      return stub.mouse.y
    end,
  }
  _G.ui = {
    ObjectQuantityDisplayMode = { NEVER = 0, ALWAYS = 1, MULTIPLE = 2 },
    Hook = { ONMOUSEOVER = "ONMOUSEOVER", ONMOUSELEAVE = "ONMOUSELEAVE", ONCLICK = "ONCLICK", ONRESIZE = "ONRESIZE" },
    Interfaces = {
      GetComponent = function(_, ...)
        stub.lookups = stub.lookups + 1
        -- The client refuses a nil in any argument given, such as a top-level layer looked up with a nil static.
        for i = 1, select("#", ...) do
          if select(i, ...) == nil then
            error("sol: no matching function call takes this number of arguments and the specified types")
          end
        end
        local interfaceID, staticID, categoryID, dynamicID = ...
        if interfaceID == require("src/game/interfaces").PLUGIN_LAYER then
          return stub.top
        end
        local static = (interfaceID == 1477 and stub.window or stub.bars[interfaceID] or {})[staticID]
        if static == nil or dynamicID == nil then
          return static
        end
        for _, child in ipairs(static.children) do
          if child.categoryID == categoryID and child.dynamicID == dynamicID then
            return child
          end
        end
      end,
    },
  }
  stub.writes = 0
  return stub
end
