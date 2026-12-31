-- A window drawn with the game's own window frame, in the skin the player gives the game's windows: a title bar that
-- drags the window, a close X, a content layer and, for one the player can resize, src/ui/cornergrips. The options
-- window is one, and so are the dialogs popupwindow.dialog and popupwindow.confirm build.
local controls = require("src/ui/controls")
local cornergrips = require("src/ui/cornergrips")
local draw = require("src/ui/draw")
local grab = require("src/ui/grab")
local id = require("src/data/gameids")
local popup = require("src/ui/popup")
local style = require("src/settings/style")
local windowpalette = require("src/settings/windowpalette")

local popupwindow = {}

-- The frame's border and title bar, which the content layer sits inside.
popupwindow.BORDER = 8
popupwindow.TITLE_H = 32
local BORDER = popupwindow.BORDER
local TITLE_H = popupwindow.TITLE_H
-- The frame sprites' sizes: the bottom corners, and the title bar's pieces from the left and the right.
local CORNER = 16
local TITLE_CORNER_W = 28
local TITLE_PIECE_W = 64
-- The close X's left edge from the window's right, and its top.
local CLOSE_RIGHT = 28
local CLOSE_Y = 6
-- What the frame sprites draw: the box round the X, the face of the title bar, the edge under that, and how far in from
-- the window's sides and bottom the edge round it starts.
local BOX = 19
local FACE_Y, FACE_H = 5, 22
local TITLE_EDGE, SIDE_IN, BOTTOM_IN = 28, 2, 2
-- The space left of the X.
local ASIDE_GAP = 8
local TITLE_FONT = id.Font.CINZEL_13PT_BOLD

-- A frame sprite at x, y on parent, which stops clicks reaching the game world.
local function piece(parent, name, x, y, w, h, tiling, flipped)
  local c = draw.hitArea(draw.new(ui.Sprite, parent))
  draw.pos(c, x, y)
  draw.size(c, w, h)
  draw.set(c, "sprite", id.Sprite[name])
  if tiling then
    draw.tile(c)
  end
  if flipped then
    draw.set(c, "isFlippedHorizontally", true)
  end
  return c
end

-- The outline in rgb of the box at x, y on root, w by h, drawn inside it.
local function box(root, rgb, x, y, w, h)
  draw.rect(root, rgb, x, y, w, 1)
  draw.rect(root, rgb, x, y + h - 1, w, 1)
  draw.rect(root, rgb, x, y + 1, 1, h - 2)
  draw.rect(root, rgb, x + w - 1, y + 1, 1, h - 2)
end

