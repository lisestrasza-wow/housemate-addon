-- Housemate: the Vendors tab. Vendors grouped by expansion, then zone, as
-- cards (faction, owned / total, a strip of their decor, who can buy, progress).
-- One click on a card shows that vendor's decor on the right, with Track.
-- Vendor locations: Housing Decor Guide (MIT); everything else from the game.

local _, ns = ...
local T = ns.Theme
local VendorsView = {}
ns.VendorsView = VendorsView

local SIDE_W, DETAIL_W, CARD_H, GAP, THUMB = 240, 400, 150, 12, 44
local show = nil  -- nil = all, or a status key (same as Catalog)
local factions = {} -- none picked = all (same as Catalog)
local eventFilter = {}
local localExp = {} -- "World events" and "Other" (not Blizzard expansions) are local to this tab
local collapsedSide = {}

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
    if name == "Other" or name == "World events" then return localExp[name] == true end
    local id = expTagID(name)
    return id and ns.Browser.filters.Expansion and ns.Browser.filters.Expansion[id] or false
end
local function expToggle(name)
    if name == "Other" or name == "World events" then localExp[name] = (not localExp[name]) or nil; return end
    local id = expTagID(name)
    if not id then return end
    ns.Browser.filters.Expansion = ns.Browser.filters.Expansion or {}
    ns.Browser.filters.Expansion[id] = (not ns.Browser.filters.Expansion[id]) or nil
end

---------------------------------------------------------------------------
-- Data: every vendor in the catalog, with its decor
---------------------------------------------------------------------------
local vendors, expOrder

local function expansionOfVendor(v)
    -- holiday vendors (Winter Veil, Brewfest...) belong to no expansion
    local req = v.note and ns.Events.Requirement(v.note)
    if req and req.label and not req.label:find("Timewalking") then return "World events" end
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

