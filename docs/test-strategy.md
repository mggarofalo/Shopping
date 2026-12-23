# Test strategy

The repository has one owner for each kind of evidence. `ShoppingFast` owns deterministic app logic and persistence behavior. `ShoppingFull` owns simulator workflows and accessibility; `ShoppingAcceptance` selects six of those workflows alongside all Fast tests for routine feedback. `ShoppingPerformance` owns measurements. `ShoppingDevice` and the manual protocols own system behavior that a simulator cannot prove.

## Test layers

| Layer | Framework | Owner | What it proves |
| --- | --- | --- | --- |
| Unit | Swift Testing | `ShoppingCritical` and `ShoppingFast` | Deterministic value and filtering rules without a store or UI. |
| Integration and persistence | Swift Testing or XCTest | `ShoppingFast` | Core Data commands, SQLite relaunch, recovery, replica ordering, and failure rollback. |
| User interface | XCTest UI automation | `ShoppingFull`, with six workflows selected in `ShoppingAcceptance` | User workflows, accessibility, layout, appearance, and fixture relaunch on Simulator. |
| Performance | XCTest measurement and manual Instruments traces | `ShoppingPerformance` | Stable service and loaded-interface measurements. |
| Device and system | XCTest UI automation plus a recorded manual protocol | `ShoppingDevice` and `docs/device-validation.md` | Signed-device launch, VoiceOver, Reduce Motion, offline behavior, and live CloudKit limits. |

Swift Testing tags add a second, semantic view across source suites. The `.critical` tag selects release-sensitive unit and persistence checks in `ShoppingCritical`. The migrated filter suite also carries `.unit`. The optional-quantity suite carries `.integration` and `.persistence`. XCTest UI automation stays in XCTest because it depends on `XCUIApplication`, accessibility audits, screenshots, and performance metrics.

## Cloud application contracts

Both unit contracts and cross-boundary integration tests are required. Unit tests
verify inputs, outputs and state transitions; integration tests run production
services and composition over isolated stores while controlling external service
observations. Stateful mocks have their own contract tests and must preserve
physical replica identity, uncertain outcomes and account boundaries.

The [cloud application testing model](cloud-application-testing.md) maps these
boundaries to their owners. New cloud-related defects should gain a local
application regression whenever the failure can be expressed under the service
contract. Live configuration validation remains separate evidence, not a reason
to omit deterministic application coverage.

## Source inventory

The September 23 SHOPPING-108 inventory, based independently on `main`, has 215 fast tests and 67 non-performance UI tests: 282 in `ShoppingFull`. Its pre-commit fast validation passed all 215 tests. Phase 17's separate 284-test inventory is not part of this branch; its open PR remains independent. SHOPPING-119 adds three fixture tests (218 Fast tests) and consolidates the rendered ordering scenarios; the [ownership ledger](test-ownership.md) accounts for the changed UI inventory and the [redesign report](test-redesign.md) records the measured comparisons.

The historical September 8 file-level inventory below covers the 221 tests then maintained: 166 fast tests and 55 non-performance UI tests. The 5 performance tests stay outside the ordinary total. “Fast” means a file contributes to the deterministic run. UI files range from about 10 seconds to several minutes. Six selected methods also run in routine acceptance; the complete files run in the exhaustive plan. Use current xcresult counts and per-test records for runtime comparisons rather than treating this historical table as a current manifest.