-- Draws the frame of a w by h window on root, with the player's skin over it as src/ui/windowtrim draws it over the
-- game's own windows, and over the title bar's face and the box round the X too. Without a skin that shows nothing.
local function frame(root, w, h)
  local W = draw.WINDOW
  local innerW, bodyH = w - 2 * BORDER, h - TITLE_H - BORDER
  local back = piece(root, "RS3_MODAL_WINDOW_CONTENT_TILE", BORDER, TITLE_H, innerW, bodyH, true)
  draw.set(back, "rgb", W.backTint)
  local function edge(...)
    draw.set(piece(root, ...), "rgb", W.frameTint)
  end
  local sideH = h - TITLE_H - CORNER
  edge("RS3_MODAL_WINDOW_1_SIDE_TILE", 0, TITLE_H, BORDER, sideH)
  edge("RS3_MODAL_WINDOW_1_SIDE_TILE", w - BORDER, TITLE_H, BORDER, sideH, false, true)
  edge("RS3_MODAL_WINDOW_1_BOTTOM_TILE", CORNER, h - BORDER, w - 2 * CORNER, BORDER, true)
  edge("RS3_MODAL_WINDOW_1_BOTTOM_CORNER", 0, h - CORNER, CORNER, CORNER)
  edge("RS3_MODAL_WINDOW_1_BOTTOM_CORNER", w - CORNER, h - CORNER, CORNER, CORNER, false, true)
  local left = TITLE_CORNER_W + TITLE_PIECE_W
  local right = 2 * TITLE_PIECE_W
  edge("RS3_MODAL_WINDOW_1_TITLE_TILE", TITLE_CORNER_W, 0, TITLE_PIECE_W, TITLE_H)
  edge("RS3_MODAL_WINDOW_1_TITLE_END", left, 0, w - left - right, TITLE_H, true)
  edge("RS3_MODAL_WINDOW_1_TOP_TILE", w - right, 0, TITLE_PIECE_W, TITLE_H)
  edge("RS3_MODAL_WINDOW_1_TITLE_CORNER", 0, 0, TITLE_CORNER_W, TITLE_H)
  edge("RS3_MODAL_WINDOW_1_CLOSE_CORNER", w - TITLE_PIECE_W, 0, TITLE_PIECE_W, TITLE_H)

  draw.rect(root, W.wash, BORDER, FACE_Y, innerW, FACE_H)
  draw.rect(root, W.wash, BORDER, TITLE_H, innerW, bodyH)
  for i, l in ipairs(style.WINDOW_LINES) do
    local rgb, x = W[windowpalette.TRIM[i]], SIDE_IN + l.at
    box(root, rgb, x, l.at, w - 2 * x, h - BOTTOM_IN - 2 * l.at)
    draw.rect(root, rgb, x, TITLE_EDGE + l.at, w - 2 * x, 1)
    if i == #style.WINDOW_LINES then
      box(root, rgb, w - CLOSE_RIGHT, CLOSE_Y + 1, BOX, BOX)
    end
  end
end

