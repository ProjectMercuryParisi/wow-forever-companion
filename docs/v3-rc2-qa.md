# Forever Companion v3.0 RC2 QA

Audit date: 2026-12-29. Release decision: retain RC2 pending the acceptance gates below.

## Test evidence

| Area | Verified | Open acceptance work |
| --- | --- | --- |
| Synchronization | Live Sync data entry. Read-only parsing and in-memory matching of three valid addon records to existing profiles. Repeated and older imports exercised against those seeded profiles. Export includes inventory, bank, gear, gold, profession ranks, recipes, quest history, XP and cached market rows. | Real browser file selection, 20-second polling after a save, revoked and restored permission, explicit duplicate merge and pre-merge recovery. Realm, trainer and talent metadata require diagnostics. |
| Navigation and layout | All five primary areas and secondary views exercised. Dungeon roadmap filters and guide subviews opened. Dashboard had no document-level horizontal overflow at 390px and 768px viewport overrides. | Populated-profile layouts, keyboard/focus flows, contrast, external link coverage, dense inventory tables and navigation labels. |
| Professions | Ran learned-recipe ingredient and own-stock capacity functions on three read-only imported snapshots. Compared calculated capacity with scanned recipe difficulty. | Independently verify reagents, skill requirements, discovered unlocks, trainer and pattern costs, price quotes and recursive intermediate crafts. |
| Account coordination | Synthetic overlapping requests consume a shared pool once. Known distinct realms are excluded. Consolidated mail is summed. Crafted output waits for a newer bags scan. Delivered output is withheld on the old scan. | Browser order lifecycle, bound and faction cases, ambiguous realm and recipient identity, newer-but-stale inventory and gear/consumable recommendations. |
| Dungeons | Live roadmap and guide navigation. Synthetic test verifies exact quest ID takes precedence over a same-title quest. Compared selected level bands with Blizzard's Forever dungeon announcement. | Separate published level bands from app recommendation bands. Validate quest pickups, prerequisites, minimum levels, rare bosses, blueprints and rewards individually. |
| Economy | Browser showed unknown cash as zero before the fix and Not scanned after deployment. Synthetic 5% fee calculation passed. | Validate vendor/Auctionator matches, deposit treatment, timestamp handling, reserved disposition, farming and gold history with populated data. |
| Gameplay features | Opened Campsite, Talents, Legacy, Class Guide, Leveling, Events and Raids. Events exposed reputation and collection panels. | Verify progression controls, persistence, game rules, calendar, collection completeness and raid milestones. |
| Dashboard | Opened default dashboard, priority actions and shortcuts were visible. | Validate rankings across imported profiles, especially freshness, completed actions, profession costs and readiness. |
| Backup | Observed a live JSON download and restored it through the file chooser into the isolated browser's default profile. Isolated handler tests verified pre-import copy, undo and malformed JSON rejection. | Round-trip a populated fixture and compare orders, history and checklists after reload. |

## Prioritized bug register

