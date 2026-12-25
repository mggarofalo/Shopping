## 1. Tests that fail first

- [ ] 1.1 Turn the review's probes into tests named for their scenarios

## 2. Fixes

- [ ] 2.1 Restore notices and undo tell a replaced listing from the same listing; purchase stamps raise no notice
- [ ] 2.2 Undo leaves no cart entry without its item
- [ ] 2.3 One atomic file holds the Home and the undo list; a failed save is undone on disk and in memory
- [ ] 2.4 The `Unknown store` id cannot be a store's record name; record names normalize Unicode and long names stay distinct
- [ ] 2.5 Removing or deleting an item empties every cart, including `Buy anyway` entries
- [ ] 2.6 `Buy anyway` records the current listing
- [ ] 2.7 Records decode with defaults for fields a file does not have
- [ ] 2.8 A checkout count without stale entries; a deleted store clears the filter; one-time items expire on demand
- [ ] 2.9 A keystroke in the add field, a search or a filter change rebuilds only what it affects

## 3. Docs

- [ ] 3.1 `docs/design.md` and `docs/decisions.md` describe the single file
