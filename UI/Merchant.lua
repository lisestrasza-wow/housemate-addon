-- Housemate: a check mark on decor you already have, in the game's vendor window.
-- Read only: a small check of our own on the item's frame. It never writes to
-- Blizzard's frames and never buys, clicks or sends anything.

local _, ns = ...
local T = ns.Theme
local Merchant = {}
ns.Merchant = Merchant

local marks = setmetatable({}, { __mode = "k" }) -- item button -> our mark
local seen = {} -- decor shown since the vendor opened, { [entry] = true }

-- Only the check itself, with a thin dark edge so it reads on any picture and frame.
local EDGE = { { -1, 0 }, { 1, 0 }, { 0, -1 }, { 0, 1 } }
local function newMark(button)
    local m = CreateFrame("Frame", nil, button)
    m:SetSize(20, 20)
    m:SetFrameLevel(button:GetFrameLevel() + 20) -- above the item's frame
    for _, at in ipairs(EDGE) do
        local t = m:CreateTexture(nil, "ARTWORK")
        t:SetTexture(T.STATUS_ICON.collected); t:SetVertexColor(0, 0, 0, 0.9)
        t:SetSize(20, 20); t:SetPoint("CENTER", at[1], at[2])
    end
    m.pic = m:CreateTexture(nil, "OVERLAY"); m.pic:SetAllPoints()
    m.pic:SetTexture(T.STATUS_ICON.collected)
    m.pic:SetVertexColor(GREEN_FONT_COLOR:GetRGB()) -- the game's own bright green: this is the game's window, not ours
    return m
end

-- One item for sale. picture: the item's icon, which some vendor windows place apart from the button.
function Merchant.Paint(button, index, picture)
    local itemID = index and index > 0 and GetMerchantItemID(index)
    if issecretvalue and issecretvalue(itemID) then itemID = nil end
    local entry = itemID and ns.Catalog.ready and ns.Learn.EntryForItem(itemID)
    if entry and not seen[entry] then
        seen[entry] = true
        ns.App.RefreshInfo(entry) -- how many you have right now
    end
    local m = marks[button]
    if not (entry and ns.Browser.Owned(entry.info) > 0) then
        if m then m:Hide() end
        return
    end
    if not m then m = newMark(button); marks[button] = m end
    m:ClearAllPoints()
    m:SetPoint("CENTER", picture or button, "BOTTOM", 0, 0) -- on the frame's bottom edge, so the decor stays in view
    m:Show()
end

-- Blizzard's own page: MerchantItem1..10, the Buyback tab without marks.
local function paintPage()
    local selling = (MerchantFrame.selectedTab or 1) == 1
    for i = 1, MERCHANT_ITEMS_PER_PAGE or 10 do
        local button = _G["MerchantItem" .. i .. "ItemButton"]
        if button then Merchant.Paint(button, selling and button:IsShown() and button:GetID() or nil, button.icon) end
    end
end

-- EllesmereUI draws its own vendor window and offers this for other addons' marks.
local function paintOther(button, index, _, picture, isBuyback)
    Merchant.Paint(button, not isBuyback and index or nil, picture)
end

local hooked, joined
local function refresh()
    if not (MerchantFrame and MerchantFrame:IsShown()) then return end
    if not hooked and MerchantFrame_Update then
        hooked = true
        hooksecurefunc("MerchantFrame_Update", function() Merchant.Page() end) -- another page, the filter, a purchase
    end
    Merchant.Page()
    local other = EllesmereUI
    if type(other) ~= "table" then return end
    if not joined and other.RegisterMerchantItemCallback then
        joined = true
        other.RegisterMerchantItemCallback("Housemate", function(...) Merchant.Other(...) end)
    elseif joined and other.RefreshMerchantItems then
        other.RefreshMerchantItems()
    end
end
Merchant.Page, Merchant.Other, Merchant.Refresh = paintPage, paintOther, refresh

-- What you have changed, or the catalog was just read: count again and repaint, once per burst.
local queued = false
function Merchant.Changed(event)
    -- when a vendor opens, the window may only show itself after our event
    if queued or not (event == "MERCHANT_SHOW" or MerchantFrame and MerchantFrame:IsShown()) then return end
    queued = true
    C_Timer.After(0.2, function() queued, seen = false, {}; Merchant.Refresh() end)
end

local f = CreateFrame("Frame")
f:RegisterEvent("MERCHANT_SHOW")
f:RegisterEvent("HOUSING_STORAGE_UPDATED")
f:RegisterEvent("HOUSING_STORAGE_ENTRY_UPDATED")
f:SetScript("OnEvent", function(_, event) Merchant.Changed(event) end)
