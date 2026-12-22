-- The ammo or spell in use as the ammo icon and the ammo text show it, and each ammo's stacks as its own bar does: each
-- ammo's short name, the buff bar icon that counts its stacks, the most it holds, the buff it earns at full and the
-- debuff bar icon of the cooldown before it builds stacks again, with the model built from what src/adapter reads and
-- the buff and debuff bars show. Pure data and logic.
local ammo = {}

-- Ammo RuneUI knows more of than its name, by item. short is the name on an icon, bar the src/bardefs bar of its
-- stacks, stacks the buff bar icon whose label counts its stacks, as "30<br>(n)", max the most it holds, and earned the
-- buff bar icon of the buff it gives at full, with that buff's name, its short name, its name on the stacks bar and its
-- length in seconds. cooldownItem is the item the debuff bar shows, labelled with seconds left, while the ammo builds
-- no stacks after its buff is earned. Deathspore's stacks, its free cast and its cooldown show on the same item, the
-- free cast and the cooldown with no count. A bar icon showing an item reads as minus the item id, so those are given
-- as items.
local LIST = {
  {
    item = id.Obj.EGWD_BIK_CRITICAL_ARROW,
    short = "Spore",
    bar = "ammoStacks",
    stacksItem = id.Obj.EGWD_BIK_CRITICAL_ARROW_5,
    max = 12,
    earned = {
      item = id.Obj.EGWD_BIK_CRITICAL_ARROW_5,
      name = "Free ability",
      short = "Free",
      bar = "Free cast",
      seconds = 9,
    },
    cooldownItem = id.Obj.EGWD_BIK_CRITICAL_ARROW_5,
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

-- An item id as id.Obj gave it, or nil when the client lacks the name.
local function itemID(value)
  return type(value) == "number" and math.tointeger(value) or nil
end

-- LIST by item id, with each item buff and cooldown as its bar sprite. An entry whose item the client lacks is left
-- out.
local KINDS = {}
for _, kind in ipairs(LIST) do
  local item = itemID(kind.item)
  if item ~= nil then
    local stacksItem, earnedItem = itemID(kind.stacksItem), itemID(kind.earned and kind.earned.item)
    kind.stacks = kind.stacks or stacksItem and -stacksItem
    local cooldownItem = itemID(kind.cooldownItem)
    kind.cooldown = cooldownItem and -cooldownItem
    if kind.earned ~= nil then
      kind.earned.sprite = kind.earned.sprite or earnedItem and -earnedItem
    end
    KINDS[item] = kind
  end
end

-- "Ruby bolts (e)" -> "Ruby": an unknown ammo's or spell's short name, its first word.
local function firstWord(name)
  return name:match("^(%S+)") or name
end

-- The share of length seconds left on a bar label such as "7". Read from the label, as src/auras measures a buff that
-- shares its icon with its stacks, such as Deathspore's free cast, against the stacks' longer time.
local function share(text, length)
  return math.min(1, (tonumber(text) or length) / length)
end

-- How far kind, an ammo in LIST that counts stacks, has built, read from the buff and debuff bars alone, so it reads
-- the same with other ammo in use: count, and while its earned buff runs that buff's src/auras model, or while its
-- cooldown runs without it the cooldown's.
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

-- The model of what reads names, { item, name } for ammo or { icon, name } for a spell, or nil for neither.
-- buff(sprite) and debuff(sprite) give a buff or debuff bar icon's src/auras model or nil. Returns { icon, name, short,
-- bar, count, max, earned, cooldown }: icon is a sprite, or minus an item id; bar is the src/bardefs bar of its stacks
-- and count and max the stacks, nil for ammo that counts none; earned is the buff earned at full as { text, fill }
-- while it runs, when icon, name and short are the buff's; cooldown is the debuff bar's label of the time left before
-- stacks build again, while it shows and the earned buff does not, when count is 0.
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
  model.bar, model.count, model.cooldown = kind.bar, count, waiting and waiting.text
  if earned ~= nil then
    model.icon, model.name, model.short = kind.earned.sprite, kind.earned.name, kind.earned.short
    model.earned = { text = earned.text, fill = share(earned.text, kind.earned.seconds) }
  end
  return model
end

-- The model the options window's previews draw: Deathspore with 7 of its 12 stacks, under its building buff's icon
-- where the client lacks the arrows' item.
local SPORE = itemID(id.Obj.EGWD_BIK_CRITICAL_ARROW)
ammo.SAMPLE = {
  icon = SPORE and -SPORE or id.Sprite.BUFF_ICON_WEN_ICY_CHILL,
  name = "Deathspore arrows",
  short = "Spore",
  bar = "ammoStacks",
  count = 7,
  max = 12,
}

-- The cooldown key of the Ammo in use tile a cooldown bar can hold, and its name.
ammo.KEY = "AMMO_IN_USE"
ammo.NAME = "Ammo in use"

-- The src/cooldowns tile model of the Ammo in use tile for model, an ammo.model or nil. It is always ready, counts the
-- stacks, and shows the earned buff's time, or the cooldown before stacks build again, as its running buff. It is an
-- item tile, and with no ammo or spell an empty, dimmed one.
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
  local buff = nil
  if model.earned ~= nil then
    buff = { sprite = model.icon, text = model.earned.text, fill = model.earned.fill }
  elseif model.cooldown ~= nil then
    buff = { sprite = model.icon, text = model.cooldown }
  end
  return {
    key = ammo.KEY,
    name = model.name,
    initials = model.short,
    short = model.short,
    icon = model.icon,
    item = true,
    ready = true,
    passive = true,
    count = buff == nil and model.count ~= nil and tostring(model.count) or nil,
    buff = buff,
  }
end

-- A timer's stack row: as many of kind's blocks lit as the share left of its length in seconds, at least one, with its
-- name and seconds as text, such as "Icy 7s".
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

-- The src/frames stack row of each ammo stack bar by its src/bardefs name, whatever ammo is in use: its stacks with the
-- ammo's name, gold at full; "buff" as its timer while the buff they earned runs; and "cooldown" while they cannot
-- build. buff and debuff are as ammo.model takes them, and inUse is the bar of the ammo in use, or nil. The rows of the
-- others are marked kept.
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
