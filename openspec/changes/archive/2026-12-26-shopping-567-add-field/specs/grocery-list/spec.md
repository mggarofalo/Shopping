## MODIFIED Requirements

### Requirement: Add from the list
The list SHALL carry an add field that is always present. Typing in it SHALL show matching catalog items. Pressing Return on a name that matches no catalog item SHALL create a catalog item with that name under `Uncategorized` with `Any store` and list it. The field SHALL keep focus after each add so that several items can be entered in a row. Return SHALL empty the field before the next key is taken, so that names typed straight through Return, however fast, are each added whole.

#### Scenario: New item
- **WHEN** I type `Oat milk`, which is not in the catalog, and press Return
- **THEN** `Oat milk` is on the list under `Uncategorized` with `Any store`, the field is empty and the keyboard is still up

#### Scenario: Several in a row
- **WHEN** I type `Eggs`, press Return, type `Flour` and press Return
- **THEN** both are on the list and no sheet or other screen was presented

#### Scenario: Typed without a pause
- **WHEN** a hardware keyboard sends `Oat milk`, Return, `Flour`, Return faster than the screen redraws
- **THEN** `Oat milk` and `Flour` are each on the list and no row holds both names

### Requirement: Category and store while adding
While adding, once something is typed, the app SHALL offer an optional way to set the new item's category and stores without leaving the list. Skipping it SHALL leave the item under `Uncategorized` with `Any store`. While the typed name is a catalog item's, ignoring case and surrounding spaces, and the item is not marked one-time, the category and store controls SHALL NOT be offered, because that add lists the catalog item with its saved category and stores.

#### Scenario: Category chosen while adding
- **WHEN** I type `Kale`, choose category `Produce` and press Return
- **THEN** `Kale` is listed under `Produce` and its catalog item has category `Produce`

#### Scenario: Name of a catalog item
- **WHEN** `Butter` is in the catalog under `Dairy` and I type `butter`
- **THEN** the add bar offers no category or store control, and Return lists `Butter` under `Dairy`

#### Scenario: Name that only starts like a catalog item's
- **WHEN** `Butter` is in the catalog and I type `Butter beans`, which is not
- **THEN** the add bar offers the category and store controls
