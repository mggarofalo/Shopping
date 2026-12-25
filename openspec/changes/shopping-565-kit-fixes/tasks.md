## 1. Tests that fail first

- [x] 1.1 Turn the review's probes into tests named for their scenarios

## 2. Fixes

- [x] 2.1 Restore notices and undo tell a replaced listing from the same listing; purchase stamps raise no notice
- [x] 2.2 Undo leaves no cart entry without its item
- [x] 2.3 One atomic file holds the Home and the undo list; a failed save is undone on disk and in memory
- [x] 2.4 The `Unknown store` id cannot be a store's record name; record names normalize Unicode and long names stay distinct
- [x] 2.5 Removing or deleting an item empties every cart, including `Buy anyway` entries
- [x] 2.6 `Buy anyway` records the current listing
- [x] 2.7 Records decode with defaults for fields a file does not have
- [x] 2.8 A checkout count without stale entries; a deleted store clears the filter; one-time items expire on demand
- [x] 2.9 A keystroke in the add field, a search or a filter change rebuilds only what it affects

## 3. Docs

- [x] 3.1 `docs/design.md` and `docs/decisions.md` describe the single file
