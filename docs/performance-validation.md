# Performance validation

SHOPPING-59 covers the Groceries, Catalog, and Settings flows with deterministic loaded-data fixtures and points-of-interest signposts. The representative fixture contains 500 catalog items, 500 active needs, 20 stores, and 100 categories. The stress fixture doubles the catalog and need counts to 1,000 while retaining 20 stores and 100 categories.

Each comparable UI pass first creates a fresh, versioned SQLite store in a disposable launch. The measured launches reopen that seeded store, so fixture generation is excluded from startup observations. Every outer pass uses its own store and resets it before use. Catalog batch additions and edits therefore start from equivalent data in all three passes.

## Remediation

The initial 1,000-need grocery projection took 827–848 ms because it fetched each remembered catalog item separately. The projection now prefetches its graph and resolves all candidate item UUIDs with one bulk fetch. Invalid or unresolved identities continue to fail closed.

## Automated latency evidence

Measurements below are Debug simulator results on Xcode 26.6 (17F113), iOS 26.5, using the 1,000-item stress fixture. The test warms each operation, records monotonic wall time, reports nearest-rank percentiles, and fails if projection worst-case latency reaches 100 ms or batch-preview latency reaches 150 ms.

| Operation | p50 | p95 | Worst |
| --- | ---: | ---: | ---: |
| Catalog, all items | 15.619 ms | 15.998 ms | 16.122 ms |
| Catalog, filtered | 12.454 ms | 13.055 ms | 13.182 ms |
| Groceries, all needs | 33.250 ms | 33.566 ms | 33.572 ms |
| Groceries, filtered | 29.869 ms | 30.377 ms | 31.202 ms |
| Catalog batch preview, 1,000 items | 16.797 ms | 17.595 ms | 17.595 ms |

The post-remediation persistence suite passed 154 tests with no failures. After the native selection update, three clean loaded UI passes completed in 291.413 seconds with no failures. These durations include XCTest queries, taps, typing, waits, app relaunches, and scrolling and are not app-response latency measurements.

## Off-main work a visible result waits on

Saves, adds and history reads run off the main actor, so they never hang the screen; the [UI responsiveness contract](ui-responsiveness.md) gates that. They still decide how long the shopper waits for the result: the added row, the Catalog's list marks, the first rows after launch, the cart. SHOPPING-546 therefore gives this work a budget, replacing the earlier rule that saves had no millisecond threshold.

**Budget: off-main work that one visible result waits on finishes within 300 ms for a home with 800 purchases, in a Debug simulator run, and its time grows no faster than the purchase history.** Purchase history is never trimmed (ADR 0002), so a read that decodes the history more than once per result will miss this as a home ages.

`PerformanceRegressionTests` measures the parts in the `ShoppingPerformance` plan. It builds two participant homes through the real commands, with 400 and 800 purchases, and times each read or command 20 times after a warm-up (10 for the re-add, which changes the list). It fails when the worst time at 800 purchases reaches the part's limit, or when the median at 800 is more than 2.6 times the median at 400.

The limit is the 300 ms budget only where the measured worst leaves room for a loaded machine: the three reads at about 100 ms. There the budget is gated. The cart snapshot and the re-add run at 240 to 265 ms, too close to 300 ms for a wall-clock limit that would not fail on noise, so their limits stay at three times the measured worst. For them, and for Add to Groceries as a whole, the 300 ms is a target that nothing enforces: a linear slowdown to just under the limit passes. Their limits catch a return to quadratic reads; the growth ratio, and the decode and fetch counts in `HistoryScalingWorkTests` (part of `ShoppingFast`), carry the finer protection. The settled outbox replay has no budget, because no visible result waits on it.

Debug simulator, Xcode 27.2, iOS 27.2 iPhone 18 Pro, December 22, 2026; ranges are across three runs of the class.

