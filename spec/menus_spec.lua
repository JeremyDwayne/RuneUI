local menus = require("src/game/menus")

describe("menus.role", function()
  -- A menu over a member's row, cell, both or neither, and the entries one build of it gets.
  local function build(row, cell)
    local added = {}
    local menu = menus.role({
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

describe("menus.plates", function()
  it("adds one entry per name under the mouse, hiding a shown one or showing a hidden one, for each menu", function()
    local known = { npc = { "Aviansie", "Aviansie", "Araxxor" }, player = { "Oakhelm" } }
    local toggled, added = {}, {}
    local function toggle(kind)
      return function(name)
        toggled[#toggled + 1] = kind .. " " .. name
      end
    end
    local menu = menus.plates({
      read = function(e)
        return e.kind, e.uid
      end,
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
    menu.entry({ kind = "npc", uid = 1 })
    menu.entry({ kind = "npc", uid = 2 })
    menu.entry({ kind = "npc", uid = 3 })
    menu.entry({ kind = "npc", uid = 9 })
    menu.entry({ kind = "player", uid = 1 })
    menu.entry({})
    menu.ready({})
    assert.are.same({ "Hide nameplate Aviansie", "Show nameplate Araxxor", "Hide nameplate Oakhelm" }, added)
    assert.are.same({ "npc Aviansie", "npc Araxxor", "player Oakhelm" }, toggled)
    menu.ready({})
    assert.are.equal(3, #added)
  end)
end)

local NAMES = { [14766] = "Incite Fear", [30098] = "Bloated", [26466] = "Antifire", [14228] = "Barricade" }

describe("menus.hide", function()
  it(
    "adds Hide for the icon Shift hovers, which hides it in its row, untracks it or takes it off the added row",
    function()
      local hovered, onAdded = {}, nil
      local elements = {}
      for _, name in ipairs({ "combatBuffs", "upkeepBuffs", "targetDebuffs", "playerDebuffs" }) do
        elements[name] = {
          inUse = true,
          hovered = function()
            return hovered[name], 1
          end,
        }
      end
      local calls, added, changed = {}, {}, 0
      local menu = menus.hide({
        saved = {
          setBuffCategory = function(sprite, category)
            calls[#calls + 1] = sprite .. " " .. category
          end,
          setTracked = function(kind, sprite, on)
            calls[#calls + 1] = kind .. " " .. sprite .. " " .. tostring(on)
          end,
          setInBuffRow = function(name, entry, on)
            calls[#calls + 1] = name .. " " .. entry .. " " .. tostring(on)
          end,
        },
        elements = elements,
        added = {
          hovered = function()
            if onAdded ~= nil then
              return "buffs1", onAdded.entry, onAdded.model
            end
          end,
        },
        info = function(sprite)
          return { name = NAMES[sprite] }
        end,
        add = function(_, text, action, arg)
          added[#added + 1] = text
          action(arg)
        end,
        changed = function()
          changed = changed + 1
        end,
      })
      menu.ready({})
      for _, step in ipairs({
        { row = "combatBuffs", model = { sprite = 14766 } },
        { row = "targetDebuffs", model = { sprite = 30098 } },
        -- A missing Keep up buff is set on the Buffs page.
        { row = "upkeepBuffs", model = { sprite = 26466, missing = true } },
      }) do
        hovered[step.row] = step.model
        menu.ready({})
        hovered[step.row] = nil
      end
      onAdded = { entry = "DEFENCE_BARRICADE", model = { sprite = 14228 } }
      menu.ready({})
      onAdded.model = { sprite = 14228, missing = true }
      menu.ready({})
      assert.are.same({ "Hide Incite Fear", "Hide Bloated", "Hide Barricade" }, added)
      assert.are.same({ "14766 hidden", "target 30098 false", "buffs1 DEFENCE_BARRICADE false" }, calls)
      assert.are.equal(3, changed)
    end
  )
end)

describe("menus.bookFilter", function()
  it("offers the filter and the list once each over the prayer window's filter button, and nowhere else", function()
    local prayer = { noun = "prayers" }
    local on, listed, added = false, nil, {}
    local menu = menus.bookFilter({
      page = function(e)
        return e.isFilter and prayer or nil
      end,
      isOn = function()
        return on
      end,
      flip = function()
        on = not on
      end,
      list = function(page)
        listed = page
      end,
      add = function(_, text, action, arg)
        added[#added + 1] = text
        action(arg)
      end,
    })
    menu.entry({ isFilter = true })
    menu.entry({ isFilter = true })
    menu.ready({})
    menu.entry({})
    menu.ready({})
    assert.are.same({ "Turn on RuneUI filter", "Choose prayers" }, added)
    assert.are.same({ true, prayer }, { on, listed })
    menu.entry({ isFilter = true })
    menu.ready({})
    assert.are.equal("Turn off RuneUI filter", added[3])
  end)

  it("adds nothing while page gives false, as it does with the filters switched off", function()
    local menu = menus.bookFilter({
      page = function()
        return false
      end,
    })
    menu.entry({})
    menu.ready({})
  end)
end)
