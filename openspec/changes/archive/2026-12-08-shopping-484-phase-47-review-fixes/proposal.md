## Why

The independent review of `milestone/phase-47` found four defects in fixes that landed in this phase, plus two weak or missing tests and two misleading scenario titles (SHOPPING-484):

- After a confirmation whose outcome could not be checked, `Check Deletion` that proves nothing was recorded still leaves `Delete Home` disabled, in Home details and in the local Home Settings (SHOPPING-382).
- The share title is updated only once, right after the owner renames. A failed or offline save, or a contributor's rename, leaves recipients seeing the old name (SHOPPING-384).
- `The copy to iCloud didn’t finish` outlives the kept home it belongs to and appears under a later, never-copied home (SHOPPING-468).
- The SHOPPING-465 test calls the rediscovery helper directly, so it would still pass if the history pass went back to the throwing rediscovery.
- `Swiped-away new item returns` and `New-item draft replaces the prefill` say the opposite of their own scenario bodies.

## What Changes

- A check that proves nothing was recorded clears the deletion status and `Check Deletion`, shows `This home wasn’t deleted.` and enables `Delete Home` again, in both screens.
- The owner's device brings the share title up to the saved home name whenever it reads the home's members from iCloud (for example when the owner opens Home details), not only after its own rename. The read already fetches the share, so a matching title costs nothing.
- The copy failure message is bound to the kept home whose copy failed and is shown only while that home is the kept home.
- The step that follows a history pass becomes one function the history pass calls, and the 465 test drives that function.
- The two scenario titles say what their bodies say. OpenSpec refuses a renamed scenario inside a MODIFIED block, so the titles are corrected directly in `openspec/specs/catalog-editor/spec.md` and `openspec/specs/grocery-item-editor/spec.md` as a docs fix; their requirements are unchanged.

No Core Data model version, migration or CloudKit schema change. iPhone app only.

## Capabilities

### Modified Capabilities

- `home-lifecycle`: Check Deletion that proves nothing was recorded makes Delete Home available again.
- `device-local-home`: the same for local deletion; the copy failure message belongs to its kept home.
- `home-invitations`: the owner's device reconciles the share title whenever it reads members.

## Impact

`Shopping/App/HomeDetailsModel.swift`, `Shopping/App/LocalHomeSettingsModel.swift`, `Shopping/Persistence/ManagedHomeMembershipTransport.swift`, `Shopping/App/PersistenceBootstrap.swift`, and their tests.
