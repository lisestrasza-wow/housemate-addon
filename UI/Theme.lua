-- Housemate: look and words shared by every screen.
-- Game fonts only (Blizzard's font objects), Blizzard's own icons and strings.
-- Every status = icon + text + colour, never colour alone.

local _, ns = ...
local Theme = {}
ns.Theme = Theme

-- The colors come from LiseUI, the look all of Lise's addons share, so Housemate
-- follows the theme picked in Settings. Green, amber and red only for status.
local lib = LibStub("LibLiseUI-1.0")
local look = lib:NewTheme()
ns.theme = look
local Mix = lib.Mix

-- Status colors, for text and icons.
Theme.palettes = {
    default = { good = "6FDCA2", warn = "F0C46A", info = "8FC1F5", restrict = "F08A8A", other = "6CB8F0", missing = "F2A0DC" },
    redgreen = { good = "8FDBDD", warn = "F4C584", info = "A9C5FA", restrict = "F2CEFF", missing = "E9E4EE" },
    blueyellow = { good = "80DFA3", warn = "EFA3A3", info = "F2CEFF", restrict = "FFCF9A", missing = "E9E4EE" },
    contrast = { good = "FFFFFF", warn = "FFFFFF", info = "FFFFFF", restrict = "FFFFFF", missing = "FFFFFF" },
}
Theme.palette = Theme.palettes.default
Theme.onPanel = {} -- the same colors, moved until they can be read on the theme's own surfaces
Theme.onActive = {} -- ... and on a selected row

-- These tables keep their identity and only their numbers change, so a frame that
-- was painted with one can be painted again after a change of theme.
for _, name in ipairs({ "panel", "card", "tile", "raised", "line", "control", "hover", "accentRGB", "rich",
    "active", "activeLine", "soft", "hoverFill", "track", "metal", "well", "cardHover", "GOLD", "GOLD_FILL", "frame", "nowFill", "nowEdge" }) do Theme[name] = {} end

local function hexOf(c)
    return string.format("%02X%02X%02X", math.floor(c[1] * 255 + 0.5), math.floor(c[2] * 255 + 0.5), math.floor(c[3] * 255 + 0.5))
end
local function put(name, c, alpha)
    local t = Theme[name]
    t[1], t[2], t[3], t[4] = c[1], c[2], c[3], alpha or 1
end
-- A color, moved toward black or white only as far as it takes to stand out on these backgrounds.
local BLACK, WHITE = { 0, 0, 0 }, { 1, 1, 1 }
local function fit(color, backs, need)
    local function worst(c)
        local low = 21
        for _, b in ipairs(backs) do low = math.min(low, lib.Contrast(c, b)) end
        return low
    end
    local best, bestC = color, worst(color)
    for step = 0, 20 do
        for _, to in ipairs({ BLACK, WHITE }) do
            local c = Mix(color, to, step * 0.05)
            local w = worst(c)
            if w >= need + 0.05 then return c end -- a little more, for rounding
            if w > bestC then best, bestC = c, w end
        end
    end
    return best
end
local qualityHex = {} -- [quality] = its color code, readable on this theme
local surfaces = {} -- everything a status color can sit on
-- Section headings have a color of their own in each theme, apart from the text: soft gold, light gray, soft lavender.
local HEADING = { default = "E8C77D", minimal = "C8C6D2", elegant = "D8BDF2" }
local function readColors()
    local c = look.color
    put("panel", c.panel, look.look.opacity)                    -- details panels
    put("card", c.panel)                                        -- vendor and faction cards, pop-ups
    put("tile", Mix(c.window, { 0, 0, 0 }, 0.5))                -- behind decor pictures, never behind text
    put("raised", c.control)                                    -- buttons and chips
    put("line", Mix(c.panel, c.outline, 0.6))                   -- quiet borders
    put("control", c.outline)                                   -- border of a button
    put("hover", c.outlineHover)                                -- border under the mouse; the accent border means "selected"
    put("rich", c.rich)                                         -- main button fill
    put("active", c.active)                                     -- a selected row
    put("activeLine", c.activeLine)
    put("soft", Mix(c.panel, c.active, 0.35))                   -- a selected row that shows quality colors
    put("hoverFill", c.controlHover)
    put("track", c.controlPressed)                              -- the empty part of a progress bar
    put("metal", c.metal, look.style.divider)                   -- dividers
    put("well", Mix(c.panel, c.window, 0.55))                   -- level boxes, status badges, tags
    put("cardHover", Mix(c.panel, c.controlHover, 0.35))        -- a card under the mouse
    surfaces = { Theme.card, Theme.well, Theme.cardHover }
    put("accentRGB", fit(c.accent, surfaces, 3))                -- what you selected
    -- highlights: the item you picked and the next level to unlock. GOLD_FILL sits behind GOLD_TEXT.
    put("GOLD", fit({ 1, 0.77, 0.24 }, surfaces, 3))
    put("frame", fit(c.metal, surfaces, 3))                     -- around the 3D preview: gold, gray or lavender, like the window
    put("GOLD_FILL", Mix(c.panel, Theme.GOLD, 0.2))
    Theme.GOLD_TEXT = hexOf(fit(lib.Hex("FFD978"), { Theme.GOLD_FILL }, 4.5))
    Theme.text, Theme.muted = hexOf(fit(c.panelText, surfaces, 4.5)), hexOf(fit(c.panelText2, surfaces, 4.5))
    -- section headings: side menu, zones, expansion banners, details, and LiseUI's own in Settings
    c.heading = fit(lib.Hex(HEADING[look.look.style] or HEADING.default),
        { c.window, Theme.card, Theme.well, Theme.cardHover }, 4.5)
    Theme.label = hexOf(c.heading)
    Theme.bannerLabel = hexOf(fit(c.heading, { Theme.card, Mix(Theme.card, Theme.accentRGB, 0.32) }, 4.5)) -- on the banner's glow
    Theme.accent, Theme.LINK = hexOf(c.link), hexOf(c.link)     -- progress and links
    Theme.buttonText, Theme.activeText = hexOf(c.controlText), hexOf(c.activeText)
    for kind, hex in pairs(Theme.palette) do
        Theme.onPanel[kind] = hexOf(fit(lib.Hex(hex), surfaces, 4.5))
        Theme.onActive[kind] = hexOf(fit(lib.Hex(hex), { c.active }, 3))
    end
    put("nowFill", fit(lib.Hex(Theme.palette.good), { Theme.card, Theme.cardHover, c.window, c.active }, 3)) -- the Active badge
    put("nowEdge", fit(c.window, { Theme.nowFill }, 4.5))
    Theme.nowText = hexOf(Theme.nowEdge)
    -- Uncollected sits in the side menu, on the window itself, and on a chip
    Theme.onPanel.missing = hexOf(fit(lib.Hex(Theme.palette.missing), { c.window, c.control, Theme.card, Theme.well, Theme.cardHover }, 4.5))
    qualityHex = {}
end

-- fn runs now and after every change of theme.
function Theme.OnTheme(fn) look:Register({ Paint = fn }) end
Theme.OnTheme(readColors) -- the first one, so the colors are ready for everything after it

-- Text: Blizzard's standard font, one size up from the game's small defaults.
local fonts = {}
local function font(name, size, role)
    local f = _G[name] or CreateFont(name)
    f:SetFont(STANDARD_TEXT_FONT, size, "")
    fonts[f] = role
end
font("HousemateLarge", 17, "text")
font("HousemateBody", 14, "text")
font("HousemateBold", 14, "text")
font("HousemateZone", 16, "text")
font("HousemateSmall", 12.5, "text")
font("HousemateTag", 12, "text")
font("HousemateLabel", 11.5, "muted")
font("HousemateTiny", 10, "muted") -- only where a name would not fit otherwise
font("HousemateMuted", 12, "muted")

function Theme.RGB(hex)
    hex = Theme.palette[hex] or hex
    return tonumber(hex:sub(1, 2), 16) / 255, tonumber(hex:sub(3, 4), 16) / 255, tonumber(hex:sub(5, 6), 16) / 255
end

-- The same, readable on the theme's own surfaces.
function Theme.TextRGB(hex) return Theme.RGB(Theme.onPanel[hex] or hex) end
function Theme.Readable(hex) return unpack(fit(lib.Hex(hex), surfaces, 4.5)) end -- for colors outside the status palette
Theme.OnTheme(function()
    for f, role in pairs(fonts) do
        local r, g, b = Theme.RGB(Theme[role])
        f:SetTextColor(r, g, b)
        f:SetShadowColor(0, 0, 0, r + g + b > 1.2 and 0.9 or 0); f:SetShadowOffset(1, -1) -- dark text needs no shadow
    end
end)

function Theme.Color(kind, text)
    local hex = Theme.onPanel[kind] or kind
    if type(hex) ~= "string" or not hex:match("^%x%x%x%x%x%x$") then hex = Theme.text end
    return "|cff" .. hex .. text .. "|r"
end

-- Icons: Blizzard's own textures.
-- Icons: only ones proven in game or found in Blizzard's own UI code, and
-- checked at runtime (C_Texture.GetAtlasInfo). Anything unconfirmed is plain
-- coloured text, which the game font always draws.
local function atlas(name, size)
    if C_Texture and C_Texture.GetAtlasInfo and C_Texture.GetAtlasInfo(name) then
        return CreateAtlasMarkup(name, size or 14, size or 14)
    end
    return nil
end
-- An icon from Blizzard's own UI (atlas names found in Blizzard's code),
-- checked at runtime; returns nil if this client doesn't have it.
function Theme.Atlas(name, size) return atlas(name, size) end
function Theme.HasAtlas(name) return C_Texture and C_Texture.GetAtlasInfo and C_Texture.GetAtlasInfo(name) and true or false end
-- Set an atlas on a texture, or a flat colour when the atlas is missing.
function Theme.SetIcon(tex, name, r, g, b)
    if Theme.HasAtlas(name) then tex:SetAtlas(name); tex:SetVertexColor(1, 1, 1); return true end
    tex:SetColorTexture(r or 0.5, g or 0.5, b or 0.5, 1)
    return false
