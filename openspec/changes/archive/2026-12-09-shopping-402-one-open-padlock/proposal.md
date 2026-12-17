## Why

`Can buy here` used two padlocks: list rows showed `lock.open.fill`, the store pickers `lock.open`, on iPhone and on the Watch (SHOPPING-402).

## What Changes

- The Groceries store picker and the Watch `Stores` chooser take their symbols from the row types (`GroceryStoreScopeIndicator`, `WatchPurchaseRule`), so `Can buy here` is `lock.open.fill` everywhere and `Only buy here` stays `lock.fill`.

## Capabilities

### Modified Capabilities

- `grocery-list-filters`: store counts use the rows' padlocks.
- `watch-app`: store counts use the rows' padlocks.

## Impact

`Shopping/Views/GroceryStorePicker.swift`, `ShoppingWatch/WatchStoreChooser.swift`. No model or sync change.
