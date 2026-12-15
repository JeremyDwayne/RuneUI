local fake = require("spec/support/fake_ui")
local samples = require("spec/support/samples")
local nameplates = require("src/nameplates")

local label = samples.label

-- Names on a 1000 by 800 root, shown, with each entity's screen point taken from its at field.
local function create()
  local root = fake.component()
  root.width, root.height = 1000, 800
  local n = nameplates.create(root, {
    position = function(entity)
      if entity.at ~= nil then
        return entity.at[1], entity.at[2]
      end
    end,
    valid = function(entity)
      return not entity.gone
    end,
    place = function(entity)
      return entity.place
    end,
  })
  n.setShown(true, true)
  return n, root
end

local function player(name, uid, x, y)
  return { entity = { at = x and { x, y } }, name = name, uid = uid }
end

-- An attackable NPC standing tileX tiles east of the player, drawn at screen x, y. facing 90 points it at the
-- player.
local function npc(name, uid, tileX, x, y, facing)
  return {
    entity = { at = { x, y }, place = { tileX = tileX, tileZ = 0, x = tileX * 512, z = 0, facing = facing or 0 } },
    name = name,
    uid = uid,
    attackable = true,
  }
end

local SELF = { tileX = 0, tileZ = 0, x = 0, z = 0, facing = 0 }
local HEALTH = 0x38a02e

-- The shown health fill as { x, width }, or nil.
local function fill()
  local c = fake.find(function(_, d)
    return d.rgb == HEALTH and d.height == 5
  end)
  return c and { c.x, c.width }
end

