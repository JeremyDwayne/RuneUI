-- The minimap button: RuneUI's icon on a round gold rimmed backing, both images of the plugin's own, and a
-- lettered gold edged tile for either the client will not draw. A click opens the options. It rides the minimap's
-- border, at a spot the player drags it to, and follows the minimap as it moves. Dropped away from the border it
-- stays where it was put. main.lua adds the ribbon's switches to the game's right click menu over it, one of
-- which hides it.
local draw = require("src/draw")
local grab = require("src/grab")

local minimapicon = {}

local set = draw.set

minimapicon.SIZE = 32
-- The icon's side inside the round backing.
local ICON = 20
-- A dropped button within this many pixels of the minimap's border locks to it.
minimapicon.SNAP = 18
-- A minimapSpot of this is once round the border.
minimapicon.ROUND = 1000
-- Pixels the cursor travels before a press counts as a drag and not a click.
local DRAG_START = 3
local SIZE = minimapicon.SIZE
local TILE = 0x111417
local GOLD = 0xffd24a

-- The point t of the way round box's border, { x, y, w, h }, clockwise from its top left corner.
function minimapicon.point(box, t)
  local d = (t % 1) * 2 * (box.w + box.h)
  if d < box.w then
    return box.x + d, box.y
  end
  d = d - box.w
  if d < box.h then
    return box.x + box.w, box.y + d
  end
  d = d - box.h
  if d < box.w then
    return box.x + box.w - d, box.y + box.h
  end
  return box.x, box.y + box.h - (d - box.w)
end

-- How far round box's border the point nearest x, y sits, as point takes it, and how far that point is from x, y.
function minimapicon.nearest(box, x, y)
  local right, bottom = box.x + box.w, box.y + box.h
  local px = math.max(box.x, math.min(right, x))
  local py = math.max(box.y, math.min(bottom, y))
  -- A point inside the box goes to its nearest edge. One outside already sits on an edge, at no distance.
  local least = math.min(py - box.y, right - px, bottom - py, px - box.x)
  local d
  if least == py - box.y then
    py = box.y
    d = px - box.x
  elseif least == right - px then
    px = right
    d = box.w + py - box.y
  elseif least == bottom - py then
    py = bottom
    d = box.w + box.h + right - px
  else
    px = box.x
    d = 2 * box.w + box.h + bottom - py
  end
  return d / (2 * (box.w + box.h)), math.sqrt((x - px) ^ 2 + (y - py) ^ 2)
end

local function setSprite(c, image)
  c.sprite = image
end

