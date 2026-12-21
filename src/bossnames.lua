-- The short names players use for bosses, by the NPC's name as the game shows it. src/nameplates names a boss
-- by its short name while the Short boss names setting is on. Kept by hand, one boss a line.
local party = require("src/party")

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

-- Each short name by its full name as src/party keys a name, so case and the game's other spaces do not matter.
local BY_KEY = {}
for full, short in pairs(SHORT) do
  BY_KEY[party.key(full)] = short
end

local bossnames = {}

-- The short name of the NPC named name, or name itself when the list has none.
function bossnames.short(name)
  return BY_KEY[party.key(name)] or name
end

return bossnames