end
-- Tag colours per source, for the text; the tag itself is Theme.well.
Theme.TAG = {
    vendor = "D9C08A", quest = "F2D45C", achievement = "E39A57", profession = "4FC7B5", drop = "E36A6A",
    treasure = "C9A15A", promotion = "F08CC8", shop = "6CB8F0", event = "B9AEF5", gameMode = "9FB4C8",
    activity = "9FB4C8", item = "9FB4C8",
}

-- Source icons: atlases found in Blizzard's own UI code, checked at runtime.
Theme.SOURCE_ATLAS = {
    vendor = "coin-gold",
    quest = "questlog-questtypeicon-quest",
    achievement = "UI-Achievement-Shield-NoPoints",
    drop = "BossBanner-SkullCircle",
    treasure = "LootBanner-LootBagCircle",
    promotion = "campcollection-icon-star",
    shop = "hearthsteel-icon-32x32",
    event = "housing-dashboard-timertag-clock-icon",
}
-- Profession icons: each profession's own spell icon from the game.
local PROF_SPELL = { Alchemy = 2259, Blacksmithing = 2018, Cooking = 2550, Enchanting = 7411, Engineering = 4036,
    Inscription = 45357, Jewelcrafting = 25229, Leatherworking = 2108, Tailoring = 3908 }
-- The same icons by file, from Blizzard's SkillLine table, for when the spell has no picture to give.
local PROF_FILE = { Alchemy = 4620669, Blacksmithing = 4620670, Cooking = 4620671, Enchanting = 4620672, Engineering = 4620673, Inscription = 4620676, Jewelcrafting = 4620677, Leatherworking = 4620678, Tailoring = 4620681, ["Junkyard Tinkering"] = 2915722 }
function Theme.ProfessionIcon(name)
    local id = PROF_SPELL[name]
    local ok, tex = pcall(function() return id and C_Spell and C_Spell.GetSpellTexture and C_Spell.GetSpellTexture(id) end)
    return ok and tex or PROF_FILE[name]
end
-- "Midnight Tailoring (50)" with the profession's icon in front.
function Theme.ProfessionText(str)
    local tex
    for name in pairs(PROF_FILE) do if str:find(name, 1, true) then tex = Theme.ProfessionIcon(name) end end
    return (tex and ("|T" .. tex .. ":16:16:0:0:64:64:5:59:5:59|t ") or "") .. str
end
-- Put a source icon on a texture: an atlas, a profession spell icon, or hide it.
function Theme.SetSourceIcon(tex, kind, profession)
    local prof = profession and Theme.ProfessionIcon(profession)
    if prof then tex:SetTexture(prof); tex:SetTexCoord(0.08, 0.92, 0.08, 0.92); tex:Show(); return true end
    tex:SetTexCoord(0, 1, 0, 1)
    local a = Theme.SOURCE_ATLAS[kind]
    if a and Theme.HasAtlas(a) then tex:SetAtlas(a); tex:Show(); return true end
    tex:Hide()
    return false
end
-- Color a texture or a text with one of the theme's colors, and keep it up to date.
function Theme.Solid(tex, name, alpha)
    Theme.OnTheme(function() local c = Theme[name]; tex:SetColorTexture(c[1], c[2], c[3], alpha or c[4]) end)
end
function Theme.TextColor(fs, name) Theme.OnTheme(function() fs:SetTextColor(Theme.RGB(Theme[name])) end) end
-- A decor name's color: the game's quality color, lightened only as far as reading needs it (the blue and the purple
-- are dark for our panels), or plain text for common.
function Theme.QualityHex(quality)
    local q = quality and quality ~= 1 and ITEM_QUALITY_COLORS and ITEM_QUALITY_COLORS[quality]
    local hex = q and q.hex and q.hex:match("^|c%x%x(%x%x%x%x%x%x)$")
    if not hex then return q and q.hex or ("|cff" .. Theme.text) end
    if not qualityHex[quality] then
        qualityHex[quality] = "|cff" .. hexOf(fit(lib.Hex(hex), { Theme.card, Theme.well, Theme.cardHover, Theme.soft }, 4.5))
    end
    return qualityHex[quality]
end
-- A 1 px line in the theme's border color (all dividers).
function Theme.Divider(parent, layer)
    local t = parent:CreateTexture(nil, layer or "ARTWORK")
    Theme.Solid(t, "metal")
    if PixelUtil and PixelUtil.SetHeight then PixelUtil.SetHeight(t, 1) else t:SetHeight(1) end
    return t
end
Theme.ATLAS = {
    owned = "common-icon-checkmark",                       -- Blizzard_HousingTemplates
    lock = "activities-icon-lock",
    clock = "housing-dashboard-timertag-clock-icon",
    Horde = "questlog-questtypeicon-horde",
    Alliance = "questlog-questtypeicon-alliance",
}
Theme.ICON = { shop = "" }
Theme.OnTheme(function()
    Theme.ICON.good = atlas("housing-dashboard-small-checkmark")   -- Blizzard_HousingDashboardInitiatives.xml
        or Theme.Color("good", "+")
    Theme.ICON.warn = atlas("services-icon-warning", 16)            -- the game's yellow warning triangle
        or Theme.Color("warn", "!")
    Theme.ICON.info = Theme.Color("info", "i")
end)
function Theme.FactionIcon(faction)
    if faction == "Horde" then return atlas("questlog-questtypeicon-horde") or "" end
    if faction == "Alliance" then return atlas("questlog-questtypeicon-alliance") or "" end
    return ""
end

function Theme.Mark(status)
    if status == "met" then return " " .. Theme.ICON.good end
    if status == "short" then return " " .. Theme.ICON.warn end
    return ""
end

-- Blizzard's own strings for counts (house icon = placement cost, chest = owned).
function Theme.Owned(n)
    if HOUSING_DECOR_OWNED_ICON_FMT then return HOUSING_DECOR_OWNED_ICON_FMT:format(n) end
    return tostring(n) .. " owned"
end
function Theme.PlacementCost(n)
    if HOUSING_DECOR_PLACEMENT_COST_FORMAT then return HOUSING_DECOR_PLACEMENT_COST_FORMAT:format(n) end
    return "Placement cost " .. tostring(n)
end

Theme.SIZE = { [65] = "Tiny", [66] = "Small", [67] = "Medium", [68] = "Large", [69] = "Huge" }

-- Labels exactly as Blizzard's catalog writes them.
Theme.KIND = { vendor = "Vendor", quest = "Quest", achievement = "Achievement", profession = "Profession",
    drop = "Drop", treasure = "Treasure", gameMode = "Game Mode", item = "Item", activity = "Activity",
    gather = "Gather", building = "Building", creature = "Creature", job = "Job", event = "Event",
    shop = "Shop", promotion = "Promotion" }
Theme.REQ = { reputation = "Faction", renown = "Renown", achievement = "Achievement", quest = "Required Quest", class = "Class", race = "Race", endeavor = "Endeavor", covenant = "Covenant" }
-- A reputation each character earns separately, not reached by the one shown.
Theme.CHAR_REP = "Character-specific reputation"
Theme.CHECK_ALTS = "Check your other characters"
-- Decor a vendor sells only after you got it once: the short word, and the line.
Theme.AFTER = { treasure = "Treasure", promotion = "Promotion", epic = "Epic Edition" }
function Theme.AfterText(r)
    if r.after == "treasure" then return "Find this treasure first: " .. (r.text or "") end
    if r.after == "epic" then return "Sold only to owners of the Midnight Epic Edition" end
    return "Sold only after you got it from its promotion or bundle"
end

-- Rounded panel: sliced textures, tinted in code, so the
-- corners stay crisp at any size. Keeps SetBackdropColor / SetBackdropBorderColor
-- so the rest of the code can recolour it.
local MEDIA = "Interface\\AddOns\\" .. (select(1, ...) or "Housemate") .. "\\Media\\"
Theme.MEDIA = MEDIA
-- A section heading in the details: the same icon for the same kind of section in every tab, always with its words.
local HEADING_ART = { levels = "sec_levels", selected = "sec_selected", progress = "tab_rep", vendor = "tab_vendors", directions = "sec_directions", zone = "sec_zone",
    quest = "sec_quest", achievement = "sec_achievement", recipe = "sec_recipe", materials = "sec_materials", character = "sec_character", event = "clock_local" }
function Theme.Heading(kind, words) return "|T" .. MEDIA .. HEADING_ART[kind] .. ":16:16|t " .. words end
-- LiseUI's own shapes, so our frames have the same corners as its buttons.
local function sliced(tex, art)
    if tex.art == art then return end
    tex.art = art
    tex:SetTexture(lib.media .. art); tex:SetTextureSliceMargins(8, 8, 8, 8)