-- A button on root. deps: { image = the plugin's icon resource, or nil for a letter, ring = the resource of the
-- round backing, or nil for a gold edged tile, open = function run
-- by a click, box = function returning the minimap's { x, y, w, h } as a drag begins, or nil, moved =
-- function(lock, spot, x, y) saving where a drag left the button, menuOpen = function saying whether the game's
-- right click menu is open, since a right click presses the button too and its press is then let go }. Returns
-- { layer, hovered, update, follow, cancel, destroy }: update(settings, box) shows the button for the
-- appearance's minimapButton, minimapLock, minimapSpot, minimapX and minimapY, on the border of box while locked
-- and hidden while locked with no box; hovered is whether the mouse is on it; follow runs every frame to move a
-- held button and returns before reading the mouse unless one is held; cancel puts a held button back, for Esc,
-- and returns whether one was held.
function minimapicon.create(root, deps)
  local layer = draw.new(ui.Layer, root)
  draw.size(layer, SIZE, SIZE)
  -- The backing: the round image, or a gold edged tile when there is none or the client refuses it as a sprite.
  local handle = draw.hitArea(draw.rect(layer, GOLD, 0, 0, SIZE, SIZE))
  local face = draw.rect(layer, TILE, 1, 1, SIZE - 2, SIZE - 2)
  if deps.ring ~= nil then
    local backing = draw.new(ui.Sprite, layer)
    draw.size(backing, SIZE, SIZE)
    if pcall(setSprite, backing, deps.ring) then
      set(handle, "alpha", 0)
      set(face, "hidden", true)
    else
      set(backing, "hidden", true)
    end
  end
  local letter = draw.text(layer, draw.FONTS.seconds, ui.AlignMode.CENTRE, 0, 0, SIZE, SIZE)
  set(letter, "content", "R")
  set(letter, "rgb", GOLD)
  if deps.image ~= nil then
    local inset = (SIZE - ICON) // 2
    local sprite = draw.new(ui.Sprite, layer)
    draw.pos(sprite, inset, inset)
    draw.size(sprite, ICON, ICON)
    -- The client may refuse a resource as a sprite, which leaves the letter showing.
    if pcall(setSprite, sprite, deps.image) then
      set(letter, "hidden", true)
    else
      set(sprite, "hidden", true)
    end
  end
  set(layer, "hidden", true)

  local icon = { layer = layer, hovered = false }
  local settings = nil
  local box = nil
  -- Where the button sits, and a press on it: { x, y } as it began, whether it has become a drag, and { lock,
  -- spot, toX, toY } as the drag stands.
  local x, y = 0, 0
  local drag = nil
  local hold

  -- The button's top left for a spot on box's border.
  local function onBorder(spot)
    local px, py = minimapicon.point(box, spot / minimapicon.ROUND)
    return math.floor(px - SIZE / 2 + 0.5), math.floor(py - SIZE / 2 + 0.5)
  end

  local function place()
    local shown = settings ~= nil and settings.minimapButton and (box ~= nil or not settings.minimapLock)
    set(layer, "hidden", not shown)
    if not shown then
      icon.hovered = false
      hold.drop()
      return
    end
    if settings.minimapLock then
      x, y = onBorder(settings.minimapSpot)
    else
      -- A free button stays inside the window, which may be smaller than when it was dropped.
      local screenW, screenH = tonumber(root.width), tonumber(root.height)
      x, y = settings.minimapX, settings.minimapY
      if screenW ~= nil and screenH ~= nil then
        x = math.max(0, math.min(screenW - SIZE, x))
        y = math.max(0, math.min(screenH - SIZE, y))
      end
    end
    draw.pos(layer, x, y)
  end

  hold = grab.over(handle, draw.rect(root, 0, 0, 0, SIZE, SIZE), SIZE, SIZE, {
    hover = function(over)
      icon.hovered = over
    end,
    press = function()
      drag = { x = x, y = y, dragging = false }
      box = deps.box() or box
    end,
    move = function(dx, dy)
      if not drag.dragging and math.abs(dx) + math.abs(dy) < DRAG_START then
        return
      end
      drag.dragging = true
      local toX = math.floor(drag.x + dx + 0.5)
      local toY = math.floor(drag.y + dy + 0.5)
      drag.lock = false
      if box ~= nil then
        local t, distance = minimapicon.nearest(box, toX + SIZE / 2, toY + SIZE / 2)
        if distance <= minimapicon.SNAP then
          drag.lock = true
          drag.spot = math.floor(t * minimapicon.ROUND + 0.5) % minimapicon.ROUND
          toX, toY = onBorder(drag.spot)
        end
      end
      drag.toX, drag.toY = toX, toY
      draw.pos(layer, toX, toY)
    end,
    release = function()
      local d = drag
      drag = nil
      if d.dragging then
        deps.moved(d.lock, d.spot, d.toX, d.toY)
      elseif not deps.menuOpen() then
        deps.open()
      end
    end,
    cancel = function()
      drag = nil
      place()
    end,
    lost = deps.menuOpen,
  })

  function icon.update(newSettings, newBox)
    settings = newSettings
    box = newBox
    if drag == nil then
      place()
    end
  end

  icon.follow = hold.follow
  icon.cancel = hold.cancel

  function icon.destroy()
    hold.destroy()
    layer:Destroy()
  end

  return icon
end

return minimapicon
