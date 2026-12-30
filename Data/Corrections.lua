-- Known Blizzard catalog errors. Each entry needs evidence; remove it once Blizzard fixes the data.
local _, ns = ...
ns = ns or {}
ns.Corrections = {
    [2523] = { -- "Shu'halo Perspective" Painting
        hidePrice = true,
        reason = "Catalog price is a placeholder (9,999,999 gold followed by \"?\").",
        evidence = "Decor Probe catalog scans, both factions, 19 Dec 2026, build 12.1.7.71586",
    },
}
-- Zones that belong to one faction, for vendors whose own data says neutral.
-- Player housing neighborhoods: Founder's Point is the Alliance neighborhood,
-- Razorwind Shores the Horde one (confirmed in game, 19 Dec 2026).
ns.Corrections.zoneFaction = {
    ["Founder's Point"] = "Alliance",
    ["Razorwind Shores"] = "Horde",
}
-- Both neighborhoods sell to both factions (confirmed in game, 29 Dec 2026). Every other
-- vendor of the other faction shows its goods but doesn't sell them to you.
ns.Corrections.sellsToAll = { ["Founder's Point"] = true, ["Razorwind Shores"] = true }
-- true when a vendor of that faction, in that zone, won't sell to a character of faction mine
function ns.WontSell(faction, zone, mine)
    return (faction == "Alliance" or faction == "Horde") and (mine == "Alliance" or mine == "Horde")
        and faction ~= mine and not ns.Corrections.sellsToAll[zone or ""]
