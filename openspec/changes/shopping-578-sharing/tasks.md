## 1. Wiring

- [ ] 1.1 The app target links `ShoppingSync` and has the entitlements file, `CKSharingSupported` and the remote-notification background mode
- [ ] 1.2 `CloudHome` is attached at the composition root, off the launch path; the app registers for remote notifications
- [ ] 1.3 A scene delegate hands an opened invitation to `CloudHome`, on a cold launch and while running
- [ ] 1.4 The app fetches on return to the foreground and on pull to refresh

## 2. Screens

- [ ] 2.1 Settings with no Home in iCloud: Create Home (two names) and Join with a link
- [ ] 2.2 Settings with a Home: the member list, invite with the share sheet, remove or cancel, leave, each with its confirmation
- [ ] 2.3 Sync trouble as one row in Settings
- [ ] 2.4 The list shows "Which one are you?" and the Restore notices

## 3. Checks

- [ ] 3.1 A stand-in for iCloud in Debug builds, and UI tests that drive each screen through it
- [ ] 3.2 A `home.json` written before the sync core still opens, with nothing sent
- [ ] 3.3 Send diagnostics carries the `sync` category, and every sharing step logs
- [ ] 3.4 `scripts/archive.sh` signs the app with its new entitlements
- [ ] 3.5 The responsiveness measurements are no worse
