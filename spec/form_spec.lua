local fake = require("spec/support/fake_ui")
local form = require("src/ui/form")
local labels = require("src/settings/labels")
local style = require("src/settings/style")

-- The window's body text in points.
local BODY = 13

describe("form", function()
  before_each(fake.reset)

  it("fits every colour's name in its box, beside a square of the colour", function()
    local closed = {
      shows = function()
        return false
      end,
    }
    -- The width of a row's box and of a highlight's on the Style page, with the longest names each can show.
    for w, names in pairs({
      [150] = { "Combat style", "Same as row", "Match HUD", "By health", "Style 99%", "#DDDDDD" },
      [128] = { "Charcoal", "#DDDDDD" },
    }) do
      for _, name in ipairs(names) do
        fake.reset()
        local box = form.swatch(fake.component(), 40, 10, closed, {
          boxW = w,
          choices = style.COLOURS,
          get = function()
            return "red"
          end,
          rgbOf = style.colourRgb,
          summary = function()
            return name
          end,
        })
        box.show()
        local text = fake.find(function(_, d)
          return d.content == name
        end)
        local square = fake.find(function(_, d)
          return d.rects ~= nil
        end)
        assert.are.equal(square.width, square.height)
        assert.is_true(square.x + square.width < text.x and text.x + text.width < 40 + w)
        assert.are.equal(name, labels.cut(name, text.width, BODY))
      end
    end
  end)
end)
