## Why

The user: "one thing that was helpful in the previous app version was having a count of exclusive/available items at each store. helped me to see at a glance whether I needed to go to a certain store. can you send a couple of agents to redesign that given the outcome I'm looking for (a way to know whether I need to go to a store)?" (SHOPPING-572)

The rewritten app lists the stores in the filter menu of the list and In my cart and says nothing about them. To learn whether a store needs a visit he has to select each one or read every row's store summary.

## What Changes

- Each store in the filter menu shows, under its name, how many items still to buy may be bought only there, and how many there or at another named store: `3 only here`, `1 here or elsewhere`. A store with neither is a bare name.
- An item still to buy is on the list and in nobody's cart. `Any store` items count at no store.
- The figures describe the stores, not the view: the selected store, search and the category filter do not change them, and the stores keep their Settings order.

The user asked for the outcome and chose none of this. Two designers proposed designs independently and one worker combined them; every choice is theirs and changeable.

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `store-views`: adds the requirements `Store needs in the store picker` and `Store needs count what is still to buy`.

## Impact

- `Packages/ShoppingKit`: `Home.storeNeeds()` and `StoreNeed` in `ShoppingCore`; `HomeState.storeNeeds`, rebuilt when the Home changes and not when search or the add field's text does.
- `App/Groceries/FilterMenu.swift`, the UI tests.
- Adds nothing the escalation rule names: no store, file, record type, dependency or job.

## Out of scope

- Any signal outside the menu: a badge on the menu's button or the tab, a summary row, reordering or hiding stores.
- The old app's second figure, which counted `Any store` items at every store.
- The Watch app.
