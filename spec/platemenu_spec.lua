local platemenu = require("src/platemenu")

describe("platemenu", function()
  it("adds one entry per name under the mouse, hiding a shown one or showing a hidden one, for each menu", function()
    local known = { npc = { "Aviansie", "Aviansie", "Araxxor" }, player = { "Oakhelm" } }
    local toggled, added = {}, {}
    local function toggle(kind)
      return function(name)
        toggled[#toggled + 1] = kind .. " " .. name
      end
    end
    local menu = platemenu.create({
      find = function(kind, uid)
        local name = known[kind][uid]
        return name, name == "Araxxor"
      end,
      toggle = { npc = toggle("npc"), player = toggle("player") },
      add = function(_, text, action, arg)
        added[#added + 1] = text
        action(arg)
      end,
    })
    menu.entry("npc", 1)
    menu.entry("npc", 2)
    menu.entry("npc", 3)
    menu.entry("npc", 9)
    menu.entry("player", 1)
    menu.entry(nil)
    menu.ready({})
    assert.are.same({ "Hide nameplate Aviansie", "Show nameplate Araxxor", "Hide nameplate Oakhelm" }, added)
    assert.are.same({ "npc Aviansie", "npc Araxxor", "player Oakhelm" }, toggled)
    menu.ready({})
    assert.are.equal(3, #added)
  end)
end)
