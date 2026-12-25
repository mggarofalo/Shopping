## 1. Project

- [x] 1.1 `Shopping.xcodeproj` with the `MilkAndBananas` app target and the `UITests` target, folder-synchronized groups, iOS 26, Swift 6, scheme `Shopping`
- [x] 1.2 Fixtures and the `-fixture` launch argument in Debug only; Release builds without them

## 2. App shell

- [x] 2.1 Composition root: the store and the snapshot are built once in `App.init`; an unreadable Home shows the error screen
- [x] 2.2 Tabs `Groceries`, `Catalog`, `Settings`, with `In my cart` under `Groceries`; one folder and one placeholder per feature area
- [x] 2.3 The read-only grocery list from the snapshot
- [x] 2.4 Shared pieces: the item row, the Undo bar and the refusal alert

## 3. Tests, CI and docs

- [x] 3.1 UI tests: rows are visible at launch with a fixture; an unreadable Home shows the error screen
- [x] 3.2 One CI workflow: OpenSpec, package tests, Debug and Release builds, UI tests
- [x] 3.3 Build and test commands in `AGENTS.md`
