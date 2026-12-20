-- The ammo or spell in use as the ammo icon, the ammo text and the ammo stacks bar show it: each ammo's short name,
-- the buff bar icon that counts its stacks, the most it holds, and the buff it earns at full, with the model built
-- from what src/adapter reads and the buff bar shows. Pure data and logic.
local ammo = {}

-- Ammo RuneUI knows more of than its name, by item. short is the name on an icon, stacks the buff bar icon whose
-- label counts its stacks, as "30<br>(n)", max the most it holds, and earned the buff bar icon of the buff it gives at
-- full, with that buff's name and short name. Deathspore's stacks and its free cast show on the same item, the free
-- cast with no count. A buff bar icon showing an item reads as minus the item id, so those are given as items.
local LIST = {
  {
    item = id.Obj.EGWD_BIK_CRITICAL_ARROW,
    short = "Spore",
    stacksItem = id.Obj.EGWD_BIK_CRITICAL_ARROW_5,
    max = 12,
    earned = { item = id.Obj.EGWD_BIK_CRITICAL_ARROW_5, name = "Free ability", short = "Free" },
    words = "next cast",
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

-- LIST by item id, with each item buff as its buff bar sprite. An entry whose item the client lacks is left out.
local KINDS = {}
for _, kind in ipairs(LIST) do
  local item = itemID(kind.item)
  if item ~= nil then
    local stacksItem, earnedItem = itemID(kind.stacksItem), itemID(kind.earned and kind.earned.item)
    kind.stacks = kind.stacks or stacksItem and -stacksItem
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
-- buff(sprite) gives a buff bar icon's src/auras model or nil. Returns { icon, name, short, count, max, earned,
-- words }: icon is a sprite, or minus an item id; count and max are the stacks, nil for ammo that counts none; earned
-- is the buff earned at full as { text, fill } while it runs, when icon, name and short are the buff's; words say what
-- the earned buff does to the next hit or cast.
function ammo.model(reads, buff)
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
  local counting = buff(kind.stacks)
  model.count = math.min(kind.max, counting and tonumber(counting.stacks) or 0)
  return model
end

-- The src/frames stack row the ammo stacks bar shows for model, an ammo.model, or nil for ammo with no stacks. While
-- the earned buff runs the row is full, in the next hit highlight, with its words.
function ammo.row(model)
  if model == nil or model.max == nil then
    return nil
  end
  local earned = model.earned ~= nil
  return {
    key = "ammoStacks",
    count = model.count,
    max = model.max,
    gold = earned and model.max or 0,
    words = earned and model.words or nil,
  }
end

return ammo
