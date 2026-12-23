-- Sample models and elements the HUD element specs share: ready cooldown tiles, a configured cooldown group, a
-- combat buffs row, the Asphyxiate channel, a combat buff with time left, a look from the default appearance
-- with changes, and ways to find a bar's marks and a label among the fake's components.
local fake = require("spec/support/fake_ui")
local bardefs = require("src/settings/bardefs")
local draw = require("src/ui/draw")
local hudparts = require("src/elements/hudparts")
local savedappearance = require("src/settings/savedappearance")
local style = require("src/settings/style")
local abilitybook = require("src/track/abilitybook")
local party = require("src/track/party")
local presets = require("src/data/presets")
local savedgroups = require("src/settings/savedgroups")
local view = require("src/elements/view")

local samples = {}

-- Party tiers with every tier showing the player's own cell, and taking changes when given.
function samples.withSelf(tiers, changes)
  local out = {}
  for id, tier in pairs(tiers) do
    out[id] = {}
    for field, value in pairs(tier) do
      out[id][field] = value
    end
    out[id].showSelf = true
    for field, value in pairs(changes or {}) do
      out[id][field] = value
    end
  end
  return out
end

-- The default party tiers with their cells in rows, from a duo's 112 by 46 to a raid's 66 by 22 of one line, and
-- their tags inside them on the left.
function samples.rowTiers()
  local out = samples.withSelf(party.TIER_DEFAULTS)
  local sizes = {
    duo = { w = 112, h = 46 },
    party = { w = 84, h = 40 },
    large = { w = 80, h = 38, rows = 4 },
    raid = { w = 66, h = 22, place = "in4" },
  }
  for id, size in pairs(sizes) do
    local tier = out[id]
    tier.w, tier.h, tier.rows, tier.grow = size.w, size.h, size.rows or tier.rows, "rightdown"
    tier.tagPlace, tier.tagGrow, tier.labels = size.place or "in7", "row", party.defaultLabels()
  end
  for _, tier in pairs(out) do
    tier.showSelf = tier == out.raid
  end
  return out
end

-- Picks name from the first shown dropdown that lists it.
function samples.pick(name)
  for _, c in ipairs(fake.created) do
    for _, entry in ipairs(fake.shown(c) and c.entries or {}) do
      if entry.label == name then
        fake.hook(c, "ONSELECTIONCHANGED", entry.id, ui.SelectionChangeEvent.SELECTED)
        return
      end
    end
  end
  error("no dropdown lists " .. name)
end

-- n ready tiles for a cooldown group.
function samples.readyTiles(n)
  local out = {}
  for i = 1, n do
    out[i] = { key = "K" .. i, name = "Tile " .. i, initials = "T" .. i, ready = true }
  end
  return out
end

-- A src/track/abilitybook whose books never read, so it lists its stand-in, each ability src/data/presets lacks named
-- by its key, such as "Impact" for MAGIC_IMPACT.
function samples.book()
  return abilitybook.create({
    book = function() end,
    struct = function(name)
      local key = name:gsub("^COMBATV2_ABILITY_", "")
      if presets.INFO[key] ~= nil then
        return nil
      end
      local word = key:gsub("^%u+_", ""):gsub("_", " ")
      return { struct = name, name = word:sub(1, 1) .. word:sub(2):lower(), icon = 100 }
    end,
    hasCooldown = function()
      return true
    end,
  })
end

-- A cooldown group with display settings of size px tiles, perRow to a row, growing in grow.
function samples.group(size, perRow, grow, root, tooltip)
  local g = view.cooldownGroup(root or fake.component(), tooltip or view.tooltip(fake.component()))
  g.configure(savedgroups.bar({ size = size, perRow = perRow or 7, grow = grow }))
  return g
end

-- A combat buffs row, or name's, whose tooltip names nothing without info, and art as view.auraRow takes it.
function samples.auraRow(info, art, name)
  local tooltip = view.tooltip(fake.component())
  return view.auraRow(fake.component(), view.AURA_STYLES[name or "combatBuffs"], tooltip, info or function()
    return {}
  end, nil, art)
end

-- The src/track/channel model of Asphyxiate, 7 ticks long, with ticksLeft of them left.
function samples.asphyxiate(start, ticksLeft)
  return {
    start = start or 227269,
    name = "Asphyxiate",
    icon = 14660,
    duration = 4.2,
    ticksLeft = ticksLeft or 7,
    hits = { 0, 1.2, 2.4, 3.6 },
  }
