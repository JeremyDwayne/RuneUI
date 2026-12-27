-- The short names players use for bosses, by the NPC's name as the game shows it. src/hud/nameplates and
-- src/hud/targetplate name a boss by its short name while the Short boss names setting is on. Kept by hand, one boss a
-- line.
local party = require("src/track/party")

local SHORT = {
  ["General Graardor"] = "Graardor",
  ["Commander Zilyana"] = "Zilyana",
  ["K'ril Tsutsaroth"] = "K'ril",
  ["Nex: Angel of Death"] = "Nex",
  ["Zamorak, Lord of Chaos"] = "Zamorak",
  ["Kerapac, the bound"] = "Kerapac",
  ["Raksha, the Shadow Colossus"] = "Raksha",
  ["Hermod, the Spirit of War"] = "Hermod",
  ["Amascut, the Devourer"] = "Amascut",
  ["Rasial, the First Necromancer"] = "Rasial",
  ["Vermyx, Brood Mother"] = "Vermyx",
  ["Kezalam, the Wanderer"] = "Kezalam",
  ["Nakatra, Devourer Eternal"] = "Nakatra",
  ["Telos, the Warden"] = "Telos",
  ["TzKal-Zuk"] = "Zuk",
  ["TzTok-Jad"] = "Jad",
  ["Seiryu the Azure Serpent"] = "Seiryu",
  ["Masuta the Ascended"] = "Masuta",
  ["Taraket the Necromancer"] = "Taraket",
  ["The Ambassador"] = "Ambassador",
  ["The Magister"] = "Magister",
  ["Kal'Ger the Warmonger"] = "Kal'Ger",
  ["Beastmaster Durzag"] = "Durzag",
  ["Dagannoth Rex"] = "Rex",
  ["Dagannoth Prime"] = "Prime",
  ["Dagannoth Supreme"] = "Supreme",
  ["Ahrim the Blighted"] = "Ahrim",
  ["Dharok the Wretched"] = "Dharok",
  ["Guthan the Infested"] = "Guthan",
  ["Karil the Tainted"] = "Karil",
  ["Torag the Corrupted"] = "Torag",
  ["Verac the Defiled"] = "Verac",
  ["Akrisae the Doomed"] = "Akrisae",
  ["Linza the Disgraced"] = "Linza",
}

-- name as the list matches it: src/track/party's key without commas and colons, so case, the game's other spaces and
-- a comma the game leaves out do not matter.
local function key(name)
  return (party.key(name):gsub("[,:]", ""))
end

local BY_KEY = {}
for full, short in pairs(SHORT) do
  BY_KEY[key(full)] = short
end

local bossnames = {}

-- The short name of the NPC named name, or name itself when the list has none.
function bossnames.short(name)
  return BY_KEY[key(name)] or name
end

-- Whether bar, the name on the game's boss bar, is that of the boss named name, or of a pair it is in, such as
-- Zemouregal & Vorkath. bar is nil while no boss bar shows.
function bossnames.onBar(bar, name)
  return bar ~= nil and key(bar):find(key(bossnames.short(name)), 1, true) ~= nil
end

return bossnames
