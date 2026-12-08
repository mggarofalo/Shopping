## Why

A shared home's CloudKit share is titled with the home name only when the share is created. Renaming the home changes only the home's own name, so a recipient who opens an invitation after the owner renamed the home sees `Joining <old name>…` (SHOPPING-384).

## What Changes

- After the owner's rename of a shared home is saved, the app updates the share's title to the saved home name. The rename itself does not wait for or depend on this update; if it fails, the rename stays saved and the title is updated by the owner's next rename.
- A home that is not shared yet, or a rename by a contributor, leaves the share untouched: only the owner can change the share, and an unshared home is titled when its share is created.

Out of scope: updating the title after a contributor's rename (CloudKit lets only the owner modify the share), and how recipients display the name after import.

No Core Data model version, migration or CloudKit schema change; the share's system title field already exists. iPhone only; the Watch and Siri actions cannot rename a home.

## Capabilities

### Modified Capabilities

- `home-invitations`: the share's title follows an owner's rename.

## Impact

`Shopping/Persistence/HomeSharingBackend.swift`, `Shopping/Persistence/NativeHomeSharingBackend.swift`, `Shopping/Persistence/ManagedHomeMembershipTransport.swift`, `Shopping/App/PersistenceBootstrap.swift`, the stateful sharing backend test double and its tests.
