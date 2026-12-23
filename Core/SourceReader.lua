-- SourceReader: reads Blizzard's housing catalog source text by its structure.
--
-- Blizzard formats each source line as  |cFFFFD200<Label>: |r<value>  separated
-- by |n, with a blank line (|n|n) between separate ways to get the item.
-- Prices embed Blizzard IDs:  <amount>|Hcurrency:<id>|h|T<icon>|t|h ,
-- <amount>|Hitem:<id>|h|T<icon>|t|h , or <amount>|T<gold/silver/copper icon>|t.
--
-- Rules:
--  * Structure and IDs only. Nothing is inferred from item names.
--  * Offers in the same block stay together (block number), but no relation
--    between them (for example "quest unlocks vendor") is assumed.
--  * Anything not understood is kept in `unread`, never guessed or dropped.
--  * Label words are the player's language. LABELS maps enUS labels; other
--    locales add their own map before release (see Reader.SetLabels).

local _, ns = ...
ns = ns or {}

local Reader = {}
ns.SourceReader = Reader

-- Label -> field. "Primary" fields start an offer; the rest describe it.
local PRIMARY = {
    vendor = true, quest = true, achievement = true, profession = true,
    drop = true, treasure = true, gameMode = true, item = true, activity = true,
    gather = true, building = true, creature = true, job = true, event = true,
}

local LABELS_enUS = {
    ["Vendor"] = "vendor", ["Vendors"] = "vendors",
    ["Quest"] = "quest", ["Weekly Quest"] = "quest", ["Garrison Quest"] = "quest",
    ["Achievement"] = "achievement",
    ["Profession"] = "profession",
    ["Drop"] = "drop", ["Treasure"] = "treasure",
    ["Game Mode"] = "gameMode", ["Item"] = "item", ["Activity"] = "activity",
    ["Gather"] = "gather", ["Building"] = "building", ["Creature"] = "creature",
    ["Job"] = "job", ["Event"] = "event",
    ["Zone"] = "zone", ["Zones"] = "zone", ["Initial Collection Zones"] = "zone",
    ["Cost"] = "cost",
    ["Faction"] = "faction", ["Renown"] = "renown",
    ["Category"] = "category",
    ["Required Quest"] = "requiredQuest",
    ["Required Achievement"] = "requiredAchievement",
    ["Vendor/Zone"] = "vendorZone",
}

-- Label-only lines (no colon). Some name a way to get the item; the rest are
-- Blizzard notes kept word for word (for example event timing).
local NOTE_KINDS_enUS = {
    ["Shop"] = "shop", ["In-Game Shop"] = "shop", ["Promotion"] = "promotion",
}

local labels, noteKinds = LABELS_enUS, NOTE_KINDS_enUS
function Reader.SetLabels(map, notes)
    labels = map or LABELS_enUS
    noteKinds = notes or NOTE_KINDS_enUS
end

local COPPER_PER = { GOLD = 10000, SILVER = 100, COPPER = 1 }

