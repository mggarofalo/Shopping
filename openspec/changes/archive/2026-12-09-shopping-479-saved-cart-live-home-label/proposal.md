## Why

A saved cart's home label checked deletion records before the live home (SHOPPING-479). A home whose deletion was recorded but not finished was labelled with the recorded name, or `Saved Home` when two records matched, even while the home still existed with its current name.

## What Changes

- A saved cart is named by its home's current name when exactly one valid home root and list match it. Only when no valid live home matches are deletion records used: the recorded name for exactly one record, `Saved Home` otherwise.

Out of scope: same-name labels and generated tags (unchanged). No Core Data model version, migration or CloudKit schema change. The Watch does not show saved carts.

## Capabilities

### Modified Capabilities

- `saved-carts`: the live home wins over deletion records.

## Impact

`PersonalCartService+SavedHomeDisplay.swift`, `PersonalCartServiceTests.swift`.
