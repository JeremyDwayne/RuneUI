local fake = require("spec/support/fake_ui")
local draw = require("src/ui/draw")
local historywindow = require("src/hud/historywindow")
local mouse = require("spec/support/mouse")
local popupwindow = require("src/ui/popupwindow")
local rig = require("spec/support/optionsrig")
local samples = require("spec/support/samples")
local shades = require("src/options/shades")
local windowpalette = require("src/settings/windowpalette")

local PLAIN = windowpalette.PLAIN

-- All that shows, in the order it was made: where each component is, its colour, and what a canvas has on it.
local function shown()
  local out = {}
  for _, c in ipairs(fake.created) do
    if fake.shown(c) then
      local at = fake.place(c)
      local look =
        { at.x, at.y, c.width or 0, c.height or 0, tostring(c.rgb), tostring(c.alpha or 1), tostring(c.content) }
      out[#out + 1] = table.concat(look, " ") .. " " .. table.concat(c.painted or {}, " ")
    end
  end
  return out
end

-- The colours of a skin with a weapon of the style worn, in the frame colour and the background colour given.
local function skin(frame, background, worn)
  local appearance = samples.appearance()
  appearance.restyleWindows = true
  appearance.windowFrameColour, appearance.windowBackgroundColour = frame, background
  return windowpalette.of(appearance, worn)
end

-- Checks that what open() shows looks the same after a change of skin as it does opened anew in that.
local function follows(name, open, close)
  open()
  fake.collect()
  local plain = shown()
  draw.recolour(skin("blue", "red"))
  local changed = shown()
  close()
  open()
  local anew, different = shown(), 0
  for i, look in ipairs(anew) do
    assert.are.equal(look, changed[i], name)
    different = different + (look ~= plain[i] and 1 or 0)
  end
  assert.is_true(#anew == #changed and different > 20, name)
  close()
  draw.recolour(PLAIN)
end

describe("RuneUI's windows", function()
  local r

  before_each(function()
    fake.reset()
    r = rig.create()
  end)

  after_each(function()
    r.window.shutdown()
    draw.recolour(PLAIN)
  end)

  local function done()
    rig.press("Done")
  end

  it("change with the skin on every page to what they are when opened in it", function()
    local parts, ctx = rig.open(r)
    done()
    for _, p in ipairs(parts) do
      follows(p.page.id .. " " .. p.part.id, function()
        _, ctx = rig.open(r)
        ctx.open(p.page.id, p.tab.id, p.part.id)
        rig.frame()
      end, done)
    end
  end)

  it("change what is open over them, and leave it open", function()
    -- Each page with what to press on it.
    local function over(pageID, press)
      follows(pageID, function()
        rig.open(r, pageID)
        press()
        rig.frame()
      end, function()
        rig.escape()
        done()
      end)
    end
    over("windows", function()
      rig.click("Frame colour")
    end)
    r.saved.setAppearance("playerHealthColour", samples.byHealth({ { 100, "green" }, { 50, "red" } }))
    over("frames", function()
      rig.click("Lifepoints colour")
    end)
    over("frames", function()
      rig.click("Name text")
    end)
    over("frames", function()
      rig.press("Apply to")
    end)
    over("global", function()
      rig.press("Default")
    end)
  end)

  it("change the guided setup on each step", function()
    for step = 1, 3 do
      follows("setup " .. step, function()
        rig.open(r, "global")
        rig.press("Guided setup")
        -- One left on a later step opens on that.
        while not rig.shows(("Set up RuneUI, %d of 3"):format(step)) do
          rig.press("Next")
        end
      end, function()
        rig.escape()
        rig.frame()
      end)
    end
  end)

  it("change the fight history, with a fight open in it", function()
    local saved = samples.fights()
    local history = historywindow.create(r.root, {
      fights = function()
        return saved
      end,
      rate = function()
        return "dps"
      end,
    })
    follows("history", function()
      history.open(1)
    end, history.close)
    draw.recolour(skin("blue", "red"))
    history.open(1)
    local best = "best " .. draw.opaque("accent")
    assert.is_truthy(table.concat(shown(), " "):find(best, 1, true), best)
    history.close()
  end)

  it("change while a colour is dragged in the popup, which stays held", function()
    r.window.shutdown()
    r = rig.create({
      refresh = function()
        draw.recolour(windowpalette.of(r.saved.appearance(), "magic"))
      end,
    })
    r.saved.setAppearance("restyleWindows", true)
    rig.open(r, "windows")
    rig.click("Background colour")
    local before = samples.windowRgb("row")
    rig.hold(
      fake.find(function(c)
        return fake.hasHook(c, "ONCLICK") and c.width == shades.W and c.height == shades.H
      end),
      30,
      -20
    )
    local held = samples.windowRgb("row")
    assert.is_true(held ~= before and rig.shows("Before", "Now"))
    mouse.to(fake.mouse.x + 40, fake.mouse.y)
    rig.frame()
    local moved = samples.windowRgb("row")
    mouse.up()
    rig.frame()
    assert.are.same({ true, moved, true }, { moved ~= held, samples.windowRgb("row"), rig.shows("Before", "Now") })
  end)

  it("follow a weapon swap in Combat style, but for the panel on the game's own ribbon", function()
    draw.recolour(skin("style", "style", "magic"))
    rig.open(r, "global")
    fake.fire("ContentLayerReady", { component = fake.component() })
    local heading, profile = samples.label("Layout"), samples.label("Profile")
    local magic = heading.rgb
    draw.recolour(skin("style", "style", "melee"))
    assert.are.same({ true, PLAIN.accent }, { heading.rgb ~= magic, profile.rgb })
  end)

  it("write nothing for colours they have, and let go of what is destroyed", function()
    rig.open(r, "frames")
    draw.recolour(skin("blue", "red"))
    fake.writes = 0
    draw.recolour(skin("blue", "red"))
    assert.are.equal(0, fake.writes)
    done()
    popupwindow.confirm(r.root, { title = "Sure?", body = "", confirmLabel = "Yes", cancelLabel = "No" }).destroy()
    fake.writes = 0
    draw.recolour(PLAIN)
    assert.are.equal(0, fake.writes)
  end)
end)
