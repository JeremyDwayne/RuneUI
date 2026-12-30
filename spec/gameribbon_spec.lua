_G.log = function() end
local gameribbon = require("src/game/gameribbon")
local loadInterfaces = require("spec/support/gamefades")

local RIBBON = 1431
local FADE, HIDE, SHOW = { ribbon = "fade", ribbonOpacity = 40 }, { ribbon = "hide" }, { ribbon = "show" }

-- A server tick with the settings given, and the frame after it.
local function tick(appearance, unlocked)
  gameribbon.fade(appearance, unlocked)
  gameribbon.keep()
end

-- The alpha of the ribbon's first button, of a part the client draws at half and of the window's background.
local function alphas(stub)
  local ribbon = stub.bars[RIBBON]
  return { ribbon[0].children[1].alpha, ribbon[7].alpha, stub.window[64].children[1].alpha }
end

describe("gameribbon", function()
  after_each(function()
    gameribbon.restore()
  end)

  it("reads and writes nothing while the ribbon is always shown", function()
    local stub = loadInterfaces(RIBBON)
    tick(SHOW)
    assert.are.same({ 0, 0 }, { stub.lookups, stub.writes })
  end)

  it("fades or hides every button with the window, and gives each the client's own alpha back", function()
    local stub = loadInterfaces(RIBBON)
    tick(FADE)
    assert.are.same({ 0.4, 0.2, 0.4 }, alphas(stub))
    tick(HIDE)
    assert.are.same({ 0, 0, 0 }, alphas(stub))
    tick(SHOW)
    assert.are.same({ 1, 0.5, 1 }, alphas(stub))
    assert.is_nil(next(getmetatable(stub.bars[RIBBON][1]).__index.hooks))
    tick(HIDE)
    gameribbon.restore()
    assert.are.same({ 1, 0.5, 1 }, alphas(stub))
  end)

  it("writes nothing on a steady tick, and reads only what it watches on the frames after it", function()
    local stub = loadInterfaces(RIBBON)
    tick(HIDE)
    stub.writes = 0
    gameribbon.fade(HIDE)
    stub.lookups = 0
    gameribbon.keep()
    -- The two parts with children, and the window's background.
    assert.are.same({ 3, 0 }, { stub.lookups, stub.writes })
  end)

  it("hides a button again on the next frame when the client draws it for a window that opens or closes", function()
    local stub = loadInterfaces(RIBBON)
    local icons = stub.bars[RIBBON][9].children
    icons[2] = { categoryID = 0, dynamicID = 9, alpha = 1 }
    tick(HIDE)
    icons[2].alpha = 1
    gameribbon.keep()
    assert.are.equal(0, icons[2].alpha)
  end)

  it("shows in full while the mouse is on it, a click on a button included", function()
    local stub = loadInterfaces(RIBBON)
    tick(HIDE)
    stub.hook(RIBBON, "ONMOUSEOVER", 9)
    gameribbon.keep()
    assert.are.same({ 1, 0.5, 1 }, alphas(stub))
    -- The client says that the mouse left after a click with it at rest.
    stub.hook(RIBBON, "ONCLICK", 9)
    stub.hook(RIBBON, "ONMOUSELEAVE", 9)
    tick(HIDE)
    assert.are.same({ 1, 0.5, 1 }, alphas(stub))
    stub.mouse.x = 900
    tick(HIDE)
    assert.are.same({ 0, 0, 0 }, alphas(stub))
  end)

  it("shows in full while the player can move the game's windows, and fades again once they cannot", function()
    local stub = loadInterfaces(RIBBON)
    tick(HIDE)
    tick(HIDE, true)
    assert.are.same({ 1, 0.5, 1 }, alphas(stub))
    tick(HIDE)
    assert.are.same({ 0, 0, 0 }, alphas(stub))
  end)

  it("hides a ribbon the client loaded again on the next frame, and still shows it under the mouse", function()
    local stub = loadInterfaces(RIBBON)
    tick(HIDE)
    stub.load(RIBBON)
    gameribbon.keep()
    assert.are.same({ 0, 0, 0 }, alphas(stub))
    stub.hook(RIBBON, "ONMOUSEOVER", 1)
    gameribbon.keep()
    assert.are.same({ 1, 0.5, 1 }, alphas(stub))
  end)

  it("shows a ribbon loaded again under the mouse, whose hooks went with it", function()
    local stub = loadInterfaces(RIBBON)
    tick(HIDE)
    stub.hook(RIBBON, "ONMOUSEOVER", 1)
    gameribbon.keep()
    stub.load(RIBBON)
    tick(HIDE)
    assert.are.same({ 0, 0, 0 }, alphas(stub))
    getmetatable(stub.bars[RIBBON][1]).__index.isMouseOver = true
    tick(HIDE)
    assert.are.same({ 1, 0.5, 1 }, alphas(stub))
  end)

  it("hides a button the client shows again by the next tick, from the alpha the client gave it", function()
    local stub = loadInterfaces(RIBBON)
    tick(HIDE)
    stub.bars[RIBBON][7].alpha = 0.8
    tick(HIDE)
    assert.are.equal(0, stub.bars[RIBBON][7].alpha)
    tick(SHOW)
    assert.are.equal(0.8, stub.bars[RIBBON][7].alpha)
  end)

  it("has a window style drawn on the window's own alphas, and fades what that leaves", function()
    local stub = loadInterfaces(RIBBON)
    tick(FADE)
    local background = stub.window[64].children[1]
    local seen
    gameribbon.redraw(function()
      seen = background.alpha
      background.alpha = 0.5
    end, { background = 1477 << 16 | 64 })
    assert.are.same({ 1, 0.2 }, { seen, background.alpha })
    tick(SHOW)
    assert.are.equal(0.5, background.alpha)
  end)
end)
