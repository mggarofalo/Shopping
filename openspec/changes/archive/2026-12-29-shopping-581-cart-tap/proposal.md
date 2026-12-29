## Why

After using the first build with sharing on his phone, the owner said: "small issue: on the phone cart, tapping an item shows quantity (why?) and the row contents reflow to exceed the bounds of the container." Offered three ways out, he chose the one worded "Tap takes the item back out of the cart. It matches the Watch, where one tap in the cart uncarts, and mirrors the list, where one tap carts. Quantity stays editable from the item's editor. The swipe 'Back to list' action becomes redundant and goes." In the same reply he said: "clean up the duplicated text and UX of invitation cancellation btw please".

## What Changes

- **A tap on a row of In my cart takes the item back out of the cart.** The quantity stepper the tap used to show is gone, and so are the row's two `Back to list` swipes. This is the option he chose.
- **Cancelling an invitation is one action.** The owner swipes the invited person's row and the invitation is cancelled, with no confirmation. The dialog it used to show had the same sentence as its title and its only button.
- **Removing a member and leaving still ask first,** with one destructive button and no title that repeats it.

The second and third are the orchestrator's reading of "clean up the duplicated text and UX", and changeable: that a cancelled invitation needs no confirmation because nobody has accepted it, and that the other two confirmations lose their titles.

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `cart-and-checkout`: `Take an item out of my cart` says it is one tap on the row.
- `home-sharing`: `Cancel an invitation` says it is one action without a confirmation.

## Impact

- `App/Cart/CartRow.swift` and `App/Cart/CartAction.swift`; `App/Settings/SharingSection.swift`; the UI tests that tap a cart row or cancel an invitation.
- The escalation rule: nothing is added.

## Out of scope

- Changing the quantity of an item while it is in my cart. The item's editor opens from the list, and a carted item is not on my list, so after this change the quantity is set before carting or after taking the item back out.
- The Already purchased notice, and the Watch.
