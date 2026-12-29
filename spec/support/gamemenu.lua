-- The game's drop-down menu on the fake client, run as docs/client-notes.md says the game runs it. create(opener) puts
-- ui.Interfaces over it, opener being the component whose button opens it. open(x, y, rows) opens it with that many
-- rows of the game's own, and cycle() is one of the 50 times a second that the game sets its size and place again, and
-- counts the ones with the mouse off it.
local fake = require("spec/support/fake_ui")
local interfaces = require("src/game/interfaces")

local gamemenu = { ROW = 15, W = 192, SCREEN_H = 600 }

-- Runs fn, whose writes are the game's and not the plugin's.
local function byGame(fn)
  local writes = fake.writes
  fn()
  fake.writes = writes
end

function gamemenu.create(opener)
  -- away is how many cycles the mouse was off the menu, and own the box the game gives it.
  local m = { away = 0, own = nil }
  local panel, screen = fake.component(), fake.component()
  local row, light = fake.component(panel), fake.component(panel)
  m.panel, m.light = panel, light
  byGame(function()
    screen.height = gamemenu.SCREEN_H
    row.x, row.y, row.width, row.height, row.font, row.rgb = 21, 0, gamemenu.W - 25, gamemenu.ROW, 26, 0xc8c0b0
    light.hidden, light.rgb = false, 0x4a4030
    panel.visibleGlobal, panel.hidden = false, true
  end)
  local parts = {
    [interfaces.DROPDOWN] = panel,
    [interfaces.DROPDOWN_ROWS] = row,
    [interfaces.DROPDOWN_LIGHT] = light,
    [interfaces.PLUGIN_LAYER] = screen,
  }
  fake.global = true
  _G.ui.Interfaces = {
    GetComponent = function(_, interfaceID, staticID)
      return staticID == nil and parts[interfaceID] or staticID and parts[interfaceID << 16 | staticID] or opener
    end,
  }

  local function put()
    panel.x, panel.y, panel.width, panel.height = table.unpack(m.own)
  end

  function m.open(x, y, rows)
    m.away, m.own = 0, { x, y, gamemenu.W, rows * gamemenu.ROW + 8 }
    byGame(function()
      put()
      panel.visibleGlobal, panel.hidden = true, false
    end)
  end

  function m.shut()
    byGame(function()
      panel.visibleGlobal, panel.hidden = false, true
    end)
  end

  function m.cycle()
    if panel.hidden then
      return
    end
    local x, y = fake.mouse.x - panel.x, fake.mouse.y - panel.y
    if x < 0 or y < 0 or x >= panel.width or y >= panel.height then
      m.away = m.away + 1
    end
    if m.away > 50 then
      m.shut()
    else
      byGame(put)
    end
  end

  return m
end

return gamemenu
