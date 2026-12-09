## Why

My cart filtered entries by the Groceries store, store include and exclude filters, category and Urgent filter, but showed only the search field, so entries vanished with no explanation and no Reset on that screen; checkout could say `All stores` while a category narrowed it (SHOPPING-366).

The user chose "Whole cart" (decisions, 2026-12-07): My cart always shows everything the shopper has carted, whatever the Groceries filters are.

## What Changes

- My cart lists every cart entry; the Groceries store, store filters, category and Urgent filter no longer narrow it. Its own visible search field (`Search groceries`, shared with Groceries) still narrows the rows and `Check out (N)`.
- `In cart (N)` on Groceries counts the whole cart.
- Checkout still captures for the store selected on Groceries and names it on the `Check out` sheet; entries that can't be bought there are skipped and named, as SHOPPING-362 defines.

Out of scope: the legacy `In cart` screen, which keeps inheriting the Groceries filters, and the Watch cart.

No Core Data model version, migration or CloudKit schema change. iPhone only; the Watch and Siri are unaffected.

## Capabilities

### Modified Capabilities

- `personal-cart`: My cart and its count ignore the Groceries filters.
- `personal-checkout`: `Check out (N)` counts entries matching the search only.
