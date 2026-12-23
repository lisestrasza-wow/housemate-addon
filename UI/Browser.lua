-- Housemate: the main window (V3 design).
-- Top bar: title, search, character, sort, close. Tabs under it. Left: filters
-- (Status first, Character answers come from the top bar). Middle: the catalog
-- as big tiles, with a reputation strip when one character is picked. Right:
-- details. Move by the title bar, resize from the corner; both are saved.

local addonName, ns = ...
local T = ns.Theme
local Browser = { filters = {} }
ns.Browser = Browser

local DEFAULT_W, DEFAULT_H, MIN_W, MIN_H = 1280, 760, 1040, 620
local SIDE_W, GAP, MIN_TILE = 240, 12, 150
local TOP_H, TABS_H = 50, 38

Browser.useModels = true
local frame, search, panel, scrollBox, scrollBar, side, sideContent, charDrop, sortDrop
local charBar, gridArea, countText, filterBar
local sortBy, status, query = "canGet", nil, ""
local tagGroups, cols, tileW = {}, 5, 140
local collapsed = { Expansion = true, Size = true, Theme = true, Style = true, Culture = true, profession = true, Source = false }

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
        f = { kinds = {}, tags = {}, profs = {}, needs = {}, name = (entry.info.name or ""):lower(), sources = {} }
        for _, o in ipairs(entry.fixed.offers or {}) do
            if o.kind ~= "note" then
                f.kinds[o.kind] = true
                if o.kind == "profession" then f.profs[professionOf(o)] = true end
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
        f.gold = goldOnly(entry)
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

