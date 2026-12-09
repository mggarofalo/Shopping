# Grocery domain model

This document describes the local model as it grows toward the shared MVP. The [architecture decision](architecture/0001-managed-household-persistence.md) defines the managed CloudKit direction and separates local evidence from the required live two-account proof. The app runs on a disk-backed Core Data store with the Groceries, Catalog and Settings screens, personal carts and the Watch app; commands also run through isolated SQLite tests. The [architecture decisions](architecture/) live in `docs/architecture/`. Where this document and the OpenSpec specs in `openspec/specs/` disagree, the specs describe the app.

## Household metadata — SHOPPING-23

A household owns its grocery list, reusable catalog, stores, and optional categories. Relationships are optional in storage for incomplete imports, but local writes must resolve valid household membership. Related objects must also belong to the same persistent store; sharing permissions and actual share-zone association are additional responsibilities of the later container/sharing work.

Stores and categories have stable UUIDs, trimmed nonblank names, and explicit display order. Ordering uses the UUID as a final tie-breaker so equal positions do not jump between fetches. A display name is not identity; similarly named stores or categories are not silently merged.

Archiving a store preserves its catalog relationships and every grocery occurrence. Only active stores count when determining current purchase availability. A Costco-only grocery whose store is archived has no active eligible store: it remains in All without a warning label, and must not become available at another retailer. Restoring Costco restores the remembered purchase eligibility without recreating the relationship. Any store continues to mean eligible at any active selected store. No explicit stores implies Any store, even when the stored Boolean is false; an archived-only nonempty set does not.

Removing a category uncategorizes its catalog items and one-time needs. It does not remove the items, their store purchase rules, or their grocery needs. No category setup is required, and there are no cascading deletes from metadata into groceries.

## Catalog and purchase filters — SHOPPING-22

A catalog item retains its name, general notes, optional category, explicit store memberships and Any store setting between purchases. Names are trimmed and must not be blank. Case and whitespace normalization can suggest existing names; it does not merge distinct brands/sizes or impose distributed uniqueness. Current grocery urgency belongs to a need, not the catalog.

Catalog archival removes an item from the reusable catalog and suggestions, while its existing active grocery demand keeps its identity and retained buying rules. Archiving a catalog entry must not make an existing grocery disappear from a store where it is otherwise eligible. An archived catalog ID cannot create new grocery demand, although an existing active need remains accessible. A purchase-rule edit changes the same need's filtered presentation; it must not change quantity, carted state, or create a store-specific copy.

For an active selected store S and the explicit active store set T:

| Rule | Match |
|---|---|
| Available at S | Any store, or S is in T. |
| Only buy here | Not Any store, and T contains only S. |
| Can buy here | Available, but not Only buy here. |
| No active destination | Explicit restrictions exist but T is empty. Remains visible in All without a warning label. |
| Includes stores I | I is empty, or at least one included store is in T. |
| Excludes stores E | None of the excluded stores is in T. |

Apply selected-store eligibility first. Include stores, Exclude stores, text, category and other optional filters combine with AND and can only narrow the result. Exclusion wins if the same store is included and excluded. Any store establishes availability without inventing explicit memberships: an unrestricted Any-store item can match Excludes Costco while still being available at Costco. Archived store memberships remain stored but are excluded from T, and an archived selected store is not a shopping destination.

Both catalog rows and one-time grocery rows use the same purchase-rule inputs. A missing catalog reference never means Any store. All catalog contains non-archived reusable items; All groceries contains active needs, including one-time and unresolved rows. Suggestions only use reusable catalog data.

New catalog and one-time commands accept no stores as Any store. Adding the first store in the editor restricts the item; removing the last returns to Any store. Explicit Any store may coexist with saved store choices. An archived-only restriction remains recoverable without becoming unrestricted. Restoring an archived store revives the same saved relationship; it does not create new buying preferences.

## Current grocery needs — SHOPPING-21

The `grocery-needs`, `need-identity-safety`, `personal-cart` and `legacy-cart` specs own these rules; this is a summary.

Each need has a stable occurrence UUID, an optional quantity (unset, or a whole number from 1 through 99), purchase notes, an optional person and Normal or Urgent urgency. A new need starts Normal unless its creation path asks for Urgent; focusing an existing need never changes its urgency. Removing a need archives the occurrence for recovery; it never deletes catalog knowledge or changes purchase eligibility.

Cart state is not a field of the shared need once personal carts are set up: cart membership and cart quantity belong to the shopper's private graph, and the household sees only advisory presence (ADR 0002). Before setup, a legacy cart flag on the shared need marks it carted on that device; that flag is never read as ownership.

An add from a catalog item with no active need creates a new occurrence with the item's current purchase rules; the exact defaults for each path (quantity, notes, person, urgency) are in `grocery-needs`. An item with an active need is focused instead, without changing it. An older captured clear cannot target a new occurrence's UUID.

One-time groceries have their own name, category and store rules, plus the same quantity, notes and urgency fields as other needs. Their catalog relationship is absent, and an explicit persisted lifecycle marker distinguishes them from a remembered need whose catalog relationship has not arrived. Incomplete imported rows remain recoverable and unavailable in store views until their purchase rules resolve; they cannot masquerade as one-time groceries or be promoted accidentally. Equal names do not merge occurrences. Only explicit remembering may create or link a catalog entry, after validating the chosen match and any existing active demand.

Clearing and checkout capture exact occurrence IDs and revisions, skip rows that changed, and never widen the captured set on retry. Undo can restore an unchanged occurrence after relaunch, including a one-time need with all its details; it never overwrites a newer edit or restores a second active occurrence for a remembered item. Recovery does not make a one-time item a future suggestion.

Concurrent imports can leave several active remembered needs for one catalog item and list, grouped by catalog UUID, never by name. The app keeps and shows each with its own quantity, notes, urgency and revision; quantities are not summed. While duplicates exist, item-level commands (suggestion, Add to Groceries, Catalog add, saving either need, remembering a one-time need as that item) fail with `activeRememberedNeedDuplicates` and change nothing; removing either need still works. Zero or duplicated occurrence identities cause a typed validation error instead of a write to an arbitrary occurrence.

## Persistence — SHOPPING-20

The [persistence guide](persistence.md) describes the initial versioned application schema, saved-data fixture, persistent history consumption, store routing and recovery. V1 is the first production schema; a later version must prove migration from the retained fixture. A clear operation’s binary snapshot is optional in storage for incomplete imports, but undo requires the payload and makes no changes while it is missing.
