_G.log = function() end
local names = require("spec/support/names")
_G.id = names.id
_G.config = {
  Param = {
    ACTIVITY_PROGRESS_BAR_SECOND_HEALTHBAR = 8990,
    ACTIVITY_PROGRESS_BAR_COLOUR = 8860,
    ACTIVITY_PROGRESS_BAR_SECONDARY_COLOUR = 8861,
    ACTIVITY_PROGRESS_BAR_SHIELD_COLOUR = 8862,
  },
}
_G.var = { VarPlayer = {}, VarClient = {} }
local bossbar = require("src/game/bossbar")
local bossparts = require("src/game/bossparts")

local BAR = id.Interface.ACTIVITY_PROGRESS_BAR
local EXTENSION = id.Interface.ACTIVITY_PROGRESS_BAR_EXTENSION
local ICONS = id.Interface.ACTIVITY_BUFF_BAR

-- The game's components by combined id, and the dynamic children of each. Those not in it are not loaded.
local loaded, lookups = {}, 0
_G.ui = {
  Interfaces = {
    GetComponent = function(_, interfaceID, staticID, categoryID, dynamicID)
      lookups = lookups + 1
      local c = loaded[interfaceID << 16 | (staticID or 0)]
      if categoryID == nil then
        return c
      end
      return c and c.children[dynamicID]
    end,
  },
}

-- What holds the game's open interfaces.
local FRAME = { interfaceID = id.Interface.TOPLEVEL_V2 }

-- A component as the game shows it with fields, over what reads for any. With closed among them the game has closed its
-- interface, which leaves all but what holds it.
local function shown(fields)
  local c = { alpha = 1, hidden = false, visibleGlobal = true, children = {} }
  for field, value in pairs(fields or {}) do
    c[field] = value
  end
  c.parent = not c.closed and FRAME or nil
  function c.IterateDynamicComponents(_, fn)
    for _, child in pairs(c.children) do
      fn(child)
    end
  end
  return c
end

-- Loads a whole interface up to its last static, with nothing on it shown.
local function load(interfaceID, last)
  for staticID = 0, last do
    loaded[interfaceID << 16 | staticID] = shown({ visibleGlobal = false })
  end
end

-- Shows the component called name with fields.
local function show(name, fields)
  loaded[id.Component[name]] = shown(fields)
  return loaded[id.Component[name]]
end

local function box(x, y, w, h)
  return { xyGlobal = { x = x, y = y }, width = w, height = h }
end

local function setVars(values)
  for name, value in pairs(values) do
    _G.var.VarPlayer[name] = { value = value }
  end
end

-- A boss's struct with params by id, 8990 being the boss beside it.
local function struct(structID, params)
  params = params or {}
  return {
    id = structID,
    HasParam = function(_, param)
      return params[param] ~= nil
    end,
    GetParamValue = function(_, param)
      return params[param]
    end,
  }
end