end
-- Catalog text -> the name the game uses for the same achievement.
ns.Corrections.nameAlias = {
    -- Catalog typo "Mangement"; the game's achievement name is spelled right.
    ["Prey: Anger Mangement (Nightmare)"] = "Prey: Anger Management (Nightmare)",
    -- evidence: Decor Probe 0.7 /dprobe hdg, 19 Dec 2026, build 12.1.7.71586
}
-- Neighborhood vendors that only come with one Endeavor (NeighborhoodInitiative
-- ID and Blizzard's own title). Source: Wowhead's Player Housing Endeavors guide
-- (guide 30608) and its decor list per Endeavor, checked against Blizzard's
-- catalog on 2026-12-22; titles from Blizzard's NeighborhoodInitiative table.
ns.Corrections.endeavorTitle = {
    [12] = "Candle Culture", [13] = "Friend of the Grummles", [15] = "Artistic Aid",
    [16] = "Reaching Beyond the Possible", [17] = "Moderate Mechanization",
    [18] = "Consortium Consternation", [19] = "Smell Sensation",
    [20] = "Every Bakar Has Its Day", [22] = "Knock-off Amani", [24] = "Vacation Season",
}
ns.Corrections.vendorEndeavor = {
    ["Timicky"] = 12, ["Brother Dovetail"] = 13, ["Hesta Forlath"] = 15,
    ["Hordranin"] = 16, ["Pascal-K1N6"] = 17, ["Aeeshna"] = 18, ["Harlowe Marl"] = 19,
    ["Roshai Lightstep"] = 20, ["Griftah"] = 22, ["Taifa"] = 24,
}
-- The Endeavor Milestone that unlocks each decor on its vendor (0 = sold from the
-- start), by recordID. Sources, checked against Blizzard's catalog on 2026-12-22:
-- Wowhead's Neighborhood Endeavors guide; and for Every Bakar Has Its Day, Candle
-- Culture and Vacation Season, Blizzard's own article "Undertake Four New Endeavors
-- in Your Neighborhood!" (news.blizzard.com 24296054).
-- That article puts the four Amani shrines under Milestone 3; Wowhead's later guide
-- and the item comments say 4, so 4 is stored.
ns.Corrections.decorMilestone = {
    -- Friend of the Grummles
    [8181] = 0, [8180] = 0, [2453] = 0, [8988] = 0, [8987] = 1, [2510] = 1, [8179] = 1, [2495] = 2, [4428] = 2, [4425] = 2, [4427] = 3, [8182] = 3, [4429] = 3, [8989] = 4, [4424] = 4,
    -- Artistic Aid
    [9420] = 0, [9477] = 0, [9478] = 0, [9419] = 0, [10273] = 1, [9421] = 1, [9422] = 2, [9476] = 3, [9423] = 3,
    -- Reaching Beyond the Possible
    [7696] = 0, [7695] = 0, [7668] = 0, [7697] = 0, [7693] = 1, [7698] = 1, [7699] = 2, [7700] = 2, [7694] = 3, [7692] = 3, [7691] = 4, [7701] = 4,
    -- Moderate Mechanization
    [10345] = 0, [10347] = 0, [10346] = 0, [10349] = 0, [10348] = 0, [10339] = 0, [10344] = 1, [10340] = 1, [10343] = 1, [10351] = 1, [10341] = 2, [10342] = 2, [10352] = 2, [10537] = 3, [10350] = 3, [10354] = 4, [10355] = 4,
    -- Consortium Consternation
    [14680] = 0, [14678] = 0, [14677] = 1, [14679] = 1, [14829] = 2, [14830] = 2, [14832] = 2, [14833] = 2, [14793] = 3, [14834] = 3, [14831] = 4, [14800] = 4,
    -- Smell Sensation
    [16229] = 0, [16232] = 0, [16315] = 0, [16237] = 0, [16234] = 1, [16230] = 1, [16236] = 2, [16962] = 2, [16231] = 3, [16227] = 3, [16235] = 3, [16228] = 4, [16233] = 4,
    -- Every Bakar Has Its Day
    [23177] = 0, [23180] = 0, [23182] = 0, [23178] = 0, [23176] = 1, [23181] = 1, [23183] = 1, [23186] = 2, [23184] = 2, [23550] = 2, [23551] = 3, [23179] = 3, [23548] = 3, [23549] = 4, [23185] = 4,
    -- Candle Culture (Color-Curious Candle has its own condition, below)
    [26619] = 0, [26614] = 0, [26938] = 0, [26618] = 1, [26936] = 1, [26937] = 1, [26939] = 2, [26621] = 2, [26787] = 2, [26788] = 3, [26789] = 3, [26785] = 3, [26786] = 4, [26617] = 4, [26613] = 4, [27167] = 0,
    -- Vacation Season (Beguiling Memories of the Sea needs an achievement instead)
    [26364] = 0, [26386] = 0, [26367] = 0, [26373] = 1, [26482] = 1, [26871] = 2, [26370] = 2, [26564] = 3, [26389] = 3, [26483] = 3, [26365] = 3, [26387] = 4, [26371] = 4, [26478] = 4, [27044] = 0,
    -- Knock-off Amani
    [22919] = 0, [22920] = 0, [22921] = 0, [22922] = 0, [22918] = 1, [22917] = 1, [15157] = 1, [15265] = 2, [22916] = 2, [22924] = 3, [10859] = 3, [22927] = 4, [23188] = 4, [22926] = 4, [22925] = 4,
}
-- Decor with its own condition, instead of a Milestone. The game can't tell addons
-- whether it's done, so it's shown as written. Source: the game's own text
-- (PlayerCondition 161234) and Wowhead comments on item 280513 (100 candles).
ns.Corrections.decorCondition = {
    [27167] = "Requires candle mastery: the neighborhood makes 100 Community Candles at the Candle Workshop",
}
-- Neighborhood vendors with a condition the game has no yes/no answer for.
-- Shown as written, never counted as met. Source: the same Wowhead guide.
ns.Corrections.vendorCondition = {
    ["Unquestionably Griftah"] = "Requires Milestone 4 of the Endeavor Knock-off Amani, once in that neighborhood",
    -- Blizzard Watch 2026-09-11 and Wowhead comments: he visits once it's complete
    ["Cousin Shortkaf"] = "Requires the Endeavor Friend of the Grummles completed, once in that neighborhood",
    ["Throska"] = "Requires the quest A Turtle Bade It to the Water, during the Endeavor Vacation Season",
}
-- Friendship reputations use their own ranks. Blizzard's catalog writes rank 5 as
-- "Friendly"; the game (and the reputation window) calls it "Good Friend".
-- Source: Blizzard's Faction and FriendshipRepReaction tables, build 12.1.7.71586.
local FRIEND = { "Stranger", "Acquaintance", "Buddy", "Friend", "Good Friend", "Best Friend" }
ns.Corrections.friendship = { [1273] = FRIEND, [1275] = FRIEND, [1280] = FRIEND, [1283] = FRIEND }
-- Reputation between two of those ranks (others: friendshipAt in Data/VendorFixes.lua). Source: Blizzard's
-- FriendshipRepReaction table (0, 8,400, 16,800 ... 42,000).
ns.Corrections.friendshipStep = 8400
-- The expansion of a reputation whose decor Blizzard tags with none.
-- Source: the group each sits under in Blizzard's Faction table, build 12.1.7.71586.
ns.Corrections.factionExpansion = {
    [1269] = "Mists of Pandaria", [1273] = "Mists of Pandaria", [1275] = "Mists of Pandaria", [1280] = "Mists of Pandaria",
    [1283] = "Mists of Pandaria", [1708] = "Warlords of Draenor", [1828] = "Legion", [2165] = "Legion",
    [2103] = "Battle for Azeroth", [2160] = "Battle for Azeroth", [2770] = "Midnight",
}
-- The word for a standing: a friendship rank, or Blizzard's own standing label.
function ns.StandingName(factionID, level)
    if not level then return nil end
    local f = factionID and ns.Corrections.friendship[factionID]
    return f and f[level] or _G["FACTION_STANDING_LABEL" .. level]
end
-- Reputations the catalog text leaves out, by item: { factionID, standing, name }.
-- Source: Blizzard's ItemSparse table (MinFactionID, MinReputation), build 12.1.7.71586.
ns.Corrections.itemRep = {
    [257394] = { 2156, 6, "Talanji's Expedition" }, -- Zandalari War Torch
}
-- Quests and achievements that Blizzard's catalog text and the stored list leave out,
-- by decor recordID. Found 2026-12-22 by comparing every decor with warcraft.wiki.gg
-- (2,382 decor pages, 248 vendor pages); IDs from Blizzard's Achievement table.
local LIGHT_AND_SHADOW = { a = { { 42117, "The War of Light and Shadow" } } }
local GILNEAS = { a = { { 19719, "Reclamation of Gilneas" } } }
local PAIN = { a = { { 62905, "Pain of Command" } } }
local SHOWDOWN = { a = { { 63384, "Prepared for a Showdown" } } }
ns.Corrections.needs = {
    [859] = GILNEAS, [860] = GILNEAS, [1795] = GILNEAS, [1826] = GILNEAS,
    [8874] = { a = { { 62186, "The Party Must Go On" } } },
    [18802] = PAIN, [25564] = PAIN, [25565] = PAIN,
    [25566] = SHOWDOWN, [25664] = SHOWDOWN, [25665] = SHOWDOWN,
    -- on sale while you're on the quest too, not only after it
    [9242] = { q = { { 92572, "Furniture Favor" } }, during = true },
}
for id = 9479, 9497 do ns.Corrections.needs[id] = LIGHT_AND_SHADOW end
ns.Corrections.needs[9629] = LIGHT_AND_SHADOW
-- One vendor's own condition; the decor's other vendors don't have it.
ns.Corrections.vendorNeeds = {
    ["Second Chair Pawdo"] = {
        [1861] = { 92577, "Dreamy Inspiration" }, [10962] = { 92578, "Draconic Decor" },
        [2433] = { 92580, "Spare A Chair" }, [4022] = { 92581, "Last Light" }, [5111] = { 92581, "Last Light" },
    },
}
-- Quests and achievements that give the decor, missing from the catalog text.
-- The vendor waits for these quests too (each item's tooltip line says so).
-- Sources: warcraft.wiki.gg quest pages; Blizzard's Achievement table ("Decor Reward").
ns.Corrections.rewardOf = {
    [934] = { "quest", 52122, "To Be Forsaken", "Horde" }, [1235] = { "quest", 42590, "Moozy's Reunion" },
    [1251] = { "quest", 42622, "Ceremonial Drums" }, [1801] = { "quest", 39117, "Shriek No More" },
    [1886] = { "quest", 38147, "Entangled Dreams" }, [1889] = { "quest", 40890, "The Tears of Elune" },
    [3869] = { "quest", 31230, "Welcome to Dawn's Blossom" }, [15741] = { "quest", 39487, "Crystal Fury" },
    [23706] = { "achievement", 63343, "Goal!" }, [24193] = { "achievement", 63343, "Goal!" }, [24194] = { "achievement", 63343, "Goal!" },
    [28350] = { "achievement", 63685, "BlizzCon 2026" },
}
-- Decor a vendor sells to one race only, by decor recordID: race IDs (ChrRaces).
-- Source: Blizzard's PlayerCondition table, build 12.1.7.71586, the text the vendor shows:
--   142159 "You must be a worgen and complete the achievement "Reclamation of Gilneas" to purchase this item."
--   142868 "Complete the quest "Honor of the Goddess" and be a night elf"
ns.Corrections.raceOnly = { [857] = { 22 }, [4423] = { 4 } }
-- The achievement itself also gives the decor, whatever your race
-- (Achievement table: "Decor Reward: Gilnean Celebration Keg").
ns.Corrections.anyRaceReward = { [857] = { 19719, "Reclamation of Gilneas" } }
-- Fallback names when the game's own race names aren't available.
local RACE = { [34] = "Dark Iron Dwarf", [4] = "Night Elf", [6] = "Tauren", [22] = "Worgen", [52] = "Dracthyr", [70] = "Dracthyr" }
function ns.RaceName(id)
    local i = C_CreatureInfo and C_CreatureInfo.GetRaceInfo and C_CreatureInfo.GetRaceInfo(id)
    return (i and i.raceName) or RACE[id]
end
function ns.RaceNames(ids)
    local out, seen = {}, {}
    for _, id in ipairs(ids) do
        local n = ns.RaceName(id)
        if n and not seen[n] then seen[n] = true; out[#out + 1] = n end
    end
    return table.concat(out, ", ")
end
-- Starting zones: a new character of that race only, nobody else can go (or go back).
-- The worgen one is game map 654 in Blizzard's UiMapAssignment table, not the Gilneas everyone visits.
ns.Corrections.startingZone = { [179] = 22, [180] = 22, [181] = 22, [182] = 22, [202] = 22, [1271] = 22 }
ns.Corrections.startingZoneQuest = { ["Last Meal"] = 22, ["Ready to Go"] = 22 }
-- Where the storyline behind an achievement starts, by achievement ID and faction.
-- Source: warcraft.wiki.gg quest pages (78177 and 78178 To Gilneas).
ns.Corrections.achievementStart = {
    [19719] = {
        Alliance = { quest = 78177, title = "To Gilneas", giver = "Genn Greymane", map = 84, x = 35.8, y = 28.3 },
        Horde = { quest = 78178, title = "To Gilneas", giver = "Calia Menethil", map = 21, x = 43.6, y = 73.2 },
    },
}
-- A price icon the catalog text gives without an ID -> the item it is.
-- 897133 is Keepsake Corruption: a bag item from the weekly quest Cursed Keepsake
-- (98204) that disappears at the weekly reset. Several currencies share the icon.
-- Source: in game, 2026-12-22; ItemSparse and Wowhead item 274481.
ns.Corrections.iconItem = { ["ABILITY_TITANKEEPER_CORRUPTIONDOT"] = 274481, ["897133"] = 274481 }
-- Items that don't outlive the weekly reset: a saved count from before it is 0.
ns.Corrections.weeklyItem = { [274481] = true }
-- One line under a vendor's price, when the game doesn't say where the price comes from.
ns.Corrections.vendorHint = {
    ["Cursed Keepsake"] = "Keepsake Corruption comes from the weekly quest Cursed Keepsake and is lost at the weekly reset",
}
-- Weekly quests that give decor: how they start (warcraft.wiki.gg quest pages).
ns.Corrections.questHint = {
    ["Cursed Keepsake"] = "Starts at the Cursed Keepsake itself, in your neighborhood, once a week",
    ["A Curated Gift"] = "This quest is offered on its own in your neighborhood, once a week",
}
-- Legion class hall quartermasters: only their class can get to them.
-- Source: Blizzard's class hall travel data and warcraft.wiki.gg/wiki/Order_hall.
ns.Corrections.vendorClass = {
    ["Quartermaster Ozorg"] = "DEATHKNIGHT", ["Falara Nightsong"] = "DEMONHUNTER", ["Amurra Thistledew"] = "DRUID",
    ["Skysea Wanderer"] = "DRUID", ["Outfitter Reynolds"] = "HUNTER", ["Jackson Watkins"] = "MAGE",
    ["Caydori Brightstar"] = "MONK", ["Eadric the Pure"] = "PALADIN", ["Meridelle Lightspark"] = "PRIEST",
    ["Kelsey Steelspark"] = "ROGUE", ["Flamesmith Lanying"] = "SHAMAN", ["Gigi Gigavoid"] = "WARLOCK",
    ["Quartermaster Durnolf"] = "WARRIOR",
}
-- The expansion each decor currency came out with, for the Currency filter. One
-- that isn't here (Community Coupons, Timewarped Badge, Honor, holiday tokens)
-- goes under Miscellaneous. Source: Blizzard's CurrencyTypes, CurrencyCategory
-- and ItemSparse tables, read 24 Dec 2026.
ns.Corrections.costExpansion = {
    currency = {
        [823] = "Warlords of Draenor", [824] = "Warlords of Draenor", -- Apexis Crystal, Garrison Resources
        [1155] = "Legion", [1220] = "Legion", [1508] = "Legion", -- Ancient Mana, Order Resources, Veiled Argunite
        [1560] = "Battle for Azeroth", [1710] = "Battle for Azeroth", [1803] = "Battle for Azeroth", -- War Resources, Seafarer's Dubloon, Echoes of Ny'alotha
        [1767] = "Shadowlands", [1813] = "Shadowlands", -- Stygia, Reservoir Anima
        [2003] = "Dragonflight", [2118] = "Dragonflight", [2657] = "Dragonflight", -- Dragon Isles Supplies, Elemental Overflow, Mysterious Fragment
        [2803] = "The War Within", [2815] = "The War Within", [3056] = "The War Within", -- Undercoin, Resonance Crystals, Kej
        [3316] = "Midnight", [3373] = "Midnight", [3377] = "Midnight", [3379] = "Midnight", -- Voidlight Marl, Angler Pearls, Unalloyed Abundance, Brimming Arcana
        [3392] = "Midnight", [3405] = "Midnight", [3448] = "Midnight", -- Remnant of Anguish, Field Accolade, Corrosive Coin
    },
    item = {
        [113681] = "Warlords of Draenor", [119293] = "Warlords of Draenor", -- Iron Horde Scraps, Secret of Draenor Enchanting
        [166846] = "Battle for Azeroth", [166970] = "Battle for Azeroth", [168327] = "Battle for Azeroth", -- Spare Parts, Energy Cell, Chain Ignitercoil
        [168832] = "Battle for Azeroth", [169610] = "Battle for Azeroth", -- Galvanic Oscillator, S.P.A.R.E. Crate
        [207026] = "Dragonflight", -- Dreamsurge Coalescence
        [225557] = "The War Within", [227673] = "The War Within", -- Sizzling Cinderpollen, "Gold" Fish
        [274481] = "Midnight", -- Keepsake Corruption
    },
}
-- Vendors the catalog lists under a quest name -> the city they stand in.
ns.Corrections.vendorZone = { ["Captain Donald Adams"] = "Orgrimmar" } -- catalog says "Rescue Koltira"
function ns.ClassName(class) return class and ((LOCALIZED_CLASS_NAMES_MALE and LOCALIZED_CLASS_NAMES_MALE[class]) or class) end
return ns.Corrections
