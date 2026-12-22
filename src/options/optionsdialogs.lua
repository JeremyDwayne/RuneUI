-- The options window's dialogs, one open at a time: Reset positions, Reset defaults and the Manage profiles page's
-- confirms. They sit over the screen, so edit mode's toolbar can open Reset positions with the window closed.
local popupwindow = require("src/ui/popupwindow")
local templates = require("src/settings/templates")

local optionsdialogs = {}

-- The dialogs on root for saved, src/settings/settings. opening() runs before a reset's opens, positionsReset() and
-- defaultsReset() once each has saved. Returns the functions below.
function optionsdialogs.create(root, saved, opening, positionsReset, defaultsReset)
  local dialogs = {}
  -- The dialog open, or nil.
  local open = nil

  -- Opens a dialog make(root, opts) builds, src/ui/popupwindow's confirm or choose, in place of one already open.
  -- picked, the name of the opts function its buttons run, closes it first, and so does Cancel.
  local function show(make, picked, opts)
    dialogs.close()
    local run = opts[picked]
    opts[picked] = function(...)
      open = nil
      run(...)
    end
    opts.cancelLabel = "Cancel"
    opts.onCancel = function()
      open = nil
    end
    open = make(root, opts)
  end

  -- Asks opts, { title, body, confirmLabel, onConfirm }.
  function dialogs.confirm(opts)
    show(popupwindow.confirm, "onConfirm", opts)
  end

  function dialogs.resetPositions()
    opening()
    dialogs.confirm({
      title = "Reset positions?",
      body = "Every frame, bar, ability group and buff and debuff row goes back to its default spot, "
        .. "and every stack bar into the stack bars group. Your ability groups and settings stay.",
      confirmLabel = "Reset positions",
      onConfirm = function()
        saved.resetPositions()
        positionsReset()
      end,
    })
  end

  -- Asks which src/settings/templates template to put the profile in use back to.
  function dialogs.resetDefaults()
    opening()
    local list = saved.profiles()
    show(popupwindow.choose, "onPick", {
      title = "Reset " .. list.name(list.active()) .. "?",
      body = "Every setting in this profile goes back to the one you pick, the Buffs page lists included. Learned "
        .. "abilities stay.",
      choices = templates.LIST,
      onPick = function(template)
        saved.resetDefaults(template)
        defaultsReset()
      end,
    })
  end

  function dialogs.isOpen()
    return open ~= nil
  end

  -- Puts a dragged dialog back where the drag began. Returns whether one was held.
  function dialogs.cancel()
    return open ~= nil and open.cancel()
  end

  function dialogs.follow()
    if open ~= nil then
      open.follow()
    end
  end

  function dialogs.close()
    if open ~= nil then
      open.destroy()
      open = nil
    end
  end

  return dialogs
end

return optionsdialogs
