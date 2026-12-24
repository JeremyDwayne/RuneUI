local fake = require("spec/support/fake_ui")
local samples = require("spec/support/samples")
local auralists = require("src/track/auralists")
local buffspage = require("src/options/buffspage")
local colourpicker = require("src/options/colourpicker")
local savedbuffgroups = require("src/settings/savedbuffgroups")
local settings = require("src/settings/settings")
local style = require("src/settings/style")
local tileborder = require("src/settings/tileborder")
local templates = require("src/settings/templates")
local view = require("src/elements/view")

local BONE_SHIELD = 30099
local ANTIFIRE = 30093
local BLOATED = 30098
local STUN_IMMUNE = 26104

local function fakeStore()
  local data = {}
  return {
    get = function(key)
      return data[key]
    end,
    set = function(key, value)
      data[key] = value
    end,
  }
end

-- The search's catalog: two boss debuffs on you, a buff on you and a debuff you inflict, none tracked by default.
local HOARY_CHILL = 41000
local SUNSHINE = 41002
local CATALOG = {
  { sprite = HOARY_CHILL, name = "Hoary Chill", struct = 41057, source = "Arch-Glacor", kind = "debuff" },
  { sprite = 41001, name = "Choking", struct = 41787, source = "Zamorak", kind = "debuff" },
  { sprite = SUNSHINE, name = "Sunshine", struct = 41700, source = "Abilities", kind = "buff" },
  { sprite = 41003, name = "Smoke Cloud", struct = 41800, source = "Magic", kind = "target", cause = "Smoke Cloud" },
}

-- The abilities a custom group can hold by key, as deps.ability gives them.
local RESONANCE = 14222
local ABILITIES = { DEFENCE_RESONANCE = { name = "Resonance", icon = RESONANCE } }

-- Whether the search shows, by its field's placeholder.
local function searchShows(placeholder)
  return fake.find(function(_, d)
    return d.emptyText == placeholder
  end) ~= nil
end

-- A Buffs page with Bone Shield in combat buffs, an antifire in upkeep, and Stun Immune seen on a target.
-- info names every icon "Icon" unless given, and the search lists catalog, CATALOG unless given. Returns the
-- page, the settings, a count of HUD refreshes, the page layer, and the layer that scrolls right of the list, which
-- holds the icons.
local function open(info, catalog, room)
  local saved = settings.load(fakeStore())
  saved.learnAura(BONE_SHIELD, "combat")
  saved.learnAura(ANTIFIRE, "upkeep")
  saved.seeDebuff("target", STUN_IMMUNE)
  local root = fake.component()
  local layer = fake.component(root)
  local refreshed = { count = 0 }
  local page = buffspage.create(layer, 884, 498, {
    saved = saved,
    room = room or function()
      return true
    end,
    catalog = catalog or CATALOG,
    items = function()
      return { { sprite = -51814, name = "Scripture of Jas", source = "Items", kind = "buff", findOnly = true } }
    end,
    describe = function()
      return "Chills you.<br>More."
    end,
    auraInfo = info or function()
      return { name = "Icon" }
    end,
    tracker = {
      style = function()
        return "magic"
      end,
      buffSprites = function(key)
        return { ABILITIES[key].icon }
      end,
    },
    ability = function(key)
      return ABILITIES[key] or {}
    end,
    tooltip = view.tooltip(root),
    toScreen = function(x, y)
      return x, y
    end,
    refresh = function()
      refreshed.count = refreshed.count + 1
    end,
    -- What a row's bars draw at while they match, as one as wide as its unit frame does.
    widthOf = function(row)
      local bars = saved.auraTimers(row)
      return bars.match and 333 or bars.width
    end,
  }, {})
  page.open()
  local body = fake.find(function(_, d)
    return d.sprite == BONE_SHIELD
  end).parent
  return page, saved, refreshed, layer, body
end

-- Turns the wheel over the tab's background times times, a unit down each, or up for a negative delta.
local function wheel(delta, times)
  local bg = fake.find(function(c, d)
    return fake.hasHook(c, "ONSCROLLWHEEL") and d.height == 498 and d.width > 100
  end)
  for _ = 1, times do
    fake.hook(bg, "ONSCROLLWHEEL", delta)
  end
end

local function shows(content)
  return fake.find(function(_, d)
    return d.content == content
  end) ~= nil
end

-- The hit area under the shown icon of sprite.
local function tileEdge(sprite)
  local icon = fake.find(function(_, d)
    return d.sprite == sprite and d.width == 28
  end)
  return fake.find(function(c, d)
    return fake.hasHook(c, "ONRELEASE") and d.x == icon.x - 1 and d.y == icon.y - 1
  end)
end

-- The colour box on label's row.
local function swatch(label)
  return samples.onRow(label, function(c)
    return c.width == 150 and fake.hasHook(c, "ONCLICK")
  end)[1]
end

-- Opens the colour popup on label's row, scrolling page down until the row is in view.
local function openColour(page, label)
  for _ = 1, 50 do
    fake.hook(swatch(label), "ONCLICK", 5, 5)
    if page.popupOpen() then
      return
    end
    wheel(1, 1)
  end
  error("no colour popup for " .. label)
end

-- Drags the icon of sprite from its middle to page position (x, y) and lets go.
local function dragTo(page, sprite, x, y)
  local edge = tileEdge(sprite)
  fake.mouse.x = edge.x + 15
  fake.mouse.y = edge.y + 15
  fake.hook(edge, "ONCLICK", 15, 15)
  fake.mouse.x = x
  fake.mouse.y = y
  page.follow()
  fake.hook(edge, "ONRELEASE")
end

