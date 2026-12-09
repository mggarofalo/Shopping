## ADDED Requirements

### Requirement: My cart removal haptic
Removing an entry from My cart, by swipe, VoiceOver action or the `Cart item` sheet's `Remove from my cart`, SHALL play a light haptic once the removal is saved, as removing from the cart on Groceries does. A failed removal SHALL play none.

#### Scenario: Swipe to remove
- **WHEN** the user swipes `Granola` out of My cart and the removal saves
- **THEN** the device plays a light haptic
