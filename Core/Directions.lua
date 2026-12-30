-- Housemate: how to get to a place, for either faction.
--   1. The way there from your capital: portals, boats and teleports, from
--      Blizzard's own travel tables (Data/Travel.lua).
--   2. Flight point: the nearest one, from Blizzard's taxi data, with whether
--      this character has discovered it.
--   3. The spot itself: the vendor, a dungeon or raid entrance, or the zone.
-- Another faction's offer gets that faction's route, labeled as such.
-- Nothing is guessed: a step we can't confirm is left out.

local _, ns = ...
local Directions = {}
ns.Directions = Directions

local function myFaction() return UnitFactionGroup("player") end

-- Every map from this one up: the map, the zone it's in, its continent...
local function chain(mapID)
    local out, guard = {}, 0
    while mapID and mapID > 0 and guard < 12 do
        local info = C_Map.GetMapInfo(mapID)
        if not info then break end
        out[#out + 1] = info
        mapID, guard = info.parentMapID, guard + 1
    end
    return out
end

-- The stored route to a map: its own, else that of the closest map around it.
local function route(mapID, faction)
    local list = ns.Travel and ns.Travel[faction]
    if not list then return nil end
    for _, info in ipairs(chain(mapID)) do
        if list[info.mapID] then return list[info.mapID] end
    end
    return nil
end

-- "Menethil Harbor, Wetlands" -> is that on this map? Blizzard lists the flight points
-- of the whole continent for every map, and names each one with its zone.
local function inZone(n, zone)
    local z = (n.name or ""):match(", ([^,]+)$")
    if not z then local p = n.position; return p.x >= 0 and p.x <= 1 and p.y >= 0 and p.y <= 1 end
    local function plain(t) return ((t or ""):lower():gsub("^the ", "")) end
    z, zone = plain(z), plain(zone)
    return zone ~= "" and (z:find(zone, 1, true) or zone:find(z, 1, true)) and true or false
end

-- The flight point to take. One in the vendor's own zone
-- wins unless another zone's is less than half as far. only = this zone's or none (you
-- already arrived there by portal or ship).
local function flightPoint(map, x, y, faction, only)
    if not (C_TaxiMap and C_TaxiMap.GetTaxiNodesForMap) then return nil end
    local ok, nodes = pcall(C_TaxiMap.GetTaxiNodesForMap, map)
    if not ok or type(nodes) ~= "table" then return nil end
    local info = C_Map.GetMapInfo(map)
    local zone = info and info.name
    local F = Enum and Enum.FlightPathFaction
    local other = F and (faction == "Horde" and F.Alliance or (faction == "Alliance" and F.Horde)) or nil
    local knownName = {}
    local function pick(own)
        local best, bestD, known, knownD
        for _, n in ipairs(nodes) do
            -- (test entries in Blizzard's list have names like "12.1 ..." or "... (QD)")
            local name = n.name or ""
            if n.position and n.position.x and n.position.y and (other == nil or n.faction ~= other) and not name:find("^%d+%.%d") and not name:find("%(%u%u+%)")
                and (not own or inZone(n, zone)) then
                local d = (n.position.x - x) ^ 2 + (n.position.y - y) ^ 2
                if not bestD or d < bestD then best, bestD = n, d end
                if not n.isUndiscovered then
                    knownName[name] = true
                    if not knownD or d < knownD then known, knownD = n, d end
                end
            end
        end
        -- a known flight point almost as close beats an undiscovered one
        if known and best and best.isUndiscovered and not knownName[best.name or ""] and knownD <= bestD * 2.25 then return known, knownD end
        return best, bestD
    end
    local here, hereD = pick(true)
    local n = here
    if not only then
        local any, anyD = pick(false)
        if any and (not here or anyD * 4 < hereD) then n = any end
    end
    if not n then return nil end
    -- the same place can be listed twice (phases, factions): known if any copy is
    return { name = n.name, position = n.position, isUndiscovered = n.isUndiscovered and not knownName[n.name or ""] }
end

-- Steps for a vendor location { map, x, y (0-100) } in zone name `zone`.
-- Returns a list of { text, known = true|false|nil, note } (empty when we can't say anything).
-- The plan stays the same while you travel; steps you've done get checked off.
local function playerAt(mapID)
    if not (mapID and C_Map.GetPlayerMapPosition) then return nil end
    local ok, pos = pcall(C_Map.GetPlayerMapPosition, mapID, "player")
    if ok and pos and pos.x then return pos.x, pos.y end
    return nil
end

local HOME = { Alliance = { map = 84, name = "Stormwind" }, Horde = { map = 85, name = "Orgrimmar" } }
-- cities where the vendor is a short trip away: no flight once you're inside
local INSIDE = { [84] = true, [85] = true, [87] = true, [88] = true, [89] = true, [90] = true }
local function continentOf(mapID)
    for _, info in ipairs(chain(mapID)) do
        if Enum.UIMapType and info.mapType == Enum.UIMapType.Continent then return info.mapID end
    end
    return nil
end
-- Stored routes start in your capital. true when you still have to get there first.
local function awayFromHome(loc, way, reached, on, faction)
    local home = HOME[faction]
    if not home or faction ~= myFaction() or on[home.map] or on[loc.map] or reached > 0 then return false end
    if #way > 0 and way[1].from then return not on[way[1].from] end
    if #way > 0 then return way[1].text:sub(1, #home.name) == home.name end
    local dest = continentOf(loc.map)
    return dest ~= nil and dest == continentOf(home.map) and not on[dest]
end

function Directions.For(loc, zone, faction)
    local steps = {}
    if not (loc and loc.map) then return steps end
    local mine = myFaction()
    faction = faction or mine
    local on = {} -- every map you're standing on
    for _, info in ipairs(chain(C_Map.GetBestMapForUnit and C_Map.GetBestMapForUnit("player"))) do on[info.mapID] = true end
    local px, py = playerAt(loc.map) -- where you are on that map, if you're on it
    -- 1. the way there
    local way = route(loc.map, faction) or {}
    for m, closer in pairs(way.near or {}) do if on[m] then way = closer end end
    local reached = (on[loc.map] or px ~= nil) and #way or 0
    for i, st in ipairs(way) do
        for _, m in ipairs(type(st.at) == "table" and st.at or { st.at }) do
            if on[m] and i > reached then reached = i end
        end
    end
    local away = awayFromHome(loc, way, reached, on, faction)
    if away then steps[1] = { text = "Go to " .. HOME[faction].name } end
    for i, st in ipairs(way) do
        steps[#steps + 1] = { text = st.text, note = st.note, done = i <= reached }
    end
    -- 2. flight point: done once you're closer than the flight point is
    local ends = ns.ArriveIn[loc.map]
    if loc.x and not (#way > 0 and (ends == true or ends == faction)) and not (INSIDE[loc.map] and on[loc.map])
        and not (away and loc.map == HOME[faction].map) then
        -- a route made for this very map already brings you into the zone
        local arrived = #way > 0 and ns.Travel[faction][loc.map] ~= nil
        local n = flightPoint(loc.map, loc.x / 100, loc.y / 100, faction, arrived)
        if n and n.name then
            local done = false
            if px and n.position then
                local vx, vy = loc.x / 100, loc.y / 100
                local dMe = (px - vx) ^ 2 + (py - vy) ^ 2
                local dFp = (n.position.x - vx) ^ 2 + (n.position.y - vy) ^ 2
                done = dMe <= dFp * 1.2 + 0.0004
            end
            local known -- the game only knows your own faction's flight points
            if faction == mine then known = not n.isUndiscovered end
            steps[#steps + 1] = { text = "Fly to " .. n.name, known = known, done = done }
        end
    end
    return steps
end

-- The same spot in TomTom, when the player has it: their arrow, next to
-- Blizzard's pin. Only Housemate's own last waypoint is replaced.
local tomtomPoint
local function tomtom(loc, name)
    local TT = _G.TomTom
    if not (type(TT) == "table" and TT.AddWaypoint) then return false end
    if tomtomPoint and TT.RemoveWaypoint then pcall(TT.RemoveWaypoint, TT, tomtomPoint) end
    tomtomPoint = nil
    local ok, point = pcall(TT.AddWaypoint, TT, loc.map, loc.x / 100, loc.y / 100,
        { title = name or loc.pin or "Housemate", from = "Housemate", persistent = false })
    tomtomPoint = ok and point or nil
    return tomtomPoint ~= nil
end

-- Blizzard's own map pin on the vendor, super-tracked (the same as placing a pin
-- on the map), and TomTom's when it's installed. name = the waypoint's title there.
function Directions.Track(loc, name)
    if not (loc and loc.map and loc.x) then return false end
    local too = tomtom(loc, name)
    local ok, done = pcall(function()
        if C_Map.CanSetUserWaypointOnMap and not C_Map.CanSetUserWaypointOnMap(loc.map) then return false end
        local point = UiMapPoint and UiMapPoint.CreateFromCoordinates(loc.map, loc.x / 100, loc.y / 100)
        if point and C_Map.SetUserWaypoint(point) ~= false and C_SuperTrack then C_SuperTrack.SetSuperTrackedUserWaypoint(true) end
        return point ~= nil
    end)
    return (ok and done) or too
end

local function sameName(a, b)
    local function plain(n) return ((n or ""):lower():gsub("^the ", ""):gsub("[^%w]", "")) end
    return plain(a) == plain(b)
end

-- A dungeon or raid by name: its entrance on that zone's map, from Blizzard.
local function entrance(map, name)
    local EJ = C_EncounterJournal
    if not (map and name and EJ and EJ.GetDungeonEntrancesForMap) then return nil end
    local ok, list = pcall(EJ.GetDungeonEntrancesForMap, map)
    for _, e in ipairs(ok and type(list) == "table" and list or {}) do
        if e.position and sameName(e.name, name) then
            return { map = map, x = e.position.x * 100, y = e.position.y * 100 }
        end
    end
    return nil
end

local function pinnedOn(loc)
    if not (C_Map.HasUserWaypoint and C_Map.HasUserWaypoint()) then return false end
    local ok, wp = pcall(C_Map.GetUserWaypoint)
    return ok and wp and wp.uiMapID == loc.map or false
end

-- The full list of steps, the same everywhere (Catalog, Vendors, Reputation): the pin
-- first, so the map shows where you're headed, then the way there and a flight point.
-- Also returns the spot to pin, when there is one.
function Directions.Steps(loc, zone, name, faction, map)
    if loc and loc.map then
        local steps = Directions.For(loc, zone, faction)
        local tl = Directions.Timeline(loc, name)
        if tl then steps[#steps + 1] = tl end
        -- the last stretch, when the pin marks where the way in starts (Data/VendorFixes.lua)
        for _, t in ipairs(loc.after or {}) do steps[#steps + 1] = { text = t } end
        if loc.x then
            table.insert(steps, 1, { text = "Pin " .. (loc.pin or name or "the vendor") .. " on your map", done = pinnedOn(loc) })
            return steps, loc
        end
        if zone and zone ~= "" then steps[#steps + 1] = { text = "Go to " .. zone, done = Directions.InZone(zone) } end
        return steps
    end
    -- no spot: the dungeon or raid entrance, else the zone
    map = map or Directions.ZoneMap(zone)
    if not map then return {} end
    local door = entrance(map, zone)
    if door then
        local steps = Directions.For(door, zone, faction)
        table.insert(steps, 1, { text = "Pin the " .. zone:gsub("^[Tt]he ", "") .. " entrance on your map", done = pinnedOn(door) })
        return steps, door
    end
    -- a whole continent has no one flight point to name
    local info = C_Map.GetMapInfo(map)
    local wide = info and Enum.UIMapType and info.mapType <= Enum.UIMapType.Continent
    local steps = Directions.For({ map = map, x = not wide and 50 or nil, y = 50 }, zone, faction)
    steps[#steps + 1] = { text = "Go to " .. zone, done = Directions.InZone(zone) }
    return steps
end

function Directions.InZone(zone)
    return (GetZoneText and GetZoneText() == zone) or (GetSubZoneText and GetSubZoneText() == zone) or false
end

local CITY = { ["Stormwind City"] = "Alliance", ["Ironforge"] = "Alliance", ["Darnassus"] = "Alliance", ["The Exodar"] = "Alliance",
    ["Orgrimmar"] = "Horde", ["Thunder Bluff"] = "Horde", ["Undercity"] = "Horde" }

-- One offer (vendor, quest, drop, treasure...) -> { steps, spot, loc, zone, name, faction }
-- or nil when Blizzard names no place. faction is set only when the route is the
-- other faction's.
function Directions.ForOffer(o)
    if not o then return nil end
    -- a starting zone can't be visited: no way there to give
    if o.kind == "quest" and o.name and ns.Corrections.startingZoneQuest[o.name] then return nil end
    local mine = myFaction()
    local faction = o.faction or mine
    -- a neighborhood sells to both factions: your own way there
    if o.kind == "vendor" and o.faction and o.faction ~= mine then
        for _, z in ipairs(o.zones or {}) do if ns.Corrections.sellsToAll[z] then faction = mine end end
    end
    local sides = ns.Corrections.zoneFaction
    local letter = faction == "Horde" and "H" or "A"
    local names = {}
    for _, z in ipairs(o.zones or {}) do
        -- "Zul'Aman, Eversong Woods": several zones in one line
        if o.kind ~= "vendor" and not Directions.ZoneMap(z) and z:find(", ", 1, true) then
            for part in z:gmatch("[^,]+") do names[#names + 1] = strtrim(part) end
        else names[#names + 1] = z end
    end
    if #names == 0 and o.name and ns.PlaceOf[o.name] then names[1] = ns.PlaceOf[o.name] end
    local best, bestRank
    for i, z in ipairs(names) do
        local loc = o.kind == "vendor" and Directions.VendorLoc(o.name, z, faction) or nil
        local map = (o.kind == "quest" and o.name and ns.PlaceByQuest and ns.PlaceByQuest[o.name]) or Directions.ZoneMap(z)
        local side = (o.zoneFaction and o.zoneFaction[z]) or sides[z] or CITY[z]
        local wrong = (side and side ~= "Neutral" and side ~= faction) or (loc and loc.f and loc.f ~= "N" and loc.f ~= letter)
        if loc or map then
            -- an Endeavor vendor who's in your other neighborhood now: go there
            local away = o.kind == "vendor" and ns.Endeavor.Away(o.name, z) and #ns.Endeavor.Running((ns.Endeavor.ForVendor(o.name, z))) > 0
            local rank = (away and 60 or 0) + (wrong and (ns.Corrections.sellsToAll[z] and 50 or 100) or 0) + ((loc and loc.x) and 0 or 10) + i / 100
            if not bestRank or rank < bestRank then best, bestRank = { loc = loc, zone = z, map = map }, rank end
        end
    end
    if not best then
        -- Blizzard names no zone we can use, but we know where this vendor stands
        local loc = o.kind == "vendor" and Directions.VendorLoc(o.name, names[1], faction) or nil
        if not loc then return nil end
        best = { loc = loc, zone = names[1] or "" }
    end
    -- the only place there is belongs to the other faction: that faction's route
    if bestRank and bestRank >= 100 and not o.faction then faction = faction == "Horde" and "Alliance" or "Horde" end
    best.name = o.kind == "vendor" and o.name or nil
    best.steps, best.spot = Directions.Steps(best.loc, best.zone, best.name, faction, best.map)
    if faction ~= mine then best.faction = faction end
    return #best.steps > 0 and best or nil
end

-- How far away a route is, for picking the closest of several vendors: steps already
-- done cost nothing, a flight is shorter than a portal or a boat.
function Directions.Effort(r)
    if not r then return 1000 end
    local n = r.faction and 100 or 0
    for _, st in ipairs(r.steps) do
        if not st.done and not st.text:find("^Pin ") then n = n + (st.text:find("^Fly to ") and 1 or 2) end
    end
    return n
end

-- Spaces that never break a line: the mark stays with the last word before it.
local NBSP = "\194\160"
local STAY = NBSP .. NBSP
-- One line per step: "2.  Fly to X  known" (marks in the status colors).
function Directions.Lines(steps)
    local T = ns.Theme
    local out = {}
    local check = "|T" .. T.MEDIA .. "st_collected:14:14:0:0:64:64:0:64:0:64:111:220:162|t "
    for i, st in ipairs(steps) do
        if st.done then
            -- done: a green check and the step dimmed, so what's left stands out
            out[#out + 1] = check .. "|cff" .. ns.Theme.muted .. i .. ".  " .. st.text .. "|r"
        else
        local mark = ""
        if st.known == true then mark = STAY .. T.Color("good", "known")
        elseif st.known == false then mark = STAY .. T.Color("restrict", "not" .. NBSP .. "discovered")
        elseif st.note then mark = (#st.note > 40 and "\n" or "  ") .. "|cff" .. T.muted .. st.note .. "|r" end
        out[#out + 1] = i .. ".  " .. st.text .. mark
        end
    end
    return out
end

-- Moving around (new zone, landing, setting a pin) re-checks the steps.
local watch = CreateFrame("Frame")
for _, ev in ipairs({ "ZONE_CHANGED", "ZONE_CHANGED_NEW_AREA", "ZONE_CHANGED_INDOORS", "USER_WAYPOINT_UPDATED", "PLAYER_ENTERING_WORLD" }) do
    pcall(watch.RegisterEvent, watch, ev)
end
watch:SetScript("OnEvent", function()
    local f = _G.HousemateBrowser
    if f and f:IsShown() and ns.App and ns.App.RequestRefresh then ns.App.RequestRefresh() end
end)

-- Where a vendor stands: Housemate's vendor list, then what you saw yourself
-- at the merchant window, then the same vendor listed under a subzone
-- (e.g. "Shrine of Seven Stars" for "Vale of Eternal Blossoms"), your faction first.
function Directions.VendorLoc(name, zone, faction)
    if not name then return nil end
    local key = name .. "|" .. (zone or "")
    local learned = ns.App and ns.App.saved and ns.App.saved.learnedVendors
    local l = (ns.Vendors and ns.Vendors[key]) or (learned and learned[key])
    if l then return l end
    -- each neighborhood has its own copy of a vendor, at its own spot
    if zone and ns.Corrections.zoneFaction[zone] then return nil end
    local mine = ({ Alliance = "A", Horde = "H" })[faction or myFaction()]
    for _, list in ipairs({ ns.Vendors or {}, learned or {} }) do
        for k, v in pairs(list) do
            if k:sub(1, #name + 1) == name .. "|" and v.map then
                if v.f == mine or v.f == "N" or not v.f then return v end
            end
        end
    end
    return nil -- only the other faction's copy
end

-- A zone's map ID by its name (read once from Blizzard's map tree).
local zoneIndex
function Directions.ZoneMap(zone)
    if not zone or zone == "" then return nil end
    if ns.Places and ns.Places[zone] then return ns.Places[zone] end
    if not zoneIndex then
        zoneIndex = {}
        local ok, kids = pcall(C_Map.GetMapChildrenInfo, 946, Enum.UIMapType.Zone, true)
        for _, m in ipairs(ok and kids or {}) do
            if m.name and not zoneIndex[m.name] then zoneIndex[m.name] = m.mapID end
        end
        for name, t in pairs(ns.Timelines or {}) do if t.pastMap then zoneIndex[name] = t.pastMap end end
    end
    return zoneIndex[zone]
end

-- The continent a zone is on, in Blizzard's words ("Eastern Kingdoms"). nil when it's on none, or is one itself.
local continentName = {}
local CONTINENT = { ["Shadowforge City"] = 13 } -- inside Blackrock Depths, whose map hangs on no continent
function Directions.Continent(zone)
    if not zone or zone == "" then return nil end
    if not continentName[zone] then
        local id = CONTINENT[zone] or continentOf(Directions.ZoneMap(zone))
        local info = id and C_Map.GetMapInfo(id)
        continentName[zone] = info and info.name
    end
    return continentName[zone] ~= zone and continentName[zone] or nil
end

-- The expansion a zone came with, by the closest map around it.
local EXPANSION = { [12] = "Classic", [13] = "Classic", [101] = "Burning Crusade", [113] = "Wrath of the Lich King", [217] = "Cataclysm",
    [424] = "Mists of Pandaria", [572] = "Warlords of Draenor", [619] = "Legion", [875] = "Battle for Azeroth", [876] = "Battle for Azeroth",
    [1355] = "Battle for Azeroth", [1550] = "Shadowlands", [1978] = "Dragonflight", [2274] = "The War Within", [2537] = "Midnight",
    [2351] = "Midnight", [2352] = "Midnight" }
function Directions.ExpansionOf(zone)
    for _, info in ipairs(chain(Directions.ZoneMap(zone))) do
        if EXPANSION[info.mapID] then return EXPANSION[info.mapID] end
    end
    return nil
end

-- Zidormi: the vendor stands in a zone's older timeline.
function Directions.Timeline(loc, vendorName)
    if not (loc and loc.map and ns.Timelines) then return nil end
    local info = C_Map.GetMapInfo(loc.map)
    local t = info and ns.Timelines[info.name]
    if not (t and t.pastMap == loc.map) then return nil end
    local here = C_Map.GetBestMapForUnit and C_Map.GetBestMapForUnit("player")
    return {
        text = string.format("Talk to Zidormi at %s (%.1f, %.1f): go back to before %s",
            t.where, t.x, t.y, t.before),
        done = here == t.pastMap,
    }
end
