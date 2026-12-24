-- LiseUI: the shared look of Lise's addons. Colors, the three styles and theme objects.
-- Copyright (c) 2026 Lise. All Rights Reserved.
local MAJOR, MINOR = "LibLiseUI-1.0", 12
local host = ...
local lib = LibStub:NewLibrary(MAJOR, MINOR)
if not lib then return end -- the same or a newer copy is already loaded
lib.loading = MINOR -- tells the other files that this copy won; Appearance.lua clears it again

-- An addon that embeds LiseUI must keep it at <addon>\Libs\LibLiseUI-1.0.
lib.media = "Interface\\AddOns\\" .. host .. "\\Libs\\LibLiseUI-1.0\\Media\\"

---------------------------------------------------------------- colors

-- "#E4B85C" to { r, g, b }
function lib.Hex(hex)
    local r, g, b = hex:match("^#?(%x%x)(%x%x)(%x%x)$")
    assert(r, "LiseUI: colors look like #E4B85C")
    return { tonumber(r, 16) / 255, tonumber(g, 16) / 255, tonumber(b, 16) / 255 }
end

-- amount 0 gives a, 1 gives b
function lib.Mix(a, b, amount)
    return { a[1] + (b[1] - a[1]) * amount, a[2] + (b[2] - a[2]) * amount, a[3] + (b[3] - a[3]) * amount }
end

local function Luminance(color)
    local sum = 0
    for i, weight in ipairs({ 0.2126, 0.7152, 0.0722 }) do
        local c = color[i]
        sum = sum + weight * (c <= 0.03928 and c / 12.92 or ((c + 0.055) / 1.055) ^ 2.4)
    end
    return sum
end

-- WCAG contrast ratio, 1 to 21. Text needs 4.5, marks and outlines that carry meaning need 3.
function lib.Contrast(a, b)
    a, b = Luminance(a), Luminance(b)
    return (math.max(a, b) + 0.05) / (math.min(a, b) + 0.05)
end

local Hex, Mix = lib.Hex, lib.Mix
local WHITE, BLACK = { 1, 1, 1 }, { 0, 0, 0 }

-- The darkest shade in the shaded textures (Tools/make_media.py). Contrast has to hold there too.
local SHADE = 0.8

lib.palette = {
    text = Hex("#F5EBDD"), -- on Stop, primary buttons and tooltips. A style has its own text color for the rest.
    text2 = Hex("#C3C5CC"),
    darkText = Hex("#171019"), -- used instead when a player picks a light surface
    darkText2 = Hex("#453B46"),
    warning = Hex("#E0AC59"),
    error = Hex("#E58583"),
    dangerLine = Hex("#FF8A84"), -- the light edge that makes a Stop button stand out from the window
}

---------------------------------------------------------------- styles

-- Everything that differs between styles lives here, so widgets never test a style's name.
-- Hover, pressed, focus and disabled colors are worked out from these in Resolve.
-- danger is the Stop red. Players can't change it, so Stop and Delete always look the same.
lib.styleOrder = { "default", "minimal", "elegant" }
lib.styles = {
    default = {
        name = "Default",
        window = Hex("#1B0A20"), control = Hex("#38173B"),
        text = Hex("#FFF3E0"), text2 = Hex("#CDBBD0"),
        accent = Hex("#BC6BFF"), active = Hex("#6B2FA8"),
        metal = Hex("#F2B233"), status = Hex("#8EE63A"), danger = Hex("#C0121F"),
        metalText = true, -- section titles and icons in the border color
        fillArt = "WindowCutFill", lineArt = "WindowGold", innerArt = "WindowCutInner", inner = 0.45,
        gem = "metal", gemSize = 18, handle = "Gem",
        glowAlpha = 0.22, shaded = true, cutButtons = true, ornament = true, divider = 0.7,
        halo = 0.55, tabGlow = 0.95, bevelAlpha = 0.75,
    },
    minimal = {
        name = "Minimal",
        window = Hex("#0F1015"), control = Hex("#262A35"),
        text = Hex("#F7F7FA"), text2 = Hex("#C6C9D3"),
        accent = Hex("#C07CFF"), active = Hex("#6A38AC"),
        metal = Hex("#8D94A6"), status = Hex("#86EE86"), danger = Hex("#C0121F"),
        fillArt = "WindowRoundFill", lineArt = "WindowThin", inner = 0,
        handle = "Dot",
        glowAlpha = 0, shaded = false, cutButtons = false, ornament = false, divider = 0.8,
        halo = 0, tabGlow = 0, bevelAlpha = 0,
    },
    elegant = {
        name = "Elegant",
        window = Hex("#160A2E"), control = Hex("#331A5C"),
        text = Hex("#F9F1FF"), text2 = Hex("#D3C4E3"),
        accent = Hex("#C987FF"), active = Hex("#7238BC"),
        metal = Hex("#D6B0EC"), status = Hex("#86EE86"), danger = Hex("#C0121F"),
        fillArt = "WindowRoundShade", lineArt = "WindowSilver", innerArt = "WindowRoundInner", inner = 0.35,
        gem = "accent", gemSize = 20, handle = "Gem", filigree = true,
        glowAlpha = 0.28, shaded = true, cutButtons = false, ornament = true, divider = 0.55,
        halo = 0.45, tabGlow = 0.65, bevelAlpha = 0.75,
    },
}

