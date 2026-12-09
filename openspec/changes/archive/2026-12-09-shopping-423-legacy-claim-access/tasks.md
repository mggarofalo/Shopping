## 1. Refactor

- [x] 1.1 Move the add access guard into `PersonalCartService.addAuthority(householdID:listID:repository:)`; `Add to cart` uses it unchanged

## 2. Claim

- [x] 2.1 `Claim as mine` uses the guard and records the authority; test a claim refused after leaving and accepted after rejoining

## 3. Checks

- [x] 3.1 Targeted tests and `openspec validate shopping-423-legacy-claim-access --strict`
