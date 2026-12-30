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

-- A vendor the catalog leaves out: { name, zone or zones, price }. A plain number is copper.
local EPIC, FOUNTAIN = { { "Dennia Silvertongue", "Silvermoon City", 50000000 } }, { { "Dennia Silvertongue", "Silvermoon City", 150000000 } }
local function dunMorogh(copper) return { { "Captain Stonehelm", "Dun Morogh", copper }, { "Dedric Sleetshaper", "Dun Morogh", copper } } end
local function gilneas(copper) return { { "Lord Candren", { "Darnassus", "Ruins of Gilneas" }, copper }, { "Ripley Kiefer", "Teldrassil", copper } } end
C.extraVendor = {
    [2115] = { { "Gronthul", "Razorwind Shores", 1000000 }, { "\"High Tides\" Ren", "Founder's Point", 1000000 } },
    [9149] = EPIC, [9150] = EPIC, [9151] = EPIC, [9152] = EPIC,
    -- Alliance's side of the Brawler's Guild: the catalog names only the Horde's sellers.
    -- Checked 2026-12-29: warcraft.wiki.gg (Quackenbush) and housing.wowdb.com.
    [12263] = { { "Quackenbush", "Bizmo's Brawlpub", 40000000 } },
    [10913] = { { "Quackenbush", "Bizmo's Brawlpub", 80000000 } },
    [14815] = { { "Quackenbush", "Bizmo's Brawlpub", 5000000 } },
    -- No source at all in the catalog text. From Blizzard's CollectableSourceVendorSparse and
    -- warcraft.wiki.gg, 2026-12-22 (dataset/decor-dataset.json).
    [2333] = dunMorogh(2500000), [2334] = dunMorogh(1500000), [8982] = dunMorogh(4500000),
    [2243] = dunMorogh(6000000), [11133] = dunMorogh(10000000),
    [1794] = gilneas(3500000), [1796] = gilneas(3000000),
    [15290] = { { "Agratha", "Razorwind Shores", 500000 }, { "Perry Winkles", "Founder's Point", 500000 } },
    [15851] = { { "Chel the Chip", "Voidstorm", { type = "currency", id = 3377, amount = 3200 } } },
    [1458] = FOUNTAIN, [1894] = FOUNTAIN, [2231] = FOUNTAIN, [4843] = FOUNTAIN,
}

-- Copies sold only to players who already got the decor once: promotions (the vendors'
-- pages), the Midnight Epic Edition, and one treasure whose tooltip has other words.
C.vendorAfter = { ["Tuuran"] = "promotion", ["Gabbi"] = "promotion", ["Dennia Silvertongue"] = "promotion" }
C.epicEdition = {}
for id, list in pairs(C.extraVendor) do if list[1][1] == "Dennia Silvertongue" then C.epicEdition[id] = true end end
ns.PurchaseLimits[2233] = { treasure = "Reliquary's Lost Paint Supplies" }

