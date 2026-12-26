## ADDED Requirements

### Requirement: A removed one-time item is discarded
Removing a one-time item from the list SHALL discard it, because it has no place in the catalog to return to.

#### Scenario: Removed
- **WHEN** I remove the one-time item `Birthday candles` from the list
- **THEN** it exists nowhere in the app

## MODIFIED Requirements

### Requirement: Bought one-time items do not accumulate
A one-time item that was checked out and not restored SHALL be discarded 7 days after its purchase, at the next launch or return to the foreground.

#### Scenario: Discarded
- **WHEN** a one-time item was checked out 8 days ago and never restored
- **THEN** it no longer exists anywhere in the app

#### Scenario: Discarded without a relaunch
- **WHEN** a one-time item was checked out, the app stays running for 8 days, and I return to it
- **THEN** the item no longer exists anywhere in the app

## REMOVED Requirements

### Requirement: Removing a one-time item discards it
**Reason**: Undo is offered only for a checkout, and a requirement that loses a scenario is restated under a new name.
**Migration**: See `A removed one-time item is discarded`.
