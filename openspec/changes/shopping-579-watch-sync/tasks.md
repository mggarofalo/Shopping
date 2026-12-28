## 1. Sync on the Watch

- [x] 1.1 `findHome()` adopts a Home once when two calls overlap, with a package test
- [x] 1.2 The Watch attaches `CloudHome` after its launch read, looks for the Home or fetches each time it becomes active, and shows `Set up on iPhone` while its Home is not in iCloud
- [x] 1.3 The Watch target links `ShoppingSync`, has the iCloud and push entitlements and the remote-notification background mode, and registers for pushes

## 2. One build

- [x] 2.1 Embed the Watch app in the iPhone target; the Watch target's Release profile is `$(WATCH_PROVISIONING_PROFILE)`
- [x] 2.2 `scripts/archive.sh` signs both and checks the Watch app in the archive; run it and read both sets of entitlements from the export

## 3. Docs and checks

- [x] 3.1 Update `AGENTS.md`, `docs/design.md` and `docs/apple-account.md`
- [x] 3.2 Package tests, iPhone and Watch builds in Debug and Release, both UI test schemes, `openspec validate --all --strict`
