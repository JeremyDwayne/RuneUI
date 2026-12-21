local fake = require("spec/support/fake_ui")
local timerbars = require("src/timerbars")
local timerform = require("src/timerform")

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
end)
