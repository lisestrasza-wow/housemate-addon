-- LiseUI: the Appearance settings. Theme and colors, shown and saved right away.
-- Copyright (c) 2026 Lise. All Rights Reserved.
local lib = LibStub("LibLiseUI-1.0")
if not lib.loading then return end -- another copy of the library is in charge
lib.loading = nil -- this is the last file

local Theme = lib.Theme
local BUILT_IN = "|" -- starts the key of a built-in theme in the list. Names of saved themes never have it.
local UNSAVED = 0 -- the key of the look that was left without saving. Saved themes have their name as key.
-- the field of the look, its label, and the name in theme.color that shows it
local COLORS = {
    { "window", "Background", "window" }, { "text", "Text", "text" },
    { "panel", "Button Background", "control" }, { "buttonText", "Button Text", "controlText" },
    { "accent", "Accent", "accent" }, { "border", "Border", "metal" },
}

local function ToHex(r, g, b)
    return ("#%02X%02X%02X"):format(math.floor(r * 255 + 0.5), math.floor(g * 255 + 0.5), math.floor(b * 255 + 0.5))
end

-- True when a look has more than a style, so there is something to save or reset.
local function HasColors(look)
    for field in pairs(look) do
        if field ~= "style" then return true end
    end
    return false
end

local function Same(a, b)
    for _, look in ipairs({ a, b }) do
        for field in pairs(look) do
            if a[field] ~= b[field] then return false end
        end
    end
    return true
end

