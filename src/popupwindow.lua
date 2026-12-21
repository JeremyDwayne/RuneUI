-- A window drawn with the game's own window frame: a title bar that drags the window, a close X and a content
-- layer. The options window is one, and so are the dialogs popupwindow.confirm and popupwindow.choose build.
local controls = require("src/controls")
local draw = require("src/draw")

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
local TITLE_FONT = id.Font.CINZEL_13PT_BOLD

-- A frame sprite at x, y on parent, which stops clicks reaching the game world.
local function piece(parent, name, x, y, w, h, tiling, flipped)
  local c = draw.hitArea(draw.new(ui.Sprite, parent))
  draw.pos(c, x, y)
  draw.size(c, w, h)
  draw.set(c, "sprite", id.Sprite[name])
  if tiling then
    draw.set(c, "isTiling", true)
  end
  if flipped then
    draw.set(c, "isFlippedHorizontally", true)
  end
  return c
end

-- Draws the frame of a w by h window on root.
local function frame(root, w, h)
  local sideH = h - TITLE_H - CORNER
  piece(root, "RS3_MODAL_WINDOW_CONTENT_TILE", BORDER, TITLE_H, w - 2 * BORDER, h - TITLE_H - BORDER, true)
  piece(root, "RS3_MODAL_WINDOW_1_SIDE_TILE", 0, TITLE_H, BORDER, sideH)
  piece(root, "RS3_MODAL_WINDOW_1_SIDE_TILE", w - BORDER, TITLE_H, BORDER, sideH, false, true)
  piece(root, "RS3_MODAL_WINDOW_1_BOTTOM_TILE", CORNER, h - BORDER, w - 2 * CORNER, BORDER, true)
  piece(root, "RS3_MODAL_WINDOW_1_BOTTOM_CORNER", 0, h - CORNER, CORNER, CORNER)
  piece(root, "RS3_MODAL_WINDOW_1_BOTTOM_CORNER", w - CORNER, h - CORNER, CORNER, CORNER, false, true)
  local left = TITLE_CORNER_W + TITLE_PIECE_W
  local right = 2 * TITLE_PIECE_W
  piece(root, "RS3_MODAL_WINDOW_1_TITLE_TILE", TITLE_CORNER_W, 0, TITLE_PIECE_W, TITLE_H)
  piece(root, "RS3_MODAL_WINDOW_1_TITLE_END", left, 0, w - left - right, TITLE_H, true)
  piece(root, "RS3_MODAL_WINDOW_1_TOP_TILE", w - right, 0, TITLE_PIECE_W, TITLE_H)
  piece(root, "RS3_MODAL_WINDOW_1_TITLE_CORNER", 0, 0, TITLE_CORNER_W, TITLE_H)
  piece(root, "RS3_MODAL_WINDOW_1_CLOSE_CORNER", w - TITLE_PIECE_W, 0, TITLE_PIECE_W, TITLE_H)
end

