# Housemate UX & Copywriting Spec

**Status:** Proposed for Miriam's approval. No code changes authorized by this spec.

**[Certain] Main contradiction:** Housemate can recognize a neighborhood vendor as available to both factions while the Catalog derives an item’s faction crest from the vendor’s faction label. A Horde player could therefore see an Alliance crest on decor available from a vendor in Founder’s Point. The Catalog logic does not account for the neighborhood’s `sellsToAll` exception when calculating its crest. `UI/Browser.lua:140–169`; `Core/Evaluator.lua:256–259`.

**[Likely]** The fix needs a shared meaning for faction across tabs, not just a new label. Housemate needs to distinguish **who can buy**, **where the vendor is**, and **whether a particular character meets the other requirements**.

**Scope and confidence:** This is a static code review of the requested UI and relevant core files. `Housemate_Data.lua` was not opened and no code was changed. In-game behavior was not tested, so examples involving Churbro, Quackenbush, combat, and particular pins are acceptance scenarios, not reproduced cases. The tables cover the consequential labels and counters traced, not a verified inventory of every string in the addon.

## 1. Cross-tab mental model

### Three separate facts

| Fact | Player-facing question | Example presentation |
|---|---|---|
| **Buyer eligibility** | Can my faction buy from this seller? | **Both factions can buy** |
| **Physical location** | Where is this vendor? | **Founder’s Point** |
| **Character readiness** | Does this character meet the requirements and have the currency? | **Available now · Manalisä** or **Requires Revered** |

A location’s Alliance or Horde identity must never stand in for buyer eligibility. A vendor being willing to sell does not mean the selected character meets a quest, reputation, event, or currency requirement.

### Recommended shared rules

1. Use an Alliance or Horde crest as a restriction badge only when the relevant offer is confirmed restricted to that faction. Tooltip: **Alliance characters only** or **Horde characters only**.
2. Use no faction restriction crest for an offer available to both factions. Where helpful, show **Both factions can buy** beside or below the location. A neutral location icon is fine; it must not look like a restriction badge.
3. Keep the neighborhood name visible, for example:

   > **Vendor Name**  
   > Founder’s Point · Both factions can buy

4. Do not infer **both factions** from missing faction data. Use **Faction eligibility unconfirmed**. This is a proposed data and evaluation change; the current Catalog logic treats offers without a faction label as neutral for its classification. `UI/Browser.lua:153–169`.
5. Evaluate each vendor location separately. For a vendor appearing in two places, show each location and its own eligibility, event state, and directions. Do not collapse different location restrictions into one vendor-wide answer.
6. Say **Available now** only when all requirements Housemate can check are met and no required condition remains unknown. Show unverified requirements separately.

### Across tabs

| Surface | Recommended behavior |
|---|---|
| **Catalog** | Item badge reflects the best confirmed acquisition options across all sources. Do not show a faction-only crest if either faction has a confirmed way to obtain the item. Put location-specific restrictions in details. |
| **Saved for Later / Favorites** | Use the same item badge and details as Catalog. Preserve each tab’s existing separate selection and filters. Separate view state exists in `UI/Browser.lua:21–28`. |
| **Vendors** | Classify each vendor **at that location** by who can buy there. Keep the neighborhood as a separate location filter. |
| **Reputation** | A reputation’s Alliance/Horde identity and a vendor’s buyer eligibility are separate facts. Do not reuse the reputation crest as proof that a neighborhood vendor refuses the opposite faction. |
| **Map and minimap** | Each pin represents a location. Tooltip identifies vendor, location, buyer eligibility when known, and any known event condition. Do not hide a confirmed both-faction neighborhood seller because its NPC faction differs. |

**[Certain] Current inconsistency:** Vendors treats configured neighborhoods as selling to both, but calls that classification **Neutral**. It also includes those vendors when any faction filter is selected. `UI/Vendors.lua:105–107, 404–413, 628–629`. This differs from the Catalog’s mutually exclusive item classification.

### Faction filter behavior to approve

Use the heading **Who can buy** for offer/vendor eligibility:

- **Alliance only**
- **Horde only**
- **Both factions**
- **Eligibility unknown**, only when such records exist

These are mutually exclusive classifications. Selecting **Alliance only** should not include a both-faction vendor. A player wanting everything an Alliance character might buy can select **Alliance only** and **Both factions** together. “Alliance only” describes a restriction, so including both-faction sellers makes the label and counts misleading.

For a dual-location seller, classify each **vendor-location entry** separately. For decor, classify the item using all confirmed acquisition paths; do not assume an unverified alternative is available.

