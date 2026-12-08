## 1. Account failure recovery

- [ ] 1.1 Add `PersistenceRecoveryPresentation` mapping a failure to its title and description, with unit tests for account and store failures
- [ ] 1.2 Record the device-local home available after an account-open failure and add the command that opens it and saves the retained route, with a bootstrap test that a signed-out relaunch can open the kept home and relaunch into it
- [ ] 1.3 Show the presentation and the `Open <home name>` action in `PersistenceRecoveryView`, and sign-in guidance on the account-unavailable root screen
