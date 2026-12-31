-- The preview of the Resource bars page: the bar being set in a ring among those that show with it, stacked as on the
-- HUD, or an ammo's bar once for each thing it shows.
local bardefs = require("src/settings/bardefs")
local frames = require("src/track/frames")
local outerborder = require("src/settings/outerborder")
local previewstage = require("src/options/previewstage")
local samplefight = require("src/track/samplefight")

local barspreview = {}

-- The space between bars, between those in an outer border, which takes room too, and between those side by side.
local GAP, TIGHT_GAP, ACROSS_GAP = 5, 3, 8

-- The names of the bars that show with the one called name, in the order the HUD stacks them, and whether they are the
-- familiar's: its two, or adrenaline and the stack bars that are on of name's combat style, or of combat for a bar of
-- no style.
local function beside(saved, name, combat)
  local style, names, stacks = bardefs.BY_NAME[name].style or combat, {}, 0
  local familiar = name:match("^familiar") ~= nil
  for _, each in ipairs(bardefs.BARS) do
    local def = each
    if each.kind == "stacks" then
      -- The nth stack bar on the HUD is the nth in the player's own order.
      stacks = stacks + 1
      def = bardefs.BY_NAME[saved.stackOrder()[stacks]]
    end
    local with = def.name == "resource" or def.kind == "stacks" and def.style == style
    if familiar then
      with = def.name:match("^familiar") ~= nil
    end
    if def.name == name or with and saved.resourceBars()[def.name].on then
      names[#names + 1] = def.name
    end
  end
  return names, familiar
end

-- The preview of an ammo's bar, whose samples are states, side by side.
local function ammoBar(layer, stage, states)
  local ctx, name, bars = stage.ctx, stage.part.id, {}
  for i in ipairs(states) do
    bars[i] = ctx.view.resourceBar(layer, name)
  end
  return {
    show = function()
      local placed = ctx.saved.placedAs(name)
      local outer = outerborder.ofElement(ctx.saved, placed)
      local widest = stage.w // #states - ACROSS_GAP - 2 * (outer and outerborder.reach(outer).side or 0)
      ctx.view.setLook(bars, ctx.hudLook())
      for i, bar in ipairs(bars) do
        bar.conceal(false)
        bar.fit(math.min(widest, ctx.fitOf(name) or bar.width()))
        bar.show(states[i])
      end
      previewstage.borders(bars, { placed }, ctx.saved)
      previewstage.line(bars, stage, ACROSS_GAP, true)
    end,
  }
end

function barspreview.create(layer, stage)
  local ctx, name = stage.ctx, stage.part.id
  if samplefight.AMMO[name] ~= nil then
    return ammoBar(layer, stage, samplefight.AMMO[name])
  end
  local bars, ring = ctx.view.resourceBars(layer), previewstage.ring(layer)
  local global = samplefight.GLOBAL
  bars.globalbar.setGlobal(0, global.remaining, global.length)
  bars.castbar.update(samplefight.CASTS.necromancy)
  return {
    show = function()
      local combat = ctx.style() or "necromancy"
      local names, across = beside(ctx.saved, name, combat)
      local models = frames.resources(samplefight.RESOURCES, ctx.saved.markers())
      ctx.view.setLook(bars, ctx.hudLook(combat))
      for _, bar in pairs(bars) do
        bar.conceal(false)
      end
      local shown, parts, chosen = {}, {}, nil
      for i, each in ipairs(names) do
        parts[i] = ctx.saved.placedAs(each)
        shown[i], chosen = bars[each], each == name and i or chosen
        shown[i].fit(ctx.fitOf(each))
        shown[i].show(models[each])
      end
      bars.globalbar.step(0)
      local gap = outerborder.ofElement(ctx.saved, parts[chosen]) and TIGHT_GAP or GAP
      previewstage.borders(shown, parts, ctx.saved, not across and gap or nil)
      previewstage.line(shown, stage, across and ACROSS_GAP or gap, across, ring, chosen)
    end,
  }
end

return barspreview
