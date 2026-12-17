## Why

Purchase-rule summaries sorted store names with a plain string comparison, so `aldi` sorted after `Costco` and `Store 10` before `Store 9` (SHOPPING-478).

## What Changes

- Row summaries, the editor and catalog suggestion summaries, and Siri subtitles sort store names as Finder does: ignoring case, with numbers in numeric order; names that differ only by case keep a fixed code-point order. One shared sort serves every summary.

No Core Data model, migration or CloudKit schema change. The Watch shows no store summaries.

## Capabilities

### Modified Capabilities

- `store-eligibility`: summary names sort ignoring case.
- `siri-actions`: subtitle names sort ignoring case.
