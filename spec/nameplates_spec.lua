local fake = require("spec/support/fake_ui")
local draw = require("src/ui/draw")
local samples = require("spec/support/samples")
local nameplates = require("src/hud/nameplates")
local playernames = require("src/hud/playernames")
local plate = require("src/elements/plate")

local label = samples.label

-- Names on a 1000 by 800 root, shown, with each entity's screen point taken from its at field, and the width of a
-- tile on screen, the hidden NPC names, the party.key of each member of the player's group, the root and how many
-- screen points were read as { tile, hidden, group, root, points }.
local function create()
  local root = fake.component()
  root.width, root.height = 1000, 800
  local client = { tile = nameplates.TILE_WIDTH, hidden = {}, group = {}, root = root, points = 0 }
  local n = nameplates.create(root, {
    position = function(entity)
      client.points = client.points + 1
      if entity.at ~= nil then
        return entity.at[1], entity.at[2]
      end
    end,
    valid = function(entity)
      return not entity.gone
    end,
    npcHidden = function(name)
      return client.hidden[name] == true
    end,
    inGroup = function(key)
      return client.group[key] == true
    end,
    tileWidth = function()
      return client.tile
    end,
    place = function(entity)
      if entity.tile ~= nil then
        return entity.tile, 0
      end
    end,
  })
  n.setShown(true, true)
  return n, client
end

-- A player drawn at screen x, y, tileX tiles east of the player or on a tile of their own.
local function player(name, uid, x, y, tileX)
  return { entity = { at = x and { x, y }, tile = tileX or uid }, name = name, uid = uid }
end

-- An attackable NPC standing tileX tiles east of the player, drawn at screen x, y.
local function npc(name, uid, tileX, x, y)
  return { entity = { at = { x, y }, tile = tileX }, name = name, uid = uid, attackable = true }
end