## 2. Before → after copy and filter spec

References identify current implementation points. Proposed wording is exact; bracketed values are placeholders.

### Filters and sorting

| Surface and reference | Before | After | Behavior / reason |
|---|---|---|---|
| Catalog currency, `UI/Browser.lua:51–70, 608, 784–787` | **Gold** | **Gold only, no other requirements** | Current predicate is narrower than “costs gold”: it looks for a gold-only vendor route and excludes known gates. Use the same active-chip label. Tooltip: **Shows decor with a known vendor offer that costs only gold and has no listed requirements or event.** Unknown data remains a limitation. |
| Catalog faction, `UI/Browser.lua:140–169, 543–544, 652–655` | **Faction:** Alliance / Horde / Neutral | **Who can buy:** Alliance only / Horde only / Both factions / Eligibility unknown | Requires classification changes above. “Neutral” is not equivalent to both factions being able to buy. |
| Vendors faction, `UI/Vendors.lua:105–107, 404–407, 628–629` | **Faction:** Alliance / Horde / Neutral | **Who can buy:** Alliance only / Horde only / Both factions / Eligibility unknown | Use exclusive classifications. Neighborhood sellers belong under **Both factions**, not all three filter results. |
| Reputation faction, `UI/Reputation.lua:615–618` | **Faction:** Alliance / Horde / Neutral | **Reputation faction:** Alliance / Horde / Neutral | This classifies the reputation group, not necessarily vendor buyer eligibility. Confirm exact membership semantics during implementation. |
| Vendors neighborhood, `UI/Vendors.lua:411–414` | **Neighborhood**, location names; tooltip **Sells to both factions** | **Neighborhood:** Founder’s Point / Razorwind Shores. Tooltip: **Vendors in this neighborhood can sell to both factions. Other requirements may apply.** | Keep location independent from buyer eligibility and event availability. |
| Catalog expansion, `UI/Browser.lua:107–115, 696–703` | **Expansion** | **Decor expansion** | Filters the decor’s expansion tag, with a data fallback. |
| Vendors expansion, `UI/Vendors.lua:30–48, 445–452, 638` | **Expansion** | **Vendor grouping** | Current grouping can use the majority expansion of a vendor’s decor or a zone fallback, with special event groups. Tooltip: **Groups vendors by their assigned expansion or event. A vendor may sell decor from other expansions.** |
| Reputation expansion, `UI/Reputation.lua:81–94, 622–629` | **Expansion** | **Reputation expansion** | Grouping may use a faction mapping or majority of associated decor. Tooltip: **Groups reputation tracks by their assigned expansion.** |
| Sort, `UI/Browser.lua:748` | **Can Get Now First** | **Available now first** | Match status wording. |
| Shared status, `UI/Theme.lua:585–588` | **Close** | **Nearly affordable**, only if the actual bucket is based on price proximity | **[Likely]** “Close” is underspecified. Item panel comments describe a price threshold (`UI/ItemPanel.lua:868`), but verify the bucket across tabs. If it also captures non-price cases, use **Close to meeting requirements** and define its criteria. |
| Shared status, `UI/Theme.lua:588` | **Others** | **Other sources or requirements** | Tooltip: **Includes decor whose availability cannot be determined here.** Verify all bucket members before finalizing. |

**Implementation detail:** Filter names must match actual logic. Changing the Gold label without fixing mismatches between predicate and tooltip would still mislead players.

### Status chips and requirements

