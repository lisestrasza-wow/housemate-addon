-- Housemate: decor vendors on the world map. The game's own decor vendor icon for each
-- vendor that sells decor you don't have yet; it goes away once you have it all.
-- Our own buttons on the map's canvas: nothing is added to Blizzard's list of pins
-- and nothing is written to the map, so the map keeps working in combat.

local _, ns = ...
local T = ns.Theme
local MapVendors = {}
ns.MapVendors = MapVendors

local SIZE, SAME_SPOT, MAX_ROWS = 20, 0.6, 12 -- SAME_SPOT: percent of the map
local ICON = "housing-decor-vendor_32"
local pins, shown = {}, 0
local places, placesFor -- [map ID] = the vendors on it, read once per catalog
local spots = {}        -- [map ID] = the same, with the small maps inside it
local unread            -- decor counted since your storage changed; nil = every count is right

function MapVendors.On(set)
    local saved = ns.App.saved
    if set ~= nil and saved then
        saved.mapVendors = set and true or false
        MapVendors.Refresh()
    end
    return not saved or saved.mapVendors ~= false
end

-- Every vendor with a known spot, by map. One listed under a city and one of its districts counts once.
local function readPlaces()
    places, placesFor, spots = {}, ns.App.catalogVersion, {}
    local byKey = {}
    for _, v in ipairs(ns.VendorsView.All()) do for _, at in ipairs(v.places) do
        local loc = at.loc
        if loc and loc.map and loc.x and loc.y then
            local key = table.concat({ v.name, loc.map, loc.x, loc.y, at.faction or "" }, "|")
            local p = byKey[key]
            if not p then
                p = { name = v.name, zone = at.zone, faction = at.faction, note = v.note, loc = loc, items = {}, seen = {} }
                byKey[key] = p
                places[loc.map] = places[loc.map] or {}
                table.insert(places[loc.map], p)
            end
            for _, entry in ipairs(at.items) do
                if not p.seen[entry] then p.seen[entry] = true; p.items[#p.items + 1] = entry end
            end
        end
    end end
end

-- Every vendor with a known spot: [map ID] = { place, ... }
function MapVendors.Places()
    if not places or placesFor ~= ns.App.catalogVersion then readPlaces() end
    return places
end

-- The vendors to consider on one map: { place, x, y (0-1) }. Zones and cities only.
-- A camp or building with a small map of its own also counts on its zone's map.
local function spotsOn(map)
    if spots[map] then return spots[map] end
    local list = {}
    spots[map] = list
    local info = C_Map.GetMapInfo(map)
    local kind = Enum.UIMapType
    if not info or info.mapType == kind.Continent or info.mapType == kind.World or info.mapType == kind.Cosmic then return list end
    for id, here in pairs(places) do
        local left, right, top, bottom
        if id == map then
            left, right, top, bottom = 0, 1, 0, 1
        else
            local small = C_Map.GetMapInfo(id)
            if small and small.mapType == kind.Micro and small.parentMapID == map then
                left, right, top, bottom = C_Map.GetMapRectOnMap(id, map)
            end
        end
        if left and right > left and bottom > top then
            for _, p in ipairs(here) do
                list[#list + 1] = { place = p, x = left + (right - left) * p.loc.x / 100, y = top + (bottom - top) * p.loc.y / 100 }
            end
        end
    end
    table.sort(list, function(a, b)
        if a.place.name ~= b.place.name then return a.place.name < b.place.name end
        return a.x < b.x
    end)
    return list
end

-- Worth a trip for the character you picked: sells decor you don't have, sells
-- to that character, and is there today (events, neighborhood endeavors).
function MapVendors.Wanted(p, faction)
    if ns.WontSell(p.faction, p.zone, faction) then return false end
    if ns.VendorsView.EventOn(p) == false then return false end
    local endeavor = ns.Endeavor.ForVendor(p.name, p.zone)
    if endeavor then
        local now = ns.Endeavor.At(p.zone)
        if not now or now.id ~= endeavor then return false end
    end
    local missing = false
    for _, entry in ipairs(p.items) do
        if unread and not unread[entry] and not InCombatLockdown() then
            unread[entry] = true
            ns.App.RefreshInfo(entry)
        end
        if ns.Browser.Owned(entry.info) == 0 then missing = true end
    end
    return missing
end

function MapVendors.Faction()
    local me = ns.App.Picked()
    return me and me.faction or UnitFactionGroup("player")
end

---------------------------------------------------------------------------
-- Mouse over: who it is, how many you have, and the decor you're missing
---------------------------------------------------------------------------
local function statusIcon(key)
    if not T.STATUS_ICON[key] then local a = T.STATUS[key].atlas; return a and CreateAtlasMarkup(a, 14, 14) .. " " or "" end
    local r, g, b = T.TextRGB(T.STATUS[key].color)
    return ("|T%s:14:14:0:0:64:64:0:64:0:64:%d:%d:%d|t "):format(T.STATUS_ICON[key], r * 255, g * 255, b * 255)
end

local function describe(p, room)
    local fighting = InCombatLockdown() -- no new answers during a fight, only names
    local missing, ownedN = {}, 0
    for _, entry in ipairs(p.items) do
        if ns.Browser.Owned(entry.info) > 0 then ownedN = ownedN + 1
        else missing[#missing + 1] = { name = entry.info.name or "", status = not fighting and ns.Browser.Bucket(entry) or nil } end
    end
    local rank = {}
    for i, key in ipairs(T.STATUS_ORDER) do rank[key] = i end
    table.sort(missing, function(a, b)
        local ra, rb = rank[a.status] or 9, rank[b.status] or 9
        if ra ~= rb then return ra < rb end
        return a.name < b.name
    end)
    local r, g, b = T.TextRGB(T.CountColor(ownedN, #p.items))
    GameTooltip:AddDoubleLine(p.name, T.CountText(ownedN, #p.items) .. " collected", 1, 0.82, 0, r, g, b)
    local on, event = ns.VendorsView.EventOn(p)
    if on and event then
        GameTooltip:AddLine((event.label or p.note) .. (event.ends and (", until " .. ns.Events.FormatTime(event.ends)) or ""), 1, 1, 1, true)
    end
    if #missing == room + 1 then room = #missing end -- its name instead of "and 1 more"
    for i, m in ipairs(missing) do
        if i > room then
            GameTooltip:AddLine("and " .. (#missing - room) .. " more", 0.7, 0.7, 0.7)
            break
        end
        if m.status then
            local s = T.STATUS[m.status]
            GameTooltip:AddDoubleLine(statusIcon(m.status) .. m.name, s.label, 1, 1, 1, T.TextRGB(s.color == "neutral" and T.text or s.color))
        else
            GameTooltip:AddLine(m.name, 1, 1, 1)
        end
    end
end

local function onEnter(self)
    GameTooltip:SetOwner(self, self.side or "ANCHOR_RIGHT")
    local room = math.max(3, math.floor(MAX_ROWS / #self.places))
    for i, p in ipairs(self.places) do
        if i > 1 then GameTooltip:AddLine(" ") end
        describe(p, room)
    end
    GameTooltip:AddLine(" ")
    GameTooltip:AddLine("Click to pin on your map", 0.7, 0.7, 0.7)
    GameTooltip:Show()
end

local function onClick(self)
    local p = self.places[1]
    if ns.Directions.Track(p.loc, p.name) then PlaySound(SOUNDKIT.IG_MAINMENU_OPTION_CHECKBOX_ON) end
end

---------------------------------------------------------------------------
-- The icons
---------------------------------------------------------------------------
-- Blizzard's pins keep one size while the map zooms: so do ours.
function MapVendors.Place()
    if shown == 0 then return end
    local canvas, zoom = WorldMapFrame:GetCanvas(), WorldMapFrame:GetCanvasScale()
    if not zoom or zoom <= 0 then return end
    local w, h = canvas:GetWidth() * zoom, canvas:GetHeight() * zoom
    for i = 1, shown do
        local pin = pins[i]
        pin:SetScale(1 / zoom)
        pin:ClearAllPoints()
        pin:SetPoint("CENTER", canvas, "TOPLEFT", w * pin.x, -h * pin.y)
    end
end

-- One vendor's icon. The minimap uses the same one, a bit smaller.
function MapVendors.NewPin(parent, size)
    local pin = CreateFrame("Button", nil, parent)
    pin:SetSize(size, size)
    for _, layer in ipairs({ "ARTWORK", "HIGHLIGHT" }) do -- brighter under the mouse
        local t = pin:CreateTexture(nil, layer)
        t:SetAllPoints()
        if T.HasAtlas(ICON) then t:SetAtlas(ICON) else t:SetTexture(T.MEDIA .. "tab_vendors") end
        if layer == "HIGHLIGHT" then t:SetBlendMode("ADD"); t:SetAlpha(0.4) end
    end
    pin:SetScript("OnEnter", onEnter)
    pin:SetScript("OnLeave", function() GameTooltip:Hide() end)
    pin:SetScript("OnClick", onClick)
    return pin
end

-- A right-click goes through to the map (the game allows this change only out of combat).
function MapVendors.PassClicks(pin)
    if pin.passes or InCombatLockdown() then return end
    pin.passes = true
    pin:SetPassThroughButtons("RightButton")
end

-- With Blizzard's event icons: above the plain ones, below your own waypoint and arrow.
local function level(canvas)
    local ok, n = pcall(function() return WorldMapFrame:GetPinFrameLevelsManager():GetValidFrameLevel("PIN_FRAME_LEVEL_AREA_POI_EVENT") end)
    return ok and type(n) == "number" and n or canvas:GetFrameLevel() + 2500
end

local function hideFrom(n)
    for i = n, #pins do
        if pins[i]:IsMouseOver() and pins[i]:IsShown() then GameTooltip:Hide() end
        pins[i]:Hide()
    end
end

function MapVendors.Refresh()
    if not (WorldMapFrame and WorldMapFrame:IsShown()) then return end
    shown = 0
    local map = WorldMapFrame:GetMapID()
    if not (map and MapVendors.On() and ns.Catalog.ready and ns.App.lookups) then return hideFrom(1) end
    MapVendors.Places()
    local canvas = WorldMapFrame:GetCanvas()
    local faction = MapVendors.Faction()
    local at
    for _, s in ipairs(spotsOn(map)) do
        if MapVendors.Wanted(s.place, faction) then
            -- vendors on the same spot share one icon
            local mate
            for i = 1, shown do
                if math.abs(pins[i].x - s.x) * 100 < SAME_SPOT and math.abs(pins[i].y - s.y) * 100 < SAME_SPOT then mate = pins[i]; break end
            end
            if mate then
                mate.places[#mate.places + 1] = s.place
            else
                shown = shown + 1
                local pin = pins[shown]
                if not pin then pin = MapVendors.NewPin(canvas, SIZE); pins[shown] = pin end
                MapVendors.PassClicks(pin)
                at = at or level(canvas)
                pin:SetFrameLevel(at)
                pin.x, pin.y, pin.places = s.x, s.y, { s.place }
                pin:Show()
            end
        end
    end
    hideFrom(shown + 1)
    MapVendors.Place()
end

-- Something changed (what you have, an event, the character picked): draw again, once per burst.
local queued = false
function MapVendors.Changed(event)
    if event == "HOUSING_STORAGE_UPDATED" then unread = {} end
    ns.MinimapVendors.Changed()
    if queued or not (WorldMapFrame and WorldMapFrame:IsShown()) then return end
    queued = true
    C_Timer.After(0.2, function() queued = false; MapVendors.Refresh() end)
end

if WorldMapFrame then
    hooksecurefunc(WorldMapFrame, "OnMapChanged", function() MapVendors.Refresh() end)
    hooksecurefunc(WorldMapFrame, "OnCanvasScaleChanged", function() MapVendors.Place() end)
    hooksecurefunc(WorldMapFrame, "OnCanvasSizeChanged", function() MapVendors.Place() end)
    WorldMapFrame:HookScript("OnShow", function() MapVendors.Refresh() end)
end
local f = CreateFrame("Frame")
f:RegisterEvent("HOUSING_STORAGE_UPDATED")
f:RegisterEvent("HOUSING_STORAGE_ENTRY_UPDATED")
f:SetScript("OnEvent", function(_, event) MapVendors.Changed(event) end)
