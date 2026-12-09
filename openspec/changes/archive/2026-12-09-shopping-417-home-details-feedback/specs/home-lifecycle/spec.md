## MODIFIED Requirements

### Requirement: Deletion errors
Deletion failures SHALL appear in the deletion section (identifier `shopping.home.error`). When a confirmation fails and a deletion may have been recorded, the details SHALL show the failure with the recorded stage, or `Deletion needs attention.` when the check cannot tell, and `Check Deletion`, which retries the same command; `Delete Home` SHALL stay disabled meanwhile. A check that proves nothing was recorded SHALL clear the stage and `Check Deletion` and re-enable `Delete Home`.

#### Scenario: Error messages
- **WHEN** deletion is refused
- **THEN** the message includes `Only the owner can delete this home.`, `This home changed. Reopen Home Settings.`, `Sharing is still finishing. Try again shortly.`, `Deleting this home is still being confirmed.` or `This home couldn’t be deleted.`; iCloud and storage failures use the sharing error messages in home-membership, such as `iCloud is busy. Try again in a moment.`

#### Scenario: Home changed after confirmation was prepared
- **WHEN** an item is added to the home between tapping `Delete Home` and confirming
- **THEN** nothing is deleted or recorded, the details show `This home changed. Reopen Home Settings.` without `Deletion needs attention.` or `Check Deletion`, and `Delete Home` stays enabled

#### Scenario: Check proves nothing was recorded
- **WHEN** a refused confirmation could not be checked, the details show `Deletion needs attention.`, and `Check Deletion` then finds no recorded deletion
- **THEN** the details show `This home wasn’t deleted.` without `Deletion needs attention.` or `Check Deletion`, and `Delete Home` is enabled
