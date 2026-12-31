-- Every setting of src/options/pages, found by walking the rows its parts give.
local fake = require("spec/support/fake_ui")
local controls = require("src/ui/controls")
local draw = require("src/ui/draw")
local form = require("src/ui/form")
local gameids = require("src/data/gameids")
local grid = require("src/options/grid")
local looks = require("src/settings/style")
local outerborder = require("src/settings/outerborder")
local pages = require("src/options/pages")
local rig = require("spec/support/optionsrig")
local samples = require("spec/support/samples")
local search = require("src/options/search")
local sections = require("src/options/sections")
local settingsearch = require("src/options/settingsearch")
local textfit = require("src/lib/textfit")
local tileborder = require("src/settings/tileborder")
local util = require("src/lib/util")

-- Runs check(row, value, path, at) for each setting of part and each of its others, putting it back after each. Those
-- behind a gear come after the one that has it, turned on, and their path starts with its own. at is { mode, icon,
-- section, shown }: a part with icons goes twice, in mode "icons" and then "bars", both times with the settings of its
-- first icon after its own, and shown is false for what the page leaves out, as it would change nothing.
local function try(part, check)
  local function visit(row, ...)
    local by = row.raw or row
    local was = by.get()
    for _, value in ipairs(rig.others(row)) do
      check(row, value, ...)
      by.set(was)
    end
  end
  local function all(list, under, at)
    for _, row in ipairs(util.flat(list)) do
      local was, path = row.get and row.get(), under .. row.label
      local here = setmetatable({ shown = at.shown and not row.idle }, { __index = at })
      if row.get ~= nil then
        visit(row, path, here)
      end
      if row.health ~= nil then
        visit({ kind = "health", label = row.label, get = row.health.get, set = row.health.set }, path, here)
      end
      if row.gear ~= nil then
        if was == false or was == "off" or row.kind == "pick" and was == "bar" then
          row.set(row.kind == "tick" or row.choices[2].id)
        end
        all(row.gear(), path .. ": ", here)
        if row.get ~= nil and row.get() ~= was then
          row.set(was)
        end
      end
    end
  end
  for _, mode in ipairs(part.icons and { "icons", "bars" } or { "" }) do
    if part.icons then
      part.sections().layout[1].set(mode)
    end
    for _, icon in ipairs({ false, part.icons and part.icons.list()[1] }) do
      for _, section in ipairs(sections.LIST) do
        local at = { mode = mode, icon = icon or nil, section = section.id, shown = true }
        all(part.sections(at.icon)[section.id] or {}, "", at)
      end
    end
  end
end

-- The paths of list as a set.
local function setOf(list)
  local set = {}
  for _, path in ipairs(list) do
    set[path] = true
  end
  return set
end

-- The paths of the settings whose change a preview does not show, besides those for when a part shows: flashes, where
-- things go on the HUD, and what the samples have no case of.
local UNSEEN = setOf({
  "Active buff: Also show on buff bar",
  "Expiring flash",
  "Icon expiring flash",
  "Ready flash",
  "Frames per column",
  "Grow direction",
  "Group with stack bars",
  "HUD scale",
  "Bars per column",
  "Match width",
  "Rows",
  "Sort by time",
  "Wrap",
  "Text align",
  "Colour by",
  "Colour by value: Colour",
  "Target debuff duration",
  "Combat style colours: Necromancy",
  "Combat style colours: Ranged",
  "Combat style colours: Magic",
  "Combat style colours: Melee",
  "Combat style colours: Defensive",
})
-- And those the preview of a bar of icons does not, as it shows nothing running, cooling or stacked. Its icons have no
-- text at all.
local UNSEEN_ON_STRIPS = setOf({
  "Active buff",
  "Charge bars",
  "Duration bar",
  "Expiring border",
  "Expiring border: Border size",
  "Global cooldown swipe: Swipe opacity",
  "Icons per row",
  "Opacity on cooldown",
  "Revolution mark",
  "Stacks text",
  "Stacks text: Text colour",
  "Stacks text: Text size",
})