end

-- The src/track/auras models of one 20 s combat buff with 5 stacks and left seconds left.
function samples.incite(left)
  return {
    {
      sprite = 14766,
      text = tostring(left),
      stacks = "5",
      left = left,
      full = 20,
      fill = left / 20,
      highlight = left <= 2,
    },
  }
end

-- The default appearance in square borders, for a spec to change.
function samples.appearance()
  local out = {}
  for k, v in pairs(savedappearance.defaults()) do
    out[k] = v
  end
  out.hudBorder = "square"
  return out
end

-- A src/settings/style look from the default appearance in those borders, with changes, and resource bars with bars,
-- { [name] = { [field] = value } }, over their defaults. tiers are src/track/party tiers, its defaults when nil.
function samples.look(changes, bars, tiers)
  local appearance = samples.appearance()
  for k, v in pairs(changes or {}) do
    appearance[k] = v
  end
  local looks = {}
  for _, def in ipairs(bardefs.BARS) do
    looks[def.name] = bardefs.defaults(def.name)
    for k, v in pairs(bars and bars[def.name] or {}) do
      looks[def.name][k] = v
    end
  end
  return style.look(appearance, nil, looks, tiers)
end

-- Elements here start in square borders, whose edge is one pixel, for the specs to count places from.
for field, value in pairs(samples.look()) do
  hudparts.DEFAULT_LOOK[field] = value
end

-- The appearance's labels at their defaults, with changes, { [id] = fields }, made to them; for samples.look's
-- labels.
function samples.labels(changes)
  local out = savedappearance.defaults().labels
  for id, fields in pairs(changes) do
    for field, value in pairs(fields) do
      out[id][field] = value
    end
  end
  return out
end

-- A src/settings/bardefs bar's labels at their defaults with changes, { [id] = fields }, made to them; for a bar's
-- labels in samples.look.
function samples.barLabels(name, changes)
  local out = bardefs.defaults(name).labels
  for labelID, fields in pairs(changes) do
    for field, value in pairs(fields) do
      out[labelID][field] = value
    end
  end
  return out
end

-- Shown 1px bar marks on bar, as tall as the cast bar's fill unless height is given: { dark ones over the fill,
-- light ones ahead of it }.
function samples.marks(bar, height)
  local dark = 0
  local light = 0
  for _, c in ipairs(fake.created) do
    if fake.shown(c) and c.parent == bar.layer and c.width == 1 and c.height == (height or 16) then
      if c.rgb == draw.COLOURS.border then
        dark = dark + 1
      end
      if c.rgb == draw.COLOURS.highlight then
        light = light + 1
      end
    end
  end
  return { dark, light }
end

-- Opens the src/options/labeltable row reading row, then presses the nth shown button labelled content, "+" or "-",
-- in its settings: the first for X, the second for Y and the third for Size.
function samples.stepLabel(row, content, nth)
  fake.press(row)
  local name = samples.label(row)
  local list = fake.parentOf(fake.parentOf(name))
  local seen = 0
  for _, c in ipairs(fake.created) do
    local parent = fake.parentOf(c)
    if fake.shown(c) and parent ~= nil and fake.parentOf(parent) == list and fake.hasHook(c, "ONBUTTONPRESSED") then
      local found = fake.find(function(other, d)
        return other == c and d.label == content
      end)
      if found ~= nil then
        seen = seen + 1
        if seen == (nth or 1) then
          fake.hook(c, "ONBUTTONPRESSED", 0, 1)
          return
        end
      end
    end
  end
  error("no " .. content .. " in the settings of " .. row)
end

-- c's place on the page, { x, y }.
function samples.place(c)
  local x, y = 0, 0
  while c ~= nil do
    x, y = x + (c.x or 0), y + (c.y or 0)
    c = c.parent
  end
  return { x = x, y = y }
end

