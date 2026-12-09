## MODIFIED Requirements

### Requirement: Store picker counts
On Groceries, each store SHALL show its `Only buy here` and `Can buy here` counts, which store-eligibility's Store counts defines, marked with the rows' closed and open padlocks (`lock.fill`, `lock.open.fill`); the legacy `In cart` picker shows none (legacy-cart). Its accessibility value SHALL be `<N> only buy here, <M> can buy here`, prefixed `Selected. ` for the selected store.

#### Scenario: Counts ignore search
- **WHEN** the user searches `milk` and opens the store picker
- **THEN** each store's counts still reflect the whole outstanding list

#### Scenario: Selected store
- **WHEN** Costco is selected with two Costco-only groceries and three that can be bought there
- **THEN** VoiceOver reads Costco's value as `Selected. 2 only buy here, 3 can buy here`
