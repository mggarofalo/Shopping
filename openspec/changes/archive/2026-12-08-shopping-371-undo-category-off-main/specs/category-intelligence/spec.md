## MODIFIED Requirements

### Requirement: The user applies a suggestion
A suggestion SHALL never be applied automatically. `Use` SHALL select the category. `Create` SHALL reuse an active category with the same normalised name, or else create one, off the main actor, and select it if the item name and home are unchanged when it returns; repeated taps while it runs SHALL be ignored. The category SHALL exist even if the item editor is then cancelled.

#### Scenario: Create then cancel
- **WHEN** the user taps `Create` for `Pet supplies` and then cancels the item editor
- **THEN** the home has a `Pet supplies` category and the item is unchanged

#### Scenario: Name changed while creating
- **WHEN** the user taps `Create` for `Pet supplies` and changes the item name before it returns
- **THEN** the category exists, is not selected, and the editor says `The item name changed. Request another recommendation.`
