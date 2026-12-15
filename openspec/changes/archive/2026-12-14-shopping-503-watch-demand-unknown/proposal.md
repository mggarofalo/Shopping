## Why

SHOPPING-421 stopped iPhone cart rows saying a request is gone when the household projection cannot be read. The Watch still checks only `demandAvailable`, which is false in that case too, so its cart card says `This item is no longer on the household list.` when the item may still be there (SHOPPING-503).

## What Changes

- When the household list cannot be read, a Watch cart card says `The household list could not be read. Your saved cart entry is retained.` instead of calling the item gone. The row still cannot be checked out and can still be removed, as on iPhone.

No Core Data model, migration or CloudKit schema change. iPhone and Siri are unchanged.

## Capabilities

### Modified Capabilities

- `watch-app`: unavailable cart entries distinguish an unreadable household list from a need that is gone.
