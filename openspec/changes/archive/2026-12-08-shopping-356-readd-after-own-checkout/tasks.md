## 1. Renew a grocery hidden by the shopper's own held checkout

- [x] 1.1 `NeedService`: one check for a grocery the household still counts but the shopper's own checkout hides, and one renewal (edit evidence, urgency, person) shared by `applyCatalogAdd` and `applyCatalogSuggestion`; `captureCatalogAdd` offers such a grocery as an add. Tests in `ParticipantOwnCheckoutTests`: catalog add and suggestion after a held checkout renew the same grocery, it returns to groceries, and the verified receipt does not fulfil it
