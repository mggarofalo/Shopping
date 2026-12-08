## MODIFIED Requirements

### Requirement: Draft restore
The grocery editor SHALL keep one draft per grocery and one shared draft for all new items, saved as values change; where drafts are kept, when they end and when a draft is discarded as stale are in `editor-drafts`. Opening an editor with a draft that started from the same values SHALL restore it. Invalid quantity text SHALL be restored as the last valid quantity. A promotion SHALL be restored only if the grocery is still one-time.

#### Scenario: New-item draft replaces the prefill
- **WHEN** the user swipes away a new item named `Balloons`, then taps `Add One-Time Item` for `candles`
- **THEN** the editor opens with `candles`
