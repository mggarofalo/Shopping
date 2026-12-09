## Why

`Use iCloud` copies a device-only home without its In cart status, deliberately, so nothing reaches `Review old cart entries`; but the screen never said so, and docs/personal-carts.md and AGENTS.md describe a review flow for local cart flags (SHOPPING-367).

The user chose "Drop, but say so" (decisions, 2026-12-07): keep dropping cart status, tell the user in the Use iCloud confirmation, and correct the docs; no new screen.

## What Changes

- The `Use iCloud` footer in local `Home Settings` reads `Copies this home to iCloud without In cart status. Your local home stays saved.` There is no separate confirmation; the footer is the text shown with the button, so it carries the warning.
- The specs say that a `Use iCloud` copy creates no old cart review, and docs/personal-carts.md separates the review flow (setting up personal carts on the device's own store) from the `Use iCloud` copy.

Out of scope: the conversion's data handling, which is unchanged (the local source keeps its flags), and AGENTS.md (listed for the orchestrator).

No Core Data model version, migration or CloudKit schema change. iPhone only; the Watch and Siri are unaffected.

## Capabilities

### Modified Capabilities

- `device-local-home`: the `Use iCloud` footer says In cart status is not copied.
- `legacy-cart`: a `Use iCloud` copy creates no old cart review.
