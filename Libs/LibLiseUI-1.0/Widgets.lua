-- LiseUI: windows, panels, buttons, toggles, sliders and tooltips.
-- Copyright (c) 2026 Lise. All Rights Reserved.
local lib = LibStub("LibLiseUI-1.0")
if not lib.loading then return end -- another copy of the library is in charge

local Theme = lib.Theme
local FONT = STANDARD_TEXT_FONT -- the client's own font, so every language works

---------------------------------------------------------------- helpers

local function Tint(texture, color, alpha)
    texture:SetVertexColor(color[1], color[2], color[3], alpha or 1)
end

-- A texture that stretches in the middle and keeps its corners.
local function Sliced(frame, layer, level)
    local texture = frame:CreateTexture(nil, layer, nil, level)
    texture:SetAllPoints()
    return texture
end

local function SetArt(texture, name, margin)
    if texture.art == name then return end
    texture.art = name
    texture:SetTexture(lib.media .. name)
    if margin then texture:SetTextureSliceMargins(margin, margin, margin, margin) end
end

-- Light text gets the soft shadow that the game's own text has. Dark text doesn't need one.
local function SetTextColor(text, color)
    text:SetTextColor(color[1], color[2], color[3])
    local light = color[1] + color[2] + color[3] > 1.2
    text:SetShadowColor(0, 0, 0, light and 0.8 or 0)
    text:SetShadowOffset(1, -1)
end

local function NewText(frame, size)
    local text = frame:CreateFontString(nil, "OVERLAY")
    text:SetFont(FONT, size, "")
    text:SetWordWrap(false)
    return text
end

-- What every control is made of. Each state has its own shape, so overlapping states stay readable:
-- hover = soft light and a brighter edge, pressed = shadow at the top, focus = outer ring, selected = thick
-- accent edge, disabled = flat and dim.
local function AddSurface(widget)
    widget.halo = widget:CreateTexture(nil, "BACKGROUND", nil, -1)
    widget.halo:SetPoint("TOPLEFT", -6, 6)
    widget.halo:SetPoint("BOTTOMRIGHT", 6, -6)
    SetArt(widget.halo, "Halo", 12)
    widget.fill = Sliced(widget, "BACKGROUND", 0)
    widget.bevel = Sliced(widget, "BORDER", 2)
    widget.shadow = Sliced(widget, "BORDER", 0)
    SetArt(widget.shadow, "PressShade", 8)
    Tint(widget.shadow, { 0, 0, 0 }, 0.7)
    widget.line = Sliced(widget, "BORDER", 1)
    widget.ring = widget:CreateTexture(nil, "OVERLAY")
    widget.ring:SetPoint("TOPLEFT", -4, 4)
    widget.ring:SetPoint("BOTTOMRIGHT", 4, -4)
    SetArt(widget.ring, "FocusRing", 8)
end

-- rich: a primary or selected surface, which gets the thick edge and a light inner one
local function PaintSurface(widget, theme, fill, line, lineAlpha, cut, rich)
    local style = theme.style
    local usable = not widget.disabled
    local pressed = usable and widget.pressed or false
    local hover = usable and widget.hover and not pressed or false
    cut = cut and style.cutButtons
    SetArt(widget.fill, not usable and "RoundFill" or cut and "CutShade" or style.shaded and "RoundShade" or "RoundFill", 8)
    SetArt(widget.line, (cut and usable and "Cut" or "Round") .. ((hover or rich) and "Thick" or "Line"), 8)
    Tint(widget.fill, fill)
    Tint(widget.line, line, lineAlpha)
    Tint(widget.ring, theme.color.text)
    Tint(widget.halo, theme.color.accent, style.halo)
    SetArt(widget.bevel, cut and "CutBevel" or "RoundBevel", 8)
    Tint(widget.bevel, theme.color.accentHover, style.bevelAlpha * (pressed and 0.35 or 1))
    widget.bevel:SetShown(rich and usable and style.bevelAlpha > 0 or false)
    widget.halo:SetShown(hover and style.halo > 0 and not widget.flat)
    widget.shadow:SetShown(pressed)
    widget.ring:SetShown(usable and widget.focused or false)
end

-- Hover, pressed, focus and disabled. Addons add their own handlers with HookScript, never SetScript.
local function AddStates(widget)
    widget:SetScript("OnEnter", function(self)
        self.hover = true
        self:Paint()
        self.theme:ShowTooltip(self)
    end)
    widget:SetScript("OnLeave", function(self)
        self.hover = false
        self:Paint()
        self.theme:HideTooltip(self)
    end)
    widget:SetScript("OnMouseDown", function(self, mouse)
        if mouse ~= "LeftButton" or self.disabled then return end
        self.pressed = true
        self:Paint()
    end)
    widget:SetScript("OnMouseUp", function(self)
        self.pressed = false
        self:Paint()
    end)
    widget:SetScript("OnHide", function(self)
        self.hover, self.pressed = false, false
        self:Paint()
        self.theme:HideTooltip(self)
    end)
    -- The game has no keyboard focus for buttons. An addon with its own key or gamepad navigation calls this.
    function widget:SetFocused(on)
        self.focused = on and true or false
        self:Paint()
    end
    -- Use this instead of Enable and Disable, which don't repaint.
    function widget:SetUsable(on)
        if (self.disabled or false) == not on then return end
        self.disabled, self.pressed = not on, false
        self:SetEnabled(on and true or false)
        self:Paint()
    end
    function widget:SetTooltip(title, body)
        self.tipTitle, self.tipBody = title, body
    end
end

---------------------------------------------------------------- text, panels and sections

-- color: a name from theme.color, "text" if left out
function Theme:CreateText(parent, size, color)
    local text = NewText(parent, size or 11)
    local theme = self
    text.colorName = color or "text"
    local onPanel = parent.isPanel and { text = "panelText", text2 = "panelText2" } or {}
    function text:Paint() SetTextColor(self, theme.color[onPanel[self.colorName] or self.colorName]) end
    return self:Register(text)
end

function Theme:CreatePanel(parent)
    local panel = CreateFrame("Frame", nil, parent)
    local theme = self
    panel.isPanel = true -- text made on it measures against the panel color
    panel.fill = Sliced(panel, "BACKGROUND", 0)
    panel.line = Sliced(panel, "BORDER", 0)
    function panel:Paint()
        local color = theme.color
        SetArt(self.fill, "RoundFill", 8)
        SetArt(self.line, "RoundLine", 8)
        Tint(self.fill, color.panel, theme.look.opacity * lib.panelAlpha)
        Tint(self.line, color.outline)
    end
    return self:Register(panel)
