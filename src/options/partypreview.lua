-- The preview of the Party frames page: a group of the size of its tab, with tags, a member low on lifepoints and one
-- out of view, wrapped so that as many of them show as there is room for.
local id = require("src/data/gameids")
local layout = require("src/lib/layout")
local outerborder = require("src/settings/outerborder")
local party = require("src/track/party")
local previewstage = require("src/options/previewstage")
local tooltip = require("src/ui/tooltip")

local partypreview = {}

-- The space kept round the frames.
local EDGE = 4
-- How many members the group of each src/track/party tier has here.
local SIZES = { duo = 2, party = 5, large = 7, raid = 8 }
-- The player, and the group in the order the game's window lists it, led by its base tank. Only those down the first
-- column have tags, which the settings can put over the column before.
local OWN = { name = "Mirelle", lifepoints = 9372, max = 13200 }
local MEMBERS = {
  {
    name = "Oakhelm",
    lifepoints = "12042/12042",
    rank = id.Sprite.RS3_ICON_GROUPING_SYSTEM_RANK_0,
    tags = { party.BASE_TANK, "Bomb", "CPR" },
  },
  { name = OWN.name, lifepoints = "9372/13200", tags = { "TL5" } },
  { name = "Brunt", lifepoints = "2890/12000" },
  { name = "Tamsin", lifepoints = "10560/12000", far = true },
  { name = "Corvale", lifepoints = "7410/13200" },
  { name = "Ysolde", lifepoints = "11200/12500" },
  { name = "Hask", lifepoints = "6100/12000" },
  { name = "Corwin", lifepoints = "9900/9900" },
}

-- A src/track/party tracker holding the first count MEMBERS.
local function group(count)
  local tracker = party.tracker()
  tracker.read({ open = true, title = MEMBERS[1].name .. "'s group", rows = { table.unpack(MEMBERS, 1, count) } })
  for i = 1, count do
    local member = MEMBERS[i]
    tracker.near(member.name, not member.far)
    for _, tag in ipairs(member.tags or {}) do
      tracker.toggleTag(member.name, tag)
    end
  end
  return tracker
end

function partypreview.create(layer, stage)
  local ctx, size = stage.ctx, stage.part.id
  local grid, members = ctx.view.partyGrid(layer, tooltip.NONE), group(SIZES[size])
  return {
    show = function()
      local tiers, outer = ctx.saved.partyTiers(), outerborder.ofElement(ctx.saved, "party", size)
      local edge = EDGE + (outer and outerborder.reach(outer).side or 0)
      local w, h = stage.w - 2 * edge, stage.h - 2 * edge
      local rows = math.max(1, (h + party.GAP) // (tiers[size].h + party.GAP))
      local wrapped = setmetatable({ grow = "downright", rows = rows }, { __index = tiers[size] })
      local model = members.model(OWN, setmetatable({ [size] = wrapped }, { __index = tiers }))
      local box = party.fitCells(model, wrapped, w, h)
      grid.setLook(ctx.hudLook())
      grid.update(model)
      previewstage.borders({ grid }, { "party" }, ctx.saved)
      local around, o = layout.boxOf(grid), grid.origin
      local x, y = (stage.w - box.w) // 2 - box.x + o.x, (stage.h - box.h) // 2 - box.y + o.y
      previewstage.put({ grid }, { { x = x + around.x, y = y + around.y } })
    end,
  }
end

return partypreview
