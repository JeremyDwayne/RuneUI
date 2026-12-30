-- Edit mode's list of what a part's width can follow, which opens from the Width button on the part's header.
local bardefs = require("src/settings/bardefs")
local parts = require("src/editmode/parts")
local picklist = require("src/ui/picklist")

local widthlist = {}

-- edit is what src/editmode/editmode shares with its parts. Returns { text(name), open(name, at), close() }: text is
-- what name's button reads and whether its width follows anything, or nil for a part of one size, open lists the
-- choices for name under at, the button's box on edit.root, and close returns whether the list was open.
function widthlist.create(edit)
  local saved = edit.saved
  local list = picklist.create(edit.root)
  local self = {}

  function self.text(name)
    if edit.elements[name].fit == nil then
      return nil
    end
    local match = saved.matchOf(name)
    if match == nil then
      return "Width: Mixed", true
    elseif not match then
      return "Width: Off", false
    end
    return "Width: " .. (match == "anchor" and "Anchor" or parts.short(saved, match)), true
  end

  function self.open(name, at)
    list.open(at, parts.widths(saved, edit.elements, name), {
      chosen = saved.matchOf(name),
      most = edit.pixels(edit.h) // picklist.ROW - 1,
      pick = function(match)
        saved.setMatch(name, match)
        edit.refreshHud()
        edit.placeAll()
      end,
    })
  end

  function self.close()
    local open = list.isOpen()
    list.close()
    return open
  end

  return self
end

-- Has what followed the width of what name is anchored to go on following that, as the anchor is about to go.
function widthlist.keep(saved, name)
  local anchor = saved.anchors()[name]
  for _, each in ipairs(name == bardefs.GROUP and saved.groupedStacks() or { name }) do
    if saved.matchOf(each) == "anchor" then
      saved.setMatch(each, anchor.target)
    end
  end
end

return widthlist