end

-- A group title with a line next to it. Default and Elegant add a diamond.
-- The diamond sits in the middle and is left out when a long title reaches it.
-- size: of the title text, 12 if left out. A label inside a section has no line: use CreateText(parent, 10, "text2").
function Theme:CreateSection(parent, title, size)
    local section = CreateFrame("Frame", nil, parent)
    section:SetHeight(16)
    local theme = self
    section.text = NewText(section, size or 12)
    section.text:SetPoint("LEFT")
    section.text:SetText(title)
    section.diamond = section:CreateTexture(nil, "ARTWORK")
    section.diamond:SetSize(9, 9)
    section.diamond:SetPoint("CENTER")
    SetArt(section.diamond, "Diamond")
    section.left = section:CreateTexture(nil, "ARTWORK")
    section.right = section:CreateTexture(nil, "ARTWORK")
    for _, line in ipairs({ section.left, section.right }) do
        line:SetColorTexture(1, 1, 1, 1)
        line:SetHeight(1)
    end
    section.right:SetPoint("RIGHT")
    section:SetScript("OnSizeChanged", function(self) self:Paint() end)
    function section:Paint()
        local style, color = theme.style, theme.color
        SetTextColor(self.text, color.heading)
        local diamond = style.ornament and self:GetWidth() / 2 - self.text:GetStringWidth() > 20
        self.diamond:SetShown(diamond)
        self.right:SetShown(diamond)
        self.left:SetShown(style.divider > 0)
        self.left:ClearAllPoints()
        self.left:SetPoint("LEFT", self.text, "RIGHT", 8, 0)
        if diamond then
            self.left:SetPoint("RIGHT", self.diamond, "LEFT", -1, 0)
            self.right:SetPoint("LEFT", self.diamond, "RIGHT", 1, 0)
        else
            self.left:SetPoint("RIGHT")
        end
        Tint(self.diamond, color.metal)
        Tint(self.left, color.metal, style.divider)
        Tint(self.right, color.metal, style.divider)
    end
    function section:SetTitle(text)
        if text == self.text:GetText() then return end
        self.text:SetText(text)
        self:Paint()
    end
    return self:Register(section)
end

-- A bar along the bottom of a window for the buttons of the window itself. The addon places it and puts the buttons on it.
-- Its textures belong to the window, so the buttons can't end up behind it.
function Theme:CreateFooter(window)
    local footer = CreateFrame("Frame", nil, window)
    local theme = self
    footer.fill = window:CreateTexture(nil, "BACKGROUND", nil, 0)
    footer.fill:SetAllPoints(footer)
    footer.rule = window:CreateTexture(nil, "ARTWORK")
    footer.rule:SetColorTexture(1, 1, 1, 1)
    footer.rule:SetHeight(1)
    footer.rule:SetPoint("TOPLEFT", footer)
    footer.rule:SetPoint("TOPRIGHT", footer)
    function footer:Paint()
        SetArt(self.fill, "RoundFill", 8)
        Tint(self.fill, theme.color.panel, theme.look.opacity)
        Tint(self.rule, theme.color.metal, theme.style.divider)
    end
    return self:Register(footer)
end

-- A small green label that says something is going on. It has its own dark back, so it is readable on any window.
-- Show and Hide it like a frame. It is as wide as its text.
function Theme:CreateStatus(parent, text)
    local status = CreateFrame("Frame", nil, parent)
    local theme = self
    status.fill = Sliced(status, "BACKGROUND", 0)
    status.line = Sliced(status, "BORDER", 0)
    status.dot = status:CreateTexture(nil, "ARTWORK")
    status.dot:SetSize(7, 7)
    status.dot:SetPoint("LEFT", 6, 0)
    SetArt(status.dot, "Dot")
    status.label = NewText(status, 10)
    status.label:SetPoint("LEFT", 17, 0)
    status.label:SetText(text)
    status:SetSize(math.ceil(status.label:GetStringWidth()) + 24, 15)
    function status:Paint()
        local green = theme.style.status
        SetArt(self.fill, "RoundFill", 8)
        SetArt(self.line, "RoundLine", 8)
        Tint(self.fill, { green[1] * 0.16, green[2] * 0.16, green[3] * 0.16 })
        Tint(self.line, green, 0.6)
        Tint(self.dot, green)
        SetTextColor(self.label, green)
    end
    return self:Register(status)
end

---------------------------------------------------------------- buttons

-- kind says what the button is for:
--   "primary"    the one action that matters most right now. At most one per view, and often none. Solid accent.
--   "secondary"  any other action (the default). Neutral, with an outline.
--   "danger"     stops or removes something. Red, with a square stop mark.
--   "text"       a minor action. No box, only an underlined label.
--   "choice"     one option of a set that stays selected, with a thick accent edge.
local KINDS = { primary = true, secondary = true, danger = true, text = true, choice = true }

