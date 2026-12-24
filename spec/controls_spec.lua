local fake = require("spec/support/fake_ui")
local controls = require("src/ui/controls")
local draw = require("src/ui/draw")

describe("controls", function()
  it("steps a stepper's shown number by step inside its bounds and saves each", function()
    fake.reset()
    local savedValues = {}
    local stepper = controls.stepper(fake.component(), 0, 0, 10, 50, 10, function(n)
      savedValues[#savedValues + 1] = n
    end)
    stepper.show(40)
    fake.press("+")
    stepper.show(50)
    fake.press("+")
    fake.press("-")
    assert.are.same({ 50, 50, 40 }, savedValues)
  end)

  it("passes a stepper over numbers that draw the same, and fades a button with none left that way", function()
    fake.reset()
    local savedValues = {}
    local stepper
    stepper = controls.stepper(
      fake.component(),
      0,
      0,
      10,
      19,
      1,
      function(n)
        savedValues[#savedValues + 1] = n
        stepper.show(n)
      end,
      nil,
      function(n)
        return n < 15 and "small" or "large"
      end
    )
    local minus, plus = table.unpack(stepper.buttons)
    stepper.show(13)
    assert.are.same({ controls.FADED, 1 }, { minus.alpha, plus.alpha })
    fake.press("+")
    assert.are.same({ 1, controls.FADED }, { minus.alpha, plus.alpha })
    fake.press("+")
    fake.press("-")
    -- The faded + saved nothing.
    assert.are.same({ 15, 14 }, savedValues)
    stepper.fade(true)
    assert.are.same({ controls.FADED, controls.FADED }, { minus.alpha, plus.alpha })
    stepper.fade(false)
    assert.are.same({ controls.FADED, 1 }, { minus.alpha, plus.alpha })
  end)

  it("marks the chosen place dark gold in a thin gold edge, with a dot and no bright fill", function()
    fake.reset()
    local picker = controls.places(fake.component(), 0, 0, function() end)
    picker.show(3)
    local canvas = fake.find(function(_, d)
      return d.rects ~= nil
    end)
    local widths = {}
    for _, e in ipairs(canvas.rects) do
      if e.x >= 24 and e.y < 10 then
        widths[#widths + 1] = { e.w, e.rgba >> 8 }
      end
    end
    assert.are.same({ { 10, draw.WINDOW.accent }, { 8, draw.WINDOW.pick }, { 4, draw.WINDOW.accent } }, widths)
  end)

  it("chooses nothing as a stepper's field loses focus with the number it shows", function()
    fake.reset()
    local chosen = {}
    local stepper = controls.stepper(fake.component(), 0, 0, 10, 50, 10, function(n)
      chosen[#chosen + 1] = n
    end)
    stepper.show(80)
    local field = fake.find(function(_, d)
      return d.content == "80"
    end)
    local lost = ui.InputFieldActionResult.SUBMIT_ON_FOCUS_LOSS
    fake.hook(field, "ONCONTENTCHANGED", lost, "80")
    fake.hook(field, "ONCONTENTCHANGED", lost, "70")
    assert.are.same({ 50 }, chosen)
  end)

  it("tells what the player types from what the plugin writes, which the client reports as an edit too", function()
    fake.reset()
    local chosen = {}
    local number = controls.numberField(fake.component(), 0, 0, 60, 24, 10, 500, function(n)
      chosen[#chosen + 1] = n
    end, 1)
    local before = controls.edits()
    number.show(376)
    number.clip(true)
    number.clip(false)
    number.show(318)
    assert.are.same({ {}, 0 }, { chosen, controls.edits() - before })
    local typed = ui.InputFieldActionResult.CONTENT_CHANGE
    fake.hook(number.field, "ONCONTENTCHANGED", typed, "31")
    fake.hook(number.field, "ONCONTENTCHANGED", typed, "318")
    assert.are.same({ { 31, 318 }, 2 }, { chosen, controls.edits() - before })
    number.show(318)
    number.show(200)
    assert.are.same({ "200", 2 }, { number.field.content, #chosen })
  end)

  it("counts each edit of a text field, with or without a handler, but not its report on losing focus", function()
    fake.reset()
    local root = fake.component()
    local named = controls.inputField(root, 0, 0, 100, 24, 20)
    local plain = controls.inputField(root, 0, 30, 100, 24, 20)
    local got = nil
    controls.onEdit(named, function(_, _, contents)
      got = contents
    end)
    controls.onEdit(plain)
    local before = controls.edits()
    local results = ui.InputFieldActionResult
    fake.hook(named, "ONCONTENTCHANGED", results.CONTENT_CHANGE, "q")
    fake.hook(plain, "ONCONTENTCHANGED", results.CONTENT_CHANGE, "q")
    assert.are.same({ "q", 2 }, { got, controls.edits() - before })
    fake.hook(named, "ONCONTENTCHANGED", results.SUBMIT_ON_FOCUS_LOSS, "qw")
    assert.are.same({ "qw", 2 }, { got, controls.edits() - before })
  end)

  it("reports a radio choice the player makes and moves the shown choice only when it changes", function()
    fake.reset()
    local chosen = {}
    local radio = controls.radio(
      fake.component(),
      0,
      0,
      300,
      28,
      {
        { id = "up", label = "Up" },
        { id = "down", label = "Down" },
      },
      2,
      function(value)
        chosen[#chosen + 1] = value
      end
    )
    radio.show("up")
    assert.are.equal("Up", fake.chosen(radio.group))
    fake.press("Down")
    radio.show("down")
    fake.writes = 0
    radio.show("down")
    assert.are.same({ { "down" }, 0 }, { chosen, fake.writes })
    radio.show("up")
    assert.are.equal("Up", fake.chosen(radio.group))
  end)

  it("reports a check box the player ticks, and not a tick the plugin shows", function()
    fake.reset()
    local toggled = {}
    local box = controls.check(fake.component(), 0, 0, 24, function(ticked)
      toggled[#toggled + 1] = ticked
    end)
    box.show(true)
    fake.writes = 0
    box.show(true)
    assert.are.same({ true, 0 }, { box.check.value, fake.writes })
    fake.tick(box.check)
    fake.hook(box.check, "ONBUTTONPRESSED", 0, 1)
    assert.are.same({ false }, toggled)
  end)

  it("takes a check box's state from its press, whatever its value reads in the hook", function()
    fake.reset()
    local reported = {}
    local box = controls.check(fake.component(), 0, 0, 24, function(ticked)
      reported[#reported + 1] = ticked
    end)
    -- The press reports ticked while value still reads unticked, then unticked while it reads ticked.
    fake.hook(box.check, "ONBUTTONPRESSED", 1, 0)
    box.check.value = true
    fake.hook(box.check, "ONBUTTONPRESSED", 0, 1)
    assert.are.same({ true, false }, reported)
  end)

  it("unlights a close X when clicked, since its popup closes under the cursor", function()
    fake.reset()
    local closed = false
    local x = controls.closeButton(fake.component(), 0, 0, function()
      closed = true
    end)
    fake.hook(x, "ONMOUSEOVER")
    fake.hook(x, "ONCLICK")
    assert.are.same({ true, "RS3_BTN_MODAL_WINDOW_1_CLOSE_NML" }, { closed, x.sprite })
  end)

  it("shows a dropdown's chosen entry and reports a pick by its own id when ids skip", function()
    fake.reset()
    local picked = {}
    local dropdown = controls.dropdown(fake.component(), 0, 0, 200, 28, function(id)
      picked[#picked + 1] = id
    end)
    dropdown.show({ { id = 1, name = "Default" }, { id = 3, name = "Bossing" }, { id = 7, name = "Slayer" } }, 3)
    assert.are.equal("Bossing", fake.chosen(dropdown.list))
    fake.press("Slayer")
    assert.are.same({ 7 }, picked)
  end)
end)
