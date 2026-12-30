-- Housemate: the Reputation tab. Only the reputations and renowns that unlock
-- decor (read from Blizzard's catalog), grouped by expansion, as cards. Same
-- layout as Catalog and Vendors: filters left, cards middle, details right.
-- Standings come from the game: live for the character you're playing, saved
-- for alts. Warband-wide ones (Blizzard says so per faction) get one bar.

local _, ns = ...
local T = ns.Theme
local RepView = {}
ns.RepView = RepView

local SIDE_W, DETAIL_W, CARD_H, GAP, THUMB = 240, 400, 162, 12, 40
local TWO_COLS = 270 * 2 + GAP -- narrower than this, one card per row, so the level names fit
local show = nil                                    -- nil = all, or a status key
local types, factions, expPicks = {}, {}, {} -- none picked = all (same as Catalog)
local openSide = { Expansion = true } -- [section] = true while unfolded; Status (always) and Expansion start open
local folded = {} -- ["faction|level"] = true: that level is folded in the details; all start open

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
                local loc = it.vendorKey and ns.Database.Places()[it.vendorKey]
                if loc and loc.exp and loc.exp ~= "" then best = loc.exp; break end
            end
        end
        best = ns.Corrections.factionExpansion[g.factionID or 0] or best -- the group the game lists it under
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
                local from = d.reactionThreshold or 0
                frac = math.max(0, math.min((d.standing - from) / (d.nextThreshold - from), 1))
                g.liveAt, g.liveCur, g.liveMax = d.standing, d.standing - from, d.nextThreshold - from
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
    local goal = REACH[nxt]
    if ns.Corrections.friendship[g.factionID or 0] then
        local at = ns.Corrections.friendshipAt[g.factionID or 0]
        goal = at and at[nxt] or (nxt - 1) * ns.Corrections.friendshipStep
    end
    if (c.isMe or g.warband) and g.liveAt and goal and g.liveAt < goal then
        return T.Number(goal - g.liveAt) .. " to go"
    end
end

-- Characters to consider: the one picked at the top, or all of them. An Alliance
-- or Horde reputation only counts that faction's characters.
local function chars(g, all)
    local list = {}
    for _, c in ipairs(all and ns.App.Characters() or { ns.App.Picked() }) do
        if g.side == "Neutral" or c.faction == g.side then list[#list + 1] = c end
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
    return "Shows after you play " .. (list[1].name or "")
end

-- The other faction's reputation: the picked character can't earn it.
local function barred(g) return g.side == T.OtherSide() end
-- One decor's status through this reputation. Catalog says whether there's another way.
function RepView.StatusAt(g, entry)
    local b = ns.Browser.Bucket(entry)
    return b ~= "collected" and barred(g) and "otherSide" or b
end

-- Status, counts and the closest character for one faction.
local function stats(g)
    local total, ownedN, n = #g.items, 0, { canNow = 0, close = 0, cantYet = 0, others = 0 }
    for _, it in ipairs(g.items) do
        if ns.Browser.Owned(it.entry.info) > 0 then ownedN = ownedN + 1
        else local b = RepView.StatusAt(g, it.entry); n[b] = (n[b] or 0) + 1 end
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
    -- every level with decor. state: a status key (what the missing decor there needs), "collected" when you have it all
    local levels, at = {}, nil
    for _, it in ipairs(g.items) do
        if not at or at.level ~= it.level then
            at = { level = it.level, owned = 0, total = 0, reached = best ~= nil and best.have >= it.level, n = {} }
            levels[#levels + 1] = at
        end
        at.total = at.total + 1
        if ns.Browser.Owned(it.entry.info) > 0 then at.owned = at.owned + 1
        else at.n[RepView.StatusAt(g, it.entry)] = true end
    end
    local nxt = nextStep(g, best and best.have, best and best.frac)
    for _, l in ipairs(levels) do
        l.next = nxt == l.level
        if l.owned == l.total then l.state = "collected"
        elseif not l.reached then l.state = l.n.canNow and "canNow" or barred(g) and "otherSide" or "cantYet"
        else for _, k in ipairs(T.STATUS_ORDER) do if l.n[k] then l.state = k; break end end end
        l.state = l.state or "others"
    end
    return { total = total, owned = ownedN, status = st, count = n[st] or 0, n = n, best = best, levels = levels }
end

-- The standing is reached and decor is still missing: what's left to do for it.
local NEEDS = { quest = "a quest", achievement = "an achievement", endeavor = "an Endeavor", class = "another class", race = "another race", renown = "renown", reputation = "reputation", covenant = "a covenant", after = "to be found or earned once" }
local function stillNeeds(g)
    local out, seen = {}, {}
    local function add(w) if w and w ~= "" and not seen[w] then seen[w] = true; out[#out + 1] = w end end
    for _, it in ipairs(g.items) do
        local res = ns.Browser.Owned(it.entry.info) == 0 and ns.App.Answer(it.entry).res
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

-- Blizzard's own picture for each faction. Renown: the emblem of its renown track, by the name the game
-- gives it (KIT is the same list, for a track the game doesn't describe yet). Reputation: its icon or tabard.
-- Magisters and Shades of the Row have none of their own: the mage and the rogue crest. Symbols only, never faces.
-- The Tillers' friends share one icon in the game: each gets the gift they like best (Jogu's apple, Ella's jade cat,
-- Tina's ruby shard, Farmer Fung's marsh lily).
local KIT = { [2507] = "expedition", [2510] = "valdrakken", [2590] = "storm", [2594] = "candle", [2653] = "rocket", [2658] = "karesh", [2685] = "stars",
    [2688] = "nightfall", [2696] = "origin", [2699] = "sky", [2704] = "root", [2710] = "light", [2742] = "delve", [2772] = "zuljarra",
    [2792] = "ritualsites", [2796] = "delve", [2808] = "prey" }
local ICON = { [47] = 255138, [54] = 255139, [68] = 255143, [69] = 255141, [72] = 255140, [76] = 255142, [81] = 255144, [530] = 255145, [911] = 255136, [930] = 255137, [1134] = 466012, -- the cities' whole crests (their tabard icons cut them off)
    [1135] = 456567, [1158] = 456570, [1171] = 456572, [1172] = 456565, [1173] = 456574, [922] = 4880695, [1174] = 456575, [1269] = 643910, [1271] = 646324, [1273] = 133975, [1275] = 454045,
    [1280] = 237204, [1283] = 134210, [1345] = 645218, [1515] = 1042646, [1708] = 1043559, [1710] = 1042739, [1731] = 1048727,
    [1828] = 1394954, [1859] = 1394956, [1883] = 1394953, [2103] = 2032601, [2156] = 2032597, [2157] = 2032593, [2160] = 2032595,
    [2162] = 2032596, [2165] = 1708497, [2391] = 2909316, [2669] = 6383452, [2671] = 6323360, [2673] = 6323357, [2675] = 6323358,
    [2677] = 6323359, [2711] = 1362365, [2712] = 7290541, [2713] = 7639549, [2714] = 1362369, [2766] = 135906, [2767] = 135906, [2770] = 2015861, [2773] = 2065576 }
-- A tabard is mostly cloth: show the whole design on it, centered, with a small margin.
-- { center x, center y, half the side } on a 64 grid, measured on each icon.
local TABARD = {
    [922] = { 25.5, 38.5, 17.5 }, [1134] = { 32, 38, 22 }, [1135] = { 37, 32, 20.5 }, [1158] = { 39, 38, 21.5 }, [1171] = { 36.5, 34.5, 20.5 },
    [1172] = { 39.5, 33, 19 }, [1173] = { 37.5, 33, 20.5 }, [1174] = { 38.5, 39, 21 }, [1515] = { 37, 35, 21.5 }, [1708] = { 41, 24.5, 15.5 },
    [1710] = { 40.5, 33, 15 }, [1731] = { 41, 27.5, 15 }, [2669] = { 37, 32, 20.5 }, [2671] = { 36, 32.5, 25 }, [2673] = { 36, 32, 23.5 },
    [2675] = { 36.5, 31, 21 }, [2677] = { 36.5, 31, 22.5 }, [2712] = { 25.5, 38.5, 17.5 }, [2713] = { 25.5, 38.5, 17.5 }, [2770] = { 32, 33, 25 } }
for _, id in ipairs({ 47, 54, 68, 69, 72, 76, 81, 530, 911, 930 }) do TABARD[id] = { 32, 32, 27.5 } end
-- The same designs, sharp: the art the game paints on a character's tabard, 4 to 8 times as large as the icons.
-- One file for the chest and one for the waist, each with the left half of the front (the game mirrors it).
-- { chest file, waist file, half the width, center y, half the height } with the whole front 32 wide and 24 high.
local WORN = {
    [47] = { 254235, 254203, 10, 16, 8 }, [54] = { 254245, 254213, 12.5, 15.3, 8.7 }, [68] = { 254251, 254219, 7.5, 14.2, 6 }, [69] = { 254243, 254211, 10, 17, 6.9 },
    [72] = { 254237, 254205, 10.7, 14.7, 7 }, [76] = { 254247, 254215, 9.5, 16.6, 7.3 }, [81] = { 254249, 254217, 10, 15.8, 7.3 }, [530] = { 254241, 254209, 12.3, 16.3, 7.7 },
    [911] = { 254253, 254221, 9.2, 16.5, 7.4 }, [922] = { 4898554, 4898553, 8.2, 16.1, 7.4 }, [930] = { 254239, 254207, 9, 16.4, 7.6 }, [1134] = { 329439, 329437, 7, 14.9, 6.9 },
    [1135] = { 456619, 456593, 10.5, 15, 5.8 }, [1158] = { 456611, 468064, 11, 16.2, 7 }, [1171] = { 456621, 456595, 9.2, 15.3, 6.2 }, [1172] = { 456615, 456589, 10.5, 15.2, 6 },
    [1173] = { 456617, 456591, 10.4, 14.7, 5.8 }, [1174] = { 456613, 456587, 10.3, 16, 6.6 }, [1515] = { 1041774, 1041775, 10.3, 14.2, 9 }, [1708] = { 1043563, 1043561, 8, 14.4, 8.6 },
    [1710] = { 1042738, 1042736, 8.9, 13.7, 5.6 }, [1731] = { 1060432, 1060427, 7.6, 12.5, 5 }, [2671] = { 6323356, 6323352, 11.2, 14.9, 9.1 }, [2673] = { 6323353, 6323349, 11, 14.8, 9.2 },
    [2675] = { 6323354, 6323350, 10.2, 15, 8 }, [2677] = { 6323355, 6323351, 10.6, 15, 9 }, [2712] = { 7290540, 7290539, 8.2, 16.1, 7.4 }, [2713] = { 6758225, 6758224, 8.2, 16.1, 7.4 },
    [2770] = { 2015914, 2015913, 11, 15.5, 8.4 } }
local CHEST = 16 -- of those 24, the chest; the waist is the rest
local function wornTabard(tex, w)
    local p = tex.worn
    if not p then
        if not w then return end
        p = {}; tex.worn = p
        for i = 1, 4 do p[i] = tex:GetParent():CreateTexture(nil, "ARTWORK", nil, 1) end -- over the icon: chest left and right, waist left and right
    end
    for i = 1, 4 do p[i]:SetShown(w ~= nil) end
    if not w then return end
    local size = tex:GetWidth()
    local side, top, bottom = w[3] / 32, w[4] - w[5], w[4] + w[5]
    local cut = size * (CHEST - top) / (bottom - top) -- where the chest ends and the waist begins
    for i = 1, 4 do
        local t, right, waist = p[i], i % 2 == 0, i > 2
        t:SetTexture(w[waist and 2 or 1], nil, nil, "TRILINEAR")
        local from, to = top / CHEST, 1
        if waist then from, to = 0, (bottom - CHEST) / (24 - CHEST) end
        t:SetTexCoord(right and 0 or side, right and side or 0, from, to)
        t:ClearAllPoints()
        t:SetPoint("TOPLEFT", tex, "TOPLEFT", right and size / 2 or 0, waist and -cut or 0)
        t:SetSize(size / 2, waist and size - cut or cut)
    end
end
local function setEmblem(tex, g)
    tex:SetTexCoord(0, 1, 0, 1) -- the same picture frame may have shown a cropped tabard
    wornTabard(tex, not g.majorID and WORN[g.factionID or 0] or nil)
    if g.majorID then
        local ok, d = pcall(function() return C_MajorFactions.GetMajorFactionData(g.majorID) end)
        local kits = { ok and d and d.textureKit or "", KIT[g.majorID] or "" }
        for i = 1, 2 do
            local atlas = "majorfactions_icons_" .. kits[i]:lower() .. "512"
            if kits[i] ~= "" and T.HasAtlas(atlas) then tex:SetVertexColor(1, 1, 1); tex:SetAtlas(atlas); return end
        end
    end
    local icon = ICON[g.factionID or 0]
    T.SetArt(tex, icon or (T.MEDIA .. "tab_rep"))
    if icon then
        local c = 0.07
        local t = TABARD[g.factionID or 0]
        if t then tex:SetTexCoord((t[1] - t[3]) / 64, (t[1] + t[3]) / 64, (t[2] - t[3]) / 64, (t[2] + t[3]) / 64)
        else tex:SetTexCoord(c, 1 - c, c, 1 - c) end
    end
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
    self.sidebar = T.Sidebar(side)
    local line = f:CreateTexture(nil, "ARTWORK"); T.Solid(line, "line"); line:SetWidth(1)
    line:SetPoint("TOPLEFT", SIDE_W, 0); line:SetPoint("BOTTOMLEFT", SIDE_W, 8)

    -- right: details
    local det = CreateFrame("Frame", nil, f)
    T.Flat(det, T.panel, T.line, 12)
    det:SetPoint("TOPRIGHT", -10, -10); det:SetPoint("BOTTOMRIGHT", -10, 12); det:SetWidth(DETAIL_W)
    self.det = det
    local scroll = CreateFrame("ScrollFrame", nil, det, "ScrollFrameTemplate")
    det.emblem = det:CreateTexture(nil, "ARTWORK"); det.emblem:SetSize(60, 60); det.emblem:SetPoint("TOPLEFT", 14, -14)
    det.name = det:CreateFontString(nil, "OVERLAY", "HousemateLarge"); det.name:SetPoint("TOPLEFT", 86, -14)
    det.name:SetWidth(DETAIL_W - 100); det.name:SetJustifyH("LEFT"); det.name:SetWordWrap(true)
    det.sub = det:CreateFontString(nil, "OVERLAY", "HousemateSmall"); det.sub:SetPoint("TOPLEFT", det.name, "BOTTOMLEFT", 0, -4)
    det.sub:SetWidth(DETAIL_W - 100); det.sub:SetJustifyH("LEFT"); det.sub:SetWordWrap(true); T.TextColor(det.sub, "muted")
    det.prog = det:CreateFontString(nil, "OVERLAY", "HousemateBody"); det.prog:SetPoint("TOPLEFT", det.sub, "BOTTOMLEFT", 0, -6)
    det.line = T.Divider(det)
    scroll:SetPoint("BOTTOMRIGHT", -26, 72)
    det.content = CreateFrame("Frame", nil, scroll); det.content:SetSize(DETAIL_W - 40, 10)
    scroll:SetScrollChild(det.content)
    det.scroll = scroll
    det.pool, det.used = {}, {}
    det.selected = ns.ItemPanel.NewSelected(det.content)
    -- under the scrolling part: whose vendor the two buttons on the right are about, then the buttons
    det.by = det:CreateFontString(nil, "OVERLAY", "HousemateMuted"); det.by:SetPoint("BOTTOMLEFT", 14, 48); det.by:SetPoint("BOTTOMRIGHT", -14, 48)
    det.by:SetJustifyH("RIGHT"); det.by:SetWordWrap(false)
    det.later = T.Button(det, "", 172); det.later:SetPoint("BOTTOMLEFT", 14, 14)
    det.pin = T.Button(det, "Pin Vendor", 90); det.pin:SetPoint("BOTTOMRIGHT", -14, 14)
    det.vendor = T.Button(det, "Show Vendor", 98); det.vendor:SetPoint("RIGHT", det.pin, "LEFT", -6, 0)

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
    view:SetElementExtentCalculator(function(_, d) return d.kind == "exp" and T.EXP_BANNER_H + 10 or (CARD_H + (d.extra or 0) + GAP) end)
    view:SetElementInitializer("Frame", function(row, d) self:InitRow(row, d) end)
    ScrollUtil.InitScrollBoxListWithScrollBar(box, bar, view)
    self.box = box
    return self
end

function RepView:SetShown(v) self.frame:SetShown(v) end

local PAD, EMBLEM = 12, 40
local TEXT_X = PAD + EMBLEM + 10
local function card(row, i)
    row.cards = row.cards or {}
    local c = row.cards[i]
    if c then return c end
    c = CreateFrame("Button", nil, row)
    T.Flat(c, T.card, T.line, 8)
    c.emblem = c:CreateTexture(nil, "ARTWORK"); c.emblem:SetSize(EMBLEM, EMBLEM); c.emblem:SetPoint("TOPLEFT", PAD, -PAD)
    c.fac = c:CreateTexture(nil, "OVERLAY"); c.fac:SetSize(16, 16); c.fac:SetPoint("TOPLEFT", TEXT_X, -13)
    -- two lines beside the emblem; text on one line shares its bottom edge
    local function line(font) local t = c:CreateFontString(nil, "OVERLAY", font); t:SetHeight(18); t:SetJustifyV("BOTTOM"); t:SetWordWrap(false); return t end
    c.name = line("HousemateBold"); c.name:SetJustifyH("LEFT")
    c.count = line("HousemateSmall"); c.count:SetJustifyH("RIGHT"); c.count:SetPoint("TOPRIGHT", -PAD, -PAD)
    c.pct = line("HousemateSmall"); c.pct:SetJustifyH("RIGHT"); c.pct:SetPoint("TOPRIGHT", -PAD, -PAD - 21)
    c.line = line("HousemateSmall"); c.line:SetJustifyH("LEFT"); c.line:SetPoint("TOPLEFT", TEXT_X, -PAD - 21)
    c.line:SetPoint("RIGHT", c.pct, "LEFT", -8, 0)
    c.boxes = {} -- one per level with decor
    c.pill = T.Pill(c); c.pill:SetPoint("BOTTOMLEFT", PAD, PAD)
    c.sub = c:CreateFontString(nil, "OVERLAY", "HousemateMuted"); c.sub:SetPoint("TOPLEFT", PAD, -106)
    c.sub:SetPoint("TOPRIGHT", -PAD, -106); c.sub:SetJustifyH("LEFT"); c.sub:SetWordWrap(false)
    c:SetScript("OnEnter", function(s)
        if not (s.g and RepView.selected == s.g) then T.CardState(s, "hover") end
    end)
    c:SetScript("OnLeave", function(s)
        T.CardState(s, s.g and RepView.selected == s.g and "selected")
    end)
    row.cards[i] = c
    return c
end

-- The levels of one faction on its card: name or number, then how many you have with a status icon
-- before it. The "/" is always in the middle of the box. The boxes can't be clicked: no hover, no pointer.
-- d.tall (from Fit): the icon doesn't fit beside the numbers, so it gets a line of its own.
local BOX_H, BOX_GAP, ICON, EDGE = 38, 4, 12, 3
local TALL, NAME2 = 15, 17 -- what a line of icons and a second line of the name add to a card
local function boxWidth(w, n) return (w - 2 * PAD - BOX_GAP * (n - 1)) / n end -- always from edge to edge
local function levelBoxes(c, g, w, d)
    for _, b in ipairs(c.boxes) do b:Hide() end
    local levels = g.stats.levels
    local bw, small = boxWidth(w, #levels), false
    local function font(b, l, name) b.label:SetFontObject(name); b.label:SetTextColor(T.RGB(l.reached and T.text or T.muted)) end
    for i, l in ipairs(levels) do
        local b = c.boxes[i]
        if not b then
            b = CreateFrame("Frame", nil, c)
            T.Flat(b, T.well, T.line)
            local function fs() local t = b:CreateFontString(nil, "OVERLAY", "HousemateLabel"); t:SetWordWrap(false); return t end
            b.label, b.own, b.slash, b.total = fs(), fs(), fs(), fs()
            b.label:SetPoint("TOP", 0, -5)
            b.slash:SetPoint("TOP", 0, -20); b.slash:SetText("/")
            b.own:SetPoint("RIGHT", b.slash, "LEFT", 0, 0); b.total:SetPoint("LEFT", b.slash, "RIGHT", 0, 0)
            b.icon = b:CreateTexture(nil, "OVERLAY"); b.icon:SetSize(ICON, ICON)
            c.boxes[i] = b
        end
        b:ClearAllPoints(); b:SetSize(bw, BOX_H + (d.tall and TALL or 0))
        b:SetPoint("TOPLEFT", PAD + (i - 1) * (bw + BOX_GAP), -PAD - EMBLEM - 8 - (d.name2 and NAME2 or 0))
        T.Ring(b, l.next and T.GOLD or T.line)
        b.label:SetWidth(0); b.label:SetText(g.renown and tostring(l.level) or levelText(g, l.level))
        font(b, l, "HousemateLabel")
        b.own:SetText(T.Number(l.owned)); b.total:SetText(T.Number(l.total))
        for _, t in ipairs({ b.own, b.slash, b.total }) do t:SetTextColor(T.RGB(T.text)) end
        T.SetStatusIcon(b.icon, l.state)
        b.icon:ClearAllPoints()
        if d.tall then b.icon:SetPoint("BOTTOM", 0, 5) else b.icon:SetPoint("RIGHT", b.own, "LEFT", -3, 0) end
        if b.label:GetStringWidth() > bw - 6 then small = true end
        b:Show()
    end
    for i, l in ipairs(levels) do
        local b = c.boxes[i]
        if small then font(b, l, "HousemateTiny") end -- all of them, so they stay alike
        b.label:SetWidth(bw - 4)
    end
end

-- Where a name goes: beside the emblem, after the faction icon.
local function nameX(g) return TEXT_X + (g.side ~= "Neutral" and T.HasAtlas(T.ATLAS[g.side] or "") and 20 or 0) end
function RepView:CardWidth() return self.cols == 1 and self.mid:GetWidth() or (self.mid:GetWidth() - GAP) / 2 end
-- What the cards of one row need. The whole row gets it, so their boxes and badges stay level.
function RepView:Fit(d)
    local m, w = self.ruler, self:CardWidth()
    if not m then m = self.frame:CreateFontString(nil, "OVERLAY"); m:Hide(); self.ruler = m end
    local function width(str, name) m:SetFontObject(name); m:SetText(str); return m:GetUnboundedStringWidth() end
    d.tall, d.name2 = false, false
    for _, g in ipairs(d.items) do
        local s = g.stats
        if width(g.name, "HousemateSmall") > w - nameX(g) - PAD - 10 - width(T.CountText(s.owned, s.total), "HousemateSmall") then d.name2 = true end
        local half = boxWidth(w, #s.levels) / 2 - width("/", "HousemateLabel") / 2 - EDGE
        for _, l in ipairs(s.levels) do
            if width(T.Number(l.owned), "HousemateLabel") + 3 + ICON > half then d.tall = true end
        end
    end
    d.extra = (d.tall and TALL or 0) + (d.name2 and NAME2 or 0)
end

function RepView:InitRow(row, d)
    if row.banner then row.banner:Hide() end -- rows are reused: a header can become a row of cards
    for _, c in ipairs(row.cards or {}) do c:Hide() end
    if d.kind == "exp" then
        T.ExpBanner(row, d.text, d.count, d.decor)
        return
    end
    local w = self:CardWidth()
    if not d.extra then self:Fit(d) end
    for i, g in ipairs(d.items) do
        local c = card(row, i)
        c.g = g
        c:ClearAllPoints(); c:SetSize(w, CARD_H + d.extra); c:SetPoint("TOPLEFT", (i - 1) * (w + GAP), 0)
        local s = g.stats
        local x = nameX(g)
        setEmblem(c.emblem, g)
        if g.side ~= "Neutral" and T.HasAtlas(T.ATLAS[g.side] or "") then c.fac:SetAtlas(T.ATLAS[g.side]); c.fac:Show() else c.fac:Hide() end
        c.count:SetText(T.CountText(s.owned, s.total) .. " decor"); c.count:SetTextColor(T.TextRGB(T.CountColor(s.owned, s.total)))
        c.name:ClearAllPoints(); c.name:SetPoint("TOPLEFT", x, -PAD); c.name:SetWidth(0); c.name:SetFontObject("HousemateBold"); c.name:SetText(g.name)
        -- a long name first takes the word "decor", then a smaller font, then a second line
        local function tight() return c.name:GetUnboundedStringWidth() > w - x - PAD - c.count:GetStringWidth() - 10 end
        if tight() then c.count:SetText(T.CountText(s.owned, s.total)) end
        if tight() then c.name:SetFontObject("HousemateSmall") end
        local two = tight()
        if two then c.name:SetWidth(w - x - PAD - c.count:GetStringWidth() - 10) end
        c.name:SetWordWrap(two); c.name:SetHeight(two and 18 + NAME2 or 18)
        local under = -PAD - 21 - (two and NAME2 or 0)
        c.line:SetPoint("TOPLEFT", TEXT_X, under); c.pct:SetPoint("TOPRIGHT", -PAD, under)
        c.sub:SetPoint("TOPLEFT", PAD, -106 - d.extra); c.sub:SetPoint("TOPRIGHT", -PAD, -106 - d.extra)
        local b = s.best
        if b then
            local nxt, p = nextStep(g, b.have, b.frac)
            local who = g.warband and "Warband" or (b.c.name or "")
            c.line:SetText(who .. " · " .. levelText(g, b.have))
            p = p or 1
            -- how far it is to the next level with decor you're missing
            c.pct:SetText(nxt and (math.floor(p * 100 + 0.5) .. "%") or (s.owned < s.total and "Reached" or "")); c.pct:SetTextColor(T.TextRGB(T.ProgressColor(nxt and p or 1)))
            g.nextLevel, g.left = nxt, leftText(g, b.c, b.have, nxt)
        else
            g.nextLevel, g.left = nil, nil
            c.line:SetText(noStanding(g)); c.pct:SetText("")
        end
        levelBoxes(c, g, w, d)
        local st = barred(g) and "otherSide" or s.status
        T.SetPill(c.pill, st, st ~= "otherSide" and st ~= "collected" and s.count or nil)
        T.MorePills(c, st, s.n, w - 2 * PAD)
        local nN = 0
        if g.nextLevel then for _, it in ipairs(g.items) do if it.level == g.nextLevel and ns.Browser.Owned(it.entry.info) == 0 then nN = nN + 1 end end end
        -- under the boxes: the next level with decor you're missing, else what it still needs or who sells it
        local first, seller
        for _, l in ipairs(s.levels) do if l.owned < l.total and not first then first = l end end
        for _, it in ipairs(g.items) do
            if it.offer.kind == "vendor" and it.offer.name and (not seller or ns.Browser.Owned(it.entry.info) == 0) then
                seller = it.offer
                if ns.Browser.Owned(it.entry.info) == 0 then break end
            end
        end
        local under
        if g.nextLevel then under = "Next: " .. nN .. " decor at " .. levelText(g, g.nextLevel) .. (g.left and (" · " .. g.left) or "")
        elseif first and not b then under = "First: " .. (first.total - first.owned) .. " decor at " .. levelText(g, first.level)
        else
            under = first and stillNeeds(g)
            if not under and seller then under = "Sold by " .. seller.name .. (seller.zones and seller.zones[1] and (" · " .. seller.zones[1]) or "") end
        end
        under = under or ""
        c.sub:SetText(under)
        if c.sub:GetUnboundedStringWidth() > w - 2 * PAD then under = under:gsub(", .- and more$", " and more"); c.sub:SetText(under) end
        if seller and c.sub:GetUnboundedStringWidth() > w - 2 * PAD and under:find("^Sold by") then c.sub:SetText("Sold by " .. seller.name) end
        T.CardState(c, RepView.selected == g and "selected")
        c:SetScript("OnClick", function() RepView.selected = g; self.previewEntry = nil; self.det.scroll:SetVerticalScroll(0); self:Refresh(self.query) end)
        c:Show()
    end
end

---------------------------------------------------------------------------
-- Filters
---------------------------------------------------------------------------
local TYPE_ART = { reputation = T.MEDIA .. "tab_rep", renown = T.MEDIA .. "type_renown" }
local function tip(n, d) return n .. (n == 1 and " faction" or " factions") .. "\n" .. T.Number(d.owned or 0) .. " of " .. T.Number(d.total or 0) .. " decor collected" end
function RepView:BuildSide(counts, exps)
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
    side:Row({ text = "All Factions", count = counts.all, on = show == nil, onClick = status(nil) })
    side:Row({ text = "Collected", count = counts.collected, on = show == "collected", st = "collected", onClick = status("collected") })
    side:Row({ text = "Uncollected", count = counts.all - counts.collected, on = show == "missing", st = "missing", onClick = status("missing") })
    side:Line()
    T.StatusRows(side, counts, show, status)
    side:Gap()
    if header("Type") then
        for _, k in ipairs({ "Reputation", "Renown" }) do
            local key = k:lower()
            local d = counts["d" .. k]
            side:Row({ text = k, owned = d.owned, total = d.total, count = not d.total and 0 or nil, art = TYPE_ART[key], tip = k, tipBody = tip(counts["t" .. k], d), on = types[key] == true, onClick = function() types[key] = (not types[key]) or nil; refresh() end })
        end
    end
    side:Gap()
    if header("Faction") then
        for _, fa in ipairs({ "Alliance", "Horde", "Neutral" }) do
            side:Row({ text = fa, count = counts["f" .. fa], on = factions[fa] == true, atlas = T.ATLAS[fa], art = fa == "Neutral" and T.BOTH or nil,
                onClick = function() factions[fa] = (not factions[fa]) or nil; refresh() end })
        end
    end
    side:Gap()
    if header("Expansion") then
        local n = 0
        for _, e in ipairs(exps) do n = n + e.n end
        side:Row({ text = "All Expansions", owned = exps.all.owned or 0, total = exps.all.total or 0, tip = "All Expansions", tipBody = tip(n, exps.all), on = not next(expPicks), art = T.EXP_ALL,
            onClick = function() expPicks = {}; refresh() end })
        for _, e in ipairs(exps) do
            side:Row({ text = e.name, owned = e.decor.owned, total = e.decor.total, tip = e.name, tipBody = tip(e.n, e.decor), art = T.ExpArt(e.name), on = expPicks[e.name] == true,
                onClick = function() expPicks[e.name] = (not expPicks[e.name]) or nil; refresh() end })
        end
    end
    side:Finish()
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
        fs:SetFontObject(font or "HousemateBody"); fs:SetText(str or ""); fs:SetTextColor(T.TextRGB(color or T.text))
        fs:SetPoint("TOPLEFT", content, "TOPLEFT", x or 0, -y); fs:SetWidth(W - (x or 0) - (rightStr and 150 or 0))
        if rightStr then
            local r = acquire(det, "rtext", function() local s = content:CreateFontString(nil, "OVERLAY", "HousemateSmall"); s:SetJustifyH("RIGHT"); return s end)
            r:SetText(rightStr); r:SetTextColor(T.TextRGB(rightColor or T.muted)); r:SetWidth(150)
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
        det.selected:Hide(); det.by:SetText(""); det.later:Hide(); det.vendor:Hide(); det.pin:Hide()
        det.emblem:Hide(); wornTabard(det.emblem); det.name:SetText("Pick a faction"); det.sub:SetText(""); det.prog:SetText(""); det.line:Hide()
        content:SetHeight(y)
        return
    end
    local s = g.stats
    setEmblem(det.emblem, g); det.emblem:Show()
    det.name:SetText(g.name)
    det.sub:SetText((g.renown and "Renown" or "Reputation") .. " · " .. g.exp)
    det.prog:SetText(T.CountText(s.owned, s.total) .. " collected"); det.prog:SetTextColor(T.TextRGB(T.CountColor(s.owned, s.total)))
    local headH = math.max(60, det.name:GetStringHeight() + 4 + det.sub:GetStringHeight() + 6 + det.prog:GetStringHeight()) + 14
    det.line:ClearAllPoints(); det.line:SetPoint("TOPLEFT", 14, -14 - headH); det.line:SetPoint("RIGHT", det, "RIGHT", -14, 0); det.line:Show()
    det.scroll:SetPoint("TOPLEFT", 14, -14 - headH - 9)
    local inList = false
    for _, it in ipairs(g.items) do if it.entry == self.previewEntry then inList = true end end
    if not inList then
        self.previewEntry = g.items[1] and g.items[1].entry
        for _, it in ipairs(g.items) do if ns.Browser.Owned(it.entry.info) == 0 then self.previewEntry = it.entry; break end end
    end
    -- decor by level: what each one unlocks, and how far you are
    text(T.Heading("levels", "Decor by Level"), "HousemateBold", T.label)
    local perRow = math.floor((W - 20 - 28 + 8) / (THUMB + 8)) -- leaves the corner free for the lock
    local best, li, at, n, top, shut = s.best, 0, nil, 0, 0, nil
    for _, it in ipairs(g.items) do
        if not at or it.level ~= at.level then
            li, n = li + 1, 0
            at = s.levels[li]
            local strip = at.next and 26 or 0 -- "Next Unlock" gets a line of its own above the level
            local key = g.name .. "|" .. at.level
            shut = folded[key]
            local h = strip + 32 + (shut and 0 or math.ceil(at.total / perRow) * (THUMB + 8) + 2)
            local box = acquire(det, "lvlbox", function()
                local b = CreateFrame("Button", nil, content)
                b.arrow = b:CreateTexture(nil, "OVERLAY"); b.arrow:SetSize(12, 12); b.arrow:SetTexture(LibStub("LibLiseUI-1.0").media .. "Arrow")
                b.label = b:CreateFontString(nil, "OVERLAY", "HousemateBold"); b.label:SetPoint("LEFT", b.arrow, "RIGHT", 6, 0)
                b.state = b:CreateFontString(nil, "OVERLAY", "HousemateSmall"); b.state:SetPoint("LEFT", b.label, "RIGHT", 8, 0)
                b.count = b:CreateFontString(nil, "OVERLAY", "HousemateSmall"); b.count:SetPoint("TOPRIGHT", -10, -9)
                b.state:SetPoint("RIGHT", b.count, "LEFT", -8, 0); b.state:SetJustifyH("LEFT"); b.state:SetWordWrap(false)
                T.Flat(b, T.card, T.line, 6)
                b.reach = b:CreateTexture(nil, "OVERLAY"); b.reach:SetSize(20, 20); b.reach:SetPoint("BOTTOMRIGHT", -10, 10)
                b:SetScript("OnEnter", function(s2) T.CardState(s2, "hover"); if T.PopupOpen() then return end GameTooltip:SetOwner(s2, "ANCHOR_RIGHT"); GameTooltip:SetText(s2.tip or "", 1, 1, 1); GameTooltip:AddLine(s2.shut and "Click to open" or "Click to fold", 0.8, 0.8, 0.8); GameTooltip:Show() end)
                b:SetScript("OnLeave", function(s2) T.CardState(s2); GameTooltip_Hide() end)
                b.strip = b:CreateTexture(nil, "BORDER"); b.strip:SetPoint("TOPLEFT", 2, -2); b.strip:SetPoint("TOPRIGHT", -2, -2); b.strip:SetHeight(24)
                T.Solid(b.strip, "GOLD_FILL")
                b.lock = b:CreateTexture(nil, "OVERLAY"); b.lock:SetSize(13, 13); b.lock:SetPoint("TOPLEFT", 10, -7)
                b.nextText = b:CreateFontString(nil, "OVERLAY", "HousemateSmall"); b.nextText:SetPoint("LEFT", b.lock, "RIGHT", 6, 0); b.nextText:SetPoint("RIGHT", b, "TOPRIGHT", -10, -14)
                b.nextText:SetJustifyH("LEFT"); b.nextText:SetWordWrap(false)
                return b
            end)
            box:SetPoint("TOPLEFT", content, "TOPLEFT", 0, -y); box:SetSize(W, h)
            box.label:SetText(levelText(g, at.level)); box.label:SetTextColor(T.TextRGB(T.text))
            box.count:SetText(T.CountText(at.owned, at.total)); box.count:SetTextColor(T.TextRGB(T.CountColor(at.owned, at.total)))
            local left = best and not at.reached and leftText(g, best.c, best.have, at.level)
            -- each item shows its own status; here only how far a level still is
            box.state:SetText(not at.reached and at.state ~= "collected" and (left or "Not reached yet") or ""); box.state:SetTextColor(T.TextRGB(T.muted))
            -- lower right corner: an open lock once the level is reached, a closed one before
            box.reach:SetTexture(at.reached and (T.MEDIA .. "st_reached") or T.STATUS_ICON.cantYet)
            box.reach:SetVertexColor(T.TextRGB(at.reached and "good" or "restrict"))
            box.tip = levelText(g, at.level) .. (at.reached and ": reached" or left and (": " .. left) or ": not reached yet")
            T.CardState(box)
            box.shut = shut
            box:SetScript("OnClick", function() folded[key] = not folded[key] or nil; self:ShowFaction(g) end)
            box.arrow:SetPoint("TOPLEFT", 10, -10 - strip); box.arrow:SetRotation(shut and math.pi / 2 or 0) -- right: folded, down: open
            box.arrow:SetVertexColor(T.RGB(T.label)); box.reach:SetShown(not shut)
            box.count:SetPoint("TOPRIGHT", -10, -9 - strip)
            box.strip:SetShown(at.next); box.lock:Hide(); box.nextText:SetShown(at.next)
            if at.next then
                T.SetStatusIcon(box.lock, "cantYet"); box.lock:SetVertexColor(T.RGB(T.GOLD_TEXT))
                box.nextText:SetTextColor(T.RGB(T.GOLD_TEXT))
                box.nextText:SetText("Next Unlock" .. (left and (" · " .. left) or ""))
                box.state:SetText("")
            end
            top = y + strip + 32
            y = y + h + 6
        end
        if not shut then
            local x, rowY = 10 + (n % perRow) * (THUMB + 8), top + math.floor(n / perRow) * (THUMB + 8)
            n = n + 1
            local b = acquire(det, "thumb", function()
                local t = T.Thumb(content, THUMB)
                t:SetFrameLevel(content:GetFrameLevel() + 3) -- above the frame of its level
                t:SetScript("OnEnter", function(s2)
                    s2:Edge(true)
                    if T.PopupOpen() then return end
                    GameTooltip:SetOwner(s2, "ANCHOR_RIGHT"); GameTooltip:SetText(s2.entry and s2.entry.info.name or "", 1, 1, 1)
                    if s2.tip then GameTooltip:AddLine(s2.tip, 0.85, 0.85, 0.85) end
                    GameTooltip:AddLine("Click to preview", 0.6, 0.6, 0.6); GameTooltip:Show()
                end)
                t:SetScript("OnLeave", function(s2) s2:Edge(); GameTooltip_Hide() end)
                return t
            end)
            b:SetPoint("TOPLEFT", content, "TOPLEFT", x, -rowY)
            local bk = RepView.StatusAt(g, it.entry)
            b.tip = T.STATUS[bk] and T.STATUS[bk].label or nil
            b:SetDecor(it.entry, bk, it.entry == self.previewEntry, not at.reached and ns.Browser.Owned(it.entry.info) == 0)
            b:SetScript("OnClick", function() self.previewEntry = it.entry; self:ShowFaction(g); self:RevealPreview() end)
            b:SetScript("OnDoubleClick", function() ns.Browser.Reveal(it.entry) end)
        end
    end
    rule()
    local picked
    for _, it in ipairs(g.items) do if it.entry == self.previewEntry then picked = it end end
    det.selected:ClearAllPoints(); det.selected:SetPoint("TOPLEFT", content, "TOPLEFT", 0, -y)
    y = y + det.selected:SetDecor(picked.entry, W, picked.levelText, nil, { name = picked.offer and picked.offer.kind == "vendor" and picked.offer.name or nil, status = RepView.StatusAt(g, picked.entry) })
    det.previewBottom = y
    y = y + 14
    -- progress: one bar when the warband shares it, else one per character
    text(T.Heading("progress", g.warband and "Progress · Shared by Your Warband" or "Progress by Character"), "HousemateBold", T.label)
    local list = {}
    for _, c in ipairs(g.warband and { ns.App.Characters()[1] } or chars(g, true)) do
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
    local valueW = 0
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
                row.bar = bar
                bar:SetProgress(p)
                local r = acquire(det, "rtext", function() local s2 = content:CreateFontString(nil, "OVERLAY", "HousemateSmall"); s2:SetJustifyH("RIGHT"); return s2 end)
                r:SetWidth(0); r:SetText(right); r:SetTextColor(T.TextRGB(T.ProgressColor(p)))
                valueW = math.max(valueW, r:GetStringWidth())
                r:SetPoint("TOPRIGHT", content, "TOPLEFT", W, -(y0 + 1))
                y = y0 + 24
            end
        end
    end
    for _, row in ipairs(list) do if row.bar then row.bar:SetWidth(math.max(40, W - 98 - valueW - 14)) end end
    if not any then text(noStanding(g), "HousemateSmall", T.muted) end
    -- decor is still locked for the picked character: another one may have the standing
    if g.charSpecific then
        local mine = standingFor(g, ns.App.Picked())
        for _, it in ipairs(g.items) do
            if ns.Browser.Owned(it.entry.info) == 0 and it.level > (mine or 0) then
                text(T.ICON.warn .. " " .. T.CHAR_REP .. ". " .. T.CHECK_ALTS, "HousemateSmall", "warn"); break
            end
        end
    end
    rule()
    -- who sells the picked decor, and how to get there (same steps as Vendors)
    local to = picked.offer and ns.Directions and ns.Directions.ForOffer(picked.offer)
    local sold = picked.offer and picked.offer.kind == "vendor" and picked.offer.name
    if sold then
        text(T.Heading("vendor", "Sold By"), "HousemateBold", T.label)
        local zone = (to and to.zone) or (picked.offer.zones and picked.offer.zones[1]) or ""
        local face, y0 = acquire(det, "face", function() return T.Portrait(content, 40) end), y
        face:SetPoint("TOPLEFT", content, "TOPLEFT", 0, -y0); face:SetVendor(picked.offer.name, zone)
        text(picked.offer.name, nil, nil, 50)
        text(T.ZoneText(zone) .. (picked.offer.faction and (((zone ~= "") and " · " or "") .. picked.offer.faction) or ""), "HousemateSmall", T.muted, 50)
        if picked.offer.sellsToAll then text("Who can buy: Both factions", "HousemateSmall", T.muted, 50) end
        y = math.max(y, y0 + 40 + 8)
    end
    if to then for _, line in ipairs(ns.Directions.Lines(to.steps)) do text(line) end end
    content:SetHeight(y + 8)
    -- actions
    local missing = {}
    for _, it in ipairs(g.items) do if ns.Browser.Owned(it.entry.info) == 0 then missing[#missing + 1] = it.entry.recordID end end
    det.later:Show()
    local unsaved = {}
    for _, id in ipairs(missing) do if not ns.App.later[id] then unsaved[#unsaved + 1] = id end end
    det.later:SetText(#missing == 0 and "All Collected" or #unsaved == 0 and "Saved for Later" or "Save " .. #unsaved .. " from This Faction")
    det.later:SetUsable(#unsaved > 0)
    det.later:SetScript("OnClick", function() ns.App.AddToLater(unsaved) end)
    det.later:SetTooltip("Save for Later", "Adds all the decor you're missing from this faction to Saved for Later")
    -- the vendor of the decor you picked, never another one's
    det.by:SetText(sold and (sold .. (to and to.zone and to.zone ~= "" and (" · " .. to.zone) or "")) or "")
    det.vendor:SetShown(sold and picked.vendorKey ~= nil)
    det.vendor:SetScript("OnClick", function() ns.VendorsView.SelectByKey(picked.vendorKey) end)
    det.pin:SetShown(to ~= nil and to.spot ~= nil)
    det.pin:SetScript("OnClick", function() if to and to.spot then ns.Directions.Track(to.spot, to.name) end end)
end

-- After a click in the list: scroll just far enough to see the whole picture and its button.
function RepView:RevealPreview()
    local det = self.det
    local need = (det.previewBottom or 0) - det.scroll:GetHeight()
    if need > det.scroll:GetVerticalScroll() then det.scroll:UpdateScrollChildRect(); det.scroll:SetVerticalScroll(need) end
end

---------------------------------------------------------------------------
-- Refresh
---------------------------------------------------------------------------
function RepView:Refresh(query)
    self.query = ns.Search.Key(query)
    -- (re)build once the catalog and Blizzard's faction lists are read
    if (not reps or self.builtFor ~= ns.App.catalogVersion) and ns.App.lookups then
        build(); self.builtFor = ns.App.catalogVersion
        local name = RepView.selected and RepView.selected.name -- a new list: find the one you picked again
        RepView.selected = nil
        for _, g in ipairs(reps) do if g.name == name then RepView.selected = g; break end end
        if self.previewEntry then self.previewEntry = ns.Catalog.entries[self.previewEntry.recordID] end
    end
    reps = reps or {}
    local q = self.query
    local counts = { all = 0, collected = 0, canNow = 0, close = 0, cantYet = 0, otherSide = 0, others = 0, tReputation = 0, tRenown = 0, dReputation = {}, dRenown = {}, fAlliance = 0, fHorde = 0, fNeutral = 0 }
    local expN, expDecor, allDecor = {}, {}, { owned = 0, total = 0 }
    local visible = {}
    -- every expansion stays in the list, with 0 when the other filters leave nothing in it
    for _, g in ipairs(reps) do expN[g.exp], expDecor[g.exp] = 0, expDecor[g.exp] or { owned = 0, total = 0 } end
    for _, g in ipairs(reps) do
        g.stats = stats(g)
        -- order inside an expansion: closest first, collected last
        local b = g.stats.best
        local _, p = nextStep(g, b and b.have, b and b.frac)
        g.near = g.stats.owned == g.stats.total and -2 or (p or -1)
        if q ~= "" and not g.find then
            local words = { g.name }
            for _, it in ipairs(g.items) do words[#words + 1] = it.entry.info.name; ns.Search.Offer(words, it.offer) end
            g.find = ns.Search.Text(words)
        end
        local okSearch = q == "" or g.find:find(q, 1, true) ~= nil
        if okSearch then
            local tkey = g.renown and "renown" or "reputation"
            local okType = not next(types) or types[tkey]
            local okSide = not next(factions) or factions[g.side]
            local okShow = T.StatusFits(show, g.stats.status) or (show == "otherSide" and barred(g))
            local okExp = not next(expPicks) or expPicks[g.exp]
            -- each count follows the other filters
            if okSide and okShow and okExp then
                local k = g.renown and "Renown" or "Reputation"
                counts["t" .. k] = counts["t" .. k] + 1
                for _, it in ipairs(g.items) do T.Tally(counts["d" .. k], it.entry) end
            end
            if okType and okShow and okExp then counts["f" .. g.side] = counts["f" .. g.side] + 1 end
            if okType and okSide then
                if okExp then
                    counts.all = counts.all + 1
                    counts[g.stats.status] = counts[g.stats.status] + 1
                    if g.stats.status ~= "otherSide" and barred(g) then counts.otherSide = counts.otherSide + 1 end
                end
                if okShow then
                    expN[g.exp] = expN[g.exp] + 1
                    for _, it in ipairs(g.items) do T.Tally(expDecor[g.exp], it.entry); T.Tally(allDecor, it.entry) end
                    if okExp then visible[#visible + 1] = g end
                end
            end
        end
    end
    local exps = { all = allDecor }
    for name, n in pairs(expN) do exps[#exps + 1] = { name = name, n = n, decor = expDecor[name] } end
    table.sort(exps, function(a, b) return T.ExpOrder(a.name) < T.ExpOrder(b.name) end)
    self:BuildSide(counts, exps)
    local picks = {}
    if show then picks[#picks + 1] = { text = T.STATUS[show].label, st = show, off = function() show = nil end } end
    if types.reputation then picks[#picks + 1] = { text = "Reputation", art = TYPE_ART.reputation, off = function() types.reputation = nil end } end
    if types.renown then picks[#picks + 1] = { text = "Renown", art = TYPE_ART.renown, off = function() types.renown = nil end } end
    for _, fa in ipairs({ "Alliance", "Horde", "Neutral" }) do
        if factions[fa] then picks[#picks + 1] = { text = fa, atlas = T.ATLAS[fa], art = fa == "Neutral" and T.BOTH or nil, off = function() factions[fa] = nil end } end
    end
    for name in pairs(expPicks) do picks[#picks + 1] = { text = name, art = T.ExpArt(name), off = function() expPicks[name] = nil end } end
    T.FilterChips(self.chipBar, picks, function()
        show = nil; types = {}; factions = {}; expPicks = {}
    end, function() self:Refresh(self.query) end)
    self.box:ClearAllPoints()
    self.box:SetPoint("TOPLEFT", self.mid, "TOPLEFT", 0, self.chipBar:IsShown() and -(self.chipBar:GetHeight() + 12) or 0)
    self.box:SetPoint("BOTTOMRIGHT", self.mid, "BOTTOMRIGHT")
    -- oldest expansion first, as in every tab, then closest to the next decor
    table.sort(visible, function(a, b)
        local ea, eb = T.ExpOrder(a.exp), T.ExpOrder(b.exp)
        if ea ~= eb then return ea < eb end
        if a.exp ~= b.exp then return a.exp < b.exp end
        if a.near ~= b.near then return a.near > b.near end
        return a.name < b.name
    end)
    local mw = self.mid:GetWidth() or 0
    self.cols = mw > 0 and mw < TWO_COLS and 1 or 2
    local rows, lastExp, pair, expCount = {}, nil, nil, {}
    for _, g in ipairs(visible) do expCount[g.exp] = (expCount[g.exp] or 0) + 1 end
    for _, g in ipairs(visible) do
        if g.exp ~= lastExp then
            local n = expCount[g.exp]
            rows[#rows + 1] = { kind = "exp", text = g.exp, count = n .. (n == 1 and " faction" or " factions"), decor = expDecor[g.exp] }
            lastExp, pair = g.exp, nil
        end
        if pair and #pair.items < self.cols then pair.items[2] = g else pair = { kind = "cards", items = { g } }; rows[#rows + 1] = pair end
    end
    for _, r in ipairs(rows) do if r.kind == "cards" then self:Fit(r) end end
    -- other filters or search: from the top. Anything else keeps your place.
    local now = self.query .. "|" .. self.chipBar.key
    self.box:SetDataProvider(CreateDataProvider(rows), now == self.listKey and ScrollBoxConstants.RetainScrollPosition or ScrollBoxConstants.DiscardScrollPosition)
    self.listKey = now
    local selVisible = false
    for _, g in ipairs(visible) do if g == RepView.selected then selVisible = true end end
    if not selVisible then RepView.selected, self.previewEntry = visible[1], nil; self.det.scroll:SetVerticalScroll(0) end
    self:ShowFaction(RepView.selected)
    return #visible
end

-- the catalog changed (new data, a purchase): rebuild next time
function RepView.Reset() reps = nil end