-- Every shown component right of label on its row for which matches(c) holds, by x.
function samples.onRow(label, matches)
  local place = samples.place
  local at = place(samples.label(label))
  local out = {}
  for _, c in ipairs(fake.created) do
    if fake.shown(c) and matches(c) then
      local p = place(c)
      if p.x > at.x and p.y >= at.y - 4 and p.y < at.y + 24 then
        out[#out + 1] = c
      end
    end
  end
  table.sort(out, function(a, b)
    return place(a).x < place(b).x
  end)
  return out
end

-- Presses the "+" of the stepper on label's row, times times or once.
function samples.stepUp(label, times)
  local buttons = samples.onRow(label, function(c)
    return fake.hasHook(c, "ONBUTTONPRESSED")
  end)
  for _ = 1, times or 1 do
    fake.hook(buttons[2], "ONBUTTONPRESSED", 0, 1)
  end
end

-- The shown label reading content, or nil.
function samples.label(content)
  return fake.find(function(_, d)
    return d.content == content
  end)
end

-- What is painted on c's layer under its left end, each { rgb, x, y, w, h } from the top down: the rectangles built
-- before it and those on canvases.
function samples.behind(c)
  local x, y = c.x + 2, c.y + c.height // 2
  local out = {}
  local function add(rgb, bx, by, w, h)
    if bx <= x and x < bx + w and by <= y and y < by + h then
      table.insert(out, 1, { rgb = rgb, x = bx, y = by, w = w, h = h })
    end
  end
  for _, under in ipairs(fake.created) do
    if under == c then
      break
    end
    if fake.parentOf(under) == fake.parentOf(c) and fake.shown(under) and under.alpha ~= 0 then
      if under.fill then
        add(under.rgb, under.x, under.y, under.width, under.height)
      end
      for _, r in ipairs(under.rects or {}) do
        add(r.rgba >> 8, under.x + r.x, under.y + r.y, r.w, r.h)
      end
    end
  end
  return out
end

-- Whether shown label c is marked as chosen: on dark gold with a gold edge 1px wide on every side.
function samples.chosen(c)
  local face, edge = table.unpack(samples.behind(c))
  if face == nil or face.rgb ~= draw.WINDOW.pick then
    return false
  end
  local sides = { face.x - edge.x, face.y - edge.y, edge.w - face.w, edge.h - face.h }
  return edge.rgb == draw.WINDOW.accent and table.concat(sides, " ") == "1 1 2 2"
end

-- The contrast ratio of two opaque colours, as WCAG works it out.
function samples.contrast(a, b)
  local function light(rgb)
    local sum = 0.05
    for shift, weight in pairs({ [16] = 0.2126, [8] = 0.7152, [0] = 0.0722 }) do
      local c = (rgb >> shift & 0xff) / 255
      sum = sum + weight * (c <= 0.03928 and c / 12.92 or ((c + 0.055) / 1.055) ^ 2.4)
    end
    return sum
  end
  return math.max(light(a), light(b)) / math.min(light(a), light(b))
end

-- Whether the shown label reading content was built after a dropdown above it on its layer, and so draws over the
-- dropdown's open list.
function samples.overList(content)
  local under = false
  for _, c in ipairs(fake.created) do
    if fake.shown(c) and c.content == content then
      return under
    end
    local at = samples.label(content)
    if c.entries ~= nil and fake.shown(c) and fake.parentOf(c) == fake.parentOf(at) then
      under = under or c.y < at.y and c.x < at.x + at.width and at.x < c.x + c.width
    end
  end
  error("no label reads " .. content)
end

-- A src/lib/healthcolour value turned on, from each part's marks as { percent, colour } pairs. missing is the empty
-- bar's when nil.
function samples.byHealth(left, missing)
  local value = { on = true }
  for part, pairs in pairs({ left = left, missing = missing or { { 100, "default" } } }) do
    value[part] = {}
    for i, mark in ipairs(pairs) do
      value[part][i] = { at = mark[1], colour = mark[2] }
    end
  end
  return value
end

-- The top shown hit area under the middle of the canvas text reading text, such as a colour popup chip's.
function samples.chip(text)
  for _, c in ipairs(fake.created) do
    for _, t in ipairs(c.texts or {}) do
      local tx, ty = c.x + t.x, c.y + t.y + t.h // 2
      if t.text == text and fake.shown(c) then
        local top = nil
        fake.find(function(h, d)
          local over = d.parent == c.parent and fake.hasHook(h, "ONCLICK") and fake.shown(h) and d.width < 200
          if over and d.x <= tx and tx < d.x + d.width and d.y <= ty and ty < d.y + d.height then
            top = h
          end
          return false
        end)
        if top ~= nil then
          return top
        end
      end
    end
  end
  error("no chip " .. text)
end

return samples
