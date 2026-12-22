-- The players and NPCs in view: draws the names over their heads through src/hud/nameplates, and tells the party grid
-- which members are in range. Entities come from the client's events, caught up with a read of the whole list every
-- few ticks, and only while a module wants them.
local adapter = require("src/game/adapter")
local nameplates = require("src/hud/nameplates")

local entities = {}

-- Server ticks between reads of the friends, clan and chat lists, which send no change: 30 s.
local RELATION_TICKS = 50
-- Server ticks between catching up with the entities in view, since the client's events can miss some on a teleport,
-- and with the ignore list, which sends no change.
local SYNC_TICKS = 5

local NONE = {}

-- root is the layer the names draw on. deps: { saved = src/settings/settings, on and wants = the src/data/modules
-- tables main.lua refills, near(name, inView) = called as a player enters or leaves view }. Returns { names = the
-- src/hud/nameplates list, tick() run each server tick, show(mapOpen) showing or hiding the names }.
function entities.create(root, deps)
  local saved, on, wants, near = deps.saved, deps.on, deps.wants, deps.near
  local relationTicks = RELATION_TICKS
  local syncTicks = SYNC_TICKS
  -- Whether the player has opted into Wilderness PvP, where names stay off.
  local inPvp = false

  local names = nameplates.create(root, {
    position = adapter.headPosition,
    valid = adapter.entityValid,
    place = adapter.place,
    tileWidth = adapter.tileWidth,
    npcHidden = function(name)
      return saved.npcHidden(name)
    end,
  })

  local function playerEntered(player)
    if names.add(player) then
      near(player.name, true)
    end
  end

  -- A player who has left may no longer give a name, so the one they entered with is used. One who gives no uid
  -- either is found as an entity that has gone.
  local function playerLeft(player)
    local name = names.remove(player.uid)
    if name ~= nil then
      near(name, false)
      return
    end
    local gone = names.prune()
    for _, left in ipairs(gone) do
      near(left, false)
    end
    if #gone == 0 then
      near(player.name, false)
    end
  end

  local function npcLeft(npc)
    if npc.uid ~= nil then
      names.removeNpc(npc.uid)
    else
      names.pruneNpcs()
    end
  end

  local function holdsPlayer(uid)
    return names.holds("player", uid)
  end

  local function holdsNpc(uid)
    return names.holds("npc", uid)
  end

  local function sync()
    local players = wants.players and adapter.nearbyPlayers(holdsPlayer) or NONE
    local npcs = saved.appearance().enemyNames and adapter.nearbyNpcs(holdsNpc) or NONE
    local entered, left = names.sync(players, npcs)
    for _, name in ipairs(entered) do
      near(name, true)
    end
    for _, name in ipairs(left) do
      near(name, false)
    end
  end

  if wants.players then
    for _, player in ipairs(adapter.nearbyPlayers()) do
      playerEntered(player)
    end
  end
  if on.enemyNames then
    for _, npc in ipairs(adapter.nearbyNpcs()) do
      names.addNpc(npc)
    end
  end
  Event.PlayerEntityAdded.Subscribe("party", function(e)
    if wants.players then
      playerEntered(adapter.entityPlayer(e))
    end
  end)
  Event.PlayerEntityRemoved.Subscribe("party", function(e)
    playerLeft(adapter.entityPlayer(e))
  end)
  Event.NPCEntityAdded.Subscribe("nameplates", function(e)
    if on.enemyNames then
      names.addNpc(adapter.entityNpc(e))
    end
  end)
  Event.NPCEntityRemoved.Subscribe("nameplates", function(e)
    npcLeft(adapter.entityNpc(e))
  end)

  local s = { names = names }

  function s.tick()
    local appearance = saved.appearance()
    local named = appearance.nameplates
    -- Turning the names on reads the lists on the next tick.
    relationTicks = named and relationTicks + 1 or RELATION_TICKS
    if relationTicks > RELATION_TICKS then
      relationTicks = 0
      names.setRelations(adapter.relationNames(), adapter.chatColours())
    end
    syncTicks = syncTicks + 1
    if syncTicks > SYNC_TICKS then
      syncTicks = 0
      sync()
      local ignored = named and adapter.ignoredNames()
      if ignored then
        names.setIgnored(ignored)
      end
    end
    inPvp = (named or appearance.enemyNames) and adapter.playerVar("WILDY_PVP_OPTED_IN") == 1
    if appearance.enemyNames then
      names.setBoss(adapter.bossName())
      names.tick(adapter.selfPlace())
    else
      names.tick(nil)
    end
  end

  function s.show(mapOpen)
    local appearance = saved.appearance()
    local plates = not mapOpen and not inPvp
    names.setShown(appearance.nameplates and plates, appearance.enemyNames and plates)
  end

  return s
end

return entities
