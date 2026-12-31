-- The colours the guided setup offers the HUD: the game's own, blue for the player's side against orange for the
-- target, or on the player's frame alone, the combat style's or one they pick. Pure: it saves through
-- src/settings/settings.
local party = require("src/track/party")
local style = require("src/settings/style")

local setuplooks = {}

local ORANGE = 0xc56a1a
-- A prayer bar that stands out from any combat style's colour over it.
local PALE = 0xc8ccd2
local STYLES = style.STYLE_COLOURS

-- What the player's own colour is until they pick one.
setuplooks.OWN = 0xdfe4ea

-- Each look in the order the setup lists them: swatches, the colours shown beside its name, and what it gives the
-- player, target and prayer colours and the party's cells, each Default when nil. The target's is its nameplate's too.
setuplooks.LIST = {
  { id = "game", label = "Game", swatches = { style.FRAME_COLOURS.player, style.FRAME_COLOURS.target } },
  {
    id = "blue",
    label = "Blue and orange",
    swatches = { style.find(style.COLOURS, "blue").rgb, ORANGE },
    player = "blue",
    target = ORANGE,
    prayer = PALE,
    party = "blue",
  },
  {
    id = "style",
    label = "Combat style",
    swatches = { STYLES.magic, STYLES.melee, STYLES.ranged, STYLES.necromancy },
    player = "style",
    prayer = PALE,
  },
  { id = "own", label = "Custom", swatches = {} },
}

-- Gives saved, src/settings/settings, the look id, with own as the player frame's colour under "own".
function setuplooks.apply(saved, id, own)
  local look = style.find(setuplooks.LIST, id)
  saved.setAppearance("playerColour", id == "own" and own or look.player)
  saved.setAppearance("targetColour", look.target)
  saved.setAppearance("targetPlateColour", look.target)
  saved.setAppearance("prayerColour", look.prayer)
  for _, tier in ipairs(party.TIERS) do
    saved.setPartyTier(tier.id, "colour", look.party or "default")
  end
end

return setuplooks
