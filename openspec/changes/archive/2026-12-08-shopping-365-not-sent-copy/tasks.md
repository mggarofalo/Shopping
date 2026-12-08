## 1. Refactor

- [x] 1.1 Extract the effect's captured authority from `homeEffectAuthorized` so it can be reused (behaviour unchanged)

## 2. Behaviour

- [x] 2.1 Report not-sent publication with its reason in the purchase history and show the copy in My purchases, with tests for a deleted home, a leave after the checkout and a recoverable read-only hold
- [x] 2.2 Complete an undo that restored nothing before the publication guard, with a test in a deleted home
