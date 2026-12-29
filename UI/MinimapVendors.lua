-- Housemate: decor vendors on the minimap, the same ones and the same icons as on the
-- world map (UI/MapVendors.lua), while they're inside the area the minimap shows.
-- Our own buttons over the minimap: the minimap itself is never moved, hidden or changed.
-- Once a second we look which vendors are near; icons only move while there is one.

local _, ns = ...
local MinimapVendors = {}
ns.MinimapVendors = MinimapVendors

local SIZE, MARGIN, SAME_SPOT, RIM = 16, 100, 6, 0.9 -- MARGIN and SAME_SPOT in yards; RIM: how far out, 1 = the edge
local pins, near = {}, 0
local lands, landsFor -- [continent] = { { place, north, west } }, worked out once per catalog
local answers = {}    -- [place] = show it or not, until something changes
local faction, turning
local holder          -- shown only while a vendor is near, so nothing runs elsewhere
local lastNorth, lastWest, lastFacing, lastRadius, lastWidth

function MinimapVendors.On(set)
    local saved = ns.App.saved
    if set ~= nil and saved then
        saved.minimapVendors = set and true or false
        MinimapVendors.Scan()
    end
    return not saved or saved.minimapVendors ~= false
end

local function readLands()
    lands, landsFor = {}, ns.App.catalogVersion
    for map, here in pairs(ns.MapVendors.Places()) do
        for _, p in ipairs(here) do
            local land, at = C_Map.GetWorldPosFromMapPos(map, CreateVector2D(p.loc.x / 100, p.loc.y / 100))
            if land and at then
                lands[land] = lands[land] or {}
                table.insert(lands[land], { place = p, north = at.x, west = at.y })
            end
        end
    end
end

