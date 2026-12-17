## 1. Undo toast timer and related review fixes

- [x] 1.1 `ShoppingToastCenter.performAction` stops the dismissal timer while the action runs and starts a fresh window when it returns false. Tests in `AppPresentationTests` with a controllable sleeper.
- [x] 1.2 Catalog `Undo` with no service or a retired screen keeps the toast. Test in `CatalogActionsModelTests`.
- [x] 1.3 Categories: a restore that throws something other than a newer change sets the list's error and keeps the toast. Test in `CategoryMergeModelTests`.
- [x] 1.4 In cart's quantity sheet looks the grocery up among all carted groceries of the list. No unit seam: the lookup lives in `CartedGroceriesView`.
- [x] 1.5 UI test: deleting an in-use store asks `Archive <name>?` with `Archive store` and no `Delete store`. `CategoryManagementUITests.testDeletingAnInUseStoreAsksToArchiveIt`.
- [x] 1.6 Correct the test name cited in the archived shopping-434-5 tasks.
