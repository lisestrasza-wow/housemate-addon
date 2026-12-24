-- Housemate (dev build): wires the data layer together.
-- Browser: /housemate or /hmate (dev: /dapp). Test window: /dadev.

local addonName, ns = ...

local App = {}
ns.App = App

App.fixes = ns.Fixes.New({
    corrections = ns.Corrections,
    offerFaction = ns.FactionLabels and ns.FactionLabels.offerFaction,
    vendorFaction = ns.VendorFaction,
    vendorNotes = ns.VendorNotes,
    zoneFaction = ns.Corrections and ns.Corrections.zoneFaction,
    sourceOverrides = ns.SourceOverrides,
    vendors = ns.Vendors,
})

-- Saved for Later: decor to get soon, for the whole account. { [recordID] = when }
-- Collected decor stays on the list until the player removes it.
-- (Under "wishlist" in the saved data, its name until 0.21, so nobody loses a list.)
function App.ToggleLater(recordID)
    local list = App.later
    if not list then return end
    if list[recordID] then list[recordID] = nil else list[recordID] = time() end
    if ns.Browser then ns.Browser.LaterChanged() end
end
-- Add or remove many at once (one redraw, not one per item).
function App.AddToLater(ids)
    local list = App.later
    if not list then return end
    local now = time()
    for _, id in ipairs(ids) do list[id] = list[id] or now end
    if ns.Browser then ns.Browser.LaterChanged() end
end
function App.RemoveFromLater(ids)
    local list = App.later
    if not list then return end
    for _, id in ipairs(ids) do list[id] = nil end
    if ns.Browser then ns.Browser.LaterChanged() end
end

-- Event-only vendors: only count as "now" while Blizzard's calendar says the event is on.
local function applyEvents(res, now)
    for _, e in ipairs(res.offers or {}) do
        e.event = e.offer.availability and ns.Events.Status(e.offer.availability, now) or nil
    end
    local b = res.best
    if b and b.event and not b.event.on and (res.verdict == "canGet" or res.verdict == "short" or res.verdict == "priceOkUnchecked") then
        local alt
        for _, e in ipairs(res.offers) do
            if not e.otherFaction and (not e.event or e.event.on) and (e.status == "canGet" or e.status == "short") then alt = e; break end
        end
        if alt then res.best, res.verdict = alt, alt.status else res.verdict = "eventOnly" end
    end
    return res
end

-- Answers for every catalog item, kept in one store until something changes.
--   me     = [recordID] result for the character you're playing
--   alt    = [character key][recordID] verdict word only (small; full results
--            for an alt are worked out when you open an item)
--   pick   = [recordID] full result for the character picked at the top
--   bucket = [recordID] status, prog = [recordID] progress toward the price
-- A new store is filled a few milliseconds at a time (App.Warm) while the
-- window keeps showing the old one, so nothing freezes the game.
local SLICE = 4 -- milliseconds of work per frame
local function newStore(old, keepAlts)
    return { me = {}, alt = keepAlts and old and old.alt or {}, pick = {}, bucket = {}, prog = {}, ready = false, forKey = App.forKey }
end
local store = newStore()
local active = store   -- the store being read or filled right now
local stale, dropAlts, infoStale = false, false, false
local warming, warmDone

local function windowShown() return ns.Browser and ns.Browser.IsShown and ns.Browser.IsShown() end

-- parts: what changed (nil = everything). Bag and quest changes only touch the
-- character you're playing, so the alts' answers are kept.
local KEEP_ALTS = { items = true, quests = true }
function App.Invalidate(parts)
    local keep = parts ~= nil
    for p in pairs(parts or {}) do if not KEEP_ALTS[p] then keep = false end end
    if windowShown() and store.ready then
        stale = true
        dropAlts = dropAlts or not keep
    else
        store = newStore(store, keep and not dropAlts)
        active, stale, warming = store, false, nil
        dropAlts = false
    end
end

-- Fresh counts (owned, stored, placed) from Blizzard's catalog for one item.
function App.RefreshInfo(entry)
    local ok, info = pcall(C_HousingCatalog.GetCatalogEntryInfoByRecordID, Enum.HousingCatalogEntryType.Decor, entry.recordID)
    if ok and info then entry.info = info end
end

function App.Ready() return store.ready end
function App.NeedsWarm() return not store.ready or stale or infoStale or store.forKey ~= App.forKey end

