## Why

The user, on the first build of the rewritten app he liked: "this is *dramatically* better UX. UI is a bit clunky and dense. can we run a minimalism design pass with a few fable agents? I love the use of swift UI primitives and, again, UX speed and clarity is great." And a bug: "notes appear to be doubled. I have an item with \"{note} - {note}\" underneath it in the list". (SHOPPING-571)

Three reviewers each proposed a pass without seeing the others'. All three found the same two causes: bands of controls stacked around a short list, and rows that print the same default on every line. This change holds the parts of the synthesis that a person can observe as a change in what the app says. The rest is appearance and needs no requirement.

## What Changes

- **BREAKING** A row no longer prints `Any store`. A row ends with a store summary only when its item names stores. VoiceOver still reads `Any store`.
- A note that an item and its listing both hold is shown once. An import writes the same text to both, which is the doubled note the user saw.
- **BREAKING** A catalog row shows the catalog item: name, item note, a store summary when restricted, and whether it is on the list. It no longer shows a listing's quantity, note, person or whose cart it is in.
- The store selection and the category filter move from a row of chips into one menu in the navigation bar of the list and In my cart. The menu's button names what is selected. No requirement changes for this: the specs already ask only that both are shown and can be set.

- **BREAKING** The padlock on a row whose item may be bought only at the selected store goes. The user, shown the pass in progress: "also we don't need a lock icon with what we're showing for the store list now".

Apart from the padlock and the doubled note, none of this is the user's decision in his words; he asked for the pass. The choices are the reviewers' and the implementing worker's, and each can be reversed.

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `store-views`: the store summary is shown for restricted items only; the padlock requirement is removed.
- `grocery-list`: row content without `Any store`; a shared note is shown once; the accessibility-size scenario uses a restricted item.
- `catalog`: what a catalog row shows.

## Impact

- `App/Shared` (`ItemRow`, `ItemRules`), `App/Groceries`, `App/Cart`, `App/Catalog`, `App/RootView.swift`, the UI tests.
- `Packages/ShoppingKit`: `Row.storeRestricted` and `Row.notes` are added, `Row.padlock` is removed; catalog rows carry no listing details.
- The Watch app is not built yet and the shortcuts show no rows; neither is affected. The `watch` spec still asks for a padlock on a Watch row, which shows no store names; that is left for the Watch milestone.
- Adds nothing the escalation rule names.

## Out of scope

- Any change to the add field's focus, Return or keyboard path, and any new feature.
- Settings and its lists.
- Search as a toolbar button on the list and In my cart. Two reviewers proposed it; the system's close button for it does nothing inside a tab view on the iOS 27.2 simulator, so search keeps its place.
- Whether a cart row needs a store summary at all, and the list glyph the Groceries tab shares with the switch above it: one reviewer each, left for the user.
