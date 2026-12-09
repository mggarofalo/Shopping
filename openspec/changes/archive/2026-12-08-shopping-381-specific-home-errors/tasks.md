## 1. Specific home errors

- [ ] 1.1 Replace the pending-invitation `NSError` in `selectHome` with a typed `HomeChoiceError` (behaviour unchanged)
- [ ] 1.2 Add `HomeSharingErrorPresentation.appMessage(_:)` covering the existing app errors plus adoption, copy and creation journal failures and `HomeChoiceError`, use it from `message(_:)` and from the Homes sheet's open and create failures, with unit tests
