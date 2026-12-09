# Plane project guidance

## Project

- **Workspace:** `dev`
- **Project:** `SHOPPING`
- **Project ID:** `b25c0cea-908f-4021-948f-434274ce2998`
- **Design review:** [SHOPPING-26](https://plane.wallingford.me/dev/projects/b25c0cea-908f-4021-948f-434274ce2998/work-items/dc144997-592d-4da6-9b3f-b6b8a5e034f7)
- **Architecture spike:** [SHOPPING-27](https://plane.wallingford.me/dev/projects/b25c0cea-908f-4021-948f-434274ce2998/work-items/5e924f74-ae8e-49b0-ab02-1653ffa7ecbb)

SHOPPING-26 is the baseline product specification. SHOPPING-54 refines it with compact two-group store shopping and an implicit Any store default for items without a store restriction. These replace the original per-store trip and SwiftData-sharing sketches.

## Modules and roadmap

| Module | ID | Purpose |
|---|---|---|
| Phase 0: Planning & Repository Setup | `e81e73f2-eba5-478c-a854-0f9ac1951b61` | Historical planning and the confirmed design review. |
| Phase 1: Build & Sharing Architecture | `bf737d6a-19f8-4cf9-8db6-82df0e831252` | Shell, CI, local architecture, and the eventual sharing foundation. |
| Phase 2: Core Shopping Loop | `56692a47-d86b-40e6-b82e-edf96ac5efff` | Household needs, catalog purchase rules, filters, urgency, and one-time behavior. |
| Phase 3: Device & Data Validation | `cd9f93f5-ad3a-4384-a776-14f2f0628f81` | Local/simulated validation and physical-device persistence checks. |
| Phase 4: Household Sync & Sharing | `0a510d14-9e73-4776-b7b5-1cf8bac607d0` | Mandatory managed Core Data private/shared CloudKit sharing and two-phone evidence. |
| Phase 5: Polish & TestFlight | `f9721e39-88e1-4e87-a10c-b3c66b4ed5ca` | Release preparation, including sharing and recoverable clearing validation. |
| Phase 6: Post-MVP Explorations | `86a96d53-07da-4c9b-aacf-816245c1358f` | Pull-to-refresh exploration. |
| Phase 7: UI Simplification | `17f4b53b-dd8d-437b-9328-e55371af27f5` | Compact native controls, direct actions, and transient feedback. |
| Phase 8: Grocery List Organization | `09d071d9-6a3b-48f3-bdfe-c33c78347ad1` | Category-grouped groceries and cart presentation cleanup. |
| Phase 9: Final UI Polish | `057e0be9-d3bc-4019-b440-1526654bf8e3` | Final product-directed Settings, feedback, and scope cleanup. |
| Phase 10: Interaction and Layout Polish | `75a6a861-8c43-4987-887b-5dcdfef81d1f` | Native management-row editing and spacing corrections for Settings and recovery UI. |
| Phase 11: Add Flow and List Consistency | `9e045e46-508a-46d1-99d8-489c8022622f` | Catalog/list add flows, temporary person assignment, anchored presentations, and category-consistent ordering. |
| Phase 12: Settings Integrity and Store-Scope Polish | `7f63b8f0-37f3-437c-b348-2020fdc37aa5` | Durable Settings data, store ordering, and category-first store-scoped grocery presentation. |
| Phase 13: Restore Category Intelligence | `50e324b6-35d2-4e47-826a-5288ceeca70c` | Restore on-device category suggestions and category-fill surfaces across the current UI. |
| Phase 14: Inline Grocery Add | `89fc13a2-c014-44e1-a128-b080d3396b82` | Make list-originated catalog search, category browsing, and remembered-item creation fast and coherent. |
| Phase 16: watchOS Companion | `e0a5bbd4-4f94-48b3-8e46-b0779f9597dc` | SHOPPING-102/120: purchase-rule padlocks and native watch UI; SHOPPING-121: production integration; SHOPPING-122: real Series 11 phone-left-home acceptance. |
| Phase 18: Full Suite Runtime | `5b9a890a-3d77-4497-b8ed-58bb981cf15b` | SHOPPING-108/119: measured exhaustive-test runtime improvements, local/CI timing, proof ownership, quick acceptance CI, and repository testing guidance; based independently on `main`. |
| Phase 19: UI Consistency and Responsiveness | `35ec90c5-145f-432f-b477-893ee98b98e8` | SHOPPING-146/147/148/149/150/151/152: catalog and grocery layout consistency, iPhone and Watch responsiveness, sync presentation, linked performance guidance, CI timeout correction, review fixes, and automatic Watch refresh after local imports. |
| Phase 20: Service Performance Audit | `db962891-9c59-4de1-a6d7-054a5262afd7` | SHOPPING-153/154: move costly iPhone and Watch work behind background workers, then finish the remaining management and recovery commands with authority checks and timing evidence. |
| Phase 21: TestFlight Release Operations | `bbc17b87-4640-4442-9713-22830ae7d12a` | SHOPPING-155/156: publish the UI and performance changes as 1.2.1, document patch/minor decisions, and preserve the dual-target signing fallback until SHOPPING-132 repairs hosted uploads. |
| Phase 22: UI Normalization | `6af6dc13-3c8d-4305-aa7e-e57a6b874e63` | SHOPPING-157: shared Catalog row geometry, store/filter controls, and Stores selection interactions including People. |
| Phase 23: UI Normalization Release | `1ecd3b87-16ce-4fec-a433-31cc2baee7ae` | SHOPPING-158: publish the verified Phase 22 UI corrections as patch 1.2.2 with matching iPhone/Watch versions and exact-source TestFlight distribution evidence. |
| Phase 24: Home Experience Rewrite | `9a1bf46d-f1f4-44f2-94a0-ce8821d68153` | SHOPPING-170/171/172/173/174/183/184/185/186/187/188/189/190/191: [design proposal](docs/design/home-experience.md), native home creation, invitations, switching, deletion, retained-local conversion, account-bound navigation intent, visible iPhone/Watch scope, distinct same-name home labels, exact saved-cart home names, pinned-compiler picker compatibility, copy selection recovery, explicit first-home catalog UI setup, native header and home-scope polish, published bootstrap readiness, and separate physical validation. |
| Phase 25: iPhone Store Picker Counts | `6668dc28-385a-4325-92b5-2bf3f147434e` | SHOPPING-192/194: shared iPhone/Watch purchase-rule occurrence counts, native grocery store selection, and catalog acceptance readiness. |
| Phase 26: Home Sharing Recovery | `ad8f18cc-125f-4c64-aea2-afc52392b1e4` | SHOPPING-196/197: replicated-event sharing repair, truthful invitation errors, durable recovery and patch delivery. |
| Phase 27: Cloud Application Contracts | `3536cc9b-a77f-4a0c-8d1d-a539318cdce0` | SHOPPING-198/199/200: stateful external-service mocks, unit contracts, and integration coverage for sharing, replicated grocery/catalog/cart data, accounts, permissions, and sync status. |
| Phase 29: CI/CD Reliability and Feedback | `ea4974a6-d371-49e9-b6d9-1eb7ab3580c5` | SHOPPING-206/207/208/209/210: required merge checks, measured CI startup investigation, TestFlight review preflight, retained release evidence, and immutable Actions updates. |

| Phase 28: Named Invitations and Responsive Home Settings | `a5894e86-4ff2-4b48-a784-5ef31d8315f3` | SHOPPING-202/203/204/205: [interaction contract](docs/design/home-sharing-interactions.md), independent background refresh and command progress, owner-private named invitations, native invitation journeys, and separate physical-device proof. |

| Phase 30: Home Settings polish | `f15f0382-bcb8-4002-9a2a-53c3fdde59a8` | SHOPPING-212: custom home title, pencil rename, quiet cloud status, and patch 1.5.3. |
| Phase 31: Quantity and Row Layout | `74fc22ec-e8b7-4d50-8e50-22b1886661e5` | SHOPPING-214/215: adaptive quantities, consistent content-sized row spacing, and optimistic Watch Add for patch 1.5.4. |

| Phase 32: Responsive Watch cart state | `8aa2337a-7846-4517-88ef-f0333c682441` | SHOPPING-216: independent local cart edits, causal receipts, changed-need publication and patch 1.5.5. |

Pull-to-refresh is deferred to SHOPPING-31. Catalog import and events are removed from the product scope.

## States

Use `Backlog` for unstarted work, `Todo` for selected ready work, `In Progress` while implementation is active, and `In Review` while awaiting integration or review. Move verified completed work to `Done`; use `Cancelled` or `Duplicate` only when that disposition is confirmed. Do not mark an issue done merely because its branch exists: issue work is complete after its local squash integration and validation. An issue-level PR is not required; the milestone branch receives the phase PR.

## Readiness and blockers

1. Read the complete issue and its dependency relations in Plane.
2. Do not start blocked work. Prioritize ready issues according to their Plane priority and phase dependencies.
3. SHOPPING-24 (app shell and CI) and SHOPPING-28 (this guidance) can start immediately.
4. SHOPPING-27 depends on SHOPPING-24 for the intended local architecture sequence. It establishes the Core Data architecture and local test harness before model work.
5. Apple Developer enrollment was confirmed complete on September 24, 2026. SHOPPING-10 (CloudKit container/capabilities, signing access and two-account setup) was completed on October 5, 2026.
6. SHOPPING-30 requires SHOPPING-27 and SHOPPING-10 (both complete), and is the gate for real shared-MVP evidence. Simulations do not substitute for it.

An obsolete SHOPPING-27 blocked-by-SHOPPING-10 relation was identified during the design review. Its removal must be verified in an authenticated supported Plane UI. The public removal endpoint returned 404, so no state change is assumed here; record the stale edge narrowly until it is removed. The intended dependency remains SHOPPING-27 → SHOPPING-24 only.

## Product contract

The MVP uses one active household grocery-demand list. Store screens filter that shared set; they do not create store-owned trips. A catalog item remembers its explicit store purchase rules or `Any store`; a current need stores requested quantity and `Normal`/`Urgent` urgency. After personal-cart activation, cart membership and cart quantity belong to the authenticated shopper’s unshared private graph, synchronized between that shopper’s devices. Other household members see advisory presence only. Legacy local cart flags remain unattributed migration data until explicit review.

For selected store `S`, availability is `Any store OR the purchase rule includes S`. No explicit store restriction means Any store, including older saved records. Grocery List and In cart always group by category in the active order configured in Settings, followed by archived categories and then Uncategorized. Rows show a trailing store summary (the item's store names, or `Any Store`). In a selected-store view, each eligible row uses a compact accessible symbol to distinguish `Only buy here`—where `S` is the only explicit active store and the item is not `Any store`—from `Can buy here`; those purchase rules are not section headings, and their titles are not row text. Rows never show `Needs store`. Archived-only restrictions stay retained and unavailable at other stores. Include/exclude filters work on explicit store membership, exclusions win, and cannot widen availability. Store choices express household buying rules, not retailer stock.

Ordinary re-add reuses the catalog item's purchase rules, focusing the existing active need rather than duplicating it. One-time needs are separate occurrences: they sync and recover safely, but do not create catalog items, templates, future hints, autocomplete candidates, or learned defaults. Explicit remembering is required to promote one.

Personal checkout must be confirmed and recoverable. It captures exact owner-qualified membership generations, occurrence IDs and causal evidence, skips changed entries, and never deletes catalog knowledge or overwrites a later uncart/re-add. Purchase receipts conditionally fulfill the captured demand; replacement requests survive undo. A second shopper keeps their cart entry and chooses Remove or Buy anyway after seeing an Already purchased notice. See [ADR 0002](docs/architecture/0002-personal-carts.md). Legacy clear history is retained separately and cannot be silently attributed or replayed as personal recovery.

## Architecture and evidence

The recommended baseline is SwiftUI + Core Data + `NSPersistentCloudKitContainer` managed private/shared stores. SwiftData private-device sync does not establish household sharing. Treat managed sharing, CloudKit schema readiness, convergence timing, and two-phone behavior as unproven until SHOPPING-30 records real evidence.

The observed developer environment on December 8, 2026 is Xcode 27.2 (27B52) with an iOS 27.2 iPhone 18 Pro simulator; the app targets iOS 17. Fast local validation is `xcodebuild test -project Shopping.xcodeproj -scheme Shopping -testPlan ShoppingFast -destination 'platform=iOS Simulator,name=iPhone 18 Pro'`. Use `ShoppingCritical` for the tag-filtered Swift Testing smoke suite, `ShoppingAcceptance` for Fast plus six representative UI workflows, and `ShoppingFull` for exhaustive local UI coverage. Routine CI runs Fast and the acceptance UI selection separately from one build so Fast coverage remains independent. CI pins `macos-15`, `/Applications/Xcode_16.4.app`, and iOS 18.5 on an iPhone 16 Pro. The fast and full plans collect coverage against the committed ratcheting baseline. `docs/test-strategy.md` and `docs/continuous-integration.md` record ownership, fixtures, coverage, and triggers. The app cannot claim release-ready shared MVP behavior without SHOPPING-30.

## Branching and release

Keep the root checkout on `main` and create every issue, epic, and milestone checkout inside `.worktrees/` at the repository root. Use Plane-derived branches with an appropriate conventional prefix, such as `docs/shopping-28-plane-guidance`; Plane does not supply or require a Linear `gitBranchName`.

The phase milestone branch is the integration target. Optional epic branches within a phase target the milestone branch, then completed issue branches are squash-merged locally into their parent or milestone. At phase completion, open the milestone-to-`main` PR; The `Build & Test` and `Release SDK Build` checks and independent agent review are mandatory before merging; GitHub approval count remains zero for this single-contributor repository.

Phase 1 and Phase 2 local foundation work merged through PR 1 (`c74cae8`). Phase 3 integrates validated local data recovery and the September 6 grocery UI revisions through PR 2, with the final catalog-caption contrast correction. SHOPPING-9 later completed local and single-iPhone validation ([device validation](docs/device-validation.md)), and SHOPPING-10 completed enrollment and CloudKit setup. Neither satisfies live-sharing acceptance: SHOPPING-30 two-account proof remains a separate gate.

## Phase 33: App Intents, Siri and Home Experience

Module `32925179-3c3d-4115-9dfb-954a07313718` targets minor release **1.6.0**. SHOPPING-217 establishes shared system-action routing; SHOPPING-218 adds catalog-aware Siri and Shortcuts. SHOPPING-220 consolidates Home navigation; SHOPPING-221/222 add safe replacement of an empty, unshared starter Home while joining. Other Homes are kept. SHOPPING-223 owns physical Home validation; SHOPPING-219 owns release evidence. Broader SHOPPING-42 query/Spotlight work remains deferred and is not a dependency of this deterministic system-action slice.

## Phase 34: Grocery add search focus

Module `64432e46-7a50-42e4-8e9d-e45044f9e7aa` delivers SHOPPING-239 as patch
**1.6.1**: grocery + immediately activates native catalog search. The direct
unknown-item creation handoff retains editor focus. No persistence/schema changes.

## Phase 35: Discoverable Siri grocery actions

Module `89ae7ac9-a7eb-45b5-8b68-2d0d8832dc1c` targets patch **1.6.2**.
SHOPPING-240 investigates the shipped Shortcuts/Siri discovery failure and removes
the redundant Open Grocery List action. System discovery and physical spoken
invocation require evidence beyond native intent execution; SHOPPING-225 retains
physical voice acceptance.

## Phase 36: Spoken grocery requests

Module `7432dde3-628a-4be1-99a6-03f7147cfdd2` targets patch **1.6.3**.
SHOPPING-241 repairs the existing voice-add capability with a free-form title
through the iOS 27 Reminders App Intent schema. Catalog matching happens only
after invocation; App Shortcut registration never expands by catalog item.
Shared catalog dialogue preserves Home, revision, authentication and duplicate
guards. Actual Siri routing remains a separate release acceptance gate.

## Phase 37: Grocery occurrence sync integrity

Module `bf234c8a-1fec-4d61-ad93-c45aecadfbcf` tracks SHOPPING-244: the repaired
device incident, [RCA and reproduction](docs/duplicate-need-incident.md), and
conservative reconciliation of identical physical grocery occurrences after sync.
