# Housemate — World of Warcraft Housing Decor Addon

## 1. Repository & Environment
- **Addon Repo:** `F:\wow-code\housemate-addon`
- **WoW Retail AddOns Path:** `F:\WoW\World of Warcraft\_retail_\Interface\Addons\Housemate`
- **ETL Pipeline Repo:** `D:\yukin\Downloads\HousemateETL` (SQLite `housemate.db` -> `export_to_lua.py`)
- **Target WoW Version:** Retail (`12.2.0`)
- **Attribution:** Blizzard DB2s, Warcraft Wiki (CC BY-SA 4.0), and Vamoose's Housing Decor Guide (MIT License — do NOT use Vamoose branding, addon name, or artwork).

## 2. Strict AI & Token-Saving Guardrails
1. **NEVER read `Housemate_Data.lua` directly:** It contains 2,482 compiled decor tables. Always use the schema documented below.
2. **Objective Requirements Rule:** Judge the decor, not the developer's character. Always display event dates, event currencies (e.g., Timewarped Badges, Community Coupons), renown ranks, and reputation standings.
3. **Warband vs. Character-Specific Reputations:** `accountWide = true` means Warband-wide (Renown & Warband reps). `accountWide = false` means legacy character-specific rep—warn players on alts (`"Character-Specific Rep — Check Alts"`) instead of showing a generic red lock.

## 3. Global Lua Data Schema (`Housemate_Data.lua`)
`Housemate_Data` is a global table keyed by numeric `decorID`:

```lua
Housemate_Data[decorID] = {
    itemID = 235994,                  -- number
    name = "Ornate Stonework Fireplace", -- string
    exp = "Midnight",                 -- string
    cat = "Furnishings",              -- string
    sub = "Misc Furnishings",         -- string
    goldOnly = false,                 -- boolean (true ONLY if pure gold vendor with zero reqs/events)
    reqText = "Quest: Decor Treasure Hunt", -- string
    repType = "",                     -- "Renown" | "Standing" | "Friendship" | ""
    factionID = nil,                  -- number or nil
    accountWide = false,              -- boolean
    sources = {
        {
            cat = "Vendor",           -- "Vendor"|"Quest"|"Achievement"|"Profession"|"Drop"|"Treasure"|"Event"
            name = "Balen Starfinder",-- string
            npcID = 243286,           -- number or nil
            questID = nil,            -- number or nil
            achID = nil,              -- number or nil
            zone = "Founder's Point", -- string
            mapID = 2352,             -- number or nil (uiMapID)
            x = 52.6,                 -- number (0-100) or nil
            y = 37.6,                 -- number (0-100) or nil
            faction = "A",            -- "A" | "H" | "N" | ""
            price = "500 gold",       -- string
            paysWith = "Gold",        -- string
            event = "",               -- string (Holiday, Timewalking, or Endeavor)
            tier = "3_MIT_Enriched",  -- "1_Blizzard_DB2"|"2_Wiki_Verified"|"3_MIT_Enriched"|"4_InGame_Verified"
        }
    },
    recipe = {                        -- table or nil (present only if crafted)
        prof = "Alchemy",             -- string
        tier = "Classic Alchemy",     -- string
        spellID = 1262829,            -- number or nil
        skill = 80,                   -- number or nil
        learn = "Trainer (Classic)",  -- string
        reagents = {
            { id = 3371, qty = 6, name = "Crystal Vial" }
        }
    }
}
