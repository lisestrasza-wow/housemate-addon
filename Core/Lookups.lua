-- Lookups: match names and IDs from the catalog text to live game data.
-- Pure logic. All game calls come in through `api`, so this runs offline in
-- tests and in game through a thin adapter.
--
-- api fields (any may be missing; a missing one means "can't check"):
--   currency(id)          -> { name, quantity, iconFileID, isAccountWide } | nil
--   itemCount(id)         -> number | nil
--   allFactions()         -> { {id, name, reaction}, ... }
--   majorFactions()       -> { {id, name, renown}, ... }
--   allCurrencies()       -> { {id, iconFileID}, ... }
--   fileIDFromPath(path)  -> number | nil
--   standingLabels        -> { [1] = "Hated", ..., [8] = "Exalted" } (Blizzard's own words)
--   renownPattern         -> Lua pattern capturing the level, default "^Renown (%d+)$"

local _, ns = ...
ns = ns or {}

local Lookups = {}
ns.Lookups = Lookups
Lookups.__index = Lookups

-- Names are compared case-insensitively, ignoring a leading "The ".
local function norm(name)
    if type(name) ~= "string" then return nil end
    name = name:lower():gsub("^%s+", ""):gsub("%s+$", "")
    return (name:gsub("^the%s+", ""))
end
Lookups.Normalize = norm

local function index(list)
    local byName = {}
    for _, row in ipairs(list or {}) do
        local key = norm(row.name)
        if key then
            byName[key] = byName[key] or {}
            table.insert(byName[key], row)
        end
    end
    return byName
end

function Lookups.New(api)
    local self = setmetatable({ api = api or {} }, Lookups)
    self:Refresh()
    return self
end

-- Rebuild the name indexes (call after login, or when lists change).
function Lookups:Refresh()
    local api = self.api
    self.factions = index(api.allFactions and api.allFactions() or nil)
    self.majors = index(api.majorFactions and api.majorFactions() or nil)
    self.iconToCurrency = nil -- built on first use
    self.standingLevel = {}
    for level, label in pairs(api.standingLabels or {}) do
        self.standingLevel[norm(label)] = level
    end
end

-- Result shape for every resolver:
--   { status = "unique", row = {...} } | { status = "ambiguous", rows = {...} } | { status = "none" }
local function pick(rows)
    if not rows or #rows == 0 then return { status = "none" } end
    if #rows == 1 then return { status = "unique", row = rows[1] } end
    return { status = "ambiguous", rows = rows }
end

function Lookups:Faction(name) return pick(self.factions[norm(name)]) end
function Lookups:MajorFaction(name) return pick(self.majors[norm(name)]) end

-- "Revered" -> { kind = "reaction", level = 7 } ; "Renown 22" -> { kind = "renown", level = 22 }
function Lookups:Standing(text)
    if type(text) ~= "string" then return nil end
    local level = self.standingLevel[norm(text)]
    if level then return { kind = "reaction", level = level } end
    local renown = text:match(self.api.renownPattern or "^Renown (%d+)$")
    if renown then return { kind = "renown", level = tonumber(renown) } end
    return nil
end

function Lookups:Currency(id)
    if not (id and self.api.currency) then return nil end
    return self.api.currency(id)
end

function Lookups:ItemCount(id)
    if not (id and self.api.itemCount) then return nil end
    return self.api.itemCount(id)
end

-- A price icon with no currency ID: resolve only if exactly one currency uses it.
function Lookups:CurrencyForIcon(path)
    if type(path) ~= "string" or not self.api.fileIDFromPath then return nil end
    if not self.iconToCurrency then
        self.iconToCurrency = {}
        for _, c in ipairs(self.api.allCurrencies and self.api.allCurrencies() or {}) do
            if c.iconFileID then
                local list = self.iconToCurrency[c.iconFileID] or {}
                list[#list + 1] = c.id
                self.iconToCurrency[c.iconFileID] = list
            end
        end
    end
    local fid = self.api.fileIDFromPath((path:gsub(":.*$", "")))
    local ids = fid and self.iconToCurrency[fid]
    if ids and #ids == 1 then return ids[1] end
    return nil
end

local function same(a, b) return norm(a) == norm(b) end

-- Quest / achievement IDs for one decor item, by the title. The game answers yes or no for each ID.
function Lookups:QuestIDs(recordID, text)
    return ns.Database.IDsFor(recordID, "quest", text, same)
end

-- Blizzard sometimes misspells a name the game spells right.
-- Each alias is a confirmed typo (see Data/Corrections.lua).
function Lookups:AchievementIDs(recordID, text)
    local ids = ns.Database.IDsFor(recordID, "achievement", text, same)
    local alias = ns.Corrections.nameAlias[text]
    return #ids == 0 and alias and ns.Database.IDsFor(recordID, "achievement", alias, same) or ids
end

return Lookups
