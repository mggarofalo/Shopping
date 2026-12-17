## 1. Undo waits for the restore

- [x] 1.1 Catalog: `CatalogActionsModel.undoRemoval` awaits the restore and reports whether the toast closes; `CatalogView`'s Undo action awaits it. Tests in `CatalogActionsModelTests`.
- [x] 1.2 Categories: `CategoryMergeModel.undo` awaits the restore and returns whether the toast closes. Tests in `CategoryMergeModelTests`.
- [x] 1.3 Old In cart: the Clear carted `Undo` awaits the restore and keeps the toast when it throws. Covered by `ChecklistUITests`.
