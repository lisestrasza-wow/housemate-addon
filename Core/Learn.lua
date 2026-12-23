-- Housemate: learn from the merchant window, read only.
-- When you open a vendor, the game's own tooltip for each decor it sells says
-- what it requires ("Requires ..."). We save that, and where the vendor
-- stands, so the next answer is right for everyone on this account.
-- Nothing is bought, clicked or sent: we only read what the game shows.
local _, ns = ...
local Learn = {}
ns.Learn = Learn

local byItem
local function entryForItem(itemID)
    if not byItem then
        byItem = {}
        for _, e in pairs(ns.Catalog.entries) do if e.info and e.info.itemID then byItem[e.info.itemID] = e end end
    end
    return byItem[itemID]
end
function Learn.Reset() byItem = nil end

local STANDINGS
local function isStanding(s)
    if not STANDINGS then
        STANDINGS = {}
        for i = 1, 8 do local l = _G["FACTION_STANDING_LABEL" .. i]; if l then STANDINGS[l] = i end end
    end
    return STANDINGS[s] ~= nil or s:match("^Renown %d+$") ~= nil or s:match("^Rank %d+$") ~= nil
end

-- One "Requires ..." line → a requirement Housemate understands, or nil.
function Learn.Parse(text, recordID)
    local prefix = (ITEM_REQ_SKILL or "Requires %s"):match("^(.-)%%s") or "Requires "
    if text:sub(1, #prefix) ~= prefix then return nil end
    local rest = text:sub(#prefix + 1):gsub("^:%s*", "")
    rest = rest:gsub("^Achievement:%s*", "")
    local name, standing = rest:match("^(.-)%s+%-%s+(.+)$")
    if name and isStanding(standing) then return { kind = "reputation", name = name, standing = standing } end
    local L = ns.App.lookups
    if L and L.AchievementIDs and #L:AchievementIDs(recordID, rest) > 0 then return { kind = "achievement", name = rest } end
    if L and L.QuestIDs and #L:QuestIDs(recordID, rest) > 0 then return { kind = "quest", name = rest } end
    return { kind = "text", name = rest } -- shown as written, never treated as met
end

local function scan()
    local saved = ns.App.saved
    if not (saved and ns.Catalog.ready and GetMerchantNumItems and C_TooltipInfo and C_TooltipInfo.GetMerchantItem) then return end
    saved.learned = saved.learned or {}
    saved.learnedVendors = saved.learnedVendors or {}
    local vendor = UnitName("npc")
    if not vendor then return end
    local zone = GetZoneText and GetZoneText() or ""
    local changed = false
    for i = 1, GetMerchantNumItems() do
        local link = GetMerchantItemLink(i)
        local itemID = link and C_Item.GetItemInfoInstant(link)
        local entry = itemID and entryForItem(itemID)
        if entry then
            local ok, data = pcall(C_TooltipInfo.GetMerchantItem, i)
            local reqs = {}
            for _, line in ipairs(ok and data and data.lines or {}) do
                local r = line.leftText and Learn.Parse(line.leftText, entry.recordID)
                if r then reqs[#reqs + 1] = r end
            end
            local old = saved.learned[entry.recordID]
            if not old or old.vendor ~= vendor or #(old.reqs or {}) ~= #reqs then changed = true end
            saved.learned[entry.recordID] = { vendor = vendor, zone = zone, reqs = reqs, t = time() }
        end
    end
    -- where this vendor stands (fills gaps in the vendor list)
    local map = C_Map.GetBestMapForUnit("player")
    local pos = map and C_Map.GetPlayerMapPosition(map, "player")
    if pos and pos.x then
        local key = vendor .. "|" .. zone
        if not saved.learnedVendors[key] then changed = true end
        -- the vendor's own faction, as the game reports it (nil for neutral vendors)
        saved.learnedVendors[key] = { map = map, x = pos.x * 100, y = pos.y * 100, v = 2,
            f = ({ Alliance = "A", Horde = "H" })[UnitFactionGroup("npc") or ""] }
    end
    if changed then
        -- re-read the decor this vendor sells, then redraw
        for id, l in pairs(saved.learned) do
            if l.vendor == vendor then
                local e = ns.Catalog.entries[id]
                if e then e.fixed = ns.App.fixes:Apply(id, e.read, e.info.itemID, e.info.name) end
            end
        end
        ns.App.catalogVersion = (ns.App.catalogVersion or 0) + 1
        ns.App.Invalidate()
        ns.App.RequestRefresh()
    end
end

local f = CreateFrame("Frame")
f:RegisterEvent("MERCHANT_SHOW")
f:SetScript("OnEvent", function() C_Timer.After(0.6, function() pcall(scan) end) end)
