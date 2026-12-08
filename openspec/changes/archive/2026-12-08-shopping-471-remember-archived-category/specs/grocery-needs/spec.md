## MODIFIED Requirements

### Requirement: Remember as a new catalog item
`Create new` SHALL create a catalog item from the edited name, item notes, category and purchase rules, subject to the name-collision rule, and link the same need to it in one save. It SHALL accept the need's current category even when archived, and SHALL refuse any other archived category with `categoryNotFound`. The need SHALL keep its UUID, SHALL lose its own category and stores, and SHALL keep the edited quantity, notes, urgency and person.

#### Scenario: Create new
- **WHEN** the user remembers one-time `Birthday candles` with `Create new`
- **THEN** a catalog item is created from the edited name, category, purchase rules and item notes, and the same need becomes remembered with its quantity, notes and urgency kept

#### Scenario: Current category archived
- **WHEN** the one-time need's category `Party` is archived and the user remembers it with `Create new`
- **THEN** the new catalog item is in `Party` and the need becomes remembered

#### Scenario: Another archived category
- **WHEN** the request names an archived category other than the need's own
- **THEN** nothing changes and the editor says `This category is unavailable. Choose another category or Uncategorized.`

#### Scenario: Collision during Create new
- **WHEN** the user chooses `Create new` for `milk` and the catalog already has `Milk`
- **THEN** the editor shows the collision message with `Use existing Milk` and `Create distinct item`
