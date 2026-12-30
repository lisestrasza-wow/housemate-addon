-- Housemate: the main window (V3 design).
-- Top bar: title, search, character, sort, Settings, close. Tabs under it. Left: filters
-- (Status first, Character answers come from the top bar). Middle: the catalog
-- as big tiles, with a reputation strip when one character is picked. Right:
-- details. Move by the title bar, resize from the corner; both are saved.

local addonName, ns = ...
local T = ns.Theme
local Browser = { filters = {} }
ns.Browser = Browser

local DEFAULT_W, DEFAULT_H, MIN_W, MIN_H = 1280, 760, 1040, 620
local SIDE_W, GAP, MIN_TILE = 240, 12, 150
local HEADER_H, TABS_H, EDGE = 44, 32, 10 -- EDGE: from the window's border to its contents

Browser.useModels = true
local frame, search, panel, scrollBox, scrollBar, side, sideContent, charDrop, sortDrop
local gridArea, countText, filterBar
local sortBy, status, query = "canGet", nil, ""
local sortBefore -- your sort, while a search shows the best matches first
-- Catalog, Saved for Later and Favorites are the same view. Each keeps its own filters and picked item.
local views = { Catalog = {}, Later = { filters = {} }, Favorites = { filters = {} } }
local viewKey = "Catalog"
-- The tabs that show one of the player's lists (field = its name in App).
local LISTS = {
    Later = { field = "later", all = "All Saved", one = "saved", many = "saved", collected = true,
        empty = "Nothing saved yet. In Catalog, click the bookmark on decor you want to get soon." },
    Favorites = { field = "favorites", all = "All Favorites", one = "favorite", many = "favorites",
        empty = "No favorites yet. In Catalog, click the heart on decor you like." },
}
-- The list on screen; nil in the Catalog.
local function listNow() return LISTS[viewKey] and ns.App[LISTS[viewKey].field] end
local listBar -- the buttons above the tiles of a list
local picking  -- { [recordID] = true } while the player picks several to remove
local asking   -- recordIDs waiting for "Remove 3 items?"
local tagGroups, cols, tileW = {}, 5, 140
-- Only Status starts open.
local collapsed = { Currency = true, Faction = true, Expansion = true, Size = true, Patch = true, Theme = true, Style = true, Culture = true, profession = true, Source = true }

---------------------------------------------------------------------------
-- Per-item facts
---------------------------------------------------------------------------
local PROFESSIONS = { "Alchemy", "Blacksmithing", "Cooking", "Enchanting", "Engineering", "Inscription", "Jewelcrafting", "Leatherworking", "Tailoring", "Junkyard Tinkering" }

local function professionOf(o)
    local n = o.name or ""
    for _, p in ipairs(PROFESSIONS) do if n:find(p, 1, true) then return p end end
    return (n:gsub("%s*%(%d+%)%s*$", ""))
end

