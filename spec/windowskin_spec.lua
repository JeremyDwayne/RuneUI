_G.log = function() end
local style = require("src/settings/style")

-- Interface 1477 as the client builds it for four windows from src/data/windowframes: the backpack, open, with
-- sprites under its background :104, border :108 and tab strip :110 plus a label under the border, and its tabs
-- :111, a selected and an unselected tab's background with an icon between them, the minimap,
-- closed until open() shows it, the main action bar's window, open, and the Metrics window, closed. Every write and
-- component lookup counts.
-- lock() replaces every frame sprite with a new one in the game's look, as locking the interface does.
local FRAMES = {
  { window = 103, statics = { 104, 108, 110, 111 } },
  { window = 94, statics = { 95, 100 } },
  { window = 69, statics = { 70, 71 } },
  { window = 343, statics = { 344, 348, 349 } },
}

local function loadWindows()
  local stub = { writes = 0, lookups = 0, statics = {}, windows = {} }
  local function proxy(data)
    return setmetatable({}, {
      __index = data,
      __newindex = function(_, key, value)
        stub.writes = stub.writes + 1
        data[key] = value
      end,
    })
  end
  local function children(staticID)
    if staticID == 111 then
      return {
        proxy({ categoryID = 0, dynamicID = 0, spriteID = 18029, rgb = 0xffffff, alpha = 1 }),
        proxy({ categoryID = 0, dynamicID = 1, spriteID = 18772, rgb = 0xffffff, alpha = 1 }),
        proxy({ categoryID = 0, dynamicID = 2, spriteID = 18030, rgb = 0xffffff, alpha = 1 }),
      }
    end
    local list = {}
    for i = 0, 2 do
      list[#list + 1] =
        proxy({ categoryID = 0, dynamicID = i, spriteID = i == 1 and -1 or 18000 + i, rgb = 0xffffff, alpha = 1 })
    end
    if staticID == 108 then
      list[#list + 1] = proxy({ categoryID = 0, dynamicID = 3, rgb = 0xffffff })
    end
    return list
  end
  function stub.lock()
    for _, frame in ipairs(FRAMES) do
      for _, staticID in ipairs(frame.statics) do
        stub.statics[staticID].children = children(staticID)
      end
    end
  end
  for _, frame in ipairs(FRAMES) do
    stub.windows[frame.window] = { visibleGlobal = frame.window ~= 94 and frame.window ~= 343 }
    for _, staticID in ipairs(frame.statics) do
      local data = { children = children(staticID) }
      function data.IterateDynamicComponents(_, fn)
        for _, child in ipairs(data.children) do
          fn(child)
        end
      end
      stub.statics[staticID] = data
    end
  end
  function stub.open()
    stub.windows[94].visibleGlobal = true
  end
  -- Every child's field, rgb unless given, under staticID, in order.
  function stub.rgbs(staticID, field)
    local out = {}
    for _, child in ipairs(stub.statics[staticID].children) do
      out[#out + 1] = child[field or "rgb"]
    end
    return out
  end
  _G.ui = {
    Interfaces = {
      GetComponent = function(_, interfaceID, staticID, _, dynamicID)
        stub.lookups = stub.lookups + 1
        if interfaceID ~= 1477 then
          return nil
        end
        if stub.windows[staticID] then
          return stub.windows[staticID]
        end
        local data = stub.statics[staticID]
        if data and dynamicID ~= nil then
          return data.children[dynamicID + 1]
        end
        return data
      end,
    },
  }
  package.loaded["src/game/windowskin"] = nil
  return stub, require("src/game/windowskin")
end

local BLUE, DARK, WHITE = 0x3a8dde, 0x404040, 0xffffff
local SKIN = { windowFrameColour = "blue", windowBackgroundColour = "dark" }

describe("windowskin", function()
  it("tints every sprite under an open window's frame, leaving labels and closed windows alone", function()
    local stub, windowskin = loadWindows()
    windowskin.apply(SKIN)
    assert.are.same({ DARK, DARK, DARK }, stub.rgbs(104))
    assert.are.same({ BLUE, BLUE, BLUE, WHITE }, stub.rgbs(108))
    assert.are.same({ BLUE, BLUE, BLUE }, stub.rgbs(110))
    assert.are.same({ WHITE, WHITE, WHITE }, stub.rgbs(111))
    assert.are.same({ WHITE, WHITE, WHITE }, stub.rgbs(100))
  end)

  it("tints the Metrics window like any other", function()
    local stub, windowskin = loadWindows()
    stub.windows[343].visibleGlobal = true
    windowskin.apply(SKIN)
    assert.are.same({ DARK, DARK, DARK }, stub.rgbs(344))
    assert.are.same({ BLUE, BLUE, BLUE }, stub.rgbs(348))
    assert.are.same({ BLUE, BLUE, BLUE }, stub.rgbs(349))
  end)

  it("tints by the worn weapon's combat style, in the default colours before one is known", function()
    local stub, windowskin = loadWindows()
    local look = { windowFrameColour = "style", windowBackgroundColour = "style" }
    windowskin.apply(look, nil, nil)
    assert.are.same({ BLUE, DARK }, { stub.rgbs(108)[1], stub.rgbs(104)[1] })
    windowskin.apply(look, nil, "melee")
    local melee = style.windowRgb("windowFrameColour", "style", "melee")
    assert.are.same({ melee, melee }, { stub.rgbs(108)[1], stub.rgbs(104)[1] })
    stub.writes = 0
    windowskin.apply(look, nil, "melee")
    windowskin.onFrame()
    assert.are.equal(0, stub.writes)
    windowskin.apply({ windowFrameColour = "blue", windowBackgroundColour = "dark" }, nil, "magic")
    assert.are.same({ BLUE, DARK }, { stub.rgbs(108)[1], stub.rgbs(104)[1] })
  end)

  it("repaints only the open windows on a weapon swap, and a closed one as it opens", function()
    local stub, windowskin = loadWindows()
    local look = { windowFrameColour = "style", windowBackgroundColour = "game" }
    local magic = style.windowRgb("windowFrameColour", "style", "magic")
    local ranged = style.windowRgb("windowFrameColour", "style", "ranged")
    stub.open()
    windowskin.apply(look, nil, "magic")
    stub.windows[94].visibleGlobal = false
    windowskin.apply(look, nil, "ranged")
    assert.are.same({ ranged, magic }, { stub.rgbs(108)[1], stub.rgbs(100)[1] })
    stub.windows[94].visibleGlobal = true
    windowskin.apply(look, nil, "ranged")
    assert.are.equal(ranged, stub.rgbs(100)[1])
  end)

  it("puts the game's look back on every window once restyling is turned off", function()
    local stub, windowskin = loadWindows()
    windowskin.apply(SKIN)
    windowskin.apply({ restyleWindows = false, windowFrameColour = "blue", windowBackgroundColour = "dark" })
    assert.are.same({ WHITE, WHITE, WHITE }, stub.rgbs(104))
    assert.are.same({ WHITE, WHITE, WHITE, WHITE }, stub.rgbs(108))
  end)

  it("takes a custom colour and leaves the game's colours for Game", function()
    local stub, windowskin = loadWindows()
    windowskin.apply({ windowFrameColour = 0x123456, windowBackgroundColour = "game" })
    assert.are.same({ 0x123456, 0x123456, 0x123456, WHITE }, stub.rgbs(108))
    assert.are.same({ WHITE, WHITE, WHITE }, stub.rgbs(104))
  end)

  it("retints the sprites a lock replaced on the next rendered frame, then reads one sprite a frame", function()
    local stub, windowskin = loadWindows()
    windowskin.apply(SKIN)
    stub.lock()
    windowskin.onFrame()
    assert.are.same({ DARK, DARK, DARK }, stub.rgbs(104))
    assert.are.same({ BLUE, BLUE, BLUE, WHITE }, stub.rgbs(108))
    stub.writes, stub.lookups = 0, 0
    windowskin.onFrame()
    -- The probe sprite and the backpack's window layer, the one open window with tabs.
    assert.are.same({ 0, 2 }, { stub.writes, stub.lookups })
  end)

  it("fades the window a tab switch shows with both colours at Game", function()
    local stub, windowskin = loadWindows()
    windowskin.apply({ windowFrameColour = "game", windowBackgroundColour = "game" }, { MINIMAP_WINDOW = 40 })
    stub.windows[103].visibleGlobal = false
    stub.open()
    windowskin.onFrame()
    assert.are.same({ 0.4, 0.4, 0.4 }, stub.rgbs(95, "alpha"))
  end)

  it("tints the window a tab switch shows on the rendered frame it hides the last one", function()
    local stub, windowskin = loadWindows()
    windowskin.apply(SKIN)
    stub.windows[103].visibleGlobal = false
    stub.open()
    windowskin.onFrame()
    assert.are.same({ BLUE, BLUE, BLUE }, stub.rgbs(100))
    assert.are.same({ DARK, DARK, DARK }, stub.rgbs(95))
  end)

  it("tints a window that opens on the next server tick", function()
    local stub, windowskin = loadWindows()
    windowskin.apply(SKIN)
    stub.open()
    windowskin.apply(SKIN)
    assert.are.same({ BLUE, BLUE, BLUE }, stub.rgbs(100))
    assert.are.same({ DARK, DARK, DARK }, stub.rgbs(95))
  end)

  it("makes no writes on a steady tick or frame", function()
    local stub, windowskin = loadWindows()
    windowskin.apply(SKIN)
    stub.writes = 0
    windowskin.apply(SKIN)
    windowskin.onFrame()
    assert.are.equal(0, stub.writes)
  end)

  it("reads nothing with both colours at Game", function()
    local stub, windowskin = loadWindows()
    windowskin.apply({ windowFrameColour = "game", windowBackgroundColour = "game" })
    windowskin.onFrame()
    assert.are.same({ 0, 0 }, { stub.writes, stub.lookups })
  end)

  it("writes the game's look back to every tinted frame on restore, closed ones too", function()
    local stub, windowskin = loadWindows()
    stub.open()
    windowskin.apply(SKIN)
    stub.windows[94].visibleGlobal = false
    windowskin.restore()
    for _, staticID in ipairs({ 104, 110, 95, 100 }) do
      assert.are.same({ WHITE, WHITE, WHITE }, stub.rgbs(staticID))
    end
    stub.lookups = 0
    windowskin.onFrame()
    assert.are.equal(0, stub.lookups)
  end)

  it("fades a window's background sprites to its opacity, leaving its border and held frames at full", function()
    local stub, windowskin = loadWindows()
    windowskin.apply(SKIN, { INVENTORY_WINDOW = 40, ACTION_WINDOW = 40 })
    assert.are.same({ 0.4, 0.4, 0.4 }, stub.rgbs(104, "alpha"))
    assert.are.same({ 1, 1, 1 }, stub.rgbs(108, "alpha"))
    assert.are.same({ 1, 1, 1 }, stub.rgbs(70, "alpha"))
  end)

  it("fades the background sprites a lock replaced, with both colours at Game", function()
    local stub, windowskin = loadWindows()
    local game = { windowFrameColour = "game", windowBackgroundColour = "game" }
    windowskin.apply(game, { INVENTORY_WINDOW = 40 })
    stub.lock()
    windowskin.onFrame()
    assert.are.same({ 0.4, 0.4, 0.4 }, stub.rgbs(104, "alpha"))
    assert.are.same({ WHITE, WHITE, WHITE }, stub.rgbs(104))
  end)

  it("puts each background sprite's own alpha back once its window is at 100 again", function()
    local stub, windowskin = loadWindows()
    stub.statics[104].children[1].alpha = 0.8
    windowskin.apply(SKIN, { INVENTORY_WINDOW = 40 })
    windowskin.apply(SKIN, {})
    assert.are.same({ 0.8, 1, 1 }, stub.rgbs(104, "alpha"))
    stub.writes = 0
    windowskin.apply(SKIN, {})
    assert.are.equal(0, stub.writes)
  end)

  it("fades each background sprite from its own alpha, leaving a hidden one hidden", function()
    local stub, windowskin = loadWindows()
    stub.statics[104].children[1].alpha = 0.5
    stub.statics[104].children[3].alpha = 0
    windowskin.apply(SKIN, { INVENTORY_WINDOW = 80 })
    assert.are.same({ 0.4, 0.8, 0 }, stub.rgbs(104, "alpha"))
    stub.writes = 0
    windowskin.onFrame()
    windowskin.apply(SKIN, { INVENTORY_WINDOW = 80 })
    assert.are.equal(0, stub.writes)
  end)

  it("tints a frame on a later tick when the client had built no sprite under it", function()
    local stub, windowskin = loadWindows()
    local built = stub.statics[104].children
    stub.statics[104].children = {}
    windowskin.apply(SKIN)
    stub.statics[104].children = built
    windowskin.apply(SKIN)
    assert.are.same({ DARK, DARK, DARK }, stub.rgbs(104))
  end)

  it("splits the windows the Windows page lists into open and closed, leaving out held frames", function()
    local stub, windowskin = loadWindows()
    stub.open()
    local split = windowskin.windows()
    local function names(frames)
      local out = {}
      for _, frame in ipairs(frames) do
        out[frame.name] = true
      end
      return out
    end
    assert.are.same({ MINIMAP_WINDOW = true, INVENTORY_WINDOW = true }, names(split.open))
    local closed = names(split.closed)
    assert.are.same({ true, nil, nil }, { closed.WORN_WINDOW, closed.ACTION_WINDOW, closed.INVENTORY_WINDOW })
  end)

  it("fades every window's background and tab strip to the global opacity, and its tabs no lower than half", function()
    local stub, windowskin = loadWindows()
    local look = { windowFrameColour = "blue", windowBackgroundColour = "dark", windowOpacity = 40 }
    windowskin.apply(look)
    assert.are.same({ 0.4, 0.4, 0.4 }, stub.rgbs(104, "alpha"))
    assert.are.same({ 0.4, 0.4, 0.4 }, stub.rgbs(110, "alpha"))
    assert.are.same({ 0.5, 1, 0.5 }, stub.rgbs(111, "alpha"))
    assert.are.same({ 1, 1, 1 }, stub.rgbs(108, "alpha"))
    assert.are.same({ 1, 1, 1 }, stub.rgbs(70, "alpha"))
    look.windowOpacity = 80
    windowskin.apply(look)
    assert.are.same({ 0.7, 1, 0.7 }, stub.rgbs(111, "alpha"))
    windowskin.restore()
    assert.are.same({ 1, 1, 1 }, stub.rgbs(111, "alpha"))
  end)

  it("restores a faded tab whose sprite the client swapped, as for a hover", function()
    local stub, windowskin = loadWindows()
    windowskin.apply({ windowFrameColour = "blue", windowBackgroundColour = "dark", windowOpacity = 40 })
    stub.statics[111].children[3].spriteID = 18031
    windowskin.restore()
    assert.are.same({ 1, 1, 1 }, stub.rgbs(111, "alpha"))
  end)

  it("lets a window's own opacity win over the global one, at 100 too", function()
    local stub, windowskin = loadWindows()
    stub.open()
    windowskin.apply(
      { windowFrameColour = "blue", windowBackgroundColour = "dark", windowOpacity = 40 },
      { INVENTORY_WINDOW = 100, MINIMAP_WINDOW = 20 }
    )
    assert.are.same({ 1, 1, 1 }, stub.rgbs(104, "alpha"))
    assert.are.same({ 0.2, 0.2, 0.2 }, stub.rgbs(95, "alpha"))
  end)

  it("takes an alpha the game writes over a fade as the sprite's own on the next tick", function()
    local stub, windowskin = loadWindows()
    windowskin.apply(SKIN, { INVENTORY_WINDOW = 50 })
    stub.statics[104].children[1].alpha = 0.6
    windowskin.apply(SKIN, { INVENTORY_WINDOW = 50 })
    assert.are.equal(0.3, stub.statics[104].children[1].alpha)
    windowskin.apply(SKIN, {})
    assert.are.same({ 0.6, 1, 1 }, stub.rgbs(104, "alpha"))
  end)
end)