-- Sellers the catalog text leaves out. Blizzard's own seller table (CollectableSourceVendorSparse, build 12.1.7.71586)
-- lists them, checked 2026-12-29 against the vendors' pages on warcraft.wiki.gg. They charge the catalog's price.
local function also(records, ...)
    for _, r in ipairs(records) do
        local list = {} -- a new list: several decor share the old one
        for _, s in ipairs(ns.AlsoSoldBy[r] or {}) do list[#list + 1] = s end
        for _, s in ipairs({ ... }) do list[#list + 1] = s end
        ns.AlsoSoldBy[r] = list
    end
end
also({ 1998, 2242 }, { "Craw MacGraw", "Twilight Highlands" }, { "Breana Bitterbrand", "Twilight Highlands" })
also({ 766, 768, 2511, 2513, 2514, 2526 }, { "Solelo", "Stormwind City" }, { "Lonalo", "Orgrimmar" })
also({ 27607, 28453, 28631 }, { "Jocenna", "Suramar" })
also({ 11493 }, { "Kelsey Steelspark", "The Hall of Shadows" })
also({ 16036 }, { "Gabbi", "Orgrimmar" }, { "Tuuran", "Stormwind City" })
also({ 15597 }, { "Void Researcher Aemely", "Voidstorm" })
also({ 5564 }, { "Ranger Allorn", "Eversong Woods" })
also({ 15411 }, { "Rendron", "Silvermoon City" }, { "Jan'zel", "Zul'Aman" }, { "Kuvahn", "Zul'Aman" }, { "Zavahi", "Zul'Aman" },
    { "Zelina", "Zul'Aman" }, { "Leaf-Weaver Kulawah", "Harandar" })
-- the holiday vendors in the capitals and on the festival grounds
also({ 17297, 17298, 17299, 31353, 31434, 31570, 31580, 31581, 31582, 31583, 31584, 31618, 31619, 31620, 31621, 31622, 31623, 31624, 31625, 31626, 31627, 31824, 31825, 31826 }, { "T.J. Jinglepocket", "Ironforge" }, { "Max Copperpinch", "Orgrimmar" })
also({ 4157, 25666, 25672, 25673, 25674, 25675 }, { "Fay Stouthammer", "Dun Morogh" }, { "Dizzy Alechux", "Durotar" })
also({ 26011, 26012, 26016, 26052, 26053, 26880, 26881, 26883, 26884, 26885 }, { "Jack", "Elwynn Forest" }, { "Echo", "Tirisfal Glades" })
-- shop and promotion decor: copies for players who already got it once
local function copies(gold, richmond)
    local list = { { "Gabbi", "Orgrimmar", gold * 10000 }, { "Tuuran", "Stormwind City", gold * 10000 }, { "Dennia Silvertongue", "Silvermoon City", gold * 10000 } }
    if richmond then list[4] = { "Richmond", "Silvermoon City", gold * 10000 } end
    return list
end
C.vendorAfter["Richmond"] = "promotion"
C.extraVendor[12247], C.extraVendor[12248], C.extraVendor[15555] = copies(1000), copies(1000), copies(1000)
C.extraVendor[15553], C.extraVendor[15668], C.extraVendor[15669] = copies(500), copies(500), copies(500)
C.extraVendor[15554] = copies(750)
C.extraVendor[23706], C.extraVendor[24193], C.extraVendor[24194] = copies(5000, true), copies(5000, true), copies(5000, true)
-- where the new ones stand, and who can buy there
local function vendor(name, zone, map, x, y, f, exp, note)
    ns.Vendors[name .. "|" .. zone] = { map = map, x = x, y = y, f = f, exp = exp, note = note }
    ns.VendorFaction[name .. "|" .. zone] = WORD[f] or "Neutral"
    ns.VendorNotes[name .. "|" .. zone] = note
end
vendor("T.J. Jinglepocket", "Ironforge", 87, 33.8, 67.0, "A", "Classic", "Feast of Winter Veil only")
vendor("Max Copperpinch", "Orgrimmar", 85, 52.8, 77.5, "H", "Classic", "Feast of Winter Veil only")
vendor("Fay Stouthammer", "Dun Morogh", 27, 56.1, 36.6, "A", "Classic", "Brewfest")
vendor("Dizzy Alechux", "Durotar", 1, 40.3, 17.2, "H", "Classic", "Brewfest")
vendor("Richmond", "Silvermoon City", 2393, 39.3, 59.1, "N", "Midnight")
vendor("Jan'zel", "Zul'Aman", 2437, 45.3, 69.8, "N", "Midnight")
vendor("Zavahi", "Zul'Aman", 2437, 38.7, 23.7, "N", "Midnight")
vendor("Zelina", "Zul'Aman", 2437, 38.5, 22.4, "N", "Midnight")
vendor("Leaf-Weaver Kulawah", "Harandar", 2413, 53.7, 55.3, "N", "Midnight")

-- Holiday Decor Vendors: the same two come with every holiday and sell that holiday's decor
-- (warcraft.wiki.gg: Holly Twinklebright, Jolli Maxiboom, Holiday Hub).
C.holidayVendor = { ["Holly Twinklebright"] = "Founder's Point", ["Jolli Maxiboom"] = "Razorwind Shores" }
C.holidayOf = {}
for holiday, records in pairs({
    ["Brewfest"] = { 4157, 25675 },
    ["Hallow's End"] = { 26009, 26010, 26018, 26019, 26020, 26050, 26051, 26882, 26886, 26887, 26888, 26889 },
    ["Feast of Winter Veil"] = { 17298, 31353, 31434, 31581, 31582, 31584, 31620, 31622 },
}) do for _, r in ipairs(records) do C.holidayOf[r] = holiday end end
local function comesWith(name, zone, note)
    ns.Vendors[name .. "|" .. zone].note, ns.VendorNotes[name .. "|" .. zone] = note, note
end
for name, zone in pairs(C.holidayVendor) do comesWith(name, zone, "Brewfest, Hallow's End, Feast of Winter Veil") end
comesWith("Kay Stouthammer", "Founder's Point", "Brewfest")
comesWith("Fizz Alechux", "Razorwind Shores", "Brewfest")

-- Vendors who stand somewhere else than Housing Decor Guide says. From the positions in Blizzard's
-- seller table; where it has none or several, from what other sources agree on (checked 2026-12-29).
local function standsAt(key, x, y) local v = ns.Vendors[key]; v.x, v.y = x, y end
standsAt("Jackson Watkins|Hall of the Guardian", 44.8, 57.9)
standsAt("Ando the Gat|Liberation of Undermine", 43.3, 51.9)
standsAt("Falara Nightsong|The Fel Hammer", 57.0, 43.4)
standsAt("Victor Esquivias|Boralus", 73.6, 14.6)

-- The catalog text names the wrong seller: [recordID][name it says] = who really sells it, or false for
-- nobody. The same table, the vendors' pages and three other addons agree.
C.wrongSeller = { [18800] = { ["Void Researcher Anomander"] = false } }
for _, r in ipairs({ 25301, 25302, 25303, 25304, 25305, 25306, 27216 }) do C.wrongSeller[r] = { ["Dethelin"] = "Estelia Archtender" } end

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
-- Reputation levels the catalog text leaves out. Blizzard's ItemSparse table (MinReputation) has the
-- cities' levels; Captain Tokka's were checked against two other addons, 2026-12-29.
local function level(id, name, rank, records) for _, r in ipairs(records) do ns.PurchaseLimits[r] = { rep = { id, rank, name } } end end
level(47, "Ironforge", 5, { 2333, 2334 })
level(47, "Ironforge", 6, { 2243, 8982 })
level(47, "Ironforge", 7, { 11133 })
level(1134, "Gilneas", 6, { 1796 })
level(1134, "Gilneas", 7, { 1794 })
level(2773, "Captain Tokka", 2, { 25299, 25336 })
level(2773, "Captain Tokka", 3, { 26197 })
level(2773, "Captain Tokka", 4, { 25300, 26196 })
level(2773, "Captain Tokka", 5, { 25297 })
-- The Brawler's Guild has one reputation per faction, with the same ranks and rewards.
ns.PurchaseLimits[14815] = { rep = { 2766, 2, "Brawl'gar Arena" } }
ns.PurchaseLimits[12263] = { rep = { 2766, 5, "Brawl'gar Arena" } }
ns.PurchaseLimits[10913] = { rep = { 2766, 7, "Brawl'gar Arena" } }
C.allianceRep = { [2766] = { 2767, "Bizmo's Brawlpub" } }
ns.VendorFaction["Quackenbush|Bizmo's Brawlpub"] = "Alliance"
ns.Vendors["Quackenbush|Bizmo's Brawlpub"] = ns.Vendors["Quackenbush|Deeprun Tram"]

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
C.friendship[2767] = C.friendship[2766]
C.friendship[2773] = { "Stranger", "Doomed Sailor", "Cursed Angler", "Venom Trawler", "Bloodsworn Crew" }
C.factionExpansion[2773] = "Midnight"
-- Reputation at each of those ranks (FriendshipRepReaction), where it isn't friendshipStep per rank.
local COURT_AT, BRAWL_AT = { 0, 500, 1000, 1500, 2000, 2500 }, { 0, 1000, 2000, 3000, 4000, 5000, 6000, 7000 }
C.friendshipAt = { [2711] = COURT_AT, [2712] = COURT_AT, [2713] = COURT_AT, [2714] = COURT_AT,
    [2766] = BRAWL_AT, [2767] = BRAWL_AT, [2773] = { 0, 100, 2700, 5300, 8400 } }
return C