| Current reference | Before | After | Display rule |
|---|---|---|---|
| Shared status, `UI/Theme.lua:585`; details, `UI/ItemPanel.lua:850–855` | **Can Get Now** | **Available now**; detail: **Available now · [character]** | Only when the evaluated offer is confirmed usable and checked requirements and costs are met. Tooltip: **Based on the information Housemate can check for this character.** |
| Selected vendor, `UI/ItemPanel.lua:149–153, 180–182` | **Can Get Now from [vendor]** | **Available now from [vendor] · [location]** | Only for that location’s evaluated offer. |
| Character-specific rep, `UI/Theme.lua:283`; `UI/ItemPanel.lua:89–103` | **Character-Specific Rep - Check Alts** | **Character-specific reputation** | Supporting text: **Check your other characters for [standing].** |
| Shared track, `UI/Reputation.lua:778–808` | **Warband** / **Progress · Shared by Your Warband** | **Warband reputation**; **Shared Warband progress** | Only when Blizzard’s reported data confirms it. Do not treat every Renown or Covenant requirement as Warband-wide by name alone. |
| Reputation unknown, `Core/Evaluator.lua:94–109, 131`; `UI/Reputation.lua:781–783, 823–829` | Unknown characters can be omitted; `nil` is compared as zero in warning logic | **Progress unknown · [character]** | Unknown is not **Neutral**, **not discovered**, or **below requirement** unless independently confirmed. Details: **Log in to this character to update their reputation.** |
| Known reputation shortfall, `UI/ItemPanel.lua:33–35, 96–99` | Standing or **Check Alts** | **Requires [standing]** | Detail: **[Character]: [current standing]**. If an alt meets it: **[Alt] meets this reputation requirement.** Do not claim they can buy unless the full offer is evaluated. |
| Multiple eligible alts, `UI/ItemPanel.lua:838–842, 1025–1028` | **Best Character** | **Characters that can get this** | Show up to three confirmed results and **Show all**. Full evaluated eligibility is required. |
| First-copy requirement, `Core/Evaluator.lua:205–208`; `UI/ItemPanel.lua:65` | **Needs Treasure** or an “own first” requirement | **Requires a first copy** | Detail: **Obtain this decor once before buying additional copies.** Name the source when verified. Unknown: **First-copy requirement unverified**. |
| PTR, `Core/Fixes.lua:306, 337` | **PTR only** is recognized; PTR offers are filtered out | **PTR only · Not available on live** | **[Certain]** Marked PTR offers are currently excluded from the final offer list. Proposed display change only if Miriam wants PTR entries visible. |
| Class Hall, `Core/Evaluator.lua:176–180` | Generic class restriction | **[Class] only** | Detail: **Requires access to the [Class] Order Hall.** Assert access only when supported; class alone may not prove prerequisites. |
| Garrison | Gate-dependent source text | **Requires a Garrison** | Add building, level, or quest only when verified. Use **Access not verified** when it cannot be checked. A universal implementation was not established in this review. |
| Covenant, `Core/Evaluator.lua:195–203` | **Needs Covenant** | **Requires [Covenant] · Renown [N]** | Show the selected character’s known Covenant and Renown separately. Do not call it Warband-wide without evidence for that unlock. |
| Endeavor, `UI/Vendors.lua:418–432, 487–492`; `UI/ItemPanel.lua:73–75, 535–546` | **Active**, **In Both**, **not active** | **Active in [neighborhood]** / **Active in both neighborhoods** / **Not active in [neighborhood]** | Include **Requires [Endeavor] · Milestone [N]** when known. Show **Also available in [neighborhood]** only when other requirements are confirmed. |
| Holiday / Timewalking, `UI/Vendors.lua:436–441, 493–497`; `UI/ItemPanel.lua:859–863` | **Only during [event]**, **not active** | **Available during [event]**; **Event inactive** | Show verified dates and time zone when available. Otherwise **Next date unknown**. Preserve event currency and amount. |
| Unknown requirement, `UI/ItemPanel.lua:876–877`; `Core/Evaluator.lua:248–278` | **Price covered** | **Price covered · Requirements unverified** | List the specific unverified condition below. |

### Counters

**[Certain]** The same visual pattern can count different things. Catalog sidebar counts decor entries, while Vendors and Reputation status rows count vendors and reputation groups. Expansion rows can instead show decor collected out of total. `UI/Browser.lua:275–320`; `UI/Vendors.lua:398–402, 445–452`; `UI/Reputation.lua:589–625, 911–921`.

| Reference | Before | After |
|---|---|---|
| Catalog footer, `UI/Browser.lua:1195` | **Showing 12 of 2482** | **Showing 12 of 2,482 decor** |
| Saved / Favorites bar, `UI/Browser.lua:25–29, 813–822, 888–889` | **12 saved** / **12 favorites** | **12 decor saved** / **12 favorite decor**. If filtered: **Showing 5 of 12 saved decor**. The current list total ignores filters. |
| Catalog status sidebar, `UI/Browser.lua:641–645` | **Collected 120** | **Collected · 120 decor** |
| Vendors status sidebar, `UI/Vendors.lua:398–402` | **Collected 12** | **All decor collected · 12 vendors** |
| Reputation status sidebar, `UI/Reputation.lua:601–605` | **Collected 12** | **All decor collected · 12 reputations** |
| Vendor card, `UI/Vendors.lua:311–314` | **3/8 collected**, sometimes **3/8** at narrow widths | **3/8 decor collected**. Preserve “decor” through wrapping or tooltip. |
| Reputation card and level, `UI/Reputation.lua:528–532, 681, 723` | **3/8 decor**, **3/8 collected**, or **3/8** | **3/8 decor collected**. Level tooltip: **3/8 decor collected at this level** if the full label does not fit. |
| Expansion sidebar, `UI/Vendors.lua:445–452`; `UI/Reputation.lua:589–629` | Bare **3/8**, tooltip contains vendor or faction counts | Visible **3/8 decor collected**; tooltip: **[N] vendors** or **[N] reputations**. |
| Map tooltip, `UI/MapVendors.lua:137` | **3/8 collected** | **3/8 decor collected** |

