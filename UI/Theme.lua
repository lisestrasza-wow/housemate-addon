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

-- Status colors, for text and icons on their own dark pill.
Theme.palettes = {
    default = { good = "6FDCA2", warn = "F0C46A", info = "8FC1F5", restrict = "F08A8A", other = "6CB8F0" },
    redgreen = { good = "8FDBDD", warn = "F4C584", info = "A9C5FA", restrict = "F2CEFF" },
    blueyellow = { good = "80DFA3", warn = "EFA3A3", info = "F2CEFF", restrict = "FFCF9A" },
    contrast = { good = "FFFFFF", warn = "FFFFFF", info = "FFFFFF", restrict = "FFFFFF" },
}
Theme.palette = Theme.palettes.default
Theme.onPanel = {} -- the same colors, darkened when the player picks a light background

-- These tables keep their identity and only their numbers change, so a frame that
-- was painted with one can be painted again after a change of theme.
for _, name in ipairs({ "panel", "card", "tile", "raised", "line", "control", "hover", "accentRGB", "rich",
    "active", "activeLine", "soft", "hoverFill", "track", "metal" }) do Theme[name] = {} end

local function hexOf(c)
    return string.format("%02X%02X%02X", math.floor(c[1] * 255 + 0.5), math.floor(c[2] * 255 + 0.5), math.floor(c[3] * 255 + 0.5))
end
local function put(name, c, alpha)
    local t = Theme[name]
    t[1], t[2], t[3], t[4] = c[1], c[2], c[3], alpha or 1
end
local function readColors()
    local c = look.color
    put("panel", c.panel, look.look.opacity)                    -- details panels
    put("card", c.panel)                                        -- vendor and faction cards, pop-ups
    put("tile", Mix(c.window, { 0, 0, 0 }, 0.5))                -- behind decor pictures, never behind text
    put("raised", c.control)                                    -- buttons and chips
    put("line", Mix(c.panel, c.outline, 0.6))                   -- quiet borders
    put("control", c.outline)                                   -- border of a button
    put("hover", c.outlineHover)                                -- border under the mouse; the accent border means "selected"
    put("accentRGB", c.accent)
    put("rich", c.rich)                                         -- main button fill
    put("active", c.active)                                     -- a selected row
    put("activeLine", c.activeLine)
    put("soft", Mix(c.panel, c.active, 0.35))                   -- a selected row that shows quality colors
    put("hoverFill", c.controlHover)
    put("track", c.controlPressed)                              -- the empty part of a progress bar
    put("metal", c.metal, look.style.divider)                   -- dividers
    Theme.text, Theme.muted = hexOf(c.panelText), hexOf(c.panelText2)
    Theme.label = hexOf(c.heading)                              -- section labels
    Theme.accent, Theme.LINK = hexOf(c.link), hexOf(c.link)     -- progress and links
    Theme.buttonText, Theme.activeText = hexOf(c.controlText), hexOf(c.activeText)
    for kind, hex in pairs(Theme.palette) do
        local color = lib.Hex(hex)
        while lib.Contrast(color, c.panel) < 4.5 and color[1] + color[2] + color[3] > 0.3 do color = Mix(color, { 0, 0, 0 }, 0.08) end
        Theme.onPanel[kind] = hexOf(color)
    end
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
font("HousemateSmall", 12.5, "text")
font("HousemateTag", 12, "text")
font("HousemateLabel", 11.5, "muted")
font("HousemateMuted", 12, "muted")

function Theme.RGB(hex)
    hex = Theme.palette[hex] or hex
    return tonumber(hex:sub(1, 2), 16) / 255, tonumber(hex:sub(3, 4), 16) / 255, tonumber(hex:sub(5, 6), 16) / 255
end

