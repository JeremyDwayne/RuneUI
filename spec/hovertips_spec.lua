_G.log = function() end
local gameui = require("src/game/gameui")

-- A client with the statics each of the given interfaces has, { [interface] = { static, ... } }, and the tooltip layer
-- 1477:956. enter and leave move the mouse on and off a static and click presses one, each returning whether the
-- layer is hidden. rebuild(interface, static) has the client build one again, opaque and with no hooks, and
-- close(interface, static) takes one away, both with the mouse on it. writes counts the writes to the tooltip layer.
local function loadClient(statics)
  local client = { writes = 0, layer = { hidden = false } }
  local parts, mouseX = {}, 0
  for interfaceID, list in pairs(statics) do
    parts[interfaceID] = {}
    for _, staticID in ipairs(list) do
      local part = { alpha = 1, hooks = {} }
      function part:Subscribe(hook, _, fn)
        self.hooks[hook] = fn
      end
      function part:Unsubscribe(hook)
        self.hooks[hook] = nil
      end
      parts[interfaceID][staticID] = part
    end
  end
  local layer = setmetatable({}, {
    __index = client.layer,
    __newindex = function(_, field, value)
      client.writes = client.writes + 1
      client.layer[field] = value
    end,
  })
  local function move(hook, over)
    return function(interfaceID, staticID)
      local part = parts[interfaceID][staticID]
      part.isMouseOver = over
      mouseX = hook == "ONCLICK" and mouseX or mouseX + 1
      if part.hooks[hook] then
        part.hooks[hook]()
      end
      return client.layer.hidden
    end
  end
  client.enter, client.leave = move("ONMOUSEOVER", true), move("ONMOUSELEAVE", false)
  client.click = move("ONCLICK", true)
  function client.rebuild(interfaceID, staticID)
    parts[interfaceID][staticID].alpha, parts[interfaceID][staticID].hooks = 1, {}
  end
  function client.close(interfaceID, staticID)
    parts[interfaceID][staticID] = nil
  end
  _G.Mouse = {
    GetX = function()
      return mouseX
    end,
    GetY = function()
      return 0
    end,
  }
  _G.ui = {
    Hook = { ONMOUSEOVER = "ONMOUSEOVER", ONMOUSELEAVE = "ONMOUSELEAVE", ONCLICK = "ONCLICK", ONRESIZE = "ONRESIZE" },
    ObjectQuantityDisplayMode = { NEVER = 0 },
    Interfaces = {
      GetComponent = function(_, interfaceID, staticID)
        if interfaceID == 1477 and staticID == 956 then
          return layer
        end
        return parts[interfaceID] and parts[interfaceID][staticID]
      end,
    },
  }
  return client
end

-- Runs a server tick with the appearance changes given and the interfaces RuneUI hides.
local function tick(hides, changes)
  local look = { restyleWindows = false, hideTooltips = true }
  for name, value in pairs(changes or {}) do
    look[name] = value
  end
  gameui.apply(look, nil, hides or {})
end

describe("the game's tooltips", function()
  after_each(gameui.restore)

  it("hide while the mouse is on a slot of a buff bar RuneUI hides", function()
    local client = loadClient({ [284] = { 0, 19, 20 } })
    tick()
    assert.is_false(client.enter(284, 19))
    client.leave(284, 19)
    tick({ buffs = true })
    assert.is_true(client.enter(284, 19))
    assert.is_false(client.leave(284, 19))
  end)

  it("hide over the target panel, but not over the padlock RuneUI leaves in sight", function()
    local client = loadClient({ [1490] = { 1, 13, 29 } })
    tick({ targetPanel = true, targetLock = false })
    assert.is_true(client.enter(1490, 1))
    client.leave(1490, 1)
    assert.is_true(client.enter(1490, 13))
    assert.is_false(client.enter(1490, 29))
    assert.is_true(client.leave(1490, 29))
  end)

  it("hide over a bar the mouse is already on as RuneUI hides it, or as the client rebuilds it", function()
    local client = loadClient({ [284] = { 0, 19 }, [1430] = { 0 } })
    client.enter(284, 19)
    tick({ buffs = true })
    assert.is_true(client.layer.hidden)
    client.rebuild(284, 0)
    tick({ buffs = true })
    assert.is_false(client.leave(284, 19))
    client.enter(1430, 0)
    for _ = 1, 2 do
      tick(nil, { fadeBar1 = true, barOpacity1 = 0 })
      assert.is_true(client.layer.hidden)
      client.rebuild(1430, 0)
    end
  end)

  it("hide over an action bar only while nothing of it draws", function()
    local client = loadClient({ [1430] = { 0 } })
    local function over(changes)
      client.leave(1430, 0)
      tick(nil, changes)
      return client.enter(1430, 0)
    end
    assert.is_true(over({ fadeBar1 = true, barOpacity1 = 0 }))
    assert.is_false(over({ fadeBar1 = true, barOpacity1 = 0, hoverBar1 = true }))
    assert.is_false(over({ fadeBar1 = true, barOpacity1 = 25 }))
    assert.is_false(over({}))
  end)

  it("show again as the mouse leaves an action bar at 0% it just clicked", function()
    local client = loadClient({ [1430] = { 0 } })
    tick(nil, { fadeBar1 = true, barOpacity1 = 0 })
    client.enter(1430, 0)
    client.click(1430, 0)
    assert.is_false(client.leave(1430, 0))
  end)

  it("show again once what the mouse was on closes, shows or RuneUI stops", function()
    for name, stop in pairs({
      closes = function(client)
        client.close(284, 19)
        tick({ buffs = true })
      end,
      shows = function()
        tick({ buffs = false })
      end,
      stops = gameui.restore,
    }) do
      local client = loadClient({ [284] = { 0, 19 } })
      tick({ buffs = true })
      assert.is_true(client.enter(284, 19))
      stop(client)
      assert.is_false(client.layer.hidden, name)
      gameui.restore()
    end
  end)

  it("stay with Hide tooltips of hidden bars off, and come back as it goes off", function()
    local client = loadClient({ [284] = { 0, 19 } })
    tick({ buffs = true })
    client.enter(284, 19)
    tick({ buffs = true }, { hideTooltips = false })
    assert.is_false(client.layer.hidden)
    client.leave(284, 19)
    assert.is_false(client.enter(284, 19))
  end)

  it("take one write as the mouse enters and one as it leaves, and none on a tick between", function()
    local client = loadClient({ [284] = { 0, 19 } })
    tick({ buffs = true })
    assert.are.equal(0, client.writes)
    client.enter(284, 19)
    tick({ buffs = true })
    assert.are.equal(1, client.writes)
    client.leave(284, 19)
    tick({ buffs = true })
    assert.are.equal(2, client.writes)
  end)

  it("are left alone while another plugin hides them", function()
    local client = loadClient({ [284] = { 0, 19 } })
    client.layer.hidden = true
    tick({ buffs = true })
    client.enter(284, 19)
    client.leave(284, 19)
    assert.are.same({ true, 0 }, { client.layer.hidden, client.writes })
  end)
end)
