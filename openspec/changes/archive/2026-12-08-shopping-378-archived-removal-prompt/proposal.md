## Why

Delete is offered on archived store and person rows. When the archived record is still referenced, the app offers to archive it instead: Stores show `Can’t delete <name>` with `Archive store`, People show `Archive <name>?` with `Archive person`. Archiving an archived record changes nothing, so the button only plays a warning haptic (SHOPPING-378).

## What Changes

- Deleting an archived store or person that is still referenced previews a third outcome, keep archived, as Catalog already does for archived items.
- The prompt is titled `Can’t delete <name>`, explains that the record must stay archived, and offers only `OK`. Nothing is written and no haptic plays.
- A removal confirmed as keep archived never deletes, even if the references have gone.

Out of scope: batch delete review, which already reports archived records, and unreferenced archived records, which can still be deleted.

No Core Data model version, migration or CloudKit schema change. iPhone only; the Watch and Siri actions cannot manage stores or people.

## Capabilities

### Modified Capabilities

- `household-metadata`: deleting an archived, referenced store or person explains that it stays archived.
- `metadata-management`: the archived-person no-op confirmation no longer exists, so no haptic is described for it.

## Impact

`Shopping/Persistence/NeedService.swift` (`StoreRemovalAction`, `storeRemovalAction`, `personRemovalAction`, `removeStore`, `removePerson`), `Shopping/Views/StoreManagementView.swift`, `Shopping/Views/PersonManagementView.swift`, and their tests.
