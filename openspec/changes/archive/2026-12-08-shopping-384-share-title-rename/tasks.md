## 1. Share title follows the owner's rename

- [x] 1.1 Observe the share title and add a retitle share mutation in the backend contract, the native backend and the stateful test double
- [x] 1.2 `ManagedHomeMembershipTransport.retitleShare(scope:)`: owner-only, shared-only, sets the title to the saved home name when it differs; tests for owner rename, unchanged name, unshared and non-owner cases
- [x] 1.3 Run it best-effort after an owner's committed rename in `PersistenceBootstrap`
