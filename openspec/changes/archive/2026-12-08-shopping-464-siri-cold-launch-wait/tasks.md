## 1. Wait through home loading

- [x] 1.1 `HomeEntrySnapshot.isLoadingHomes` names the home-entry states that are still loading (`Loading Homes…`), with unit tests for incomplete, empty, choice and failed discovery
- [x] 1.2 `ShoppingApplicationRuntime.ready` keeps waiting while homes are loading and fails at once otherwise. Test: with discovery incomplete, readiness times out with `.loading`; once discovery completes with no home, it fails at once with `.homeUnavailable`
