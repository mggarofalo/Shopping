## 1. Refused deletions

- [ ] 1.1 Throw `HomeDeletionError.notRecorded` from `reconcile` when no deletion is recorded, and make `HomeDeletionFlow.confirm` return no status for it while other check failures keep the retained fallback; cover the flow with unit tests
- [ ] 1.2 Keep `Delete Home` enabled and show the refusal in `HomeDetailsModel` and `LocalHomeSettingsModel` when no status is returned, with model tests