end
local function setFill(self, r, g, b, a) if self.hmFill then self.hmFill:SetVertexColor(r, g, b, a or 1) end end
local function setRing(self, r, g, b, a) if self.hmRing then self.hmRing:SetVertexColor(r, g, b, a or 1) end end
local function paintFlat(frame)
    local f, r = frame.hmFillColor, frame.hmRingColor
    -- selected or under the mouse: a thicker edge, so it isn't color alone
    sliced(frame.hmRing, (r == Theme.accentRGB or r == Theme.hover and f ~= Theme.cardHover or r == Theme.GOLD) and "RoundThick" or "RoundLine")
    setFill(frame, f[1], f[2], f[3], f[4]); setRing(frame, r[1], r[2], r[3], r[4])
end
-- Give the border another color, such as the accent for "selected".
function Theme.Ring(frame, color)
    frame.hmRingColor = color
    paintFlat(frame)
end
-- A card (Vendors, Reputation). selected: a thick accent edge. hover: a lighter card with a thin edge.
function Theme.CardState(card, state)
    card.hmFillColor = state == "hover" and Theme.cardHover or Theme.card
    Theme.Ring(card, state == "selected" and Theme.accentRGB or state == "hover" and Theme.hover or Theme.line)
end
function Theme.Flat(frame, fill, border)
    local new = not frame.hmFill
    if not frame.hmFill then
        frame.hmFill = frame:CreateTexture(nil, "BACKGROUND", nil, -7)
        frame.hmFill:SetAllPoints()
        frame.hmRing = frame:CreateTexture(nil, "BORDER", nil, 7)
        frame.hmRing:SetAllPoints()
        frame.SetBackdropColor = setFill
        frame.SetBackdropBorderColor = setRing
    end
    sliced(frame.hmFill, "RoundFill")
    frame.hmFillColor, frame.hmRingColor = fill or Theme.panel, border or Theme.line
    if new then Theme.OnTheme(function() paintFlat(frame) end) else paintFlat(frame) end
end
function Theme.Panel(frame) Theme.Flat(frame, Theme.panel, Theme.line) end

-- A decor picture in the details of Vendors and Reputation. The gold frame is the one you picked; the icon in the
-- corner is its status, so a checkmark is always "collected" and never "selected".
function Theme.Thumb(parent, size)
    local t = CreateFrame("Button", nil, parent)
    t:SetSize(size, size)
    Theme.Flat(t, Theme.tile, Theme.line)
    t.tex = t:CreateTexture(nil, "ARTWORK"); t.tex:SetPoint("TOPLEFT", 3, -3); t.tex:SetPoint("BOTTOMRIGHT", -3, 3)
    t.back = t:CreateTexture(nil, "ARTWORK", nil, 2); t.back:SetSize(16, 16); t.back:SetPoint("BOTTOMRIGHT", -2, 2)
    Theme.Solid(t.back, "well", 0.9) -- keeps the icon readable on any picture
    t.mark = t:CreateTexture(nil, "OVERLAY"); t.mark:SetSize(13, 13); t.mark:SetPoint("BOTTOMRIGHT", -3, 3)
    function t:Edge(over) Theme.Ring(self, self.picked and Theme.GOLD or over and Theme.hover or Theme.line) end
    function t:SetDecor(entry, status, picked, dim)
        local info = entry.info
        self.entry, self.picked = entry, picked
        if info.iconTexture then self.tex:SetTexture(info.iconTexture) elseif info.iconAtlas then self.tex:SetAtlas(info.iconAtlas) end
        self.tex:SetAlpha(dim and 0.45 or 1)
        self.back:SetShown(Theme.SetStatusIcon(self.mark, status))
        self:Edge()
    end
    return t
end

-- A LiseUI button. primary: the one main action of the view.
function Theme.Button(parent, text, width, primary)
    local b = look:CreateButton(parent, { text = text, width = width or 100, height = 28, kind = primary and "primary" or nil })
    b.label:SetFont(STANDARD_TEXT_FONT, 12, "")
    return b
end

-- Whole gold, for prices: "1,500g".
function Theme.Gold(copper)
    local g = math.floor((copper or 0) / 10000)
    local icon = Theme.HasAtlas("coin-gold") and CreateAtlasMarkup("coin-gold", 12, 12) or "g"
    return Theme.Number(g) .. icon
end

function Theme.Number(n) return BreakUpLargeNumbers and BreakUpLargeNumbers(n) or tostring(n) end
function Theme.Money(copper) return GetMoneyString and GetMoneyString(copper, true) or (math.floor(copper / 10000) .. "g") end

-- [itemID] = true while the game is loading it, false once it answered (asked once).
Theme.itemAsked = {}
function Theme.ItemName(id)
    local name = C_Item.GetItemNameByID(id)
    if not name and Theme.itemAsked[id] == nil and C_Item.RequestLoadItemDataByID then
        Theme.itemAsked[id] = true
        pcall(C_Item.RequestLoadItemDataByID, id)
    end
    return name
end

-- "20 [icon] Enchanted Snowflake" for one price part.
function Theme.CostText(c)
    local p = c.part
    if p.type == "money" then return Theme.Money(p.copper) end
    local id = c.currencyID or (p.type == "currency" and p.id)
    if id then
        local info = C_CurrencyInfo.GetCurrencyInfo(id)
        if info then return string.format("%s |T%d:14|t %s", Theme.Number(p.amount), info.iconFileID or 0, info.name) end
    end
    if p.type == "item" then
        local icon = C_Item.GetItemIconByID(p.id)
        return string.format("%s |T%s:14|t %s", Theme.Number(p.amount), icon or 0, Theme.ItemName(p.id) or "...")
    end
    return Theme.Number(p.amount or 0)
end

function Theme.CostName(c)
    local id = c.currencyID or (c.part.type == "currency" and c.part.id)
    if id then local info = C_CurrencyInfo.GetCurrencyInfo(id); return info and info.name or "" end
    if c.part.type == "item" then return Theme.ItemName(c.part.id) or "" end
    return ""
end

-- The model number of an NPC, which the game needs to draw its face: from the addon's data, or asked from the game
-- once and kept. nil when the game doesn't have it (yet).
local faces, reader = {}, nil
function Theme.VendorFace(id)
    local dev = Housemate_DevDB and type(Housemate_DevDB.portraits) == "table" and Housemate_DevDB.portraits
    local known = ns.VendorPortraits.display[id] or faces[id] or dev and dev[id]
    if known or InCombatLockdown() then return known end
    if not reader then
        reader = CreateFrame("PlayerModel", nil, UIParent)
        reader:SetSize(1, 1); reader:SetPoint("BOTTOMLEFT"); reader:Hide()
    end
    reader:SetDisplayInfo(0) -- or the last NPC's number stays when the game doesn't know this one
    reader:SetCreature(id)
    local display = reader:GetDisplayInfo()
    if issecretvalue and issecretvalue(display) then return nil end
    if not display or display == 0 then return nil end
    faces[id] = display
    if dev then dev[id] = display end
    return display
end

-- A vendor's face in a gold ring. The game draws it from the vendor's model; without one yet, a money bag.
function Theme.Portrait(parent, size)
    local p = CreateFrame("Frame", nil, parent)
    p:SetSize(size, size)
    p.back = p:CreateTexture(nil, "BACKGROUND"); p.back:SetAllPoints(); p.back:SetTexture(MEDIA .. "portrait_back")
    p.face = p:CreateTexture(nil, "ARTWORK")
    p.mask = p:CreateMaskTexture(); p.mask:SetTexture(MEDIA .. "portrait_back", "CLAMPTOBLACKADDITIVE", "CLAMPTOBLACKADDITIVE")
    p.mask:SetPoint("TOPLEFT", 1, -1); p.mask:SetPoint("BOTTOMRIGHT", -1, 1); p.face:AddMaskTexture(p.mask)
    p.ring = p:CreateTexture(nil, "OVERLAY"); p.ring:SetAllPoints(); p.ring:SetTexture(MEDIA .. "portrait_ring")
    function p:SetVendor(name, zone, try)
        local id = ns.VendorPortraits.npc[name or ""]
        if type(id) == "table" then id = id[zone or ""] or select(2, next(id)) end
        if not id then
            local known = ns.Database.Place(name, zone)
            id = known and known.npcID
        end
        self.npc = id
        local display = id and Theme.VendorFace(id)
        -- the first time, the game may need a moment to look an NPC up
        if id and not display and (try or 0) < 3 then
            C_Timer.After(1, function() if self.npc == id and self:IsVisible() then self:SetVendor(name, zone, (try or 0) + 1) end end)
        end
        if display == self.display and self.display then return end -- already drawn
        self.display = nil
        self.face:ClearAllPoints()
        local ok = display and SetPortraitTextureFromCreatureDisplayID and pcall(function()
            self.face:SetTexCoord(0, 1, 0, 1); self.face:SetVertexColor(1, 1, 1)
            SetPortraitTextureFromCreatureDisplayID(self.face, display)
        end)
        if ok then
            self.display = display
            self.face:SetPoint("TOPLEFT", 2, -2); self.face:SetPoint("BOTTOMRIGHT", -2, 2)
        else
            local edge = math.floor(size * 0.24)
            Theme.SetArt(self.face, MEDIA .. "tab_vendors")
            self.face:SetPoint("TOPLEFT", edge, -edge); self.face:SetPoint("BOTTOMRIGHT", -edge, edge)
        end
    end
    return p
