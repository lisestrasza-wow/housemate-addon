-- Housemate: place names in Blizzard's decor sources -> the map to travel to.
-- Only names the game's zone list can't answer by itself: dungeons and raids (the zone
-- their entrance is in), areas inside a zone, and names two zones share.
-- Source: Blizzard's UiMap, JournalInstance and AreaTable tables, build 12.1.7.71586.
local _, ns = ...
ns.Places = {
    ["Acherus: The Ebon Hold"] = 647,
    ["Algeth'ar Academy"] = 2025, -- Thaldraszus
    ["Altar of Fangs"] = 2509, -- Vaults of Atal'Utek
    ["Antorus, the Burning Throne"] = 885, -- Antoran Wastes
    ["Arcantina"] = 2541,
    ["Auchindoun"] = 535, -- Talador
    ["Auchindoun, Talador"] = 535, -- Talador
    ["Blackrock Depths"] = 32, -- Searing Gorge
    ["Blackrock Spire"] = 36, -- Burning Steppes
    ["Bizmo's Brawlpub"] = 84, -- Stormwind City
    ["Boralus Harbor"] = 1161, -- Boralus
    ["Brawl'gar Arena"] = 85, -- Orgrimmar
    ["Chamber of Heart"] = 1473,
    ["Cinderbrew Meadery"] = 2248, -- Isle of Dorn
    ["Court of Stars"] = 680, -- Suramar
    ["Crucible of Storms"] = 942, -- Stormsong Valley
    ["Dalaran"] = 125,
    ["Dalaran Sewers"] = 628, -- Dalaran
    ["Darkflame Cleft"] = 2214, -- The Ringing Deeps
    ["Darkheart Thicket"] = 641, -- Val'sharah
    ["Deadmines"] = 52, -- Westfall
    ["Den of Nalorakk"] = 2437, -- Zul'Aman
    ["Dreadscar Rift"] = 717,
    ["Eversong Woods"] = 2395,
    ["Freehold"] = 895, -- Tiragarde Sound
    ["Frostwall"] = 590,
    ["Gilneas"] = 217, -- Ruins of Gilneas
    ["Hall of the Guardian"] = 735,
    ["Iron Docks"] = 543, -- Gorgrond
    ["Isle of Quel'Danas"] = 2424,
    ["Karazhan"] = 42, -- Deadwind Pass
    ["Khaz Algar"] = 2274,
    ["King's Rest"] = 862, -- Zuldazar
    ["Liberation of Undermine"] = 2346, -- Undermine
    ["Lunarfall"] = 582,
    ["Magisters' Terrace"] = 2424, -- Isle of Quel'Danas
    ["Maisara Caverns"] = 2437, -- Zul'Aman
    ["March on Quel'Danas"] = 2424, -- Isle of Quel'Danas
    ["Mardum, the Shattered Abyss"] = 720,
    ["Masters' Perch"] = 2405, -- Voidstorm
    ["Mechagon"] = 1462, -- Mechagon Island
    ["Murder Row"] = 2393, -- Silvermoon City
    ["Nagrand"] = 550,
    ["Naigtal"] = 2600,
    ["Neltharion's Lair"] = 650, -- Highmountain
    ["Neltharus"] = 2022, -- The Waking Shores
    ["Netherlight Temple"] = 702,
    ["Nexus-Point Xenas"] = 2405, -- Voidstorm
    ["Northshire"] = 37, -- Elwynn Forest
    ["Operation: Mechagon"] = 1462, -- Mechagon Island
    ["Oribos"] = 1670,
    ["Pit of Saron"] = 118, -- Icecrown
    ["Priory of the Sacred Flame"] = 2215, -- Hallowfall
    ["Ruby Life Pools"] = 2022, -- The Waking Shores
    ["Shadowfang Keep"] = 21, -- Silverpine Forest
    ["Shadowmoon Valley"] = 539,
    ["Shrine of the Storm"] = 942, -- Stormsong Valley
    ["Siege of Orgrimmar"] = 390, -- Vale of Eternal Blossoms
    ["Silvermoon City"] = 2393,
    ["Skyhold"] = 695,
    ["Skyreach"] = 542, -- Spires of Arak
    ["Sporefall"] = 2413, -- Harandar
    ["Stormshield"] = 588, -- Ashran
    ["Temple of Sethraliss"] = 864, -- Vol'dun
    ["Temple of Ula'tek"] = 2512, -- The Coiled Isle
    ["Temple of the Jade Serpent"] = 371, -- The Jade Forest
    ["The Blinding Vale"] = 2413, -- Harandar
    ["The Dreamgrove"] = 747,
    ["The Dreamrift"] = 2413, -- Harandar
    ["The Everbloom"] = 543, -- Gorgrond
    ["The Forbidden Reach"] = 2151,
    ["The Labyrinth of Kindo'Jan"] = 2512, -- The Coiled Isle
    ["The Maw"] = 1543,
    ["The Nexus"] = 114, -- Borean Tundra
    ["The Nighthold"] = 680, -- Suramar
    ["The Postmaster's Office, Dalaran"] = 627, -- Dalaran
    ["The Seat of the Triumvirate"] = 882, -- Eredath
    ["The Tidebound Grotto"] = 2512, -- The Coiled Isle
    ["The Venomous Abyss"] = 2512, -- The Coiled Isle
    ["The Voidspire"] = 2405, -- Voidstorm
    ["Tirisfal Glades"] = 18,
    ["Uldaman"] = 15, -- Badlands
    ["Vault of the Wardens"] = 630, -- Azsuna
    ["Vindicaar, Argus"] = 831, -- The Vindicaar
    ["Voidscar Arena"] = 2405, -- Voidstorm
    ["Warspear"] = 588, -- Ashran
    ["Windrunner Spire"] = 2395, -- Eversong Woods
    ["Zul'Aman"] = 2437,
}
-- The same name in two worlds, told apart by the quest it belongs to.
ns.PlaceByQuest = {
    ["Bringer of the Light"] = 627, -- Khadgar, Dalaran in the Broken Isles
}
-- Sources Blizzard lists without a zone -> the zone.
ns.PlaceOf = {
    ["Deadmines"] = "Deadmines", ["Ral'kala"] = "The Coiled Isle", ["Darkshore Rares"] = "Darkshore", ["Withered Army Training"] = "Suramar",
}
return ns.Places
