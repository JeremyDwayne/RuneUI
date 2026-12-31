-- The textures a bar can have over its colour, each a picture from the game that repeats without a seam. LIST has them
-- in menu order: size is how many units one repeat is wide and tall, and rgb the picture's average colour, by which
-- src/ui/paint tints it to keep a bar's hue. sprite is nil for one the client lacks.
local id = require("src/data/gameids")

local textures = {}

-- How strongly one can show, in percent, and how strongly each starts.
textures.STRENGTH = { min = 5, max = 100, step = 5 }
textures.START = 10

-- stylua: ignore
textures.LIST = {
  { id = "worn", label = "Weathered", sprite = id.Sprite.BSLAY_2014_EFFECT_MAGIC_SCROLL, size = 64, rgb = 0xb8b8b8 },
  { id = "stoneTiles", label = "Stone tiles", sprite = id.Sprite.DOM2014_TILES_GREYSCALE, size = 64, rgb = 0x919191 },
  { id = "cutStone", label = "Cut stone", sprite = id.Sprite.CRESCENT_STONE_PATTERN, size = 64, rgb = 0x908b87 },
  { id = "cobblestone", label = "Cobblestone", sprite = id.Sprite.TUT5_QUARRY_FLOOR, size = 64, rgb = 0x8c8b87 },
  { id = "herringbone", label = "Herringbone", sprite = id.Sprite.PATTERNED_WOOD_FLOORING, size = 64, rgb = 0x956d5f },
  { id = "fur", label = "Fur", sprite = id.Sprite.ANIMAL_FUR_2, size = 64, rgb = 0xa7a6a6 },
  { id = "silk", label = "Silk", sprite = id.Sprite.SPIDER_COCOON, size = 128, rgb = 0xa09d89 },
  { id = "scales", label = "Dragon scale", sprite = id.Sprite.REPTILE_SCALE_TILED_1, size = 48, rgb = 0x856561 },
  { id = "armour", label = "Scale armour", sprite = id.Sprite.METAL_SCALE_ARMOUR, size = 64, rgb = 0x444444 },
  { id = "chainmail", label = "Chainmail", sprite = id.Sprite.Q200_CHAINMAIL, size = 48, rgb = 0x5e595f },
  { id = "ice", label = "Ice", sprite = id.Sprite.TPR_EGG_WEN_ENV, size = 64, rgb = 0x989898 },
  { id = "knotwork", label = "Knotwork", sprite = id.Sprite.DWARF_DECALS2, size = 48, rgb = 0x6e6e6e },
  { id = "swirls", label = "Elven swirls", sprite = id.Sprite.ELF_2014_PATTERNS_VAR1, size = 80, rgb = 0xb5b5b5 },
  { id = "water", label = "Water", sprite = id.Sprite.POH_AQUA_CAUSTICS, size = 64, rgb = 0x333333 },
  { id = "ribs", label = "Ribs", sprite = id.Sprite.AIF_OVERLAY_FRAME_DARKORANGESET_2, size = 10, rgb = 0x201007 },
}

return textures