local function build()
    vendors = {}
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
                        vendors[#vendors + 1] = v
                    end
                    if not v.seen[entry.recordID] then v.seen[entry.recordID] = true; v.items[#v.items + 1] = entry end
                end
            end
        end
    end
    for _, v in ipairs(vendors) do
        v.exp = expansionOfVendor(v)
        table.sort(v.items, function(a, b) return (a.info.name or "") < (b.info.name or "") end)
    end
    -- expansions in Blizzard's order (Expansion tag order), unknown last
    expOrder = {}
    local g = ns.Browser.expansionGroup
    for _, t in pairs(g and g.tags or {}) do if t.tagName then expOrder[t.tagName] = t.orderIndex or 50 end end
end

-- Per vendor, for the character picked in the top bar (or the warband).
-- A vendor's status is its best one: Collected (all), else Can get now, Close,
-- Can't get yet, Others, so each vendor counts once and the counts add up.
local function stats(v)
    local total, ownedN, n, who = #v.items, 0, { canNow = 0, close = 0, cantYet = 0, others = 0 }, nil
    for _, entry in ipairs(v.items) do
        if ns.Browser.Owned(entry.info) > 0 then ownedN = ownedN + 1
        else
            local b = ns.Browser.Bucket(entry)
            n[b] = (n[b] or 0) + 1
            if b == "canNow" then who = who or ns.App.Answer(entry).who[1] end
        end
    end
    local st = "others"
    if ownedN == total then st = "collected"
    else for _, k in ipairs(T.STATUS_ORDER) do if (n[k] or 0) > 0 then st = k; break end end end
    return total, ownedN, st, n[st] or 0, who
end

local function eventOn(v)
    if not v.note then return nil end
    local st = ns.Events.Status(v.note, time())
    if not st then return nil end
    return st.on and true or false, st
end

---------------------------------------------------------------------------
-- View
---------------------------------------------------------------------------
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
    self.side = side
    self.sideRows = {}
    local line = f:CreateTexture(nil, "ARTWORK"); line:SetColorTexture(T.line[1], T.line[2], T.line[3], 1); line:SetWidth(1)
    line:SetPoint("TOPLEFT", SIDE_W, 0); line:SetPoint("BOTTOMLEFT", SIDE_W, 1)

    -- right: the selected vendor
    local det = CreateFrame("Frame", nil, f)
    T.Flat(det, T.panel, T.line, 12)
    det:SetPoint("TOPRIGHT", -10, -10); det:SetPoint("BOTTOMRIGHT", -10, 12); det:SetWidth(DETAIL_W)
    self.det = det
    det.name = det:CreateFontString(nil, "OVERLAY", "HousemateLarge"); det.name:SetPoint("TOPLEFT", 14, -14); det.name:SetTextColor(1, 1, 1)
    det.sub = det:CreateFontString(nil, "OVERLAY", "HousemateSmall"); det.sub:SetPoint("TOPLEFT", det.name, "BOTTOMLEFT", 0, -4); det.sub:SetTextColor(T.RGB(T.muted))
    det.where = det:CreateFontString(nil, "OVERLAY", "HousemateBody"); det.where:SetPoint("TOPLEFT", det.sub, "BOTTOMLEFT", 0, -10)
    det.where:SetJustifyH("LEFT"); det.where:SetWidth(DETAIL_W - 90)
    det.copyName = T.CopyButton(det); det.copyName:SetPoint("TOPRIGHT", -14, -16)
    det.copyWhere = T.CopyButton(det); det.copyWhere:SetPoint("TOPRIGHT", det.copyName, "BOTTOMRIGHT", 0, -32)
    det.line = T.Divider(det); det.line:SetPoint("TOPLEFT", det.where, "BOTTOMLEFT", 0, -18); det.line:SetPoint("RIGHT", det, "RIGHT", -14, 0)
    det.dirLabel = det:CreateFontString(nil, "OVERLAY", "HousemateTag"); det.dirLabel:SetPoint("TOPLEFT", det.line, "BOTTOMLEFT", 0, -8)
    det.dirLabel:SetTextColor(T.RGB(T.label))
    det.dir = det:CreateFontString(nil, "OVERLAY", "HousemateBody"); det.dir:SetPoint("TOPLEFT", det.dirLabel, "BOTTOMLEFT", 0, -6)
    det.dir:SetWidth(DETAIL_W - 28); det.dir:SetJustifyH("LEFT"); det.dir:SetSpacing(4)
    det.preview = ns.ItemPanel.NewPreview(det, 190)
    det.preview:SetPoint("LEFT", det, "LEFT", 14, 0); det.preview:SetPoint("RIGHT", det, "RIGHT", -14, 0)
    det.view = T.Button(det, "View in Catalog", 128, true) -- the main action, under the picture
    det.view:SetPoint("TOPLEFT", det.preview, "BOTTOMLEFT", 0, -8); det.view:SetPoint("TOPRIGHT", det.preview, "BOTTOMRIGHT", 0, -8)
    det.view:SetScript("OnClick", function() if self.previewEntry then ns.Browser.Reveal(self.previewEntry) end end)
    det.label = det:CreateFontString(nil, "OVERLAY", "HousemateTag"); det.label:SetPoint("TOPLEFT", det.view, "BOTTOMLEFT", 0, -12)
    det.label:SetText("DECOR SOLD HERE"); det.label:SetTextColor(T.RGB(T.label))
    local scroll = CreateFrame("ScrollFrame", nil, det, "ScrollFrameTemplate")
    scroll:SetPoint("TOPLEFT", det.label, "BOTTOMLEFT", 0, -6)
    scroll:SetPoint("BOTTOMRIGHT", -26, 52)
    det.list = CreateFrame("Frame", nil, scroll); det.list:SetSize(DETAIL_W - 50, 10)
    scroll:SetScrollChild(det.list)
    det.rows = {}
    det.wish = T.Button(det, "Add missing to wishlist", 190); det.wish:SetPoint("BOTTOMLEFT", 14, 14)
    det.track = T.Button(det, "Pin vendor", 120); det.track:SetPoint("LEFT", det.wish, "RIGHT", 8, 0)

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
        if d.kind == "exp" then return 34 elseif d.kind == "zone" then return 24 end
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
local function card(row, i)
    row.cards = row.cards or {}
    local c = row.cards[i]
    if c then return c end
    c = CreateFrame("Button", nil, row)
    T.Flat(c, T.raised, { 0.24, 0.27, 0.32, 1 }, 8)
    c.fac = c:CreateTexture(nil, "OVERLAY"); c.fac:SetSize(16, 16); c.fac:SetPoint("TOPLEFT", 10, -10)
    c.name = c:CreateFontString(nil, "OVERLAY", "HousemateBold"); c.name:SetPoint("LEFT", c.fac, "RIGHT", 6, 0); c.name:SetTextColor(1, 1, 1)
    c.owned = c:CreateFontString(nil, "OVERLAY", "HousemateMuted"); c.owned:SetPoint("TOPRIGHT", -10, -12)
    c.thumbs = {}
    for t = 1, 8 do
        local th = c:CreateTexture(nil, "ARTWORK"); th:SetSize(THUMB, THUMB)
        th:SetPoint("TOPLEFT", 12 + (t - 1) * (THUMB + 6), -40)
        local ck = c:CreateTexture(nil, "OVERLAY"); ck:SetSize(16, 16); ck:SetPoint("TOPRIGHT", th, "TOPRIGHT", 5, 5)
        c.thumbs[t] = { tex = th, check = ck }
    end
    c.pill = T.Pill(c); c.pill:SetPoint("BOTTOMLEFT", 12, 20)
    c.pillSub = c:CreateFontString(nil, "OVERLAY", "HousemateMuted"); c.pillSub:SetPoint("LEFT", c.pill, "RIGHT", 8, 0)
    c.pillSub:SetPoint("RIGHT", c, "RIGHT", -10, 0); c.pillSub:SetJustifyH("LEFT"); c.pillSub:SetWordWrap(false)
    c.bar = T.Bar(c, 4); c.bar:SetPoint("BOTTOMLEFT", 10, 8); c.bar:SetPoint("BOTTOMRIGHT", -10, 8)
    c:SetScript("OnEnter", function(s)
        if not (s.v and VendorsView.selected == s.v) then s:SetBackdropBorderColor(T.hover[1], T.hover[2], T.hover[3], 1) end
    end)
    c:SetScript("OnLeave", function(s)
        local sel = s.v and VendorsView.selected == s.v
        local col = sel and T.accentRGB or T.line
        s:SetBackdropBorderColor(col[1], col[2], col[3], 1)
    end)
    row.cards[i] = c
    return c
end


function VendorsView:InitRow(row, d)
    if not row.label then
        row.label = row:CreateFontString(nil, "OVERLAY", "HousemateBold")
        row.count = row:CreateFontString(nil, "OVERLAY", "HousemateMuted")
        row.line = T.Divider(row)
    end
    row.label:Hide(); row.count:Hide(); row.line:Hide()
    if row.logo then row.logo:Hide() end -- rows are reused: a header can become a row of cards
    for _, c in ipairs(row.cards or {}) do c:Hide() end
    if d.kind == "exp" then
        row.logo = row.logo or row:CreateTexture(nil, "ARTWORK")
        local logo = T.ExpLogo(d.text)
        local x = 2
        if logo then
            row.logo:SetTexture(logo); row.logo:SetSize(64, 32); row.logo:ClearAllPoints(); row.logo:SetPoint("BOTTOMLEFT", 0, 2); row.logo:Show(); x = 70
        else row.logo:Hide() end
        row.label:SetFontObject("HousemateBold"); row.label:ClearAllPoints(); row.label:SetPoint("BOTTOMLEFT", x, 8)
        row.label:SetText(d.text:upper()); row.label:SetTextColor(1, 1, 1); row.label:Show()
        row.count:ClearAllPoints(); row.count:SetPoint("BOTTOMRIGHT", -4, 9); row.count:SetText(d.count); row.count:Show()
        row.line:ClearAllPoints(); row.line:SetPoint("BOTTOMLEFT", 0, 2); row.line:SetPoint("BOTTOMRIGHT", 0, 2); row.line:Show()
        return
    end
    if d.kind == "zone" then
        row.label:SetFontObject("HousemateBody"); row.label:ClearAllPoints(); row.label:SetPoint("BOTTOMLEFT", 2, 4)
        row.label:SetText(d.text); row.label:SetTextColor(0.84, 0.83, 0.80); row.label:Show()
        return
    end
    local w = (self.mid:GetWidth() - GAP) / 2
    for i, v in ipairs(d.items) do
        local c = card(row, i)
        c.v = v
        c:ClearAllPoints(); c:SetSize(w, CARD_H); c:SetPoint("TOPLEFT", (i - 1) * (w + GAP), 0)
        local total, ownedN, st, stN, who = stats(v)
        if v.faction and T.HasAtlas(T.ATLAS[v.faction] or "") then c.fac:SetAtlas(T.ATLAS[v.faction]); c.fac:Show()
        elseif v.note and ns.Events.Requirement(v.note) and T.HasAtlas(T.ATLAS.clock) then c.fac:SetAtlas(T.ATLAS.clock); c.fac:Show()
        else T.SetSourceIcon(c.fac, "vendor") end
        c.name:SetText(v.name)
        c.owned:SetText(T.Number(ownedN) .. " / " .. T.Number(total) .. " collected")
        for t = 1, 8 do
            local th, entry = c.thumbs[t], v.items[t]
            if entry and 12 + t * (THUMB + 6) < w - 6 then
                local info = entry.info
                if info.iconTexture then th.tex:SetTexture(info.iconTexture) elseif info.iconAtlas then th.tex:SetAtlas(info.iconAtlas) end
                th.tex:Show()
                if ns.Browser.Owned(info) > 0 then T.SetIcon(th.check, T.ATLAS.owned, 0.18, 0.62, 0.39); th.check:Show() else th.check:Hide() end
            else
                th.tex:Hide(); th.check:Hide()
            end
        end
        local on, est = eventOn(v)
        T.SetPill(c.pill, st, st ~= "collected" and stN or nil)
        local sub = ""
        if st == "canNow" and who then sub = who end
        if v.note then
            local req = ns.Events.Requirement(v.note)
            sub = (req and req.label or v.note) .. (on == false and ", not on now" or (on and est and est.ends and (", until " .. ns.Events.FormatTime(est.ends)) or ""))
        end
        local races = ns.Corrections.vendorRace[v.name]
        if races then sub = ns.RaceNames(races) .. " only" end
        c.pillSub:SetText(sub)
        local pr = total > 0 and ownedN / total or 0
        c.bar:SetProgress(pr)
        local sel = VendorsView.selected == v
        local col = sel and T.accentRGB or T.line
        c:SetBackdropBorderColor(col[1], col[2], col[3], 1)
        c:SetScript("OnClick", function() VendorsView.selected = v; self:Refresh(self.query) end)
        c:Show()
    end
end

---------------------------------------------------------------------------
-- Filters (left)
---------------------------------------------------------------------------
function VendorsView:Row(i)
    local r = self.sideRows[i]
    if not r then
        r = CreateFrame("Button", nil, self.side)
        r:SetHeight(28)
        r.bg = r:CreateTexture(nil, "BACKGROUND"); r.bg:SetAllPoints(); r.bg:SetColorTexture(0.13, 0.15, 0.18, 1)
        r.bar = r:CreateTexture(nil, "ARTWORK"); r.bar:SetPoint("TOPLEFT"); r.bar:SetPoint("BOTTOMLEFT"); r.bar:SetWidth(2)
        r.bar:SetColorTexture(T.accentRGB[1], T.accentRGB[2], T.accentRGB[3], 1)
        r.dot = r:CreateTexture(nil, "OVERLAY"); r.dot:SetSize(8, 8); r.dot:SetPoint("LEFT", 6, 0)
        r.label = r:CreateFontString(nil, "OVERLAY", "HousemateBody"); r.label:SetJustifyH("LEFT")
        r.count = r:CreateFontString(nil, "OVERLAY", "HousemateMuted"); r.count:SetPoint("RIGHT", -6, 0)
        r.line = T.Divider(r); r.line:SetPoint("BOTTOMLEFT", 0, 1); r.line:SetPoint("BOTTOMRIGHT", 0, 1)
        self.sideRows[i] = r
    end
    r:Show()
    return r
end

function VendorsView:BuildSide(counts, exps)
    for _, r in ipairs(self.sideRows) do r:Hide() end
    local i, y = 0, 4
    local function row(text, count, on, dot, header, onClick)
        i = i + 1
        local r = self:Row(i)
        r:ClearAllPoints(); r:SetPoint("TOPLEFT", self.side, "TOPLEFT", 0, -y); r:SetPoint("RIGHT", self.side, "RIGHT")
        r:SetHeight(28); if r.sub then r.sub:Hide() end; r.dot:SetSize(8, 8)
        y = y + 28
        r.line:SetShown(header == true)
        if on then r.bg:Show(); r.bar:Show() else r.bg:Hide(); r.bar:Hide() end
        r.label:ClearAllPoints()
        if type(dot) == "string" and T.SetStatusIcon(r.dot, dot) then r.dot:SetSize(15, 15); r.label:SetPoint("LEFT", 26, 0)
        elseif type(dot) == "table" then r.dot:SetColorTexture(dot[1], dot[2], dot[3], 1); r.dot:Show(); r.label:SetPoint("LEFT", 20, 0)
        else r.dot:Hide(); r.label:SetPoint("LEFT", 6, 0) end
        r.label:SetPoint("RIGHT", -40, 0)
        if header then
            r.label:SetFontObject("HousemateTag"); r.label:SetText(text:upper()); r.label:SetTextColor(T.RGB(T.label))
            if text == "Status" then r.count:SetText(""); r:SetScript("OnClick", nil); collapsedSide[text] = nil -- always open, like Catalog
            else
                r.count:SetText(collapsedSide[text] and "+" or "–")
                r:SetScript("OnClick", function() collapsedSide[text] = not collapsedSide[text]; self:Refresh(self.query) end)
            end
            return not collapsedSide[text]
        else r.label:SetFontObject("HousemateBody"); r.label:SetText(text); r.label:SetTextColor(T.RGB(on and "FFFFFF" or "D6D3CC"))
        end
        r.count:SetText(count and T.Number(count) or "")
        r:SetScript("OnClick", onClick)
    end
    local function gapY(h) y = y + (h or 10) end
    row("Status", nil, false, nil, true)
    row("All vendors", counts.all, show == nil, nil, false, function() show = nil; self:Refresh(self.query) end)
    row("Collected", counts.collected, show == "collected", "collected", false, function() show = "collected"; self:Refresh(self.query) end)
    do
        local r = self.sideRows[i]
        r.line:Show()
    end
    gapY(4)
    for _, k in ipairs(T.STATUS_ORDER) do
        local s2 = T.STATUS[k]
        row(s2.label, counts[k], show == k, k, false, function() show = k; self:Refresh(self.query) end)
    end
    gapY()
    local open = row("Faction", nil, false, nil, true)
    for _, fa in ipairs(open and { "Alliance", "Horde", "Neutral" } or {}) do
        row(fa, counts["f" .. fa] or 0, factions[fa] == true, nil, false, function() factions[fa] = (not factions[fa]) or nil; self:Refresh(self.query) end)
        local r = self.sideRows[i]
        if fa ~= "Neutral" and T.HasAtlas(T.ATLAS[fa] or "") then r.dot:SetAtlas(T.ATLAS[fa]); r.dot:SetVertexColor(1, 1, 1); r.dot:SetSize(16, 16); r.dot:Show(); r.label:ClearAllPoints(); r.label:SetPoint("LEFT", 26, 0); r.label:SetPoint("RIGHT", -40, 0) end
    end
    gapY()
    -- only events on now: picking one shows its vendors
    local onNow = {}
    for _, ev in ipairs(self.events or {}) do if ev.on then onNow[#onNow + 1] = ev end end
    open = #onNow > 0 and row("Events on now", nil, false, nil, true)
    for _, ev in ipairs(open and onNow or {}) do
        local when = ev.ends and ("until " .. ns.Events.FormatTime(ev.ends)) or "on now"
        row(ev.label, ev.n, eventFilter[ev.label] == true, { T.RGB(ev.on and "good" or "B9AEF5") }, false, function()
            eventFilter[ev.label] = (not eventFilter[ev.label]) or nil; self:Refresh(self.query) end)
        local r = self.sideRows[i]
        r.label:SetWordWrap(false)
        r.sub = r.sub or r:CreateFontString(nil, "OVERLAY", "HousemateMuted")
        r.sub:ClearAllPoints(); r.sub:SetPoint("TOPLEFT", r.label, "BOTTOMLEFT", 0, -1); r.sub:SetText(when); r.sub:Show()
        r:SetHeight(38); y = y + 16
    end
    if open then
        local realm = ns.Events.UseRealmTime()
        local function pick(v) return function() ns.Events.UseRealmTime(v); self:Refresh(self.query) end end
        row("Local time", nil, not realm, nil, false, pick(false))
        row("Realm time", nil, realm, nil, false, pick(true))
    end
    gapY()
    open = row("Expansion", nil, false, nil, true)
    for _, e in ipairs(open and exps or {}) do
        -- each expansion keeps its own color
        row(e.name, e.n, expIsOn(e.name), nil, false, function() expToggle(e.name); self:Refresh(self.query) end)
    end
    self.side:SetHeight(y + 10)
end

---------------------------------------------------------------------------
-- Details (right)
---------------------------------------------------------------------------
function VendorsView:ShowVendor(v)
    local det = self.det
    for _, r in ipairs(det.rows) do r:Hide() end
    if not v then
        det.name:SetText("Pick a vendor"); det.sub:SetText(""); det.where:SetText("")
        det.wish:Hide(); det.track:Hide(); det.copyName:Hide(); det.copyWhere:Hide()
        det.dirLabel:Hide(); det.dir:Hide(); det.preview:ShowItem(nil); det.preview:Hide(); det.view:Hide(); det.label:Hide()
        return
    end
    det.name:SetText(v.name)
    local sub = { v.exp }
    if v.faction then sub[#sub + 1] = v.faction end
    local class = ns.Corrections.vendorClass[v.name]
    if class then sub[#sub + 1] = ns.ClassName(class) .. " only" end
    local races = ns.Corrections.vendorRace[v.name]
    if races then sub[#sub + 1] = ns.RaceNames(races) .. " only" end
    det.sub:SetText(table.concat(sub, " · "))
    local where = v.zone ~= "" and v.zone or ""
    if v.loc and v.loc.place then where = where .. string.format("  |cff%sfrom %s %.1f, %.1f|r", T.muted, v.loc.place, v.loc.x, v.loc.y)
    elseif v.loc and v.loc.x then where = where .. string.format("  |cff%s%.1f, %.1f|r", T.muted, v.loc.x, v.loc.y) end
    local on, st = eventOn(v)
    if v.note then
        local req = ns.Events.Requirement(v.note)
        local label = (req and req.label) or v.note
        local when = (on and st and st.ends and (T.Color("good", "on now") .. ", until " .. ns.Events.FormatTime(st.ends))) or (on == false and (T.Color("restrict", "not on now") .. (st and st.next and (", next " .. ns.Events.FormatTime(st.next)) or ""))) or ""
        if st and (st.ends or st.next) then when = when .. "  |cff" .. T.muted .. ns.Events.ClockName():lower() .. "|r" end
         where = where .. "\n" .. (req and T.Atlas(T.ATLAS.clock, 14) and (T.Atlas(T.ATLAS.clock, 14) .. " ") or "") .. "|cffffffff" .. label .. "|r" .. (when ~= "" and ("  " .. when) or "")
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
    det.preview:ShowItem(self.previewEntry and self.previewEntry.info)
    det.preview:Show(); det.view:SetShown(self.previewEntry ~= nil); det.label:Show()
    -- directions for the character you're playing (same steps as Catalog)
    local to = ns.Directions and ns.Directions.ForOffer({ kind = "vendor", name = v.name, zones = { v.zone }, faction = v.faction })
    local steps = to and to.steps or {}
    if #steps > 0 then
        det.dirLabel:SetText("DIRECTIONS · " .. (to.faction or UnitName("player") or ""))
        det.dir:SetText(table.concat(ns.Directions.Lines(steps), "\n"))
        det.dirLabel:Show(); det.dir:Show()
        det.preview:SetPoint("TOP", det.dir, "BOTTOM", 0, -14)
    else
        det.dirLabel:Hide(); det.dir:Hide()
        det.preview:SetPoint("TOP", det.line, "BOTTOM", 0, -12)
    end
    local y = 0
    local missing = {}
    for i, entry in ipairs(v.items) do
        local r = det.rows[i]
        if not r then
            r = CreateFrame("Button", nil, det.list); r:SetHeight(44)
            r.icon = r:CreateTexture(nil, "ARTWORK"); r.icon:SetSize(40, 40); r.icon:SetPoint("LEFT", 0, 0)
            r.name = r:CreateFontString(nil, "OVERLAY", "HousemateBody"); r.name:SetPoint("LEFT", r.icon, "RIGHT", 8, 0); r.name:SetJustifyH("LEFT")
            r.status = r:CreateFontString(nil, "OVERLAY", "HousemateTag"); r.status:SetPoint("RIGHT", -4, 0); r.status:SetJustifyH("RIGHT")
            r.name:SetPoint("RIGHT", r.status, "LEFT", -8, 0)
            r.hl = r:CreateTexture(nil, "BACKGROUND"); r.hl:SetAllPoints(); r.hl:SetColorTexture(0.114, 0.094, 0.220, 1); r.hl:Hide()
            r.sel = r:CreateTexture(nil, "ARTWORK"); r.sel:SetPoint("TOPLEFT"); r.sel:SetPoint("BOTTOMLEFT"); r.sel:SetWidth(2)
            r.sel:SetColorTexture(T.accentRGB[1], T.accentRGB[2], T.accentRGB[3], 1); r.sel:Hide()
            r:SetScript("OnClick", function(s) if s.entry then self.previewEntry = s.entry; self:ShowVendor(VendorsView.selected) end end)
            r:SetScript("OnDoubleClick", function(s) if s.entry then ns.Browser.Reveal(s.entry) end end)
            r:SetScript("OnEnter", function(s)
                if T.PopupOpen() then return end
                GameTooltip:SetOwner(s, "ANCHOR_LEFT"); GameTooltip:SetText(s.entry and s.entry.info.name or "", 1, 1, 1)
                GameTooltip:AddLine("Click to preview", 0.8, 0.8, 0.8); GameTooltip:Show()
            end)
            r:SetScript("OnLeave", GameTooltip_Hide)
            det.rows[i] = r
        end
        r:ClearAllPoints(); r:SetPoint("TOPLEFT", det.list, "TOPLEFT", 0, -y); r:SetPoint("RIGHT", det.list, "RIGHT")
        y = y + 46
        local info = entry.info
        r.entry = entry
        if info.iconTexture then r.icon:SetTexture(info.iconTexture) elseif info.iconAtlas then r.icon:SetAtlas(info.iconAtlas) end
        local q = info.quality and ITEM_QUALITY_COLORS and ITEM_QUALITY_COLORS[info.quality]
        r.name:SetText((q and q.hex or "") .. (info.name or "") .. "|r")
        local b = ns.Browser.Bucket(entry)
        if b ~= "collected" then missing[#missing + 1] = entry.recordID end
        local s2 = T.STATUS[b]
        r.status:SetText(s2 and T.Color(s2.color, s2.label) or "")
        local isSel = self.previewEntry == entry
        r.hl:SetShown(isSel); r.sel:SetShown(isSel)
        r:Show()
    end
    det.list:SetHeight(y + 4)
    det.wish:Show()
    det.wish:SetLabel(#missing > 0 and ("Add " .. #missing .. " missing to wishlist") or "All collected")
    det.wish:SetScript("OnClick", function()
        ns.App.AddToWishlist(missing)
        det.wish:SetLabel("Added to wishlist")
    end)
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
    local expN = {}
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
        if evLabel then
            local ev = evIndex[evLabel]
            if not ev then ev = { label = evLabel, n = 0, on = on, ends = st and st.ends, next = st and st.next }; evIndex[evLabel] = ev; evs[#evs + 1] = ev end
            ev.n = ev.n + 1
        end
        local okEvent = not next(eventFilter) or (evLabel and eventFilter[evLabel])
        local _, _, st = stats(v)
        -- each count follows the other filters
        if okSearch and okEvent and (show == nil or show == st) then counts["f" .. fname] = (counts["f" .. fname] or 0) + 1 end
        if okFaction and okSearch and okEvent then
            counts.all = counts.all + 1
            counts[st] = counts[st] + 1
            local okShow = show == nil or show == st
            if okShow then
                expN[v.exp] = (expN[v.exp] or 0) + 1
                if not expPicked() or expIsOn(v.exp) then visible[#visible + 1] = v end
            end
        end
    end
    local exps = {}
    for name, n in pairs(expN) do exps[#exps + 1] = { name = name, n = n } end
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
        if factions[fa] then picks[#picks + 1] = { text = fa, atlas = T.ATLAS[fa], off = function() factions[fa] = nil end } end
    end
    for label in pairs(eventFilter) do picks[#picks + 1] = { text = label, off = function() eventFilter[label] = nil end } end
    for id in pairs(ns.Browser.filters.Expansion or {}) do
        local nm
        for _, t in pairs(ns.Browser.expansionGroup and ns.Browser.expansionGroup.tags or {}) do if t.tagID == id then nm = t.tagName end end
        picks[#picks + 1] = { text = nm or "", off = function() ns.Browser.filters.Expansion[id] = nil end }
    end
    for name in pairs(localExp) do picks[#picks + 1] = { text = name, off = function() localExp[name] = nil end } end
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
            rows[#rows + 1] = { kind = "exp", text = v.exp, count = expCount[v.exp] .. (expCount[v.exp] == 1 and " vendor" or " vendors") }
            lastExp, lastZone, pair = v.exp, nil, nil
        end
        if v.zone ~= lastZone then
            if v.zone ~= "" then rows[#rows + 1] = { kind = "zone", text = v.zone } end -- Blizzard lists no zone: no label
            lastZone, pair = v.zone, nil
        end
        if pair and #pair.items < 2 then pair.items[2] = v
        else pair = { kind = "cards", items = { v } }; rows[#rows + 1] = pair end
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
