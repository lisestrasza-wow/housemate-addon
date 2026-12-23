-- Housemate: which Endeavor your neighborhood is running right now.
-- Some neighborhood vendors only come with one Endeavor (the list, with IDs, is
-- in Data/Corrections.lua). Blizzard's C_NeighborhoodInitiative tells us the
-- current one and how far it is. Read only.
local _, ns = ...
local Endeavor = {}
ns.Endeavor = Endeavor

local current -- { title, id, reached, last } once the game has sent it

-- Milestones reached so far, and how many there are.
local function milestones(info)
    local reached, total = 0, 0
    for _, m in ipairs(info.milestones or {}) do
        total = total + 1
        if (info.currentProgress or 0) >= (m.requiredContributionAmount or 0) then reached = reached + 1 end
    end
    return reached, total
end

-- Returns true when something a decor answer depends on changed.
function Endeavor.Read()
    local NI = C_NeighborhoodInitiative
    if not (NI and NI.GetNeighborhoodInitiativeInfo) then return false end
    -- the Housing Dashboard can show another neighborhood: only read your active one
    if NI.IsViewingActiveNeighborhood then
        local okV, active = pcall(NI.IsViewingActiveNeighborhood)
        if okV and active == false then return false end
    end
    local ok, info = pcall(NI.GetNeighborhoodInitiativeInfo)
    if not (ok and info and info.isLoaded) then return false end
    local new
    if info.initiativeID and info.initiativeID ~= 0 and info.title and info.title ~= "" then
        new = { title = info.title, id = info.initiativeID }
        new.reached, new.last = milestones(info)
    end
    local changed = (current and current.id) ~= (new and new.id) or (current and current.reached) ~= (new and new.reached)
    current = new
    return changed
end

function Endeavor.Current() return current end

-- true: your neighborhood runs it and this decor's Milestone is reached;
-- false: it runs another one, or that Milestone is still ahead; nil: can't say
-- (not sent yet, or no published Milestone for this decor and some still open).
function Endeavor.Matches(id, recordID)
    if not (current and id) then return nil end
    if current.id ~= id then return false end
    local need = ns.Corrections.decorMilestone[recordID or 0]
    if need then return current.reached >= need end
    return (current.last > 0 and current.reached >= current.last) or nil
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

local f = CreateFrame("Frame")
f:RegisterEvent("PLAYER_ENTERING_WORLD")
f:RegisterEvent("NEIGHBORHOOD_INITIATIVE_UPDATED")
f:SetScript("OnEvent", function(_, event)
    if event == "PLAYER_ENTERING_WORLD" then
        local NI = C_NeighborhoodInitiative
        if NI and NI.RequestNeighborhoodInitiativeInfo then pcall(NI.RequestNeighborhoodInitiativeInfo) end
        return
    end
    if Endeavor.Read() and ns.App and ns.App.Invalidate then
        ns.App.Invalidate()
        ns.App.RequestRefresh()
    end
end)