---------------------------------------------------------------- themes

-- One theme per addon. Nothing is shared or synced between addons.
lib.Theme = lib.Theme or {}
local Theme = lib.Theme
lib.themeMeta = lib.themeMeta or { __index = Theme }

-- panel is the background of buttons. It has that name since the first version, and saved themes use it.
local FIELDS = { "style", "accent", "accentHover", "window", "text", "panel", "buttonText", "border", "opacity" }

-- defaults: all optional. An addon normally passes none, so the whole family looks the same.
-- style, opacity (0.3 to 1), and the hex colors accent, accentHover, window, text, panel, buttonText and border.
-- A color that is left out comes from the style.
function lib:NewTheme(defaults)
    local theme = setmetatable({ defaults = {}, look = {}, widgets = {}, color = {} }, lib.themeMeta)
    for _, field in ipairs(FIELDS) do theme.defaults[field] = defaults and defaults[field] end
    theme.defaults.style = theme.defaults.style or "default"
    theme.defaults.opacity = theme.defaults.opacity or 1
    theme:SetLook()
    return theme
end

-- Saved settings can be damaged or edited by hand, and a bad color must not stop an addon from loading.
local function Valid(field, value)
    if field == "opacity" then return type(value) == "number" end
    return type(value) == "string" and (field == "style" or value:match("^#?%x%x%x%x%x%x$") ~= nil)
end

-- A copy with only the valid fields. The addon's defaults fill in the rest.
function Theme:CleanLook(look)
    local clean = {}
    for _, field in ipairs(FIELDS) do
        local value = type(look) == "table" and look[field]
        if value and Valid(field, value) and (field ~= "style" or lib.styles[value]) then clean[field] = value end
    end
    return clean
end

-- store: a table in the addon's saved variables, for the Appearance settings. Call it once when they have loaded.
-- It gets the current look, the player's saved themes by name, and the name of the selected one.
function Theme:LoadStore(store)
    store.look = self:CleanLook(store.look)
    if type(store.saved) ~= "table" then store.saved = {} end
    for name, look in pairs(store.saved) do
        store.saved[name] = type(name) == "string" and type(look) == "table" and self:CleanLook(look) or nil
    end
    if not store.saved[store.selected or 0] then store.selected = nil end
    self:SetLook(store.look)
end

-- Fills in the addon's defaults for whatever the player hasn't chosen.
local function Complete(defaults, look)
    look = look or {}
    local full = {}
    for _, field in ipairs(FIELDS) do
        full[field] = Valid(field, look[field]) and look[field] or nil
        if full[field] == nil then full[field] = defaults[field] end
    end
    -- The addon's own hover color only fits the addon's own accent.
    if full.accent ~= defaults.accent and not Valid("accentHover", look.accentHover) then full.accentHover = nil end
    if not lib.styles[full.style] then full.style = defaults.style end
    full.opacity = math.max(0.3, math.min(1, full.opacity))
    return full
end

-- Replaces the player's choices and repaints. A field left out uses the addon's default, so SetLook() restores it.
-- For a preview: keep GetLook(), call SetLook(draft), and call SetLook with the kept look to cancel.
function Theme:SetLook(look)
    self.look = Complete(self.defaults, look)
    self:Resolve()
    for _, widget in ipairs(self.widgets) do widget:Paint() end
end

-- A copy, safe to save.
function Theme:GetLook()
    local copy = {}
    for _, field in ipairs(FIELDS) do copy[field] = self.look[field] end
    return copy
end

-- The lowest contrast of a color against a list of backgrounds.
local function Lowest(color, backs)
    local lowest = 21
    for _, back in ipairs(backs) do lowest = math.min(lowest, lib.Contrast(color, back)) end
    return lowest
end

-- Light or dark text, whichever measures better on these backgrounds. Light wins while it is readable.
local function Ink(backs, light, dark)
    local onLight = Lowest(light, backs)
    if onLight >= 4.5 or onLight >= Lowest(dark, backs) then return light end
    return dark
