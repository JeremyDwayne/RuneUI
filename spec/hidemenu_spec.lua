local hidemenu = require("src/hidemenu")

local NAMES = { [14766] = "Incite Fear", [30098] = "Bloated", [26466] = "Antifire", [14228] = "Barricade" }

describe("hidemenu", function()
  it(
    "adds Hide for the icon Shift hovers, which hides it in its row, untracks it or takes it from its group",
    function()
      local hovered, group = {}, nil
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
      local menu = hidemenu.create({
        saved = {
          setAuraCategory = function(sprite, category)
            calls[#calls + 1] = sprite .. " " .. category
          end,
          setTracked = function(kind, sprite, on)
            calls[#calls + 1] = kind .. " " .. sprite .. " " .. tostring(on)
          end,
          setInBuffGroup = function(name, entry, on)
            calls[#calls + 1] = name .. " " .. entry .. " " .. tostring(on)
          end,
        },
        elements = elements,
        groups = {
          hovered = function()
            if group ~= nil then
              return "buffs1", group.entry, group.model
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
      group = { entry = "DEFENCE_BARRICADE", model = { sprite = 14228 } }
      menu.ready({})
      assert.are.same({ "Hide Incite Fear", "Hide Bloated", "Hide Barricade" }, added)
      assert.are.same({ "14766 hidden", "target 30098 false", "buffs1 DEFENCE_BARRICADE false" }, calls)
      assert.are.equal(3, changed)
    end
  )
end)
