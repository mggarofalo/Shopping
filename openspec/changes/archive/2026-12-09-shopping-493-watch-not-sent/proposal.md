## Why

After SHOPPING-365, My purchases on iPhone says a checkout will never be sent when its Home was deleted, the shopper left, or access was lost. The Watch's `Recently cleared` still labelled the same checkouts `Sync pending`, promising a sync that will never happen (SHOPPING-493).

## What Changes

- `Recently cleared` shows the real reason for a checkout, or its undo, that will never be sent, in Watch-sized copy: ` · Not sent: ` followed by `Home deleted`, `saved without access`, `you left this Home` or `access lost`, with `Undo not sent` when only a later undo is unsent. The suffix also follows `Purchase restored`.
- ` · Sync pending` stays for checkouts still waiting to publish.

No Core Data model, migration or CloudKit schema change. iPhone and Siri are unchanged.

## Capabilities

### Modified Capabilities

- `watch-cart`: `Recently cleared` says when a checkout will not be sent.
