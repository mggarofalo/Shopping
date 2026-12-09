## Why

Close-spelling (Jaro–Winkler) item matching from SHOPPING-53 survived only in the grocery editor. `Add to Groceries` (added by SHOPPING-81, which never said to drop it) and the catalog editor match substrings only, so `bananna` offered `Create` instead of finding `Banana`, and near-duplicate catalog items could be saved unwarned (SHOPPING-377). The user decided (2026-12-07, asked "bring back close-spelling suggestions in Add to Groceries and the Catalog editor?"): **"Suggest close matches"** — when a new name is close to an existing item, offer the existing one before creating a duplicate.

## What Changes

- `Add to Groceries` also lists up to 5 eligible items whose names are close spellings of the search, using the existing `CatalogSuggestionMatcher` rule (at least 3 characters, similarity at least 0.85). `Create` stays offered.
- The catalog editor's `Existing items` also lists up to 5 active close-spelling matches. They are suggestions only: Save is not blocked, and the exact-name rule is unchanged.

Out of scope: the grocery editor's suggestions, which already use this rule, and the matcher's thresholds.

No Core Data model version, migration or CloudKit schema change. Watch and Siri are unchanged.

## Capabilities

### Modified Capabilities

- `add-to-groceries`: search results include close spellings.
- `catalog-editor`: `Existing items` includes close spellings.
