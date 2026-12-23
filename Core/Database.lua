-- Housemate: fast lookups into Housemate_Data (one table per decor, keyed by decorID).
-- Read only. The schema is in AGENTS.md. Everything here works with the data
-- file missing or an entry missing: the answer is then nil, never a guess.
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
    Drop = "drop", Treasure = "treasure", Shop = "shop", Promotion = "promotion" }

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

return Database
