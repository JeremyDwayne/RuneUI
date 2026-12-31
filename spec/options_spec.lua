-- RuneUI's options in the game: the window, the dialogs and edit mode src/options/options opens, and the ribbon panel.
local fake = require("spec/support/fake_ui")
local draw = require("src/ui/draw")
local grab = require("src/ui/grab")
local mouse = require("spec/support/mouse")
local ribbon = require("src/options/ribbon")
local rig = require("spec/support/optionsrig")
local samples = require("spec/support/samples")
local tileborder = require("src/settings/tileborder")

-- Options that note what they tell main.lua, over changes to what it gives them, and those notes.
local function told(changes)
  local seen, r = { refreshed = 0, profiles = 0, configuring = {} }, nil
  local deps = {
    refresh = function()
      seen.refreshed = seen.refreshed + 1
    end,
    reloadHud = function()
      seen.profiles = seen.profiles + 1
    end,
    configured = function()
      seen.configuring[#seen.configuring + 1] = r.window.configuring()
    end,
  }
  for name, value in pairs(changes or {}) do
    deps[name] = value
  end
  r = rig.create(deps)
  return r, seen
end

-- The ribbon panel on a new layer, as the client builds it. Returns the layer.
local function panel()
  local layer = fake.component()
  fake.fire("ContentLayerReady", { component = layer })
  return layer
end

local function ticked(label)
  return fake.tickBeside(label).value == true
end

describe("options", function()
  before_each(fake.reset)

  it("tells main.lua as the window and edit mode open and close", function()
    local r, seen = told()
    r.window.open()
    fake.press("Edit mode")
    rig.escape()
    assert.are.same({ true, false, true, false }, seen.configuring)
  end)

  it("opens edit mode, whose Done brings back the window only when that opened it", function()
    local r = rig.create()
    r.window.open("party")
    fake.press("Edit mode")
    assert.are.same({ true, false }, { r.window.editing(), rig.shows("Reset HUD") })
    fake.press("Done")
    assert.is_false(r.window.editing())
    assert.is_true(samples.chosen(samples.label("Party frames")))
    -- As from the minimap button's menu, twice.
    r.window.edit()
    r.window.edit()
    assert.are.same({ true, false }, { r.window.editing(), rig.shows("Reset HUD") })
    fake.press("Done")
    assert.are.same({ false, false }, { r.window.editing(), r.window.configuring() })
  end)

  it("leaves edit mode as the window opens, since that covers the HUD", function()
    local r = rig.create()
    r.window.edit()
    r.window.open("party")
    assert.are.same({ false, true }, { r.window.editing(), rig.shows("Reset HUD") })
    rig.escape()
    assert.is_false(r.window.configuring())
  end)

  it("shows another profile's grid in edit mode once the ribbon puts it in use, dropping an open question", function()
    local r = rig.create()
    r.saved.newProfile()
    r.saved.setSnap(false)
    panel()
    r.window.edit()
    fake.press("Reset positions")
    assert.is_true(rig.shows("Snap off"))
    fake.press("Default")
    assert.are.same({ true, false }, { rig.shows("Snap on"), rig.shows("Reset positions?") })
  end)

  it("closes what is on top on Esc, and the window last", function()
    local tooltip = true
    local r = rig.create({
      escape = function()
        local was = tooltip
        tooltip = false
        return was
      end,
    })
    r.window.open("frames")
    rig.escape()
    assert.is_true(r.window.configuring())
    rig.type("Search settings", "bar")
    rig.escape()
    assert.are.same({ false, true }, { rig.shows("Open"), r.window.configuring() })
    -- What each button opens, by something only that shows.
    for button, words in pairs({ ["Reset HUD"] = "Reset Default?", Reset = "Reset Player" }) do
      rig.press(button)
      assert.is_true(rig.shows(words), button)
      rig.escape()
      assert.are.same({ false, true }, { rig.shows(words), r.window.configuring() }, button)
    end
    -- A colour opens over what is behind a gear.
    rig.click("Name text")
    rig.click("Text colour")
    assert.is_true(rig.shows("Position", "Recent"))
    rig.escape()
    assert.are.same({ true, false }, { rig.shows("Position"), rig.shows("Recent") })
    rig.escape()
    assert.is_false(rig.shows("Position"))
    rig.escape()
    assert.is_false(r.window.configuring())
  end)

  it("puts back what is held on Esc, before anything closes", function()
    local r = rig.create({
      escape = function()
        return true
      end,
    })
    r.saved.profiles().add("Zuk")
    r.window.open("profiles")
    local y = rig.row("Default").y
    rig.holdRow("Default", 28)
    assert.are.equal(y + 28, rig.row("Default").y)
    rig.escape()
    assert.are.equal(y, rig.row("Default").y)
  end)

  it("has a gear for the border of a frame but for one with no colour or size", function()
    local r = rig.create()
    r.window.open("frames")
    local gears = {}
    for i, choice in ipairs({ "Stone and gold", "Square", "Game frame", "None" }) do
      rig.pick("Border", choice)
      gears[i] = #samples.onRow("Border", function(c)
        return fake.hasHook(c, "ONCLICK")
      end)
    end
    assert.are.same({ 1, 1, 0, 0 }, gears)
  end)

  it("writes a border's size in its popup as it draws, in a frame with no room for all of it", function()
    local r = rig.create()
    r.saved.setAppearance("playerHeight", 30)
    r.saved.setAppearance("playerBorder", tileborder.new(0xffffff, 8, false, true))
    r.window.open("frames")
    rig.click("Border")
    local function size()
      return samples.onRow("Border size", function(c)
        return tonumber(c.content) ~= nil
      end)[1].content
    end
    local read = { size() }
    for i, sign in ipairs({ "-", "+", "+" }) do
      fake.hook(
        samples.onRow("Border size", function(c)
          return c.label == sign
        end)[1],
        "ONBUTTONPRESSED",
        0,
        1
      )
      rig.frame()
      read[i + 1] = size()
    end
    assert.are.same({ "6", "5", "6", "6" }, read)
  end)

  it("marks the box of a colour while its popup is open", function()
    local r = rig.create()
    r.window.open("frames")
    local function marked()
      return #rig.all(function(c)
        return c.rgb == samples.windowRgb("ring") and fake.hasHook(c, "ONCLICK")
      end)
    end
    local out = { marked() }
    rig.click("Lifepoints colour")
    out[2] = marked()
    rig.escape()
    rig.frame()
    out[3] = marked()
    assert.are.same({ 0, 1, 0 }, out)
  end)

  it("puts another profile in use from the ribbon and the sidebar, staying on the page", function()
    local r, seen = told()
    local list = r.saved.profiles()
    r.saved.newProfile()
    local ribbonLayer = panel()
    fake.press("Default")
    assert.are.same({ 1, 1 }, { list.active(), seen.profiles })
    ribbonLayer:Destroy()
    r.window.open("party")
    fake.press("Default")
    fake.press("Default copy")
    -- A pick is put in use on the next frame, as it builds the list it was made in again.
    assert.are.equal(1, list.active())
    rig.frame()
    assert.are.same({ 2, 2 }, { list.active(), seen.profiles })
    assert.is_true(samples.chosen(samples.label("Party frames")))
    assert.is_true(rig.shows("Default copy"))
  end)

  it("puts back what is held in the profile it is from, before another is in use", function()
    local r = rig.create()
    r.saved.newProfile()
    panel()
    local area, from = fake.component(), nil
    grab
      .hold(area, {
        press = function() end,
        cancel = function()
          from = r.saved.profiles().active()
        end,
      })
      .rest(0, 0, 10, 10)
    fake.hook(area, "ONCLICK", 1, 1)
    fake.press("Default")
    assert.are.same({ 2, 1 }, { from, r.saved.profiles().active() })
  end)

  it(
    "lists the profiles in their new order everywhere once one is dragged, in the sidebar under their group",
    function()
      local r = rig.create()
      r.saved.newProfile()
      r.saved.profiles().groups.add("Bossing")
      panel()
      r.window.open("profiles")
      rig.dragRow("Default", 70)
      local dropdown = fake.find(function(_, d)
        return d.entries ~= nil and d.entries[1].label == "Default copy"
      end)
      assert.are.equal("Default", dropdown.entries[2].label)
      r.window.open("global")
      rig.press("Default copy", 2)
      local heading, last = samples.label("Bossing"), samples.label("Default")
      assert.is_true(fake.place(heading).y < fake.place(last).y)
    end
  )

  it("lets go of the ribbon's last panel as the client builds the next, as the client keeps its callbacks", function()
    local r = rig.create()
    local last = panel()
    local open = fake.find(function(_, d)
      return d.parent == last and d.label == "Options"
    end)
    last:Destroy()
    panel()
    fake.hook(open, "ONBUTTONPRESSED")
    assert.is_false(r.window.configuring())
    fake.press("Options")
    assert.is_true(r.window.configuring())
  end)

  it("switches fading and the minimap button from the ribbon, saving, and shows what is saved", function()
    local r, seen = told()
    local layer = panel()
    assert.are.same(
      { false, true, true },
      { ticked("Out of combat"), ticked("Action bar fading"), ticked("Minimap button") }
    )
    for _, switch in ipairs(ribbon.SWITCHES) do
      fake.press(switch.label)
    end
    local a = r.saved.appearance()
    assert.are.same({ "fade", false, false, 3 }, { a.outOfCombat, a.fadeBars, a.minimapButton, seen.refreshed })
    layer:Destroy()
    panel()
    assert.are.same(
      { true, false, false },
      { ticked("Out of combat"), ticked("Action bar fading"), ticked("Minimap button") }
    )
    fake.press("Out of combat")
    assert.are.equal("show", r.saved.appearance().outOfCombat)
  end)

  it("flips a ribbon switch from the minimap button's menu, whose entry reads what a pick will do", function()
    local r, seen = told()
    panel()
    local function texts()
      local list = {}
      for i, entry in ipairs(ribbon.menu(r.saved.appearance())) do
        list[i] = entry.text
      end
      return list
    end
    assert.are.same(
      { "Edit mode", "Turn on out of combat fading", "Turn off action bar fading", "Hide minimap button" },
      texts()
    )
    -- The client builds the menu every frame, so its list is made once.
    assert.are.equal(ribbon.menu(r.saved.appearance()), ribbon.menu(r.saved.appearance()))
    for _, switch in ipairs(ribbon.SWITCHES) do
      r.window.flip(switch)
    end
    assert.are.same(
      { "Edit mode", "Turn off out of combat fading", "Turn on action bar fading", "Show minimap button" },
      texts()
    )
    assert.are.same({ true, false, 3 }, { ticked("Out of combat"), ticked("Action bar fading"), seen.refreshed })
  end)

  it("shows a ribbon switch on the page open, and saves from there once the client has closed the ribbon", function()
    local r = rig.create()
    local layer = panel()
    r.window.open("global")
    rig.press("Minimap button")
    fake.find(function(c, d)
      d.dead = fake.parentOf(c) == layer
      return false
    end)
    layer:Destroy()
    assert.is_false(ticked("Minimap button"))
    rig.press("Minimap button")
    assert.is_true(r.saved.appearance().minimapButton)
  end)

  it("builds nothing until it opens, and leaves nothing once it closes", function()
    local r = rig.create()
    local hud = fake.live(r.root)
    panel()
    rig.escape()
    rig.frame()
    assert.are.equal(hud, fake.live(r.root))
    fake.press("Options")
    for _, page in ipairs({ "Profiles", "Cooldown manager", "Buffs and debuffs", "Nameplates" }) do
      rig.press(page)
    end
    rig.type("Search settings", "bar")
    fake.press("Done")
    assert.are.equal(hud, fake.live(r.root))
  end)

  it("opens on the page asked for, or on the page, tab and part and at the place it closed", function()
    local r = rig.create()
    -- The hit area over the window's title, which the X is right of.
    local function title()
      return fake.find(function(c)
        return c.width > 500 and fake.hasHook(c, "ONRELEASE")
      end)
    end
    r.window.open("cooldowns")
    rig.press("Major")
    rig.press("Utility")
    local x, y = title().x, title().y
    fake.mouse.x, fake.mouse.y = x + 20, y + 10
    fake.hook(title(), "ONCLICK", 20, 10)
    fake.mouse.x = x + 120
    rig.frame()
    fake.hook(title(), "ONRELEASE")
    fake.press("Done")
    r.window.open()
    assert.are.same({ x + 100, y }, { title().x, title().y })
    assert.is_true(rig.shows("Utility", "Enable bar"))
    r.window.open("party")
    assert.is_true(samples.chosen(samples.label("Party frames")))
    assert.is_false(rig.shows("Enable bar"))
    r.window.open("books", "prayer")
    assert.is_true(samples.chosen(samples.label("Prayer")))
  end)

  it("draws at the size its slider is let go at with its top right corner in place, no larger than the game", function()
    local r = rig.create()
    -- The window's scale, and the right and the top of its frame in pixels.
    local function placed()
      local c = fake.parentOf(fake.parentOf(samples.label("Window size")))
      local at = fake.place(c)
      return { draw.scaleOf(c), at.x + c.width, at.y }
    end
    r.window.open("party")
    local _, right, top = table.unpack(placed())
    -- From the middle of its handle at 100% to 125%.
    local name = samples.label("Window size")
    local at = fake.place(name)
    local x, y = at.x + name.width + 46, at.y + name.height // 2
    mouse.drag(x, y, x + 34, y, rig.frame)
    assert.are.same({ 125, { 1.25, right, top } }, { r.saved.windowScale(), placed() })
    assert.is_true(samples.chosen(samples.label("Party frames")))
    -- What opens over it draws at its size too, and it closes with nothing left behind.
    fake.press("Reset HUD")
    assert.are.equal(1.25, draw.scaleOf(samples.label("Ticked modules are reset.")))
    rig.escape()
    rig.escape()
    -- One saved on a larger screen draws at the largest that fits, and stays saved.
    r.saved.setWindowScale(200)
    r.window.open()
    assert.are.same({ 200, 1.55 }, { r.saved.windowScale(), placed()[1] })
    assert.is_true(rig.shows("155%"))
  end)

  it("shows the whole check box of a page at each size of the window, as large as the rest of it", function()
    local r = rig.create()
    for _, percent in ipairs({ 75, 100, 150 }) do
      r.saved.setWindowScale(percent)
      for page, label in pairs({ frames = "Enable frame", party = "Enable party frames", bars = "Enable bar" }) do
        r.window.open(page)
        rig.frame()
        local check = fake.tickBeside(label)
        assert.is_true(check.x + check.width - check.buttonSize >= 0, page .. " at " .. percent)
        assert.are.equal(check.height, check.buttonSize, page .. " at " .. percent)
      end
    end
  end)

  it("puts back the modules ticked in Reset HUD, to the template picked", function()
    local r = rig.create()
    local saved = r.saved
    saved.setAppearance("playerWidth", 300)
    saved.setAppearance("textStep", 2)
    saved.setPosition("player", { x = 10, y = -20, anchorX = 0.5, anchorY = 1 })
    r.window.open()
    rig.press("Reset HUD")
    assert.is_true(fake.tickBeside("Positions").value)
    fake.press("Deselect all")
    fake.press("Endgame")
    assert.are.same({ true, 300 }, { rig.shows("Reset Default?"), saved.appearance().playerWidth })
    fake.press("Select all")
    fake.press("Global settings", 2)
    fake.press("Positions")
    fake.press("Endgame")
    assert.are.same({ false, 220, 2, 10 }, {
      rig.shows("Reset Default?"),
      saved.appearance().playerWidth,
      saved.appearance().textStep,
      saved.positions().player.x,
    })
    assert.is_true(r.window.configuring())
  end)

  it("resets positions once that is confirmed, and drops the question as edit mode closes", function()
    local r = rig.create()
    r.saved.setPosition("player", { x = 10, y = -20, anchorX = 0.5, anchorY = 1 })
    r.window.edit()
    fake.press("Reset positions")
    fake.press("Done")
    assert.is_false(rig.shows("Reset positions?"))
    r.window.edit()
    fake.press("Reset positions")
    fake.press("Cancel")
    assert.are.equal(10, r.saved.positions().player.x)
    fake.press("Reset positions")
    fake.press("Reset positions", 2)
    assert.are_not.equal(10, r.saved.positions().player.x)
  end)

  it("opens each of its dialogs in its middle, wherever it is on a larger game window", function()
    local r = rig.create()
    -- How far past the middle of the window the dialog under title is, across and down. The button that opens a dialog
    -- can read the same, and is made before it.
    local function off(title)
      local titles = rig.all(function(c)
        return c.content == title
      end)
      local box = fake.parentOf(titles[#titles])
      local over = fake.parentOf(box)
      return { box.x - (over.width - box.width) // 2, box.y - (over.height - box.height) // 2 }
    end
    for title, at in pairs({
      ["Add a window"] = { "windows", "All windows", "+ Add window" },
      ["New group"] = { "profiles", "New group" },
      ["Reset Major"] = { "cooldowns", "Reset" },
      ["Apply Major to"] = { "cooldowns", "Apply to" },
    }) do
      r.window.open(at[1])
      for i = 2, #at do
        rig.press(at[i])
      end
      assert.are.same({ 0, 0 }, off(title), title)
    end
  end)

  it("scales the HUD once as a drag of its slider ends, and saves that for every profile", function()
    local r, seen = told()
    r.window.open("global")
    local slider = samples.onRow("HUD scale", function(c)
      return fake.hasHook(c, "ONCLICK")
    end)[1]
    rig.hold(slider, 40, 0)
    assert.are.same({ 100, 0 }, { r.saved.hudScale(), seen.refreshed })
    mouse.up()
    rig.frame()
    local scale = r.saved.hudScale()
    assert.are.same({ true, 1 }, { scale > 125, seen.refreshed })
    r.saved.profiles().add("Bossing")
    assert.are.equal(scale, r.saved.hudScale())
  end)

  it("draws the page again once as the game's state changes, and writes nothing on a steady tick", function()
    local r, seen = told()
    r.saved.setAppearance("playerColour", "style")
    local function tick()
      fake.writes = 0
      r.window.checkPage()
      rig.frame()
      return fake.writes
    end
    assert.are.equal(0, tick())
    r.window.open("frames")
    rig.frame()
    assert.are.equal(0, tick())
    r.deps.tracker.onVar("COMBATV2_MAINHAND_STYLE", nil, 1)
    assert.is_true(tick() > 0)
    assert.are.equal(0, tick())
    -- The HUD draws a change in the game by itself, just before it tells the window.
    assert.are.equal(0, seen.refreshed)
    -- The pages with no settings, which spec/pages_spec leaves out.
    for _, press in ipairs({ "Profiles", "Buffs and debuffs", "Hidden" }) do
      rig.press(press)
      assert.are.equal(0, tick())
    end
  end)

  it("keeps saying why a part is hidden, or that it shows, as the game changes", function()
    local away = true
    local r = rig.create({
      barAway = function()
        return away
      end,
    })
    r.window.open("bars")
    rig.press("Cast bar")
    assert.is_true(rig.shows("Hidden: not casting"))
    away = false
    r.window.checkPage()
    rig.frame()
    assert.is_true(rig.shows("Showing"))
  end)

  it("stays closed, with nothing left on the root, while the plugin layer is full", function()
    local r = rig.create()
    local hud = fake.live(r.root)
    fake.limit = hud + 40
    r.window.open()
    assert.are.same({ hud, false }, { fake.live(r.root), r.window.configuring() })
    fake.limit = nil
    r.window.open()
    assert.is_true(r.window.configuring())
  end)

  it("marks what is chosen with dark gold in a thin gold edge, under text that stands out on it", function()
    local r = rig.create()
    r.window.open("buffs")
    fake.press("Combat buffs")
    local entry = fake.find(function(c, d)
      return d.content == "Combat buffs" and samples.chosen(c)
    end)
    for _, chosen in ipairs({ samples.label("Buffs and debuffs"), samples.label("Buffs"), entry }) do
      assert.is_true(samples.chosen(chosen), chosen.content)
      assert.is_true(samples.contrast(chosen.rgb, samples.windowRgb("pick")) >= 4.5, chosen.content)
    end
    for _, other in ipairs({ "Party frames", "Debuffs", "Upkeep buffs" }) do
      assert.is_false(samples.chosen(samples.label(other)), other)
    end
  end)
end)
