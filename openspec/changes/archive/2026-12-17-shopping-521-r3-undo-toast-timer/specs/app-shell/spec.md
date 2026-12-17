## MODIFIED Requirements

### Requirement: Transient feedback toasts
Command feedback that does not need an answer SHALL appear as toasts floating at the bottom of the screen. A success toast SHALL dismiss itself after 3 seconds and a notice or failure toast after 5 seconds. A toast with an action SHALL stay for 10 seconds. While its action runs, the toast SHALL stay however long the action takes; if the action returns without closing the toast, a fresh 10-second window SHALL start.

#### Scenario: Dismissing a toast
- **WHEN** the user taps a toast card, swipes it down or sideways, or uses the VoiceOver `Dismiss` action
- **THEN** the toast disappears

#### Scenario: Undo window
- **WHEN** a command shows a toast with an `Undo` action
- **THEN** the toast stays on screen for 10 seconds unless the user dismisses it or the action succeeds

#### Scenario: Undo still running at the end of the window
- **WHEN** the user taps `Undo` 8 seconds after the toast appeared and the restore takes 5 seconds
- **THEN** the toast stays until the restore returns

#### Scenario: Undo that fails late
- **WHEN** the user taps `Undo` and the restore throws after the toast's first 10 seconds
- **THEN** the toast stays for another 10 seconds so `Undo` can be tried again, then disappears

#### Scenario: Failure toast
- **WHEN** a command fails and shows a failure toast without an action
- **THEN** the toast disappears after 5 seconds

### Requirement: Toast actions
Tapping a toast's action SHALL run it and dismiss the toast only when the action accepts the request. An action that cannot run for the current home SHALL leave the toast in place. A screen's own spec MAY close the toast after another refusal, such as a category undo refused for a newer change.

#### Scenario: Action accepted
- **WHEN** the user taps `Undo` and the app accepts it
- **THEN** the toast is dismissed

#### Scenario: Action refused
- **WHEN** the user taps `Undo` and the app cannot act on it for the current home
- **THEN** the toast stays
