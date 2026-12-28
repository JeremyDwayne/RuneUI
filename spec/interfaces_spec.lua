local names = require("spec/support/names").id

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
    local saved = names.Component[name]
    names.Component[name] = nil
    local missing = load().missing
    names.Component[name] = saved
    assert.are.same({ "Component." .. name }, missing)
  end)

  it("starts without a window frame's piece the client lacks", function()
    local saved = names.Sprite.RS3_LEGACY_CHILD_FRAME_SIDE
    names.Sprite.RS3_LEGACY_CHILD_FRAME_SIDE = nil
    local interfaces = load()
    names.Sprite.RS3_LEGACY_CHILD_FRAME_SIDE = saved
    local sides = interfaces.FRAME_SIDES
    assert.are.same({}, interfaces.missing)
    assert.are.same({ true, nil, nil }, { sides[id.Sprite.RS3_CHILD_FRAME_SIDE], sides[saved], sides[-1] })
  end)
end)
