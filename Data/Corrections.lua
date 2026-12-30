-- Housemate: words, ranks and rules the game doesn't give addons in one place. What each decor
-- costs, who sells it and what it needs is in Housemate_Data.lua, never here.
local _, ns = ...
ns = ns or {}
ns.Corrections = {}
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
-- Blizzard's titles of the Endeavors that bring a vendor (NeighborhoodInitiative table).
ns.Corrections.endeavorTitle = {
    [12] = "Candle Culture", [13] = "Friend of the Grummles", [15] = "Artistic Aid",
    [16] = "Reaching Beyond the Possible", [17] = "Moderate Mechanization",
    [18] = "Consortium Consternation", [19] = "Smell Sensation",
    [20] = "Every Bakar Has Its Day", [22] = "Knock-off Amani", [24] = "Vacation Season",
}
-- Friendship reputations use their own ranks. Blizzard's catalog writes rank 5 as
-- "Friendly"; the game (and the reputation window) calls it "Good Friend".
-- Source: Blizzard's Faction and FriendshipRepReaction tables, build 12.1.7.71586.
local FRIEND = { "Stranger", "Acquaintance", "Buddy", "Friend", "Good Friend", "Best Friend" }
ns.Corrections.friendship = { [1273] = FRIEND, [1275] = FRIEND, [1280] = FRIEND, [1283] = FRIEND }
-- Reputation between two of those ranks (others: friendshipAt, below). Source: Blizzard's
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
function ns.ClassName(class) return class and ((LOCALIZED_CLASS_NAMES_MALE and LOCALIZED_CLASS_NAMES_MALE[class]) or class) end
function ns.CovenantName(id)
    local d = C_Covenants and C_Covenants.GetCovenantData and C_Covenants.GetCovenantData(id)
    return (d and d.name) or ({ "Kyrian", "Venthyr", "Night Fae", "Necrolord" })[id]
end
-- Tracks whose levels Blizzard calls ranks, not Renown.
ns.RankWord = { [2742] = true, [2792] = true, [2796] = true, [2808] = true }
-- Renown tracks of a past season: a rank you did reach counts, one you didn't is never
-- counted against you, because no source says the vendor still asks for it.
ns.Corrections.pastSeason = { [2742] = true }

local C = ns.Corrections
-- Friendship ranks (FriendshipRepReaction) and the expansion of those reputations.
local COURT = { "Interloper", "Guest", "Socialite", "Trendsetter", "Host", "Luminary" }
for id = 2711, 2714 do C.friendship[id] = COURT; C.factionExpansion[id] = "Midnight" end
C.friendship[2766] = { "Rank 1", "Rank 2", "Rank 3", "Rank 4", "Rank 5", "Rank 6", "Rank 7", "Max Rank" }
C.friendship[2767] = C.friendship[2766]
C.friendship[2773] = { "Stranger", "Doomed Sailor", "Cursed Angler", "Venom Trawler", "Bloodsworn Crew" }
C.factionExpansion[2773] = "Midnight"
-- Reputation at each of those ranks (FriendshipRepReaction), where it isn't friendshipStep per rank.
local COURT_AT, BRAWL_AT = { 0, 500, 1000, 1500, 2000, 2500 }, { 0, 1000, 2000, 3000, 4000, 5000, 6000, 7000 }
C.friendshipAt = { [2711] = COURT_AT, [2712] = COURT_AT, [2713] = COURT_AT, [2714] = COURT_AT,
    [2766] = BRAWL_AT, [2767] = BRAWL_AT, [2773] = { 0, 100, 2700, 5300, 8400 } }
return C
