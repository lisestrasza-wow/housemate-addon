-- Housemate: the Vendors tab. Vendors grouped by expansion, then zone, as
-- cards (faction, owned / total, a strip of their decor, who can buy, progress).
-- One click on a card shows that vendor's decor on the right, with Track.
-- A vendor with several places is one card that lists them, your own faction's first. A
-- neighborhood vendor is always a card of its own: each neighborhood has its own copy.

local _, ns = ...
local T = ns.Theme
local VendorsView = {}
ns.VendorsView = VendorsView

local SIDE_W, DETAIL_W, CARD_H, GAP, THUMB = 240, 400, 168, 12, 44
local PLACE_H = 17 -- what each further place adds to a card
local show = nil  -- nil = all, or a status key (same as Catalog)
local factions = {} -- none picked = all (same as Catalog)
local eventFilter = {}
local hoods = {} -- the neighborhoods picked
local endeavors = {} -- [endeavor ID] = true for the ones picked
local HOODS = { "Founder's Point", "Razorwind Shores" }
local HOOD_ICON = "housing-map-plot-player-house" -- your house on the game's own neighborhood map
local expPicks = {} -- [expansion name] = true, also "World Events" and "Other"
local openSide = { Expansion = true } -- [section] = true while unfolded; Status (always) and Expansion start open

local function norm(n) return (n or ""):lower():gsub("^the ", "") end

---------------------------------------------------------------------------
-- Data: every vendor in the catalog, with its decor
---------------------------------------------------------------------------
local vendors, expOrder
local all, allFor, sortedFor -- the same list, without the expansions; the faction its places are sorted for

