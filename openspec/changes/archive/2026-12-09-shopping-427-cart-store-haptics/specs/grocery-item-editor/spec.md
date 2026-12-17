## MODIFIED Requirements

### Requirement: One write at a time
While a save, removal or suggestion is being written, the form, `Cancel` and swipe-dismiss SHALL be disabled, and a save SHALL show the progress label `Saving item`. After a write commits, the editor SHALL accept no further writes and close, even if the home changed during the write. While its home is still selected, a committed save or `Remember` SHALL play a success haptic, and `Remove item` a warning haptic, like a row's `Remove`.

#### Scenario: Double tap
- **WHEN** the user taps `Save` twice quickly on a new item
- **THEN** one grocery is created
