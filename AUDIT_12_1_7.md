# Housemate Retail `12.1.7` (`120107`) Codebase & ETL Audit Report

- **Date:** 2026-12-30
- **Target Interface:** Retail `12.1.7` (`## Interface: 120107`)
- **Addon Version Audited:** `0.44.1-dev`
- **ETL Source of Truth:** `D:\yukin\Downloads\HousemateETL\housemate.db` -> `Housemate_Data.lua`
- **Scope:** `Core/`, `Data/`, `UI/`, `Main.lua`, `Housemate.toc` (`Housemate_Data.lua` skipped per `AGENTS.md` guardrail)

> **Executive Summary:** `Housemate_Data.lua` is currently **barely wired into the runtime**. Only four call sites read `ns.Database` (`Core/Database.lua`, `UI/Browser.lua`, `UI/ItemPanel.lua`, `Core/DevCollector.lua`)—primarily for `goldOnly`, fallback source kinds, fallback expansion tags, and crafting recipes. The live evaluation, vendor directory, reputation directory, directions, and map pins all bypass `Housemate_Data` and instead parse Blizzard's `info.sourceText` through `Core/SourceReader.lua` + `Core/Fixes.lua` layered over **18 separate `Data/*.lua` files**.

---

## 1. Hardcoded Data Overrides to Migrate into `housemate.db`

`Housemate.toc` (lines 13–31) currently loads `Housemate_Data.lua` alongside **18 competing `Data/*.lua` modules**. Below is every file and table containing manual overrides, hotfixes, or parallel data that must be exported into `housemate.db` (or explicitly kept as static UI/travel metadata).

### A. High-Priority Gameplay Overrides (Directly Compete with `Housemate_Data`)

