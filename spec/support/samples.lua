-- Sample models and elements the HUD element specs share: ready cooldown tiles, a configured cooldown bar, a
-- combat buffs row, the Asphyxiate channel, a combat buff with time left, saved fights, a look from the default
-- appearance with changes, and ways to find a bar's marks and a label among the fake's components.
local fake = require("spec/support/fake_ui")
local fakeStore = require("spec/support/fake_store")
local abilitybook = require("src/track/abilitybook")
local bardefs = require("src/settings/bardefs")
local draw = require("src/ui/draw")
local hudparts = require("src/elements/hudparts")
local party = require("src/track/party")
local presets = require("src/data/presets")
local savedappearance = require("src/settings/savedappearance")
local savedcooldownbars = require("src/settings/savedcooldownbars")
local savedfights = require("src/settings/savedfights")
local style = require("src/settings/style")
local tileborder = require("src/settings/tileborder")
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

-- n ready tiles for a cooldown bar.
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

-- A cooldown bar with display settings of size px tiles, perRow to a row, growing in grow.
function samples.cooldownBar(size, perRow, grow, root, tooltip)
  local bar = view.cooldownBar(root or fake.component(), tooltip or view.tooltip(fake.component()))
  bar.configure(savedcooldownbars.bar({ size = size, perRow = perRow or 7, grow = grow }))
  return bar
end

-- A combat buffs row, or name's, whose tooltip names nothing without info, and art as view.buffRow takes it.
function samples.buffRow(info, art, name)
  local tooltip = view.tooltip(fake.component())
  return view.buffRow(fake.component(), view.BUFF_ROWS[name or "combatBuffs"], tooltip, info or function()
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

-- The src/track/bufftimes models of one 20 s combat buff with 5 stacks and left seconds left.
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
  out.hudBorder = tileborder.HUD.square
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
    -- The bar's parts are in a layer of their own on its layer.
    local body = c.parent
    if body ~= nil and body.parent == bar.layer and fake.shown(c) and c.width == 1 and c.height == (height or 16) then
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

-- Every shown component right of label on its row for which matches(c) holds, by x.
function samples.onRow(label, matches)
  local place = fake.place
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

-- The shown label reading content, or nil.
function samples.label(content)
  return fake.find(function(_, d)
    return d.content == content
  end)
end

-- The shown picture of sprite, or nil.
function samples.sprite(sprite)
  return fake.find(function(_, d)
    return d.sprite == sprite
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

-- The rgb that name, a draw.WINDOW colour, draws in now.
function samples.windowRgb(name)
  return draw.opaque(name) >> 8
end

-- Whether shown label c is marked as chosen: on dark gold with a gold edge 1px wide on every side.
function samples.chosen(c)
  local face, edge = table.unpack(samples.behind(c))
  if face == nil or face.rgb ~= samples.windowRgb("pick") then
    return false
  end
  local sides = { face.x - edge.x, face.y - edge.y, edge.w - face.w, edge.h - face.h }
  return edge.rgb == samples.windowRgb("accent") and table.concat(sides, " ") == "1 1 2 2"
end

-- What the list of profiles shows from the top, given their src/settings/profilegroups, as one line with each group and
-- the profiles in it in brackets.
function samples.profiles(groups)
  local out = {}
  for _, row in ipairs(groups.rows()) do
    local last = out[#out]
    if row.id == nil then
      out[#out + 1] = "[" .. row.name .. "]"
    elseif row.group ~= nil then
      out[#out] = last:sub(1, -2) .. " " .. row.name .. "]"
    else
      out[#out + 1] = row.name
    end
  end
  return table.concat(out, " ")
end

-- A finished src/track/fights fight on boss of ticks and damage: Galeshot once, then Greater Ricochet ricochets
-- times.
local function fight(boss, ticks, damage, ricochets)
  local casts = { { 0, "GALESHOT" } }
  for i = 1, ricochets do
    casts[#casts + 1] = { 3 * i, "RICOCHET" }
  end
  return {
    name = boss,
    boss = true,
    ticks = ticks,
    damage = damage,
    casts = casts,
    abilities = { GALESHOT = { name = "Galeshot" }, RICOCHET = { name = "Greater Ricochet" } },
  }
end

-- Saved fights, oldest first: the best Vorago kill, a Raksha kill, then a slower Vorago kill.
function samples.fights()
  local saved = savedfights.load(fakeStore(), "c0000aaaa")
  saved.add(fight("Vorago", 500, 4300000, 2), "20:58")
  saved.add(fight("Raksha", 380, 3400000, 1), "21:03")
  saved.add(fight("Vorago", 570, 4100000, 4), "21:14")
  return saved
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
