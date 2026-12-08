## MODIFIED Requirements

### Requirement: Copy failure after the switch
If the copy fails after the switch to account mode, it SHALL stay journalled and SHALL resume only when `Use iCloud` is tapped again on the local home. The app SHALL show `The copy to iCloud didn’t finish: <reason> Tap Use iCloud on this home to try again.` in Homes under the `On This iPhone` row (identifier `shopping.home.copyError`) and in the local Home Settings, across store switches, until a copy finishes or `Use iCloud` is tapped again.

#### Scenario: Copy failure after the switch
- **WHEN** the copy fails after the app switched to account mode
- **THEN** the copy stays journalled, Homes explains that the copy didn’t finish, and `Use iCloud` on the local home resumes it

#### Scenario: Message survives switching back
- **WHEN** the copy failed after the switch and the user opens the local home
- **THEN** its Home Settings still show that the copy didn’t finish