**Counter rule:** A Catalog sidebar count reflects other active filters while excluding that filter group’s own selection where current faceted-count behavior applies. `UI/Browser.lua:275–277`. Proposed help tooltip: **Counts reflect your search and other filters. Counts within a section show matches before that section’s selections.** Validate separately for Vendors and Reputation before using it there.

**Counting contract:** Deduplicate decor IDs when a summary claims unique decor across vendors or reputation groups. If counting vendor-item associations, label accordingly. This review did not establish that every aggregate is deduplicated.

## 3. Alt management and Warband flow

### Keep the default compact

In item details show:

1. One result for the selected character.
2. The objective requirement, regardless of who is selected.
3. One useful alternate-character line when supported by evidence.
4. **Show all characters** only when more detail exists.

Example:

> **Requires Revered**  
> The Tillers · Character-specific reputation  
> Manalisä: Honored  
> Kittyperry meets this reputation requirement  
> **Show characters**

If Kittyperry meets reputation but has an unknown quest or insufficient currency, do not say **Available now · Kittyperry**.

### State contract

| State | What Housemate knows | Exact presentation |
|---|---|---|
| **Known met** | Saved or live standing meets threshold. | **[Character] meets this reputation requirement** |
| **Known short** | Known standing is below threshold. | **[Character]: Honored · Requires Revered** |
| **Unknown** | No usable standing was returned or saved. | **[Character]: Progress unknown** |
| **Confirmed Warband-wide** | Blizzard reports the track as shared. | **Shared Warband progress: Renown [N]** |
| **Sharing unknown** | API did not establish sharing. | **Sharing status unknown** |
| **Covenant** | Selected character’s Covenant and Renown are available or unknown. | **[Covenant] · Renown [N]** or **Covenant progress unknown** |

**[Certain] Current gap:** `UI/Reputation.lua:781–783` adds only characters with a known standing. Its later comparison uses `mine or 0` (`:825–829`), so missing values can trigger the same warning as insufficient values. `UI/ItemPanel.lua:1030–1036` enters its per-character reputation section for a **short** requirement and omits characters without a returned standing.

**Recommended behavior:** Show an unknown row without a progress bar. Tooltip: **Housemate has no saved progress for this character. Log in to update it.** Do not claim the faction has not been discovered without game evidence.

**Data freshness:** Label saved alt information **Last updated on that character** when a timestamp is available. Otherwise use **Saved character data**. Live Warband information should not look as though it was last checked on every alt.

**Covenant caution:** `Core/Evaluator.lua:199–201` uses zero when the saved active Covenant differs. Present **Different active Covenant**, not automatically **Renown 0**. Whether switching Covenants or another account unlock affects a particular vendor requires verification for that offer.

## 4. Waypoints, travel and combat

### Pin behavior

**[Certain]** `Core/Directions.lua:164–189` attempts a TomTom waypoint when installed and then a Blizzard user waypoint. It replaces Housemate’s previous TomTom point, while Blizzard’s user waypoint is also set. The current success return can report success when a map point was created even if `SetUserWaypoint` returned `false`, because it returns whether `point` exists. Vendors and Reputation buttons do not display the result. `UI/Vendors.lua:588–589`; `UI/Reputation.lua:863`.

| Situation | Exact copy / interaction |
|---|---|
| Vendor point known | Primary action: **Pin vendor**. Tooltip: **Sets a Blizzard waypoint. Also adds a TomTom waypoint if TomTom is installed.** |
| Entrance is the actionable point | **Pin entrance**. Supporting line: **The vendor is inside [instance or location].** |
| Both waypoint systems succeed | Brief confirmation: **Vendor waypoint set**. Optional detail: **Blizzard and TomTom**. |
| One system succeeds | **Blizzard waypoint set · TomTom unavailable** or **TomTom waypoint set · Blizzard waypoint unavailable**, according to actual result. |
| Neither succeeds | **Couldn’t set a waypoint**. Show **Copy coordinates** when available. |
| No coordinates | **Waypoint unavailable**. Supporting line: **No verified coordinates for this location.** |
| Existing Blizzard waypoint | Tooltip: **Replaces your current Blizzard waypoint.** |
| TomTom replacement | Tooltip: **Replaces Housemate’s previous TomTom waypoint.** |
| Copy location, `UI/Vendors.lua:193, 515–517` | Current output is plain location text such as `[zone] 52.6, 37.6`, not a confirmed TomTom command. Label **Copy coordinates**. If added later, make **Copy TomTom command** a separate action and validate its format. |
| Copy dialog, `UI/Theme.lua:550–557` | **Press Ctrl+C to copy.** Avoid promising “This closes by itself” unless verified for the key and focus behavior. |