end

-- The banner above each expansion's cards (Vendors, Reputation): logo, name, count, and its decor (a Tally).
Theme.EXP_BANNER_H = 44
-- Where a zone is, the same words in every tab: "Location: Blasted Lands, Eastern Kingdoms".
function Theme.ZoneText(zone)
    if not zone or zone == "" then return "" end
    local on = ns.Directions and ns.Directions.Continent(zone)
    return "Location: " .. zone .. (on and (", " .. on) or "")
end
-- A zone in a list, one step below the expansion banner: its name over a quiet line, with room above it.
Theme.ZONE_H = 46
function Theme.ZoneHeader(row, name)
    local z = row.zone
    if not z then
        z = CreateFrame("Frame", nil, row); z:SetAllPoints()
        z.name = z:CreateFontString(nil, "OVERLAY", "HousemateZone"); z.name:SetPoint("BOTTOMLEFT", 2, 15); z.name:SetPoint("RIGHT", -2, 0)
        z.name:SetJustifyH("LEFT"); z.name:SetWordWrap(false); Theme.TextColor(z.name, "label") -- the side menu headers' color
        z.line = Theme.Divider(z); z.line:SetPoint("BOTTOMLEFT", 0, 9); z.line:SetPoint("BOTTOMRIGHT", 0, 9)
        row.zone = z
    end
    z.name:SetText(Theme.Heading("zone", Theme.ZoneText(name)))
    z:Show()
end

function Theme.ExpBanner(row, name, count, decor)
    local b = row.banner
    if not b then
        b = CreateFrame("Frame", nil, row)
        b:SetPoint("TOPLEFT"); b:SetPoint("TOPRIGHT"); b:SetHeight(Theme.EXP_BANNER_H)
        Theme.Flat(b, Theme.card, Theme.line)
        b.glow = b:CreateTexture(nil, "BORDER")
        b.glow:SetPoint("TOPLEFT", 2, -2); b.glow:SetPoint("BOTTOMRIGHT", -2, 2)
        b.glow:SetColorTexture(1, 1, 1, 1)
        Theme.OnTheme(function()
            local c = Theme.accentRGB
            b.glow:SetGradient("HORIZONTAL", CreateColor(c[1], c[2], c[3], 0.32), CreateColor(c[1], c[2], c[3], 0.03))
        end)
        b.logo = b:CreateTexture(nil, "OVERLAY")
        b.name = b:CreateFontString(nil, "OVERLAY", "HousemateLarge"); b.name:SetFont(STANDARD_TEXT_FONT, 18, "")
        b.name:SetJustifyH("LEFT"); b.name:SetWordWrap(false)
        b.decor = b:CreateFontString(nil, "OVERLAY", "HousemateBody"); b.decor:SetPoint("RIGHT", -14, 0)
        b.count = b:CreateFontString(nil, "OVERLAY", "HousemateBody"); b.count:SetPoint("RIGHT", b.decor, "LEFT", 0, 0)
        row.banner = b
    end
    local logo = Theme.ExpLogo(name)
    b.logo:ClearAllPoints(); b.logo:SetPoint("LEFT", 10, 0)
    if logo then b.logo:SetTexture(logo); b.logo:SetSize(76, 38)
    else b.logo:SetTexture(Theme.ExpArt(name) or Theme.EXP_ALL); b.logo:SetSize(28, 28) end
    b.name:ClearAllPoints(); b.name:SetPoint("LEFT", b.logo, "RIGHT", 12, 0); b.name:SetPoint("RIGHT", b.count, "LEFT", -10, 0)
    b.name:SetText(name:upper()); b.name:SetTextColor(Theme.TextRGB(Theme.bannerLabel))
    b.decor:SetText(Theme.CountText(decor.owned, decor.total) .. " decor")
    b.decor:SetTextColor(Theme.TextRGB(Theme.CountColor(decor.owned, decor.total)))
    b.count:SetText(count .. "  ·  "); b.count:SetTextColor(Theme.TextRGB(Theme.text))
    -- a narrow window: the name comes before the count
    local room = (b:GetWidth() or 0) - 14 - b.decor:GetStringWidth() - 10 - 12 - 10 - b.logo:GetWidth()
    b.name:SetFont(STANDARD_TEXT_FONT, 18, "")
    if room > 0 and b.name:GetUnboundedStringWidth() > room - b.count:GetStringWidth() then
        b.count:SetText("  ")
        if b.name:GetUnboundedStringWidth() > room - 8 then b.name:SetFont(STANDARD_TEXT_FONT, 13, "") end
    end
    b:Show()
end

-- Copy box: WoW can't select normal text, so this shows it in an edit box,
-- already selected, ready for Ctrl+C. Escape or Enter closes it.
-- One pop-up at a time: opening one closes the other, and any tooltip.
local function onlyPopup(keep)
    for _, key in ipairs({ "copyFrame", "reportFrame" }) do
        local f = Theme[key]
        if f and key ~= keep and f:IsShown() then f:Hide() end
    end
    GameTooltip:Hide()
end
function Theme.ClosePopups() onlyPopup(nil) end
-- True while a pop-up is open: hover tooltips stay away so they don't cover it.
function Theme.PopupOpen()
    return (Theme.copyFrame and Theme.copyFrame:IsShown()) or (Theme.reportFrame and Theme.reportFrame:IsShown()) or false
end

function Theme.Copy(text)
    onlyPopup("copyFrame")
    local f = Theme.copyFrame
    if not f then
        f = look:CreateWindow({ name = "HousemateCopy", title = "Copy", width = 420, height = 116, strata = "DIALOG", escape = true })
        f:ClearAllPoints(); f:SetPoint("CENTER", 0, 120)
        local hint = look:CreateText(f.content, 12, "text2"); hint:SetPoint("TOPLEFT", 0, -4)
        hint:SetText("Press Ctrl+C to copy. This closes by itself.")
        local function done() f:Hide() end
        f.box = look:CreateField(f.content, { height = 28, onEnter = done, onEscape = done })
        f.box:SetFont(STANDARD_TEXT_FONT, 13, "")
        f.box:SetPoint("BOTTOMLEFT"); f.box:SetPoint("BOTTOMRIGHT")
        f.box:HookScript("OnEditFocusLost", done) -- clicked away: done with it
        f.box:SetScript("OnKeyUp", function(_, key) if IsControlKeyDown() and key == "C" then C_Timer.After(0.05, done) end end)
        Theme.copyFrame = f
    end
    f.box:SetText(text or "")
    f:Show()
    f.box:SetFocus(); f.box:HighlightText()
end
-- A small "Copy" button.
function Theme.CopyButton(parent, words, width)
    return look:CreateButton(parent, { text = words or "Copy", width = width or 48, height = 20 })
end

-- One set of status words, colors and icons for every tab (Catalog, Vendors, Reputation).
Theme.STATUS_ORDER = { "canNow", "close", "cantYet", "otherSide", "others" }
-- The faction the picked character doesn't belong to (nil for a character without one).
function Theme.OtherSide()
    local me = ns.App and ns.App.Picked and ns.App.Picked()
    return me and (me.faction == "Alliance" and "Horde" or me.faction == "Horde" and "Alliance") or nil
end
Theme.STATUS = {
    collected = { label = "Collected", color = "good", atlas = "common-icon-checkmark" },
    missing = { label = "Uncollected", color = "missing" }, -- a filter only: the four statuses below together
    canNow = { label = "Can Get Now", color = "good" },
    close = { label = "Close", color = "warn" },
    cantYet = { label = "Can't Get Yet", color = "restrict", atlas = "activities-icon-lock" },
    others = { label = "Others", color = "other" },
    -- "Horde Only" for an Alliance character, "Alliance Only" for a Horde one
    otherSide = setmetatable({ color = "neutral" }, { __index = function(_, k)
        local side = (k == "label" or k == "atlas") and Theme.OtherSide()
        if k == "label" then return side and side .. " Only" or "Other Faction Only" end
        return side and Theme.ATLAS[side] or nil
    end }),
}

-- Does something with this status belong under the Status row picked (nil = all)?
function Theme.StatusFits(pick, status)
    return pick == nil or pick == status or (pick == "missing" and status ~= "collected")
end

-- The Status rows after Collected and Uncollected, the same in every tab.
function Theme.StatusRows(side, counts, pick, onClick)
    for _, k in ipairs(Theme.STATUS_ORDER) do
        if k ~= "otherSide" or Theme.OtherSide() then
            side:Row({ text = Theme.STATUS[k].label, count = counts[k], on = pick == k, st = k, onClick = onClick(k) })
        end
    end
end

-- One rule for every count, bar and percent: green when complete, yellow from half, red
-- below. Always next to the numbers.
function Theme.CountColor(ownedN, total)
    return ownedN >= total and "good" or ownedN * 2 >= total and "warn" or "restrict"
