## Why

An editor's `Add store` sheet plays a success haptic when it creates a store, but its `Add category` sheet plays none, so the two sheets that do the same job feel different (SHOPPING-513). The user chose to add the haptic (Phase 49 decision D5).

## What Changes

- The editor's `Add category` sheet plays a success haptic when it creates a category, at the same point as `Add store`: after the write, only while the screen that opened it is still current.

Out of scope: haptics anywhere else; the Settings Categories screen already plays a success haptic on save.

## Capabilities

### New Capabilities

### Modified Capabilities
- `metadata-management`: the `Add category` sheet plays a success haptic when it creates a category.

## Impact

`Shopping/Views/CategoryCreationView.swift`. No Core Data model version, migration or CloudKit schema change. iPhone only; the Watch app and Siri actions are unaffected.
