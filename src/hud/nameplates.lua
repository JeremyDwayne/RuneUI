-- Nameplates: one src/elements/plate per player in view and per attackable NPC within ENEMY_RANGE tiles, moved on
-- each rendered frame to the point over its head. A boss takes the look's boss colour while the boss bar shows its
-- name. A player takes the colour the game gives a friend or clan mate in chat, or the look's name colour. Plates
-- take no clicks.
local nameplates = {}

local bossnames = require("src/track/bossnames")
local draw = require("src/ui/draw")
local hudparts = require("src/elements/hudparts")
local party = require("src/track/party")
local plateView = require("src/elements/plate")

local set = draw.set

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
-- How far from the target's nameplate, across and up or down, its own name can draw. The two stand at different heights
-- over the target, so the gap between them grows as the camera nears.
nameplates.COVER = { x = 100, y = 160 }
-- The share of that size a boss's name and its adds' names take while the boss bar shows.
nameplates.BOSS_SCALE = 1.25
nameplates.ADD_SCALE = 0.85

-- Entries by uid, in a list for drawing order, each { uid, index, entity, name, x, y, view, styled }, and an NPC's
-- label, the name its plate shows. x and y are where its name goes this frame, nil for one that does not show.
local function roster()
  return { list = {}, byUID = {} }
end

