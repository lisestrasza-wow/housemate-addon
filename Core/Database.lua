-- Housemate: fast lookups into Housemate_Data (one table per decor, keyed by decorID), the
-- only list of sellers, prices, requirements and patches. Read only. The schema is in
-- AGENTS.md. Everything here works with the data file missing or an entry missing: the
-- answer is then nil, never a guess.
local _, ns = ...
ns = ns or {}

local Database = {}
ns.Database = Database

local function data() return type(Housemate_Data) == "table" and Housemate_Data or nil end

function Database.Get(decorID)
    local d = data()
    return d and decorID and d[decorID] or nil
end

-- itemID -> decorID, built once, the first time someone asks.
local byItem
function Database.DecorIDForItem(itemID)
    if not byItem then
        byItem = {}
        for id, d in pairs(data() or {}) do if d.itemID then byItem[d.itemID] = id end end
    end
    return itemID and byItem[itemID] or nil
end
function Database.GetByItem(itemID) return Database.Get(Database.DecorIDForItem(itemID)) end

-- sources[].cat -> the Source filter it belongs to. Other words (like
-- "Catalog/DB2 Only") say nothing about how to get it, so they are left out.
local KIND = { Vendor = "vendor", Quest = "quest", Achievement = "achievement", Profession = "profession",
    Drop = "drop", Treasure = "treasure", Shop = "shop", Promotion = "promotion", Event = "event",
    Item = "item", Activity = "activity", Gather = "gather", Creature = "creature", ["Game Mode"] = "gameMode" }

-- { [kind] = first source of that kind }
function Database.Kinds(decorID)
    local out, d = {}, Database.Get(decorID)
    for _, s in ipairs(d and d.sources or {}) do
        local k = KIND[s.cat or ""]
        if k and not out[k] then out[k] = s end
    end
    if not (d and d.recipe) then out.profession = nil end -- gathered, not crafted: there is no recipe
    return out
end

-- The profession that crafts it, or nil.
function Database.Profession(decorID)
    local d = Database.Get(decorID)
    local p = d and d.recipe and d.recipe.prof
    return p ~= "" and p or nil
end

function Database.GoldOnly(decorID)
    local d = Database.Get(decorID)
    return d ~= nil and d.goldOnly == true
end

-- Blizzard's expansion tag IDs (DataTagInfo), the same on every game language.
-- The data file names an expansion or gives its number, 1 = Classic.
local EXPANSIONS = { "classic", "burning crusade", "wrath of the lich king", "cataclysm", "mists of pandaria",
    "warlords of draenor", "legion", "battle for azeroth", "shadowlands", "dragonflight", "the war within", "midnight" }
local FIRST_TAG = 99
function Database.ExpansionTag(decorID)
    local d = Database.Get(decorID)
    local exp = d and tostring(d.exp or ""):lower() or ""
    local n = tonumber(exp)
    for i, name in ipairs(EXPANSIONS) do
        if i == n or name == exp or "the " .. name == exp then return FIRST_TAG + i - 1 end
    end
    return nil
end
function Database.IsExpansionTag(tagID)
    return type(tagID) == "number" and tagID >= FIRST_TAG and tagID < FIRST_TAG + #EXPANSIONS
end


