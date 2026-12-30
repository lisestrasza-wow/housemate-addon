# Housemate — World of Warcraft Housing Decor Addon

## 1. Repository & Environment
- **Addon Repo:** `F:\wow-code\housemate-addon`
- **WoW Retail AddOns Path:** `F:\WoW\World of Warcraft\_retail_\Interface\Addons\Housemate`
- **ETL Pipeline Repo:** `D:\yukin\Downloads\HousemateETL` (SQLite `housemate.db` -> `export_to_lua.py`)
- **Target WoW Version:** Retail (`12.1.7`)
- **Attribution:** Blizzard DB2s, Warcraft Wiki (CC BY-SA 4.0), and Vamoose's Housing Decor Guide (MIT License — do NOT use Vamoose branding, addon name, or artwork).
- **Wago Tools CSV Data Path:** `D:\yukin\Downloads\HousemateETL\WagoToolsData`

## 2. Strict AI & Token-Saving Guardrails
1. **NEVER read `Housemate_Data.lua` directly:** It contains 2,482 compiled decor tables. Always use the schema documented below.
2. **Objective Requirements Rule:** Judge the decor, not the developer's character. Always display event dates, event currencies (e.g., Timewarped Badges, Community Coupons), renown ranks, and reputation standings.
3. **Warband vs. Character-Specific Reputations:** `accountWide = true` means Warband-wide (Renown & Warband reps). `accountWide = false` means legacy character-specific rep—warn players on alts (`"Character-Specific Rep — Check Alts"`) instead of showing a generic red lock.

## 3. Global Lua Data Schema (`Housemate_Data.lua`)
`Housemate_Data` is a global table keyed by numeric `decorID`. This is the 12.1.7 export (`export_to_lua.py`). It is the addon's only source for sellers, prices, requirements, places and recipes, and only `Core/Database.lua` and `Core/Catalog.lua` read it. Never add a correction to the addon: it goes into `manual_overrides` in `housemate.db`, then export again.

- A field marked "or nil" is left out when it has no value. All other fields are always there, and an empty text is `""`.
- A true/false field marked "true or nil" is never `false`.

```lua
Housemate_Data[decorID] = {
    itemID = 235994,                  -- number
    name = "Ornate Stonework Fireplace", -- string
    exp = "Midnight",                 -- string, Blizzard's own expansion tag
    cat = "Furnishings",              -- string
    sub = "Misc Furnishings",         -- string
    patch = "12.1.7",                 -- string, the game version the data was checked against (same on every decor)
    added_patch = "11.2.7",           -- string, the patch the decor came with (use this one for a patch filter)
    goldOnly = false,                 -- boolean (true ONLY if pure gold vendor with zero reqs/events)
    reqText = "Quest: Decor Treasure Hunt", -- string
    repType = "",                     -- "Renown" | "Standing" | "Friendship" | ""
    factionID = nil,                  -- number or nil
    accountWide = false,              -- boolean
    sources = {
        {
            cat = "Vendor",           -- "Vendor"|"Quest"|"Achievement"|"Profession"|"Drop"|"Treasure"|"Event"|"Shop"|"Promotion"
                                      -- |"Game Mode"|"Activity"|"Gather"|"Creature"|"Item"
            name = "Balen Starfinder",-- string
            alias = nil,              -- string or nil, another name search must find ("Cursed Keepsake" for The Last Architect)
            npcID = 243286,           -- number or nil (always there for vendors)
            questID = nil,            -- number or nil (cat "Quest")
            achID = nil,              -- number or nil (cat "Achievement")
            zone = "Founder's Point", -- string, first place
            mapID = 2352,             -- number or nil (uiMapID), first place
            x = 52.6,                 -- number (0-100) or nil, first place
            y = 37.6,                 -- number (0-100) or nil, first place
            faction = "N",            -- "A" | "H" | "N" | "", who can buy; neighborhood vendors are always "N"
            sellsToAll = true,        -- true or nil, neighborhood vendors only
            price = "500 gold",       -- string
            paysWith = "Gold",        -- string
            costs = {                 -- table or nil, everything you pay together
                { type = "money", copper = 5000000 },          -- copper: number
                { type = "currency", id = 3363, amount = 30 }, -- id: currencyID, amount: number
                { type = "item", id = 264162, amount = 5 },    -- id: itemID, amount: number
            },
            rep = {                   -- table or nil
                factionID = 2711,     -- number
                majorID = nil,        -- number or nil (Renown only)
                repType = "Friendship", -- "Renown" | "Standing" | "Friendship"
                level = 5,            -- number: renown level, standing 1 (Hated) to 8 (Exalted), or friendship rank
                name = "Magisters",   -- string
                standing = "Host",    -- string, the level as text
                accountWide = true,   -- boolean
            },
            gates = {                 -- table or nil
                questIDs = { 92572 }, -- table of numbers or nil
                quest = "Furniture Favor", -- string or nil, title
                achIDs = { 40859 },   -- table of numbers or nil
                achievement = "...",  -- string or nil, title
                any = true,           -- true or nil: ONE of the listed IDs is enough
                during = true,        -- true or nil: sold only while you are on the quest
                after = "treasure",   -- STRING or nil: "treasure" | "epic" | "promotion", get the first one that way, then the vendor sells more
                afterName = "...",    -- string or nil, the treasure's name
                class = "DRUID",      -- string or nil, class file name
                races = { 4 },        -- table of race IDs or nil
                covenant = { id = 2, renown = 65 }, -- table or nil
                endeavorID = 7,       -- number or nil
                milestone = 3,        -- number or nil, 0 = no milestone needed
                weekly = true,        -- true or nil, weekly quest
                condition = "...",    -- string or nil, any other requirement as text
            },
            places = {                -- table or nil (always there for vendors), one entry per spot; show ONE card per source
                {
                    zone = "Founder's Point", -- string
                    npcID = 243286,   -- number
                    mapID = 2352,     -- number or nil
                    x = 52.6,         -- number or nil
                    y = 37.6,         -- number or nil
                    faction = "A",    -- "A" | "H" | "N", side of the PLACE, not who can buy
                    pin = nil,        -- string or nil, what the pin points at when it isn't the vendor
                    exp = "Midnight", -- string or nil, expansion the vendor came with
                    place = nil,      -- string or nil, the city or area that spot is in
                    travelNote = { "..." }, -- table of strings or nil
                }
            },
            event = "",               -- string (Holiday or Timewalking)
            note = nil,               -- string or nil, more about the source ("Treasure: ..."); several joined with " ; "
            tier = "3_Blizzard_DB2",  -- "1_InGame_Verified"|"2_Manual_Overrides"|"3_Blizzard_DB2"|"4_Wiki_and_MIT_Enriched"
        }
    },
    recipe = {                        -- table or nil (present only if crafted)
        prof = "Alchemy",             -- string
        tier = "Classic Alchemy",     -- string
        spellID = 1262829,            -- number
        skill = 80,                   -- number or nil
        learn = "Trainer (Classic)",  -- string
        reagents = {
            { id = 3371, qty = 6, name = "Crystal Vial" }
        },
        vendors = {                   -- table or nil, who sells the recipe
            { name = "...", zone = "...", npcID = 1, mapID = 1, x = 1.0, y = 1.0, faction = "N" } -- plus pin, place, travelNote as in places
        }
    }
}
```

Founder's Point and Razorwind Shores are always two sources, never one source with two places. Other vendors with several spots (Churbro) are one source with several `places`: one card, the picked character's own faction first.
