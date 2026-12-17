## Why

A checkout or undo saved while the shopper had no membership grant for the home (access was already lost or left, or this device had not yet recorded the rejoin) can never be published: a later grant never authorizes it and blocks never clear. My purchases still showed `Saved purchase awaiting home processing` for it, because the not-sent rule only looked for a loss recorded after the work was saved (SHOPPING-494, found during SHOPPING-365).

## What Changes

- An effect whose captured authority names blocks but no grant is reported as not sent, with a new reason: saved without access.
- My purchases shows `Not sent: this purchase was saved while you had no access to this Home. Your purchase is kept on this device.` (and the `Undo not sent: this undo …` form for an undo of a published checkout).
- The stale `Rejoin` scenario in personal-checkout now names the not-sent copy that SHOPPING-365 introduced.

Out of scope: an effect whose named grant has not yet arrived from the shopper's other device. That grant does arrive, so the effect stays pending or held.

No model, migration or CloudKit schema change. The Watch and Siri are unaffected.

## Capabilities

### Modified Capabilities

- `purchase-history`: work saved without access is reported as not sent, with its own copy.
- `personal-checkout`: the Rejoin scenario shows the not-sent copy.