| Read or command | Median at 400 | Median at 800 | Worst at 800 | Growth | Limit at 800 | 300 ms budget |
| --- | ---: | ---: | ---: | ---: | ---: | --- |
| Shopper's fulfilled needs (`shopperFulfilledNeedIDs`) | 41–44 ms | 83–87 ms | 93 ms | 1.95–2.02 | 300 ms | Gated |
| Grocery projection (`groceryNeedProjection`) | 45–46 ms | 89–90 ms | 95 ms | 1.93–1.98 | 300 ms | Gated |
| Catalog list marks (`catalogListMembership`) | 44–46 ms | 89–90 ms | 101 ms | 1.95–2.00 | 300 ms | Gated |
| Cart snapshot (`cartSnapshot`) | 102–111 ms | 235–247 ms | 263 ms | 2.22–2.30 | 800 ms | Target only |
| Re-add of a bought item (`applyCatalogSuggestion`) | 107–109 ms | 209–225 ms | 243 ms | 1.93–2.11 | 750 ms | Target only |
| Outbox replay with nothing to publish (`resumePending`) | 136–144 ms | 307–310 ms | 330 ms | 2.15–2.26 | 1,000 ms | None |

Every part is inside the 300 ms budget on its own except the settled outbox replay. Add to Groceries is at the budget, not inside it, and has no gate of its own: the re-add and the projection read that follows it sum to about 300 to 315 ms at 800 purchases.

The Add to Groceries tap waits on the re-add command and then on the list's next projection read, so its off-main work is the sum of those two rows. Building the two homes takes about four minutes, and their first outbox replay, which publishes every cart's deferred presence, about four and a half more; neither is part of any measurement.

## Purchase-history remediation (Phase 51)

Before Phase 51 the "which groceries are already bought" rule decoded the whole demand log once per receipt and all private logs once per own checkout. At 800 purchases one read took about 9.8 s and a re-add about 19.6 s on the simulator. The rule now reads each log once per read (SHOPPING-539, SHOPPING-540), each add command shares one read of each rule (SHOPPING-544), the Catalog reads list membership once per store change, not per keystroke (SHOPPING-541), and a settled outbox replay publishes nothing (SHOPPING-542).

## Trace points

The `com.mggarofalo.shopping` points-of-interest log marks Catalog projection, Grocery projection, Catalog grouping, Management batch preview, Persistence command, Core Data save, Catalog add preview, Catalog add apply, and `Add to list` intervals. `Add to list` runs from the tap on a catalog result in Add to Groceries until Groceries publishes rows that hold the added grocery; it ends with `shown`, or with `not added` when the tap failed or opened a grocery already on the list. The cart service's signposts add `Demand ledger read`, one per history read, with its receipt and demand counts. These intervals support Time Profiler, Animation Hitches, and Processor Trace inspection without adding per-row logging.

## Physical-device evidence

Three benchmark passes ran on an iPhone 16 Pro with iOS 27.0 (24A5430a) using the 1,000-item stress fixture. The benchmark operations run off the app's main thread so the measurement loop itself does not stall the UI. All three passes completed without a Hang Detection event.

| Operation | p50 range across runs | Worst across runs |
| --- | ---: | ---: |
| Catalog, all items | 9.023–9.268 ms | 19.078 ms |
| Catalog, filtered | 7.706–7.754 ms | 7.930 ms |
| Groceries, all needs | 20.525–20.795 ms | 21.856 ms |
| Groceries, filtered | 19.029–19.502 ms | 20.043 ms |
| Catalog batch preview, 1,000 items | 11.968–13.477 ms | 22.729 ms |

The signed Shopping 1.2.0 (5) build, including the native selection update, was installed on the device. A fresh 12 MB Time Profiler trace captured the 1,000-item stress workload and its Shopping points-of-interest intervals. Its Potential Hangs table contained no event at or above 250 ms; the longest measured operation across the three clean benchmark passes was 22.729 ms.

An Animation Hitches trace of the loaded catalog flow initially reproduced a 260.14 ms main-thread interval while changing grouping, filtering to a store, selecting all eligible items, and adding them to the list. The trace attributed repeated work to `CatalogView` rebuilding category and store scopes for every item during SwiftUI body evaluation. Catalog groups are now rebuilt once when their inputs change. Three consecutive physical-device traces of the same flow recorded worst intervals of 212.91 ms, 204.99 ms, and 192.25 ms. None reached the 250 ms hang threshold.

Processor Trace was also attempted twice. Even with a four-second capture window, Instruments produced a 1.6 GB incomplete trace that could not be exported. Time Profiler, Animation Hitches, signposts, and the XCTest measurements above remain the reproducible evidence for this issue.
