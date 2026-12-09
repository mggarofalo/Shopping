# Shopping

Shopping is a household iOS grocery app for people who buy familiar items at specific stores. It keeps reusable catalog knowledge separate from the groceries currently needed, then shows the same household needs through store-filtered views.

## Planned MVP contract

- One household grocery list is shared by the household. Each shopper's cart is private to that shopper across their devices; others see only that a grocery is in someone's cart. Nothing is copied into a store trip.
- Catalog items remember purchase rules such as `Buy at Costco` or `Any store`. Those rules express where the household chooses to buy an item; they do not assert retailer inventory or rank stores.
- A selected store shows a need only when its purchase rule includes that store or is `Any store`; items with no store restriction default to Any store. `Only buy here` means that store is its sole active store and the item is not `Any store`; other eligible items are `Can buy here`. Rows mark this with a padlock symbol, not a heading or caption; lists always group by category. Filters can narrow this result but cannot broaden it.
- Re-adding a catalog item reuses its saved purchase rules. There is one active remembered need per catalog item during normal use.
- Urgency is a current-need setting (`Normal` or `Urgent`), not catalog knowledge. It cannot override store purchase rules.
- A one-time need is a separate, shareable occurrence. It can be recovered after a clear, but never becomes a catalog item, template, future suggestion, or learned default unless the user explicitly chooses to remember it.
- Clearing carted groceries is scoped, confirmed, and recoverable. It preserves catalog data and must not erase a newer uncart or re-add.

There is no per-store trip, Finish/Reopen flow, event feature, recurring template, pricing engine, or automatic store assignment in the MVP. Pull-to-refresh is a post-MVP exploration tracked in SHOPPING-31.

## Architecture status

The intended MVP baseline is SwiftUI with Core Data and `NSPersistentCloudKitContainer`, using managed private and shared CloudKit stores for household sharing. SwiftData private-device synchronization does not by itself establish this sharing model.

The local architecture decision and persistence foundation are recorded in [ADR 0001](docs/architecture/0001-managed-household-persistence.md). The [domain model](docs/domain-model.md) records household metadata, catalog purchase filters, and current-need lifecycle contracts. The app opens a disk-backed local store with retryable error recovery. The delivered local interface includes Groceries, Catalog and Settings; household-scoped store filters; remembered and one-time grocery editing; carting, inline quantity, scoped clearing and durable recovery; catalog and category management; explicit one-time promotion; and a device-local System, Light or Dark appearance preference. Catalog rows open their staged editor across the full row. Grocery editors distinguish reusable item notes from instructions for the current grocery. The [UI direction](docs/ui-direction.md) records the native layout and accessibility choices. The [persistence guide](docs/persistence.md) describes the versioned model, store configuration and local history handling. [Preview fixtures and local context simulations](docs/previews.md) support interface work without a live cloud account. Simulator and local persistence evidence do not replace live two-phone proof in SHOPPING-30. Sharing is mandatory for release, but it is not yet proven. Enrollment and CloudKit setup (SHOPPING-10) are complete; live two-phone sharing proof remains with SHOPPING-30.

The observed development environment (December 8, 2026) has Xcode 27.2 (27B52) and an iOS 27.2 iPhone 18 Pro simulator. The app targets iOS 17. Local validation uses the fast test plan:

```bash
xcodebuild test -project Shopping.xcodeproj -scheme Shopping -testPlan ShoppingFast -destination 'platform=iOS Simulator,name=iPhone 18 Pro'
```

CI pins `macos-15`, `/Applications/Xcode_16.4.app`, and iOS 18.5 on an iPhone 16 Pro. [Continuous integration](docs/continuous-integration.md) records the test plans, triggers, commands, and timing baseline.

## Project guidance

[PLANE.md](PLANE.md) is the source of truth for current work tracking, readiness, modules, and branching. [AGENTS.md](AGENTS.md) explains repository workflow. [LINEAR.md](LINEAR.md) is retained only for historical provenance.
