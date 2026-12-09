## Why

Three home actions turned every error into generic text, so the app's own guidance never reached the user and retrying could not help (SHOPPING-381):

- Opening a home held by a pending invitation showed `Couldn’t open home. Try again.` instead of `Finish loading and choosing this home in Home invitations before opening it.`
- `New Home` showed `Couldn’t create home. Try again.` when the creation request had already finished or changed, instead of telling the user to check their homes.
- `Use iCloud` showed `This home action couldn’t be completed. Try again.` for home setup and copy refusals that have their own written explanation.

## What Changes

- The home error presentation also passes through the written descriptions of home setup (adoption), `Use iCloud` copy and home creation failures, and of a home choice held by a pending invitation, which becomes a typed error.
- The Homes sheet shows those descriptions when opening or creating a home fails, and keeps `Couldn’t open home. Try again.` and `Couldn’t create home. Try again.` for any other error.
- `Use iCloud` shows them through the same presentation.

Out of scope: the empty screen's one-tap `Create Home` text, CloudKit error wording, and other screens' fallback texts.

No Core Data model version, migration or CloudKit schema change. The Watch app and Siri actions are unaffected.

## Capabilities

### Modified Capabilities

- `home-lifecycle`: the Homes sheet shows specific reasons for refused opening and creation.
- `device-local-home`: a refused `Use iCloud` copy shows its reason.
- `home-membership`: the sharing error presentation includes home setup, copy and creation failures.

## Impact

`HomeSharingErrorPresentation`, a new `HomeChoiceError`, `PersistenceBootstrap.selectHome`, `HomeSelectionView`.