local function addTo(r, uid, max)
  local entry = r.byUID[uid]
  if entry == nil then
    if #r.list >= max then
      return nil
    end
    entry = { uid = uid, index = #r.list + 1 }
    r.list[entry.index] = entry
    r.byUID[uid] = entry
  end
  return entry
end

local function removeFrom(r, uid)
  local entry = uid ~= nil and r.byUID[uid]
  if not entry then
    return nil
  end
  r.byUID[uid] = nil
  local last = table.remove(r.list)
  if last ~= entry then
    r.list[entry.index] = last
    last.index = entry.index
  end
  return entry
end

-- The names on root, hidden until setShown. deps: { position = src/game/adapter's headPosition, valid = its
-- entityValid, place = its place, tileWidth = its tileWidth, npcHidden(name) = whether the player hid that NPC's
-- plates }. A plate is built the first time its player or NPC is on screen and reused once they leave.
function nameplates.create(root, deps)
  local layer = draw.new(ui.Layer, root)
  local width, height
  -- Sizes the layer to root, which follows the game window.
  local function fit()
    width, height = tonumber(root.width) or 4096, tonumber(root.height) or 4096
    draw.size(layer, width, height)
  end
  fit()
  set(layer, "hidden", true)

  local n = {}
  local players = roster()
  local npcs = roster()
  local spare = {}
  -- The relation of each listed name, by party.key.
  local kinds = {}
  -- The players with no plate, by party.key: those on the game's ignore list, and those hidden this session.
  local ignored = {}
  local hiddenPlayers = {}
  local colours = nameplates.COLOURS
  local selfKey = nil
  local showPlayers, showNpcs = false, false
  local look = hudparts.DEFAULT_LOOK.plates
  local zoom = 1
  -- The target's name and where its nameplate stands, or nil with none.
  local covered, coverX, coverY = nil, 0, 0

  local function retire(entry)
    if entry ~= nil and entry.view ~= nil then
      entry.view.hide()
      spare[#spare + 1] = entry.view
      entry.view = nil
    end
    return entry
  end

  local function restyle(r)
    for _, entry in ipairs(r.list) do
      entry.styled = false
    end
  end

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
    local new = players.byUID[player.uid] == nil
    local entry = addTo(players, player.uid, nameplates.MAX)
    if entry ~= nil then
      -- A player the client adds again comes as a new entity.
      entry.entity, entry.name, entry.key, entry.styled = player.entity, player.name, party.key(player.name), false
    end
    return new and entry ~= nil
  end

  -- Drops the player with uid. Returns their name, or nil when none has it.
  function n.remove(uid)
    local entry = retire(removeFrom(players, uid))
    return entry and entry.name
  end

  -- Tracks an attackable NPC entering view, src/game/adapter's { entity, name, uid, attackable, overlay }.
  function n.addNpc(npc)
    if not npc.attackable or npc.name == nil or npc.uid == nil then
      return
    end
    local entry = addTo(npcs, npc.uid, nameplates.MAX_NPCS)
    if entry ~= nil then
      entry.entity, entry.name, entry.overlay, entry.label = npc.entity, npc.name, npc.overlay, npcLabel(npc.name)
      entry.styled, entry.near = false, false
    end
  end

  function n.removeNpc(uid)
    retire(removeFrom(npcs, uid))
  end

  function n.pruneNpcs()
    for i = #npcs.list, 1, -1 do
      local entry = npcs.list[i]
      if not deps.valid(entry.entity) then
        n.removeNpc(entry.uid)
      end
    end
  end

  -- Drops every player whose entity has gone, for one leaving whose uid did not read. Returns their names.
  function n.prune()
    local gone = {}
    for i = #players.list, 1, -1 do
      local entry = players.list[i]
      if not deps.valid(entry.entity) then
        gone[#gone + 1] = n.remove(entry.uid)
      end
    end
    return gone
  end

  -- Whether the "player" or "npc" with uid is tracked by an entity still in the world.
  function n.holds(kind, uid)
    local entry = uid ~= nil and (kind == "npc" and npcs or players).byUID[uid]
    return entry ~= nil and entry ~= false and deps.valid(entry.entity)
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
    n.pruneNpcs()
    return entered, n.prune()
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
    if math.abs(wanted - zoom) > zoom * nameplates.ZOOM_STEP then
      zoom = wanted
      restyle(players)
      restyle(npcs)
    end
  end

  -- Runs each server tick with the player's place, or nothing while NPC names are off: follows the window's size and
  -- the camera's zoom, and marks the NPCs within ENEMY_RANGE.
  function n.tick(selfX, selfZ)
    if showPlayers or showNpcs then
      fit()
      readZoom()
    end
    for _, entry in ipairs(npcs.list) do
      local x, z
      if selfX ~= nil and showNpcs and not deps.npcHidden(entry.name) then
        x, z = deps.place(entry.entity)
      end
      entry.near = x ~= nil and math.max(math.abs(x - selfX), math.abs(z - selfZ)) <= nameplates.ENEMY_RANGE
      setTier(entry)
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

  -- Takes src/game/adapter's relationNames and chatColours.
  function n.setRelations(names, chatColours)
    colours = chatColours or nameplates.COLOURS
    kinds = {}
    for i = #nameplates.KINDS, 1, -1 do
      local kind = nameplates.KINDS[i]
      for _, name in ipairs(names[kind] or {}) do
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

  -- The name of the "npc" or "player" with uid and whether its plate is hidden, or nil for one with no plate to hide.
  function n.find(kind, uid)
    if uid == nil then
      return nil
    end
    if kind == "npc" then
      local entry = showNpcs and npcs.byUID[uid]
      if entry then
        return entry.name, deps.npcHidden(entry.name)
      end
      return nil
    end
    local entry = showPlayers and players.byUID[uid]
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

  function n.setLook(plateLook)
    local relabel = plateLook.shortNames ~= look.shortNames
    look = plateLook
    if relabel then
      for _, entry in ipairs(npcs.list) do
        entry.label = npcLabel(entry.name)
      end
    end
    for _, view in ipairs(spare) do
      view.setLook(look)
    end
    for _, r in ipairs({ players, npcs }) do
      for _, entry in ipairs(r.list) do
        if entry.view ~= nil then
          entry.view.setLook(look)
        end
      end
      restyle(r)
    end
  end

  local function hideAll(r)
    for _, entry in ipairs(r.list) do
      if entry.view ~= nil then
        entry.view.hide()
        entry.styled = false
      end
    end
  end

  function n.setShown(onPlayers, onNpcs)
    if showPlayers and not onPlayers then
      hideAll(players)
    end
    if showNpcs and not onNpcs then
      hideAll(npcs)
    end
    showPlayers, showNpcs = onPlayers, onNpcs
    set(layer, "hidden", not (onPlayers or onNpcs))
  end

  -- Leaves out the target's own name, that of the NPC called name nearest x, y, where its nameplate stands. nil for no
  -- target.
  function n.cover(name, x, y)
    covered, coverX, coverY = name, x, y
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

  -- Drops the place of the name the target's nameplate shows.
  local function leaveOutTarget()
    local reach = nameplates.COVER
    local nearest, least = nil, math.huge
    for _, entry in ipairs(npcs.list) do
      if entry.x ~= nil and entry.name == covered then
        local dx, dy = math.abs(entry.x - coverX), math.abs(entry.y - coverY)
        if dx <= reach.x and dy <= reach.y and dx + dy < least then
          nearest, least = entry, dx + dy
        end
      end
    end
    if nearest ~= nil then
      nearest.x = nil
    end
  end

  -- Shows entry's plate where locate put it while that is on screen, building or reusing one, and hides it otherwise.
  local function drawEntry(entry, rgb)
    local x, y = entry.x, entry.y
    local visible = x ~= nil and x >= 0 and x <= width and y >= 0 and y <= height
    local view = entry.view
    if visible and view == nil then
      view = table.remove(spare)
      if view == nil then
        view = plateView.create(layer)
        view.setLook(look)
      end
      entry.view = view
      entry.styled = false
    end
    if view == nil then
      return
    end
    if not visible then
      view.hide()
      entry.styled = false
      return
    end
    if not entry.styled then
      entry.styled = true
      view.show(entry.label or entry.name, rgb, zoom * (entry.scale or 1))
    end
    view.place(x, y)
  end

  -- Moves the plates, on every rendered frame. Reads nothing while hidden.
  function n.frame()
    if showPlayers then
      for _, entry in ipairs(players.list) do
        local kind = kinds[entry.key]
        local wanted = entry.key ~= selfKey and not ignored[entry.key] and not hiddenPlayers[entry.key]
        locate(entry, wanted)
        drawEntry(entry, kind and (colours[kind] or nameplates.COLOURS[kind]) or nil)
      end
    end
    if showNpcs then
      for _, entry in ipairs(npcs.list) do
        locate(entry, (entry.near or entry.tier == "boss") and not deps.npcHidden(entry.name))
      end
      if covered ~= nil then
        leaveOutTarget()
      end
      for _, entry in ipairs(npcs.list) do
        drawEntry(entry, look[entry.tier])
      end
    end
  end

  function n.destroy()
    layer:Destroy()
  end

  return n
end

return nameplates
