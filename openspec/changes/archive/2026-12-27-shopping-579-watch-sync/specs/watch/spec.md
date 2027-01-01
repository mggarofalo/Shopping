## ADDED Requirements

### Requirement: Comes with the iPhone app
The Watch app SHALL be part of the iPhone app's build, so installing the iPhone app makes the Watch app available on the paired Watch with nothing bought or set up separately.

#### Scenario: One build
- **WHEN** I install a build of the iPhone app from TestFlight
- **THEN** the same build's Watch app can be installed on my paired Watch

### Requirement: My cart on the Watch
The Watch SHALL NOT ask which member I am. Once the Home knows which member my iCloud account is, the Watch's cart SHALL be that member's cart, the same one my iPhone shows.

#### Scenario: Same cart as my iPhone
- **WHEN** I cart `Milk` on my iPhone and then open the Watch app online
- **THEN** `Milk` is in my cart on the Watch

## MODIFIED Requirements

### Requirement: Needs a Home from the iPhone
With no Home, the Watch app SHALL say to set up on the iPhone and SHALL offer nothing else. The Watch SHALL NOT create a Home, invite, remove a member or leave. Each time the Watch app becomes active with no Home, it SHALL look for the Home my iCloud account owns or has joined, and SHALL show it once found, with nothing for me to do on the Watch. When my account is no longer in the Home, the Watch SHALL go back to saying to set up on the iPhone.

#### Scenario: No Home
- **WHEN** I open the Watch app before creating or joining a Home
- **THEN** it tells me to set up on the iPhone

#### Scenario: Home appears
- **WHEN** I then create a Home on my iPhone and open the Watch app while it is online
- **THEN** the Watch shows that Home's list

#### Scenario: A member's Watch
- **WHEN** I join Alex's Home on my iPhone and open the Watch app while it is online
- **THEN** the Watch shows Alex's Home's list

#### Scenario: Not signed in
- **WHEN** I open the Watch app with no Home while iCloud is signed out or out of reach
- **THEN** it tells me to set up on the iPhone and shows no error

#### Scenario: Removed from the Home
- **WHEN** the owner removes me and I then open the Watch app online
- **THEN** the Watch tells me to set up on the iPhone