---------------------------------------------------------------------------
-- Patches: the one each decor came with
---------------------------------------------------------------------------
local patches, patchIndex
local function readPatches()
    patches, patchIndex = {}, {}
    local function rank(p)
        local a, b, c = p:match("^(%d+)%.(%d+)%.?(%d*)")
        return (tonumber(a) or 0) * 10000 + (tonumber(b) or 0) * 100 + (tonumber(c) or 0)
    end
    for _, d in pairs(data() or {}) do
        local p = d.added_patch
        if p and p ~= "" and not patchIndex[p] then patchIndex[p] = true; patches[#patches + 1] = p end
    end
    table.sort(patches, function(x, y) return rank(x) > rank(y) end)
    for i, p in ipairs(patches) do patchIndex[p] = i end
end
-- Every patch that added decor, newest first.
function Database.Patches()
    if not patches then readPatches() end
    return patches
end
function Database.PatchName(decorID)
    local d = Database.Get(decorID)
    return d and d.added_patch ~= "" and d.added_patch or nil
end
-- The place of its patch in Patches() (1 = newest), or nil.
function Database.PatchOf(decorID)
    if not patches then readPatches() end
    return patchIndex[Database.PatchName(decorID) or ""]
end

---------------------------------------------------------------------------
-- Vendors: where each one stands. "Name|Zone" is one place of a vendor:
--   { name, zone, map, x, y (0-100), f = "A"|"H"|"N", exp, npcID, pin, place, after = { steps }, class, races,
--     endeavorID, note = the event the vendor comes with, home = every place of the same vendor }
---------------------------------------------------------------------------
local WORD = { A = "Alliance", H = "Horde" }
local places, byName
local function readPlaces()
    places, byName = {}, {}
    local events = {}
    for _, d in pairs(data() or {}) do
        for _, s in ipairs(d.sources or {}) do
            if s.cat == "Vendor" then
                local g, first = s.gates or {}, nil
                for _, p in ipairs(s.places or {}) do
                    local key = s.name .. "|" .. p.zone
                    local v = places[key]
                    if not v then
                        v = { name = s.name, zone = p.zone, map = p.mapID, x = p.x, y = p.y, f = p.faction, exp = p.exp,
                            npcID = p.npcID, pin = p.pin, place = p.place, class = g.class, races = g.races, sellsToAll = s.sellsToAll }
                        v.home = { v }
                        places[key], events[v] = v, {}
                        byName[s.name] = byName[s.name] or {}
                        table.insert(byName[s.name], v)
                    end
                    v.alias = v.alias or s.alias
                    v.after = v.after or p.travelNote
                    v.endeavorID = v.endeavorID or g.endeavorID
                    -- only a race that everything the vendor sells asks for is the vendor's own
                    if v.races and not (g.races and g.races[1] == v.races[1]) then v.races = nil end
                    -- the same for an event: a vendor with other decor too is always there
                    if (s.event or "") == "" then v.always = true else events[v][s.event] = true end
                    -- the places of one source belong to one vendor
                    if first and first.home ~= v.home then
                        for _, x in ipairs(v.home) do table.insert(first.home, x); x.home = first.home end
                    end
                    first = first or v
                end
            end
        end
    end
    local function byZone(a, b) return a.zone < b.zone end
    for _, list in pairs(byName) do table.sort(list, byZone) end
    for _, v in pairs(places) do
        table.sort(v.home, byZone)
        local list = {}
        for e in pairs(events[v]) do list[#list + 1] = e end
        table.sort(list)
        if #list > 0 and not v.always then v.note = table.concat(list, ", ") end
    end
end
function Database.Places()
    if not places then readPlaces() end
    return places
end
function Database.Place(name, zone)
    return name and Database.Places()[name .. "|" .. (zone or "")] or nil
end
-- Every place of the vendors with this name.
function Database.PlacesOf(name)
    Database.Places()
    return byName[name or ""] or {}
end

---------------------------------------------------------------------------
-- Offers: the ways to get a decor, in the shape Core/Fixes.lua and Core/Evaluator.lua work with
---------------------------------------------------------------------------
local function reputationOf(o, rep)
    if rep.majorID then
        -- a few tracks call their levels ranks
        if ns.RankWord[rep.majorID] then o.renownMajorID, o.renown = rep.majorID, rep.name .. " Rank " .. rep.level
        else o.reputation = { name = rep.name, standing = "Renown " .. rep.level, majorID = rep.majorID } end
    else
        o.reputation = { name = rep.name, standing = ns.StandingName(rep.factionID, rep.level), level = rep.level, factionID = rep.factionID }
    end
end

local function zonesOf(s)
    local zones = {}
    for z in (s.zone or ""):gmatch("[^,]+") do zones[#zones + 1] = z:match("^%s*(.-)%s*$") end
    return zones
end

-- A new list each time, or nil when the data file doesn't have the decor.
function Database.Offers(decorID)
    local d = Database.Get(decorID)
    if not d then return nil end
    local out, given, races = {}, {}, nil -- races: the only ones any vendor sells it to
    local mine = UnitFactionGroup("player") == "Horde" and "H" or "A"
    for _, s in ipairs(d.sources or {}) do
        local g = s.gates or {}
        if (s.cat == "Quest" and not g.weekly) or s.cat == "Achievement" then given[s.cat .. s.name] = true end
        if s.cat == "Vendor" then
            if races == nil then races = g.races or false elseif not g.races then races = false end
        end
    end
    for _, s in ipairs(d.sources or {}) do
        local g = s.gates or {}
        local o = { kind = KIND[s.cat or ""] or "note", name = s.name, npcID = s.npcID, alias = s.alias,
            faction = WORD[s.faction or ""], sellsToAll = s.sellsToAll, cost = s.costs, races = g.races, weekly = g.weekly }
        if s.event and s.event ~= "" then o.availability = s.event
        elseif s.note then o.hint = s.note:gsub(" ; ", "\n") end
        if s.rep then reputationOf(o, s.rep) end
        if o.kind == "vendor" then
            local own = 0
            o.zones, o.zoneFaction = {}, {}
            for _, p in ipairs(s.places or {}) do
                -- where your own faction can buy comes first
                table.insert(o.zones, p.faction == mine and own + 1 or #o.zones + 1, p.zone)
                if p.faction == mine then own = own + 1 end
                o.zoneFaction[p.zone] = WORD[p.faction]
                if s.sellsToAll then o.side = WORD[p.faction] end
            end
            if not next(o.zoneFaction) then o.zoneFaction = nil end
            -- a reward its vendor sells once you've earned it: the reward's own line says so
            if g.achievement and not given["Achievement" .. g.achievement] then o.requiredAchievement, o.reqAchIDs = g.achievement, g.achIDs end
            if g.quest and not given["Quest" .. g.quest] then o.requiredQuest, o.reqQuestIDs = g.quest, g.questIDs end
            o.during, o.after, o.afterName, o.class, o.noteReq = g.during, g.after, g.afterName, g.class, g.condition
            o.covenant = g.covenant and { g.covenant.id, g.covenant.renown }
            if g.endeavorID then
                o.endeavorID, o.endeavor, o.milestone = g.endeavorID, ns.Corrections.endeavorTitle[g.endeavorID], g.milestone
            end
        else
            o.zones = zonesOf(s)
            -- a finished quest or achievement unlocks it at the vendor, for the races that can buy it
            if s.cat == "Quest" or s.cat == "Achievement" then o.races = o.races or races or nil end
            if s.cat == "Quest" then o.ids = g.questIDs or (s.questID and { s.questID })
            elseif s.cat == "Achievement" then o.ids = g.achIDs or (s.achID and { s.achID }) end
            if o.name == s.cat or o.kind == "shop" then o.name = nil end -- "Shop", "In-Game Shop": the kind says it
        end
        out[#out + 1] = o
    end
    return out
end

-- The quest or achievement IDs behind a title, by decor. kind = "quest" | "achievement"
function Database.IDsFor(decorID, kind, title, same)
    local d = Database.Get(decorID)
    for _, s in ipairs(d and d.sources or {}) do
        local g = s.gates or {}
        local id = kind == "quest" and s.questID or kind == "achievement" and s.achID
        if id and same(s.name, title) then return (kind == "quest" and g.questIDs or g.achIDs) or { id } end
        if g[kind] and same(g[kind], title) then return kind == "quest" and g.questIDs or g.achIDs or {} end
    end
    return {}
end
-- The Endeavor Milestone the decor waits for (0 = none), or nil.
function Database.Milestone(decorID)
    local d = Database.Get(decorID)
    for _, s in ipairs(d and d.sources or {}) do if s.gates and s.gates.milestone then return s.gates.milestone end end
    return nil
end

return Database
