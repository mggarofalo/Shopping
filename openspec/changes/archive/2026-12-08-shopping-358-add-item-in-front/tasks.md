## 1. Hand off without asking when in front

- [x] 1.1 Refactor: move `Add item`'s unknown-name handoff into `AddGroceryIntent.handOff(_:appInFront:askToContinue:)`, still always asking; behaviour unchanged
- [x] 1.2 Queue the editor directly when the app is in front. Tests: in front, nothing is asked and the editor is queued; not in front, it asks and a declined question queues nothing; a pending request fails with `busy`
