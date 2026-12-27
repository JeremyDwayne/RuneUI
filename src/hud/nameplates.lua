-- Nameplates: one src/elements/plate per player in view and per attackable NPC within ENEMY_RANGE tiles, moved on
-- each rendered frame to the point over its head. A boss takes the look's boss colour while the boss bar shows its
-- name. A player takes the colour the game gives a friend or clan mate in chat, or the look's name colour. Plates
-- take no clicks.
local nameplates = {}

local bossnames = require("src/track/bossnames")
local hudparts = require("src/elements/hudparts")
local party = require("src/track/party")
local platepool = require("src/hud/platepool")
local plateroster = require("src/hud/plateroster")

-- The relations a name can show, first match first, and each one's colour when the game's own does not read.
nameplates.KINDS = { "friend", "clan", "friendsChat", "guest" }
nameplates.COLOURS = { friend = 0xffe14d, clan = 0xff8a1f, friendsChat = 0x5cc8ff, guest = 0xff9ec7 }
-- The most players and NPCs tracked at once, so a crowd cannot fill the component ids every plugin on the layer
-- shares.
nameplates.MAX = 500
nameplates.MAX_NPCS = 200
-- Tiles from the player within which an attackable NPC is named: the longest attack range, 10, and 4 more.
nameplates.ENEMY_RANGE = 14
-- UI units between a name and the point the game anchors health bars at, so a name clears the game's bar: the
-- bar's own 8 over that point, its 7 height and 2 more.
nameplates.CLEARANCE = 17
-- Names draw at the look's text size while a tile is TILE_WIDTH UI units wide, and grow and shrink with it
-- between the ZOOM scales. A change under ZOOM_STEP of the scale in use is left, so a still camera restyles
-- nothing.
nameplates.TILE_WIDTH = 40
nameplates.ZOOM = { min = 0.85, max = 1.25 }
nameplates.ZOOM_STEP = 0.04
-- How far from the foot of the game's target panel, across and up or down, the target's own name is left out. The two
-- stand at different heights over the target, so the gap between them grows as the camera nears.
nameplates.COVER = { x = 100, y = 160 }
-- Server ticks a dying NPC goes without its name, 6 s. A body still there after that is alive, as an enemy that heals
-- from 0 lifepoints is.
nameplates.DYING_TICKS = 10
-- The share of that size a boss's name and its adds' names take while the boss bar shows.
nameplates.BOSS_SCALE = 1.25
nameplates.ADD_SCALE = 0.85

-- Has the plate of everyone in r draw its name, colour and size again.
local function restyle(r)
  for _, entry in ipairs(r.list) do
    entry.styled = false
  end
end

-- The NPC of list called name nearest x, y on screen, only within COVER of there with near true, or nil with none in
-- view. place(entry) puts one on screen that has no place there yet.
local function nearest(list, name, x, y, near, place)
  local found, least = nil, math.huge
  for _, entry in ipairs(list) do
    if entry.name == name then
      place(entry)
      if entry.x ~= nil then
        local dx, dy = math.abs(entry.x - x), math.abs(entry.y - y)
        if dx + dy < least and (not near or dx <= nameplates.COVER.x and dy <= nameplates.COVER.y) then
          found, least = entry, dx + dy
        end
      end
    end
  end
  return found
end

