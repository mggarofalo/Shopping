## Why

My purchases showed `Saved purchase awaiting home processing` for every unpublished checkout, including ones that will never be sent: the home was deleted, or the shopper left the home after the checkout was saved. An undo that restored nothing also waited for publication permission, so it never completed for those homes (SHOPPING-365).

The user chose "Say it won't be sent" (decisions, 2026-12-07): keep the entry, labelled with the real reason; the exact copy was left to the worker.

## What Changes

- The purchase history's publication state gains a third case, not sent, with its reason: the home was deleted on this account, or a home leave was recorded after the checkout or undo was saved (an earlier membership, which a rejoin never authorizes).
- My purchases shows `Not sent: this Home was deleted. Your purchase is kept on this device.` or `Not sent: you left this Home after this purchase. Your purchase is kept on this device.` instead of `Saved purchase awaiting home processing` for those checkouts. Pending and recoverable held work keeps the existing copy.
- An undo that restored nothing is marked complete at once, without waiting for publication permission, since it writes nothing to the home.

Out of scope: the Watch's `Recently cleared` summary (it still shows ` · Sync pending`), and effects from the shopper's other device whose missing membership grant has not yet arrived (still shown as awaiting processing).

No Core Data model version, migration or CloudKit schema change. The Watch reads the same history and is otherwise unchanged; Siri is unaffected.

## Capabilities

### Modified Capabilities

- `purchase-history`: unpublished work that will never be sent says so and why.
- `personal-checkout`: an empty undo completes without waiting for publication permission.
