-- Nameplates: one src/plate per player in view and per attackable NPC within ENEMY_RANGE tiles, moved on each
-- rendered frame to the point over its head, in the look's name colour. A player's name takes the colour the
-- player gave a chat in the game's settings when the game's own lists show them as a friend, in the player's
-- clan chat, in their friends chat or a guest in their clan chat. Plates take no clicks.
local nameplates = {}

local draw = require("src/draw")
local hudparts = require("src/hudparts")
local party = require("src/party")
local plateView = require("src/plate")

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

-- Entries by uid, in a list for drawing order, each { uid, index, entity, name, view, styled }.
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

-- Degrees between the way an NPC at place faces and the way to the player at self. An NPC faces the bearing to
-- the player plus 180.
local function facingOff(place, self)
  local bearing = math.deg(math.atan(self.x - place.x, self.z - place.z))
  local off = math.abs((place.facing - bearing - 180) % 360)
  return math.min(off, 360 - off)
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

-- The names on root, hidden until setShown. deps: { position = src/adapter's headPosition, valid = its
-- entityValid, place = its place }. Returns { add(player), remove(uid), addNpc(npc), removeNpc(uid), prune(),
-- tick(self), setMembers(cells), setTarget(target), setBoss(boss), setRelations(names, colours), setSelf(name),
-- setLook(plates), setShown(players, npcs), frame(), destroy() }:
-- - add takes src/adapter's { entity, name, uid } as a player enters view, and remove drops the player with that
--   uid as they leave, returning their name, or nil when it holds none.
-- - addNpc takes src/adapter's { entity, name, uid, attackable } as an NPC enters view, keeping attackable ones,
--   and removeNpc drops the NPC with that uid.
-- - prune drops every player and NPC whose entity has gone and returns the players' names, for one leaving whose
--   uid did not read.
-- - tick takes the player's src/adapter place each server tick and marks the NPCs within ENEMY_RANGE of it.
-- - setMembers takes the party model's cells each server tick, and gives each member in view a bar from their
--   fill and current lifepoints, or none while their lifepoints are unknown.
-- - setTarget takes the target's { uid, name, fill, text }, or nil without one, after tick, and setBoss the boss
--   bar's { name, fill, text } or nil: fill from 0 to 1 and text its lifepoints. The target and every NPC with
--   the boss's name get a bar, the boss's first, and are named wherever they stand in view.
-- - setRelations takes src/adapter's relationNames and chatColours, setSelf the player's own name, which gets no
--   plate, and setLook a src/style look's plates.
-- - frame runs on every rendered frame, reading nothing while hidden.
-- A plate is built the first time its player or NPC is on screen and reused once they leave.
function nameplates.create(root, deps)
  local layer = draw.new(ui.Layer, root)
  local width, height = tonumber(root.width) or 4096, tonumber(root.height) or 4096
  draw.size(layer, width, height)
  set(layer, "hidden", true)

  local n = {}
  local players = roster()
  local npcs = roster()
  local spare = {}
  -- The relation of each listed name, by party.key.
  local kinds = {}
  local colours = nameplates.COLOURS
  local selfKey = nil
  local showPlayers, showNpcs = false, false
  -- The target's and the boss bar's { name, fill, text }, the target's with its entity uid, or nil without one.
  local targets = {}
  local look = hudparts.DEFAULT_LOOK.plates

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

  function n.add(player)
    if player.name == nil or player.uid == nil then
      return
    end
    local entry = addTo(players, player.uid, nameplates.MAX)
    if entry ~= nil then
      -- A player the client adds again comes as a new entity.
      entry.entity, entry.name, entry.key, entry.styled = player.entity, player.name, party.key(player.name), false
    end
  end

  function n.remove(uid)
    local entry = retire(removeFrom(players, uid))
    return entry and entry.name
  end

  function n.addNpc(npc)
    if not npc.attackable or npc.name == nil or npc.uid == nil then
      return
    end
    local entry = addTo(npcs, npc.uid, nameplates.MAX_NPCS)
    if entry ~= nil then
      entry.entity, entry.name, entry.styled, entry.near = npc.entity, npc.name, false, false
    end
  end

  function n.removeNpc(uid)
    retire(removeFrom(npcs, uid))
  end

  function n.prune()
    for i = #npcs.list, 1, -1 do
      local entry = npcs.list[i]
      if not deps.valid(entry.entity) then
        n.removeNpc(entry.uid)
      end
    end
    local gone = {}
    for i = #players.list, 1, -1 do
      local entry = players.list[i]
      if not deps.valid(entry.entity) then
        gone[#gone + 1] = n.remove(entry.uid)
      end
    end
    return gone
  end

  function n.tick(self)
    for _, entry in ipairs(npcs.list) do
      local place = self ~= nil and showNpcs and deps.place(entry.entity) or nil
      entry.near = false
      if place ~= nil then
        entry.distance = math.max(math.abs(place.tileX - self.tileX), math.abs(place.tileZ - self.tileZ))
        entry.facingOff = facingOff(place, self)
        entry.near = entry.distance <= nameplates.ENEMY_RANGE
      end
    end
  end

  -- Gives entry a bar of fill with text, or takes it off for a nil fill, restyling it on a change.
  local function setHealth(entry, fill, text)
    if entry.fill ~= fill or entry.text ~= text then
      entry.fill, entry.text, entry.styled = fill, text, false
    end
  end

  -- The tracked NPC the target reads name: the one with its uid, else of those with its name, the one facing
  -- the player most closely, then the nearest.
  local function findTarget(target)
    local found = target.uid ~= nil and npcs.byUID[target.uid] or nil
    if found ~= nil then
      return found
    end
    for _, entry in ipairs(npcs.list) do
      if entry.name == target.name and entry.facingOff ~= nil then
        local better = found == nil
          or entry.facingOff < found.facingOff
          or (entry.facingOff == found.facingOff and entry.distance < found.distance)
        if better then
          found = entry
        end
      end
    end
    return found
  end

  -- Each NPC's bar: the boss bar's on every NPC with the boss's name, else the target's on the target.
  local function applyHealth()
    local target = targets.target and findTarget(targets.target)
    local boss = targets.boss
    for _, entry in ipairs(npcs.list) do
      if boss ~= nil and entry.name == boss.name then
        setHealth(entry, boss.fill, boss.text)
      elseif entry == target then
        setHealth(entry, targets.target.fill, targets.target.text)
      else
        setHealth(entry, nil, nil)
      end
    end
  end

  function n.setMembers(cells)
    local byKey = {}
    for _, cell in ipairs(cells) do
      byKey[party.key(cell.name)] = cell
    end
    for _, entry in ipairs(players.list) do
      local cell = byKey[entry.key]
      local current = cell and cell.lifepoints and cell.lifepoints:match("^(.-) /")
      setHealth(entry, cell and cell.fill, current)
    end
  end

  function n.setTarget(target)
    targets.target = target
    applyHealth()
  end

  function n.setBoss(boss)
    targets.boss = boss
    applyHealth()
  end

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

  function n.setSelf(name)
    selfKey = name and party.key(name)
  end

  function n.setLook(plateLook)
    look = plateLook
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

  -- Shows entry's plate at its head when wanted and on screen, building or reusing one, and hides it otherwise.
  local function drawEntry(entry, wanted, rgb)
    local x, y
    if wanted then
      x, y = deps.position(entry.entity)
    end
    if x ~= nil then
      x, y = math.floor(x + 0.5), math.floor(y + 0.5)
    end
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
      view.show(entry.name, rgb, entry.fill, entry.text)
    end
    view.place(x, y)
  end

  function n.frame()
    if showPlayers then
      for _, entry in ipairs(players.list) do
        local kind = kinds[entry.key]
        drawEntry(entry, entry.key ~= selfKey, kind and (colours[kind] or nameplates.COLOURS[kind]) or nil)
      end
    end
    if showNpcs then
      for _, entry in ipairs(npcs.list) do
        drawEntry(entry, entry.near or entry.fill ~= nil, nil)
      end
    end
  end

  function n.destroy()
    layer:Destroy()
  end

  return n
end

return nameplates
