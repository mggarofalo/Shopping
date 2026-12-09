## 1. Keep archived

- [x] 1.1 Add `keepArchived` to `StoreRemovalAction`; store and person removal previews return it for an archived, referenced record, and a confirmed `keepArchived` never deletes. Service tests for both
- [x] 1.2 Stores and People show `Can’t delete <name>` with only `OK` for `keepArchived`, writing nothing
