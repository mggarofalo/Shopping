## MODIFIED Requirements

### Requirement: Bought one-time items do not accumulate
A one-time item that was checked out and not restored SHALL be discarded 7 days after its purchase, at the next launch or return to the foreground. Until then undo SHALL still be able to restore it.

#### Scenario: Discarded
- **WHEN** a one-time item was checked out 8 days ago and never restored
- **THEN** it no longer exists anywhere in the app

#### Scenario: Discarded without a relaunch
- **WHEN** a one-time item was checked out, the app stays running for 8 days, and I return to it
- **THEN** the item no longer exists anywhere in the app
