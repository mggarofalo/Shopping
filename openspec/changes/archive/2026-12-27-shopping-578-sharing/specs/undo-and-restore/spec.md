## MODIFIED Requirements

### Requirement: Notice when my change was replaced
When another member's change replaces a value I set in one of my recent changes, the app SHALL show a notice at the top of the list naming the member, the item and what was not kept, with a `Restore` action. The notice SHALL stay until I dismiss it or use `Restore`.

#### Scenario: Offline edit loses
- **WHEN** I set `Milk` to quantity 3 while offline, Alex sets it to 1, and my phone syncs with Alex's value winning
- **THEN** the top of my list shows a notice that Alex changed `Milk` and my quantity was not kept, with `Restore`

#### Scenario: Notice stays
- **WHEN** the notice appears and I keep using the app without touching it
- **THEN** it is still shown after I switch screens and after a relaunch
