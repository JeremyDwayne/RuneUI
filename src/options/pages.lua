-- The pages of the options window, in the order its sidebar lists them. A page is
--
-- { id, label, switch, tabs }            switch, optional, is the tick that turns its module on
--
-- a tab, whose parts the list over the preview picks from,
--
-- { id, label, parts, note,              parts, a list or a function that gives one; note, optional, words in place of
--                                        the list over the preview
--   fixed, move(id, to),                 optional: move puts a part at another place, but for the fixed first ones
--   add = { label, run(id), find() },    optional: run makes a part and returns its id, or nil and why not. Reset
--                                        gives the id of the part it puts back, so that a window is the same one. find,
--                                        for one the player looks up first, gives what src/options/finder looks in
--   chosen(), pick(id) }                 optional: which part is shown, and picking one, when that is saved
--
-- and a part, one thing on the HUD:
--
-- { id, label, preview,                  preview draws the strip over its settings, as src/options/previewstage says
--   sections(icon),                      its rows by section, { layout, visibility, style, glows, text }, each a list
--                                        as src/lib/util's flat takes, of src/options/rows rows. With icon, one of its
--                                        icons, those of that icon alone
--
-- It may also have:
--
--   heading, group,                      heading is over it in the list; group names the parts Apply to offers
--   element, extra = { label, press },   what edit mode calls it, and one more button for the header
--   enable, waits(state), fades,         see src/options/status
--   icons,                               see src/options/iconstrip
--   rename = { max, save(name) },        save returns why not when it cannot
--   duplicate(),                         returns the id of the copy, or nil and why not
--   remove = { body, run() },            asks body first when it has one
--   body(parent, w, h, ctx) }            draws all under the header in place of preview and sections, and returns
--                                        { show(), follow(), cancel(), close() }, as src/options/pageview runs them
--
-- Every page is made from a src/options/context.
local actionbarspage = require("src/options/actionbarspage")
local barspage = require("src/options/barspage")
local buffspage = require("src/options/buffspage")
local cooldownpage = require("src/options/cooldownpage")
local framespage = require("src/options/framespage")
local globalpage = require("src/options/globalpage")
local meterpage = require("src/options/meterpage")
local partypage = require("src/options/partypage")
local platespage = require("src/options/platespage")
local profilespage = require("src/options/profilespage")
local windowspage = require("src/options/windowspage")

local pages = {}

local GROUPS = {
  { makers = { globalpage, profilespage } },
  {
    heading = "HUD",
    makers = { framespage, partypage, cooldownpage, barspage, buffspage, platespage, meterpage },
  },
  { heading = "Game interface", makers = { actionbarspage, windowspage } },
}

-- Every page as groups, { heading, pages }, and by its id.
function pages.create(ctx)
  local groups, byID = {}, {}
  for i, group in ipairs(GROUPS) do
    groups[i] = { heading = group.heading, pages = {} }
    for j, maker in ipairs(group.makers) do
      local page = maker.create(ctx)
      groups[i].pages[j], byID[page.id] = page, page
    end
  end
  return groups, byID
end

-- The parts of tab as they are now.
function pages.parts(tab)
  return type(tab.parts) == "function" and tab.parts() or tab.parts
end

-- The entry of list whose id is id, or nil.
function pages.find(list, id)
  for _, entry in ipairs(list) do
    if entry.id == id then
      return entry
    end
  end
end

return pages
