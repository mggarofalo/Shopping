## MODIFIED Requirements

### Requirement: Recently cleared
`Recently cleared`, reached from `Stores`, SHALL list this shopper's checkouts in the current home, newest first, headed by the store name or `Saved purchase`, with `N purchased` (adding ` · Sync pending` until published) or `Purchase restored` when every item was restored. One never to be sent SHALL instead add ` · Not sent: ` (` · Undo not sent: ` for an undo) and its reason. With none it SHALL read `Nothing to recover`. It SHALL survive relaunch.

#### Scenario: Just checked out
- **WHEN** the shopper opens `Recently cleared` right after a checkout of two items
- **THEN** the first entry reads `2 purchased · Sync pending`

#### Scenario: Left the home
- **WHEN** the shopper checked out two items offline and then left the home
- **THEN** the entry reads `2 purchased · Not sent: you left this Home`

#### Scenario: Reasons a checkout is not sent
- **WHEN** a checkout will never be sent
- **THEN** its reason reads `Home deleted`, `saved without access`, `you left this Home` or `access lost`, matching My purchases on iPhone
