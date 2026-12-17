## Why

Purchase-rule summaries wrote `Any Store` while the store picker, AGENTS.md and most specs write `Any store`, so the same term read two ways in the app (SHOPPING-477).

## What Changes

- Summaries on list rows, catalog suggestions, Siri subtitles and accessibility values read `Any store`, from one shared label that the picker also uses.

No Core Data model, migration or CloudKit schema change. The Watch has no copy of the label.

## Capabilities

### Modified Capabilities

- `store-eligibility`: summary text and truncation read `Any store`.
- `siri-actions`: the purchase-rules subtitle reads `Any store`.
- `grocery-list`: the row accessibility example reads `Any store`.
