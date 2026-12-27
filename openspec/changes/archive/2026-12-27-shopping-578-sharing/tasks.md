## 1. Wiring

- [x] 1.1 The app target links `ShoppingSync` and has the entitlements file, `CKSharingSupported` and the remote-notification background mode
- [x] 1.2 `CloudHome` is attached at the composition root, off the launch path; the app registers for remote notifications
- [x] 1.3 A scene delegate hands an opened invitation to `CloudHome`, on a cold launch and while running
- [x] 1.4 The app fetches on return to the foreground and on pull to refresh

## 2. Screens

- [x] 2.1 Settings with no Home in iCloud: Create Home (two names) and Join with a link
- [x] 2.2 Settings with a Home: the member list, invite with the share sheet, remove or cancel, leave, each with its confirmation
- [x] 2.3 Sync trouble as one row in Settings
- [x] 2.4 The list shows "Which one are you?" and the Restore notices

## 3. Checks

- [x] 3.1 A stand-in for iCloud in Debug builds, and UI tests that drive each screen through it
- [x] 3.2 A `home.json` written before the sync core still opens, with nothing sent
- [x] 3.3 Send diagnostics carries the `sync` category, and every sharing step logs
- [x] 3.4 `scripts/archive.sh` signs the app with its new entitlements
- [x] 3.5 The responsiveness measurements are no worse

## 4. Added while the work was open

- [x] 4.1 `Item.addedAt` and `CartEntry.cartedAt` leave the records, the schema file and its document (schema review, SHOPPING-577)
- [x] 4.2 The deploy sequence with one run against CloudKit Development, and `UITests/DevelopmentCloudRun` to make that run
- [x] 4.3 The owner's join rule: one item per name with the stores of both, the joiner's categories left behind