-- spec: store (the table given to theme:LoadStore), canPick() returns false when the game's color picker can't show now
-- The frame has a fixed size, so the addon only places it.
function Theme:CreateAppearance(parent, spec)
    local theme, store = self, spec.store
    local frame = CreateFrame("Frame", nil, parent)
    frame:SetSize(320, 260)
    local Refresh, Picker, Undo, unsaved, mode

    local function Section(title, y)
        local section = theme:CreateSection(frame, title)
        section:SetPoint("TOPLEFT", 0, -y)
        section:SetWidth(320)
    end
    local function Text(size, color)
        local text = theme:CreateText(frame, size, color)
        text:SetJustifyH("LEFT")
        text:SetJustifyV("TOP")
        text:SetWordWrap(true)
        return text
    end

    local function Change()
        theme:SetLook(store.look)
        Refresh()
    end
    local function IsSaved()
        if store.selected then return Same(store.saved[store.selected], store.look) end
        return not HasColors(store.look)
    end
    -- Another theme takes over. A look that was never saved stays in the list until the game restarts or reloads.
    local function Switch(look, name)
        if not IsSaved() then unsaved = theme:CleanLook(store.look) end
        store.look, store.selected = theme:CleanLook(look), name
        Change()
    end

    ------------------------------------------------ themes

    -- One list: the built-in themes first, then the player's own by name. store.selected is nil for a built-in one.
    Section("Theme", 0)
    local list = theme:CreateDropdown(frame, {
        width = 320,
        items = function()
            local items = {}
            for name in pairs(store.saved) do items[#items + 1] = { key = name, text = name } end
            table.sort(items, function(a, b) return a.key:lower() < b.key:lower() end)
            if unsaved and not Same(unsaved, store.look) then
                items[#items + 1] = { key = UNSAVED, text = "Last Unsaved Theme" }
            end
            for i, key in ipairs(lib.styleOrder) do
                table.insert(items, i, { key = BUILT_IN .. key, text = lib.styles[key].name })
            end
            return items
        end,
        onSelect = function(key)
            if key == UNSAVED then
                Switch(unsaved)
            elseif key:sub(1, 1) == BUILT_IN then
                Switch({ style = key:sub(2) })
            else
                Switch(store.saved[key], key)
            end
        end,
    })
    list:SetPoint("TOPLEFT", 0, -20)

    -- One row with the actions. While a theme gets its name, or before it is deleted, the row asks for that instead.
    local actions, naming, asking = CreateFrame("Frame", nil, frame), CreateFrame("Frame", nil, frame), CreateFrame("Frame", nil, frame)
    for _, row in ipairs({ actions, naming, asking }) do
        row:SetPoint("TOPLEFT", 0, -50)
        row:SetSize(320, 24)
    end
    local status = Text(10, "text2")
    status:SetPoint("TOPLEFT", 0, -79)
    status:SetSize(320, 14)

    local field, confirm
    local function CleanName(text) return strtrim((text:gsub("|", ""))) end
    local function SetMode(name)
        mode = name
        actions:SetShown(not mode)
        naming:SetShown(mode == "save" or mode == "rename")
        asking:SetShown(mode == "delete")
        if naming:IsShown() then
            field:SetText(store.selected or "")
            field:SetFocus()
        else
            field:ClearFocus()
        end
        Refresh()
    end
    local function IsBuiltIn(name)
        for _, style in pairs(lib.styles) do
            if style.name:lower() == name:lower() then return true end
        end
        return false
    end
    -- Says what the name would do, before the player confirms it.
    local function CheckName()
        local name = CleanName(field:GetText() or "")
        local taken = store.saved[name] ~= nil
        local text, message, usable = "Save", "Type a name for this theme.", name ~= ""
        if IsBuiltIn(name) then
            message, usable = "That's a built-in theme. Pick another name.", false
        elseif mode == "rename" then
            text, message = "Rename", "Type a new name."
            if taken and name ~= store.selected then message, usable = "Another theme has that name.", false end
        elseif taken then
            text = "Replace"
            message = name == store.selected and "Saves your changes to this theme." or "Replaces the theme with that name."
        end
        confirm:SetText(text)
        confirm:SetUsable(usable)
        status:SetText(message)
        return usable and name or nil
    end
    local function Confirm()
        local name = CheckName()
        if not name then return end
        if mode == "rename" then
            local look = store.saved[store.selected]
            store.saved[store.selected] = nil
            store.saved[name] = look
        else
            store.saved[name] = theme:CleanLook(store.look)
        end
        store.selected = name
        SetMode()
    end
    local function Leave() SetMode() end

    local function Action(row, text, x, width, onClick, kind)
        local button = theme:CreateButton(row, { text = text, kind = kind, width = width, height = 24, fit = true, onClick = onClick })
        button:SetPoint("TOPLEFT", x, 0)
        return button
    end
    Action(actions, "Save", 0, 77, function() SetMode("save") end)
    local rename = Action(actions, "Rename", 81, 77, function() SetMode("rename") end)
    local delete = Action(actions, "Delete", 162, 77, function() SetMode("delete") end)
    -- Undoes the changes to the theme in the list, built-in or saved.
    local reset = Action(actions, "Reset", 243, 77, function()
        if store.selected then Switch(store.saved[store.selected], store.selected) else Switch({ style = store.look.style }) end
    end)
    reset:SetTooltip("Reset", "Undoes your color changes to this theme.")
    field = theme:CreateField(naming, { width = 176, letters = 24, onChange = function() CheckName() end, onEnter = Confirm, onEscape = Leave })
    field:SetPoint("TOPLEFT")
    confirm = Action(naming, "Save", 180, 68, Confirm, "primary")
    Action(naming, "Cancel", 252, 68, Leave)
    local question = theme:CreateText(asking, 11)
    question:SetPoint("LEFT")
    question:SetWidth(176)
    question:SetJustifyH("LEFT")
    Action(asking, "Delete", 180, 68, function()
        store.saved[store.selected] = nil
        store.selected = nil
        SetMode()
    end, "danger")
    Action(asking, "Keep", 252, 68, Leave)

    ------------------------------------------------ colors

    -- The game's own color picker. It undoes the change on Cancel, on Escape and on a click outside it.
    local function Pick(target, shown)
        if spec.canPick and not spec.canPick() then return end
        local before, start, opening = theme:CleanLook(store.look), theme.color[shown], true
        local startHex, startOpacity = ToHex(start[1], start[2], start[3]), theme.look.opacity
        local function Picked()
            if opening then return end
            local hex = ToHex(ColorPickerFrame:GetColorRGB())
            -- Okay without a change must not turn the style's own color into a fixed one.
            store.look[target] = hex ~= startHex and hex or before[target]
            if target == "accent" and hex ~= startHex then store.look.accentHover = nil end
            if target == "window" then
                local opacity = math.floor(ColorPickerFrame:GetColorAlpha() * 100 + 0.5) / 100
                opacity = math.max(0.3, math.min(1, opacity))
                if opacity ~= startOpacity then
                    store.look.opacity = opacity < 1 and opacity or nil
                else
                    store.look.opacity = before.opacity
                end
            end
            Change()
        end
        Picker = Picked
        function Undo()
            store.look = before
            Change()
        end
        ColorPickerFrame:SetupColorPickerAndShow({
            r = start[1], g = start[2], b = start[3],
            hasOpacity = target == "window", opacity = startOpacity,
            swatchFunc = Picked, opacityFunc = target == "window" and Picked or nil,
            cancelFunc = Undo,
        })
        opening = false
    end

    Section("Colors", 102)
    local squares = {}
    for i, info in ipairs(COLORS) do
        local key = info[1]
        squares[key] = theme:CreateColorButton(frame, {
            text = info[2], width = 158, height = 26,
            tooltip = info[2] .. (key == "window" and " and Opacity" or ""),
            tooltipBody = "Click to pick a color. Right-click goes back to the theme's own one.",
            onClick = function(_, mouse)
                if mouse ~= "RightButton" then return Pick(key, info[3]) end
                store.look[key] = nil
                if key == "accent" then store.look.accentHover = nil end
                if key == "window" then store.look.opacity = nil end
                Change()
            end,
        })
        squares[key]:SetPoint("TOPLEFT", (i - 1) % 2 * 162, -122 - math.floor((i - 1) / 2) * 30)
    end
    local note = Text(11, "notice")
    note:SetPoint("TOPLEFT", 0, -216)
    note:SetSize(320, 44)

    function Refresh()
        local selected, saved = store.selected, IsSaved()
        local style = theme.style.name
        list.selected = selected or BUILT_IN .. theme.look.style
        list:SetText((selected or style) .. (saved and "" or " (Changed)"))
        rename:SetUsable(selected ~= nil)
        delete:SetUsable(selected ~= nil)
        reset:SetUsable(not saved)
        question:SetText(selected and "Delete " .. selected .. "?" or "")
        if naming:IsShown() then
            CheckName()
        else
            status:SetText(not mode and not saved and (selected and "Save keeps your changes." or "Save gives this theme a name.") or "")
        end
        for _, info in ipairs(COLORS) do squares[info[1]]:SetColor(theme.color[info[3]]) end
        -- The two notes that matter most, which is what fits.
        local lines = {}
        for i, problem in ipairs(theme:CheckLook()) do
            if i <= 2 then lines[i] = "! " .. problem.message end
        end
        note:SetText(#lines > 0 and table.concat(lines, "\n") or "Text and buttons are easy to read with these colors.")
    end

    frame:SetScript("OnShow", function() SetMode() end)
    frame:SetScript("OnHide", function()
        -- Closing the settings closes our picker too, but not one that another addon opened.
        if Picker and ColorPickerFrame:IsShown() and ColorPickerFrame.swatchFunc == Picker then
            Undo()
            ColorPickerFrame:Hide()
        end
        Picker = nil
    end)
    SetMode()
    return frame
end
