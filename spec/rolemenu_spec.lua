local rolemenu = require("src/rolemenu")

describe("rolemenu", function()
  -- A menu over a member's row, cell, both or neither, and the entries one build of it gets.
  local function build(row, cell)
    local added = {}
    local menu = rolemenu.create({
      row = function()
        return row
      end,
      hovered = function()
        return cell
      end,
      pick = function() end,
      add = function(_, text, _, name)
        added[#added + 1] = text .. "|" .. name
      end,
    })
    return function()
      added = {}
      menu.entry({})
      menu.ready({})
      return added
    end
  end

  it("adds Set role over a cell whose row the game gives no Set team, as for anyone but the leader", function()
    assert.are.same({ "Set role Brunt|Brunt" }, build(nil, "Brunt")())
  end)

  it("adds it once where the game gives the row Set team, on every build of the menu", function()
    local menu = build("Oakhelm", "Oakhelm")
    assert.are.same({ "Set role Oakhelm|Oakhelm" }, menu())
    assert.are.same({ "Set role Oakhelm|Oakhelm" }, menu())
  end)

  it("adds nothing away from the party", function()
    assert.are.same({}, build(nil, nil)())
  end)
end)