describe("options pages", function()
  local r, saved, parts, ctx

  before_each(function()
    fake.reset()
    r = rig.create({
      state = function()
        return { style = "necromancy", hands = "one", inCombat = false, hasTarget = false }
      end,
      buffInfo = function()
        return { name = "Haunted" }
      end,
    })
    saved = r.saved
    local added = saved.addBuffRow()
    for i, sprite in ipairs({ 101, 102, 103, 104 }) do
      saved.seeBuff(sprite)
      saved.setBuffCategory(sprite, i % 2 == 0 and "upkeep" or "combat")
      saved.setInBuffRow(added, sprite, true)
    end
    saved.addWindow("CHAT_WINDOW")
    parts, ctx = rig.open(r)
  end)

  -- The part called id.
  local function part(id)
    for _, at in ipairs(parts) do
      if at.part.id == id then
        return at.part
      end
    end
  end

  -- The rows of list the player sees, by label, and their labels in order.
  local function listed(list)
    local byLabel, names = {}, {}
    for i, row in ipairs(form.live(list)) do
      byLabel[row.label], names[i] = row, row.label
    end
    return byLabel, names
  end

  it("keeps each value a setting is given", function()
    for _, at in ipairs(parts) do
      try(at.part, function(row, value)
        row.set(value)
        local where = at.page.id .. " " .. at.part.id .. " " .. row.label
        if row.kind == "colour" then
          assert.are.equal(row.rgbOf(value), row.rgbOf(row.get()), where)
        else
          -- A width the HUD has yet to draw is read as it is saved.
          assert.are.same(value, (row.kind == "number" and row.raw or row).get(), where)
        end
      end)
    end
  end)

  it("has a setting for all that is saved, but for what the HUD, a list or an icon strip sets", function()
    local appearance, bars, left = saved.appearance(), saved.resourceBars(), {}
    -- What saves a setting, which of its arguments names it, and tables with every setting it saves.
    for name, saves in pairs({
      setAppearance = { 1, appearance },
      setElementLabel = { 1, appearance.labels },
      setCooldownBar = { 2, saved.cooldownBar("major") },
      setCooldownBarLabel = { 2, saved.cooldownBar("major").labels },
      setCooldownBarTimer = { 2, saved.cooldownBar("major").timers },
      setBuffTimer = { 2, saved.buffTimers("combatBuffs") },
      setBuffRow = { 2, saved.addedBuffRow("buffs1") },
      setResourceBar = { 2, bars.resource, bars.souls, bars.ammoStacks, bars.castbar },
      setPartyTier = { 2, saved.partyTiers().duo },
      setPartyLabel = { 2, saved.partyTiers().duo.labels },
      setAmmo = { 2, saved.ammo().icon, saved.ammo().text },
      setWindowStyle = { 2, saved.windowStyles().CHAT_WINDOW },
    }) do
      for i = 2, #saves do
        for field in pairs(saves[i]) do
          left[name .. " " .. field] = true
        end
      end
      local save = saved[name]
      saved[name] = function(...)
        left[name .. " " .. tostring((select(saves[1], ...)))] = nil
        return save(...)
      end
    end
    for _, at in ipairs(parts) do
      try(at.part, function(row, value)
        row.set(value)
      end)
      for _, switch in ipairs({ at.page.switch or at.part.enable, at.part.enable }) do
        switch.set(not switch.get())
      end
    end
    local expected = {
      setAppearance = {
        "filterBooks",
        "filterConstitution",
        "filterCurses",
        "filterDefence",
        "filterIncantations",
        "filterMagicAbilities",
        "filterMagicCombat",
        "filterMagicSkilling",
        "filterMagicTeleports",
        "filterMelee",
        "filterNecromancyAbilities",
        "filterPrayers",
        "filterRanged",
        "labels",
        "meterLocked",
        "minimapLock",
        "minimapSpot",
        "minimapX",
        "minimapY",
        "outOfCombatPick",
        "plainBorder",
        "plainFont",
        "plainTitles",
        "theme",
      },
      setCooldownBar = { "keys", "labels", "shared", "styles", "timers", "title" },
      -- What only the timer bars of buffs and debuffs have.
      setCooldownBarTimer = {
        "background",
        "border",
        "colourBy",
        "iconBar",
        "iconGap",
        "iconGrow",
        "iconsPer",
        "shown",
      },
      setBuffRow = { "labels", "name", "sprites", "timers", "title" },
      setResourceBar = { "labels" },
      setPartyTier = { "columns", "labels" },
      setAmmo = { "labels" },
    }
    for name, fields in pairs(expected) do
      for _, field in ipairs(fields) do
        assert.is_true(left[name .. " " .. field], name .. " " .. field)
        left[name .. " " .. field] = nil
      end
    end
    assert.are.same({}, left)
  end)

  it("has a setting of one name in one section on every page", function()
    local homes = {}
    for _, at in ipairs(parts) do
      for _, icon in ipairs({ false, at.part.icons and at.part.icons.list()[1] }) do
        for section, list in pairs(at.part.sections(icon or nil)) do
          for _, row in ipairs(util.flat(list)) do
            homes[row.label] = homes[row.label] or section
            assert.are.equal(homes[row.label], section, at.part.id .. " " .. row.label)
          end
        end
      end
    end
  end)

  it("lists only what changes something as the others stand", function()
    local function names(section)
      local _, out = listed(part("major").sections()[section])
      return out
    end
    local function layout(...)
      assert.are.same({ "Display mode", "Match width", ... }, names("layout"))
    end
    layout("Icon size", "Icon spacing", "Grow direction", "Wrap", "Icons per row")
    saved.setCooldownBarTimer("major", "show", "bars")
    layout("Width", "Height", "Grow direction", "Wrap", "Sort by time")
    assert.are.same({}, names("glows"))
  end)

  it("finds every setting by its name, those that wait on a choice or are for one icon too", function()
    local rows, names, lost = settingsearch.finder(pages.create(ctx), function() end).rows, {}, {}
    local function look(list)
      for _, row in ipairs(util.flat(list)) do
        if (row.get or row.gear or row.press) and not row.link then
          names[row.label] = true
          look(row.gear and row.gear() or {})
        end
      end
    end
    for _, at in ipairs(parts) do
      for _, icon in ipairs({ false, table.unpack(at.part.icons and at.part.icons.list() or {}) }) do
        for _, list in pairs(at.part.sections(icon or nil)) do
          look(list)
        end
      end
    end
    for name in pairs(names) do
      lost[name] = #search.find(rows, name) == 0 or nil
    end
    -- What puts back an enemy hidden or a picture changed is not there until the player has done that.
    assert.are.same({ ["Hidden enemies"] = true, ["Original icon"] = true }, lost)
  end)

  it("says which setting to change first for each one not listed", function()
    -- The rows of a part, by their ids, or their labels with none.
    local function byID(of)
      local out = {}
      for _, list in pairs(of.sections()) do
        for _, row in ipairs(util.flat(list)) do
          out[row.id or row.label] = row
        end
      end
      return out
    end
    for _, mode in ipairs({ "icons", "bars" }) do
      for _, at in ipairs(parts) do
        if at.part.icons ~= nil then
          at.part.sections().layout[1].set(mode)
        end
        for key, row in pairs(byID(at.part)) do
          -- No row brings an enemy hidden from the right click menu.
          if row.idle and row.label ~= "Hidden enemies" then
            local on, brings = nil, false
            for _, each in pairs(byID(at.part)) do
              on = each.label == row.idle and not each.idle and each or on
            end
            local was = on.get()
            for _, value in ipairs(rig.others(on)) do
              on.set(value)
              brings = brings or byID(at.part)[key].idle ~= row.idle
            end
            on.set(was)
            assert.is_true(brings, at.part.id .. " " .. row.label)
          end
        end
      end
    end
  end)

  it("finds a setting that waits on another as that one, those of an icon too", function()
    for _, field in ipairs({ "icon", "name" }) do
      saved.setCooldownBarTimer("major", field, false)
    end
    -- What query lists of the part called id.
    local function names(query, id)
      local out, rows = {}, settingsearch.finder(pages.create(ctx), function() end).rows
      for _, row in ipairs(search.find(rows, query)) do
        if row.key:find("/" .. id .. "/", 1, true) then
          out[#out + 1] = row.name
        end
      end
      return table.concat(out, ", ")
    end
    -- One that is there already is not found as another, though timer bars have one of the same name.
    assert.are.equal("Grow direction", names("grow direction", "major"))
    assert.is_nil(names("position", "major"):find("Display mode"))
    saved.setCooldownBarTimer("major", "show", "bars")
    assert.are.equal("Display mode", names("icon size", "major"))
    assert.are.equal("Display mode", names("position", "major"))
    assert.are.equal("Ability name", names("custom name", "major"))
    assert.are.equal("Show icon", names("background", "major"))
  end)

  it("follows what it inherits until it has its own, and again once Inherit is picked", function()
    local function border(icon)
      return (listed(part("combatBuffs").sections(icon).style)).Border
    end
    -- What is behind the gear of that, by its names.
    local function behind(icon)
      return (listed(border(icon).gear()))
    end
    -- The colour it draws in, its own or not.
    local function colour(icon)
      local row = behind(icon)["Border colour"]
      return row.rgbOf(row.get())
    end
    behind()["Border colour"].set("red")
    assert.are.equal(colour(), colour(101))
    behind(101)["Border size"].set(4)
    behind(101)["Border colour"].set("white")
    behind()["Border colour"].set("gold")
    assert.are.same({ 0xffffff, 4 }, { saved.buffIcon(101).border.colour, saved.buffIcon(101).border.width })
    border(101).set(border(101).choices[1].id)
    assert.are.equal(colour(), colour(101))
  end)

  it("says a part with the plain black line follows the border of the theme", function()
    local function border(id)
      return (listed(part(id).sections().style)).Border
    end
    saved.setTheme("gilded")
    saved.setAppearance("playerBorder", tileborder.HUD.square)
    for _, id in ipairs({ "major", "combatBuffs", "player", "meter" }) do
      local row = border(id)
      local follow = row.choices[1].id
      assert.are.equal(follow, row.get(), id)
      -- The gear has the colour and size of the border it follows, which stay so until one changes.
      local behind = listed(row.gear())
      local before = behind["Border colour"].get()
      behind["Border colour"].set(0x3b82f6, true)
      assert.are.equal("gilded", row.get(), id)
      behind["Border colour"].set(before, true)
      behind["Border size"].set(behind["Border size"].get())
      assert.are.equal(follow, row.get(), id)
      -- A plain line picked is the part's own, black too.
      for _, shape in ipairs({ "square", "rounded" }) do
        row.set(shape)
        listed(row.gear())["Border colour"].set(0x000000)
        assert.are.equal(shape, row.get(), id)
      end
      row.set(follow)
      assert.are.equal(follow, row.get(), id)
    end
    -- One the part starts with reads as it was picked, and turns the colour that shows once it is rounded.
    local row = border("player")
    row.set("square")
    assert.are.equal(0x000000, listed(row.gear())["Border colour"].get())
    row.set("rounded")
    assert.are.equal(tileborder.HUD.rounded, saved.appearance().playerBorder)
    -- A debuff's comes back to its own orange from the game's art.
    border("targetDebuffs").set("square")
    assert.are.equal(tileborder.DEBUFF.colour, saved.buffTimers("targetDebuffs").border.colour)
    assert.are.equal(tileborder.OUTER.gilded, outerborder.ofFrame(saved.appearance(), "meter"))
  end)

  it("has a part inherit still after a colour dragged for its border is cancelled", function()
    local row = listed(part("player").sections().style).Border
    local colour = listed(row.gear())["Border colour"]
    local before = colour.get()
    colour.set(0x123456, true)
    assert.are.equal(0x123456, saved.appearance().playerBorder.colour)
    colour.set(before, true)
    assert.are.equal("hud", saved.appearance().playerBorder)
    -- A step down from the least size changes nothing either.
    listed(row.gear())["Border size"].set(1)
    assert.are.equal("hud", saved.appearance().playerBorder)
  end)

  it("gives every frame and bar one Border, with a plain line's colour and size behind it", function()
    -- The Border of the part called id, with the rows its gear shows by their names.
    local function border(id)
      local row = listed(part(id).sections().style).Border
      return row, (listed(row.gear()))
    end
    local function offers(id)
      local out = {}
      for i, choice in ipairs(border(id).choices) do
        out[i] = choice.label
      end
      return table.concat(out, ", ")
    end
    local ART = "Game window, Stone and gold, Old school, Silver"
    assert.are.equal("Inherit (Global), None, Rounded, Square, Game frame, " .. ART, offers("player"))
    assert.are.equal("Inherit (Global), None, Rounded, Square, " .. ART, offers("souls"))
    assert.are.equal("None, Rounded, Square, " .. ART, offers("meter"))
    local row, behind = border("player")
    behind["Border colour"].set("red")
    behind["Border size"].set(5)
    row.set("square")
    local function own()
      return saved.appearance().playerBorder
    end
    local red = behind["Border colour"].rgbOf("red")
    assert.are.equal(tileborder.new(red, 5, false), own())
    assert.are.same({ "square", "red" }, { row.get(), behind["Border colour"].get() })
    row.set("none")
    assert.are.equal(tileborder.new(red, 0, false), own())
    row.set("game")
    assert.are.same({ "game", "game" }, { own(), row.get() })
    row.set("hud")
    assert.are.equal("hud", own())
    -- One wider than fits says how wide it draws, and keeps its width for a larger frame.
    behind["Border size"].set(8)
    saved.setAppearance("playerHeight", 20)
    behind = select(2, border("player"))
    behind["Border colour"].set("blue")
    assert.are.same({ 4, 8 }, { behind["Border size"].get(), own().width })
    -- A thin bar has room for a thin line alone, and the same list, as its page would be built again for another while
    -- the player types a height.
    local list = offers("souls")
    saved.setResourceBar("souls", "height", 5)
    row, behind = border("souls")
    row.set("square")
    assert.are.equal(list, offers("souls"))
    assert.is_nil(behind["Border size"])
  end)

  it("offers the borders of the game's art wherever a border goes round a part, and none for a single icon", function()
    -- How many of them part's Border, as label names it, lists, each with its own colour and size behind the gear.
    local function takes(each, label)
      local taken = 0
      for _, choice in ipairs(outerborder.LIST) do
        local row = listed(each.sections().style)[label]
        local listedAs = looks.find(row.choices, choice.id)
        if listedAs ~= nil then
          assert.are.equal(choice, listedAs)
          row.set(choice.id)
          row = listed(each.sections().style)[label]
          local behind, order = listed(row.gear())
          local colour = behind["Border colour"]
          assert.are.same({ choice.id, "Border colour", "Border size" }, { row.get(), order[1], order[2] }, each.id)
          assert.are.same({ "default", choice.rgb }, { colour.get(), colour.rgbOf("default") }, each.id)
          colour.set("red")
          behind["Border size"].set(6)
          assert.are.same({ choice.id, "red", 6 }, { row.get(), colour.get(), behind["Border size"].get() }, each.id)
          -- The colour its art reads as is one over the art too, which Default takes off again.
          for _, value in ipairs({ choice.rgb, "default" }) do
            colour.set(value)
            assert.are.equal(value, colour.get(), each.id)
          end
          taken = taken + 1
        end
      end
      return taken
    end
    for _, at in ipairs(parts) do
      local rows = listed(at.part.sections and at.part.sections().style or {})
      if rows.Border ~= nil then
        assert.are.equal(#outerborder.LIST, takes(at.part, "Border"), at.part.id)
      end
      if rows["Icon border"] ~= nil then
        assert.are.equal(0, takes(at.part, "Icon border"), at.part.id)
      end
    end
    -- One that inherits it from its bar has nothing of it to change.
    saved.setTheme("stone")
    local major = part("major")
    local icon = listed(major.sections(major.icons.list()[1]).style).Border
    assert.are.same({ "bar", {} }, { icon.get(), (listed(icon.gear())) })
  end)

  it("lets each frame have its title bar or not, while its border and its name leave room for one", function()
    local function title(id)
      return listed(part(id).sections().style)["Title bar"]
    end
    -- What brings the boss's back, which the search offers for it.
    local function waitsOn()
      for _, row in ipairs(util.flat(part("boss").sections().style)) do
        if row.label == "Title bar" then
          return row.idle
        end
      end
    end
    assert.are.same({ nil, "Border" }, { title("boss"), waitsOn() })
    saved.setTheme("stone")
    for _, id in ipairs({ "player", "target", "boss", "meter" }) do
      local row = title(id)
      assert.are.equal("hud", row.get(), id)
      for _, choice in ipairs({ "on", "off" }) do
        row.set(choice)
        assert.are.equal(choice == "on", select(2, outerborder.ofFrame(saved.appearance(), id)) ~= nil, id)
      end
    end
    saved.setElementLabel("bossName", "on", false)
    assert.are.same({ nil, "Name text" }, { title("boss"), waitsOn() })
  end)

  it(
    "draws the border of a theme round each part inside its preview, clear of the words under a strip of icons",
    function()
      saved.setTheme("stone")
      for _, at in ipairs(parts) do
        for columns = 1, listed(at.part.sections().style or {}).Border and 4 or 0 do
          local where = at.part.id .. " " .. columns
          local layer, from = fake.component(), #fake.created
          local stage = { w = grid.width(columns) - 2, h = 102, down = 0, ctx = ctx, part = at.part }
          stage.say, stage.over = function() end, fake.component()
          at.part.preview(layer, stage).show()
          local count = 0
          for i = from + 1, #fake.created do
            local c = fake.created[i]
            if c.sprite == gameids.Sprite.RS3_LEGACY_CHILD_CONTENT_TILE and fake.shown(c) then
              local border = fake.parentOf(c)
              count = count + 1
              local foot = at.part.icons and 84 or stage.h
              assert.is_true(border.y >= 0 and border.y + border.height <= foot, where)
              assert.is_true(border.x >= 0 and border.x + border.width <= stage.w, where)
            end
          end
          -- The icons, the ammo icon, adrenaline and, where there is room, both frames on Global settings.
          local least = at.part.id == "global" and (columns > 2 and 5 or 3) or 1
          assert.is_true(count >= least, where .. " " .. count)
        end
      end
    end
  )

  it("sets a theme in one pick, with title bars offered once a border can hold them", function()
    local function theme()
      return listed(part("global").sections().theme)
    end
    assert.are.same({ "Theme" }, select(2, theme()))
    theme().Theme.set("gilded")
    assert.are.same({ "gilded", "all" }, { theme().Theme.get(), theme()["Title bars"].get() })
    assert.are.equal("gilded", listed(part("global").sections().style).Border.get())
  end)

  it("offers no choice that the game cuts short in its list", function()
    -- The arrow and the space round the text.
    local room = controls.W - 40
    for _, at in ipairs(parts) do
      for _, rows in pairs(at.part.sections()) do
        for _, row in ipairs(util.flat(rows)) do
          for _, choice in ipairs(row.kind == "pick" and row.choices or {}) do
            assert.is_true(textfit.windowWidth(choice.label, draw.POINTS.row) <= room, choice.label)
          end
        end
      end
    end
  end)

  it("leaves out the damage meter's own background and border while it matches the windows", function()
    local function style()
      return listed(part("meter").sections().style)
    end
    local byLabel, names = style()
    assert.are.same({ "Ability breakdown", "Match window skins", "Background", "Border" }, names)
    byLabel["Match window skins"].set(true)
    assert.are.same({ "Ability breakdown", "Match window skins" }, select(2, style()))
  end)

  it(
    "has no colour for the boss's health, which keeps the game's, but a border, a size and a look for its icons",
    function()
      local boss, target = part("boss").sections(), part("target").sections()
      assert.are.same({ "Lifepoints colour", "Bar texture", "Border", "Reverse fill" }, select(2, listed(target.style)))
      assert.are.same(
        { "Bar texture", "Border", "Reverse fill", "Icon background", "Icon border" },
        select(2, listed(boss.style))
      )
      assert.are.same(
        { "Match width", "Width", "Height", "Icon size", "Icon spacing", "Icon position" },
        select(2, listed(boss.layout))
      )
      -- It shows out of combat too, as the game's bar does.
      assert.are.same({ "Hide game boss bar", "Hide game boss timer" }, select(2, listed(boss.visibility)))
    end
  )

  it("starts the boss's icons with no background or border, and takes one picked off again", function()
    local style = listed(part("boss").sections().style)
    for label, picked in pairs({ ["Icon background"] = "white", ["Icon border"] = "rounded" }) do
      local row = style[label]
      assert.are.equal("none", row.get())
      row.set(picked)
      assert.are.equal(picked, row.get())
      row.set("none")
      assert.are.equal("none", row.get())
    end
    local order = listed(listed(part("boss").sections().text)["Icon order number"].gear())
    assert.are.equal(9, order["Text size"].get())
  end)

  it("steps the extra action button's number through every size, past those of the HUD's font", function()
    saved.setAppearance("font", "verdana")
    local size = listed(listed(part("extraAction").sections().text)["Cooldown text"].gear())["Text size"]
    assert.are.same(
      { "VERDANA_13PT_BOLD", "NOTOSANS_BOLD_16", "NOTOSANS_BOLD_24" },
      { size.fontOf(13), size.fontOf(16), size.fontOf(24) }
    )
  end)

  it("sets the box of the boss's order numbers behind their gear", function()
    local order = listed(listed(part("boss").sections().text)["Icon order number"].gear())
    assert.are.same({ 0x000000, "square" }, { order.Background.get(), order.Border.get() })
    assert.are.same({ "white", 1 }, { order["Border colour"].get(), order["Border size"].get() })
    order.Background.set("gold")
    order.Border.set("none")
    local look = ctx.hudLook().frames.boss
    assert.are.same({ order.Background.rgbOf("gold"), 0 }, { look.order.background, look.order.border.width })
  end)

  it("puts a boss text at the square picked, on the bar or off it", function()
    local position = listed(listed(part("boss").sections().text)["Phase text"].gear()).Position
    for _, place in ipairs({ "top3", "left2", "in5" }) do
      position.set(place)
      assert.are.equal(place, position.get())
    end
    local phase = saved.appearance().labels.bossPhase
    assert.are.same({ false, 5 }, { phase.outside, phase.place })
  end)

  it("has the same settings for the icons of every part, and for each text on them", function()
    local LOOK, MARKS = { "background", "border" }, { "expiring border", "expiring flash" }
    local ROW = { "icon size", "icon spacing", table.unpack(LOOK) }
    local ENDING = { table.unpack(ROW) }
    table.move(MARKS, 1, #MARKS, #ENDING + 1, ENDING)
    local ONE = { "icon", table.unpack(LOOK) }
    table.move(MARKS, 1, #MARKS, #ONE + 1, ONE)
    local BUFF_TEXTS = { "Duration text", "Stacks text", "Name text" }
    -- By part, and for one icon of a bar the key of that, the settings of its icons and the texts on those. One part
    -- has one icon, a boss's icons and the combat mode never run out, and the game draws the button.
    local cases = {
      { "target", ENDING, { "Icon duration", "Icon stacks", "Icon name" }, page = "plates" },
      { "combatBuffs", ENDING, BUFF_TEXTS },
      { "targetDebuffs", ENDING, BUFF_TEXTS },
      { "buffs1", ENDING, BUFF_TEXTS },
      { "buffs1", ONE, BUFF_TEXTS, icon = 101 },
      {
        "major",
        ENDING,
        { "Duration text", "Cooldown text", "Keybind text", "Stacks text", "Ability name", "Item name" },
      },
      { "major", ONE, { "Duration text", "Cooldown text", "Keybind text" }, icon = "NECROMANCY_BLOAT" },
      { "boss", ROW, { "Icon stacks", "Icon order number" } },
      { "combatMode", ROW, { "Auto Revolution letter" } },
      { "ammoIcon", { "icon size", table.unpack(LOOK) }, { "Name text", "Duration text" } },
      { "extraAction", {}, { "Cooldown text" } },
    }
    for _, case in ipairs(cases) do
      local name = case[1] .. (case.icon and " icon" or "")
      local found, rowOf = {}, {}
      for _, at in ipairs(parts) do
        if at.part.id == case[1] and (case.page or at.page.id) == at.page.id then
          for _, section in pairs(at.part.sections(case.icon)) do
            for label, row in pairs((listed(section))) do
              rowOf[label] = row
              -- A page with a frame's settings beside them says which are the icons'.
              found[label:lower()], found[label:gsub("^Icon ", ""):lower()] = true, true
            end
          end
        end
      end
      for _, setting in ipairs(case[2]) do
        assert.is_true(found[setting], name .. ": " .. setting)
      end
      for _, text in ipairs(case[3]) do
        local row = rowOf[text]
        assert.is_not_nil(row, name .. ": " .. text)
        if row.kind == "pick" then
          row.set(row.choices[2].id)
        end
        local behind = listed(util.flat(row.gear()))
        for _, setting in ipairs({ "Placement", "Position", "X offset", "Y offset", "Text size", "Text colour" }) do
          assert.is_not_nil(behind[setting], name .. ": " .. text .. ": " .. setting)
        end
      end
    end
  end)

  -- The Target part of the Nameplates page.
  local function plateTexts()
    for _, at in ipairs(parts) do
      if at.page.id == "plates" and at.part.id == "target" then
        return listed(at.part.sections().text)
      end
    end
  end

  it("offers Text align only for a text that can sit outside an icon", function()
    local function offers(text)
      for _, row in ipairs(util.flat(text.gear())) do
        if row.label == "Text align" then
          return true
        end
      end
      return false
    end
    local boss = listed(part("boss").sections().text)
    assert.is_true(offers(boss["Icon stacks"]))
    assert.is_false(offers(boss["Phase text"]))
    assert.is_false(offers(listed(part("player").sections().text)["Name text"]))
  end)

  it("offers Shorten to fit, on from the start, only for a name above or below its icon", function()
    saved.setElementLabel("targetPlateName", "on", true)
    for _, name in ipairs({ "targetPlateName", "targetPlateTime" }) do
      saved.setElementLabel(name, "outside", true)
      saved.setElementLabel(name, "place", 8)
    end
    local function shorten(text)
      return listed(util.flat(plateTexts()[text].gear()))["Shorten to fit"]
    end
    assert.is_true(shorten("Icon name").get())
    shorten("Icon name").set(false)
    assert.is_true(saved.appearance().labels.targetPlateName.full)
    assert.is_nil(shorten("Icon duration"))
    saved.setElementLabel("targetPlateName", "place", 4)
    assert.is_nil(shorten("Icon name"))
  end)

  it("names a debuff for the nameplate and the Target debuffs bar alike, and turns no text of that bar on", function()
    assert.is_nil(plateTexts()["Rename debuff"])
    saved.setElementLabel("targetPlateName", "on", true)
    local debuff = plateTexts()["Rename debuff"].choices[2].id
    plateTexts()["Rename debuff"].set(debuff)
    plateTexts()["Custom name"].set("Vuln")
    assert.are.equal("Vuln", listed(part("targetDebuffs").sections(debuff).text)["Custom name"].get())
    assert.is_nil(saved.buffIcon(debuff).labels)
    -- Named on the bar's page, the debuff has its name turned on there, which clearing it here ends too.
    listed(part("targetDebuffs").sections(debuff).text)["Custom name"].set("V")
    assert.is_true(saved.buffIcon(debuff).labels.Name.on)
    plateTexts()["Custom name"].set("")
    assert.is_nil(saved.buffIcon(debuff))
    assert.are.equal("", plateTexts()["Custom name"].get())
  end)

  it("has Default give the line its shape starts with", function()
    local row = listed(part("global").sections().style).Border
    for _, shape in ipairs({ "square", "rounded" }) do
      row.set(shape)
      local colour = listed(row.gear())["Border colour"]
      assert.are.equal("default", colour.get())
      colour.set("red")
      colour.set("default")
      assert.are.equal(tileborder.HUD[shape], saved.appearance().hudBorder)
    end
  end)

  it("says a text's colour comes from Global settings only where it does", function()
    -- The first choice of a text's colour, and the colour it stands for.
    local function follows(id, label)
      local colour = listed(listed(part(id).sections().text)[label].gear())["Text colour"]
      return { colour.choices[1].label, colour.rgbOf(colour.choices[1].id) }
    end
    saved.setAppearance("textColour", "yellow")
    assert.are.same({ "Inherit (Global)", 0xffea00 }, follows("major", "Cooldown text"))
    assert.are.same({ "Default", ctx.hudLook().highlights.run.rgb }, follows("major", "Duration text"))
    assert.are.same({ "Default", 0xffffff }, follows("meter", "Name text"))
    assert.are.same({ "Default", 0xffd24a }, follows("meter", "Rate text"))
    assert.are.same({ "Default", 0xffffff }, follows("boss", "Timer text"))
    assert.are.same({ "Inherit (Global)", 0xffea00 }, follows("duo", "Name text"))
    saved.setPartyTier("duo", "textColour", "white")
    assert.are.same({ "Default", 0xffffff }, follows("duo", "Name text"))
  end)

  it("sets every action bar on one page, with an opacity for each that fades and when none does", function()
    saved.setAppearance("fadeBar1", true)
    saved.setAppearance("fadeBar3", true)
    saved.setAppearance("hoverBar3", false)
    local bySection = part("bars").sections()
    local _, visibility = listed(bySection.visibility)
    local _, opacity = listed(bySection.style)
    assert.are.same({
      {
        "Main bar",
        "Action bar 2",
        "Action bar 3",
        "Action bar 4",
        "Action bar 5",
        "Show all bars on mouseover",
        "Faded bars show in full while the game's interface is unlocked or in its edit mode.",
      },
      { "Main bar opacity", "Action bar 3 opacity" },
    }, { visibility, opacity })
  end)

  it("shows each change in the preview, or is one of the few it cannot", function()
    local wrong, seen, groups = {}, {}, {}
    for _, at in ipairs(parts) do
      local id, group = at.part.id, at.part.group or at.part.id
      if not groups[group] then
        groups[group] = true
        local picture = at.part.preview(fake.component(), {
          w = 866,
          h = 102,
          down = 0,
          ctx = ctx,
          part = at.part,
          say = function() end,
          over = fake.component(),
        })
        local function writes(icon)
          fake.writes = 0
          picture.show(icon)
          return fake.writes
        end
        try(at.part, function(row, value, path, where)
          local name = table.concat({ id, where.mode, where.icon and "icon" or "bar", path }, " ")
          -- Trying the number before one of these left it with the number it inherits as its own.
          local tried = seen[name] or row.label:find("^Inherit %a+ from") ~= nil
          local onIcons = where.mode == "icons" and (where.section == "text" or path == "Custom name")
          if where.section ~= "visibility" and where.shown and not tried and not onIcons then
            writes(where.icon)
            local steady = writes(where.icon)
            row.set(value)
            seen[name] = writes(where.icon) ~= steady
            local unseen = UNSEEN[path] or at.part.icons ~= nil and UNSEEN_ON_STRIPS[path] or false
            wrong[name] = seen[name] == unseen or nil
          end
        end)
      end
    end
    assert.are.same({}, wrong)
  end)

  -- Calls check(layer, scale, what) for the target's nameplate as its preview draws it, with its icons on each side of
  -- it and their time outside them, or inside with a line for each, at each size of the options window.
  local function eachPlatePreview(check)
    local plate, over = nil, fake.component()
    for _, at in ipairs(parts) do
      plate = at.page.id == "plates" and at.part.id == "target" and at.part or plate
    end
    for _, side in ipairs({ "top", "bottom", "left", "right" }) do
      for _, at in ipairs({ 2, 8, 5 }) do
        saved.setAppearance("targetPlateSide", side)
        saved.setAppearance("targetPlatePer", at == 5 and 1 or 10)
        saved.setElementLabel("targetPlateTime", "outside", at ~= 5)
        saved.setElementLabel("targetPlateTime", "place", at)
        for _, scale in ipairs({ 0.5, 0.75, 1, 1.5, 2 }) do
          local layer = fake.component()
          draw.scale(layer, scale)
          plate.preview(layer, { w = 866, h = 102, ctx = ctx, part = plate, say = function() end, over = over }).show()
          check(layer, scale, table.concat({ side, at, scale }, " "))
        end
      end
    end
  end

  it("keeps the nameplate, its icons and the texts outside them inside its preview, however large", function()
    saved.setAppearance("targetPlateIcon", 56)
    for _, border in ipairs({ tileborder.HUD.square, tileborder.OUTER.gilded }) do
      saved.setAppearance("hudBorder", border)
      -- The clear edge of the border's art, in units.
      local clear = border.outer and 2 or 0
      eachPlatePreview(function(layer, scale, what)
        fake.find(function(c, d)
          if fake.under(c, layer) and fake.shown(c) and (d.content == "27" or d.sprite ~= nil) then
            -- To a pixel, as each part rounds on its own.
            local y, foot = fake.place(c).y, (102 + clear) * scale + 1
            assert.is_true(y >= 0 and y + d.height <= foot, what .. " " .. y)
          end
        end)
      end)
    end
  end)

  it("has the nameplate in the middle of its preview, whatever the size of the options window", function()
    eachPlatePreview(function(layer, scale, what)
      local name = fake.find(function(c, d)
        return d.content == "Rasial" and fake.under(c, layer)
      end)
      local bar = fake.parentOf(name)
      assert.is_true(math.abs(fake.place(bar).x + bar.width / 2 - 866 * scale / 2) <= 1, what)
    end)
  end)

  it("has each section at one place across, on every page", function()
    local across = {}
    for _, at in ipairs(parts) do
      ctx.open(at.page.id, at.tab.id, at.part.id)
      rig.frame()
      for _, section in ipairs(sections.LIST) do
        if #form.live(at.part.sections()[section.id] or {}) > 0 then
          local x = samples.label(section.label).x
          across[section.id] = across[section.id] or x
          assert.are.equal(across[section.id], x, at.part.id .. " " .. section.id)
        end
      end
    end
  end)

  it("builds no more than 1,200 components for a page, and writes nothing while nothing changes", function()
    r.window.shutdown()
    local hud = fake.live(r.root)
    r = rig.create()
    parts, ctx = rig.open(r)
    for _, at in ipairs(parts) do
      ctx.open(at.page.id, at.tab.id, at.part.id)
      rig.frame()
      assert.is_true(fake.live(r.root) - hud <= 1200, at.part.id)
      fake.writes = 0
      rig.frame()
      r.window.checkPage()
      rig.frame()
      assert.are.equal(0, fake.writes, at.part.id)
    end
  end)
end)
