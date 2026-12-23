describe("interfaces", function()
  local function load()
    package.loaded["src/game/interfaces"] = nil
    return require("src/game/interfaces")
  end

  after_each(function()
    package.loaded["src/game/interfaces"] = nil
  end)

  it("finds every name it needs in the client's id tables", function()
    assert.are.same({}, load().missing)
  end)

  it("lists each name the client lacks", function()
    local name = "TOPLEVEL_V2_TARGET_INFO__NAME"
    local ids = getmetatable(id.Component).__index
    local saved = ids[name]
    ids[name] = nil
    local missing = load().missing
    ids[name] = saved
    assert.are.same({ "Component." .. name }, missing)
  end)

  it("starts without a window frame's piece the client lacks", function()
    local sprites = getmetatable(id.Sprite).__index
    local saved = sprites.RS3_LEGACY_CHILD_FRAME_SIDE
    sprites.RS3_LEGACY_CHILD_FRAME_SIDE = nil
    local interfaces = load()
    sprites.RS3_LEGACY_CHILD_FRAME_SIDE = saved
    assert.are.same({ {}, true, nil }, {
      interfaces.missing,
      interfaces.FRAME_SIDES[id.Sprite.RS3_CHILD_FRAME_SIDE],
      interfaces.FRAME_SIDES[saved],
    })
  end)
end)
