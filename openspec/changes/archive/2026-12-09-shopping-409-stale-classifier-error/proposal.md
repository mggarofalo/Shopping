## Why

The category picker ignored a late suggestion for an outdated request, but not a late failure: the classifier's error path set `Recommendation unavailable` / `Choose a category manually or try again.` without checking that the request was still current. After a name edit or another category choice, a stale failure from the earlier request could replace the newer state (SHOPPING-409).

## What Changes

- A late failure for an outdated request is ignored, like a late result. The staleness check is one function used by both paths.

## Capabilities

### Modified Capabilities

- `category-intelligence`: stale failures are discarded as stale results are.

## Impact

`Shopping/Intelligence/IntelligentCategoryPicker.swift`, `ShoppingTests/CategoryIntelligenceTests.swift`. No model or sync change.
