-- Evaluator: one item + one character -> what the player can do.
-- Pure logic: works on a character snapshot, so it answers for the current
-- character (live) and for other recorded characters (saved) the same way.
--
-- snapshot = {
--   name, realm, faction = "Alliance"|"Horde", recordedAt,
--   money = copper,
--   currency(id)   -> quantity | nil      (nil = not known for this character)
--   itemCount(id)  -> number | nil
--   reaction(factionID) -> 1..8 | nil
--   renown(majorFactionID) -> level | nil
--   achievement(achievementID) -> true | false | nil
--   covenant = covenant ID (0 = none), covenantRenown = Renown with it
-- }
--
-- Statuses: "met", "short", "unknown" (can't be checked; never shown as met).

local _, ns = ...
ns = ns or {}

local Evaluator = {}
ns.Evaluator = Evaluator

local VERDICT = {
    CAN_GET = "canGet",                 -- price covered, every requirement met
    PRICE_OK_UNCHECKED = "priceOkUnchecked", -- price covered, some requirement can't be checked
    SHORT = "short",                    -- something is missing
    PRICE_UNKNOWN = "priceUnknown",     -- price can't be checked
    NO_PRICE = "noPrice",               -- only sources without a price (quest, drop, profession...)
    SHOP = "shop",                      -- Blizzard's in-game Shop
    OTHER_FACTION = "otherFaction",     -- every offer is the other faction's
    NONE = "none",                      -- no source information
}
Evaluator.VERDICT = VERDICT

local function costPart(part, lookups, snap)
    local r = { part = part }
    if part.type == "money" then
        r.have = snap.money
        r.need = part.copper
    elseif part.type == "currency" then
        r.currencyID = part.id
        r.have = snap.currency and snap.currency(part.id)
        r.need = part.amount
    elseif part.type == "item" then
        r.itemID = part.id
        r.have = snap.itemCount and snap.itemCount(part.id)
        r.need = part.amount
    elseif part.type == "unidentified" then
        local id = lookups:CurrencyForIcon(part.icon)
        if id then
            r.currencyID, r.resolvedFromIcon = id, true
            r.have = snap.currency and snap.currency(id)
        end
        r.need = part.amount
    end
    if r.have == nil then
        r.status = "unknown"
    elseif r.have >= r.need then
        r.status = "met"
    else
        r.status = "short"
        r.missing = r.need - r.have
    end
    return r
end

-- Is this reputation earned by each character separately? Blizzard says so per
-- faction. Only a clear "not Warband-wide" counts; no answer is never a yes.
-- Major factions (Renown) are never flagged.
function Evaluator.CharacterSpecific(api, factionID)
    if not (api and factionID and api.isAccountWideRep) then return false end
    if api.isAccountWideRep(factionID) ~= false then return false end
    return not (api.isMajorFaction and api.isMajorFaction(factionID))
end

local function requirement(kind, text, lookups, snap, extra, knownIDs)
    local r = { kind = kind, text = text }
    if kind == "reputation" then
        local standing = lookups:Standing(extra)
        r.standingText = extra
        local known = knownIDs or {}
        if standing and standing.kind == "renown" then
            r.level, r.isRenown = standing.level, true
            local m = known.majorID and { status = "unique", row = { id = known.majorID } } or lookups:MajorFaction(text)
            if m.status == "unique" then r.majorID = m.row.id end
            if m.status == "unique" and snap.renown then
                local have = snap.renown(m.row.id)
                if have ~= nil then
                    r.have, r.need = have, standing.level
                    r.status = have >= standing.level and "met" or "short"
                end
            end
        elseif (standing and standing.kind == "reaction") or (known.factionID and known.level) then
            if known.level then standing = { kind = "reaction", level = known.level } end
            r.level = standing.level
            local f = known.factionID and { status = "unique", row = { id = known.factionID } } or lookups:Faction(text)
            if f.status == "unique" then r.factionID = f.row.id end
            if f.status == "unique" and snap.reaction then
                local have = snap.reaction(f.row.id)
                if have ~= nil then
                    r.have, r.need = have, standing.level
                    r.status = have >= standing.level and "met" or "short"
                    -- a Paragon reward needs more than Exalted, so Exalted alone is no check mark
                    if r.status == "met" and text and text:find("(Paragon)", 1, true) then r.status = nil end
                end
            end
            -- not reached here, but another character may have it
            if r.factionID and r.status ~= "met" and Evaluator.CharacterSpecific(lookups.api, r.factionID) then r.charSpecific = true end
        end
    elseif kind == "achievement" or kind == "quest" then
        -- extra = the decor recordID. Met if ANY confirmed ID is done (faction
        -- and same-name variants share a name); short only if every one answers no.
        -- stored IDs are checked as-is; names from the catalog are confirmed first
        local ids = knownIDs or (kind == "quest" and lookups:QuestIDs(extra, text) or lookups:AchievementIDs(extra, text))
        local check = kind == "quest" and snap.questDone or snap.achievement
        if #ids > 0 and check then
            local anyNo, anyYes = false, false
            for _, id in ipairs(ids) do
                local done = check(id)
                if done == true then anyYes = true elseif done == false then anyNo = true end
            end
            r.ids = ids
            if kind == "quest" and not anyYes and ns.QuestStart then r.onlyFor = ns.QuestStart.OtherRace(ids, snap.race) end
            if anyYes then r.status = "met" elseif anyNo then r.status = "short" end
            if kind == "quest" and not anyYes and snap.questDoneAccount then
                for _, id in ipairs(ids) do if snap.questDoneAccount(id) then r.warbandDone = true end end
            end
        end
    end
    r.status = r.status or "unknown"
    return r
end

local function evaluateOffer(offer, lookups, snap, recordID, unlock, owned)
    local e = { offer = offer, costs = {}, requirements = {} }
    for _, part in ipairs(offer.cost or {}) do
        e.costs[#e.costs + 1] = costPart(part, lookups, snap)
    end
    if offer.reputation then
        e.requirements[#e.requirements + 1] =
            requirement("reputation", offer.reputation.name, lookups, snap, offer.reputation.standing,
                { factionID = offer.reputation.factionID, level = offer.reputation.level, majorID = offer.reputation.majorID })
    end
    if offer.renown then
        -- "Ritual Sites Rank 3": a major faction's renown level, as Blizzard writes it
        local r = { kind = "renown", text = offer.renown, status = "unknown" }
        local name, lvl = offer.renown:match("^(.-)%s+Rank%s+(%d+)$")
        if not name then name, lvl = offer.renown:match("^(.-)%s+%-?%s*Renown%s+(%d+)$") end
        if name and lookups.MajorFaction then
            local m = offer.renownMajorID and { status = "unique", row = { id = offer.renownMajorID } } or lookups:MajorFaction(name)
            r.text, r.standingText, r.level = name, "Rank " .. lvl, tonumber(lvl)
            if m.status == "unique" then
                r.majorID = m.row.id
                local have = snap.renown and snap.renown(m.row.id)
                if have ~= nil then
                    r.have, r.need = have, tonumber(lvl)
                    r.status = have >= r.need and "met" or "short"
                    if r.status == "short" and ns.Corrections.pastSeason[m.row.id] then r.status = "unknown" end
                end
            end
        end
        e.requirements[#e.requirements + 1] = r
    end
    if offer.requiredAchievement then
        e.requirements[#e.requirements + 1] = requirement("achievement", offer.requiredAchievement, lookups, snap, recordID, offer.reqAchIDs)
    end
    if offer.requiredQuest then
        e.requirements[#e.requirements + 1] = requirement("quest", offer.requiredQuest, lookups, snap, recordID, offer.reqQuestIDs)
        -- a quest item is on sale while you're on the quest
        local r = e.requirements[#e.requirements]
        if offer.during and r.status == "short" and snap.onQuest then
            for _, id in ipairs(r.ids or {}) do if snap.onQuest(id) then r.status = "met" end end
        end
    end
    -- a class hall vendor: only that class can get there
    if offer.class then
        local mine = snap.class
        e.requirements[#e.requirements + 1] = { kind = "class", text = ns.ClassName(offer.class), class = offer.class,
            status = mine and (mine == offer.class and "met" or "short") or "unknown" }
    end
    -- a vendor that sells it to one race only
    local raceOK = true
    if offer.races then
        raceOK = nil -- not saved for this character yet
        if snap.race then
            raceOK = false
            for _, id in ipairs(offer.races) do if id == snap.race then raceOK = true end end
        end
        if offer.kind == "vendor" then
            e.requirements[#e.requirements + 1] = { kind = "race", text = ns.RaceNames(offer.races),
                status = raceOK and "met" or (raceOK == false and "short") or "unknown" }
        end
    end
    -- a covenant's own vendor, and the Renown with it that decor asks for
    if offer.covenant then
        local id, need = offer.covenant[1], offer.covenant[2]
        local r = { kind = "covenant", text = ns.CovenantName(id), standingText = "Renown " .. need, level = need, status = "unknown" }
        if snap.covenant then
            r.have, r.need = snap.covenant == id and snap.covenantRenown or 0, need
            r.status = r.have >= need and "met" or "short"
        end
        e.requirements[#e.requirements + 1] = r
    end
    -- sold only once you've found or earned it: a copy you own is the proof
    if offer.after then
        e.requirements[#e.requirements + 1] = { kind = "after", after = offer.after, text = offer.afterName,
            status = owned == nil and "unknown" or (owned > 0 and "met" or "short") }
    end
    -- an endeavor-only vendor: there only while your neighborhood runs it
    if offer.endeavor then
        local r = { kind = "endeavor", text = offer.endeavor, status = "unknown" }
        local m = snap.endeavor and snap.endeavor(offer.endeavorID, recordID)
        if m == true then r.status = "met" elseif m == false then r.status = "short" end
        r.endeavorID, r.milestone = offer.endeavorID, offer.milestone
        e.requirements[#e.requirements + 1] = r
    end
    -- a condition from the vendor's note we can't check ourselves
    if offer.noteReq then
        e.requirements[#e.requirements + 1] = { kind = "text", text = offer.noteReq, status = "unknown" }
    end
    -- a requirement the merchant window showed that we can't check ourselves
    for _, t in ipairs(offer.learnedText or {}) do
        e.requirements[#e.requirements + 1] = { kind = "text", text = "Requires " .. t, status = "unknown" }
    end
    -- Decor that is also a quest or achievement reward: the vendor only sells
    -- it once that's done (Blizzard: "already unlocked on its vendor").
    if offer.kind == "vendor" and unlock then
        if unlock.quest and not offer.requiredQuest then
            local r = requirement("quest", unlock.quest, lookups, snap, recordID, unlock.questIDs); r.unlock = true
            e.requirements[#e.requirements + 1] = r
        end
        if unlock.achievement and not offer.requiredAchievement then
            local r = requirement("achievement", unlock.achievement, lookups, snap, recordID, unlock.achievementIDs); r.unlock = true
            e.requirements[#e.requirements + 1] = r
        end
    end
    -- A quest or achievement source: done = the decor is unlocked for this
    -- character; not done = do it first.
    -- (a weekly quest with a random reward unlocks nothing: no status to show)
    if (offer.kind == "quest" or offer.kind == "achievement") and offer.name and not offer.weekly then
        local r = requirement(offer.kind, offer.name, lookups, snap, recordID, offer.ids)
        r.isSource = true
        e.requirements[#e.requirements + 1] = r
        e.unlockedBy = r.status == "met" and raceOK and offer.kind or nil
    end
    -- Offer-level status.
    local short, unknownCost, unknownReq = false, false, false
    for _, c in ipairs(e.costs) do
        if c.status == "short" then short = true elseif c.status == "unknown" then unknownCost = true end
    end
    for _, r in ipairs(e.requirements) do
        if r.status == "short" then short = true elseif r.status == "unknown" then unknownReq = true end
    end
    e.hasPrice = #e.costs > 0
    -- a neighborhood vendor sells to both; when your own faction's sells it too, that one comes first
    local foreign = offer.faction ~= nil and snap.faction ~= nil and offer.faction ~= snap.faction
    e.otherFaction = foreign and not offer.sellsToAll
    e.farSide = offer.sellsToAll and offer.side ~= nil and snap.faction ~= nil and offer.side ~= snap.faction or nil
    -- The game won't report another faction's reputation (or the like) to this
    -- character. The offer is already "other faction", so say that, not "unknown".
    if e.otherFaction then
        for _, r in ipairs(e.requirements) do
            if r.status == "unknown" then r.status = "otherFaction" end
        end
    end
    if not e.hasPrice then
        if short then e.status = VERDICT.SHORT
        elseif e.unlockedBy then e.status = VERDICT.CAN_GET
        elseif offer.kind == "profession" then
            -- crafted decor: craft it, or buy it from the Auction House
            e.status, e.viaCraft = VERDICT.CAN_GET, true
        end
    elseif short then
        e.status = VERDICT.SHORT
    elseif unknownCost then
        e.status = VERDICT.PRICE_UNKNOWN
    elseif unknownReq then
        e.status = VERDICT.PRICE_OK_UNCHECKED
    else
        e.status = VERDICT.CAN_GET
    end
    return e
end

-- Smallest shortfall first, so the verdict names the closest option.
local function shortfall(e)
    local total = 0
    for _, c in ipairs(e.costs) do if c.missing then total = total + 1 end end
    for _, r in ipairs(e.requirements) do if r.status == "short" then total = total + 1 end end
    return total
end

-- fixed = Fixes:Apply(...) result; owned = how many the warband has. Returns { verdict, best = offer evaluation, offers = {...} }.
function Evaluator.Evaluate(fixed, lookups, snap, owned)
    local result = { offers = {}, listedConditions = {} }
    local unlock
    for _, offer in ipairs(fixed.offers or {}) do
        if (offer.kind == "quest" or offer.kind == "achievement") and offer.name and not offer.weekly then
            unlock = unlock or {}
            if not unlock[offer.kind] then unlock[offer.kind], unlock[offer.kind .. "IDs"] = offer.name, offer.ids end
        end
    end
    for _, offer in ipairs(fixed.offers or {}) do
        if offer.kind ~= "note" then
            result.offers[#result.offers + 1] = evaluateOffer(offer, lookups, snap, fixed.recordID, unlock, owned)
        elseif offer.requiredQuest or offer.requiredAchievement or offer.reputation then
            -- Blizzard listed a condition in its own block, not tied to one source.
            -- We show it, and never claim "can get" while it stands unchecked.
            local n = evaluateOffer(offer, lookups, snap, fixed.recordID)
            for _, r in ipairs(n.requirements) do result.listedConditions[#result.listedConditions + 1] = r end
        end
    end
    if #result.offers == 0 then result.verdict = VERDICT.NONE; return result end

    local mine, other = {}, {}
    for _, e in ipairs(result.offers) do
        if e.otherFaction then other[#other + 1] = e else mine[#mine + 1] = e end
    end
    if #mine == 0 then result.verdict = VERDICT.OTHER_FACTION; result.best = other[1]; return result end

    local order = { VERDICT.CAN_GET, VERDICT.PRICE_OK_UNCHECKED, VERDICT.SHORT, VERDICT.PRICE_UNKNOWN }
    for _, v in ipairs(order) do
        local best
        for _, e in ipairs(mine) do
            if e.status == v and (not best or (v == VERDICT.SHORT and shortfall(e) < shortfall(best)) or (best.farSide and not e.farSide and (v ~= VERDICT.SHORT or shortfall(e) == shortfall(best)))) then
                best = e
            end
        end
        if best then
            if v == VERDICT.CAN_GET then
                for _, r in ipairs(result.listedConditions) do
                    if r.status == "short" then v = VERDICT.SHORT; break end
                    if r.status == "unknown" then v = VERDICT.PRICE_OK_UNCHECKED end
                end
            end
            -- more copies are sold only to those who got it from the Shop or a promotion: say that
            if v == VERDICT.SHORT and best.offer.after then
                for _, e in ipairs(mine) do
                    if e.offer.kind == "shop" or e.offer.kind == "promotion" then v, best = VERDICT.SHOP, e; break end
                end
            end
            result.verdict, result.best = v, best
            return result
        end
    end
    local allShop = true
    for _, e in ipairs(mine) do
        if e.offer.kind ~= "shop" and e.offer.kind ~= "promotion" then allShop = false end
    end
    result.verdict = allShop and VERDICT.SHOP or VERDICT.NO_PRICE
    result.best = mine[1]
    return result
end

return Evaluator
