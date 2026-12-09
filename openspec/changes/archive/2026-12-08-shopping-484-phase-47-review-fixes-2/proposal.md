## Why

Review A of `milestone/phase-47` found that My purchases tells a shopper the owner removed `Not sent: you left this Home after this purchase.`, and says the purchase was not sent when the purchase was published and only a later undo of it will not be (SHOPPING-365 follow-up, SHOPPING-484). The spec scenario "Left after the purchase" has the same mismatch: its WHEN is a revocation. Review A also found that My cart lists the whole cart (SHOPPING-366) but still prepares checkout for the store selected in Groceries (SHOPPING-362's skip path): with Costco selected, a Publix-only `Milk` is counted in `Check out (N)`, then skipped as if it "can't be bought now", or, alone, fails every time with `This cart entry changed.` The user chose "Check out everything": if it's in your cart, you picked it up; the store filter only decides what Groceries shows. Separately, the SHOPPING-376 fix (results follow the sheet's own search) lives in private view code, so no test fails if it is reverted.

## What Changes

- A not-sent reason now carries the kind of loss: a leave says `you left this Home`, a removal (or a loss whose kind is not recorded here) says `you lost access to this Home`.
- When the checkout was published and only an undo of it will not be, the copy reads `Undo not sent: … after this undo. Your undo is kept on this device.`
- My cart's `Check out (N)` and the Cart item sheet's `Buy anyway` prepare without a store: every listed entry is captured, whatever store Groceries shows. The `Check out` sheet's first line drops the store (`2 items`); a change of the Groceries store no longer drops a capture.
- Preparation gives each skip its own reason: `purchaseRulesNeedReview` (catalog identity or rule stores can't be resolved) and `unavailable` (neither a live request nor a notice), each with its own `Not included` line and all-skipped alert. A preparation for a store (the Watch, unchanged) skips an entry that store can't sell as `notSoldAtStore`, not `staleEntry`.
- The Add to Groceries result rule moves into `GroceryCatalogAddView.resultIDs(for:among:)`, tested with "opened with `mil`, search `eggs`". No behaviour change.

No Core Data model version, migration or CloudKit schema change. iPhone app only; the Watch does not show not-sent copy.

## Capabilities

### Modified Capabilities

- `purchase-history`: not-sent copy distinguishes leaving from losing access, and an unsent undo from an unsent purchase.
- `personal-checkout`: My cart checks out every listed entry without a store; skipped entries carry their own reason.

## Impact

`Shopping/Persistence/HomeEffectAuthority.swift`, `HomeEffectLedger.swift`, `PersonalCartModels.swift`, `PersonalCartService.swift`, `Shopping/Views/PersonalPurchaseHistoryView.swift`, `Shopping/Views/GroceryCatalogAddView.swift`, `PersonalCheckoutService.swift`, `Shopping/App/PersonalCartPresentation.swift`, `Shopping/Views/PersonalCartView.swift`, `PersonalCartItemView.swift`, `PersonalCheckoutView.swift`, and their tests. A saved checkout token gains an optional `skipped` list in place of `skippedTitles`; older saved tokens decode with none.
