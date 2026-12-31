## 1. Whether the Home was there

- [x] 1.1 `HomeCloud.locate(creating:)` becomes `locate()` and `create()`, with no change in behaviour

## 2. Finding the Home

- [x] 2.1 A Home that was already in iCloud is adopted with the joiner's hold, whoever owns it, so what the device held is merged by the joiner's rule
- [x] 2.2 `Create Home` on an account that has a Home adopts that Home the same way
- [x] 2.3 `refresh()` looks for the Home while the device has none; the iPhone app looks once iCloud is attached, and the Watch app calls the same `refresh()`
- [x] 2.4 Package tests: found and adopted, the device's list merged, nothing found, a failure, and Create with a Home already there
- [x] 2.5 One UI test on a fixture cloud whose account already has a Home

## 3. Words

- [x] 3.1 `docs/decisions.md`, `docs/design.md` and `AGENTS.md` say what he said, how it is built, and that a launch without a fixture reaches iCloud
