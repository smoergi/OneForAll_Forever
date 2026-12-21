-- tools/dungeon-maps/npcs.py (CMaNGOS classic-db creature spawns, ranks and quest relations; GPL-3.0), do not edit by hand.
-- FLT.DUNGEON_MAP_NPCS[our dungeon] = { { npcID, name, kind ("r" rare / "q" quest giver / "o" object that starts or ends a quest, ID negative), u, v, level, starts, ends,
--   more = { { u, v }, ... } (a rare's other spawn points) } } - canvas yards like Data/DungeonMaps.lua
local _, FLT = ...
FLT.DUNGEON_MAP_NPCS = {
  ["Blackfathom Deeps"] = {
    { 4787, "Argent Guard Thaelrid", "q", 16747.7, 17598.3, 20, { 1200, 6561 }, { 1198 } },
  },
  ["Blackrock Depths"] = {
    { -164689, "Monument of Franclorn Forgewright", "o", 17305.6, 16541.6, 0, {  }, { 3802 } },
    { -164869, "Spectral Chalice", "o", 17311.2, 15842.1, 0, { 4083 }, { 4083 } },
    { 12944, "Lokhtos Darkbargainer", "q", 17252.5, 16154.1, 60, {  }, { 7604 } },
    { 9023, "Marshal Windsor", "q", 17292.2, 16750.3, 52, { 4322 }, {  } },
    { 9500, "Mistress Nagmara", "q", 17254.3, 16192.3, 54, { 4201 }, { 4201 } },
    { 8929, "Princess Moira Bronzebeard", "q", 17898.2, 15682.0, 58, {  }, { 4003, 4362 } },
  },
  ["Dire Maul: North"] = {
    { 14325, "Captain Kromcrush", "q", 16584.9, 16439.1, 61, { 7703 }, { 7703 } },
    { 14338, "Knot Thimblejack", "q", 16543.4, 16485.6, 50, { 5518, 5525 }, { 5518, 5525 } },
  },
  ["Gnomeregan"] = {
    { -142487, "The Sparklematic 5200", "o", 16903.5, 17586.0, 0, { 2951 }, { 2951 } },
    { 7850, "Kernobee", "q", 16913.5, 17685.5, 28, { 2904 }, {  } },
  },
  ["Lower Blackrock Spire"] = {
    { 10257, "Bijou", "q", 17617.8, 17077.9, 58, { 4982, 5001 }, { 4981, 4982, 5001 } },
    { 10799, "Warosh", "q", 17439.3, 17022.2, 60, { 4867 }, { 4867 } },
  },
  ["Ragefire Chasm"] = {
    { 11834, "Maur Grimtotem", "q", 17043.1, 17214.7, 14, { 5724 }, { 5722 } },
  },
  ["Razorfen Downs"] = {
    { -152097, "Belnistrasz's Brazier", "o", 16119.6, 14489.5, 0, {  }, { 3525 } },
    { 8516, "Belnistrasz", "q", 16336.1, 14456.0, 36, { 3525 }, { 3525 } },
  },
  ["Razorfen Kraul"] = {
    { 4510, "Heralath Fallowbrook", "q", 15277.2, 14879.9, 25, { 1142 }, {  } },
    { 4508, "Willix the Importer", "q", 15275.0, 14872.3, 27, { 1144 }, { 1144 } },
    { 4438, "Razorfen Spearhide", "r", 15421.9, 14860.7, "29-30", {  }, {  } },
  },
  ["Scarlet Monastery: Graveyard"] = {
    { 3981, "Vorrel Sengutz", "q", 15947.2, 15280.4, 8, { 1051 }, {  } },
  },
  ["Shadowfang Keep"] = {
    { 4444, "Deathstalker Vincent", "q", 14915.9, 17284.7, 21, {  }, { 1098 } },
  },
  ["Stratholme: Undead"] = {
    { -176631, "Menethil's Gift", "o", 20417.3, 13033.9, 0, {  }, { 5463 } },
    { 10917, "Aurius", "q", 20710.5, 13386.1, 60, { 5125 }, { 5125 } },
    { 10558, "Hearthsinger Forresten", "r", 20576.6, 13470.9, 57, {  }, {  }, more = { {20579.0,13386.4}, {20429.8,13373.7}, {20400.7,13382.9} } },
    { 10393, "Skul", "r", 20553.5, 13463.1, 58, {  }, {  } },
  },
  ["The Temple of Atal'Hakkar"] = {
    { -148836, "Altar of Hakkar", "o", 16971.9, 17487.5, 0, {  }, { 3446 } },
    { -148512, "Essence Font", "o", 17118.6, 17701.0, 0, {  }, { 3373 } },
    { -148838, "Idol of Hakkar", "o", 16972.3, 17542.9, 0, {  }, { 3447 } },
  },
  ["Uldaman"] = {
    { -131474, "The Discs of Norgannon", "o", 16768.4, 16904.8, 0, { 2278, 2279, 2280 }, { 2278 } },
    { 6906, "Baelog", "q", 16949.5, 17419.7, 41, { 2240 }, { 2398 } },
    { 6912, "Remains of a Paladin", "q", 16897.5, 17242.7, 35, { 2201 }, { 2200, 2284 } },
  },
  ["Upper Blackrock Spire"] = {
    { -179880, "Drakkisath's Brand", "o", 17352.9, 17025.0, 0, {  }, { 7761 } },
    { 10740, "Awbee", "q", 17487.1, 16996.1, 57, { 5160 }, {  } },
  },
}
