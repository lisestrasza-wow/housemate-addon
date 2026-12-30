-- Housemate: which Endeavor each of your neighborhoods is running right now.
-- Some neighborhood vendors only come with one Endeavor (the list, with IDs, is
-- in Data/Corrections.lua). You can have a house in both neighborhoods, and each
-- runs its own. Blizzard's C_NeighborhoodInitiative tells us about one at a time,
-- the way the Housing Dashboard does when you pick a house there. Read only.
local _, ns = ...
local Endeavor = {}
ns.Endeavor = Endeavor

local ZONES = { "Founder's Point", "Razorwind Shores" }
local ZONE_OF_MAP = { [2352] = "Founder's Point", [2351] = "Razorwind Shores" }
local ZONE_OF_ART = { elwynn = "Founder's Point", durotar = "Razorwind Shores" }
local running = {} -- [zone] = { title, id, reached, last }, false when it's choosing one, nil when we don't know
local loose        -- the same for a neighborhood whose place the game didn't tell

local function zoneOf(guid)
    if not (guid and C_Housing) then return nil end
    if C_Housing.GetUIMapIDForNeighborhood then
        local ok, map = pcall(C_Housing.GetUIMapIDForNeighborhood, guid)
        if ok and ZONE_OF_MAP[map or 0] then return ZONE_OF_MAP[map] end
    end
    if C_Housing.GetNeighborhoodTextureSuffix then
        local ok, art = pcall(C_Housing.GetNeighborhoodTextureSuffix, guid)
        if ok and type(art) == "string" then return ZONE_OF_ART[art:lower()] end
    end
    return nil
end

-- Milestones reached so far, and how many there are.
local function milestones(info)
    local reached, total = 0, 0
    for _, m in ipairs(info.milestones or {}) do
        total = total + 1
        if (info.currentProgress or 0) >= (m.requiredContributionAmount or 0) then reached = reached + 1 end
    end
    return reached, total
end

local function infoNow()
    local NI = C_NeighborhoodInitiative
    if not (NI and NI.GetNeighborhoodInitiativeInfo) then return nil end
    local ok, info = pcall(NI.GetNeighborhoodInitiativeInfo)
    return ok and info and info.isLoaded and info or nil
end

-- Returns true when something a decor answer depends on changed.
function Endeavor.Read()
    local info = infoNow()
    if not info then return false end
    local new
    if info.initiativeID and info.initiativeID ~= 0 and info.title and info.title ~= "" then
        new = { title = info.title, id = info.initiativeID }
        new.reached, new.last = milestones(info)
    end
    local zone = zoneOf(info.neighborhoodGUID)
    local old
    if zone then old, running[zone] = running[zone], new or false else old, loose = loose, new end
    old = old or nil
    return (old and old.id) ~= (new and new.id) or (old and old.reached) ~= (new and new.reached)
end

-- What one neighborhood runs: a table, false when it's choosing, nil when we don't know.
function Endeavor.At(zone) return running[zone or ""] end

