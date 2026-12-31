local fakeStore = require("spec/support/fake_store")
local alerts = require("src/settings/alerts")
local ids = require("src/data/ids")
local modules = require("src/data/modules")
local samples = require("spec/support/samples")
local savedupgrade = require("src/settings/savedupgrade")
local settings = require("src/settings/settings")
local showrules = require("src/track/showrules")
local templates = require("src/settings/templates")
local tileborder = require("src/settings/tileborder")

local BONE_SHIELD = "30099"

-- The ranged lists every profile started with before this upgrade.
local function oldRanged()
  return {
    major = { "RANGED_DEATHS_SWIFTNESS", "RANGED_HEADSHOT", "RANGED_UNLOAD", "RANGED_SHADOW_TENDRILS" },
    rotation = {
      "RANGED_RAPID_FIRE",
      "RANGED_SNAP_SHOT",
      "RANGED_RICOCHET",
      "RANGED_BOMBARDMENT",
      "RANGED_CORRUPTION",
      "RANGED_GALESHOT",
    },
  }
end

-- A store holding ranged's lists, and shared as the first added bar's.
local function rangedStore(lists, shared)
  return fakeStore({
    cooldownGroups = {
      groups = {
        major = { styles = { ranged = lists.major }, size = 50 },
        rotation = { styles = { ranged = lists.rotation } },
        custom1 = { keys = shared or {} },
      },
    },
  })
end

