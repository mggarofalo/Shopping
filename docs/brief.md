# Product brief

## What it is

One shared grocery list for one household, on iPhone, iPad and Apple Watch. It shows what to buy, filtered by the store you are in, and what is in each shopper's cart. Checking out removes what you bought. It works offline and catches up later.

It is a current-state app. It answers "what is on the list?" and "what is in the cart?", and nothing about the past.

The app's display name is **Milk & Bananas**.

## It does

- **One Home,** joined by a link you can text. The inviter types the person's name and sees whether they joined.
- **A catalog of reusable items,** each with a category and purchase rules: Any store (the default), or a set of stores marked *Only buy here* or *Can buy here*. Purchase rules say where the household chooses to buy an item. They are not retailer inventory.
- **One-time items** that never enter the catalog unless promoted.
- **Quantity, note and an optional person** on a listed item. None of these is remembered when the item is listed again.
- **The list and the cart grouped by category** in Settings order. A store view shows items that are Any store or whose rules include that store; other filters only narrow. A row for an item restricted to stores ends with the store summary; an Any store row shows no store.
- **"In my cart" per shopper** across that shopper's devices, visible to others, with no control to edit someone else's cart.
- **An "Already purchased by…" notice** with Remove or Buy anyway.
- **Checkout as "delete carted items",** with an Undo icon in the cart right after it, and nowhere else.
- **A notice with Restore** when someone else's change replaced yours.
- **A Watch app,** two Home Screen quick actions and two Shortcuts actions (Add item, Search catalog).

## Not doing

- Purchase history or any log of past purchases.
- More than one Home, Home switching, device-only Homes.
- Siri spoken-item parsing, category suggestions, on-device models.
- Protecting one member's cart from another member's device.
- Conflict handling beyond last-writer-wins plus Restore.
- Urgency, and an Undo control for anything but the checkout just made.
- Carting part of a quantity. Carting is the whole listed item.
- Adding items or managing the catalog on the Watch.
- Per-store trip lists, a Finish/Reopen flow, pricing, recurring templates, automatic store assignment.
- Migration layers, legacy modes, schema version chains.
- A third-party crash SDK, Mac, widgets.
- A second window on iPad, or a layout of its own there: the iPad shows the iPhone's screens, laid out by the system for the room it has.

The user's words behind these choices are in [decisions.md](decisions.md).