describe("nameplates", function()
  before_each(fake.reset)

  it("names players within 30 tiles and the group at any distance, reading a frame's places for them alone", function()
    local n, client = create()
    client.group.brunt = true
    n.add(player("Oakhelm", 1, 100, 300, 30))
    n.add(player("Brunt", 2, 200, 300, 90))
    n.add(player("Tamsin", 3, 300, 300, 31))
    n.tick(0, 0)
    n.frame()
    assert.is_truthy(label("Oakhelm"))
    assert.is_truthy(label("Brunt"))
    assert.is_nil(label("Tamsin"))
    assert.are.equal(2, client.points)
    n.tick(1, 0)
    n.frame()
    assert.is_truthy(label("Tamsin"))
  end)

  it("shows one name a tile: a group member's, else that of someone in a chat, else who came first", function()
    local n, client = create()
    n.add(player("Oakhelm", 1, 400, 300, 5))
    n.add(player("Brunt", 2, 400, 300, 5))
    n.add(player("Tamsin", 3, 400, 300, 5))
    n.add(player("Ysolde", 4, 600, 300, 6))
    -- The names on the tile the first three share.
    local function shared()
      n.tick(0, 0)
      n.frame()
      assert.is_truthy(label("Ysolde"))
      local shown = {}
      for _, name in ipairs({ "Oakhelm", "Brunt", "Tamsin" }) do
        shown[#shown + 1] = label(name) and name
      end
      return shown
    end
    assert.are.same({ "Oakhelm" }, shared())
    n.setRelations({ clan = { "Brunt" } })
    assert.are.same({ "Brunt" }, shared())
    client.group.tamsin = true
    assert.are.same({ "Tamsin" }, shared())
    n.togglePlayer("Tamsin")
    assert.are.same({ "Brunt" }, shared())
    n.setIgnored({ "Brunt" })
    assert.are.same({ "Oakhelm" }, shared())
  end)

  it("draws each player's name centred over their head and writes nothing while nobody moves", function()
    local n = create()
    local oakhelm = player("Oakhelm", 1, 400, 300)
    n.add(oakhelm)
    n.add(player("Mirelle", 2, 600, 500))
    n.tick(0, 0)
    n.frame()
    assert.are.same({ 160, 223 }, { label("Oakhelm").x, label("Oakhelm").y })
    assert.is_truthy(label("Mirelle"))
    fake.writes = 0
    n.frame()
    assert.are.equal(0, fake.writes)
    oakhelm.entity.at = { 410, 300 }
    n.frame()
    assert.are.equal(170, label("Oakhelm").x)
  end)

  it("keeps a name over the same head at any HUD scale", function()
    local n, client = create()
    n.add(player("Oakhelm", 1, 400, 300))
    n.tick(0, 0)
    for _, scale in ipairs({ 1, 0.5, 1.5 }) do
      draw.scale(client.root, scale)
      n.frame()
      local name = label("Oakhelm")
      assert.are.same({ 400, 283 }, { name.x + name.width / 2, name.y + name.height })
    end
  end)

  it("follows the game window's size, naming a player the window grew to take in", function()
    local n, client = create()
    n.add(player("Brunt", 1, 1200, 400))
    n.tick(0, 0)
    n.frame()
    assert.is_nil(label("Brunt"))
    client.root.width, client.root.height = 1920, 1080
    n.tick(0, 0)
    n.frame()
    assert.is_truthy(label("Brunt"))
  end)

  it(
    "leaves out the target's name by its own nameplate, but not another NPC's or one of that name further off",
    function()
      local n = create()
      n.addNpc(npc("Aviansie", 1, 2, 400, 300))
      n.addNpc(npc("Aviansie", 2, 6, 700, 300))
      n.addNpc(npc("Kree'arra", 3, 3, 420, 300))
      n.tick(0, 0)
      local function named(name)
        local count = 0
        n.frame()
        fake.find(function(_, d)
          count = count + (d.content == name and not d.hidden and 1 or 0)
        end)
        return count
      end
      assert.are.equal(2, named("Aviansie"))
      n.standIn("Aviansie", 402, 288)
      assert.are.same({ 1, 1 }, { named("Aviansie"), named("Kree'arra") })
      n.standIn(nil)
      assert.are.equal(2, named("Aviansie"))
    end
  )

  it(
    "leaves out only the nearest name to the target's nameplate, however far the camera pulls the two apart",
    function()
      local n = create()
      -- The target's own name draws 41 px over its nameplate's foot, and another dummy's 60 under it.
      n.addNpc(npc("Training dummy", 1, 2, 400, 276))
      n.addNpc(npc("Training dummy", 2, 3, 430, 377))
      n.tick(0, 0)
      n.standIn("Training dummy", 400, 300)
      local shown = {}
      n.frame()
      fake.find(function(_, d)
        if d.content == "Training dummy" and not d.hidden then
          shown[#shown + 1] = d.x + plate.W // 2
        end
      end)
      assert.are.same({ 430 }, shown)
    end
  )

  it("tells where the target's name goes, with names shown or not, however far off the game has its panel", function()
    local n = create()
    -- An arm of the Arch-Glacor beyond the range names show in, and the game's panel in the window's top corner.
    n.addNpc(npc("Icy Arm (right)", 1, 20, 500, 600))
    n.addNpc(npc("Icy Arm (left)", 2, 3, 900, 600))
    n.tick(0, 0)
    local over = { 500, 600 - nameplates.CLEARANCE }
    for _, shown in ipairs({ true, false }) do
      n.setShown(true, shown)
      n.frame()
      assert.are.same(over, { n.standIn("Icy Arm (right)", 180, 67) })
    end
    assert.is_nil(n.standIn("Arch-Glacor", 180, 67))
    -- The game's own panel does not stand in for a name that far from it.
    assert.is_nil(n.standIn("Icy Arm (right)", 180, 67, "near"))
    assert.are.same(over, { n.standIn("Icy Arm (right)", 480, 500, "near") })
  end)

  -- Names with a mage at 300 the player has as the target and another at 700, and named(x), whether the one at x shows.
  local function mages(name)
    local n = create()
    n.addNpc(npc(name, 1, 3, 300, 400))
    n.addNpc(npc(name, 2, 4, 700, 400))
    n.tick(0, 0)
    n.frame()
    n.standIn(name, 300, 380)
    return n,
      function(x)
        return fake.find(function(_, d)
          return d.content ~= nil and not d.hidden and d.x + plate.W // 2 == x
        end) ~= nil
      end
  end

  it("takes the name off a dying target alone, and gives it back to one still there after a while", function()
    local n, named = mages("Chaos witch channeler")
    n.setDying(true)
    assert.is_truthy(select(3, n.standIn("Chaos witch channeler", 300, 380)))
    n.standIn(nil)
    for _ = 1, nameplates.DYING_TICKS do
      n.frame()
      assert.are.same({ false, true }, { named(300), named(700) })
      n.tick(0, 0)
    end
    n.frame()
    assert.is_true(named(300))
  end)

  it("gives a target that heals from 0 its name back at once", function()
    local n, named = mages("Skeletal minion")
    n.standIn(nil)
    n.setDying(true)
    n.setDying(false)
    n.frame()
    assert.is_true(named(300))
  end)

  it("leaves its name to a boss on the game's boss bar, alone or in a pair, and takes it off its adds", function()
    for _, case in ipairs({
      { "Araxxor", "Araxxor", true },
      { "Zamorak, Lord of Chaos", "Zamorak", true },
      { "Vorkath", "Zemouregal & Vorkath", true },
      { "Chaos witch channeler", "Zamorak, Lord of Chaos", false },
    }) do
      fake.reset()
      local n, named = mages(case[1])
      n.standIn(nil)
      n.setDying(true, case[2])
      n.frame()
      assert.are.equal(case[3], named(300))
    end
  end)

  it("finds a target it leaves the name on, so that goes as the target dies", function()
    local n, named = mages("Chaos witch channeler")
    n.standIn("Chaos witch channeler", 300, 380, "none")
    n.frame()
    assert.is_true(named(300))
    n.setDying(true)
    n.frame()
    assert.is_false(named(300))
  end)

  it("gives no name to the player, to one off screen or to one whose head cannot be placed", function()
    local n = create()
    n.add(player("Mirelle", 1, 500, 400))
    n.add(player("Brunt", 2, 1200, 400))
    n.add(player("Ysolde", 3))
    n.tick(0, 0)
    n.setSelf("Mirelle")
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
    n.tick(0, 0)
    n.frame()
    assert.are.same({ id.Font.NOTOSANS_BOLD_12, 0xffffff, true }, {
      label("Oakhelm").font,
      label("Oakhelm").rgb,
      label("Oakhelm").isShadowed,
    })
    n.setLook(samples.look({ playerPlateTextSize = 13, playerPlateEdge = "outline" }).plates)
    n.frame()
    assert.are.same({ id.Font.NOTO_SANS_13PT_BOLD_OUTLINE, 0xffffff, false }, {
      label("Oakhelm").font,
      label("Oakhelm").rgb,
      label("Oakhelm").isShadowed,
    })
    assert.are.equal(playernames.COLOURS.clan, label("Brunt").rgb)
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
    n.tick(0, 0)
    n.frame()
    assert.are.equal(playernames.COLOURS.friend, label("Oakhelm").rgb)
    assert.are.equal(playernames.COLOURS.clan, label("Brunt").rgb)
    n.setRelations({}, { clan = 0x40e0d0 })
    n.frame()
    assert.are.equal(0x40e0d0, label("Brunt").rgb)
    -- A list that did not read keeps its names, and one that read without them drops them.
    n.setRelations({ friend = {} })
    n.frame()
    assert.are.same({ 0x40e0d0, 0x40e0d0 }, { label("Oakhelm").rgb, label("Brunt").rgb })
    n.setRelations({ clan = {} })
    n.frame()
    assert.are.equal(label("Tamsin").rgb, label("Brunt").rgb)
  end)

  it("follows a player the client adds again, and drops the players whose entity has gone", function()
    local n = create()
    n.add(player("Oakhelm", 1, 100, 100))
    local brunt = player("Brunt", 2, 200, 100)
    n.add(brunt)
    n.add(player("Oakhelm", 1, 500, 300))
    n.tick(0, 0)
    n.frame()
    assert.are.equal(260, label("Oakhelm").x)
    brunt.entity.gone = true
    assert.are.same({ "Brunt" }, n.prune("player"))
    assert.is_nil(label("Brunt"))
    assert.are.same({}, n.prune("player"))
  end)

  it("holds no player added before their name reads, so a later sync enters them by name", function()
    local n = create()
    assert.is_false(n.add(player("", 1, 100, 100)))
    assert.is_false(n.holds("player", 1))
    assert.are.same({ "Sheil" }, (n.sync({ player("Sheil", 1, 100, 100) }, {})))
  end)

  it("hides a player's name as they leave, returns it, and reuses the label for the next player", function()
    local n, root = create()
    n.add(player("Oakhelm", 1, 100, 100))
    n.add(player("Brunt", 2, 200, 100))
    n.tick(0, 0)
    n.frame()
    local built = fake.live(root)
    assert.are.equal("Oakhelm", n.remove("player", 1))
    assert.is_nil(n.remove("player", 1))
    assert.is_nil(label("Oakhelm"))
    n.add(player("Tamsin", 3, 300, 100))
    n.tick(0, 0)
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
        reads = reads + (key == "tile" and 1 or 0)
        return key == "tile" and 1 or nil
      end,
    })
    n.add({ entity = entity, name = "Oakhelm", uid = 1 })
    n.setShown(false, true)
    n.tick(0, 0)
    n.frame()
    assert.are.equal(0, reads)
    n.setShown(true, true)
    n.tick(0, 0)
    n.frame()
    assert.are.same({ 560, 523 }, { label("Oakhelm").x, label("Oakhelm").y })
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
    n.tick(0, 0)
    n.frame()
    assert.are.same({ 160, 223 }, { label("Mirrorback spider").x, label("Mirrorback spider").y })
    assert.is_nil(label("Araxxor"))
    assert.is_nil(label("Banker"))
    fake.writes = 0
    n.tick(0, 0)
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
    n.tick(0, 0)
    n.frame()
    n.remove("npc", 11)
    spider.entity.gone = true
    n.prune("npc")
    n.tick(0, 0)
    n.frame()
    assert.is_nil(label("Araxxor"))
    assert.is_nil(label("Mirrorback spider"))
    n.addNpc(npc("Kree'arra", 13, 5, 500, 300))
    n.tick(0, 0)
    n.setShown(true, false)
    n.frame()
    assert.is_nil(label("Kree'arra"))
    assert.is_truthy(label("Oakhelm"))
  end)

  it("colours the boss apart from other enemies and shrinks its adds", function()
    local n = create()
    local plates = samples.look().plates
    n.setLook(plates)
    n.addNpc(npc("Aviansie", 10, 4, 400, 300))
    n.addNpc(npc("Kree'arra", 11, 20, 600, 300))
    n.tick(0, 0)
    n.frame()
    assert.are.equal(plates.enemy.rgb, label("Aviansie").rgb)
    assert.is_nil(label("Kree'arra"))
    n.setBoss("Kree'arra")
    n.frame()
    assert.are.equal(plates.boss.rgb, label("Kree'arra").rgb)
    assert.are.same(
      { id.Font.NOTOSANS_BOLD_15, id.Font.NOTOSANS_BOLD_10 },
      { label("Kree'arra").font, label("Aviansie").font }
    )
    n.setBoss(nil)
    n.frame()
    assert.are.equal(id.Font.NOTOSANS_BOLD_12, label("Aviansie").font)
    assert.is_nil(label("Kree'arra"))
  end)

  it("shows a boss by its short name while the look asks, keeping its full name for the boss bar", function()
    local n = create()
    local plates = samples.look().plates
    n.setLook(plates)
    n.addNpc(npc("Kerapac, the bound", 10, 4, 400, 300))
    n.addNpc(npc("HERMOD, THE SPIRIT OF WAR", 11, 4, 600, 300))
    n.addNpc(npc("Raksha the Shadow Colossus", 12, 4, 800, 300))
    n.addNpc(npc("Aviansie", 13, 4, 200, 300))
    n.tick(0, 0)
    n.setBoss("Kerapac, the bound")
    n.frame()
    assert.are.equal(plates.boss.rgb, label("Kerapac").rgb)
    assert.is_truthy(label("Hermod"))
    assert.is_truthy(label("Raksha"))
    assert.is_truthy(label("Aviansie"))

    n.setLook(samples.look({ shortBossNames = false }).plates)
    n.frame()
    assert.are.equal(plates.boss.rgb, label("Kerapac, the bound").rgb)
    assert.is_nil(label("Kerapac"))
    fake.writes = 0
    n.frame()
    assert.are.equal(0, fake.writes)
  end)

  it("scales names with the width of a tile on screen, and leaves a change too small to see", function()
    local n, client = create()
    n.add(player("Oakhelm", 1, 400, 300))
    local function fontAt(tile)
      client.tile = tile
      n.tick(0, 0)
      n.frame()
      return label("Oakhelm").font
    end
    local base = nameplates.TILE_WIDTH
    assert.are.same(
      { id.Font.NOTOSANS_BOLD_13, id.Font.NOTOSANS_BOLD_15, id.Font.NOTOSANS_BOLD_10 },
      { fontAt(base * 1.1), fontAt(base * 9), fontAt(base * 0.1) }
    )
    fontAt(base)
    fake.writes = 0
    fontAt(base * 1.03)
    fontAt(nil)
    assert.are.equal(0, fake.writes)
  end)

  it("hides the NPC names the player hid, and finds each by uid to show it again", function()
    local n, client = create()
    n.addNpc(npc("Araxxor", 10, 3, 400, 300))
    n.addNpc(npc("Mirrorback spider", 11, 3, 600, 300))
    client.hidden.Araxxor = true
    n.tick(0, 0)
    n.frame()
    assert.is_nil(label("Araxxor"))
    assert.is_truthy(label("Mirrorback spider"))
    assert.are.same({ "Araxxor", true }, { n.find("npc", 10) })
    assert.are.same({ "Mirrorback spider", false }, { n.find("npc", 11) })
    n.setShown(true, false)
    assert.is_nil(n.find("npc", 10))
  end)

  it("names no ignored player until the lists are forgotten, and hides a player until they are shown again", function()
    local n = create()
    n.add(player("Grudge", 1, 200, 300))
    n.add(player("Oakhelm", 2, 400, 300))
    n.add(player("Me", 3, 600, 300))
    n.setSelf("Me")
    n.setIgnored({ "grudge" })
    n.togglePlayer("Oakhelm")
    n.tick(0, 0)
    n.frame()
    assert.is_nil(label("Grudge"))
    assert.is_nil(label("Oakhelm"))
    assert.is_nil(n.find("player", 1))
    assert.is_nil(n.find("player", 3))
    assert.are.same({ "Oakhelm", true }, { n.find("player", 2) })
    n.forgetLists()
    n.tick(0, 0)
    n.frame()
    assert.is_truthy(label("Grudge"))
    assert.is_nil(label("Oakhelm"))
    n.togglePlayer("Oakhelm")
    n.setIgnored({})
    n.tick(0, 0)
    n.frame()
    assert.is_truthy(label("Oakhelm"))
    assert.is_truthy(label("Grudge"))
    n.togglePlayer("Oakhelm")
    n.frame()
    assert.is_nil(label("Oakhelm"))
  end)

  it("catches up with the client's lists after a missed add or removal, telling who entered and left", function()
    local n = create()
    local left = player("Brunt", 1, 200, 300)
    n.add(left)
    n.add(player("Tamsin", 2, 300, 300))
    local old = player("Ysolde", 4, 350, 300)
    n.add(old)
    old.entity.gone = true
    assert.is_false(n.holds("player", 4))
    n.addNpc(npc("Araxxor", 10, 3, 500, 300))
    left.entity.gone = true
    local entered, gone = n.sync(
      { player("Oakhelm", 3, 400, 300), player("Ysolde", 4, 350, 300) },
      { npc("Vorkath", 11, 3, 600, 300) }
    )
    assert.are.same({ { "Oakhelm" }, { "Brunt" } }, { entered, gone })
    assert.are.same({ true, true, false }, { n.holds("player", 2), n.holds("npc", 11), n.holds("player", 1) })
    n.tick(0, 0)
    n.frame()
    assert.is_truthy(label("Oakhelm"))
    assert.is_truthy(label("Vorkath"))
    assert.is_truthy(label("Ysolde"))
  end)

  it("keeps players while an NPC leaves with no uid, though their entities do not read for a moment", function()
    local n = create()
    local oakhelm = player("Oakhelm", 1, 400, 300)
    n.add(oakhelm)
    oakhelm.entity.gone = true
    n.prune("npc")
    oakhelm.entity.gone = nil
    n.tick(0, 0)
    n.frame()
    assert.is_truthy(label("Oakhelm"))
  end)
end)
