-- Housemate: minimap button. Left-click opens the window; drag to move it
-- around the minimap edge; the spot is saved. No library needed.

local _, ns = ...
local T = ns.Theme
local Mini = {}
ns.MinimapButton = Mini

local ICON = ns.Theme.MEDIA .. "housemate_64" -- Housemate's own icon (Media/housemate_64.tga)

local function place(btn, angle)
    local r = (Minimap:GetWidth() / 2) + 6
    btn:ClearAllPoints()
    btn:SetPoint("CENTER", Minimap, "CENTER", math.cos(angle) * r, math.sin(angle) * r)
end

function Mini.Create()
    if Mini.button or not Minimap then return end
    local saved = ns.App.saved or {}
    saved.minimap = saved.minimap or { angle = math.rad(200), hide = false }
    local opts = saved.minimap
    if opts.hide then return end

    local b = CreateFrame("Button", "HousemateMinimapButton", Minimap)
    b:SetSize(32, 32)
    b:SetFrameStrata("MEDIUM")
    b:SetFrameLevel(Minimap:GetFrameLevel() + 8)
    b:RegisterForClicks("LeftButtonUp", "RightButtonUp")
    b:RegisterForDrag("LeftButton")

    local bg = b:CreateTexture(nil, "BACKGROUND")
    bg:SetSize(24, 24); bg:SetPoint("CENTER")
    bg:SetTexture("Interface\\Minimap\\UI-Minimap-Background")
    local icon = b:CreateTexture(nil, "ARTWORK")
    icon:SetSize(24, 24); icon:SetPoint("CENTER", 0, 1)
    icon:SetTexture(ICON)
    local border = b:CreateTexture(nil, "OVERLAY")
    border:SetSize(54, 54); border:SetPoint("TOPLEFT")
    border:SetTexture("Interface\\Minimap\\MiniMap-TrackingBorder")
    b:SetHighlightTexture("Interface\\Minimap\\UI-Minimap-ZoomButton-Highlight")

    b:SetScript("OnClick", function() if ns.Browser then ns.Browser.Toggle() end end)
    b:SetScript("OnEnter", function(self)
        GameTooltip:SetOwner(self, "ANCHOR_LEFT")
        GameTooltip:SetText("Housemate")
        GameTooltip:AddLine("Click to open", 0.8, 0.8, 0.8)
        GameTooltip:AddLine("Drag to move", 0.8, 0.8, 0.8)
        GameTooltip:Show()
    end)
    b:SetScript("OnLeave", GameTooltip_Hide)
    b:SetScript("OnDragStart", function(self)
        self:SetScript("OnUpdate", function()
            local mx, my = Minimap:GetCenter()
            local cx, cy = GetCursorPosition()
            local scale = Minimap:GetEffectiveScale()
            opts.angle = math.atan2(cy / scale - my, cx / scale - mx)
            place(self, opts.angle)
        end)
    end)
    b:SetScript("OnDragStop", function(self) self:SetScript("OnUpdate", nil) end)
    place(b, opts.angle or math.rad(200))
    Mini.button = b
end

-- Blizzard's addon menu on the minimap (when this client has it).
function Housemate_OnAddonCompartmentClick()
    if ns.Browser then ns.Browser.Toggle() end
end
