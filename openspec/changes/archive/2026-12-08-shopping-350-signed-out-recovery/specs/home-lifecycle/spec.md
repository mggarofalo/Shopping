## MODIFIED Requirements

### Requirement: One entry screen before a home opens
Until a home is open, the app SHALL show exactly one entry screen, titled `Shopping`, chosen from the store, account, discovery and invitation state. Every entry screen SHALL show the `Saved personal carts` entry defined in saved-carts. `Check Again` SHALL repeat the foreground refresh.

#### Scenario: Waiting
- **WHEN** the store is opening, discovery is not complete, an invitation is pending, or the first account check is running
- **THEN** the screen shows a progress indicator and `Loading Homes…`, plus `Homes` when a device-local home exists

#### Scenario: Two homes
- **WHEN** an account has two homes and no saved selection
- **THEN** the screen shows `Choose a Home` with `Homes` (identifier `shopping.home.choose`)

#### Scenario: Selected home missing
- **WHEN** the saved home is unavailable, or the store failed to open as a home
- **THEN** the screen shows `Home unavailable` with `Homes` and `Check Again`

#### Scenario: Account unavailable
- **WHEN** the account store is open but no account session exists when the home loads (a launch with no account at all fails earlier, into the account failure screen in persistence-recovery)
- **THEN** the screen shows `Home unavailable` with `Homes` and `Check Again`, and `Sign in to iCloud in iPhone Settings, then check again.`

#### Scenario: Discovery failed
- **WHEN** reading the list of homes fails
- **THEN** the screen shows `Couldn’t load homes` with `Try again.` and `Check Again`, plus `Homes` when a device-local home exists

