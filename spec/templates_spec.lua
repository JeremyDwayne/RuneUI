local alerts = require("src/settings/alerts")
local bossmodel = require("src/track/bossmodel")
local fake = require("spec/support/fake_ui")
local fakeStore = require("spec/support/fake_store")
local fit = require("src/settings/fit")
local labels = require("src/settings/labels")
local layout = require("src/lib/layout")
local modules = require("src/data/modules")
local profiles = require("src/settings/profiles")
local profilestring = require("src/settings/profilestring")
local samplefight = require("src/track/samplefight")
local samples = require("spec/support/samples")
local savedbuffrows = require("src/settings/savedbuffrows")
local savedcooldownbars = require("src/settings/savedcooldownbars")
local settings = require("src/settings/settings")
local skilling = require("src/data/skilling")
local style = require("src/settings/style")
local templates = require("src/settings/templates")
local tileborder = require("src/settings/tileborder")
local view = require("src/elements/view")
local windows = require("spec/support/gamewindows")

-- The settings of a profile written from the template named name, loaded as the game loads them.
local function loaded(name)
  local store = fakeStore()
  for _, template in ipairs(templates.LIST) do
    if template.name == name then
      templates.write(store, template)
    end
  end
  return settings.load(store), store
end

-- The ids of the parts that are off in on, a modules.state result, but for the filters of the game's ability books,
-- which every template leaves off.
local function partsOff(on)
  local out = {}
  for _, module in ipairs(modules.LIST) do
    out[#out + 1] = not on[module.id] and module.under ~= "filterBooks" and module.id or nil
  end
  return out
end

describe("templates", function()
  it(
    "shows less in Leveling than in Endgame, and less again in Essentials, which leaves the game its buff bars",
    function()
      -- What name leaves out: the parts and bars it has off, and whether it reminds of an overload.
      local function without(name)
        local s = loaded(name)
        local on = modules.state(s, {})
        local out = partsOff(on)
        for _, bar in ipairs({ "familiarLife", "familiarPoints" }) do
          out[#out + 1] = not s.resourceBars()[bar].on and bar or nil
        end
        for _, group in ipairs(s.cooldownBarNames()) do
          out[#out + 1] = not s.cooldownBar(group).on and s.cooldownBar(group).title or nil
        end
        for _, group in ipairs(s.addedBuffRowNames()) do
          out[#out + 1] = not s.addedBuffRow(group).on and "Defensives buffs" or nil
        end
        out[#out + 1] = #s.keptFamilies() == 0 and "overload" or nil
        local hides = modules.hides(on, s.appearance(), {})
        return table.concat(out, " "), hides.buffs or hides.debuffs
      end
      assert.are.same({ "familiarLife familiarPoints", true }, { without("Endgame") })
      assert.are.same(
        { "nameplates enemyNames meter familiarLife familiarPoints overload", true },
        { without("Leveling") }
      )
      assert.are.same({
        "party combatBuffs upkeepBuffs playerDebuffs nameplates enemyNames meter familiarLife familiarPoints "
          .. "Utility Defensives Conjures Defensives buffs overload",
        false,
      }, { without("Essentials") })
    end
  )

  it("keeps an overload up in Endgame, with prayer and the damage meter shown", function()
    local defaults, s = settings.load(fakeStore()), loaded("Endgame")
    assert.are.same({ "overload" }, s.keptFamilies())
    local look = defaults.appearance()
    look.playerWidth, look.playerHeight, look.targetWidth, look.targetHeight = 220, 40, 220, 40
    look.combatBuffsIcon, look.font, look.meter = 32, "verdana", true
    look.targetPlateFont, look.playerPlateFont, look.enemyPlateFont = "verdana", "verdana", "verdana"
    look.targetPlateIconBackground = 0x3a3a3a
    look.labels.playerPrayer.on = true
    assert.are.same(look, s.appearance())
  end)

  it(
    "puts the damage meter right of the target frame where the game window is wide enough, else at its edge",
    function()
      local function meterX(windowWidth)
        local store = fakeStore()
        templates.write(store, templates.named("Endgame"), 1041, windowWidth)
        return settings.load(store, 1041, windowWidth).positions().meter.x
      end
      assert.are.same({ 583, 728, 729 }, { meterX(1710), meterX(2001), meterX(2002) })
    end
  )

  it("starts every part where Reset positions puts it", function()
    local function new()
      local store = fakeStore()
      templates.write(store, templates.named("Endgame"), 1041, 2560)
      return settings.load(store, 1041, 2560)
    end
    local s, untouched = new(), new()
    s.setPosition("meter", { x = 0, y = -300, anchorX = 0.5, anchorY = 1 })
    s.setAnchor("player", nil)
    s.resetPositions()
    assert.are.same(untouched.positions(), s.positions())
    assert.are.same(untouched.anchors(), s.anchors())
  end)

  it("puts the boss frame, party frames, sidebar and damage meter clear of the windows and the HUD", function()
    for _, screen in ipairs({ { 1080, 1920, 1 }, { 1041, 1709, 1 }, { 1041, 1709, 1.15 } }) do
      local h, w, scale = table.unpack(screen)
      local open, store = layout.scaled(windows.boxes(windows.DEFAULT, h, w), 1 / scale), fakeStore()
      h, w = h / scale, w / scale
      templates.write(store, templates.named("Endgame"), h, w, open)
      local at = settings.load(store, h, w).positions()
      local parts = { sidebar = { 64, 260 }, boss = { 300, 40 }, party = { 120, 292 }, meter = { 272, 172 } }
      for name, box in pairs(parts) do
        local x, y = at[name].x, at[name].y
        assert.is_true(x >= -w / 2 and x + box[1] <= w / 2 and y >= -h and y + box[2] <= 0, name)
        for i, window in ipairs(table.move(open, 1, #open, 4, fit.around(-at.major.y))) do
          assert.is_false(layout.touches(x, y, box[1], box[2], window, 0), name .. " " .. i)
        end
      end
    end
  end)

  it("leaves the boss frame room for its kill timer and icons, and for a width of the player's own", function()
    for _, screen in ipairs({ { 700, 1240, 300 }, { 1080, 1920, 600 } }) do
      fake.reset()
      local h, w, width = table.unpack(screen)
      local s = settings.load(fakeStore(), h, w, function()
        return windows.boxes(windows.DEFAULT, h, w)
      end)
      s.setAppearance("bossWidth", width)
      s.resetPositions()
      local root = fake.component()
      local frame = view.bossFrame(root, view.tooltip(root), function()
        return {}
      end)
      frame.setLook(style.look(s.appearance(), nil, s.resourceBars(), s.partyTiers()))
      frame.update(bossmodel.create().update(samplefight.BOSS, "short", samplefight.BOSS_TIMER))
      local at, b = s.positions().boss, frame.bounds
      for i, window in ipairs(select(3, s.hudRoom())) do
        assert.is_false(layout.touches(at.x + b.x, at.y + b.y, b.w, b.h, window, 0), width .. " " .. i)
      end
    end
  end)

  it("puts Defensives in rows that fit beside Utility as an earlier profile's positions are reset", function()
    local s = settings.load(fakeStore(), 1080, 1920)
    assert.are.equal(10, s.cooldownBar("custom1").perRow)
    s.resetPositions()
    assert.are.equal(5, s.cooldownBar("custom1").perRow)
    s.setCooldownBar("custom1", "perRow", 3)
    s.resetPositions()
    assert.are.equal(3, s.cooldownBar("custom1").perRow)
    -- The first bar a player adds to a Blank profile takes the name Defensives had, and keeps its rows.
    s.resetDefaults(templates.BLANK)
    local own = s.addCooldownBar()
    s.setCooldownBar(own, "perRow", 12)
    s.resetPositions()
    assert.are.same({ "custom1", 12 }, { own, s.cooldownBar(own).perRow })
  end)

  it("keeps where it clears the windows as the HUD's scale changes", function()
    local store = fakeStore()
    templates.write(store, templates.named("Leveling"), 1000, 2000, windows.boxes({ "bars5" }, 1000, 2000))
    local s = settings.load(store, 1000, 2000)
    local up = -s.positions().major.y
    s.setHudScale(50)
    assert.are.same({ 406, 812 }, { up, -s.positions().major.y })
  end)

  it("draws a black line round every icon of the cooldown bars and the ammo in use", function()
    local s = loaded("Endgame")
    assert.are.same(tileborder.HUD.square, s.ammo().icon.border)
    for _, name in ipairs(s.cooldownBarNames()) do
      assert.are.same(tileborder.HUD.square, s.cooldownBar(name).border, name)
    end
  end)

  it("marks what is kept up on the buff rows with a border and a flash, and cooldown icons with a flash", function()
    local s = loaded("Endgame")
    local shared = alerts.shared(s.appearance())
    local function marks(row, kept)
      return { alerts.of("alertBorder", kept, nil, row, shared), alerts.of("alertFlash", kept, nil, row, shared) }
    end
    assert.are.same({ alerts.DEFAULTS.alertBorder, 0xffffff }, marks(s.buffTimers("upkeepBuffs"), true))
    assert.are.same({}, marks(s.buffTimers("combatBuffs"), false))
    for _, name in ipairs(s.cooldownBarNames()) do
      assert.are.same({ [2] = 0xffffff }, marks(s.cooldownBar(name).timers, true), name)
    end
  end)

  it("holds each cooldown bar's list in one row, Defensives in two, with debuff bars under both frames", function()
    local s = loaded("Endgame")
    for _, name in ipairs(s.cooldownBarNames()) do
      for _, combat in ipairs({ "magic", "ranged", "melee", "necromancy" }) do
        local rows = name == "custom1" and 2 or 1
        assert.is_true(#s.barAbilities(name, combat) <= rows * s.cooldownBar(name).perRow, name)
      end
    end
    for row, frame in pairs({ playerDebuffs = "player", targetDebuffs = "target" }) do
      local timers, anchor = s.buffTimers(row), s.anchors()[row]
      assert.are.same({ "bars", 220, frame, "bottom" }, { timers.show, timers.width, anchor.target, anchor.side })
    end
  end)

  it("writes every template in Verdana, its bars, party sizes, labels and nameplates too", function()
    for _, template in ipairs(templates.LIST) do
      local s = loaded(template.name)
      local look = style.look(s.appearance(), nil, s.resourceBars(), s.partyTiers())
      local percent = look.bars.resource
      assert.are.same({
        "VERDANA_13PT_BOLD",
        "VERDANA_11PT_BOLD",
        "verdana",
        "verdana",
        "VERDANA_11PT_BOLD",
      }, {
        look.fonts.body,
        labels.font(percent.labels.value, look, "body", percent.family),
        look.party.duo.family,
        look.plates.target.family,
        style.plateFont(look.plates.player, 1),
      }, template.name)
    end
    assert.are.equal("museo", settings.load(fakeStore({ upgraded = { version = 8 } })).appearance().font)
  end)

  it("grows a duo and a party down in columns and shows your own frame in every group size", function()
    for _, template in ipairs(templates.LIST) do
      local tiers = loaded(template.name).partyTiers()
      local shown = {}
      for id, tier in pairs(tiers) do
        shown[id] = tier.showSelf
      end
      assert.are.same({ "downright", "downright" }, { tiers.duo.grow, tiers.party.grow }, template.name)
      assert.are.same({ duo = true, party = true, large = true, raid = true }, shown, template.name)
    end
    local earlier = settings.load(fakeStore({ upgraded = { version = 8 } })).partyTiers()
    assert.are.same({ "rightdown", false }, { earlier.duo.grow, earlier.duo.showSelf })
  end)

  it(
    "starts every template with 220 by 40 frames, the global cooldown on adrenaline and the party grid free",
    function()
      for _, template in ipairs(templates.LIST) do
        local s = loaded(template.name)
        local look, anchors = s.appearance(), s.anchors()
        assert.are.same({ 220, 40, 220, 40 }, {
          look.playerWidth,
          look.playerHeight,
          look.targetWidth,
          look.targetHeight,
        }, template.name)
        assert.are.same({ 4, "resource", "top", "rotation" }, {
          s.resourceBars().globalbar.height,
          anchors.globalbar.target,
          anchors.globalbar.side,
          anchors.resource.target,
        }, template.name)
        for name in pairs(s.resourceBars()) do
          assert.are.equal("anchor", s.matchOf(name), template.name .. " " .. name)
        end
        assert.are.same({ nil, s.positions().party }, { anchors.party, settings.load(fakeStore()).positions().party })
      end
    end
  )

  it("makes a Defensives buff group of the defensive abilities above the combat buffs for combat", function()
    for _, name in ipairs({ "Endgame", "Leveling", "Essentials" }) do
      local s = loaded(name)
      local group = s.addedBuffRow(s.addedBuffRowNames()[1])
      assert.are.same({ "Defensives", 36 }, { group.title, group.size }, name)
      assert.are.same({
        "DEFENCE_RESONANCE",
        "DEFENCE_REFLECT",
        "DEFENCE_BARRICADE",
        "DEFENCE_DEVOTION",
        "DEFENCE_DIVERT",
        "DEFENCE_ANTICIPATION",
        "DEFENCE_FREEDOM",
        "DEFENCE_PREPARATION",
        "DEFENCE_HEROISM",
        "DEFENCE_NATURAL_INSTINCT",
        "MAGIC_DISRUPTION_SHIELD",
      }, group.sprites, name)
      local anchor = s.anchors()[group.name]
      assert.are.same({ "combatBuffs", "top", "center" }, { anchor.target, anchor.side, anchor.align }, name)
    end
  end)

  it("fills the Buffs page lists from the start, hiding what the cooldown icons, bars and Defensives show", function()
    local S, O = id.Sprite, id.Obj
    local function rows(name, sprites)
      local categories = loaded(name).buffCategories()
      local out = {}
      for i, sprite in ipairs(sprites) do
        out[i] = categories[tostring(sprite)] or "none"
      end
      return out
    end
    local sprites = {
      S.BUFF_ICON_BALANCE_BY_FORCE,
      S.BUFF_ICON_ANCIENT_MAGICKS_INCITE_FEAR,
      S.BUFF_ICON_ANCIENT_MAGICKS_EXSANGUINATE,
      S.COMBAT_ABILITY_ICON_MAGIC_SOLAR_CHARGE,
      S.BUFF_ICON_MELEE_BLOODLUST,
      S.AIF_ATTRIB_DEFENCE_ICONS_1_3,
      S.AIF_ATTRIB_DEFENCE_ICONS_1_1,
      S.AIF_ATTRIB_DEFENCE_ICONS_1_12,
      -O._6DOSECOMBOELDEROVERLOAD,
      S.BUFF_ICON_NECROMANCY_DARKNESS,
      S.BUFF_ICON_SPELL_STANDARD_COMBAT_PENANCE,
      S.BUFF_ICON_ANCIENT_MAGICKS_VAMPYRISM,
      S.BUFF_ICON_SPELL_STANDARD_COMBAT_TEMPORAL_ANOMALY,
      S.COMBAT_ICON_BUFF_2,
    }
    -- Each sprite's row in Endgame. Skilling hides all but overloads and the familiar, which Endgame's resource bars
    -- show.
    local endgame = { "combat", "combat", "combat", "hidden", "hidden", "hidden", "hidden", "hidden" }
    for _ = 1, 5 do
      endgame[#endgame + 1] = "upkeep"
    end
    endgame[#endgame + 1] = "hidden"
    local skillers = {}
    for i = 1, #sprites do
      skillers[i] = (i == #sprites or sprites[i] == -O._6DOSECOMBOELDEROVERLOAD) and "upkeep" or "hidden"
    end
    assert.are.same(endgame, rows("Endgame", sprites))
    -- Darkness and Vampyrism show on the buff bar under their buff icons, not their spellbook icons.
    local spellIcons = { S.SPELL_ICON_NECROMANCY_DARKNESS, S.SPELL_ANCIENT_MAGICKS_ICON_VAMPYRISM }
    assert.are.same({ "none", "none" }, rows("Endgame", spellIcons))
    assert.are.same(skillers, rows("Skilling", sprites))
  end)

  it("shows the boosts to one stat and the overloads in Leveling, and only the overloads in Endgame", function()
    local boosts, overloads = { "attack", "necromancy", "renewal" }, { "elder", "supreme", "overloaded" }
    local sprites = {
      attack = id.Sprite.RS3_ICON_SKILL_BUFF_0,
      necromancy = id.Sprite.BUFF_ICON_NECROMANCY_SKILL,
      renewal = id.Sprite.COMBATV2_PRAYER_RESTORE_ICON,
      elder = -id.Obj._6DOSECOMBOELDEROVERLOAD,
      supreme = -id.Obj._6DOSECOMBOSUPREMEOVERLOAD,
      overloaded = id.Sprite.COMBAT_ICON_BUFF_0,
    }
    for name, row in pairs({ Leveling = "upkeep", Endgame = "hidden" }) do
      local categories = loaded(name).buffCategories()
      for _, boost in ipairs(boosts) do
        assert.are.equal(row, categories[tostring(sprites[boost])], name .. " " .. boost)
      end
      for _, overload in ipairs(overloads) do
        assert.are.equal("upkeep", categories[tostring(sprites[overload])], name .. " " .. overload)
      end
    end
  end)

  it("keeps an overload's name clear of its time", function()
    local elder = -id.Obj._6DOSECOMBOELDEROVERLOAD
    for _, name in ipairs({ "Leveling", "Endgame" }) do
      fake.reset()
      local s = loaded(name)
      local row = samples.buffRow(nil, s.buffIcon, "upkeepBuffs")
      row.setLook(style.look(s.appearance(), nil, s.resourceBars()))
      row.update({ { sprite = elder, text = "4m", left = 240 } }, s.buffTimers("upkeepBuffs"))
      -- The top and bottom of the capitals of the text that reads content, which draw in the middle of its box and
      -- take three quarters of its font's points.
      local function capitals(content)
        local text = fake.find(function(_, d)
          return d.parent == row.layer and d.content == content
        end)
        local middle, half = text.y + text.height / 2, tonumber(text.font:match("%d+")) * 0.375
        return middle - half, middle + half
      end
      local _, timeEnds = capitals("4m")
      assert.is_true(timeEnds < capitals("OVL"), name)
    end
  end)

  it("starts new skilling and event buffs hidden in the templates for combat", function()
    local shows = {}
    for _, template in ipairs(templates.LIST) do
      shows[template.name] = loaded(template.name).showsOtherBuffs()
    end
    assert.are.same({ Endgame = false, Leveling = false, Essentials = false, Skilling = true, Blank = true }, shows)
  end)

  it("hides the combat HUD in Skilling, the familiar's bars too, keeping the familiar's reminder", function()
    local defaults = settings.load(fakeStore())
    local s = loaded("Skilling")
    assert.are.same({ "familiar" }, s.keptFamilies())
    local off = partsOff(modules.state(s, {}))
    assert.are.same({
      "unitFrames",
      "playerFrame",
      "targetFrame",
      "bossFrame",
      "combatMode",
      "cooldownBars",
      "extraAction",
      "resourceBars",
      "castBar",
      "targetDebuffs",
      "targetPlate",
      "meter",
    }, off)
    local look = s.appearance()
    for _, id in ipairs(off) do
      look[id] = defaults.appearance()[id]
    end
    local sized = defaults.appearance()
    sized.playerWidth, sized.playerHeight, sized.targetWidth, sized.targetHeight = 220, 40, 220, 40
    sized.combatBuffsIcon, sized.font = 32, "verdana"
    sized.targetPlateFont, sized.playerPlateFont, sized.enemyPlateFont = "verdana", "verdana", "verdana"
    sized.targetPlateIconBackground = 0x3a3a3a
    assert.are.same(sized, look)
  end)

  it("gives Skilling a bar of what counts or lasts seconds, and the rest of the list in its rows", function()
    local s = loaded("Skilling")
    local bar = s.addedBuffRow(s.addedBuffRowNames()[1])
    assert.are.same({ "Skilling", 1 }, { bar.title, #s.addedBuffRowNames() })
    local onBar = {}
    for _, entry in ipairs(bar.sprites) do
      onBar[entry] = true
    end
    local categories, tracked = s.buffCategories(), s.tracked("player")
    for _, row in ipairs(skilling.ROWS) do
      if row.kind == "debuff" then
        assert.are.equal(row.bar, onBar[savedbuffrows.debuffEntry("player", row.sprite)], row.name)
        assert.are.equal(not row.bar or nil, tracked[tostring(row.sprite)], row.name)
      else
        assert.are.equal(row.bar, onBar[row.sprite], row.name)
        assert.are.equal(row.bar and "hidden" or "upkeep", categories[tostring(row.sprite)], row.name)
      end
    end
    assert.are.equal("upkeep", categories[tostring(id.Sprite.RS3_ICON_SKILL_BUFF_1)])
    assert.is_nil(loaded("Leveling").tracked("player")[tostring(id.Sprite.ELIDINIS_BOSS_CORRUPTION)])
  end)

  it("says on the porter's icon in Skilling whether it is on", function()
    local s = loaded("Skilling")
    local bar = s.addedBuffRow(s.addedBuffRowNames()[1])
    local on, off = skilling.PORTER_ON, savedbuffrows.debuffEntry("player", skilling.PORTER_OFF)
    assert.are.same({ on, off }, { bar.sprites[1], bar.sprites[2] })
    assert.are.same({ "On", "Off" }, { s.buffIcon(on).text, s.buffIcon(off).text })
  end)

  it("puts the charge count of Utility's small icons under its bar and over a keybind of four characters", function()
    for _, template in ipairs(templates.LIST) do
      fake.reset()
      local tiles = samples.readyTiles(1)
      local full = { remaining = 0, length = 10.2 }
      tiles[1].keybind, tiles[1].count, tiles[1].charges = "s-F8", "2", { full, full }
      local bar = view.cooldownBar(fake.component(), view.tooltip(fake.component()))
      bar.configure(loaded(template.name).cooldownBar("utility"))
      bar.update(tiles)
      -- A capital is three quarters of its text's size, in the middle of its label, with an outline of 1 px.
      local function edges(text, points)
        local c = samples.label(text)
        local middle, half = c.y + c.height / 2, points * 0.75 / 2 + 1
        return middle - half, middle + half
      end
      local over = edges("s-F8", 10)
      local top, bottom = edges("2", 13)
      assert.is_true(top >= 1 + 3 and bottom <= over, template.name)
    end
  end)

  it("keeps each Skilling bar as it starts, so turning the bars on shows the defaults", function()
    local defaults = loaded("Endgame")
    local s = loaded("Skilling")
    assert.are.same(defaults.resourceBars(), s.resourceBars())
    assert.are.same(defaults.cooldownBarNames(), s.cooldownBarNames())
    for _, name in ipairs(defaults.cooldownBarNames()) do
      assert.are.same(defaults.cooldownBar(name), s.cooldownBar(name))
    end
  end)

  it("starts Blank with everything off but the minimap button, and nothing on its bars", function()
    local s = loaded("Blank")
    for _, module in ipairs(modules.LIST) do
      assert.are.equal(module.id == "minimapButton", module.get(s), module.id)
    end
    for name, bar in pairs(s.resourceBars()) do
      assert.is_false(bar.on, name)
    end
    assert.are.same({ "major", "rotation", "utility" }, s.cooldownBarNames())
    for _, name in ipairs(s.cooldownBarNames()) do
      assert.is_false(s.cooldownBar(name).on, name)
      for _, combat in ipairs(savedcooldownbars.STYLES) do
        assert.are.same({}, s.barAbilities(name, combat), name)
      end
    end
    assert.are.same({ {}, {}, {} }, { s.addedBuffRowNames(), s.keptFamilies(), s.keepUp() })
    s.newProfile(templates.START)
    s.resetDefaults(templates.BLANK)
    s.resetDefaults(templates.START)
    assert.are.same(loaded("Leveling").barAbilities("custom1"), s.barAbilities("custom1"))
  end)

  it("exports each template within a text field's length", function()
    for _, template in ipairs(templates.LIST) do
      local _, store = loaded(template.name)
      local text = profiles.load(store).export(profiles.DEFAULT)
      assert.is_true(text ~= nil and #text <= profilestring.MAX, template.name)
    end
  end)
end)

describe("templates.install", function()
  it("gives a new install one profile, Leveling", function()
    local store = fakeStore()
    assert.is_true(templates.install(store))
    local list = settings.load(store).profiles()
    assert.are.same({ { id = profiles.DEFAULT, name = "Leveling" } }, list.list())
    assert.is_false(templates.install(store))
  end)

  it("starts a new install at the HUD scale that fits its game window", function()
    local scales =
      { { 1710, 1041, 100 }, { 2560, 1400, 135 }, { 1366, 768, 75 }, { 9000, 9000, 200 }, { 400, 300, 50 } }
    for _, size in ipairs(scales) do
      local store = fakeStore()
      templates.install(store, size[2], size[1])
      local s = settings.load(store, size[2], size[1])
      assert.are.equal(size[3], s.hudScale())
      -- The sidebar starts at the left edge of the window.
      assert.are.equal(-size[1] // 2, math.floor(s.positions().sidebar.x * size[3] / 100))
    end
  end)

  it("leaves an install that has loaded before as it is", function()
    for _, data in ipairs({ { upgraded = { version = 6 } }, { profiles = { active = 1 } } }) do
      local store = fakeStore(data)
      assert.is_false(templates.install(store))
      assert.are.equal(0, store.writes)
    end
  end)
end)
