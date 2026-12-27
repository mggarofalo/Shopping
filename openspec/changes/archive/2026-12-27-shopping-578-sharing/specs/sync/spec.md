## MODIFIED Requirements

### Requirement: Pull to refresh
With a Home in iCloud, pulling down on the list, In my cart or the catalog SHALL fetch the other members' changes now, show a refresh indicator until the fetch ends, and keep the current rows on screen meanwhile. With no connection, the pull SHALL end without changing the rows and SHALL say the Home could not be reached. A list that is on the phone only SHALL offer no pull to refresh.

#### Scenario: Pull
- **WHEN** Alex has added `Eggs` and I pull down on the list while online
- **THEN** `Eggs` appears when the refresh indicator finishes

#### Scenario: Pull with no connection
- **WHEN** I pull down on the list with no connection
- **THEN** the rows stay as they were and I am told the Home could not be reached

### Requirement: Sync trouble is stated plainly
When the app cannot sync because iCloud is signed out, the device is signed in to a different iCloud account than the one the Home was joined with, storage is full or access to the Home was lost, it SHALL say which in plain words in Settings, keep showing the data it has, and clear the message when the problem ends. It SHALL NOT present an alert or a sheet about it. While a different account is signed in the app SHALL send nothing to iCloud and fetch nothing from it.

#### Scenario: Signed out of iCloud
- **WHEN** I sign out of iCloud on my phone and open the app
- **THEN** my list is shown with no alert, and Settings says it cannot sync because iCloud is signed out

#### Scenario: Another account
- **WHEN** I sign in to a different iCloud account on my phone and open the app
- **THEN** Settings says which problem it is, the app still shows my list, and the other account's iCloud data is unchanged
