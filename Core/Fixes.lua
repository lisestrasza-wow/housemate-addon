-- Fixes: the ways to get a decor, ready to evaluate. They come from Housemate_Data.lua (see
-- Core/Database.lua); Blizzard's catalog text is read only for decor that file doesn't have.
-- On top comes what this account saw at a vendor window (Core/Learn.lua): the price that vendor
-- really charges, and what its tooltip asks for.

local _, ns = ...
ns = ns or {}

local Fixes = {}
ns.Fixes = Fixes

-- data = { learned = { [recordID] = { vendor, reqs } }, prices = { [recordID] = { [vendor] = cost } } }
function Fixes.New(data)
    return setmetatable({ data = data or {} }, { __index = Fixes })
end

-- The price to show: the one read at this vendor, else the stored one.
-- Gold can be lower for a character with a good standing (up to 20% off), so a price
-- that is only that much lower is still the stored one.
local function realPrice(self, recordID, o)
    local seen = self.data.prices and self.data.prices[recordID]
    seen = seen and (seen[o.name] or o.alias and seen[o.alias])
    if not seen then return o.cost, false end
    local out = {}
    for i, p in ipairs(seen) do
        out[i] = p
        for _, b in ipairs(p.type == "money" and o.cost or {}) do
            if b.type == "money" and p.copper < b.copper and p.copper >= b.copper * 0.79 then out[i] = b end
        end
    end
    return out, true
end

-- What the game's merchant window said this vendor requires.
local function addLearned(self, recordID, o)
    local learned = self.data.learned and self.data.learned[recordID]
    if not (learned and learned.vendor == o.name) then return end
    for _, r in ipairs(learned.reqs or {}) do
        if r.kind == "achievement" and not o.requiredAchievement then o.requiredAchievement = r.name
        elseif r.kind == "quest" and not o.requiredQuest then o.requiredQuest = r.name
        elseif r.kind == "reputation" and not o.reputation then o.reputation = { name = r.name, standing = r.standing }
        elseif r.kind == "text" then o.learnedText = o.learnedText or {}; o.learnedText[#o.learnedText + 1] = r.name end
    end
    o.learned = true
end

-- read = Blizzard's catalog text, already taken apart by Core/SourceReader.lua.
function Fixes:Apply(recordID, read)
    local out = { recordID = recordID, offers = ns.Database.Offers(recordID), unread = read.unread }
    if not out.offers then
        out.offers = {}
        for i, offer in ipairs(read.offers or {}) do
            out.offers[i] = {}
            for k, v in pairs(offer) do out.offers[i][k] = v end
        end
    end
    for _, o in ipairs(out.offers) do
        if o.kind == "vendor" and o.name then
            local cost, seen = realPrice(self, recordID, o)
            o.cost = cost
            if seen and o.hint and o.hint:find("^Price not shown") then o.hint = nil end
            addLearned(self, recordID, o)
        end
    end
    return out
end

return Fixes
