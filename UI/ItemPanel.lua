-- Housemate: the details panel. One item, laid out the same way every time:
-- large 3D preview → name with placement cost on the right → size · expansion
-- → 1 or 2 answer chips → how to get it → one extra section only when it helps
-- (best character, closest character, reputation by character, quest done on,
-- materials) → Save for Later, Track.

local _, ns = ...
local T = ns.Theme
local ItemPanel = {}
ns.ItemPanel = ItemPanel

local WIDTH = 340          -- content width
local HEAD_W = 362         -- the header is as wide as the preview
local PREVIEW_H = 230

---------------------------------------------------------------------------
-- Short answers (also used by the catalog tiles). No "you": the result may be an alt's.
---------------------------------------------------------------------------
-- A reputation each character earns alone that the one shown hasn't met yet, or never heard of:
-- the game then gives no answer, and another character may still have it.
local function charRep(e)
    for _, r in ipairs(e and e.requirements or {}) do
        if r.charSpecific and (r.status == "short" or r.status == "unknown") then return r end
    end
end
-- Returns kind, text, progress (0..1, only for a single counted currency/money/item cost).
function ItemPanel.Badge(res, kinds)
    if not res then return "neutral", "" end
    local e = res.best
    if res.verdict == "none" then return "neutral", "" end
    if res.verdict == "otherFaction" and e then return "neutral", e.offer.faction .. " Only" end
    if res.verdict == "eventOnly" and e and e.event then return "neutral", "Not Active" end
    if res.verdict == "shop" then return "other", T.KIND[(e and e.offer.kind) or "shop"] or "Shop" end
    for _, r in ipairs(res.listedConditions or {}) do
        if r.status == "short" then return "restrict", r.kind == "quest" and "Quest" or (T.REQ[r.kind] or r.kind) end
    end
    if res.verdict == "canGet" then return "good", "Can Get Now" end
    if res.verdict == "short" and e then
        for _, r in ipairs(e.requirements) do
            if r.status == "short" then
                if r.kind == "reputation" and r.charSpecific then return "warn", (r.standingText or "Reputation") .. " · " .. T.CHAR_REP end
                if r.kind == "reputation" then return "restrict", r.standingText or "Reputation" end
                if r.kind == "renown" or r.kind == "covenant" then return "restrict", r.standingText or "Renown" end
                if r.kind == "after" then return "restrict", T.AFTER[r.after] end
                if r.onlyFor or r.kind == "race" then return "restrict", (r.onlyFor or r.text) .. " only" end
                if r.kind == "quest" then return "restrict", "Quest" end
                if r.kind == "achievement" then return "restrict", "Achievement" end
                return "restrict", "Locked"
            end
        end
        local shortCosts, c1 = 0, nil
        for _, c in ipairs(e.costs) do if c.status == "short" then shortCosts = shortCosts + 1; c1 = c1 or c end end
        if c1 then
            local p = (c1.have and c1.have > 0 and c1.need and c1.need > 0) and math.min(c1.have / c1.need, 1) or nil
            if shortCosts > 1 then return "warn", "Short", p end
            if c1.part.type == "money" then return "warn", "Need " .. T.Gold(c1.need - c1.have) .. " more", p end
            return "warn", strtrim("Need " .. T.Number(c1.need - c1.have) .. " more " .. T.CostName(c1)), p
        end
        return "warn", "Short"
    end
    if res.verdict == "priceOkUnchecked" then
        local r = charRep(e)
        if r then return "warn", (r.standingText or "Reputation") .. " · " .. T.CHAR_REP end
        return "good", "Price covered"
    end
    return "other", kinds or ""
end

local function icon(name)
    local t = name and T.Atlas(name, 14)
    return t and (t .. " ") or ""
end

-- When a chip is too long for the panel it drops the name, which is in full just below.
local NEEDS = { quest = "Needs Quest", achievement = "Needs Achievement", reputation = "Needs Reputation", renown = "Needs Renown",
    covenant = "Needs Covenant", endeavor = "Needs Endeavor", after = "Needs Treasure" }
-- What a missing requirement or price asks for, the same words in every tab, and the short text for a chip.
local function reqText(r)
    if r.kind == "reputation" then return "Needs " .. (r.text or "") .. ": " .. (r.standingText or ""), NEEDS.reputation end
    if r.kind == "race" then return "Sold to " .. (r.text or "") .. " characters only" end
    if r.onlyFor then return r.onlyFor .. " quest: " .. (r.text or ""), r.onlyFor .. " Quest" end
    if r.kind == "quest" then return "Needs quest: " .. (r.text or ""), NEEDS.quest end
    if r.kind == "achievement" then return "Needs achievement: " .. (r.text or ""), NEEDS.achievement end
    if r.kind == "endeavor" then
        if r.milestone and #ns.Endeavor.Running(r.endeavorID) > 0 then return "Unlocks at Milestone " .. r.milestone end
        return "Needs endeavor: " .. (r.text or ""), NEEDS.endeavor
    end
    if r.kind == "class" then return (r.text or "") .. " only" end
    if r.kind == "renown" or r.kind == "covenant" then return "Needs " .. (r.text or "renown") .. (r.standingText and (": " .. r.standingText) or ""), NEEDS[r.kind] end
    if r.kind == "after" then
        if r.after == "treasure" then return "Needs treasure: " .. (r.text or ""), NEEDS.after end
        return T.AFTER[r.after] .. " only"
    end
end
local function priceText(c)
    if c.part.type == "money" then return "Need " .. T.Gold(c.need - c.have) .. " more" end
    return "Need " .. T.Number(c.need - c.have) .. " more " .. T.CostName(c)
end
-- Long form for the details chips: color, text, true when it's about alts, and the short text.
local function longShort(res)
    local e = res and res.best
    if not e then return nil end
    for _, r in ipairs(res.listedConditions or {}) do
        if r.status == "short" then return "restrict", (r.kind == "quest" and "Needs quest: " or "Needs ") .. (r.text or ""), nil, NEEDS[r.kind] end
    end
    for _, r in ipairs(e.requirements) do
        if r.status == "short" then
            -- the faction and standing are in the line below; an alt may have it
            if r.kind == "reputation" and r.charSpecific then return "warn", T.ICON.warn .. " " .. T.CHAR_REP, true end
            local t, brief = reqText(r)
            if t then return "restrict", t, nil, brief end
        end
    end
    if charRep(e) then return "warn", T.ICON.warn .. " " .. T.CHAR_REP, true end
    for _, c in ipairs(e.costs) do if c.status == "short" then return "warn", priceText(c) end end
    return "warn", "Can't buy yet"
end