describe("bossbar", function()
  before_each(function()
    loaded, lookups = {}, 0
    _G.var = { VarPlayer = {}, VarClient = {} }
    load(BAR, bossparts.MAIN.last)
    load(EXTENSION, bossparts.SECOND.last)
    setVars({ ACTIVITY_PROGRESS_BAR_ACTIVE_STRUCT = struct(7) })
  end)

  it("reads nothing while no boss's bar is up, or before login", function()
    setVars({ ACTIVITY_PROGRESS_BAR_ACTIVE_STRUCT = -1 })
    assert.is_nil(bossbar.read())
    _G.var.VarPlayer = {}
    assert.is_nil(bossbar.read())
    assert.are.equal(0, lookups)
  end)

  it("reads the health from vars, and the name and phase marks as the game shows them", function()
    setVars({
      ACTIVITY_PROGRESS_BAR_ACTIVE_PROGRESS = 400,
      ACTIVITY_PROGRESS_BAR_ACTIVE_MAX_PROGRESS = 1000,
      ACTIVITY_PROGRESS_BAR_ACTIVE_SHIELD = 5,
      ACTIVITY_PROGRESS_BAR_ACTIVE_MAX_SHIELD = 50,
      ACTIVITY_PROGRESS_BAR_HIDE_PROGRESS = 1,
    })
    show("ACTIVITY_PROGRESS_BAR__ACTIVITY_NAME_TEXT", { content = "<col=ffffff>Zamorak,<br>Lord of Chaos</col>" })
    show("ACTIVITY_PROGRESS_BAR__PROGRESS_MARKERS", box(100, 20, 350, 33))
    show("ACTIVITY_PROGRESS_BAR__MARKER1", box(100 + 0.75 * 350 - 7, 40, 15, 15))
    show("ACTIVITY_PROGRESS_BAR__MARKER2", box(100 + 0.25 * 350 - 7, 40, 15, 15))
    local reads = bossbar.read()
    assert.are.same({ 7, true }, { reads.struct, reads.hidesNumber })
    assert.are.same({ 400, 1000 }, { reads.health.value, reads.health.max })
    assert.are.same({ 5, 50 }, { reads.shield.value, reads.shield.max })
    assert.are.same({ 0, 0 }, { reads.secondary.value, reads.secondary.max })
    -- A colour the game does not show is none.
    assert.are.same({ name = "Zamorak, Lord of Chaos", marks = { 0.75, 0.25 } }, reads.main)
    assert.is_nil(reads.second)

    show("ACTIVITY_PROGRESS_BAR__PROGRESS_BAR_FILL_UNDERLAY", { rgb = 0x0000ff })
    assert.are.equal(0x000099, bossbar.read().main.missing)
  end)

  it("colours each value by its boss, not by the bar, which the game paints as health while it fades in", function()
    local function colours()
      local reads = bossbar.read()
      return { reads.health.colour, reads.secondary.colour, reads.shield.colour }
    end
    show("ACTIVITY_PROGRESS_BAR__PROGRESS_BAR_FILL", { rgb = 0x123456 })
    -- The picture under the tint draws it darker. These are what the game gives a boss with no colours of its own.
    assert.are.same({ 0x0a9900, 0x221d1d, 0x219999 }, colours())
    local params = { [8860] = 0xff0000, [8861] = 0x00ff00, [8862] = 0x0000ff }
    setVars({
      ACTIVITY_PROGRESS_BAR_ACTIVE_STRUCT = struct(7, params),
      ACTIVITY_PROGRESS_BAR_ACTIVE_SECONDARY_PROGRESS_BAR_COLOUR_OVERRIDE = -1,
    })
    assert.are.same({ 0x990000, 0x009900, 0x000099 }, colours())
    -- Zamorak's bar is grey until a rune pad charges, then the red of his struct.
    setVars({ ACTIVITY_PROGRESS_BAR_ACTIVE_SECONDARY_PROGRESS_BAR_COLOUR_OVERRIDE = 0xffffff })
    assert.are.same({ 0x990000, 0x999999, 0x000099 }, colours())
  end)

  it("reads a second boss's bar only while the game uses it", function()
    show("ACTIVITY_PROGRESS_BAR_EXTENSION__ACTIVITY_NAME_TEXT", { content = "Vorkath" })
    show("ACTIVITY_PROGRESS_BAR_EXTENSION__PROGRESS_BAR_FILL", { rgb = 0xffffff })
    setVars({
      ACTIVITY_PROGRESS_BAR_ACTIVE_STRUCT = struct(8, { [8990] = 9 }),
      ACTIVITY_PROGRESS_BAR_EXTENSION_SECOND_HEALTH_BAR_PROGRESS = -1,
      ACTIVITY_PROGRESS_BAR_EXTENSION_SECOND_HEALTH_BAR_MAX_PROGRESS = -1,
    })
    assert.is_nil(bossbar.read().second)
    setVars({
      ACTIVITY_PROGRESS_BAR_EXTENSION_SECOND_HEALTH_BAR_PROGRESS = 0,
      ACTIVITY_PROGRESS_BAR_EXTENSION_SECOND_HEALTH_BAR_MAX_PROGRESS = 600,
    })
    assert.are.same({ name = "Vorkath", colour = 0x999999, marks = {}, value = 0, max = 600 }, bossbar.read().second)
    -- The game names both on the first bar and leaves the second's name out of sight.
    show("ACTIVITY_PROGRESS_BAR__ACTIVITY_NAME_TEXT", { content = "Vorkath" })
    assert.is_nil(bossbar.read().second.name)
    -- The vars keep what they had into a fight with a boss on its own.
    setVars({ ACTIVITY_PROGRESS_BAR_ACTIVE_STRUCT = struct(7) })
    assert.is_nil(bossbar.read().second)
  end)

  it("reads the text, extra bars and icons the game shows, an overlay's after its own", function()
    show("ACTIVITY_PROGRESS_BAR_EXTENSION__INFO_BOX_1_TEXT", { content = "Edicts active: <br>2" })
    show("ACTIVITY_PROGRESS_BAR_EXTENSION__PROGRESS_BAR_CONTENT_LAYER")
    show("ACTIVITY_PROGRESS_BAR_EXTENSION__PROGRESS_BAR_TEXT", { content = "30%" })
    show("ACTIVITY_PROGRESS_BAR_EXTENSION__PROGRESS_BAR_FILL_RECT", { rgb = 0x123456 })
    setVars({
      ACTIVITY_PROGRESS_BAR_EXTENSION_PROGRESS_BAR_VALUE = 3,
      ACTIVITY_PROGRESS_BAR_EXTENSION_PROGRESS_BAR_MAX = 10,
    })
    show("GWD2_SOLO_ANIMABAR__CONTAINER")
    show("GWD2_SOLO_ANIMABAR__ENRAGE_TEXT", { content = "Enrage: 300%" })
    show("GWD2_SOLO_ANIMABAR__FILL_BAR", { width = 40 })
    show("ACTIVITY_BUFF_BAR__BUFF_1").children = {
      [0] = { spriteID = 55, hidden = true },
      [1] = { content = "4", visibleGlobal = true },
    }
    show("RAID1_BEASTMASTER_BUFFBAR__RAID1_BEASTMASTER_DISTANCE", { spriteID = 66 })
    show("RAID1_BEASTMASTER_BUFFBAR__RAID1_BEASTMASTER_DISTANCE_TEXT", { content = "9" })
    show("RAID1_BEASTMASTER_BUFFBAR__RAID1_BEASTMASTER_PET1_DEAD", { spriteID = 77, visibleGlobal = false })
    assert.is_nil(bossbar.read().icons)
    local reads = bossbar.read(true)
    assert.are.same({ "Edicts active: 2", "Enrage: 300%" }, { reads.phase, reads.enrage })
    assert.are.same({
      { text = "30%", value = 3, max = 10, colour = 0x123456 },
      { value = 40, max = 160, colour = 0x2f6f9e },
    }, reads.bars)
    assert.are.same({ { 55, "4" }, { 66, "9" } }, {
      { reads.icons[1].sprite, reads.icons[1].label },
      { reads.icons[2].sprite, reads.icons[2].label },
    })
  end)

  it("reads nothing of an overlay the game has closed, whose parts still read as shown", function()
    show("GWD2_SOLO_ANIMABAR__CONTAINER", { closed = true })
    show("GWD2_SOLO_ANIMABAR__PHASE_TEXT", { content = "Phase: 1", closed = true })
    show("GWD2_SOLO_ANIMABAR__ENRAGE_TEXT", { content = "Enrage: 100%", closed = true })
    show("GWD2_SOLO_ANIMABAR__FILL_BAR", { width = 160, closed = true })
    local reads = bossbar.read()
    assert.are.same({ bars = {} }, { phase = reads.phase, enrage = reads.enrage, bars = reads.bars })
  end)

  it("reads the icons in the order the game shows them, which is not that of their slots", function()
    for slot, at in ipairs({ { 11, 60, 0 }, { 22, 0, 0 }, { 33, 0, 30 }, { 44, 30, 0 } }) do
      local c = show("ACTIVITY_BUFF_BAR__BUFF_" .. slot, box(at[2], at[3], 27, 27))
      c.children = { [0] = { spriteID = at[1] }, [1] = { content = "", visibleGlobal = true } }
    end
    local sprites = {}
    for i, icon in ipairs(bossbar.read(true).icons) do
      sprites[i] = icon.sprite
    end
    assert.are.same({ 22, 44, 11, 33 }, sprites)
  end)
end)

