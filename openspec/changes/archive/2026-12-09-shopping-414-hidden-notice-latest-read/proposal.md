## Why

After a save, Groceries requests a new list read and then, in the same step, decides whether `Current filters hide this item` from the rows of the previous read (SHOPPING-414). With a store or filter active the notice can be wrong either way when the merge lands before the new read publishes.

## What Changes

- Save feedback waits for the list read requested after the saved grocery became visible, and decides "hidden" from that read's rows. A read that fails, or a home or list change, drops the feedback.

## Capabilities

### Modified Capabilities

- `grocery-list`: feedback after a save is decided from the read that includes the save.

## Impact

`Shopping/Views/GroceriesView.swift`, new `Shopping/Views/AwaitingRead.swift`, `ShoppingTests/AppPresentationTests.swift`.
