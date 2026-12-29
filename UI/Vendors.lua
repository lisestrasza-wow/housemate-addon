-- Housemate: the Vendors tab. Vendors grouped by expansion, then zone, as
-- cards (faction, owned / total, a strip of their decor, who can buy, progress).
-- One click on a card shows that vendor's decor on the right, with Track.
-- Vendor locations: Housing Decor Guide (MIT); everything else from the game.

local _, ns = ...
local T = ns.Theme
local VendorsView = {}
ns.VendorsView = VendorsView

local SIDE_W, DETAIL_W, CARD_H, GAP, THUMB = 240, 400, 168, 12, 44
local show = nil  -- nil = all, or a status key (same as Catalog)
local factions = {} -- none picked = all (same as Catalog)
local eventFilter = {}
local localExp = {} -- "World Events" and "Other" (not Blizzard expansions) are local to this tab
local openSide = { Expansion = true } -- [section] = true while unfolded; Status (always) and Expansion start open

-- Expansion picks are shared with the Catalog tab (Blizzard's Expansion tags).
local function norm(n) return (n or ""):lower():gsub("^the ", "") end
local function expTagID(name)
    local g = ns.Browser.expansionGroup
    for _, t in pairs(g and g.tags or {}) do if t.tagName and norm(t.tagName) == norm(name) then return t.tagID end end
    return nil
end
local function expPicked()
    local f = ns.Browser.filters.Expansion
    return (f and next(f)) or next(localExp)
end
local function expIsOn(name)
    if name == "Other" or name == "World Events" then return localExp[name] == true end
    local id = expTagID(name)
    return id and ns.Browser.filters.Expansion and ns.Browser.filters.Expansion[id] or false
end
local function expToggle(name)
    if name == "Other" or name == "World Events" then localExp[name] = (not localExp[name]) or nil; return end
    local id = expTagID(name)
    if not id then return end
    ns.Browser.filters.Expansion = ns.Browser.filters.Expansion or {}
    ns.Browser.filters.Expansion[id] = (not ns.Browser.filters.Expansion[id]) or nil
end

---------------------------------------------------------------------------
-- Data: every vendor in the catalog, with its decor
---------------------------------------------------------------------------
local vendors, expOrder
local all, allFor -- the same list, without the expansions

local function expansionOfVendor(v)
    -- holiday vendors (Winter Veil, Brewfest...) belong to no expansion
    local req = v.note and ns.Events.Requirement(v.note)
    if req and req.label and not req.label:find("Timewalking") then return "World Events" end
    local loc = (ns.Vendors and ns.Vendors[v.key]) or v.loc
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

-- Every vendor, read once per catalog. The world map uses it too, also before the window was ever opened.
function VendorsView.All()
    if all and allFor == ns.App.catalogVersion then return all end
    all, allFor = {}, ns.App.catalogVersion
    local byKey = {}
    for _, entry in pairs(ns.Catalog.entries) do
        for _, o in ipairs(entry.fixed.offers or {}) do
            if o.kind == "vendor" and o.name and not o.name:find("World Vendors$") then
                local zones = (o.zones and #o.zones > 0) and o.zones or { "" }
                for _, z in ipairs(zones) do
                    local key = o.name .. "|" .. z
                    local v = byKey[key]
                    if not v then
                        local f = (o.zoneFaction and o.zoneFaction[z]) or o.faction
                        local loc = ns.Directions and ns.Directions.VendorLoc(o.name, z, f ~= "Neutral" and f or nil) or (ns.Vendors and ns.Vendors[key])
                        if not f and loc then f = (loc.f == "A" and "Alliance") or (loc.f == "H" and "Horde") or nil end
                        v = { key = key, name = o.name, zone = z, faction = f, loc = loc, note = (loc and loc.note) or o.availability, items = {}, seen = {} }
                        byKey[key] = v
                        all[#all + 1] = v
                    end
                    if not v.seen[entry.recordID] then v.seen[entry.recordID] = true; v.items[#v.items + 1] = entry end
                end
            end
        end
    end
    for _, v in ipairs(all) do
        table.sort(v.items, function(a, b) return (a.info.name or "") < (b.info.name or "") end)
    end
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

-- Per vendor, for the character picked in the top bar.
-- A vendor's status is its best one: Collected (all), else Can get now, Close,
-- Can't get yet, Others, so each vendor counts once and the counts add up.
local function stats(v)
    local total, ownedN, n = #v.items, 0, { canNow = 0, close = 0, cantYet = 0, others = 0 }
    for _, entry in ipairs(v.items) do
        if ns.Browser.Owned(entry.info) > 0 then ownedN = ownedN + 1
        else
            local b = ns.Browser.Bucket(entry)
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
    det.spot = det:CreateFontString(nil, "OVERLAY", "HousemateBody"); det.spot:SetPoint("TOPLEFT", det.where, "BOTTOMLEFT", 0, -6)
    det.spot:SetJustifyH("LEFT"); det.spot:SetWidth(DETAIL_W - 28 - DET_X - 112); T.TextColor(det.spot, "muted")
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
    scroll:SetScrollChild(det.list)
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
        return CARD_H + GAP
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
    c.where:SetJustifyH("LEFT"); c.where:SetWordWrap(false)
    c.thumbs = {}
    for t = 1, 8 do
        local th = T.Thumb(c, THUMB); th:EnableMouse(false) -- the whole card is the button
        th:SetPoint("TOPLEFT", 12 + (t - 1) * (THUMB + 6), -64)
        c.thumbs[t] = th
    end
    c.pill = T.Pill(c); c.pill:SetPoint("BOTTOMLEFT", 12, 20)
    c.pillSub = c:CreateFontString(nil, "OVERLAY", "HousemateMuted"); c.pillSub:SetJustifyH("LEFT"); c.pillSub:SetWordWrap(false)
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
        c:ClearAllPoints(); c:SetSize(w, CARD_H); c:SetPoint("TOPLEFT", (i - 1) * (w + GAP), 0)
        local total, ownedN, st, stN, n = stats(v)
        local nameX
        if v.faction and T.HasAtlas(T.ATLAS[v.faction] or "") then c.fac:SetAtlas(T.ATLAS[v.faction]); c.fac:Show()
        elseif v.note and ns.Events.Requirement(v.note) and T.HasAtlas(T.ATLAS.clock) then c.fac:SetAtlas(T.ATLAS.clock); c.fac:Show()
        else c.fac:Hide() end
        c.face:SetVendor(v.name, v.zone)
        c.name:ClearAllPoints(); c.name:SetPoint("TOPLEFT", TEXT_X + (c.fac:IsShown() and 20 or 0), -13); c.name:SetPoint("RIGHT", c.owned, "LEFT", -8, 0)
        c.name:SetFontObject("HousemateBold"); c.name:SetText(v.name)
        nameX = TEXT_X + (c.fac:IsShown() and 20 or 0)
        c.where:SetText((v.loc and v.loc.place or v.zone) .. (v.loc and v.loc.x and string.format("  %.1f, %.1f", v.loc.x, v.loc.y) or ""))
        c.owned:SetText(T.CountText(ownedN, total) .. " collected"); c.owned:SetTextColor(T.TextRGB(T.CountColor(ownedN, total)))
        -- a long name first takes the word "collected", then a smaller font
        local function tight() return c.name:GetUnboundedStringWidth() > w - nameX - 20 - c.owned:GetStringWidth() end
        if tight() then c.owned:SetText(T.CountText(ownedN, total)) end
        if tight() then c.name:SetFontObject("HousemateSmall") end
        for t = 1, 8 do
            local th, entry = c.thumbs[t], v.items[t]
            if entry and 12 + t * (THUMB + 6) < w - 6 then
                th:SetDecor(entry, (ns.Browser.Bucket(entry))); th:Show()
            else
                th:Hide()
            end
        end
        local on, est = eventOn(v)
        T.SetPill(c.pill, st, st ~= "collected" and stN or nil)
        local sub = ""
        if v.note then
            local req = ns.Events.Requirement(v.note)
            sub = (req and req.label or v.note) .. (on == false and ", not on now" or (on and est and est.ends and (", until " .. ns.Events.FormatTime(est.ends)) or ""))
        end
        local races = ns.Corrections.vendorRace[v.name]
        if races then sub = ns.RaceNames(races) .. " only" end
        c.pillSub:SetText(sub)
        local last = T.MorePills(c, st, n, w - 24 - (sub ~= "" and c.pillSub:GetUnboundedStringWidth() + 10 or 0))
        c.pillSub:ClearAllPoints(); c.pillSub:SetPoint("LEFT", last, "RIGHT", 8, 0); c.pillSub:SetPoint("RIGHT", c, "BOTTOMRIGHT", -10, 31)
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
    for _, k in ipairs(T.STATUS_ORDER) do
        side:Row({ text = T.STATUS[k].label, count = counts[k], on = show == k, st = k, onClick = status(k) })
    end
    side:Gap()
    if header("Faction") then
        for _, fa in ipairs({ "Alliance", "Horde", "Neutral" }) do
            side:Row({ text = fa, count = counts["f" .. fa] or 0, on = factions[fa] == true, atlas = T.ATLAS[fa], art = fa == "Neutral" and T.BOTH or nil,
                onClick = function() factions[fa] = (not factions[fa]) or nil; refresh() end })
        end
    end
    side:Gap()
    -- only events on now: picking one shows its vendors
    local onNow = {}
    for _, ev in ipairs(self.events or {}) do if ev.on then onNow[#onNow + 1] = ev end end
    if #onNow > 0 and header("Events On Now") then
        for _, ev in ipairs(onNow) do
            side:Row({ text = ev.label, count = ev.n, on = eventFilter[ev.label] == true, icon = T.EventIcon(ev.label),
                sub = ev.ends and ("until " .. ns.Events.FormatTime(ev.ends)) or "on now",
                onClick = function() eventFilter[ev.label] = (not eventFilter[ev.label]) or nil; refresh() end })
        end
        local realm = ns.Events.UseRealmTime()
        local function clock(v) return function() ns.Events.UseRealmTime(v); refresh() end end
        side:Row({ text = "Local Time", art = T.MEDIA .. "clock_local", on = not realm, onClick = clock(false) })
        side:Row({ text = "Realm Time", art = T.MEDIA .. "clock_realm", on = realm, onClick = clock(true) })
    end
    side:Gap()
    if header("Expansion") then
        local function tip(n, d) return n .. (n == 1 and " vendor" or " vendors") .. "\n" .. T.Number(d.owned) .. " of " .. T.Number(d.total) .. " decor collected" end
        local n = 0
        for _, e in ipairs(exps) do n = n + e.n end
        side:Row({ text = "All Expansions", owned = exps.all.owned or 0, total = exps.all.total or 0, tip = "All Expansions", tipBody = tip(n, exps.all), on = not expPicked(), art = T.EXP_ALL,
            onClick = function() localExp = {}; ns.Browser.filters.Expansion = {}; refresh() end })
        for _, e in ipairs(exps) do
            side:Row({ text = e.name, owned = e.decor.owned, total = e.decor.total, tip = e.name, tipBody = tip(e.n, e.decor), art = T.ExpArt(e.name), on = expIsOn(e.name), onClick = function() expToggle(e.name); refresh() end })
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
        det.face:Hide(); det.name:SetText("Pick a vendor"); det.sub:SetText(""); det.where:SetText(""); det.spot:Hide(); det.line:SetPoint("TOPLEFT", det.where, "BOTTOMLEFT", -DET_X, -10)
        det.later:Hide(); det.track:Hide(); det.copyName:Hide(); det.copyWhere:Hide()
        det.dirLabel:Hide(); det.dir:Hide(); det.selected:Hide(); det.label:Hide()
        return
    end
    det.face:SetVendor(v.name, v.zone); det.face:Show()
    det.name:SetText(v.name)
    local sub = { v.exp }
    if v.faction then sub[#sub + 1] = v.faction end
    local class = ns.Corrections.vendorClass[v.name]
    if class then sub[#sub + 1] = ns.ClassName(class) .. " only" end
    local races = ns.Corrections.vendorRace[v.name]
    if races then sub[#sub + 1] = ns.RaceNames(races) .. " only" end
    det.sub:SetText(table.concat(sub, " · "))
    local where = T.ZoneText(v.zone)
    local at = v.loc and v.loc.x and string.format("%.1f, %.1f", v.loc.x, v.loc.y)
    det.spot:SetText(at and ((v.loc.place and ("From " .. v.loc.place .. "  ") or "") .. at) or "")
    det.spot:SetShown(at and true or false)
    det.line:SetPoint("TOPLEFT", at and det.spot or det.where, "BOTTOMLEFT", -DET_X, -10)
    local on, st = eventOn(v)
    if v.note then
        local req = ns.Events.Requirement(v.note)
        local label = (req and req.label) or v.note
        local when = (on and st and st.ends and (T.Color("good", "on now") .. ", until " .. ns.Events.FormatTime(st.ends))) or (on == false and (T.Color("restrict", "not on now") .. (st and st.next and (", next " .. ns.Events.FormatTime(st.next)) or ""))) or ""
        if st and (st.ends or st.next) then when = when .. "  |cff" .. T.muted .. ns.Events.ClockName():lower() .. "|r" end
         where = where .. (where ~= "" and "\n" or "") .. (req and T.Atlas(T.ATLAS.clock, 14) and (T.Atlas(T.ATLAS.clock, 14) .. " ") or "") .. "|cff" .. T.text .. label .. "|r" .. (when ~= "" and ("  " .. when) or "")
    end
    det.where:SetText(where)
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
    local to = ns.Directions and ns.Directions.ForOffer({ kind = "vendor", name = v.name, zones = { v.zone }, faction = v.faction })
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
    local top = 14 + det.name:GetStringHeight() + 4 + det.sub:GetStringHeight() + 7 + det.where:GetStringHeight() + (at and 6 + det.spot:GetStringHeight() or 0) + 10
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
        local b = ns.Browser.Bucket(entry)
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
function VendorsView:Refresh(query)
    self.query = query or ""
    if not vendors or self.builtFor ~= ns.App.catalogVersion then
        build(); self.builtFor = ns.App.catalogVersion
        VendorsView.selected, self.previewEntry = nil, nil
    end
    local me = UnitFactionGroup("player")
    local q = self.query
    local counts = { collected = 0, canNow = 0, close = 0, cantYet = 0, others = 0, all = 0, fAlliance = 0, fHorde = 0, fNeutral = 0 }
    local evs, evIndex = {}, {}
    local expN, expDecor, allDecor = {}, {}, { owned = 0, total = 0 }
    local visible = {}
    for _, v in ipairs(vendors) do
        local fname = v.faction or "Neutral"
        local okFaction = not next(factions) or factions[fname] == true
        local okSearch = q == "" or v.name:lower():find(q, 1, true) or v.zone:lower():find(q, 1, true)
        if not okSearch and q ~= "" then
            for _, entry in ipairs(v.items) do if (entry.info.name or ""):lower():find(q, 1, true) then okSearch = true; break end end
        end
        local on, st = eventOn(v)
        local req = v.note and ns.Events.Requirement(v.note)
        local evLabel = req and req.label
        local okEvent = not next(eventFilter) or (evLabel and eventFilter[evLabel])
        local okExp = not expPicked() or expIsOn(v.exp)
        local _, _, status = stats(v)
        local okShow = T.StatusFits(show, status)
        -- each count follows the other filters
        if evLabel then
            local ev = evIndex[evLabel]
            if not ev then ev = { label = evLabel, n = 0, on = on, ends = st and st.ends, next = st and st.next }; evIndex[evLabel] = ev; evs[#evs + 1] = ev end
            if okFaction and okSearch and okExp and okShow then ev.n = ev.n + 1 end
        end
        if okSearch and okEvent and okExp and okShow then counts["f" .. fname] = (counts["f" .. fname] or 0) + 1 end
        if okFaction and okSearch and okEvent then
            if okExp then
                counts.all = counts.all + 1
                counts[status] = counts[status] + 1
            end
            if okShow then
                expN[v.exp] = (expN[v.exp] or 0) + 1
                expDecor[v.exp] = expDecor[v.exp] or {}
                for _, entry in ipairs(v.items) do T.Tally(expDecor[v.exp], entry); T.Tally(allDecor, entry) end
                if okExp then visible[#visible + 1] = v end
            end
        end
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
    for label in pairs(eventFilter) do picks[#picks + 1] = { text = label, icon = T.EventIcon(label), off = function() eventFilter[label] = nil end } end
    for id in pairs(ns.Browser.filters.Expansion or {}) do
        local nm
        for _, t in pairs(ns.Browser.expansionGroup and ns.Browser.expansionGroup.tags or {}) do if t.tagID == id then nm = t.tagName end end
        picks[#picks + 1] = { text = nm or "", art = T.ExpArt(nm), off = function() ns.Browser.filters.Expansion[id] = nil end }
    end
    for name in pairs(localExp) do picks[#picks + 1] = { text = name, art = T.ExpArt(name), off = function() localExp[name] = nil end } end
    T.FilterChips(self.chipBar, picks, function()
        show = nil; factions = {}; eventFilter = {}; localExp = {}; ns.Browser.filters.Expansion = {}
    end, function() self:Refresh(self.query) end)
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
        else pair = { kind = "cards", items = { v }, alone = pair == nil }; rows[#rows + 1] = pair end
    end
    self.box:SetDataProvider(CreateDataProvider(rows), ScrollBoxConstants.RetainScrollPosition)
    if VendorsView.pendingKey then
        for _, v in ipairs(vendors) do
            if v.key == VendorsView.pendingKey or v.key:find("^" .. VendorsView.pendingKey:gsub("%p", "%%%0")) then VendorsView.selected = v; break end
        end
        VendorsView.pendingKey = nil
        self.previewEntry = nil
    end
    if not VendorsView.selected and visible[1] then VendorsView.selected = visible[1] end
    self:ShowVendor(VendorsView.selected)
    return #visible
end
