-- Housemate: character memory.
-- Pure logic. All game calls come in through `g` (see Core/Live.lua), so this
-- runs offline in tests. It saves, per character, only the values a decor
-- check can need, and answers "which of my characters has this?".
--
-- Rules:
--   * Blizzard's live data wins. Warband-wide currencies and reputations are
--     the same on every character, so they are never listed per character.
--     Warband-transferable currencies come live from Blizzard for every alt.
--   * Anything else saved from another character carries the time it was
--     saved ("as of"), and is never presented as live.
--   * Only characters with saved data are listed.
--
-- g fields (any may be missing; missing = can't check):
--   who()               -> { key, name, realm, faction, class, race, covenant, covenantRenown }
--   time()              -> number
--   money()             -> copper
--   currency(id)        -> { quantity, isAccountWide, isAccountTransferable }
--   altCurrency(id)     -> { { name, quantity }, ... }  (Blizzard's warband data)
--   reaction(factionID) -> standing level (1-8)
--   isAccountWideRep(factionID) -> bool
--   renown(majorFactionID) -> level
--   itemCount(itemID)   -> count in bags, bank and warband bank
--   questDone(questID)  -> bool (this character)
--   questDoneAccount(questID) -> bool (any warband character)
--   achievement(id)     -> completed (account), earnedByMe

local _, ns = ...
ns = ns or {}

local Characters = {}
Characters.__index = Characters
ns.Characters = Characters

-- Builds before 0.43 could save a character a second time, without its realm. Put both
-- together under the full name: the newer values win, the older ones fill the gaps.
local function join(db, blank, key)
    local a, b = db[blank], db[key]
    if (a.updated or 0) > (b.updated or 0) then a, b = b, a end -- b is the newer one
    for k, v in pairs(a) do
        if b[k] == nil then b[k] = v
        elseif type(v) == "table" and type(b[k]) == "table" then
            for id, x in pairs(v) do if b[k][id] == nil then b[k][id] = x end end
        end
    end
    db[key], db[blank] = b, nil
end
local function noRealm(rec) return type(rec) == "table" and (rec.realm == nil or rec.realm == "") end
local function sameOne(a, b) return a.name == b.name and a.class == b.class and a.race == b.race end

-- db: the account-wide SavedVariables table for characters (kept by Live).
-- interest: { currencies = {ids}, factions = {ids}, majors = {ids}, items = {ids}, quests = {ids} }
function Characters.New(db, g, interest)
    local self = setmetatable({ db = db or {}, g = g or {}, interest = interest or {} }, Characters)
    -- builds before 0.14.5 saved a plain standing for friendships, not the rank
    for _, rec in pairs(self.db) do
        if type(rec) == "table" and not rec.ranks then
            for id in pairs(ns.Corrections and ns.Corrections.friendship or {}) do if rec.factions then rec.factions[id] = nil end end
            rec.ranks = true
        end
    end
    local blanks = {}
    for key, rec in pairs(self.db) do if noRealm(rec) then blanks[#blanks + 1] = key end end
    for _, blank in ipairs(blanks) do
        local twin, n = nil, 0
        for key, rec in pairs(self.db) do if type(rec) == "table" and not noRealm(rec) and sameOne(rec, self.db[blank]) then twin, n = key, n + 1 end end
        if n == 1 then
            local realm = self.db[twin].realm
            join(self.db, blank, twin); self.db[twin].realm = realm
        end
    end
    return self
end

local function call(fn, ...)
    if not fn then return nil end
    return fn(...)
end

function Characters:Key()
    local w = call(self.g.who)
    return w and w.key, w
end

function Characters:Record(create)
    local key, w = self:Key()
    if not key then return nil end
    local rec = self.db[key]
    -- saved without its realm before, and this is that character
    local blank = self.db[(w.name or "") .. "-"]
    if not rec and noRealm(blank) and blank.class == w.class then rec, self.db[key], self.db[w.name .. "-"] = blank, blank, nil end
    if not rec and create then
        rec = { currencies = {}, factions = {}, renown = {}, items = {}, quests = {}, ranks = true }
        self.db[key] = rec
    end
    if rec and w then
        rec.name, rec.realm, rec.faction, rec.class, rec.race = w.name, w.realm, w.faction, w.class, w.race or rec.race
        rec.covenant, rec.covenantRenown = w.covenant or rec.covenant, w.covenantRenown or rec.covenantRenown
    end
    return rec
end

-- Save the current character. parts = nil (everything) or a set such as
-- { money = true, currencies = true }. Returns the record, and true when any
-- value a decor check can need is different from the last read.
function Characters:Snapshot(parts)
    local rec = self:Record(true)
    if not rec then return nil, false end
    local g, I = self.g, self.interest
    local all = parts == nil
    local function want(p) return all or parts[p] end
    local seen, changed = self.seen or {}, false
    self.seen = seen
    local function note(kind, id, value)
        local s = seen[kind]
        if not s then s = {}; seen[kind] = s end
        if s[id] ~= value then s[id] = value; changed = true end
    end

    if want("money") then rec.money = call(g.money); note("money", 1, rec.money) end
    if want("currencies") then
        for _, id in ipairs(I.currencies or {}) do
            local c = call(g.currency, id)
            if c and c.quantity then
                note("currency", id, c.quantity)
                -- warband-wide currencies are shared: nothing per character to save
                if not c.isAccountWide then rec.currencies[id] = c.quantity end
            end
        end
    end
    if want("factions") then
        for _, id in ipairs(I.factions or {}) do
            local r = call(g.reaction, id)
            if r then
                note("faction", id, r)
                if not call(g.isAccountWideRep, id) then rec.factions[id] = r end
            end
        end
    end
    if want("renown") then
        for _, id in ipairs(I.majors or {}) do
            local r = call(g.renown, id)
            if r then note("renown", id, r); rec.renown[id] = r end
        end
    end
    if want("items") then
        rec.inWarbandBank = nil -- no longer saved
        for _, id in ipairs(I.items or {}) do
            local n = call(g.itemCount, id)
            if n then
                note("item", id, n); rec.items[id] = n
            end
        end
    end
    if want("quests") and I.quests and #I.quests > 0 then
        -- only the quests decor needs, each with a clear yes or no. A quest that
        -- was never checked on this character stays nil, so it is never "not done".
        local saved = {}
        for _, id in ipairs(I.quests) do
            local done = call(g.questDone, id)
            if done ~= nil then saved[id] = done and true or false; note("quest", id, saved[id]) else saved[id] = rec.quests[id] end
        end
        rec.quests = saved
    end
    rec.updated = call(g.time)
    return rec, changed
end

-- One quest turned in: record it without a full snapshot. Returns true when
-- decor needs that quest (any other quest is not saved).
function Characters:QuestTurnedIn(questID)
    if not self.questSet or self.questSetFor ~= self.interest then
        self.questSet, self.questSetFor = {}, self.interest
        for _, id in ipairs(self.interest.quests or {}) do self.questSet[id] = true end
    end
    if not self.questSet[questID] then return false end
    local rec = self:Record(true)
    if rec then rec.quests[questID] = true; rec.updated = call(self.g.time) end
    return true
end

-- Remember each answer of fn for as long as the returned function lives
-- (one round of checks), so the game is asked once per ID.
local function memo(fn)
    if not fn then return nil end
    local got = {}
    return function(id)
        local v = got[id]
        if v == nil then
            v = fn(id)
            got[id] = v == nil and memo or v
            return v
        end
        if v == memo then return nil end
        return v
    end
end

-- The snapshot the Evaluator reads for the current character: always live.
function Characters:Current()
    local g = self.g
    local w = call(g.who) or {}
    return {
        name = w.name, faction = w.faction, class = w.class, race = w.race,
        covenant = w.covenant, covenantRenown = w.covenantRenown,
        money = call(g.money),
        currency = function(id) local c = call(g.currency, id); return c and c.quantity end,
        reaction = g.reaction, renown = g.renown, itemCount = g.itemCount,
        questDone = g.questDone, questDoneAccount = g.questDoneAccount,
        onQuest = function(id) return C_QuestLog.IsOnQuest and C_QuestLog.IsOnQuest(id) or false end,
        achievement = function(id) local done = call(g.achievement, id); return done end,
        -- your neighborhood's endeavor: known for the character you're playing only
        endeavor = function(id, recordID) return ns.Endeavor and ns.Endeavor.Matches(id, recordID) end,
    }
end

-- Other characters for one check. kind = "currency" | "money" | "reaction" |
-- "renown" | "item" | "quest". Returns a list of
--   { name, realm, faction, value, live = true|false, at = time or nil }
-- sorted by value (highest first), or nil when the value is shared by the
-- whole warband (nothing per character to show).
function Characters:Others(kind, id)
    local g = self.g
    local myKey = self:Key()
    local out = {}

    if kind == "currency" then
        local c = call(g.currency, id)
        if c and c.isAccountWide then return nil end
        if c and c.isAccountTransferable and g.altCurrency then
            for _, a in ipairs(call(g.altCurrency, id) or {}) do
                if a.quantity and a.quantity > 0 then
                    out[#out + 1] = { name = a.name, value = a.quantity, live = true }
                end
            end
            table.sort(out, function(x, y) return x.value > y.value end)
            return out
        end
    end
    if kind == "reaction" and call(g.isAccountWideRep, id) then return nil end

    local field = ({ currency = "currencies", reaction = "factions", renown = "renown", item = "items", quest = "quests" })[kind]
    for key, rec in pairs(self.db) do
        if key ~= myKey then
            local v
            if kind == "money" then v = rec.money
            elseif field and rec[field] then v = rec[field][id] end
            if v ~= nil and v ~= 0 and v ~= false then
                out[#out + 1] = { name = rec.name, realm = rec.realm, faction = rec.faction, value = v, live = false, at = rec.updated }
            end
        end
    end
    table.sort(out, function(x, y)
        local a, b = x.value, y.value
        if type(a) ~= "number" then a = a and 1 or 0 end
        if type(b) ~= "number" then b = b and 1 or 0 end
        return a > b
    end)
    return out
end

-- Every known character as an Evaluator snapshot: the current one live, the
-- others from saved data. Shared values (warband-wide currencies and
-- reputations, account achievements, warband quest flags) come live for all.
-- Warband-transferable currencies come live from Blizzard's warband data.
-- A value that was never saved stays nil, so it can't count as met.
-- Returns { { key, name, realm, faction, class, isMe, live, at, snap }, ... },
-- the current character first.
function Characters:Snapshots()
    -- one shared, remembered read per ID for this round
    local g = setmetatable({}, { __index = self.g })
    for _, k in ipairs({ "currency", "reaction", "isAccountWideRep", "renown", "itemCount", "questDone", "questDoneAccount", "achievement" }) do g[k] = memo(self.g[k]) end
    local myKey = self:Key()
    local out = {}
    local w = call(g.who) or {}
    local me = self:Current()
    me.currency = function(id) local c = call(g.currency, id); return c and c.quantity end
    me.reaction, me.renown, me.itemCount = g.reaction, g.renown, g.itemCount
    me.questDone, me.questDoneAccount, me.achievement = g.questDone, g.questDoneAccount, g.achievement
    out[1] = { key = myKey, name = w.name, realm = w.realm, faction = w.faction, class = w.class, isMe = true, live = true, snap = me }
    local altCache = {}
    local weekly, reset = ns.Corrections and ns.Corrections.weeklyItem or {}, call(self.g.weeklyReset)
    local function altAmount(id, name)
        local list = altCache[id]
        if list == nil then
            list = {}
            for _, a in ipairs(call(g.altCurrency, id) or {}) do if a.name then list[a.name] = a.quantity or 0 end end
            altCache[id] = list
        end
        return list[name]
    end
    for key, rec in pairs(self.db) do
        if key ~= myKey and rec.name then
            local snap = {
                name = rec.name, realm = rec.realm, faction = rec.faction, class = rec.class, race = rec.race, recordedAt = rec.updated,
                covenant = rec.covenant, covenantRenown = rec.covenantRenown,
                money = rec.money,
                currency = function(id)
                    local c = call(g.currency, id)
                    if c and c.isAccountWide then return c.quantity end
                    if c and c.isAccountTransferable and g.altCurrency then
                        local v = altAmount(id, rec.name)
                        if v ~= nil then return v end
                    end
                    return rec.currencies and rec.currencies[id]
                end,
                reaction = function(id)
                    if call(g.isAccountWideRep, id) then return call(g.reaction, id) end
                    return rec.factions and rec.factions[id]
                end,
                renown = function(id)
                    local v = rec.renown and rec.renown[id]
                    if v == nil then v = call(g.renown, id) end
                    return v
                end,
                itemCount = function(id)
                    -- gone at the weekly reset: a count saved before it is 0 now
                    if weekly[id] and reset and (rec.updated or 0) < reset then return 0 end
                    return rec.items and rec.items[id]
                end,
                questDone = function(id)
                    return rec.quests and rec.quests[id] -- true, false, or nil when it was never checked
                end,
                questDoneAccount = g.questDoneAccount,
                achievement = function(id) return (call(g.achievement, id)) end,
            }
            out[#out + 1] = { key = key, name = rec.name, realm = rec.realm, faction = rec.faction, class = rec.class, live = false, at = rec.updated, snap = snap }
        end
    end
    table.sort(out, function(a, b)
        if a.isMe ~= b.isMe then return a.isMe == true end
        return (a.name or "") < (b.name or "")
    end)
    return out
end

-- Settings > Data: list and remove saved characters.
function Characters:List()
    local out = {}
    for key, rec in pairs(self.db) do
        out[#out + 1] = { key = key, name = rec.name, realm = rec.realm, faction = rec.faction, updated = rec.updated }
    end
    table.sort(out, function(a, b) return (a.updated or 0) > (b.updated or 0) end)
    return out
end

function Characters:Forget(key)
    self.db[key] = nil
end

return Characters
