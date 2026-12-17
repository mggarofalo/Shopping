# need-identity-safety Specification

## Purpose

Covers how grocery needs stay safe when sync or imports leave ambiguous or duplicated records: identity checks that fail closed, duplicate active needs for one catalog item, and reconciliation of identical physical copies of one need. The normal need rules are in grocery-needs.

## Requirements

### Requirement: Ambiguous identities fail closed
Commands and projections SHALL refuse to act when a need, catalog item, store, person or clear operation ID is the all-zero UUID or matches more than one record. They SHALL report `invalidOccurrenceIdentity`, `invalidCatalogIdentity`, `invalidStoreIdentity`, `invalidPersonIdentity` or `invalidClearOperationIdentity` instead of writing to an arbitrary record.

#### Scenario: Duplicate occurrence ID
- **WHEN** two imported needs share one UUID and the user edits that need
- **THEN** the edit fails and neither copy changes

#### Scenario: Conflicting records in the editor
- **WHEN** a save fails with an ambiguous catalog or occurrence identity (an ambiguous store shows the store-unavailable message instead)
- **THEN** the editor says `This item has conflicting saved records. Your draft has been kept and nothing was changed.`

### Requirement: Identity exceptions
Exceptions: a one-time save naming a duplicated store SHALL fail with `scopeChanged`; catalog and store reads SHALL silently leave out records with the all-zero UUID.

#### Scenario: Identity exceptions
- **WHEN** a one-time save names a store whose ID matches two records
- **THEN** it fails with `scopeChanged`

### Requirement: Duplicate active needs are kept, not merged
When imports leave more than one active remembered need for the same catalog item and list, each with its own UUID, the app SHALL keep and show every one with its own quantity, notes, urgency and revision. Quantities SHALL NOT be summed and no candidate SHALL be changed automatically.

#### Scenario: Divergent duplicates
- **WHEN** two active `Milk` needs exist with quantities 2 and 3
- **THEN** both rows remain with quantities 2 and 3 across relaunch

### Requirement: Duplicate active needs block item-level commands
While an item has more than one active need, choosing it as a suggestion, adding it from Add to Groceries or Catalog, saving either need from the editor, or remembering a one-time need as that item SHALL fail with `activeRememberedNeedDuplicates` and change nothing. Removing either need SHALL still work.

#### Scenario: Editing a duplicate
- **WHEN** two active `Milk` needs exist and the user changes one's quantity and saves
- **THEN** nothing changes and the editor says `This item has conflicting saved records. Your draft has been kept and nothing was changed.`

#### Scenario: Removing a duplicate
- **WHEN** two active `Milk` needs exist and the user removes one
- **THEN** that need is cleared and the other stays on the list

### Requirement: Identical imported copies are reconciled
On the owner's private iCloud store, the app SHALL delete extra physical copies of a need that share one UUID, keeping the copy with the lowest CloudKit record name, when every attribute and relationship of the copies is equal and each copy has a distinct CloudKit record in one zone. Shared stores and the device-local store SHALL never delete copies this way, and their copies SHALL never leave a reconciliation pending.

#### Scenario: Identical copies
- **WHEN** two identical copies of `Tortilla Chips` are in one zone and sync has settled
- **THEN** one copy remains and Groceries loads again

#### Scenario: Copies still differ
- **WHEN** two copies of one need differ in notes
- **THEN** both copies are kept

#### Scenario: Copies in a shared store
- **WHEN** a participant's shared store holds two copies of one need and a CloudKit import completes
- **THEN** both copies are kept and no further history pass is requested for them

### Requirement: Reconciliation needs a resolved need
A copy SHALL be eligible only when its list is its home's grocery list in the same store, its urgency is `normal` or `urgent`, and it is either a remembered need whose catalog item belongs to that home or a one-time need with no catalog item. Copies with the all-zero UUID SHALL never be reconciled. Otherwise all copies SHALL be kept.

#### Scenario: Unresolved catalog item
- **WHEN** two identical copies of a remembered need exist but its catalog item has not arrived
- **THEN** both copies are kept

### Requirement: Reconciliation waits for settled sync
Copies SHALL be deleted only when, among the 200 most recent sync events for the store, the most recent import and the most recent export both finished successfully and both started after every copy's last recorded change. Missing history, missing or failed sync events, and running operations SHALL defer cleanup. The app SHALL retry at startup, after each persistent-history pass and after each successful sync.

#### Scenario: Sync not settled
- **WHEN** two identical copies exist but the latest export failed
- **THEN** both copies are kept until a later successful import and export

### Requirement: Reconciliation never blocks history
A reconciliation save refused by write permission, home deletion scope or a conflicting concurrent import SHALL roll back and leave the copies for a later pass, while ordinary history merging continues. An account change during reconciliation SHALL abort it without changes.

#### Scenario: Import wins the race
- **WHEN** an import changes one copy while reconciliation is saving
- **THEN** the import's change is kept, no copy is deleted, and later history still merges

### Requirement: Ambiguous needs are left out of the list read
The grocery projection SHALL leave out every outstanding active need that has the all-zero UUID or shares its UUID with another such need, and SHALL return the remaining needs, their store counts and the shareable store list. Commands on the ambiguous need SHALL still fail with `invalidOccurrenceIdentity`.

#### Scenario: Duplicate hidden, others listed
- **WHEN** two imported needs share one UUID and a third need is valid
- **THEN** the read returns only the third need and Groceries lists it

#### Scenario: Mutation stays strict
- **WHEN** the shopper edits the duplicated need
- **THEN** the edit fails with `invalidOccurrenceIdentity` and neither copy changes
