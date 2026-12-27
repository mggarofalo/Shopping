## Why

The user asked for the Watch app next: "looks good to me. watch app? home sharing" (SHOPPING-576). The `watch` spec was written before he used the rewritten iPhone app. Since then he has said of the iPhone rows "also we don't need a lock icon with what we're showing for the store list now", and of Undo "undo doesn't need to be visible without an option (and should be an icon if visible, not text)". This change builds the Watch screens on the device's own Home file and brings the spec in line with those.

## What Changes

- A watchOS app target, `MilkAndBananasWatch`, with its own scheme, `Watch`. It is not yet embedded in the iPhone app and does not sync; it reads and writes a Home file on the Watch, which today only a Debug fixture provides.
- The list for a store chosen on the Watch, one tap on a row to cart it, my cart with one tap to take an item out, `Check out`, the Already purchased notice, and the state with no Home.
- **BREAKING** (spec only; nothing was built) A Watch row has no padlock. The orchestrator extended the user's words about the iPhone rows to the Watch; the user has not said it of the Watch.
- **BREAKING** (spec only) A Watch row shows all of an item's details under its name, so there is no item screen to open. The worker's choice.
- **BREAKING** (spec only) The Watch offers Undo as the iPhone does: one icon in my cart, right after a checkout. The orchestrator's choice.

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `watch`: rows without a padlock or an item screen; carting and uncarting are one tap; Undo only right after a checkout; the cart's `Check out` hidden at 0.

## Impact

- `Watch/` (new sources), `Shopping.xcodeproj` (a target and a scheme), `.github/workflows/ci.yml` (two build steps in the existing job), `AGENTS.md`, `docs/design.md`, `docs/decisions.md`.
- The Watch target also compiles five files of `App/`: `FixtureLaunch`, `Shared/PreviewHome`, `Shared/RefusalAlert`, `Shared/SaveErrorAlert` and `Cart/CartPreview`.
- `Packages/ShoppingKit` is unchanged. The `Shopping` scheme and `scripts/archive.sh` are unchanged, so the iPhone's TestFlight build is as before.
- Adds nothing the escalation rule names.

## Out of scope

- Sync, the Home arriving from the iPhone, refresh on wrist raise and offline queues: SHOPPING-575 and the sync wiring after it. Those requirements stay in the spec, not yet met.
- Embedding the Watch app in the iPhone app and signing it for TestFlight.
- A complication or a Smart Stack widget.
