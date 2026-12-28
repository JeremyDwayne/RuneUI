local fake = require("spec/support/fake_ui")
local draw = require("src/ui/draw")
local historywindow = require("src/hud/historywindow")
local mouse = require("spec/support/mouse")
local ownskin = require("src/ui/ownskin")
local popupwindow = require("src/ui/popupwindow")
local rig = require("spec/support/optionsrig")
local samples = require("spec/support/samples")
local windowpalette = require("src/settings/windowpalette")

local PLAIN = windowpalette.PLAIN

describe("ownskin", function()
  local r, worn

  -- The options window over the default settings, whose skin RuneUI's windows take on a weapon of the style worn, as
  -- main.lua has them.
  before_each(function()
    fake.reset()
    worn = "magic"
    r = rig.create({
      refresh = function()
        ownskin.wear(windowpalette.of(r.saved.appearance(), worn))
      end,
    })
    r.saved.setAppearance("restyleWindows", true)
    r.saved.setAppearance("windowFrameColour", "game")
    r.saved.setAppearance("windowBackgroundColour", "game")
  end)

  after_each(function()
    r.window.shutdown()
    ownskin.wear(PLAIN)
    ownskin.frame()
  end)

  -- Saves field as value, then has the HUD redraw, and a frame.
  local function set(field, value)
    r.saved.setAppearance(field, value)
    r.deps.refresh()
    rig.frame()
  end

  -- How many parts of the open windows show in colour.
  local function count(colour)
    local n = 0
    for _, c in ipairs(fake.created) do
      n = n + (fake.shown(c) and c.rgb == colour and 1 or 0)
    end
    return n
  end

  it("builds the options window again in new colours, on the same part and in the same place", function()
    rig.open(r, "frames")
    rig.press("Target")
    local at = fake.place(samples.label("RuneUI"))
    assert.is_true(count(PLAIN.row) > 0)
    set("windowBackgroundColour", "blue")
    assert.are.same({ 0, true }, { count(PLAIN.row), count(draw.WINDOW.row) > 0 })
    assert.are_not.equal(PLAIN.row, draw.WINDOW.row)
    assert.is_true(samples.chosen(samples.label("Target")))
    assert.are.same(at, fake.place(samples.label("RuneUI")))
    fake.writes = 0
    rig.frame()
    r.deps.refresh()
    rig.frame()
    assert.are.equal(0, fake.writes)
  end)

  it("leaves nothing on any page in the game's colours", function()
    r.saved.setAppearance("windowFrameColour", "blue")
    set("windowBackgroundColour", "red")
    local parts, ctx = rig.open(r)
    for _, p in ipairs(parts) do
      ctx.open(p.page.id, p.tab.id, p.part.id)
      rig.frame()
      for _, name in ipairs({ "panel", "row", "rowAlt", "button", "bronze", "pick", "line", "edge" }) do
        assert.are.equal(0, count(PLAIN[name]), p.page.id .. " " .. p.part.id .. " " .. name)
      end
    end
  end)

  it("keeps the panel on the game's own ribbon in the game's gold", function()
    rig.open(r, "global")
    set("windowFrameColour", "blue")
    fake.fire("ContentLayerReady", { component = fake.component() })
    assert.are_not.equal(PLAIN.accent, draw.WINDOW.accent)
    assert.are.equal(PLAIN.accent, samples.label("Profile").rgb)
  end)

  it("follows a weapon swap in Combat style", function()
    set("windowFrameColour", "style")
    rig.open(r, "global")
    local magic = draw.WINDOW.accent
    worn = "melee"
    r.deps.refresh()
    rig.frame()
    assert.are_not.equal(magic, draw.WINDOW.accent)
    assert.are.same({ 0, draw.WINDOW.accent }, { count(magic), samples.label("Layout").rgb })
  end)

  it("waits for what is typed, held or open over the window, as building it again would take that away", function()
    set("windowBackgroundColour", "blue")
    rig.open(r, "windows")
    -- Checks that a change of colour once start has run waits until finish has.
    local function waits(start, finish)
      start()
      local before = draw.WINDOW.row
      set("windowBackgroundColour", r.saved.appearance().windowBackgroundColour == "red" and "blue" or "red")
      assert.are.equal(before, draw.WINDOW.row)
      finish()
      rig.frame()
      assert.are_not.equal(before, draw.WINDOW.row)
      assert.are.equal(0, count(before))
    end

    local field
    waits(function()
      field = samples.onRow("Background opacity", function(c)
        return fake.hasHook(c, "ONCONTENTCHANGED")
      end)[1]
      fake.hook(field, "ONCONTENTCHANGED", ui.InputFieldActionResult.CONTENT_CHANGE, "5")
    end, function()
      fake.hook(field, "ONCONTENTCHANGED", ui.InputFieldActionResult.SUBMIT, "50")
    end)
    -- A field gone with its page, still being typed in, holds nothing up.
    waits(function()
      field = samples.onRow("Background opacity", function(c)
        return fake.hasHook(c, "ONCONTENTCHANGED")
      end)[1]
      fake.hook(field, "ONCONTENTCHANGED", ui.InputFieldActionResult.CONTENT_CHANGE, "5")
    end, function()
      rig.open(r, "windows")
    end)
    waits(function()
      local at = fake.place(samples.label("RuneUI"))
      mouse.to(at.x + 40, at.y + 10)
      mouse.down()
    end, mouse.up)
    waits(function()
      rig.click("Frame colour")
    end, rig.escape)
    -- Going back to the colours it wears leaves nothing to wait for.
    local row, background = draw.WINDOW.row, r.saved.appearance().windowBackgroundColour
    rig.click("Frame colour")
    set("windowBackgroundColour", "gold")
    set("windowBackgroundColour", background)
    rig.escape()
    rig.frame()
    assert.are.equal(row, draw.WINDOW.row)
    local dialog
    waits(function()
      dialog = popupwindow.confirm(r.root, { title = "Sure?", body = "", confirmLabel = "Yes", cancelLabel = "No" })
    end, function()
      dialog.destroy()
    end)
  end)

  it("builds the guided setup again on the step it shows", function()
    rig.open(r, "global")
    rig.press("Guided setup")
    rig.press("Next")
    local at = fake.place(samples.label("Set up RuneUI, 2 of 3"))
    set("restyleWindows", true)
    set("windowBackgroundColour", "red")
    assert.are_not.equal(PLAIN.row, draw.WINDOW.row)
    assert.are.same(at, fake.place(samples.label("Set up RuneUI, 2 of 3")))
    for _, name in ipairs({ "row", "rowAlt", "line", "bronze", "button" }) do
      assert.are.equal(0, count(PLAIN[name]), name)
    end
  end)

  it("builds the fight history again beside the options, each still over what it was over", function()
    local history = historywindow.create(r.root, {
      fights = function()
        return {
          list = function()
            return {}
          end,
        }
      end,
      rate = function()
        return "dps"
      end,
    })
    history.open()
    rig.open(r, "global")
    history.open()
    set("windowBackgroundColour", "red")
    assert.are.equal(0, count(PLAIN.row))
    assert.is_true(fake.above(samples.label("Fight history"), samples.label("RuneUI")))
    assert.is_not_nil(samples.label("0 of 50 fights"))
    history.close()
  end)
end)