describe("nameplates", function()
  before_each(fake.reset)

  it("draws each player's name centred over their head and writes nothing while nobody moves", function()
    local n = create()
    local oakhelm = player("Oakhelm", 1, 400, 300)
    n.add(oakhelm)
    n.add(player("Mirelle", 2, 600, 500))
    n.frame()
    assert.are.same({ 300, 276 }, { label("Oakhelm").x, label("Oakhelm").y })
    assert.is_truthy(label("Mirelle"))
    fake.writes = 0
    n.frame()
    assert.are.equal(0, fake.writes)
    oakhelm.entity.at = { 410, 300 }
    n.frame()
    assert.are.equal(310, label("Oakhelm").x)
  end)

  it("gives no name to the player, to one off screen or to one whose head cannot be placed", function()
    local n = create()
    n.setSelf("Mirelle")
    n.add(player("Mirelle", 1, 500, 400))
    n.add(player("Brunt", 2, 1200, 400))
    n.add(player("Ysolde", 3))
    n.frame()
    assert.is_nil(label("Mirelle"))
    assert.is_nil(label("Brunt"))
    assert.is_nil(label("Ysolde"))
  end)

  it("names players in the look's font and colour, and restyles every plate when the look changes", function()
    local n = create()
    n.add(player("Oakhelm", 1, 100, 100))
    n.add(player("Brunt", 2, 200, 100))
    n.setRelations({ clan = { "Brunt" } })
    n.frame()
    assert.are.same({ id.Font.B12_FULL, 0xffff00, true }, {
      label("Oakhelm").font,
      label("Oakhelm").rgb,
      label("Oakhelm").isShadowed,
    })
    n.setLook({ font = "NOTOSANS_BOLD_13", name = 0xffffff, outline = true, shadow = false })
    n.frame()
    assert.are.same({ id.Font.NOTO_SANS_13PT_BOLD_OUTLINE, 0xffffff, false }, {
      label("Oakhelm").font,
      label("Oakhelm").rgb,
      label("Oakhelm").isShadowed,
    })
    assert.are.equal(nameplates.COLOURS.clan, label("Brunt").rgb)
    fake.writes = 0
    n.frame()
    assert.are.equal(0, fake.writes)
  end)

  it("colours a name by the first list it is on, whatever its case", function()
    local n = create()
    n.add(player("Oakhelm", 1, 100, 100))
    n.add(player("Brunt", 2, 200, 100))
    n.add(player("Tamsin", 3, 300, 100))
    n.setRelations({ friend = { "oakhelm" }, clan = { "Oakhelm", "Brunt" }, friendsChat = {}, guest = {} })
    n.frame()
    assert.are.equal(nameplates.COLOURS.friend, label("Oakhelm").rgb)
    assert.are.equal(nameplates.COLOURS.clan, label("Brunt").rgb)
    n.setRelations({ clan = { "Brunt" } }, { clan = 0x40e0d0 })
    n.frame()
    assert.are.equal(0x40e0d0, label("Brunt").rgb)
    n.setRelations({})
    n.frame()
    assert.are.equal(label("Tamsin").rgb, label("Brunt").rgb)
  end)

  it("follows a player the client adds again, and drops the players whose entity has gone", function()
    local n = create()
    n.add(player("Oakhelm", 1, 100, 100))
    local brunt = player("Brunt", 2, 200, 100)
    n.add(brunt)
    n.add(player("Oakhelm", 1, 500, 300))
    n.frame()
    assert.are.equal(400, label("Oakhelm").x)
    brunt.entity.gone = true
    assert.are.same({ "Brunt" }, n.prune())
    assert.is_nil(label("Brunt"))
    assert.are.same({}, n.prune())
  end)

  it("hides a player's name as they leave, returns it, and reuses the label for the next player", function()
    local n, root = create()
    n.add(player("Oakhelm", 1, 100, 100))
    n.add(player("Brunt", 2, 200, 100))
    n.frame()
    local built = fake.live(root)
    assert.are.equal("Oakhelm", n.remove(1))
    assert.is_nil(n.remove(1))
    assert.is_nil(label("Oakhelm"))
    n.add(player("Tamsin", 3, 300, 100))
    n.frame()
    assert.is_truthy(label("Tamsin"))
    assert.is_truthy(label("Brunt"))
    assert.are.equal(built, fake.live(root))
  end)

  it("reads no positions while hidden", function()
    local n = create()
    local reads = 0
    local entity = setmetatable({}, {
      __index = function(_, key)
        if key == "at" then
          reads = reads + 1
          return { 800, 600 }
        end
      end,
    })
    n.add({ entity = entity, name = "Oakhelm", uid = 1 })
    n.setShown(false, false)
    n.frame()
    assert.are.equal(0, reads)
    n.setShown(true, true)
    n.frame()
    assert.are.same({ 700, 576 }, { label("Oakhelm").x, label("Oakhelm").y })
  end)

  it("names each attackable NPC within range of the player, and only those", function()
    local n = create()
    n.addNpc(npc("Mirrorback spider", 10, 14, 400, 300))
    n.addNpc(npc("Araxxor", 11, 15, 600, 300))
    local banker = npc("Banker", 12, 2, 500, 300)
    banker.attackable = false
    n.addNpc(banker)
    n.frame()
    assert.is_nil(label("Mirrorback spider"))
    n.tick(SELF)
    n.frame()
    assert.are.same({ 300, 276 }, { label("Mirrorback spider").x, label("Mirrorback spider").y })
    assert.is_nil(label("Araxxor"))
    assert.is_nil(label("Banker"))
    fake.writes = 0
    n.tick(SELF)
    n.frame()
    assert.are.equal(0, fake.writes)
    n.tick(nil)
    n.frame()
    assert.is_nil(label("Mirrorback spider"))
  end)

  it("drops an NPC as it leaves or its entity goes, and hides NPC names apart from players' names", function()
    local n = create()
    local spider = npc("Mirrorback spider", 10, 3, 400, 300)
    n.addNpc(spider)
    n.addNpc(npc("Araxxor", 11, 4, 600, 300))
    n.add(player("Oakhelm", 1, 200, 200))
    n.tick(SELF)
    n.frame()
    n.removeNpc(11)
    spider.entity.gone = true
    assert.are.same({}, n.prune())
    n.tick(SELF)
    n.frame()
    assert.is_nil(label("Araxxor"))
    assert.is_nil(label("Mirrorback spider"))
    n.addNpc(npc("Kree'arra", 13, 5, 500, 300))
    n.tick(SELF)
    n.setShown(true, false)
    n.frame()
    assert.is_nil(label("Kree'arra"))
    assert.is_truthy(label("Oakhelm"))
  end)

  it("bars the target by its uid, else the NPC with its name facing the player, then the nearest", function()
    local n = create()
    n.addNpc(npc("Aviansie", 10, 4, 200, 300, 0))
    n.addNpc(npc("Aviansie", 11, 6, 400, 300, 90))
    n.addNpc(npc("Aviansie", 12, 3, 600, 300, 90))
    n.tick(SELF)
    n.setTarget({ name = "Aviansie", fill = 0.5, text = "3,400" })
    n.frame()
    assert.are.same({ 570, 30 }, fill())
    n.setTarget({ uid = 10, name = "Aviansie", fill = 0.25, text = "1,700" })
    n.frame()
    assert.are.same({ 170, 15 }, fill())
    fake.writes = 0
    n.tick(SELF)
    n.setTarget({ uid = 10, name = "Aviansie", fill = 0.25, text = "1,700" })
    n.frame()
    assert.are.equal(0, fake.writes)
    n.setTarget(nil)
    n.frame()
    assert.is_nil(fill())
  end)

  it("bars the boss from the boss bar while the player fights another NPC, and names it out of range", function()
    local n = create()
    n.addNpc(npc("Kree'arra", 10, 20, 300, 200))
    n.addNpc(npc("Wingman Skree", 11, 2, 600, 300, 90))
    n.tick(SELF)
    n.setTarget({ name = "Wingman Skree", fill = 1, text = "10,000" })
    n.setBoss({ name = "Kree'arra", fill = 0.5, text = "37,500" })
    n.setLook(samples.look({ plateLifepoints = true }).plates)
    n.frame()
    assert.is_truthy(label("Kree'arra"))
    assert.is_truthy(label("37,500"))
    assert.is_truthy(label("10,000"))
    n.setLook(samples.look().plates)
    n.frame()
    assert.is_nil(label("37,500"))
  end)

  it(
    "bars each group member in view from their party cell, and names a member with unknown lifepoints alone",
    function()
      local n = create()
      n.add(player("Oakhelm", 1, 400, 300))
      n.add(player("Brunt", 2, 600, 300))
      n.add(player("Tamsin", 3, 800, 300))
      n.setMembers({
        { name = "oakhelm", fill = 0.5, lifepoints = "7,500 / 15,000" },
        { name = "Brunt" },
      })
      n.setLook(samples.look({ plateLifepoints = true }).plates)
      n.frame()
      assert.is_truthy(label("7,500"))
      assert.is_truthy(label("Brunt"))
      assert.is_truthy(label("Tamsin"))
      n.setLook(samples.look().plates)
      n.frame()
      assert.are.same({ 370, 30 }, fill())
      n.setMembers({})
      n.frame()
      assert.is_nil(fill())
    end
  )
end)
