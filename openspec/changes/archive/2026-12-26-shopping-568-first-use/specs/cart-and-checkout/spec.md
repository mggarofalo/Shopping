## MODIFIED Requirements

### Requirement: In my cart view
In my cart SHALL list my carted items grouped by category in Settings order, with the same rows, store selection, filters and search as the list. It SHALL show the store selection and the filters that narrow it, with the same controls as the list. With carted items all hidden by the store, search or filters, it SHALL say nothing matches and offer one control that resets them.

#### Scenario: Grouped
- **WHEN** my cart holds `Butter` (Dairy) and `Apples` (Produce) and Settings orders `Produce` before `Dairy`
- **THEN** In my cart shows `Apples` under `Produce` above `Butter` under `Dairy`

#### Scenario: Filter shown in the cart
- **WHEN** my cart holds only `Apples` (Produce), I set the category filter to `Dairy` on the list and open In my cart
- **THEN** In my cart shows the category filter set to `Dairy`, says nothing matches and offers a reset, and tapping reset shows my carted items

### Requirement: No purchase history
The app SHALL NOT offer any list, count or log of past purchases. After a checkout, the only trace SHALL be the Already purchased notice for members who still hold the item, and the Undo offered in In my cart right after it.

#### Scenario: Nothing to browse
- **WHEN** I have checked out many times
- **THEN** no screen in the app lists what was bought or when