-- The same for text on a panel instead of on a pill.
function Theme.TextRGB(hex) return Theme.RGB(Theme.onPanel[hex] or hex) end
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
-- Tag colours per source (text colour; the tag fill is a dark version of it).
Theme.TAG = {
    vendor = "D9C08A", quest = "F2D45C", achievement = "E39A57", profession = "4FC7B5", drop = "E36A6A",
    treasure = "C9A15A", promotion = "F08CC8", shop = "6CB8F0", event = "B9AEF5", gameMode = "9FB4C8",
    activity = "9FB4C8", item = "9FB4C8",
}
function Theme.TagFill(hex)
    local r, g, b = Theme.RGB(hex)
    return { r * 0.22, g * 0.22, b * 0.22, 1 }, { r * 0.45, g * 0.45, b * 0.45, 1 }
end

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
function Theme.ProfessionIcon(name)
    local id = PROF_SPELL[name]
    if not id then return nil end
    local ok, tex = pcall(function() return C_Spell and C_Spell.GetSpellTexture and C_Spell.GetSpellTexture(id) end)
    return ok and tex or nil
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
-- A decor name's color: the game's quality color, or plain text for common.
function Theme.QualityHex(quality)
    local q = quality and quality ~= 1 and ITEM_QUALITY_COLORS and ITEM_QUALITY_COLORS[quality]
    return q and q.hex or ("|cff" .. Theme.text)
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
    Theme.ICON.warn = Theme.Color("warn", "!")                     -- text: no confirmed Blizzard icon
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
Theme.CHECK_ALTS = "Character-Specific Rep — Check Alts"
-- Decor a vendor sells only after you got it once: the short word, and the line.
Theme.AFTER = { treasure = "Treasure", promotion = "Promotion", epic = "Epic Edition" }
function Theme.AfterText(r)
    if r.after == "treasure" then return "Find this treasure first: " .. (r.text or "") end
    if r.after == "epic" then return "Sold only to owners of the Midnight Epic Edition" end
    return "Sold only after you got it from its promotion or bundle"
end