-- Clicks the nth shown + tile, default the first, which opens the search for its group.
local function add(nth)
  local seen, at = 0, nil
  fake.find(function(_, d)
    if d.content == "+" and d.width == 30 then
      seen, at = seen + 1, d
    end
    return seen == (nth or 1)
  end)
  assert(seen == (nth or 1), "no + tile")
  fake.hook(
    fake.find(function(c, d)
      return fake.hasHook(c, "ONCLICK") and d.x == at.x and d.y == at.y and d.width == at.width
    end),
    "ONCLICK"
  )
end

-- Types text in the open search's field, the widest shown.
local function query(text)
  local field = nil
  for _, c in ipairs(fake.created) do
    if fake.shown(c) and fake.hasHook(c, "ONCONTENTCHANGED") and (field == nil or c.width > field.width) then
      field = c
    end
  end
  fake.hook(field, "ONCONTENTCHANGED", ui.InputFieldActionResult.CONTENT_CHANGE, text)
end

-- Presses "+" or "-" on the nth shown Icon size line.
local function stepSize(label, nth)
  local seen, line = 0, nil
  fake.find(function(c, d)
    if d.content == "Icon size" then
      seen, line = seen + 1, fake.parentOf(c)
    end
    return seen == nth
  end)
  local button = fake.find(function(c, d)
    return d.label == label and fake.parentOf(c) == line
  end)
  fake.hook(button, "ONBUTTONPRESSED", 0, 1)
end

local function click(edge)
  fake.mouse.x = 100
  fake.mouse.y = 100
  fake.hook(edge, "ONCLICK", 5, 5)
  fake.hook(edge, "ONRELEASE")
end

