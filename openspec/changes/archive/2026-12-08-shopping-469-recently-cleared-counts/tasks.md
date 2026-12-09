## 1. Record only what was cleared

- [x] 1.1 `clearCarted(using:)`: clear first, then record the operation only when something was cleared, storing the token narrowed to the cleared groceries; accept a replay whose stored token is that narrowing of the confirmed token. Tests: empty clear records no operation, partial clear stores only cleared IDs, replays stay idempotent, a different capture with the same ID still fails
- [x] 1.2 Clear carted toast offers `Undo` only when something was cleared
