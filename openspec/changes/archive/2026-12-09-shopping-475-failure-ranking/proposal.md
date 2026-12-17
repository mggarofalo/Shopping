## Why

Two places ranked the same CloudKit failure classes differently. Within one event (mixed partial errors, and the tie-break between events that started together) configuration beat account; across stores in `Sharing details`, account beat configuration. The same failures could be ranked differently on two screens (SHOPPING-475).

## What Changes

- One ranking, defined once on `CloudSyncStatus.Failure`: account, quota, permission, configuration, network, service, unknown. It is the order `Sharing details` already used: problems the user must fix first, then ones that retry on their own. (The choice of this order over the within-event one is the implementer's; the issue allowed either.)
- Within one event, mixed partial errors now resolve in that order, so account and quota beat configuration. Quota still beats network.
- The specs stop describing two orders.

No model or CloudKit schema change. The Watch reads the same status and follows the same ranking.

## Capabilities

### Modified Capabilities

- `cloud-sync-status`: mixed partial errors use the shared ranking.
- `sharing-status`: the iCloud failure notice names the shared ranking.