-- The groups with something picked, worked out once per redraw.
local function activeTagGroups()
    local list = {}
    for _, g in ipairs(tagGroups) do
        if groupActive(g.groupName) then list[#list + 1] = Browser.filters[g.groupName] end
    end
    return list, groupActive("source"), groupActive("prof"), groupActive("size"), groupActive("side"), groupActive("gold")
end

-- Returns true when the entry passes everything but Source, and true when it passes Source too.
local function passesFilters(entry, groups, bySource, byProf, bySize, bySide, byGold)
    local f = facts(entry)
    if query ~= "" then
        local hit = f.name:find(query, 1, true)
        if not hit then for _, s in ipairs(f.sources) do if s:find(query, 1, true) then hit = true; break end end end
        if not hit then return false end
    end
    if byGold and not f.gold then return false end
    if bySide and not Browser.filters.side[f.side] then return false end
    if bySize and not Browser.filters.size[entry.info.size] then return false end
    for _, picked in ipairs(groups) do
        local any = false
        for tagID in pairs(picked) do if f.tags[tagID] then any = true; break end end
        if not any then return false end
    end
    if bySource then
        local any = false
        for k in pairs(Browser.filters.source) do
            if k == "event" then any = any or f.event else any = any or f.kinds[k] end
        end
        if not any then return true, false end
    end
    if byProf then
        local any = false
        for p in pairs(Browser.filters.prof) do any = any or f.profs[p] end
        if not any then return true, false end
    end
    return true, true
end

-- Sorting: the catalog is put in name order once, then each redraw only has to
-- group it by rank (a whole number, lowest first). Same-rank items stay in name order.
local RANK = { canNow = 1, close = 2, others = 3, cantYet = 4, collected = 5 }
local function sortRank(entry)
    if sortBy == "name" then return 1 end
    if sortBy == "canGet" then return RANK[bucket(entry)] or 3 end
    if sortBy == "closest" then
        local b, p = bucket(entry)
        if b == "canNow" then return 0 end
        if p and (b == "close" or b == "cantYet") then return 1000 - math.floor(p * 999) end
        return 2000
    end
    local f = facts(entry)
    if sortBy == "expansion" then
        local order, best = Browser.expansionOrder or {}, 99
        for tagID in pairs(f.tags) do if order[tagID] and order[tagID] < best then best = order[tagID] end end
        return best
    end
    if query == "" then return 3 end
    local at = f.name:find(query, 1, true)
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

-- Counts follow the other filters: Status counts use the Source picks, and
-- Source counts use the Status pick, so every number matches what you'd see.
local function results()
    local counts = { collected = 0, canNow = 0, close = 0, cantYet = 0, others = 0, all = 0, source = {}, prof = {} }
    local groups, bySource, byProf, bySize, bySide, byGold = activeTagGroups()
    local ranks, byRank = {}, {}
    for _, entry in ipairs(nameOrder()) do
        local pass, passSource = passesFilters(entry, groups, bySource, byProf, bySize, bySide, byGold)
        if pass then
            local b = bucket(entry)
            local wanted = not status or status == b
            if wanted then
                local f = facts(entry)
                for k in pairs(f.kinds) do counts.source[k] = (counts.source[k] or 0) + 1 end
                if f.event then counts.source.event = (counts.source.event or 0) + 1 end
                for p in pairs(f.profs) do counts.prof[p] = (counts.prof[p] or 0) + 1 end
            end
            if passSource then
                counts.all = counts.all + 1
                counts[b] = counts[b] + 1
                if wanted then
                    local r = sortRank(entry)
                    local group = byRank[r]
                    if not group then group = {}; byRank[r] = group; ranks[#ranks + 1] = r end
                    group[#group + 1] = entry
                end
            end
        end
    end
    table.sort(ranks)
    local list = {}
    for _, r in ipairs(ranks) do for _, e in ipairs(byRank[r]) do list[#list + 1] = e end end
    return list, counts
end

---------------------------------------------------------------------------
-- Tiles
---------------------------------------------------------------------------
local PILL = { good = { 0.09, 0.21, 0.15 }, warn = { 0.23, 0.18, 0.09 }, restrict = { 0.23, 0.11, 0.11 }, neutral = { 0.13, 0.15, 0.18 }, other = { 0.086, 0.165, 0.239 } }

local TILE_BORDER = { 0.24, 0.27, 0.32, 1 }

-- A tag: rounded, coloured, optional icon. kind = status kind or a source kind.
local function makeTag(parent)
    local t = CreateFrame("Frame", nil, parent)
    t:SetHeight(22)
    t.icon = t:CreateTexture(nil, "OVERLAY"); t.icon:SetSize(14, 14); t.icon:SetPoint("LEFT", 6, 0)
    t.text = t:CreateFontString(nil, "OVERLAY", "HousemateTag")
    return t
end
local function setTag(t, text, colorHex, fill, border, setIconFn, maxW)
    T.Flat(t, fill, border, 4)
    t.text:SetText(text)
    t.text:SetTextColor(T.RGB(colorHex))
    local iw = 0
    if setIconFn and setIconFn(t.icon) then iw = 17 else t.icon:Hide() end
    t.text:ClearAllPoints(); t.text:SetPoint("LEFT", 7 + iw, 0)
    t:SetWidth(math.min(t.text:GetStringWidth() + 15 + iw, maxW or 999))
    t:Show()
end
Browser.MakeTag, Browser.SetTag = makeTag, setTag

local STATUS_FILL = { good = { 0.09, 0.21, 0.15 }, warn = { 0.23, 0.18, 0.09 }, restrict = { 0.23, 0.11, 0.11 }, neutral = { 0.13, 0.15, 0.18 } }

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
    tile.glow:SetTexture(T.MEDIA .. "glow"); tile.glow:SetVertexColor(0.58, 0.53, 0.90, 0.16)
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
    T.Flat(tile.status, { 0.07, 0.08, 0.09, 1 }, T.line, 4)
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
    tile:SetScript("OnClick", function(self) if self.entry then Browser.Select(self.entry) end end)
    tile:SetScript("OnEnter", function(self)
        if not (panel and panel.entry == self.entry) then self:SetBackdropBorderColor(T.hover[1], T.hover[2], T.hover[3], 1) end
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
        self:SetBackdropBorderColor(c[1], c[2], c[3], 1)
    end)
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
            local hex = T.TAG[k] or "B3B9C3"
            local fill, border = T.TagFill(hex)
            T.Flat(b, fill, border, 4)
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
        if b == "canNow" and a.who[1] then tip = tip .. ": " .. table.concat(a.who, ", ")
        elseif detail and detail ~= "" then tip = tip .. ": " .. detail end
    end
    tile.tip = tip
    local sel = panel and panel.entry == entry
    local c = sel and T.accentRGB or TILE_BORDER
    tile:SetBackdropBorderColor(c[1], c[2], c[3], 1)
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
local SIDES = { { "Alliance", "Alliance only" }, { "Horde", "Horde only" }, { "both", "Both factions" } }
local GOLD = "Gold Only"
local STATUS = {}
for _, k in ipairs(T.STATUS_ORDER) do STATUS[#STATUS + 1] = { k, T.STATUS[k].label, T.STATUS[k].color } end

local rowPool, rowUsed, sideY = {}, 0, 0
local function sideRow(kind)
    rowUsed = rowUsed + 1
    local r = rowPool[rowUsed]
    if not r then
        r = CreateFrame("Button", nil, sideContent)
        r:SetHeight(28)
        r.bg = r:CreateTexture(nil, "BACKGROUND"); r.bg:SetAllPoints(); r.bg:SetColorTexture(0.13, 0.15, 0.18, 1)
        r.bar = r:CreateTexture(nil, "ARTWORK"); r.bar:SetPoint("TOPLEFT"); r.bar:SetPoint("BOTTOMLEFT"); r.bar:SetWidth(2)
        r.bar:SetColorTexture(T.accentRGB[1], T.accentRGB[2], T.accentRGB[3], 1)
        r.dot = r:CreateTexture(nil, "OVERLAY"); r.dot:SetSize(10, 10)
        r.label = r:CreateFontString(nil, "OVERLAY", "HousemateBody")
        r.label:SetJustifyH("LEFT")
        r.count = r:CreateFontString(nil, "OVERLAY", "HousemateMuted")
        r.count:SetPoint("RIGHT", -6, 0)
        r:SetScript("OnEnter", function(self) if not self.on then self.bg:SetColorTexture(0.11, 0.12, 0.15, 1); self.bg:Show() end end)
        r:SetScript("OnLeave", function(self) if not self.on then self.bg:Hide() end end)
        r.src = r:CreateTexture(nil, "OVERLAY"); r.src:SetSize(16, 16)
        r.prog = CreateFrame("StatusBar", nil, r); r.prog:SetStatusBarTexture("Interface\\Buttons\\WHITE8X8"); r.prog:SetMinMaxValues(0, 1)
        r.prog:SetHeight(3); r.prog:SetPoint("BOTTOMLEFT", 6, 2); r.prog:SetPoint("BOTTOMRIGHT", -6, 2)
        r.prog:SetStatusBarColor(T.accentRGB[1], T.accentRGB[2], T.accentRGB[3])
        local pbg = r.prog:CreateTexture(nil, "BACKGROUND"); pbg:SetAllPoints(); pbg:SetColorTexture(0.15, 0.16, 0.19, 1)
        rowPool[rowUsed] = r
    end
    r:ClearAllPoints()
    r:SetPoint("TOPLEFT", sideContent, "TOPLEFT", 0, -sideY)
    r:SetPoint("RIGHT", sideContent, "RIGHT", 0, 0)
    r:Show()
    if r.line then r.line:Hide() end
    if r.src then r.src:Hide() end
    if r.prog then r.prog:Hide() end
    r:SetHeight(28)
    sideY = sideY + 28
    return r
end

local function setRow(r, text, count, on, indent, dotRGB, atlas, header, stKey)
    r.on = on
    if on then r.bg:SetColorTexture(0.13, 0.15, 0.18, 1); r.bg:Show(); r.bar:Show() else r.bg:Hide(); r.bar:Hide() end
    r.label:ClearAllPoints()
    local x = 6 + (indent or 0)
    if stKey and T.SetStatusIcon(r.dot, stKey) then r.dot:SetSize(15, 15); x = x + 19
    elseif atlas and T.HasAtlas(atlas) then r.dot:SetAtlas(atlas); r.dot:SetVertexColor(1, 1, 1); r.dot:SetSize(14, 14); r.dot:Show(); x = x + 18
    elseif dotRGB then r.dot:SetColorTexture(dotRGB[1], dotRGB[2], dotRGB[3], 1); r.dot:SetSize(8, 8); r.dot:Show(); x = x + 14
    else r.dot:Hide() end
    r.dot:ClearAllPoints(); r.dot:SetPoint("LEFT", 6 + (indent or 0), 0)
    r.label:SetPoint("LEFT", x, 0)
    r.label:SetPoint("RIGHT", -40, 0)
    if header then
        r.label:SetFontObject("HousemateTag"); r.label:SetText(text:upper()); r.label:SetTextColor(T.RGB(T.label))
    else
        r.label:SetFontObject("HousemateBody"); r.label:SetText(text); r.label:SetTextColor(T.RGB(on and "FFFFFF" or "D6D3CC"))
    end
    r.count:SetText(count and T.Number(count) or "")
end

-- A collection bar under a row: owned / total.
local function setProgress(r, ownedN, total)
    if not total or total == 0 then return end
    r:SetHeight(34); sideY = sideY + 6
    r.count:SetText(T.Number(ownedN or 0) .. " / " .. T.Number(total))
    r.prog:SetValue((ownedN or 0) / total)
    r.prog:Show()
end

local sideLines = {}
local sideLineUsed = 0
local function sideLine(height)
    sideLineUsed = sideLineUsed + 1
    local i = sideLineUsed
    local t = sideLines[i]
    if not t then t = T.Divider(sideContent); sideLines[i] = t end
    t:ClearAllPoints()
    t:SetPoint("TOPLEFT", sideContent, "TOPLEFT", 0, -(sideY + (height or 6)))
    t:SetPoint("RIGHT", sideContent, "RIGHT")
    t:Show()
    sideY = sideY + (height or 6) * 2
end

local function toggle(group, key)
    Browser.filters[group] = Browser.filters[group] or {}
    Browser.filters[group][key] = (not Browser.filters[group][key]) or nil
    Browser.Refresh()
end
local function isOn(group, key) return Browser.filters[group] and Browser.filters[group][key] or false end

local headerLines = {}
local function header(text, key)
    sideY = sideY + 6
    local r = sideRow()
    local sign = key and (collapsed[key] and "+" or "–") or nil
    setRow(r, text, nil, false, 0, nil, nil, true)
    r.count:SetText(sign or "")
    if not r.line then
        r.line = T.Divider(r)
        r.line:SetPoint("BOTTOMLEFT", 0, 1); r.line:SetPoint("BOTTOMRIGHT", 0, 1)
    end
    r.line:Show()
    r:SetScript("OnClick", key and function() collapsed[key] = not collapsed[key]; Browser.Refresh() end or nil)
    return r
end

local staticCounts
function Browser.ResetCounts() staticCounts = nil end
local function computeStatic()
    staticCounts = { gold = 0, side = {}, source = {}, prof = {}, size = {}, tags = {}, ownedSize = {}, ownedTags = {} }
    for _, entry in pairs(ns.Catalog.entries) do
        local f = facts(entry)
        local isOwned = owned(entry.info) > 0
        if isOwned then
            local s2 = entry.info.size
            if s2 then staticCounts.ownedSize[s2] = (staticCounts.ownedSize[s2] or 0) + 1 end
            for id in pairs(f.tags) do staticCounts.ownedTags[id] = (staticCounts.ownedTags[id] or 0) + 1 end
        end
        for k in pairs(f.kinds) do staticCounts.source[k] = (staticCounts.source[k] or 0) + 1 end
        if f.event then staticCounts.source.event = (staticCounts.source.event or 0) + 1 end
        for p in pairs(f.profs) do staticCounts.prof[p] = (staticCounts.prof[p] or 0) + 1 end
        if f.gold then staticCounts.gold = staticCounts.gold + 1 end
        staticCounts.side[f.side] = (staticCounts.side[f.side] or 0) + 1
        local s = entry.info.size
        if s then staticCounts.size[s] = (staticCounts.size[s] or 0) + 1 end
        for id in pairs(f.tags) do staticCounts.tags[id] = (staticCounts.tags[id] or 0) + 1 end
    end
end

local function buildSide(counts)
    if not staticCounts then computeStatic() end
    rowUsed, sideY, sideLineUsed = 0, 4, 0
    for _, l in ipairs(sideLines) do l:Hide() end
    for _, r in ipairs(rowPool) do r:Hide() end

    header("Status")
    local all = sideRow()
    setRow(all, "All items", counts.all, status == nil, 0)
    all:SetScript("OnClick", function() status = nil; Browser.Refresh() end)
    local c = sideRow()
    setRow(c, "Collected", counts.collected, status == "collected", 0, nil, nil, nil, "collected")
    c:SetScript("OnClick", function() status = "collected"; Browser.Refresh() end)
    sideLine(4)
    for _, s in ipairs(STATUS) do
        local r = sideRow()
        setRow(r, s[2], counts[s[1]], status == s[1], 0, nil, nil, nil, s[1])
        r:SetScript("OnClick", function() status = s[1]; Browser.Refresh() end)
    end
    sideY = sideY + 10

    header("Price", "Price")
    if not collapsed.Price then
        local r = sideRow()
        setRow(r, GOLD, staticCounts.gold, isOn("gold", "yes"), 0)
        r:SetScript("OnClick", function() toggle("gold", "yes") end)
    end
    sideY = sideY + 10

    header("Faction", "Faction")
    for _, s in ipairs(collapsed.Faction and {} or SIDES) do
        local r = sideRow()
        setRow(r, s[2], staticCounts.side[s[1]] or 0, isOn("side", s[1]), 0, nil, T.ATLAS[s[1]])
        r:SetScript("OnClick", function() toggle("side", s[1]) end)
    end
    sideY = sideY + 10

    header("Source", "Source")
    for _, s in ipairs(collapsed.Source and {} or SOURCES) do
        local n = staticCounts.source[s[1]] and (counts.source[s[1]] or 0)
        if n then
            local r = sideRow()
            local label = s[2]
            if s[1] == "profession" then label = label .. (collapsed.profession and "  +" or "  –") end
            setRow(r, label, n, isOn("source", s[1]), 18)
            r.src:ClearAllPoints(); r.src:SetPoint("LEFT", 4, 0)
            if s[1] ~= "profession" then T.SetSourceIcon(r.src, s[1]) else
                if T.HasAtlas("UI-HUD-MicroMenu-Professions-Up") then r.src:SetAtlas("UI-HUD-MicroMenu-Professions-Up"); r.src:Show()
                else T.SetSourceIcon(r.src, nil, "Blacksmithing") end
            end
            r:SetScript("OnClick", function()
                if s[1] == "profession" and collapsed.profession then collapsed.profession = false end
                toggle("source", s[1])
            end)
            if s[1] == "profession" and not collapsed.profession then
                local profs = {}
                for p in pairs(staticCounts.prof) do profs[#profs + 1] = p end
                table.sort(profs)
                for _, p in ipairs(profs) do
                    local pr = sideRow()
                    setRow(pr, p, counts.prof[p] or 0, isOn("prof", p), 36)
                    pr.src:ClearAllPoints(); pr.src:SetPoint("LEFT", 20, 0)
                    T.SetSourceIcon(pr.src, nil, p)
                    pr:SetScript("OnClick", function() toggle("prof", p) end)
                end
            end
        end
    end
    sideY = sideY + 10

    -- Blizzard's own tag groups, each its own section
    local function tagSection(g)
        header(g.groupName, g.groupName)
        if collapsed[g.groupName] then return end
        local tags = {}
        for _, t in pairs(g.tags or {}) do if t.tagID and staticCounts.tags[t.tagID] then tags[#tags + 1] = t end end
        table.sort(tags, function(a, b) return (a.orderIndex or 0) < (b.orderIndex or 0) or ((a.orderIndex or 0) == (b.orderIndex or 0) and (a.tagName or "") < (b.tagName or "")) end)
        for _, t in ipairs(tags) do
            local r = sideRow()
            setRow(r, t.tagName or "", staticCounts.tags[t.tagID], isOn(g.groupName, t.tagID), 0)
            setProgress(r, staticCounts.ownedTags[t.tagID], staticCounts.tags[t.tagID])
            r:SetScript("OnClick", function() toggle(g.groupName, t.tagID) end)
        end
    end
    local order = { "Expansion", "Size", "Theme", "Style", "Culture" }
    local done = {}
    for _, name in ipairs(order) do
        if name == "Size" then
            header("Size", "Size")
            if not collapsed.Size then
                for _, s in ipairs({ 65, 66, 67, 68, 69 }) do
                    if staticCounts.size[s] then
                        local r = sideRow()
                        setRow(r, T.SIZE[s], staticCounts.size[s], isOn("size", s), 0)
                        setProgress(r, staticCounts.ownedSize[s], staticCounts.size[s])
                        r:SetScript("OnClick", function() toggle("size", s) end)
                    end
                end
            end
            done.Size = true
        else
            for _, g in ipairs(tagGroups) do if g.groupName == name then tagSection(g); done[name] = true end end
        end
    end
    for _, g in ipairs(tagGroups) do if not done[g.groupName] and g.groupName ~= "Size" then tagSection(g) end end
    sideContent:SetHeight(sideY + 10)
end

---------------------------------------------------------------------------
-- Reputation strip for one character
---------------------------------------------------------------------------
local repBars = {}
local function buildCharBar()
    local key = ns.App.forKey
    if key == "warband" then charBar:Hide(); return 0 end
    local who
    for _, c in ipairs(ns.App.Characters()) do if c.key == key then who = c end end
    if not who then charBar:Hide(); return 0 end
    local reps, canN = {}, 0
    for _, entry in pairs(ns.Catalog.entries) do
        if owned(entry.info) == 0 then
            local res = ns.App.ResultFor(entry, who)
            if res.verdict == "canGet" then canN = canN + 1 end
            for _, r in ipairs(res.best and res.best.requirements or {}) do
                if r.kind == "reputation" and r.status == "short" and r.factionID then
                    local g = reps[r.factionID] or { id = r.factionID, name = r.text, have = r.have, need = 0, n = 0 }
                    g.n = g.n + 1
                    if (r.need or 0) > g.need then g.need = r.need end
                    reps[r.factionID] = g
                end
            end
        end
    end
    local list = {}
    for _, g in pairs(reps) do list[#list + 1] = g end
    table.sort(list, function(a, b) return a.n > b.n end)
    charBar.name:SetText(who.name or "")
    charBar.sub:SetText((who.faction or "") .. " · can get " .. T.Number(canN))
    for i = 1, 3 do
        local b = repBars[i]
        local g = list[i]
        if g then
            local have, need = g.have or 0, g.need
            b.label:SetText((g.name or "") .. " · " .. (ns.StandingName(g.id, have) or "") .. " » " .. (ns.StandingName(g.id, need) or ""))
            b.count:SetText(g.n .. " decor")
            local pr = need > 1 and math.max(0, (have - 1) / (need - 1)) or 0
            b.bar:SetValue(pr); b.bar:SetStatusBarColor(T.RGB(T.ProgressColor(pr)))
            b:Show()
        else
            b:Hide()
        end
    end
    charBar:Show()
    return 58
end

---------------------------------------------------------------------------
-- Window
---------------------------------------------------------------------------
local SORTS = { { "canGet", "Can get now first" }, { "closest", "Closest to getting" }, { "name", "Name A–Z" }, { "expansion", "Expansion" }, { "best", "Best match" } }

local function saveWindow()
    local w = ns.App.window
    if not (w and frame) then return end
    local point, _, rel, x, y = frame:GetPoint(1)
    w.point, w.rel, w.x, w.y = point, rel, x, y
    w.w, w.h = frame:GetWidth(), frame:GetHeight()
end

local function layout()
    local panelW = ns.ItemPanel.WIDTH
    local barH = (charBar and charBar:IsShown()) and 58 or 0
    if filterBar then
        filterBar:ClearAllPoints()
        filterBar:SetPoint("TOPLEFT", gridArea, "TOPLEFT", 12, -(10 + barH)); filterBar:SetPoint("RIGHT", gridArea, "RIGHT", -12, 0)
        if filterBar:IsShown() then barH = barH + filterBar:GetHeight() + 12 end
    end
    local availW = frame:GetWidth() - SIDE_W - panelW - 24 - 20 - 16
    cols = math.max(2, math.floor((availW + GAP) / (MIN_TILE + GAP)))
    tileW = math.floor((availW - GAP * (cols - 1)) / cols)
    scrollBox:ClearAllPoints()
    scrollBox:SetPoint("TOPLEFT", gridArea, "TOPLEFT", 12, -(12 + barH))
    scrollBox:SetPoint("BOTTOMLEFT", gridArea, "BOTTOMLEFT", 12, 22)
    scrollBox:SetWidth(availW)
end

-- Chips for every active filter: click one to remove it, or clear them all.
function Browser.BuildFilterChips()
    local picks = {}
    if status then picks[#picks + 1] = { text = T.STATUS[status] and T.STATUS[status].label or status, st = status, off = function() status = nil end } end
    for _, s in ipairs(SOURCES) do
        if isOn("source", s[1]) then picks[#picks + 1] = { text = s[2], src = s[1], off = function() Browser.filters.source[s[1]] = nil end } end
    end
    if isOn("gold", "yes") then picks[#picks + 1] = { text = GOLD, off = function() Browser.filters.gold.yes = nil end } end
    for _, s in ipairs(SIDES) do
        if isOn("side", s[1]) then picks[#picks + 1] = { text = s[2], off = function() Browser.filters.side[s[1]] = nil end } end
    end
    for p in pairs(Browser.filters.prof or {}) do picks[#picks + 1] = { text = p, prof = p, off = function() Browser.filters.prof[p] = nil end } end
    for s in pairs(Browser.filters.size or {}) do picks[#picks + 1] = { text = T.SIZE and T.SIZE[s] or tostring(s), off = function() Browser.filters.size[s] = nil end } end
    for _, g in ipairs(tagGroups) do
        for id in pairs(Browser.filters[g.groupName] or {}) do
            local name
            for _, t in pairs(g.tags or {}) do if t.tagID == id then name = t.tagName end end
            picks[#picks + 1] = { text = name or "", off = function() Browser.filters[g.groupName][id] = nil end }
        end
    end
    T.FilterChips(filterBar, picks, function()
        status = nil
        for k in pairs(Browser.filters) do Browser.filters[k] = {} end
    end, Browser.Refresh)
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
    if ns.App.saved then ns.App.saved.forKey = key end
    ns.App.RequestRefresh()
end

local function charLabel()
    local k = ns.App.forKey
    if k ~= "warband" then
        for _, c in ipairs(ns.App.Characters()) do
            if c.key == k then return (T.Atlas(T.ATLAS[c.faction or ""] or "", 14) or "") .. " " .. (c.name or "") end
        end
        ns.App.forKey = "warband"
    end
    return "All characters"
end

local function dropdown(parent, width, gen)
    local b = T.Button(parent, "", width)
    b.text:ClearAllPoints(); b.text:SetPoint("LEFT", 10, 0); b.text:SetPoint("RIGHT", -22, 0); b.text:SetJustifyH("LEFT")
    -- a small down-pointing chevron drawn from two lines (no font glyph needed)
    local l1 = b:CreateLine(nil, "OVERLAY"); l1:SetThickness(1.5); l1:SetColorTexture(0.55, 0.58, 0.63, 1)
    l1:SetStartPoint("RIGHT", -16, 2); l1:SetEndPoint("RIGHT", -12, -2)
    local l2 = b:CreateLine(nil, "OVERLAY"); l2:SetThickness(1.5); l2:SetColorTexture(0.55, 0.58, 0.63, 1)
    l2:SetStartPoint("RIGHT", -12, -2); l2:SetEndPoint("RIGHT", -8, 2)
    b:SetScript("OnClick", function(self) MenuUtil.CreateContextMenu(self, gen) end)
    return b
end

local function build()
    frame = CreateFrame("Frame", "HousemateBrowser", UIParent)
    frame:Hide() -- new frames start shown; Toggle/Show decide when it opens
    T.Flat(frame, T.bg, T.line, 12)
    local saved = ns.App.window or {}
    frame:SetSize(saved.w or DEFAULT_W, saved.h or DEFAULT_H)
    if saved.point then frame:SetPoint(saved.point, UIParent, saved.rel or saved.point, saved.x or 0, saved.y or 0)
    else frame:SetPoint("CENTER") end
    frame:SetFrameStrata("HIGH"); frame:SetToplevel(true)
    frame:SetMovable(true); frame:SetResizable(true)
    frame:SetResizeBounds(MIN_W, MIN_H)
    frame:SetClampedToScreen(true)
    frame:EnableMouse(true)
    tinsert(UISpecialFrames, "HousemateBrowser")

    -- top bar (drag to move)
    local top = CreateFrame("Frame", nil, frame)
    T.Flat(top, { 0.086, 0.098, 0.118, 1 }, { 0.086, 0.098, 0.118, 1 }, 12)
    top:SetPoint("TOPLEFT"); top:SetPoint("TOPRIGHT"); top:SetHeight(TOP_H)
    top:EnableMouse(true); top:RegisterForDrag("LeftButton")
    top:SetScript("OnDragStart", function() frame:StartMoving() end)
    top:SetScript("OnDragStop", function() frame:StopMovingOrSizing(); saveWindow() end)
    local logo = top:CreateTexture(nil, "ARTWORK")
    logo:SetSize(30, 30); logo:SetPoint("LEFT", 10, 0)
    logo:SetTexture(T.MEDIA .. "housemate_64")
    local title = top:CreateFontString(nil, "OVERLAY", "HousemateTitle")
    title:SetPoint("LEFT", logo, "RIGHT", 6, 0)
    title:SetText("Housemate")
    title:SetTextColor(T.RGB(T.accent))
    local version = (C_AddOns and C_AddOns.GetAddOnMetadata and C_AddOns.GetAddOnMetadata(addonName, "Version")) or ""
    local ver = top:CreateFontString(nil, "OVERLAY", "HousemateMuted")
    ver:SetPoint("LEFT", title, "RIGHT", 8, -1)
    ver:SetText(version)
    local close = T.Button(top, "X", 28)
    close:SetPoint("RIGHT", -10, 0)
    close:SetScript("OnClick", function() frame:Hide() end)
    sortDrop = dropdown(top, 190, function(_, root)
        for _, s in ipairs(SORTS) do
            root:CreateRadio(s[2], function() return sortBy == s[1] end, function() sortBy = s[1]; Browser.Refresh() end)
        end
    end)
    sortDrop:SetPoint("RIGHT", close, "LEFT", -10, 0)
    charDrop = dropdown(top, 190, function(_, root)
        root:CreateRadio("All characters", function() return ns.App.forKey == "warband" end, function() setFor("warband") end)
        root:CreateDivider()
        for _, c in ipairs(ns.App.Characters()) do
            local label = (T.Atlas(T.ATLAS[c.faction or ""] or "", 14) or "") .. " " .. (c.name or "") .. (c.isMe and " (you)" or "")
            root:CreateRadio(label, function() return ns.App.forKey == c.key end, function() setFor(c.key) end)
        end
    end)
    charDrop:SetPoint("RIGHT", sortDrop, "LEFT", -8, 0)
    -- search: same height and look as the dropdowns next to it
    search = CreateFrame("EditBox", nil, top)
    T.Flat(search, { 0.059, 0.067, 0.078, 1 }, T.line, 8)
    search:SetHeight(30)
    search:SetPoint("LEFT", ver, "RIGHT", 18, 0)
    search:SetPoint("RIGHT", charDrop, "LEFT", -12, 0)
    search:SetAutoFocus(false)
    search:SetFontObject("HousemateBody")
    search:SetTextInsets(32, 30, 0, 0)
    local mag = search:CreateTexture(nil, "OVERLAY"); mag:SetSize(15, 15); mag:SetPoint("LEFT", 10, 0)
    if T.HasAtlas("common-search-magnifyingglass") then mag:SetAtlas("common-search-magnifyingglass") else mag:Hide() end
    search.ph = search:CreateFontString(nil, "OVERLAY", "HousemateMuted"); search.ph:SetPoint("LEFT", 32, 0)
    search.ph:SetText("Search decor, vendor, zone")
    search.clear = CreateFrame("Button", nil, search); search.clear:SetSize(22, 22); search.clear:SetPoint("RIGHT", -5, 0)
    search.clear.t = search.clear:CreateFontString(nil, "OVERLAY", "HousemateMuted"); search.clear.t:SetPoint("CENTER"); search.clear.t:SetText("x")
    search.clear:SetScript("OnClick", function() search:SetText(""); search:ClearFocus() end)
    search.clear:Hide()
    search:SetScript("OnEscapePressed", function(self) self:ClearFocus() end)
    search:SetScript("OnEnterPressed", function(self) self:ClearFocus() end)
    search:SetScript("OnEditFocusGained", function(self) self:SetBackdropBorderColor(T.accentRGB[1], T.accentRGB[2], T.accentRGB[3], 1) end)
    search:SetScript("OnEditFocusLost", function(self) self:SetBackdropBorderColor(T.line[1], T.line[2], T.line[3], 1) end)
    search:SetScript("OnTextChanged", function(self)
        local txt = self:GetText() or ""
        self.ph:SetShown(txt == ""); self.clear:SetShown(txt ~= "")
        query = txt:lower()
        if query ~= "" and sortBy == "canGet" then sortBy = "best" end
        -- one redraw after you stop typing, not one per key
        Browser.typing = (Browser.typing or 0) + 1
        local mine = Browser.typing
        C_Timer.After(0.2, function() if mine == Browser.typing then Browser.Refresh() end end)
    end)

    -- tabs (Wishlist and Blueprints arrive in the next stages)
    local tabs = CreateFrame("Frame", nil, frame)
    tabs:SetPoint("TOPLEFT", top, "BOTTOMLEFT"); tabs:SetPoint("TOPRIGHT", top, "BOTTOMRIGHT"); tabs:SetHeight(TABS_H)
    local tline = tabs:CreateTexture(nil, "ARTWORK"); tline:SetColorTexture(T.line[1], T.line[2], T.line[3], 1); tline:SetHeight(1)
    tline:SetPoint("BOTTOMLEFT"); tline:SetPoint("BOTTOMRIGHT")
    local x = 10
    Browser.tabs = {}
    for _, name in ipairs({ "Catalog", "Vendors", "Reputation", "Wishlist", "Blueprints" }) do
        local t = CreateFrame("Button", nil, tabs)
        t:SetHeight(TABS_H)
        t.fs = t:CreateFontString(nil, "OVERLAY", "HousemateBody")
        t.fs:SetPoint("CENTER")
        t.fs:SetText(name)
        t:SetWidth(t.fs:GetStringWidth() + 32)
        t:SetPoint("BOTTOMLEFT", x, 0)
        x = x + t:GetWidth() + 2
        t.u = t:CreateTexture(nil, "OVERLAY"); t.u:SetHeight(2); t.u:SetPoint("BOTTOMLEFT"); t.u:SetPoint("BOTTOMRIGHT")
        t.name = name
        if name == "Catalog" or name == "Vendors" or name == "Reputation" then
            t:SetScript("OnClick", function() Browser.SetTab(name) end)
        else
            t:SetScript("OnEnter", function(self)
                GameTooltip:SetOwner(self, "ANCHOR_BOTTOM"); GameTooltip:SetText(name); GameTooltip:AddLine("Coming in the next test build.", 0.8, 0.8, 0.8); GameTooltip:Show()
            end)
            t:SetScript("OnLeave", GameTooltip_Hide)
        end
        Browser.tabs[#Browser.tabs + 1] = t
    end
    Browser.tabsFrame = tabs

    -- left: filters
    side = CreateFrame("ScrollFrame", nil, frame, "ScrollFrameTemplate")
    side:SetPoint("TOPLEFT", tabs, "BOTTOMLEFT", 10, -10)
    side:SetPoint("BOTTOMLEFT", frame, "BOTTOMLEFT", 10, 12)
    side:SetWidth(SIDE_W - 26)
    sideContent = CreateFrame("Frame", nil, side)
    sideContent:SetSize(SIDE_W - 26, 10)
    side:SetScrollChild(sideContent)
    local sline = frame:CreateTexture(nil, "ARTWORK"); sline:SetColorTexture(T.line[1], T.line[2], T.line[3], 1); sline:SetWidth(1)
    Browser.sideLine = sline
    sline:SetPoint("TOPLEFT", tabs, "BOTTOMLEFT", SIDE_W, 0); sline:SetPoint("BOTTOMLEFT", frame, "BOTTOMLEFT", SIDE_W, 1)

    -- right: details
    panel = ns.ItemPanel.Create(frame)
    panel.frame:SetPoint("TOPRIGHT", tabs, "BOTTOMRIGHT", -10, -10)
    panel.frame:SetPoint("BOTTOMRIGHT", -10, 12)
    panel.frame:SetWidth(ns.ItemPanel.WIDTH)

    -- middle: reputation strip + grid
    gridArea = CreateFrame("Frame", nil, frame)
    gridArea:SetPoint("TOPLEFT", tabs, "BOTTOMLEFT", SIDE_W, 0)
    gridArea:SetPoint("BOTTOMRIGHT", panel.frame, "BOTTOMLEFT", -6, -12)
    charBar = CreateFrame("Frame", nil, gridArea)
    T.Flat(charBar, { 0.086, 0.098, 0.118, 1 }, T.line, 8)
    charBar:SetPoint("TOPLEFT", 12, -10); charBar:SetPoint("TOPRIGHT", -12, -10); charBar:SetHeight(48)
    charBar.name = charBar:CreateFontString(nil, "OVERLAY", "HousemateBold")
    charBar.name:SetPoint("TOPLEFT", 12, -9); charBar.name:SetTextColor(1, 1, 1)
    charBar.sub = charBar:CreateFontString(nil, "OVERLAY", "HousemateSmall")
    charBar.sub:SetPoint("TOPLEFT", charBar.name, "BOTTOMLEFT", 0, -3); charBar.sub:SetTextColor(T.RGB(T.muted))
    for i = 1, 3 do
        local b = CreateFrame("Frame", nil, charBar)
        b:SetHeight(32)
        b.label = b:CreateFontString(nil, "OVERLAY", "HousemateSmall"); b.label:SetPoint("TOPLEFT"); b.label:SetJustifyH("LEFT")
        b.count = b:CreateFontString(nil, "OVERLAY", "HousemateMuted"); b.count:SetPoint("TOPRIGHT")
        b.bar = CreateFrame("StatusBar", nil, b); b.bar:SetStatusBarTexture("Interface\\Buttons\\WHITE8X8"); b.bar:SetMinMaxValues(0, 1)
        b.bar:SetHeight(5); b.bar:SetPoint("BOTTOMLEFT", 0, 6); b.bar:SetPoint("BOTTOMRIGHT", 0, 6)
        b.bar:SetStatusBarColor(T.accentRGB[1], T.accentRGB[2], T.accentRGB[3])
        local bg = b.bar:CreateTexture(nil, "BACKGROUND"); bg:SetAllPoints(); bg:SetColorTexture(0.15, 0.16, 0.19, 1)
        repBars[i] = b
    end
    charBar:SetScript("OnSizeChanged", function(self, w)
        local left, colW = 170, (w - 170 - 12 - 2 * 16) / 3
        for i, b in ipairs(repBars) do
            b:ClearAllPoints()
            b:SetPoint("TOPLEFT", self, "TOPLEFT", left + (i - 1) * (colW + 16), -8)
            b:SetWidth(colW)
        end
    end)
    charBar:Hide()

    scrollBox = CreateFrame("Frame", nil, gridArea, "WowScrollBoxList")
    scrollBar = CreateFrame("EventFrame", nil, gridArea, "MinimalScrollBar")
    scrollBar:SetPoint("TOPLEFT", scrollBox, "TOPRIGHT", 6, 0)
    scrollBar:SetPoint("BOTTOMLEFT", scrollBox, "BOTTOMRIGHT", 6, 0)
    local view = CreateScrollBoxListLinearView()
    view:SetElementExtentCalculator(function() return tileW + GAP end)
    view:SetElementInitializer("Frame", initRow)
    ScrollUtil.InitScrollBoxListWithScrollBar(scrollBox, scrollBar, view)
    countText = gridArea:CreateFontString(nil, "OVERLAY", "HousemateMuted")
    countText:SetPoint("BOTTOMLEFT", 14, 6)
    -- the filters you picked, as chips you can remove one by one
    filterBar = CreateFrame("Frame", nil, gridArea)
    filterBar:SetHeight(30); filterBar.chips = {}
    filterBar:Hide()

    -- resize grip (Blizzard's chat size-grabber textures)
    local grip = CreateFrame("Button", nil, frame)
    grip:SetSize(16, 16)
    grip:SetPoint("BOTTOMRIGHT", -2, 2)
    grip:SetNormalTexture("Interface\\ChatFrame\\UI-ChatIM-SizeGrabber-Up")
    grip:SetHighlightTexture("Interface\\ChatFrame\\UI-ChatIM-SizeGrabber-Highlight")
    grip:SetPushedTexture("Interface\\ChatFrame\\UI-ChatIM-SizeGrabber-Down")
    grip:SetScript("OnMouseDown", function() frame:StartSizing("BOTTOMRIGHT") end)
    grip:SetScript("OnMouseUp", function() frame:StopMovingOrSizing(); saveWindow(); onSize() end)
    frame:SetScript("OnSizeChanged", onSize)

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
    Browser.message:SetPoint("CENTER", gridArea, "CENTER"); Browser.message:SetTextColor(T.RGB(T.muted))
    Browser.message:Hide()
    frame:SetScript("OnHide", function() T.ClosePopups(); ns.App.Release() end)
    layout()
end

function Browser.IsShown() return frame and frame:IsShown() or false end

local currentTab = "Catalog"
local function paintTabs()
    for _, t in ipairs(Browser.tabs or {}) do
        if t.name == currentTab then
            t.u:SetColorTexture(T.accentRGB[1], T.accentRGB[2], T.accentRGB[3], 1); t.fs:SetTextColor(1, 1, 1)
        else
            t.u:SetColorTexture(0, 0, 0, 0); t.fs:SetTextColor(T.RGB(T.muted))
        end
    end
end

function Browser.SetTab(name)
    currentTab = name
    local catalog = name == "Catalog"
    side:SetShown(catalog); gridArea:SetShown(catalog); panel.frame:SetShown(catalog)
    if Browser.sideLine then Browser.sideLine:SetShown(catalog) end
    if name == "Vendors" and ns.VendorsView and not Browser.vendorsView then
        Browser.vendorsView = ns.VendorsView.Create(frame, Browser.tabsFrame)
    end
    if name == "Reputation" and ns.RepView and not Browser.repView then
        Browser.repView = ns.RepView.Create(frame, Browser.tabsFrame)
    end
    if Browser.vendorsView then Browser.vendorsView:SetShown(name == "Vendors") end
    if Browser.repView then Browser.repView:SetShown(name == "Reputation") end
    paintTabs()
    Browser.Refresh()
end

local function say(text)
    Browser.message:SetText(text or "")
    Browser.message:SetShown(text ~= nil)
end

function Browser.Refresh()
    if not (frame and frame:IsShown()) then return end
    paintTabs()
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
        charDrop:SetLabel(charLabel())
        local v = currentTab == "Vendors" and Browser.vendorsView or Browser.repView
        if v and v:Refresh(query) == 0 then say("Nothing matches these filters.") end
        return
    end
    charDrop:SetLabel(charLabel())
    for _, s in ipairs(SORTS) do if s[1] == sortBy then sortDrop:SetLabel(s[2]) end end
    local wasShown = charBar:IsShown()
    buildCharBar()
    if wasShown ~= charBar:IsShown() then layout() end
    local list, counts = results()
    buildSide(counts)
    local hadH = filterBar:IsShown() and filterBar:GetHeight() or 0
    Browser.BuildFilterChips()
    local newH = filterBar:IsShown() and filterBar:GetHeight() or 0
    if hadH ~= newH then layout() end
    if #list == 0 then say("Nothing matches these filters.") end
    countText:SetText(string.format("Showing %s of %s", T.Number(#list), T.Number(counts.all)))
    local rows = {}
    for i = 1, #list, cols do
        local items = {}
        for j = 0, cols - 1 do items[j + 1] = list[i + j] end
        rows[#rows + 1] = { items = items }
    end
    scrollBox:SetDataProvider(CreateDataProvider(rows), ScrollBoxConstants.RetainScrollPosition)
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

-- Open an item in the Catalog from another tab: clear what would hide it,
-- select it and scroll to it.
function Browser.Reveal(entry)
    if not frame then build() end
    -- only clear the filters when they would hide it
    local pass, passSource = passesFilters(entry, activeTagGroups())
    if not (pass and passSource and (not status or bucket(entry) == status)) then
        status = nil
        for k in pairs(Browser.filters) do Browser.filters[k] = {} end
        if search and search:GetText() ~= "" then search:SetText("") end
        query = ""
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
            tile:SetBackdropBorderColor(c[1], c[2], c[3], 1)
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
    if msg and msg ~= "" then search:SetText(msg); query = msg:lower() end
    Browser.Refresh()
end
