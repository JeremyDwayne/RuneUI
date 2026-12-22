-- Sample models and elements the HUD element specs share: ready cooldown tiles, a configured cooldown group, a
-- combat buffs row, the Asphyxiate channel, a combat buff with time left, a look from the default appearance
-- with changes, and ways to find a bar's marks and a label among the fake's components.
local fake = require("spec/support/fake_ui")
local bardefs = require("src/settings/bardefs")
local draw = require("src/ui/draw")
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
    tier.w, tier.h, tier.rows, tier.fill = size.w, size.h, size.rows or tier.rows, "rows"
    tier.tagPlace, tier.tagGrow, tier.labels = size.place or "in7", "row", party.defaultLabels()
  end
  for _, tier in pairs(out) do
    tier.showSelf = tier == out.raid
  end
  return out
end

-- Opens the colour popup of Player colour, the open Style page's first, turning the wheel until its row is in view.
function samples.pressPlayerColour()
  local viewport = samples.label("Font").parent.parent.parent
  local bg = fake.find(function(c, d)
    return d.parent == viewport and fake.hasHook(c, "ONSCROLLWHEEL")
  end)
  for _ = 1, 12 do
    fake.hook(bg, "ONSCROLLWHEEL", 1 / 6)
  end
  fake.pressText("Default")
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

-- A combat buffs row whose tooltip names nothing.
function samples.auraRow()
  return view.auraRow(fake.component(), view.AURA_STYLES.combatBuffs, view.tooltip(fake.component()), function()
    return {}
  end)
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

-- A src/settings/style look from the default appearance with changes, and resource bars with bars, { [name] = {
-- [field] = value } }, over their defaults. tiers are src/track/party tiers, its defaults when nil.
function samples.look(changes, bars, tiers)
  local appearance = {}
  for k, v in pairs(savedappearance.defaults()) do
    appearance[k] = v
  end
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

-- The shown label reading content, or nil.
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

function samples.label(content)
  return fake.find(function(_, d)
    return d.content == content
  end)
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

-- The shown hit area under the canvas text reading text, such as a colour popup chip's.
function samples.chip(text)
  for _, c in ipairs(fake.created) do
    for _, t in ipairs(c.texts or {}) do
      local tx, ty = c.x + t.x, c.y + t.y
      if t.text == text and fake.shown(c) then
        local hit = fake.find(function(h, d)
          return d.parent == c.parent
            and fake.hasHook(h, "ONCLICK")
            and fake.shown(h)
            and d.x <= tx
            and tx < d.x + d.width
            and d.y <= ty
            and ty < d.y + d.height
            and d.width < 200
        end)
        if hit then
          return hit
        end
      end
    end
  end
  error("no chip " .. text)
end

return samples
