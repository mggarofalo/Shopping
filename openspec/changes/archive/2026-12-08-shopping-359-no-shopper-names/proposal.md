## Why

Purchase notices and cart presence carried a shopper name that is never recorded, so the name branches never ran. The visible results were wrong or clumsy: the Watch said `Already purchased by another shopper.` even for the shopper's own purchase from their other device, and two other shoppers read `In cart: Another shopper, Another shopper` (SHOPPING-359).

The user chose "No names" (decisions, 2026-12-07): notices and In cart presence say "another shopper"; nothing new is shared with the household; the unused name code is removed.

## What Changes

- Remove the never-set `purchaserName` from purchase notices and `name` from presence snapshots, and the copy branches that used them (iPhone `Check out` sheet and `Cart item` sheet, Watch row and card).
- Groceries rows read `In cart: Another shopper` for one other shopper and `In cart: N other shoppers` for more.
- The Watch purchase notice reads `Already purchased.`, which is also true for the shopper's own purchase on another device. Watch presence lines read `Another shopper: N in cart` or `Another shopper has this in their cart`.

Out of scope: recording display names; ADR 0002's optional name snapshot stays unused.

No Core Data model version, migration or CloudKit schema change. The removed field was never encoded (always nil), so stored records and older builds are unaffected. Affects the iPhone and the Watch; Siri is unaffected.

## Capabilities

### Modified Capabilities

- `cart-presence`: several other shoppers are counted instead of repeated.
- `grocery-list`: row content refers to the new presence copy.
- `watch-cart`: neutral `Already purchased.` notice.
