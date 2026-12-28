# The CloudKit schema

This is every record type and field the app writes to iCloud, for review before anyone deploys it. TestFlight builds use CloudKit's Production environment. Production accepts new record types and new fields and never lets one go, so a field deployed by mistake stays for good.

- **Container:** `iCloud.com.mggarofalo.milkandbananas`.
- **Where the records live:** one zone, `Home`, in the owner's private database. The zone is shared whole with one zone-wide share. A member reads and writes the same records through their shared database.
- **The schema file:** [`cloudkit/schema.ckdb`](../cloudkit/schema.ckdb). It is generated from the field table in `Packages/ShoppingKit/Sources/ShoppingSync/Schema.swift`. A package test fails if the file, this document and the code disagree.
- **Not deployed.** Nobody has imported this schema into any environment, and no code here has talked to iCloud. "Before deploying" below is the sequence.

## Rules the schema follows

- **The app chooses every record name.** Two phones that create `Oat milk` offline both write `item-oat%20milk`, so there is one record and no merge job.
- **References are record names held as text,** not CloudKit references. A reference to a record that is gone is tolerated: a missing store shows as "Unknown store".
- **No field is indexed.** The app never queries. It reads the zone's changes through `CKSyncEngine`.
- **No value means the default.** Empty text and an empty list are stored as no value. A record with no `note` has an empty note; an item with no `storeRefs` is Any store.
- **No permissions are granted.** `GRANT` lines apply to the public database, which the app does not use.

## Record names

| Type | Record name | Example |
| --- | --- | --- |
| `Home` | `home`. There is one. | `home` |
| `Member` | The owner: `member-` and the owner's iCloud user record name. An invited member: `member-` and 8 random characters, chosen when they are invited. | `member-_0a1b…`, `member-3f9c2a71` |
| `Store`, `Category`, `Person` | The kind, then the name at creation: lower case, percent-encoded. | `store-whole%20foods` |
| `Item` | `item-` and the name at creation. A one-time item is `once-` and a random id. | `item-oat%20milk` |
| `CartEntry` | `cart-`, the item's record name, the member's record name. | `cart-item-milk-member-3f9c2a71` |

A name already taken on the device gets a random suffix. A name is cut at 200 characters and ends with a hash of the whole name. A cart entry whose name would pass CloudKit's 255 characters is named `cart-`, the member, and a hash of the item.

## Fields

"Who writes it" names the action in the app. Any member's phone may write any field: CloudKit gives every participant of the share the same write access, and the app promises nothing stronger (see "Editing someone else's cart" in `decisions.md`).

| Field | Type | Who writes it | Why it exists |
| --- | --- | --- | --- |
| `Home.name` | STRING | The owner, when creating the Home. | The Home's name in Settings. |
| `Member.name` | STRING | Whoever invites the member types it. The owner's own is given when the Home is created. | The name shown in the member list, in "in Alex's cart" and in "Already purchased by Alex". The app stores no name from iCloud. |
| `Member.participantID` | STRING | The inviter's phone, when it makes the one-time link. | Ties the invitation to the share participant made for it. The joiner's phone uses it to find which invited member it is. Cancel and Remove use it to find the participant to take off the share. |
| `Member.userID` | STRING | The member's own phone, once, when it joins. | The member's iCloud user record name. It is how each of a person's devices finds which member is "me", so a cart follows its shopper to their Watch. It is also how the member list tells joined from invited, and how a Restore notice names who made a change. |
| `Store.name` | STRING | Settings: add or rename a store. | The store's name. |
| `Store.order` | INT64 | Settings: add or reorder. | The store's place in Settings order. |
| `Category.name` | STRING | Settings: add or rename a category. | The category's name. |
| `Category.order` | INT64 | Settings: add or reorder. | The order of sections on the list and in the cart. |
| `Person.name` | STRING | Settings: add or rename a person. | The person an item can be listed for. |
| `Person.order` | INT64 | Settings: add or reorder. | The person's place in Settings order. |
| `Item.name` | STRING | Creating or editing an item. | The item's name. |
| `Item.categoryRef` | STRING | Creating or editing an item. | The category's record name. None is Uncategorized. |
| `Item.storeRefs` | LIST<STRING> | Creating or editing an item. | The stores the household buys it at. None is Any store, one is Only buy here, several are Can buy here. |
| `Item.note` | STRING | Editing an item. | The note that stays with the catalog item. |
| `Item.oneTime` | INT64 | Adding a one-time item (1); promoting it to the catalog (0). | Keeps a one-time item out of the catalog. 0 or 1. |
| `Item.listingID` | STRING | Listing the item writes a new random id. Removing it or checking it out clears it. | The item is on the list exactly when this has a value. A cart entry holds the id it was carted under, which is how the app knows an item was bought since. |
| `Item.quantity` | INT64 | Editing the listed item. Cleared with the listing. | The quantity for this stay on the list, 1 to 99. |
| `Item.listNote` | STRING | Editing the listed item. Cleared with the listing. | The note for this stay on the list. |
| `Item.personRef` | STRING | Editing the listed item. Cleared with the listing. | The person this listing is for. |
| `Item.purchasedAt` | TIMESTAMP | Checkout. The next checkout overwrites it. | One-time items are deleted 7 days after this. |
| `Item.purchasedBy` | STRING | Checkout: the buyer's member record name. The next checkout overwrites it. | The name in "Already purchased by…". Shown nowhere else. |
| `CartEntry.itemRef` | STRING | Carting an item. | The item in the cart. |
| `CartEntry.memberRef` | STRING | Carting an item. | Whose cart it is. |
| `CartEntry.listingID` | STRING | Carting; "Buy anyway" rewrites it. | The listing that was carted. When the item's `listingID` differs, the entry shows "Already purchased by…". |

