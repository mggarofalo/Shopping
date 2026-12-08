## 1. Not-sent copy (SHOPPING-365 follow-up)

- [x] 1.1 `HomeEffectAccess.lossAfter` returns the kind of the later loss; `HomeEffectNotSentReason` gains `lostAccess`; `PersonalPublicationState.notSent` records whether only an undo is unsent
- [x] 1.2 My purchases copy for left, lost access and an unsent undo; tests for removal, leave and an undo-only case

## 2. Add to Groceries results (SHOPPING-376 test)

- [x] 2.1 Move the result rule into `GroceryCatalogAddView.resultIDs(for:among:)` and test "opened with `mil`, search `eggs`"

## 3. My cart checkout scope (review A should-fix, user: "Check out everything")

- [x] 3.1 `PersonalCartPresentation.prepareCheckout(tokens:isActive:)` prepares without a store; My cart and Buy anyway use it; the `Check out` sheet no longer names a store
- [x] 3.2 `PersonalCheckoutSkip` reasons (`unavailable`, `purchaseRulesNeedReview`, `notSoldAtStore`) with their own sheet lines and alerts; tests for a store-limited entry alone and mixed, an unresolved entry alone and mixed, and the sheet lines

## 4. Checks

- [x] 4.1 Targeted tests, full `ShoppingFast`, `openspec validate --all --strict`
