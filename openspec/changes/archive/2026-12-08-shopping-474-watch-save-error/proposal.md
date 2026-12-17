## Why

When a Watch cart save failed and the read afterwards showed it was not written, but later queued edits to the same item had been dropped, the Watch showed only `Later changes to this item were not applied…`. The save's own error was lost, so the shopper never learned why the save failed (SHOPPING-474).

## What Changes

- A failed, unwritten save with dropped later edits shows the save's error followed by the dropped-edits sentence, under `Couldn’t update Shopping`, as the unconfirmed case already joins both sentences.
- A save that did commit still shows only the dropped-edits notice.

No Core Data model, migration or CloudKit schema change. iPhone and Siri are unchanged.

## Capabilities

### Modified Capabilities

- `watch-cart`: a failed save with dropped edits reports both the error and the dropped edits.