end
function Theme.ProgressColor(p) return Theme.CountColor(p or 0, 1) end -- a 0..1 progress
function Theme.CountText(ownedN, total, sep) return Theme.Number(ownedN) .. (sep or " / ") .. Theme.Number(total) end -- "/" in the narrow side menu
-- Adds one decor to a tally { owned, total }; the same decor counts once, however many sell it.
function Theme.Tally(tally, entry)
    if tally[entry] then return end
    tally[entry] = true
    tally.total = (tally.total or 0) + 1
    tally.owned = (tally.owned or 0) + (ns.Browser.Owned(entry.info) > 0 and 1 or 0)
end

-- A status pill: dot or icon + word (+ optional count). Works on any frame with .icon/.text (see Theme.Pill).
function Theme.Pill(parent)
    local p = CreateFrame("Frame", nil, parent)
    p:SetHeight(22)
    p.icon = p:CreateTexture(nil, "OVERLAY"); p.icon:SetSize(13, 13); p.icon:SetPoint("LEFT", 6, 0)
    p.dot = p:CreateTexture(nil, "OVERLAY"); p.dot:SetSize(8, 8); p.dot:SetPoint("LEFT", 8, 0)
    p.dot:SetTexture(MEDIA .. "pill.tga")
    p.text = p:CreateFontString(nil, "OVERLAY", "HousemateTag")
    return p
end
function Theme.SetPill(p, statusKey, count, maxW, override)
    local s = Theme.STATUS[statusKey] or { label = override or "", color = "neutral" }
    Theme.Flat(p, Theme.well, Theme.line)
    local ink = s.color == "neutral" and Theme.text or s.color
    local label = override or s.label
    if count then label = (label ~= "" and label .. " · " or "") .. Theme.Number(count) end
    p.text:SetText(label)
    p.text:SetTextColor(Theme.TextRGB(ink))
    local iw
    if Theme.STATUS_ICON and Theme.STATUS_ICON[statusKey] then
        Theme.SetStatusIcon(p.icon, statusKey); p.dot:Hide(); iw = 17
    elseif s.atlas and Theme.HasAtlas(s.atlas) then
        p.icon:SetTexCoord(0, 1, 0, 1); p.icon:SetAtlas(s.atlas); p.icon:SetVertexColor(1, 1, 1); p.icon:Show(); p.dot:Hide(); iw = 17
    else
        p.icon:Hide(); p.dot:SetVertexColor(Theme.TextRGB(ink)); p.dot:Show(); iw = 14
    end
    p.text:ClearAllPoints(); p.text:SetPoint("LEFT", 6 + iw, 0)
    p.text:SetWidth(0)
    local w = p.text:GetStringWidth() + 14 + iw
    if maxW and w > maxW then w = maxW; p.text:SetWidth(maxW - 14 - iw); p.text:SetWordWrap(false) end
    p:SetWidth(w)
    p:Show()
end

-- "Active" (an Endeavor or event you can visit now): the only solid badge, so it stands out from the outlined statuses beside it.
function Theme.NowBadge(parent)
    local b = CreateFrame("Frame", nil, parent)
    b.text = b:CreateFontString(nil, "OVERLAY", "HousemateTag"); b.text:SetPoint("CENTER", 0, 0)
    b.text:SetText("Active")
    Theme.Flat(b, Theme.nowFill, Theme.nowEdge) -- the edge has the color of the word: the badge stands out on any custom color too
    Theme.OnTheme(function() b.text:SetTextColor(Theme.RGB(Theme.nowText)) end)
    b:SetSize(b.text:GetStringWidth() + 14, 20)
    return b
end

