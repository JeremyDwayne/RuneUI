-- The windows over the Profiles page: one that connects the player's runeui.com account, one that shares a profile
-- there and one that gives a profile as text to copy.
local account = require("src/options/account")
local controls = require("src/ui/controls")
local draw = require("src/ui/draw")
local panel = require("src/ui/panel")
local profilestring = require("src/settings/profilestring")
local savedaccount = require("src/settings/savedaccount")
local util = require("src/lib/util")

local sharedialog = {}

local W, PAD, LINE_H, BUTTON_W = 440, 20, 18, controls.W
local INNER, RIGHT = W - 2 * PAD, W - PAD - BUTTON_W
local H, HEAD_H = controls.H, controls.HEAD_H
-- A key with its secret is 35 characters.
local KEY_MAX = 60
local PRIVACY =
  "RuneUI only sends the profiles you share, and only when you press a button. More at runeui.com/privacy."
local PRIVATE, PUBLIC = "Only players you give the code to", "Also listed on runeui.com, once approved the first time"
-- What to say of a profile, by how runeui.com lists it.
local LISTINGS = {
  private = "Players you give the code to can import it.",
  waiting = "Waiting for approval. The code already works.",
  public = "Listed on runeui.com.",
  off = "Taken off the list on runeui.com. The code still works.",
}
local CHOICE_H, CHOICE_NAME_H = 48, 28

-- The windows, on parent, a layer over the options window, whose size is room. of is a src/options/account and confirm
-- as src/options/context has it. Returns { connect(), share(id, name), text(name, text), show(), isOpen(), close() }:
-- the first three open one and show draws the open one again.
function sharedialog.create(parent, room, of, confirm)
  -- Draws the open window again, nil while none is or there is nothing to draw.
  local redraw = nil
  local box = panel.create(parent, room, function()
    redraw = nil
  end)
  local d = { isOpen = box.isOpen, close = box.close }

  function d.show()
    if redraw ~= nil then
      redraw()
    end
  end

  -- Small text in lines of LINE_H from y on layer, reading words, or nothing for nil.
  local function line(layer, y, words, lines, x)
    x = x or PAD
    local w, h = W - PAD - x, (lines or 1) * LINE_H
    local text = draw.windowText(layer, draw.FONTS.small, ui.AlignMode.TOPLEFT, x, y, w, h)
    draw.set(text, "content", words or "")
    return text
  end

  -- A field up to max characters long under its heading at y, w wide. edited is as controls.onEdit takes it.
  local function field(layer, words, y, w, max, edited)
    controls.heading(layer, words, PAD, y, INNER)
    local input = controls.inputField(layer, PAD, y + HEAD_H, w, H, max)
    controls.onEdit(input, edited)
    return input
  end

  local function button(layer, label, x, y, press)
    return controls.button(layer, label, x, y, BUTTON_W, H, "dark", press)
  end

  function d.connect()
    of.say("connect")
    box.close()
    local layer = box.open("Connect to runeui.com", W, 202)
    line(layer, 12, "Sign in at runeui.com/account and press Make a key.")
    local input
    local function connect()
      of.connect(input.content)
    end
    input = field(layer, "Key and secret", 36, INNER, KEY_MAX, function(_, reason)
      if reason == ui.InputFieldActionResult.SUBMIT then
        connect()
      end
    end)
    local said = line(layer, 92)
    line(layer, 116, PRIVACY, 2)
    button(layer, "Connect", PAD, 160, connect)
    button(layer, "Close", RIGHT, 160, box.close)
    redraw = function()
      if of.connected() then
        box.close()
      else
        draw.set(said, "content", of.said("connect"))
      end
    end
  end

  function d.text(name, text)
    box.close()
    local layer = box.open("Export " .. name, W, 140)
    local fits = #text <= profilestring.FIELD
    draw.set(field(layer, "Profile as text", 12, INNER, profilestring.FIELD), "content", fits and text or "")
    line(
      layer,
      70,
      fits and "Click the text, select all of it and copy it."
        or "Too long for the game's text field. Share it by code."
    )
    button(layer, "Close", RIGHT, 98, box.close)
  end

  function d.share(id, name)
    box.close()
    local shared = of.sharedAs(id)
    -- What the player has picked and typed, which goes to runeui.com only once they press the button.
    local public, about = shared ~= nil and shared.listing ~= "private", shared and shared.about
    local layer = box.open("Share " .. name, W, 330)
    -- A choice at y with what it does under its name. Returns its show.
    local function choice(label, does, y, picks)
      local show = controls.radioRow(layer, label, PAD, y, INNER, CHOICE_H, CHOICE_NAME_H, function()
        public = picks
        of.say("share")
      end)
      line(layer, y + CHOICE_NAME_H - 4, does, 1, PAD + controls.RADIO_NAME_X)
      return show
    end
    local showPrivate, showPublic = choice("Private", PRIVATE, 12, false), choice("Public", PUBLIC, 68, true)
    local typed = field(layer, "What it is for", 126, INNER, savedaccount.ABOUT_MAX, function(_, reason, contents)
      if reason == ui.InputFieldActionResult.CONTENT_CHANGE then
        about = util.title(contents, savedaccount.ABOUT_MAX)
        of.say("share")
      end
    end)
    draw.set(typed, "content", about or "")
    local code = field(layer, "Code", 186, INNER - BUTTON_W - controls.ROW_PAD, KEY_MAX)
    draw.set(code, "emptyText", "Press Share to get one")
    local send = button(layer, "Share", RIGHT, 186 + HEAD_H, function()
      of.share(id, public, about)
    end)
    local said = line(layer, 244)
    local stop = button(layer, "Stop sharing", PAD, 284, function()
      confirm({
        title = "Stop sharing " .. name .. "?",
        body = "Its code stops working and runeui.com deletes it. Players who imported it keep their copy.",
        confirmLabel = "Stop sharing",
        onConfirm = function()
          of.stop(id)
        end,
      })
    end)
    button(layer, "Close", RIGHT, 284, box.close)

    redraw = function()
      shared = of.sharedAs(id)
      showPrivate(not public)
      showPublic(public)
      draw.set(code, "content", shared and account.show(shared.code) or "")
      draw.set(send.label, "content", shared and "Update" or "Share")
      stop.group.set("hidden", shared == nil)
      local words = of.said("share")
      if words == "" and shared ~= nil then
        local same = public == (shared.listing ~= "private") and about == shared.about
        words = same and LISTINGS[shared.listing] or "Press Update to share it this way."
      end
      draw.set(said, "content", words)
    end
    of.say("share")
    of.check(id)
    redraw()
  end

  return d
end

return sharedialog
