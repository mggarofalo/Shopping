## MODIFIED Requirements

### Requirement: Joining keeps what the phone held
When a person joins from a phone that holds a list of its own, its items, stores, categories and people SHALL be added to the Home. An item or store with the same name as one in the Home, ignoring case and surrounding spaces, SHALL become that one; such an item SHALL keep the Home's category and gain the stores of both. An item only the joiner had SHALL keep its category. The joiner's listed items and cart SHALL stay listed and carted. Joining SHALL delete nothing.

#### Scenario: A joiner with a list
- **WHEN** Robin's phone lists `Milk` and has `Tea` in the cart, the Home lists `Milk`, and Robin joins
- **THEN** the Home has one `Milk`, on the list, and `Tea`, in Robin's cart, on every member's phone

#### Scenario: Stores are merged and the joiner's category is dropped
- **WHEN** Robin's phone has `Milk` in category `Fridge` at `Aldi` and `Costco`, the Home has `Milk` in `Dairy` at `Costco` and `Whole Foods`, and Robin joins
- **THEN** the Home has one `Milk`, in `Dairy`, at `Costco`, `Whole Foods` and `Aldi`, and one store named `Costco`

#### Scenario: An item only the joiner had
- **WHEN** Robin's phone has `Tea` in category `Fridge` at `Aldi`, the Home has no `Tea`, and Robin joins
- **THEN** the Home has `Tea`, in `Fridge`, at `Aldi`

#### Scenario: The Home's copy has no category
- **WHEN** Robin's phone has `Rice` in category `Pantry`, the Home has `Rice` with no category, and Robin joins
- **THEN** the Home has one `Rice`, with no category

## ADDED Requirements

### Requirement: A joiner's categories are added, and the joiner is told
A joiner's category with the same name as one in the Home, ignoring case and surrounding spaces, SHALL become that one. A category the Home lacked SHALL be added after the Home's own. The joiner's list SHALL then name the categories that were added, in one notice at its top that stays until dismissed. When none was added there SHALL be no notice.

#### Scenario: A category both sides have
- **WHEN** Robin's phone has `Butter` in category `dairy`, the Home has a category `Dairy` and no `Butter`, and Robin joins
- **THEN** the Home has one category `Dairy`, with `Butter` in it

#### Scenario: New categories are added, with a notice
- **WHEN** Robin's phone has categories `Bakery` and `Pets`, the Home has `Produce` and `Dairy`, and Robin joins
- **THEN** the Home's categories are `Produce`, `Dairy`, `Bakery`, `Pets` in that order, and Robin's list shows `Added categories: Bakery, Pets` until Robin dismisses it

#### Scenario: No new category
- **WHEN** Robin's phone has no category the Home lacks, and Robin joins
- **THEN** Robin's list shows no notice about categories