-- Why the picked character can't get one decor yet, for the details in Vendors and Reputation:
-- { { color, text }, ... }, one line for everything missing, empty when nothing is.
-- vendor = the vendor on screen, { name, zone, faction }: its own conditions count when there are several ways to get it.
-- Second value: true when a reputation or renown level is one of them.
function ItemPanel.Missing(entry, vendor)
    local out, seen, level = {}, {}, false
    local b = ns.Browser.Bucket(entry)
    local res = b ~= "collected" and ns.App.Answer(entry).res
    local best = res and res.best
    if not best then return out, level end
    local function add(color, t) if t and not seen[t] then seen[t] = true; out[#out + 1] = { color, t } end end
    local lock = icon(T.ATLAS.lock)
    local function from(e)
        if e.event and not e.event.on then add("restrict", icon(T.ATLAS.clock) .. "Only during " .. e.event.label) end
        for _, list in ipairs({ res.listedConditions or {}, e.requirements }) do
            for _, r in ipairs(list) do
                if r.status == "short" then
                    add("restrict", lock .. (reqText(r) or r.text or ""))
                    if r.kind == "reputation" or r.kind == "renown" then level = true end
                    if r.charSpecific then add("warn", T.ICON.warn .. " " .. T.CHAR_REP .. ". " .. T.CHECK_ALTS) end
                elseif r.status == "unknown" and r.charSpecific then
                    add("restrict", lock .. reqText(r)); level = true
                    add("warn", T.ICON.warn .. " " .. T.CHAR_REP .. ". " .. T.CHECK_ALTS)
                elseif r.status == "unknown" and b == "others" then
                    add("neutral", reqText(r) or r.text) -- can't be checked for this character: say what it asks for
                    if r.kind == "reputation" or r.kind == "renown" then level = true end
                end
            end
        end
        for _, c in ipairs(e.costs) do
            if c.status == "short" then
                if b == "close" then add("warn", priceText(c)) else add("restrict", lock .. priceText(c)) end
            end
        end
    end
    -- this vendor's own offer, the best one when it has more
    local at = best
    local name = vendor and vendor.name
    if name and not (best.offer.kind == "vendor" and best.offer.name == name and not best.otherFaction) then
        local here
        for _, e in ipairs(res.offers) do
            if e.offer.kind == "vendor" and e.offer.name == name and (not here or (here.otherFaction and not e.otherFaction) or (here.status ~= "canGet" and e.status == "canGet" and not e.otherFaction)) then here = e end
        end
        at = here or best
    end
    if vendor and vendor.zone and ns.Endeavor.Away(vendor.name, vendor.zone) then
        local id, title = ns.Endeavor.ForVendor(vendor.name, vendor.zone)
        local zone, there = ns.Endeavor.Where(vendor.name, vendor.zone)
        if there then
            if b == "canNow" then add("good", icon(T.ATLAS.owned) .. "Can Get Now from " .. vendor.name .. ", " .. zone) else from(at) end
            if #out == 0 then add("restrict", lock .. "Not active in " .. vendor.zone) end
            return out, level
        end
        add("restrict", lock .. "Needs endeavor: " .. title)
    end
    if at.otherFaction then
        -- the status already says "Horde Only": here comes what your own way to get it needs
        if at == best or best.otherFaction then return out, level end
        if b ~= "canNow" then from(best) end
    elseif not (b == "canNow" and at.status == "canGet") then
        from(at)
        if #out == 0 and at ~= best then from(best) end
    end
    -- the other faction's copy of a vendor that also stands in a place of yours
    local mine = ns.App.Picked().faction
    if vendor and ns.WontSell(vendor.faction, vendor.zone, mine) and not at.otherFaction and at.offer.name == name then
        for _, z in ipairs(at.offer.zones or {}) do
            local known = ns.Database.Place(name, z)
            local f = at.offer.zoneFaction and at.offer.zoneFaction[z] or (known and ({ A = "Alliance", H = "Horde" })[known.f])
            if z ~= vendor.zone and f ~= vendor.faction then
                if b == "canNow" then out[#out + 1] = { "good", icon(T.ATLAS.owned) .. "Can Get Now from " .. name .. ", " .. z } end
                return out, level
            end
        end
    end
    -- not from this vendor, but another way is open
    if b == "canNow" and (#out > 0 or at.otherFaction) then
        local o = best.offer
        add("good", icon(T.ATLAS.owned) .. (o.kind == "vendor" and "Can Get Now from " .. (o.name or "") or "Can Get Now: " .. (T.KIND[o.kind] or o.kind) .. (o.name and " " .. o.name or "")))
    end
    return out, level
end

---------------------------------------------------------------------------
-- Where a drop is: Blizzard's Encounter Journal lists every dungeon and raid.
---------------------------------------------------------------------------
local instances
local function loadInstances()
    instances = {}
    if not (EJ_GetNumTiers and EJ_SelectTier and EJ_GetInstanceByIndex) then return end
    local current = EJ_GetCurrentTier and EJ_GetCurrentTier()
    pcall(function()
        for tier = 1, EJ_GetNumTiers() do
            EJ_SelectTier(tier)
            for _, raid in ipairs({ false, true }) do
                local i = 1
                while true do
                    local id, name = EJ_GetInstanceByIndex(i, raid)
                    if not id then break end
                    if name then instances[name:lower()] = raid and "Raid" or "Dungeon" end
                    i = i + 1
                end
            end
        end
    end)
    -- put the Adventure Guide back on the tier it was showing
    if current then pcall(EJ_SelectTier, current) end
end
function ItemPanel.Where(o)
    local zone = o.zones and o.zones[1]
    local n = (o.name or ""):lower()
    if (not zone or zone == "") and n:find("^world") then return "World drop" end
    if not zone or zone == "" then return nil end
    if not instances then loadInstances() end
    local key = zone:lower()
    local kind = instances[key] or instances[(key:gsub("^the ", ""))]
    if kind then return kind .. " · " .. zone end
    return zone
end

---------------------------------------------------------------------------
-- Widget pools
---------------------------------------------------------------------------
local function acquire(self, kind, make)
    self.pool[kind] = self.pool[kind] or {}
    self.used[kind] = (self.used[kind] or 0) + 1
    local w = self.pool[kind][self.used[kind]]
    if not w then w = make(); self.pool[kind][self.used[kind]] = w end
    w:Show()
    return w
end
local function releaseAll(self)
    for kind, list in pairs(self.pool) do
        for i = 1, #list do list[i]:Hide(); list[i]:ClearAllPoints() end
        self.used[kind] = 0
    end
end

local function text(self, str, font, indent, color, rightStr)
    local fs = acquire(self, "text", function()
        local f = self.content:CreateFontString(nil, "OVERLAY", "HousemateBody")
        f:SetJustifyH("LEFT"); f:SetWordWrap(true); f:SetSpacing(2)
        return f
    end)
    fs:SetFontObject(font or "HousemateBody")
    fs:SetJustifyH("LEFT")
    fs:SetPoint("TOPLEFT", self.content, "TOPLEFT", indent or 0, -self.cursor)
    fs:SetWidth(WIDTH - (indent or 0) - (rightStr and 100 or 0))
    fs:SetText(str or "")
    fs:SetTextColor(T.TextRGB(color or T.text))
    local h = fs:GetStringHeight()
    if rightStr then
        local r = acquire(self, "rtext", function()
            local f = self.content:CreateFontString(nil, "OVERLAY", "HousemateBody")
            f:SetJustifyH("LEFT"); f:SetWordWrap(true)
            return f
        end)
        r:SetFontObject("HousemateSmall")
        r:SetWidth(100); r:SetJustifyH("RIGHT")
        r:SetPoint("TOPRIGHT", self.content, "TOPLEFT", WIDTH, -self.cursor - 1)
        r:SetText(rightStr); r:SetTextColor(T.RGB(T.muted))
    end
    self.cursor = self.cursor + h + 5
    return fs
end

local function gap(self, h) self.cursor = self.cursor + (h or 8) end

local function rule(self)
    gap(self, 12) -- a clear row of space between sections
    local t = acquire(self, "rule", function()
        return T.Divider(self.content)
    end)
    t:SetPoint("TOPLEFT", self.content, "TOPLEFT", 0, -self.cursor)
    t:SetWidth(WIDTH)
    gap(self, 12)
end

local function label(self, kind, str, suffix) text(self, T.Heading(kind, str) .. (suffix and (" · " .. suffix) or ""), "HousemateBold", 0, T.label); gap(self, 2) end

-- A row of chips: { {kind, text, atlas, status key, shorter text}, ... }
-- Runs fn with the header as the place that gets the text; returns how high it became.
local function inHead(self, fn)
    local content, pool, used, cursor = self.content, self.pool, self.used, self.cursor
    self.content, self.pool, self.used, self.cursor = self.head, self.headPool, self.headUsed, 0
    fn(self)
    local h = self.cursor
    self.headUsed = self.used
    self.content, self.pool, self.used, self.cursor = content, pool, used, cursor
    return h
end

-- Returns where the last row ends, its top and its height; nil without chips.
local function chips(self, list)
    if #list == 0 then return end
    local x, rowH = 0, 26 -- a row is as high as its highest chip
    for _, c in ipairs(list) do
        local chip = acquire(self, "chip", function()
            local f = CreateFrame("Frame", nil, self.content)
            T.Flat(f)
            f.icon = f:CreateTexture(nil, "OVERLAY"); f.icon:SetSize(14, 14); f.icon:SetPoint("LEFT", 7, 0)
            f.fs = f:CreateFontString(nil, "OVERLAY", "HousemateTag"); f.fs:SetJustifyH("LEFT"); f.fs:SetWordWrap(true)
            return f
        end)
        local srcKind = type(c[1]) == "string" and c[1]:match("^tag:(.+)$")
        T.Flat(chip, T.well, T.line)
        chip.fs:SetText(c[2])
        if srcKind then
            chip.fs:SetTextColor(T.Readable(T.TAG[srcKind] or T.text))
            chip.srcIcon = T.SetSourceIcon(chip.icon, srcKind, srcKind == "profession" and c[2] or nil)
        else
            chip.fs:SetTextColor(T.TextRGB(c[1] == "neutral" and T.text or c[1]))
        end
        chip.fs:ClearAllPoints()
        local iconW = 0
        if c[4] and T.SetStatusIcon(chip.icon, c[4]) then
            iconW = 17
        elseif srcKind and chip.srcIcon then
            iconW = 17
        elseif c[3] and T.HasAtlas(c[3]) then
            chip.icon:SetTexCoord(0, 1, 0, 1)
            chip.icon:SetAtlas(c[3]); chip.icon:Show(); iconW = 17
        else
            chip.icon:Hide()
        end
        chip.fs:SetPoint("LEFT", 8 + iconW, 0)
        chip.fs:SetWidth(0)
        local room = WIDTH - 18 - iconW
        if c[5] and chip.fs:GetUnboundedStringWidth() > room then chip.fs:SetText(c[5]) end
        local w, h = chip.fs:GetUnboundedStringWidth(), 26
        if w > room then -- still too long: more lines
            chip.fs:SetWidth(room); w = room
            h = math.max(26, math.ceil(chip.fs:GetStringHeight()) + 12)
        end
        w = w + 18 + iconW
        if x > 0 and x + w > WIDTH then x = 0; self.cursor = self.cursor + rowH + 6; rowH = 26 end
        rowH = math.max(rowH, h)
        chip:SetSize(w, h)
        chip:SetPoint("TOPLEFT", self.content, "TOPLEFT", x, -self.cursor)
        x = x + w + 6
    end
    local top = self.cursor
    self.cursor = top + rowH + 10
    return x - 6, top, rowH
end

-- The patch that added the decor: small, on the right of the status. A status too long to share its row moves
-- down a little, and the patch goes under the placement cost. y = the line under that cost.
local function patchNote(self, name, y, endX, top, rowH)
    if not name then return end
    local fs = acquire(self, "patch", function()
        local f = self.content:CreateFontString(nil, "OVERLAY", "HousemateLabel")
        f:SetJustifyH("RIGHT")
        return f
    end)
    fs:SetText("Patch " .. name)
    local h = fs:GetStringHeight()
    if endX and endX + 10 <= HEAD_W - fs:GetStringWidth() then
        y = top + (rowH - h) / 2
    elseif top and top < y + h + 6 then
        local down = y + h + 6 - top
        for i = 1, self.used.chip or 0 do
            local chip = self.pool.chip[i]
            local point, rel, relPoint, cx, cy = chip:GetPoint(1)
            chip:SetPoint(point, rel, relPoint, cx, cy - down)
        end
        self.cursor = self.cursor + down
    else
        self.cursor = math.max(self.cursor, y + h + 6)
    end
    fs:SetPoint("TOPRIGHT", self.content, "TOPLEFT", HEAD_W, -y)
end

---------------------------------------------------------------------------
-- Pieces of the answer
---------------------------------------------------------------------------
local function owned(info)
    return (info.totalNumStored or 0) + (info.remainingRedeemable or 0) + (info.totalNumPlaced or 0)
end

local function subjectOf(entry)
    -- whose answer: the character picked in the top bar, else the current character
    local w = ns.App.Warband(entry)
    local me, pick
    for _, x in ipairs(w) do
        if x.char.isMe then me = x end
        if x.char.key == ns.App.forKey then pick = x end
    end
    return pick or me, w
end

local function charName(x) return x.char.name or "" end

local function keyCost(res)
    local e = res and res.best
    if not e then return nil end
    for _, c in ipairs(e.costs) do if c.status == "short" then return c end end
    return e.costs[1]
end

local function amountText(c)
    if not (c and c.have and c.need) then return nil end
    if c.part.type == "money" then return T.Gold(c.have) .. " / " .. T.Gold(c.need) end
    return T.Number(c.have) .. " / " .. T.Number(c.need)
end


-- The quest still needed before a vendor sells it, as one place: { ids, during }.
-- nil when the quest itself gives the decor, or nothing is left to do.
local function questFirst(res)
    if not (res and res.best and res.best.offer.kind == "vendor") or res.verdict == "canGet" then return nil end
    local function open(list)
        for _, r in ipairs(list or {}) do
            if r.kind == "quest" and not r.isSource and r.ids and #r.ids > 0 and r.status ~= "met" then return r end
        end
    end
    local r = open(res.best.requirements) or open(res.listedConditions)
    return r and { ids = r.ids, text = r.text, during = res.best.offer.during } or nil
end

-- Offers to show together: vendors with the same requirements and price are one
-- list, so a requirement is said once and never looks like several quests.
local function offerGroups(res, anyOwn)
    local groups, bySig = {}, {}
    for _, e in ipairs(res.offers or {}) do
        local o = e.offer
        if o.kind ~= "note" and not (e.otherFaction and anyOwn) then
            local g
            if o.kind == "vendor" then
                local sig = { tostring(e.otherFaction), e.otherFaction and o.faction or "", tostring(o.hint) }
                for _, r in ipairs(e.requirements) do sig[#sig + 1] = (r.kind or "") .. (r.text or "") .. tostring(r.status) end
                for _, c in ipairs(e.costs) do sig[#sig + 1] = T.CostText(c) .. tostring(c.status) end
                for _, d in ipairs(o.details or {}) do sig[#sig + 1] = (d.kind or "") .. (d.name or "") end
                sig = table.concat(sig, "|")
                g = bySig[sig]
                if not g then g = { places = {}, seen = {} }; bySig[sig] = g; groups[#groups + 1] = g end
                for _, z in ipairs((o.zones and #o.zones > 0) and o.zones or { "" }) do
                    local key = (o.name or "") .. "|" .. z
                    if not g.seen[key] then
                        g.seen[key] = true
                        -- side = whose place it is; faction = who can buy there, nil when both can (the neighborhoods)
                        local side = (o.zoneFaction and o.zoneFaction[z]) or o.faction
                        g.places[#g.places + 1] = { name = o.name or "Vendor", zone = z, offer = o, at = #g.places, side = side, faction = not o.sellsToAll and side or nil }
                    end
                end
            else
                g = {}; groups[#groups + 1] = g
            end
            g[#g + 1] = e
        end
    end
    return groups
end

-- The other characters whose saved standing is enough for requirement r.
function ItemPanel.AltsWith(warband, sx, r)
    local out = {}
    for _, x in ipairs(warband or {}) do
        local st = x ~= sx and r.factionID and x.char.snap and x.char.snap.reaction and x.char.snap.reaction(r.factionID)
        if st and r.level and st >= r.level then out[#out + 1] = charName(x) end
    end
    return out
end

-- A vendor that sells it to another race only.
local function raceBlocked(e)
    for _, r in ipairs(e.requirements) do if r.kind == "race" and r.status == "short" then return true end end
    return false
end

-- how to get it: the offers this character can use, then one line for the other faction.
-- first = the quest shown above as step 1. Returns the way to the closest vendor.
local function howToGet(self, res, isOwned, first, who)
    local me = who and who.sx and who.sx.char.faction or UnitFactionGroup("player")
    local others, also = {}, {} -- only the other faction can buy there; the other neighborhood, where you can too
    local nearest
    -- if every offer is the other faction's, show them in full (with the faction) instead of one line
    local anyOwn = false
    for _, e in ipairs(res.offers or {}) do if not e.otherFaction and e.offer.kind ~= "note" then anyOwn = true end end
    local groups = offerGroups(res, anyOwn)
    for _, g in ipairs(groups) do
        if g.places and #g.places > 1 then
            local own, now = {}, {}
            -- an Endeavor vendor: the neighborhood that runs it, when one of yours does
            local id = ns.Endeavor.ForVendor(g.places[1].name, g.places[1].zone)
            if id then
                for _, p in ipairs(g.places) do
                    local at = ns.Endeavor.At(p.zone)
                    if at and at.id == id then now[#now + 1] = p end
                end
                if #now > 0 then g.places = now end
            end
            for _, p in ipairs(g.places) do if not p.side or p.side == me then own[#own + 1] = p end end
            if #own > 0 and #own < #g.places then
                for _, p in ipairs(g.places) do
                    if p.side and p.side ~= me then local to = p.faction and others or also; to[#to + 1] = p.name .. (p.zone ~= "" and (", " .. p.zone) or "") end
                end
                g.places = own
            end
            -- closest first
            for _, p in ipairs(g.places) do
                p.way = ns.Directions.ForOffer({ kind = "vendor", name = p.name, zones = p.zone ~= "" and { p.zone } or {}, zoneFaction = p.offer.zoneFaction, faction = p.offer.faction })
                p.effort = ns.Directions.Effort(p.way)
            end
            table.sort(g.places, function(a, b) if a.effort ~= b.effort then return a.effort < b.effort end return a.at < b.at end)
            for _, e in ipairs(g) do if e == res.best and not e.otherFaction and not raceBlocked(e) then nearest = g.places[1].way end end
        end
    end
    for _, e in ipairs(res.offers or {}) do
        if e.otherFaction and anyOwn then
            for _, z in ipairs((e.offer.zones and #e.offer.zones > 0) and e.offer.zones or { "" }) do
                others[#others + 1] = (e.offer.name or "") .. (z ~= "" and (", " .. z) or "")
            end
        end
    end
    -- an achievement listed as its own way to get it isn't repeated at the vendors
    local source = {}
    for _, e in ipairs(res.offers or {}) do if (e.offer.kind == "achievement" or e.offer.kind == "treasure") and e.offer.name then source[e.offer.name] = true end end
    if first then label(self, "vendor", "2. Then Buy It") end
    for gi, g in ipairs(groups) do
        local e = g[1]
        local o = e.offer
        if gi > 1 then gap(self, 4) end
        local srcMark = ""
        for _, r in ipairs(e.requirements) do
            if r.isSource then srcMark = r.status == "met" and (" " .. icon(T.ATLAS.owned)) or "" end
        end
        for _, r in ipairs(e.requirements) do
          if not r.isSource and not r.unlock and not ((r.kind == "achievement" or r.after == "treasure") and source[r.text or ""]) and not (first and r.kind == "quest" and r.text == first.text) then
            local mark = r.status == "met" and icon(T.ATLAS.owned) or (r.status == "short" and icon(T.ATLAS.lock) or "")
            local t = (r.kind == "quest" and "Quest: " or (r.kind == "achievement" and "Achievement: " or (r.kind == "endeavor" and "Endeavor: " or (r.kind == "class" and "Class: " or (r.kind == "covenant" and "Covenant: " or ""))))) .. (r.text or "")
            if r.kind == "endeavor" then
                local all, cur = ns.Endeavor.All(), ns.Endeavor.Running(r.endeavorID)[1]
                local place = cur and cur.zone and " in " .. cur.zone or ""
                if r.milestone and r.milestone > 0 then t = t .. " · Milestone " .. r.milestone end
                if r.status == "met" then t = t .. " · active" .. place
                elseif cur then
                    -- running, but this decor isn't on the vendor yet (or we can't tell)
                    t = t .. " · active" .. place .. ", " .. cur.reached .. " of " .. cur.last .. " Milestones reached"
                elseif #all > 0 then
                    local on = {}
                    for _, e in ipairs(all) do on[#on + 1] = e.title .. " is active in " .. (e.zone or "your neighborhood") end
                    t = t .. " · " .. table.concat(on, ", ") .. ". You can also buy it while visiting a neighborhood where this one is active." end
            end
            if r.kind == "race" then t = "Sold to " .. t .. " characters only" end
            if r.kind == "after" then t = T.AfterText(r) end
            if (r.kind == "reputation" or r.kind == "renown" or r.kind == "covenant") and r.standingText then t = t .. " · " .. r.standingText end
            local alts = r.charSpecific and not isOwned
            if alts then mark = T.ICON.warn .. " " end
            text(self, mark .. t, "HousemateBody", 0, alts and "warn" or (r.status == "short" and "restrict" or nil))
            if alts then
                -- the first half only when the chip at the top doesn't say it
                text(self, ((who and who.chipSays) and "" or T.CHAR_REP .. ". ") .. T.CHECK_ALTS, "HousemateSmall", 0, "warn")
                local names = ItemPanel.AltsWith(who and who.warband, who and who.sx, r)
                if #names > 0 then text(self, icon(T.ATLAS.owned) .. table.concat(names, ", ") .. (#names > 1 and " have it" or " has it"), "HousemateSmall", 0, "good") end
            end
          end
        end
        local zones = table.concat(o.zones or {}, ", ")
        if e.otherFaction and o.faction then zones = (zones ~= "" and (zones .. " · ") or "") .. o.faction end
        if o.kind == "vendor" then
            if #g.places > 1 then text(self, "Sold by any of these vendors:", "HousemateSmall", 0, T.muted) end
            for _, p in ipairs(g.places) do
                -- the faction only when it isn't yours
                local f = p.faction and p.faction ~= me and p.faction or nil
                -- one vendor: name and place on two lines beside the portrait; several: a line each
                local one = #g.places == 1
                local where = (one and T.ZoneText(p.zone) or p.zone) .. (f and ((p.zone ~= "" and " · " or "") .. f) or "")
                local size, top = one and 40 or 24, self.cursor
                local face = acquire(self, one and "face" or "smallface", function() return T.Portrait(self.content, size) end)
                face:SetPoint("TOPLEFT", self.content, "TOPLEFT", 0, -top); face:SetVendor(p.name, p.zone)
                local name = icon(f and T.ATLAS[f]) .. "|cff" .. T.text .. p.name .. "|r"
                if one then
                    self.cursor = top + 2
                    text(self, name, "HousemateBody", size + 10)
                    if where ~= "" then text(self, where, "HousemateSmall", size + 10, T.muted) end
                    if p.offer.sellsToAll then text(self, "Who can buy: Both factions", "HousemateSmall", size + 10, T.muted) end
                else
                    self.cursor = top + 4
                    text(self, name .. (where ~= "" and ("  |cff" .. T.muted .. where .. "|r") or ""), "HousemateBody", size + 8)
                end
                self.cursor = math.max(self.cursor, top + size + 6)
            end
        elseif o.kind == "shop" or o.kind == "promotion" then
            text(self, T.KIND[o.kind] .. (o.name and (": " .. o.name) or ""), "HousemateBody")
        elseif o.kind == "drop" then
            text(self, (T.KIND[o.kind] or o.kind) .. ": " .. (o.name or ""), "HousemateBody")
            local where = ItemPanel.Where(o)
            if where then text(self, where, "HousemateSmall", 0, T.muted) end
        elseif o.kind == "profession" then
            text(self, T.ProfessionText((T.KIND[o.kind] or o.kind) .. ": " .. (o.name or "")), "HousemateBody")
            text(self, "Craft it, or buy it on the Auction House", "HousemateSmall", 0, T.muted)
        else
            text(self, (T.KIND[o.kind] or o.kind) .. ": " .. (o.name or "") .. srcMark .. (zones ~= "" and ("  |cff" .. T.muted .. zones .. "|r") or ""), "HousemateBody")
        end
        for _, d in ipairs(o.details or {}) do text(self, (T.KIND[d.kind] or d.kind) .. ": " .. (d.name or ""), "HousemateSmall", 0, T.muted) end
        for _, c in ipairs(e.costs) do
            local lead = isOwned and "Another costs " or ""
            local mark = c.status == "met" and (" " .. icon(T.ATLAS.owned)) or ""
            local have = (not isOwned and c.status == "short" and c.have) and amountText(c) or nil
            text(self, lead .. T.CostText(c) .. mark, "HousemateBody", 0, nil, have)
        end
        if o.hint then text(self, o.hint, "HousemateSmall", 0, T.muted) end
    end
    if #also > 0 then text(self, "Also sold by " .. table.concat(also, " · "), "HousemateSmall", 0, T.muted) end
    if #others > 0 then
        local f = me == "Horde" and "Alliance" or "Horde"
        -- the same vendor can be listed twice: say each place once
        local seen, uniq = {}, {}
        for _, o in ipairs(others) do if not seen[o] then seen[o] = true; uniq[#uniq + 1] = o end end
        text(self, icon(T.ATLAS[f]) .. f .. " characters can buy it from " .. table.concat(uniq, " · "), "HousemateSmall", 0, T.muted)
    end
    return nearest
end

-- How to start the quest this decor still needs: who gives it, where, and the next
-- quest of its storyline for this character. first = it comes before buying (step 1).
-- Returns { steps, spot } or nil, and whether the section was shown.
function ItemPanel:QuestStart(res, sx, first)
    if not (ns.QuestStart and sx) or res.verdict == "canGet" then return nil end
    local ids = first and first.ids
    for own = 1, 2 do -- your own faction's way first
        for _, e in ipairs(res.offers or {}) do
            if not ids and (own == 2 or not e.otherFaction) then
                for _, r in ipairs(e.requirements) do
                    if r.kind == "quest" and r.ids and #r.ids > 0 and r.status ~= "met" then ids = r.ids; break end
                end
            end
        end
    end
    for _, r in ipairs(res.listedConditions or {}) do
        if not ids and r.kind == "quest" and r.ids and #r.ids > 0 and r.status ~= "met" then ids = r.ids end
    end
    if not ids then return nil end
    local c = sx.char
    local faction = (c.snap and c.snap.faction) or c.faction or UnitFactionGroup("player")
    local q = ns.QuestStart.For(ids, faction, c.isMe or false, c.snap and c.snap.questDone)
    if not q then return nil end
    faction = q.otherFaction or faction
    local st = q.next
    rule(self)
    label(self, "quest", first and (first.during and "1. Accept the Quest" or "1. Do the Quest First") or "How to Start the Quest", q.otherFaction)
    local need = ns.QuestStart.Title(q.quest.id) or (first and first.text) or ""
    if first then text(self, icon(T.ATLAS.lock) .. "Quest: " .. need, "HousemateBody", 0, "restrict")
    elseif q.next == q.quest then text(self, need, "HousemateBody") end
    if q.onlyFor then text(self, "Only for: " .. q.onlyFor, "HousemateBody", 0, "restrict") end
    if q.next ~= q.quest then
        text(self, q.line .. " storyline · " .. q.count .. " of " .. q.total .. " quests done", "HousemateSmall", 0, T.muted)
        text(self, (q.count == 0 and "Start with: " or "Next quest: ") .. (ns.QuestStart.Title(st.id) or ""), "HousemateBody")
    end
    if q.active then
        text(self, "It's in your quest log. Follow it from there.", "HousemateBody", 0, T.muted)
        return nil, true
    end
    -- a starting zone: nobody can travel there
    local newRace = st.spot and ns.Corrections.startingZone[st.spot.map]
    if newRace then
        local race = ns.RaceName(newRace)
        text(self, "It's in the " .. race .. " starting zone. Only a new " .. race .. " character can do it, before leaving that zone.", "HousemateBody")
        return nil, true
    end
    local steps, spot, zone = ns.QuestStart.Directions(st, faction)
    local where = zone and zone ~= "" and (", " .. zone) or ""
    if st.how == "own" then text(self, "Offered on its own" .. where, "HousemateBody")
    elseif st.how == "map" then text(self, "Picked at the Scouting Map" .. where, "HousemateBody")
    elseif st.giver then text(self, "Get it from " .. st.giver .. where, "HousemateBody")
    elseif where ~= "" then text(self, "Starts in " .. zone, "HousemateBody") end
    if st.how then return nil, true end
    if steps and #steps > 0 then
        for _, line in ipairs(ns.Directions.Lines(steps)) do text(self, line, "HousemateBody") end
        self.pinLoc, self.pinLabel = spot, "Pin Quest"
        return { steps = steps, spot = spot }, true
    end
    return nil, true
end

-- Where the storyline behind an achievement starts, when it's what's left to do.
function ItemPanel:AchievementStart(res, sx)
    if not sx or res.verdict == "canGet" then return nil end
    local c = sx.char
    local faction = (c.snap and c.snap.faction) or c.faction or UnitFactionGroup("player")
    for _, e in ipairs(res.offers or {}) do
        for _, r in ipairs(e.requirements) do
            for _, id in ipairs(r.kind == "achievement" and r.status ~= "met" and r.ids or {}) do
                local a = ns.Corrections.achievementStart[id]
                a = a and a[faction]
                if a then
                    rule(self)
                    label(self, "achievement", "How to Start the Achievement")
                    local done = c.snap and c.snap.questDone and c.snap.questDone(a.quest)
                    local on = c.isMe and C_QuestLog.IsOnQuest and C_QuestLog.IsOnQuest(a.quest)
                    if done or on then
                        text(self, "You've started its storyline. Follow it from your quest log.", "HousemateBody", 0, T.muted)
                        return nil, true
                    end
                    local info = C_Map.GetMapInfo(a.map)
                    local zone = info and info.name or ""
                    text(self, "Start with: " .. (ns.QuestStart.Title(a.quest) or a.title), "HousemateBody")
                    text(self, "Get it from " .. a.giver .. (zone ~= "" and (", " .. zone) or ""), "HousemateBody")
                    local steps, spot = ns.Directions.Steps({ map = a.map, x = a.x, y = a.y }, zone, a.giver, faction)
                    for _, line in ipairs(ns.Directions.Lines(steps)) do text(self, line, "HousemateBody") end
                    self.pinLoc, self.pinLabel = spot, "Pin Quest"
                    return { steps = steps, spot = spot }, true
                end
            end
        end
    end
end

local LEARN = { drop = "a drop", fishing = "fishing", treasure = "a treasure", quest = "a quest", discovery = "a discovery while crafting", auction = "the Auction House" }
-- The data file's "learn" text as lines a player can read, plus the place of a
-- recipe vendor. Vendors only the other faction can use come last, labeled.
-- vendors = { { name, zone, mapID, x, y, faction }, ... } (recipe.vendors in the data file)
function ItemPanel.LearnFrom(learn, prof, vendors)
    local lines, ways, own, other, spot = {}, {}, {}, {}, nil
    local mine = UnitFactionGroup("player") == "Horde" and "H" or "A"
    for part in ((learn or "") .. ";"):gmatch("%s*(.-)%s*;") do
        local trainer = part:match("^Trainer %((.+)%)$")
        local vendor = part:match("^Recipe Vendor: (.-)%s*%(NPC:%d+%)$")
        if trainer then lines[#lines + 1] = "Learn it from " .. ((prof or ""):find("^[AEIOU]") and "an " or "a ") .. (prof or "profession") .. " trainer (" .. trainer:gsub("^The ", "") .. ")"
        elseif vendor then
            local known = false
            for _, p in ipairs(vendors or {}) do if p.name == vendor then
                known = true
                local f = p.faction
                local t = vendor .. (p.zone ~= "" and (", " .. p.zone) or "")
                if (f == "A" or f == "H") and f ~= mine then other[#other + 1] = t
                else
                    own[#own + 1] = t
                    if not spot and p.mapID and p.x then spot = { loc = { map = p.mapID, x = p.x, y = p.y, f = f, pin = p.pin, place = p.place }, name = vendor } end
                end
            end end
            if not known then own[#own + 1] = vendor end
        elseif LEARN[part] then ways[#ways + 1] = LEARN[part] end
    end
    if #ways > 0 then lines[#lines + 1] = "The recipe comes from " .. table.concat(ways, " or ") end
    if #own > 0 then lines[#lines + 1] = "Recipe sold by " .. table.concat(own, " · ") end
    if #other > 0 then lines[#lines + 1] = (mine == "H" and "Alliance" or "Horde") .. " characters can buy the recipe from " .. table.concat(other, " · ") end
    return lines, spot
end

-- How a crafted item is made: profession and skill, where the recipe comes
-- from, and the materials (counts from the game). From the data file.
local function crafting(self, entry)
    local rec = ns.Database and ns.Database.Get(entry.recordID)
    rec = rec and rec.recipe
    local mats = {}
    for _, m in ipairs(rec and rec.reagents or {}) do mats[#mats + 1] = { m.id, m.qty, m.name } end
    if rec and rec.prof and rec.prof ~= "" then
        rule(self)
        label(self, "recipe", "Recipe")
        -- profession and skill, unless Blizzard's own line above already says them
        local said = false
        for _, o in ipairs(entry.fixed and entry.fixed.offers or {}) do if o.kind == "profession" then said = true end end
        if not said then
            local tier = rec.tier and rec.tier ~= "" and rec.tier:gsub("%s*/%s*", " or ") or rec.prof
            local skill = tonumber(rec.skill)
            text(self, T.ProfessionText(tier .. (skill and skill > 0 and (" (" .. skill .. ")") or "")), "HousemateBody")
        end
        local lines, spot = ItemPanel.LearnFrom(rec.learn, rec.prof, rec.vendors)
        for _, l in ipairs(lines) do text(self, l, "HousemateSmall", 0, T.muted) end
        -- nowhere else to go: the pin button leads to the recipe vendor
        if spot and not self.pinLoc and owned(entry.info) == 0 then self.pinLoc, self.pinLabel, self.pinName = spot.loc, "Pin Recipe", spot.name end
    end
    if #mats == 0 then return end
    rule(self)
    label(self, "materials", "Materials")
    for _, m in ipairs(mats) do
        local id, qty = m[1], m[2] or 1
        local have = 0
        local ok, n = pcall(C_Item.GetItemCount, id, true, false, true, true)
        if ok and n then have = n end
        local name = T.ItemName(id) or m[3] or "..."
        local ic = C_Item.GetItemIconByID and C_Item.GetItemIconByID(id)
        local mark = have >= qty and icon(T.ATLAS.owned) or icon(T.ATLAS.lock)
        text(self, (ic and ("|T" .. ic .. ":16|t ") or "") .. name, "HousemateBody", 0, nil, T.Number(have) .. " / " .. qty .. " " .. mark)
    end
    text(self, "Counts your bags, bank and Warband Bank", "HousemateSmall", 0, T.muted)
end

---------------------------------------------------------------------------
-- Render
---------------------------------------------------------------------------
function ItemPanel:Render()
    local entry = self.entry
    releaseAll(self)
    self.cursor = 0
    if not entry then
        inHead(self, releaseAll)
        self.preview:Hide(); self.head:Hide(); self.headLine:Hide()
        for _, b in pairs(self.buttons) do b:Hide() end
        if self.copyName then self.copyName:Hide() end
        if self.heart then self.heart:Hide() end
        -- centered in the panel
        local fs = acquire(self, "empty", function()
            local f = self.frame:CreateFontString(nil, "OVERLAY", "HousemateBody")
            f:SetJustifyH("CENTER"); f:SetPoint("CENTER", self.frame, "CENTER", 0, 0)
            return f
        end)
        fs:SetPoint("CENTER", self.frame, "CENTER", 0, 0)
        fs:SetText("Select decor to see how to get it."); fs:SetTextColor(T.RGB(T.muted))
        self.content:SetHeight(1)
        return
    end
    if self.scrolledFor ~= entry.recordID then -- another decor starts at the top
        self.scrolledFor = entry.recordID
        if self.scroll then self.scroll:SetVerticalScroll(0) end
    end
    ns.App.RefreshInfo(entry) -- counts as they are now
    local info = entry.info
    self.vendorLoc, self.pinLoc, self.pinName = nil, nil, nil
    local sx, w = subjectOf(entry)
    local res = sx and sx.res
    local isOwned = owned(info) > 0

    -- the answer, in 1 or 2 chips
    local list, extra = {}, nil
    local altCan = {}
    local chipSays = false -- the chip already says "Character-specific reputation"
    for _, x in ipairs(w) do
        if x ~= sx and x.res.verdict == "canGet" then altCan[#altCan + 1] = x end
    end
    if isOwned then
        list[#list + 1] = { "good", "Collected " .. owned(info), nil, "collected" }
        local placed, stored = info.totalNumPlaced or 0, (info.totalNumStored or 0) + (info.remainingRedeemable or 0)
        if placed + stored > 0 then list[#list + 1] = { "neutral", "Placed: " .. T.Number(placed) .. " · Storage: " .. T.Number(stored) } end
    elseif res then
        local v = res.verdict
        local who = sx.char.name or ""
        -- the same word as the tile and the other tabs, then the ways to get it
        local b = sx.char.key == ns.App.Picked().key and ns.Browser.Bucket(entry)
        local said = b == "others" or b == "close" or b == "cantYet"
        if said then list[#list + 1] = { T.STATUS[b].color, T.STATUS[b].label, nil, b } end
        if v == "canGet" then
            list[#list + 1] = { "good", "Can Get Now · " .. who, nil, "canNow" }
        elseif v == "otherFaction" then
            list[#list + 1] = { "neutral", res.best.offer.faction .. " Only", T.ATLAS[res.best.offer.faction] }
            if #altCan > 0 then list[#list + 1] = { "good", "Can Get Now · " .. charName(altCan[1]), nil, "canNow" }; extra = "best" end
        elseif v == "eventOnly" then
            list[#list + 1] = { "neutral", "Only during " .. res.best.event.label, T.ATLAS.clock }
            local covered = true
            for _, c in ipairs(res.best.costs) do if c.status ~= "met" then covered = false end end
            if covered and #res.best.costs > 0 then list[#list + 1] = { "good", "Price covered" } end
            extra = "event"
        elseif v == "short" then
            local k, t, alts, brief = longShort(res)
            chipSays = alts == true
            -- the same status as the tile and the other tabs: Close only from half the price
            local st = not alts and ((sx.char.key == ns.App.Picked().key and ns.Browser.Bucket(entry) == "close") and "close" or "cantYet") or nil
            list[#list + 1] = { st == "cantYet" and "restrict" or k, t, nil, not said and st or nil, brief }
            if #altCan > 0 then list[#list + 1] = { "good", "Can Get Now · " .. charName(altCan[1]), nil, "canNow" }; extra = "best"
            else extra = "closest" end
        elseif v == "shop" then
            local k = (res.best and res.best.offer.kind) or "shop"
            list[#list + 1] = { "tag:" .. k, T.KIND[k] or "Shop" }
        elseif v == "priceOkUnchecked" then
            chipSays = charRep(res.best) ~= nil
            list[#list + 1] = chipSays and { "warn", T.ICON.warn .. " " .. T.CHAR_REP } or { "good", "Price covered" }
        else
            -- one chip per way to get it, each in its source colour
            local seen = {}
            for _, e in ipairs(res.offers or {}) do
                local k = e.offer.kind
                if k ~= "note" and not seen[k] then
                    seen[k] = true
                    local label = T.KIND[k] or k
                    if k == "profession" and e.offer.name then
                        for _, p in ipairs({ "Alchemy", "Blacksmithing", "Cooking", "Enchanting", "Engineering", "Inscription", "Jewelcrafting", "Leatherworking", "Tailoring" }) do
                            if e.offer.name:find(p, 1, true) then label = p end
                        end
                    end
                    list[#list + 1] = { "tag:" .. k, label }
                end
            end
        end
    end
    -- the header: what it is and where you stand
    local headH = inHead(self, function()
        releaseAll(self)
        -- name, placement cost on the right (Blizzard's house icon string)
        local cost = T.PlacementCost(info.placementCost or 0)
        local nameTop = self.cursor
        local nameFS = text(self, T.QualityHex(info.quality) .. (info.name or "") .. "|r", "HousemateLarge", 0, nil)
        nameFS:SetWidth(HEAD_W - 84); self.cursor = nameTop + nameFS:GetStringHeight() + 5
        if not self.copyName then self.copyName = T.CopyButton(self.content) end
        self.copyName:ClearAllPoints()
        self.copyName:SetPoint("TOPRIGHT", self.content, "TOPLEFT", HEAD_W, -(nameTop + 1))
        self.copyName:SetScript("OnClick", function() T.Copy(info.name or "") end)
        self.copyName:Show()
        if not self.heart then self.heart = T.NameHeart(self.content) end
        self.heart:ClearAllPoints(); self.heart:SetPoint("RIGHT", self.copyName, "LEFT", -6, 0)
        self.heart:SetDecor(entry)
        local metaTop = self.cursor
        local costFS = acquire(self, "cost", function()
            local f = self.content:CreateFontString(nil, "OVERLAY", "HousemateBody")
            f:SetJustifyH("RIGHT")
            return f
        end)
        costFS:SetText(cost)
        costFS:SetPoint("TOPRIGHT", self.content, "TOPLEFT", HEAD_W, -metaTop)
        local meta = { T.SIZE[info.size] and "Size: " .. T.SIZE[info.size] }
        local exp = ns.Browser and ns.Browser.ExpansionName and ns.Browser.ExpansionName(entry)
        if exp then meta[#meta + 1] = "Expansion: " .. exp end
        if info.canCustomize then meta[#meta + 1] = "Dyeable" end
        -- Blizzard's own words for where it can go
        if info.isAllowedOutdoors == false then meta[#meta + 1] = HOUSING_DECOR_ONLY_PLACEABLE_INSIDE or "Only placeable inside" end
        if info.isAllowedIndoors == false then meta[#meta + 1] = HOUSING_DECOR_ONLY_PLACEABLE_OUTSIDE or "Only placeable outside" end
        local metaFS = text(self, table.concat(meta, " · "), "HousemateSmall", 0, T.muted)
        metaFS:SetWidth(HEAD_W - 70); self.cursor = metaTop + metaFS:GetStringHeight() + 5
        gap(self, 6)
        patchNote(self, ns.Database.PatchName(entry.recordID), metaTop + costFS:GetStringHeight() + 4, chips(self, list))
    end)
    self.head:SetHeight(headH + 4); self.head:Show(); self.headLine:Show()
    -- a low window: the picture gets smaller, so the text keeps its room
    self.preview:SetHeight(math.max(110, math.min(PREVIEW_H, self.frame:GetHeight() - headH - 280)))
    self.preview:ShowItem(info); self.preview:Show()

    -- progress toward the price, same bar as the catalog tile, numbers in the same color
    if not isOwned and res then
        local _, _, p = ItemPanel.Badge(res)
        local k = keyCost(res)
        if p and k and k.have and k.need then
            local bar = acquire(self, "bar", function() return T.Bar(self.content, 6) end)
            bar:SetPoint("TOPLEFT", self.content, "TOPLEFT", 0, -(self.cursor + 6))
            bar:SetWidth(WIDTH - 120)
            bar:SetProgress(p)
            local num = acquire(self, "rtext", function()
                local f = self.content:CreateFontString(nil, "OVERLAY", "HousemateBody")
                f:SetJustifyH("LEFT"); f:SetWordWrap(true)
                return f
            end)
            num:SetFontObject("HousemateBold"); num:SetWidth(112); num:SetJustifyH("RIGHT")
            num:SetPoint("TOPRIGHT", self.content, "TOPLEFT", WIDTH, -self.cursor)
            num:SetText(amountText(k) or ""); num:SetTextColor(T.TextRGB(T.ProgressColor(p)))
            self.cursor = self.cursor + 24
        end
    end

    -- how to get it
    -- (a quest the vendor waits for comes first, as step 1)
    local first, quest, shown, nearest = questFirst(res), nil, nil, nil
    if first then
        quest, shown = self:QuestStart(res, sx, first)
        if not shown then first = nil end
    end
    if res then
        rule(self)
        for _, r in ipairs(res.listedConditions or {}) do
          if not (first and r.kind == "quest" and r.text == first.text) then
            local mark = r.status == "met" and icon(T.ATLAS.owned) or (r.status == "short" and icon(T.ATLAS.lock) or "")
            text(self, mark .. (T.REQ[r.kind] or r.kind) .. ": " .. (r.text or ""), "HousemateBody", 0, r.status == "short" and "restrict" or nil)
          end
        end
        nearest = howToGet(self, res, isOwned, first, { sx = sx, warband = w, chipSays = chipSays })
    end

    -- directions to the best source with a place: yours first, else the other
    -- faction's (labeled). Same steps as the Vendors tab.
    if not first and not isOwned and res then
        quest, shown = self:QuestStart(res, sx)
        if not shown then quest, shown = self:AchievementStart(res, sx) end
    end
    if not quest and res and ns.Directions then
        local to = nearest
        local function try(test, any)
            if to then return end
            for _, e in ipairs(res.offers or {}) do
                local r = test(e) and ns.Directions.ForOffer(e.offer)
                if r and (any or not r.faction) then to = r; return end
            end
        end
        -- a treasure the vendor waits for comes before the vendor
        local after = res.best and res.best.offer.after == "treasure" and not isOwned
        if after then to = nil; try(function(e) return e.offer.kind == "treasure" end) end
        -- (never to a vendor that sells it to another race only)
        try(function(e) return e == res.best and not e.otherFaction and not raceBlocked(e) end)
        try(function(e) return not e.otherFaction and e.offer.kind == "vendor" and not raceBlocked(e) end)
        try(function(e) return not e.otherFaction and not raceBlocked(e) end)
        try(function(e) return not raceBlocked(e) end, true)
        -- the only place sells it to another race: the way there, labeled for that race
        local forRace
        if not to then
            try(raceBlocked, true)
            for _, e in ipairs(to and res.offers or {}) do if raceBlocked(e) then forRace = ns.RaceNames(e.offer.races); break end end
        end
        if to then
            self.pinName = to.name
            self.pinLoc, self.pinLabel = to.spot, to.name and "Pin Vendor" or "Pin Entrance"
            if not to.faction then self.vendorLoc = to.spot end
            rule(self)
            -- name the character only when we're sure it can get it now
            label(self, "directions", "Directions", forRace or to.faction or (not isOwned and sx.char.isMe and res.verdict == "canGet" and UnitName("player")) or nil)
            for _, line in ipairs(ns.Directions.Lines(to.steps)) do text(self, line, "HousemateBody") end
        end
    end

    -- one extra section, only when it helps
    if not isOwned and res then
        local e = res.best
        local shortReq, questReq
        for _, r in ipairs(e and e.requirements or {}) do
            if r.status == "short" then shortReq = r end
            if r.kind == "quest" and r.ids then questReq = r end
        end
        if extra == "best" then
            rule(self); label(self, "character", "Best Character")
            for i, x in ipairs(altCan) do
                if i > 4 then break end
                text(self, icon(T.ATLAS.owned) .. charName(x), "HousemateBody", 0, nil, amountText(keyCost(x.res)))
            end
        elseif shortReq and shortReq.kind == "reputation" and shortReq.factionID then
            local shared = ns.Live.api.isAccountWideRep(shortReq.factionID) == true
            rule(self); label(self, "progress", shared and "Reputation" or "Reputation by Character")
            for i, x in ipairs(w) do
                if shared and i > 1 then break end
                local st = x.char.snap and x.char.snap.reaction and x.char.snap.reaction(shortReq.factionID)
                if st then text(self, shared and "Warband" or charName(x), "HousemateBody", 0, nil, ns.StandingName(shortReq.factionID, st)) end
            end
        elseif questReq then
            -- who finished the quest: the decor is unlocked for them
            rule(self); label(self, "quest", "Quest Done On")
            local any = false
            for _, x in ipairs(w) do
                local done = false
                for _, id in ipairs(questReq.ids) do if x.char.snap.questDone and x.char.snap.questDone(id) then done = true end end
                if done then any = true; text(self, icon(T.ATLAS.owned) .. charName(x)) end
            end
            if not any then text(self, "None of your characters yet", "HousemateBody", 0, T.muted) end
        elseif extra == "closest" then
            local k = keyCost(res)
            if k and k.status == "short" and k.part and (k.part.type == "currency" or k.part.type == "money" or k.part.type == "item") then
                local rows = {}
                for _, x in ipairs(w) do
                    local c = keyCost(x.res)
                    if c and c.have and c.need then rows[#rows + 1] = { x = x, have = c.have, c = c } end
                end
                table.sort(rows, function(a, b) return a.have > b.have end)
                if #rows > 0 then
                    rule(self); label(self, "character", "Closest Character")
                    for i = 1, math.min(3, #rows) do text(self, charName(rows[i].x), "HousemateBody", 0, nil, amountText(rows[i].c)) end
                end
            end
        elseif extra == "event" and e and e.event then
            rule(self); label(self, "event", "When")
            if e.event.next then
                text(self, "Next: " .. ns.Events.FormatTime(e.event.next))
                local b = acquire(self, "clock", function()
                    local x = CreateFrame("Button", nil, self.content); x:SetHeight(18)
                    x.fs = x:CreateFontString(nil, "OVERLAY", "HousemateMuted"); x.fs:SetPoint("LEFT")
                    x:SetScript("OnEnter", function(s) s.fs:SetTextColor(T.RGB(T.LINK)) end)
                    x:SetScript("OnLeave", function(s) s.fs:SetTextColor(T.RGB(T.muted)) end)
                    x:SetScript("OnClick", function() ns.Events.UseRealmTime(not ns.Events.UseRealmTime()); self:Render() end)
                    return x
                end)
                b.fs:SetTextColor(T.RGB(T.muted))
                b.fs:SetText(ns.Events.ClockName() .. " · show " .. (ns.Events.UseRealmTime() and "local time" or "realm time"))
                b:SetWidth(b.fs:GetStringWidth() + 4)
                b:SetPoint("TOPLEFT", self.content, "TOPLEFT", 0, -self.cursor)
                self.cursor = self.cursor + 22
            else text(self, "Not in the calendar yet", "HousemateBody", 0, T.muted) end
        end
    end

    -- crafted decor: the recipe and its materials
    crafting(self, entry)

    -- actions
    gap(self, 10)
    self:Actions(entry)
    self.content:SetHeight(self.cursor + 8)
end

function ItemPanel:Actions(entry)
    local id = entry.recordID
    local x = 0
    local function add(key, label, primary, width, onClick)
        local b = self.buttons[key]
        if not b then
            b = ns.theme:CreateButton(self.content, { text = label, width = width, height = 28 })
            b.label:SetFont(STANDARD_TEXT_FONT, 12, "")
            self.buttons[key] = b
        end
        b:SetText(label)
        b:SetKind(primary and "primary" or "secondary") -- the only solid button in the Catalog
        b:ClearAllPoints()
        b:SetPoint("TOPLEFT", self.content, "TOPLEFT", x, -self.cursor)
        b:SetScript("OnClick", onClick)
        b:Show()
        x = x + width + 8
    end
    for _, b in pairs(self.buttons) do b:Hide() end
    -- only decor you don't have yet; collected decor stays on the list until you remove it
    -- the violet button is the best next step: go there when you can get it now, else save it
    local have = owned(entry.info) > 0
    local go = not have and self.pinLoc ~= nil and ns.App.Bucket(entry) == "canNow"
    local saved = ns.App.later and ns.App.later[id]
    if saved then add("later", "Remove from Saved", false, 136, function() ns.App.ToggleLater(id) end)
    elseif not have then add("later", "Save for Later", not go, 136, function() ns.App.ToggleLater(id) end) end
    local CT = C_ContentTracking
    if CT and Enum.ContentTrackingType and CT.IsTrackable(Enum.ContentTrackingType.Decor, id) then
        local tracking = CT.IsTracking(Enum.ContentTrackingType.Decor, id)
        local loc, name = self.vendorLoc, self.pinName
        add("track", tracking and "Untrack" or "Track", false, 84, function()
            local starting = not CT.IsTracking(Enum.ContentTrackingType.Decor, id)
            -- the same call Blizzard's catalog makes
            if Blizzard_HousingCatalogUtil and Blizzard_HousingCatalogUtil.TrackHousingDecorID then
                Blizzard_HousingCatalogUtil.TrackHousingDecorID(id)
            elseif CT.IsTracking(Enum.ContentTrackingType.Decor, id) then
                CT.StopTracking(Enum.ContentTrackingType.Decor, id, Enum.ContentTrackingStopType.Manual)
            else
                CT.StartTracking(Enum.ContentTrackingType.Decor, id)
            end
            -- Blizzard picks which vendor to point at, sometimes the other
            -- faction's. Point the arrow at your own faction's vendor instead.
            if starting and loc then C_Timer.After(0.1, function() ns.Directions.Track(loc, name) end) end
            C_Timer.After(0.2, function() self:Render() end)
        end)
    end
    if self.pinLoc then
        local loc, name = self.pinLoc, self.pinName
        add("pin", self.pinLabel, go, 104, function() ns.Directions.Track(loc, name) end)
    end
    self.cursor = self.cursor + 30
    -- something looks wrong? one click gives a report to paste on GitHub
    local link = acquire(self, "report", function()
        local b = ns.theme:CreateButton(self.content, { kind = "text", text = "Report a Problem", height = 22 })
        b.label:SetFont(STANDARD_TEXT_FONT, 13, "")
        b:SetWidth(math.ceil(b.label:GetUnboundedStringWidth()) + 12)
        return b
    end)
    link:SetPoint("TOPLEFT", self.content, "TOPLEFT", -6, -(self.cursor + 22)) -- the label starts at the edge
    local entry = self.entry
    link:SetScript("OnClick", function() T.Report("item", ns.ErrorLog.ItemReport(entry), entry.info.name) end)
    self.cursor = self.cursor + 48
end

function ItemPanel:SetEntry(entry)
    self.entry = entry
    ItemPanel.current = self
    self:Render()
end

function ItemPanel.Create(parent)
    local self = setmetatable({ pool = {}, used = {}, buttons = {} }, { __index = ItemPanel })
    local frame = CreateFrame("Frame", nil, parent)
    T.Flat(frame, T.panel, T.line, 12)
    self.frame = frame

    -- the header stays in view: name, size, expansion, placement cost and status
    self.head = CreateFrame("Frame", nil, frame)
    self.head:SetPoint("TOPLEFT", 14, -14); self.head:SetPoint("RIGHT", frame, "RIGHT", -14, 0)
    self.headPool, self.headUsed = {}, {}
    self.headLine = T.Divider(frame); self.headLine:SetPoint("TOPLEFT", self.head, "BOTTOMLEFT", 0, 0); self.headLine:SetPoint("RIGHT", frame, "RIGHT", -14, 0)
    -- the same preview as in Vendors and Reputation
    local preview = ItemPanel.NewPreview(frame, PREVIEW_H)
    preview:SetPoint("TOPLEFT", self.headLine, "BOTTOMLEFT", 0, -12); preview:SetPoint("RIGHT", frame, "RIGHT", -14, 0)
    self.preview = preview

    -- text below
    local scroll = CreateFrame("ScrollFrame", nil, frame, "ScrollFrameTemplate")
    scroll:SetPoint("TOPLEFT", preview, "BOTTOMLEFT", 0, -12)
    scroll:SetPoint("BOTTOMRIGHT", -26, 10)
    local content = CreateFrame("Frame", nil, scroll)
    content:SetSize(WIDTH, 10)
    scroll:SetScrollChild(content)
    self.content, self.scroll = content, scroll
    self:Render()
    return self
end

ItemPanel.WIDTH = WIDTH + 24 + 26

-- A standalone 3D preview (used by Vendors and Reputation): Blizzard's model
-- scene with turn / zoom / reset controls, the icon when there's no model.
function ItemPanel.NewPreview(parent, height)
    local pv = CreateFrame("Frame", nil, parent)
    T.Flat(pv, T.tile, T.frame, 8)
    pv:SetHeight(height or 200)
    local okS, scene = pcall(CreateFrame, "ModelScene", nil, pv, "PanningModelSceneMixinTemplate")
    if okS and scene then
        scene:SetPoint("TOPLEFT", 1, -1); scene:SetPoint("BOTTOMRIGHT", -1, 30)
        pv.scene = scene
        -- Blizzard's camera distance suits a square picture; ours is wide and low, so start farther back.
        function pv:Frame()
            local cam = scene:GetActiveCamera()
            local w, h = scene:GetSize()
            if not (cam and cam.SetZoomDistance and cam:GetZoomDistance() and h > 0) then return end
            cam:SetZoomDistance(math.min(cam:GetMaxZoomDistance(), cam:GetZoomDistance() * math.max(1, math.min(1.8, w / h))))
            cam:SnapAllInterpolatedValues(); cam:UpdateCameraOrientationAndPosition()
        end
        scene:SetResetCallback(function() pcall(pv.Frame, pv) end) -- the Reset button under the picture
        local okC, controls = pcall(CreateFrame, "Frame", nil, pv, "ModelSceneControlFrameTemplate")
        if okC and controls then
            controls:SetPoint("BOTTOM", 0, 6)
            pcall(controls.SetModelScene, controls, scene)
            pv.controls = controls
        end
    end
    pv.icon = pv:CreateTexture(nil, "ARTWORK"); pv.icon:SetSize(96, 96); pv.icon:SetPoint("CENTER", 0, 10); pv.icon:Hide()
    function pv:ShowItem(info)
        if not info then if self.scene then self.scene:Hide() end; self.icon:Hide(); return end
        local ok = false
        if info.asset and self.scene then
            ok = pcall(function()
                local sceneID = info.uiModelSceneID or (Constants and Constants.HousingCatalogConsts and Constants.HousingCatalogConsts.HOUSING_CATALOG_DECOR_MODELSCENEID_DEFAULT)
                local force = self.lastRecord ~= info.recordID
                self.lastRecord = info.recordID
                self.scene:TransitionToModelSceneID(sceneID, CAMERA_TRANSITION_TYPE_IMMEDIATE, CAMERA_MODIFICATION_TYPE_DISCARD, force)
                local actor = self.scene:GetActorByTag("decor")
                if not actor then error("no actor") end
                actor:SetPreferModelCollisionBounds(true)
                actor:SetModelByFileID(info.asset)
                if force then pcall(self.Frame, self) end -- another decor only: your own zoom stays
            end)
        end
        if ok then
            self.scene:Show(); if self.controls then self.controls:Show() end; self.icon:Hide()
        else
            if self.scene then self.scene:Hide() end
            if self.controls then self.controls:Hide() end
            if info.iconTexture then self.icon:SetTexture(info.iconTexture) elseif info.iconAtlas then self.icon:SetAtlas(info.iconAtlas) end
            self.icon:Show()
        end
    end
    return pv
end

-- "Selected Decor", the same in Vendors and Reputation: name and status, the 3D preview, and its button.
function ItemPanel.NewSelected(parent)
    local f = CreateFrame("Frame", nil, parent)
    f.label = f:CreateFontString(nil, "OVERLAY", "HousemateBold"); f.label:SetPoint("TOPLEFT", 0, -3); f.label:SetText(T.Heading("selected", "Selected Decor")); T.TextColor(f.label, "label")
    f.pill = T.Pill(f); f.pill:SetPoint("TOPRIGHT", 0, 0)
    f.name = f:CreateFontString(nil, "OVERLAY", "HousemateBody"); f.name:SetPoint("TOPLEFT", 0, -28); f.name:SetJustifyH("LEFT"); f.name:SetWordWrap(true)
    f.heart = T.NameHeart(f); f.heart:SetPoint("TOPRIGHT", 0, -26)
    f.missing = f:CreateFontString(nil, "OVERLAY", "HousemateBody"); f.missing:SetPoint("TOPLEFT", f.name, "BOTTOMLEFT", 0, -4); f.missing:SetJustifyH("LEFT"); f.missing:SetWordWrap(true)
    f.preview = ItemPanel.NewPreview(f, 190)
    f.view = T.Button(f, "View in Catalog", 128, true) -- the main action, under the picture
    f.view:SetPoint("TOPLEFT", f.preview, "BOTTOMLEFT", 0, -8); f.view:SetPoint("TOPRIGHT", f.preview, "BOTTOMRIGHT", 0, -8)
    f.view:SetScript("OnClick", function() if f.entry then ns.Browser.Reveal(f.entry) end end)
    -- Under the name: what's still missing for it, one line each.
    -- room: the height you have; the picture gives way first. Returns the height it takes.
    function f:SetDecor(entry, width, level, room, vendor)
        self.entry = entry
        local lines, saysLevel = ItemPanel.Missing(entry, vendor)
        if level then -- Reputation says "Check your other characters" beside the progress by character
            for i = #lines, 1, -1 do if lines[i][2]:find(T.CHECK_ALTS, 1, true) then table.remove(lines, i) end end
        end
        if saysLevel then level = nil end -- said below
        self.name:SetWidth(width - 28)
        self.heart:SetDecor(entry)
        self.name:SetText(T.QualityHex(entry.info.quality) .. (entry.info.name or "") .. "|r" .. (level and ("  |cff" .. T.muted .. level .. "|r") or ""))
        T.SetPill(self.pill, vendor and vendor.status or vendor and vendor.items and ns.VendorsView.StatusAt(vendor, entry) or (ns.Browser.Bucket(entry)))
        for i, l in ipairs(lines) do lines[i] = T.Color(l[1], l[2]) end
        self.missing:SetWidth(width); self.missing:SetText(table.concat(lines, "\n")); self.missing:SetShown(#lines > 0)
        local top = 28 + math.max(16, math.ceil(self.name:GetStringHeight())) + (#lines > 0 and 4 + math.ceil(self.missing:GetStringHeight()) or 0) + 8
        local h = room and math.min(190, room - top - 36) or 190
        if h < 110 then h = math.min(110, h + 44) end -- a very low window: one row of the list instead of two
        local fits = h >= 48 -- no picture at all rather than a list you can't reach
        if not fits then h = 1 end
        self.preview:SetHeight(h); self.preview:SetShown(fits)
        self.preview:ClearAllPoints(); self.preview:SetPoint("TOPLEFT", 0, -top); self.preview:SetPoint("TOPRIGHT", 0, -top)
        if fits then self.preview:ShowItem(entry.info) end
        self:SetSize(width, top + h + 36)
        self:Show()
        return top + h + 36
    end
    return f
end