-- A card's other statuses, after c.pill. n: how many decor per status, room: the width for all
-- pills. Where the words don't fit, the icon and the number stay. Returns the last pill.
function Theme.MorePills(c, first, n, room)
    c.more = c.more or {}
    for _, p in ipairs(c.more) do p:Hide() end
    local keys = {}
    for _, k in ipairs(Theme.STATUS_ORDER) do if k ~= first and (n[k] or 0) > 0 then keys[#keys + 1] = k end end
    local last = c.pill
    for pass = 1, 2 do -- with words, else short
        local used = c.pill:GetWidth()
        last = c.pill
        for i, k in ipairs(keys) do
            local p = c.more[i]
            if not p then p = Theme.Pill(c); c.more[i] = p end
            Theme.SetPill(p, k, n[k], nil, pass == 2 and "" or nil)
            p:ClearAllPoints(); p:SetPoint("LEFT", last, "RIGHT", 6, 0)
            used, last = used + 6 + p:GetWidth(), p
        end
        if used <= room then break end
    end
    return last
end

-- A small rounded progress bar.
function Theme.Bar(parent, height)
    local b = CreateFrame("StatusBar", nil, parent)
    b:SetStatusBarTexture("Interface\\Buttons\\WHITE8X8")
    b:SetMinMaxValues(0, 1)
    b:SetHeight(height or 5)
    local bg = b:CreateTexture(nil, "BACKGROUND"); bg:SetAllPoints(); Theme.Solid(bg, "track")
    function b:SetProgress(p, colorKey)
        self:SetValue(math.max(0, math.min(p or 0, 1)))
        self:SetStatusBarColor(Theme.RGB(colorKey or Theme.ProgressColor(p)))
    end
    return b
end

-- Status icons (Housemate's own, white, tinted with the status color).
Theme.STATUS_ICON = {
    collected = MEDIA .. "st_collected", missing = MEDIA .. "st_missing", canNow = MEDIA .. "st_cannow", close = MEDIA .. "st_close",
    cantYet = MEDIA .. "st_cantyet", others = MEDIA .. "st_others",
}
-- plain: the icon sits on the window itself, not on a dark pill or a selected row.
-- onActive: the icon is on a selected row.
function Theme.SetStatusIcon(tex, key, onActive)
    local path, s = Theme.STATUS_ICON[key], Theme.STATUS[key]
    if key == "otherSide" then -- that faction's own crest, in its own colors
        if not (s.atlas and Theme.HasAtlas(s.atlas)) then tex:Hide(); return false end
        tex:SetTexCoord(0, 1, 0, 1); tex:SetAtlas(s.atlas); tex:SetVertexColor(1, 1, 1); tex:Show()
        return true
    end
    if not (path and s) then tex:Hide(); return false end
    tex:SetTexture(path); tex:SetTexCoord(0, 1, 0, 1)
    tex:SetVertexColor(Theme.RGB((onActive and Theme.onActive or Theme.onPanel)[s.color] or s.color)); tex:Show()
    return true
end

-- A small button that puts decor on a list: art = "later" (bookmark) or "heart" (Favorites), filled when it's on it.
-- While you pick several, the corner of a tile is a tick box.
function Theme.Mark(parent, art)
    local b = CreateFrame("Button", nil, parent)
    b:SetSize(24, 24)
    Theme.Flat(b, Theme.well, Theme.line)
    b.tex = b:CreateTexture(nil, "OVERLAY"); b.tex:SetSize(16, 16); b.tex:SetPoint("CENTER")
    function b:Paint()
        if self.picking then
            self.tex:SetTexture(Theme.STATUS_ICON.collected); self.tex:SetShown(self.on)
        else
            self.tex:SetTexture(Theme.MEDIA .. art .. (self.on and "_on" or "_off")); self.tex:Show()
        end
        self.tex:SetVertexColor(Theme.RGB(self.on and Theme.accent or Theme.text))
        self:SetAlpha((self.on or self.over or self.picking) and 1 or 0.45)
    end
    -- the words when the mouse is over it, for what a click does now
    function b:Tip()
        if Theme.PopupOpen() then return end
        GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
        GameTooltip:SetText(self.picking and (self.on and "Deselect" or "Select")
            or art == "heart" and (self.on and "Remove from Favorites" or "Add to Favorites")
            or self.on and "Remove from Saved for Later" or "Save for Later", 1, 1, 1)
        GameTooltip:Show()
    end
    function b:Set(on, picking) self.on, self.picking = on and true or false, picking and true or false; self:Paint() end
    return b
end

-- The heart beside a decor name in the details, the same in every tab.
function Theme.NameHeart(parent)
    local b = Theme.Mark(parent, "heart")
    b:SetSize(22, 22); b.tex:SetSize(14, 14)
    function b:SetDecor(entry) self.id = entry.recordID; self:Set(ns.App.favorites and ns.App.favorites[self.id]); self:Show() end
    b:SetScript("OnEnter", function(self) self.over = true; self:Paint(); self:Tip() end)
    b:SetScript("OnLeave", function(self) self.over = false; self:Paint(); GameTooltip:Hide() end)
    b:SetScript("OnClick", function(self)
        ns.App.ToggleFavorite(self.id)
        if self:IsShown() and self.over then self:Tip() end
    end)
    return b
end

-- Active-filter chips (Catalog, Vendors, Reputation): one chip per pick, × to
-- remove it, then "Clear all". picks = { {text, st|src|prof|atlas|tex|art, off()} }.
function Theme.FilterChips(bar, picks, clearAll, refresh)
    bar.chips = bar.chips or {}
    for _, c in ipairs(bar.chips) do c:Hide() end
    if bar.clear then bar.clear:Hide() end
    local names = {}
    for i, p in ipairs(picks) do names[i] = p.text end
    table.sort(names)
    bar.key = table.concat(names, "|") -- changes when you pick something else
    if #picks == 0 then bar:Hide(); bar:SetHeight(1); return 0 end
    bar:Show()
    local function chip(i)
        local c = bar.chips[i]
        if not c then
            c = look:CreateButton(bar, { height = 24, tooltip = "Remove Filter" })
            c.label:SetFont(STANDARD_TEXT_FONT, 12, "")
            c.label:SetJustifyH("LEFT")
            c.pic = c:CreateTexture(nil, "OVERLAY"); c.pic:SetPoint("LEFT", 8, 0) -- not "mark": LiseUI tints that one like the text
            c.x = c:CreateTexture(nil, "OVERLAY"); c.x:SetSize(10, 10); c.x:SetPoint("RIGHT", -8, 0)
            c.x:SetTexture(lib.media .. "Close")
            Theme.OnTheme(function() c.x:SetVertexColor(Theme.RGB(Theme.buttonText)) end)
            c:SetSpace(24)
            bar.chips[i] = c
        end
        return c
    end
    -- chips flow left to right and wrap to a new line when the row is full
    local maxW = bar:GetWidth()
    if not maxW or maxW < 100 then maxW = 600 end
    local x, y, ROW = 0, 0, 32
    local function place(c)
        if x > 0 and x + c:GetWidth() > maxW then x = 0; y = y + ROW end
        c:ClearAllPoints(); c:SetPoint("TOPLEFT", bar, "TOPLEFT", x, -y)
        x = x + c:GetWidth() + 8
    end
    for i, p in ipairs(picks) do
        local c = chip(i)
        local icon, iw = c.pic, 0
        icon:SetSize(14, 14); icon:SetTexCoord(0, 1, 0, 1); icon:SetVertexColor(1, 1, 1)
        if p.icon then p.atlas, p.tex, p.art = p.icon.atlas, p.icon.tex, p.icon.art end
        if p.st and Theme.SetStatusIcon(icon, p.st) then iw = 19
        elseif (p.src or p.prof) and Theme.SetSourceIcon(icon, p.src, p.prof) then iw = 19
        elseif p.atlas and Theme.HasAtlas(p.atlas) then icon:SetAtlas(p.atlas); icon:SetSize(p.icon and 16 or 14, p.icon and 16 or 14); icon:Show(); iw = p.icon and 20 or 19
        elseif p.art then Theme.SetArt(icon, p.art); icon:SetSize(16, 16); icon:Show(); iw = 20
        elseif p.tex then Theme.SetIcon(icon, p.icon or p); icon:Show(); iw = 19
        elseif p.color then icon:SetColorTexture(Theme.RGB(p.color)); icon:SetSize(8, 8); icon:Show(); iw = 13
        else icon:Hide() end
        c.inset = 9 + iw
        c:SetText(p.text)
        c:SetWidth(math.ceil(c.label:GetUnboundedStringWidth()) + 34 + iw)
        c:Paint() -- moves the label to its new inset
        c:SetScript("OnClick", function() p.off(); refresh() end)
        place(c); c:Show()
    end
    if not bar.clear then
        bar.clear = look:CreateButton(bar, { kind = "text", text = "Clear All", height = 24 })
        bar.clear.label:SetFont(STANDARD_TEXT_FONT, 12, "")
        bar.clear:SetWidth(math.ceil(bar.clear.label:GetUnboundedStringWidth()) + 16)
    end
    bar.clear:SetScript("OnClick", function() clearAll(); refresh() end)
    place(bar.clear); bar.clear:Show()
    local h = y + 26
    bar:SetHeight(h)
    return h
end

-- The filters on the left, the same in every tab: section titles you can fold,
-- and rows with an icon and a count. Begin, add, Finish; the
-- frames are used again on the next redraw.
local Sidebar = {}
function Theme.Sidebar(content)
    return setmetatable({ content = content, rows = {}, heads = {}, lines = {} }, { __index = Sidebar })
end
function Sidebar:Begin()
    self.nRow, self.nHead, self.nLine, self.y = 0, 0, 0, 4
    for _, list in ipairs({ self.rows, self.heads, self.lines }) do for _, r in ipairs(list) do r:Hide() end end
end
function Sidebar:Finish() self.content:SetHeight(self.y + 10) end
function Sidebar:Gap(h) self.y = self.y + (h or 10) end
function Sidebar:Place(r, height)
    r:ClearAllPoints()
    r:SetPoint("TOPLEFT", self.content, "TOPLEFT", 0, -self.y); r:SetPoint("RIGHT", self.content, "RIGHT")
    r:SetHeight(height); r:Show()
    self.y = self.y + height
    return r
end
function Sidebar:Line()
    self.nLine = self.nLine + 1
    local t = self.lines[self.nLine]
    if not t then t = Theme.Divider(self.content); self.lines[self.nLine] = t end
    t:ClearAllPoints()
    t:SetPoint("TOPLEFT", self.content, "TOPLEFT", 0, -(self.y + 4)); t:SetPoint("RIGHT", self.content, "RIGHT")
    t:Show()
    self.y = self.y + 8
end
-- fold: what a click does. Leave it out for a section that is always open.
function Sidebar:Header(text, folded, fold)
    self.y = self.y + 6
    self.nHead = self.nHead + 1
    local r = self.heads[self.nHead]
    if not r then
        r = CreateFrame("Button", nil, self.content)
        r.label = r:CreateFontString(nil, "OVERLAY", "HousemateBold"); r.label:SetPoint("LEFT", 6, 0)
        r.sign = r:CreateFontString(nil, "OVERLAY", "HousemateBold"); r.sign:SetPoint("RIGHT", -8, 0)
        Theme.TextColor(r.label, "label"); Theme.TextColor(r.sign, "label")
        r.line = Theme.Divider(r); r.line:SetPoint("BOTTOMLEFT", 0, 1); r.line:SetPoint("BOTTOMRIGHT", 0, 1)
        local function paint(hex) r.label:SetTextColor(Theme.RGB(hex)); r.sign:SetTextColor(Theme.RGB(hex)) end
        r:SetScript("OnEnter", function() if r.fold then paint(Theme.text) end end)
        r:SetScript("OnLeave", function() paint(Theme.label) end)
        r:SetScript("OnClick", function() if r.fold then r.fold() end end)
        self.heads[self.nHead] = r
    end
    r.fold = fold
    r.label:SetText(text)
    r.sign:SetText(fold and (folded and "+" or "–") or "")
    return self:Place(r, 28)
end
-- o: text, count (or fold: "+" or "–", or owned and total), on, indent, onClick, sub (a second, quiet line), now (the Active badge before it),
-- dim (you have none), tip / tipBody, and one icon: st (a status), atlas, tex (an
-- icon file), art (our own picture), icon (from TagIcon or EventIcon), or src / prof (a source or profession).
function Sidebar:Row(o)
    self.nRow = self.nRow + 1
    local r = self.rows[self.nRow]
    if not r then
        r = look:CreateRow(self.content, {})
        r.label:SetFont(STANDARD_TEXT_FONT, 13, ""); r.count:SetFont(STANDARD_TEXT_FONT, 12, "")
        r.label:SetJustifyH("LEFT")
        r.label:SetPoint("RIGHT", r.count, "LEFT", -6, 0)
        r.mark = r:CreateTexture(nil, "OVERLAY")
        r.sub = r:CreateFontString(nil, "OVERLAY", "HousemateMuted"); r.sub:SetPoint("BOTTOMLEFT", 9, 5)
        r.now = Theme.NowBadge(r); r.now:EnableMouse(false); r.now:SetHeight(17)
        local paint = r.Paint
        function r:Paint() -- LiseUI puts the label at the left edge: move it past our icon
            paint(self)
            local y = (self.textY or 0) + (self.pressed and -1 or 0)
            self.label:SetPoint("LEFT", self.textX or 9, y)
            self.count:SetPoint("RIGHT", -8, y)
            if self.stop and not self.active then self.count:SetTextColor(Theme.TextRGB(self.stop)) end
            if self.dim and not self.active then self.label:SetTextColor(Theme.RGB(Theme.muted)) end
            self.sub:SetTextColor(Theme.RGB(self.active and Theme.activeText or Theme.muted))
        end
        self.rows[self.nRow] = r
    end
    local x, y, mark, w = 9 + (o.indent or 0), o.now and 10 or o.sub and 7 or 0, r.mark, 0
    mark:SetTexCoord(0, 1, 0, 1); mark:SetVertexColor(1, 1, 1)
    if o.icon then o.atlas, o.tex, o.art = o.icon.atlas, o.icon.tex, o.icon.art end
    if o.st and Theme.SetStatusIcon(mark, o.st, o.on) then w = 15
    elseif (o.src or o.prof) and Theme.SetSourceIcon(mark, o.src, o.prof) then w = 16
    elseif o.atlas and Theme.HasAtlas(o.atlas) then mark:SetAtlas(o.atlas); w = o.icon and 18 or 15
    elseif o.art then Theme.SetArt(mark, o.art); w = o.art == Theme.BOTH and 15 or 18
    elseif o.tex then Theme.SetIcon(mark, o.icon or o); w = 18 end
    mark:SetShown(w > 0)
    if w > 0 then mark:SetSize(w, w); mark:ClearAllPoints(); mark:SetPoint("LEFT", x, y); x = x + w + 6 end
    mark:SetAlpha(o.dim and 0.5 or 1)
    r.textX, r.textY, r.dim = x, y, o.dim
    r.label:SetText(o.text)
    if o.total == 0 then o.owned, o.total, o.count = nil, nil, 0 end -- nothing matches: a plain 0, not a green one
    r.stop = o.total and Theme.CountColor(o.owned, o.total)
    r:SetCount(o.fold or o.total and Theme.CountText(o.owned, o.total, "/") or o.count and Theme.Number(o.count) or "")
    r:SetTooltip(o.tip, o.tipBody)
    r.now:SetShown(o.now == true); r.now:SetPoint("BOTTOMLEFT", x, 4)
    r.sub:SetText(o.sub or ""); r.sub:SetPoint("BOTTOMLEFT", x + (o.now and r.now:GetWidth() + 7 or 0), o.now and 6 or 5)
    r:SetScript("OnClick", o.onClick)
    -- a long name goes on two lines instead of ending in "..."
    local wrap = r.label:GetUnboundedStringWidth() > self.content:GetWidth() - x - r.count:GetStringWidth() - 14
    if wrap and o.sub then r.textY = o.now and 11 or 9 end
    r:SetActive(o.on) -- also paints
    r.label:SetWordWrap(wrap)
    return self:Place(r, o.now and (wrap and 62 or 48) or o.sub and (wrap and 56 or 42) or wrap and 40 or 27)
end

-- Expansions: Blizzard's order (expansion level), a color each, and the
-- official logo from the game (GetExpansionDisplayInfo) where it has one.
Theme.EXP = {
    ["Classic"] = { 0, "E8C36A" }, ["Burning Crusade"] = { 1, "4CB04C" }, ["Wrath of the Lich King"] = { 2, "8CCFF5" },
    ["Cataclysm"] = { 3, "F0703C" }, ["Mists of Pandaria"] = { 4, "2FC4A8" }, ["Warlords of Draenor"] = { 5, "B8884E" },
    ["Legion"] = { 6, "B7F04A" }, ["Battle for Azeroth"] = { 7, "3D7FD6" }, ["Shadowlands"] = { 8, "C7CCD6" },
    ["Dragonflight"] = { 9, "E25A4A" }, ["The War Within"] = { 10, "D89A3A" }, ["Midnight"] = { 11, "A88BFF" },
    ["World Events"] = { 98, "F08CC8" }, ["Other"] = { 99, "8B93A0" },
}
local function expKey(name)
    if not name then return nil end
    if Theme.EXP[name] then return name end
    local n = name:gsub("^The ", "")
    if Theme.EXP[n] then return n end
    for k in pairs(Theme.EXP) do if k:gsub("^The ", ""):lower() == n:lower() then return k end end
    return nil
end
Theme.ExpKey = expKey
function Theme.ExpColor(name) local k = expKey(name); return k and Theme.EXP[k][2] or "8B93A0" end
-- Rows and chips are reused: show our picture whole, whatever crop the icon before it left behind.
function Theme.SetArt(tex, path)
    tex:SetTexture(nil); tex:SetTexture(path)
    tex:SetTexCoord(0, 1, 0, 1); tex:SetVertexColor(1, 1, 1)
end
Theme.EXP_ALL = Theme.MEDIA .. "exp_all"
-- Neutral, or for both factions: half Alliance blue, half Horde red.
Theme.BOTH = Theme.MEDIA .. "side_both"
function Theme.ExpOrder(name) local k = expKey(name); return k and Theme.EXP[k][1] or 99 end
-- Housemate's own icon per expansion (Media/exp_*.tga) for lists and chips, where the official logos are too small to read.
local EXP_ART = { ["Classic"] = "classic", ["Burning Crusade"] = "bc", ["Wrath of the Lich King"] = "wrath", ["Cataclysm"] = "cata",
    ["Mists of Pandaria"] = "mop", ["Warlords of Draenor"] = "wod", ["Legion"] = "legion", ["Battle for Azeroth"] = "bfa",
    ["Shadowlands"] = "sl", ["Dragonflight"] = "df", ["The War Within"] = "tww", ["Midnight"] = "midnight", ["World Events"] = "events" }
function Theme.ExpArt(name)
    local k = expKey(name)
    return k and EXP_ART[k] and (Theme.MEDIA .. "exp_" .. EXP_ART[k]) or nil
end
-- An icon per filter option, by Blizzard's tag ID (DataTagInfo): the game's own icons, race
-- pictures for the cultures, and our own boxes for the sizes.
local function race(name) return { atlas = "raceicon128-" .. name } end
local TAG_ICON = {
    -- Size
    [65] = { art = Theme.MEDIA .. "size_tiny" }, [66] = { art = Theme.MEDIA .. "size_small" }, [67] = { art = Theme.MEDIA .. "size_medium" },
    [68] = { art = Theme.MEDIA .. "size_large" }, [69] = { art = Theme.MEDIA .. "size_huge" },
    -- Theme: Rugged, Folk, Opulent, Holiday/Event
    [70] = { tex = 135436 }, [71] = { tex = 132889 }, [72] = { tex = 1670849 }, [73] = { tex = 237358 },
    -- Culture
    [74] = race("dwarf-male"), [79] = race("human-male"), [83] = race("nightelf-female"), [88] = race("tauren-male"), [89] = race("draenei-male"),
    [90] = race("orc-male"), [91] = race("goblin-male"), [92] = race("vulpera-male"), [93] = race("troll-male"), [96] = race("undead-male"),
    [97] = race("gnome-male"), [98] = race("pandaren-male"), [484] = race("dracthyr-male"),
    [452] = { atlas = "raceicon128-haranir-male", tex = 7431081 },
    -- Style: Bold, Casual, Cozy, Cute, Elegant, Fae, Fel, Lavish, Light, Mechanical, Nature, Pirate
    [141] = { tex = 132333 }, [142] = { tex = 132790 }, [143] = { tex = 135805 }, [144] = { tex = 254857 }, [145] = { tex = 133343 }, [146] = { tex = 3257750 },
    [147] = { tex = 135794 }, [148] = { tex = 133785 }, [149] = { tex = 135920 }, [150] = { tex = 134063 }, [151] = { tex = 614747 }, [152] = { tex = 2055035 },
    -- Romantic, Simple, Spooky, Void, Vrykul, Whimsical, Alliance, Horde, Spring, Summer, Autumn, Winter, Magical
    [153] = { tex = 135453 }, [154] = { tex = 133748 }, [155] = { tex = 236548 }, [156] = { tex = 1386548 }, [157] = { tex = 516667 }, [158] = { tex = 647628 },
    [159] = { atlas = Theme.ATLAS.Alliance }, [160] = { atlas = Theme.ATLAS.Horde }, [161] = { tex = 133939 }, [162] = { tex = 134909 },
    [163] = { tex = 3636843 }, [164] = { tex = 132387 }, [458] = { tex = 135464 },
}
function Theme.TagIcon(tagID) return TAG_ICON[tagID] end
-- An icon per event; Timewalking has the icon of its expansion.
local EVENT_ICON = { ["Brewfest"] = 133201, ["Children's Week"] = 134505, ["Darkmoon Faire"] = 134481, ["Day of the Dead"] = 6331634,
    ["Feast of Winter Veil"] = 133202, ["Hallow's End"] = 134015, ["Love is in the Air"] = 236709, ["Lunar Festival"] = 236704,
    ["Midsummer Fire Festival"] = 135265, ["Noblegarden"] = 236570, ["Pilgrim's Bounty"] = 236708, ["Pirates' Day"] = 2055035 }
local TIMEWALKING = { Outland = "Burning Crusade", Northrend = "Wrath of the Lich King", Pandaria = "Mists of Pandaria", Draenor = "Warlords of Draenor" }
function Theme.EventIcon(label)
    if EVENT_ICON[label] then return { tex = EVENT_ICON[label] } end
    local tw = label:match("^(.-) Timewalking")
    return { art = tw and Theme.ExpArt(TIMEWALKING[tw] or tw) or (Theme.MEDIA .. "exp_events") }
end
-- Blizzard's own picture of each Endeavor, by ID. crop: the part that shows (left, right, top,
-- bottom); two are only in the game as wide paintings. Candle Culture and Vacation Season have no
-- picture of their own: the kobold candle and a tortollan.
local ENDEAVOR_ICON = { [12] = { tex = 5948076 }, [13] = { tex = 7301740 }, [15] = { tex = 7301737 }, [16] = { tex = 7301738 },
    [17] = { tex = 7301741 }, [18] = { tex = 7413585 }, [19] = { tex = 7413586 },
    [20] = { tex = 7868999, crop = { 0.5, 1, 0, 1 } }, [22] = { tex = 7926497, crop = { 0.453, 0.953, 0, 1 } }, [24] = { tex = 2065631 } }
function Theme.EndeavorIcon(id) return ENDEAVOR_ICON[id] or { art = Theme.MEDIA .. "exp_events" } end
local PLAIN = { 0.07, 0.93, 0.07, 0.93 } -- a square game icon without its border
function Theme.SetIcon(tex, icon)
    if icon.art then Theme.SetArt(tex, icon.art) else tex:SetTexture(icon.tex); tex:SetTexCoord(unpack(icon.crop or PLAIN)); tex:SetVertexColor(1, 1, 1) end
end
function Theme.ExpLogo(name)
    local k = expKey(name)
    local lvl = k and Theme.EXP[k][1]
    if not lvl or lvl > 50 or not GetExpansionDisplayInfo then return nil end
    local ok, info = pcall(GetExpansionDisplayInfo, lvl)
    return ok and info and info.logo or nil
end

-- Problem reports. An addon can't open a browser, copy for you or send anything, so
-- this builds one link that carries the answers: copy it, paste it in a browser, and
-- the GitHub form opens filled in. The question names and choices match the form
-- (.github/ISSUE_TEMPLATE in the repo).
Theme.ISSUES = "https://github.com/lisestrasza-wow/housemate-addon/issues/new"
local FORMS = {
    item = { title = "Report a Problem", file = "1-wrong-answer.yml", lead = "[Wrong answer] ", report = "report", answer = "right",
        ask = "What's wrong?", ask2 = "What's right? Tell us what you saw in game, and where.",
        hint = "Example: the vendor needs the achievement Lorewalking: Titans first",
        choices = { "It says I can get it, but I can't", "It says I can't get it, but I can",
            "Missing or wrong requirement (achievement, quest, reputation, endeavor)", "Wrong vendor, location or faction",
            "Wrong price", "Directions are wrong or incomplete", "Something else" } },
    bug = { title = "Report an Error", file = "2-bug.yml", lead = "[Bug] ", report = "errors", answer = "doing",
        ask2 = "What were you doing? Which tab, what you clicked, and what happened.",
        hint = "Example: in Vendors, I clicked View in Catalog and the window closed" },
}

local function enc(s) return (tostring(s or ""):gsub("([^%w%-_%.~])", function(c) return string.format("%%%02X", c:byte()) end)) end

-- Browsers and GitHub cut very long addresses, so a long report is shortened in the link.
local MAX_LINK = 6000
function Theme.ReportLink(kind, report, choice, answer, name)
    local F = FORMS[kind]
    local url = Theme.ISSUES .. "?template=" .. F.file .. "&title=" .. enc(F.lead .. (name or ""))
    if choice then url = url .. "&kind=" .. enc(choice) end
    if answer and answer ~= "" then url = url .. "&" .. F.answer .. "=" .. enc(answer) end
    local room, body, cut = MAX_LINK - #url - 40, {}, false
    for line in (report .. "\n"):gmatch("(.-)\n") do
        local e = enc(line) .. "%0A"
        if #e > room then cut = true; break end
        body[#body + 1], room = e, room - #e
    end
    return url .. "&" .. F.report .. "=" .. table.concat(body) .. (cut and enc("(shortened)") or "")
end

function Theme.Report(kind, report, name)
    onlyPopup("reportFrame")
    local f = Theme.reportFrame
    if not f then
        f = look:CreateWindow({ name = "HousemateReport", title = "Report a Problem", icon = MEDIA .. "housemate_64",
            width = 640, height = 600, strata = "DIALOG", escape = true })
        f.title = f.header.title
        f.title:SetJustifyH("LEFT"); f.title:SetPoint("RIGHT", f.close, "LEFT", -8, 0) -- a long decor name ends in "..."
        local function head() local h = f:CreateFontString(nil, "OVERLAY", "HousemateBold"); h:SetJustifyH("LEFT"); return h end
        local function input()
            local e = look:CreateField(f, { height = 30, onEscape = function() f:Hide() end })
            e:SetFont(STANDARD_TEXT_FONT, 13, "")
            return e
        end
        f.ask = head()
        f.choice = {}
        for i = 1, 7 do
            local b = look:CreateRow(f, { width = 608, height = 24, onClick = function() f.picked = i; f:Update() end })
            b.label:SetFont(STANDARD_TEXT_FONT, 13, "")
            -- an empty box in front, filled when picked: it shows these are choices
            local mark = CreateFrame("Frame", nil, b); mark:SetSize(14, 14); mark:SetPoint("LEFT", 9, 0)
            Theme.Flat(mark, Theme.tile, Theme.line)
            b.on = mark:CreateTexture(nil, "OVERLAY"); b.on:SetSize(6, 6); b.on:SetPoint("CENTER"); Theme.Solid(b.on, "activeLine")
            local paint = b.Paint
            function b:Paint() paint(self); self.label:SetPoint("LEFT", 31, self.pressed and -1 or 0) end
            b:Paint()
            f.choice[i] = b
        end
        f.ask2 = head()
        f.answer = input(); f.answer:SetMaxLetters(400)
        f.hint = look:CreateText(f.answer, 12, "text2"); f.hint:SetPoint("LEFT", 9, 0)
        f.answer:HookScript("OnTextChanged", function() f:Update() end)
        f.answer:HookScript("OnEditFocusGained", function(b) b:HighlightText(0, 0) end) -- typing adds to what you wrote
        f.linkHead = head()
        f.url = input() -- selects itself when you click it
        f.url:HookScript("OnMouseUp", function(b) b:HighlightText() end)
        f.url:HookScript("OnTextChanged", function(b, user) if user then b:SetText(f.link or ""); b:HighlightText() end end)
        f.pick = Theme.Button(f, "Select Link", 120, true)
        f.pick:SetScript("OnClick", function() f.url:SetFocus(); f.url:HighlightText(); f.tip:SetText("Now press Ctrl+C") end)
        f.tip = f:CreateFontString(nil, "OVERLAY", "HousemateMuted")
        local function copied(_, key)
            if key == "C" and IsControlKeyDown() then f.tip:SetText("Copied. Paste it in your browser's address bar (Ctrl+V).") end
        end
        f.url:SetScript("OnKeyUp", copied)
        f.after = f:CreateFontString(nil, "OVERLAY", "HousemateMuted"); f.after:SetJustifyH("LEFT"); f.after:SetWidth(600)
        f.after:SetText("The form opens in your browser with this filled in. Check it, add a screenshot if you have one, then submit. You need a free GitHub account.")
        f.sub = f:CreateFontString(nil, "OVERLAY", "HousemateMuted"); f.sub:SetJustifyH("LEFT"); f.sub:SetWidth(600)
        f.sub:SetText("This is what gets sent, with no character names. If the form opens empty, click the text below, press Ctrl+A then Ctrl+C, and paste it there.")
        local sf = CreateFrame("ScrollFrame", nil, f, "ScrollFrameTemplate")
        f.scroll = sf
        f.box = CreateFrame("EditBox", nil, sf)
        f.box:SetMultiLine(true); f.box:SetAutoFocus(false); f.box:SetFontObject("HousemateSmall"); f.box:SetWidth(580)
        f.box:SetScript("OnEscapePressed", function() f:Hide() end)
        sf:SetScrollChild(f.box)
        function f:Update()
            local F = FORMS[self.kind]
            for i, b in ipairs(self.choice) do
                b:SetActive(self.picked == i); b.on:SetShown(self.picked == i)
            end
            local said = strtrim(self.answer:GetText() or "")
            self.hint:SetShown((self.answer:GetText() or "") == "")
            local choice = F.choices and self.picked and F.choices[self.picked]
            local full = self.report
            if choice then full = "What's wrong: " .. choice .. "\n" .. full end
            self.link = Theme.ReportLink(self.kind, full, choice, said, self.itemName)
            self.url:SetText(self.link); self.url:SetCursorPosition(0)
            if said ~= "" then full = (self.kind == "item" and "What's right: " or "What I was doing: ") .. said .. "\n" .. full end
            self.box:SetText(full)
            self.tip:SetText("")
        end
        Theme.reportFrame = f
    end
    local F = FORMS[kind]
    -- the same report again (you closed it to copy something): keep what was typed
    local same = f.kind == kind and f.itemName == name
    local typed, picked = same and f.answer:GetText() or "", same and f.picked or nil
    f.kind, f.report, f.itemName, f.picked = kind, report or "", name, picked
    f.title:SetText(F.title .. (name and (": " .. name) or ""))
    -- lay the steps out from the top; the bug form has no list of choices
    local y, step = 52, 0
    local function put(r, h, x) r:ClearAllPoints(); r:SetPoint("TOPLEFT", f, "TOPLEFT", x or 16, -y); y = y + h end
    local function numbered(fs, s) step = step + 1; fs:SetText(step .. ". " .. s) end
    f.ask:SetShown(F.choices ~= nil)
    if F.choices then numbered(f.ask, F.ask); put(f.ask, 22) end
    for i, b in ipairs(f.choice) do
        local c = F.choices and F.choices[i]
        b:SetShown(c ~= nil)
        if c then b.label:SetText(c); put(b, 25) end
    end
    if F.choices then y = y + 8 end
    numbered(f.ask2, F.ask2); put(f.ask2, 22)
    f.answer:SetWidth(608); put(f.answer, 42)
    f.hint:SetText(F.hint)
    numbered(f.linkHead, "Copy this link and paste it in your browser"); put(f.linkHead, 22)
    f.url:SetWidth(480)
    f.pick:ClearAllPoints(); f.pick:SetPoint("TOPLEFT", f, "TOPLEFT", 504, -y)
    put(f.url, 36)
    put(f.tip, 20)
    put(f.after, math.max(20, f.after:GetStringHeight() + 10))
    put(f.sub, math.max(20, f.sub:GetStringHeight() + 8))
    f.scroll:ClearAllPoints(); f.scroll:SetPoint("TOPLEFT", f, "TOPLEFT", 16, -y); f.scroll:SetPoint("BOTTOMRIGHT", f, "BOTTOMRIGHT", -30, 14)
    f.answer:SetText(typed)
    f:Show(); f:Raise(); f:Update()
    f.answer:SetFocus()
end
