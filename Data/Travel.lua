-- Housemate: how to reach each part of the world from your capital.
-- Source: Blizzard's own travel tables (WaypointNode, WaypointEdge and their
-- PlayerCondition, build 12.1.7.71586), the same data the game's map arrow uses.
-- Class hall spells and the two halls those tables leave out: warcraft.wiki.gg/wiki/Order_hall.
--
-- ns.Travel[faction][uiMapID] = { { text, at, note }, ... }
--   at: the step is done once you're on that map or one inside it (a list: any of them).
-- A place looks itself up first, then the map it sits in, up to its continent.
-- An empty list means your capital is already on that continent.
local _, ns = ...

local Alliance, Horde = {}, {}
ns.Travel = { Alliance = Alliance, Horde = Horde }

local function s(text, at, note) return { text = text, at = at, note = note } end
local function plus(route, ...)
    local out = {}
    for _, st in ipairs(route) do out[#out + 1] = st end
    for i = 1, select("#", ...) do out[#out + 1] = (select(i, ...)) end
    return out
end
local function both(maps, a, h)
    for _, m in ipairs(maps) do Alliance[m], Horde[m] = a, h or a end
end

local SW, ORG = "Stormwind portal room: %s portal", "Orgrimmar portal room: %s portal"
local EAST, WEST = "Stormwind, Eastern Earthshrine: %s portal", "Orgrimmar, Western Earthshrine: %s portal"
local function room(place, at, note) return { s(SW:format(place), at, note) }, { s(ORG:format(place), at, note) } end
local function shrine(maps, place)
    for _, m in ipairs(maps) do Alliance[m], Horde[m] = { s(EAST:format(place), m) }, { s(WEST:format(place), m) } end
end

-- Eastern Kingdoms and Kalimdor
Alliance[13], Horde[12] = {}, {}
Alliance[12] = room("Caverns of Time", 12)
Horde[13] = { s("Orgrimmar: zeppelin to Stranglethorn Vale", 13) }
for _, m in ipairs({ 14, 18, 21, 22, 23, 25, 26, 90, 217 }) do Horde[m] = { s("Orgrimmar: portal to Undercity", 13) } end
shrine({ 198 }, "Mount Hyjal"); shrine({ 249, 1527 }, "Uldum"); shrine({ 241 }, "Twilight Highlands")
shrine({ 203 }, "Vashj'ir"); shrine({ 207 }, "Deepholm"); shrine({ 244 }, "Tol Barad")
for _, m in ipairs({ 97, 103, 106 }) do Alliance[m] = { s(SW:format("the Exodar"), m) } end
for _, m in ipairs({ 57, 62 }) do
    Alliance[m] = { s("Stormwind: portal to Bel'ameth", { 2239, 57, 62 }), s("Bel'ameth: portal to Darkshore", { 62, 57 }) }
end

Horde[503] = { s("Enter Brawl'gar Arena in Orgrimmar", 503) }
Alliance[500] = { s("Stormwind, Dwarven District: enter the Deeprun Tram, down to Bizmo's Brawlpub", 500) }
-- Gilneas has no flight point, but it's on the same continent (and game map) as Stormwind, so your
-- own mount flies there. Without flying, the ship Moonlit Rose sails there from Amirdrassil
-- (warcraft.wiki.gg/wiki/Moonlit_Rose). Horde: the closest flight point is in Silverpine Forest (TaxiNodes 654).
-- from: you can start this step anywhere on that continent, not only in your capital.
Alliance[217] = { s("Use your flying mount: north along the coast from Stormwind to Gilneas", 217,
    "Can't fly? Stormwind portal to Bel'ameth, then the ship Moonlit Rose from Belanaar, on its north shore") }
Alliance[217][1].from = 13
-- already in Amirdrassil: the ship is right there
Alliance[217].near = { [2239] = { s("Belanaar, north shore of Amirdrassil: take the ship Moonlit Rose to Gilneas", 217) } }
Horde[217] = plus(Horde[217], s("Fly to The Forsaken Front, Silverpine Forest", 217), s("Use your flying mount: south over the Greymane Wall into Gilneas", 217))

-- The Burning Crusade's Eversong Woods, Ghostlands and Silvermoon City
for _, m in ipairs({ 94, 95, 110 }) do
    Alliance[m] = { s("Eastern Plaguelands: Thalassian Pass portal to Ghostlands", { 94, 95, 110 }) }
    Horde[m] = { s(ORG:format("Silvermoon (Burning Crusade)"), { 94, 95, 110 }) }
end

-- Outland, Northrend, Pandaria, Draenor
both({ 101 }, room("Shattrath", 101))
both({ 113 }, room("Dalaran, Crystalsong Forest", 113))
both({ 424 }, room("Jade Forest", 424))
both({ 572 }, room("Ashran", 572))
both({ 582 }, { s("Use your Garrison Hearthstone", 582) })
both({ 590 }, { s("Use your Garrison Hearthstone", 590) })

-- Broken Isles, Argus and the class halls
local bA, bH = room("Azsuna", 619)
both({ 619 }, bA, bH)
local dal = s("Fly to Dalaran", 627)
local function fromDalaran(map, text) both({ map }, plus(bA, dal, s(text, map)), plus(bH, dal, s(text, map))) end
both({ 627 }, plus(bA, dal), plus(bH, dal))
fromDalaran(628, "Dalaran: go down into the Underbelly")
fromDalaran(905, "Dalaran, Krasus' Landing: use the Lightforged Beacon to reach the Vindicaar")
fromDalaran(720, "Dalaran: portal to the Fel Hammer")
fromDalaran(702, "Dalaran: portal to the Netherlight Temple")
fromDalaran(24, "Dalaran: portal to the Sanctum of Light")
fromDalaran(695, "Dalaran, Krasus' Landing: leap into Skyhold")
fromDalaran(726, "Dalaran: portal to the Heart of Azeroth")
fromDalaran(717, "Dalaran, the Underbelly: portal to Dreadscar Rift")
fromDalaran(626, "Dalaran: enter the Hall of Shadows")
both({ 647 }, { s("Cast Death Gate to reach Acherus", 647) })
both({ 735 }, { s("Cast Teleport: Hall of the Guardian", 734) })
both({ 709 }, { s("Cast Zen Pilgrimage to reach the Temple of Five Dawns", 709) })

-- Kul Tiras, Zandalar, Nazjatar, Silithus
local kt, za = { s(SW:format("Boralus"), 876) }, { s(ORG:format("Zuldazar"), 875) }
Alliance[876], Horde[875] = kt, za
for m, place in pairs({ [862] = "Zuldazar", [863] = "Nazmir", [864] = "Vol'dun" }) do
    Alliance[m] = plus(kt, s("Boralus: take the Wind's Redemption to " .. place, m))
end
Alliance[875] = Alliance[862]
for m, place in pairs({ [895] = "Tiragarde Sound", [942] = "Stormsong Valley", [896] = "Drustvar" }) do
    Horde[m] = plus(za, s("Zuldazar: take the Banshee's Wail to " .. place, m))
end
Horde[876] = Horde[895]
Horde[1462] = plus(za, s("Zuldazar: take the sub to Mechagon", 1462))
Alliance[1355] = plus(kt, s("Boralus, Sanctum of the Sages: portal to Nazjatar", 1355))
Horde[1355] = plus(za, s("Zuldazar, Hall of Ancient Paths: portal to Nazjatar", 1355))
Alliance[81] = plus(kt, s("Boralus, Sanctum of the Sages: portal to Silithus", 81))
Horde[81] = {} -- same continent as Orgrimmar
local coh = s("Silithus, Magni's Encampment: use the Titan Translocator", 1473) -- wiki: Chamber of Heart
both({ 1473 }, plus(Alliance[81], coh), plus(za, s("Zuldazar, Hall of Ancient Paths: portal to Silithus", 81), coh))

-- Shadowlands and Dragon Isles
local shA, shH = room("Oribos", 1550, "may need unlocking")
both({ 1550 }, shA, shH)
local zm = s("Oribos, Ring of Transference: portal to Zereth Mortis", 1970)
both({ 1970 }, plus(shA, zm), plus(shH, zm))
local diA, diH = { s(SW:format("Valdrakken"), 1978) }, { s("Orgrimmar: portal to Valdrakken", 1978) }
both({ 1978 }, diA, diH)
Alliance[2239] = { s("Stormwind: portal to Bel'ameth", 2239) }
local zc, ed = s("Enter Zaralek Cavern through the tunnels", 2133), s("Valdrakken: portal to the Emerald Dream", 2200)
both({ 2133 }, plus(diA, zc), plus(diH, zc))
both({ 2200 }, plus(diA, ed), plus(diH, ed))

-- Khaz Algar
local kaA, kaH = { s("Stormwind: portal to Dornogal", 2274) }, { s("Orgrimmar: portal to Dornogal", 2274) }
both({ 2274 }, kaA, kaH)
for m, text in pairs({ [2346] = "Dornogal: teleporter to Undermine", [2406] = "Dornogal: teleporter to Undermine", [2371] = "Dornogal: take the Spatial Rift to K'aresh",
    [2369] = "Dornogal: speak to the Captain to journey to the Siren Isle" }) do
    local at = (m == 2346 or m == 2406) and { 2346, 2406 } or m
    both({ m }, plus(kaA, s(text, at)), plus(kaH, s(text, at)))
end

-- Quel'Thalas (Midnight)
local smA, smH = { s(SW:format("Silvermoon"), 2537) }, { s("Orgrimmar: portal to Silvermoon", 2537) }
both({ 2537 }, smA, smH)
for m, text in pairs({ [2413] = "Silvermoon: portal to Harandar", [2405] = "Silvermoon: portal to Voidstorm",
    [2599] = "Silvermoon: portal to Val", [2600] = "Silvermoon: portal to Naigtal",
    [2541] = "Silvermoon, Wayfarer's Rest: portal to the Arcantina" }) do
    local note = m == 2541 and "or use your Personal Key to the Arcantina" or nil
    both({ m }, plus(smA, s(text, m, note)), plus(smH, s(text, m, note)))
end
local gate = s("Coiled Isle: take the Gate of the Eastern Fang into the Vaults of Atal'Utek", 2509)
local tokka = s("Fly to Tokka's Landing, The Coiled Isle", 2512)
both({ 2509 }, plus(smA, tokka, gate), plus(smH, tokka, gate))

-- Neighborhoods and the Darkmoon Faire
Alliance[2352] = { s(SW:format("Founder's Point"), 2352) }
Horde[2351] = { s("Orgrimmar: portal to Razorwind Shores", 2351) }
-- the other faction's neighborhood: there's no portal, but a house there can be reached from the Housing Dashboard
Alliance[2351] = { s("Housing Dashboard: teleport to your house in Razorwind Shores", 2351) }
Horde[2352] = { s("Housing Dashboard: teleport to your house in Founder's Point", 2352) }
Alliance[407] = { s("Elwynn Forest, near Goldshire: Darkmoon Faire portal", 407) }
Horde[407] = { s("Mulgore, near Thunder Bluff: Darkmoon Faire portal", 407) }

-- The route above already ends in these places: no flight needed after it.
ns.ArriveIn = {}
for _, m in ipairs({ 24, 97, 103, 106, 111, 125, 217, 500, 582, 590, 622, 624, 626, 627, 628, 647, 720, 831, 885, 1161, 1164, 1165, 1670, 2112,
    2239, 2339, 2351, 2352, 2393 }) do ns.ArriveIn[m] = true end
ns.ArriveIn[2239] = "Alliance" -- the Horde has no portal to Bel'ameth

return ns.Travel