-- Builds a w by h window reading title on parent, a layer that spans the game window. onClose runs as the X or close
-- closes it, before it is destroyed. options, optional:
--
-- position     where its top left goes, { x, y } in pixels, in place of the middle
-- scale        what it draws at, 1 being 100%, whatever parent draws at
-- aside        the width of what its title bar holds left of the X, built on aside of what this returns
-- resize       { snap(w, h), done(size, at) }, for one its bottom corners resize: snap gives the size it can be nearest
--              to w by h, { w, h, label }, label being the words for it, and done runs as a corner is let go at another
--              size, with that and where its top left goes, in pixels, for the owner to build it anew
--
-- Returns the functions below with root, the window's layer, content, the layer inside the frame, and aside.
function popupwindow.create(parent, title, w, h, onClose, options)
  options = options or {}
  -- What holds the window and its title's grab area.
  local over = draw.span(parent)
  draw.scale(over, options.scale or 1)
  -- The game window's size, which this one never leaves unless it is larger.
  local function bounds()
    local screenW, screenH = draw.window(over)
    return screenW or w, screenH or h
  end
  local pw, ph = bounds()
  local root = draw.new(ui.Layer, over)
  draw.size(root, w, h)
  frame(root, w, h)
  local label = draw.windowText(root, TITLE_FONT, ui.AlignMode.CENTRE, 0, 0, w, TITLE_H)
  draw.set(label, "isShadowed", false)
  draw.set(label, "content", title)
  local content = draw.new(ui.Layer, root)
  draw.pos(content, BORDER, TITLE_H)
  draw.size(content, w - 2 * BORDER, h - TITLE_H - BORDER)

  -- Where the title bar's part that drags the window ends.
  local titleW = w - CLOSE_RIGHT - ASIDE_GAP - (options.aside or 0)
  local aside = nil
  if options.aside ~= nil then
    aside = draw.new(ui.Layer, root)
    draw.pos(aside, titleW, 0)
    draw.size(aside, options.aside, TITLE_H)
  end

  -- The title's grab area sits over that part.
  local area = draw.hitArea(draw.rect(over, 0, 0, 0, 0, 0))
  draw.set(area, "alpha", 0)
  -- Where the window's top left is, and where it was as a drag began.
  local x, y, from
  local hold
  local grips = options.resize and cornergrips.create(over, root, w, h, bounds, options.resize)

  local function moveTo(to)
    x, y = popup.place(to, w, h, pw, ph)
    draw.pos(root, x, y)
    hold.rest(x, y, titleW, TITLE_H)
    if grips then
      grips.rest(x, y)
    end
  end

  hold = grab.hold(area, {
    press = function()
      from = { x = x, y = y }
      pw, ph = bounds()
    end,
    move = function(dx, dy)
      moveTo({ x = draw.trim(over, from.x + dx), y = draw.trim(over, from.y + dy) })
    end,
    release = function() end,
    cancel = function()
      moveTo(from)
    end,
  })
  local at = options.position
  if at ~= nil then
    moveTo({ x = draw.px(over, at.x), y = draw.px(over, at.y) })
  else
    moveTo({ x = math.max(0, pw - w) // 2, y = math.max(0, ph - h) // 2 })
  end

  draw.onResize(over, function()
    pw, ph = bounds()
    moveTo({ x = x, y = y })
  end)

  local win = { root = root, content = content, aside = aside }

  -- Where the window's top left is in pixels, for opening it there again.
  function win.position()
    return { x = draw.pixels(over, x), y = draw.pixels(over, y) }
  end

  function win.raise()
    over:MoveToFront()
  end

  -- Frees the window without running onClose.
  function win.destroy()
    hold.cancel()
    if grips then
      grips.cancel()
    end
    draw.destroy(over)
  end

  function win.close()
    onClose()
    win.destroy()
  end

  controls.closeButton(root, w - CLOSE_RIGHT, CLOSE_Y, win.close)
  return win
end

local CONFIRM_W = 380
local CONFIRM_H = 170
local BUTTON_H = 28
local PAD = 12

-- The width of a dialog button reading label.
local function buttonW(label)
  return #label * 8 + 32
end

-- A w by h dialog reading title, centred on parent over a clear layer that stops clicks reaching anything behind
-- it, with options.body in the top bodyH of its content, aligned across by align, for the caller to add buttons to.
-- options.scale is as create takes it, and the X runs options.onCancel. Returns the window, its content's width and
-- height, and a destroy() that frees both and runs nothing.
function popupwindow.dialog(parent, options, w, h, bodyH, align)
  local blocker = draw.hitArea(draw.rect(parent, 0, 0, 0, 0, 0))
  blocker:SetSize(0, 0, 1, 1)
  draw.set(blocker, "alpha", 0)
  local win = popupwindow.create(parent, options.title, w, h, function()
    draw.destroy(blocker)
    options.onCancel()
  end, { scale = options.scale })
  local innerW = w - 2 * BORDER
  local body = draw.windowText(win.content, draw.FONTS.body, align, PAD, 0, innerW - 2 * PAD, bodyH)
  draw.set(body, "content", options.body)
  local function destroy()
    draw.destroy(blocker)
    win.destroy()
  end
  return win, innerW, h - TITLE_H - BORDER, destroy
end

-- A confirm dialog centred on parent over a clear layer that stops clicks reaching anything behind it. options:
-- { title, body, confirmLabel, cancelLabel, scale, onConfirm, onCancel }. The confirm button runs onConfirm, and the
-- cancel button or the X runs onCancel. Returns { destroy }, which frees the dialog and runs neither.
function popupwindow.confirm(parent, options)
  local buttonY = CONFIRM_H - TITLE_H - BORDER - PAD - BUTTON_H
  local win, w, _, destroy = popupwindow.dialog(parent, options, CONFIRM_W, CONFIRM_H, buttonY, ui.AlignMode.CENTRE)
  local confirmW = buttonW(options.confirmLabel)
  local cancelW = buttonW(options.cancelLabel)
  local confirmX = w - PAD - confirmW
  controls.gameButton(win.content, options.confirmLabel, confirmX, buttonY, confirmW, BUTTON_H, function()
    destroy()
    options.onConfirm()
  end)
  controls.gameButton(win.content, options.cancelLabel, confirmX - PAD - cancelW, buttonY, cancelW, BUTTON_H, win.close)
  return { destroy = destroy }
end

return popupwindow
