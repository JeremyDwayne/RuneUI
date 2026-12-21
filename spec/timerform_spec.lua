local fake = require("spec/support/fake_ui")
local timerbars = require("src/timerbars")
local timerform = require("src/timerform")

local function pick(name)
  for _, c in ipairs(fake.created) do
    for _, entry in ipairs(c.entries or {}) do
      if entry.label == name and fake.shown(c) then
        fake.hook(c, "ONSELECTIONCHANGED", entry.id, ui.SelectionChangeEvent.SELECTED)
        return
      end
    end
  end
  error("no shown entry " .. name)
end

local function shows(content)
  return fake.find(function(_, d)
    return d.content == content
  end) ~= nil
end

describe("timerform", function()
  before_each(fake.reset)

  it("takes a Show as click only where the page says it lands in view", function()
    local inView = false
    local record = timerbars.read(nil)
    local popup = {
      shows = function()
        return false
      end,
    }
    local form = timerform.create(fake.component(), 0, 300, 0, 280, 32, popup, {
      kind = "aura",
      value = function()
        return record
      end,
      set = function(field, value)
        record[field] = value
      end,
      recent = function()
        return {}
      end,
      addRecent = function() end,
      lands = function()
        return inView
      end,
    })
    form.show()
    fake.press("Bars")
    assert.are.equal("icons", record.show)
    inView = true
    fake.press("Bars")
    assert.are.equal("bars", record.show)
  end)

  it("sets an aura row's colour source, with each combat style's colour while it colours by style", function()
    local record = timerbars.read({ show = "bars" })
    local styles = {}
    local form = timerform.create(fake.component(), 0, 300, 0, 280, 32, { shows = function() end }, {
      kind = "aura",
      value = function()
        return record
      end,
      set = function(field, value)
        record[field] = value
      end,
      styleColour = {
        value = function(name)
          return styles[name] or 0x101010
        end,
        set = function(name, rgb)
          styles[name] = rgb
        end,
      },
      recent = function()
        return {}
      end,
      addRecent = function() end,
    })
    form.show()
    assert.are.same({ 6, false }, { form.rows(), shows("Necromancy") })
    pick("By combat style")
    form.show()
    assert.are.same({ "style", 9, true }, { record.colourBy, form.rows(), shows("Necromancy") })
  end)
end)
