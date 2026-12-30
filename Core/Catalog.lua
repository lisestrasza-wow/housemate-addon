-- Housemate: Blizzard's housing catalog, read once per session.
-- Read-only: a catalog searcher (the same one Blizzard's catalog uses), read
-- in small batches so the game never stalls. Combat pauses the work.

local _, ns = ...
ns = ns or {}

local Catalog = { entries = {}, byName = {}, ready = false, reading = false }
ns.Catalog = Catalog

local catalog = C_HousingCatalog
local searcher

function Catalog.Read(onDone)
    if Catalog.ready then if onDone then onDone() end return end
    if Catalog.reading then return end
    if not (catalog and catalog.CreateCatalogSearcher) then return end
    Catalog.reading = true
    local ok = pcall(function()
        searcher = searcher or catalog.CreateCatalogSearcher()
        searcher:SetAutoUpdateOnParamChanges(false)
        searcher:SetStoredOnly(false)
        searcher:SetBaseVariantOnly(true)
        searcher:SetEditorModeContext(Enum.HouseEditorMode.BasicDecor)
        searcher:SetCollected(true)
        searcher:SetUncollected(true)
        searcher:SetAllowedIndoors(true)
        searcher:SetAllowedOutdoors(true)
        searcher:SetFirstAcquisitionBonusOnly(false)
        searcher:SetCustomizableOnly(false)
        local c = Constants and Constants.HousingCatalogConsts
        searcher:SetFilteredCategoryID(c and c.HOUSING_CATALOG_ALL_CATEGORY_ID)
        searcher:SetFilteredSubcategoryID(nil)
        for _, group in ipairs(catalog.GetAllFilterTagGroups() or {}) do
            searcher:SetAllInFilterTagGroup(group.groupID, true)
        end
        searcher:RunSearch()
    end)
    if not ok then Catalog.reading = false; return end

    local function collect(attempt)
        local okR, results = pcall(function()
            if searcher:IsSearchInProgress() then return nil end
            return searcher:GetCatalogSearchResults()
        end)
        if not okR then Catalog.reading = false; return end
        if not results or #results == 0 then
            if attempt < 40 then C_Timer.After(0.25, function() collect(attempt + 1) end) else Catalog.reading = false end
            return
        end
        local i = 1
        local function step()
            if InCombatLockdown() then C_Timer.After(1, step); return end
            for j = i, math.min(i + 24, #results) do
                local okI, info = pcall(catalog.GetCatalogEntryInfo, results[j])
                if okI and info then Catalog.Add(info) end
            end
            i = i + 25
            if i <= #results then C_Timer.After(0.03, step)
            else
                searcher = nil -- read once per session: let the game free it
                Catalog.AddHidden()
                Catalog.ready, Catalog.reading = true, false
                if onDone then onDone() end
            end
        end
        step()
    end
    C_Timer.After(0.4, function() collect(1) end)
end

-- Decor the game's catalog search leaves out (raid trophies, shop and event decor), but that
-- Housemate_Data has: asked for one by one. Without an answer, the name and icon come from its item.
function Catalog.AddHidden()
    for id, d in pairs(Housemate_Data or {}) do
        if type(id) == "number" and not Catalog.entries[id] then
            local ok, info = pcall(catalog.GetCatalogEntryInfoByRecordID, Enum.HousingCatalogEntryType.Decor, id)
            if not (ok and info and info.name and info.name ~= "") then
                info = { recordID = id, name = d.name, itemID = d.itemID, sourceText = "",
                    iconTexture = d.itemID and C_Item and C_Item.GetItemIconByID and C_Item.GetItemIconByID(d.itemID) or nil }
            end
            Catalog.Add(info)
        end
    end
end

-- Store one catalog entry, read and corrected (not yet evaluated).
function Catalog.Add(info)
    local id = info.recordID or (info.entryID and info.entryID.recordID)
    if not id then return nil end
    local read = ns.SourceReader.Read(info.sourceText or "")
    local e = { recordID = id, info = info, read = read, fixed = ns.App.fixes:Apply(id, read) }
    Catalog.entries[id] = e
    if info.name then Catalog.byName[info.name:lower()] = id end
    return e
end

function Catalog.Search(text, max)
    local out = {}
    text = (text or ""):lower()
    if text == "" then return out end
    for name, id in pairs(Catalog.byName) do
        if name:find(text, 1, true) then out[#out + 1] = Catalog.entries[id] end
    end
    table.sort(out, function(a, b) return a.info.name < b.info.name end)
    while #out > (max or 12) do out[#out] = nil end
    return out
end

-- What a character snapshot needs to save: IDs that appear in decor prices
-- and requirements. Built once per catalog read (version), not per event.
local interest, interestFor
function Catalog.Interest(lookups, version)
    if interest and version and interestFor == version then return interest end
    local cur, items, facs, majors, quests, seen = {}, {}, {}, {}, {}, {}
    local function add(list, id)
        if not id then return end
        local s = seen[list]
        if not s then s = {}; seen[list] = s end
        if not s[id] then s[id] = true; list[#list + 1] = id end
    end
    for _, e in pairs(Catalog.entries) do
        for _, o in ipairs(e.fixed.offers or {}) do
            for _, p in ipairs(o.cost or {}) do
                if p.type == "currency" then add(cur, p.id) elseif p.type == "item" then add(items, p.id) end
            end
            local rep = o.reputation
            if rep then
                add(facs, rep.factionID); add(majors, rep.majorID)
                if lookups and not (rep.factionID or rep.majorID) then
                    local f = lookups:Faction(rep.name)
                    if f.status == "unique" then add(facs, f.row.id) end
                    local m = lookups:MajorFaction(rep.name)
                    if m.status == "unique" then add(majors, m.row.id) end
                end
            end
            add(majors, o.renownMajorID)
            for _, q in ipairs(o.reqQuestIDs or {}) do add(quests, q) end
            if o.kind == "quest" then for _, q in ipairs(o.ids or {}) do add(quests, q) end end
        end
    end
    interest, interestFor = { currencies = cur, items = items, factions = facs, majors = majors, quests = quests }, version
    return interest
end

---------------------------------------------------------------------------
-- Search: the same words find things in every tab. Decor, vendors, zones, factions,
-- quests, achievements, Endeavors and events; capitals, spaces and apostrophes don't matter.
---------------------------------------------------------------------------
local Search = {}
ns.Search = Search

function Search.Key(s)
    s = (s or ""):lower():gsub("\226\128\153", ""):gsub("'", ""):gsub("%s+", " ")
    return strtrim(s)
end

-- Adds what an offer can be found by. zone: only the vendor in that zone.
function Search.Offer(out, o, zone)
    local function add(t) if type(t) == "string" and t ~= "" then out[#out + 1] = t end end
    if o.kind ~= "note" then add(o.name) end
    add(o.alias)
    for _, z in ipairs(zone and { zone } or o.zones or {}) do
        add(z)
        local _, title = ns.Endeavor.ForVendor(o.name, z)
        if title then add("Endeavor: " .. title) end
    end
    add(o.reputation and o.reputation.name); add(o.renown); add(o.requiredQuest); add(o.requiredAchievement)
    local req = o.availability and ns.Events.Requirement(o.availability)
    add(req and req.label)
end

-- One text to look in, from a list of words.
function Search.Text(list)
    for i, t in ipairs(list) do list[i] = Search.Key(t) end
    return table.concat(list, "|")
end

return Catalog
