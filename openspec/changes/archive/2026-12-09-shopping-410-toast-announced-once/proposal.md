## Why

When a grocery edit moves it to another category, Groceries shows a toast and then posts its own VoiceOver announcement, while the toast system already announces every new toast (app-shell, "Toast accessibility"). VoiceOver reads the message twice; under filters the two messages even differ (SHOPPING-410).

## What Changes

- Groceries no longer posts its own announcement for the category-move toast; the toast system's single announcement is the only one.

## Capabilities

### Modified Capabilities

- `grocery-list`: Groceries feedback toasts are announced once, by the toast system.

## Impact

`Shopping/Views/GroceriesView.swift` only.
