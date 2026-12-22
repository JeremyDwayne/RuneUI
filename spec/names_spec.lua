require("spec/support/fake_ui")
local names = require("spec/support/names").id

describe("the client's names", function()
  it("loads every module with no sprite or item name left in the client", function()
    local whole = _G.id
    _G.id = setmetatable({ Sprite = {}, Obj = {} }, {
      __index = function(_, kind)
        return names[kind] or whole[kind]
      end,
    })
    local kept, errors = {}, {}
    for file in io.popen("ls src"):lines() do
      local module = "src/" .. file:match("^(.*)%.lua$")
      kept[module], package.loaded[module] = package.loaded[module] or false, nil
    end
    for module in pairs(kept) do
      local ok, err = pcall(require, module)
      errors[#errors + 1] = not ok and module .. ": " .. tostring(err) or nil
    end
    for module, was in pairs(kept) do
      package.loaded[module] = was or nil
    end
    _G.id = whole
    assert.are.same({}, errors)
  end)
end)
