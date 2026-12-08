## Why

One cart entry that can't be bought blocked the whole checkout (SHOPPING-362). An entry whose request was removed, or whose purchase rules are unresolved, made `Check out (N)` fail for every entry, a saved cart for a deleted home could never be checked out, and nothing said which entry was the problem.

The user chose "Skip and report" (decisions, 2026-12-07): check out the entries that can be bought, leave the unavailable one in the cart, and say it was skipped.

## What Changes

- Preparing a checkout skips an entry that has unresolved purchase rules, is ineligible at the selected store, or has neither a live request nor a purchase notice. The skipped entry is not captured and stays in the cart untouched (ADR 0002's causal rules are unchanged: only captured entries can be accepted).
- The `Check out` sheet names the skipped entries: `Not included: <titles>. They can't be bought now and stay in your cart.`
- Preparation still fails as a whole when every chosen entry is skipped (with the first entry's existing message), when an entry changed since My cart last refreshed, and for the scope errors.

Out of scope: hiding `Check out` for a saved cart of a deleted home (with every entry skipped it now fails with `This item is no longer available. Your saved cart is retained.`), and changes to confirm-time skipping.

No Core Data model version, migration or CloudKit schema change; the capture gains an optional list of skipped titles that older builds ignore. The Watch already captures only checkout-ready rows and is unchanged; Siri is unaffected.

## Capabilities

### Modified Capabilities

- `personal-checkout`: preparation skips entries that can't be bought instead of failing, and the Check out sheet names them.
