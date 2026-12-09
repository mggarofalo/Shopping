## MODIFIED Requirements

### Requirement: Buy anyway from the Cart item sheet
When a cart entry has a purchase notice, the `Cart item` sheet SHALL offer `Buy anyway`, which SHALL prepare a checkout of that single entry for the store selected in My cart (or all stores) and present the `Check out` sheet over the item sheet. `Buy anyway` SHALL be disabled while the entry's quantity change is pending or the checkout is being prepared; meanwhile `Done` SHALL be disabled and swipe-to-dismiss blocked.

#### Scenario: Buy anyway opens one capture
- **WHEN** `Granola` shows `Already purchased` in its item sheet and the user taps `Buy anyway`
- **THEN** the `Check out` sheet opens listing only `Granola`, with `Confirm` disabled

#### Scenario: After confirming Buy anyway
- **WHEN** the user confirms that checkout
- **THEN** the `Check out` sheet and the `Cart item` sheet both close, and My cart no longer lists `Granola`

#### Scenario: Cancelling Buy anyway
- **WHEN** the user cancels that `Check out` sheet
- **THEN** the `Cart item` sheet stays open