local function stripColors(s)
    return (s:gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", ""))
end

local function trim(s) return (s:gsub("^%s+", ""):gsub("%s+$", "")) end

-- Read a price value into parts. Returns parts and any leftover text.
local function readCost(text)
    local parts, leftovers = {}, {}
    local i = 1
    while i <= #text do
        local s, e, digits = text:find("(%d[%d,%.]*)", i)
        if not s then
            local rest = trim(text:sub(i))
            if rest ~= "" then leftovers[#leftovers + 1] = rest end
            break
        end
        local skipped = trim(text:sub(i, s - 1))
        if skipped ~= "" then leftovers[#leftovers + 1] = skipped end

        local amount = tonumber((digits:gsub("[^%d]", "")))
        local p = e + 1
        local kind, id
        local ls, le, k, n = text:find("^|H(%a+):(%d+)[^|]*|h", p)
        if ls then kind, id, p = k, tonumber(n), le + 1 end
        local ts, te, icon = text:find("^|T([^|]*)|t", p)
        if ts then p = te + 1 end
        local hs, he = text:find("^|h", p)
        if hs then p = he + 1 end

        local upperIcon = icon and icon:upper() or ""
        local money = upperIcon:match("UI%-(%a+)ICON")
        if kind == "currency" then
            parts[#parts + 1] = { type = "currency", id = id, amount = amount }
        elseif kind == "item" then
            parts[#parts + 1] = { type = "item", id = id, amount = amount }
        elseif money and COPPER_PER[money] then
            -- Merge gold/silver/copper into one money part (in copper).
            local last = parts[#parts]
            if last and last.type == "money" and last.open then
                last.copper = last.copper + amount * COPPER_PER[money]
            else
                parts[#parts + 1] = { type = "money", copper = amount * COPPER_PER[money], open = true }
            end
        elseif icon then
            -- An icon with no ID: Blizzard shows it, but we can't tell which
            -- currency it is, unless Data/Corrections.lua names the item.
            local known = ns and ns.Corrections and ns.Corrections.iconItem
            local itemID = known and (known[upperIcon:gsub(":.*$", ""):gsub("%.BLP$", ""):match("([^\\/]+)$") or ""] or known[icon])
            parts[#parts + 1] = itemID and { type = "item", id = itemID, amount = amount }
                or { type = "unidentified", amount = amount, icon = icon }
        else
            leftovers[#leftovers + 1] = text:sub(s, p - 1)
        end
        i = p
    end
    for _, part in ipairs(parts) do part.open = nil end
    return parts, leftovers
end
Reader.ReadCost = readCost

-- "Army of the Light - Revered" -> name, standing text (as Blizzard wrote it).
local function readFaction(value)
    local name, standing = value:match("^(.-)%s+%-%s+([^%-]+)$")
    if name then return { name = trim(name), standing = trim(standing) } end
    return { name = trim(value) }
end

-- Apply a describing field to an offer.
local function applyField(offer, field, value, result, block, line)
    if field == "zone" then
        local z = trim(stripColors(value))
        for _, have in ipairs(offer.zones) do if have == z then return end end
        offer.zones[#offer.zones + 1] = z
    elseif field == "cost" then
        local parts, leftovers = readCost(value)
        offer.cost = parts
        for _, l in ipairs(leftovers) do
            result.unread[#result.unread + 1] = { block = block, line = line, part = l }
        end
    elseif field == "faction" then
        offer.reputation = readFaction(stripColors(value))
    elseif field == "renown" then
        offer.renown = trim(stripColors(value))
    else
        offer[field] = trim(stripColors(value))
    end
end

local function newOffer(kind, name, block)
    return { kind = kind, name = name, block = block, zones = {}, notes = {} }
end

-- Read one item's source text. Returns { offers = {...}, unread = {...} }.
function Reader.Read(sourceText)
    local result = { offers = {}, unread = {} }
    if type(sourceText) ~= "string" or sourceText == "" then return result end
    local text = sourceText:gsub("\r", ""):gsub("\n", "|n")
    local block = 0
    for chunk in (text .. "|n|n"):gmatch("(.-)|n|n") do
        if trim(chunk) ~= "" then
            block = block + 1
            local current
            local pending, notes = {}, {}   -- lines that come before the first source line
            for line in (chunk .. "|n"):gmatch("(.-)|n") do
                if trim(line) ~= "" then
                    local label, value = line:match("^|c%x%x%x%x%x%x%x%x(.-):%s*|r(.*)$")
                    local noteText = not label and line:match("^%s*|c%x%x%x%x%x%x%x%x(.-)|r%s*$")
                    local field = label and labels[trim(label)]
                    if noteText then
                        local kind = noteKinds[trim(noteText)]
                        if kind then
                            current = newOffer(kind, nil, block)
                            result.offers[#result.offers + 1] = current
                        elseif current then
                            current.notes[#current.notes + 1] = trim(noteText)
                        else
                            notes[#notes + 1] = trim(noteText)
                        end
                    elseif not label and current and line:match("^%s*%d") and line:find("|[HT]") then
                        -- A price line with no "Cost:" label, right after its source.
                        applyField(current, "cost", line, result, block, line)
                    elseif not field then
                        result.unread[#result.unread + 1] = { block = block, line = line }
                    elseif field == "vendors" then
                        for name in (stripColors(value) .. ","):gmatch("%s*(.-)%s*,") do
                            if name ~= "" then
                                current = newOffer("vendor", name, block)
                                current.sharedListing = true
                                result.offers[#result.offers + 1] = current
                            end
                        end
                    elseif field == "vendorZone" then
                        -- Blizzard's own "Vendor/Zone: <name>, <zone>" format.
                        local name, zone = stripColors(value):match("^(.*),%s*([^,]+)$")
                        local sells
                        if current and current.block == block and current.kind == "item" then
                            sells = { kind = "item", name = current.name }
                            result.offers[#result.offers] = nil
                        elseif current and current.block == block and current.details then
                            sells = current.details[1]
                        end
                        current = newOffer("vendor", trim(name or stripColors(value)), block)
                        if sells then current.details = { sells } end
                        if zone then current.zones[1] = trim(zone) end
                        result.offers[#result.offers + 1] = current
                    elseif PRIMARY[field] then
                        local name = trim(stripColors(value))
                        if current and current.block == block and not (field == "vendor" and current.kind == "vendor") then
                            -- Same Blizzard block = one way to get it. A second source
                            -- line describes the first, never a separate path.
                            if field == "vendor" then
                                -- "Achievement: X / Vendor: Y" -> buy from Y once X is done.
                                local prior = current
                                current = newOffer("vendor", name, block)
                                for k, v in pairs(prior) do
                                    if k ~= "kind" and k ~= "name" and k ~= "zones" and k ~= "notes" and k ~= "block" then current[k] = v end
                                end
                                for _, n in ipairs(prior.notes) do current.notes[#current.notes + 1] = n end
                                if prior.kind == "achievement" then current.requiredAchievement = prior.name
                                elseif prior.kind == "quest" then current.requiredQuest = prior.name
                                else current.details = current.details or {}; table.insert(current.details, 1, { kind = prior.kind, name = prior.name, zones = prior.zones }) end
                                result.offers[#result.offers] = current
                            else
                                current.details = current.details or {}
                                current.details[#current.details + 1] = { kind = field, name = name }
                            end
                        else
                            current = newOffer(field, name, block)
                            for _, f in ipairs(pending) do applyField(current, f[1], f[2], result, block, f[3]) end
                            for _, n in ipairs(notes) do current.notes[#current.notes + 1] = n end
                            pending, notes = {}, {}
                            result.offers[#result.offers + 1] = current
                        end
                    elseif current then
                        applyField(current, field, value, result, block, line)
                    else
                        pending[#pending + 1] = { field, value, line }
                    end
                end
            end
            -- Several vendors in one block share the one price Blizzard lists.
            local shared
            for i = #result.offers, 1, -1 do
                local o = result.offers[i]
                if o.block ~= block then break end
                if o.kind == "vendor" and o.cost then shared = o end
            end
            if shared then
                for i = #result.offers, 1, -1 do
                    local o = result.offers[i]
                    if o.block ~= block then break end
                    if o.kind == "vendor" and not o.cost then
                        o.cost = shared.cost; o.costShared = true
                        if not o.reputation then o.reputation = shared.reputation end
                        if not o.requiredAchievement then o.requiredAchievement = shared.requiredAchievement end
                        if o.sharedListing and #o.zones == 0 then for _, z in ipairs(shared.zones) do o.zones[#o.zones + 1] = z end end
                    end
                end
            end
            -- A block with conditions or notes but no source line: keep it as
            -- Blizzard grouped it, without guessing what it applies to.
            if not current and (#pending > 0 or #notes > 0) then
                local offer = newOffer("note", nil, block)
                for _, f in ipairs(pending) do applyField(offer, f[1], f[2], result, block, f[3]) end
                offer.notes = notes
                result.offers[#result.offers + 1] = offer
            elseif #notes > 0 then
                for _, n in ipairs(notes) do result.offers[#result.offers].notes[#result.offers[#result.offers].notes + 1] = n end
            end
        end
    end
    return result
end

return Reader
