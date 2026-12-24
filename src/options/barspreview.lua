-- The preview of the Resource bars page: the bar being set in a ring among those that show with it, stacked as on the
-- HUD, or an ammo's bar once for each thing it shows.
local bardefs = require("src/settings/bardefs")
local frames = require("src/track/frames")
local previewstage = require("src/options/previewstage")
local samplefight = require("src/track/samplefight")

local barspreview = {}

-- The space between bars, and between those side by side.
local GAP, ACROSS_GAP = 5, 8

-- The names of the bars that show with the one called name, in the order the HUD stacks them: the familiar's two, or
-- adrenaline and the stack bars of its combat style, else of combat, that are on.
local function beside(saved, name, combat)
  local chosen, names, stacks = bardefs.BY_NAME[name], {}, 0
  local familiar = name:match("^familiar") ~= nil
  for _, def in ipairs(bardefs.BARS) do
    if def.kind == "stacks" then
      stacks = stacks + 1
      def = bardefs.BY_NAME[saved.stackOrder()[stacks]]
    end
    local with = def.name == "resource" or def.style == (chosen.style or combat) and def.kind == "stacks"
    if familiar then
      with = def.name:match("^familiar") ~= nil
    end
    if def.name == name or with and saved.bars()[def.name].on then
      names[#names + 1] = def.name
    end
  end
  return names, familiar
end

-- The preview of an ammo's bar, whose samples are states, side by side.
local function ammoBar(layer, view, states)
  local ctx, name, bars = view.ctx, view.part.id, {}
  for i in ipairs(states) do
    bars[i] = ctx.view.resourceBar(layer, name)
  end
  local widest = view.w // #states - ACROSS_GAP
  return {
    show = function()
      ctx.view.setLook(bars, ctx.hudLook())
      for i, bar in ipairs(bars) do
        bar.conceal(false)
        bar.fit(math.min(widest, ctx.widthOf(name) or bar.width()))
        bar.show(states[i])
      end
      previewstage.line(bars, view, ACROSS_GAP, true)
    end,
  }
end

function barspreview.create(layer, view)
  local ctx, name = view.ctx, view.part.id
  if samplefight.AMMO[name] ~= nil then
    return ammoBar(layer, view, samplefight.AMMO[name])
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
      local shown, chosen = {}, nil
      for i, each in ipairs(names) do
        shown[i], chosen = bars[each], each == name and i or chosen
        shown[i].fit(ctx.widthOf(each) or shown[i].width())
        shown[i].show(models[each])
      end
      bars.globalbar.step(0)
      previewstage.line(shown, view, across and ACROSS_GAP or GAP, across, ring, chosen)
    end,
  }
end

return barspreview