| Source | Tests | Layer | Runtime dependency | Cost | Coverage owner and notes |
| --- | ---: | --- | --- | --- | --- |
| `CatalogFilterUnitTests.swift` | 11 | Unit | None or isolated UserDefaults | Fast | Swift Testing; filter, suggestion matching, and navigation state tagged unit and critical. |
| `CatalogFilterTests.swift` | 5 | Integration | In-memory and SQLite Core Data | Fast | Catalog metadata, identity, and relaunch behavior. |
| `CatalogManagementTests.swift` | 18 | Integration | In-memory and SQLite Core Data | Fast | Catalog commands, stale suggestions and batches, recovery, and rollback. |
| `CatalogMembershipModelTests.swift` | 6 | Integration | In-memory Core Data | Fast | Catalog row membership: one read per store change, none per keystroke; shown rows match a read of only those rows; failure fallback (SHOPPING-541). |
| `GroceryCatalogAddWorkTests.swift` | 2 | UI hosting / Integration | `.performance` preview fixture, in-memory | Fast | Add to Groceries builds its need index once per body while typing, with and without Urgent only; lists the same items as a per-item index (SHOPPING-543). |
| `CategoryManagementTests.swift` | 9 | Integration | In-memory Core Data | Fast | Category ordering, scope, deletion, and revision behavior. |
| `ChecklistSafetyTests.swift` | 9 | Integration | In-memory Core Data | Fast | Captured checkout, stale changes, and invalid graph handling. |
| `GroceryEditingTests.swift` | 16 | Integration | Core Data writer contexts | Fast | Atomic edits, permission failures, responsiveness, and recovery. |
| `GroceryNavigationStateTests.swift` | 11 | Integration | UserDefaults and Core Data | Fast | Filter persistence, canonical scope, sorting, and add-scope behavior. |
| `GroceryNeedTests.swift` | 13 | Integration | In-memory and SQLite Core Data | Fast | Need identity, re-add, one-time isolation, and clear behavior. |
| `LocalDataRegressionTests.swift` | 4 | Integration | 2 SQLite contexts | Fast | Explicit local merge and duplicate-occurrence regressions. |
| `ManagementWriterScopeTests.swift` | 2 | Integration | Multiple persistent stores | Fast | Stale scope rejection for category and catalog writers. |
| `OneTimePromotionTests.swift` | 9 | Integration | In-memory and SQLite Core Data | Fast | Promotion identity, collisions, rollback, and relaunch. |
| `OptionalQuantityTests.swift` | 3 | Integration | In-memory and SQLite Core Data | Fast | Swift Testing; tagged integration, persistence, and critical. |
| `PersistenceContainerTests.swift` | 15 | Integration | Persistent stores and history | Fast | Store routing, history, journaling, load failure, and imported graphs. |
| `PersistenceHarnessTests.swift` | 16 | Integration | Disk-backed local harness | Fast | Save ordering, relaunch, trimming, recovery, and store ownership. |
| `PreviewFixtureTests.swift` | 7 | Integration | App-owned fixture stores | Fast | Fixture content, writable paths, pruning, and deliberate relaunch. |
| `SchemaVersionTests.swift` | 4 | Integration | Bundled model and saved V1 and V6 fixtures | Fast | Schema contract, optional IDs, V1 and V6 migration, and recovery graph. |
| `StoreManagementTests.swift` | 15 | Integration | Multiple persistent stores | Fast | Canonical scope, ordering, archive, restore, and removal. |
| `PersonalOutboxReplayTests.swift` | 24 | Integration | SQLite participant home with a purchase history built through the real commands | Fast | The full outbox replay skips only what is already written: after it, the pre-Phase 51 replay kept in the file writes nothing and reports the same failures, from settled, unpublished, deleted-record, held-access and unreadable-record states, a home whose row is gone or whose deletion is recorded, two homes in one account, a restore that restored nothing or lost its checkout, a checkout that accepted nothing, a legacy presence record and a retired command authority; a replay over a settled, held, blocked or vanished home opens no publish transaction (the smaller of two samples) and its decode count is linear at 40 and 80 purchases; a republished record is shown by the records written, not by a transaction count. |
| `PersonalCartSnapshotDifferentialTests.swift` | 10 | Integration | SQLite participant home with a purchase history built through the real commands | Fast | The one-transaction cart snapshot against the five reads it replaced: generated histories offline, online and published, another shopper's presence, importing and unreadable household records, unreadable private records, a blocked home and a second home; one transaction and linear decodes. Presence is read in one order, by shopper then grocery. |
| `HistoryScalingWorkTests.swift` | 4 | Integration | SQLite participant home with a purchase history built through the real commands | Fast | Work counts, not time: the fulfilled-needs rules against their frozen pre-Phase 51 copy, and each read's decode, transaction and fetch counts at 40 and 80 purchases (the smaller of two samples), with the fulfilled-needs rules and the reads built on them held to linear growth in decodes and to no growth in fetches. The launch line's record counts match the store, SQLite and in-memory, counted per kind without loading a record. |
| `FulfilledNeedsDifferentialTests.swift` | 1 | Integration | 50 seeded random histories of 40 steps, each in its own SQLite participant home; steps choose by insertion order, so a seed takes the same steps on every run | Fast | The fulfilled-needs rules give the same needs, or refuse with the same error, as their frozen pre-Phase 51 copy after every step, read both from committed rows and on the writer inside a command that has inserted, edited and journalled groceries and not yet saved: adds, edits, rule changes, cart, checkout, restore, archive, a second shopper's matching and stale receipts, retractions, half-imported, undecodable and conflicting records, offline and online, home access blocks, grants, read-only and writable records, a home deletion, damaged home access, and checkouts of another account or list. |
| `CatalogAddFulfilledNeedsTests.swift` | 2 | Integration | SQLite participant homes taking 12 seeded histories of 40 steps; two identical homes with 20 groceries hidden by a held checkout | Fast | Every answer an add command takes from its shared read of a fulfilled-needs rule equals a fresh read of that rule at that moment on the same context (the Debug-only `CommandFulfilledNeeds.audit`), including while renewing groceries hidden by a held checkout; a 20-grocery preview reads each rule once and the add at most twice, by decode count (the smaller of two samples). |
| `CategoryManagementUITests.swift` | 6 | UI | Simulator app and isolated store | Slow | Full plan; native selection and accessibility workflows. |
| `ChecklistUITests.swift` | 7 | UI | Simulator app and isolated store | Slow | Full plan; cart, clear, recovery, quantity, and accessibility. |
| `ClearInterruptionUITests.swift` | 1 | UI | Simulator app and forced process exit | Slow | Full plan; committed clear recovery after abrupt termination. |
| `GroceryEditingUITests.swift` | 13 | UI | Simulator app and isolated store | Slow | Full plan; editing, filtered category/cart feedback, keyboard dismissal, catalog suggestions, relaunch, Dynamic Type, and optional quantity. |
| `OneTimePromotionUITests.swift` | 4 | UI | Simulator app and isolated store | Slow | Full plan; promotion choices, conflicts, relaunch, and sorting. |
| `ShoppingAppearanceUITests.swift` | 3 | UI | Simulator app in 2 appearances | Very slow | Full plan; light, dark, and accessibility-size layouts. |
| `ShoppingDeviceUITests.swift` | 8 | UI and device | Simulator or signed device | Slow | Full and device plans; accessibility, compact layout, and recovery copy. |
| `ShoppingLaunchTests.swift` | 15 | UI | Simulator app and isolated store | Very slow | Full plan; broad launch, settings, filters, catalog, and store workflows. |
| `PerformanceRegressionTests.swift` | 6 | Performance | Loaded in-memory service fixture; SQLite participant homes with 400 and 800 purchases built through the real commands | Measured | Performance plan only; service and catalog-suggestion latency baselines, and the wall-clock gate on the purchase-history reads, the re-add and the settled outbox replay: a limit at 800 purchases and at most 2.6 times the time for twice the history. |
| `PerformanceFlowUITests.swift` | 2 | Performance | Loaded simulator fixture | Measured | Performance plan only; UI trace routes and metrics. |