end

-- Every color that can be behind something on the window: shading, glow, panel, and with an opacity
-- the brightest and darkest scenery behind it.
local function Backs(look, style, color, opacity, onPanel)
    local backs = {}
    for _, world in ipairs(opacity < 1 and { WHITE, BLACK } or { BLACK }) do
        for _, shade in ipairs(style.shaded and { 1, SHADE } or { 1 }) do
            local plain = Mix(world, Mix(BLACK, color.window, shade), opacity)
            for _, back in ipairs({ plain, Mix(plain, color.glow, style.glowAlpha * opacity) }) do
                if onPanel then back = Mix(back, color.panel, opacity * lib.panelAlpha) end
                backs[#backs + 1] = back
            end
        end
    end
    return backs
end
lib.panelAlpha = 0.7

-- Moves a color toward another one, but only as far as the text on it stays readable.
local function Shift(fill, target, amount, ink)
    local need = math.min(4.5, lib.Contrast(ink, fill))
    while amount > 0 do
        local result = Mix(fill, target, amount)
        if lib.Contrast(ink, result) >= need then return result end
        amount = amount - 0.02
    end
    return fill
end

-- The border color, softened a little, but never less than 3:1 against everything around it.
local function Edge(base, border, strong, backs)
    for step = 11, 20 do
        local edge = Mix(base, border, step * 0.05)
        if Lowest(edge, backs) >= 3 then return edge end
    end
    for step = 1, 20 do
        local edge = Mix(border, strong, step * 0.05)
        if Lowest(edge, backs) >= 3 then return edge end
    end
    return strong
end

local function Join(...)
    local all = {}
    for _, list in ipairs({ ... }) do
        for _, item in ipairs(list) do all[#all + 1] = item end
    end
    return all
end

-- Turns the look into the colors that widgets paint with. A color the player picked is used exactly as it is.
function Theme:Resolve()
    local look, style, color = self.look, lib.styles[self.look.style], self.color
    local light, dark = style.text, lib.palette.darkText
    local function Shades(fill) return style.shaded and { fill, Mix(BLACK, fill, SHADE) } or { fill } end
    local function Picked(field, original) return look[field] and Hex(look[field]) or original end
    self.style = style
    for name, value in pairs(lib.palette) do color[name] = value end
    color.accent = Picked("accent", style.accent)
    color.accentHover = look.accentHover and Hex(look.accentHover) or Mix(color.accent, WHITE, 0.35)
    color.window = Picked("window", style.window)
    color.control = Picked("panel", style.control)
    color.metal = Picked("border", style.metal)
    color.panel = Mix(color.window, color.control, 0.5)
    color.active = style.active
    if look.accent then
        local rich, amount = { color.accent[1] ^ 1.5, color.accent[2] ^ 1.5, color.accent[3] ^ 1.5 }, 0.7
        repeat
            color.active, amount = Mix(BLACK, rich, amount), amount - 0.04
        until Lowest(light, { color.active }) >= 5.5
    end
    color.glow = color.active
    color.success = style.status

    -- Text on the window and on a panel
    local window, panel = Backs(look, style, color, 1), Backs(look, style, color, 1, true)
    color.text = Picked("text", Ink(window, light, dark))
    if look.text then
        color.text2 = Mix(color.text, color.window, 0.2)
    else
        color.text2 = color.text == light and style.text2 or lib.palette.darkText2
    end
    color.notice = Ink(window, light, dark) -- for warnings, readable even when the player's own text color isn't
    color.panelText = Picked("text", Ink(panel, light, dark))
    color.panelText2 = color.panelText == color.text and color.text2 or lib.palette.darkText2
    color.heading = style.metalText and Lowest(color.metal, window) >= 4.5 and color.metal or color.text

    -- Buttons
    local control = Shades(color.control)
    color.controlText = Picked("buttonText", Ink(control, light, dark))
    local ink = color.controlText
    local lift = lib.Contrast(color.control, WHITE) > lib.Contrast(color.control, BLACK) and WHITE or BLACK
    color.controlHover = Shift(color.control, lift, 0.12, ink)
    color.controlPressed = Shift(color.control, BLACK, 0.3, ink)
    color.controlDisabled = Mix(color.control, color.window, 0.5)
    local quiet = Ink({ color.controlDisabled }, style.text2, lib.palette.darkText2)
    color.textDisabled = Mix(quiet, color.controlDisabled, 0.36)
    color.icon = style.metalText and Lowest(color.metal, control) >= 3 and color.metal or ink

    -- Edges. The hover edge is brighter and thicker, the accent is only for what is selected.
    local around = Join(window, panel, control)
    local strong = Ink(around, light, dark)
    color.outline = Edge(color.control, color.metal, strong, around)
    color.border = color.outline
    color.outlineHover = Mix(color.outline, strong, 0.55)
    color.link = Lowest(color.accentHover, around) >= 4.5 and color.accentHover or color.text

    -- A selected control: a deep, saturated shade of the accent with a bright accent edge.
    local function OnFill(fill)
        local shades = Shades(fill)
        return Lowest(ink, shades) >= 4.5 and ink or Ink(shades, light, dark)
    end
    color.activeText = OnFill(color.active)
    color.activeHover = Shift(color.active, WHITE, 0.12, color.activeText)
    color.activeHoverText = color.activeText
    color.activePressed = Shift(color.active, BLACK, 0.3, color.activeText)
    -- The accent, brightened until it stands out from the fill inside it.
    local function Lit(fill, edge)
        for step = 0, 20 do
            local line = Mix(edge, WHITE, step * 0.05)
            if lib.Contrast(line, fill) >= 3.1 then return line end
        end
        return WHITE
    end
    color.activeLine = Lit(color.active, color.accent)
    color.activeHoverLine = Lit(color.activeHover, color.accentHover)

    -- The primary button: a rich, darker accent. Its label is always light.
    local function Rich(fill, target)
        while lib.Contrast(lib.palette.text, fill) < target do fill = Mix(fill, BLACK, 0.03) end
        return fill
    end
    color.rich = Rich({ color.accent[1] ^ 1.6, color.accent[2] ^ 1.6, color.accent[3] ^ 1.6 }, 5.5)
    color.richHover = Rich(Mix(color.rich, WHITE, 0.10), 4.6)
    color.richPressed = Mix(color.rich, BLACK, 0.3)

    -- Stop and Delete. The red never changes, only its edge adapts to the window.
    color.danger = style.danger
    color.dangerHover = Rich(Mix(color.danger, WHITE, 0.12), 4.6)
    color.dangerPressed = Mix(color.danger, BLACK, 0.3)
    color.dangerLine = Lowest(lib.palette.dangerLine, window) >= 3 and lib.palette.dangerLine or strong
    color.dangerDisabled = Mix(color.window, color.danger, 0.3)
    color.dangerTextDisabled = Mix(Ink({ color.dangerDisabled }, style.text2, lib.palette.darkText2), color.dangerDisabled, 0.3)
end

-- What a player should know about a look: a list of { problem, message, ratio, need }.
-- An empty list means everything stays readable. Doesn't change the theme: a color the player picked
-- is never changed behind their back.
function Theme:CheckLook(look)
    local probe = setmetatable({ defaults = self.defaults, color = {} }, lib.themeMeta)
    probe.look = Complete(self.defaults, look or self.look)
    probe:Resolve()
    local color, style, opacity = probe.color, probe.style, probe.look.opacity
    local found = {}
    local function Check(problem, message, need, ...)
        local ratio = 21
        for _, pair in ipairs({ ... }) do ratio = math.min(ratio, Lowest(pair[1], pair[2])) end
        if ratio < need then found[#found + 1] = { problem = problem, message = message, ratio = ratio, need = need } end
        return ratio >= need
    end
    local window, panel = Backs(probe.look, style, color, 1), Backs(probe.look, style, color, 1, true)
    local solid = Check("text", "Text is hard to read on this background.", 4.5,
        { color.text, window }, { color.text2, window }, { color.panelText, panel }, { color.panelText2, panel })
    Check("buttonText", "Button text is hard to read on this button background.", 4.5,
        { color.controlText, { color.control, color.controlHover } }, { color.activeText, { color.active } })
    Check("accent", "The accent is too close to the background or button color to stand out.", 3,
        { color.accent, window }, { color.accent, panel }, { color.accent, { color.control } })
    Check("status", "Green, yellow or red messages are hard to read on these colors.", 4.5,
        { color.success, panel }, { color.warning, panel }, { color.error, panel })
    if solid and opacity < 1 then
        local seen = Backs(probe.look, style, color, opacity)
        Check("opacity", "At this opacity, text can be hard to read over bright scenery.", 4.5,
            { color.text, seen }, { color.text2, seen }, { color.panelText, Backs(probe.look, style, color, opacity, true) })
    end
    return found
end

-- widget.Paint(widget) runs now and after every change of look.
function Theme:Register(widget)
    self.widgets[#self.widgets + 1] = widget
    widget:Paint()
    return widget
end
