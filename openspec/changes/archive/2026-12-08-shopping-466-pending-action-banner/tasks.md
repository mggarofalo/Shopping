## 1. Show pending requests everywhere

- [x] 1.1 Refactor: split `ShoppingActionDelivery` into the delivery task (tabs) and `ShoppingActionStatus` (banner, Cancel, alert), both still on the tabs; behaviour unchanged
- [x] 1.2 Move `ShoppingActionStatus` to `PersistenceRootView` and let it expire a pending request on its own; check the banner on the Loading Homes screen with the `#Preview`; a UI test is out of proportion (no fixture holds the app on Loading Homes with a request pending)
