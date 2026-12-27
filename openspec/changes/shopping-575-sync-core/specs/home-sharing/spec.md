## ADDED Requirements

### Requirement: Joining keeps what the phone held
When a person joins a Home from a phone that already holds a list of its own, the items, stores, categories and people on that phone SHALL be added to the Home, and an item with the same name as one in the Home, ignoring case and surrounding spaces, SHALL become that item. What was in the joiner's cart SHALL be in their cart in the Home. Joining SHALL NOT delete anything from the phone or from the Home.

#### Scenario: A joiner with a list
- **WHEN** Robin's phone lists `Milk` and has `Tea` in the cart, the Home lists `Milk`, and Robin joins
- **THEN** the Home has one `Milk`, on the list, and `Tea`, in Robin's cart, on every member's phone

## MODIFIED Requirements

### Requirement: Create a Home
Creating a Home SHALL need only a name and SHALL make the creator its owner. Once the Home exists the app SHALL show its list with the add field ready. A list the phone already held SHALL become the Home's list, with its catalog, stores, categories, people and my cart unchanged; with none, the list is empty.

#### Scenario: Create
- **WHEN** I create a Home named `Our house` on a phone with no list
- **THEN** I see an empty list, can add items at once, and Settings shows me as the owner of `Our house`

#### Scenario: Create from the list on the phone
- **WHEN** my phone lists `Milk` and has `Eggs` in my cart, and I create a Home named `Our house`
- **THEN** `Milk` is on the Home's list and `Eggs` is in my cart, and a member who joins sees both
