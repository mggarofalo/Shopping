# Application persistence

The app uses a local SQLite database as its working copy. The normal development launch creates an empty household grocery list and no sample groceries. Preview fixtures use isolated stores. A disk or model-loading error stays visible with a retry action; the app never replaces a failed store with an empty database or an in-memory fallback.

## Schema and stored data

`Shopping.xcdatamodeld` retains V1–V6 and selects `ShoppingV7.xcdatamodel` as the current model. V7 stores private account/cart/checkout/lifecycle payloads in relationship-free `PersonalCartRecord` objects, shared demand/presence/purchase payloads in `HouseholdCartRecord`, and unattributed migration evidence in `LegacyCartReview`. Earlier model versions introduced the defaulted management revision counters; they remain part of V7. Managed classes remain handwritten. Attributes have defaults or are optional, relationships are optional and unordered with inverses, and delete rules preserve grocery data. UUID IDs are optional in storage because native Core Data does not supply UUID defaults. A custom managed-object accessor returns the existing invalid-ID sentinel when the primitive value is absent; reading an incomplete import never creates or persists an identity. Local creation assigns a fresh UUID, and commands reject invalid or ambiguous occurrence IDs. Catalog and store projections omit incomplete identities until they arrive; a placeholder store cannot make a grocery eligible at a shopping destination. Application commands validate the stronger household, purchase-rule and occurrence-identity requirements. The binary clear snapshot is optional because its payload may arrive after the operation; undo reports missing recovery data and leaves groceries unchanged until it is available.

The saved V1 SQLite fixture is the migration baseline. The schema suite opens that fixture through the current V7 model and verifies its recovery graph. It also checks the current entity set, defaults, optional identities and relationship rules. A model version label alone is not evidence of migration, and a failed migration must preserve the original store.

## Local and managed configurations

Local configuration omits CloudKit options and supports development without enrollment. Managed configuration uses `NSPersistentCloudKitContainer` with separate owner-private and participant-shared SQLite stores under one CloudKit container identifier. The same command service resolves an existing household's actual persistent store for its children. A new owner's household belongs in the private store; an invited household must wait for shared import rather than create a substitute household.

The managed permission policy checks whether the destination store permits inserts and whether existing records permit updates or deletion. A local cached object is not evidence that a revoked or read-only share remains writable. Commands validate changes before saving and roll back on failure.

Owner-side share association uses the supported existing-share API. Pending association is local bookkeeping, staged before the domain save and retried across interruption. Acknowledgement removes only the completed captured IDs, preserving groceries queued concurrently. Objects already in the intended share are handled idempotently. Association completion does not acknowledge cloud export. Participant-created children stay in the shared persistent store and related household graph. Actual participant zone assignment, owner additions after invitation, permissions and convergence still require [SHOPPING-30](https://plane.wallingford.me/dev/projects/b25c0cea-908f-4021-948f-434274ce2998/work-items/0d073ba9-ea40-4a49-b766-e19b12c354dc).

## Changes, history and recovery

SwiftUI views use fully configured, entity-name fetch requests so each request resolves against its supplied context. Avoid class-global entity inference: simultaneous preview models or a retried container can make the managed class ambiguous. Apple documents the [configured FetchRequest initializer](https://developer.apple.com/documentation/swiftui/fetchrequest).

Local command saves merge into the view context. The persistent-history consumer handles launch, foreground and remote-change triggers, consuming transactions separately for each persistent store. It merges on the view context's queue before advancing the stored checkpoint. Failed processing retains a replayable checkpoint; missing or invalid checkpoints lead to replay or refetch, never grocery deletion. History is not purged merely because the UI has consumed it.

Share metadata is separate from object history and needs its own permission/share refresh. A history token is a local checkpoint, not a server synchronization acknowledgement. There is no pull-to-refresh control or promise to force CloudKit scheduling.

Clear recovery remains part of the stored household graph. Reopening SQLite retains exact occurrence IDs, quantity, notes, urgency, one-time details, archive ownership and clear tokens. Neither history replay nor a failed store load can promote one-time groceries into the catalog.

Batch management confirmations capture the exact household and list scope, entity kind, intended action, selected IDs, and current entity revisions. Confirmation refetches only those captured IDs, skips newer or unavailable records, and rechecks Store and Catalog references before permanent deletion. Retried tokens cannot repeat successful writes because successful rows either no longer exist or have advanced revisions.

Adding from Catalog uses the same captured-command pattern. A `CatalogAddToken` records the exact item and active-need revisions plus household, list, and selected-store scope. Apply creates a normal-urgency remembered need with empty purchase notes (the catalog notes stay on the item), focuses an existing uncarted need without duplicating it, and renews a carted need only after the explicit Need again review. Archived, store-ineligible, missing, or newer records are reported and skipped.

The ID accessor follows Apple’s [custom managed-object storage access guidance](https://developer.apple.com/documentation/coredata/nsmanagedobject/primitivevalue(forkey:)).

See [ADR 0001](architecture/0001-managed-household-persistence.md), [ADR 0002](architecture/0002-personal-carts.md), and the [active-home lifecycle](architecture/active-home-lifecycle.md) for storage, private-cart authority and selection boundaries. The store roles, permission APIs and per-store history design follow [Apple's sharing sample](https://developer.apple.com/documentation/coredata/sharing-core-data-objects-between-icloud-users); model evolution follows [Apple's migration guidance](https://developer.apple.com/documentation/coredata/migrating-your-data-model-automatically).
