-- The players and NPCs in view: draws the names over their heads through src/hud/nameplates, and tells the party grid
-- which members are in range. Entities come from the client's events, caught up with a read of the whole list every
-- few ticks, and only while a module wants them.
local adapter = require("src/game/adapter")
local nameplates = require("src/hud/nameplates")

local entities = {}

-- Server ticks between reads of the chats' colours, which send no change, and of every friends, clan and chat list,
-- closed ones too: 30 s.
local RELATION_TICKS = 50
-- Server ticks between catching up with the entities in view, since the client's events can miss some on a teleport,
-- and with the ignore list and the open friends, clan and chat lists, which send no change.
local SYNC_TICKS = 5

local NONE = {}

-- root is the layer the names draw on. deps: { saved = src/settings/settings, on and wants = the src/data/modules
-- tables main.lua refills, near(name, inView) = called as a player enters or leaves view, inGroup = a src/track/party
-- tracker's }. Returns { names = the src/hud/nameplates list, tick() run each server tick, show(mapOpen) showing or
-- hiding the names, changeCharacter() forgetting the friends, clan and ignored players of the character who left the
-- game }.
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
    inGroup = deps.inGroup,
    npcHidden = function(name)
      return saved.npcHidden(name)
    end,
  })

  -- A player who has left may no longer give a name, so the one they entered with is used. One who gives no uid
  -- either is found as an entity that has gone.
  local function playerLeft(player)
    local name = names.remove("player", player.uid)
    if name ~= nil then
      near(name, false)
      return
    end
    local gone = names.prune("player")
    for _, left in ipairs(gone) do
      near(left, false)
    end
    if #gone == 0 then
      near(player.name, false)
    end
  end

  local function npcLeft(npc)
    if npc.uid ~= nil then
      names.remove("npc", npc.uid)
    else
      names.prune("npc")
    end
  end

  local function sync()
    local players = wants.players and adapter.nearbyPlayers(names.holds) or NONE
    local npcs = wants.npcs and adapter.nearbyNpcs(names.holds) or NONE
    local entered, left = names.sync(players, npcs)
    for _, name in ipairs(entered) do
      near(name, true)
    end
    for _, name in ipairs(left) do
      near(name, false)
    end
  end

  sync()
  Event.PlayerEntityAdded.Subscribe("party", function(e)
    local player = wants.players and adapter.entityPlayer(e)
    if player and names.add(player) then
      near(player.name, true)
    end
  end)
  Event.PlayerEntityRemoved.Subscribe("party", function(e)
    playerLeft(adapter.entityPlayer(e))
  end)
  Event.NPCEntityAdded.Subscribe("nameplates", function(e)
    if wants.npcs then
      names.addNpc(adapter.entityNpc(e))
    end
  end)
  Event.NPCEntityRemoved.Subscribe("nameplates", function(e)
    npcLeft(adapter.entityNpc(e))
  end)

  local s = { names = names }

  function s.tick()
    local named = on.nameplates
    -- Turning the names on reads the lists on the next tick.
    relationTicks = named and relationTicks + 1 or RELATION_TICKS
    syncTicks = syncTicks + 1
    local all, syncs = relationTicks > RELATION_TICKS, syncTicks > SYNC_TICKS
    relationTicks, syncTicks = all and 0 or relationTicks, syncs and 0 or syncTicks
    if syncs then
      sync()
    end
    if named then
      -- Each tick looks for a list that has opened, as the player can close it again before the next sync.
      names.setRelations(adapter.relationNames(syncs, all), all and adapter.chatColours() or nil)
      local ignored = syncs and adapter.ignoredNames()
      if ignored then
        names.setIgnored(ignored)
      end
    end
    inPvp = (named or on.enemyNames) and adapter.playerVar("WILDY_PVP_OPTED_IN") == 1
    if on.enemyNames then
      names.setBoss(adapter.bossName())
    end
    if named or on.enemyNames then
      names.tick(adapter.selfPlace())
    else
      names.tick(nil)
    end
  end

  function s.changeCharacter()
    names.forgetLists()
    relationTicks = RELATION_TICKS
  end

  function s.show(mapOpen)
    local plates = not mapOpen and not inPvp
    names.setShown(on.nameplates and plates, on.enemyNames and plates)
  end

  return s
end

return entities
