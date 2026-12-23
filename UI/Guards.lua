-- Housemate: catch our own errors in the main entry points (see Core/ErrorLog.lua).
local _, ns = ...
local G = ns.ErrorLog.Guard
G(ns.Browser, "Refresh", "Browser.Refresh")
G(ns.Browser, "Toggle", "Browser.Toggle")
G(ns.Browser, "Select", "Browser.Select")
G(ns.Browser, "Reveal", "Browser.Reveal")
G(ns.Browser, "SetTab", "Browser.SetTab")
G(ns.VendorsView, "Refresh", "Vendors.Refresh")
G(ns.VendorsView, "ShowVendor", "Vendors.ShowVendor")
G(ns.RepView, "Refresh", "Reputation.Refresh")
G(ns.RepView, "ShowFaction", "Reputation.ShowFaction")
G(ns.ItemPanel, "Render", "Details.Render")
G(ns.App, "RequestRefresh", "App.RequestRefresh")
G(ns.App, "Warm", "App.Warm")
G(ns.App, "ReadCatalog", "App.ReadCatalog")
G(ns.App, "EventsChanged", "App.EventsChanged")
