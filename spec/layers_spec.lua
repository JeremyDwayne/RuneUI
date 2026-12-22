-- The folders of src from the lowest layer to the highest, as CONTRIBUTING.md lists them.
local LAYERS = { "lib", "data", "track", "settings", "game", "ui", "elements", "hud", "editmode", "options" }

describe("the folders of src", function()
  it("require only their own and those below", function()
    local level, wrong = {}, {}
    for i, folder in ipairs(LAYERS) do
      level[folder] = i
    end
    for file in io.popen("ls src/*/*.lua"):lines() do
      local own = level[file:match("^src/(%a+)/")] or 0
      for folder, module in io.open(file):read("a"):gmatch('require%("src/(%a+)/(%a+)"%)') do
        if (level[folder] or math.huge) > own then
          wrong[#wrong + 1] = file .. " requires " .. folder .. "/" .. module
        end
      end
    end
    assert.are.same({}, wrong)
  end)
end)
