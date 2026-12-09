## MODIFIED Requirements

### Requirement: Row accessibility
The row's edit control (`shopping.grocery.row.<need id>`) SHALL be labelled `Edit <name>`. Its value SHALL join, in order, whichever apply: `Urgent`, `One-time`, `In cart`, the selected-store rule, the store summary, `Quantity N`, `For <person>`, the notes and the cart-presence text.

#### Scenario: Urgent assigned grocery
- **WHEN** an urgent `Milk` for Alex with quantity 2 may be bought anywhere and no store is selected
- **THEN** the value is `Urgent, Any store, Quantity 2, For Alex`