### Multi-step directions

**[Certain]** Directions can prepend a pin instruction and use a dungeon entrance when found. `Core/Directions.lua:197–205, 224–239`. Location selection considers faction, location, and Endeavor ranking (`:255–303`). That does not prove every route, timeline, portal, or mole machine is correct for the current character.

Recommended presentation:

> **Directions for [current character]**  
> 1. [Verified travel step]  
> 2. [Verified entrance or timeline step]  
> 3. Find [vendor] in [location]  
> **Pin [vendor / entrance]**

- State **Directions for [current character]** when the route uses the logged-in character. If inspecting an alt, do not imply the current character has the alt’s class, reputation, faction access, or travel unlock.
- For a Zidormi-dependent location, name the timeline only when verified: **Speak to Zidormi and choose [verified timeline].**
- For a mole machine, portal, or Class Hall route, show known prerequisites and mark unknown access **Access not verified**.
- If coordinates represent an entrance, never label the button **Pin vendor**.
- Preserve the selected item and directions when the world map opens. **[Unverified]** Actual window layering and map-open behavior were not tested.

### Combat and map pins

**[Certain]** Map vendor tooltips avoid fetching new answers during combat and can show names without full status; map pin setup also checks combat. `UI/MapVendors.lua:99, 123, 209`. Core live updates are deferred during combat (`Core/Live.lua:159–174`). Minimap uses the shared pin creation path (`UI/MinimapVendors.lua:119–120`).

- Keep available information visible. If results are deferred, show **Details update after combat**.
- If a specific action cannot be performed in combat, disable that action with **Available after combat**. Do not disable every Housemate interaction simply because combat is active.
- Re-evaluate and refresh once combat ends. Verify this in-game before claiming it works for every control.
- If pinning fails, report the actual failure and offer coordinates. Do not assume every waypoint action is blocked in combat without a test.

## 5. Acceptance scenarios for Claude

These are proposed tests, not tests already performed.

1. **Horde at Founder’s Point:** Select a confirmed both-faction seller’s decor in Catalog, Saved for Later, Favorites, Vendors, and Reputation. No surface shows an Alliance-only restriction. The location remains **Founder’s Point**. Availability remains conditional on actual requirements.
2. **Alliance at Razorwind Shores:** Repeat for a confirmed both-faction seller there.
3. **Dual-location vendor:** Use verified Churbro or Quackenbush records. Each location has its own eligibility, coordinates, event state, and pin. Selecting one does not silently pin the other.
4. **Actual faction restriction:** A truly Alliance-only offer shows **Alliance characters only** to a Horde character, with crest and text. A confirmed Horde alternative is shown separately.
5. **Unknown eligibility:** A source without confirmed faction data shows **Faction eligibility unconfirmed**, never **Both factions** by default.
6. **Legacy reputation:** Compare a known short alt, a qualifying alt, and an alt without saved standing. Unknown is never rendered as zero or a failed requirement.
7. **Warband / Covenant:** Verify shared reputation using Blizzard’s reported state. Test a different active Covenant without presenting Renown as zero.
8. **Counters and filters:** Compare visible rows, sidebar counts, collected/total figures, and selected-filter behavior using known fixtures. Confirm unique decor versus vendor-location counts.
9. **Waypoints:** Test Blizzard only, TomTom installed, a rejected Blizzard waypoint, no coordinates, and an entrance pin. Confirm messages reflect actual results and a new Blizzard waypoint replaces the previous one.
10. **Combat and map:** Enter combat with Housemate open, inspect existing and uncached map pins, attempt relevant actions, leave combat, and verify refresh. Open the map while viewing directions and confirm selection and panel behavior.

**Approval decisions before implementation:** The two choices with the broadest impact are **exclusive buyer-eligibility filters** and renaming the Vendors expansion section to **Vendor grouping**. Both require behavior or information-architecture changes, not just copy edits.
