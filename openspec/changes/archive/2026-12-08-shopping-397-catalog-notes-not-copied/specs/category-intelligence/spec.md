## MODIFIED Requirements

### Requirement: Category fill adding
Each candidate SHALL toggle between `Selected` and `Not selected`; none SHALL be selected at first. The confirm button (`shopping.category.fill.add`) SHALL read `Add` or `Add N`, be disabled with nothing selected, and add each chosen item with empty purchase notes and no person, with urgency `Urgent` when Groceries shows `Urgent only` and `Normal` otherwise.

#### Scenario: Nothing selected
- **WHEN** no candidate is selected
- **THEN** the confirm button reads `Add` and is disabled

#### Scenario: Fill under Urgent only
- **WHEN** Groceries shows `Urgent only` with the Dairy filter and the user adds `Butter` from category fill
- **THEN** the `Butter` grocery is `Urgent` and stays in view