-- One way to buy it that needs gold and nothing else: no event, rank, quest,
-- achievement, class, race or first copy.
local function plainGold(o)
    if o.kind ~= "vendor" or not (o.cost and #o.cost > 0) then return false end
    for _, p in ipairs(o.cost) do if p.type ~= "money" then return false end end
    if o.availability and ns.Events.Requirement(o.availability) then return false end
    return not (o.reputation or o.renown or o.requiredQuest or o.requiredAchievement or o.class or o.races
        or o.covenant or o.after or o.endeavor or o.noteReq or #(o.learnedText or {}) > 0)
end
-- The data file marks it Gold Only and nothing the addon knows says otherwise.
local function goldOnly(entry)
    if not ns.Database.GoldOnly(entry.recordID) then return false end
    local plain = false
    for _, o in ipairs(entry.fixed.offers or {}) do
        if o.kind == "note" then
            if o.requiredQuest or o.requiredAchievement or o.reputation then return false end
        elseif (o.kind == "quest" or o.kind == "achievement") and o.name and not o.weekly then return false -- its vendor sells it only after that
        elseif plainGold(o) then plain = true end
    end
    return plain
end

local function facts(entry)
    local f = entry.facts
    if not f then
        f = { kinds = {}, tags = {}, profs = {}, needs = {}, cost = {}, name = (entry.info.name or ""):lower(), sources = {} }
        for _, o in ipairs(entry.fixed.offers or {}) do
            if o.kind ~= "note" then
                f.kinds[o.kind] = true
                if o.kind == "profession" then f.profs[professionOf(o)] = true end
                for _, p in ipairs(o.cost or {}) do
                    if p.id and (p.type == "currency" or p.type == "item") then f.cost[p.type .. ":" .. p.id] = true end
                end
                if o.availability and ns.Events.Requirement(o.availability) then f.event = true end
                if o.name then f.sources[#f.sources + 1] = o.name:lower() end
                for _, z in ipairs(o.zones or {}) do f.sources[#f.sources + 1] = z:lower() end
            end
            -- decor its vendor only sells after a quest or achievement is tagged as that too
            local quest = o.requiredQuest or (o.noteReq and o.noteReq:match("^Requires the quest ([^,]+)"))
            if quest then f.kinds.quest = true; f.needs.quest = quest end
            if o.requiredAchievement then f.kinds.achievement = true; f.needs.achievement = o.requiredAchievement end
        end
        local rec = ns.Recipes and entry.info.itemID and ns.Recipes[entry.info.itemID]
        if f.kinds.profession and not next(f.profs) and rec then f.profs[rec.p] = true end
        -- the data file adds the ways to get it that Blizzard's catalog text leaves out
        local more = ns.Database.Kinds(entry.recordID)
        for k, s in pairs(more) do
            if f.kinds[k] or (k == "promotion" and f.kinds.shop) then more[k] = nil
            else
                f.kinds[k] = true
                if s.name and s.name ~= "" then f.sources[#f.sources + 1] = s.name:lower() end
            end
        end
        local prof = ns.Database.Profession(entry.recordID)
        if prof and f.kinds.profession and not next(f.profs) then f.profs[prof] = true end
        f.cost.gold = goldOnly(entry) or nil
        local hasExp = false
        for id in pairs(entry.info.dataTagsByID or {}) do
            id = tonumber(id) or id
            f.tags[id] = true
            hasExp = hasExp or ns.Database.IsExpansionTag(id)
        end
        -- Blizzard's own expansion tag first, the data file when there is none
        local exp = not hasExp and ns.Database.ExpansionTag(entry.recordID)
        if exp then f.tags[exp] = true end
        local list = {}
        for k in pairs(f.kinds) do list[#list + 1] = T.KIND[k] or k end
        table.sort(list)
        f.kindText = table.concat(list, " · ")
        if f.kinds.event then f.kinds.event, f.event = nil, true end -- one mark for events, so the count matches the filter
        local p = next(f.profs)
        if p then f.kindText = p end
        for _, k in ipairs({ "vendor", "quest", "achievement", "profession", "drop", "treasure", "promotion", "shop" }) do
            if f.kinds[k] then f.mainKind = k; break end
        end
        if f.event then f.mainKind = "event" end
        f.mainProf = p
        -- every way to get it, in a fixed order, with a tooltip line each
        f.order, f.tipFor = {}, {}
        if f.event then f.order[1] = "event" end
        for _, k in ipairs({ "vendor", "quest", "achievement", "profession", "drop", "treasure", "promotion", "shop" }) do
            if f.kinds[k] then f.order[#f.order + 1] = k end
        end
        for k, name in pairs(f.needs) do f.tipFor[k] = (T.KIND[k] or k) .. ": " .. name; f.sources[#f.sources + 1] = name:lower() end
        for k, s in pairs(more) do
            if not f.tipFor[k] then
                f.tipFor[k] = (T.KIND[k] or k) .. ((s.name or "") ~= "" and (": " .. s.name) or "") .. ((s.zone or "") ~= "" and (", " .. s.zone) or "")
            end
        end
        local fac, anyNeutral = nil, false
        for _, o in ipairs(entry.fixed.offers or {}) do
            if o.kind ~= "note" then
                local k = o.kind
                if not f.tipFor[k] then
                    local z = o.zones and o.zones[1]
                    f.tipFor[k] = (T.KIND[k] or k) .. (o.name and (": " .. o.name) or "") .. (z and z ~= "" and (", " .. z) or "")
                    if k == "profession" and p then f.tipFor[k] = p end
                end
                if o.availability and not f.tipFor.event then
                    local req = ns.Events.Requirement(o.availability)
                    if req then f.tipFor.event = req.label or o.availability end
                end
                local of = o.faction
                if not of and o.zoneFaction then
                    for _, zf in pairs(o.zoneFaction) do if of and zf ~= of then of = "mixed" else of = zf end end
                end
                if not of or of == "mixed" then anyNeutral = true
                elseif fac and fac ~= of then anyNeutral = true
                else fac = of end
            end
        end
        -- Blizzard's catalog text leaves out the other faction's sellers, so add the
        -- stored ones: the answer is the same whichever character is reading it.
        local stored = ns.FactionLabels and ns.FactionLabels.offerFaction
        for _, of in pairs(stored and stored[entry.recordID] or {}) do
            if fac and fac ~= of then anyNeutral = true else fac = of end
        end
        f.factionOnly = (not anyNeutral) and fac or nil
        f.side = f.factionOnly or "both"
        entry.facts = f
    end
    return f
end

local owned = ns.App.Owned
local bucket = ns.App.Bucket -- status, progress (kept until something changes)

Browser.Facts = function(entry) return facts(entry) end
Browser.Owned = function(info) return owned(info) end
Browser.Bucket = function(entry) return bucket(entry) end

function Browser.ExpansionName(entry)
    local g = Browser.expansionGroup
    if not g then return nil end
    local f = facts(entry)
    for _, t in pairs(g.tags or {}) do if t.tagID and f.tags[t.tagID] then return t.tagName end end
    return nil
end

---------------------------------------------------------------------------
-- Filtering and sorting
---------------------------------------------------------------------------
local function groupActive(g) for _ in pairs(Browser.filters[g] or {}) do return true end return false end

local function anyOf(picked, set) for k in pairs(picked) do if set[k] then return true end end return false end
local groupOfTag = {} -- [tagID] = its group's name

-- The filters with something picked, worked out once per redraw: { key = the section, test = fits(facts, entry) }.
local function activeFilters()
    local list, picks = {}, Browser.filters
    local function add(key, test) if groupActive(key) then list[#list + 1] = { key = key, test = test } end end
    add("side", function(f) return picks.side[f.side] end)
    add("size", function(_, e) return picks.size[e.info.size] end)
    add("patch", function(_, e) return picks.patch[ns.Patches.Of(e.recordID) or 0] end)
    add("cost", function(f) return anyOf(picks.cost, f.cost) end)
    add("source", function(f) return anyOf(picks.source, f.kinds) or picks.source.event and f.event end)
    add("prof", function(f) return anyOf(picks.prof, f.profs) end)
    for _, g in ipairs(tagGroups) do
        local name = g.groupName
        add(name, function(f) return anyOf(picks[name], f.tags) end)
    end
    if status then list[#list + 1] = { key = "status", test = function(_, e) return T.StatusFits(status, (bucket(e))) end } end
    return list
end

-- nil: it fits. Else the first filter it doesn't fit, and true when it fails more than that one (or the search).
local function failing(entry, list)
    local f = facts(entry)
    if query ~= "" then
        if not f.find then
            local words = { entry.info.name or "" }
            for _, s in ipairs(f.sources) do words[#words + 1] = s end
            for _, o in ipairs(entry.fixed.offers or {}) do ns.Search.Offer(words, o) end
            f.find = ns.Search.Text(words)
        end
        if not f.find:find(query, 1, true) then return "search", true end
    end
    local miss
    for _, g in ipairs(list) do
        if not g.test(f, entry) then
            if miss then return miss, true end
            miss = g.key
        end
    end
    return miss, false
end

-- Sorting: the catalog is put in name order once, then each redraw only has to
-- group it by rank (a whole number, lowest first). Same-rank items stay in name order.
local RANK = { canNow = 1, close = 2, others = 3, cantYet = 4, otherSide = 5, collected = 6 }
local function sortRank(entry)
    if sortBy == "name" or sortBy == "nameDesc" then return 1 end
    if sortBy == "canGet" then return RANK[bucket(entry)] or 3 end
    if sortBy == "closest" then
        local b, p = bucket(entry)
        if b == "canNow" then return 0 end
        if p and (b == "close" or b == "cantYet") then return 1000 - math.floor(p * 999) end
        return 2000
    end
    if sortBy == "newest" then return ns.Patches.Of(entry.recordID) or 99 end -- 1 = the newest patch
    local f = facts(entry)
    if sortBy == "expansion" then
        local order, best = Browser.expansionOrder or {}, 99
        for tagID in pairs(f.tags) do if order[tagID] and order[tagID] < best then best = order[tagID] end end
        return best
    end
    if query == "" then return 3 end
    local at = ns.Search.Key(f.name):find(query, 1, true)
    return at == 1 and 1 or at and 2 or 3
end

local byName, byNameVersion
local function nameOrder()
    if not byName or byNameVersion ~= ns.App.catalogVersion then
        byName, byNameVersion = {}, ns.App.catalogVersion
        for _, e in pairs(ns.Catalog.entries) do byName[#byName + 1] = e end
        table.sort(byName, function(a, b)
            local na, nb = a.info.name or "", b.info.name or ""
            if na ~= nb then return na < nb end
            return a.recordID < b.recordID
        end)
    end
    return byName
end

-- Every count follows the other filters: a section's numbers leave out only its own picks, so
-- each number is what you'd see after a click.
local function results()
    local counts = { collected = 0, canNow = 0, close = 0, cantYet = 0, otherSide = 0, others = 0, all = 0, source = {}, prof = {}, cost = {}, side = {},
        size = {}, ownedSize = {}, patch = {}, ownedPatch = {}, tags = {}, ownedTags = {}, exp = 0, ownedExp = 0 }
    local filters = activeFilters()
    local ranks, byRank = {}, {}
    local only = listNow()
    if not next(groupOfTag) then
        for _, g in ipairs(tagGroups) do for _, t in pairs(g.tags or {}) do if t.tagID then groupOfTag[t.tagID] = g.groupName end end end
    end
    local function plus(set, k) if k then set[k] = (set[k] or 0) + 1 end end
    for _, entry in ipairs(nameOrder()) do
        local miss, more = nil, true
        if not only or only[entry.recordID] then miss, more = failing(entry, filters) end
        if not more then
            local f, info = facts(entry), entry.info
            local isOwned = owned(info) > 0
            if not miss or miss == "status" then
                counts.all = counts.all + 1
                plus(counts, (bucket(entry)))
            end
            if not miss or miss == "source" then
                for k in pairs(f.kinds) do plus(counts.source, k) end
                if f.event then plus(counts.source, "event") end
            end
            if not miss or miss == "prof" then for p in pairs(f.profs) do plus(counts.prof, p) end end
            if not miss or miss == "cost" then for k in pairs(f.cost) do plus(counts.cost, k) end end
            if not miss or miss == "side" then plus(counts.side, f.side) end
            if not miss or miss == "size" then
                plus(counts.size, info.size)
                if isOwned then plus(counts.ownedSize, info.size) end
            end
            if not miss or miss == "patch" then
                local p = ns.Patches.Of(entry.recordID)
                plus(counts.patch, p)
                if isOwned then plus(counts.ownedPatch, p) end
            end
            if not miss or miss == "Expansion" then
                counts.exp = counts.exp + 1
                if isOwned then counts.ownedExp = counts.ownedExp + 1 end
            end
            for id in pairs(f.tags) do
                if not miss or groupOfTag[id] == miss then
                    plus(counts.tags, id)
                    if isOwned then plus(counts.ownedTags, id) end
                end
            end
            if not miss then
                local k = sortRank(entry)
                local group = byRank[k]
                if not group then group = {}; byRank[k] = group; ranks[#ranks + 1] = k end
                group[#group + 1] = entry
            end
        end
    end
    table.sort(ranks)
    local list = {}
    for _, r in ipairs(ranks) do for _, e in ipairs(byRank[r]) do list[#list + 1] = e end end
    if sortBy == "nameDesc" then
        local n = #list
        for i = 1, math.floor(n / 2) do list[i], list[n + 1 - i] = list[n + 1 - i], list[i] end
    end
    return list, counts
end

---------------------------------------------------------------------------
-- Tiles
---------------------------------------------------------------------------
local TILE_BORDER = T.line

-- The item itself: the real 3D model (sharp at any size), the icon as fallback.
local function showModel(tile, info)
    if not Browser.useModels or not info.asset or not tile.scene then return false end
    if tile.modelRecord == info.recordID then return true end
    local ok = pcall(function()
        local sceneID = info.uiModelSceneID or (Constants and Constants.HousingCatalogConsts and Constants.HousingCatalogConsts.HOUSING_CATALOG_DECOR_MODELSCENEID_DEFAULT)
        tile.scene:TransitionToModelSceneID(sceneID, CAMERA_TRANSITION_TYPE_IMMEDIATE, CAMERA_MODIFICATION_TYPE_DISCARD, true)
        local actor = tile.scene:GetActorByTag("decor")
        if not actor then error("no actor") end
        actor:SetPreferModelCollisionBounds(true)
        actor:SetModelByFileID(info.asset)
    end)
    tile.modelRecord = ok and info.recordID or nil
    return ok
end

local function setupTile(tile)
    if tile.init then return end
    tile.init = true
    T.Flat(tile, T.tile, TILE_BORDER, 8)
    -- a soft spotlight behind the item and a faint top edge, so the item sits in a lit frame
    tile.glow = tile:CreateTexture(nil, "BACKGROUND", nil, -5)
    tile.glow:SetTexture(T.MEDIA .. "glow"); T.OnTheme(function() tile.glow:SetVertexColor(T.accentRGB[1], T.accentRGB[2], T.accentRGB[3], 0.16) end)
    tile.glow:SetPoint("TOPLEFT", 6, -6); tile.glow:SetPoint("BOTTOMRIGHT", -6, 30)
    tile.shine = tile:CreateTexture(nil, "BORDER", nil, -6)
    tile.shine:SetColorTexture(1, 1, 1, 0.05); tile.shine:SetHeight(1)
    tile.shine:SetPoint("TOPLEFT", 10, -2); tile.shine:SetPoint("TOPRIGHT", -10, -2)
    local okS, scene = pcall(CreateFrame, "ModelScene", nil, tile, "NonInteractableModelSceneMixinTemplate")
    if okS and scene then
        scene:SetPoint("TOPLEFT", 6, -6); scene:SetPoint("BOTTOMRIGHT", -6, 34)
        scene:EnableMouse(false)
        tile.scene = scene
    end
    tile.icon = tile:CreateTexture(nil, "ARTWORK")
    tile.icon:SetPoint("CENTER", 0, 14)
    -- status (bottom-right): the same icon as the Status list on the left (word in the tooltip)
    tile.status = CreateFrame("Frame", nil, tile); tile.status:SetSize(24, 24); tile.status:SetPoint("BOTTOMRIGHT", -8, 8)
    T.Flat(tile.status, T.well, T.line)
    tile.status.icon = tile.status:CreateTexture(nil, "OVERLAY"); tile.status.icon:SetSize(16, 16); tile.status.icon:SetPoint("CENTER")
    tile.bar = T.Bar(tile, 4)
    tile.bar:SetPoint("RIGHT", tile.status, "LEFT", -6, 0)
    tile.bar:SetWidth(36)
    -- source icons (bottom-left), each with its own tooltip
    tile.srcIcons = {}
    for i = 1, 3 do
        local b = CreateFrame("Button", nil, tile)
        b:SetSize(24, 24)
        b:SetPoint("BOTTOMLEFT", 8 + (i - 1) * 28, 8)
        b.tex = b:CreateTexture(nil, "OVERLAY"); b.tex:SetSize(16, 16); b.tex:SetPoint("CENTER")
        b:SetScript("OnEnter", function(self)
            tile:GetScript("OnEnter")(tile)
            if T.PopupOpen() then return end
            GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
            GameTooltip:SetText(self.tip or "", 1, 1, 1, 1, true)
            GameTooltip:Show()
        end)
        b:SetScript("OnLeave", function() tile:GetScript("OnLeave")(tile) end)
        b:SetScript("OnClick", function() if tile.entry then Browser.Select(tile.entry) end end)
        tile.srcIcons[i] = b
    end
    -- faction-only decor: the faction icon, top-right
    tile.faction = tile:CreateTexture(nil, "OVERLAY"); tile.faction:SetSize(22, 22); tile.faction:SetPoint("TOPRIGHT", -8, -8)
    -- Favorites and Save for Later, top-left
    local function mark(art, x, toggle)
        local m = T.Mark(tile, art); m:SetPoint("TOPLEFT", x, -8)
        m:SetScript("OnEnter", function(self)
            self.over = true; self:Paint()
            tile:GetScript("OnEnter")(tile)
            self:Tip()
        end)
        m:SetScript("OnLeave", function(self)
            self.over = false; self:Paint()
            tile:GetScript("OnLeave")(tile)
        end)
        m:SetScript("OnClick", function(self)
            if not tile.entry then return end
            if picking then Browser.Pick(tile.entry) else toggle(tile.entry.recordID) end
            if self:IsShown() and self.over then self:Tip() end
        end)
        return m
    end
    tile.heart = mark("heart", 8, ns.App.ToggleFavorite)
    tile.later = mark("later", 36, ns.App.ToggleLater)
    tile:SetScript("OnClick", function(self)
        if not self.entry then return end
        if picking then Browser.Pick(self.entry) end
        Browser.Select(self.entry)
    end)
    tile:SetScript("OnEnter", function(self)
        if not (panel and panel.entry == self.entry) then T.Ring(self, T.hover) end
        if not self.entry or T.PopupOpen() then return end
        GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
        GameTooltip:SetText(self.entry.info.name or "", 1, 1, 1)
        if self.tip and self.tip ~= "" then GameTooltip:AddLine(self.tip, 0.85, 0.85, 0.85, true) end
        GameTooltip:Show()
    end)
    tile:SetScript("OnLeave", function(self)
        GameTooltip:Hide()
        local sel = panel and panel.entry == self.entry
        local c = sel and T.accentRGB or TILE_BORDER
        T.Ring(self, c)
    end)
end

-- The heart is on all decor; the bookmark on decor you don't have yet, and on collected decor
-- that's still saved. While you pick several there's only a tick box.
local function markTile(tile)
    local id = tile.entry.recordID
    local saved = ns.App.later and ns.App.later[id]
    if picking then tile.heart:Set(picking[id], true) else tile.heart:Set(ns.App.favorites and ns.App.favorites[id], false) end
    tile.later:Set(saved, false)
    tile.later:SetShown(not picking and (saved ~= nil or owned(tile.entry.info) == 0))
end

local function fillTile(tile, entry)
    setupTile(tile)
    local info = entry.info
    tile.entry = entry
    local f = facts(entry)
    -- the item: model, or the icon at a size it stays sharp
    if showModel(tile, info) then
        tile.scene:Show(); tile.icon:Hide()
    else
        if tile.scene then tile.scene:Hide() end
        local iconSize = math.min(math.floor(tileW * 0.6), 96)
        tile.icon:SetSize(iconSize, iconSize)
        if info.iconTexture then tile.icon:SetTexture(info.iconTexture) elseif info.iconAtlas then tile.icon:SetAtlas(info.iconAtlas) end
        tile.icon:Show()
    end
    -- source icons (bottom): up to 3, its own colour each, text in the tooltip
    local shown = 0
    local maxIcons = tileW >= 190 and 3 or 2 -- leave room for the status on the right
    for _, k in ipairs(f.order) do
        if shown < maxIcons then
            local b = tile.srcIcons[shown + 1]
            T.Flat(b, T.well, T.line)
            if T.SetSourceIcon(b.tex, k, k == "profession" and f.mainProf or nil) then
                b.tip = f.tipFor[k] or T.KIND[k] or k
                b:Show(); shown = shown + 1
            end
        end
    end
    for i = shown + 1, 3 do tile.srcIcons[i]:Hide() end
    if f.factionOnly and T.HasAtlas(T.ATLAS[f.factionOnly] or "") then
        tile.faction:SetAtlas(T.ATLAS[f.factionOnly]); tile.faction:Show()
    else tile.faction:Hide() end
    -- status (bottom-right): the same icon as the Status list, collected included
    local isOwned = owned(info) > 0
    tile.status:Hide(); tile.bar:Hide()
    local a = ns.App.Answer(entry)
    local tip = ""
    if isOwned then
        T.SetStatusIcon(tile.status.icon, "collected"); tile.status:Show()
        tip = "Collected · " .. owned(info)
    else
        local b = bucket(entry)
        local _, detail, p = ns.ItemPanel.Badge(a.res, "")
        if T.SetStatusIcon(tile.status.icon, b) then
            tile.status:Show()
            if b == "close" and p then tile.bar:SetProgress(p); tile.bar:Show() end
        end
        tip = T.STATUS[b] and T.STATUS[b].label or ""
        if b ~= "canNow" and b ~= "otherSide" and detail and detail ~= "" then tip = tip .. ": " .. detail end
    end
    tile.tip = tip
    markTile(tile)
    local sel = panel and panel.entry == entry
    local c = sel and T.accentRGB or TILE_BORDER
    T.Ring(tile, c)
    tile:Show()
end

local function initRow(row, data)
    row.tiles = row.tiles or {}
    for i = 1, math.max(cols, #row.tiles) do
        local tile = row.tiles[i]
        local entry = data.items[i]
        if entry then
            if not tile then tile = CreateFrame("Button", nil, row); row.tiles[i] = tile end
            tile:ClearAllPoints()
            tile:SetSize(tileW, tileW)
            tile:SetPoint("TOPLEFT", (i - 1) * (tileW + GAP), 0)
            fillTile(tile, entry)
        elseif tile then
            tile:Hide()
        end
    end
end

---------------------------------------------------------------------------
-- Left: filters (Blizzard's tag labels)
---------------------------------------------------------------------------
local SOURCES = {
    { "vendor", "Vendor" }, { "quest", "Quest" }, { "achievement", "Achievement" }, { "profession", "Profession" },
    { "drop", "Drop" }, { "treasure", "Treasure" }, { "promotion", "Promotion" }, { "shop", "Shop" }, { "event", "Event" },
}
-- Which side can get it. An Alliance and a Horde seller together make "Both".
local SIDES = { { "Alliance", "Alliance" }, { "Horde", "Horde" }, { "both", "Neutral" } }
-- Newest first, like Blizzard's currency list. Miscellaneous: not from one expansion.
local MISC = "Miscellaneous"
local COST_GROUPS = { MISC, "Midnight", "The War Within", "Dragonflight", "Shadowlands", "Battle for Azeroth", "Legion",
    "Warlords of Draenor", "Mists of Pandaria", "Cataclysm", "Wrath of the Lich King", "Burning Crusade", "Classic" }
local costOpen = {} -- [group] = true while unfolded

-- "currency:1220" or "item:274481" -> kind, ID, name, icon
local function costInfo(key)
    local kind, id = key:match("^(%a+):(%d+)$")
    id = tonumber(id)
    if kind == "currency" then
        local c = ns.Live.g.currency(id)
        return kind, id, c and c.name or "", c and c.iconFileID
    end
    return kind, id, T.ItemName(id) or "...", C_Item.GetItemIconByID(id)
end

local sidebar

local function toggle(group, key)
    Browser.filters[group] = Browser.filters[group] or {}
    Browser.filters[group][key] = (not Browser.filters[group][key]) or nil
    Browser.Refresh()
end
local function isOn(group, key) return Browser.filters[group] and Browser.filters[group][key] or false end

local function header(text, key)
    sidebar:Header(text, key and collapsed[key], key and function() collapsed[key] = not collapsed[key]; Browser.Refresh() end)
end

local staticCounts -- which rows the side menu has: everything in this view, whatever the filters
function Browser.ResetCounts() staticCounts = nil end -- also when the view or the saved list changes
local function computeStatic()
    staticCounts = { cost = {}, source = {}, prof = {}, size = {}, tags = {}, patch = {} }
    local only = listNow()
    for _, entry in pairs(ns.Catalog.entries) do
        if not only or only[entry.recordID] then
            local f = facts(entry)
            for k in pairs(f.kinds) do staticCounts.source[k] = true end
            if f.event then staticCounts.source.event = true end
            for p in pairs(f.profs) do staticCounts.prof[p] = true end
            for k in pairs(f.cost) do staticCounts.cost[k] = (staticCounts.cost[k] or 0) + 1 end -- also their order
            for id in pairs(f.tags) do staticCounts.tags[id] = true end
            local p, s = ns.Patches.Of(entry.recordID), entry.info.size
            if p then staticCounts.patch[p] = true end
            if s then staticCounts.size[s] = true end
        end
    end
end

-- "Balance: 1,240" for the picked character, and true when that's nothing.
local function heldText(kind, id)
    local n = ns.App.Held(kind, id)
    if not n then return nil end
    return "Balance: " .. T.Number(kind == "money" and math.floor(n / 10000) or n), n == 0 -- the row already has the icon
end

local function buildCurrency(counts)
    local function row(key, kind, id, name, icon, atlas, indent)
        local sub, none = heldText(kind, id)
        sidebar:Row({ text = name, count = counts.cost[key] or 0, on = isOn("cost", key), indent = indent, atlas = atlas, tex = icon,
            sub = sub, dim = none, tip = name, onClick = function() toggle("cost", key) end })
    end
    row("gold", "money", nil, "Gold", nil, "coin-gold")
    local groups = {}
    for key in pairs(staticCounts.cost) do
        if key ~= "gold" then
            local kind, id, name, icon = costInfo(key)
            local exp = ns.Corrections.costExpansion[kind][id] or MISC
            groups[exp] = groups[exp] or {}
            table.insert(groups[exp], { key = key, kind = kind, id = id, name = name, icon = icon })
        end
    end
    for _, exp in ipairs(COST_GROUPS) do
        local list = groups[exp]
        if list then
            sidebar:Row({ text = exp, art = T.ExpArt(exp) or T.MEDIA .. "tab_vendors", fold = costOpen[exp] and "–" or "+", onClick = function() costOpen[exp] = not costOpen[exp]; Browser.Refresh() end })
            if costOpen[exp] then
                table.sort(list, function(x, y) -- most decor first
                    local nx, ny = staticCounts.cost[x.key], staticCounts.cost[y.key]
                    if nx ~= ny then return nx > ny end
                    return x.key < y.key
                end)
                for _, c in ipairs(list) do row(c.key, c.kind, c.id, c.name, c.icon, nil, 10) end
            end
        end
    end
end

local function buildSide(counts)
    if not staticCounts then computeStatic() end
    sidebar = sidebar or T.Sidebar(sideContent)
    sidebar:Begin()

    header("Status")
    local function pick(key) return function() status = key; Browser.Refresh() end end
    sidebar:Row({ text = LISTS[viewKey] and LISTS[viewKey].all or "All Items", count = counts.all, on = status == nil, onClick = pick(nil) })
    sidebar:Row({ text = "Collected", count = counts.collected, on = status == "collected", st = "collected", onClick = pick("collected") })
    sidebar:Row({ text = "Uncollected", count = counts.all - counts.collected, on = status == "missing", st = "missing", onClick = pick("missing") })
    sidebar:Line()
    T.StatusRows(sidebar, counts, status, pick)
    sidebar:Gap()

    header("Currency", "Currency")
    if not collapsed.Currency then buildCurrency(counts) end
    sidebar:Gap()

    header("Faction", "Faction")
    for _, s in ipairs(collapsed.Faction and {} or SIDES) do
        sidebar:Row({ text = s[2], count = counts.side[s[1]] or 0, on = isOn("side", s[1]), atlas = T.ATLAS[s[1]], art = s[1] == "both" and T.BOTH or nil,
            onClick = function() toggle("side", s[1]) end })
    end
    sidebar:Gap()

    header("Source", "Source")
    for _, s in ipairs(collapsed.Source and {} or SOURCES) do
        local n = staticCounts.source[s[1]] and (counts.source[s[1]] or 0)
        if n then
            local prof = s[1] == "profession"
            local own = prof and T.HasAtlas("UI-HUD-MicroMenu-Professions-Up") and "UI-HUD-MicroMenu-Professions-Up" or nil
            sidebar:Row({ text = s[2] .. (prof and (collapsed.profession and "  +" or "  –") or ""), count = n, on = isOn("source", s[1]),
                atlas = own, src = not prof and s[1] or nil, prof = prof and not own and "Blacksmithing" or nil,
                onClick = function()
                    if not prof then return toggle("source", s[1]) end
                    -- Profession: the first click filters and opens its list, the next one undoes both
                    local on = not isOn("source", "profession")
                    collapsed.profession = not on
                    Browser.filters.source = Browser.filters.source or {}
                    Browser.filters.source.profession = on or nil
                    if not on then Browser.filters.prof = {} end
                    Browser.Refresh()
                end })
            if s[1] == "profession" and not collapsed.profession then
                local profs = {}
                for p in pairs(staticCounts.prof) do profs[#profs + 1] = p end
                table.sort(profs)
                for _, p in ipairs(profs) do
                    sidebar:Row({ text = p, count = counts.prof[p] or 0, on = isOn("prof", p), indent = 18, prof = p, onClick = function() toggle("prof", p) end })
                end
            end
        end
    end
    sidebar:Gap()

    -- Blizzard's own tag groups, each its own section
    local function tagSection(g)
        header(g.groupName, g.groupName)
        if collapsed[g.groupName] then return end
        local tags = {}
        for _, t in pairs(g.tags or {}) do if t.tagID and staticCounts.tags[t.tagID] then tags[#tags + 1] = t end end
        table.sort(tags, function(a, b) return (a.orderIndex or 0) < (b.orderIndex or 0) or ((a.orderIndex or 0) == (b.orderIndex or 0) and (a.tagName or "") < (b.tagName or "")) end)
        local exp = g.groupName == "Expansion"
        if exp then
            sidebar:Row({ text = "All Expansions", owned = counts.ownedExp, total = counts.exp, on = not groupActive("Expansion"), art = T.EXP_ALL,
                onClick = function() Browser.filters.Expansion = {}; Browser.Refresh() end })
        end
        for _, t in ipairs(tags) do
            local have, total = counts.ownedTags[t.tagID] or 0, counts.tags[t.tagID] or 0
            sidebar:Row({ text = t.tagName or "", icon = T.TagIcon(t.tagID), on = isOn(g.groupName, t.tagID), onClick = function() toggle(g.groupName, t.tagID) end,
                art = exp and T.ExpArt(t.tagName) or nil, owned = have, total = total,
                tip = t.tagName, tipBody = T.Number(have) .. " of " .. T.Number(total) .. " decor collected" })
        end
    end
    -- the patch that added the decor, newest first
    local function patchSection()
        header("Patch", "Patch")
        for i, name in ipairs(collapsed.Patch and {} or ns.Patches.NAMES) do
            local have, total = counts.ownedPatch[i] or 0, counts.patch[i] or 0
            if staticCounts.patch[i] then
                sidebar:Row({ text = name, owned = have, total = total, on = isOn("patch", i), onClick = function() toggle("patch", i) end,
                    tip = "Added in " .. name, tipBody = T.Number(have) .. " of " .. T.Number(total) .. " decor collected" })
            end
        end
    end
    local order = { "Expansion", "Patch", "Size", "Theme", "Style", "Culture" }
    local done = {}
    for _, name in ipairs(order) do
        if name == "Size" then
            header("Size", "Size")
            if not collapsed.Size then
                for _, s in ipairs({ 65, 66, 67, 68, 69 }) do
                    if staticCounts.size[s] then
                        local have, total = counts.ownedSize[s] or 0, counts.size[s] or 0
                        sidebar:Row({ text = T.SIZE[s], icon = T.TagIcon(s), owned = have, total = total, on = isOn("size", s), onClick = function() toggle("size", s) end,
                            tip = T.SIZE[s], tipBody = T.Number(have) .. " of " .. T.Number(total) .. " decor collected" })
                    end
                end
            end
            done.Size = true
        elseif name == "Patch" then
            patchSection()
        else
            for _, g in ipairs(tagGroups) do if g.groupName == name then tagSection(g); done[name] = true end end
        end
    end
    for _, g in ipairs(tagGroups) do if not done[g.groupName] and g.groupName ~= "Size" then tagSection(g) end end
    sidebar:Finish()
end

---------------------------------------------------------------------------
-- Window
---------------------------------------------------------------------------
-- in alphabetical order
local SORTS = { { "best", "Best Match" }, { "canGet", "Can Get Now First" }, { "closest", "Closest to Getting" }, { "expansion", "Expansion" },
    { "name", "Name A–Z" }, { "nameDesc", "Name Z–A" }, { "newest", "Newest First" } }

local function saveWindow()
    local w = ns.App.window
    if not (w and frame) then return end
    local point, _, rel, x, y = frame:GetPoint(1)
    w.point, w.rel, w.x, w.y = point, rel, x, y
    w.w, w.h = frame:GetWidth(), frame:GetHeight()
end

local function layout()
    local panelW = ns.ItemPanel.WIDTH
    local barH = LISTS[viewKey] and 40 or 0
    local chipsH = barH
    if filterBar then
        filterBar:ClearAllPoints()
        filterBar:SetPoint("TOPLEFT", gridArea, "TOPLEFT", 12, -10 - barH); filterBar:SetPoint("RIGHT", gridArea, "RIGHT", -12, 0)
        if filterBar:IsShown() then chipsH = barH + filterBar:GetHeight() + 12 end
    end
    local availW = frame:GetWidth() - SIDE_W - panelW - EDGE - 24 - 20 - 16
    cols = math.max(2, math.floor((availW + GAP) / (MIN_TILE + GAP)))
    tileW = math.floor((availW - GAP * (cols - 1)) / cols)
    scrollBox:ClearAllPoints()
    scrollBox:SetPoint("TOPLEFT", gridArea, "TOPLEFT", 12, -(12 + chipsH))
    scrollBox:SetPoint("BOTTOMLEFT", gridArea, "BOTTOMLEFT", 12, 28)
    scrollBox:SetWidth(availW)
end

-- Chips for every active filter: click one to remove it, or clear them all.
function Browser.BuildFilterChips()
    local picks = {}
    if status then picks[#picks + 1] = { text = T.STATUS[status] and T.STATUS[status].label or status, st = status, off = function() status = nil end } end
    for _, s in ipairs(SOURCES) do
        if isOn("source", s[1]) then picks[#picks + 1] = { text = s[2], src = s[1], off = function() Browser.filters.source[s[1]] = nil end } end
    end
    for key in pairs(Browser.filters.cost or {}) do
        local _, name, icon
        if key ~= "gold" then _, _, name, icon = costInfo(key) end
        picks[#picks + 1] = { text = name or "Gold", tex = icon, atlas = not name and "coin-gold" or nil, off = function() Browser.filters.cost[key] = nil end }
    end
    for _, s in ipairs(SIDES) do
        if isOn("side", s[1]) then picks[#picks + 1] = { text = s[2], atlas = T.ATLAS[s[1]], art = s[1] == "both" and T.BOTH or nil, off = function() Browser.filters.side[s[1]] = nil end } end
    end
    for p in pairs(Browser.filters.prof or {}) do picks[#picks + 1] = { text = p, prof = p, off = function() Browser.filters.prof[p] = nil end } end
    for s in pairs(Browser.filters.size or {}) do picks[#picks + 1] = { text = T.SIZE and T.SIZE[s] or tostring(s), icon = T.TagIcon(s), off = function() Browser.filters.size[s] = nil end } end
    for p in pairs(Browser.filters.patch or {}) do picks[#picks + 1] = { text = "Patch " .. ns.Patches.NAMES[p], off = function() Browser.filters.patch[p] = nil end } end
    for _, g in ipairs(tagGroups) do
        for id in pairs(Browser.filters[g.groupName] or {}) do
            local name
            for _, t in pairs(g.tags or {}) do if t.tagID == id then name = t.tagName end end
            picks[#picks + 1] = { text = name or "", icon = T.TagIcon(id), art = g.groupName == "Expansion" and T.ExpArt(name) or nil, off = function() Browser.filters[g.groupName][id] = nil end }
        end
    end
    T.FilterChips(filterBar, picks, function()
        status = nil
        for k in pairs(Browser.filters) do Browser.filters[k] = {} end
    end, Browser.Refresh)
end

---------------------------------------------------------------------------
-- Saved for Later and Favorites: remove one with its bookmark or heart, or several from this bar
---------------------------------------------------------------------------
local function items(n) return T.Number(n) .. (n == 1 and " item" or " items") end

-- How much is on the list, and which of it you have by now, whatever the filters show.
local function savedNow()
    local list, all, collected = listNow() or {}, 0, {}
    for _, e in pairs(ns.Catalog.entries) do
        if list[e.recordID] then
            all = all + 1
            if owned(e.info) > 0 then collected[#collected + 1] = e.recordID end
        end
    end
    return all, collected
end

local function stopPicking() picking, asking = nil, nil end

function Browser.Pick(entry)
    picking[entry.recordID] = (not picking[entry.recordID]) or nil
    asking = nil
    Browser.Marks()
end

local function buildListBar()
    local bar = CreateFrame("Frame", nil, gridArea)
    bar:SetHeight(28)
    bar:SetPoint("TOPLEFT", 12, -10); bar:SetPoint("TOPRIGHT", -30, -10)
    bar.text = bar:CreateFontString(nil, "OVERLAY", "HousemateBody"); bar.text:SetPoint("LEFT", 2, 0)
    bar.text:SetJustifyH("LEFT"); bar.text:SetWordWrap(false)
    bar.buttons = {}
    local function button(key, onClick, kind)
        local b = ns.theme:CreateButton(bar, { text = "", height = 28, kind = kind })
        b.label:SetFont(STANDARD_TEXT_FONT, 12, "")
        b:SetScript("OnClick", onClick)
        bar.buttons[key] = b
    end
    local function redraw() Browser.Marks() end
    button("select", function() picking = {}; redraw() end)
    button("collected", function() local _, ids = savedNow(); asking = ids; redraw() end)
    button("all", function() for _, e in ipairs(bar.list or {}) do picking[e.recordID] = true end; redraw() end)
    button("remove", function()
        asking = {}
        for id in pairs(picking) do asking[#asking + 1] = id end
        redraw()
    end)
    button("cancel", function() stopPicking(); redraw() end)
    button("yes", function() local ids = asking; stopPicking(); ns.App.RemoveFrom(LISTS[viewKey].field, ids) end, "danger")
    button("no", function() asking = nil; redraw() end)
    listBar = bar
end

-- What the bar says now: the two ways to remove, the picks, or the question.
local function updateListBar()
    local what = LISTS[viewKey]
    if not what then if listBar then listBar:Hide() end; return end
    if not listBar then buildListBar() end
    local bar, all, collected = listBar, savedNow()
    bar.all = all
    for _, b in pairs(bar.buttons) do b:Hide() end
    local right
    local function show(key, label, usable) -- from the right
        local b = bar.buttons[key]
        b:SetText(label); b:SetWidth(math.ceil(b.label:GetUnboundedStringWidth()) + (key == "yes" and 52 or 28)) -- "yes" has the red button's icon
        b:SetUsable(usable ~= false)
        b:ClearAllPoints()
        if right then b:SetPoint("RIGHT", right, "LEFT", -8, 0) else b:SetPoint("RIGHT") end
        b:Show()
        right = b
    end
    if asking then
        bar.text:SetText("Remove " .. items(#asking) .. "?")
        show("no", "Keep"); show("yes", "Remove")
    elseif picking then
        local n = 0
        for _ in pairs(picking) do n = n + 1 end
        bar.text:SetText(n == 0 and "Pick items" or T.Number(n) .. " selected")
        show("cancel", "Cancel"); show("remove", n > 0 and "Remove (" .. T.Number(n) .. ")" or "Remove", n > 0); show("all", "Select All")
    else
        bar.text:SetText(T.Number(all) .. " " .. (all == 1 and what.one or what.many))
        if what.collected then show("collected", #collected > 0 and "Remove Collected (" .. T.Number(#collected) .. ")" or "Remove Collected", #collected > 0) end
        show("select", "Select", all > 0)
    end
    bar.text:SetPoint("RIGHT", right, "LEFT", -10, 0)
    bar:Show()
end

-- Only the hearts and bookmarks (or tick boxes) and the bar: the tiles and their models stay as they are.
function Browser.Marks()
    if not (frame and frame:IsShown()) then return end
    scrollBox:ForEachFrame(function(row)
        for _, tile in ipairs(row.tiles or {}) do if tile:IsShown() and tile.entry then markTile(tile) end end
    end)
    updateListBar()
end

-- Something was added to a list or removed.
function Browser.ListChanged()
    if Browser.CurrentTab() ~= "Catalog" then
        if LISTS[viewKey] then Browser.ResetCounts() end
        Browser.Refresh()
    else
        Browser.Marks()
        if panel then panel:Render() end
    end
end

-- Switch between the sets of filters and picks.
local function useView(key)
    if key == viewKey then return end
    local from, to = views[viewKey], views[key]
    from.filters, from.status, from.entry = Browser.filters, status, panel.entry
    Browser.filters, status = to.filters, to.status
    viewKey = key
    stopPicking()
    Browser.ResetCounts()
    panel:SetEntry(to.entry)
end

local pendingLayout = false
local function onSize()
    if pendingLayout then return end
    pendingLayout = true
    C_Timer.After(0.05, function()
        pendingLayout = false
        if not frame then return end
        layout(); saveWindow(); Browser.Refresh()
    end)
end

local function setFor(key)
    ns.App.forKey = key
    ns.App.RequestRefresh()
end

local function charText(c)
    local name = c.name or ""
    for _, x in ipairs(ns.App.Characters()) do -- two characters with the same name: say the realm
        if x.key ~= c.key and x.name == c.name and (c.realm or "") ~= "" then name = name .. " (" .. c.realm .. ")"; break end
    end
    return (T.Atlas(T.ATLAS[c.faction or ""] or "", 14) or "") .. " " .. name
end

-- Each character with its faction, the one you're playing first.
local function charItems()
    local items = {}
    for i, c in ipairs(ns.App.Characters()) do items[i] = { key = c.key, text = charText(c) } end
    return items
end
local function sortItems()
    local items = {}
    for i, s in ipairs(SORTS) do items[i] = { key = s[1], text = s[2] } end
    return items
end
-- What the two dropdowns in the title bar say.
local function labelDrops()
    local c = ns.App.Picked()
    charDrop:SetText(c and charText(c) or "")
    charDrop.selected = c and c.key
    for _, s in ipairs(SORTS) do if s[1] == sortBy then sortDrop:SetText(s[2]) end end
    sortDrop.selected = sortBy
end

local function build()
    local theme = ns.theme
    local saved = ns.App.window or {}
    -- starts hidden; Toggle/Show decide when it opens
    frame = theme:CreateWindow({
        name = "HousemateBrowser", title = "Housemate", icon = T.MEDIA .. "housemate_64",
        width = saved.w or DEFAULT_W, height = saved.h or DEFAULT_H, strata = "HIGH", escape = true,
    })
    if saved.point then
        frame:ClearAllPoints()
        frame:SetPoint(saved.point, UIParent, saved.rel or saved.point, saved.x or 0, saved.y or 0)
    end
    frame:SetResizable(true)
    frame:SetResizeBounds(MIN_W, MIN_H)

    -- title bar (drag to move): name, version, search, character, sort, Settings, close
    local top = frame.header
    top:SetHeight(HEADER_H)
    top:HookScript("OnDragStop", saveWindow)
    top.icon:SetSize(28, 28)
    top.title:SetFont(STANDARD_TEXT_FONT, 17, "")
    top.title:SetPoint("LEFT", 42, 0)
    frame.close:SetSize(26, 26)
    local ver = theme:CreateText(top, 11, "text2")
    ver:SetPoint("LEFT", top.title, "RIGHT", 8, -1)
    ver:SetText((C_AddOns and C_AddOns.GetAddOnMetadata and C_AddOns.GetAddOnMetadata(addonName, "Version")) or "")
    local settings = theme:CreateButton(top, { text = "Settings", width = 74, height = 26, onClick = function() ns.Settings.Toggle(frame) end })
    settings:SetPoint("RIGHT", frame.close, "LEFT", -8, 0)
    sortDrop = theme:CreateDropdown(top, { width = 160, height = 26, items = sortItems,
        onSelect = function(key) sortBy, sortBefore = key, nil; Browser.Refresh() end })
    charDrop = theme:CreateDropdown(top, { width = 180, height = 26, items = charItems, onSelect = setFor })
    charDrop:SetPoint("RIGHT", settings, "LEFT", -8, 0)
    sortDrop:SetPoint("RIGHT", charDrop, "LEFT", -8, 0) -- hidden in Vendors and Reputation, which have their own order
    labelDrops()

    search = theme:CreateField(top, { height = 26, onEnter = function() search:ClearFocus() end })
    search:SetPoint("LEFT", ver, "RIGHT", 18, 0)
    search:SetPoint("RIGHT", sortDrop, "LEFT", -12, 0)
    search:SetFont(STANDARD_TEXT_FONT, 13, "")
    search:SetTextInsets(30, 28, 0, 0)
    local mag = search:CreateTexture(nil, "OVERLAY"); mag:SetSize(14, 14); mag:SetPoint("LEFT", 10, 0)
    if T.HasAtlas("common-search-magnifyingglass") then mag:SetAtlas("common-search-magnifyingglass") else mag:Hide() end
    search.ph = theme:CreateText(search, 12, "text2"); search.ph:SetPoint("LEFT", 30, 0)
    search.ph:SetText("Search decor, vendors, zones, factions, events")
    search.clear = theme:CreateButton(search, { kind = "text", icon = LibStub("LibLiseUI-1.0").media .. "Close", plainIcon = true,
        width = 20, height = 20, tooltip = "Clear Search", onClick = function() search:SetText(""); search:ClearFocus() end })
    search.clear:SetPoint("RIGHT", -4, 0)
    search.clear:Hide()
    -- also when the text is changed from code, so not the field's own onChange
    search:HookScript("OnTextChanged", function(self)
        local txt = self:GetText() or ""
        self.ph:SetShown(txt == ""); self.clear:SetShown(txt ~= "")
        query = ns.Search.Key(txt)
        if query ~= "" and sortBy == "canGet" then sortBy, sortBefore = "best", "canGet"
        elseif query == "" and sortBefore then sortBy, sortBefore = sortBefore, nil end
        -- one redraw after you stop typing, not one per key
        Browser.typing = (Browser.typing or 0) + 1
        local mine = Browser.typing
        C_Timer.After(0.2, function() if mine == Browser.typing then Browser.Refresh() end end)
    end)

    -- tabs
    local tabs = theme:CreateTabs(frame, {
        height = TABS_H, selected = "Catalog", onSelect = function(key) Browser.SetTab(key) end,
        tabs = {
            { key = "Catalog", text = "Catalog", icon = T.MEDIA .. "tab_catalog" },
            { key = "Vendors", text = "Vendors", icon = T.MEDIA .. "tab_vendors" },
            { key = "Reputation", text = "Reputation", icon = T.MEDIA .. "tab_rep" },
            { key = "Later", text = "Saved for Later", icon = T.MEDIA .. "tab_later" },
            { key = "Favorites", text = "Favorites", icon = T.MEDIA .. "tab_favorites" },
        },
    })
    tabs:SetPoint("TOPLEFT", frame, "TOPLEFT", EDGE, -(HEADER_H + 10)); tabs:SetPoint("TOPRIGHT", frame, "TOPRIGHT", -EDGE, -(HEADER_H + 10))
    Browser.tabsFrame = tabs

    -- left: filters
    side = CreateFrame("ScrollFrame", nil, frame, "ScrollFrameTemplate")
    side:SetPoint("TOPLEFT", tabs, "BOTTOMLEFT", 10, -10)
    side:SetPoint("BOTTOMLEFT", frame, "BOTTOMLEFT", EDGE + 10, 14)
    side:SetWidth(SIDE_W - 26)
    sideContent = CreateFrame("Frame", nil, side)
    sideContent:SetSize(SIDE_W - 26, 10)
    side:SetScrollChild(sideContent)
    local sline = frame:CreateTexture(nil, "ARTWORK"); T.Solid(sline, "line"); sline:SetWidth(1)
    Browser.sideLine = sline
    sline:SetPoint("TOPLEFT", tabs, "BOTTOMLEFT", SIDE_W, 0); sline:SetPoint("BOTTOMLEFT", frame, "BOTTOMLEFT", EDGE + SIDE_W, 8)

    -- right: details
    panel = ns.ItemPanel.Create(frame)
    panel.frame:SetPoint("TOPRIGHT", tabs, "BOTTOMRIGHT", 0, -10)
    panel.frame:SetPoint("BOTTOMRIGHT", -EDGE, 12)
    panel.frame:SetWidth(ns.ItemPanel.WIDTH)

    -- middle: reputation strip + grid
    gridArea = CreateFrame("Frame", nil, frame)
    gridArea:SetPoint("TOPLEFT", tabs, "BOTTOMLEFT", SIDE_W, 0)
    gridArea:SetPoint("BOTTOMRIGHT", panel.frame, "BOTTOMLEFT", -6, -12)
    scrollBox = CreateFrame("Frame", nil, gridArea, "WowScrollBoxList")
    scrollBar = CreateFrame("EventFrame", nil, gridArea, "MinimalScrollBar")
    scrollBar:SetPoint("TOPLEFT", scrollBox, "TOPRIGHT", 6, 0)
    scrollBar:SetPoint("BOTTOMLEFT", scrollBox, "BOTTOMRIGHT", 6, 0)
    local view = CreateScrollBoxListLinearView()
    view:SetElementExtentCalculator(function() return tileW + GAP end)
    view:SetElementInitializer("Frame", initRow)
    ScrollUtil.InitScrollBoxListWithScrollBar(scrollBox, scrollBar, view)
    countText = gridArea:CreateFontString(nil, "OVERLAY", "HousemateMuted")
    countText:SetPoint("BOTTOMLEFT", 14, 10)
    -- the filters you picked, as chips you can remove one by one
    filterBar = CreateFrame("Frame", nil, gridArea)
    filterBar:SetHeight(30); filterBar.chips = {}
    filterBar:Hide()

    -- resize grip (Blizzard's chat size-grabber textures)
    local grip = CreateFrame("Button", nil, frame)
    grip:SetSize(16, 16)
    grip:SetPoint("BOTTOMRIGHT", -4, 4)
    grip:SetNormalTexture("Interface\\ChatFrame\\UI-ChatIM-SizeGrabber-Up")
    grip:SetHighlightTexture("Interface\\ChatFrame\\UI-ChatIM-SizeGrabber-Highlight")
    grip:SetPushedTexture("Interface\\ChatFrame\\UI-ChatIM-SizeGrabber-Down")
    grip:SetScript("OnMouseDown", function() frame:StartSizing("BOTTOMRIGHT") end)
    grip:SetScript("OnMouseUp", function() frame:StopMovingOrSizing(); saveWindow(); onSize() end)
    frame:HookScript("OnSizeChanged", onSize)

    -- Blizzard's own tag groups (tags are keyed by tag ID)
    tagGroups = {}
    local okG, groups = pcall(C_HousingCatalog.GetAllFilterTagGroups)
    for _, g in ipairs(okG and groups or {}) do
        if g.groupName ~= "Size" then tagGroups[#tagGroups + 1] = g end
        if g.groupName == "Expansion" then
            Browser.expansionGroup = g
            Browser.expansionOrder = {}
            for _, t in pairs(g.tags or {}) do if t.tagID then Browser.expansionOrder[t.tagID] = t.orderIndex or 0 end end
        end
    end
    -- one line in the middle when there's nothing to show yet, or nothing matches
    Browser.message = frame:CreateFontString(nil, "OVERLAY", "HousemateBody")
    Browser.message:SetPoint("CENTER", gridArea, "CENTER"); T.TextColor(Browser.message, "muted")
    Browser.message:Hide()
    frame:HookScript("OnHide", function() stopPicking(); T.ClosePopups(); ns.Settings.Hide(); ns.App.Release() end)
    -- A new theme: the lists have colors inside their texts, so draw them again, once
    -- you stop dragging in the color picker.
    T.OnTheme(function()
        Browser.painting = (Browser.painting or 0) + 1
        local mine = Browser.painting
        C_Timer.After(0.2, function() if mine == Browser.painting then Browser.Refresh() end end)
    end)
    layout()
end

function Browser.IsShown() return frame and frame:IsShown() or false end

local currentTab = "Catalog"
function Browser.CurrentTab() return currentTab end
function Browser.SetTab(name)
    currentTab = name
    local catalog = name == "Catalog" or LISTS[name] ~= nil
    useView(LISTS[name] and name or "Catalog")
    side:SetShown(catalog); gridArea:SetShown(catalog); panel.frame:SetShown(catalog)
    if Browser.sideLine then Browser.sideLine:SetShown(catalog) end
    sortDrop:SetShown(catalog)
    search:SetPoint("RIGHT", catalog and sortDrop or charDrop, "LEFT", -12, 0)
    if name == "Vendors" and ns.VendorsView and not Browser.vendorsView then
        Browser.vendorsView = ns.VendorsView.Create(frame, Browser.tabsFrame)
    end
    if name == "Reputation" and ns.RepView and not Browser.repView then
        Browser.repView = ns.RepView.Create(frame, Browser.tabsFrame)
    end
    if Browser.vendorsView then Browser.vendorsView:SetShown(name == "Vendors") end
    if Browser.repView then Browser.repView:SetShown(name == "Reputation") end
    Browser.tabsFrame:Select(name)
    Browser.Refresh()
end

local function say(text)
    Browser.message:SetText(text or "")
    Browser.message:SetShown(text ~= nil)
end

function Browser.Refresh()
    if not (frame and frame:IsShown()) then return end
    if not (ns.Catalog.ready and ns.App.lookups) then
        ns.App.ReadCatalog() -- does nothing while it's already being read
        say((ns.Catalog.reading or not ns.App.lookups) and "Reading Blizzard's decor catalog..." or "Blizzard's decor catalog isn't available right now. Try again in a moment.")
        return
    end
    if ns.App.NeedsWarm() then
        ns.App.Warm(Browser.Refresh)
        if not ns.App.Ready() then say("Checking your characters..."); return end
    end
    say(nil)
    if currentTab == "Vendors" or currentTab == "Reputation" then
        labelDrops()
        local v = currentTab == "Vendors" and Browser.vendorsView or Browser.repView
        if v and v:Refresh(query) == 0 then say("Nothing matches these filters.") end
        return
    end
    labelDrops()
    local list, counts = results()
    if LISTS[viewKey] then
        if picking then -- never remove something the filters hide
            local shown = {}
            for _, e in ipairs(list) do shown[e.recordID] = picking[e.recordID] end
            picking = shown
        end
    end
    -- the details never show something that isn't in the list
    local keep
    for _, e in ipairs(list) do if panel.entry and e.recordID == panel.entry.recordID then keep = e; break end end
    if not keep and (panel.entry or LISTS[viewKey]) then keep = list[1] end
    panel.entry = keep
    updateListBar()
    if listBar then listBar.list = list end
    buildSide(counts)
    local hadH = filterBar:IsShown() and filterBar:GetHeight() or 0
    Browser.BuildFilterChips()
    local newH = filterBar:IsShown() and filterBar:GetHeight() or 0
    if hadH ~= newH or Browser.laidOut ~= viewKey then Browser.laidOut = viewKey; layout() end
    if #list == 0 then
        say(LISTS[viewKey] and not next(listNow()) and LISTS[viewKey].empty
            or "Nothing matches these filters.")
    end
    -- a list says how many above the tiles; this only adds what a filter leaves
    local total = LISTS[viewKey] and listBar.all or counts.all
    countText:SetText(LISTS[viewKey] and #list == total and "" or string.format("Showing %s of %s", T.Number(#list), T.Number(total)))
    local rows = {}
    for i = 1, #list, cols do
        local items = {}
        for j = 0, cols - 1 do items[j + 1] = list[i + j] end
        rows[#rows + 1] = { items = items }
    end
    -- other filters, search, order or tab: from the top. Anything else keeps your place.
    local now = table.concat({ viewKey, sortBy, query, filterBar.key }, "|")
    scrollBox:SetDataProvider(CreateDataProvider(rows), now == Browser.listKey and ScrollBoxConstants.RetainScrollPosition or ScrollBoxConstants.DiscardScrollPosition)
    Browser.listKey = now
    if Browser.revealEntry then
        -- scroll to the row that holds the item we jumped to
        local target = Browser.revealEntry
        Browser.revealEntry = nil
        pcall(function()
            scrollBox:ScrollToElementDataByPredicate(function(d)
                for _, e in ipairs(d.items or {}) do if e == target then return true end end
                return false
            end, ScrollBoxConstants.AlignCenter, ScrollBoxConstants.NoScrollInterpolation)
        end)
    end
    if panel then panel:Render() end
end

function Browser.ClearSearch()
    if search and search:GetText() ~= "" then search:SetText("") end
    query = ""
end

-- Open an item in the Catalog from another tab: clear what would hide it,
-- select it and scroll to it.
function Browser.Reveal(entry)
    if not frame then build() end
    useView("Catalog")
    -- only clear the filters when they would hide it
    if failing(entry, activeFilters()) then
        status = nil
        for k in pairs(Browser.filters) do Browser.filters[k] = {} end
        Browser.ClearSearch()
    end
    Browser.revealEntry = entry
    panel:SetEntry(entry)
    Browser.SetTab("Catalog")
end

-- Picking an item only changes the details and which tile has the border.
function Browser.Select(entry)
    if not frame then build() end
    panel:SetEntry(entry)
    scrollBox:ForEachFrame(function(row)
        for _, tile in ipairs(row.tiles or {}) do
            local c = tile.entry == entry and T.accentRGB or TILE_BORDER
            T.Ring(tile, c)
        end
    end)
end

function Browser.Show(entry)
    if not frame then build() end
    frame:Show()
    Browser.Refresh()
    if entry then Browser.Select(entry) end
end

function Browser.Toggle(msg)
    if not frame then build() end
    if frame:IsShown() and (msg or "") == "" then frame:Hide(); return end
    frame:Show()
    ns.Endeavor.Refresh()
    if msg and msg ~= "" then search:SetText(msg); query = ns.Search.Key(msg) end
    Browser.Refresh()
end