-- A number the game lets addons read, or nil (dungeons and raids don't tell where you are).
local function readable(n)
    if n == nil or issecretvalue and issecretvalue(n) then return nil end
    return n
end

local function whereAmI()
    local north, west, _, land = UnitPosition("player")
    north, west, land = readable(north), readable(west), readable(land)
    if north and west then return north, west, land end
end

-- Garrisons and a few other places are copies with a number of their own: the map
-- you're on says which continent they stand on.
local function continent(north, west, land)
    if lands[land] then return land end
    local map = C_Map.GetBestMapForUnit("player")
    local at = map and C_Map.GetPlayerMapPosition(map, "player")
    if not at then return land end
    local real, spot = C_Map.GetWorldPosFromMapPos(map, at)
    if real and spot and math.abs(spot.x - north) < 20 and math.abs(spot.y - west) < 20 then return real end
    return land
end

local function hidePin(pin)
    if not pin:IsShown() then return end
    if GameTooltip:GetOwner() == pin then GameTooltip:Hide() end
    pin:Hide()
end

-- Which corners of the minimap are round: { top left, bottom left, top right, bottom right }.
-- GetMinimapShape is the name addons that reshape the minimap agreed on.
local SHAPES = {
    ["SQUARE"] = { false, false, false, false },
    ["CORNER-TOPLEFT"] = { true, false, false, false }, ["CORNER-BOTTOMLEFT"] = { false, true, false, false },
    ["CORNER-TOPRIGHT"] = { false, false, true, false }, ["CORNER-BOTTOMRIGHT"] = { false, false, false, true },
    ["SIDE-LEFT"] = { true, true, false, false }, ["SIDE-RIGHT"] = { false, false, true, true },
    ["SIDE-TOP"] = { true, false, true, false }, ["SIDE-BOTTOM"] = { false, true, false, true },
    ["TRICORNER-TOPLEFT"] = { true, true, true, false }, ["TRICORNER-BOTTOMLEFT"] = { true, true, false, true },
    ["TRICORNER-TOPRIGHT"] = { true, false, true, true }, ["TRICORNER-BOTTOMRIGHT"] = { false, true, true, true },
}

-- Put every near vendor where it belongs, or hide it when it's outside the minimap.
-- Does nothing while you stand still.
function MinimapVendors.Place(force)
    if near == 0 then return end
    local north, west = whereAmI()
    local radius, width = readable(C_Minimap.GetViewRadius()), Minimap:GetWidth()
    local facing = turning and readable(GetPlayerFacing()) or nil
    if not north or not radius or radius <= 0 or turning and not facing then
        for i = 1, near do hidePin(pins[i]) end
        lastNorth = nil
        return
    end
    if not force and north == lastNorth and west == lastWest and facing == lastFacing and radius == lastRadius and width == lastWidth then return end
    lastNorth, lastWest, lastFacing, lastRadius, lastWidth = north, west, facing, radius, width
    local half = width / 2
    local shape = GetMinimapShape and SHAPES[GetMinimapShape() or ""]
    local _, _, top, bottom = Minimap:GetHitRectInsets() -- a minimap cut to a rectangle: how much is cut off
    local sin, cos = 0, 1
    if facing then sin, cos = math.sin(facing), math.cos(facing) end
    for i = 1, near do
        local pin = pins[i]
        local right, up = (west - pin.west) / radius, (pin.north - north) / radius
        right, up = right * cos + up * sin, up * cos - right * sin
        local round = not shape or shape[(right < 0 and 1 or 3) + (up < 0 and 1 or 0)]
        local far = round and math.sqrt(right * right + up * up) or math.max(math.abs(right), math.abs(up))
        local y = up * half
        if far <= RIM and y <= half - (top or 0) - SIZE / 2 * (top and top > 0 and 1 or 0) and y >= -half + (bottom or 0) + SIZE / 2 * (bottom and bottom > 0 and 1 or 0) then
            pin:SetPoint("CENTER", holder, "CENTER", right * half, y)
            pin:Show()
        else
            hidePin(pin)
        end
    end
end

local function pinFor(i)
    local pin = pins[i]
    if not pin then
        pin = ns.MapVendors.NewPin(holder, SIZE)
        pin.side = "ANCHOR_LEFT"
        pins[i] = pin
    end
    ns.MapVendors.PassClicks(pin)
    return pin
end

-- Which vendors are near enough to matter.
function MinimapVendors.Scan()
    if not holder then return end
    local before = near
    near = 0
    if MinimapVendors.On() and ns.Catalog.ready and ns.App.lookups and Minimap:IsVisible() then
        local north, west, land = whereAmI()
        local radius = readable(C_Minimap.GetViewRadius())
        if north and radius then
            if not lands or landsFor ~= ns.App.catalogVersion then readLands() end
            faction = faction or ns.MapVendors.Faction()
            local reach = radius * 1.5 + MARGIN -- a square's corners, and how far you get in a second
            for _, v in ipairs(lands[continent(north, west, land)] or {}) do
                if math.abs(v.north - north) < reach and math.abs(v.west - west) < reach then
                    if answers[v.place] == nil then answers[v.place] = ns.MapVendors.Wanted(v.place, faction) end
                    if answers[v.place] then
                        local mate
                        for i = 1, near do
                            if math.abs(pins[i].north - v.north) < SAME_SPOT and math.abs(pins[i].west - v.west) < SAME_SPOT then mate = pins[i]; break end
                        end
                        if mate then
                            mate.places[#mate.places + 1] = v.place
                        else
                            near = near + 1
                            local pin = pinFor(near)
                            pin.north, pin.west, pin.places = v.north, v.west, { v.place }
                        end
                    end
                end
            end
        end
    end
    for i = near + 1, before do hidePin(pins[i]) end
    turning = GetCVarBool("rotateMinimap") and not (C_Minimap.IsRotateMinimapIgnored and C_Minimap.IsRotateMinimapIgnored())
    holder:SetShown(near > 0)
    MinimapVendors.Place(true)
end

-- What you have, an event, or the character picked changed: the next look answers again.
function MinimapVendors.Changed() answers, faction = {}, nil end

if Minimap and C_Minimap and C_Minimap.GetViewRadius then
    local f = CreateFrame("Frame")
    f:RegisterEvent("PLAYER_LOGIN")
    f:RegisterEvent("MINIMAP_UPDATE_ZOOM")
    f:SetScript("OnEvent", function(self, event)
        if event ~= "PLAYER_LOGIN" then return MinimapVendors.Place(true) end
        self:UnregisterEvent("PLAYER_LOGIN")
        holder = CreateFrame("Frame", nil, Minimap) -- no name, so addons that collect minimap buttons leave it alone
        holder:SetAllPoints()
        holder:SetFrameLevel(Minimap:GetFrameLevel() + 11)
        holder:Hide()
        holder:SetScript("OnUpdate", function() MinimapVendors.Place() end)
        C_Timer.NewTicker(1, function() MinimapVendors.Scan() end)
    end)
end
