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
