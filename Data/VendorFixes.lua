-- Who can reach a vendor, who sells a decor, and what has to be done first, where the catalog
-- text and Housing Decor Guide's vendor list are wrong or say nothing. Hand-edited; every line
-- was checked on 2026-12-22 against the item's tooltip line, the vendor's page on
-- warcraft.wiki.gg and Blizzard's own tables (build 12.1.7.71586).
local _, ns = ...
local C = ns.Corrections

-- Listed as neutral, but they stand in a town of one faction, or their page says so.
local side = {
    ["Halenthos Brightstride"] = "H", ["Jeni"] = "H", ["Botanist Gril'ka"] = "H",
    ["Artificer Kallaes"] = "A", ["Sergeant De Vries"] = "A", ["Botanist Taania"] = "A", ["Fenwir"] = "A", ["Craw MacGraw"] = "A",
    ["Plugger Spazzring"] = "A", -- Dark Iron dwarves only (below)
}
local WORD = { A = "Alliance", H = "Horde" }
for key in pairs(ns.VendorFaction) do
    local f = side[key:match("^(.-)|") or ""]
    if f then ns.VendorFaction[key] = WORD[f] end
end
for key, v in pairs(ns.Vendors) do
    local f = side[key:match("^(.-)|") or ""]
    if f then v.f = f end
end

-- Shadowforge City inside Blackrock Depths: only Dark Iron dwarves can go to that bar. The
-- embassy is the closest spot with coordinates; the mole machine stands just outside it.
C.vendorZone["Plugger Spazzring"] = "Shadowforge City"
C.vendorRace = { ["Plugger Spazzring"] = { 34 } } -- ChrRaces 34 = Dark Iron Dwarf
ns.VendorFaction["Plugger Spazzring|Shadowforge City"] = "Alliance"
ns.Vendors["Plugger Spazzring|Searing Gorge"] = nil
ns.Vendors["Plugger Spazzring|Shadowforge City"] = { map = 84, x = 53.1, y = 15.3, f = "A", exp = "Classic",
    pin = "the Stormwind Embassy", place = "Stormwind City",
    after = { "Take the mole machine outside the embassy to Shadowforge City (or use your Mole Machine racial)", "Go up the ramp to the bar" } }

-- Vendors the catalog calls "World Vendors". They all charge the catalog's price.
local function sold(records, sellers) for _, r in ipairs(records) do ns.AlsoSoldBy[r] = sellers end end
sold({ 1354, 1355, 1413, 1414 }, { { "Ribchewer", "Frostwall" }, { "Elder Surehide", "Frostwall" }, { "Krixel Pinchwhistle", "Frostwall" },
    { "Tai'tasi", "Frostwall" }, { "Pyxni Pennypocket", "Frostwall" } })
-- (she stands in several Midnight zones; this is the one with a known spot)
sold({ 11323, 15484, 15489 }, { { "Chel the Chip", "Voidstorm" } })
sold({ 2241 }, { { "Thanthaldis Snowgleam", "Hillsbrad Foothills" } })
sold({ 26054 }, { { "Cordula Wolfgang", "Founder's Point" }, { "Echo", "Tirisfal Glades" }, { "Spew Gutsout", "Razorwind Shores" }, { "Jack", "Elwynn Forest" } })
sold({ 1326, 1352 }, { { "Moz'def", "Frostwall" }, { "Grun'lek", "Frostwall" } })
for _, n in ipairs({ "Elder Surehide", "Krixel Pinchwhistle", "Tai'tasi", "Pyxni Pennypocket", "Grun'lek" }) do ns.VendorFaction[n .. "|Frostwall"] = "Horde" end

-- A vendor the catalog leaves out, with its price in copper: { name, zone, copper }.
local EPIC, FOUNTAIN = { { "Dennia Silvertongue", "Silvermoon City", 50000000 } }, { { "Dennia Silvertongue", "Silvermoon City", 150000000 } }
C.extraVendor = {
    [2115] = { { "Gronthul", "Razorwind Shores", 1000000 }, { "\"High Tides\" Ren", "Founder's Point", 1000000 } },
    [9149] = EPIC, [9150] = EPIC, [9151] = EPIC, [9152] = EPIC,
    [1458] = FOUNTAIN, [1894] = FOUNTAIN, [2231] = FOUNTAIN, [4843] = FOUNTAIN,
}

