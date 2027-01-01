## Why

The rewrite has a package and no app. SHOPPING-556 adds the iPhone app target that the four feature areas (grocery list, catalog, cart and checkout, settings and import) are then built into in parallel. Two things about that shell are visible to a shopper and no spec covers them: where each screen is found, and what the app shows when the Home on the device cannot be read.

## What Changes

- The app opens on `Groceries` and has three tabs: `Groceries`, `Catalog` and `Settings`. `In my cart` is reached from the `Groceries` tab.
- A Home that is on the device and cannot be read is reported on a plain screen. The app never shows an empty Home in its place and leaves the file as it is.

## Capabilities

### New Capabilities

- `app-navigation`: the tabs, where `In my cart` is found, and what is shown when the Home cannot be read.

### Modified Capabilities

None.

## Impact

- New: `Shopping.xcodeproj`, `App/`, `UITests/`, `.github/workflows/ci.yml` (which takes over the OpenSpec check from `openspec.yml`), and the build and test commands in `AGENTS.md`.
- iPhone app only. The Watch app and the shortcuts are not affected; neither has a target yet.
- Out of scope: every feature screen beyond the read-only grocery list (adding, editing, carting, checkout, the catalog, Settings, import), signing, archiving and TestFlight.
- Escalation rule: this change adds one CI workflow. `docs/design.md` §10, which the user approved on 2026-12-25 ("Approve, start the spike"), says: "CI: one workflow on the self-hosted runner labelled `xcode-27`, under 10 minutes." Nothing else the rule names is added: no store, file, record type, package, dependency, background job or script.
