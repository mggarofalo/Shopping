## Why

The user, on the build that shows `1 only here` and `1 here or elsewhere` under each store in the filter menu: "I don't like how many words you've added. can we do this with icons? I didn't love the locked/unlocked padlock for this, but icons > words." (SHOPPING-573)

## What Changes

- The two figures under a store's name lose their words. Each is a mark and its number on one line: a filled circle for items that may be bought only there (`● 3`), a hollow circle for items that may be bought there or at another named store (`○ 1`). A figure of zero is left out; a store with neither is still a bare name.
- VoiceOver keeps the words: `Costco, 3 only here, 1 here or elsewhere`.
- What is counted does not change.

The user asked for icons in place of words and ruled the padlock out as a first choice. The circle pair and the one-line form are the orchestrator's and the worker's choices, and changeable. The marks are characters, not SF Symbols: the system's menu drops a symbol placed in a row's subtitle, and its one symbol slot per row is not drawn at the accessibility text sizes.

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `store-views`: the requirements `Store needs in the store picker` and `Store needs count what is still to buy` describe the figures as marks with numbers; adds `Store needs in words for VoiceOver`.

## Impact

- `App/Groceries/FilterMenu.swift`, one UI test.
- Adds nothing the escalation rule names.

## Out of scope

- What is counted, where the figures show, the order of the stores.
- Colour, a legend, or any signal outside the menu.