describe("savedupgrade", function()
  it("gives a style whose lists were never changed the ones that replaced them, keeping the bar's settings", function()
    local s = settings.load(rangedStore(oldRanged()))
    assert.are.same(
      { "RANGED_DEATHS_SWIFTNESS", "RANGED_IMBUE_SHADOWS", "RANGED_SHADOW_TENDRILS", "RANGED_HEADSHOT" },
      s.barAbilities("major", "ranged")
    )
    assert.are.equal("RANGED_RICOCHET", s.barAbilities("rotation", "ranged")[1])
    assert.are.same(
      { 50, 6, 6 },
      { s.cooldownBar("major").size, s.cooldownBar("rotation").perRow, #s.barAbilities("rotation", "ranged") }
    )
  end)

  it("keeps a changed style's order and only drops the abilities the game removed", function()
    local lists = oldRanged()
    table.remove(lists.rotation, 1)
    local s = settings.load(rangedStore(lists, { "STRENGTH_DESTROY", "DEFENCE_FREEDOM" }))
    assert.are.same(
      { "RANGED_DEATHS_SWIFTNESS", "RANGED_HEADSHOT", "RANGED_SHADOW_TENDRILS" },
      s.barAbilities("major", "ranged")
    )
    assert.are.equal("RANGED_SNAP_SHOT", s.barAbilities("rotation", "ranged")[1])
    assert.are.same({ "DEFENCE_FREEDOM" }, s.barAbilities("custom1", "ranged"))
  end)

  it("leaves an ability another group already shows out of the lists it fills", function()
    local s = settings.load(rangedStore(oldRanged(), { "RANGED_SNIPE" }))
    assert.are.same({ "RANGED_SNIPE" }, s.barAbilities("custom1", "ranged"))
    for _, key in ipairs(s.barAbilities("rotation", "ranged")) do
      assert.are_not.equal("RANGED_SNIPE", key)
    end
  end)

  it("moves Bone Shield from combat to upkeep once, so moving it back holds", function()
    local store = fakeStore({ auras = { [BONE_SHIELD] = "combat", ["30078"] = "combat" } })
    local s = settings.load(store)
    assert.are.same({ "upkeep", "combat" }, { s.buffCategories()[BONE_SHIELD], s.buffCategories()["30078"] })
    s.setBuffCategory(BONE_SHIELD, "combat")
    assert.are.equal("combat", settings.load(store).buffCategories()[BONE_SHIELD])
  end)

  it("upgrades each profile as it is put in use, and passes over malformed values", function()
    local store = fakeStore({
      profiles = { list = { { id = 1, name = "Default" }, { id = 2, name = "Alt" } }, active = 1 },
      cooldownGroups = { groups = { major = "broken", rotation = { styles = 5, keys = 7 } } },
      ["p2/auras"] = { [BONE_SHIELD] = "combat" },
    })
    local s = settings.load(store)
    s.useProfile(2)
    assert.are.equal("upkeep", s.buffCategories()[BONE_SHIELD])
  end)

  it("loads a profile holding anything under any key, as an imported one can, from every version", function()
    local _, made = templates.made(templates.named("Endgame"))
    for version = 1, 24 do
      for key in pairs(made) do
        for _, value in ipairs({ 7, "x", { 7 }, { major = 7 } }) do
          local data = { upgraded = { version = version } }
          for name, held in pairs(made) do
            data[name] = held
          end
          data[key] = value
          local loads, problem = pcall(settings.load, fakeStore(data))
          assert.is_true(loads, version .. " " .. key .. " " .. tostring(problem))
        end
      end
    end
  end)

  it("upgrades a profile whose saved version is not a number, as an imported one can hold", function()
    local store = fakeStore({ upgraded = { version = "1" }, auras = { [BONE_SHIELD] = "combat" } })
    assert.are.equal("upkeep", settings.load(store).buffCategories()[BONE_SHIELD])
  end)

  it("writes nothing to a profile already upgraded", function()
    local store = rangedStore(oldRanged())
    savedupgrade.run(store)
    local writes = store.writes
    savedupgrade.run(store)
    assert.are.equal(writes, store.writes)
  end)

  it("gives each bar its own key, keeping the old value, and leaves bars saved since alone", function()
    local store = fakeStore({
      upgraded = { version = 1 },
      cooldownGroups = {
        groups = {
          rotation = { styles = { magic = { "A" } }, size = 50 },
          custom3 = { title = "Third", keys = { "C" } },
          custom1 = { title = "First", keys = { "B" } },
        },
      },
    })
    local s = settings.load(store)
    assert.are.same({ "major", "rotation", "utility", "custom1", "custom3" }, s.cooldownBarNames())
    assert.are.same({ 50, { "A" } }, { s.cooldownBar("rotation").size, s.barAbilities("rotation", "magic") })
    assert.are.same({ "Third", { "C" } }, { s.cooldownBar("custom3").title, s.barAbilities("custom3", "magic") })
    assert.is_not_nil(store.data.cooldownGroups.groups.custom1)
    s.deleteCooldownBar("custom1")
    store.data.upgraded = nil
    assert.are.same({ "major", "rotation", "utility", "custom3" }, settings.load(store).cooldownBarNames())
  end)

  it("moves the weapon special tile to its own key, leaving Instability's key for its own tile", function()
    local store = fakeStore({
      upgraded = { version = 3 },
      bars = { names = { "custom1" } },
      ["bar/utility"] = { keys = { "MAGIC_SURGE", "WEAPON_INSTABILITY" } },
      ["bar/custom1"] = { shared = false, styles = { magic = { "WEAPON_INSTABILITY" } } },
    })
    local s = settings.load(store)
    assert.are.same({ "MAGIC_SURGE", "CONSTITUTION_SPECIAL_ATTACK" }, s.barAbilities("utility", "magic"))
    assert.are.same({ "CONSTITUTION_SPECIAL_ATTACK" }, s.barAbilities("custom1", "magic"))
  end)

  it("gives each resource bar the old bars' settings, off where a familiar bar was", function()
    local s = settings.load(fakeStore({
      upgraded = { version = 2 },
      appearance = {
        barWidth = 333,
        barHeight = 13,
        castMatchWidth = false,
        castWidth = 410,
        castHeight = "tall",
        castColour = "purple",
        castFont = "cinzel",
        castTextSize = 16,
        familiarLife = false,
        spenders = "player",
        frameWidth = 300,
      },
    }))
    local bars = s.resourceBars()
    assert.are.same({ 333, 13 }, { bars.resource.width, bars.resource.height })
    local cast = bars.castbar
    assert.are.same(
      { false, 410, 22, "purple", "cinzel", 16 },
      { s.matchOf("castbar"), cast.width, cast.height, cast.colour, cast.font, cast.labels.name.size }
    )
    assert.are.same({ false, true }, { bars.familiarLife.on, bars.familiarPoints.on })
    assert.are.same({ false, 300 }, { s.matchOf("necrosis"), bars.necrosis.width })
  end)

  it("keeps what was anchored beside the resource bar where it was, and the bar where it was dragged", function()
    local beside = { target = "resource", side = "right", align = "center", gap = 6, offset = 0 }
    local held = { target = "major", side = "left", align = "top", gap = 8, offset = 3 }
    local s = settings.load(fakeStore({ anchors = { target = beside, resource = held } }))
    local anchors = s.anchors()
    -- Utility under it was the nearest cooldown bar, so the global cooldown sat below.
    assert.are.same({ target = "major", side = "left", align = "top", gap = 8, offset = 3 }, anchors.resource)
    assert.are.same({ target = "resource", side = "right", align = "center", gap = 6, offset = 5 }, anchors.target)
    assert.are.same({ target = "resource", side = "bottom", align = "center", gap = 2, offset = 0 }, anchors.globalbar)
    assert.are.equal("familiarPoints", anchors.castbar.target)
  end)

  it("shows a stack bar saved for every style in its own alone, keeping any other choice of styles", function()
    local two = { show = "combat", hands = "any", styles = { magic = true, melee = true } }
    local store = fakeStore({
      upgraded = { version = 15 },
      resourceBars = {
        souls = { rule = { show = "combat", hands = "any" } },
        bloodlust = { rule = two },
        resource = {},
      },
    })
    local bars = settings.load(store).resourceBars()
    assert.are.same({ show = "combat", hands = "any", styles = { necromancy = true } }, bars.souls.rule)
    assert.are.same(two, bars.bloodlust.rule)
    assert.is_nil(bars.resource.rule.styles)
  end)

  -- An anchor under target's middle, gap below it.
  local function under(target, gap)
    return { target = target, side = "bottom", align = "center", gap = gap or 2, offset = 0 }
  end
  local ORDER = "souls necrosis sparks reave bloodlust ice bow corruption ammoStacks wenStacks"

  it("puts the stack bars that hang from one another in the group, where the first hung, from any version", function()
    for _, version in ipairs({ 4, 9, 13, 15 }) do
      local beside = { target = "bloodlust", side = "right", align = "center", gap = 4, offset = 0 }
      local s = settings.load(fakeStore({
        upgraded = { version = version },
        anchors = {
          souls = { target = "major", side = "bottom", align = "left", gap = 5, offset = 3 },
          bloodlust = under("necrosis"),
          familiarLife = under("bloodlust"),
          target = beside,
        },
      }))
      local anchors = s.anchors()
      assert.are.equal(ORDER, table.concat(s.groupedStacks(), " "))
      assert.are.same({ target = "major", side = "bottom", align = "left", gap = 5, offset = 3 }, anchors.stacks)
      assert.are.same(
        { "stacks", "stacks", nil },
        { anchors.familiarLife.target, anchors.target.target, anchors.souls }
      )
    end
  end)

  it("leaves a stack bar moved out of the column on its own where it was", function()
    local s = settings.load(fakeStore({
      upgraded = { version = 15 },
      layout = { ice = { x = 40, y = -500, anchorX = 0.5, anchorY = 1 } },
      anchors = { bow = under("bloodlust"), sparks = under("major", 60), reave = under("necrosis") },
    }))
    assert.are.same({ true, true, false }, { s.stackAlone("ice"), s.stackAlone("sparks"), s.stackAlone("bow") })
    assert.are.equal(
      "souls necrosis reave bloodlust bow corruption ammoStacks wenStacks",
      table.concat(s.groupedStacks(), " ")
    )
    assert.are.equal(ORDER, table.concat(s.stackOrder(), " "))
    assert.are.same({ 40, under("major", 60) }, { s.positions().ice.x, s.anchors().sparks })
  end)

  it("keeps the order of a column that hangs upwards, and its place without an anchor", function()
    local function over(target)
      return { target = target, side = "top", align = "center", gap = 2, offset = 0 }
    end
    local s = settings.load(fakeStore({
      upgraded = { version = 15 },
      layout = { bloodlust = { x = 7, y = -400, anchorX = 0.5, anchorY = 1 } },
      anchors = { necrosis = over("bloodlust"), souls = over("necrosis") },
    }))
    assert.are.same({ "souls", "necrosis" }, { table.unpack(s.groupedStacks(), 1, 2) })
    assert.are.same({ 7, nil }, { s.positions().stacks.x, s.anchors().stacks })
  end)

  it(
    "splits the ammo stacks bar into Deathspore's and Wen's, both as it was set but for an old default height",
    function()
      local function split(height)
        local s = settings.load(fakeStore({
          upgraded = { version = 9 },
          anchors = { familiarLife = under("ammoStacks") },
          resourceBars = { ammoStacks = { on = true, width = 200, height = height } },
        }))
        local spore, wen = s.resourceBars().ammoStacks, s.resourceBars().wenStacks
        assert.are.same({ true, 200, height }, { wen.on, wen.width, height })
        assert.are.same({ spore.on, spore.height }, { wen.on, wen.height })
        assert.are.equal("stacks", s.anchors().familiarLife.target)
        return wen.height
      end
      assert.are.same({ 14, 14, 20 }, { split(6), split(8), split(20) })
    end
  )

  it("gives a new profile the thinner sizes, as Reset HUD does", function()
    local s = settings.load(fakeStore({}))
    local look, bars = s.appearance(), s.resourceBars()
    assert.are.same(
      { 38, 40, 30, 30 },
      { look.playerHeight, look.combatBuffsIcon, look.upkeepBuffsIcon, look.targetDebuffsIcon }
    )
    assert.are.same({ 4, 14, 10, 14, 10, 20 }, {
      bars.globalbar.height,
      bars.resource.height,
      bars.souls.height,
      bars.ammoStacks.height,
      bars.familiarLife.height,
      bars.castbar.height,
    })
  end)

  it("keeps the sizes an earlier profile drew with and the ones its player chose, until Reset HUD", function()
    local store = fakeStore({
      upgraded = { version = 5 },
      appearance = { frameHeight = 60, frameWidth = 300 },
      resourceBars = { castbar = { height = 30 }, souls = { on = false } },
    })
    local s = settings.load(store)
    local look, bars = s.appearance(), s.resourceBars()
    assert.are.same(
      { 60, 300, 36, 26 },
      { look.playerHeight, look.targetWidth, look.combatBuffsIcon, look.playerDebuffsIcon }
    )
    assert.are.same({ 5, 20, 8, false, 8, 14, 30 }, {
      bars.globalbar.height,
      bars.resource.height,
      bars.souls.height,
      bars.souls.on,
      bars.bow.height,
      bars.familiarPoints.height,
      bars.castbar.height,
    })
    s.resetDefaults(templates.named("Endgame"))
    assert.are.same({ 40, 14 }, { s.appearance().playerHeight, s.resourceBars().resource.height })
    assert.are.same(
      { 40, 14 },
      { settings.load(store).appearance().playerHeight, settings.load(store).resourceBars().resource.height }
    )
  end)

  it("writes adrenaline's percent at 11 pt a pixel low on a new profile, keeping an earlier one as it drew", function()
    local function percent(data)
      local value = settings.load(fakeStore(data)).resourceBars().resource.labels.value
      return { value.size, value.y }
    end
    assert.are.same({ 11, 1 }, percent({}))
    assert.are.same({ 12, 0 }, percent({ upgraded = { version = 8 } }))
    assert.are.same(
      { "hud", 0 },
      percent({ upgraded = { version = 6 }, resourceBars = { resource = { width = 300 } } })
    )
    local chosen = fakeStore({
      upgraded = { version = 6 },
      resourceBars = { resource = { labels = { value = { size = 15 } } } },
    })
    assert.are.equal(15, settings.load(chosen).resourceBars().resource.labels.value.size)
  end)

  it("keeps earlier bars showing a buff in its row too, which templates and new bars start without", function()
    local stored = settings.load(fakeStore({
      upgraded = { version = 7 },
      bars = { names = { "custom1" } },
      ["bar/major"] = { title = "Major" },
      ["bar/custom1"] = { title = "Mine", buffRow = false },
    }))
    assert.are.same({ true, true, false }, {
      stored.cooldownBar("major").buffRow,
      stored.cooldownBar("rotation").buffRow,
      stored.cooldownBar("custom1").buffRow,
    })
    local unsaved = settings.load(fakeStore({ upgraded = { version = 7 }, appearance = { frameHeight = 40 } }))
    assert.are.same({ true, true }, { unsaved.cooldownBar("major").buffRow, unsaved.cooldownBar("custom1").buffRow })
    local made = fakeStore()
    templates.write(made, templates.named("Endgame"))
    local template = settings.load(made)
    assert.are.same(
      { false, false },
      { template.cooldownBar("major").buffRow, template.cooldownBar("custom1").buffRow }
    )
    assert.is_false(template.cooldownBar(template.addCooldownBar()).buffRow)
  end)

  it("keeps the earlier sizes for a profile saved before upgrades, and its windows as they were", function()
    local s = settings.load(fakeStore({ trackedTarget = { ["30097"] = "seen" } }))
    assert.are.same(
      { 45, 22, false },
      { s.appearance().playerHeight, s.resourceBars().castbar.height, s.appearance().restyleWindows }
    )
  end)

  it("keeps an earlier profile's bars, adrenaline's width and its buff and debuff rows' places", function()
    local s = settings.load(fakeStore({ upgraded = { version = 16 } }))
    assert.are.same({ "major", "rotation", "utility", "custom1" }, s.cooldownBarNames())
    local rotation, major, defensives = s.cooldownBar("rotation"), s.cooldownBar("major"), s.cooldownBar("custom1")
    assert.are.same(
      { 45, 6, 2, 6 },
      { rotation.size, rotation.perRow, rotation.gap, #s.barAbilities("rotation", "magic") }
    )
    assert.are.same({ 6, "MAGIC_SUNSHINE" }, { major.perRow, s.barAbilities("major", "magic")[1] })
    assert.are.same({ 8, 8, 5 }, { defensives.perRow, #defensives.keys, #s.barAbilities("utility", nil) })
    assert.is_false(s.matchOf("resource"))
    local anchors = s.anchors()
    assert.are.same({ "bottom", "top", "top", "custom1", "custom2" }, {
      anchors.upkeepBuffs.side,
      anchors.playerDebuffs.side,
      anchors.targetDebuffs.side,
      anchors.custom2.target,
      anchors.custom3.target,
    })
    -- What it saved stays, with only the spacing it left out filled in, and an ammo icon it turned on stays put.
    local own = settings.load(
      fakeStore({
        upgraded = { version = 16 },
        bars = { names = {} },
        ["bar/rotation"] = { size = 40, perRow = 9, styles = { magic = { "A" } } },
        resourceBars = { resource = { match = "parent" } },
        anchors = { upkeepBuffs = { target = "major", side = "left", align = "top", gap = 0, offset = 0 } },
        ammo = { icon = { on = true } },
      }),
      1041,
      1710
    )
    rotation = own.cooldownBar("rotation")
    assert.are.same(
      { 40, 9, 2, { "A" } },
      { rotation.size, rotation.perRow, rotation.gap, own.barAbilities("rotation", "magic") }
    )
    assert.are.same({ "anchor", "major" }, { own.matchOf("resource"), own.anchors().upkeepBuffs.target })
    assert.are.same({ x = 145, y = -232, anchorX = 0.5, anchorY = 1 }, own.positions().ammoIcon)
  end)

  it("keeps an earlier profile's thinner bars, their width and adrenaline's gap, but for what it saved", function()
    -- The bars' heights and widths, then adrenaline's gap.
    local function drawn(data)
      local s = settings.load(fakeStore(data))
      local bars, anchor = s.resourceBars(), s.anchors().resource
      local widths = {}
      for i, name in ipairs({ "globalbar", "souls", "wenStacks", "castbar", "resource" }) do
        widths[i] = s.matchOf(name)
      end
      return {
        { bars.globalbar.height, bars.souls.height, bars.corruption.height, bars.wenStacks.height },
        widths,
        anchor and anchor.gap,
      }
    end
    local all, main = "anchor", "resource"
    assert.are.same({ { 4, 10, 10, 14 }, { all, all, all, all, all }, 6 }, drawn({}))
    assert.are.same({ { 3, 6, 6, 14 }, { main, main, main, main, all }, 5 }, drawn({ upgraded = { version = 17 } }))
    assert.are.same(
      { { 5, 20, 6, 14 }, { main, false, main, main, all } },
      drawn({
        upgraded = { version = 17 },
        resourceBars = { globalbar = { height = 5 }, souls = { height = 20, match = false } },
        layout = { resource = { x = 1, y = 2, anchorX = 0.5, anchorY = 1 } },
        anchors = {},
      })
    )
  end)

  it("keeps an earlier profile's cast bar and familiar bars at their height and place, unless it chose", function()
    local function drawn(data)
      local s = settings.load(fakeStore(data))
      local bars, anchors = s.resourceBars(), s.anchors()
      return {
        { bars.familiarLife.height, bars.familiarPoints.height, bars.castbar.height },
        { anchors.familiarLife.target, anchors.castbar.target, anchors.castbar.gap, anchors.custom3.target },
      }
    end
    assert.are.same({ { 10, 10, 20 }, { "custom1", "stacks", 2, "familiarPoints" } }, drawn({}))
    local earlier = { "stacks", "familiarPoints", 0, "custom1" }
    assert.are.same({ { 12, 12, 18 }, earlier }, drawn({ upgraded = { version = 18 } }))
    assert.are.same(
      { { 12, 10, 30 }, { "major", "familiarPoints", 0, "custom1" } },
      drawn({
        upgraded = { version = 18 },
        resourceBars = { familiarPoints = { height = 10 }, castbar = { height = 30 } },
        anchors = { familiarLife = { target = "major", side = "top", align = "left", gap = 0, offset = 0 } },
      })
    )
  end)

  it("keeps an earlier profile's meter per second and its action bars hovered one by one, unless it chose", function()
    local function read(data)
      local a = settings.load(fakeStore(data)).appearance()
      return { a.meterRate, a.hoverAllBars, a.restyleWindows }
    end
    assert.are.same({ "dpm", true, false }, read({}))
    assert.are.same({ "dps", false, false }, read({ upgraded = { version = 17 } }))
    local saved = { restyleWindows = true }
    assert.are.same({ "dps", false, true }, read({ upgraded = { version = 17 }, appearance = saved }))
    saved = { restyleWindows = true, meterRate = "dpm", hoverAllBars = true }
    assert.are.same({ "dpm", true, true }, read({ upgraded = { version = 17 }, appearance = saved }))
  end)

  it("keeps an earlier profile's global cooldown between Rotation and adrenaline, and its party grid", function()
    local s = settings.load(fakeStore({ upgraded = { version = 8 } }))
    local anchors = s.anchors()
    assert.are.same({ 4, "rotation", "globalbar", "player" }, {
      s.resourceBars().globalbar.height,
      anchors.globalbar.target,
      anchors.resource.target,
      anchors.party.target,
    })
    local moved = { target = "major", side = "left", align = "top", gap = 8, offset = 0 }
    local placed = settings
      .load(fakeStore({
        upgraded = { version = 8 },
        anchors = { resource = moved },
        layout = { globalbar = { x = 1, y = 2, anchorX = 0.5, anchorY = 1 } },
      }))
      .anchors()
    assert.are.same({ moved, nil }, { placed.resource, placed.globalbar })
    local new = settings.load(fakeStore({}))
    assert.are.same({ 4, "resource", "rotation" }, {
      new.resourceBars().globalbar.height,
      new.anchors().globalbar.target,
      new.anchors().resource.target,
    })
  end)

  it("keeps each cooldown bar's lines centred the way they grew, once", function()
    local store = fakeStore({
      upgraded = { version = 19 },
      bars = { names = { "custom1", "custom2" } },
      ["bar/major"] = { title = "Major", grow = "right" },
      ["bar/rotation"] = { title = "Rotation" },
      ["bar/custom1"] = { title = "Mine", grow = "up" },
      ["bar/custom2"] = { title = "Lost", grow = "sideways" },
    })
    local function grown()
      local s, out = settings.load(store), {}
      for i, name in ipairs({ "major", "rotation", "utility", "custom1", "custom2" }) do
        out[i] = s.cooldownBar(name).grow
      end
      return out
    end
    local centred = { "middleright", "centerdown", "centerdown", "centerup", "centerdown" }
    assert.are.same(centred, grown())
    settings.load(store).setCooldownBar("major", "grow", "right")
    centred[1] = "right"
    assert.are.same(centred, grown())
  end)

  it("keeps an earlier profile's icon labels and bars where they were, on every bar and icon", function()
    local function places(version, major, icons)
      local data = version and { upgraded = { version = version } } or {}
      if major ~= nil then
        data.bars = { names = { "custom1" }, icons = icons }
        data["bar/major"] = major
      end
      local s = settings.load(fakeStore(data))
      local function placed(from)
        return table.concat({ from.keybind.place, from.count.place, from.name.place, from.itemName.place }, " ")
      end
      local out = {}
      for _, name in ipairs(s.cooldownBarNames()) do
        out[#out + 1] = s.cooldownBar(name).indicators .. " " .. placed(s.cooldownBar(name).labels)
      end
      return out, s
    end
    local was = "bottom 3 7 8 8"
    assert.are.same({ was, was, was, was, was }, (places(19)))
    -- A keybind the player put where new profiles have it stays there, even through the oldest steps.
    local mine = { labels = { keybind = { place = 7 }, count = { place = 3, y = 4 }, seconds = { on = false } } }
    local icons = { MAGIC_SURGE = { labels = { keybind = { on = true }, count = { place = 9 } } } }
    for _, version in ipairs({ 5, 19 }) do
      local kept, s = places(version, mine, icons)
      assert.are.same({ "bottom 7 3 8 8", was, was, was }, kept)
      assert.are.same({ 4, false }, { s.cooldownBar("major").labels.count.y, s.cooldownBar("major").labels.seconds.on })
      local surge, ammo = s.tileIcon("MAGIC_SURGE").labels, s.tileIcon(ids.AMMO_KEY).labels
      assert.are.same({ 3, 9, 2 }, { surge.keybind.place, surge.count.place, ammo.itemName.place })
    end
    assert.are.equal("top 7 3 2 2", places(nil)[1])
  end)

  it("joins how each group size filled its grid and the directions it grew into one way", function()
    local store = fakeStore({
      upgraded = { version = 19 },
      party = {
        tiers = {
          duo = { fill = "rows", growX = "left", growY = "up" },
          party = { fill = "columns", growX = "left", growY = "down" },
          large = { fill = "rows" },
        },
        grid = { fill = "columns", growY = "up" },
      },
    })
    local tiers = settings.load(store).partyTiers()
    assert.are.same(
      { "leftup", "downleft", "rightup", "upright" },
      { tiers.duo.grow, tiers.party.grow, tiers.large.grow, tiers.raid.grow }
    )
  end)

  it("keeps an earlier profile's duo and party cells as they drew, but for what it saved", function()
    local function cells(data)
      local tiers = settings.load(fakeStore(data)).partyTiers()
      local out = {}
      for _, id in ipairs({ "duo", "party" }) do
        local t = tiers[id]
        out[id] = table.concat({ t.w, t.h, t.grow, t.tagPlace, t.tagGrow }, " ")
      end
      return out
    end
    local old = { duo = "112 46 rightdown in7 row", party = "84 40 rightdown in7 row" }
    assert.are.same(old, cells({ upgraded = { version = 10 } }))
    local saved = { tiers = { party = { w = 90, fill = "columns", tagPlace = "top1" } }, grid = { fill = "columns" } }
    assert.are.same(
      { duo = "112 46 downright in7 row", party = "90 40 downright top1 row" },
      cells({ upgraded = { version = 10 }, party = saved })
    )
    local new = { duo = "120 45 downright left2 column", party = "120 45 downright left2 column" }
    assert.are.same(new, cells({}))
  end)

  it("starts an earlier profile's large and raid cells afresh, but for one it changed", function()
    local function cells(tiers)
      local data = { upgraded = { version = 11 }, party = { tiers = tiers } }
      local out = {}
      for _, id in ipairs({ "large", "raid" }) do
        local t = settings.load(fakeStore(data)).partyTiers()[id]
        out[id] = table.concat({ t.w, t.h, t.rows, t.grow, t.tagPlace, t.tagLine, t.labels.name.place, t.colour }, " ")
      end
      return out
    end
    local new = { large = "120 40 7 downright left2 3 2 default", raid = "92 32 5 downright in7 3 1 gold" }
    -- Saved whole at the old start, as a save of any size leaves them.
    local large =
      { w = 80, h = 38, columns = 4, rows = 4, fill = "rows", tagPlace = "in7", tagGrow = "row", tagLine = 2 }
    assert.are.same(new, cells({ large = large, raid = { w = 66, h = 22, fill = "rows", colour = "gold" } }))
    assert.are.same(
      { large = "80 30 4 rightdown in7 3 2 default", raid = "66 22 5 rightdown right2 3 2 default" },
      cells({ large = { h = 30 }, raid = { tagPlace = "right2" } })
    )
  end)

  it("tracks the spirits in one upkeep icon and gives a running buff its light and its time in the middle", function()
    local army = id.Sprite.COMBAT_ABILITY_ICON_NECROMANCY_CONJURE_GROUP
    local function load(version)
      return settings.load(fakeStore({
        upgraded = { version = version },
        auras = { [tostring(army)] = "combat" },
        appearance = { runBorder = "solid" },
        bars = { names = {} },
        ["bar/major"] = { title = "Major", buffStyle = "bar", labels = { buff = { place = 7 } } },
        ["bar/rotation"] = { title = "Rotation", buffStyle = "plate", labels = { buff = { place = 9 } } },
      }))
    end
    local s = load(12)
    assert.are.same({ "upkeep", true }, { s.buffCategories()[tostring(army)], s.keepsUp(army) })
    assert.is_true(showrules.weaponPasses(s.buffRule("buffs", army), { style = "necromancy" }))
    assert.is_false(showrules.weaponPasses(s.buffRule("buffs", army), { style = "magic" }))
    assert.are.equal("light", s.appearance().runBorder)
    local major, rotation = s.cooldownBar("major"), s.cooldownBar("rotation")
    assert.are.same({ "bar", 5 }, { major.buffStyle, major.labels.buff.place })
    assert.are.same({ "large", 9 }, { rotation.buffStyle, rotation.labels.buff.place })
    assert.are.same(
      { "combat", "solid" },
      { load(13).buffCategories()[tostring(army)], load(13).appearance().runBorder }
    )
  end)

  it("gives both unit frames the size an earlier profile saved for them, or the 250 by 38 it drew at", function()
    local function sizes(data)
      local look = settings.load(fakeStore(data)).appearance()
      return { look.playerWidth, look.playerHeight, look.targetWidth, look.targetHeight }
    end
    local shared = { upgraded = { version = 8 }, appearance = { frameWidth = 300, frameHeight = 60 } }
    assert.are.same({ 300, 60, 300, 60 }, sizes(shared))
    assert.are.same({ 250, 38, 250, 38 }, sizes({ upgraded = { version = 8 } }))
  end)

  it("keeps an earlier profile's square borders, and starts a new one on rounded", function()
    local function borders(data)
      local look = settings.load(fakeStore(data)).appearance()
      return { look.hudBorder, look.playerBorder }
    end
    local function earlier(border)
      return borders({ upgraded = { version = 20 }, appearance = { border = border } })
    end
    local rounded, square = tileborder.HUD.rounded, tileborder.HUD.square
    assert.are.same({ rounded, "hud" }, borders({}))
    assert.are.same({ square, "hud" }, earlier("runeui"))
    assert.are.same({ square, "game" }, earlier("game"))
  end)

  it("keeps how an earlier profile's debuffs draw, on the HUD, on the nameplate and in the game's bar", function()
    local function load(appearance, timers)
      return settings.load(
        fakeStore({ upgraded = { version = 21 }, appearance = appearance, auraTimers = timers }),
        1080,
        1920
      )
    end
    local s = load({ debuffEdge = "white", hideBuffBars = false, targetDebuffsIcon = 24 })
    local look = s.appearance()
    assert.are.same({ false, 24, nil }, { look.hideDebuffBars, look.targetPlateIcon, look.debuffEdge })
    local white = tileborder.new(0xffffff, 1, false)
    assert.are.same({ white, white }, {
      s.buffTimers("playerDebuffs").border,
      s.buffTimers("targetDebuffs").border,
    })
    s = load({ debuffEdge = "orange" })
    assert.are.same({ "default", true, 30 }, {
      s.buffTimers("targetDebuffs").border,
      s.appearance().hideDebuffBars,
      s.appearance().targetPlateIcon,
    })
  end)

  it("gives the debuffs on an earlier profile's nameplate what they drew by of the Target debuffs bar's", function()
    local red, blue = tileborder.new(0xc8281c, 3, true), tileborder.new(0x5fd3ff, 2, false)
    local function load(appearance, bar)
      return settings
        .load(fakeStore({ upgraded = { version = 28 }, appearance = appearance, auraTimers = { targetDebuffs = bar } }))
        .appearance()
    end
    local bar = { show = "bars", background = 0x3a3a3a, border = red, iconBar = true, alertBorder = blue }
    bar.alertFlash = 0xffffff
    local texts = { targetDebuffsTime = { place = 8, size = 12 }, targetDebuffsStacks = { on = false } }
    local look = load({ labels = texts }, bar)
    assert.are.same({ 0x3a3a3a, red, true, blue, 0xffffff }, {
      look.targetPlateIconBackground,
      look.targetPlateIconBorder,
      look.targetPlateIconBar,
      look.targetPlateIconAlertBorder,
      look.targetPlateIconAlertFlash,
    })
    for _, text in ipairs({ "Time", "Stacks", "Name" }) do
      assert.are.same(look.labels["targetDebuffs" .. text], look.labels["targetPlate" .. text], text)
    end
    -- From before a bar's texts had settings each.
    look = load({ targetDebuffsText = 16 })
    assert.are.same({ 16, 16, "hud" }, {
      look.labels.targetPlateTime.size,
      look.labels.targetPlateStacks.size,
      look.labels.targetPlateName.size,
    })
  end)

  it("gives an earlier profile's nameplate the colours it drew in, which were the target frame's", function()
    local function load(appearance)
      local look = settings.load(fakeStore({ upgraded = { version = 29 }, appearance = appearance })).appearance()
      return { look.targetPlateColour, look.targetPlateHealthColour }
    end
    local health = samples.byHealth({ { 100, "gold" }, { 20, 0x123456 } })
    assert.are.same({ "style", health }, load({ targetColour = "style", targetHealthColour = health }))
    assert.are.same({ "default", false }, load({ playerColour = "blue" }))
  end)

  it("keeps a border the ammo icon had of its own, and gives one with none the default", function()
    local function border(icon)
      return settings.load(fakeStore({ upgraded = { version = 22 }, ammo = { icon = icon } })).ammo().icon.border
    end
    assert.are.same(
      { tileborder.HUD.rounded, tileborder.HUD.square, "default" },
      { border({ border = "rounded" }), border({ border = "square" }), border({ border = "hud" }) }
    )
  end)

  it("keeps the border and flash of what is missing or running out where an earlier profile showed them", function()
    local function load(appearance, data)
      data = data or {}
      data.upgraded, data.appearance = { version = 23 }, appearance
      return settings.load(fakeStore(data))
    end
    local function rows(s, field)
      local out = {}
      for i, row in ipairs({ "upkeepBuffs", "combatBuffs", "targetDebuffs", "buffs1" }) do
        out[i] = (s.buffTimers(row) or {})[field]
      end
      return out
    end
    local blue = tileborder.new(0x5fd3ff, 1, false)
    local s = load({ runColour = 0x5fd3ff, endFlash = false }, {
      buffGroups = { { id = 1, title = "Mine", sprites = {} } },
      auraTimers = { targetDebuffs = { show = "bars" } },
      bars = { names = {} },
      ["bar/major"] = { warn = false },
    })
    assert.are.same({ blue, "none" }, { s.appearance().alertBorder, s.appearance().alertFlash })
    assert.are.same({ "default", blue, "default", blue }, rows(s, "alertBorder"))
    local major, rotation = s.cooldownBar("major").timers, s.cooldownBar("rotation").timers
    assert.are.same({ alerts.OFF.alertBorder, "none" }, { major.alertBorder, major.alertFlash })
    assert.are.same({ "default", "default" }, { rotation.alertBorder, rotation.alertFlash })
    s = load({ upkeepBorder = false })
    assert.are.same({ alerts.OFF.alertBorder, "default" }, { s.appearance().alertBorder, s.appearance().alertFlash })
    assert.are.same({ "default", "default", "default" }, rows(s, "alertBorder"))
    -- Timer bars did not flash.
    local bars = { show = "bars" }
    s = load({}, { auraTimers = { upkeepBuffs = bars }, buffGroups = { { id = 1, title = "Mine", timers = bars } } })
    assert.are.same({ "none", "default", "default", "none" }, rows(s, "alertFlash"))
    assert.are.equal("default", s.appearance().alertFlash)
  end)

  it("gives each cooldown bar and the ammo icon what they shared, and turns off a bar that never showed", function()
    local blue, red = tileborder.new(0x5fd3ff, 2, false), tileborder.new(0xc8281c, 1, false)
    local s = settings.load(fakeStore({
      upgraded = { version = 24 },
      appearance = { globalSwipe = false, swipeOpacity = 70 },
      bars = { names = { "custom1" }, background = 0x445566, border = blue },
      ["bar/major"] = { background = "all", border = red, rule = { show = "never", styles = { magic = true } } },
      ["bar/custom1"] = { title = "Mine" },
      ammo = { icon = { on = true, border = "all" } },
    }))
    local major, custom, icon = s.cooldownBar("major"), s.cooldownBar("custom1"), s.ammo().icon
    assert.are.same({ false, false, 70, 0x445566, red }, {
      major.on,
      major.swipe,
      major.swipeOpacity,
      major.background,
      major.border,
    })
    assert.are.same(showrules.read({ styles = { magic = true } }), major.rule)
    assert.are.same({ true, 0x445566, blue }, { custom.on, custom.background, custom.border })
    assert.are.same({ true, 0x445566, blue }, { icon.on, icon.background, icon.border })
  end)

  it("gives each unit frame, nameplate and name what they shared, the target's nameplate the HUD's font", function()
    local function load(appearance)
      return settings.load(fakeStore({ upgraded = { version = 24 }, appearance = appearance })).appearance()
    end
    local look = load({
      border = "game",
      targetPercentFirst = true,
      plateFont = "cinzel",
      plateTextSize = 15,
      plateEdge = "outline",
      font = "verdana",
      textStep = -2,
      edge = "outlineShadow",
    })
    assert.are.same({ "game", "game", "short", "percentFirst" }, {
      look.playerBorder,
      look.targetBorder,
      look.playerLifepoints,
      look.targetLifepoints,
    })
    local function plate(kind)
      return { look[kind .. "PlateFont"], look[kind .. "PlateTextSize"], look[kind .. "PlateEdge"] }
    end
    assert.are.same({ { "cinzel", 15, "outline" }, { "cinzel", 15, "outline" }, { "verdana", 11, "outlineShadow" } }, {
      plate("player"),
      plate("enemy"),
      plate("target"),
    })
    look = load({ lifepoints = "amount", playerPercentFirst = true })
    assert.are.same({ "amount", "amount" }, { look.playerLifepoints, look.targetLifepoints })
    assert.are.same(settings.load(fakeStore()).appearance(), load({ restyleWindows = false }))
  end)

  it("gives each bar of buffs and debuffs the bar under its icons and whether it shows what is missing", function()
    local function load(appearance)
      local groups = { { id = 1, title = "Mine", sprites = {}, timers = { show = "bars" } } }
      return settings.load(fakeStore({ upgraded = { version = 24 }, appearance = appearance, buffGroups = groups }))
    end
    local s = load({ auraBars = true, missingBuffs = false })
    local mine = s.addedBuffRow(s.addedBuffRowNames()[1]).timers
    assert.are.same({ "bars", true, "active" }, { mine.show, mine.iconBar, mine.shown })
    local upkeep, debuffs = s.buffTimers("upkeepBuffs"), s.buffTimers("targetDebuffs")
    assert.are.same({ true, "active", true }, { upkeep.iconBar, upkeep.shown, debuffs.iconBar })
    upkeep = load({}).buffTimers("upkeepBuffs")
    assert.are.same({ false, "all" }, { upkeep.iconBar, upkeep.shown })
  end)

  it("keeps what showed on its own while its module was off, with the module on and its other parts off", function()
    -- The parts of the HUD that show, by name, for a profile of version 24 that saved data.
    local function showing(data)
      data.upgraded = { version = 24 }
      local s = settings.load(fakeStore(data))
      local on, out = modules.state(s, {}), {}
      for _, name in ipairs({ "castBar", "combatBuffs", "upkeepBuffs", "playerDebuffs", "targetDebuffs" }) do
        out[#out + 1] = on[name] and name or nil
      end
      out[#out + 1] = on.cooldownBars and s.ammo().icon.on and "ammo" or nil
      out[#out + 1] = on.cooldownBars and s.cooldownBar("major").on and "major" or nil
      out[#out + 1] = on.resourceBars and s.resourceBars().resource.on and "resource" or nil
      out[#out + 1] = on.buffRows and s.anyAddedBuffRow() and "mine" or nil
      return table.concat(out, " "), s
    end
    local ALL = "castBar combatBuffs upkeepBuffs playerDebuffs targetDebuffs major resource mine"
    local function off(...)
      local look, data = {}, { buffGroups = { { id = 1, title = "Mine", sprites = {} } } }
      for _, field in ipairs({ ... }) do
        look[field] = false
      end
      data.appearance = look
      return data
    end
    assert.are.equal(ALL, (showing(off())))
    assert.are.equal(ALL:gsub(" major", ""), (showing(off("cooldownBars"))))
    local ammo = off("cooldownBars")
    ammo.ammo = { icon = { on = true } }
    assert.are.equal(ALL:gsub("major", "ammo"), (showing(ammo)))
    assert.are.equal(ALL:gsub(" resource", ""), (showing(off("resourceBars"))))
    local cast = off("resourceBars")
    cast.resourceBars = { castbar = { on = false } }
    assert.are.equal(ALL:gsub("castBar ", ""):gsub(" resource", ""), (showing(cast)))
    assert.are.equal("castBar playerDebuffs targetDebuffs major resource", (showing(off("buffRows"))))
    assert.are.equal("castBar major resource", (showing(off("buffRows", "playerDebuffs", "targetDebuffs"))))
    local missing = off("buffRows", "playerDebuffs", "targetDebuffs")
    missing.missingBuffs = { families = { "overload" } }
    local shown, s = showing(missing)
    assert.are.same({ "castBar upkeepBuffs major resource", "missing" }, { shown, s.buffTimers("upkeepBuffs").shown })
  end)

  it("saves each place from the edge it is near, and moves none", function()
    local function at(x, y)
      return { x = x, y = y, anchorX = 0.5, anchorY = 1 }
    end
    local places = { sidebar = at(-855, -728), player = at(-408, -357), meter = at(583, -200) }
    local store = fakeStore({
      upgraded = { version = 25 },
      layout = { sidebar = at(-855, -728), player = at(-408, -357), meter = at(583, -200) },
      stackPlaces = { perStyle = true, styles = { melee = { position = at(700, -300) } } },
    })
    for _ = 1, 2 do
      local s = settings.load(store, 1041, 1710)
      for name, place in pairs(places) do
        assert.are.same(place, s.positions()[name])
      end
      s.useStackStyle("melee")
      assert.are.same(at(700, -300), s.positions().stacks)
    end
    local saved = store.data.layout
    assert.are.same({ 0, 0, 0.5, 1, 1, 1 }, {
      saved.sidebar.anchorX,
      saved.sidebar.anchorY,
      saved.player.anchorX,
      saved.player.anchorY,
      saved.meter.anchorX,
      saved.meter.anchorY,
    })
  end)

  it("keeps a window's own opacity as the one setting of its style", function()
    local store = fakeStore({ upgraded = { version = 26 }, windows = { CHAT_WINDOW = 40, LOOT_WINDOW = 100 } })
    for _ = 1, 2 do
      local s = settings.load(store)
      local chat, loot = s.windowStyles().CHAT_WINDOW, s.windowStyles().LOOT_WINDOW
      assert.are.same({ 40, "hud", 100 }, { chat.windowOpacity, chat.windowFrameColour, loot.windowOpacity })
    end
    assert.are.same({ CHAT_WINDOW = { windowOpacity = 40 }, LOOT_WINDOW = { windowOpacity = 100 } }, store.data.windows)
  end)

  it("matches debuff bars to the unit frame they hang from unless the player gave them a width", function()
    local function matches(timers, anchors)
      local s = settings.load(fakeStore({ upgraded = { version = 21 }, auraTimers = timers, anchors = anchors }))
      return { s.matchOf("playerDebuffs"), s.matchOf("targetDebuffs") }
    end
    local function bars(width)
      return { show = "bars", width = width }
    end
    assert.are.same({ "anchor", "anchor" }, matches({ playerDebuffs = bars(220), targetDebuffs = bars() }))
    assert.are.same({ false, "anchor" }, matches({ playerDebuffs = bars(300), targetDebuffs = bars() }))
    -- Bars hung from anything else keep the width they have.
    local elsewhere = { target = "major", side = "top", align = "left", gap = 0, offset = 0 }
    assert.are.same(
      { false, "anchor" },
      matches({ playerDebuffs = bars(220), targetDebuffs = bars(220) }, { playerDebuffs = elsewhere })
    )
  end)

  it("keeps what each bar's width followed, by an anchor over or under another or by adrenaline", function()
    local beside = { target = "major", side = "left", align = "top", gap = 0, offset = 0 }
    local matched, own = { show = "bars", match = true }, { show = "bars", match = false }
    local store = fakeStore({
      upgraded = { version = 27 },
      resourceBars = {
        castbar = { match = true },
        souls = { match = false },
        familiarLife = { match = "parent" },
        sparks = { match = "wide" },
      },
      stackAlone = {},
      auraTimers = { combatBuffs = matched, upkeepBuffs = { match = true }, targetDebuffs = own },
      buffGroups = { { id = 1, timers = matched }, { id = 2, timers = own } },
      anchors = { resource = beside, familiarLife = beside, playerDebuffs = beside, buffs1 = under("major") },
    })
    settings.load(store)
    assert.are.same({
      castbar = "resource",
      souls = false,
      resource = false,
      familiarLife = "resource",
      combatBuffs = "anchor",
      playerDebuffs = false,
      targetDebuffs = false,
      buffs1 = "anchor",
    }, store.data.matches)
  end)

  it("keeps the widths of bars whose anchors lead through the stack bars group or back to themselves", function()
    local function beside(target)
      return { target = target, side = "right", align = "top", gap = 0, offset = 0 }
    end
    local function matches(data)
      data.upgraded = { version = 27 }
      local store = fakeStore(data)
      settings.load(store)
      return store.data.matches
    end
    -- The stack bars had adrenaline's width with the style that has them beside a part.
    local styles = { magic = { anchor = beside("target") }, melee = { anchor = under("resource") } }
    local places = { perStyle = true, home = under("resource"), styles = styles }
    assert.are.equal("resource", matches({ stackPlaces = places }).souls)
    -- What hangs from the group still changes with where each style has it.
    places.home = beside("target")
    assert.is_nil(matches({ stackPlaces = places, anchors = { stacks = beside("target") } }).castbar)
    -- Adrenaline under a cast bar that is beside a part had the cast bar's own width.
    local loop = { castbar = beside("target"), resource = under("castbar") }
    assert.are.same({ castbar = false }, matches({ anchors = loop }))
    -- With a width of its own, adrenaline gave that to the cast bar.
    local own = { resource = { match = false } }
    assert.are.same({ castbar = "resource", resource = false }, matches({ anchors = loop, resourceBars = own }))
    -- A row beside the group had the width of what the group's home is under.
    local bars = { playerDebuffs = { show = "bars" } }
    assert.are.same({}, matches({ auraTimers = bars, anchors = { playerDebuffs = beside("stacks") } }))
  end)
end)
