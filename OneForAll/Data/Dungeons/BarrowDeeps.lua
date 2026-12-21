local ADDON, FLT = ...

-- Barrow Deeps: announced Forever raid; boss names from the wowtbc.gg Forever
-- loot tables, story from Blizzard (BlizzCon 2026). Loot from the wowtbc.gg loot tables (10.12.2026, tools/dungeon-check/wowtbc_raids.py).
FLT.DUNGEON_REGISTRY["Barrow Deeps"] = {
    level = "60",
    location = "Mount Hyjal",
    description = "New Forever raid for 10 players, open since 9 December 2026: the barrow dens where the night elves keep their most dangerous prisoners, now touched by spreading corruption. One of its entrances lies on Mount Hyjal. The deepest part opens after the first five bosses with The Watchers' reputation and the Brooch of the Wardens; the loot of its bosses is not known yet.",
    icon = "Interface\\Icons\\INV_Misc_Bone_ElfSkull_01",
    quests = {},
    -- trash drops (wowtbc.gg raid loot tables, 10.12.2026)
    trashLoot = {
        {278992, "Barrow Bastion", "Off Hand, Shield", 4},
        {279511, "Rootsilk Cuffs", "Wrist, Cloth", 4},
        {279512, "Ring of Feral Hunger", "Finger", 4},
    },
    bosses = {
        {
            name = "Deepscar Matriarch",
            aliases = {"Deepscar Matriarch", "Chillhowl"}, -- (Chillhowl: its name in an early client build, its loot is "Chillhowl's Dominion")
            npcID = 259867, -- Wowhead Forever (tooltip API), from the user's list 10.12.2026
            displayID = 141938, displayCheck = true, -- user's list 10.12.2026, model checked in the client (CreatureDisplayInfo)
            loot = {
                {279493, "Chillhowl's Dominion", "Hands, Plate", 4},
                {278555, "Deepscar Knucklebreaker", "One-Hand, Mace", 4},
                {278611, "Legguards of Bitter Cold", "Legs, Mail", 4},
                {278657, "Deepwell Armguards", "Wrist, Plate", 4},
                {18204, "Eskhandar's Pelt", "Back", 4},
                {278607, "Auroral Epaulets", "Shoulder, Leather", 4},
                {278615, "Crown of the Hollow Queen", "Head, Cloth", 4},
                {278616, "Winterhide Cinch", "Waist, Leather", 4},
                {278656, "Snowrunners", "Feet, Mail", 4},
                {278666, "Crystalstring Hornbow", "Ranged, Bow", 4},
            },
        },
        {
            name = "Khalith the Dreadspinner",
            aliases = {"Khalith the Dreadspinner"},
            npcID = 259902, -- Wowhead Forever (tooltip API), from the user's list 10.12.2026
            displayID = 144154, -- told by the game (PlayerModel:SetCreature, user 10.12.2026)
            loot = {
                {278664, "Gallowsbough", "Two-Hand, Staff", 4},
                {278934, "Dreadspun Legwraps", "Legs, Cloth", 4},
                {278936, "Mask of the Dreadmother", "Head, Leather", 4},
                {278938, "Venomclasp Gauntlets", "Hands, Plate", 4},
                {278939, "The Hanging Thread", "Trinket", 4},
                {278942, "Gravesilk Mantle", "Shoulder, Mail", 4},
                {279496, "Broodweaver's Sabatons", "Feet, Plate", 4},
                {278659, "Webwoven Sash", "Waist, Cloth", 4},
                {278660, "Twin Fang Mantle", "Shoulder, Leather", 4},
                {278935, "Scarletfang Vest", "Chest, Leather", 4},
            },
        },
        {
            name = "Elder Tangleclaw",
            aliases = {"Elder Tangleclaw"},
            npcID = 259904, -- Wowhead Forever (tooltip API), from the user's list 10.12.2026
            displayID = 145087, -- told by the game (PlayerModel:SetCreature, user 10.12.2026)
            loot = {
                {278668, "The Tangleclaw", "Main Hand, Fist Weapon", 4},
                {278669, "Blackmaw Chopper", "Two-Hand, Axe", 4},
                {278958, "Greatbear Legguards", "Legs, Leather", 4},
                {278960, "Crown of the Blackmaw", "Head, Plate", 4},
                {278962, "Omenfur Pelt", "Back", 4},
                {278963, "Totem of Elders", "Relic, Totem", 4},
                {279497, "Warbelt of the Wildlord", "Waist, Mail", 4},
                {278947, "Hands of the Ancestors", "Hands, Leather", 4},
                {278959, "Skyhowl Spaulder", "Shoulder, Mail", 4},
                {278961, "Earthshaker Sabatons", "Feet, Plate", 4},
            },
        },
        {
            name = "Well of Sorrow",
            aliases = {"Well of Sorrow"},
            npcID = 259866, -- Wowhead Forever (tooltip API), from the user's list 10.12.2026
            displayID = 144287, -- told by the game (PlayerModel:SetCreature, user 10.12.2026)
            loot = {
                {278932, "Undertow Legplates", "Legs, Plate", 4},
                {278661, "Hexcalibur", "Two-Hand, Sword", 4},
                {278928, "Manaflow Bracers", "Wrist, Cloth", 4},
                {278929, "Moonmist Mask", "Head, Leather", 4},
                {278930, "Stillwater Striders", "Feet, Leather", 4},
                {278931, "Breastplate of the Drowned Moon", "Chest, Mail", 4},
                {278933, "Riptide Pendant", "Neck", 4},
                {279495, "Leggings of Overwhelming Power", "Legs, Cloth", 4},
                {278667, "Sorrow's Reflection", "Ranged, Wand", 4},
                {278927, "Purified Loop", "Finger", 4},
            },
        },
        {
            name = "Amethrax",
            aliases = {"Amethrax"},
            npcID = 259907, -- Wowhead Forever (tooltip API), from the user's list 10.12.2026
            displayID = 144670, displayCheck = true, -- user's list 10.12.2026, model checked in the client (CreatureDisplayInfo)
            loot = {
                {278914, "Crystalheart Skullcap", "Head, Mail", 4},
                {278918, "Gemcutter's Grips", "Hands, Mail", 4},
                {278920, "Talusguard Legplates", "Legs, Plate", 4},
                {278921, "Ring of Violet Diamonds", "Finger", 4},
                {278614, "Strataspike", "Two-Hand, Polearm", 4},
                {278658, "Crystalline Rampart", "Off Hand, Shield", 4},
                {278662, "Garb of Endless Gleam", "Chest, Cloth", 4},
                {278919, "Pulsewalker Boots", "Feet, Mail", 4},
                {279494, "Vambraces of Echoing Stone", "Wrist, Mail", 4},
                {278663, "Cabochon-Stitched Leggings", "Legs, Leather", 4},
            },
        },
        {
            name = "Del'lynar Songwood",
            aliases = {"Del'lynar Songwood"},
            npcID = 259911, -- Wowhead Forever (tooltip API), from the user's list 10.12.2026
            displayID = 142070, displayCheck = true, -- user's list 10.12.2026, model checked in the client (CreatureDisplayInfo)
            loot = {
                {279499, "Paradox Band", "Finger", 4},
                {278665, "Riftbite", "One-Hand, Axe", 4},
                {278671, "Parallax", "Two-Hand, Staff", 4},
                {278937, "Flickerstep Treads", "Feet, Mail", 4},
                {278940, "Circlet of Preserved Moments", "Head, Cloth", 4},
                {278941, "Songwood Grasps", "Hands, Leather", 4},
                {278943, "Bracers of Elsewhere", "Wrist, Mail", 4},
                {278945, "The Uncertain Circle", "Finger", 4},
                {278971, "Gloves of Distant Self", "Hands, Cloth", 4},
                {278975, "Inverted Stopwatch", "Trinket", 4},
            },
        },
        {
            name = "Ravus and Darlissa",
            aliases = {"Ravus and Darlissa", "Ravus", "Darlissa"},
            npcID = 259905, -- Wowhead Forever (tooltip API), from the user's list 10.12.2026
            displayID = 105317, displayCheck = true, -- user's list 10.12.2026, model checked in the client (CreatureDisplayInfo) - Ravus; Darlissa = NPC 259906, display 2834
            loot = {
                {279498, "Locket of Forbidden Love", "Neck", 4},
                {278556, "Sayaadstep Sandals", "Feet, Cloth", 4},
                {278670, "Edge of Obsession", "One-Hand, Dagger", 4},
                {278916, "Waistguard of Hidden Splendor", "Waist, Plate", 4},
                {278964, "Darlissa's Embrace", "Chest, Cloth", 4},
                {278965, "Lover's Guile", "Waist, Leather", 4},
                {278966, "Footpads of Secret Trysts", "Feet, Leather", 4},
                {278967, "Kilt of Eternal Devotion", "Legs, Mail", 4},
                {278968, "Mantle of Desire", "Shoulder, Plate", 4},
                {278969, "Idol of Primal Attraction", "Relic, Idol", 4},
                {279034, "Corrupted Gloves of the Warden", "Miscellaneous", 4},
                {279035, "Corrupted Gloves of the Sentinel", "Miscellaneous", 4},
                {279036, "Corrupted Gloves of the Harbinger", "Miscellaneous", 4},
            },
        },
        {
            name = "Sonya Darkhallow",
            aliases = {"Sonya Darkhallow"},
            npcID = 259912, -- Wowhead Forever (tooltip API), from the user's list 10.12.2026
            displayID = 142071, -- told by the game (PlayerModel:SetCreature, user 10.12.2026)
            loot = {
                {279503, "Talons of the Iron Raven", "Hands, Leather", 4},
                {278944, "Waistguard of the Inexorable", "Waist, Plate", 4},
                {278976, "Footpads of Final Judgment", "Feet, Cloth", 4},
                {278977, "Nightwarden Bindings", "Wrist, Leather", 4},
                {278978, "Bracers of Unending Watch", "Wrist, Mail", 4},
                {278979, "Warden's Resolve", "Chest, Plate", 4},
                {278980, "Hunter's Trophy", "Neck", 4},
                {278981, "Signet of Darkhallow", "Finger", 4},
                {279037, "Corrupted Leggings of the Warden", "Miscellaneous", 4},
                {279038, "Corrupted Leggings of the Sentinel", "Miscellaneous", 4},
                {279039, "Corrupted Leggings of the Harbinger", "Miscellaneous", 4},
                {269027, "Sonya's Darkened Glaive", "One-Hand, Sword", 4},
                {276786, "Quel'Shalla, the Perfect Darkness", "One-Hand, Sword", 4},
            },
        },
        {
            name = "Umbrinoth",
            aliases = {"Umbrinoth"},
            -- the hidden ninth boss (found 15.12.2026): a Pit Lord that comes when the raid brings Sonya Darkhallow back to life after
            -- her death; an optional challenge that is not tuned down (Blizzard 16.12.2026). Loot from the wowtbc.gg loot table 18.12.2026
            optional = true,
            loot = {
                {278613, "Pit Lord Pauldrons", "Shoulder, Plate", 4},
                {278655, "Felclaw Gauntlets", "Hands, Mail", 4},
                {278913, "Umbrinoth's Heart", "Neck", 4},
                {278924, "Mooncrusher Handguards", "Hands, Leather", 4},
                {278925, "Skullforged Pauldrons", "Shoulder, Mail", 4},
                {278946, "Deepburn Mantle", "Shoulder, Cloth", 4},
                {278951, "Darklash Girdle", "Waist, Mail", 4},
                {278956, "Doomseer Breastplate", "Chest, Plate", 4},
                {278970, "Legwraps of Gathering Flame", "Legs, Cloth", 4},
                {278988, "Legionmaster's Handgrips", "Hands, Mail", 4},
                {278678, "Drazhuul, Harvester of Empires", "Two-Hand, Polearm", 4},
                {278985, "Felbrand", "Main Hand, Sword", 4},
                {278608, "Demonhide Harness", "Chest, Leather", 4},
                {278917, "Drape of the Black March", "Back", 4},
                {278922, "Legion Commander Mantle", "Shoulder, Cloth", 4},
                {278923, "Grips of Tortured Worlds", "Hands, Cloth", 4},
                {278926, "Fallen World Girdle", "Waist, Plate", 4},
                {278986, "Defiance Waistcord", "Waist, Cloth", 4},
                {278990, "Left Tusk of Umbrinoth", "Trinket", 4},
                {280573, "Right Tusk of Umbrinoth", "Trinket", 4},
            },
        },
    },
}