| ID | Priority | Finding | Status |
| --- | --- | --- | --- |
| QA-01 | High | Blank realm acts as a wildcard in transfer eligibility and some identity matching. Unknown realm can cause unsafe cross-realm recommendations or ambiguous merges. | Open. Capture a reliable realm identifier and require explicit resolution for ambiguous links. Preserve old aliases and progress. |
| QA-02 | High | Trainer and talent data absent in the inspected addon export. Empty capture gives users little diagnostic guidance. | Open. Instrument capability, missing API, unvisited trainer, selected filter and last capture separately. |
| QA-03 | Medium | Refreshing without a file handle silently returned. | Fixed in 62477e6. Added a recovery instruction and reset the polling signature when selecting a new file. Mocked denial and recovery passed. |
| QA-04 | Medium | Inventory displayed unscanned balance as zero and gave partial balances no qualification. | Fixed in 62477e6. Live Not scanned verified. Mocked partial and complete totals passed. |
| QA-05 | Medium | A different active quest with the same title could override a known quest ID. | Fixed in b5aa01b. Tested completed ID, active ID with a changed title, and title fallback when no ID exists. |
| QA-06 | Low | First sync fix exposed duplicate status text in the accessibility tree. | Fixed in b5aa01b. Live browser retest showed one recovery message and Not scanned gold. |
| QA-07 | Medium | The roadmap shows app recommendation bands as generic Lv ranges. For example, the live Hall of Thanes and City of Dalaran ranges differ from Blizzard's published bands. | Open. Label recommendation and published ranges independently. See [Blizzard's Forever dungeon announcement](https://worldofwarcraft.blizzard.com/en-us/news/24301455). |

## Release gates and optimization

1. Pass a real isolated browser connect, auto-update, permission recovery and populated backup export/import round trip with preserved progress.
2. Verify realm-safe identity, explicit duplicate merge, and restoration after merge across migrated and synthetic multi-realm states.
3. Exercise order planning, reservation, crafting, fresh scans and delivery in a populated isolated browser profile. Cover overlapping orders, inputs consumed by crafting, stale output, recipient restrictions and resolution of binding.
4. Add repeatable fixtures for material costs, skill limits and intermediate crafting. Label unverified unlocks and cash estimates at the point of decision.
5. Establish a sourced dungeon and gameplay checklist. Prioritize verified pickup prerequisites and exact quest IDs over expanding the catalogue.
6. Test all populated dashboard recommendations against the verified inputs above. Promote one highest-confidence action with a specific next step, and defer lower-confidence suggestions.

Character and account data were used read-only for local checks. Test fixture data used for state changes was synthetic or transient. No private snapshots or character details are included in this report.

## Development follow-up — realm safeguards (2026-12-29)

Code: [3e8da7f](https://github.com/ProjectMercuryParisi/wow-forever-companion/commit/3e8da7f04c28e6432f1e23b0b99d8da1c2f5b0d4).

- QA-01: Implemented conservative browser-side realm eligibility. Unknown or conflicting realm evidence blocks cross-profile material allocations, gear/craft suggestions, shared market quotes and new alt orders. Own-stock and own-price use remains available. Duplicate display names block automatic cross-profile transfers. Existing order/checklist data is preserved.
- Added per-profile local realm confirmation in Roster → Characters, with explicit confirmation and conflict rejection. No realm is inferred from a blank value. This is a user-attested workaround, not reliable addon realm capture.
- Unique existing blank-realm aliases can still receive blank-realm snapshots. A migration to a named realm requires compatible recorded or locally confirmed realm evidence; ambiguous/conflicting imports are skipped with recovery instructions, not silently merged or duplicated. Same-name characters on different realms require explicit identity resolution; the current implementation deliberately skips ambiguous imports.
- QA-02: Inventory now displays recorded capture capabilities, trainer/talent record counts and available timestamps. This does not fix missing API data; addon instrumentation and in-game capture remain open.
- Updated sync instructions: automatic event capture; /fcs is optional for diagnostics, and logout or /reload persists SavedVariables.

**Development regression evidence:** 12 synthetic assertions passed (blank/same/different/conflicting realms, faction, known binding, duplicate names, retained blank alias, rejected conflicting snapshot, explicitly confirmed migration, retained alias after migration, JSON backup preservation). 478 simulated view renders passed. No private character data was used or committed.

**Retest required:** verify the deployed changes, confirm actual realms on isolated populated profiles, test real file connection and automatic update after logout, test a populated backup export/import round trip, test duplicate merge and restoration, exercise the full order lifecycle in the browser, and obtain real addon realm/trainer/talent diagnostics. QA-01 is code-fixed for the transfer guard but not fully accepted; QA-02 and QA-07 remain open. Stable release remains blocked.

## Ruleset correction — supersedes traditional realm confirmation

Forever is realmless within each regional ruleset; see [Blizzard's ruleset announcement](https://worldofwarcraft.blizzard.com/en-us/news/24302070) and [ruleset/economy reference](https://www.icy-veins.com/wow-forever/realms). A blank traditional realm field is not by itself an addon defect, and is not proof of Normal/PvE membership. Code [3d404d1](https://github.com/ProjectMercuryParisi/wow-forever-companion/commit/3d404d15b637fe583f7171e0154596e064f86724) replaces the realm confirmation UI with region and ruleset selection, including a one-time bulk confirmation for unassigned profiles. Existing aliases, local progress and confirmed scopes are retained. Cross-profile recommendations require matching confirmed scope and faction, with existing binding and duplicate-name checks. Legacy explicitly named realms retain their compatibility guard. Unknown scope is not a wildcard. Automatic ruleset/region capture remains unverified.

Nine synthetic assertions passed (unknown scope, shared Normal scope, distinct region, distinct ruleset, faction, known binding, duplicate names, blank export retaining confirmed scope, backup preservation); 478 simulated renders passed. Retest the real browser's bulk confirmation, blank-realm reimport, populated backup and transfer lifecycle. No private roster was published. Retain RC2 pending live acceptance.


## Browser acceptance follow-up

Continued from the ruleset correction on GitHub Pages. Browser changes used only disposable profiles and synthetic inventory. Actual snapshots were read locally for aggregate recipe checks.

| Gate | Evidence | Result |
| --- | --- | --- |
| Deployed ruleset controls | Confirmed a fixture profile on Europe/PvP, then bulk-confirmed the unassigned profiles on Americas/Normal. The existing Europe/PvP confirmation remained intact. | Pass |
| Blank legacy realm and duplicates | Imported and reimported blank-realm snapshots through the file chooser. Confirmed scopes survived. With two same-name profiles, the importer skipped the ambiguous record and merged the other two. A conflicting scope merge was blocked, and explicit recovery merged the compatible duplicate into one profile. | Pass for tested cases |
| Scope and reservation | A compatible five-unit stack supplied four units to a two-craft order. A larger conflicting-scope stack contributed nothing. A cross-scope order attempt produced no order. Clearing the supplier's scope removed the allocation. | Pass |
| Populated browser backup | Downloaded a backup with synced inventory, scope confirmations and the pending order. Cleared the supplier scope, imported the downloaded backup, reloaded, and observed the original four-unit reservation restored. | Pass for tested fields |
| Crafting and delivery | Queued an ingredient-backed order, marked it crafted, imported a newer bags snapshot containing two finished items, and observed two items in the delivery and mailing list. Confirmed delivery and the mail line disappeared immediately. | Pass via manual snapshot imports |
| Automatic synchronization | The native Connect local file picker did not expose a usable chooser through browser automation. Attempting to inspect the desktop Edge window timed out awaiting Computer Use approval. Manual file selection and fresh-snapshot processing passed. | Open for native connection, polling and permission recovery |
| Trainer and talent diagnostics | Browser displayed synthetic attempt status and timestamps. Three real exported records had zero trainer/talent entries, no trainer-attempt timestamp and talent capability marked unavailable. Installed addon has a trainer-window capture path and a conditional legacy talent API path. | Display passed. Real trainer event and client API capture remain open. |
| Profession recommendations | Ran current ingredient and transfer capacity functions against the locally read snapshot with an assumed common confirmed Normal scope. Checked own and shared stock separately. Browser fixture exercised an actual ingredient-backed order. | Capacity check passed. Live trainer fees, unlocks and game outcomes remain open. |

### QA-08 — delivered stock could re-enter the planning pool

High priority. The browser reproduced a completed order disappearing from the mailing list while a new material request could immediately reserve the same stale bag units. Commit [d4c0430](https://github.com/ProjectMercuryParisi/wow-forever-companion/commit/d4c0430e08e1d67ff7c37fb9ec578f617b64d4a1) removes delivered quantities from the old bags snapshot before allocating new requirements, including when the recipient's scope has changed. It caps the hold at the quantity shown in bags so it cannot consume bank-only stock. Local regression tests reproduced the original failure and passed the delivered-stock, changed-scope, fresh-scan and bank-preservation cases. After deployment, the same browser request changed from two units reserved to zero reserved and two missing, with the delivered line still absent from the mailing list. The updated trainer label was also visible on GitHub Pages.

**Release status:** retain RC2 pending native polling and permission recovery, in-client trainer/talent capture, and the remaining acceptance cases above.

## Optional navigation interoperability (FCS 0.4.4)
- Website: [f065b82](https://github.com/ProjectMercuryParisi/wow-forever-companion/commit/f065b82a1a84961b422a9448109f039de2424a94). Addon: [e222fb6](https://github.com/ProjectMercuryParisi/wow-forever-companion/commit/e222fb693d1eb03d55fbcdece9bb348b20dd120f), TOC [a4e7c2a](https://github.com/ProjectMercuryParisi/wow-forever-companion/commit/a4e7c2a27b774794b6241e153a168a522a0b440f).
- Uses the documented [Shortest Path Forever API](https://github.com/cjber/shortest-path-forever/blob/main/docs/api.md). Optional dependency; guard API version and method existence. /fcroute mapID x y label requests one asynchronous PlanRoute from player; /fcgo starts one explicitly requested Navigate. Coordinates entered as 0–100, converted to normalized 0–1. No automatic navigation, route requests, movement, network upload or purchases. The existing modeled route remains the fallback.
- Lightweight separate 15-second/zone-change snapshots capture position, bind location, speed, provider capability and current journey. Flight-master map observations retain CURRENT/REACHABLE nodes; unknown nodes are not treated as locked. Matching observed hubs are added to the website known-flight list on explicit user action. Last requested estimate and observed journey are timestamped historical results, not current countdowns or automatic replacements for modeled travel times. Coordinates must be verified manually. No multi-stop API submission yet.
- Native SavedVariables structure retained. Browser merge keeps newer travel subrecords and union of observed flight nodes. No private snapshot data committed.
- Verification: 11 synthetic website assertions, 482 simulated view renders, Lua 5.4 syntax and mocked Lua API checks (position, provider, observed nodes, command validation, callback success/failure, replacement cancellation, guide call, missing provider) passed. ZIP source blob hashes match GitHub. Live WoW client and Pages deployment not independently verified. Test on a disposable browser profile and with actual installed Shortest Path Forever, including route in combat refusal, unknown coordinates, reload, missing addon, switching character, performance and populated backup.
- [WoW Teleport](https://www.wowtp.com/en/about) is a reference only; no documented public API or reusable data license verified. Do not scrape/republish its database without permission. Its listed contact is facer@dacompany.co.kr. Ask for approved zero-cost read-only access or licensed export for quest, NPC, vendor, dungeon and map coordinates. No outreach sent. Region-specific auction prices must not be conflated with our roster's Auctionator quotes.
- Questie, GatherMate2, RareScanner and Everything WoW dataset reuse remain investigation tasks. Stable v3.0 still gated on live QA.

## Pre-departure restock planner (RC2)

[469f272](https://github.com/ProjectMercuryParisi/wow-forever-companion/commit/469f272c6ee2851363a608363b82d492c096ee54), [73355e2](https://github.com/ProjectMercuryParisi/wow-forever-companion/commit/73355e28ae62f547e85cd020cf422320dc92f1c3). Today → Restock & buffs and Trip planner shortcut. Curated 42 consumables, level and First Aid use gates, class-based categories, one food choice, shared stock and pending order checks, cached/local quote comparisons, explicit individual craft queue action and consolidated shopping list. Default session targets and 100 copper per estimated skill point are adjustable heuristics. 11 targeted assertions and 484 simulated views passed on initial implementation; follow-up shared stock, reservation, pending order and panel checks passed. No real client/browser acceptance test yet. Prices can be missing or stale; planner-only quotes are manual. Provisional skill probabilities, incomplete class/consumable coverage, weapon eligibility, binding and bank availability need validation. No automatic purchases or mail. Plans are virtual until individual orders are queued; recheck Supply allocations after queuing. Native v0.4.4 addon unchanged. Sources linked in UI: Forever item records, Icy Veins First Aid, Wowhead consumable stacking and Mobalytics class guides. Spider Sausage: level 35, Cooking 200, 2 White Spider Meat, +15 Stamina/15 min, trainer; do not recommend for lower-level recipients.
