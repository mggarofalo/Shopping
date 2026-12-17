## Why

People listed its rows by household alone, so rows could stay visible while the home was unreadable and Add and Select were disabled; its swipe actions were never disabled, and several People actions, Store restore and two Category actions skipped the availability check, so a stale row failed with a raw error alert. The People batch-delete dialog was attached to the screen instead of the Delete button (SHOPPING-404).

## What Changes

- People lists its rows by the same readable-list check as Stores and Categories.
- Every row action on all three screens, from swipe, context menu or VoiceOver, does nothing while the home is unreadable or the record has left the list; People swipe actions are disabled then, as on Stores.
- The People batch-delete dialog is attached to the Delete button.

No Core Data model, migration or CloudKit schema change. Watch and Siri are unchanged.

## Capabilities

### Modified Capabilities

- `metadata-management`: one availability rule for every management action and People rows.