-- Rounded panel: our own sliced textures (Media/*.tga), tinted in code, so the
-- corners stay crisp at any size. Keeps SetBackdropColor / SetBackdropBorderColor
-- so the rest of the code can recolour it.
local MEDIA = "Interface\\AddOns\\" .. (select(1, ...) or "Housemate") .. "\\Media\\"
Theme.MEDIA = MEDIA
local function sliced(tex, file, margin)
    tex:SetTexture(MEDIA .. file)
    if tex.SetTextureSliceMargins then
        tex:SetTextureSliceMargins(margin, margin, margin, margin)
        if tex.SetTextureSliceMode and Enum.UITextureSliceMode then tex:SetTextureSliceMode(Enum.UITextureSliceMode.Stretched) end
    end
end
local function setFill(self, r, g, b, a) if self.hmFill then self.hmFill:SetVertexColor(r, g, b, a or 1) end end
local function setRing(self, r, g, b, a) if self.hmRing then self.hmRing:SetVertexColor(r, g, b, a or 1) end end
local function paintFlat(frame)
    local f, r = frame.hmFillColor, frame.hmRingColor
    setFill(frame, f[1], f[2], f[3], f[4]); setRing(frame, r[1], r[2], r[3], r[4])
end
-- Give the border another color, such as the accent for "selected".
function Theme.Ring(frame, color)
    frame.hmRingColor = color
    setRing(frame, color[1], color[2], color[3], color[4])
end
function Theme.Flat(frame, fill, border, radius)
    radius = radius or 8
    local new = not frame.hmFill
    if not frame.hmFill then
        frame.hmFill = frame:CreateTexture(nil, "BACKGROUND", nil, -7)
        frame.hmFill:SetAllPoints()
        frame.hmRing = frame:CreateTexture(nil, "BORDER", nil, 7)
        frame.hmRing:SetAllPoints()
        frame.SetBackdropColor = setFill
        frame.SetBackdropBorderColor = setRing
    end
    local f, r = (radius >= 12 and "fill12") or (radius <= 4 and "fill4") or "fill8", (radius >= 12 and "ring12") or (radius <= 4 and "ring4") or "ring8"
    local m = (radius >= 12 and 14) or (radius <= 4 and 6) or 10
    sliced(frame.hmFill, f .. ".tga", m)
    sliced(frame.hmRing, r .. ".tga", m)
    frame.hmFillColor, frame.hmRingColor = fill or Theme.panel, border or Theme.line
    if new then Theme.OnTheme(function() paintFlat(frame) end) else paintFlat(frame) end
end
function Theme.Panel(frame) Theme.Flat(frame, Theme.panel, Theme.line) end

-- Flat button: text, hover highlight, optional "primary" (accent) style.
function Theme.Button(parent, text, width, primary)
    local b = CreateFrame("Button", nil, parent)
    b:SetSize(width or 100, 30)
    Theme.Flat(b, primary and Theme.rich or Theme.raised, primary and Theme.accentRGB or Theme.control)
    b.text = b:CreateFontString(nil, "OVERLAY", primary and "HousemateBold" or "HousemateBody")
    b.text:SetPoint("CENTER")
    b.text:SetText(text or "")
    if primary then b.text:SetTextColor(unpack(lib.palette.text)) else Theme.TextColor(b.text, "buttonText") end
    b:SetScript("OnEnter", function(self) Theme.Ring(self, Theme.hover) end)
    b:SetScript("OnLeave", function(self) Theme.Ring(self, self.primary and Theme.accentRGB or Theme.control) end)
    b.primary = primary
    function b:SetLabel(t) self.text:SetText(t) end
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
        f = CreateFrame("Frame", "HousemateCopy", UIParent)
        Theme.Flat(f, Theme.card, Theme.accentRGB)
        f:SetSize(420, 74); f:SetPoint("CENTER", 0, 120); f:SetFrameStrata("DIALOG"); f:EnableMouse(true)
        f.label = f:CreateFontString(nil, "OVERLAY", "HousemateLabel"); f.label:SetPoint("TOPLEFT", 12, -10)
        f.label:SetText("PRESS CTRL+C TO COPY")
        f.box = CreateFrame("EditBox", nil, f, "InputBoxTemplate")
        f.box:SetPoint("BOTTOMLEFT", 18, 14); f.box:SetPoint("BOTTOMRIGHT", -14, 14); f.box:SetHeight(24)
        f.box:SetAutoFocus(true)
        f.box:SetScript("OnEscapePressed", function() f:Hide() end)
        f.box:SetScript("OnEnterPressed", function() f:Hide() end)
        f.box:SetScript("OnEditFocusLost", function() f:Hide() end) -- clicked away: done with it
        f.box:SetScript("OnKeyUp", function(_, key) if IsControlKeyDown() and key == "C" then C_Timer.After(0.05, function() f:Hide() end) end end)
        Theme.copyFrame = f
    end
    f.box:SetText(text or "")
    f:Show()
    f.box:SetFocus(); f.box:HighlightText()
end
-- A small "Copy" button.
function Theme.CopyButton(parent)
    local b = CreateFrame("Button", nil, parent)
    b:SetSize(44, 20)
    Theme.Flat(b, Theme.raised, Theme.line, 4)
    b.text = b:CreateFontString(nil, "OVERLAY", "HousemateMuted"); b.text:SetPoint("CENTER"); b.text:SetText("Copy")
    Theme.TextColor(b.text, "buttonText")
    b:SetScript("OnEnter", function(self) Theme.Ring(self, Theme.hover) end)
    b:SetScript("OnLeave", function(self) Theme.Ring(self, Theme.line) end)
    return b
end

-- One set of status words, colors and icons for every tab (Catalog, Vendors, Reputation).
Theme.STATUS_ORDER = { "canNow", "close", "cantYet", "others" }
Theme.STATUS = {
    collected = { label = "Collected", color = "good", atlas = "common-icon-checkmark" },
    canNow = { label = "Can get now", color = "good" },
    close = { label = "Close", color = "warn" },
    cantYet = { label = "Can't get yet", color = "restrict", atlas = "activities-icon-lock" },
    others = { label = "Others", color = "other" },
}
Theme.STATUS_FILL = { good = { 0.09, 0.21, 0.15 }, warn = { 0.23, 0.18, 0.09 }, restrict = { 0.23, 0.11, 0.11 }, other = { 0.086, 0.165, 0.239 }, neutral = { 0.13, 0.15, 0.18 } }

-- Color for a 0..1 progress: the accent while it fills, green when done. Red and
-- yellow stay for status words only ("Can't get yet", "Close").
function Theme.ProgressColor(p)
    return p and p >= 1 and "good" or Theme.accent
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
    local col = Theme.STATUS_FILL[s.color] or Theme.STATUS_FILL.neutral
    Theme.Flat(p, { col[1], col[2], col[3], 1 }, { col[1] + 0.08, col[2] + 0.08, col[3] + 0.08, 1 }, 4)
    local label = override or s.label
    if count then label = label .. " · " .. Theme.Number(count) end
    p.text:SetText(label)
    p.text:SetTextColor(Theme.RGB(s.color == "neutral" and "C9CED6" or s.color))
    local iw
    if Theme.STATUS_ICON and Theme.STATUS_ICON[statusKey] then
        Theme.SetStatusIcon(p.icon, statusKey); p.dot:Hide(); iw = 17
    elseif s.atlas and Theme.HasAtlas(s.atlas) then
        p.icon:SetAtlas(s.atlas); p.icon:Show(); p.dot:Hide(); iw = 17
    else
        p.icon:Hide(); p.dot:SetVertexColor(Theme.RGB(s.color == "neutral" and "C9CED6" or s.color)); p.dot:Show(); iw = 14
    end
    p.text:ClearAllPoints(); p.text:SetPoint("LEFT", 6 + iw, 0)
    p.text:SetWidth(0)
    local w = p.text:GetStringWidth() + 14 + iw
    if maxW and w > maxW then w = maxW; p.text:SetWidth(maxW - 14 - iw); p.text:SetWordWrap(false) end
    p:SetWidth(w)
    p:Show()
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
    collected = MEDIA .. "st_collected", canNow = MEDIA .. "st_cannow", close = MEDIA .. "st_close",
    cantYet = MEDIA .. "st_cantyet", others = MEDIA .. "st_others",
}
-- plain: the icon sits on the window itself, not on a dark pill or a selected row.
function Theme.SetStatusIcon(tex, key, plain)
    local path, s = Theme.STATUS_ICON[key], Theme.STATUS[key]
    if not (path and s) then tex:Hide(); return false end
    tex:SetTexture(path); tex:SetTexCoord(0, 1, 0, 1)
    tex:SetVertexColor((plain and Theme.TextRGB or Theme.RGB)(s.color)); tex:Show()
    return true
end

-- Active-filter chips (Catalog, Vendors, Reputation): one chip per pick, × to
-- remove it, then "Clear all". picks = { {text, st|src|prof|atlas, off()} }.
function Theme.FilterChips(bar, picks, clearAll, refresh)
    bar.chips = bar.chips or {}
    for _, c in ipairs(bar.chips) do c:Hide() end
    if #picks == 0 then bar:Hide(); bar:SetHeight(1); return 0 end
    bar:Show()
    local function chip(i)
        local c = bar.chips[i]
        if not c then
            c = CreateFrame("Button", nil, bar)
            c:SetHeight(26)
            c.icon = c:CreateTexture(nil, "OVERLAY"); c.icon:SetSize(15, 15); c.icon:SetPoint("LEFT", 8, 0)
            c.fs = c:CreateFontString(nil, "OVERLAY", "HousemateTag")
            c.x = c:CreateFontString(nil, "OVERLAY", "HousemateBold"); c.x:SetPoint("RIGHT", -8, 0)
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
        Theme.Flat(c, Theme.raised, Theme.control, 6)
        local iw = 0
        c.icon:SetTexCoord(0, 1, 0, 1); c.icon:SetVertexColor(1, 1, 1)
        if p.st and Theme.SetStatusIcon(c.icon, p.st) then iw = 19
        elseif (p.src or p.prof) and Theme.SetSourceIcon(c.icon, p.src, p.prof) then iw = 19
        elseif p.atlas and Theme.HasAtlas(p.atlas) then c.icon:SetAtlas(p.atlas); c.icon:Show(); iw = 19
        elseif p.color then c.icon:SetColorTexture(Theme.RGB(p.color)); c.icon:SetSize(8, 8); c.icon:Show(); iw = 13
        else c.icon:Hide() end
        if not p.color then c.icon:SetSize(15, 15) end
        c.x:SetText("×"); c.x:SetTextColor(Theme.RGB(Theme.buttonText))
        c.fs:ClearAllPoints(); c.fs:SetPoint("LEFT", 9 + iw, 0); c.fs:SetText(p.text); c.fs:SetTextColor(Theme.RGB(Theme.buttonText))
        c:SetWidth(c.fs:GetStringWidth() + 36 + iw)
        c:SetScript("OnClick", function() p.off(); refresh() end)
        place(c); c:Show()
    end
    local clear = chip(#picks + 1)
    Theme.Flat(clear, { 0, 0, 0, 0 }, { 0, 0, 0, 0 }, 6)
    clear.icon:Hide(); clear.x:SetText("")
    clear.fs:ClearAllPoints(); clear.fs:SetPoint("LEFT", 6, 0); clear.fs:SetText("Clear all")
    clear.fs:SetTextColor(Theme.RGB(Theme.LINK))
    clear:SetWidth(clear.fs:GetStringWidth() + 14)
    clear:SetScript("OnClick", function() clearAll(); refresh() end)
    place(clear); clear:Show()
    local h = y + 26
    bar:SetHeight(h)
    return h
end

-- Expansions: Blizzard's order (expansion level), a color each, and the
-- official logo from the game (GetExpansionDisplayInfo) where it has one.
Theme.EXP = {
    ["Classic"] = { 0, "E8C36A" }, ["Burning Crusade"] = { 1, "4CB04C" }, ["Wrath of the Lich King"] = { 2, "8CCFF5" },
    ["Cataclysm"] = { 3, "F0703C" }, ["Mists of Pandaria"] = { 4, "2FC4A8" }, ["Warlords of Draenor"] = { 5, "B8884E" },
    ["Legion"] = { 6, "B7F04A" }, ["Battle for Azeroth"] = { 7, "3D7FD6" }, ["Shadowlands"] = { 8, "C7CCD6" },
    ["Dragonflight"] = { 9, "E25A4A" }, ["The War Within"] = { 10, "D89A3A" }, ["Midnight"] = { 11, "A88BFF" },
    ["World events"] = { 98, "F08CC8" }, ["Other"] = { 99, "8B93A0" },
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
function Theme.ExpOrder(name) local k = expKey(name); return k and Theme.EXP[k][1] or 99 end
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
    item = { title = "Report a problem", file = "1-wrong-answer.yml", lead = "[Wrong answer] ", report = "report", answer = "right",
        ask = "What's wrong?", ask2 = "What's right? Tell us what you saw in game, and where.",
        hint = "Example: the vendor needs the achievement Lorewalking: Titans first",
        choices = { "It says I can get it, but I can't", "It says I can't get it, but I can",
            "Missing or wrong requirement (achievement, quest, reputation, endeavor)", "Wrong vendor, location or faction",
            "Wrong price", "Directions are wrong or incomplete", "Something else" } },
    bug = { title = "Report an error", file = "2-bug.yml", lead = "[Bug] ", report = "errors", answer = "doing",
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
        f = CreateFrame("Frame", "HousemateReport", UIParent)
        Theme.Flat(f, Theme.card, Theme.accentRGB, 8)
        f:SetSize(640, 600); f:SetPoint("CENTER"); f:SetFrameStrata("DIALOG"); f:EnableMouse(true); f:SetClampedToScreen(true)
        f.title = f:CreateFontString(nil, "OVERLAY", "HousemateLarge"); f.title:SetPoint("TOPLEFT", 16, -14)
        f.close = Theme.Button(f, "Close", 70); f.close:SetPoint("TOPRIGHT", -12, -12)
        f.close:SetScript("OnClick", function() f:Hide() end)
        local function head() local h = f:CreateFontString(nil, "OVERLAY", "HousemateBold"); h:SetJustifyH("LEFT"); return h end
        local function input(parent, tip)
            local bg = CreateFrame("Frame", nil, parent); Theme.Flat(bg, Theme.panel, Theme.line, 6); bg:SetHeight(30)
            local e = CreateFrame("EditBox", nil, bg)
            e:SetFontObject("HousemateBody"); e:SetAutoFocus(false)
            e:SetPoint("TOPLEFT", 8, 0); e:SetPoint("BOTTOMRIGHT", -8, 0)
            e:SetScript("OnEscapePressed", function() f:Hide() end)
            e.bg = bg
            return e
        end
        f.ask = head()
        f.choice = {}
        for i = 1, 7 do
            local b = CreateFrame("Button", nil, f); b:SetHeight(24); b:SetWidth(600)
            b.dot = b:CreateTexture(nil, "OVERLAY"); b.dot:SetSize(10, 10); b.dot:SetPoint("LEFT", 6, 0)
            b.fs = b:CreateFontString(nil, "OVERLAY", "HousemateBody"); b.fs:SetPoint("LEFT", 24, 0); b.fs:SetJustifyH("LEFT")
            b:SetScript("OnClick", function() f.picked = i; f:Update() end)
            b:SetScript("OnEnter", function() b.fs:SetTextColor(Theme.RGB(Theme.LINK)) end)
            b:SetScript("OnLeave", function() f:Update() end)
            f.choice[i] = b
        end
        f.ask2 = head()
        f.answer = input(f); f.answer:SetMaxLetters(400)
        f.hint = f.answer:CreateFontString(nil, "OVERLAY", "HousemateMuted"); f.hint:SetPoint("LEFT", 2, 0)
        f.answer:SetScript("OnTextChanged", function() f:Update() end)
        f.linkHead = head()
        f.url = input(f)
        Theme.TextColor(f.url, "LINK")
        f.url:SetScript("OnEditFocusGained", function(b) b:HighlightText() end)
        f.url:SetScript("OnMouseUp", function(b) b:HighlightText() end)
        f.url:SetScript("OnTextChanged", function(b, user) if user then b:SetText(f.link or ""); b:HighlightText() end end)
        f.pick = Theme.Button(f, "Select link", 120, true)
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
                local on = self.picked == i
                local dot = on and Theme.accentRGB or Theme.control
                b.dot:SetColorTexture(dot[1], dot[2], dot[3], 1)
                b.dot:SetSize(on and 12 or 8, on and 12 or 8)
                b.fs:SetTextColor(Theme.RGB(on and Theme.text or Theme.muted))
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
        tinsert(UISpecialFrames, "HousemateReport")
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
        if c then b.fs:SetText(c); put(b, 24) end
    end
    if F.choices then y = y + 8 end
    numbered(f.ask2, F.ask2); put(f.ask2, 22)
    f.answer.bg:SetWidth(608); put(f.answer.bg, 42)
    f.hint:SetText(F.hint)
    numbered(f.linkHead, "Copy this link and paste it in your browser"); put(f.linkHead, 22)
    f.url.bg:SetWidth(480)
    f.pick:ClearAllPoints(); f.pick:SetPoint("TOPLEFT", f, "TOPLEFT", 504, -y)
    put(f.url.bg, 36)
    put(f.tip, 20)
    put(f.after, math.max(20, f.after:GetStringHeight() + 10))
    put(f.sub, math.max(20, f.sub:GetStringHeight() + 8))
    f.scroll:ClearAllPoints(); f.scroll:SetPoint("TOPLEFT", f, "TOPLEFT", 16, -y); f.scroll:SetPoint("BOTTOMRIGHT", f, "BOTTOMRIGHT", -30, 14)
    f.answer:SetText(typed)
    f:Show(); f:Raise(); f:Update()
    f.answer:SetFocus()
end
