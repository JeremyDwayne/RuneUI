-- The ammo or spell in use, as the ammo icon, text and cooldown tile show it, and each ammo's stacks, as its own bar
-- does, built from what src/game/adapter reads and what the buff and debuff bars show. Pure data and logic.
local id = require("src/data/gameids")
local ids = require("src/data/ids")

local ammo = {}

-- Ammo RuneUI knows more of than its name. short is the name on an icon, bar the src/settings/bardefs bar of its
-- stacks, stacks the buff bar icon whose label counts them, as "30<br>(n)", and max the most it holds. earned is the
-- buff it gives at full, bar being its name on the stacks bar. cooldown is the debuff bar icon, labelled with seconds
-- left, while the ammo then builds no stacks. Deathspore shows all three on one icon, its free cast and its cooldown
-- with no count.
local LIST = {
  {
    item = id.Obj.EGWD_BIK_CRITICAL_ARROW,
    short = "Spore",
    bar = "ammoStacks",
    stacks = ids.item(id.Obj.EGWD_BIK_CRITICAL_ARROW_5),
    max = 12,
    earned = {
      sprite = ids.item(id.Obj.EGWD_BIK_CRITICAL_ARROW_5),
      name = "Free ability",
      short = "Free",
      bar = "Free cast",
      seconds = 9,
    },
    cooldown = ids.item(id.Obj.EGWD_BIK_CRITICAL_ARROW_5),
    cooldownSeconds = 30,
  },
  {
    item = id.Obj.DINARROW_WEN,
    short = "Wen",
    bar = "wenStacks",
    stacks = id.Sprite.BUFF_ICON_WEN_ICY_CHILL,
    max = 10,
    earned = {
      sprite = id.Sprite.BUFF_ICON_WEN_PRECISION,
      name = "Icy Precision",
      short = "Icy",
      bar = "Icy",
      seconds = 9,
    },
  },
  { item = id.Obj.DINARROW_FUL, short = "Ful" },
  { item = id.Obj.DINARROW_BIK, short = "Bik" },
  { item = id.Obj.DINARROW_JAS_DRAGONBANE, short = "Jas" },
  { item = id.Obj.DINARROW_JAS_DEMONBANE, short = "Jas" },
}

-- LIST by item id, without the ammo the client lacks.
local KINDS = {}
for _, kind in ipairs(LIST) do
  if kind.item ~= nil then
    KINDS[kind.item] = kind
  end
end

-- "Ruby bolts (e)" -> "Ruby": an unknown ammo's or spell's short name, its first word.
local function firstWord(name)
  return name:match("^(%S+)") or name
end

-- The share of length seconds left on a bar label such as "7". Read from the label, as src/track/bufftimes measures a
-- buff that shares its icon with its stacks, such as Deathspore's free cast, against the stacks' longer time.
local function share(text, length)
  return math.min(1, (tonumber(text) or length) / length)
end

-- How far kind, an ammo in LIST that counts stacks, has built, read from the buff and debuff bars alone, so it reads
-- the same with other ammo in use: count, and while its earned buff runs that buff's src/track/bufftimes model, or
-- while its cooldown runs without it the cooldown's.
local function progress(kind, buff, debuff)
  -- The earned buff's label is a time with no count, read as the game shows it, even once it reads as a count.
  local earned = kind.earned.sprite and buff(kind.earned.sprite)
  if earned ~= nil and earned.stacks == nil and earned.text ~= nil then
    return kind.max, earned
  end
  local waiting = kind.cooldown and debuff(kind.cooldown)
  if waiting and waiting.text ~= nil then
    return 0, nil, waiting
  end
  local counting = buff(kind.stacks)
  return math.min(kind.max, counting and tonumber(counting.stacks) or 0)
end

-- { icon, name, short, bar, count, max, earned, cooldown, cooldownSeconds } for what reads names, { item, name } for
-- ammo or { icon, name } for a spell, or nil for neither. buff(sprite) and debuff(sprite) give a bar icon's
-- src/track/bufftimes model or nil. Ammo that counts no stacks has no bar, count or max. While the buff earned at full
-- runs, earned is its { text, fill } and icon, name and short are the buff's. cooldown is the label of the time before
-- stacks build again, out of cooldownSeconds.
function ammo.model(reads, buff, debuff)
  if reads == nil or reads.name == nil then
    return nil
  end
  if reads.item == nil then
    return { icon = reads.icon, name = reads.name, short = firstWord(reads.name) }
  end
  local kind = KINDS[reads.item] or {}
  local model = { icon = -reads.item, name = reads.name, short = kind.short or firstWord(reads.name), max = kind.max }
  if kind.stacks == nil then
    return model
  end
  local count, earned, waiting = progress(kind, buff, debuff)
  model.bar, model.count = kind.bar, count
  if waiting ~= nil then
    model.cooldown, model.cooldownSeconds = waiting.text, kind.cooldownSeconds
  end
  if earned ~= nil then
    model.icon, model.name, model.short = kind.earned.sprite, kind.earned.name, kind.earned.short
    model.earned = { text = earned.text, fill = share(earned.text, kind.earned.seconds) }
  end
  return model
