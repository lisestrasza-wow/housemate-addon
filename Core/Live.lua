-- Housemate: the connection to the live game.
-- Read-only Blizzard API calls only: no protected functions, no automation,
-- nothing that changes the game. Every call is wrapped so an error or a
-- 12.x secret value becomes "can't check" instead of breaking anything.
-- Updates are driven by Blizzard's own events, debounced.

local _, ns = ...
ns = ns or {}

local Live = {}
ns.Live = Live

-- Turn errors and secret values into nil.
local function safe(fn, ...)
    if not fn then return nil end
    local ok, a, b, c = pcall(fn, ...)
    if not ok then return nil end
    if issecretvalue and (issecretvalue(a) or issecretvalue(b) or issecretvalue(c)) then return nil end
    return a, b, c
end

---------------------------------------------------------------------------
-- Game reads used by Characters (g) and Lookups (api)
---------------------------------------------------------------------------
Live.g = {
    who = function()
        local name, realm = safe(UnitFullName, "player")
        realm = realm or safe(GetNormalizedRealmName)
        if not name then return nil end
        local _, class = safe(UnitClass, "player")
        local _, _, race = safe(UnitRace, "player")
        local covenant = safe(C_Covenants and C_Covenants.GetActiveCovenantID)
        local covenantRenown = safe(C_CovenantSanctumUI and C_CovenantSanctumUI.GetRenownLevel)
        return { covenant = covenant, covenantRenown = covenantRenown, key = name .. "-" .. (realm or "?"), name = name, realm = realm,
                 faction = safe(UnitFactionGroup, "player"), class = class, race = race }
    end,
    time = function() return time() end,
    weeklyReset = function() return safe(C_DateAndTime and C_DateAndTime.GetWeeklyResetStartTime) end,
    money = function() return safe(GetMoney) end,
    currency = function(id)
        local c = safe(C_CurrencyInfo.GetCurrencyInfo, id)
        if not c then return nil end
        return { name = c.name, quantity = c.quantity, iconFileID = c.iconFileID,
                 isAccountWide = c.isAccountWide, isAccountTransferable = c.isAccountTransferable }
    end,
    altCurrency = function(id)
        local list = safe(C_CurrencyInfo.FetchCurrencyDataFromAccountCharacters, id)
        if type(list) ~= "table" then return nil end
        local out = {}
        for _, a in ipairs(list) do
            out[#out + 1] = { name = a.fullCharacterName or a.characterName, quantity = a.quantity }
        end
        return out
    end,
    reaction = function(id)
        -- a friendship has its own ranks; the game reports the same standing for all of them
        if ns.Corrections.friendship[id] then
            local r = safe(C_GossipInfo and C_GossipInfo.GetFriendshipReputationRanks, id)
            return r and r.currentLevel and r.currentLevel > 0 and r.currentLevel or nil
        end
        local f = safe(C_Reputation.GetFactionDataByID, id)
        return f and f.reaction
    end,
    isAccountWideRep = function(id) return safe(C_Reputation.IsAccountWideReputation, id) end,
    isMajorFaction = function(id) return safe(C_Reputation.IsMajorFaction, id) end,
    renown = function(id) return safe(C_MajorFactions.GetCurrentRenownLevel, id) end,
    -- bags + bank + warband bank (C_Item.GetItemCount's documented options)
    itemCount = function(id) return safe(C_Item.GetItemCount, id, true, false, true, true) end,
    -- the same without the warband bank, which every character shares
    itemCountOwn = function(id) return safe(C_Item.GetItemCount, id, true, false, true, false) end,
    warbandMoney = function() return safe(C_Bank and C_Bank.FetchDepositedMoney, Enum.BankType and Enum.BankType.Account) end,
    questDone = function(id) return safe(C_QuestLog.IsQuestFlaggedCompleted, id) end,
    questDoneAccount = function(id) return safe(C_QuestLog.IsQuestFlaggedCompletedOnAccount, id) end,
    -- completed is GetAchievementInfo's 4th value (safe() only passes 3 back)
    achievement = function(id)
        if not GetAchievementInfo then return nil end
        local ok, gotID, _, _, completed = pcall(GetAchievementInfo, id)
        if not ok or not gotID then return nil end
        if issecretvalue and issecretvalue(completed) then return nil end
        return completed and true or false
    end,
}

local lists = { factions = nil, majors = nil, currencies = nil }

Live.api = {
    currency = Live.g.currency,
    itemCount = Live.g.itemCount,
    isAccountWideRep = Live.g.isAccountWideRep,
    isMajorFaction = Live.g.isMajorFaction,
    allFactions = function() return lists.factions end,
    majorFactions = function() return lists.majors end,
    allCurrencies = function() return lists.currencies end,
    fileIDFromPath = function(path) return safe(GetFileIDFromPath, path) end,
    standingLabels = nil, -- filled at start from Blizzard's FACTION_STANDING_LABEL1..8
}

---------------------------------------------------------------------------
-- Name lists for Lookups, built in small batches after login so the game
-- never stalls. Combat pauses the work.
---------------------------------------------------------------------------
local function batched(first, last, size, fn, done)
    local i = first
    local function step()
        if InCombatLockdown() then C_Timer.After(1, step); return end
        local stop = math.min(i + size - 1, last)
        for j = i, stop do pcall(fn, j) end
        i = stop + 1
        if i <= last then C_Timer.After(0.02, step) else done() end
    end
    step()
end

function Live.BuildLists(done)
    local factions, currencies = {}, {}
    batched(1, 4000, 100, function(id)
        local f = C_Reputation.GetFactionDataByID(id)
        if f and f.name and f.name ~= "" and not f.isHeader then
            factions[#factions + 1] = { id = id, name = f.name, reaction = f.reaction }
        end
        local c = C_CurrencyInfo.GetCurrencyInfo(id)
        if c and c.name and c.name ~= "" then
            currencies[#currencies + 1] = { id = id, iconFileID = c.iconFileID }
        end
    end, function()
        local majors = {}
        for _, id in ipairs(safe(C_MajorFactions.GetMajorFactionIDs) or {}) do
            local m = safe(C_MajorFactions.GetMajorFactionData, id)
            if m and m.name then majors[#majors + 1] = { id = id, name = m.name, renown = Live.g.renown(id) } end
        end
        lists.factions, lists.currencies, lists.majors = factions, currencies, majors
        done()
    end)
end

---------------------------------------------------------------------------
-- Start: wire events to character snapshots.
--   saved    = the addon's account-wide SavedVariables table
--   interest = function() -> { currencies, factions, majors, items, quests }
--   onChange = function(parts) called after the current character changed
---------------------------------------------------------------------------
local EVENT_PARTS = {
    PLAYER_MONEY = "money",
    CURRENCY_DISPLAY_UPDATE = "currencies",
    UPDATE_FACTION = "factions",
    MAJOR_FACTION_RENOWN_LEVEL_CHANGED = "renown",
    BAG_UPDATE_DELAYED = "items",
}

function Live.Start(saved, interest, onReady, onChange)
    saved.characters = saved.characters or {}
    local labels = {}
    for i = 1, 8 do labels[i] = _G["FACTION_STANDING_LABEL" .. i] end
    Live.api.standingLabels = labels

    local chars = ns.Characters.New(saved.characters, Live.g, {})
    local lookups
    Live.characters = chars

    -- Changes are gathered for a second, never handled in combat, and passed on
    -- only when a value decor needs is really different (most bag events aren't).
    local pending, scheduled = {}, false
    local function flush()
        scheduled = false
        if InCombatLockdown() then return end -- PLAYER_REGEN_ENABLED picks it up
        if not next(pending) then return end
        local parts = pending
        pending = {}
        chars.interest = interest() or {}
        local _, changed = chars:Snapshot(parts)
        if changed and onChange then onChange(parts) end
    end
    local function queue(part)
        pending[part] = true
        if not scheduled and not InCombatLockdown() then scheduled = true; C_Timer.After(1, flush) end
    end

    local frame = CreateFrame("Frame")
    frame:RegisterEvent("PLAYER_LOGIN")
    frame:SetScript("OnEvent", function(_, event, a)
        if event == "PLAYER_LOGIN" then
            safe(C_CurrencyInfo.RequestCurrencyDataForAccountCharacters)
            Live.BuildLists(function()
                lookups = ns.Lookups.New(Live.api)
                Live.lookups = lookups
                for e in pairs(EVENT_PARTS) do frame:RegisterEvent(e) end
                frame:RegisterEvent("QUEST_TURNED_IN")
                frame:RegisterEvent("ACHIEVEMENT_EARNED")
                frame:RegisterEvent("ACCOUNT_CHARACTER_CURRENCY_DATA_RECEIVED")
                frame:RegisterEvent("PLAYER_REGEN_ENABLED")
                if onReady then onReady(chars, lookups) end -- takes the full baseline once the catalog is read
            end)
        elseif event == "PLAYER_REGEN_ENABLED" then
            if next(pending) and not scheduled then scheduled = true; C_Timer.After(1, flush) end
        elseif event == "QUEST_TURNED_IN" then
            if chars:QuestTurnedIn(a) and onChange then onChange({ quests = true }) end
        elseif event == "ACHIEVEMENT_EARNED" then
            if onChange then onChange({ achievements = true }) end
        elseif event == "ACCOUNT_CHARACTER_CURRENCY_DATA_RECEIVED" then
            if onChange then onChange({ altCurrencies = true }) end
        elseif EVENT_PARTS[event] then
            queue(EVENT_PARTS[event])
        end
    end)
    return chars
end

return Live