local function expansionOfVendor(v)
    -- holiday vendors (Winter Veil, Brewfest...) belong to no expansion
    local req = v.note and ns.Events.Requirement(v.note)
    if req and req.label and not req.label:find("Timewalking") then return "World Events" end
    local loc = v.loc
    for _, p in ipairs(v.places) do -- a place without one: the vendor's other places know it
        if loc and (loc.exp or "") ~= "" then break end
        loc = p.loc
    end
    if loc and loc.exp and loc.exp ~= "" then
        -- use Blizzard's own name for it ("Burning Crusade", not "The Burning Crusade")
        local g = ns.Browser.expansionGroup
        for _, t in pairs(g and g.tags or {}) do if t.tagName and norm(t.tagName) == norm(loc.exp) then return t.tagName end end
        return T.ExpKey(loc.exp) or loc.exp
    end
    -- otherwise the expansion most of its decor is tagged with (Blizzard's tags)
    local count, best, bestN = {}, nil, 0
    for _, entry in ipairs(v.items) do
        local e = ns.Browser.ExpansionName and ns.Browser.ExpansionName(entry)
        if e then count[e] = (count[e] or 0) + 1; if count[e] > bestN then best, bestN = e, count[e] end end
    end
    -- no tag either: the expansion of the continent it stands on
    local exp = ns.Directions and ns.Directions.ExpansionOf(v.zone)
    return best or (exp and T.ExpKey(exp)) or "Other"
end

-- The place to show first is where the picked character can buy: v.zone, v.loc and v.faction are that place's.
-- v.faction is nil when the vendor sells to both factions.
local LETTER = { Alliance = "A", Horde = "H" }
local function arrange()
    local me = ns.App.Picked()
    me = me and me.faction or UnitFactionGroup("player")
    if sortedFor == me then return end
    sortedFor = me
    local function rank(p) return p.faction == me and 1 or p.faction and 3 or 2 end
    for _, v in ipairs(all) do
        table.sort(v.places, function(a, b)
            local x, y = rank(a), rank(b)
            if x ~= y then return x < y end
            return a.zone < b.zone
        end)
        local p = v.places[1]
        v.zone, v.loc, v.faction = p.zone, p.loc, p.faction
        for _, q in ipairs(v.places) do if q.faction ~= v.faction then v.faction = nil end end
    end
end

-- Every vendor, read once per catalog. The world map uses it too, also before the window was ever opened.
-- v.places = { { zone, loc, faction = who can buy there (nil = both), items, has }, ... }
function VendorsView.All()
    if all and allFor == ns.App.catalogVersion then arrange(); return all end
    all, allFor, sortedFor = {}, ns.App.catalogVersion, nil
    local byKey = {}
    for _, entry in pairs(ns.Catalog.entries) do
        for _, o in ipairs(entry.fixed.offers or {}) do
            if o.kind == "vendor" and o.name and not o.name:find("World Vendors$") then
                local zones = (o.zones and #o.zones > 0) and o.zones or { "" }
                for _, z in ipairs(zones) do
                    local key = o.name .. "|" .. z
                    local known = ns.Database.Place(o.name, z)
                    local id = known and known.home or key -- every place of one vendor shares its home
                    local v = byKey[id]
                    if not v then
                        v = { key = known and o.name .. "|" .. known.home[1].zone or key, name = o.name, places = {}, items = {}, seen = {}, words = {} }
                        byKey[id] = v
                        all[#all + 1] = v
                    end
                    local p = v.places[key]
                    if not p then
                        local f = not o.sellsToAll and ((o.zoneFaction and o.zoneFaction[z]) or o.faction) or nil
                        local loc = ns.Directions.VendorLoc(o.name, z, f)
                        if not f and loc and not o.sellsToAll then f = (loc.f == "A" and "Alliance") or (loc.f == "H" and "Horde") or nil end
                        p = { zone = z, loc = loc, faction = f, items = {}, has = {} }
                        v.places[key] = p
                        v.places[#v.places + 1] = p
                        v.note = v.note or (loc and loc.note) or (not loc and o.availability) or nil
                    end
                    if not p.has[entry] then p.has[entry] = true; p.items[#p.items + 1] = entry end
                    if not v.seen[entry.recordID] then v.seen[entry.recordID] = true; v.items[#v.items + 1] = entry end
                    ns.Search.Offer(v.words, o, z)
                end
            end
        end
    end
    for _, v in ipairs(all) do
        table.sort(v.items, function(a, b) return (a.info.name or "") < (b.info.name or "") end)
        local req = v.note and ns.Events.Requirement(v.note)
        for _, label in ipairs(req and (req.labels or { req.label }) or {}) do v.words[#v.words + 1] = label end
        for _, entry in ipairs(v.items) do v.words[#v.words + 1] = entry.info.name end
        local seen, words = {}, {} -- the same zone and faction come back for every decor
        for _, w in ipairs(v.words) do if not seen[w] then seen[w] = true; words[#words + 1] = w end end
        v.words = words
    end
    arrange()
    return all
end

local function build()
    vendors = VendorsView.All()
    for _, v in ipairs(vendors) do v.exp = expansionOfVendor(v) end
    -- expansions in Blizzard's order (Expansion tag order), unknown last
    expOrder = {}
    local g = ns.Browser.expansionGroup
    for _, t in pairs(g and g.tags or {}) do if t.tagName then expOrder[t.tagName] = t.orderIndex or 50 end end
end

-- The other faction's vendor: you can look, but not buy. entry: that decor only, which a vendor
-- can have in one place and not in another.
local function barred(v, entry)
    local mine = ns.App.Picked()
    for _, p in ipairs(v.places) do
        if (not entry or p.has[entry]) and not ns.WontSell(p.faction, p.zone, mine and mine.faction) then return false end
    end
    return true
end

-- The faction a vendor sells to: "Neutral" when both can buy.
local function sideOf(v) return v.faction or "Neutral" end
local function hood(v) return ns.Corrections.sellsToAll[v.zone or ""] == true end

-- "Boralus Harbor  70.8, 16.4", with the crest of the faction that can buy there.
local function placeText(p, crest, before)
    local icon = crest and p.faction and T.Atlas(T.ATLAS[p.faction], 14)
    return (icon and icon .. " " or "") .. (before or "") .. (p.loc and p.loc.place or p.zone) .. (p.loc and p.loc.x and string.format("  %.1f, %.1f", p.loc.x, p.loc.y) or "")
end

-- Does this vendor belong under the Status row picked? The other faction's vendors are
-- always under "Horde Only" / "Alliance Only", also when you have everything they sell.
local function fits(v, status)
    return T.StatusFits(show, status) or (show == "otherSide" and barred(v))
end

-- One decor's status at this vendor. The same decor can still be Can Get Now at one of yours: Catalog says that.
function VendorsView.StatusAt(v, entry)
    local b = ns.Browser.Bucket(entry)
    if b ~= "collected" and barred(v, entry) then return "otherSide" end
    if b ~= "collected" and ns.Endeavor.Away(v.name, v.zone) then return "cantYet" end -- not there now
    return b
end

-- Per vendor, for the character picked in the top bar.
-- A vendor's status is its best one: Collected (all), else Can get now, Close,
-- Can't Get Yet, the other faction's, Others, so each vendor counts once and the counts add up.
local function stats(v)
    local total, ownedN, n = #v.items, 0, { canNow = 0, close = 0, cantYet = 0, others = 0 }
    for _, entry in ipairs(v.items) do
        if ns.Browser.Owned(entry.info) > 0 then ownedN = ownedN + 1
        else
            local b = VendorsView.StatusAt(v, entry)
            n[b] = (n[b] or 0) + 1
        end
    end
    local st = "others"
    if ownedN == total then st = "collected"
    else for _, k in ipairs(T.STATUS_ORDER) do if (n[k] or 0) > 0 then st = k; break end end end
    return total, ownedN, st, n[st] or 0, n
end

local function eventOn(v)
    if not v.note then return nil end
    local st = ns.Events.Status(v.note, time())
    if not st then return nil end
    return st.on and true or false, st
end
VendorsView.EventOn = eventOn

---------------------------------------------------------------------------
-- View
---------------------------------------------------------------------------
local DET_X = 72 -- the details text starts beside the portrait
function VendorsView.Create(parent, tabsFrame)
    local self = setmetatable({}, { __index = VendorsView })
    local f = CreateFrame("Frame", nil, parent)
    f:SetPoint("TOPLEFT", tabsFrame, "BOTTOMLEFT", 0, 0)
    f:SetPoint("BOTTOMRIGHT", parent, "BOTTOMRIGHT", 0, 0)
    self.frame = f

    -- left: filters
    -- filters scroll when they don't fit the window
    local sideScroll = CreateFrame("ScrollFrame", nil, f, "ScrollFrameTemplate")
    sideScroll:SetPoint("TOPLEFT", 10, -10); sideScroll:SetPoint("BOTTOMLEFT", 10, 12); sideScroll:SetWidth(SIDE_W - 30)
    local side = CreateFrame("Frame", nil, sideScroll)
    side:SetSize(SIDE_W - 30, 10)
    sideScroll:SetScrollChild(side)
    self.sidebar = T.Sidebar(side)
    local line = f:CreateTexture(nil, "ARTWORK"); T.Solid(line, "line"); line:SetWidth(1)
    line:SetPoint("TOPLEFT", SIDE_W, 0); line:SetPoint("BOTTOMLEFT", SIDE_W, 8)

    -- right: the selected vendor
    local det = CreateFrame("Frame", nil, f)
    T.Flat(det, T.panel, T.line, 12)
    det:SetPoint("TOPRIGHT", -10, -10); det:SetPoint("BOTTOMRIGHT", -10, 12); det:SetWidth(DETAIL_W)
    self.det = det
    det.name = det:CreateFontString(nil, "OVERLAY", "HousemateLarge"); det.name:SetPoint("TOPLEFT", 14 + DET_X, -14)
    det.face = T.Portrait(det, 60); det.face:SetPoint("TOPLEFT", 14, -14)
    det.name:SetWidth(DETAIL_W - 28 - 58 - DET_X); det.name:SetJustifyH("LEFT") -- a long name wraps before the Copy button
    det.sub = det:CreateFontString(nil, "OVERLAY", "HousemateSmall"); det.sub:SetPoint("TOPLEFT", det.name, "BOTTOMLEFT", 0, -4); T.TextColor(det.sub, "muted")
    det.sub:SetWidth(DETAIL_W - 28 - 58 - DET_X); det.sub:SetJustifyH("LEFT")
    det.where = det:CreateFontString(nil, "OVERLAY", "HousemateBody"); det.where:SetPoint("TOPLEFT", det.sub, "BOTTOMLEFT", 0, -7)
    det.where:SetJustifyH("LEFT"); det.where:SetWidth(DETAIL_W - 28 - DET_X)
    -- the Endeavor or event the vendor needs, with the badge from the cards
    det.evIcon = det:CreateTexture(nil, "OVERLAY"); det.evIcon:SetSize(18, 18); det.evIcon:SetPoint("TOPLEFT", det.where, "BOTTOMLEFT", 0, -5)
    det.ev = det:CreateFontString(nil, "OVERLAY", "HousemateBody"); det.ev:SetJustifyH("LEFT")
    det.now = T.NowBadge(det)
    det.when = det:CreateFontString(nil, "OVERLAY", "HousemateMuted"); det.when:SetPoint("TOPLEFT", det.ev, "BOTTOMLEFT", 0, -4)
    det.when:SetJustifyH("LEFT"); det.when:SetWidth(DETAIL_W - 28 - DET_X - 24)
    det.spot = det:CreateFontString(nil, "OVERLAY", "HousemateBody"); det.spot:SetPoint("TOPLEFT", det.where, "BOTTOMLEFT", 0, -6)
    det.spot:SetJustifyH("LEFT"); det.spot:SetWidth(DETAIL_W - 28 - DET_X - 112); T.TextColor(det.spot, "muted")
    -- who can buy, and the vendor's other places
    det.more = det:CreateFontString(nil, "OVERLAY", "HousemateBody"); det.more:SetPoint("TOPLEFT", det.spot, "BOTTOMLEFT", 0, -6)
    det.more:SetJustifyH("LEFT"); det.more:SetWidth(DETAIL_W - 28 - DET_X); det.more:SetSpacing(4); T.TextColor(det.more, "muted")
    det.copyName = T.CopyButton(det); det.copyName:SetPoint("TOPRIGHT", -14, -16)
    det.copyWhere = T.CopyButton(det, "Copy Location", 104); det.copyWhere:SetPoint("TOPRIGHT", det.where, "BOTTOMLEFT", DETAIL_W - 28 - DET_X, -2) -- beside the coordinates it copies
    det.line = T.Divider(det); det.line:SetPoint("RIGHT", det, "RIGHT", -14, 0) -- its top: ShowVendor
    det.dirLabel = det:CreateFontString(nil, "OVERLAY", "HousemateBold"); det.dirLabel:SetPoint("TOPLEFT", det.line, "BOTTOMLEFT", 0, -8)
    T.TextColor(det.dirLabel, "label")
    det.dir = det:CreateFontString(nil, "OVERLAY", "HousemateBody"); det.dir:SetPoint("TOPLEFT", det.dirLabel, "BOTTOMLEFT", 0, -6)
    det.dir:SetWidth(DETAIL_W - 28); det.dir:SetJustifyH("LEFT"); det.dir:SetSpacing(4)
    det.selected = ns.ItemPanel.NewSelected(det)
    det.label = det:CreateFontString(nil, "OVERLAY", "HousemateBold"); det.label:SetPoint("TOPLEFT", det.selected, "BOTTOMLEFT", 0, -12)
    det.label:SetText(T.Heading("vendor", "Decor Sold Here")); T.TextColor(det.label, "label")
    local scroll = CreateFrame("ScrollFrame", nil, det, "ScrollFrameTemplate")
    scroll:SetPoint("TOPLEFT", det.label, "BOTTOMLEFT", 0, -6)
    scroll:SetPoint("BOTTOMRIGHT", -26, 52)
    det.list = CreateFrame("Frame", nil, scroll); det.list:SetSize(DETAIL_W - 50, 10)
    scroll:SetScrollChild(det.list); det.scroll = scroll
    det.rows = {}
    det.later = T.Button(det, "", 190); det.later:SetPoint("BOTTOMLEFT", 14, 14)
    det.track = T.Button(det, "Pin Vendor", 120); det.track:SetPoint("LEFT", det.later, "RIGHT", 8, 0)

    -- middle: grouped cards
    local mid = CreateFrame("Frame", nil, f)
    mid:SetPoint("TOPLEFT", SIDE_W + 12, -10)
    mid:SetPoint("BOTTOMRIGHT", det, "BOTTOMLEFT", -24, 0)
    self.mid = mid
    -- the filters you picked, as chips (same as Catalog)
    self.chipBar = CreateFrame("Frame", nil, mid); self.chipBar:SetHeight(30)
    self.chipBar:SetPoint("TOPLEFT", 0, 0); self.chipBar:SetPoint("TOPRIGHT", 0, 0); self.chipBar:Hide()
    local box = CreateFrame("Frame", nil, mid, "WowScrollBoxList")
    box:SetAllPoints()
    local bar = CreateFrame("EventFrame", nil, f, "MinimalScrollBar")
    bar:SetPoint("TOPLEFT", box, "TOPRIGHT", 6, 0); bar:SetPoint("BOTTOMLEFT", box, "BOTTOMRIGHT", 6, 0)
    local view = CreateScrollBoxListLinearView()
    view:SetElementExtentCalculator(function(_, d)
        if d.kind == "exp" then return T.EXP_BANNER_H + 10 elseif d.kind == "zone" then return T.ZONE_H end
        return CARD_H + PLACE_H * d.more + GAP
    end)
    view:SetElementInitializer("Frame", function(row, d) self:InitRow(row, d) end)
    ScrollUtil.InitScrollBoxListWithScrollBar(box, bar, view)
    self.box = box
    return self
end

function VendorsView:SetShown(v) self.frame:SetShown(v) end

-- Open the Vendors tab on one vendor ("Name|Zone"), e.g. from the Reputation tab.
function VendorsView.SelectByKey(key)
    VendorsView.pendingKey = key
    ns.Browser.SetTab("Vendors")
end

---------------------------------------------------------------------------
-- Rows: expansion header, zone label, or a pair of vendor cards
---------------------------------------------------------------------------
local FACE = 44
local TEXT_X = 12 + FACE + 10
local function card(row, i)
    row.cards = row.cards or {}
    local c = row.cards[i]
    if c then return c end
    c = CreateFrame("Button", nil, row)
    T.Flat(c, T.card, T.line, 8)
    c.face = T.Portrait(c, FACE); c.face:SetPoint("TOPLEFT", 12, -10)
    c.fac = c:CreateTexture(nil, "OVERLAY"); c.fac:SetSize(16, 16); c.fac:SetPoint("TOPLEFT", TEXT_X, -14)
    -- two lines beside the portrait; the name and the count share their bottom edge
    c.owned = c:CreateFontString(nil, "OVERLAY", "HousemateSmall"); c.owned:SetPoint("TOPRIGHT", -12, -13); c.owned:SetHeight(18); c.owned:SetJustifyV("BOTTOM")
    c.name = c:CreateFontString(nil, "OVERLAY", "HousemateBold"); c.name:SetHeight(18); c.name:SetJustifyV("BOTTOM")
    c.name:SetJustifyH("LEFT"); c.name:SetWordWrap(false) -- the details have it in full
    c.where = c:CreateFontString(nil, "OVERLAY", "HousemateMuted"); c.where:SetPoint("TOPLEFT", TEXT_X, -36); c.where:SetPoint("RIGHT", -12, 0)
    c.where:SetJustifyH("LEFT"); c.where:SetWordWrap(false); c.where:SetSpacing(4)
    c.thumbs = {}
    for t = 1, 8 do
        local th = T.Thumb(c, THUMB); th:EnableMouse(false) -- the whole card is the button
        th:SetPoint("TOPLEFT", 12 + (t - 1) * (THUMB + 6), -64)
        c.thumbs[t] = th
    end
    c.pill = T.Pill(c); c.pill:SetPoint("BOTTOMLEFT", 12, 20)
    -- when the vendor is there (Endeavor, holiday, Timewalking) or who can buy, with its icon
    c.pillSub = c:CreateFontString(nil, "OVERLAY", "HousemateBody"); c.pillSub:SetJustifyH("LEFT"); c.pillSub:SetWordWrap(false)
    c.subIcon = c:CreateTexture(nil, "OVERLAY"); c.subIcon:SetSize(18, 18)
    c.now = T.NowBadge(c)
    c.bar = T.Bar(c, 4); c.bar:SetPoint("BOTTOMLEFT", 10, 8); c.bar:SetPoint("BOTTOMRIGHT", -10, 8)
    c:SetScript("OnEnter", function(s)
        if not (s.v and VendorsView.selected == s.v) then T.CardState(s, "hover") end
    end)
    c:SetScript("OnLeave", function(s)
        T.CardState(s, s.v and VendorsView.selected == s.v and "selected")
    end)
    row.cards[i] = c
    return c
end


function VendorsView:InitRow(row, d)
    if row.zone then row.zone:Hide() end
    if row.banner then row.banner:Hide() end -- rows are reused: a header can become a row of cards
    for _, c in ipairs(row.cards or {}) do c:Hide() end
    if d.kind == "exp" then
        T.ExpBanner(row, d.text, d.count, d.decor)
        return
    end
    if d.kind == "zone" then
        T.ZoneHeader(row, d.text)
        return
    end
    local w = (self.mid:GetWidth() - GAP) / 2
    if d.alone and #d.items == 1 then w = self.mid:GetWidth() end -- the only vendor in its zone
    for i, v in ipairs(d.items) do
        local c = card(row, i)
        c.v = v
        c:ClearAllPoints(); c:SetSize(w, CARD_H + PLACE_H * (d.more or 0)); c:SetPoint("TOPLEFT", (i - 1) * (w + GAP), 0)
        local total, ownedN, st, stN, n = stats(v)
        local nameX
        if sideOf(v) ~= "Neutral" and T.HasAtlas(T.ATLAS[sideOf(v)] or "") then c.fac:SetAtlas(T.ATLAS[sideOf(v)]); c.fac:Show()
        else c.fac:Hide() end
        c.face:SetVendor(v.name, v.zone)
        c.name:ClearAllPoints(); c.name:SetPoint("TOPLEFT", TEXT_X + (c.fac:IsShown() and 20 or 0), -13); c.name:SetPoint("RIGHT", c.owned, "LEFT", -8, 0)
        c.name:SetFontObject("HousemateBold"); c.name:SetText(v.name)
        nameX = TEXT_X + (c.fac:IsShown() and 20 or 0)
        local lines = {}
        for n, p in ipairs(v.places) do lines[n] = placeText(p, #v.places > 1) end
        c.where:SetText(table.concat(lines, "\n"))
        c.owned:SetText(T.CountText(ownedN, total) .. " collected"); c.owned:SetTextColor(T.TextRGB(T.CountColor(ownedN, total)))
        -- a long name first takes the word "collected", then a smaller font
        local function tight() return c.name:GetUnboundedStringWidth() > w - nameX - 20 - c.owned:GetStringWidth() end
        if tight() then c.owned:SetText(T.CountText(ownedN, total)) end
        if tight() then c.name:SetFontObject("HousemateSmall") end
        for t = 1, 8 do
            local th, entry = c.thumbs[t], v.items[t]
            th:SetPoint("TOPLEFT", 12 + (t - 1) * (THUMB + 6), -64 - PLACE_H * (d.more or 0))
            if entry and 12 + t * (THUMB + 6) < w - 6 then
                th:SetDecor(entry, VendorsView.StatusAt(v, entry)); th:Show()
            else
                th:Hide()
            end
        end
        local on, est = eventOn(v)
        local off = barred(v)
        if off then st = "otherSide" end
        T.SetPill(c.pill, st, not off and st ~= "collected" and stN or nil)
        local sub, short, pic, live, away = "", nil, nil, on == true, nil
        local eid, title = ns.Endeavor.ForVendor(v.name, v.zone)
        if eid then
            local now = ns.Endeavor.At(v.zone)
            live = now ~= nil and now.id == eid
            sub, short, pic = "Endeavor: " .. title, title, T.EndeavorIcon(eid)
            local zone, there = ns.Endeavor.Where(v.name, v.zone)
            if there then away = T.Color(T.muted, "Active in " .. zone); sub, short = sub .. "  " .. away, title .. "  " .. away end
        elseif v.note then
            local req = ns.Events.Requirement(v.note)
            if live or req and req.labels then short = est and est.label end
            sub = (est and est.label or v.note) .. (on and est and est.ends and ", until " .. ns.Events.FormatDay(est.ends) or "")
        end
        local races = v.loc and v.loc.races
        if v.note and not eid then pic = est and T.EventIcon(est.label) or nil end
        if races then sub, short, pic, live = ns.RaceNames(races) .. " only", nil, nil, false end
        local badge = live and c.now:GetWidth() + 8 or 0
        -- where it doesn't fit: a smaller font first, then only the name of the Endeavor or event
        local room = w - 24 - c.pill:GetWidth() - 18 - (pic and 23 or 0) - badge
        c.pillSub:SetFontObject("HousemateBody"); c.pillSub:SetText(sub)
        if c.pillSub:GetUnboundedStringWidth() > room then c.pillSub:SetFontObject("HousemateSmall") end
        if short and c.pillSub:GetUnboundedStringWidth() > room then c.pillSub:SetText(short) end
        if away and c.pillSub:GetUnboundedStringWidth() > room then c.pillSub:SetText(away) end -- the icon says which Endeavor
        local last = T.MorePills(c, st, n, w - 24 - (sub ~= "" and c.pillSub:GetUnboundedStringWidth() + 10 + (pic and 23 or 0) + badge or 0))
        c.subIcon:SetShown(pic ~= nil)
        if pic then
            T.SetIcon(c.subIcon, pic)
            c.subIcon:ClearAllPoints(); c.subIcon:SetPoint("LEFT", last, "RIGHT", 10, 0)
        end
        c.pillSub:ClearAllPoints(); c.pillSub:SetPoint("LEFT", last, "RIGHT", pic and 33 or 10, 0)
        local left = 12 + c.pill:GetWidth() + (pic and 33 or 10) + badge + 10
        for _, p in ipairs(c.more) do if p:IsShown() then left = left + 6 + p:GetWidth() end end
        if away and c.pillSub:GetUnboundedStringWidth() > w - left then -- the status keeps its icon and number: where to go says more
            local before = c.pill:GetWidth()
            T.SetPill(c.pill, st, not off and st ~= "collected" and stN or nil, nil, "")
            left = left - before + c.pill:GetWidth()
            if c.pillSub:GetUnboundedStringWidth() > w - left then c.pillSub:SetText("") end -- half of it would read as "Active"
        end
        c.pillSub:SetWidth(math.max(1, math.min(c.pillSub:GetUnboundedStringWidth() + 1, w - left)))
        c.now:SetShown(live); c.now:ClearAllPoints(); c.now:SetPoint("LEFT", c.pillSub, "RIGHT", 8, 0)
        if live and w - left < 40 then -- no room for words: the badge stays, with the icon if it fits
            c.pillSub:SetText("")
            local keep = left - badge - 10 - 10 + 8 + badge <= w
            c.subIcon:SetShown(pic ~= nil and keep)
            c.now:SetPoint("LEFT", last, "RIGHT", pic and keep and 34 or 6, 0)
            -- still too wide: the status keeps its icon and number
            if left - (pic and 33 or 10) - 10 - 2 > w - 4 then T.SetPill(c.pill, st, not off and st ~= "collected" and stN or nil, nil, "") end
        end
        local pr = total > 0 and ownedN / total or 0
        c.bar:SetProgress(pr)
        T.CardState(c, VendorsView.selected == v and "selected")
        c:SetScript("OnClick", function() VendorsView.selected = v; self:Refresh(self.query) end)
        c:Show()
    end
end

---------------------------------------------------------------------------
-- Filters (left)
---------------------------------------------------------------------------
function VendorsView:BuildSide(counts, exps)
    local side = self.sidebar
    local function refresh() self:Refresh(self.query) end
    -- true while the section is open
    local function header(text)
        side:Header(text, not openSide[text], function() openSide[text] = not openSide[text]; refresh() end)
        return openSide[text]
    end
    local function status(key) return function() show = key; refresh() end end
    side:Begin()
    side:Header("Status")
    side:Row({ text = "All Vendors", count = counts.all, on = show == nil, onClick = status(nil) })
    side:Row({ text = "Collected", count = counts.collected, on = show == "collected", st = "collected", onClick = status("collected") })
    side:Row({ text = "Uncollected", count = counts.all - counts.collected, on = show == "missing", st = "missing", onClick = status("missing") })
    side:Line()
    T.StatusRows(side, counts, show, status)
    side:Gap()
    if header("Faction") then
        for _, fa in ipairs({ "Alliance", "Horde", "Neutral" }) do
            side:Row({ text = fa, count = counts["f" .. fa] or 0, on = factions[fa] == true, atlas = T.ATLAS[fa], art = fa == "Neutral" and T.BOTH or nil,
                onClick = function() factions[fa] = (not factions[fa]) or nil; refresh() end })
        end
    end
    side:Gap()
    if header("Neighborhood") then
        for _, z in ipairs(HOODS) do
            side:Row({ text = z, count = counts.hood[z] or 0, on = hoods[z] == true, atlas = HOOD_ICON, tip = z, tipBody = "Sells to both factions",
                onClick = function() hoods[z] = (not hoods[z]) or nil; refresh() end })
        end
    end
    side:Gap()
    if header("Endeavors") then
        local list = {}
        -- one neighborhood picked: "Active" is about that one, the other is only named
        local one, more = next(hoods); more = one and next(hoods, one); if more then one = nil end
        for id, title in pairs(ns.Corrections.endeavorTitle) do
            local at = ns.Endeavor.Running(id)
            local here = #at > 0 and not one
            for _, e in ipairs(at) do if one and (not e.zone or e.zone == one) then here = true end end
            list[#list + 1] = { id = id, title = title, at = at, here = here, rank = here and 1 or #at > 0 and 2 or 3 }
        end
        table.sort(list, function(a, b) if a.rank ~= b.rank then return a.rank < b.rank end return a.title < b.title end)
        for _, e in ipairs(list) do
            side:Row({ text = e.title, count = counts.endeavor[e.id] or 0, on = endeavors[e.id] == true, icon = T.EndeavorIcon(e.id), tip = e.title,
                now = e.here, sub = #e.at > 1 and "In Both" or e.at[1] and (e.here and "" or "Active in ") .. (e.at[1].zone or "") or nil,
                onClick = function() endeavors[e.id] = (not endeavors[e.id]) or nil; refresh() end })
        end
    end
    side:Gap()
    -- holidays and Timewalking, the active ones first
    if #(self.events or {}) > 0 and header("Events") then
        for _, ev in ipairs(self.events) do
            side:Row({ text = ev.label, count = ev.n, on = eventFilter[ev.label] == true, icon = T.EventIcon(ev.label), tip = ev.label,
                now = ev.on, sub = ev.on and (ev.ends and "until " .. ns.Events.FormatDay(ev.ends) or "") or nil,
                onClick = function() eventFilter[ev.label] = (not eventFilter[ev.label]) or nil; refresh() end })
        end
    end
    side:Gap()
    if header("Expansion") then
        local function tip(n, d) return n .. (n == 1 and " vendor" or " vendors") .. "\n" .. T.Number(d.owned) .. " of " .. T.Number(d.total) .. " decor collected" end
        local n = 0
        for _, e in ipairs(exps) do n = n + e.n end
        side:Row({ text = "All Expansions", owned = exps.all.owned or 0, total = exps.all.total or 0, tip = "All Expansions", tipBody = tip(n, exps.all), on = not next(expPicks), art = T.EXP_ALL,
            onClick = function() expPicks = {}; refresh() end })
        for _, e in ipairs(exps) do
            side:Row({ text = e.name, owned = e.decor.owned, total = e.decor.total, tip = e.name, tipBody = tip(e.n, e.decor), art = T.ExpArt(e.name), on = expPicks[e.name] == true, onClick = function() expPicks[e.name] = (not expPicks[e.name]) or nil; refresh() end })
        end
    end
    side:Finish()
end

---------------------------------------------------------------------------
-- Details (right)
---------------------------------------------------------------------------
function VendorsView:ShowVendor(v)
    local det = self.det
    for _, r in ipairs(det.rows) do r:Hide() end
    if not v then
        det.face:Hide(); det.name:SetText("Pick a vendor"); det.sub:SetText(""); det.where:SetText(""); det.evIcon:Hide(); det.ev:Hide(); det.now:Hide(); det.when:Hide(); det.spot:Hide(); det.more:Hide(); det.line:SetPoint("TOPLEFT", det.where, "BOTTOMLEFT", -DET_X, -10)
        det.later:Hide(); det.track:Hide(); det.copyName:Hide(); det.copyWhere:Hide()
        det.dirLabel:Hide(); det.dir:Hide(); det.selected:Hide(); det.label:Hide()
        return
    end
    if det.shownFor ~= v.key then det.shownFor = v.key; det.scroll:SetVerticalScroll(0) end -- another vendor: its list from the top
    det.face:SetVendor(v.name, v.zone); det.face:Show()
    det.name:SetText(v.name)
    local sub = { v.exp }
    if v.faction then sub[#sub + 1] = v.faction end
    local class = v.loc and v.loc.class
    if class then sub[#sub + 1] = ns.ClassName(class) .. " only" end
    local races = v.loc and v.loc.races
    if races then sub[#sub + 1] = ns.RaceNames(races) .. " only" end
    det.sub:SetText(table.concat(sub, " · "))
    local crest = #v.places > 1 and v.places[1].faction and T.Atlas(T.ATLAS[v.places[1].faction], 14)
    local where = (crest and crest .. " " or "") .. T.ZoneText(v.zone)
    local at = v.loc and v.loc.x and string.format("%.1f, %.1f", v.loc.x, v.loc.y)
    det.spot:SetText(at and ((v.loc.place and ("From " .. v.loc.place .. "  ") or "") .. at) or "")
    det.spot:SetShown(at and true or false)
    local on, st = eventOn(v)
    local eid, title = ns.Endeavor.ForVendor(v.name, v.zone)
    local label, pic, when, live = nil, nil, "", false
    if eid then
        local now = ns.Endeavor.At(v.zone)
        label, pic, live = "Endeavor: " .. title, T.EndeavorIcon(eid), now ~= nil and now.id == eid
        local zone, there = ns.Endeavor.Where(v.name, v.zone)
        if there then when = T.Color("restrict", "Not active here. Go to " .. zone .. ".")
        elseif now ~= nil and not live then when = T.Color("restrict", "not active") end
    elseif v.note then
        label, pic, live = st and st.label or v.note, st and T.EventIcon(st.label), on == true
        local t = st and (live and st.ends or not live and st.next)
        when = (on == false and T.Color("restrict", "not active") .. (t and ", next " or "") or t and "until " or "")
            .. (t and ns.Events.FormatTime(t) .. " " .. ns.Events.ClockName():lower() or "")
    end
    det.where:SetText(where)
    det.evIcon:SetShown(pic ~= nil); if pic then T.SetIcon(det.evIcon, pic) end
    local evX, evW, under, evH = pic and 24 or 0, DETAIL_W - 28 - DET_X - (pic and 24 or 0) - (live and det.now:GetWidth() + 8 or 0), det.where, 0
    det.ev:SetShown(label ~= nil); det.now:SetShown(live); det.when:SetShown(when ~= "")
    if label then
        det.ev:SetText(label); det.ev:SetWidth(math.min(det.ev:GetUnboundedStringWidth() + 1, evW))
        det.ev:SetPoint("TOPLEFT", det.where, "BOTTOMLEFT", evX, -6)
        det.now:SetPoint("LEFT", det.ev, "RIGHT", 8, 0)
        det.when:SetText(when)
        under, evH = when ~= "" and det.when or det.ev, 6 + det.ev:GetStringHeight() + (when ~= "" and 4 + det.when:GetStringHeight() or 0)
    end
    local back = label and -evX or 0
    det.spot:SetPoint("TOPLEFT", under, "BOTTOMLEFT", back, -6)
    det.copyWhere:SetPoint("TOPRIGHT", under, "BOTTOMLEFT", back + DETAIL_W - 28 - DET_X, label and -5 or -2) -- clear of the badge
    local more = {}
    if hood(v) then more[1] = "Who can buy: Both factions" end
    for n = 2, #v.places do more[#more + 1] = placeText(v.places[n], true, "Also in ") end
    det.more:SetText(table.concat(more, "\n")); det.more:SetShown(#more > 0)
    det.more:SetPoint("TOPLEFT", at and det.spot or under, "BOTTOMLEFT", at and 0 or back, -6)
    local last = #more > 0 and det.more or at and det.spot or under
    det.line:SetPoint("TOPLEFT", last, "BOTTOMLEFT", ((at or #more > 0) and 0 or back) - DET_X, -10)
    det.copyName:Show(); det.copyName:SetScript("OnClick", function() T.Copy(v.name) end)
    if v.loc and v.loc.x then
        det.copyWhere:Show()
        det.copyWhere:SetScript("OnClick", function() T.Copy(string.format("%s %.1f, %.1f", v.loc.place or v.zone, v.loc.x, v.loc.y)) end)
    else det.copyWhere:Hide() end
    -- which decor the preview shows: the one picked, else the first you don't own
    local inList = false
    for _, e in ipairs(v.items) do if e == self.previewEntry then inList = true end end
    if not inList then
        self.previewEntry = v.items[1]
        for _, e in ipairs(v.items) do if ns.Browser.Owned(e.info) == 0 then self.previewEntry = e; break end end
    end
    det.label:Show()
    -- directions for the character you're playing (same steps as Catalog)
    local zones, zoneFaction = { (ns.Endeavor.Where(v.name, v.zone)) }, {}
    for n, p in ipairs(v.places) do
        if n > 1 then zones[n] = p.zone end
        zoneFaction[p.zone] = p.faction
    end
    local to = ns.Directions and ns.Directions.ForOffer({ kind = "vendor", name = v.name, zones = zones, zoneFaction = zoneFaction, faction = v.faction })
    local steps = to and to.steps or {}
    if #steps > 0 then
        det.dirLabel:SetText(T.Heading("directions", "Directions · " .. (to.faction or UnitName("player") or "")))
        det.dir:SetText(table.concat(ns.Directions.Lines(steps), "\n"))
        det.dirLabel:Show(); det.dir:Show()
    else
        det.dirLabel:Hide(); det.dir:Hide()
    end
    det.selected:ClearAllPoints(); det.selected:SetPoint("TOPLEFT", #steps > 0 and det.dir or det.line, "BOTTOMLEFT", 0, -14)
    -- a low window: the picture gets smaller, so two rows of the list stay in view
    local top = 14 + det.name:GetStringHeight() + 4 + det.sub:GetStringHeight() + 7 + det.where:GetStringHeight() + evH + (at and 6 + det.spot:GetStringHeight() or 0) + (#more > 0 and 6 + det.more:GetStringHeight() or 0) + 10
        + (#steps > 0 and 8 + det.dirLabel:GetStringHeight() + 6 + det.dir:GetStringHeight() or 0) + 14
    det.selected:SetDecor(self.previewEntry, DETAIL_W - 28, nil, det:GetHeight() - top - 12 - 24 - 2 * 48 - 52, v)
    local y = 0
    local missing = {}
    for i, entry in ipairs(v.items) do
        local r = det.rows[i]
        if not r then
            r = CreateFrame("Button", nil, det.list); r:SetHeight(46)
            r.thumb = T.Thumb(r, 40); r.thumb:SetPoint("LEFT", 3, 0); r.thumb:EnableMouse(false) -- the whole row is the button
            r.name = r:CreateFontString(nil, "OVERLAY", "HousemateBody"); r.name:SetPoint("LEFT", r.thumb, "RIGHT", 8, 0); r.name:SetJustifyH("LEFT")
            r.status = r:CreateFontString(nil, "OVERLAY", "HousemateTag"); r.status:SetPoint("RIGHT", -6, 0); r.status:SetJustifyH("RIGHT")
            r.name:SetPoint("RIGHT", r.status, "LEFT", -8, 0)
            r.hl = r:CreateTexture(nil, "BACKGROUND"); r.hl:SetAllPoints(); T.Solid(r.hl, "soft"); r.hl:Hide()
            r.over = r:CreateTexture(nil, "BACKGROUND"); r.over:SetAllPoints(); T.Solid(r.over, "cardHover"); r.over:Hide()
            r:SetScript("OnClick", function(s) if s.entry then self.previewEntry = s.entry; self:ShowVendor(VendorsView.selected) end end)
            r:SetScript("OnDoubleClick", function(s) if s.entry then ns.Browser.Reveal(s.entry) end end)
            r:SetScript("OnEnter", function(s)
                s.over:SetShown(not s.hl:IsShown()); s.thumb:Edge(true)
                if T.PopupOpen() then return end
                GameTooltip:SetOwner(s, "ANCHOR_LEFT"); GameTooltip:SetText(s.entry and s.entry.info.name or "", 1, 1, 1)
                GameTooltip:AddLine("Click to preview", 0.8, 0.8, 0.8); GameTooltip:Show()
            end)
            r:SetScript("OnLeave", function(s) s.over:Hide(); s.thumb:Edge(); GameTooltip_Hide() end)
            det.rows[i] = r
        end
        r:ClearAllPoints(); r:SetPoint("TOPLEFT", det.list, "TOPLEFT", 0, -y); r:SetPoint("RIGHT", det.list, "RIGHT")
        y = y + 48
        local info = entry.info
        r.entry = entry
        r.name:SetText(T.QualityHex(info.quality) .. (info.name or "") .. "|r")
        local b = VendorsView.StatusAt(v, entry)
        if b ~= "collected" then missing[#missing + 1] = entry.recordID end
        local s2 = T.STATUS[b]
        r.status:SetText(s2 and T.Color(s2.color, s2.label) or "")
        local isSel = self.previewEntry == entry
        r.hl:SetShown(isSel); r.over:Hide()
        r.thumb:SetDecor(entry, b, isSel)
        r:Show()
    end
    det.list:SetHeight(y + 4)
    det.later:Show()
    local unsaved = {}
    for _, id in ipairs(missing) do if not ns.App.later[id] then unsaved[#unsaved + 1] = id end end
    det.later:SetText(#missing == 0 and "All Collected" or #unsaved == 0 and "Saved for Later" or "Save " .. #unsaved .. " from This Vendor")
    det.later:SetTooltip("Save for Later", "Adds all the decor you're missing from this vendor to Saved for Later")
    det.later:SetUsable(#unsaved > 0)
    det.later:SetScript("OnClick", function() ns.App.AddToLater(unsaved) end)
    if to and to.spot then
        det.track:Show()
        det.track:SetScript("OnClick", function() ns.Directions.Track(to.spot, to.name) end)
    else
        det.track:Hide()
    end
end

---------------------------------------------------------------------------
-- Refresh
---------------------------------------------------------------------------
local function clearFilters() show, factions, hoods, endeavors, eventFilter, expPicks = nil, {}, {}, {}, {}, {} end

function VendorsView:Refresh(query)
    self.query = ns.Search.Key(query)
    VendorsView.All() -- puts the picked character's own places first
    if not vendors or self.builtFor ~= ns.App.catalogVersion then
        local key = VendorsView.selected and VendorsView.selected.key -- a new list: find the one you picked again
        build(); self.builtFor = ns.App.catalogVersion
        VendorsView.selected, self.previewEntry = nil, nil
        for _, v in ipairs(vendors) do if v.key == key then VendorsView.selected = v; break end end
    end
    -- another character's faction can put another place first, with its own expansion
    if self.sideFor ~= sortedFor then
        self.sideFor = sortedFor
        for _, v in ipairs(vendors) do v.exp = expansionOfVendor(v) end
    end
    local want
    if VendorsView.pendingKey then
        for _, v in ipairs(vendors) do
            if v.key == VendorsView.pendingKey or v.places[VendorsView.pendingKey] or v.key:find("^" .. VendorsView.pendingKey:gsub("%p", "%%%0")) then want = v; break end
        end
        VendorsView.pendingKey = nil
        if want then VendorsView.selected, self.previewEntry = want, nil end
    end
    local me = UnitFactionGroup("player")
    local q = self.query
    local counts = { collected = 0, canNow = 0, close = 0, cantYet = 0, otherSide = 0, others = 0, all = 0, hood = {}, endeavor = {}, fAlliance = 0, fHorde = 0, fNeutral = 0 }
    local evs, evIndex = {}, {}
    local expN, expDecor, allDecor = {}, {}, { owned = 0, total = 0 }
    local visible = {}
    -- every expansion stays in the list, with 0 when the other filters leave nothing in it
    for _, v in ipairs(vendors) do expN[v.exp], expDecor[v.exp] = 0, expDecor[v.exp] or { owned = 0, total = 0 } end
    for _, v in ipairs(vendors) do
        local fname = sideOf(v)
        local okHood = not next(hoods) or hoods[v.zone] == true
        local eid = ns.Endeavor.ForVendor(v.name, v.zone)
        local both = hood(v) -- the neighborhoods: under Alliance, Horde and Neutral
        local okFaction = not next(factions) or both or factions[fname] == true
        if q ~= "" and not v.find then v.find = ns.Search.Text(v.words) end
        local okSearch = q == "" or v.find:find(q, 1, true) ~= nil
        local req = v.note and ns.Events.Requirement(v.note)
        local labels = req and (req.labels or { req.label }) or {} -- several for a vendor who comes with each holiday
        local okEvent = false
        for _, label in ipairs(labels) do okEvent = okEvent or eventFilter[label] == true end
        -- Endeavors and events are one kind of filter: picks from both add up
        local okTimed = not (next(endeavors) or next(eventFilter)) or (eid and endeavors[eid]) or okEvent
        local okExp = not next(expPicks) or expPicks[v.exp]
        local _, _, status = stats(v)
        local okShow = fits(v, status)
        -- each count follows the other filters
        for _, evLabel in ipairs(labels) do
            local ev = evIndex[evLabel]
            local st = not ev and ns.Events.Status(req.labels and evLabel or v.note, time())
            local on = st and st.on or false
            if not ev then ev = { label = evLabel, n = 0, on = on, ends = st and st.ends, next = st and st.next }; evIndex[evLabel] = ev; evs[#evs + 1] = ev end
            if okFaction and okHood and okSearch and okExp and okShow then ev.n = ev.n + 1 end
        end
        if eid and okFaction and okHood and okSearch and okExp and okShow then counts.endeavor[eid] = (counts.endeavor[eid] or 0) + 1 end
        if okFaction and okSearch and okTimed and okExp and okShow then counts.hood[v.zone] = (counts.hood[v.zone] or 0) + 1 end
        if okHood and okSearch and okTimed and okExp and okShow then
            for _, fa in ipairs(both and { "Alliance", "Horde", "Neutral" } or { fname }) do counts["f" .. fa] = counts["f" .. fa] + 1 end
        end
        if okFaction and okHood and okSearch and okTimed then
            if okExp then
                counts.all = counts.all + 1
                counts[status] = counts[status] + 1
                if status ~= "otherSide" and barred(v) then counts.otherSide = counts.otherSide + 1 end
            end
            if okShow then
                expN[v.exp] = expN[v.exp] + 1
                for _, entry in ipairs(v.items) do T.Tally(expDecor[v.exp], entry); T.Tally(allDecor, entry) end
                if okExp then visible[#visible + 1] = v end
            end
        end
    end
    local selected = false
    for _, v in ipairs(visible) do if v == VendorsView.selected then selected = true; break end end
    if want and not selected then -- opened from another tab: nothing may hide it
        clearFilters()
        ns.Browser.ClearSearch()
        VendorsView.pendingKey = want.key
        return self:Refresh("")
    end
    local exps = { all = allDecor }
    for name, n in pairs(expN) do exps[#exps + 1] = { name = name, n = n, decor = expDecor[name] } end
    table.sort(exps, function(a, b) return T.ExpOrder(a.name) < T.ExpOrder(b.name) or (T.ExpOrder(a.name) == T.ExpOrder(b.name) and a.name < b.name) end)
    table.sort(evs, function(a, b)
        local ao, bo = a.on and 1 or 0, b.on and 1 or 0
        if ao ~= bo then return ao > bo end
        return a.label < b.label
    end)
    self.events = evs
    self:BuildSide(counts, exps)
    -- chips for the picks
    local picks = {}
    if show then picks[#picks + 1] = { text = T.STATUS[show].label, st = show, off = function() show = nil end } end
    for _, fa in ipairs({ "Alliance", "Horde", "Neutral" }) do
        if factions[fa] then picks[#picks + 1] = { text = fa, atlas = T.ATLAS[fa], art = fa == "Neutral" and T.BOTH or nil, off = function() factions[fa] = nil end } end
    end
    for _, z in ipairs(HOODS) do
        if hoods[z] then picks[#picks + 1] = { text = z, atlas = HOOD_ICON, off = function() hoods[z] = nil end } end
    end
    for id in pairs(endeavors) do picks[#picks + 1] = { text = ns.Corrections.endeavorTitle[id], icon = T.EndeavorIcon(id), off = function() endeavors[id] = nil end } end
    for label in pairs(eventFilter) do picks[#picks + 1] = { text = label, icon = T.EventIcon(label), off = function() eventFilter[label] = nil end } end
    for name in pairs(expPicks) do picks[#picks + 1] = { text = name, art = T.ExpArt(name), off = function() expPicks[name] = nil end } end
    T.FilterChips(self.chipBar, picks, clearFilters, function() self:Refresh(self.query) end)
    self.box:ClearAllPoints()
    self.box:SetPoint("TOPLEFT", self.mid, "TOPLEFT", 0, self.chipBar:IsShown() and -(self.chipBar:GetHeight() + 12) or 0)
    self.box:SetPoint("BOTTOMRIGHT", self.mid, "BOTTOMRIGHT")

    -- group: expansion → zone → pairs of cards
    table.sort(visible, function(a, b)
        local ea, eb = T.ExpOrder(a.exp), T.ExpOrder(b.exp)
        if ea ~= eb then return ea < eb end
        if a.exp ~= b.exp then return a.exp < b.exp end
        if a.zone ~= b.zone then return a.zone < b.zone end
        return a.name < b.name
    end)
    local rows, lastExp, lastZone, pair = {}, nil, nil, nil
    local expCount = {}
    for _, v in ipairs(visible) do expCount[v.exp] = (expCount[v.exp] or 0) + 1 end
    for _, v in ipairs(visible) do
        if v.exp ~= lastExp then
            rows[#rows + 1] = { kind = "exp", text = v.exp, count = expCount[v.exp] .. (expCount[v.exp] == 1 and " vendor" or " vendors"), decor = expDecor[v.exp] }
            lastExp, lastZone, pair = v.exp, nil, nil
        end
        if v.zone ~= lastZone then
            if v.zone ~= "" then rows[#rows + 1] = { kind = "zone", text = v.zone } end -- Blizzard lists no zone: no label
            lastZone, pair = v.zone, nil
        end
        if pair and #pair.items < 2 then pair.items[2] = v
        else pair = { kind = "cards", items = { v }, alone = pair == nil, more = 0 }; rows[#rows + 1] = pair end
        pair.more = math.max(pair.more, #v.places - 1)
    end
    -- other filters or search: from the top. Anything else keeps your place.
    local now = self.query .. "|" .. self.chipBar.key
    self.box:SetDataProvider(CreateDataProvider(rows), now == self.listKey and ScrollBoxConstants.RetainScrollPosition or ScrollBoxConstants.DiscardScrollPosition)
    self.listKey = now
    if want then
        pcall(function()
            self.box:ScrollToElementDataByPredicate(function(d)
                for _, v in ipairs(d.items or {}) do if v == want then return true end end
                return false
            end, ScrollBoxConstants.AlignCenter, ScrollBoxConstants.NoScrollInterpolation)
        end)
    end
    -- the details never show a vendor that isn't in the list
    if not selected then VendorsView.selected, self.previewEntry = visible[1], nil end
    self:ShowVendor(VendorsView.selected)
    return #visible
end