describe("bossparts", function()
  it("leaves out what needs a name the client lacks, and keeps the rest", function()
    local name = "GWD2_SOLO_ANIMABAR__FILL_BAR"
    local component = names.id.Component[name]
    names.id.Component[name] = nil
    package.loaded["src/game/bossparts"] = nil
    local parts = require("src/game/bossparts")
    names.id.Component[name] = component
    package.loaded["src/game/bossparts"] = bossparts
    assert.are.same({ 1, 1, 3, 3 }, { #parts.PHASE, #parts.ENRAGE, #parts.BARS, #parts.OVERLAYS })
    assert.are.same(bossparts.MAIN, parts.MAIN)
  end)
end)

describe("bossbar.hold", function()
  local held
  before_each(function()
    loaded, lookups = {}, 0
    _G.var = { VarPlayer = {}, VarClient = {} }
    load(BAR, bossparts.MAIN.last)
    setVars({ ACTIVITY_PROGRESS_BAR_ACTIVE_STRUCT = struct(7) })
    held = bossbar.hold()
  end)

  local function alpha(name)
    return loaded[id.Component["ACTIVITY_PROGRESS_BAR__" .. name]].alpha
  end

  it("keeps the bar out of sight on every frame of a fight, as the game fades it in", function()
    held.hide(true)
    assert.are.same({ 0, 0, 0 }, { alpha("CONTAINER"), alpha("PROGRESS_BAR_FILL"), alpha("MARKER1") })
    loaded[id.Component.ACTIVITY_PROGRESS_BAR__PROGRESS_BAR_FILL].alpha = 0.3
    loaded[id.Component.ACTIVITY_PROGRESS_BAR__ACTIVITY_NAME_TEXT].alpha = 0.3
    lookups = 0
    held.keep(1 / 30)
    assert.are.same({ 0, 0 }, { alpha("PROGRESS_BAR_FILL"), alpha("ACTIVITY_NAME_TEXT") })
    -- The fade runs for seconds, so only what is in it is looked up again.
    assert.is_true(lookups <= 20)
  end)

  it("reads nothing on a frame with no boss, once the last one's bar has had time to fade out", function()
    held.hide(true)
    setVars({ ACTIVITY_PROGRESS_BAR_ACTIVE_STRUCT = -1 })
    held.hide(true)
    lookups = 0
    held.keep(1)
    assert.is_true(lookups > 0)
    held.keep(1)
    lookups = 0
    held.keep(1)
    held.watch()
    assert.are.equal(0, lookups)
  end)

  it("puts the bar back as the game has it once its fades end, with a boss and without", function()
    local fill = loaded[id.Component.ACTIVITY_PROGRESS_BAR__PROGRESS_BAR_FILL]
    fill.alpha = 0.4
    held.hide(true)
    held.hide(false)
    assert.are.same({ 1, 1, 0 }, { alpha("CONTAINER"), alpha("PROGRESS_BAR_FILL"), alpha("PROGRESS_BAR_RED") })
    held.hide(true)
    setVars({ ACTIVITY_PROGRESS_BAR_ACTIVE_STRUCT = -1 })
    held.hide(false)
    assert.are.same({ 1, 0, 0 }, { alpha("CONTAINER"), alpha("PROGRESS_BAR_FILL"), alpha("PROGRESS_BAR_RED") })
  end)

  it("leaves the name off a second bar as the game does when it puts that back", function()
    load(EXTENSION, bossparts.SECOND.last)
    setVars({
      ACTIVITY_PROGRESS_BAR_ACTIVE_STRUCT = struct(8, { [8990] = 9 }),
      ACTIVITY_PROGRESS_BAR_EXTENSION_SECOND_HEALTH_BAR_PROGRESS = 5,
      ACTIVITY_PROGRESS_BAR_EXTENSION_SECOND_HEALTH_BAR_MAX_PROGRESS = 9,
    })
    show("ACTIVITY_PROGRESS_BAR__ACTIVITY_NAME_TEXT", { content = "Zemouregal & Vorkath" })
    local second = show("ACTIVITY_PROGRESS_BAR_EXTENSION__ACTIVITY_NAME_TEXT", { alpha = 0 })
    second.content = "Zemouregal & Vorkath"
    local backing = show("ACTIVITY_PROGRESS_BAR_EXTENSION__ACTIVITY_BACKING_TILE", { alpha = 0 })
    held.hide(true)
    held.hide(false)
    assert.are.same({ 1, 0, 0 }, { alpha("ACTIVITY_NAME_TEXT"), second.alpha, backing.alpha })
    -- With one boss the game fades the second bar in all the same, inside a layer it hides.
    setVars({ ACTIVITY_PROGRESS_BAR_ACTIVE_STRUCT = struct(7) })
    held.hide(true)
    held.hide(false)
    assert.are.same({ 1, 1 }, { second.alpha, backing.alpha })
  end)

  it("hides an icon the game fills as a boss appears", function()
    load(ICONS, bossparts.ICON_BAR.last)
    local icon = { spriteID = -1, hidden = true, alpha = 1, categoryID = 0, dynamicID = 0 }
    loaded[id.Component.ACTIVITY_BUFF_BAR__BUFF_1].children = { [0] = icon }
    setVars({ ACTIVITY_PROGRESS_BAR_ACTIVE_STRUCT = -1 })
    held.hide(true)
    -- The boss's vars change, and the first frame after them redraws.
    setVars({ ACTIVITY_PROGRESS_BAR_ACTIVE_STRUCT = struct(7) })
    held.watch()
    held.hide(true)
    icon.hidden = false
    held.keep(1 / 30)
    assert.is_true(icon.hidden)
  end)

  it("hides the icons again as the game fills their slots, and an overlay once it loads", function()
    load(ICONS, bossparts.ICON_BAR.last)
    local icon = { spriteID = 55, hidden = false, alpha = 1, categoryID = 0, dynamicID = 0 }
    loaded[id.Component.ACTIVITY_BUFF_BAR__BUFF_1].children = { [0] = icon }
    held.hide(true)
    assert.is_true(icon.hidden)
    icon.hidden = false
    held.watch()
    held.keep(1 / 30)
    assert.is_true(icon.hidden)
    local overlay = show("GWD2_SOLO_ANIMABAR__CONTAINER")
    held.hide(true)
    assert.are.equal(0, overlay.alpha)
    held.hide(false)
    assert.are.same({ false, 1 }, { icon.hidden, overlay.alpha })
  end)
end)
