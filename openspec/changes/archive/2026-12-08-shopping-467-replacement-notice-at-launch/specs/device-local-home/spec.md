## MODIFIED Requirements

### Requirement: Replacement notice
While no replacement, retry or keep is running, the root screen SHALL show a top bar (identifier `shopping.replacement.notice`) that opens Homes when an unfinished replacement is recorded for the current account, including one found at launch, or when a replacement, retry or recovery check has failed in this run of the app. A finished replacement with no failure in this run SHALL appear only in Homes.

#### Scenario: Notice text
- **WHEN** a replacement of `My Home` failed and the starter was kept
- **THEN** the bar reads `My Home was kept.` with `Homes`; for any other unfinished stage it reads `Replacement needs attention.`

#### Scenario: Interrupted replacement found at launch
- **WHEN** the app relaunches after a starter Home replacement was interrupted
- **THEN** the bar reads `Replacement needs attention.` with `Homes`, and tapping it opens Homes with `Starter Home replacement`

#### Scenario: Completed replacement
- **WHEN** a replacement completed
- **THEN** Homes reads `My Home was replaced.`
