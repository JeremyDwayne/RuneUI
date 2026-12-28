require("spec/support/fake_ui")
local names = require("spec/support/names").id

describe("the client's names", function()
  it("loads every module and opens every page with no sprite or item name left in the client", function()
    local whole = _G.id
    local lacking = setmetatable({}, getmetatable(names.Sprite))
    _G.id = setmetatable({ Sprite = lacking, Obj = lacking }, {
      __index = function(_, kind)
        return names[kind] or whole[kind]
      end,
    })
    local kept, errors = {}, {}
    for file in io.popen("ls src/*/*.lua spec/support/optionsrig.lua spec/support/samples.lua"):lines() do
      local module = file:match("^(.*)%.lua$")
      kept[module], package.loaded[module] = package.loaded[module] or false, nil
    end
    for module in pairs(kept) do
      local ok, err = pcall(require, module)
      errors[#errors + 1] = not ok and module .. ": " .. tostring(err) or nil
    end
    local rig = require("spec/support/optionsrig")
    local parts, context = rig.open(rig.create())
    for _, at in ipairs(parts) do
      local ok, err = pcall(function()
        context.open(at.page.id, at.tab.id, at.part.id)
        rig.frame()
      end)
      errors[#errors + 1] = not ok and at.part.id .. ": " .. tostring(err) or nil
    end
    for module, was in pairs(kept) do
      package.loaded[module] = was or nil
    end
    _G.id = whole
    assert.are.same({}, errors)
  end)
end)