## What the design's appendix had that this leaves out

- **`Item.onList`.** An item is on the list exactly when it has a `listingID`. A second field could disagree with the first.
- **`Item.storeRule`.** `ShoppingCore` has no such value. The number of `storeRefs` says it: none, one, or several.
- **`Member.joinedAt`.** Nothing shows when someone joined. "Joined" is "has a `userID`".
- **`Item.addedAt` and `CartEntry.cartedAt`.** Nothing reads when an item was listed or carted, and no spec shows it. The schema review (SHOPPING-577) found them unused; SHOPPING-578 removed them from the records and from the phone's file before anything was deployed.
- **A member named by iCloud user ID.** An invited member needs a record, and a cart, before they have joined, so only the owner's record is named that way. The user ID is the field `Member.userID`.

Each of these can be added later if a need appears.

## What is not in iCloud

Each device keeps these in its own `home.json`: its last 20 changes (for Undo and for Restore), the Restore notices, which records it has not sent yet, CloudKit's bookkeeping for each record, and the sync engine's state. The selected store is in the device's settings.

## Before deploying

Five steps. The order matters: the file is imported before any app runs, so that saving a record does not create a field with a type CloudKit guessed. The file also names CloudKit's own two types, `Users` and `cloudkit.share`, as Development exports them. The schema review (SHOPPING-577) had the app run once against Development before the deploy, because `cloudkit.share` was reported to appear in a schema only after a share had been saved there (Apple's developer forum, thread 841618, not verified). That run is no longer a step: the owner will not sign a simulator in to iCloud, and importing the file with the `cloudkit.share` block put the type in Development without any app running.

`cktool` is `xcrun cktool`, and every command takes `--team-id 649367BDD4 --container-id iCloud.com.mggarofalo.milkandbananas`.

1. **The owner saves a management token** ([apple-account.md](apple-account.md), step 2). Nothing below works without it.
2. **An agent exports, validates and imports.** `cktool export-schema --environment development` first: a system type it shows (`Users`, `cloudkit.share`) goes in the schema file as the export prints it, and `Schema.schemaFile` emits it, so the test that ties the file to the code still passes. Then `cktool validate-schema --environment development --file cloudkit/schema.ckdb` and `cktool import-schema --environment development --validate --file cloudkit/schema.ckdb`. Done by the orchestrator on 2026-12-28: the export showed `Users`; the file with that block validated, was imported, and the export afterwards showed the seven types and `Users`; the file with the `cloudkit.share` block was then imported the same way. Both blocks are in the file and in `Schema.schemaFile` (SHOPPING-580).
3. **An agent exports Development again and compares it with the file.** Expected: the file's seven types, `cloudkit.share` and `Users`, and nothing else.
4. **The owner deploys.** CloudKit Console → the container → Deploy Schema Changes → read the list → Deploy. This is the step that cannot be undone.
5. **An agent checks Production.** `cktool export-schema --environment production`, compared with the export of step 3.