-- Copies sold only to players who already got the decor once: promotions (the vendors'
-- pages), the Midnight Epic Edition, and one treasure whose tooltip has other words.
C.vendorAfter = { ["Tuuran"] = "promotion", ["Gabbi"] = "promotion", ["Dennia Silvertongue"] = "promotion" }
C.epicEdition = {}
for id, list in pairs(C.extraVendor) do if list[1][1] == "Dennia Silvertongue" then C.epicEdition[id] = true end end
ns.PurchaseLimits[2233] = { treasure = "Reliquary's Lost Paint Supplies" }

-- Quests, achievements and ranks the item's tooltip asks for.
local N = C.needs
N[9054] = { q = { { 48089, "Mountain Sounds" } } }
N[11905] = { q = { { 40230, "Oh, the Clawdacity!" } } }
N[1277] = { q = { { 83542, "Quick Gills for Gold Now" } } }
N[9267] = { q = { { 39801, "The Splintered Fleet" } } }
N[1900] = { q = { { 50783, "The Abyssal Council" } } }
N[676] = { a = { { 10698, "That's Val'sharah Folks!" } } }
N[11944] = { a = { { 19719, "Reclamation of Gilneas" } } }
N[7622] = { a = { { 42675, "Defending the Broken Isles III" } } }
ns.PurchaseLimits[12263] = { rep = { 2766, 5, "Brawl'gar Arena" } }

-- A covenant and its Renown: { covenant ID, Renown }.
C.covenant = { [756] = { 2, 65 } }
function ns.CovenantName(id)
    local d = C_Covenants and C_Covenants.GetCovenantData and C_Covenants.GetCovenantData(id)
    return (d and d.name) or ({ "Kyrian", "Venthyr", "Night Fae", "Necrolord" })[id]
end
-- Tracks whose levels Blizzard calls ranks, not Renown.
ns.RankWord = { [2742] = true, [2792] = true, [2796] = true, [2808] = true }
-- Renown tracks of a past season: a rank you did reach counts, one you didn't is never
-- counted against you, because no source says the vendor still asks for it.
C.pastSeason = { [2742] = true }

-- Conditions with no yes or no in the game, shown as written.
C.decorNote = { [26054] = "Requires defeating the Headless Horseman through the Group Finder" }
local TRADER = "Requires a Trading Post in your garrison. The trader there changes from day to day"
for n, t in pairs({
    ["Ribchewer"] = TRADER, ["Elder Surehide"] = TRADER, ["Krixel Pinchwhistle"] = TRADER, ["Tai'tasi"] = TRADER, ["Pyxni Pennypocket"] = TRADER,
    ["Kil'rip"] = "Requires a level 2 Trading Post in your garrison", ["Maaria"] = "Requires a level 2 Trading Post in your garrison",
    ["Vora Strongarm"] = "Requires a Frostwall Tavern in your garrison", ["Peter"] = "Requires a Lunarfall Inn in your garrison",
    ["Ayada the White"] = "Requires an Enchanter's Study in your garrison", ["Moz'def"] = "Requires a Barracks in your garrison",
    ["Grun'lek"] = "Requires a War Mill in your garrison",
}) do C.vendorCondition[n] = t end

-- Friendship ranks (FriendshipRepReaction) and the expansion of those reputations.
local COURT = { "Interloper", "Guest", "Socialite", "Trendsetter", "Host", "Luminary" }
for id = 2711, 2714 do C.friendship[id] = COURT; C.factionExpansion[id] = "Midnight" end
C.friendship[2766] = { "Rank 1", "Rank 2", "Rank 3", "Rank 4", "Rank 5", "Rank 6", "Rank 7", "Max Rank" }
return C
