-- Housemate: the Settings window. Appearance (theme, saved themes, colors) comes
-- ready-made from LiseUI and saves itself in HousemateDB.appearance. Maps and Event Times are ours.

local _, ns = ...
local Settings = {}
ns.Settings = Settings

local window

-- browser: the main window. Settings opens over its right side, so the catalog
-- stays in view while you try colors, and closes with it.
function Settings.Toggle(browser)
    if window and window:IsShown() then return window:Hide() end
    if not window then
        -- HIGH: the game's color picker has to open above it
        window = ns.theme:CreateWindow({
            name = "HousemateSettings", parent = browser, title = "Settings",
            icon = ns.Theme.MEDIA .. "housemate_64", width = 348, height = 464, strata = "HIGH",
        })
        window:SetFrameLevel(600)
        window:ClearAllPoints()
        window:SetPoint("TOPRIGHT", browser, "TOPRIGHT", -16, -60)
        ns.theme:CreateAppearance(window.content, { store = ns.App.saved.appearance }):SetPoint("TOPLEFT")
        local section = ns.theme:CreateSection(window.content, "Maps")
        section:SetPoint("TOPLEFT", 0, -266); section:SetWidth(320)
        ns.theme:CreateToggle(window.content, {
            text = "Vendors on Map", checked = ns.MapVendors.On(), width = 320,
            tooltip = "Vendors on Map", tooltipBody = "Shows vendors with decor you don't have yet on zone and city maps.",
            onChange = function(on) ns.MapVendors.On(on) end,
        }):SetPoint("TOPLEFT", 0, -290)
        ns.theme:CreateToggle(window.content, {
            text = "Vendors on Minimap", checked = ns.MinimapVendors.On(), width = 320,
            tooltip = "Vendors on Minimap", tooltipBody = "Shows vendors near you with decor you don't have yet.",
            onChange = function(on) ns.MinimapVendors.On(on) end,
        }):SetPoint("TOPLEFT", 0, -318)
        local clock = ns.theme:CreateSection(window.content, "Event Times")
        clock:SetPoint("TOPLEFT", 0, -356); clock:SetWidth(320)
        ns.theme:CreateToggle(window.content, {
            text = "Realm Time", checked = ns.Events.UseRealmTime(), width = 320,
            tooltip = "Realm Time", tooltipBody = "Shows event dates and times on the realm's clock. Off: your own clock.",
            onChange = function(on) ns.Events.UseRealmTime(on); ns.Browser.Refresh() end,
        }):SetPoint("TOPLEFT", 0, -380)
    end
    window:Show()
end

function Settings.Hide() if window then window:Hide() end end