`LocalTwoContextHarness.swift`, `Fixtures/generate-shopping-v1-fixture.swift` and `Fixtures/generate-shopping-v6-fixture.swift` are support code, not test suites.

`PurchaseHistoryFixture.swift` builds a home's purchase history through the real commands for scaling tests: trips, items per trip and a seed, plus a restored checkout, a checkout held offline and a second shopper's receipts. `LegacyFulfilledNeedsOracle.swift` is a frozen copy of the fulfilled-needs rules from before Phase 51; rewrites of those rules are compared with it, and it is never edited to follow production. Both are support code.

## Inventory findings

The earlier suite already had good product coverage, but its categories lived mostly in target and class names. SHOPPING-63 moved the execution boundaries into shared plans. SHOPPING-61 made the remaining ownership explicit, moved 6 suitable checks to Swift Testing, and added 3 focused navigation-state checks.

The inventory found these boundaries:

- The first 3 tests in `CatalogFilterTests.swift` were pure value tests mixed with Core Data integration. They now share the tagged unit file with focused store-selection, focus-routing, and recovery-copy checks.
- Optional-quantity behavior spans in-memory commands, recovery, and a 2-context SQLite simulation. It remains an integration suite but now uses Swift Testing tags and traits.
- UI files contain workflow assertions rather than domain assertions. Moving them to Swift Testing would remove required XCTest UI APIs and add no value.
- Performance tests were misplaced in ordinary regression coverage before SHOPPING-63. They now run only through `ShoppingPerformance`.
- No test uses `#if targetEnvironment(simulator)` to decide its category or locate a fixture.
- Consolidation requires an explicit retained owner for each behavior in the [test ownership ledger](test-ownership.md). Prefer deterministic coverage for rule matrices and isolated fixtures for incidental setup. Preserve representative UI interactions and distinct clear, identity, and recovery boundaries even when related domain rules already have fast tests.

