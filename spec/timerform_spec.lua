local fake = require("spec/support/fake_ui")
local settingsform = require("src/ui/form")
local timerbars = require("src/settings/timerbars")
local timerform = require("src/options/timerform")

local BOX = { x = 0, y = 0, w = 580, rowH = 32 }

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
    local form = timerform.create(
      fake.component(),
      BOX,
      popup,
      {
        kind = "aura",
        get = function()
          return record
        end,
        set = function(field, value)
          record[field] = value
        end,
      },
      setmetatable({
        lands = function()
          return inView
        end,
      }, { __index = settingsform.STILL })
    )
    form.show()
    fake.press("Bars")
    assert.are.equal("icons", record.show)
    inView = true
    fake.press("Bars")
    assert.are.equal("bars", record.show)
  end)

  it("sets which way an aura row's icons grow while it shows icons, and has no such row for a cooldown bar", function()
    local record = timerbars.read(nil)
    local function open(kind)
      fake.reset()
      local form = timerform.create(fake.component(), BOX, { shows = function() end }, {
        kind = kind,
        get = function()
          return record
        end,
        set = function(field, value)
          record[field] = value
        end,
      })
      form.show()
      return form
    end
    assert.are.same({ BOX.rowH, false }, { open("cooldown").h(), shows("Grow") })
    assert.are.same({ 3 * BOX.rowH, true }, { open("aura").h(), shows("Grow") })
    pick("Both ways")
    assert.are.same({ "center", "down" }, { record.iconGrow, record.grow })
    assert.are.same({ iconGrow = "center" }, timerbars.saving(record))
    record.show = "bars"
    open("aura")
    assert.has_error(function()
      pick("Both ways")
    end)
  end)

  it("sets an aura row's colour source, with each combat style's colour while it colours by style", function()
    local record = timerbars.read({ show = "bars" })
    local styles = {}
    local form = timerform.create(fake.component(), BOX, { shows = function() end }, {
      kind = "aura",
      get = function()
        return record
      end,
      set = function(field, value)
        record[field] = value
      end,
      styleColour = {
        get = function(name)
          return styles[name] or 0x101010
        end,
        set = function(name, rgb)
          styles[name] = rgb
        end,
      },
    })
    form.show()
    assert.are.same({ 10 * BOX.rowH, true }, { form.h(), shows("Necromancy") })
    pick("One colour")
    form.show()
    assert.are.same({ "row", 7 * BOX.rowH, false }, { record.colourBy, form.h(), shows("Necromancy") })
  end)
end)
