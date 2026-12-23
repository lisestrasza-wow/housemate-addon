-- Housemate: keep what a vendor sells and where they stand, for the data file's
-- build script (build_sqlite_db.py). Read only: nothing is bought, clicked or
-- sent. Core/Learn.lua reads the merchant window once and hands it over here;
-- /hmscan does the same on demand.
--
-- Housemate_DevDB.vendors[npcID] = {
--   name, zone, mapID, x, y (0-100), faction = "A" | "H" | "N",
--   scannedAt = server time (Unix seconds), items = { { itemID, decorID }, ... } }
local _, ns = ...
local DevCollector = {}
ns.DevCollector = DevCollector

local function db()
    if type(Housemate_DevDB) ~= "table" then Housemate_DevDB = {} end
    if type(Housemate_DevDB.vendors) ~= "table" then Housemate_DevDB.vendors = {} end
    return Housemate_DevDB.vendors
end

local function round(n) return math.floor(n * 100 + 0.5) / 100 end

-- m = Learn.ReadMerchant(). Returns the saved vendor and how many decor are new
-- to it, or nil and why nothing was saved.
function DevCollector.Save(m)
    if not m then return nil, "Open a vendor first, then type /hmscan." end
    if not m.npcID then return nil, "The game doesn't give an ID for " .. m.name .. ", so nothing was saved." end
    if #m.items == 0 then return nil, m.name .. " sells no decor right now, so nothing was saved." end
    -- a vendor without a place would blank out the coordinates the build already has
    if not m.map then return nil, "The game gives no map position here, so nothing was saved." end
    local vendors = db()
    local old = vendors[m.npcID]
    -- decor seen on an earlier visit stays: some of it is for sale only at times
    local items, seen, added = {}, {}, 0
    for _, it in ipairs(old and old.items or {}) do
        if not seen[it.itemID] then seen[it.itemID] = true; items[#items + 1] = it end
    end
    for _, it in ipairs(m.items) do
        if not seen[it.itemID] then
            seen[it.itemID] = true
            added = added + 1
            items[#items + 1] = { itemID = it.itemID, decorID = it.entry and it.entry.recordID or ns.Database.DecorIDForItem(it.itemID) }
        end
    end
    table.sort(items, function(a, b) return a.itemID < b.itemID end)
    local v = { name = m.name, zone = m.zone, mapID = m.map, x = round(m.x), y = round(m.y), faction = m.faction or "N",
        scannedAt = GetServerTime(), items = items }
    vendors[m.npcID] = v
    return v, added
end

SLASH_HOUSEMATESCAN1 = "/hmscan"
SlashCmdList.HOUSEMATESCAN = function()
    local text
    if not ns.Catalog.ready then
        text = "The decor catalog is still loading. Try again in a few seconds."
    else
        local m = ns.Learn.ReadMerchant()
        local v, more = DevCollector.Save(m)
        text = v and string.format("Saved %s (%d), %s %.1f, %.1f: %d decor, %d new. /reload writes it to disk.",
            v.name, m.npcID, v.zone, v.x, v.y, #v.items, more) or more
    end
    print("|cff9488e6Housemate|r " .. text)
end