describe("buffspage", function()
  before_each(fake.reset)

  it("moves a buff to the group it is dragged onto", function()
    local page, saved, refreshed = open()
    local edge = tileEdge(BONE_SHIELD)
    local hidden = fake.find(function(_, d)
      return d.content == "Hidden"
    end)
    fake.mouse.x = edge.x + 5
    fake.mouse.y = edge.y + 5
    fake.hook(edge, "ONCLICK", 5, 5)
    fake.mouse.y = hidden.y + 30
    page.follow()
    fake.hook(edge, "ONRELEASE")
    assert.are.equal("hidden", saved.auras()[tostring(BONE_SHIELD)])
    assert.are.equal(1, refreshed.count)
  end)

  it("keeps a dragged icon's grab area under the cursor when the page redraws", function()
    local page = open()
    local edge = tileEdge(BONE_SHIELD)
    fake.mouse.x = edge.x + 5
    fake.mouse.y = edge.y + 5
    fake.hook(edge, "ONCLICK", 5, 5)
    fake.mouse.y = edge.y + 45
    page.follow()
    local at = { edge.x, edge.y, edge.width }
    page.open()
    assert.are.same(at, { edge.x, edge.y, edge.width })
  end)

  it("inserts a dragged icon between two others in its group, in the saved order", function()
    local page, saved = open()
    saved.learnAura(34177, "combat")
    saved.learnAura(34178, "combat")
    page.open()
    local after = tileEdge(34178)
    dragTo(page, BONE_SHIELD, after.x - 1, after.y + 15)
    assert.are.same({ ANTIFIRE, 34177, BONE_SHIELD, 34178 }, saved.orders().buffs)
  end)

  it("swaps a dragged icon with the one it lands on, trading groups", function()
    local page, saved = open()
    local other = tileEdge(ANTIFIRE)
    dragTo(page, BONE_SHIELD, other.x + 15, other.y + 15)
    assert.are.same({ "upkeep", "combat" }, { saved.auras()[tostring(BONE_SHIELD)], saved.auras()[tostring(ANTIFIRE)] })
    assert.are.same({ BONE_SHIELD, ANTIFIRE }, saved.orders().buffs)
  end)

  it("stops tracking a target debuff from the panel a click opens", function()
    local _, saved = open()
    fake.press("You inflict")
    click(tileEdge(BLOATED))
    fake.press("Not tracked")
    assert.is_false(saved.tracked("target")[tostring(BLOATED)])
    assert.are.equal(
      0.38,
      fake.find(function(_, d)
        return d.sprite == BLOATED and d.width == 28
      end).alpha
    )
  end)

  -- The right click menu's entries page adds over the hovered icon, as { text, action, arg } each.
  local function entries(page)
    local out = {}
    page.menuEntries(nil, function(_, text, action, arg)
      out[#out + 1] = { text = text, action = action, arg = arg }
    end)
    return out
  end
  local function pickEntry(page, text)
    for _, entry in ipairs(entries(page)) do
      if entry.text == text then
        entry.action(entry.arg)
        return
      end
    end
    error("no entry " .. text)
  end

  it(
    "offers Remove and Bar colour in the game's right click menu over an icon, and only Remove over a hidden one",
    function()
      local page, saved = open()
      assert.are.same({}, entries(page))
      -- A left click only chooses the icon for the panel.
      click(tileEdge(BONE_SHIELD))
      assert.is_false(shows("Remove"))
      fake.hook(tileEdge(BONE_SHIELD), "ONMOUSEOVER")
      pickEntry(page, "Bar colour")
      assert.is_true(page.popupOpen())
      page.closePopups()
      pickEntry(page, "Remove Icon")
      assert.are.equal("hidden", saved.auras()[tostring(BONE_SHIELD)])
      -- Removed from Hidden, it leaves the page and stays off the HUD when seen again, until tracked by hand.
      fake.hook(tileEdge(BONE_SHIELD), "ONMOUSEOVER")
      assert.are.equal(1, #entries(page))
      pickEntry(page, "Remove Icon")
      saved.learnAura(BONE_SHIELD, "combat")
      assert.are.equal("removed", saved.auras()[tostring(BONE_SHIELD)])
      assert.is_nil(fake.find(function(_, d)
        return d.sprite == BONE_SHIELD and not d.hidden
      end))
      -- A row's + still finds it, and tracks it again.
      add()
      fake.press("Track")
      assert.are.equal("combat", saved.auras()[tostring(BONE_SHIELD)])
      page.closePopups()

      fake.press("You inflict")
      fake.hook(tileEdge(BLOATED), "ONMOUSEOVER")
      pickEntry(page, "Remove Icon")
      assert.is_false(saved.tracked("target")[tostring(BLOATED)])

      fake.press("New buff bar")
      local name = saved.buffGroupNames()[1]
      add()
      query("icon")
      fake.press("Track")
      page.closePopups()
      fake.hook(tileEdge(ANTIFIRE), "ONMOUSEOVER")
      pickEntry(page, "Remove Icon")
      assert.are.same({}, saved.buffGroup(name).sprites)
    end
  )

  it("marks an upkeep buff Keep up from its panel, which shows Keep up for no other", function()
    local _, saved, _, layer, body = open()
    assert.is_nil(fake.find(function(_, d)
      return d.content == "K"
    end))
    click(tileEdge(BONE_SHIELD))
    assert.is_false(shows("Keep a tile while missing"))
    click(tileEdge(ANTIFIRE))
    assert.is_true(shows("Keep a tile while missing"))
    fake.tick(fake.find(function(_, d)
      return d.check and d.hooks.ONBUTTONPRESSED and d.width == 20 and d.parent ~= layer and d.parent ~= body
    end))
    assert.is_true(saved.keepsUp(ANTIFIRE))
    assert.is_not_nil(fake.find(function(_, d)
      return d.content == "K"
    end))
  end)

  -- How many shown labels read content.
  local function count(content)
    local n = 0
    fake.find(function(_, d)
      n = n + (d.content == content and 1 or 0)
      return false
    end)
    return n
  end

  it("saves combat and upkeep buff sizes apart from Buffs on you, refreshing the HUD", function()
    local _, saved, refreshed = open()
    stepSize("+", 1)
    stepSize("-", 2)
    assert.are.same({ 41, 29 }, { saved.appearance().combatBuffsIcon, saved.appearance().upkeepBuffsIcon })
    assert.are.equal(2, refreshed.count)
    assert.is_true(shows("41"))
  end)

  it("sets the labels of the aura row picked under the icons, and puts the row's back", function()
    local page, saved = open()
    -- Its row's button, before the group's heading that reads the same.
    fake.press("Upkeep buffs")
    -- Its Labels sit under the view until scrolled to.
    wheel(1, 50)
    samples.stepLabel("Time left", "+", 3)
    fake.press("Debuffs on you")
    assert.is_false(shows("Upkeep buffs"))
    wheel(1, 50)
    samples.stepLabel("Stacks", "+", 1)
    local own = saved.appearance().labels
    assert.are.same({ 16, 1, "hud" }, { own.upkeepBuffsTime.size, own.playerDebuffsStacks.x, own.combatBuffsTime.size })
    fake.press("Reset labels")
    assert.are.same({ 0, 16 }, { own.playerDebuffsStacks.x, own.upkeepBuffsTime.size })
    fake.hook(
      fake.find(function(c, d)
        return d.width == 150 and d.height == 28 and fake.hasHook(c, "ONCLICK") and fake.shown(c)
      end),
      "ONCLICK",
      5,
      5
    )
    assert.is_true(page.popupOpen())
    page.closePopups()
    assert.is_false(page.popupOpen())
  end)

  it("sets a buff's own bar colour from its panel, and puts the row's back", function()
    local page, saved = open()
    click(tileEdge(BONE_SHIELD))
    openColour(page, "Bar colour")
    fake.hook(samples.chip(style.COLOURS[1].label), "ONCLICK")
    assert.are.equal(style.COLOURS[1].rgb, saved.auraColour(BONE_SHIELD))
    fake.hook(samples.chip("Default"), "ONCLICK")
    assert.is_nil(saved.auraColour(BONE_SHIELD))
  end)

  it("sets how a row says its icons are missing or running out, and one icon", function()
    local page, saved = open()
    -- Down to the section under Display.
    wheel(1, 4)
    openColour(page, "Flash")
    fake.hook(samples.chip("White"), "ONCLICK")
    page.closePopups()
    local row = saved.auraTimers("combatBuffs")
    assert.are.same({ "default", 0xffffff }, { row.alertBorder, row.alertFlash })
    wheel(-1, 50)
    click(tileEdge(BONE_SHIELD))
    openColour(page, "Flash")
    fake.hook(samples.chip("None"), "ONCLICK")
    page.closePopups()
    -- The panel's last Border is the one under Missing or running out.
    fake.press("Same as row", 3)
    fake.hook(samples.chip("Blue"), "ONCLICK")
    samples.stepUp("Width", 2)
    local own = saved.auraIcon(BONE_SHIELD)
    assert.are.same({ tileborder.new(0x3a8dde, 3, false), "none" }, { own.alertBorder, own.alertFlash })
  end)

  it("opens a colour's popup clear of its swatch, wherever the page is scrolled to", function()
    local page = open()
    local opened = 0
    for _ = 1, 30 do
      local control = swatch("Border")
      fake.hook(control, "ONCLICK", 5, 5)
      if page.popupOpen() then
        opened = opened + 1
        local box = fake.find(function(_, d)
          return d.width == colourpicker.W and d.fill
        end)
        local at, from = samples.place(control), samples.place(box)
        local clear = at.x >= from.x + box.width
          or at.x + control.width <= from.x
          or at.y >= from.y + box.height
          or at.y + control.height <= from.y
        assert.is_true(clear, at.y .. " under " .. from.y)
        page.closePopups()
      end
      wheel(1, 1)
    end
    assert.is_true(opened > 5)
  end)

  it("sets the background and border of a row's icons, and of one icon in its panel", function()
    local page, saved = open()
    openColour(page, "Background")
    fake.hook(samples.chip("White"), "ONCLICK")
    page.closePopups()
    openColour(page, "Border")
    samples.stepUp("Width")
    local row = saved.auraTimers("combatBuffs")
    assert.are.same({ 0xffffff, 2 }, { row.background, row.border.width })
    page.closePopups()
    wheel(-1, 50)
    click(tileEdge(BONE_SHIELD))
    -- The icon's own come first, over its row's in Display.
    openColour(page, "Background")
    fake.hook(samples.chip("White"), "ONCLICK")
    assert.are.equal(0xffffff, saved.auraIcon(BONE_SHIELD).background)
    fake.hook(samples.chip("Same as row"), "ONCLICK")
    page.closePopups()
    openColour(page, "Border")
    fake.press("Outside")
    local own = saved.auraIcon(BONE_SHIELD)
    assert.are.same(
      { nil, { colour = 0x000000, width = 2, outside = true, rounded = false } },
      { own.background, own.border }
    )
    assert.is_false(row.border.outside)
  end)

  it("names one icon as typed, turning its name on, and gives it labels of its own", function()
    local page, saved = open()
    click(tileEdge(BONE_SHIELD))
    local field = fake.find(function(c, d)
      return d.emptyText == "Icon" and fake.hasHook(c, "ONCONTENTCHANGED")
    end)
    fake.hook(field, "ONCONTENTCHANGED", ui.InputFieldActionResult.CONTENT_CHANGE, "Bones")
    local art = saved.auraIcon(BONE_SHIELD)
    assert.are.same({ "Bones", true }, { art.text, art.labels.Name.on })
    assert.is_false(saved.appearance().labels.combatBuffsName.on)
    -- On the icon at the top of the panel.
    assert.is_true(shows("Bones"))
    fake.writes = 0
    page.open()
    assert.are.equal(0, fake.writes)
    wheel(1, 50)
    fake.press("Icon")
    samples.stepLabel("Time left", "+", 1)
    assert.are.equal(1, saved.auraIcon(BONE_SHIELD).labels.Time.x)
    assert.are.equal(0, saved.appearance().labels.combatBuffsTime.x)
    fake.press("Reset labels")
    assert.are.same({ "Bones", nil }, { saved.auraIcon(BONE_SHIELD).text, saved.auraIcon(BONE_SHIELD).labels })
    fake.press("Whole row")
    samples.stepLabel("Time left", "+", 1)
    assert.are.equal(1, saved.appearance().labels.combatBuffsTime.x)
    -- A drag of its label's colour that is cancelled leaves it following its row.
    fake.press("Icon")
    openColour(page, "Colour")
    fake.hook(
      fake.find(function(c, d)
        return fake.hasHook(c, "ONRELEASE") and d.width == 200
      end),
      "ONCLICK",
      100,
      10
    )
    assert.is_table(saved.auraIcon(BONE_SHIELD).labels)
    page.closePopups()
    assert.is_nil(saved.auraIcon(BONE_SHIELD).labels)
    fake.press("Whole row")
    -- Taking the name off again takes off the label typing it turned on.
    wheel(-1, 50)
    fake.hook(field, "ONCONTENTCHANGED", ui.InputFieldActionResult.CONTENT_CHANGE, "")
    fake.hook(field, "ONCONTENTCHANGED", ui.InputFieldActionResult.CONTENT_CHANGE, "B")
    assert.is_true(saved.auraIcon(BONE_SHIELD).labels.Name.on)
    fake.hook(field, "ONCONTENTCHANGED", ui.InputFieldActionResult.CONTENT_CHANGE, "")
    assert.is_nil(saved.auraIcon(BONE_SHIELD))
    wheel(1, 50)
    -- An icon the page no longer edits leaves the table to its row.
    fake.press("Debuffs on you")
    assert.is_false(shows("Whole row"))
  end)

  it("sets a debuff row's border with the icons' own selector, starting from the orange one", function()
    local page, saved = open()
    fake.press("Debuffs on you")
    assert.is_false(shows("Buff icons"))
    openColour(page, "Border")
    samples.stepUp("Width")
    fake.press("Rounded")
    local row = saved.auraTimers("playerDebuffs")
    assert.are.equal(tileborder.new(0xff8a1f, 2, false, true), row.border)
    fake.hook(samples.chip("White"), "ONCLICK")
    assert.are.same({ 0xffffff, "default" }, { row.border.colour, saved.auraTimers("targetDebuffs").border })
    fake.hook(samples.chip("Default"), "ONCLICK")
    assert.are.equal("default", row.border)
  end)

  it("matches debuff bars to what they are anchored to until a width is typed", function()
    local _, saved = open()
    fake.press("You inflict")
    fake.press("Bars")
    local row = saved.auraTimers("targetDebuffs")
    assert.is_true(row.match)
    -- Shown as it draws, and stepped from there.
    samples.stepUp("Bar width")
    assert.are.same({ false, 334 }, { row.match, row.width })
    samples.pick("Match anchored parent")
    assert.is_true(row.match)
    fake.press("Buffs on you")
    fake.press("Bars")
    assert.is_false(saved.auraTimers("combatBuffs").match)
  end)

  it("leaves a half typed hex colour alone as the page redraws each tick", function()
    local page = open()
    click(tileEdge(BONE_SHIELD))
    openColour(page, "Bar colour")
    local hex = fake.find(function(_, d)
      return d.maxLength == 7
    end)
    hex.content = "#12"
    page.open()
    assert.are.equal("#12", hex.content)
  end)

  it("closes the bar colour popup as its buff leaves the custom group", function()
    local page, saved = open()
    fake.press("New buff bar")
    local name = saved.buffGroupNames()[1]
    saved.setInBuffGroup(name, ANTIFIRE, true)
    saved.setInBuffGroup(name, BONE_SHIELD, true)
    page.open()
    click(tileEdge(ANTIFIRE))
    openColour(page, "Bar colour")
    assert.is_true(page.popupOpen())
    saved.setInBuffGroup(name, ANTIFIRE, false)
    page.open()
    assert.is_false(page.popupOpen())
  end)

  it("puts no buff in a group once the HUD has no room for its icon", function()
    local page, saved = open(nil, nil, function()
      return false
    end)
    fake.press("New buff bar")
    add()
    fake.press("Track")
    assert.are.same({}, saved.buffGroup(saved.buffGroupNames()[1]).sprites)
    page.closePopups()
  end)

  it("gives each icon of a custom group the options its own row gives it, saved for both", function()
    local page, saved, _, layer = open()
    local name = saved.addBuffGroup()
    local onYou = savedbuffgroups.debuffEntry("player", HOARY_CHILL)
    for _, entry in ipairs({ BONE_SHIELD, "DEFENCE_RESONANCE", onYou }) do
      saved.setInBuffGroup(name, entry, true)
    end
    page.open()
    fake.press("Group 1")
    assert.is_true(shows("Click an icon to choose its row and the weapons it shows with."))

    click(tileEdge(BONE_SHIELD))
    assert.are.same(
      { true, true, true, true },
      { shows("Row in Buffs on you"), shows("Show while wielding"), shows("Hands"), shows("Bar colour") }
    )
    fake.press("Hidden")
    assert.are.equal("hidden", saved.auras()[tostring(BONE_SHIELD)])
    assert.are.equal(3, #saved.buffGroup(name).sprites)
    -- A group keeps a tile for any buff, whichever row it is in.
    fake.tick(fake.find(function(c, d)
      return d.check and d.hooks.ONBUTTONPRESSED and d.width == 20 and d.parent ~= layer and fake.shown(c)
    end))
    assert.are.same({ true, true }, { saved.keepsUp(BONE_SHIELD), shows("K") })
    fake.press("Two-handed")
    assert.are.same({ "two", true }, { saved.auraRule("buffs", BONE_SHIELD).hands, shows("2H") })

    -- An ability's buff moves by the icon the buff bar gives it, and keeps its other options by its key.
    click(tileEdge(RESONANCE))
    assert.is_true(shows("Keep a tile while missing"))
    fake.press("Combat")
    fake.press("Only these")
    assert.are.equal("combat", saved.auras()[tostring(RESONANCE)])
    assert.are.same({ magic = true }, saved.auraRule("buffs", "DEFENCE_RESONANCE").styles)
    assert.is_true(shows("MG"))

    click(tileEdge(HOARY_CHILL))
    assert.are.same({ true, false }, { shows("Row in Debuffs on you"), shows("Keep a tile while missing") })
    fake.press("Tracked")
    fake.press("Dual wield")
    assert.is_true(saved.tracked("player")[tostring(HOARY_CHILL)])
    assert.are.equal("dual", saved.auraRule("player", HOARY_CHILL).hands)
    assert.are.equal("any", saved.auraRule("buffs", HOARY_CHILL).hands)
    fake.writes = 0
    page.open()
    assert.are.equal(0, fake.writes)
  end)

  it("sets the bar colour of a custom group's icon from its panel", function()
    local page, saved = open()
    fake.press("New buff bar")
    add()
    query("icon")
    fake.press("Track")
    page.closePopups()
    click(tileEdge(ANTIFIRE))
    openColour(page, "Bar colour")
    fake.hook(samples.chip(style.COLOURS[1].label), "ONCLICK")
    assert.are.equal(require("src/settings/style").COLOURS[1].rgb, saved.auraColour(ANTIFIRE))
  end)

  it("sizes only the tracked row on a debuff tab", function()
    local _, saved = open()
    fake.press("You inflict")
    assert.are.same({ 1, 0 }, { count("Icon size"), count("Text size") })
    stepSize("+", 1)
    assert.are.same({ 31, 30 }, { saved.appearance().targetDebuffsIcon, saved.appearance().playerDebuffsIcon })
  end)

  it("makes no client writes when redrawn unchanged", function()
    local page = open()
    fake.writes = 0
    page.open()
    assert.are.equal(0, fake.writes)
  end)

  it("tracks a debuff from the search and stops tracking it from Tracked", function()
    local _, saved, _, _, body = open()
    fake.press("Debuffs on you")
    add()
    assert.is_true(searchShows("Find a debuff or boss"))
    assert.is_false(shows("Smoke Cloud"))
    assert.is_true(shows("Chills you."))
    fake.press("Track", 2)
    assert.is_true(saved.tracked("player")[tostring(HOARY_CHILL)])
    assert.is_not_nil(fake.find(function(_, d)
      return d.parent == body and d.sprite == HOARY_CHILL
    end))
    assert.is_true(shows("1 of 2 tracked"))
    -- The first "Tracked" is the group heading; the second is the row's button.
    fake.press("Tracked", 2)
    assert.is_false(saved.tracked("player")[tostring(HOARY_CHILL)])
  end)

  it("gives a + to each group shown on the HUD and no other", function()
    open()
    assert.are.equal(2, count("+"))
    fake.press("Debuffs on you")
    assert.are.equal(1, count("+"))
  end)

  it("puts a buff picked from upkeep's + in upkeep buffs, and hides it when unpicked", function()
    local _, saved = open()
    add(2)
    fake.press("Track")
    assert.are.equal("upkeep", saved.auras()[tostring(SUNSHINE)])
    assert.is_true(shows("3 of 3 tracked"))
    -- Bone Shield and Antifire list first.
    fake.press("Tracked", 3)
    assert.are.equal("hidden", saved.auras()[tostring(SUNSHINE)])
  end)

  it("puts no button over another on any tab", function()
    local _, _, _, layer = open()
    -- c's box on the page, through the layers between it and the page.
    local function box(c)
      local x, y, parent = c.x, c.y, c.parent
      while parent ~= layer do
        x, y, parent = x + parent.x, y + parent.y, parent.parent
      end
      return { x = x, y = y, w = c.width, h = c.height }
    end
    for _, tab in ipairs({ "Buffs on you", "Debuffs on you", "You inflict" }) do
      fake.press(tab)
      local buttons = {}
      fake.find(function(c)
        local hooked = fake.hasHook(c, "ONCLICK") or fake.hasHook(c, "ONBUTTONPRESSED")
        local b = hooked and c.width ~= nil and box(c)
        if b and b.w < 300 and b.h <= 36 then
          for _, other in ipairs(buttons) do
            local apart = b.x >= other.x + other.w or other.x >= b.x + b.w
            assert.is_true(apart or b.y >= other.y + other.h or other.y >= b.y + b.h, tab)
          end
          buttons[#buttons + 1] = b
        end
        return false
      end)
      assert.is_true(#buttons >= 5, tab)
    end
  end)

  it("offers bars under the icons on Buffs on you alone, building the page once and writing nothing redrawn", function()
    local page, saved, _, layer = open()
    assert.is_true(shows("Buff icons"))
    local built = fake.live(layer)
    fake.press("You inflict")
    assert.is_false(shows("Buff icons"))
    fake.press("Debuffs on you")
    fake.press("Buffs on you")
    fake.press("With bars")
    assert.is_true(saved.appearance().auraBars)
    assert.are.equal(built, fake.live(layer))
    fake.writes = 0
    page.open()
    assert.are.equal(0, fake.writes)
  end)

  it("shows the picked row as bars, with the bar settings in place of the icon style", function()
    local page, saved = open()
    fake.press("Upkeep buffs")
    assert.is_false(shows("Bar width"))
    fake.press("Bars")
    assert.are.same({ "icons", "bars" }, { saved.auraTimers("combatBuffs").show, saved.auraTimers("upkeepBuffs").show })
    assert.are.same({ true, false }, { shows("Bar width"), shows("Buff icons") })
    fake.press("Thin")
    assert.are.equal("thin", saved.auraTimers("upkeepBuffs").style)
    fake.press("Combat buffs")
    assert.are.same({ false, true }, { shows("Bar width"), shows("Buff icons") })
    fake.writes = 0
    page.open()
    assert.are.equal(0, fake.writes)
  end)

  it("tracks a buff from the search into combat buffs, listing no debuff", function()
    local _, saved = open()
    add()
    assert.is_false(shows("Hoary Chill"))
    fake.press("Track")
    assert.are.equal("combat", saved.auras()[tostring(SUNSHINE)])
  end)

  it("lines a search row with its own words over its struct's", function()
    local line = "Its buff shows as Critical adrenaline"
    open(nil, {
      { sprite = 33962, name = "Critical adrenaline", struct = 48283, source = "General", kind = "buff", info = line },
    })
    add()
    assert.are.same({ true, false }, { shows(line), shows("Chills you.") })
  end)

  it("lists only debuffs you inflict on the target tab, by combat style", function()
    local _, saved = open()
    fake.press("You inflict")
    add()
    assert.is_true(searchShows("Find a debuff or ability"))
    assert.are.same({ true, false }, { shows("From Smoke Cloud"), shows("Hoary Chill") })
    fake.press("Magic")
    fake.press("Track")
    assert.is_true(saved.tracked("target")["41003"])
  end)

  it("closes the search by its X, and with the page's popups", function()
    local page = open()
    add()
    assert.is_true(page.popupOpen())
    fake.hook(
      fake.find(function(c, d)
        return fake.hasHook(c, "ONCLICK") and d.sprite == "RS3_BTN_MODAL_WINDOW_1_CLOSE_NML"
      end),
      "ONCLICK"
    )
    assert.is_false(searchShows("Find a buff or boss"))
    add()
    page.closePopups()
    assert.is_false(page.popupOpen())
    assert.is_false(searchShows("Find a buff or boss"))
  end)

  it("closes the search on a click on an icon beside it, choosing nothing", function()
    local page = open()
    add()
    click(tileEdge(BONE_SHIELD))
    assert.is_false(page.popupOpen())
  end)

  it("shows a buff only with the styles and hands picked in its panel, tagging its icon", function()
    local _, saved, _, layer, body = open()
    click(tileEdge(BONE_SHIELD))
    fake.press("Only these")
    assert.are.same({ magic = true }, saved.auraRule("buffs", BONE_SHIELD).styles)
    assert.is_true(shows("MG"))
    local boxes = {}
    for _, c in ipairs(fake.created) do
      if c.check and c.width == 20 and fake.shown(c) and c.parent ~= layer and c.parent ~= body then
        boxes[#boxes + 1] = c
      end
    end
    fake.tick(boxes[4])
    assert.is_true(shows("MGML"))
    fake.press("Two-handed")
    fake.press("Any weapon")
    assert.is_true(shows("2H"))
    assert.are.same({ show = "always", hands = "two" }, saved.auraRule("buffs", BONE_SHIELD))
    assert.are.same({ show = "always", hands = "any" }, saved.auraRule("buffs", ANTIFIRE))
    assert.are.same({ show = "always", hands = "any" }, saved.auraRule("player", BONE_SHIELD))
  end)

  it("scrolls the effect list by the wheel, hiding rows out of view", function()
    local catalog = {}
    for i = 1, 20 do
      catalog[i] =
        { sprite = 50000 + i, name = string.format("Effect %02d", i), struct = i, source = "General", kind = "buff" }
    end
    open(nil, catalog)
    add()
    local first = fake.find(function(_, d)
      return d.content == "Effect 01"
    end)
    local bg = fake.find(function(c, d)
      return d.parent == first.parent and fake.hasHook(c, "ONSCROLLWHEEL")
    end)
    for _ = 1, 200 do
      fake.hook(bg, "ONSCROLLWHEEL", 1)
    end
    assert.is_false(shows("Effect 01"))
    assert.is_true(shows("Effect 20"))
  end)

  it("scrolls the tab by the wheel, hiding a part wholly out of view and taking no click above the view", function()
    local page = open()
    -- The chosen icon's panel pushes Labels down out of view.
    click(tileEdge(BONE_SHIELD))
    assert.is_false(shows("Reset labels"))
    wheel(1, 50)
    assert.is_true(shows("Reset labels"))
    -- Combat buffs' + now sits above the view.
    add()
    assert.is_false(page.popupOpen())
  end)

  it("makes no client writes on a steady redraw with the search open", function()
    local page = open()
    add()
    fake.writes = 0
    page.open()
    assert.are.equal(0, fake.writes)
  end)

  it("shows an ability a custom group holds by key with its icon, and lists it in the group's search", function()
    local page, saved = open()
    local name = saved.addBuffGroup()
    saved.setInBuffGroup(name, "DEFENCE_RESONANCE", true)
    page.open()
    fake.press("Group 1")
    assert.is_not_nil(fake.find(function(_, d)
      return d.sprite == RESONANCE and not d.hidden
    end))
    add()
    assert.is_true(shows("Resonance"))
    fake.press("Tracked")
    assert.are.same({}, saved.buffGroup(name).sprites)
    -- A damage reduction ability stays listed, to put back.
    assert.is_true(shows("Resonance"))
  end)

  it("lists the rows, the buff groups and New buff bar down the left, each with a tick box and count", function()
    local page, saved = open()
    local name = saved.addBuffGroup()
    saved.setInBuffGroup(name, 26466, true)
    saved.setInBuffGroup(name, "DEFENCE_RESONANCE", true)
    saved.learnAura(34177, "hidden")
    page.open()
    for _, line in ipairs({ "Buffs on you", "Debuffs on you", "Group 1", "New buff bar" }) do
      assert.is_true(shows(line), line)
    end
    -- Buffs on you counts its rows' buffs, and each debuff entry every debuff its page lists, tracked or not.
    local player, target = #auralists.PLAYER_DEFAULTS, #auralists.TARGET_DEFAULTS + 1
    assert.are.same({ 2, 1, 1 }, { count("2 buffs"), count(player .. " debuffs"), count(target .. " debuffs") })
    local function tickRow(label)
      local row = fake.find(function(_, d)
        return d.content == label
      end)
      fake.tick(fake.find(function(c, d)
        return d.check and c.parent == row.parent and d.y >= row.y - 12 and d.y < row.y + 30
      end))
    end
    tickRow("Debuffs on you")
    tickRow("Group 1")
    assert.are.same({ false, false }, { saved.appearance().playerDebuffs, saved.buffGroup(name).on })
    assert.is_true(shows("Off"))
  end)

  it("drags a buff bar by its grip to another place in the list", function()
    local page, saved = open()
    for _ = 1, 3 do
      fake.press("New buff bar")
    end
    local names = saved.buffGroupNames()
    local grips = {}
    for _, c in ipairs(fake.created) do
      if fake.shown(c) and fake.hasHook(c, "ONRELEASE") and c.width == 20 and c.x == 4 then
        grips[#grips + 1] = c
      end
    end
    local grip = grips[3]
    fake.mouse.x, fake.mouse.y = 10, 500
    fake.hook(grip, "ONCLICK", 10, 10)
    fake.mouse.y = 500 - 2 * 44 - 10
    page.follow()
    fake.hook(grip, "ONRELEASE")
    assert.are.same({ names[3], names[1], names[2] }, saved.buffGroupNames())
    -- A click on a grip without moving changes nothing.
    fake.hook(grips[1], "ONCLICK", 10, 10)
    fake.hook(grips[1], "ONRELEASE")
    assert.are.same({ names[3], names[1], names[2] }, saved.buffGroupNames())
  end)

  it("moves the buff bar whose grip was pressed, though the wheel scrolls the list mid drag", function()
    local page, saved = open()
    for _ = 1, 8 do
      fake.press("New buff bar")
    end
    local entry = fake.find(function(c, d)
      return fake.hasHook(c, "ONSCROLLWHEEL") and d.width == 170 - 16 and d.height == 44 and d.y > 150
    end)
    for _ = 1, 10 do
      fake.hook(entry, "ONSCROLLWHEEL", -1)
    end
    local first = saved.buffGroupNames()[1]
    local grip = fake.find(function(c, d)
      return fake.shown(c) and fake.hasHook(c, "ONRELEASE") and d.width == 20 and d.x == 4
    end)
    fake.mouse.x, fake.mouse.y = 10, 500
    fake.hook(grip, "ONCLICK", 10, 10)
    fake.mouse.y = 500 + 44
    page.follow()
    fake.hook(grip, "ONSCROLLWHEEL", 1)
    fake.mouse.y = 500 + 50
    page.follow()
    fake.hook(grip, "ONRELEASE")
    assert.are_not.equal(first, saved.buffGroupNames()[1])
  end)

  it("lists debuffs on you and ones you inflict in a custom group's search, each named as one", function()
    local _, saved = open(function(sprite)
      return { name = sprite == STUN_IMMUNE and "Stun Immune" or "Icon" }
    end)
    fake.press("New buff bar")
    local name = saved.buffGroupNames()[1]
    add()
    assert.is_true(searchShows("Find a buff, debuff or boss"))
    query("zamorak")
    assert.is_true(shows("Debuff on you. Chills you."))
    fake.press("Track")
    query("smoke")
    assert.is_true(shows("Debuff you inflict. From Smoke Cloud"))
    fake.press("Track")
    -- One only seen in play, and a buff.
    query("stun immune")
    fake.press("Track")
    query("sunshine")
    fake.press("Track")
    local held = { "player:41001", "target:41003", "target:" .. STUN_IMMUNE, SUNSHINE }
    assert.are.same(held, saved.buffGroup(name).sprites)
    assert.is_false(auralists.tracked("target", saved.tracked("target"), 41003))
  end)

  it("finds a wearable item in the buff search once three letters name it", function()
    open()
    add()
    query("ja")
    assert.is_false(shows("Scripture of Jas"))
    query("jas")
    assert.are.same({ true, true }, { shows("Scripture of Jas"), shows("Items") })
  end)

  it("shows the game's buff bars and its debuff bars again, each from the top of its own tab", function()
    local _, saved = open()
    local function hidden()
      return { saved.appearance().hideBuffBars, saved.appearance().hideDebuffBars }
    end
    -- How far the check's name is above the first group of icons, by that group's note.
    local function above(name, note)
      local first = fake.find(function(_, d)
        return type(d.content) == "string" and d.content:find(note, 1, true) ~= nil
      end)
      return first.y - samples.label(name).y
    end
    assert.is_true(above("Hide game buff bars", "Above the cooldowns row") > 20)
    fake.press("Hide game buff bars")
    assert.are.same({ false, true }, hidden())
    fake.press("Debuffs on you")
    assert.are.same({ false, true }, { shows("Hide game buff bars"), shows("Hide game debuff bars") })
    assert.is_true(above("Hide game debuff bars", "Below the player frame") > 20)
    fake.press("Hide game debuff bars")
    assert.are.same({ false, false }, hidden())
    fake.press("You inflict")
    assert.are.same({ false, false }, { shows("Hide game buff bars"), shows("Hide game debuff bars") })
  end)

  it("adds any number of buff bars, scrolling the list to the newest past its height", function()
    local _, saved = open()
    for _ = 1, 8 do
      fake.press("New buff bar")
    end
    assert.are.equal(8, #saved.buffGroupNames())
    assert.are.same({ false, true, true }, { shows("Group 1"), shows("Group 8"), shows("New buff bar") })
    -- The chosen entry stops short of the scrollbar.
    assert.is_nil(fake.find(function(c, d)
      return fake.hasHook(c, "ONSCROLLWHEEL") and d.width == 170 and d.height == 44 and fake.shown(c) and d.y > 150
    end))
    -- The wheel over the list scrolls it back to the first.
    local entry = fake.find(function(c, d)
      return fake.hasHook(c, "ONSCROLLWHEEL") and d.width == 170 - 16 and d.height == 44 and d.y > 150
    end)
    for _ = 1, 10 do
      fake.hook(entry, "ONSCROLLWHEEL", -1)
    end
    assert.is_true(shows("Group 1"))
  end)

  it("fits every icon of a template's Buffs on you lists on the page", function()
    local store = fakeStore()
    templates.write(store, templates.named("Endgame"))
    local saved = settings.load(store)
    local root = fake.component()
    local height = 594
    local page = buffspage.create(fake.component(root), 884, height, {
      saved = saved,
      catalog = CATALOG,
      describe = function() end,
      auraInfo = function()
        return {}
      end,
      ability = function()
        return {}
      end,
      items = function()
        return {}
      end,
      tracker = { style = function() end },
      tooltip = view.tooltip(root),
      toScreen = function(x, y)
        return x, y
      end,
      refresh = function() end,
      widthOf = function() end,
    }, {})
    page.open()
    local listed, shown, bottom = 0, 0, 0
    for _ in pairs(saved.auras()) do
      listed = listed + 1
    end
    fake.find(function(_, d)
      if (d.sprite ~= nil or d.object ~= nil) and d.width == 28 then
        shown = shown + 1
        bottom = math.max(bottom, d.y + d.height)
      end
      return false
    end)
    assert.are.equal(listed, shown)
    assert.is_true(bottom < height, bottom)
  end)

  it("makes a custom group with its own tab, fills it from its +, shows it as bars, renames and deletes it", function()
    local page, saved, refreshed = open(nil, nil)
    fake.press("New buff bar")
    local name = saved.buffGroupNames()[1]
    assert.are.same({ "buffs1", true }, { name, shows("Group 1") })
    assert.is_true(refreshed.count > 0)
    -- Its tab holds one group with its own size and +.
    local pluses = 0
    fake.find(function(_, d)
      pluses = pluses + (d.content == "+" and 1 or 0)
      return false
    end)
    assert.are.equal(1, pluses)
    add()
    query("icon")
    fake.press("Track")
    assert.are.same({ ANTIFIRE }, saved.buffGroup(name).sprites)
    -- The buff still shows in its normal row.
    assert.are.equal("upkeep", saved.auras()[tostring(ANTIFIRE)])
    fake.press("Tracked")
    assert.are.same({}, saved.buffGroup(name).sprites)

    local field = fake.find(function(_, d)
      return d.content == "Group 1" and d.hooks and d.hooks.ONCONTENTCHANGED
    end)
    fake.hook(field, "ONCONTENTCHANGED", 0, "Defensives up")
    assert.are.equal("Defensives up", saved.buffGroup(name).title)

    -- The icon style every row shares is set on their own tabs, not a group's.
    assert.is_false(shows("Buff icons"))
    fake.press("Bars")
    assert.are.same({ "bars", "icons" }, { saved.auraTimers(name).show, saved.auraTimers("combatBuffs").show })
    fake.writes = 0
    page.open()
    assert.are.equal(0, fake.writes)

    fake.press("Delete")
    assert.is_not_nil(saved.buffGroup(name))
    fake.press("Click to delete")
    assert.are.same({}, saved.buffGroupNames())
    assert.is_true(shows("Combat buffs"))
  end)
end)
