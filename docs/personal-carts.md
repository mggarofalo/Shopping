# Personal carts

SHOPPING-103 adds account-bound private carts alongside the existing household demand list. [ADR 0002](architecture/0002-personal-carts.md) defines the authority, conflict and recovery contract. Local tests and simulator workflows establish application behavior; they do not establish live CloudKit sharing.

## Activation and retained local data

There is no separate setup step or Settings route. Personal carts are on whenever the app runs in account mode, that is with an iCloud home open; every account-mode store gets a personal cart service. A device-only home keeps the device-local In cart workflow (see the `legacy-cart` spec). A device-only home moves to iCloud through `Use iCloud` in its Home Settings, described below. No account or household is invented to mask an unavailable account or an empty import cache.

The real account provider obtains CloudKit account status and user record identity. A scoped digest supplies a stable same-account identity; it is not an authorization credential. Records, account cache and captured commands remain bound to that account and CloudKit environment. Observed account changes immediately invalidate command access, detach the old account stores, and preserve their files. A verified cached identity is usable when the provider observes a network failure; signed-out or restricted accounts do not become offline authority.

Earlier builds offered a whole-store copy of local groceries into the account store. No current screen starts it; the app only resumes such a copy when an earlier build's adoption journal (`HomeAdoptionJournal`) records one as interrupted. That copy uses Core Data’s persistent-store replacement API with an intermediate store and a durable source/account ledger, preserves the source, never replaces existing account data, and cannot silently migrate the source to another account. The original local cart flag does not establish an owner: its review entries are kept until explicit Claim as mine or Discard old cart status. Legacy recovery payloads remain retained and never become automatic personal checkout commands.

`Use iCloud` on a device-only home is a different copy (`RetainedHomeConversionService`) into a new iCloud home. It copies groceries without In cart status or clear history, so it creates no old cart review entries; the local home keeps its flags. The `Use iCloud` footer in Home Settings says so (SHOPPING-367).

## Storage and commands

V7 retains the released V1–V6 model versions. `PersonalCartRecord` is an unshared, account-bound immutable envelope with no relationships to the household graph. `HouseholdCartRecord` contains demand evidence, advisory presence and purchase/retraction envelopes associated only with its household. `LegacyCartReview` retains unattributed migration snapshots. These are physical representations of the logical records in ADR 0002.

`PersonalCartService` owns membership, independent optional quantities, captured checkout, recovery and outbox replay. The UI passes opaque entry/capture tokens and never supplies an authoritative shopper. Presence is read-only in the UI and untrusted at the household-share boundary. Another shopper’s purchase leaves the owner’s entry available with an explicit purchase notice and Remove or Buy anyway choice.

Checkout records a private intent before attempting a household receipt. Publication failures remain pending; retries reuse the logical operation ID. Demand fulfillment applies only to the exact captured occurrence and causal evidence. Newer edits and replacement occurrences survive delayed imports and undo. Private restore authority is separate from shared advisory receipt retractions.

The iPhone and the Watch run Checkout and Restore with deferred effects (SHOPPING-287). The command returns once its private intent is saved, which is ADR 0002's private save A. The household receipt or retraction (save B) and its completion marker (save C) are written afterwards by the checkout outbox: `PersonalCheckoutPublicationQueue` runs one coalesced pass after each command, and `resumePending()` retries at launch and after access recovery. Each receipt has a stable key, so a repeated pass never writes it twice. The command still reports `pendingPublication` when the household can't be updated now. That answer comes from local facts only: the durable access ledger and the last finished native verification (`homeEffectPublicationHeld`). The outbox makes the live share checks before it writes. Each history entry reads its publication as `published`, `pending` (waiting for the outbox) or `held`. Tests and fixtures that call the service directly default to `.immediate`, which publishes inline as before.

A household record can import before its payload, or without its identity yet (SHOPPING-285). The payload names the need it concerns, and a receipt's identity is a one-way digest of checkout and need. Until the payload arrives, the record concerns no need that can be determined. The cart, Checkout and Restore therefore read such a record as still in transit (`HouseholdImportReading.arrived`), which ADR 0002 already covers: a purchase notice that arrives after capture skips that entry until an explicit Buy anyway, and a demand edit that arrives later makes the conditional fulfillment inapplicable. The record never fails checkout of other needs. Household projections, such as grocery fulfillment, still read `.complete` and report the import as pending.

The iPhone uses value snapshots for its personal cart, purchase history and recovery. The grocery list excludes only the current shopper’s cart entries. Saved personal carts remain reachable when their household is no longer available; cleanup must not recreate that household.

## Configuration and evidence gates

The configured container is `iCloud.com.mggarofalo.shopping`. Both signed app identifiers need its CloudKit capability and matching provisioning profiles. Debug uses the Development account namespace; Release uses Production. Provisioning, server schema deployment and actual account/share behavior must be verified in SHOPPING-30 before any claim of household sharing. Never reset a production schema to make a migration pass. Audit shipped entitlements before migrating any real legacy managed graph; the source used by the local activation path must be known to be local-only.

Watch bootstrap and command integration are SHOPPING-121. SHOPPING-122 verifies a Series 11 cold launch, independent cloud import/publication and later phone convergence while the paired phone is powered off. Simulator fixtures do not satisfy those gates.

`ShoppingFast` owns production domain, account-provider and activation tests. `PersonalCartUITests` owns the personal-cart UI routes and explicit migration review; the [ownership ledger](test-ownership.md) lists their exact boundaries. Test/preview identities require explicit isolated fixtures and are never selected by normal launch.
