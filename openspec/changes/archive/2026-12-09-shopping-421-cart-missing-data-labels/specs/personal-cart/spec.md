## MODIFIED Requirements

### Requirement: Unreadable household projection
If the household projection cannot be read, the cart SHALL still show its private entries with their saved details. Because their requests' state is unknown, entries SHALL NOT read `The original request is no longer available. Your cart entry is saved.`; they show no notices and cannot be checked out (`This item is no longer available. Your saved cart is retained.`).

#### Scenario: Unreadable household projection
- **WHEN** the household records cannot be read
- **THEN** My cart lists my entries, and an entry's `Cart item` sheet shows its title and notes without saying the request is gone
