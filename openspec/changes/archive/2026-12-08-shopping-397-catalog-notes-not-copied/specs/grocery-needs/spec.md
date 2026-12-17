## MODIFIED Requirements

### Requirement: Catalog adds seed the need from the item
A need created by choosing a catalog suggestion in the editor, by Add to Groceries or by Add to list in Catalog SHALL have no quantity, SHALL start with empty purchase notes, and SHALL be assigned to the person chosen on that screen, if any. Add to Groceries opened while `Urgent only` is on SHALL create a need only through `Create “<name>”`, and that need SHALL be `Urgent`; choosing an existing item there only focuses its Urgent need (see Suggestion choice).

#### Scenario: Catalog notes seed purchase notes
- **WHEN** the catalog item `Coffee` has notes `Decaf only` and the user adds it from Add to Groceries
- **THEN** the new need's purchase notes are empty and the item's notes are still `Decaf only`

#### Scenario: Urgent-only add
- **WHEN** `Urgent only` is on and the user creates the new item `Bread` with `Create “Bread”` in Add to Groceries
- **THEN** the new `Bread` need is Urgent
