## MODIFIED Requirements

### Requirement: Remove a row and undo
`Remove` (`shopping.checklist.remove.<need id>`) SHALL remove the grocery without confirmation, play a warning haptic and show `Item removed` with `Undo` (`shopping.grocery.undoRemove`) for 10 seconds. Each removal SHALL keep its own `Undo`. A failed removal SHALL raise `Couldn’t remove item`. `Undo` SHALL restore the grocery only if it was not changed or replaced since, then report the result ("Undo reports its result").

#### Scenario: Swipe remove and undo
- **WHEN** the user swipes `Remove` on `Eggs` and taps `Undo` within 10 seconds
- **THEN** `Eggs` returns to the list unchanged and the toast reads `Restored 1 item`

#### Scenario: Home switch
- **WHEN** the user removes an item and switches home
- **THEN** the toast and its `Undo` are discarded, and the removal can still be restored from that home's cleared history

#### Scenario: Undo fails
- **WHEN** the user taps `Undo` and the restore throws
- **THEN** the alert `Couldn’t undo remove` appears and the toast with `Undo` stays

#### Scenario: Undo after a re-add
- **WHEN** the user removes `Milk`, adds `Milk` again and taps `Undo`
- **THEN** the `Item removed` toast closes, nothing is restored and the toast reads `Nothing restored. These groceries were already restored or have newer changes.`

## ADDED Requirements

### Requirement: Undo reports its result
After `Undo` restores, the app SHALL show `Restored 1 item`, or when nothing was restored `Nothing restored. These groceries were already restored or have newer changes.`, the same notice as Recently cleared.

#### Scenario: Nothing to restore
- **WHEN** the removed grocery was already restored from Recently cleared and the user taps `Undo`
- **THEN** the toast reads `Nothing restored. These groceries were already restored or have newer changes.`

### Requirement: Undo while the list is unresolved
When the selected home's list cannot be resolved, `Undo` SHALL restore nothing, keep the `Item removed` toast and show `The list isn’t ready yet. Try Undo again in a moment.`

#### Scenario: List not resolved
- **WHEN** the user taps `Undo` while the selected home's list is not resolved
- **THEN** nothing is restored, the `Item removed` toast stays and the app says `The list isn’t ready yet. Try Undo again in a moment.`
