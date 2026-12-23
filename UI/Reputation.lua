-- Housemate: the Reputation tab. Only the reputations and renowns that unlock
-- decor (read from Blizzard's catalog), grouped by expansion, as cards. Same
-- layout as Catalog and Vendors: filters left, cards middle, details right.
-- Standings come from the game: live for the character you're playing, saved
-- for alts. Warband-wide ones (Blizzard says so per faction) get one bar.

local _, ns = ...
local T = ns.Theme
local RepView = {}
ns.RepView = RepView

local SIDE_W, DETAIL_W, CARD_H, GAP, THUMB = 240, 400, 124, 12, 40
local show = nil                                    -- nil = all, or a status key
local types, factions = {}, {} -- none picked = all (same as Catalog)
local collapsedSide = {}

---------------------------------------------------------------------------
-- Data: every decor-gating faction, with its decor by level
---------------------------------------------------------------------------
local reps
local PARAGON = 9 -- one past Exalted (8)

local function levelOf(r)
    return r.level, r.kind == "renown" or r.isRenown == true
end

local function build()
    reps = {}
    local byKey = {}
    local other = UnitFactionGroup("player") == "Horde" and "Alliance" or "Horde"
    for _, entry in pairs(ns.Catalog.entries) do
        local gated = false -- most decor needs no reputation: don't work it out for those
        for _, o in ipairs(entry.fixed.offers or {}) do if o.reputation or o.renown then gated = true; break end end
        local res = gated and ns.App.Result(entry)
        for _, e in ipairs(res and res.offers or {}) do
            for _, r in ipairs(e.requirements or {}) do
                if (r.kind == "reputation" or r.kind == "renown") and r.text then
                    local lvl, isRenown = levelOf(r)
                    if lvl then
                        -- "Highmountain Tauren (Paragon)": the same reputation, one step past Exalted
                        local paragon = r.text:find("(Paragon)", 1, true) ~= nil
                        if paragon then lvl = PARAGON end
                        local key = r.factionID or r.majorID and ("m" .. r.majorID) or r.text
                        local g = byKey[key]
                        if not g then
                            g = { key = key, name = r.text, renown = isRenown, factionID = r.factionID, majorID = r.majorID, items = {}, seen = {}, factionSide = {} }
                            byKey[key] = g
                            reps[#reps + 1] = g
                        end
                        if not paragon then g.name = r.text end
                        g.factionID = g.factionID or r.factionID
                        g.majorID = g.majorID or r.majorID
                        if not g.seen[entry.recordID] then
                            local vkey
                            if e.offer.kind == "vendor" and e.offer.name then
                                vkey = e.offer.name .. "|" .. ((e.offer.zones and e.offer.zones[1]) or "")
                            end
                            local it = { entry = entry, level = lvl, levelText = paragon and "Paragon" or r.standingText or r.text, vendorKey = vkey, offer = e.offer }
                            g.items[#g.items + 1], g.seen[entry.recordID] = it, it
                            g.factionSide[e.offer.faction or "Neutral"] = true
                        elseif g.seen[entry.recordID].offer.faction == other and e.offer.faction ~= other and e.offer.name then
                            -- sold by both factions: show your own faction's vendor
                            local it = g.seen[entry.recordID]
                            it.offer, it.vendorKey = e.offer, e.offer.name .. "|" .. ((e.offer.zones and e.offer.zones[1]) or "")
                            g.factionSide[e.offer.faction or "Neutral"] = true
                        elseif e.offer.faction then g.factionSide[e.offer.faction] = true
                        end
                    end
                end
            end
        end
    end
    for _, g in ipairs(reps) do
        table.sort(g.items, function(a, b) if a.level ~= b.level then return a.level < b.level end return (a.entry.info.name or "") < (b.entry.info.name or "") end)
        -- one faction only when every offer is that faction's
        local n, only = 0, nil
        for f in pairs(g.factionSide) do n = n + 1; only = f end
        g.side = (n == 1 and only ~= "Neutral") and only or "Neutral"
        -- expansion: the one most of its decor is tagged with (Blizzard's tags)
        local count, best, bestN = {}, nil, 0
        for _, it in ipairs(g.items) do
            local x = ns.Browser.ExpansionName(it.entry)
            if x then count[x] = (count[x] or 0) + 1; if count[x] > bestN then best, bestN = x, count[x] end end
        end
        if not best then
            for _, it in ipairs(g.items) do
                local loc = it.vendorKey and ns.Vendors and ns.Vendors[it.vendorKey]
                if loc and loc.exp and loc.exp ~= "" then best = loc.exp; break end
            end
        end
        best = best or ns.Corrections.factionExpansion[g.factionID or 0]
        g.exp = best and (T.ExpKey(best) or best) or "Other"
        -- warband-wide, as Blizzard reports it
        local fid = g.factionID
        if not fid and g.majorID and C_MajorFactions and C_MajorFactions.GetMajorFactionData then
            local ok, d = pcall(C_MajorFactions.GetMajorFactionData, g.majorID)
            if ok and d then fid = d.factionID end
        end
        local okW, wide = pcall(function() return fid and C_Reputation.IsAccountWideReputation(fid) end)
        g.warband = okW and wide == true
        g.charSpecific = not g.renown and ns.Evaluator.CharacterSpecific(ns.Live.api, fid)
    end
end

-- Standing for one character: have (level), frac (0..1 inside it, live only), text.
local function standingFor(g, c)
    local have, frac
    if g.renown then
        have = c.snap.renown and g.majorID and c.snap.renown(g.majorID)
        if c.isMe and g.majorID and C_MajorFactions and C_MajorFactions.GetMajorFactionData then
            local ok, d = pcall(C_MajorFactions.GetMajorFactionData, g.majorID)
            if ok and d and d.renownLevelThreshold and d.renownLevelThreshold > 0 then
                have = d.renownLevel or have
                frac = (d.renownReputationEarned or 0) / d.renownLevelThreshold
            end
        end
    else
        have = c.snap.reaction and g.factionID and c.snap.reaction(g.factionID)
        if g.factionID and ns.Corrections.friendship[g.factionID] then
            -- a friendship: how far into the current rank, from Blizzard's own numbers
            local ok, d = pcall(function() return (c.isMe or g.warband) and C_GossipInfo.GetFriendshipReputation(g.factionID) end)
            if ok and d and d.standing and d.nextThreshold and d.nextThreshold > (d.reactionThreshold or 0) then
                frac = math.max(0, math.min((d.standing - (d.reactionThreshold or 0)) / (d.nextThreshold - (d.reactionThreshold or 0)), 1))
            end
        elseif (c.isMe or g.warband) and g.factionID and C_Reputation and C_Reputation.GetFactionDataByID then
            local ok, d = pcall(C_Reputation.GetFactionDataByID, g.factionID)
            if ok and d and d.reaction then
                have = d.reaction
                local span = (d.nextReactionThreshold or 0) - (d.currentReactionThreshold or 0)
                if span > 0 then frac = ((d.currentStanding or 0) - d.currentReactionThreshold) / span; frac = math.max(0, math.min(frac, 1)) end
                g.liveAt = d.currentStanding
                g.liveCur, g.liveMax = (d.currentStanding or 0) - (d.currentReactionThreshold or 0), span
            end
        end
    end
    return have, frac
end

local function levelText(g, lvl)
    if not lvl then return "" end
    if g.renown then
        for _, it in ipairs(g.items) do if it.level == lvl then return it.levelText end end
        -- Blizzard calls some of these ranks ("Ritual Sites Rank 3")
        return ((g.items[1] and g.items[1].levelText or ""):match("^(%a+) %d") or "Renown") .. " " .. lvl
    end
    if lvl == PARAGON then return "Paragon" end
    return ns.StandingName(g.factionID, lvl) or tostring(lvl)
end

-- the next level above `have` with decor you're missing, and progress toward it
local function nextStep(g, have, frac)
    if not have then return nil, nil end
    local nxt
    for _, it in ipairs(g.items) do
        if it.level > have and ns.Browser.Owned(it.entry.info) == 0 then nxt = it.level; break end
    end
    if not nxt then return nil, 1 end
    -- measured from where everyone starts: Neutral for reputations, Stranger for
    -- friendships, 0 for renown
    local start = g.renown and 0 or (ns.Corrections.friendship[g.factionID or 0] and 1 or 4)
    local p = ((have + (frac or 0)) - start) / math.max(1, nxt - start)
    return nxt, math.max(0, math.min(p, 1))
end

-- What's left to that level, for the character you're playing. The totals are
-- Blizzard's own (Friendly 3,000 ... Exalted 42,000, counted from Neutral).
local REACH = { [5] = 3000, [6] = 9000, [7] = 21000, [8] = 42000 }
local function leftText(g, c, have, nxt)
    if not (nxt and have) then return nil end
    if g.renown then local n = nxt - have; return n .. (n == 1 and " level to go" or " levels to go") end
    if (c.isMe or g.warband) and g.liveAt and REACH[nxt] and not ns.Corrections.friendship[g.factionID or 0] and g.liveAt < REACH[nxt] then
        return T.Number(REACH[nxt] - g.liveAt) .. " to go"
    end
end

-- Characters to consider: the one picked at the top, or all. An Alliance or
-- Horde reputation only counts that faction's characters.
local function chars(g)
    local list = {}
    for _, c in ipairs(ns.App.Characters()) do
        if (ns.App.forKey == "warband" or ns.App.forKey == c.key) and (g.side == "Neutral" or c.faction == g.side) then list[#list + 1] = c end
    end
    return list
end

-- In place of a standing, when there is none to show.
local function noStanding(g)
    local list = chars(g)
    if #list == 0 then return g.side ~= "Neutral" and (g.side .. " characters only") or "" end
    for _, c in ipairs(list) do
        if c.isMe then return g.renown and "Renown not unlocked yet" or "Not on your reputation list yet" end
    end
    return "Shows here once you've played " .. (list[1].name or "")
end

-- Status, counts and the closest character for one faction.
local function stats(g)
    local total, ownedN, n = #g.items, 0, { canNow = 0, close = 0, cantYet = 0, others = 0 }
    for _, it in ipairs(g.items) do
        if ns.Browser.Owned(it.entry.info) > 0 then ownedN = ownedN + 1
        else local b = ns.Browser.Bucket(it.entry); n[b] = (n[b] or 0) + 1 end
    end
    local st = "others"
    if ownedN == total then st = "collected"
    else for _, k in ipairs(T.STATUS_ORDER) do if (n[k] or 0) > 0 then st = k; break end end end
    -- closest: the highest standing among the characters in scope
    local best
    for _, c in ipairs(chars(g)) do
        local have, frac = standingFor(g, c)
        if have and (not best or have + (frac or 0) > best.have + (best.frac or 0)) then best = { c = c, have = have, frac = frac } end
    end
    return { total = total, owned = ownedN, status = st, count = n[st] or 0, n = n, best = best }
end

-- The standing is reached and decor is still missing: what's left to do for it.
local NEEDS = { quest = "a quest", achievement = "an achievement", endeavor = "an Endeavor", class = "another class", race = "another race", renown = "renown", reputation = "reputation", covenant = "a covenant", after = "to be found or earned once" }
local function stillNeeds(g)
    local out, seen = {}, {}
    local function add(w) if w and w ~= "" and not seen[w] then seen[w] = true; out[#out + 1] = w end end
    for _, it in ipairs(g.items) do
        local res = ns.Browser.Owned(it.entry.info) == 0 and ns.App.Result(it.entry)
        local e = res and res.best
        if e and res.verdict ~= "canGet" then
            local n = #out
            for _, r in ipairs(res.listedConditions or {}) do if r.status == "short" then add(NEEDS[r.kind]) end end
            for _, r in ipairs(e.requirements) do if r.status == "short" then add(NEEDS[r.kind]) end end
            if #out == n then for _, c in ipairs(e.costs) do if c.status == "short" then add(c.part.type == "money" and "gold" or T.CostName(c)) end end end
        end
    end
    if #out == 0 then return nil end
    return "Still needs " .. (#out > 2 and (out[1] .. ", " .. out[2] .. " and more") or table.concat(out, " and "))
end

---------------------------------------------------------------------------
-- View
---------------------------------------------------------------------------
function RepView.Create(parent, tabsFrame)
    local self = setmetatable({}, { __index = RepView })
    local f = CreateFrame("Frame", nil, parent)
    f:SetPoint("TOPLEFT", tabsFrame, "BOTTOMLEFT", 0, 0)
    f:SetPoint("BOTTOMRIGHT", parent, "BOTTOMRIGHT", 0, 0)
    self.frame = f

    -- filters scroll when they don't fit the window
    local sideScroll = CreateFrame("ScrollFrame", nil, f, "ScrollFrameTemplate")
    sideScroll:SetPoint("TOPLEFT", 10, -10); sideScroll:SetPoint("BOTTOMLEFT", 10, 12); sideScroll:SetWidth(SIDE_W - 30)
    local side = CreateFrame("Frame", nil, sideScroll)
    side:SetSize(SIDE_W - 30, 10)
    sideScroll:SetScrollChild(side)
    self.side, self.sideRows = side, {}
    local line = f:CreateTexture(nil, "ARTWORK"); line:SetColorTexture(T.line[1], T.line[2], T.line[3], 1); line:SetWidth(1)
    line:SetPoint("TOPLEFT", SIDE_W, 0); line:SetPoint("BOTTOMLEFT", SIDE_W, 1)

    -- right: details
    local det = CreateFrame("Frame", nil, f)
    T.Flat(det, T.panel, T.line, 12)
    det:SetPoint("TOPRIGHT", -10, -10); det:SetPoint("BOTTOMRIGHT", -10, 12); det:SetWidth(DETAIL_W)
    self.det = det
    local scroll = CreateFrame("ScrollFrame", nil, det, "ScrollFrameTemplate")
    scroll:SetPoint("TOPLEFT", 14, -14); scroll:SetPoint("BOTTOMRIGHT", -26, 54)
    det.content = CreateFrame("Frame", nil, scroll); det.content:SetSize(DETAIL_W - 40, 10)
    scroll:SetScrollChild(det.content)
    det.pool, det.used = {}, {}
    det.preview = ns.ItemPanel.NewPreview(det.content, 190)
    det.view = T.Button(det.content, "View in Catalog", 128, true) -- the main action, under the picture
    det.view:SetPoint("TOPLEFT", det.preview, "BOTTOMLEFT", 0, -8); det.view:SetPoint("TOPRIGHT", det.preview, "BOTTOMRIGHT", 0, -8)
    det.view:SetScript("OnClick", function() if self.previewEntry then ns.Browser.Reveal(self.previewEntry) end end)
    det.wish = T.Button(det, "Add missing to wishlist", 190); det.wish:SetPoint("BOTTOMLEFT", 14, 14)
    det.vendor = T.Button(det, "Show vendor", 120); det.vendor:SetPoint("LEFT", det.wish, "RIGHT", 8, 0)
    det.pin = T.Button(det, "Pin", 46); det.pin:SetPoint("LEFT", det.vendor, "RIGHT", 8, 0)

    -- middle: cards
    local mid = CreateFrame("Frame", nil, f)
    mid:SetPoint("TOPLEFT", SIDE_W + 12, -10)
    mid:SetPoint("BOTTOMRIGHT", det, "BOTTOMLEFT", -24, 0)
    self.mid = mid
    -- the filters you picked, as chips (same as Catalog)
    self.chipBar = CreateFrame("Frame", nil, mid); self.chipBar:SetHeight(30)
    self.chipBar:SetPoint("TOPLEFT", 0, 0); self.chipBar:SetPoint("TOPRIGHT", 0, 0); self.chipBar:Hide()
    local box = CreateFrame("Frame", nil, mid, "WowScrollBoxList"); box:SetAllPoints()
    local bar = CreateFrame("EventFrame", nil, f, "MinimalScrollBar")
    bar:SetPoint("TOPLEFT", box, "TOPRIGHT", 6, 0); bar:SetPoint("BOTTOMLEFT", box, "BOTTOMRIGHT", 6, 0)
    local view = CreateScrollBoxListLinearView()
    view:SetElementExtentCalculator(function(_, d) return d.kind == "exp" and 34 or (CARD_H + GAP) end)
    view:SetElementInitializer("Frame", function(row, d) self:InitRow(row, d) end)
    ScrollUtil.InitScrollBoxListWithScrollBar(box, bar, view)
    self.box = box
    return self
end

function RepView:SetShown(v) self.frame:SetShown(v) end

local function card(row, i)
    row.cards = row.cards or {}
    local c = row.cards[i]
    if c then return c end
    c = CreateFrame("Button", nil, row)
    T.Flat(c, T.tile, { 0.24, 0.27, 0.32, 1 }, 8)
    c.fac = c:CreateTexture(nil, "OVERLAY"); c.fac:SetSize(16, 16); c.fac:SetPoint("TOPLEFT", 10, -11)
    c.name = c:CreateFontString(nil, "OVERLAY", "HousemateBold"); c.name:SetTextColor(1, 1, 1); c.name:SetJustifyH("LEFT"); c.name:SetWordWrap(false)
    c.badge = c:CreateFontString(nil, "OVERLAY", "HousemateLabel")
    c.count = c:CreateFontString(nil, "OVERLAY", "HousemateMuted"); c.count:SetPoint("TOPRIGHT", -10, -12)
    c.line = c:CreateFontString(nil, "OVERLAY", "HousemateSmall"); c.line:SetPoint("TOPLEFT", 12, -38); c.line:SetJustifyH("LEFT")
    c.pct = c:CreateFontString(nil, "OVERLAY", "HousemateBold"); c.pct:SetPoint("TOPRIGHT", -10, -38)
    c.line:SetPoint("RIGHT", c.pct, "LEFT", -8, 0); c.line:SetWordWrap(false)
    c.bar = T.Bar(c, 6); c.bar:SetPoint("TOPLEFT", 12, -60); c.bar:SetPoint("TOPRIGHT", -10, -60)
    c.pill = T.Pill(c); c.pill:SetPoint("BOTTOMLEFT", 12, 14)
    c.sub = c:CreateFontString(nil, "OVERLAY", "HousemateMuted"); c.sub:SetPoint("LEFT", c.pill, "RIGHT", 8, 0)
    c.sub:SetPoint("RIGHT", c, "RIGHT", -10, 0); c.sub:SetJustifyH("LEFT"); c.sub:SetWordWrap(false)
    c:SetScript("OnEnter", function(s)
        if not (s.g and RepView.selected == s.g) then s:SetBackdropBorderColor(T.hover[1], T.hover[2], T.hover[3], 1) end
    end)
    c:SetScript("OnLeave", function(s)
        local col = (s.g and RepView.selected == s.g) and T.accentRGB or { 0.24, 0.27, 0.32 }
        s:SetBackdropBorderColor(col[1], col[2], col[3], 1)
    end)
    row.cards[i] = c
    return c
end

function RepView:InitRow(row, d)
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
        local logo, x = T.ExpLogo(d.text), 2
        if logo then
            row.logo:SetTexture(logo); row.logo:SetSize(64, 32); row.logo:ClearAllPoints(); row.logo:SetPoint("BOTTOMLEFT", 0, 2); row.logo:Show(); x = 70
        else row.logo:Hide() end
        row.label:ClearAllPoints(); row.label:SetPoint("BOTTOMLEFT", x, 8)
        row.label:SetText(d.text:upper()); row.label:SetTextColor(1, 1, 1); row.label:Show()
        row.count:ClearAllPoints(); row.count:SetPoint("BOTTOMRIGHT", -4, 9); row.count:SetText(d.count); row.count:Show()
        row.line:ClearAllPoints(); row.line:SetPoint("BOTTOMLEFT", 0, 2); row.line:SetPoint("BOTTOMRIGHT", 0, 2); row.line:Show()
        return
    end
    local w = (self.mid:GetWidth() - GAP) / 2
    for i, g in ipairs(d.items) do
        local c = card(row, i)
        c.g = g
        c:ClearAllPoints(); c:SetSize(w, CARD_H); c:SetPoint("TOPLEFT", (i - 1) * (w + GAP), 0)
        local s = g.stats
        local x = 12
        if g.side ~= "Neutral" and T.HasAtlas(T.ATLAS[g.side] or "") then c.fac:SetAtlas(T.ATLAS[g.side]); c.fac:Show(); x = 32 else c.fac:Hide() end
        c.count:SetText(T.Number(s.owned) .. " / " .. T.Number(s.total) .. " decor")
        c.badge:SetText((g.renown and "Renown" or "Reputation"))
        c.name:ClearAllPoints(); c.name:SetPoint("TOPLEFT", x, -12); c.name:SetWidth(0); c.name:SetText(g.name)
        local room = w - x - 10 - c.count:GetStringWidth() - 12 - c.badge:GetStringWidth() - 8
        if c.name:GetStringWidth() > room then c.name:SetWidth(math.max(60, room)) end
        c.badge:ClearAllPoints(); c.badge:SetPoint("LEFT", c.name, "RIGHT", 8, 0)
        local b = s.best
        if b then
            local nxt, p = nextStep(g, b.have, b.frac)
            local who = g.warband and "Warband" or (b.c.name or "")
            if nxt then
                c.line:SetText(who .. " · " .. levelText(g, b.have) .. " » |cffffffff" .. levelText(g, nxt) .. "|r")
            else
                c.line:SetText(who .. " · " .. levelText(g, b.have))
            end
            p = p or 1
            -- a bar only while there's a level left to reach
            c.pct:SetText(nxt and (math.floor(p * 100 + 0.5) .. "%") or (s.owned < s.total and "Reached" or "")); c.pct:SetTextColor(T.RGB(T.ProgressColor(nxt and p or 1)))
            c.bar:SetProgress(p); c.bar:SetShown(nxt ~= nil)
            g.nextLevel, g.left = nxt, leftText(g, b.c, b.have, nxt)
        else
            g.nextLevel, g.left = nil, nil
            c.line:SetText(noStanding(g)); c.pct:SetText(""); c.bar:Hide()
        end
        T.SetPill(c.pill, s.status, s.status ~= "collected" and s.count or nil)
        local nN = 0
        if g.nextLevel then for _, it in ipairs(g.items) do if it.level == g.nextLevel and ns.Browser.Owned(it.entry.info) == 0 then nN = nN + 1 end end end
        c.sub:SetText(g.nextLevel and (nN .. " decor at " .. levelText(g, g.nextLevel) .. (g.left and (" · " .. g.left) or ""))
            or (b and s.owned < s.total and stillNeeds(g)) or "")
        local sel = RepView.selected == g
        local col = sel and T.accentRGB or { 0.24, 0.27, 0.32 }
        c:SetBackdropBorderColor(col[1], col[2], col[3], 1)
        c:SetScript("OnClick", function() RepView.selected = g; self.previewEntry = nil; self:Refresh(self.query) end)
        c:Show()
    end
end

---------------------------------------------------------------------------
-- Filters
---------------------------------------------------------------------------
function RepView:Row(i)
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

function RepView:BuildSide(counts, exps)
    for _, r in ipairs(self.sideRows) do r:Hide() end
    local i, y = 0, 4
    local function row(text, count, on, dot, header, onClick, atlas)
        i = i + 1
        local r = self:Row(i)
        r:ClearAllPoints(); r:SetPoint("TOPLEFT", self.side, "TOPLEFT", 0, -y); r:SetPoint("RIGHT", self.side, "RIGHT")
        y = y + 28
        r.line:SetShown(header == true)
        if on then r.bg:Show(); r.bar:Show() else r.bg:Hide(); r.bar:Hide() end
        r.label:ClearAllPoints()
        if type(dot) == "string" and T.SetStatusIcon(r.dot, dot) then
            r.dot:SetSize(15, 15); r.label:SetPoint("LEFT", 26, 0)
        elseif atlas and T.HasAtlas(atlas) then
            r.dot:SetAtlas(atlas); r.dot:SetVertexColor(1, 1, 1); r.dot:SetSize(15, 15); r.dot:Show(); r.label:SetPoint("LEFT", 26, 0)
        elseif type(dot) == "table" then
            r.dot:SetColorTexture(dot[1], dot[2], dot[3], 1); r.dot:SetSize(8, 8); r.dot:Show(); r.label:SetPoint("LEFT", 20, 0)
        else r.dot:Hide(); r.label:SetPoint("LEFT", 6, 0) end
        r.label:SetPoint("RIGHT", -40, 0)
        if header then
            r.label:SetFontObject("HousemateTag"); r.label:SetText(text:upper()); r.label:SetTextColor(T.RGB(T.label))
            if text == "Status" then r.count:SetText(""); r:SetScript("OnClick", nil); collapsedSide[text] = nil -- always open, like Catalog
            else
                r.count:SetText(collapsedSide[text] and "+" or "–")
                r:SetScript("OnClick", function() collapsedSide[text] = not collapsedSide[text]; self:Refresh(self.query) end)
            end
            r.open = not collapsedSide[text]
            return r
        end
        r.label:SetFontObject("HousemateBody"); r.label:SetText(text); r.label:SetTextColor(T.RGB(on and "FFFFFF" or "D6D3CC"))
        r.count:SetText(count and T.Number(count) or "")
        r:SetScript("OnClick", onClick)
        return r
    end
    local function gapY(h) y = y + (h or 10) end
    local function refresh() self:Refresh(self.query) end
    row("Status", nil, false, nil, true)
    row("All factions", counts.all, show == nil, nil, false, function() show = nil; refresh() end)
    local c = row("Collected", counts.collected, show == "collected", "collected", false, function() show = "collected"; refresh() end)
    c.line:Show(); gapY(4)
    for _, k in ipairs(T.STATUS_ORDER) do
        local s = T.STATUS[k]
        row(s.label, counts[k], show == k, k, false, function() show = k; refresh() end)
    end
    gapY()
    if row("Type", nil, false, nil, true).open then
        row("Reputation", counts.tReputation, types.reputation == true, nil, false, function() types.reputation = (not types.reputation) or nil; refresh() end)
        row("Renown", counts.tRenown, types.renown == true, nil, false, function() types.renown = (not types.renown) or nil; refresh() end)
    end
    gapY()
    local fopen = row("Faction", nil, false, nil, true).open
    for _, fa in ipairs(fopen and { "Alliance", "Horde", "Neutral" } or {}) do
        row(fa, counts["f" .. fa], factions[fa] == true, nil, false, function() factions[fa] = (not factions[fa]) or nil; refresh() end, T.ATLAS[fa])
    end
    gapY()
    local eopen = row("Expansion", nil, false, nil, true).open
    for _, e in ipairs(eopen and exps or {}) do
        local id = e.tagID
        local on = id and ns.Browser.filters.Expansion and ns.Browser.filters.Expansion[id] or false
        row(e.name, e.n, on, nil, false, function()
            if not id then return end
            ns.Browser.filters.Expansion = ns.Browser.filters.Expansion or {}
            ns.Browser.filters.Expansion[id] = (not ns.Browser.filters.Expansion[id]) or nil
            refresh()
        end)
    end
    self.side:SetHeight(y + 10)
end

---------------------------------------------------------------------------
-- Details
---------------------------------------------------------------------------
local function acquire(det, kind, make)
    det.pool[kind] = det.pool[kind] or {}
    det.used[kind] = (det.used[kind] or 0) + 1
    local w = det.pool[kind][det.used[kind]]
    if not w then w = make(); det.pool[kind][det.used[kind]] = w end
    w:ClearAllPoints(); w:Show()
    return w
end

function RepView:ShowFaction(g)
    local det = self.det
    for _, list in pairs(det.pool) do for _, w in ipairs(list) do w:Hide() end end
    det.used = {}
    local content, W = det.content, DETAIL_W - 40
    local y = 0
    local function text(str, font, color, x, rightStr, rightColor)
        local fs = acquire(det, "text", function() local s = content:CreateFontString(nil, "OVERLAY", "HousemateBody"); s:SetJustifyH("LEFT"); s:SetWordWrap(true); return s end)
        fs:SetFontObject(font or "HousemateBody"); fs:SetText(str or ""); fs:SetTextColor(T.RGB(color or T.text))
        fs:SetPoint("TOPLEFT", content, "TOPLEFT", x or 0, -y); fs:SetWidth(W - (x or 0) - (rightStr and 150 or 0))
        if rightStr then
            local r = acquire(det, "rtext", function() local s = content:CreateFontString(nil, "OVERLAY", "HousemateSmall"); s:SetJustifyH("RIGHT"); return s end)
            r:SetText(rightStr); r:SetTextColor(T.RGB(rightColor or T.muted)); r:SetWidth(150)
            r:SetPoint("TOPRIGHT", content, "TOPLEFT", W, -y - 1)
        end
        y = y + fs:GetStringHeight() + 6
        return fs
    end
    local function rule()
        y = y + 4
        local t = acquire(det, "rule", function() return T.Divider(content) end)
        t:SetPoint("TOPLEFT", content, "TOPLEFT", 0, -y); t:SetWidth(W)
        y = y + 10
    end
    if not g then
        det.preview:Hide(); det.view:Hide(); det.wish:Hide(); det.vendor:Hide(); det.pin:Hide()
        text("Pick a faction", "HousemateBody", T.muted)
        content:SetHeight(y)
        return
    end
    local s = g.stats
    text(g.name, "HousemateLarge", "FFFFFF")
    text((g.renown and "Renown" or "Reputation")  .. " · " .. g.exp .. " · " .. T.Number(s.owned) .. " / " .. T.Number(s.total) .. " decor collected", "HousemateSmall", T.muted)
    rule()
    -- progress: one bar when the warband shares it, else one per character
    text(g.warband and "PROGRESS · SHARED BY YOUR WARBAND" or "PROGRESS BY CHARACTER", "HousemateTag", T.label)
    local list = {}
    for _, c in ipairs(g.warband and { ns.App.Characters()[1] } or chars(g)) do
        local have, frac = standingFor(g, c)
        if have then list[#list + 1] = { c = c, have = have, frac = frac } end
    end
    -- furthest along first
    table.sort(list, function(a, b2)
        local x, z = a.have + (a.frac or 0), b2.have + (b2.frac or 0)
        if x ~= z then return x > z end
        return (a.c.name or "") < (b2.c.name or "")
    end)
    local any = false
    for _, row in ipairs(list) do
        local c = row.c
        do
            local have, frac = row.have, row.frac
            if have then
                any = true
                local nxt, p = nextStep(g, have, frac)
                p = p or 1
                local right = levelText(g, have)
                if c.isMe and frac and not g.renown and g.liveMax and g.liveMax > 0 and nxt then
                    right = right .. " · " .. T.Number(g.liveCur or 0) .. " / " .. T.Number(g.liveMax)
                end
                local y0 = y
                local nameFS = acquire(det, "text", function() local s2 = content:CreateFontString(nil, "OVERLAY", "HousemateBody"); s2:SetJustifyH("LEFT"); s2:SetWordWrap(true); return s2 end)
                nameFS:SetFontObject("HousemateBody"); nameFS:SetTextColor(T.RGB(T.text)); nameFS:SetWordWrap(false)
                nameFS:SetText(g.warband and "Warband" or (c.name or "")); nameFS:SetWidth(92)
                nameFS:SetPoint("TOPLEFT", content, "TOPLEFT", 0, -y0)
                local bar = acquire(det, "bar", function() return T.Bar(content, 6) end)
                bar:SetPoint("TOPLEFT", content, "TOPLEFT", 98, -(y0 + 6))
                bar:SetWidth(W - 98 - 150 - 8)
                bar:SetProgress(p)
                local r = acquire(det, "rtext", function() local s2 = content:CreateFontString(nil, "OVERLAY", "HousemateSmall"); s2:SetJustifyH("RIGHT"); return s2 end)
                r:SetText(right); r:SetWidth(150); r:SetTextColor(T.RGB(p >= 1 and "good" or T.text))
                r:SetPoint("TOPRIGHT", content, "TOPLEFT", W, -(y0 + 1))
                y = y0 + 24
            end
        end
    end
    if not any then text(noStanding(g), "HousemateSmall", T.muted) end
    -- decor is still locked for the character you're playing: another one may have the standing
    if g.charSpecific then
        local mine
        for _, c in ipairs(ns.App.Characters()) do if c.isMe then mine = standingFor(g, c) end end
        for _, it in ipairs(g.items) do
            if ns.Browser.Owned(it.entry.info) == 0 and it.level > (mine or 0) then
                text(T.ICON.warn .. " " .. T.CHECK_ALTS, "HousemateSmall", "warn"); break
            end
        end
    end
    rule()
    -- 3D preview of the picked decor
    local inList = false
    for _, it in ipairs(g.items) do if it.entry == self.previewEntry then inList = true end end
    if not inList then
        self.previewEntry = g.items[1] and g.items[1].entry
        for _, it in ipairs(g.items) do if ns.Browser.Owned(it.entry.info) == 0 then self.previewEntry = it.entry; break end end
    end
    local pickedLevel
    for _, it in ipairs(g.items) do if it.entry == self.previewEntry then pickedLevel = it.levelText end end
    det.preview:ClearAllPoints()
    det.preview:SetPoint("TOPLEFT", content, "TOPLEFT", 0, -y); det.preview:SetWidth(W)
    det.preview:ShowItem(self.previewEntry and self.previewEntry.info, self.previewEntry and ((self.previewEntry.info.name or "") .. (pickedLevel and (" · " .. pickedLevel) or "")))
    det.preview:Show(); det.view:SetShown(self.previewEntry ~= nil)
    y = y + 190 + 8 + 30 + 14 -- picture, then the button under it
    -- who sells the picked decor, and how to get there (same steps as Vendors)
    local picked
    for _, it in ipairs(g.items) do if it.entry == self.previewEntry then picked = it end end
    local to = picked and picked.offer and ns.Directions and ns.Directions.ForOffer(picked.offer)
    if picked and picked.offer and picked.offer.kind == "vendor" and picked.offer.name then
        text("SOLD BY", "HousemateTag", T.label)
        text(picked.offer.name .. "  |cff" .. T.muted .. ((to and to.zone) or (picked.offer.zones and picked.offer.zones[1]) or "") .. "|r"
            .. (picked.offer.faction and ("  |cff" .. T.muted .. picked.offer.faction .. "|r") or ""))
    end
    if to then for _, line in ipairs(ns.Directions.Lines(to.steps)) do text(line) end end
    y = y + 6
    -- decor by level: ✓ collected, lock when no character in scope has the standing
    local lastLevel
    local x = 0
    local rowY
    local perRow = math.floor((W - 84) / (THUMB + 8))
    local inRow = 0
    for _, it in ipairs(g.items) do
        if it.level ~= lastLevel then
            if lastLevel then y = y + THUMB + 10 end
            lastLevel, inRow = it.level, 0
            local lab = acquire(det, "lvl", function() local s2 = content:CreateFontString(nil, "OVERLAY", "HousemateTag"); s2:SetJustifyH("LEFT"); return s2 end)
            lab:SetText(levelText(g, it.level):upper()); lab:SetTextColor(T.RGB(T.label)); lab:SetWidth(80)
            lab:SetPoint("TOPLEFT", content, "TOPLEFT", 0, -(y + 13))
            rowY = y
        elseif inRow >= perRow then
            y = y + THUMB + 8; rowY = y; inRow = 0
        end
        x = 84 + inRow * (THUMB + 8)
        inRow = inRow + 1
        local b = acquire(det, "thumb", function()
            local t = CreateFrame("Button", nil, content)
            t:SetSize(THUMB, THUMB)
            T.Flat(t, T.tile, T.line, 4)
            t.tex = t:CreateTexture(nil, "ARTWORK"); t.tex:SetPoint("TOPLEFT", 3, -3); t.tex:SetPoint("BOTTOMRIGHT", -3, 3)
            t.mark = t:CreateTexture(nil, "OVERLAY"); t.mark:SetSize(15, 15); t.mark:SetPoint("TOPRIGHT", 5, 5)
            t:SetScript("OnEnter", function(s2)
                if T.PopupOpen() then return end
                GameTooltip:SetOwner(s2, "ANCHOR_RIGHT"); GameTooltip:SetText(s2.entry and s2.entry.info.name or "", 1, 1, 1)
                if s2.tip then GameTooltip:AddLine(s2.tip, 0.85, 0.85, 0.85) end
                GameTooltip:AddLine("Click to preview", 0.6, 0.6, 0.6); GameTooltip:Show()
            end)
            t:SetScript("OnLeave", GameTooltip_Hide)
            return t
        end)
        b:SetPoint("TOPLEFT", content, "TOPLEFT", x, -rowY)
        b.entry = it.entry
        local info = it.entry.info
        if info.iconTexture then b.tex:SetTexture(info.iconTexture) elseif info.iconAtlas then b.tex:SetAtlas(info.iconAtlas) end
        local bk = ns.Browser.Bucket(it.entry)
        b.tip = T.STATUS[bk] and T.STATUS[bk].label or nil
        if not T.SetStatusIcon(b.mark, bk) then b.mark:Hide() end
        local sel = it.entry == self.previewEntry
        local col = sel and T.accentRGB or T.line
        b:SetBackdropBorderColor(col[1], col[2], col[3], 1)
        b:SetScript("OnClick", function() self.previewEntry = it.entry; self:ShowFaction(g) end)
        b:SetScript("OnDoubleClick", function() ns.Browser.Reveal(it.entry) end)
    end
    if lastLevel then y = y + THUMB + 12 end
    -- one line: what you can do now
    local nNow = s.n.canNow or 0
    if nNow > 0 then
        local pill = acquire(det, "pill", function() return T.Pill(content) end)
        T.SetPill(pill, "canNow", nNow)
        pill:SetPoint("TOPLEFT", content, "TOPLEFT", 0, -y)
        y = y + 30
    end
    content:SetHeight(y + 8)
    -- actions
    local missing = {}
    for _, it in ipairs(g.items) do if ns.Browser.Owned(it.entry.info) == 0 then missing[#missing + 1] = it.entry.recordID end end
    det.wish:Show()
    det.wish:SetLabel(#missing > 0 and ("Add " .. #missing .. " missing to wishlist") or "All collected")
    det.wish:SetScript("OnClick", function()
        ns.App.AddToWishlist(missing)
        det.wish:SetLabel("Added to wishlist")
    end)
    local vkey
    for _, it in ipairs(g.items) do if it.entry == self.previewEntry then vkey = it.vendorKey end end
    for _, it in ipairs(g.items) do vkey = vkey or it.vendorKey end
    if vkey and ns.VendorsView and ns.VendorsView.SelectByKey then
        det.vendor:Show()
        det.vendor:SetScript("OnClick", function() ns.VendorsView.SelectByKey(vkey) end)
    else det.vendor:Hide() end
    det.pin:SetShown(to ~= nil and to.spot ~= nil)
    det.pin:SetScript("OnClick", function() if to and to.spot then ns.Directions.Track(to.spot, to.name) end end)
end

---------------------------------------------------------------------------
-- Refresh
---------------------------------------------------------------------------
function RepView:Refresh(query)
    self.query = query or ""
    -- (re)build once the catalog and Blizzard's faction lists are read
    if (not reps or self.builtFor ~= ns.App.catalogVersion) and ns.App.lookups then
        build(); self.builtFor = ns.App.catalogVersion
        RepView.selected, self.previewEntry = nil, nil
    end
    reps = reps or {}
    local q = self.query
    local counts = { all = 0, collected = 0, canNow = 0, close = 0, cantYet = 0, others = 0, tReputation = 0, tRenown = 0, fAlliance = 0, fHorde = 0, fNeutral = 0 }
    local expN, expTag = {}, {}
    local g0 = ns.Browser.expansionGroup
    local order = {}
    for _, t in pairs(g0 and g0.tags or {}) do if t.tagName then order[t.tagName] = t.orderIndex or 50; expTag[t.tagName] = t.tagID end end
    local picked = ns.Browser.filters.Expansion and next(ns.Browser.filters.Expansion)
    local visible = {}
    for _, g in ipairs(reps) do
        g.stats = stats(g)
        -- order inside an expansion: closest first, collected last
        local b = g.stats.best
        local _, p = nextStep(g, b and b.have, b and b.frac)
        g.near = g.stats.owned == g.stats.total and -2 or (p or -1)
        local okSearch = q == "" or g.name:lower():find(q, 1, true)
        if not okSearch then for _, it in ipairs(g.items) do if (it.entry.info.name or ""):lower():find(q, 1, true) then okSearch = true; break end end end
        if okSearch then
            local tkey = g.renown and "renown" or "reputation"
            local okType = not next(types) or types[tkey]
            local okSide = not next(factions) or factions[g.side]
            local okShow = show == nil or show == g.stats.status
            -- each count follows the other filters
            if okSide and okShow then counts[g.renown and "tRenown" or "tReputation"] = counts[g.renown and "tRenown" or "tReputation"] + 1 end
            if okType and okShow then counts["f" .. g.side] = counts["f" .. g.side] + 1 end
            if okType and okSide then
                counts.all = counts.all + 1
                counts[g.stats.status] = counts[g.stats.status] + 1
                if show == nil or show == g.stats.status then
                    expN[g.exp] = (expN[g.exp] or 0) + 1
                    local tag = expTag[g.exp]
                    if not picked or (tag and ns.Browser.filters.Expansion[tag]) then visible[#visible + 1] = g end
                end
            end
        end
    end
    local exps = {}
    for name, n in pairs(expN) do exps[#exps + 1] = { name = name, n = n, tagID = expTag[name] } end
    table.sort(exps, function(a, b) return T.ExpOrder(a.name) < T.ExpOrder(b.name) end)
    self:BuildSide(counts, exps)
    local picks = {}
    if show then picks[#picks + 1] = { text = T.STATUS[show].label, st = show, off = function() show = nil end } end
    if types.reputation then picks[#picks + 1] = { text = "Reputation", off = function() types.reputation = nil end } end
    if types.renown then picks[#picks + 1] = { text = "Renown", off = function() types.renown = nil end } end
    for _, fa in ipairs({ "Alliance", "Horde", "Neutral" }) do
        if factions[fa] then picks[#picks + 1] = { text = fa, atlas = T.ATLAS[fa], off = function() factions[fa] = nil end } end
    end
    for id in pairs(ns.Browser.filters.Expansion or {}) do
        local nm
        for _, t in pairs(g0 and g0.tags or {}) do if t.tagID == id then nm = t.tagName end end
        picks[#picks + 1] = { text = nm or "", off = function() ns.Browser.filters.Expansion[id] = nil end }
    end
    T.FilterChips(self.chipBar, picks, function()
        show = nil; types = {}; factions = {}; ns.Browser.filters.Expansion = {}
    end, function() self:Refresh(self.query) end)
    self.box:ClearAllPoints()
    self.box:SetPoint("TOPLEFT", self.mid, "TOPLEFT", 0, self.chipBar:IsShown() and -(self.chipBar:GetHeight() + 12) or 0)
    self.box:SetPoint("BOTTOMRIGHT", self.mid, "BOTTOMRIGHT")
    -- newest expansion first, then closest to the next decor
    table.sort(visible, function(a, b)
        local ea, eb = T.ExpOrder(a.exp), T.ExpOrder(b.exp)
        if ea > 50 then ea = -1 end; if eb > 50 then eb = -1 end
        if ea ~= eb then return ea > eb end
        if a.near ~= b.near then return a.near > b.near end
        return a.name < b.name
    end)
    local rows, lastExp, pair, expCount, expDecor = {}, nil, nil, {}, {}
    for _, g in ipairs(visible) do expCount[g.exp] = (expCount[g.exp] or 0) + 1; expDecor[g.exp] = (expDecor[g.exp] or 0) + #g.items end
    for _, g in ipairs(visible) do
        if g.exp ~= lastExp then
            local n = expCount[g.exp]
            rows[#rows + 1] = { kind = "exp", text = g.exp, count = n .. (n == 1 and " faction · " or " factions · ") .. expDecor[g.exp] .. " decor" }
            lastExp, pair = g.exp, nil
        end
        if pair and #pair.items < 2 then pair.items[2] = g else pair = { kind = "cards", items = { g } }; rows[#rows + 1] = pair end
    end
    self.box:SetDataProvider(CreateDataProvider(rows), ScrollBoxConstants.RetainScrollPosition)
    local selVisible = false
    for _, g in ipairs(visible) do if g == RepView.selected then selVisible = true end end
    if not selVisible then RepView.selected = visible[1] end
    self:ShowFaction(RepView.selected)
    return #visible
end

-- the catalog changed (new data, a purchase): rebuild next time
function RepView.Reset() reps = nil end
