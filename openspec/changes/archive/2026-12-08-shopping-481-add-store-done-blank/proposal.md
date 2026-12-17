## Why

In the editor's `Add store` sheet the keyboard's Done called save without the blank-name check the Save button has, so Done on a blank name showed the raw invalid-name error (SHOPPING-481).

## What Changes

- Done on a blank name does nothing, as in `Add category`; Save and Done share one check.

No Core Data model, migration or CloudKit schema change. Watch and Siri are unchanged.

## Capabilities

### Modified Capabilities

- `metadata-management`: `Add store` Done respects the blank-name check.
