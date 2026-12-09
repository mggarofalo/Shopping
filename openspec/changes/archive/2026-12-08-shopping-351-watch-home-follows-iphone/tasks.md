## 1. Refactor

- [x] 1.1 Move `HomeCandidate` and `HomeDiscovery` beside `HomeDiscoveryService` and compile it into the Watch target

## 2. Fix

- [x] 2.1 Choose the Watch's home from discovery, moving off a deleted, left or missing saved home, with persistence tests
- [x] 2.2 Update the stickiness test so it still proves a newly arrived home does not replace a usable saved one
- [x] 2.3 Run the ShoppingWatch tests and `openspec validate shopping-351-watch-home-follows-iphone --strict`
