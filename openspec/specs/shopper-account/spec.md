# shopper-account Specification

## Purpose

Covers how the app identifies the shopper who owns a personal cart: the account binding derived from the iCloud account, how account answers and account changes are handled, the copy each account state shows, and the rule that every cart read and command stays bound to the account it started with. The cart itself is in `personal-cart`.

## Requirements

### Requirement: Shopper identity comes from the iCloud account
A personal cart SHALL belong to the authenticated iCloud account, never to a device, a Person record or an old cart flag. The account binding SHALL be the lowercase hex SHA-256 of the JSON array `["shopping-account-v1", container, environment, recordName]`, and the shopper ID SHALL be a UUID derived from the first 16 bytes of that digest. Each binding SHALL have its own store directory, named by the binding.

#### Scenario: Same account on iPhone and Watch
- **WHEN** the same iCloud account opens the app on an iPhone and an Apple Watch
- **THEN** both devices use the same account binding and shopper ID and see the same cart

#### Scenario: Different environment
- **WHEN** the same account uses a Development build and a Production build
- **THEN** the two builds have different bindings and separate carts

### Requirement: Account configuration and record name are validated
The CloudKit container SHALL start with `iCloud.` and the environment SHALL be `Development` or `Production`. An empty record name or the default current-user record name SHALL never produce a binding.

#### Scenario: Invalid configuration
- **WHEN** the app is built with a container that does not start with `iCloud.`
- **THEN** account setup fails with `The app’s CloudKit account configuration is unavailable.`

#### Scenario: Default record name
- **WHEN** CloudKit returns the default current-user record name instead of the account's record name
- **THEN** no binding is created and the account state is `The iCloud account could not be identified.`

### Requirement: Definitive account answers
The app SHALL save the last verified binding per container and environment. Only `available` with a record name, `noAccount` and `restricted` SHALL count as definitive. `noAccount` and `restricted` SHALL mark the saved binding invalidated on disk, so it stays invalid after relaunch. A different authenticated account SHALL replace the saved binding.

#### Scenario: Signed out
- **WHEN** iCloud reports no account after the user signs out
- **THEN** the binding is invalidated, stays invalid after relaunch, and setup says `Sign in to iCloud to set up your personal cart.`

#### Scenario: Restricted
- **WHEN** iCloud reports the account as restricted
- **THEN** the binding is invalidated and setup says `This device cannot access the iCloud account.`

#### Scenario: Invalidated binding at launch
- **WHEN** the app relaunches after a sign-out invalidated the binding, before a new lookup answers
- **THEN** a cart session request fails with `Your iCloud account changed. Reconnect before opening a personal cart.`

#### Scenario: Same account binding cannot be saved
- **WHEN** a lookup returns the same account but the refreshed binding cannot be written
- **THEN** the binding file is unchanged, the open home closes into `Groceries unavailable`, and setup says `The saved account binding could not be read or saved. Your grocery data is retained.`

#### Scenario: Different account cannot be saved
- **WHEN** a lookup authenticates a different account but its binding cannot be written to disk
- **THEN** the old binding is invalidated and the state is `The saved account binding could not be read or saved. Your grocery data is retained.`

### Requirement: Invalidation that cannot be written
If the invalidated binding cannot be written, the binding file SHALL be removed instead, so after relaunch the account is unresolved (`Connect to iCloud to set up your personal cart.`) rather than changed.

#### Scenario: Invalidation that cannot be written
- **WHEN** iCloud reports no account and the invalidated binding cannot be written
- **THEN** the binding file is removed, and after relaunch a session request fails with `Connect to iCloud to set up your personal cart.`

### Requirement: Answers that stop the session
An `available` answer with the default or an empty record name, or a same-account binding that cannot be saved, SHALL leave the saved binding on disk unchanged but stop the current session: setup reads `The iCloud account could not be identified.` or `The saved account binding could not be read or saved. Your grocery data is retained.`, and open account stores close into `Groceries unavailable`.

#### Scenario: Answers that stop the session
- **WHEN** a lookup returns `available` with the default record name while a valid binding is saved
- **THEN** the binding file is unchanged, the open stores close into `Groceries unavailable`, and setup says `The iCloud account could not be identified.`

### Requirement: Indeterminate account answers
Indeterminate answers (`couldNotDetermine`, `temporarilyUnavailable`, an unknown status, or a network, server or authentication error) SHALL keep using a saved binding that is still valid, and SHALL NOT revive an invalidated one. Without a valid saved binding, a session request SHALL fail with `Your iCloud account is temporarily unavailable. Try again later.` Before any lookup has run, it SHALL fail with `Connect to iCloud to set up your personal cart.`

#### Scenario: Offline launch
- **WHEN** the device is offline at launch and a valid binding is saved
- **THEN** the cart opens with the saved binding

#### Scenario: Temporarily unavailable
- **WHEN** iCloud is temporarily unavailable and no valid binding is saved
- **THEN** the app says `Your iCloud account is temporarily unavailable. Try again later.`

#### Scenario: No revival after sign-out
- **WHEN** the user signs out, then a later lookup fails with a network error
- **THEN** the binding stays invalidated and no cart opens

### Requirement: Account change notifications only trigger a re-check
A `CKAccountChanged` notification SHALL demote a verified binding to unverified, still usable, and start a new lookup. The answer of a lookup started before a newer one SHALL be ignored.

#### Scenario: Late answer from the previous account
- **WHEN** `CKAccountChanged` arrives while a lookup for the previous account is still running
- **THEN** that lookup's answer is ignored and only the new lookup decides the binding

#### Scenario: Same account again
- **WHEN** `CKAccountChanged` arrives and the new lookup returns the same account
- **THEN** the binding is verified again and the cart is not closed

### Requirement: A corrupt saved binding fails closed
A saved binding that cannot be read, is malformed, or belongs to another container or environment SHALL leave the account unresolved until a lookup succeeds, and SHALL NOT remove any account's stores or recovery files.

#### Scenario: Corrupt binding file
- **WHEN** the saved binding file is unreadable at launch
- **THEN** a cart session request fails with `The saved account binding could not be read or saved. Your grocery data is retained.` and every account's stores remain on disk

### Requirement: Cart work stays bound to its account
Every cart read and command SHALL fail, writing nothing to either account, when the current binding differs from the binding the cart service started with, when the mounted private store is not in that binding's directory, when the account changes before the command saves, or when a token carries another binding.

#### Scenario: Account switched mid-session
- **WHEN** the user signs in to another iCloud account and taps a cart action from the old screen
- **THEN** the command fails with `Your account changed. Reopen your cart after account setup.` and nothing is written to either account

#### Scenario: Command after sign-out
- **WHEN** the user signs out of iCloud and a cart command runs before the screen closes
- **THEN** it fails with the session's own sentence, such as `Sign in to iCloud to set up your personal cart.`, and nothing is written

#### Scenario: Another shopper's token
- **WHEN** a command is given a cart token whose binding belongs to another account
- **THEN** it fails with `Your account changed. Reopen your cart after account setup.` and no entry changes