## Quick acceptance boundary

Following [Apple’s guidance](https://developer.apple.com/videos/play/wwdc2022/110361/), `ShoppingAcceptance.xctestplan` combines the exact `ShoppingFast` target/options with six explicit UI methods on one platform. The canonical manifest covers catalog add/reuse, scoped checkout, abrupt-exit clear recovery, one-time isolation, remembered editing/relaunch, and large-text checklist controls. The [ownership ledger](test-ownership.md) records the proof retained by these scenarios and the exhaustive suite.

Routine CI builds this plan once, then runs `ShoppingFast` and the selected UI target into separate result bundles. The unchanged Fast-only coverage gate cannot be boosted by the UI portion. Built-selection and result-selection checks reject accidental broadening, missing methods, skips, and duplicate executions. All remaining maintained UI tests stay in the manual `ShoppingFull` plan with its exact-SHA local attestation requirement. See [CI commands and triggers](continuous-integration.md) for the execution sequence and provisional feedback budgets.

## Fixtures and relaunch

Every test creates a unique store. Unit tests use no store. Integration tests use in-memory stores or unique directories under the test host’s temporary directory. UI tests pass a requested path through `SHOPPING_UI_TEST_STORE_PATH`. The app keeps writable Simulator paths and maps paths from another device-runner sandbox into its own Application Support directory. This launch-environment store selection, and the performance fixtures chosen by `SHOPPING_PERFORMANCE_FIXTURE`, exist only in Debug builds; profile them with a Debug build, since Release ignores them.

Fixture launch is idempotent. A deliberate relaunch removes `SHOPPING_UI_TEST_FIXTURE`, reuses the resolved store path, and does not seed again. The pruning policy removes only complete app-owned SQLite groups and old history tokens. It never reads, writes, logs, or deletes the user’s normal Shopping store.

## Catalog suggestion tuning

Catalog suggestions normalize case, diacritics, character width, and repeated whitespace before matching. Exact matches rank ahead of prefixes, then substrings, then Jaro–Winkler fuzzy matches. Substring matching starts with 1 character; fuzzy matching starts with 3 characters and requires a score of at least 0.85. Results use deterministic name and identity tie-breaks and are capped at 5.

The matcher runs locally and synchronously over the already scoped catalog snapshot, so typing cannot create persistence writes or publish a result for an older query. The performance fixture measures an exact result near the end of a 1,000-item catalog over 20 iterations. On the documented iPhone 17 Pro simulator it recorded p50 36.09 ms, p95 36.61 ms, and worst 36.68 ms against a 100 ms ceiling. Grocery UI tests own selection semantics, keyboard focus, store-scope narrowing, saved metadata, cancellation, and accessibility XXXL layout.

## Coverage baseline and gate

`ShoppingFast` and `ShoppingFull` collect coverage. The required CI job exports machine-readable `xccov` JSON, a short Markdown summary, and the existing test summary. `.github/scripts/check-coverage.sh` compares the app target with `.github/coverage-baseline.json`.

The September 8 `ShoppingFast` baselines are toolchain-specific because Xcode 16.4 and Xcode 26.6 produce different coverage maps for the same maintained source:

| Scope | Line coverage | Function coverage |
| --- | ---: | ---: |
| Whole `Shopping.app` target, Xcode 16.4 | 39.33% | 31.86% |
| Whole `Shopping.app` target, Xcode 26.6 | 41.71% | 34.84% |
| Whole `Shopping.app` target, Xcode 27.2 (local, December 8, 2026) | 57.19% | 58.30% |
| Deterministic domain and service files | 96.42% | Not gated |

The Xcode 27.2 row comes from a clean local `ShoppingFast` run (1,125 passed, 1 skipped) at `a85f879` on the iPhone 18 Pro iOS 27.2 simulator, so `check-coverage.sh` can run on the current build Mac. Hosted CI still gates on Xcode 16.4. The gate allows a 0.5 percentage-point change before it treats the result as a material regression. Raise the committed baseline when coverage grows. Do not lower it to make a change pass.

The deterministic scope includes `CatalogFilter.swift`, `GroceryNavigationState.swift`, `NeedService.swift` and its `NeedService+*.swift` extension files, `NeedServiceError.swift`, `ShoppingPerformanceTrace.swift`, `PersistenceConfiguration.swift`, and `PersistenceModels.swift`. Each file split from `NeedService.swift` joins the list in the commit that creates it, if it has executable lines; `check-coverage.sh` rejects a listed file with none. It exceeds the 90% goal. The fast whole-app number remains below 80% because `ShoppingFast` deliberately does not render the large SwiftUI view files. `ShoppingFull` owns those paths; its final local validation reached 89.83% line coverage and 82.73% function coverage for `Shopping.app`, clearing the maintained-source goal without slowing required pull-request feedback. Generated Core Data accessors need no exclusion because this project defines its managed object properties in maintained source.

## Reliability and skips

The plans do not retry failures. Runtime skips are allowed only when a real capability is unavailable, and the reason must appear in the result. Current tests need no platform-category skips.

Known lookup and accessibility-count flakes were fixed under SHOPPING-60 and SHOPPING-63. The performance UI flow remains manual until it produces 3 consecutive hosted passes. A physical `ShoppingDevice` run still needs the signing account and profiles tracked by SHOPPING-10. Until then, simulator checks remain required and the manual device record must state the exact missing proof.

## Runtime measurements

`.github/scripts/test-timing.py` records phase wall time with a monotonic clock and exports every test's duration and result from `xcresulttool get test-results tests`. Numeric durations are retained when available; formatted durations from older result schemas are marked as rounded, and missing durations stay unknown. Suite totals sum their tests; these totals are not elapsed time when tests overlap. The Markdown report lists the slowest 15 suites and 20 tests, while JSON retains every test, failure, phase exit status, device, toolchain, and source revision.

The full local runner retains lightweight pass/failure reports in the Git common directory at `shopping-test-timings/<SHA>/<unique-run-id>/`; raw result bundles and logs remain temporary. These durable reports provide the history for later regression comparisons. The focused example below uses temporary storage, so retain its reports with the investigation evidence when comparing results.

For focused experiments, capture metadata before building, time the command, then export the result. Use the same simulator, test selection, and build conditions for before/after comparisons:

```bash
artifacts="$(mktemp -d "${TMPDIR:-/tmp}/shopping-timing.XXXXXX")"
.github/scripts/test-timing.py init --plan ShoppingFull --json "$artifacts/Metadata.json"
.github/scripts/test-timing.py run --phases "$artifacts/Phases.jsonl" --phase test --record-command \
  --log "$artifacts/Test.log" -- \
  xcodebuild test -project Shopping.xcodeproj -scheme Shopping -testPlan ShoppingFull \
  -destination 'platform=iOS Simulator,name=iPhone 18 Pro' \
  -only-testing:ShoppingTests/ChecklistUITests \
  -resultBundlePath "$artifacts/Results.xcresult"
.github/scripts/test-timing.py report --plan ShoppingFull --metadata "$artifacts/Metadata.json" \
  --phases "$artifacts/Phases.jsonl" --result "$artifacts/Results.xcresult" \
  --json "$artifacts/Timing.json" --markdown "$artifacts/Timing.md"
```

`--record-command` saves the command arguments to the phase record for reproducible test selections and worker settings; use it only with commands that contain no secrets. The command wrapper returns the original failure status, including signal exits. Run `report` after a failed command as well; an absent or incomplete result bundle produces a diagnostic report rather than a passing test result. Standalone reporting without `--metadata` explicitly warns that revision and toolchain describe the reporting environment. Captured metadata is required for a historical before/after comparison. This framework records observations without retrying tests or introducing a timing gate.

Validate reporting and the local attestation runner without a simulator:

```bash
PYTHONDONTWRITEBYTECODE=1 python3 -m unittest discover -s .github/scripts -p 'test_test_timing.py'
```


### Live system text-size UI tests

The six UI workflows using `SystemTextSize` need the host Simulator driver:

```sh
.github/scripts/with-system-text-size.py -- xcodebuild test \
  -project Shopping.xcodeproj -scheme Shopping -testPlan ShoppingFull \
  -destination 'platform=iOS Simulator,name=iPhone 18 Pro' \
  -only-testing:ShoppingTests/HomeSharingStatusUITests/testStatusCheckAndReturnKeepSavedHomeAtAccessibilityTextSize
```

The wrapper forwards its private request directory to each runner using
`TEST_RUNNER_` variables and targets that runner's own `SIMULATOR_UDID`, including
parallel clones. It sets the real OS category with `simctl ui`, verifies it and
restores the captured original. Tests independently verify fresh UIKit category
and unchanged process identity after each background/return. Run these methods
with exclusive ownership of their simulator. Missing driver, stale commands,
readback mismatch or failed cleanup fail the run. Local/hosted Full and hosted
acceptance already include the wrapper; other suites do not require it unless
they select these methods. This does not automate Apple's Settings slider or
provide physical-device evidence.

The opt-in DEBUG runtime probe also observes actual connected-scene activation
states. System text-size background transitions require fresh same-process
metadata with every connected scene in the background; foreground observations
require an active scene as well as exact category and freshness. This avoids
relying on XCTest's asynchronously cached background state. Failure teardown
still restores the host's captured original category.

### Fixture completion contracts (SHOPPING-234)

An open store or selected Home is not evidence that discovery or a durable
invitation acknowledgement has completed. Keep `waitForReady` scoped to store
availability; tests that intentionally inspect an in-flight operation still need
that boundary. Await the additional witnesses required by the *next* action.

`FixtureReadiness` is test-owned: it subscribes to observable changes, rechecks
after registration, and evaluates exact prerequisites after pre-mutation
notifications. It never changes app state. Its five-second deadline bounds
observation, not the duration of a preceding service call. Cancellation and
operation errors propagate; a timeout names expected and observed values.
It uses no polling sleeps; the one timer is a failure deadline.

The interrupted-replacement fixture requires the expected account/Home scope,
replacement ID, target and stage, invitation account/imported Home and durable
acknowledgement before explicit recovery. The sharing-status access fixture
awaits fresh discovery after selection, then checks the captured account,
selected scope and explicit-choice authority, plus the exact graph's access.
Discovery may legitimately renew the presentation when the selected Home's access
changes. Require the resulting active presentation to match the captured scope
and current coordinator generation; do not require its pre-discovery ID. A new
Home choice, renewed choice or account rejects the fixture action. Existing
held-operation tests must always release and drain their workers, including when
an intermediate prerequisite throws.

Use explicit barriers to hold completion at service or journal boundaries. Show
that the old proxy witness already passes while the new prerequisite does not;
then release the actual operation and assert its persisted/public result. Do not
seed the completion being tested or increase timeouts to conceal ordering bugs.
Pure barrier tests do not prove Core Data or platform behavior: the affected
bootstrap suites retain those owners. This change does not replace Full,
coverage, pinned-platform or exact-source gates.

## Deterministic text-size preflight

Run `PYTHONDONTWRITEBYTECODE=1 python3 .github/scripts/check-driver-contracts.py`
for simulator-free lease, transport and process-supervision contracts before
allocating simulator resources. The [SHOPPING-235 fault matrix](testing/shopping-235-driver-contracts.md)
records proof ownership and separate native Python-child smoke tests.
This entry point does not replace runtime compatibility or required CI.
