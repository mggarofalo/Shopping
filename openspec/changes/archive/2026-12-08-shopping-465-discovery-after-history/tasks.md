## 1. Discovery failures after a history pass

- [ ] 1.1 Add `refreshHomesAfterHistoryPass`, used by `consumeHistory`, which records a discovery failure without throwing while account failures still throw and retire the stores; add a bootstrap test where rediscovery after a history pass fails and the app stays ready with `homeDiscoveryFailed`
