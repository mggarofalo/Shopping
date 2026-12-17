## Why

After `Couldn’t Load Suggestions` was dismissed, the category fill sheet fell through to `No Saved Items to Add`, claiming the category had nothing to add when it had failed to read it, and offered no way to try again (SHOPPING-482).

## What Changes

- After a load failure the sheet shows `Couldn’t Load Suggestions` with `The current category and saved items could not be read.` and `Try Again` (`shopping.category.fill.retry`), which reloads. The alert is unchanged. `Add` stays disabled while the read has failed.
- `No Saved Items to Add` is shown only after a successful read with no candidates.

## Capabilities

### Modified Capabilities

- `category-intelligence`: a failed category fill read keeps a retry state instead of the empty state.

## Impact

`Shopping/Views/CategoryFillSuggestionsView.swift` (`CategoryFillContent`), `ShoppingTests/CategoryIntelligenceTests.swift`. No model or sync change.