Without the run, nothing has saved a record to Development before the deploy. What ties the file to what the app writes is the package test that compares the file with `Schema.schemaFile`, the text generated from the field table the app saves with. The first records the app really saves go to Production, from the owner's phone.

### The run against Development

Not a required step; kept for anyone who can sign a simulator in to iCloud. A Debug build run from Xcode or `xcodebuild` uses the Development environment; only the App Store export moves an app to Production. A simulator build needs no provisioning profile: Xcode signs it for local running and puts the entitlements of `Config/App.entitlements` in the binary. The usual test command passes `CODE_SIGNING_ALLOWED=NO`, which leaves them out, so this run does not pass it.

1. An agent makes a simulator and opens it: `xcrun simctl create Shopping-schema "iPhone 18 Pro"`, `xcrun simctl boot <id>`, `open -a Simulator`.
2. The owner signs that simulator in to iCloud: Settings → Apple Account. Apple's page "Enabling CloudKit in your app" says to "enter your iCloud account credentials on a simulator" before running the app. Two-factor sign-in needs a person.
3. An agent runs the app's own screens against iCloud, with the real `CloudHome`:

   ```bash
   TEST_RUNNER_CLOUDKIT_DEVELOPMENT=1 xcodebuild test -project Shopping.xcodeproj -scheme Shopping \
       -destination 'platform=iOS Simulator,id=<id>' -only-testing:UITests/DevelopmentCloudRun DEVELOPMENT_TEAM=649367BDD4
   ```

   `UITests/DevelopmentCloudRun.swift` adds an item, creates the Home as `Owner`, invites a guest and waits for the share sheet with the link. Without the variable it is skipped, so CI never runs it. If it fails it prints what the app said.
4. The agent saves the app's log for the report: `xcrun simctl spawn <id> log show --last 10m --predicate 'subsystem == "com.mggarofalo.milkandbananas"'`. The lines of category `sync` show the zone, the share and each record sent.
5. Afterwards the owner may sign the simulator out, and the agent deletes it. The Development data can be cleared in the Console with Reset Environment; before the first deploy that also deletes the record types, so do it only before step 2 or after the deploy.

`DEVELOPMENT_TEAM` puts the team in the app's identifier; without it a simulator build is signed as `FAKETEAMID.com.mggarofalo.milkandbananas`.

Checked for this section, on a simulator with no iCloud account (SHOPPING-578): the build is signed "to run locally" with no profile and carries the container, CloudKit, `aps-environment` and one-time-link entitlements; the app registers for remote notifications, which a build made with `CODE_SIGNING_ALLOWED=NO` cannot; and the run reaches CloudKit, which answers "No iCloud account is configured", shown by the app as "This iPhone is not signed in to iCloud." Not checked: the run with an account, and that a simulator build's records land in Development and not Production.

## Checked and not checked

Checked in the iOS 27.3 SDK's headers or in Apple's documentation:

- The schema language's type names and that system fields need not be listed (the page "Integrating a Text-Based Schema into Your Workflow").
- A record name is at most 255 ASCII characters (`CKRecordID.h`).
- A zone-wide share has the record name `CKRecordNameZoneWideShare`, and a participant who deletes the share is removed from it (`CKShare.h`).
- A one-time link lets its receiver "claim the associated participantID" (`CKShare.h`).

Not checked, because nothing has run against iCloud:

- That `Member.userID`, read from `CKContainer.userRecordID()` on the member's phone, equals the user name CloudKit reports as a record's last modifier on another member's phone, and equals the zone's owner name that a member sees. If the first fails, Restore notices say "Someone". If the second fails, a member's phone cannot mark the owner in the member list, and a field `Home.ownerRef` would be added.
- That the participant ID a joiner sees after accepting equals the one stored when the link was made. If not, the joiner picks their name from "Which one are you?".
- How CloudKit rounds a date. The merge rule treats two dates within 2 milliseconds as the same.