| File | Table / Symbol | Lines | Contents to Migrate to `housemate.db` |
|---|---|---|---|
| `Data/Prices.lua` | `ns.VendorPrices` | L7–L25 | **59 vendor-price entries across 54 unique `decorID`s**: 52 hotfixed currency prices (Voidlight Marl, Resonance Crystals, Dragon Isles Supplies, Mysterious Fragment, Remnant of Anguish, Community Coupons), **6** missing catalog prices for `Second Mate Sluggs` (L24), and **1** multi-part price `P[4022]` (`Second Chair Pawdo`: 50 Order Resources + 30g, L25). *(53 entries excluding Sluggs' 6 missing-price items.)* |
| `Data/VendorFixes.lua` | `side` (mutates `VendorFaction` & `Vendors`) | L9–L22 | 9 vendor faction overrides (`Halenthos Brightstride`, `Jeni`, `Botanist Gril'ka` -> `H`; `Artificer Kallaes`, `Sergeant De Vries`, `Botanist Taania`, `Fenwir`, `Craw MacGraw`, `Plugger Spazzring` -> `A`). |
| `Data/VendorFixes.lua` | `Plugger Spazzring` overrides | L26–L32 | `C.vendorZone`, `C.vendorRace = { [34] }` (Dark Iron Dwarf), custom pin (`Stormwind Embassy`, map `84`) and `after` mole-machine directions. |
| `Data/VendorFixes.lua` | `sold()` -> `ns.AlsoSoldBy` & `VendorFaction` | L35–L43 | Replaces `"World Vendors"` for 11 decorIDs (`1354..1414`, `11323/15484/15489`, `2241`, `26054`, `1326/1352`) and sets 5 Frostwall vendors to Horde. |
| `Data/VendorFixes.lua` | `C.extraVendor` | L46–L65, L98–L108 | **31 decorIDs** with missing sellers & prices (`Gronthul`/`Ren`, `Dennia Silvertongue` Epic Edition & fountains, `Quackenbush` Brawler's Guild, `Stonehelm`/`Sleetshaper`, `Candren`/`Kiefer`, `Agratha`/`Perry Winkles`, `Chel the Chip` currency `3377`, promo copies at `Gabbi`/`Tuuran`/`Dennia`/`Richmond`). |
| `Data/VendorFixes.lua` | `C.vendorAfter`, `C.epicEdition`, `PurchaseLimits[2233]` | L69–L72, L104 | "Own once first" repurchase gates (`Tuuran`, `Gabbi`, `Dennia Silvertongue`, `Richmond`, Midnight Epic Edition, treasure `2233`). |
| `Data/VendorFixes.lua` | `also()` -> `ns.AlsoSoldBy` | L76–L96 | Extra sellers omitted from catalog text across 55+ decorIDs (including holiday capital/festival vendors `T.J. Jinglepocket`, `Max Copperpinch`, `Fay Stouthammer`, `Dizzy Alechux`, `Jack`, `Echo`, plus `Midnight` vendors). |
| `Data/VendorFixes.lua` | `vendor()` -> `Vendors`, `VendorFaction`, `VendorNotes` | L110–L124 | 9 hand-added vendor coordinates/factions/notes (`T.J. Jinglepocket`, `Max Copperpinch`, `Fay Stouthammer`, `Dizzy Alechux`, `Richmond`, `Jan'zel`, `Zavahi`, `Zelina`, `Leaf-Weaver Kulawah`). |
| `Data/VendorFixes.lua` | `C.holidayVendor`, `C.holidayOf`, `comesWith()` | L128–L139 | Per-decor holiday mapping for multi-holiday vendors (`Holly Twinklebright`, `Jolli Maxiboom`) and Brewfest notes for `Kay Stouthammer` / `Fizz Alechux`. |
| `Data/VendorFixes.lua` | `standsAt()` | L143–L147 | 4 coordinate fixes (`Jackson Watkins`, `Ando the Gat`, `Falara Nightsong`, `Victor Esquivias`). |
| `Data/VendorFixes.lua` | `C.wrongSeller` | L151–L152 | Removes false seller `Void Researcher Anomander` on `18800`; remaps `Dethelin` -> `Estelia Archtender` on 7 decorIDs (`25301..25306`, `27216`). |
| `Data/VendorFixes.lua` | `C.needs` additions | L155–L162 | 5 quest gates (`9054`, `11905`, `1277`, `9267`, `1900`) and 3 achievement gates (`676`, `11944`, `7622`). |
| `Data/VendorFixes.lua` | `level()` -> `ns.PurchaseLimits` + Brawler's Guild | L165–L181 | **13 reputation-level overrides** via `level()` (Ironforge `47` x5, Gilneas `1134` x2, Captain Tokka `2773` x6) **+ 3 Brawler's Guild** (`14815`, `12263`, `10913` with `C.allianceRep[2766] = {2767, "Bizmo's Brawlpub"}`) = 16 total rep gates. |
| `Data/VendorFixes.lua` | `C.covenant`, `ns.RankWord`, `C.pastSeason`, `C.decorNote`, `C.vendorCondition`, `C.friendship*` | L184–L216 | Venthyr Renown 65 (`[756]`), rank-word tracks (`2742`, `2792`, `2796`, `2808`), past-season immunity (`2742`), Headless Horseman note (`26054`), 12 garrison building conditions, Silvermoon Court / Brawler's / Tokka friendship rank tables & point thresholds. |
| `Data/Corrections.lua` | `ns.Corrections` (all subtables) | L4–L236 | Placeholder price hide (`[2523]`, L5–L9); `zoneFaction` & `sellsToAll` (L14–L20); `nameAlias` typo fix (L27–L31); `endeavorTitle`, `vendorEndeavor`, `decorMilestone` (~140 decorIDs), `decorCondition`, `vendorCondition` (L36–L86); `friendship` & `factionExpansion` (L90–L106); `itemRep` (`[257394]`, L116–L118); `needs` (32 decorIDs, L126–L135); `vendorNeeds` (`Second Chair Pawdo`, L137–L141); `rewardOf` (12 decorIDs, L145–L152); `raceOnly` & `anyRaceReward` (L157–L160); `startingZone*`, `achievementStart` (L177–L186); `iconItem`/`weeklyItem` (`274481`, L191–L193); `vendorHint`/`questHint` (L195–L202); `vendorClass` (13 class-hall vendors, L205–L211); `costExpansion` (L216–L233); `vendorZone` (`Captain Donald Adams`, L235). |
| `Data/AlsoSoldBy.lua` | `ns.AlsoSoldBy` | L4–L18 | 6 bulk seller groups (~130 decorIDs) where catalog text omits alternate/neighborhood/promo vendors. |
| `Data/SourceOverrides.lua` | `ns.SourceOverrides` | L5–L93 | 86 `itemID` overrides replacing `"World Vendors"` or adding `shop` / `promotion` offers (HDG MIT source). |
| `Data/PurchaseLimits.lua` | `ns.PurchaseLimits` | L7–L85 | Generated Renown ranks (14 major factions), 7 Silvermoon friendship gates (L73–L79), and 4 treasure-first gates (L81–L84). |
| `Data/ItemRequirements.lua` | `ns.ItemRequirements.{byItem, byRecord, byName}` | L13–L613 | Quest/achievement/rep requirements keyed 3 different ways (`byItem` from HDG MIT, plus `byRecord` and `byName` for 12 `12.1.x` items at L584–L613). |
| `Data/RequirementsMap.lua` | `ns.RequirementsMap` | L25–L814 | 780+ `recordID` mappings to achievement/quest/rep/renown IDs, Endeavor IDs (`en`), and weekly flags (`wk`). |
| `Data/FactionLabels.lua` | `ns.FactionLabels.{offerFaction, zoneFaction}` | L6–L168 | Dual-faction probe scan results (`12.1.7.71586`). Note `zoneFaction` (L160–L166) is **dead/unused**—`Main.lua:14` wires `ns.Corrections.zoneFaction`, never `ns.FactionLabels.zoneFaction`. |
| `Data/VendorFaction.lua` | `ns.VendorFaction`, `ns.VendorNotes` | L6–L343 | 300+ `"Vendor\|Zone"` faction labels + 35 `VendorNotes` (including `"PTR only"` for `Mimzy Miscellanea` at L334). |
| `Data/Vendors.lua` | `ns.Vendors` | L4–L362 | 350+ `"Vendor\|Zone"` coordinate/faction/expansion/note records (HDG MIT + 8 hand-added Wowhead spots at L353–L361). |
| `Data/Recipes.lua` | `ns.Recipes` | L6–L832 | Legacy HDG recipe fallback; already superseded by `Housemate_Data[decorID].recipe` in `UI/ItemPanel.lua:761-768` and `UI/Browser.lua:94-105`. |

### B. Auxiliary / Non-Decor Tables (Keep Separate or Export as Metadata)

- `Data/Patches.lua` (L4–L18): Patch-added `recordID` sets (`11.2.7`–`12.1.7`); could become `patch = "12.1.7"` in `Housemate_Data`.
- `Data/VendorPortraits.lua` (L7–L381): `npc` (name -> `npcID`, redundant once `sources[].npcID` is read) and `display` (`npcID` -> `creatureDisplayID`, keep or export in a compact `Housemate_NPCs` table).
- `Data/QuestStarts.lua` (L14–L5833): Quest storyline chains/givers (not decor-keyed; keep separate unless ETL generates it).
- `Data/Travel.lua` (L12–L159), `Data/Places.lua` (L6–L104), `Data/Timelines.lua` (L8–L17): World travel graph, dungeon/subzone map IDs, Zidormi timelines (keep separate).
- **Hardcoded lookup tables inside `Core/`:**
  - `Core/Directions.lua`: `HOME`, `INSIDE` (L101–L103), `CITY` (L262–L263), `CONTINENT` (L399), `EXPANSION` (L410–L413).
  - `Core/Endeavor.lua`: `ZONES`, `ZONE_OF_MAP`, `ZONE_OF_ART` (L11–L13), `NEIGHBORHOOD` (L113), and top-level mutation of `ns.Vendors` / `ns.VendorNotes` (L121–L128).
  - `Core/Database.lua`: `EXPANSIONS`, `FIRST_TAG = 99` (L58–L60).

---

## 2. Cross-Tab Contradictions (`Catalog`, `Vendors`, `Reputation`, `Saved for Later`, `Favorites`)

### A. Major Neighborhood Faction Contradiction (`Founder's Point` vs. `Razorwind Shores`)

`Data/Corrections.lua` (L14–L20) sets `zoneFaction` (`Founder's Point = "Alliance"`, `Razorwind Shores = "Horde"`) **and** `sellsToAll = true` for both. `Core/Fixes.lua` (L60–L65, L223) stamps `o.faction = "Alliance"|"Horde"` alongside `o.sellsToAll = true`. Downstream tabs disagree sharply:

| Tab / Surface | Code Reference | Behavior for a Founder's Point-only or Razorwind Shores-only Item |
|---|---|---|
| **Evaluator (`Can Get Now`)** | `Core/Evaluator.lua:250-252` | Respects `offer.sellsToAll`: `e.otherFaction = false`, so both factions can get it (`canNow`). |
| **Catalog / Saved for Later / Favorites** | `UI/Browser.lua:148-167`, `L424-L426` | **BUG:** `facts()` checks `o.faction` and `o.zoneFaction` **without checking `o.sellsToAll`**. Sets `f.factionOnly = "Alliance"` (or `"Horde"`), stamping an **Alliance/Horde faction crest** onto the tile and hiding it from `Faction -> Neutral`! |
| **Vendors Tab** | `UI/Vendors.lua:98-100`, `L260`, `L637-L638`, `L657` | `sideOf(v)` returns `"Neutral"` (hides faction icon on cards), while `Refresh()` sets `both = true` so neighborhood vendors match **all three** faction filters (`Alliance`, `Horde`, and `Neutral`)—triple-counting them in the sidebar totals. |
| **ItemPanel Details (`How to Get`)** | `UI/ItemPanel.lua:546-547`, `L618-L625` | Reads `o.zoneFaction[z]` (`"Alliance"`/`"Horde"`), rendering the opposite faction's **crest icon and label** (`Founder's Point · Alliance`) on a Horde character even though the top chip says `Can Get Now`. |
| **Reputation Tab (`Sold By`)** | `UI/Reputation.lua:60-78`, `L854-L856` | Reads `e.offer.faction` without checking `sellsToAll`. |

### B. Duplicate Vendor Cards & Zone-Name Drift (`Churbro`, `Quackenbush`, `Lord Candren`, etc.)

1. **No `(name, map, x, y)` deduplication in `Vendors` tab:**
   `UI/Vendors.lua` (L59–L64) keys cards strictly by `o.name .. "|" .. z`. By contrast, `UI/MapVendors.lua` (L29–L35) explicitly deduplicates by `name|map|x|y|faction` because *"One listed under a city and one of its districts counts once."* Whenever Blizzard's catalog or overrides use two spellings for the same city/zone, **duplicate cards appear in `Vendors`**:
   - **`Churbro`:** Listed in `Data/Vendors.lua:8` as `Churbro|Boralus Harbor` (`map = 1161`, `f = "A"`) and `Data/Vendors.lua:221` as `Churbro|Zuldazar` (`map = 1165`—which is Dazar'alor, not Zuldazar `862`, `f = "H"`), with a single NPC ID (`239840`) in `Data/VendorPortraits.lua:67`. Any catalog entry using `Boralus` / `Tiragarde Sound` / `Dazar'alor` splits `Churbro` into extra cards, and `Directions.VendorLoc` (`Core/Directions.lua:387-393`) falls back via `pairs()` (non-deterministic hash order).
   - **`Quackenbush`:** Catalog & `Data/Vendors.lua:79` use `Quackenbush|Deeprun Tram` (`map = 500`), while `Data/VendorFixes.lua:55-57, 180-181` injects `Quackenbush|Bizmo's Brawlpub` pointing to the exact same table -> **duplicate cards** for the same NPC.
   - **`Lord Candren`:** `Data/VendorFixes.lua:48` injects `zones = { "Darnassus", "Ruins of Gilneas" }` (creating two cards), while `Data/Vendors.lua:65` only has `Lord Candren|Gilneas City`—causing the `Darnassus` card to fall back to `Gilneas City` coordinates (`57.3, 55.5`).
   - **47 vendor-zone mismatches between `Data/VendorFaction.lua` and `Data/Vendors.lua`** (see Appendix A below).

2. **6 Ghost Opposite-Neighborhood Entries in `Data/Vendors.lua`:**
   - `Data/Vendors.lua:15, 29`: `Xiao Dan|Razorwind Shores` and `Faarden the Builder|Razorwind Shores` (no `x, y`), contradicting their `Founder's Point only` entries at L294–L295.
   - `Data/Vendors.lua:36, 38, 40, 42`: `Shon'ja|Founder's Point`, `Lefton Farrer|Founder's Point`, `Jehzar Starfall|Founder's Point`, and `Gronthul|Founder's Point` (no `x, y`), contradicting their `Razorwind Shores only` entries at L302–L305.
   - Because `noteFor()` (`Core/Fixes.lua:34-43`) falls back by vendor name alone, a ghost zone entry inherits the opposite neighborhood's `"X only"` note.

### C. Other Cross-Tab & Faction Bugs

- **Non-vendor faction wiped out in `Fixes:Apply()`:** `Core/Fixes.lua:206` creates `rewardOf` offers with `faction = gives[4]` (e.g., `To Be Forsaken` = `"Horde"` in `Data/Corrections.lua:145`), and **12 lines later** `Core/Fixes.lua:218` unconditionally overwrites `o.faction` with `offerFaction(...)`, which returns `nil` for non-vendors (`Core/Fixes.lua:48`).
- **Stale `entry.facts` after merchant scan:** `Core/Learn.lua:148` recomputes `e.fixed`, but never clears `e.facts = nil`, leaving `Catalog`, `Saved for Later`, and `Favorites` with stale `goldOnly`, `cost`, `kinds`, and `find` caches (`UI/Browser.lua:74`).
- **Selected-alt vs. logged-in player mismatch:**
  - `UI/Reputation.lua:31` caches `other = UnitFactionGroup("player") ...` at build time instead of per picked character.
  - `UI/ItemPanel.lua:725` (`LearnFrom`) checks `UnitFactionGroup("player")` instead of `ns.App.Picked().faction`.
  - `UI/Reputation.lua:56, 850, 871` displays `to.zone` in `"Sold By"`, but `"Show Vendor"` passes `picked.vendorKey` built from `e.offer.zones[1]` (which can miss `VendorsView` when zones differ).

---

## 3. Retail `12.1.7` API & Filter Safety

### A. TOC & Packaging (`Housemate.toc`)
- `Housemate.toc:1`: `## Interface: 120107` — **Correct for Retail `12.1.7`.**
- `Housemate.toc:8`: Includes legacy `DecorAppraisalDB` migration SavedVariable (`Main.lua:264`) and loads dev `TestWindow.lua` unconditionally (`Housemate.toc:59`).

### B. `C_HousingCatalog` & `12.1.7` API Safety
- **Verify 3rd arg on `GetCatalogEntryInfoByRecordID`:** `Main.lua:89` calls `C_HousingCatalog.GetCatalogEntryInfoByRecordID(Enum.HousingCatalogEntryType.Decor, entry.recordID)` without the optional 3rd boolean (`tryGetOwnedInfo = true`). Verify in `12.1.7` that omitting it still returns populated `totalNumStored` / `totalNumPlaced` / `remainingRedeemable` after `HOUSING_STORAGE_UPDATED`.
- **One-shot `GetAllFilterTagGroups()` with no retry:** `UI/Browser.lua:1049-1055` calls `C_HousingCatalog.GetAllFilterTagGroups()` once inside `build()`. If `/hmate` is opened before catalog data is ready and it returns empty, `tagGroups` and `Browser.expansionGroup` stay empty for the entire session (no rebuild when `Catalog.ready` flips `true`).
- **`Live.BuildLists` hardcoded `1..4000` ID ceiling:** `Core/Live.lua:109` brute-forces faction and currency IDs `1..4000`. Midnight `12.1.7` currencies are already up to **`3448`** (`Data/Corrections.lua:226`); any currency added past `4000` will silently fail icon/name resolution.
- **Stale alt Renown overrides live Warband Renown:** `Core/Characters.lua:127` saves `rec.renown[id]` per alt, and `Core/Characters.lua:260-263` returns saved `rec.renown[id]` *before* falling back to live `g.renown(id)`. If an alt logged in at Renown 5 and your main later reached Renown 18, selecting that alt shows stale Renown 5.
- **Secret value protection (`12.x`):** Good coverage via `issecretvalue` in `Core/Live.lua:18`, `Core/Learn.lua:41`, `UI/Merchant.lua:34`, `UI/MinimapVendors.lua:40`, and `UI/Theme.lua:432`.
- **enUS-only parsing:** `Core/SourceReader.lua:26-48` and `Core/Events.lua:18-35, 52` match English strings (`"Vendor"`, `"Timewalking Dungeon Event"`, holiday titles); migrating source data to `Housemate_Data` eliminates the `SourceReader` locale fragility.

### C. `C_Reputation.IsAccountWideReputation` & Warband vs. Character-Specific Reps
- **Ignores `Housemate_Data.accountWide`:** `Core/Evaluator.lua:66-70` (`Evaluator.CharacterSpecific`), `UI/Reputation.lua:89`, and `UI/ItemPanel.lua:1013` rely solely on live `C_Reputation.IsAccountWideReputation(fid)`.
- **Silent miss when `status == "unknown"`:** `Core/Evaluator.lua:105` correctly sets `r.charSpecific = true` whenever `r.status ~= "met"`, **but** `UI/ItemPanel.lua:24, 96` only show `"Character-Specific Rep — Check Alts"` when `r.status == "short"`. On an alt that hasn't discovered a legacy faction yet (`status == "unknown"`), the warning chip is suppressed.
- **Unresolved `majorID` -> `warband = false`:** In `UI/Reputation.lua:85-90`, if `C_MajorFactions.GetMajorFactionData(g.majorID)` returns `nil` (locked track), `fid` is `nil`, so `g.warband` becomes `false` even for Warband-wide Renown tracks.
- **Shadowlands Covenants (`Core/Evaluator.lua:182-190`):** Character-specific, yet never flagged `charSpecific = true` (shows a generic red lock on alts).

### D. Filter Safety (`Gold Only`, `Faction`, `Expansion`, `Neighborhood`)
- **`Gold Only` (`UI/Browser.lua:61-71, 525`):**
  1. Requires **both** `Database.GoldOnly(id) == true` **and** `plainGold(o) == true` on `SourceReader`/`Fixes` offers. Any ETL/catalog disagreement silently drops the item from the filter.
  2. Sidebar row is labeled `"Gold"` (not `"Gold Only"`), even though it strictly filters out gold+rep, gold+quest, and gold+currency items.
- **`Faction` (`UI/Browser.lua:148-167`, `UI/Vendors.lua:637-657`):** Contradicts between `Catalog` (neighborhood items forced into `Alliance` or `Horde`, non-vendor faction quests forced into `Neutral`) and `Vendors` (neighborhood vendors matched by all 3 faction buckets simultaneously).
- **`Expansion` (`Core/Database.lua:58-72`, `UI/Browser.lua:106-116`):**
  1. `Database.ExpansionTag` hardcodes `FIRST_TAG = 99` (`99..110` for `Classic..Midnight`) instead of matching against `C_HousingCatalog.GetAllFilterTagGroups()`'s `Expansion` group dynamically.
  2. `Core/Directions.lua:410-413` (`EXPANSION` map fallback for `Vendors`) hardcodes continent IDs (`2537`, `2351`, `2352`) and relies on `parentMapID` chains; verify `2512` (Coiled Isle), `2599` (Val), `2600` (Naigtal) parent cleanly to `2537` in `12.1.7`.
  3. Dead variable `expOrder` in `UI/Vendors.lua:27, 82-84` (never read; `T.ExpOrder` is used instead).
- **`Neighborhood` (`UI/Vendors.lua:16-18, 366-371, 634-654`):** Only exists in `Vendors` tab; cleanly filters `Founder's Point` / `Razorwind Shores`, though affected by the 6 ghost opposite-neighborhood keys in `Data/Vendors.lua` if Blizzard's catalog ever pairs those names with the opposite zone.

---

## 4. ETL Contract Alignment (`AGENTS.md` Schema vs. `Core/` Modules)

Comparing the `Housemate_Data[decorID]` schema in `AGENTS.md` (L20–L59) against `Core/Database.lua`, `Core/Evaluator.lua`, `Core/Directions.lua`, and `Core/DevCollector.lua`:

### A. Direct Mismatches & Bugs in Existing Consumers
1. **`sources[].cat` enum mismatch (`Core/Database.lua:30-31`):**
   - `AGENTS.md` defines `cat` as `"Vendor"|"Quest"|"Achievement"|"Profession"|"Drop"|"Treasure"|"Event"`.
   - `Database.lua`'s `KIND` table **omits `"Event"`** (silently dropping event-only sources from `Database.Kinds()`), while mapping `"Shop"` and `"Promotion"` which are **missing** from `AGENTS.md`'s `cat` enum.
2. **`mapID` vs. `map` key mismatch (`Core/Directions.lua:121, 182, 232, 389`):**
   - `AGENTS.md` and `Core/DevCollector.lua:43` use `mapID`.
   - `Core/Directions.lua` expects `loc.map` (and reads `ns.Vendors`, never `Housemate_Data`).
3. **Faction encoding mismatch (`"A"|"H"|"N"` vs. `"Alliance"|"Horde"|nil`):**
   - `AGENTS.md` and `Core/DevCollector.lua:43` use `"A" | "H" | "N" | ""`.
   - `Core/Evaluator.lua:250-252` expects `"Alliance" | "Horde" | nil` on `offer.faction` plus boolean `offer.sellsToAll`.
   - `Core/Directions.lua:268-283, 387` mixes both (`"Alliance"|"Horde"` on `o.faction`, `"A"|"H"|"N"` on `loc.f`).
4. **Rigid `recipe.learn` parser (`UI/ItemPanel.lua:722-748`):**
   - Parses semicolon-separated strings matching exact patterns (`^Trainer %((.+)%)$`, `^Recipe Vendor: (.-)%s*%(NPC:%d+%)$`, and lowercase keywords `drop|fishing|treasure|quest|discovery|auction`). It discards the parsed `NPC:<id>` and looks up the vendor name in `Data/Vendors.lua` instead of `Housemate_Data`.

### B. Schema Fields Missing from `Housemate_Data` Needed to Retire `Data/*.lua`

For `Core/Evaluator.lua`, `Core/Directions.lua`, `UI/Vendors.lua`, and `UI/Reputation.lua` to consume `Housemate_Data` as a true single source of truth, the current `AGENTS.md` schema is missing these structured fields:

| Needed By | Currently Read From | Gap in `AGENTS.md` `Housemate_Data` Schema |
|---|---|---|
| `Core/Evaluator.lua:35-62` | `offer.cost = { { type="money", copper=N } \| { type="currency", id=N, amount=N } \| { type="item", id=N, amount=N } }` | Schema only has string `price` (`"500 gold"`) and `paysWith` (`"Gold"`). Cannot evaluate affordability or multi-part prices (e.g., `P[4022]`) without structured `costs = { ... }`. |
| `Core/Evaluator.lua:72-106, 134-150` | `offer.reputation.{factionID, majorID, level, standing}`, `offer.renownMajorID` | Schema has `repType`, `factionID`, `accountWide`, **but no numeric `repLevel` / `minStanding` / `minRenown` threshold** and no per-source rep (needed for dual-faction reps like Brawl'gar `2766` vs. Bizmo's `2767`). |
| `Core/Evaluator.lua:107-125, 151-162` | `reqQuestIDs = { ... }`, `reqAchIDs = { ... }`, `during`, `any` (OR-logic) | Schema has scalar `sources[].questID` and `sources[].achID`—cannot represent multi-ID faction quest/ach variants, OR-ed achievements (`Souvenir Seeker`), or `during = true` (`Furniture Favor`). |
| `Core/Evaluator.lua:163-214` | `class`, `races`, `covenant = {id, renown}`, `after` / `afterName`, `endeavorID`, `milestone`, `noteReq`, `sellsToAll`, `weekly` | None of these structured gate fields exist in `Housemate_Data` yet (only free-text `reqText` and `event`). |
| `Core/Directions.lua:235-238` | `loc.pin`, `loc.place`, `loc.after` | Special pin/last-mile notes (e.g., `Plugger Spazzring` mole machine, `Cravitz Lorent` dungeon entrance, `Sellemental` Mail Tube) have no schema slot. |
| `UI/Browser.lua:665` | `Data/Patches.lua` | `patch` (`"12.1.7"`, etc.) is not in `Housemate_Data`. |

### C. `Core/DevCollector.lua` Gaps Against ETL Needs
- `Core/DevCollector.lua:39-44` saves `name, zone, mapID, x, y, faction, scannedAt, items = { { itemID, decorID } }`—it **does not record prices** (even though `readPrice()` already exists right next door in `Core/Learn.lua:80-95`) or **tooltip requirements** (`Core/Learn.lua:120-124`), which would make `/hmscan` directly feed `housemate.db`'s price & requirement tables for `4_InGame_Verified` rows.
- `Core/Learn.lua:65` derives `m.faction` from `UnitFactionGroup("npc")`, which may misclassify neutral NPCs in faction cities or phased neighborhood vendors; `DevCollector` should preserve raw `UnitFactionGroup("npc")` and let the ETL normalize neighborhood/city rules.

---

## 5. Recommended Next Steps (Cross-Check Against `12.1.7` ETL Plan)

1. **Extend `housemate.db` -> `export_to_lua.py` schema** to include structured `costs`, `repLevel`/`repFactions`, array `questIDs`/`achIDs`, `sellsToAll`, `endeavorID`/`milestone`, and `class`/`races`/`covenant`/`after`/`patch`—and align `"Event"`/`"Shop"`/`"Promotion"` between `AGENTS.md` and `Core/Database.lua`.
2. **Ingest all 18 `Data/*.lua` override tables** (starting with `Prices.lua`, `VendorFixes.lua`, `Corrections.lua`, `AlsoSoldBy.lua`, `SourceOverrides.lua`, `PurchaseLimits.lua`) into `housemate.db`, eliminating the 47 zone-name mismatches and 6 ghost neighborhood entries.
3. **Wire `Core/Database.lua` as the primary source** for `Fixes`/`Evaluator`/`Directions`/`VendorsView`/`RepView` (using Blizzard's `sourceText` only as fallback for brand-new unexported IDs), and fix the immediate cross-tab bugs (`o.sellsToAll` in `UI/Browser.lua` & `UI/ItemPanel.lua`, `o.faction` overwrite in `Core/Fixes.lua:218`, `e.facts = nil` in `Core/Learn.lua:148`, `VendorsView` deduplication by `npcID`/coords, and `accountWide` / `status == "unknown"` alt warnings).

---

## Appendix A: Full List of Vendor-Zone Mismatches (`Data/VendorFaction.lua` vs. `Data/Vendors.lua`)

| Vendor | `Data/VendorFaction.lua` Zone(s) | `Data/Vendors.lua` Zone(s) |
|---|---|---|
| Adjutant Vortus | `Vindicaar, Argus` | `Antoran Wastes` |
| Auzin | `Dalaran` | `Dalaran (Northrend)` |
| Ayan'wu | `Zuldazar` | `Dazar'alor` |
| Brave Tuho | `Mulgore` | `Thunder Bluff` |
| Captain Stonehelm | `Dun Morogh` | `Ironforge` |
| Captain Zen'taga | `Zuldazar` | `Dazar'alor` |
| Celestine of the Harvest | *(4 DF zones)* | + `Dragon Isles (Rotating)` (no coords) |
| Chachi the Artiste | `Revendreth` | `Sinfall` |
| Cousin Shortkaf | *(only `Razorwind Shores`)* | + `Founder's Point` |
| Dedric Sleetshaper | `Dun Morogh` | `Ironforge` |
| Eadric the Pure | `Eastern Plaguelands` | `Sanctum of Light` |
| Ellandrieth | `Amirdrassil` | `Bel'ameth` |
| Faarden the Builder | *(only `Founder's Point`)* | + `Razorwind Shores` *(ghost, no coords)* |
| Falara Nightsong | `Mardum, the Shattered Abyss` | `The Fel Hammer` |
| Gina Mudclaw | `Timeless Isle`, `Valley of the Four Winds` | `Valley of the Four Winds` |
| Gronthul | *(only `Razorwind Shores`)* | + `Founder's Point` *(ghost, no coords)* |
| Halenthos Brightstride | `Dalaran` | `Dalaran (Broken Isles)` |
| Inge Brightview | `Dun Morogh` | `Ironforge` |
| Jehzar Starfall | *(only `Razorwind Shores`)* | + `Founder's Point` *(ghost, no coords)* |
| Jepetto Joybuzz | `Dalaran` | `Dalaran (Broken Isles)` |
| Kelsey Steelspark | `Dalaran` | `The Hall of Shadows` |
| Kil'rip | `Frostfire Ridge` | `Frostwall` |
| Lefton Farrer | *(only `Razorwind Shores`)* | + `Founder's Point` *(ghost, no coords)* |
| Lord Candren | `Darnassus`, `Ruins of Gilneas` | `Gilneas City` |
| Marie Allen | `Ruins of Gilneas` | `Gilneas` |
| Moon Priestess Lasara | `Amirdrassil` | `Bel'ameth` |
| Mythrin'dir | `Amirdrassil` | `Bel'ameth` |
| Pascal-K1N6 | *(2 neighborhoods)* | + `Mechagon` |
| Pearl Barlow | `Tiragarde Sound` | `Boralus` |
| Plugger Spazzring | `Blackrock Depths` *(+ `Shadowforge City` via VendorFixes)* | `Searing Gorge` *(replaced by `Shadowforge City` via VendorFixes)* |
| Provisioner Fray | `Tiragarde Sound` | `Boralus` |
| Provisioner Mukra | `Zuldazar` | `Dazar'alor` |
| Quartermaster Ozorg | `Acherus: The Ebon Hold` | `Acherus` |
| Ransa Greyfeather | `Highmountain` | `Thunder Totem` |
| Rasil Fireborne | `Dalaran` | `Dalaran (Broken Isles)` |
| Roshai Lightstep | *(only `Razorwind Shores`)* | + `Founder's Point` |
| Samantha Buckley | `Ruins of Gilneas` | `Gilneas City` |
| Shon'ja | *(only `Razorwind Shores`)* | + `Founder's Point` *(ghost, no coords)* |
| Ta'sam | `K'aresh` | `Tazavesh` |
| Thraxadar | `Masters' Perch` | `Slayer's Rise` |
| Throska | *(only `Razorwind Shores`)* | + `Founder's Point` |
| T'lama | `Zuldazar` | `Dazar'alor` |
| Toraan the Revered | `Krokuun`, `Antorus, the Burning Throne`, `Eredath`, `Antoran Wastes` | `The Vindicaar` |
| Val'zuun | `Dalaran Sewers`, `Dalaran` | `The Underbelly` |
| Victor Esquivias | `Tiragarde Sound` | `Boralus` |
| Vindicator Jaelaana | `Vindicaar, Argus` | `Antoran Wastes` |
| Xiao Dan | *(only `Founder's Point`)* | + `Razorwind Shores` *(ghost, no coords)* |