-- Fill a new store in small slices, then call onDone.
local clock = debugprofilestop or function() return 0 end
function App.Warm(onDone)
    warmDone = onDone or warmDone
    if warming then return end
    if not App.NeedsWarm() then
        local fn = warmDone; warmDone = nil
        if fn then fn() end
        return
    end
    local onlyPick = store.ready and not stale and not infoStale -- just another character picked
    local job = newStore(store, not dropAlts)
    if onlyPick then job.me, job.chars = store.me, store.chars end
    local readInfo = infoStale
    stale, dropAlts, infoStale, warming = false, false, false, job
    local list, i = {}, 1
    for _, e in pairs(ns.Catalog.entries) do list[#list + 1] = e end
    local function slice()
        local t0 = clock()
        while i <= #list do
            if readInfo then App.RefreshInfo(list[i]) end
            App.Bucket(list[i])
            if ns.Browser and ns.Browser.Facts then ns.Browser.Facts(list[i]) end
            i = i + 1
            if clock() - t0 > SLICE then return end
        end
    end
    local function step()
        if warming ~= job then return end -- replaced meanwhile
        -- the old answers are on screen: a fight can wait for the new ones
        if store.ready and InCombatLockdown() then C_Timer.After(1, step); return end
        active = job
        local ok, err = pcall(slice)
        active = store
        if not ok then
            ns.ErrorLog.Add("App.Warm", err)
            i = i + 1 -- skip the item that failed
        end
        if i <= #list then C_Timer.After(0, step); return end
        job.ready = true
        store, active, warming = job, job, nil
        if ns.Browser and ns.Browser.ResetCounts then ns.Browser.ResetCounts() end
        local fn = warmDone; warmDone = nil
        if fn then fn() end
        if stale then App.RequestRefresh() end -- something changed while we worked
    end
    step()
end

-- The window closed: give the memory back after a while.
function App.Release()
    C_Timer.After(60, function()
        if windowShown() then return end
        store = newStore()
        active, warming, stale, dropAlts = store, nil, false, false
    end)
end

-- Redraw open windows: at most once per moment, and never during combat
-- (a fight can fire many events; we catch up afterwards).
local refreshQueued, combatDirty = false, false
local function doRefresh()
    refreshQueued = false
    if InCombatLockdown() then combatDirty = true; return end
    if ns.TestWindow then ns.TestWindow.Refresh() end
    if not windowShown() then return end
    if ns.Catalog.ready and App.lookups and App.NeedsWarm() then App.Warm(ns.Browser.Refresh) else ns.Browser.Refresh() end
end
function App.RequestRefresh()
    if InCombatLockdown() then combatDirty = true; return end
    if refreshQueued then return end
    refreshQueued = true
    C_Timer.After(0.3, doRefresh)
end
local combatWatch = CreateFrame("Frame")
combatWatch:RegisterEvent("PLAYER_REGEN_ENABLED")
combatWatch:SetScript("OnEvent", function() if combatDirty then combatDirty = false; App.RequestRefresh() end end)

-- Every known character: the current one first, then saved alts.
function App.Characters()
    if not active.chars and App.characters then active.chars = App.characters:Snapshots() end
    return active.chars or {}
end

-- How much you have of a "currency", an "item" or "money": the character picked at
-- the top, or everyone together (then also who has what). nil when it was never saved.
function App.Held(kind, id)
    if not App.characters then return nil end
    local chars = App.Characters()
    if App.forKey ~= "warband" then
        for _, c in ipairs(chars) do
            if c.key == App.forKey then
                if kind == "currency" then return c.snap.currency(id) end
                if kind == "item" then return c.snap.itemCount(id) end
                return c.snap.money
            end
        end
    end
    return App.characters:Total(kind, id, chars)
end

function App.Result(entry)
    if not (entry and App.lookups and App.characters) then return nil end
    local r = active.me[entry.recordID]
    if r == nil then
        local me = App.Characters()[1]
        r = me and applyEvents(ns.Evaluator.Evaluate(entry.fixed, App.lookups, me.snap, App.Owned(entry.info)), time()) or false
        active.me[entry.recordID] = r
    end
    return r or nil
end

-- Evaluate one catalog entry for the current character, straight from the game.
function App.Evaluate(entry)
    if not (entry and App.lookups and App.characters) then return nil end
    App.RefreshInfo(entry)
    return applyEvents(ns.Evaluator.Evaluate(entry.fixed, App.lookups, App.characters:Current(), App.Owned(entry.info)), time())
end

-- The full result for one character. Kept only for the one picked at the top.
function App.ResultFor(entry, c)
    if c.isMe then return App.Result(entry) end
    local picked = c.key == active.forKey
    local r = picked and active.pick[entry.recordID] or nil
    if not r then
        r = applyEvents(ns.Evaluator.Evaluate(entry.fixed, App.lookups, c.snap, App.Owned(entry.info)), time())
        if picked then active.pick[entry.recordID] = r end
    end
    return r
end

local function verdictFor(entry, c)
    if c.isMe then local r = App.Result(entry); return r and r.verdict end
    local list = active.alt[c.key]
    if not list then list = {}; active.alt[c.key] = list end
    local v = list[entry.recordID]
    if not v then v = App.ResultFor(entry, c).verdict; list[entry.recordID] = v end
    return v
end

-- One item for the whole warband: { { char = c, res = result }, ... },
-- current character first (its result is App.Result).
function App.Warband(entry)
    local w = {}
    for _, c in ipairs(App.Characters()) do
        local res = App.ResultFor(entry, c)
        if res then w[#w + 1] = { char = c, res = res } end
    end
    return w
end

-- Whose answer the Decor tab shows: "warband" (default) or a character key.
App.forKey = "warband"

-- The short answer for one item under App.forKey:
-- { can = true|false|nil, res = result to describe, who = { names that can buy now } }
-- can = true: someone in scope can get it now; false: we know nobody can yet;
-- nil: can't be judged (no price, drop, profession...).
local KNOWN_NO = { short = true, otherFaction = true, eventOnly = true }
function App.Answer(entry)
    local who, res, anyNo = {}, nil, false
    local all = active.forKey == "warband"
    for _, c in ipairs(App.Characters()) do
        if all or active.forKey == c.key then
            local v = verdictFor(entry, c)
            if v == "canGet" then who[#who + 1] = c.name or "" end
            if KNOWN_NO[v] then anyNo = true end
            -- describe with the current character's result when it's in scope, else the picked one's
            if c.isMe or not all then res = App.ResultFor(entry, c) end
        end
    end
    local can
    if #who > 0 then can = true elseif anyNo then can = false end
    return { can = can, res = res, who = who }
end

-- Status of one item: "collected" | "canNow" | "close" | "cantYet" | "others"
-- (not owned, nothing to check: drop, craft, shop...), and progress toward the price.
function App.Owned(info)
    return (info.totalNumStored or 0) + (info.remainingRedeemable or 0) + (info.totalNumPlaced or 0)
end
function App.Bucket(entry)
    if App.Owned(entry.info) > 0 then return "collected" end
    local id = entry.recordID
    local b = active.bucket[id]
    if not b then
        local a = App.Answer(entry)
        local _, _, p = ns.ItemPanel.Badge(a.res)
        if a.can == true then b = "canNow"
        elseif a.can == false then b = (p and p >= 0.5) and "close" or "cantYet"
        else b = "others" end
        active.bucket[id], active.prog[id] = b, p
    end
    return b, active.prog[id]
end

local loader = CreateFrame("Frame")
loader:RegisterEvent("ADDON_LOADED")
loader:SetScript("OnEvent", function(self, event, name)
    if name ~= addonName then return end
    self:UnregisterEvent("ADDON_LOADED")
    -- until 0.17 the addon was DecorAppraisalDev and saved under DecorAppraisalDB:
    -- take that over once (wishlist, characters, learned vendors)
    if not HousemateDB and type(DecorAppraisalDB) == "table" then HousemateDB, DecorAppraisalDB = DecorAppraisalDB, nil end
    HousemateDB = HousemateDB or {}
    local saved = HousemateDB
    saved.wishlist = saved.wishlist or {}
    App.later = saved.wishlist
    saved.window = saved.window or {}
    App.window = saved.window
    App.forKey = saved.forKey or "warband"
    App.saved = saved
    -- your theme and saved themes (Settings, see UI/Settings.lua)
    if type(saved.appearance) ~= "table" then saved.appearance = {} end
    ns.theme:LoadStore(saved.appearance)
    saved.learned = saved.learned or {}
    saved.learnedVendors = saved.learnedVendors or {}
    App.fixes.data.learned = saved.learned
    -- builds before 0.12 saved your own faction as the vendor's: forget that part
    for _, v in pairs(saved.learnedVendors) do if v.v ~= 2 then v.f, v.v = nil, 2 end end
    saved.endeavor = nil -- no longer saved
    if ns.MinimapButton then pcall(ns.MinimapButton.Create) end
    ns.Live.Start(saved,
        function() return ns.Catalog.ready and ns.Catalog.Interest(App.lookups, App.catalogVersion) or {} end,
        function(chars, lookups)
            App.characters, App.lookups = chars, lookups
            ns.Events.Read(App.EventsChanged)
            App.ReadCatalog()
        end,
        function(parts)
            App.Invalidate(parts)
            App.RequestRefresh()
        end)
end)

-- Read Blizzard's catalog once, then save this character's full baseline.
function App.ReadCatalog()
    if ns.Catalog.ready or ns.Catalog.reading or not App.lookups then return end
    ns.Catalog.Read(function()
        App.catalogVersion = (App.catalogVersion or 0) + 1 -- Vendors and Reputation rebuild their lists
        App.characters.interest = ns.Catalog.Interest(App.lookups, App.catalogVersion)
        App.characters:Snapshot(nil)
        App.Invalidate()
        App.RequestRefresh()
    end)
end

-- An event started or ended (or the calendar was just read): new answers, and
-- a timer for the next change so "on now" is right in long sessions.
function App.EventsChanged()
    App.Invalidate()
    App.RequestRefresh()
    local now = time()
    local t = ns.Events.NextChange(now)
    if t and t - now < 86400 * 7 then C_Timer.After(t - now + 5, App.EventsChanged) end
end

-- What you own changed (bought, placed, stored): Blizzard's catalog says so.
local storage = CreateFrame("Frame")
storage:RegisterEvent("HOUSING_STORAGE_UPDATED")
storage:RegisterEvent("HOUSING_STORAGE_ENTRY_UPDATED")
storage:SetScript("OnEvent", function(_, event, id)
    if not ns.Catalog.ready then return end
    if event == "HOUSING_STORAGE_UPDATED" then infoStale = true -- the counts of everything, read in slices
    elseif id and id.entryType == Enum.HousingCatalogEntryType.Decor and ns.Catalog.entries[id.recordID] then
        App.RefreshInfo(ns.Catalog.entries[id.recordID])
    else return end
    if ns.Browser and ns.Browser.ResetCounts then ns.Browser.ResetCounts() end
    if windowShown() then App.RequestRefresh() end
end)

-- Item names (for item prices) arrive from the server later; refresh then.
local itemWatch = CreateFrame("Frame")
itemWatch:RegisterEvent("ITEM_DATA_LOAD_RESULT")
itemWatch:SetScript("OnEvent", function(_, _, itemID)
    if ns.Theme.itemAsked[itemID] then ns.Theme.itemAsked[itemID] = false; App.RequestRefresh() end -- only ones we asked for
end)

-- Show the item the player clicks in Blizzard's catalog (read-only callback,
-- the same one Blizzard's catalog fires).
if EventRegistry then
    EventRegistry:RegisterCallback("HousingCatalogEntry.OnInteract", function(_, cell, button, isDrag)
        if button ~= "LeftButton" or isDrag then return end
        local info = cell and cell.entryInfo
        if not (info and ns.TestWindow and ns.TestWindow.IsShown()) then return end
        local id = info.recordID or (info.entryID and info.entryID.recordID)
        local entry = id and (ns.Catalog.entries[id] or ns.Catalog.Add(info))
        if entry then ns.TestWindow.Show(entry) end
    end, addonName)
end

SLASH_HOUSEMATETEST1 = "/dadev"
SlashCmdList.HOUSEMATETEST = function(msg)
    if not ns.Catalog.ready then print("|cff8fd0ffHousemate:|r still reading the catalog, try again in a moment.") end
    ns.TestWindow.Toggle(msg)
end

SLASH_HOUSEMATE1 = "/housemate"
SLASH_HOUSEMATE2 = "/hmate"
SLASH_HOUSEMATE3 = "/dapp"
SlashCmdList.HOUSEMATE = function(msg)
    local cmd = (msg or ""):lower():match("^%s*(%S*)")
    -- /hmate bugs: the error log, ready for a GitHub issue
    if cmd == "bugs" then ns.Theme.Report("bug", ns.ErrorLog.Text()); return end
    if cmd == "clearbugs" then ns.ErrorLog.Clear(); print("|cff9488e6Housemate|r: error log cleared."); return end
    -- /hmate report: a problem report for the item open in details
    if cmd == "report" then
        local e = ns.ItemPanel.current and ns.ItemPanel.current.entry
        if e then ns.Theme.Report("item", ns.ErrorLog.ItemReport(e), e.info.name)
        else print("|cff9488e6Housemate|r: open an item's details first, then /hmate report.") end
        return
    end
    if not ns.Catalog.ready then print("|cff8fd0ffHousemate:|r still reading the catalog, try again in a moment.") end
    ns.Browser.Toggle(msg)
end
