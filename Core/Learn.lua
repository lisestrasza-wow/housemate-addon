-- Housemate: learn from the merchant window, read only.
-- When you open a vendor, the game's own tooltip for each decor it sells says
-- what it requires ("Requires ..."). We save that, the price, and where the
-- vendor stands, so the next answer is right for everyone on this account.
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
Learn.EntryForItem = entryForItem -- only once the catalog is read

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

local function hidden(v) return issecretvalue and issecretvalue(v) or false end

-- Housing decor by item class, for decor the catalog doesn't list yet.
local function isDecor(itemID)
    local _, _, _, _, _, class, sub = C_Item.GetItemInfoInstant(itemID)
    return Enum.ItemClass and Enum.ItemClass.Housing ~= nil and class == Enum.ItemClass.Housing and sub == 0
end

-- The open merchant window, read once: who sells, where you stand, and the
-- decor for sale. Shared by scan() below and Core/DevCollector.lua. nil when
-- no vendor is open or the catalog isn't read yet.
-- { name, npcID, zone, map, x, y (0-100), faction = "A"|"H"|nil, items = { { slot, itemID, entry }, ... } }
function Learn.ReadMerchant()
    if not (ns.Catalog.ready and GetMerchantNumItems) then return nil end
    local name = UnitName("npc")
    if not name or hidden(name) then return nil end
    local m = { name = name, zone = GetZoneText and GetZoneText() or "", items = {} }
    local guid = UnitGUID("npc")
    if guid and not hidden(guid) then
        local kind, _, _, _, _, id = strsplit("-", guid)
        if kind == "Creature" or kind == "Vehicle" then m.npcID = tonumber(id) end
    end
    -- the vendor's own faction, as the game reports it (nil for neutral vendors)
    m.faction = ({ Alliance = "A", Horde = "H" })[UnitFactionGroup("npc") or ""]
    local map = C_Map.GetBestMapForUnit("player")
    local pos = map and C_Map.GetPlayerMapPosition(map, "player")
    if pos and pos.x then m.map, m.x, m.y = map, pos.x * 100, pos.y * 100 end
    for i = 1, GetMerchantNumItems() do
        local link = GetMerchantItemLink(i)
        local itemID = link and C_Item.GetItemInfoInstant(link) or (GetMerchantItemID and GetMerchantItemID(i))
        local entry = itemID and entryForItem(itemID)
        if entry or (itemID and isDecor(itemID)) then m.items[#m.items + 1] = { slot = i, itemID = itemID, entry = entry } end
    end
    return m
end

-- The price of one item in the open window, in the shape of Core/SourceReader.lua.
-- nil when the game has no price for it or didn't load all of it yet.
local function readPrice(slot)
    local info = C_MerchantFrame and C_MerchantFrame.GetItemInfo and C_MerchantFrame.GetItemInfo(slot)
    if not info or hidden(info.price) or (info.stackCount or 1) ~= 1 then return nil end
    local cost = {}
    for i = 1, GetMerchantItemCostInfo and GetMerchantItemCostInfo(slot) or 0 do
        local _, amount, link = GetMerchantItemCostItem(slot, i)
        if hidden(amount) or hidden(link) or not (amount and link) then return nil end
        local kind, id = link:match("|H(%a+):(%d+)")
        if not (kind == "currency" or kind == "item") then return nil end
        if amount > 0 then cost[#cost + 1] = { type = kind, id = tonumber(id), amount = amount } end
    end
    if (info.price or 0) > 0 then cost[#cost + 1] = { type = "money", copper = info.price } end
    if #cost == 0 or info.hasExtendedCost and cost[1].type == "money" then return nil end
    return cost
end

local function samePrice(a, b)
    if not (a and b) or #a ~= #b then return false end
    for i, p in ipairs(a) do
        local q = b[i]
        if p.type ~= q.type or p.id ~= q.id or p.amount ~= q.amount or p.copper ~= q.copper then return false end
    end
    return true
end

local function scan()
    local m = Learn.ReadMerchant()
    if not m then return end
    if ns.DevCollector then pcall(ns.DevCollector.Save, m) end
    local saved = ns.App.saved
    if not (saved and C_TooltipInfo and C_TooltipInfo.GetMerchantItem) then return end
    saved.learned = saved.learned or {}
    saved.learnedVendors = saved.learnedVendors or {}
    local vendor, zone = m.name, m.zone
    local changed = false
    for _, it in ipairs(m.items) do
        local i, entry = it.slot, it.entry
        if entry then
            local ok, data = pcall(C_TooltipInfo.GetMerchantItem, i)
            local reqs = {}
            for _, line in ipairs(ok and data and data.lines or {}) do
                local r = line.leftText and Learn.Parse(line.leftText, entry.recordID)
                if r then reqs[#reqs + 1] = r end
            end
            local old = saved.learned[entry.recordID]
            if not old or old.vendor ~= vendor or #(old.reqs or {}) ~= #reqs then changed = true end
            local ok2, cost = pcall(readPrice, i)
            if ok2 and cost then
                local at = saved.prices[entry.recordID] or {}
                saved.prices[entry.recordID] = at
                if not samePrice(at[vendor], cost) then at[vendor], changed = cost, true end
            end
            saved.learned[entry.recordID] = { vendor = vendor, zone = zone, reqs = reqs, t = time() }
        end
    end
    -- where this vendor stands (fills gaps in the vendor list)
    if m.map then
        local key = vendor .. "|" .. zone
        if not saved.learnedVendors[key] then changed = true end
        saved.learnedVendors[key] = { map = m.map, x = m.x, y = m.y, v = 2, f = m.faction }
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
