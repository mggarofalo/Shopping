## MODIFIED Requirements

### Requirement: Haptic events
The app SHALL use three haptic events for command feedback: a light impact for small changes, a success notification for completed work and a warning notification for removals, deletions and a refused category undo. Each screen's spec says when it plays them; screens whose spec names no haptic play none, and so do the Watch and Siri.

#### Scenario: Removal
- **WHEN** a command that plays the warning event completes
- **THEN** the device plays the system warning notification haptic