-- The names on root, hidden until setShown. deps: { position = src/game/adapter's headPosition, valid = its
-- entityValid, place = its place, tileWidth = its tileWidth, npcHidden(name) = whether the player hid that NPC's
-- plates }.
function nameplates.create(root, deps)
  local plates = platepool.create(root)
  -- A src/settings/style look's plates.
  local look = hudparts.DEFAULT_LOOK.plates
  -- Each entry holds entity, name, where its name goes this frame as x and y, nil for one that does not show, and what
  -- plates.draw reads. An NPC's also holds label, the name its plate shows.
  local players = plateroster.new(nameplates.MAX, deps.valid, plates.free)
  local npcs = plateroster.new(nameplates.MAX_NPCS, deps.valid, plates.free)
  local rosters = { player = players, npc = npcs }
  -- The names last read for each relation, and the relation of each of them, by party.key.
  local related, kinds = {}, {}
  -- The players with no plate, by party.key: those on the game's ignore list, and those hidden this session.
  local ignored = {}
  local hiddenPlayers = {}
  local colours = nameplates.COLOURS
  local selfKey = nil
  local showPlayers, showNpcs = false, false
  -- The NPC whose name the target's health bar stands in for, or nil.
  local target = nil
  -- The NPC under the game's target panel, kept once the target is gone, or nil with none in view.
  local aimed = nil

  local n = {}

  -- The name an NPC named name shows: its short name while the look asks for short boss names.
  local function npcLabel(name)
    return look.shortNames and bossnames.short(name) or name
  end

  -- Tracks a player entering view, src/game/adapter's { entity, name, uid }. Returns whether they are newly tracked.
  function n.add(player)
    -- A player who has just logged in reads an empty name until the client loads them.
    if player.name == nil or player.name == "" or player.uid == nil then
      return false
    end
    local new = players.get(player.uid) == nil
    local entry = players.add(player.uid)
    if entry ~= nil then
      -- A player the client adds again comes as a new entity.
      entry.entity, entry.name, entry.key, entry.styled = player.entity, player.name, party.key(player.name), false
    end
    return new and entry ~= nil
  end

  -- Drops the "player" or "npc" with uid. Returns its name, or nil when none has it.
  function n.remove(kind, uid)
    return rosters[kind].remove(uid)
  end

  -- Drops every "player" or "npc" whose entity has gone, for one leaving whose uid did not read. Returns their names.
  function n.prune(kind)
    return rosters[kind].prune()
  end

  -- Whether the "player" or "npc" with uid is tracked by an entity still in the world.
  function n.holds(kind, uid)
    local entry = rosters[kind].get(uid)
    return entry ~= nil and deps.valid(entry.entity)
  end

  -- Tracks an attackable NPC entering view, src/game/adapter's { entity, name, uid, attackable, overlay }.
  function n.addNpc(npc)
    if not npc.attackable or npc.name == nil or npc.uid == nil then
      return
    end
    local entry = npcs.add(npc.uid)
    if entry ~= nil then
      entry.entity, entry.name, entry.overlay, entry.label = npc.entity, npc.name, npc.overlay, npcLabel(npc.name)
      entry.styled, entry.near, entry.dying = false, false, nil
    end
  end

  -- Tracks src/game/adapter's lists of the players and NPCs not held yet and drops the gone. Returns the names of the
  -- players who entered and of those who left.
  function n.sync(seenPlayers, seenNpcs)
    local entered = {}
    for _, player in ipairs(seenPlayers) do
      if n.add(player) then
        entered[#entered + 1] = player.name
      end
    end
    for _, npc in ipairs(seenNpcs) do
      n.addNpc(npc)
    end
    npcs.prune()
    return entered, players.prune()
  end

  local bossName = nil

  -- Sets an NPC's colour tier, and its size as the boss or an add while the boss bar shows, restyling it on a
  -- change.
  local function setTier(entry)
    local tier = entry.name == bossName and "boss" or "enemy"
    local scale = 1
    if bossName ~= nil then
      scale = tier == "boss" and nameplates.BOSS_SCALE or nameplates.ADD_SCALE
    end
    if entry.tier ~= tier or entry.scale ~= scale then
      entry.tier, entry.scale, entry.styled = tier, scale, false
    end
  end

  -- Follows the camera's zoom, restyling every plate once it moves by ZOOM_STEP.
  local function readZoom()
    local tile = deps.tileWidth()
    if tile == nil then
      return
    end
    local wanted = clamp(tile / nameplates.TILE_WIDTH, nameplates.ZOOM.min, nameplates.ZOOM.max)
    if math.abs(wanted - plates.zoom) > plates.zoom * nameplates.ZOOM_STEP then
      plates.zoom = wanted
      restyle(players)
      restyle(npcs)
    end
  end

  -- Runs each server tick with the player's place, or nothing while NPC names are off: follows the window's size and
  -- the camera's zoom, marks the NPCs within ENEMY_RANGE, and counts down the dying ones' ticks.
  function n.tick(selfX, selfZ)
    if showPlayers or showNpcs then
      plates.fit()
      readZoom()
    end
    for _, entry in ipairs(npcs.list) do
      local x, z
      if selfX ~= nil and showNpcs and not deps.npcHidden(entry.name) then
        x, z = deps.place(entry.entity)
      end
      entry.near = x ~= nil and math.max(math.abs(x - selfX), math.abs(z - selfZ)) <= nameplates.ENEMY_RANGE
      if entry.dying ~= nil then
        entry.dying = entry.dying > 1 and entry.dying - 1 or nil
      end
      setTier(entry)
    end
  end

  -- Takes the target's name away while its body falls, or gives it back with dying false. bar is the name on the game's
  -- boss bar, or nil. A boss it names keeps its own, as some bosses heal from 0.
  function n.setDying(dying, bar)
    if aimed ~= nil then
      aimed.dying = dying and not bossnames.onBar(bar, aimed.name) and nameplates.DYING_TICKS or nil
    end
  end

  -- Takes the boss bar's name, or nil with none.
  function n.setBoss(name)
    if name ~= bossName then
      bossName = name
      for _, entry in ipairs(npcs.list) do
        setTier(entry)
      end
    end
  end

  -- Takes src/game/adapter's relationNames and chatColours. A relation missing from names keeps those it had, as the
  -- colours do when they are nil. Lists that read as they did change nothing.
  function n.setRelations(names, chatColours)
    local changed = chatColours ~= nil
    for kind, list in pairs(names) do
      changed = changed or table.concat(list, "\n") ~= table.concat(related[kind] or {}, "\n")
      related[kind] = list
    end
    if not changed then
      return
    end
    colours = chatColours or colours
    kinds = {}
    for i = #nameplates.KINDS, 1, -1 do
      local kind = nameplates.KINDS[i]
      for _, name in ipairs(related[kind] or {}) do
        kinds[party.key(name)] = kind
      end
    end
    restyle(players)
  end

  -- Takes the names on the game's ignore list, who get no plate.
  function n.setIgnored(names)
    ignored = {}
    for _, name in ipairs(names) do
      ignored[party.key(name)] = true
    end
  end

  -- Forgets the names taken from the game's lists.
  function n.forgetLists()
    related, kinds, ignored = {}, {}, {}
    restyle(players)
  end

  -- The name of the "npc" or "player" with uid and whether its plate is hidden, or nil for one with no plate to hide.
  function n.find(kind, uid)
    if uid == nil then
      return nil
    end
    if kind == "npc" then
      local entry = showNpcs and npcs.get(uid)
      if entry then
        return entry.name, deps.npcHidden(entry.name)
      end
      return nil
    end
    local entry = showPlayers and players.get(uid)
    if entry and entry.key ~= selfKey and not ignored[entry.key] then
      return entry.name, hiddenPlayers[entry.key] == true
    end
  end

  -- Hides a player's plate or shows it again. Only memory holds it, as RuneUI saves no player's name.
  function n.togglePlayer(name)
    local key = party.key(name)
    hiddenPlayers[key] = not hiddenPlayers[key] or nil
  end

  -- Takes the player's own name, which gets no plate.
  function n.setSelf(name)
    selfKey = name and party.key(name)
  end

  -- Takes a src/settings/style look's plates.
  function n.setLook(newLook)
    look = newLook
    for _, entry in ipairs(npcs.list) do
      entry.label = npcLabel(entry.name)
    end
    restyle(players)
    restyle(npcs)
  end

  function n.setShown(onPlayers, onNpcs)
    if showPlayers and not onPlayers then
      plates.clear(players.list)
    end
    if showNpcs and not onNpcs then
      plates.clear(npcs.list)
    end
    showPlayers, showNpcs = onPlayers, onNpcs
    plates.hide(not (onPlayers or onNpcs))
  end

  -- Finds where entry's name goes, over its head when wanted.
  local function locate(entry, wanted)
    local x, y
    if wanted then
      x, y = deps.position(entry.entity, entry.overlay)
    end
    entry.x = x and math.floor(x + 0.5)
    entry.y = x and math.floor(y + 0.5) - nameplates.CLEARANCE
  end

  -- Places an NPC that n.frame has not, as it shows no name.
  local function placeUnnamed(entry)
    if entry.x == nil or not showNpcs then
      locate(entry, true)
    end
  end

  -- Finds the target, the NPC called name nearest x, y, the foot of the game's target panel, and leaves out its name.
  -- cover "near" looks only within COVER of the panel, and "none" leaves the name in. Returns where on screen a name
  -- left out would go and, while the target is dying, its ticks left, or nil with none left out. nil for name leaves
  -- none out. Runs on every rendered frame while there is a target, after n.frame.
  function n.standIn(name, x, y, cover)
    target = nil
    if name == nil then
      return nil
    end
    aimed = nearest(npcs.list, name, x, y, cover == "near", placeUnnamed)
    if aimed ~= nil and cover ~= "none" then
      target = aimed
      return target.x, target.y, target.dying
    end
  end

  -- Moves the plates, on every rendered frame. Reads nothing while hidden.
  function n.frame()
    if showPlayers then
      for _, entry in ipairs(players.list) do
        local kind = kinds[entry.key]
        local wanted = entry.key ~= selfKey and not ignored[entry.key] and not hiddenPlayers[entry.key]
        locate(entry, wanted)
        plates.draw(entry, look.player, kind and (colours[kind] or nameplates.COLOURS[kind]) or nil)
      end
    end
    if showNpcs then
      for _, entry in ipairs(npcs.list) do
        local wanted = entry ~= target and entry.dying == nil and (entry.near or entry.tier == "boss")
        locate(entry, wanted and not deps.npcHidden(entry.name))
        plates.draw(entry, look[entry.tier])
      end
    end
  end

  n.destroy = plates.destroy

  return n
end

return nameplates
