-- The ammo or spell in use as the ammo icon, the ammo text and the ammo stacks bar show it: each ammo's short name,
-- the buff bar icon that counts its stacks, the most it holds, the buff it earns at full and the debuff bar icon of the
-- cooldown before it builds stacks again, with the model built from what src/adapter reads and the buff and debuff bars
-- show. Pure data and logic.
local ammo = {}

-- Ammo RuneUI knows more of than its name, by item. short is the name on an icon, stacks the buff bar icon whose
-- label counts its stacks, as "30<br>(n)", max the most it holds, and earned the buff bar icon of the buff it gives at
-- full, with that buff's name and short name. cooldownItem is the item the debuff bar shows, labelled with seconds
-- left, while the ammo builds no stacks after its buff is earned. Deathspore's stacks, its free cast and its cooldown
-- show on the same item, the free cast and the cooldown with no count. A bar icon showing an item reads as minus the
-- item id, so those are given as items.
local LIST = {
  {
    item = id.Obj.EGWD_BIK_CRITICAL_ARROW,
    short = "Spore",
    stacksItem = id.Obj.EGWD_BIK_CRITICAL_ARROW_5,
    max = 12,
    earned = { item = id.Obj.EGWD_BIK_CRITICAL_ARROW_5, name = "Free ability", short = "Free" },
    words = "next cast",
    cooldownItem = id.Obj.EGWD_BIK_CRITICAL_ARROW_5,
  },
  {
    item = id.Obj.DINARROW_WEN,
    short = "Wen",
    stacks = id.Sprite.BUFF_ICON_WEN_ICY_CHILL,
    max = 10,
    earned = { sprite = id.Sprite.BUFF_ICON_WEN_PRECISION, name = "Icy Precision", short = "Icy" },
    words = "Icy Precision",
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

-- The model of what reads names, { item, name } for ammo or { icon, name } for a spell, or nil for neither.
-- buff(sprite) and debuff(sprite) give a buff or debuff bar icon's src/auras model or nil. Returns { icon, name, short,
-- count, max, earned, words, cooldown, cooldownFill }: icon is a sprite, or minus an item id; count and max are the
-- stacks, nil for ammo that counts none; earned is the buff earned at full as { text, fill } while it runs, when icon,
-- name and short are the buff's; words say what the earned buff does to the next hit or cast; cooldown is the debuff
-- bar's label of the time left before stacks build again, while it shows and the earned buff does not, when count is
-- 0, and cooldownFill the share of the cooldown left, or nil before its length is known.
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
  -- The earned buff's label is a time with no count, read as the game shows it, even once it reads as a count.
  local earned = kind.earned and kind.earned.sprite and buff(kind.earned.sprite)
  if earned ~= nil and earned.stacks == nil and earned.text ~= nil then
    model.icon, model.name, model.short = kind.earned.sprite, kind.earned.name, kind.earned.short
    model.earned = { text = earned.text, fill = earned.fill }
    model.count, model.words = kind.max, kind.words
    return model
  end
  local waiting = kind.cooldown and debuff(kind.cooldown)
  if waiting and waiting.text ~= nil then
    model.count, model.cooldown, model.cooldownFill = 0, waiting.text, waiting.fill
    return model
  end
  local counting = buff(kind.stacks)
  model.count = math.min(kind.max, counting and tonumber(counting.stacks) or 0)
  return model
end

-- The model the options window's previews draw: Deathspore with 7 of its 12 stacks, under its building buff's icon
-- where the client lacks the arrows' item.
local SPORE = itemID(id.Obj.EGWD_BIK_CRITICAL_ARROW)
ammo.SAMPLE = {
  icon = SPORE and -SPORE or id.Sprite.BUFF_ICON_WEN_ICY_CHILL,
  name = "Deathspore arrows",
  short = "Spore",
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
    return { key = ammo.KEY, name = ammo.NAME, short = "Ammo", initials = "", ready = true, empty = true, item = true }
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
    count = buff == nil and model.count ~= nil and tostring(model.count) or nil,
    buff = buff,
  }
end

-- The src/frames stack row the ammo stacks bar shows for model, an ammo.model, or nil for ammo with no stacks. While
-- the earned buff runs the row is full, in the next hit highlight, with its words, and while the cooldown runs it is
-- cooling, with as many blocks lit as the share of the cooldown left and its seconds as text, such as "28".
function ammo.row(model)
  if model == nil or model.max == nil then
    return nil
  end
  local earned = model.earned ~= nil
  local cooling = model.cooldown ~= nil
  return {
    key = "ammoStacks",
    count = cooling and math.ceil((model.cooldownFill or 1) * model.max) or model.count,
    max = model.max,
    gold = earned and model.max or 0,
    words = earned and model.words or nil,
    cooling = cooling or nil,
    text = model.cooldown,
  }
end

return ammo
