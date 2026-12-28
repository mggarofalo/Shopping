## Why

SHOPPING-578 built the owner's rule for what a joiner brings, "merge (deduplicate names and merge store arrays, drop their category)", with the last part read as "the joiner's categories are not added", so an item only the joiner had arrived uncategorized. Asked whether that reading was right, he said: "no, I meant when merging items use the target category and ignore the source category. new categories can be added (but with a warning)."

## What Changes

- **An item only the joiner had keeps its category.** It used to arrive uncategorized.
- **The joiner's categories come along.** One with the same name as a category of the Home is that category, as with stores. One the Home lacks is added, after the Home's own.
- **An item both sides have keeps the Home's category,** as before, including when the Home's copy has none.
- **The joiner is told what was added,** once, in one row at the top of the list that stays until dismissed: `Added categories: Bakery, Pets`. Nothing is shown when no category was added, and nothing is asked before joining.

The first three are the user's rule. The fourth is the orchestrator's reading of "with a warning", and changeable: where the notice is, its words, and that it is shown after the join and only to the joiner. The worker's choices, changeable: a joining phone sends nothing until it has fetched the Home once, so that it can tell which of its categories are new; and the Home's category also stays on an item that two phones of one Home each created offline.

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `home-sharing`: `Joining keeps what the phone held` keeps the category of an item only the joiner had; a new requirement adds the joiner's categories and says so to the joiner.

## Impact

- `Packages/ShoppingKit`: `Home.leavingCategoriesBehind` is removed; `Home.arrived` places the joiner's new categories and names them; `JSONValue.merged` keeps the server's category on a record both sides made; `SyncState` gains one optional flag, set from joining until the first complete fetch; `Notice` can carry the names of added categories.
- `App/Groceries/HomeNotices.swift` shows the new notice; `App/Cart/RestoreNotice.swift` takes its overwrite as a value.
- The escalation rule: no store, file, log, record type, package, background job or CI job is added. The flag and the notice are fields of the file the phone already keeps.

## Out of scope

- A confirmation before joining, and any notice on the other members' phones or on the Watch.
- Matching a category, store or item that was renamed on either side before the join.
- Where a joiner's new stores and people sit in their order.
