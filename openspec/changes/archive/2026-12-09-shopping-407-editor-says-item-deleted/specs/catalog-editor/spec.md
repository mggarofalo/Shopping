## MODIFIED Requirements

### Requirement: Save a catalog item
`Save` (`shopping.catalog.save`) SHALL be enabled only with a non-blank name, an available home, an existing item when editing, and no unconfirmed name collision. It SHALL write name, notes, category and purchase rules together, replacing what is stored even if another device changed the item while the editor was open. While a write runs, the form, `Cancel` and swipe-dismiss SHALL be disabled. Saving purchase rules SHALL NOT change the item's grocery quantity, notes or urgency.

#### Scenario: New item shown
- **WHEN** the user saves a new item from the Catalog tab
- **THEN** Catalog clears its search and filters, scrolls to the item, highlights it for 3 seconds with the VoiceOver value `Recently added`, and announces `Added <name> to Catalog`

#### Scenario: Home changed during the save
- **WHEN** the user switches home while a save is being written
- **THEN** the save stands, the editor closes, nothing is added to the list, and no toast or haptic follows

#### Scenario: Item deleted elsewhere
- **WHEN** the edited item is deleted on another device while the editor is open
- **THEN** Save and `Save and Add to List` are disabled, the draft stays on screen and the editor says `This catalog item is no longer available. Your draft has been kept.`