-- Everything your neighborhoods run: { title, id, reached, last, zone }, ...
function Endeavor.All()
    local out = {}
    for _, z in ipairs(ZONES) do
        local e = running[z]
        if e then e.zone = z; out[#out + 1] = e end
    end
    if #out == 0 and loose then out[1] = loose end
    return out
end

-- The neighborhoods that run this Endeavor, the furthest along first.
function Endeavor.Running(id)
    local out = {}
    for _, e in ipairs(Endeavor.All()) do if e.id == id then out[#out + 1] = e end end
    table.sort(out, function(a, b) return a.reached > b.reached end)
    return out
end

-- True when this vendor comes with an Endeavor its own neighborhood isn't running.
function Endeavor.Away(name, zone)
    local id = Endeavor.ForVendor(name, zone)
    if not id or running[zone] == nil then return false end
    return not running[zone] or running[zone].id ~= id
end

-- Where to go for a vendor: your other neighborhood while their Endeavor is active only there, else where they stand.
function Endeavor.Where(name, zone)
    if Endeavor.Away(name, zone) then
        local there = Endeavor.Running((Endeavor.ForVendor(name, zone)))[1]
        if there and there.zone then return there.zone, true end
    end
    return zone, false
end

-- true: a neighborhood of yours runs it and this decor's Milestone is reached;
-- false: none does, or that Milestone is still ahead; nil: can't say
-- (not sent yet, or no published Milestone for this decor and some still open).
function Endeavor.Matches(id, recordID)
    if not id then return nil end
    if #Endeavor.All() == 0 then return nil end
    local here = Endeavor.Running(id)
    if #here == 0 then return false end
    local need = ns.Corrections.decorMilestone[recordID or 0]
    if need then return here[1].reached >= need end
    for _, e in ipairs(here) do if e.last > 0 and e.reached >= e.last then return true end end
    return nil
end

-- The Endeavor a vendor comes with: ID and Blizzard's title, or nil.
-- Only in the two housing neighborhoods: Hesta Forlath also sells in Silvermoon City.
local NEIGHBORHOOD = { ["Founder's Point"] = true, ["Razorwind Shores"] = true }
function Endeavor.ForVendor(name, zone)
    local id = name and NEIGHBORHOOD[zone or ""] and ns.Corrections.vendorEndeavor[name]
    if not id then return nil end
    return id, ns.Corrections.endeavorTitle[id]
end

-- The stored vendor notes say the same thing in Blizzard's words.
for _, list in ipairs({ ns.Vendors or {}, ns.VendorNotes or {} }) do
    for key, v in pairs(list) do
        local id, title = Endeavor.ForVendor(key:match("^(.-)|(.*)$"))
        if id then
            if type(v) == "table" then v.note = "Endeavor: " .. title else list[key] = "Endeavor: " .. title end
        end
    end
end

---------------------------------------------------------------------------
-- Reading: the game shows one neighborhood at a time. Look at each of your houses
-- once, then go back to the one that was showing. Never while the Housing Dashboard
-- is open, and never more often than every ten minutes.
---------------------------------------------------------------------------
local AGAIN, PATIENCE = 600, 5
local houses, wanted, lastRound
local queue, waiting, home, turn = nil, nil, nil, 0

local function changed()
    if ns.App and ns.App.Invalidate then
        ns.App.Invalidate()
        ns.App.RequestRefresh()
    end
end

local function dashboardOpen() return HousingDashboardFrame and HousingDashboardFrame:IsShown() or false end

local function view(guid)
    local NI = C_NeighborhoodInitiative
    pcall(NI.SetViewingNeighborhood, guid)
    pcall(NI.RequestNeighborhoodInitiativeInfo)
end

local function nextHouse()
    turn = turn + 1
    if dashboardOpen() then queue, waiting = nil, nil; return end -- the player picks there
    waiting = queue and table.remove(queue, 1)
    if not waiting then
        if queue and home then view(home) end
        queue = nil
        return
    end
    view(waiting)
    local mine = turn
    C_Timer.After(PATIENCE, function() if waiting and turn == mine then nextHouse() end end) -- no answer: go on
end

local function startRound()
    wanted = false
    local NI = C_NeighborhoodInitiative
    if queue or not houses or dashboardOpen() or not (NI and NI.SetViewingNeighborhood) then return end
    local info = infoNow()
    home = info and info.neighborhoodGUID
    if not home and NI.GetActiveNeighborhood then
        local ok, guid = pcall(NI.GetActiveNeighborhood)
        home = ok and guid or nil
    end
    local others, seen = {}, {}
    if home then seen[home] = true end
    for _, h in ipairs(houses) do
        local guid = h.neighborhoodGUID
        if guid and not seen[guid] then seen[guid] = true; others[#others + 1] = guid end
    end
    lastRound = GetTime()
    if not home or #others == 0 then pcall(NI.RequestNeighborhoodInitiativeInfo); return end
    queue = others
    nextHouse()
end

function Endeavor.Refresh()
    if queue or wanted or (lastRound and GetTime() - lastRound < AGAIN) or InCombatLockdown() then return end
    if not (C_Housing and C_Housing.GetPlayerOwnedHouses) then return end
    wanted = true
    pcall(C_Housing.GetPlayerOwnedHouses) -- answers with PLAYER_HOUSE_LIST_UPDATED
    C_Timer.After(PATIENCE, function() wanted = false end)
end

local f = CreateFrame("Frame")
f:RegisterEvent("PLAYER_ENTERING_WORLD")
pcall(f.RegisterEvent, f, "NEIGHBORHOOD_INITIATIVE_UPDATED")
pcall(f.RegisterEvent, f, "PLAYER_HOUSE_LIST_UPDATED")
f:SetScript("OnEvent", function(_, event, list)
    if event == "PLAYER_ENTERING_WORLD" then
        local NI = C_NeighborhoodInitiative
        if NI and NI.RequestNeighborhoodInitiativeInfo then pcall(NI.RequestNeighborhoodInitiativeInfo) end
        C_Timer.After(8, Endeavor.Refresh) -- after the login rush
        return
    end
    if event == "PLAYER_HOUSE_LIST_UPDATED" then
        houses = type(list) == "table" and list or houses
        if wanted then startRound() end
        return
    end
    if Endeavor.Read() then changed() end
    if waiting then
        local info = infoNow()
        if info and info.neighborhoodGUID == waiting then nextHouse() end
    end
end)
