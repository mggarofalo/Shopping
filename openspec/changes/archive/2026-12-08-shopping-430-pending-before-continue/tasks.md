## 1. Check for a pending request before asking

- [x] 1.1 The pre-question check (`ShoppingActionRouter.rejectRepeatedCreation`) also fails with `busy` when another request is pending, after the repeated-name check. Tests: the router refuses with `busy` while another request is pending; `Add item` with the app not in front fails without asking
