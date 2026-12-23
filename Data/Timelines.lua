-- Housemate: zones with two timelines. Zidormi (bronze dragonflight) moves you
-- between them. Source: warcraft.wiki.gg/wiki/Zidormi (12.x).
-- pastMap: the uiMapID of the zone's older timeline. A vendor whose stored
-- spot is on that map (Data/Vendors.lua) stands in the older timeline, so
-- directions add the Zidormi step. Zones without pastMap have no decor
-- vendors stored on an older map yet, so they never show a step.
local _, ns = ...
ns.Timelines = {
    ["Vale of Eternal Blossoms"] = { pastMap = 390, where = "Seat of Knowledge", x = 81.0, y = 29.6, before = "N'Zoth's Assaults" },
    ["Uldum"]                    = { pastMap = 249, where = "Ramkahen", x = 56.0, y = 35.2, before = "N'Zoth's Assaults" },
    ["Silithus"]                 = { where = "Silithus", x = 78.8, y = 22.0, before = "The Wound" },
    ["Darkshore"]                = { where = "Darkshore", x = 48.4, y = 25.0, before = "the War of the Thorns" },
    ["Tirisfal Glades"]          = { where = "Tirisfal Glades", x = 69.4, y = 62.8, before = "the Battle for Lordaeron" },
    ["Arathi Highlands"]         = { where = "Thandol Span", x = 38.2, y = 90.0, before = "the Battle for Stromgarde" },
    ["Blasted Lands"]            = { where = "Blasted Lands", x = 48.2, y = 7.2, before = "the Iron Horde Incursion" },
    ["Dustwallow Marsh"]         = { where = "Dustwallow Marsh", x = 55.8, y = 49.6, before = "Theramore's Fall" },
}
