## Why

The grocery and catalog editors kept a draft whenever they left the screen, including a plain swipe-down, and restored it on the next open over whatever was saved. In an iCloud home, a newer edit from another device could be shown stale and then overwritten by Save; an abandoned add sheet pre-filled the next one (SHOPPING-348).

The user decided (decisions.md, 2026-12-07): asked "When should an editor draft be kept at all?", they picked "Crash recovery only".

## What Changes

- Dismissing any editor while its home is open, including a swipe, deletes its draft, as name editors already did. A draft now survives only a quit, crash or home switch while the editor is open.
- Each draft records the values its editor opened with. On the next open, a draft whose recorded values differ from what the editor now starts with is discarded, so a restore never writes over values changed since (on any device) or over a different prefilled name. This applies to the grocery, catalog, store, category, person, home-name and invitation-name editors.
- The stored format changes, so drafts move to the `v2` key prefix and leftover `v1` drafts are deleted at launch.

Out of scope: drafts in device-local homes (SHOPPING-370) and the catalog draft's recorded item (SHOPPING-369). Save does not gain a revision check; the guard is on restore.

No Core Data model version, migration or CloudKit schema change; drafts live in this device's preferences only. The Watch app and Siri actions have no editors and are unchanged.

## Capabilities

### Modified Capabilities

- `editor-drafts`: crash-only retention, opened-values guard, `v2` keys.
- `grocery-item-editor`, `catalog-editor`: a swiped-away new item no longer returns.