-- Builds a w by h window reading title, at at = { x, y } on parent, or centred without it. onClose runs as the X
-- or close() closes it, before it is destroyed. Returns { root, content, at, raise, close, destroy, follow,
-- cancel }: root is the window's layer, placed by its top left on parent, content the layer inside the frame,
-- at() returns where the window sits as { x, y }, raise() brings the window to the front, destroy() frees it
-- without onClose, follow() runs every frame to move a held window and returns before reading the mouse unless
-- its title is held, and cancel() puts a held window back where the drag began, returning whether one was held.
function popupwindow.create(parent, title, w, h, onClose, at)
  -- The parent's size, which a window never leaves.
  local function bounds()
    return parent.width or w, parent.height or h
  end
  local pw, ph = bounds()
  local x = math.max(0, math.min(at and at.x or (pw - w) // 2, pw - w))
  local y = math.max(0, math.min(at and at.y or (ph - h) // 2, ph - h))
  local root = draw.new(ui.Layer, parent)
  draw.pos(root, x, y)
  draw.size(root, w, h)
  frame(root, w, h)
  local label = draw.windowText(root, TITLE_FONT, ui.AlignMode.CENTRE, 0, 0, w, TITLE_H)
  draw.set(label, "isShadowed", false)
  draw.set(label, "content", title)
  local content = draw.new(ui.Layer, root)
  draw.pos(content, BORDER, TITLE_H)
  draw.size(content, w - 2 * BORDER, h - TITLE_H - BORDER)

  -- The title's grab area sits on parent, over the title bar left of the X. While held it covers parent, since the
  -- client releases a press as soon as the cursor leaves the pressed component. held is { dx, dy, x, y }: the
  -- cursor's offset from the window, and where the drag began.
  local grab = draw.hitArea(draw.rect(parent, 0, 0, 0, 0, 0))
  draw.set(grab, "alpha", 0)
  local held = nil

  local function release()
    held = nil
    draw.pos(grab, x, y)
    draw.size(grab, w - CLOSE_RIGHT - 4, TITLE_H)
  end
  release()

  draw.on(grab, "ONCLICK", function(_, cx)
    draw.pressAt(grab, cx)
    local mx, my = draw.cursor()
    if mx == nil then
      return
    end
    held = { dx = mx - x, dy = my - y, x = x, y = y }
    pw, ph = bounds()
    draw.pos(grab, 0, 0)
    draw.size(grab, pw, ph)
  end)
  draw.on(grab, "ONRELEASE", release)

  local win = { root = root, content = content }

  function win.follow()
    if held == nil then
      return
    end
    local mx, my = draw.cursor()
    if mx == nil then
      return
    end
    x = math.max(0, math.min(math.floor(mx - held.dx), pw - w))
    y = math.max(0, math.min(math.floor(my - held.dy), ph - h))
    draw.pos(root, x, y)
  end

  function win.at()
    return { x = x, y = y }
  end

  function win.cancel()
    if held == nil then
      return false
    end
    x, y = held.x, held.y
    draw.pos(root, x, y)
    release()
    return true
  end

  function win.raise()
    root:MoveToFront()
    grab:MoveToFront()
  end

  function win.destroy()
    held = nil
    root:Destroy()
    grab:Destroy()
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
local CHOOSE_W = 460
local CHOOSE_H = 200
local BUTTON_H = 28
local PAD = 12

-- The width of a dialog button reading label.
local function buttonW(label)
  return #label * 8 + 32
end

-- A w by h dialog reading title, centred on parent over a clear layer that stops clicks reaching anything behind
-- it, with options.body above the buttons in the top bodyH of its content, aligned across by align. The X runs
-- options.onCancel. Returns the window, its content's width and height, and a destroy() that frees both and runs
-- nothing.
local function dialog(parent, options, w, h, bodyH, align)
  local blocker = draw.hitArea(draw.rect(parent, 0, 0, 0, 0, 0))
  blocker:SetSize(0, 0, 1, 1)
  draw.set(blocker, "alpha", 0)
  local win = popupwindow.create(parent, options.title, w, h, function()
    blocker:Destroy()
    options.onCancel()
  end)
  local innerW = w - 2 * BORDER
  local body = draw.windowText(win.content, draw.FONTS.body, align, PAD, 0, innerW - 2 * PAD, bodyH)
  draw.set(body, "content", options.body)
  local function destroy()
    blocker:Destroy()
    win.destroy()
  end
  return win, innerW, h - TITLE_H - BORDER, destroy
end

-- A confirm dialog centred on parent over a clear layer that stops clicks reaching anything behind it. options:
-- { title, body, confirmLabel, cancelLabel, onConfirm, onCancel }. The confirm button runs onConfirm, and the
-- cancel button or the X runs onCancel. Returns { destroy, follow, cancel }, as popupwindow.create does:
-- destroy() frees the dialog and runs neither.
function popupwindow.confirm(parent, options)
  local buttonY = CONFIRM_H - TITLE_H - BORDER - PAD - BUTTON_H
  local win, w, _, destroy = dialog(parent, options, CONFIRM_W, CONFIRM_H, buttonY, ui.AlignMode.CENTRE)
  local confirmW = buttonW(options.confirmLabel)
  local cancelW = buttonW(options.cancelLabel)
  local confirmX = w - PAD - confirmW
  controls.gameButton(win.content, options.confirmLabel, confirmX, buttonY, confirmW, BUTTON_H, function()
    destroy()
    options.onConfirm()
  end)
  controls.gameButton(win.content, options.cancelLabel, confirmX - PAD - cancelW, buttonY, cancelW, BUTTON_H, win.close)
  return { follow = win.follow, cancel = win.cancel, destroy = destroy }
end

-- A dialog like popupwindow.confirm that offers a choice: a row of buttons, one for each entry of options.choices
-- reading its name, over a cancel button at the bottom right. options: { title, body, choices, cancelLabel,
-- onPick(choice), onCancel }. A choice's button runs onPick with that entry, and the cancel button or the X runs
-- onCancel. Returns { destroy, follow, cancel }, as popupwindow.confirm does.
function popupwindow.choose(parent, options)
  local cancelY = CHOOSE_H - TITLE_H - BORDER - PAD - BUTTON_H
  local choicesY = cancelY - PAD - BUTTON_H
  local win, w, _, destroy = dialog(parent, options, CHOOSE_W, CHOOSE_H, choicesY - PAD, ui.AlignMode.TOPLEFT)
  local x = PAD
  for _, choice in ipairs(options.choices) do
    local width = buttonW(choice.name)
    controls.gameButton(win.content, choice.name, x, choicesY, width, BUTTON_H, function()
      destroy()
      options.onPick(choice)
    end)
    x = x + width + PAD
  end
  local cancelW = buttonW(options.cancelLabel)
  controls.gameButton(win.content, options.cancelLabel, w - PAD - cancelW, cancelY, cancelW, BUTTON_H, win.close)
  return { follow = win.follow, cancel = win.cancel, destroy = destroy }
end

return popupwindow