end

-- The models previews draw: Deathspore with 7 of its 12 stacks, under its building buff's icon where the client lacks
-- the arrows' item, the buff it earns at 12, and its cooldown after that.
ammo.SAMPLE = {
  icon = ids.item(id.Obj.EGWD_BIK_CRITICAL_ARROW) or id.Sprite.BUFF_ICON_WEN_ICY_CHILL,
  name = "Deathspore arrows",
  short = "Spore",
  bar = "ammoStacks",
  count = 7,
  max = 12,
}
ammo.SAMPLE_EARNED = setmetatable({
  name = "Free ability",
  short = "Free",
  count = 12,
  earned = { text = "7", fill = 0.8 },
}, { __index = ammo.SAMPLE })
ammo.SAMPLE_COOLING = setmetatable({ count = 0, cooldown = "21" }, { __index = ammo.SAMPLE })

-- The model the Ammo in use tile's previews draw for a combat style: a spell for magic, else ammo.SAMPLE.
function ammo.sample(style)
  if style == "magic" then
    return { icon = id.Sprite.SPELL_ANCIENT_MAGICKS_ICON_INCITE_FEAR, name = "Incite Fear", short = "Incite" }
  end
  return ammo.SAMPLE
end

-- The cooldown key of the Ammo in use tile a cooldown bar can hold, and its name.
ammo.KEY = ids.AMMO_KEY
ammo.NAME = "Ammo in use"

-- The src/track/cooldowns tile model of the Ammo in use tile for model, an ammo.model or nil. It counts the stacks,
-- shows the earned buff as its running buff, and cools down while stacks cannot build. It is an item tile, and with no
-- ammo or spell an empty, dimmed one.
function ammo.tile(model)
  if model == nil then
    return {
      key = ammo.KEY,
      name = ammo.NAME,
      short = "Ammo",
      initials = "",
      ready = true,
      empty = true,
      item = true,
      passive = true,
    }
  end
  local earned, waiting = model.earned, model.cooldown ~= nil
  return {
    key = ammo.KEY,
    name = model.name,
    initials = model.short,
    short = model.short,
    icon = model.icon,
    item = true,
    ready = not waiting,
    remaining = waiting and (tonumber(model.cooldown) or model.cooldownSeconds) or nil,
    cooldown = model.cooldownSeconds,
    passive = true,
    count = earned == nil and not waiting and model.count ~= nil and tostring(model.count) or nil,
    buff = earned and { sprite = model.icon, text = earned.text, fill = earned.fill },
  }
end

-- A timer's stack row: as many of kind's blocks lit as the share left of its length in seconds, at least one, with
-- its name and seconds as text, such as "Icy 7s".
local function timerRow(kind, label, length, timer, name)
  local seconds = label:match("^%d+$") and label .. "s" or label
  return {
    key = kind.bar,
    count = math.max(1, math.ceil(share(label, length) * kind.max)),
    max = kind.max,
    gold = 0,
    timer = timer,
    text = name .. " " .. seconds,
  }
end

-- The src/track/frames stack row of each ammo stack bar by its src/settings/bardefs name, whatever ammo is in use:
-- its stacks with the ammo's name, gold at full; "buff" as its timer while the buff they earned runs; and "cooldown"
-- while they cannot build. buff and debuff are as ammo.model takes them, and inUse is the bar of the ammo in use, or
-- nil. The rows of the others are marked kept.
function ammo.rows(buff, debuff, inUse)
  local rows = {}
  for _, kind in ipairs(LIST) do
    if kind.bar ~= nil then
      local count, earned, waiting = progress(kind, buff, debuff)
      if earned ~= nil then
        rows[kind.bar] = timerRow(kind, earned.text, kind.earned.seconds, "buff", kind.earned.bar)
      elseif waiting ~= nil then
        rows[kind.bar] = timerRow(kind, waiting.text, kind.cooldownSeconds, "cooldown", kind.short .. " wait")
      else
        local gold = count == kind.max and count or 0
        rows[kind.bar] = { key = kind.bar, count = count, max = kind.max, gold = gold, name = kind.short }
      end
      rows[kind.bar].kept = kind.bar ~= inUse or nil
    end
  end
  return rows
end

return ammo