-- spec: text, icon (texture path) or atlas, plainIcon (a white icon that takes the label's color),
-- themeIcon (an icon of the game that takes the style's icon color), trim (the edge in the border color), kind,
-- active (selected), fit (long labels shrink), tooltip, tooltipBody, onClick, width, height
function Theme:CreateButton(parent, spec)
    local kind = spec.kind or "secondary"
    assert(KINDS[kind], "LiseUI: unknown button kind")
    local button = CreateFrame("Button", nil, parent)
    button.theme, button.role, button.active = self, kind, spec.active or false
    button:SetSize(spec.width or 90, spec.height or 22)
    button:SetMotionScriptsWhileDisabled(true) -- a disabled button can still explain itself
    AddSurface(button)
    button.flat = kind == "text" -- no light around a button without a box
    button.label = NewText(button, 11)
    if kind == "text" then
        button.bar = button:CreateTexture(nil, "ARTWORK")
        button.bar:SetColorTexture(1, 1, 1, 1)
        button.bar:SetPoint("TOPLEFT", button.label, "BOTTOMLEFT", 0, -1)
        button.bar:SetPoint("TOPRIGHT", button.label, "BOTTOMRIGHT", 0, -1)
    end
    if spec.icon or spec.atlas then
        button.icon = button:CreateTexture(nil, "ARTWORK")
        button.icon:SetSize(14, 14)
        if spec.atlas then button.icon:SetAtlas(spec.atlas) else button.icon:SetTexture(spec.icon) end
        if spec.text then button.label:SetJustifyH("LEFT") end
        button.plainIcon = spec.plainIcon
        if spec.themeIcon then button.icon:SetDesaturated(true) end
    end
    -- The square stop mark of a danger button
    local function AddMark(self)
        if kind == "danger" and not self.icon and not self.mark then
            self.mark = self:CreateTexture(nil, "ARTWORK")
            self.mark:SetColorTexture(1, 1, 1, 1)
            self.mark:SetSize(8, 8)
        end
        if self.mark then self.mark:SetShown(kind == "danger") end
    end
    AddMark(button)
    button.label:SetText(spec.text or "")
    AddStates(button)
    button:SetTooltip(spec.tooltip, spec.tooltipBody)

    function button:Paint()
        local color, light = self.theme.color, lib.palette.text
        local hover, pressed = self.hover, self.pressed
        local fill, line, alpha, text, shown = color.control, color.outline, 1, color.controlText, 1
        if self.disabled then
            fill, line, alpha, text = color.controlDisabled, color.textDisabled, 0.5, color.textDisabled
            if kind == "danger" then fill, text = color.dangerDisabled, color.dangerTextDisabled end
            if kind == "text" then shown, alpha = 0, 0 end
        elseif kind == "primary" then
            fill = pressed and color.richPressed or hover and color.richHover or color.rich
            line, text = hover and color.accentHover or color.accent, light
        elseif kind == "danger" then
            fill = pressed and color.dangerPressed or hover and color.dangerHover or color.danger
            line, text = hover and light or color.dangerLine, light
        elseif kind == "text" then
            fill, shown, alpha = pressed and color.controlPressed or color.controlHover, (hover or pressed) and 1 or 0, 0
            text = (hover or pressed) and color.controlText or color.link
        elseif self.active then
            fill = pressed and color.activePressed or hover and color.activeHover or color.active
            text = hover and not pressed and color.activeHoverText or color.activeText
            line = hover and color.activeHoverLine or color.activeLine
        elseif pressed then
            fill, line = color.controlPressed, color.outlineHover
        elseif hover then
            fill, line = color.controlHover, color.outlineHover
        elseif spec.trim and lib.Contrast(color.metal, color.panel) >= 3 then
            line = color.metal
        end
        PaintSurface(self, self.theme, fill, line, alpha, kind == "primary" or kind == "danger", kind == "primary" or self.active)
        if shown < 1 then Tint(self.fill, fill, shown) end
        SetTextColor(self.label, text)
        if kind == "text" then
            self.bar:SetShown(not self.disabled and self.label:GetText() ~= nil and self.label:GetText() ~= "")
            self.bar:SetHeight(hover and 2 or 1)
            Tint(self.bar, text)
        end
        if spec.themeIcon and self.icon then
            Tint(self.icon, (self.disabled or self.active or kind == "danger" or kind == "primary") and text or color.icon)
        end
        if self.icon and self.plainIcon then Tint(self.icon, text) end
        if self.icon then self.icon:SetAlpha(self.disabled and 0.5 or 1) end
        if self.mark then Tint(self.mark, text) end
        self:Press(pressed and not self.disabled)
    end
    -- Space the label leaves free at the left and right
    function button:Insets()
        local left, right = self.inset or 3, 3
        if self.icon and spec.text then
            left = 22
        elseif self.mark and kind == "danger" then
            left, right = 20, 20
        end
        return left, math.max(right, self.space or 0)
    end
    -- The label and icon move down a little while the button is held.
    function button:Press(down)
        local drop = down and -1 or 0
        if kind == "text" and not self.icon then
            self.label:SetPoint("CENTER", 0, drop)
            return
        end
        if self.icon and spec.text then
            self.icon:SetPoint("LEFT", 6, drop)
        elseif self.icon then
            self.icon:SetPoint("CENTER", 0, drop)
        elseif self.mark then
            self.mark:SetPoint("LEFT", 9, drop)
        end
        local left, right = self:Insets()
        self.label:SetPoint("LEFT", left, drop)
        self.label:SetPoint("RIGHT", -right, drop)
    end
    function button:SetText(text)
        if text == self.label:GetText() then return end
        self.label:SetText(text)
        self:FitText()
    end
    -- Selected or not. Selected lasts, pressed is only while the mouse button is down.
    function button:SetActive(on)
        on = on and true or false
        if on == self.active then return end
        self.active = on
        self:Paint()
    end
    -- For a button whose job changes, such as Start and Cancel. Not for "text", which has no box.
    function button:SetKind(name)
        assert(KINDS[name] and name ~= "text" and kind ~= "text", "LiseUI: this button can't change to that kind")
        if name == kind then return end
        kind, self.role = name, name
        AddMark(self)
        self:FitText()
        self:Paint()
    end
    -- Keeps space free at the right edge, for something the addon puts on the button.
    function button:SetSpace(right)
        if right == self.space then return end
        self.space = right
        self:FitText()
        self:Paint()
    end
    -- With fit in the spec, a label that is too long gets smaller, down to size 8.
    function button:FitText()
        if not spec.fit then return end
        local left, right = self:Insets()
        local room = self:GetWidth() - left - right
        for size = 11, 8, -1 do
            self.label:SetFont(FONT, size, "")
            if self.label:GetUnboundedStringWidth() <= room then break end
        end
    end
    if spec.fit then
        button:SetScript("OnSizeChanged", button.FitText)
        button:FitText()
    end
    if spec.onClick then button:SetScript("OnClick", spec.onClick) end
    return self:Register(button)
end

-- A check box with a label. spec: text, checked, tooltip, tooltipBody, onChange(checked), width
function Theme:CreateToggle(parent, spec)
    local toggle = CreateFrame("Button", nil, parent)
    toggle.theme, toggle.checked = self, spec.checked or false
    toggle:SetSize(spec.width or 140, 20)
    toggle:SetMotionScriptsWhileDisabled(true)
    local box = CreateFrame("Frame", nil, toggle)
    box:SetSize(16, 16)
    box:SetPoint("LEFT", 2, 0)
    AddSurface(box)
    toggle.box = box
    box.check = box:CreateTexture(nil, "ARTWORK")
    box.check:SetSize(12, 12)
    box.check:SetPoint("CENTER")
    SetArt(box.check, "Check")
    toggle.label = NewText(toggle, 11)
    toggle.label:SetPoint("LEFT", box, "RIGHT", 7, 0)
    toggle.label:SetPoint("RIGHT")
    toggle.label:SetJustifyH("LEFT")
    toggle.label:SetText(spec.text or "")
    AddStates(toggle)
    toggle:SetTooltip(spec.tooltip, spec.tooltipBody)

    function toggle:Paint()
        local color = self.theme.color
        -- The box keeps an outline in every style: without it an empty box can't be seen.
        local fill, line, alpha, text = color.control, color.outline, 1, color.text
        if self.checked then fill, line, alpha = color.active, color.activeLine, 1 end
        if self.disabled then
            fill, line, alpha, text = color.controlDisabled, color.textDisabled, 1, color.textDisabled
        elseif self.pressed then
            fill, line, alpha = self.checked and color.activePressed or color.controlPressed, self.checked and color.accent or color.outlineHover, 1
        elseif self.hover then
            fill, line, alpha = self.checked and color.activeHover or color.controlHover, self.checked and color.activeHoverLine or color.outlineHover, 1
        end
        self.box.focused, self.box.disabled = self.focused, self.disabled
        self.box.hover, self.box.pressed = self.hover, self.pressed
        PaintSurface(self.box, self.theme, fill, line, alpha, false, self.checked)
        self.box.check:SetShown(self.checked)
        Tint(self.box.check, self.disabled and color.textDisabled or color.accentHover)
        SetTextColor(self.label, text)
    end
    function toggle:SetChecked(on)
        self.checked = on and true or false
        self:Paint()
    end
    toggle:SetScript("OnClick", function(self)
        self:SetChecked(not self.checked)
        if spec.onChange then spec.onChange(self.checked) end
    end)
    return self:Register(toggle)
end

---------------------------------------------------------------- rows

-- A row in a list or sidebar that can be selected: icon, name, and a number at the right.
-- spec: text, count, icon or atlas, active, tooltip, tooltipBody, onClick, width, height
function Theme:CreateRow(parent, spec)
    local row = CreateFrame("Button", nil, parent)
    row.theme, row.active, row.flat = self, spec.active or false, true
    row:SetSize(spec.width or 190, spec.height or 22)
    row:SetMotionScriptsWhileDisabled(true)
    AddSurface(row)
    row.bar = row:CreateTexture(nil, "ARTWORK")
    row.bar:SetColorTexture(1, 1, 1, 1)
    row.bar:SetPoint("TOPLEFT", 0, -1)
    row.bar:SetPoint("BOTTOMLEFT", 0, 1)
    row.bar:SetWidth(3)
    row.label, row.count = NewText(row, 11), NewText(row, 11)
    if spec.icon or spec.atlas then
        row.icon = row:CreateTexture(nil, "ARTWORK")
        row.icon:SetSize(14, 14)
        row.icon:SetPoint("LEFT", 8, 0)
        if spec.atlas then row.icon:SetAtlas(spec.atlas) else row.icon:SetTexture(spec.icon) end
    end
    row.label:SetText(spec.text or "")
    row.count:SetText(spec.count or "")
    AddStates(row)
    row:SetTooltip(spec.tooltip, spec.tooltipBody)

    function row:Paint()
        local color = self.theme.color
        local hover, pressed = self.hover, self.pressed
        local fill, shown, text, count, line = color.controlHover, 0, color.panelText, color.panelText2, 0
        if self.disabled then
            text, count = color.textDisabled, color.textDisabled
        elseif self.active then
            fill, shown = pressed and color.activePressed or hover and color.activeHover or color.active, 1
            text = hover and not pressed and color.activeHoverText or color.activeText
            count, line = text, 0.8
        elseif hover or pressed then
            fill, shown = pressed and color.controlPressed or color.controlHover, 1
            text, count = color.controlText, color.controlText
        end
        PaintSurface(self, self.theme, fill, color.accent, line, false, self.active)
        Tint(self.fill, fill, shown)
        self.bar:SetShown(self.active) -- the shape that says "selected", next to the tint
        Tint(self.bar, self.disabled and color.textDisabled or color.accentHover)
        SetTextColor(self.label, text)
        SetTextColor(self.count, count)
        if self.icon then self.icon:SetAlpha(self.disabled and 0.5 or 1) end
        local drop = pressed and not self.disabled and -1 or 0
        self.label:SetPoint("LEFT", self.icon and 28 or 9, drop)
        self.count:SetPoint("RIGHT", -8, drop)
    end
    function row:SetActive(on)
        self.active = on and true or false
        self:Paint()
    end
    function row:SetCount(count) self.count:SetText(count) end
    if spec.onClick then row:SetScript("OnClick", spec.onClick) end
    return self:Register(row)
end

---------------------------------------------------------------- color squares, dropdowns and text boxes

-- A button with a color square. Show the color with SetColor({ r, g, b }).
-- spec: text, tooltip, tooltipBody, onClick(self, mouseButton), width, height
function Theme:CreateColorButton(parent, spec)
    local button = self:CreateButton(parent, {
        text = spec.text, width = spec.width, height = spec.height or 24, fit = true,
        tooltip = spec.tooltip, tooltipBody = spec.tooltipBody, onClick = spec.onClick,
    })
    button:RegisterForClicks("LeftButtonUp", "RightButtonUp")
    button.inset = 25
    button.label:SetJustifyH("LEFT")
    local theme = self
    button.edge = button:CreateTexture(nil, "ARTWORK", nil, 1) -- keeps a dark color visible on a dark button
    button.edge:SetColorTexture(1, 1, 1, 1)
    button.edge:SetSize(16, 16)
    button.edge:SetPoint("LEFT", 5, 0)
    button.chip = button:CreateTexture(nil, "ARTWORK", nil, 2)
    button.chip:SetColorTexture(1, 1, 1, 1)
    button.chip:SetSize(14, 14)
    button.chip:SetPoint("CENTER", button.edge)
    local Paint = button.Paint
    function button:Paint()
        Paint(self)
        Tint(self.edge, theme.color.controlText)
    end
    function button:SetColor(color) Tint(self.chip, color) end
    button:FitText()
    button:Paint()
    return button
end

-- spec: text (shown on the closed box), items() returns { { key, text }, ... } each time it opens,
-- empty (text for an empty list), onSelect(key), tooltip, tooltipBody, width, height
-- The addon sets the closed box with SetText and the marked row with dropdown.selected = key.
local ROWS, ROW_HEIGHT = 8, 22
function Theme:CreateDropdown(parent, spec)
    local theme = self
    local dropdown, popup, items, first
    local rows = {}

    local function Fill()
        first = math.max(1, math.min(first, #items - ROWS + 1))
        local shown = math.min(ROWS, #items)
        for i, row in ipairs(rows) do
            local item = items[first + i - 1]
            row:SetShown(i <= shown)
            if i <= shown then
                row.key = item.key
                row.label:SetText(item.text)
                row:SetActive(item.key == dropdown.selected)
            end
        end
        local more = #items > ROWS
        popup.note:SetShown(more or #items == 0)
        popup.note:SetText(more and ("%d to %d of %d, scroll for more"):format(first, first + shown - 1, #items) or spec.empty or "Empty")
        popup:SetSize(dropdown:GetWidth(), 8 + shown * ROW_HEIGHT + ((more or #items == 0) and 20 or 0))
    end

    local function CreatePopup()
        popup = CreateFrame("Frame", nil, dropdown)
        popup:Hide()
        popup:SetPoint("TOPLEFT", dropdown, "BOTTOMLEFT", 0, -2)
        popup:EnableMouse(true)
        popup:EnableMouseWheel(true)
        popup.fill = Sliced(popup, "BACKGROUND", 0)
        popup.line = Sliced(popup, "BORDER", 0)
        popup.note = NewText(popup, 10)
        popup.note:SetPoint("BOTTOMLEFT", 10, 7)
        function popup:Paint()
            SetArt(self.fill, "RoundFill", 8)
            SetArt(self.line, "RoundLine", 8)
            Tint(self.fill, theme.color.panel) -- solid, whatever the window's opacity
            Tint(self.line, theme.color.accent)
            SetTextColor(self.note, theme.color.panelText2)
        end
        for i = 1, ROWS do
            local row = theme:CreateRow(popup, { height = ROW_HEIGHT, onClick = function(self)
                popup:Hide()
                spec.onSelect(self.key)
            end })
            row:SetPoint("TOPLEFT", 4, -4 - (i - 1) * ROW_HEIGHT)
            row:SetWidth(dropdown:GetWidth() - 8)
            row.label:SetPoint("RIGHT", -8, 0)
            row.label:SetJustifyH("LEFT")
            rows[i] = row
        end
        popup:SetScript("OnMouseWheel", function(_, delta)
            first = first - delta
            Fill()
        end)
        -- The one game event in the library, and only while a list is open: a click elsewhere closes it.
        popup:SetScript("OnShow", function(self) self:RegisterEvent("GLOBAL_MOUSE_DOWN") end)
        popup:SetScript("OnHide", function(self) self:UnregisterEvent("GLOBAL_MOUSE_DOWN") end)
        popup:SetScript("OnEvent", function(self)
            if not self:IsMouseOver() and not dropdown:IsMouseOver() then self:Hide() end
        end)
        theme:Register(popup)
        dropdown.popup = popup
    end

    dropdown = self:CreateButton(parent, {
        text = spec.text or "", width = spec.width or 180, height = spec.height or 24,
        tooltip = spec.tooltip, tooltipBody = spec.tooltipBody,
        onClick = function(self)
            if popup and popup:IsShown() then return popup:Hide() end
            if not popup then CreatePopup() end
            items, first = spec.items(), 1
            for i, item in ipairs(items) do
                if item.key == self.selected then first = i - ROWS + 1 end
            end
            popup:SetFrameLevel(self:GetFrameLevel() + 50)
            Fill()
            popup:Show()
        end,
    })
    dropdown.inset = 10
    dropdown.label:SetJustifyH("LEFT")
    dropdown.arrow = dropdown:CreateTexture(nil, "ARTWORK")
    dropdown.arrow:SetSize(12, 12)
    dropdown.arrow:SetPoint("RIGHT", -8, 0)
    SetArt(dropdown.arrow, "Arrow")
    local Paint = dropdown.Paint
    function dropdown:Paint()
        Paint(self)
        Tint(self.arrow, self.disabled and theme.color.textDisabled or theme.color.controlText)
    end
    dropdown:HookScript("OnHide", function() if popup then popup:Hide() end end)
    dropdown:SetSpace(24)
    return dropdown
end

-- A box to type in. spec: width, height, letters (the most it takes), onChange(text) while the player types, onEnter(text), onEscape()
function Theme:CreateField(parent, spec)
    local theme = self
    local field = CreateFrame("EditBox", nil, parent)
    field:SetSize(spec.width or 160, spec.height or 24)
    field:SetFont(FONT, 11, "")
    field:SetTextInsets(8, 8, 0, 0)
    field:SetAutoFocus(false)
    if spec.letters then field:SetMaxLetters(spec.letters) end
    AddSurface(field)
    function field:Paint()
        local color = theme.color
        PaintSurface(self, theme, color.controlPressed, self.hover and color.outlineHover or color.outline, 1)
        SetTextColor(self, color.controlText)
    end
    field:SetScript("OnEnter", function(self) self.hover = true self:Paint() end)
    field:SetScript("OnLeave", function(self) self.hover = false self:Paint() end)
    field:SetScript("OnEditFocusGained", function(self)
        self.focused = true
        self:HighlightText()
        self:Paint()
    end)
    field:SetScript("OnEditFocusLost", function(self)
        self.focused = false
        self:HighlightText(0, 0)
        self:Paint()
    end)
    field:SetScript("OnTextChanged", function(self, byPlayer)
        if byPlayer and spec.onChange then spec.onChange(self:GetText()) end
    end)
    field:SetScript("OnEnterPressed", function(self) if spec.onEnter then spec.onEnter(self:GetText()) end end)
    field:SetScript("OnEscapePressed", function(self)
        self:ClearFocus()
        if spec.onEscape then spec.onEscape() end
    end)
    return self:Register(field)
end

---------------------------------------------------------------- tabs

-- spec: tabs = { { key, text, icon or atlas, tooltip, tooltipBody }, ... }, selected (a key), onSelect(key), height
-- Tabs are as wide as their text. bar:Select(key) changes the tab from code and doesn't call onSelect.
function Theme:CreateTabs(parent, spec)
    local bar = CreateFrame("Frame", nil, parent)
    local height = spec.height or 26
    bar.tabs, bar.selected = {}, spec.selected or spec.tabs[1].key
    bar.rule = bar:CreateTexture(nil, "BACKGROUND")
    bar.rule:SetColorTexture(1, 1, 1, 1)
    bar.rule:SetHeight(1)
    bar.rule:SetPoint("BOTTOMLEFT")
    bar.rule:SetPoint("BOTTOMRIGHT")
    local theme, x = self, 0
    function bar:Paint()
        Tint(self.rule, theme.color.metal, math.max(0.35, theme.style.divider))
    end
    function bar:Select(key)
        self.selected = key
        for _, tab in ipairs(self.tabs) do tab:Paint() end
    end

    for i, info in ipairs(spec.tabs) do
        local tab = CreateFrame("Button", nil, bar)
        bar.tabs[i], tab.theme, tab.key = tab, self, info.key
        AddSurface(tab)
        tab.glow = tab:CreateTexture(nil, "BORDER", nil, 2)
        tab.glow:SetPoint("TOPLEFT", 1, -1)
        tab.glow:SetPoint("BOTTOMRIGHT", -1, 0)
        tab.flat = true
        SetArt(tab.glow, "TabGlow")
        tab.shine = tab:CreateTexture(nil, "ARTWORK", nil, 1)
        tab.shine:SetPoint("BOTTOMLEFT", 0, -6)
        tab.shine:SetPoint("BOTTOMRIGHT", 0, -6)
        tab.shine:SetHeight(14)
        SetArt(tab.shine, "TabLine")
        tab.under = tab:CreateTexture(nil, "ARTWORK", nil, 2)
        tab.under:SetColorTexture(1, 1, 1, 1)
        tab.under:SetPoint("BOTTOMLEFT", 2, 0)
        tab.under:SetPoint("BOTTOMRIGHT", -2, 0)
        tab.under:SetHeight(2)
        tab.label = NewText(tab, 12)
        tab.label:SetText(info.text)
        local hasIcon = info.icon or info.atlas
        if hasIcon then
            tab.icon = tab:CreateTexture(nil, "ARTWORK")
            tab.icon:SetSize(16, 16)
            tab.icon:SetPoint("LEFT", 10, 0)
            if info.atlas then tab.icon:SetAtlas(info.atlas) else tab.icon:SetTexture(info.icon) end
        end
        local width = math.ceil(tab.label:GetStringWidth()) + (hasIcon and 43 or 24)
        tab:SetSize(width, height)
        tab:SetPoint("BOTTOMLEFT", x, 0)
        x = x + width + 4
        AddStates(tab)
        tab:SetTooltip(info.tooltip, info.tooltipBody)

        function tab:Paint()
            local style, color = theme.style, theme.color
            local active = bar.selected == self.key
            PaintSurface(self, theme, color.panel, color.border, 0, false, active and style.tabGlow > 0)
            if active then
                local over = self.hover and not self.pressed and not self.disabled
                Tint(self.fill, over and color.controlHover or color.panel, (over or style.tabGlow > 0) and 1 or 0)
            else
                Tint(self.fill, self.pressed and color.controlPressed or color.controlHover, not self.disabled and (self.hover or self.pressed) and 1 or 0)
            end
            local lit = active and style.tabGlow > 0 and not self.disabled
            self.glow:SetShown(lit)
            self.shine:SetShown(lit)
            -- A thin line under the pointer, a thick one under the selected tab.
            self.under:SetShown(active or self.hover and not self.disabled or false)
            self.under:SetHeight(active and 3 or 1)
            self.label:SetPoint("LEFT", hasIcon and 31 or 12, self.pressed and not self.disabled and -1 or 0)
            Tint(self.glow, color.rich, style.tabGlow)
            Tint(self.shine, color.accent, style.tabGlow)
            Tint(self.under, self.disabled and color.textDisabled or color.accentHover)
            SetTextColor(self.label, self.disabled and color.textDisabled or self.hover and color.controlText or active and style.tabGlow > 0 and color.panelText or active and color.text or color.text2)
        end
        tab:SetScript("OnClick", function(self)
            if bar.selected == self.key then return end
            bar:Select(self.key)
            if spec.onSelect then spec.onSelect(self.key) end
        end)
        self:Register(tab)
    end
    bar:SetSize(math.max(1, x - 4), height)
    return self:Register(bar)
end

---------------------------------------------------------------- sliders

-- One row: name, a thin track with a handle, and the value. Dragging starts on the track.
-- spec: text, min, max, step, value, default (adds a small arrow that goes back to it), suffix, field (adds a box to type in), tooltip, tooltipBody, onChange(value), width, height
local NAME_W, VALUE_W, HANDLE, RESET_W = 50, 30, 13, 18
function Theme:CreateSlider(parent, spec)
    local low, high, step = spec.min or 0, spec.max or 100, spec.step or 1
    local theme = self
    local slider = CreateFrame("Button", nil, parent)
    slider.theme, slider.flat = self, true
    slider:SetSize(spec.width or 180, spec.height or 20)
    slider:SetMotionScriptsWhileDisabled(true)
    slider:EnableMouseWheel(true)
    AddSurface(slider)
    slider.label = NewText(slider, 11)
    slider.label:SetPoint("LEFT")
    slider.label:SetText(spec.text or "")
    slider.number = NewText(slider, 11)
    slider.number:SetPoint("RIGHT", spec.default and -RESET_W or 0, 0)
    local left = math.max(NAME_W, math.ceil(slider.label:GetStringWidth()) + 14)
    local right = (spec.field and 8 or VALUE_W + (spec.suffix and 8 or 0)) + (spec.default and RESET_W or 0)

    local function Part(name, height, level)
        local part = slider:CreateTexture(nil, "ARTWORK", nil, level)
        part:SetHeight(height)
        slider[name] = part
        return part
    end
    local track, level = Part("track", 3, 0), Part("level", 3, 1)
    track:SetColorTexture(1, 1, 1, 1)
    level:SetColorTexture(1, 1, 1, 1)
    track:SetPoint("LEFT", left, 0)
    track:SetPoint("RIGHT", -right, 0)
    level:SetPoint("LEFT", track)
    local handle, core = Part("handle", HANDLE, 2), Part("core", HANDLE, 3)
    handle:SetWidth(HANDLE)
    core:SetWidth(HANDLE)
    core:SetPoint("CENTER", handle)
    SetArt(core, "GemCore")
    AddStates(slider)
    slider:SetTooltip(spec.tooltip, spec.tooltipBody)

    local function Room() return math.max(1, slider:GetWidth() - left - right - HANDLE) end
    local function Round(value)
        value = low + math.floor((value - low) / step + 0.5) * step
        value = math.floor(value * 1000 + 0.5) / 1000 -- hides float noise such as 0.30000000000000004
        return math.max(low, math.min(high, value))
    end
    local function ShowValue()
        slider.number:SetText(slider.value .. (spec.suffix or ""))
        if slider.field and not slider.field:HasFocus() then slider.field:SetText(tostring(slider.value)) end
        local x = HANDLE / 2 + Room() * (slider.value - low) / math.max(high - low, 0.001)
        handle:SetPoint("CENTER", track, "LEFT", x, 0)
        level:SetWidth(x)
        -- Dim while there is nothing to go back to.
        if slider.reset then slider.reset:SetUsable(slider.value ~= spec.default and not slider.disabled) end
    end
    -- Moves the slider and tells the addon, for changes the player made.
    local function Choose(value)
        value = Round(value)
        if value == slider.value then return end
        slider.value = value
        ShowValue()
        if spec.onChange then spec.onChange(value) end
    end
    slider.Choose = function(_, value) Choose(value) end
    if spec.default then
        slider.reset = theme:CreateButton(slider, {
            kind = "text", icon = lib.media .. "Reset", plainIcon = true, width = 16, height = 16,
            onClick = function() Choose(spec.default) end,
        })
        slider.reset.icon:SetSize(12, 12)
        slider.reset:SetPoint("RIGHT", 2, 0)
    end

    -- Where the pointer is on the track, 0 to 1. Outside the track the result is below 0 or above 1.
    local function Pointer()
        local x = GetCursorPosition() / slider:GetEffectiveScale() - slider:GetLeft()
        return (x - left - HANDLE / 2) / Room()
    end
    local function Follow() Choose(low + (high - low) * math.max(0, math.min(1, Pointer()))) end
    local function Drop(self) self:SetScript("OnUpdate", nil) end
    slider:HookScript("OnMouseDown", function(self, mouse)
        if self.disabled then return end
        if mouse ~= "LeftButton" then return end
        local at, slack = Pointer(), HANDLE / Room()
        if at < -slack or at > 1 + slack then return end -- on the name or the value
        Follow()
        -- Runs only while the mouse button is down.
        self:SetScript("OnUpdate", function()
            if IsMouseButtonDown("LeftButton") then Follow() else Drop(self) end
        end)
    end)
    slider:HookScript("OnMouseUp", Drop)
    slider:HookScript("OnHide", Drop)
    slider:SetScript("OnSizeChanged", ShowValue)

    function slider:Paint()
        local style, color = theme.style, theme.color
        local off = self.disabled
        local lit = not off and (self.hover or self.pressed)
        PaintSurface(self, theme, color.controlHover, color.outline, 0)
        Tint(self.fill, color.controlHover, 0)
        self.shadow:Hide()
        SetArt(handle, style.handle == "Gem" and "GemEdge" or "Dot")
        core:SetShown(style.handle == "Gem")
        local knob = off and color.textDisabled or lit and color.text or style.metalText and color.heading or color.text
        Tint(handle, knob)
        Tint(core, off and color.textDisabled or style.gem and color[style.gem] or knob)
        Tint(track, off and color.textDisabled or color.outline, 0.55)
        Tint(level, off and color.textDisabled or lit and color.accentHover or color.accent)
        SetTextColor(self.label, off and color.textDisabled or color.text)
        SetTextColor(self.number, off and color.textDisabled or color.text)
        if self.field then self.field:Paint() end
    end
    -- Sets the value from code. Doesn't call onChange.
    function slider:SetNumber(value)
        self.value = Round(value)
        ShowValue()
    end
    function slider:SetUsable(on)
        self.disabled, self.pressed = not on, false
        self:SetEnabled(on and true or false)
        Drop(self)
        ShowValue()
        if self.field then
            self.field:ClearFocus()
            self.field:SetEnabled(on and true or false)
        end
        self:Paint()
    end

    if spec.field then
        local field = CreateFrame("EditBox", nil, slider)
        slider.field = field
        field:SetSize(44, spec.height or 20)
        field:SetPoint("LEFT", slider, "RIGHT", 6, 0)
        field:SetFont(FONT, 11, "")
        field:SetJustifyH("CENTER")
        field:SetAutoFocus(false)
        field:SetMaxLetters(8)
        AddSurface(field)
        slider.number:Hide()
        function field:Paint()
            local color = theme.color
            self.disabled = slider.disabled
            local line, alpha = color.outline, 1 -- outlined in every style, so it reads as a box to type in
            if self.disabled then line, alpha = color.textDisabled, 1 end
            if self.hover and not self.disabled then line, alpha = color.outlineHover, 1 end
            PaintSurface(self, theme, self.disabled and color.controlDisabled or color.controlPressed, line, alpha)
            SetTextColor(self, self.disabled and color.textDisabled or color.controlText)
        end
        field:SetScript("OnEnter", function(self) self.hover = true self:Paint() end)
        field:SetScript("OnLeave", function(self) self.hover = false self:Paint() end)
        field:SetScript("OnEditFocusGained", function(self)
            self.focused = true
            self:HighlightText()
            self:Paint()
        end)
        field:SetScript("OnEditFocusLost", function(self)
            self.focused = false
            self:HighlightText(0, 0)
            self:SetText(tostring(slider.value)) -- what wasn't confirmed with Enter is dropped
            self:Paint()
        end)
        field:SetScript("OnEnterPressed", function(self)
            local value = tonumber(self:GetText())
            if value then Choose(value) end
            self:ClearFocus()
        end)
        field:SetScript("OnEscapePressed", function(self) self:ClearFocus() end)
    end

    slider:SetScript("OnMouseWheel", function(self, delta)
        if not self.disabled then Choose(self.value + delta * step) end
    end)
    slider:SetNumber(spec.value or low)
    return self:Register(slider)
end

---------------------------------------------------------------- windows

-- spec: name (global frame name), parent (UIParent if left out, false for none), title, icon, width, height, strata, escape (Escape closes it, needs a name), onClose
-- Without a title the window has no header and no close button. Put content in window.content.
function Theme:CreateWindow(spec)
    local theme = self
    local parent = spec.parent
    if parent == nil then parent = UIParent end
    local window = CreateFrame("Frame", spec.name, parent or nil)
    window:Hide()
    window:SetSize(spec.width or 400, spec.height or 300)
    window:SetPoint("CENTER")
    window:SetFrameStrata(spec.strata or "HIGH")
    window:SetToplevel(true)
    window:SetClampedToScreen(true)
    window:EnableMouse(true)
    window.fill = Sliced(window, "BACKGROUND", -8)
    window.glow = window:CreateTexture(nil, "BACKGROUND", nil, -7)
    window.glow:SetPoint("TOPLEFT", 4, -4)
    window.glow:SetPoint("BOTTOMRIGHT", -4, 4)
    SetArt(window.glow, "Glow")
    window.line = Sliced(window, "BORDER", 1)
    window.inner = Sliced(window, "BORDER", 0)
    -- The ornaments: a cut gem in the middle of the top and bottom edge, and curls in the corners.
    window.gems, window.corners = {}, {}
    for i, point in ipairs({ "TOP", "BOTTOM" }) do
        local edge = window:CreateTexture(nil, "OVERLAY", nil, 1)
        edge:SetPoint("CENTER", window, point, 0, i == 1 and -1 or 1)
        SetArt(edge, "GemEdge")
        local core = window:CreateTexture(nil, "OVERLAY", nil, 2)
        core:SetPoint("CENTER", edge)
        SetArt(core, "GemCore")
        window.gems[i] = { edge = edge, core = core }
    end
    for i, point in ipairs({ "TOPLEFT", "TOPRIGHT", "BOTTOMLEFT", "BOTTOMRIGHT" }) do
        local corner = window:CreateTexture(nil, "BORDER", nil, 2)
        local right, bottom = i % 2 == 0, i > 2
        corner:SetSize(44, 44)
        corner:SetPoint(point)
        SetArt(corner, "Filigree")
        corner:SetTexCoord(right and 1 or 0, right and 0 or 1, bottom and 1 or 0, bottom and 0 or 1)
        window.corners[i] = corner
    end
    window.content = CreateFrame("Frame", nil, window)
    window.content:SetPoint("TOPLEFT", 14, spec.title and -42 or -14)
    window.content:SetPoint("BOTTOMRIGHT", -14, 14)

    if spec.title then
        local header = CreateFrame("Frame", nil, window)
        window.header = header
        header:SetPoint("TOPLEFT", 6, -6)
        header:SetPoint("TOPRIGHT", -6, -6)
        header:SetHeight(28)
        header:EnableMouse(true)
        header:RegisterForDrag("LeftButton")
        window:SetMovable(true)
        header:SetScript("OnDragStart", function() window:StartMoving() end)
        header:SetScript("OnDragStop", function() window:StopMovingOrSizing() end)
        header.title = NewText(header, 14)
        if spec.icon then
            header.icon = header:CreateTexture(nil, "ARTWORK")
            header.icon:SetSize(20, 20)
            header.icon:SetPoint("LEFT", 8, 0)
            header.icon:SetTexture(spec.icon)
        end
        header.title:SetPoint("LEFT", spec.icon and 34 or 8, 0)
        header.title:SetText(spec.title)
        header.rule = header:CreateTexture(nil, "ARTWORK")
        header.rule:SetColorTexture(1, 1, 1, 1)
        header.rule:SetHeight(1)
        header.rule:SetPoint("BOTTOMLEFT", 2, 0)
        header.rule:SetPoint("BOTTOMRIGHT", -2, 0)
        window.close = theme:CreateButton(header, {
            icon = lib.media .. "Close", plainIcon = true, width = 20, height = 20,
            onClick = function()
                window:Hide()
                if spec.onClose then spec.onClose() end
            end,
        })
        window.close:SetPoint("RIGHT", -5, 0)
    end

    function window:Paint()
        local style, color = theme.style, theme.color
        SetArt(self.fill, style.fillArt, 16)
        SetArt(self.line, style.lineArt, 16)
        SetArt(self.inner, style.innerArt or "WindowCutInner", 16)
        Tint(self.fill, color.window, theme.look.opacity)
        Tint(self.glow, color.glow, style.glowAlpha * theme.look.opacity)
        Tint(self.line, color.metal)
        Tint(self.inner, color.metal, style.inner)
        for _, gem in ipairs(self.gems) do
            gem.edge:SetShown(style.gem ~= nil)
            gem.core:SetShown(style.gem ~= nil)
            if style.gem then
                gem.edge:SetSize(style.gemSize, style.gemSize)
                gem.core:SetSize(style.gemSize, style.gemSize)
                Tint(gem.edge, color.metal)
                Tint(gem.core, color[style.gem])
            end
        end
        for _, corner in ipairs(self.corners) do
            corner:SetShown(style.filigree or false)
            Tint(corner, color.metal)
        end
        if self.header then
            SetTextColor(self.header.title, color.text)
            Tint(self.header.rule, color.metal, style.divider)
        end
    end
    if spec.escape and spec.name then tinsert(UISpecialFrames, spec.name) end
    return self:Register(window)
end

---------------------------------------------------------------- tooltips

-- One tooltip per theme, made when first needed. Widgets call these from OnEnter and OnLeave.
function Theme:ShowTooltip(owner)
    if not owner.tipTitle then return end
    local theme, tip = self, self.tooltip
    if not tip then
        tip = CreateFrame("Frame", nil, UIParent)
        tip:SetFrameStrata("TOOLTIP")
        tip:SetClampedToScreen(true)
        tip.fill = Sliced(tip, "BACKGROUND", 0)
        tip.line = Sliced(tip, "BORDER", 0)
        tip.title = NewText(tip, 12)
        tip.title:SetPoint("TOPLEFT", 10, -9)
        tip.body = NewText(tip, 11)
        tip.body:SetPoint("TOPLEFT", tip.title, "BOTTOMLEFT", 0, -5)
        tip.body:SetJustifyH("LEFT")
        tip.body:SetWordWrap(true)
        function tip:Paint()
            local color = theme.color
            SetArt(self.fill, "RoundFill", 8)
            SetArt(self.line, "RoundLine", 8)
            Tint(self.fill, color.window, 0.97) -- always readable, whatever the window's opacity
            Tint(self.line, color.outline)
            SetTextColor(self.title, color.text)
            SetTextColor(self.body, color.text2)
        end
        self.tooltip = self:Register(tip)
    end
    tip.owner = owner
    tip.title:SetText(owner.tipTitle)
    tip.body:SetWidth(0)
    tip.body:SetText(owner.tipBody or "")
    local width = math.min(240, math.max(tip.title:GetStringWidth(), tip.body:GetStringWidth()) + 1)
    tip.body:SetWidth(width)
    local height = 18 + tip.title:GetStringHeight()
    if owner.tipBody then height = height + 5 + tip.body:GetStringHeight() end
    tip:SetSize(math.max(width, tip.title:GetStringWidth()) + 20, height)
    tip:ClearAllPoints()
    tip:SetPoint("BOTTOM", owner, "TOP", 0, 6)
    tip:Show()
end

function Theme:HideTooltip(owner)
    if self.tooltip and self.tooltip.owner == owner then self.tooltip:Hide() end
end
