## 1. Deletion check (SHOPPING-382)

- [x] 1.1 `HomeDetailsModel.retryDeletion` and `LocalHomeSettingsModel.checkDeletion` treat `HomeDeletionError.notRecorded` as `HomeDeletionFlow.confirm` does; model tests start from a retained status

## 2. Share title (SHOPPING-384)

- [x] 2.1 The owner's membership read retitles a share whose title differs from the saved name, without failing the read; contract test covers a rename that never retitled

## 3. Copy failure message (SHOPPING-468)

- [x] 3.1 Bind `retainedCopyFailure` to the kept home whose copy failed; extend the copy failure test with deletion and a replacement kept home

## 4. History pass test (SHOPPING-465)

- [x] 4.1 Extract the post-consumption step of `consumeHistory` into one function and drive the 465 test through it

## 5. Specs and checks

- [x] 5.1 Fix the two scenario titles
- [x] 5.2 SHOPPING-466 UI test: skipped. No launch hook enqueues a Siri or quick-action request in a UI test, and driving a Home Screen quick action through SpringBoard is not stable; adding a production launch hook for one test is out of proportion
- [x] 5.3 Targeted tests, full `ShoppingFast`, `openspec validate --all --strict`
