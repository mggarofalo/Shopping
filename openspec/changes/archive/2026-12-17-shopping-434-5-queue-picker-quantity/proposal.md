## Why

The store picker and the quick quantity sheet were presented by their own controls, outside Groceries' sheet queue. When Groceries then showed another sheet, such as a store share that waited for a read or an editor that Catalog's `View` asked for, SwiftUI replaced the open picker or quantity sheet with it. The user's store choice or quantity edit was lost without notice (SHOPPING-434, reproduced on the iOS 27 simulator). The user chose that both sheets wait their turn like the other Groceries sheets.

## What Changes

- On Groceries, the store picker and the quick quantity sheet join the one-sheet-at-a-time queue. Another sheet waits until they close, and they wait for another sheet the same way.
- The quantity sheet no longer belongs to its row. If the grocery leaves the list while its quantity sheet is open, the sheet stays, says the item changed, and `Done` is disabled.
- In cart keeps presenting its own store picker and quantity sheet; it has no sheet queue.

Out of scope: In cart's own sheets (filters, checkout, store picker, quantity) still present independently of Groceries' queue.

No Core Data model, migration or CloudKit schema change. The Watch app and Siri actions are unchanged.

## Capabilities

### Modified Capabilities

- `grocery-list`: the store picker and quantity sheet are queued with the other Groceries sheets; a quantity sheet outlives its row with `Done` disabled.
