-- Fixes: apply verified data on top of what the catalog says.
--  * Corrections: known Blizzard errors, each with evidence. Shipped as data.
--  * Faction labels: which offers are one faction's, from comparing one scan
--    per faction (rebuilt each patch with Decor Probe). Shipped as data.
--  * Prices: what the vendor really charges, where the catalog text is out of date
--    (Data/Prices.lua), and the prices read at a vendor window (Core/Learn.lua).
-- No label or fix is ever guessed: an offer with no evidence stays unlabeled.

local _, ns = ...
ns = ns or {}

local Fixes = {}
ns.Fixes = Fixes

-- data = { corrections = { [recordID] = {...} }, offerFaction = { [recordID] = { [vendorName] = "Alliance"|"Horde" } },
--          vendorFaction = { ["Vendor|Zone"] = "Alliance"|"Horde"|"Neutral" },
--          vendorNotes = { ["Vendor|Zone"] = "Cataclysm Timewalking only" } }
function Fixes.New(data)
    return setmetatable({ data = data or {} }, { __index = Fixes })
end

-- Who can buy from this vendor. Order of evidence:
--   1. Blizzard's own catalog text differs per faction for this item ("scan").
--   2. Housing Decor Guide's vendor faction, by vendor name and zone ("hdg").
-- One vendor name can be two NPCs (Kiatke: Alliance in Stormwind, Horde in
-- Orgrimmar), so faction is kept per zone. offer.faction is set only when
-- every zone has the same faction. Neutral vendors get no label.
-- Returns faction, source, zoneFaction, note.
-- A vendor's note by name and zone; when the zone is spelled differently
-- ("Dalaran" vs "Dalaran (Northrend)"), the vendor's only note by name.
local function noteFor(vn, name, zone)
    if not (vn and name) then return nil end
    local n = vn[name .. "|" .. (zone or "")]
    if n then return n end
    local found
    for k, v in pairs(vn) do
        if k:sub(1, #name + 1) == name .. "|" then
            if found and found ~= v then return nil end
            found = v
        end
    end
    return found
end

local function offerFaction(self, recordID, offer)
    local byItem = self.data.offerFaction and self.data.offerFaction[recordID]
    local f = byItem and offer.name and byItem[offer.name]
    if f then return f, "scan" end
    local vf, vn = self.data.vendorFaction or {}, self.data.vendorNotes
    if not (offer.kind == "vendor" and offer.name) then return nil end
    local zones = (#(offer.zones or {}) > 0) and offer.zones or { "" }
    local perZone, all, mixed, note = {}, nil, false, nil
    for _, zone in ipairs(zones) do
        local key = offer.name .. "|" .. zone
        local v = vf[key]
        if v == nil and self.data.vendors and self.data.vendors[key] then
            local f = self.data.vendors[key].f
            v = (f == "A" and "Alliance") or (f == "H" and "Horde") or "Neutral"
        end
        local zf = self.data.zoneFaction and self.data.zoneFaction[zone]
        if zf and v ~= "Alliance" and v ~= "Horde" then v = zf end
        if v == "Alliance" or v == "Horde" then perZone[zone] = v end
        if v ~= "Alliance" and v ~= "Horde" then v = "none" end
        if all == nil then all = v elseif all ~= v then mixed = true end
        note = note or noteFor(vn, offer.name, zone)
    end
    local faction = (not mixed and (all == "Alliance" or all == "Horde")) and all or nil
    return faction, faction and "hdg" or nil, next(perZone) and perZone or nil, note
end

-- Blizzard's catalog sometimes names no seller ("World Vendors"). Housing
-- Decor Guide's corrections name the real vendors (and shop/promotion).
-- Returns the offer list with those placeholders replaced.
local PLACEHOLDER = { ["World Vendors"] = true }
local function withOverrides(offers, over)
    if not over then return offers end
    local out, replaced, haveKind = {}, false, {}
    for _, o in ipairs(offers) do haveKind[o.kind] = true end
    for _, o in ipairs(offers) do
        if o.kind == "vendor" and o.name and PLACEHOLDER[o.name] then
            for _, src in ipairs(over) do
                if src.k == "vendor" and src.name then
                    local v = {}
                    for k2, v2 in pairs(o) do v[k2] = v2 end
                    v.name = src.name
                    v.zones = src.zone and { src.zone } or {}
                    if src.copper then v.cost = { { type = "money", copper = src.copper } } end
                    v.fromOverride = true
                    out[#out + 1] = v
                    replaced = true
                end
            end
            if not replaced then out[#out + 1] = o end
        else
            out[#out + 1] = o
        end
    end
    for _, src in ipairs(over) do
        if (src.k == "shop" or src.k == "promotion") and not haveKind[src.k] then
            out[#out + 1] = { kind = src.k, name = src.detail or src.name, fromOverride = true }
        end
    end
    return out
end

-- The price to show: the one read at this vendor, else the stored one, else the catalog's.
-- Gold can be lower for a character with a good standing (up to 20% off), so a price
-- that is only that much lower is still the catalog's.
local function realPrice(self, recordID, o)
    local seen = self.data.prices and self.data.prices[recordID]
    seen = seen and seen[o.name]
    local stored = ns.VendorPrices[recordID]
    local base = stored and stored[o.name] or o.cost
    if not seen then return base, false end
    local out = {}
    for i, p in ipairs(seen) do
        out[i] = p
        for _, b in ipairs(p.type == "money" and base or {}) do
            if b.type == "money" and p.copper < b.copper and p.copper >= b.copper * 0.79 then out[i] = b end
        end
    end
    return out, true
end

-- Returns a new read result with fixes applied (the input is not changed).
-- What the stored dataset (Data/ItemRequirements.lua) says this decor needs.
local function storedNeeds(recordID, itemID, name)
    local d = ns.ItemRequirements
    local a = itemID and d.byItem[itemID]
    local b = d.byRecord[recordID]
    if not b and d.byName and name then b = d.byName[name] end
    local rep = (a and a.rep) or (itemID and ns.Corrections.itemRep[itemID]) or nil
    local c = ns.Corrections.needs[recordID]
    if not (a or b or c or rep) then return nil end
    return { a = (b and b.a) or (a and a.a) or (c and c.a), q = (a and a.q) or (c and c.q), during = c and c.during, ren = c and c.ren, rep = rep, any = a and a.any }
end

function Fixes:Apply(recordID, read, itemID, name)
    local out = { recordID = recordID, offers = {}, unread = read.unread, corrections = {} }
    local need = storedNeeds(recordID, itemID, name)
    -- stored IDs are trusted as they are: the game answers yes/no for that ID
    ns.StoredReqIDs = ns.StoredReqIDs or {}
    if need then
        local ids = { a = {}, q = {} }
        for _, x in ipairs(need.a or {}) do ids.a[#ids.a + 1] = x[1] end
        for _, x in ipairs(need.q or {}) do ids.q[#ids.q + 1] = x[1] end
        ns.StoredReqIDs[recordID] = ids
    end
    local hasAch, hasQuest, achSource = false, false, false
    for _, offer in ipairs(read.offers or {}) do
        if offer.kind == "achievement" or offer.requiredAchievement then hasAch = true end
        if offer.kind == "achievement" then achSource = true end
        if offer.kind == "quest" or offer.requiredQuest then hasQuest = true end
    end
    local fix = self.data.corrections and self.data.corrections[recordID]
    local over = itemID and self.data.sourceOverrides and self.data.sourceOverrides[itemID]
    local list = withOverrides(read.offers or {}, over)
    local wrong = ns.Corrections.wrongSeller[recordID]
    if wrong then
        local right = {}
        for _, o in ipairs(list) do
            local name = o.kind == "vendor" and wrong[o.name]
            if name then
                local v = {}
                for k, x in pairs(o) do v[k] = x end
                v.name, o = name, v
            end
            if name ~= false or o.kind ~= "vendor" then right[#right + 1] = o end
        end
        list = right
    end
    -- what the catalog text leaves out: the other vendors, and the quest or achievement that gives it
    local also, gives = ns.AlsoSoldBy[recordID], ns.Corrections.rewardOf[recordID]
    local reward = ns.Corrections.anyRaceReward[recordID]
    local extra = ns.Corrections.extraVendor[recordID]
    if also or gives or reward or extra then
        local more, seen, price = {}, {}, nil
        if reward then more[1] = { kind = "achievement", name = reward[2], ids = { reward[1] }, zones = {} } end
        for _, o in ipairs(list) do
            if o.kind == "vendor" then price = price or o end
            if not (also and o.kind == "vendor" and (o.name or ""):find("World Vendors$")) then
                more[#more + 1] = o
                if o.name then seen[o.name] = true end
            end
        end
        for _, s in ipairs(also and price and also or {}) do
            if not seen[s[1]] then
                local o = {}
                for k, v in pairs(price) do o[k] = v end
                o.name, o.zones, o.fromOverride = s[1], { s[2] }, true
                more[#more + 1] = o
            end
        end
        for _, s in ipairs(extra or {}) do
            if not seen[s[1]] then
                more[#more + 1] = { kind = "vendor", name = s[1], zones = type(s[2]) == "table" and s[2] or { s[2] },
                    cost = { type(s[3]) == "table" and s[3] or { type = "money", copper = s[3] } }, fromOverride = true }
            end
        end
        if gives and not (hasAch and gives[1] == "achievement") and not (hasQuest and gives[1] == "quest") then
            more[#more + 1] = { kind = gives[1], name = gives[3], ids = { gives[2] }, faction = gives[4],
                zones = {} }
        end
        list = more
    end
    for i, offer in ipairs(list) do
        local o = {}
        for k, v in pairs(offer) do o[k] = v end
        -- a vendor Blizzard lists under a quest name instead of a zone
        local place = o.kind == "vendor" and o.name and ns.Corrections.vendorZone[o.name]
        if place then o.zones = { place } end
        o.faction, o.factionSource, o.zoneFaction, o.availability = offerFaction(self, recordID, o)
        -- a vendor who comes with several holidays sells each decor during one of them
        if o.kind == "vendor" and ns.Corrections.holidayVendor[o.name or ""] then
            o.availability = ns.Corrections.holidayOf[recordID] or o.availability
        end
        if o.kind == "vendor" then
            for _, z in ipairs(o.zones or {}) do if ns.Corrections.sellsToAll[z] then o.sellsToAll = true end end
        end
        if fix and fix.hidePrice and (not fix.offer or fix.offer == i) then
            o.cost = nil
            o.priceHidden = fix.reason
        end
        if o.kind == "vendor" and o.name then
            local cost, seen = realPrice(self, recordID, o)
            o.cost = cost
            if seen then o.priceHidden = nil end
        end
        -- stored requirements the catalog text leaves out (checked by ID in game)
        if need and o.kind == "vendor" then
            -- (the catalog can name the achievement for the first vendor only: it's the decor's, so every vendor's)
            if need.a and not achSource and not o.requiredAchievement then
                o.requiredAchievement, o.reqAchIDs = need.a[1][2], { need.a[1][1] }
                if need.any then -- any one of them is enough
                    for n = 2, #need.a do
                        o.requiredAchievement = o.requiredAchievement .. " or " .. need.a[n][2]
                        o.reqAchIDs[n] = need.a[n][1]
                    end
                end
            end
            if need.q and not hasQuest then
                local id, name = need.q[1][1], need.q[1][2]
                if name == "" and C_QuestLog and C_QuestLog.GetTitleForQuestID then name = C_QuestLog.GetTitleForQuestID(id) end
                if name and name ~= "" then o.requiredQuest, o.reqQuestIDs = name, { id } end
                o.during = need.during
            end
            if need.ren and not o.renown then o.renownMajorID, o.renown = need.ren[1], need.ren[2] end
            if need.rep and not o.reputation then
                local label = ns.StandingName(need.rep[1], need.rep[2])
                if label then o.reputation = { name = need.rep[3], standing = label, level = need.rep[2] } end
            end
        end
        -- what the catalog text leaves out: a renown rank, a friendship rank, a covenant, and
        -- decor you must have found or earned once (Data/PurchaseLimits.lua, Data/VendorFixes.lua)
        local limit = o.kind == "vendor" and ns.PurchaseLimits[recordID] or nil
        if limit and limit.ren and not (o.reputation or o.renown) then
            local id, rank, faction = limit.ren[1], limit.ren[2], limit.ren[3]
            if ns.RankWord[id] then o.renownMajorID, o.renown = id, faction .. " Rank " .. rank
            else o.reputation = { name = faction, standing = "Renown " .. rank, majorID = id } end
        elseif limit and limit.rep and not o.reputation then
            local id, name = limit.rep[1], limit.rep[3]
            local own = o.faction == "Alliance" and ns.Corrections.allianceRep[id]
            if own then id, name = own[1], own[2] end
            o.reputation = { name = name, standing = ns.StandingName(id, limit.rep[2]), level = limit.rep[2], factionID = id }
        end
        if o.kind == "vendor" then
            local C = ns.Corrections
            if limit and limit.treasure then o.after, o.afterName = "treasure", limit.treasure
            elseif C.epicEdition[recordID] then o.after = "epic"
            else o.after = C.vendorAfter[o.name or ""] end
            o.covenant = C.covenant[recordID]
        end
        local own = o.kind == "vendor" and o.name and ns.Corrections.vendorNeeds[o.name]
        own = own and own[recordID]
        if own and not o.requiredQuest then o.requiredQuest, o.reqQuestIDs = own[2], { own[1] } end
        -- real IDs from the requirements map (Data/RequirementsMap.lua)
        local m = ns.Lookups and ns.Lookups.MapEntry(recordID)
        if m then
            local fromMap = ns.Lookups.FromMap
            if o.reputation then
                local r = {}
                for k2, v2 in pairs(o.reputation) do r[k2] = v2 end
                local row = fromMap(m.rep, r.name)
                if row then
                    r.factionID, r.level = row[2], row[3]
                    -- friendship ranks have their own names ("Good Friend", not "Friendly")
                    if ns.Corrections.friendship[r.factionID] then r.standing = ns.StandingName(r.factionID, r.level) end
                end
                local ren = fromMap(m.ren, r.name)
                if ren then r.majorID = ren[2] end
                o.reputation = r
            end
            if o.renown then
                local name = o.renown:match("^(.-)%s+Rank%s+%d+$") or o.renown:match("^(.-)%s+%-?%s*Renown%s+%d+$")
                local row = name and fromMap(m.ren, name)
                if row then o.renownMajorID = row[2] end
            end
            if o.kind == "quest" and m.wk and o.name == m.wk then o.weekly = true end
        end
        if need and need.rep and o.reputation and not o.reputation.factionID and o.reputation.name == need.rep[3] then
            o.reputation.factionID = need.rep[1]
        end
        -- notes that are conditions, not places
        if o.kind == "vendor" and type(o.availability) == "string" then
            if o.availability:match("^Requires ") then o.noteReq = o.availability end
            if o.availability == "PTR only" then o.ptrOnly = true end
        end
        -- neighborhood vendors that only come with one Endeavor, and the ones with
        -- a condition the game can't answer (Data/Corrections.lua)
        if o.kind == "vendor" and ns.Endeavor then
            for _, z in ipairs(o.zones or {}) do
                if not o.endeavor then o.endeavorID, o.endeavor = ns.Endeavor.ForVendor(o.name, z) end
            end
            o.noteReq = o.noteReq or ns.Corrections.decorNote[recordID] or (o.endeavorID and ns.Corrections.decorCondition[recordID]) or (o.name and ns.Corrections.vendorCondition[o.name]) or nil
        end
        if o.kind == "vendor" and o.name then
            o.class = ns.Corrections.vendorClass[o.name]
            o.hint = ns.Corrections.vendorHint[o.name]
        end
        -- one race only: buying it, and what a finished quest or achievement unlocks
        o.races = ns.Corrections.raceOnly[recordID] or (o.kind == "vendor" and ns.Corrections.vendorRace[o.name or ""]) or nil
        if reward and o.kind == "achievement" then
            o.hint = "Any race can earn it, and it gives you one"
        end
        if o.kind == "quest" and o.name then o.hint = ns.Corrections.questHint[o.name] end
        -- what the game's merchant window said this vendor requires (Core/Learn.lua)
        local learned = self.data.learned and self.data.learned[recordID]
        if learned and o.kind == "vendor" and o.name == learned.vendor then
            for _, r in ipairs(learned.reqs or {}) do
                if r.kind == "achievement" and not o.requiredAchievement then o.requiredAchievement = r.name
                elseif r.kind == "quest" and not o.requiredQuest then o.requiredQuest = r.name
                elseif r.kind == "reputation" and not o.reputation then o.reputation = { name = r.name, standing = r.standing }
                elseif r.kind == "text" then o.learnedText = o.learnedText or {}; o.learnedText[#o.learnedText + 1] = r.name end
            end
            o.learned = true
        end
        if not o.ptrOnly then out.offers[#out.offers + 1] = o end -- not on live servers
    end
    if fix then out.corrections[1] = fix end
    return out
end

return Fixes
