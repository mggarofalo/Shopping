## 1. Confirm a lone partial match

- [x] 1.1 `CatalogAddDialogue.partialMatch`: the one candidate when it matches the spoken name only in part, nil for exact, several or saved-item matches. Tests: `ice` with only `Rice` is partial; `milk` with `Milk` and `Oat milk` is exact; a saved catalog item is never partial
- [x] 1.2 Both add actions ask `Did you mean <name>?` before adding a partial match; declining adds nothing (the capture is taken before the question, so a change during it still fails with the scope-changed message)
