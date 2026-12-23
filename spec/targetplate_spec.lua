local fake = require("spec/support/fake_ui")
local fakeStore = require("spec/support/fake_store")
local samples = require("spec/support/samples")
local settings = require("src/settings/settings")
local targetplate = require("src/hud/targetplate")

local label = samples.label

local function target(changes)
  local model = { hidden = false, id = 7, name = "Aviansie", fill = 0.62, percent = "62%" }
  for field, value in pairs(changes or {}) do
    model[field] = value
  end
  return model
end

-- A nameplate with the game's panel at client.at, { x, y }, over client.on and client.hides, counting reads of that
-- place. client.covered is the name left out of the names over heads.
local function create()
  local client = { at = { 500, 300 }, on = { targetPlate = true }, hides = { targetPanel = true }, reads = 0 }
  client.saved = settings.load(fakeStore())
  local plate = targetplate.create(fake.component(), {
    saved = client.saved,
    on = client.on,
    hides = client.hides,
    info = function()
      return {}
    end,
    place = function()
      client.reads = client.reads + 1
      if client.at ~= nil then
        return client.at[1], client.at[2]
      end
    end,
    cover = function(name)
      client.covered = name
    end,
  })
  return plate, client
end

describe("targetplate", function()
  before_each(fake.reset)

  it("shows the name at the left and the health left at the right of a bar whose foot is the panel's", function()
    local plate, client = create()
    plate.update(target())
    plate.follow()
    local name, health = label("Aviansie"), label("62%")
    assert.are.same(
      { ui.AlignMode.TOPLEFT, ui.AlignMode.BOTTOMRIGHT },
      { name.alignHorizontal, health.alignHorizontal }
    )
    local box = name.parent.parent
    assert.are.same({ 400, 300 }, { box.x, box.y + box.height })
    client.at = { 520, 290 }
    plate.follow()
    assert.are.same({ 420, 290 }, { box.x, box.y + box.height })
    assert.are.equal("Aviansie", client.covered)
  end)

  it(
    "gathers the target's debuffs over the middle of the bar at the Target debuffs row's size, always as icons",
    function()
      local plate, client = create()
      local size = client.saved.appearance().targetDebuffsIcon
      client.saved.setAuraTimer("targetDebuffs", "show", "bars")
      local timers = client.saved.auraTimers("targetDebuffs")
      local models =
        { { sprite = 30098, text = "12", left = 12, fill = 1 }, { sprite = 30212, text = "9", left = 9, fill = 1 } }
      plate.update(target())
      plate.debuffs(models, false, timers)
      plate.follow()
      local bar = label("Aviansie").parent.parent
      local left, right, foot = math.huge, 0, 0
      for _, sprite in ipairs({ 30098, 30212 }) do
        local icon = fake.find(function(_, d)
          return d.spriteID == sprite or d.sprite == sprite
        end)
        local x = icon.parent.x + icon.x
        left, right = math.min(left, x), math.max(right, x + icon.width)
        foot = math.max(foot, icon.parent.y + icon.y + icon.height)
      end
      assert.are.equal(500, (left + right) / 2)
      assert.is_true(right - left > size and right - left <= 2 * size + 2)
      assert.is_true(foot < bar.y)
    end
  )

  it("shows only while RuneUI hides the panel, the panel is over the target and there is one", function()
    local plate, client = create()
    local function shown(model)
      plate.update(model or target())
      plate.follow()
      return label("Aviansie") ~= nil
    end
    assert.is_true(shown())
    client.at = nil
    assert.are.same({ false, nil }, { shown(), client.covered })
    client.at = { 500, 300 }
    client.hides.targetPanel = false
    assert.is_false(shown())
    client.hides.targetPanel, client.on.targetPlate = true, false
    assert.is_false(shown())
    client.on.targetPlate = true
    local reads = client.reads
    assert.is_false(shown({ hidden = true }))
    assert.are.equal(reads, client.reads)
    assert.is_true(shown())
  end)

  it("takes a boss's short name when its own does not fit, and cuts one with none", function()
    local plate = create()
    plate.update(target({ name = "Rasial, the First Necromancer" }))
    plate.follow()
    assert.is_truthy(label("Rasial"))
    plate.update(target({ name = "Wandering warden of the Wilderness" }))
    assert.is_nil(label("Wandering warden of the Wilderness"))
    assert.is_truthy(fake.find(function(_, d)
      return type(d.content) == "string" and d.content:find("^Wandering w") ~= nil
    end))
  end)

  it("writes nothing on a steady tick and frame", function()
    local plate, client = create()
    local models = { { sprite = 30098, text = "12", left = 12, fill = 1 } }
    local timers = client.saved.auraTimers("targetDebuffs")
    local function tick()
      plate.update(target())
      plate.debuffs(models, true, timers)
      plate.ease(0.02)
      plate.follow()
    end
    tick()
    fake.writes = 0
    tick()
    assert.are.equal(0, fake.writes)
  end)
end)
