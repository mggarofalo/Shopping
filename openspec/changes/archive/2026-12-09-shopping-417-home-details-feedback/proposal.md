## Why

Home details showed every command failure in one row at the bottom of the list, and all command progress in the Sharing section (SHOPPING-417). A failed resend, removal, leave or delete could report off screen, away from the button the user tapped.

## What Changes

- Each command's progress and failure show in the section holding its button: Invitations (invitation link and named-invitation commands), the Leave Home section, the deletion section (with `Delete Home` or `Check Deletion`), and Members (member removal).
- A command whose section is not shown reports in Members, which is always shown.
- Member refresh failures stay in the Sharing section, as before.

Out of scope: progress and failure copy, the invitation page, and the rename sheet, which keeps its own failure. No Core Data model version, migration or CloudKit schema change. iPhone app only.

## Capabilities

### Modified Capabilities

- `home-membership`: command feedback is placed beside the command.
- `home-lifecycle`: deletion failures appear in the deletion section.

## Impact

`Shopping/Views/HomeDetailsView.swift`, `Shopping/App/HomeActivity.swift`, and tests.
