# Design

Approved by the user on 2026-12-25 ("Approve, start the spike"). The product is in [brief.md](brief.md), the user's words are in [decisions.md](decisions.md), and required behaviour is in `openspec/specs/`. This document is the mechanism. Where it and a spec disagree, the spec wins and this document is corrected.

## 1. The decision

Rebuild the same product as a current-state app: one Home, plain records, last-writer-wins, a short undo list on each device, and no purchase history. List state lives on the item; there is no separate "need" record. Sync uses CKSyncEngine with records the app names itself, one zone shared whole, and one local JSON file. The app uses a new CloudKit container and brings the data over with a manual export file from one last old-app build.

The first-week spike does not choose between two sync designs. It tries to break the chosen one against five stated criteria. Mirrored Core Data is the fallback only if one fails. Nothing else is built to fit both.

## 2. Model

Seven record types, all in one CloudKit zone: `Home`, `Member`, `Store`, `Category`, `Person`, `Item`, `CartEntry`. Fields are in the appendix.

- **An item carries its own list state:** `onList`, quantity, note, person, a `listingID` that changes each time it is listed, and `purchasedAt` and `purchasedBy`. An item is on the list or it is not, so "one active entry per catalog item" needs no rule to defend it. A listed item whose catalog item is missing cannot exist.
- **One function lists an item** and writes every list field fresh. That is how quantity and person stay off the catalog.
- **A one-time item** is an item with `oneTime` set, hidden from the catalog. Promoting it clears the flag. One-time items are deleted 7 days after purchase, so nothing grows with purchases.
- **Record names are chosen by the app:** `item-<normalized name at creation>`, `store-…`, `category-…`, `person-…`, `cart-<item>-<member>`, `home`, `member-<the owner's iCloud user ID>` for the owner and `member-<random>` for someone invited, who needs a record before they have joined. Two phones that create "Oat milk" offline write the same record, so there is one. One-time items get a random name. No merge-duplicates job exists. The fields are in [sync-schema.md](sync-schema.md).
- **Accepted edge:** rename "Milk" to "Oat milk", then create "Milk" again. The app sees the name is taken locally and uses a random suffix. If two phones do this offline at the same moment, last-writer-wins applies and undo repairs it.
- **Cart:** my entry is stale when the item is off the list or its `listingID` differs. That is the "Already purchased by…" notice.
- **Checkout,** one batch: set `onList = false`, stamp who and when, delete my cart entries, record before-values for undo.
- **Purchase stamp.** `purchasedAt` and `purchasedBy` are two fields that the next checkout overwrites. They are shown only in the Already purchased notice and never listed.
- **References** are record-name strings. A missing store shows as "Unknown store" and stays a restriction. A store or category in use cannot be deleted until its items are moved, so there are no archive flags.

## 3. Sync

- **CKSyncEngine,** one engine for the database that holds the Home: the owner's private database, or a member's shared database.
- **One local file,** `home.json`, holds the records, what has not been sent, the server's bookkeeping for each record and the engine's saved state, written atomically. It is not Core Data. The file, not the engine, is the record of what is unsent: the engine's queue is rebuilt from it at launch and after an account change.
- **Writes** change memory first, then the file, then queue for the engine. A change is handed to the engine only once it is on disk, and records to send are read from what is on disk, so a change rolled back after a failed save is never sent.
- **Merge rule:** for each record it has changed and not sent, a device keeps the server's copy its changes were made against. Whenever a newer server copy arrives (fetched, acknowledged, or returned with a rejected save) the device starts from that copy and puts on top the fields that differ between the kept copy and its own. Edits to different fields both survive, and on the same field the later arrival wins. A listing moves as one: a detail goes only onto the listing it was written for, so an edit never puts a purchased item back on the list; a removal or checkout applies only while the server still has that listing; and when both phones list an item the server's listing stays and my cart entry is pointed at it. The rule is `JSONValue.merged` in `ShoppingCore`, with the cases in `SyncTests`.
- **Restore.** Each device keeps its last 20 actions in the same local file as the records, each with the before and after values of the records it touched. Undo writes the before-values back as a new edit; the app offers it only for a checkout, in the cart, until the next change or until the shopper leaves the cart (SHOPPING-568). The list is kept for every change because Restore and the rollback of a failed save read it. When a fetched change replaces a value I set in one of those actions, the app shows a notice that stays until dismissed: "Alex changed Milk; your quantity wasn't kept · Restore". Restore applies mine again. The comparison is needed because a rejected save reaches only the device that uploads second. If my edit uploads first and Alex's overwrites it later, my device gets no error, only a changed record.
- **Pull-to-refresh** and every return to the foreground call the engine's fetch.
- **Budget:** the sync target stays under 1,000 lines. Going over triggers the escalation rule in `AGENTS.md`.

## 4. Install and import

- **New CloudKit container.** Its identifier is to be decided in SHOPPING-553. The old container (`iCloud.com.mggarofalo.shopping`) stays untouched as the backup. The engine syncs a whole database, so sharing the old container would make it fetch the old app's zones.
- **New bundle ID,** to be decided in SHOPPING-553, so both apps can be installed side by side during the trial. It is permanent: the user chose to keep it at cutover, and the old app is deleted by hand.
- **Minimum iOS 26 and watchOS 26,** confirmed by the user. No Objective-C bridge and no availability checks.
- **Display name:** Milk & Bananas. The icon and accent colours are in `App/Assets.xcassets` and `Watch/Assets.xcassets`.
- **Import.** One last old-app build adds Settings → "Export for the new app". It shares one JSON file: stores, categories, people, items with rules, and the current list as the old app computes it. Stores archived in the old app are exported as ordinary stores, so their restrictions stay restrictions. The new app's Import reads the file through a file picker. Until cutover, Import replaces the Home's contents and keeps its members, so the trial can be refreshed from the old app. That button is deleted at cutover. The file format is also the fixture format for previews and UI tests.
- **Only the owner's phone needs the export build.** It must be a Release build. Debug builds of the old app point at CloudKit's Development environment and must not be run over the live store.
- **What the import depends on.** The old app's 1.6.10 upload failed on 23 Dec in the release scripts' step "Choose unused build number" ("Source build is not available to its tester groups"). The export needs either that check fixed or bypassed once, or a Release build installed directly on the owner's phone. It blocks M1's exit, not M0.

## 5. Sharing

- **Create Home:** make the zone, then send the Home on the device into it: every record is queued, and the device's stand-in member becomes the owner's `Member`. The zone-wide share, with public permission none, is made the first time someone is invited.
- **Invite,** by the owner only, because CloudKit lets only the owner or an administrator change a share's participants: type a name. The app adds a one-time-link participant, writes a pending `Member` with that name and the participant ID, and opens the share sheet with the link.
- **A second device.** An account has one Home, and every device signed in to it comes to that Home with nothing asked. While the device has none, the iPhone app (which is also the iPad's) calls `findHome()` once iCloud is attached, after the launch read (`App/Sharing/Invitations.swift`), and `refresh()`, which looks while there is no Home, at each return to the foreground (`App/RootView.swift`). Neither holds up a frame, and a failure is only in the log. A Home that was already in iCloud is adopted the way a joiner's is, whoever owns it: nothing is sent until the first fetch has finished (`SyncState.joining`), what the device held is merged by the joiner's rule below, and the member that carries the account's iCloud user is me. `Create Home` looks first too (`HomeCloud.locate`, then `create` only when there is none), so it cannot make a second Home.
- **Join:** the system hands the app the share; the app accepts it, fetches, and claims the pending `Member` whose participant ID it joined as, or the only one pending. Otherwise the joiner picks from "Which one are you?". Claiming writes the joiner's iCloud user ID on the `Member`; that field is how each of a person's devices finds its member. What the joiner's phone already held is merged into the Home by the owner's rule ("merge (deduplicate names and merge store arrays, drop their category)", and of its last part "when merging items use the target category and ignore the source category. new categories can be added (but with a warning)"). A record both sides made keeps the Home's values, an item's category among them, with an item's stores those of both (`JSONValue.merged`). A joining phone sends nothing until its first fetch has finished (`SyncState.joining`), so the categories still unsent then are the ones the Home lacked: they are put after the Home's own, and one notice at the top of the joiner's list names them (`Home.arrived`).
- **Members:** the `Member` records. Names are the typed ones; a pending one-time participant has no name of its own, and Apple's entitlement terms say the app "may not store end user information".
- **Leave:** a member deletes their `Member` and cart, then deletes the share from their shared database, which removes only them. The owner can remove a member. There is no Delete Home. When the zone disappears from a member's device the Home goes from that device; on the owner's it stays, on the device only.
- **Screens.** All of it is in Settings (`App/Settings/SharingSection.swift`). With no Home in iCloud: Create Home, a pushed form with the Home's name and the creator's own, and Join with a link, a system paste button that reads an invitation link from the clipboard. With a Home: the members, an add field that invites by name (owner), a swipe to remove or cancel (owner), and Leave (member), each destructive one behind the system confirmation. Sync trouble is one row there. "Which one are you?", the Restore notices and the notice of categories a join added are rows at the top of the list (`App/Groceries/HomeNotices.swift`), so nothing is presented for them.
- **The share sheet** for an invitation is `UIActivityViewController` in a sheet, because SwiftUI's `ShareLink` presents only from a tap on itself and the link exists only after iCloud answers.
- **An opened invitation** reaches the app's scene delegate (`App/Sharing/AppDelegate.swift`), at launch through the connection options and while running through `windowScene(_:userDidAcceptCloudKitShareWith:)`. The app's Info.plist has `CKSharingSupported`.
- No journals. A failed step shows an error and the user taps again.

## 6. Interaction rules and budgets

The five interaction rules are in `AGENTS.md`. The budgets:

| Flow | Old app | Design | Budget |
| --- | --- | --- | --- |
| Add an item that doesn't exist | 4 sheet transitions, 2 keyboard raises, 3 writer trips | A field pinned on the list. Type, press Return: created and listed under Uncategorized. An optional menu at the end of the field sets category and store. The field keeps focus. | 0 presentations, 1 keyboard raise, row visible within 100 ms of Return |
| Tap Add to keyboard | 7 whole-table fetches and 2 renders before focus | Tap the field. Matches fill in after. | Keyboard starts within 100 ms |
| Cold launch | Serial bootstrap, three history-sized reads | Read the file in `App.init`; rows in the first frame; sync patches them in place. | Rows within 400 ms of process start, Release build, the user's phone, imported real data |

Measured by signposts read by three XCTest performance tests, with loose bounds in CI and the budgets above on the user's phone before each milestone ends. The one-presentation rule is checked in review. The pinned field and chip row are settled in previews before M1 code is written around them.

## 7. Watch

An independent watchOS app with its own engine and file, using the same core and sync packages. It shows the list for a chosen store, carts and uncarts with one tap on a row, checks out, and offers Undo right after a checkout as the iPhone does. With no Home it says to set up on the iPhone. No WatchConnectivity. It fetches when it becomes active.

Built (SHOPPING-576, SHOPPING-579):

- **Launch.** `WatchLaunch` in `Watch/WatchApp.swift` is the one place that decides where the Home comes from: the Watch's own `home.json`, read before the first frame, which holds the Home that sync last brought. `CloudHome` is attached in a task after the read.
- **Finding the Home.** `WatchRootView` shows the list when the Home on the Watch is one in iCloud, and `Set up on iPhone` otherwise. Each time the app becomes active it calls `refresh()`, which looks for the Home (`findHome()`) while the Watch has none and fetches when it has one. `findHome()` finds the owner's zone in the private database or a member's accepted share in the shared database. A failure is only in the log; the next activation tries again. The Watch never creates a Home, invites, removes or leaves.
- **Who I am.** The Watch has no "Which one are you?". Each fetch settles `me` from the member that carries this account's iCloud user, which the iPhone wrote. Until then the list shows, and what is carted is kept on the Watch and becomes that member's.
- **Leaving.** When the Home's zone is gone from this account the Watch is back at `Set up on iPhone`.
- **Pushes.** `WatchDelegate` registers for remote notifications; `Config/Watch-Info.plist` has the `remote-notification` background mode under `UIBackgroundModes` (App Store Connect rejects it under `WKBackgroundModes`, error 90362) and `Config/Watch.entitlements` the container and `aps-environment`. The Watch does not claim the share-link entitlement, because it never invites.
- **Fixtures.** A Debug `-fixture` launch has no iCloud: its Home is on the Watch only and is shown as it is, and `empty` is a Watch with no Home.
- **Build.** The target `MilkAndBananasWatch` (bundle ID `com.mggarofalo.milkandbananas.watchkitapp`, companion `com.mggarofalo.milkandbananas`, runs independently) has its own scheme, `Watch`, and is embedded in the iPhone app by an `Embed Watch Content` phase, so every iPhone build builds it. Its Release `PROVISIONING_PROFILE_SPECIFIER` is `$(WATCH_PROVISIONING_PROFILE)`; `scripts/archive.sh` signs it with `appstore-watch.mobileprovision`.
- **The Watch's log** uses the same `sync` category as the iPhone's, but the Watch app has no way to send it. It is read from a Mac (Console, with the Watch reached through its iPhone) or from a sysdiagnose.

## 8. Shortcuts

Two Home Screen quick actions and two Shortcuts actions, Add item and Search catalog (SHOPPING-582).

- **Where a way in leads** is announced by `Navigation` (`App/Navigation.swift`), an observable object made at the composition root: a destination and a count of arrivals. The views keep their own state for the tab, list or cart, and search, and each sets it in `onChange` of that count, including at first appearance, so the screen changes in one update and nothing is presented.
- **Quick actions** are static, in `Config/App-Info.plist`, so the icon offers them before the app has ever run. The scene delegate gets the one chosen, at launch in the connection options and while running in `windowScene(_:performActionFor:)`, and hands it to `Navigation`.
- **The add field's cursor.** `AddField` is given the request count and takes each request once. A request that comes before the field is in a window, as at a cold start, is taken in `didMoveToWindow`: no delay and no second keyboard.
- **Shortcuts actions** are App Intents in `App/Shortcuts/`. The system runs an intent in the app's own process and starts that process in the background when the app is not running, so `App.init` has run and the intent finds the launch's `HomeState` through `AppDependencyManager`. There is no second process, file or sync state: `Add item` calls `HomeState.add(name:)`, which the add field also calls, waits for the save, and answers. `Search catalog` runs in the foreground and sets `Navigation`.
- **App Shortcuts** (`Shortcuts`) offer both in Shortcuts and Spotlight with no setup. Their phrases hold no item: a phrase cannot carry free text, so Siri asks for the name and the app gets it as one string. Nothing in the app parses it.
- **Not handled:** a sheet that was open when the app was left stays open over the screen a way in chose.

## 9. Code structure

```
Packages/ShoppingKit
  ShoppingCore      values, commands, eligibility, grouping, search, undo, import JSON, the merge rule, membership (Foundation only)
  ShoppingStore     the files (one actor HomeStore), the main-actor HomeState snapshot, and HomeCloud, the protocol it asks iCloud through
  ShoppingFixtures  fixture Homes as export files, with loaders
  ShoppingSync      the CloudKit schema, the engine delegate and the sharing calls (CloudKit only here)
App/             iOS views, App Intents: Groceries, Catalog, Cart, Settings, Sharing, Shared
Config/          the app's entitlements and the Info.plist keys Xcode cannot generate
Watch/           watchOS views
UITests/
WatchUITests/
```

- Every change is a `Command` run through `Home.applying`, which returns the new `Home` and an undo entry or throws a typed `Refusal`. Views call `HomeState.run` and read its ready values (`list`, `cart`, `catalog`, `addMatches`, settings rows, `storeNeeds`); they never group, filter or sort. One command is one undo step, so the listed item's editor saves the item's category and stores and its listing details with one command (`editListed`). `HomeState.run(_:extendingUndo:)` can fold a later step into the undo entry of the step just before it; the cart's quantity stepper used it, and nothing in the app has since SHOPPING-581.
- In `ShoppingCore` an item's list fields are one optional `Listing`, so an item off the list cannot carry a quantity. No category means `Uncategorized`. A cart entry holds the id of the listing that was carted, or of the listing that was current when the shopper chose `Buy anyway`; it is empty only after `Buy anyway` on an item that was off the list. Undo and Restore compare and patch records field by field through their JSON form, and a listing detail is only ever written onto the listing it came from: a listing made since is a different listing.
- M1 is local only: one `Member`, `member-local`, stands for this device's shopper, and `HomeStore` writes one file, `home.json`, holding the Home and the undo list together (`{"home": …, "undo": …}`). It is replaced whole and atomically, so the two cannot disagree after a save that fails; a failed save puts memory back to what the file holds. What M2 keeps on the device beside them, such as the Restore notices, becomes another field of that file. A field added to a record or to the file later is optional or read with a default, so an older file still opens; a file that cannot be read is never replaced by an empty Home. The selected store is in UserDefaults. The import format is in [import-format.md](import-format.md).
- Sync, from M2: `HomeState` owns the Home in memory and is the only writer of the file. `ShoppingSync`'s `CloudHome` actor owns the `CKSyncEngine` and holds no records. It implements `HomeCloud`, hands every server copy to `HomeState.receive`, and asks `HomeState.outgoing` for the records to send. Every decision is a pure function in `ShoppingCore` (`merged`, `merging`, `adopting`, `arrived`, `settling`, `claiming`), tested without CloudKit; `CloudHome` logs every event and sharing step under the category `sync`. Views call `HomeState` (`createHome`, `findHome`, `invite`, `remove`, `leave`, `claim`, `refresh`, `restore`, and the values `syncStatus`, `members`, `unclaimed`, `notices`); the app hands an opened invitation to `CloudHome.accept`.
- Composition root: `App.init` builds `HomeStore`, then the main-actor `HomeState` snapshot, and passes them through the environment. It then makes `CloudHome` and `Invitations`, which attaches the one to the other in a task, so the first frame waits for neither. Until the Home on the phone is one in iCloud, `CloudHome` makes no CloudKit call. Nothing else constructs services. A fixture launch gets `FixtureCloud` instead, a Debug-only stand-in, because a simulator has no iCloud account.
- Swift 6 mode. The UI is main-actor. All I/O is in `HomeStore`. Values cross as `Sendable` structs.
- Fixtures are JSON files that only Debug builds include: the Release configuration leaves the `ShoppingFixtures` product out of the app (`EXCLUDED_SOURCE_FILE_NAMES`), and code that uses it sits inside `#if DEBUG`. CI builds Release and fails if the app holds a fixture.
- `Shopping.xcodeproj` holds the `MilkAndBananas` app target and the `UITests` target, and for the Watch `MilkAndBananasWatch` and `WatchUITests`, as folder-synchronized groups, so adding a file never edits the project file. The Watch target also compiles a few files of `App/` by reference. A Debug launch with `-fixture <name>` starts on a fixture Home in a temporary directory.
- iPad (SHOPPING-584): the app target is universal and the iPad shows the iPhone's screens, with no second set of views. The system does most of it: the tabs move to the top of a wide window, search becomes a field in the bar, sheets and menus take their iPad forms, and a narrow window (Split View, a small Stage Manager window) is laid out as an iPhone. Three things are the app's, all behind one test, `isWide` (both size classes regular, which no iPhone is, on its side included): `readableColumn()` keeps lists and forms in one centred 700-point column, with the add bar and `Check out` under it; the list and cart switch sits at the bar's leading edge, since the tabs hold its middle; and the listed item's editor is a full sheet, not half the height. One window: `Config/App-Info.plist` carries the scene manifest with `UIApplicationSupportsMultipleScenes` off, because `HomeState` holds one filter and one add field for the whole app.
- Target: about 8,000 lines of app and tests at switchover, against roughly 100,000 in the old app. Reported in each milestone PR.

## 10. Tests and CI

- **Core** (`swift test`, seconds): eligibility, grouping, the merge rule, checkout, stale cart, undo round trips, importing the real export.
- **Sync:** record mapping and conflict cases, using server-returned records as fixtures.
- **About 10 UI tests** and the 3 performance tests.
- **CloudKit is not automated.** A one-page two-phone checklist is run before each TestFlight build that touches sync.
- **CI:** one workflow, `.github/workflows/ci.yml`, under 10 minutes. No coverage ratchet, no receipts. It validates OpenSpec on a Linux runner, then on the runner labelled `xcode-27` runs the package tests, builds Release and Debug for the simulator, and runs the UI tests. `xcode-27` is a GitHub-hosted macOS image, not a self-hosted machine: the repository has no self-hosted runner.
- **Release:** a tag archives and uploads from that runner.
- **Diagnostics:** OSLog, a "Send diagnostics" button, and TestFlight crash reports in Xcode Organizer. Known limit: the button can send only the current run's log.

## 11. Process

- `AGENTS.md` (one page), this document, `brief.md`, `decisions.md`, and the OpenSpec specs. OpenSpec is kept at the user's request; the specs are the rules, so there is no separate rules file.
- `restart` is the integration branch. Issue branches squash into it by PR. No milestone or epic branches. Milestones are Plane modules and TestFlight builds.
- Plane project SHOPPING continues, one module per milestone, issues under 1,500 characters. Open issues from the old app are cancelled as superseded.
- `main` keeps the old app until cutover.

## 12. The spike (one week)

**Build** (days 1 to 3) a throwaway app under the new bundle ID in the new container's Development environment: CKSyncEngine, one zone-wide share, `Item` and `CartEntry`, a one-time-link invite, a Watch target, and a screen that logs every engine event with a timestamp.

**Measure** (days 4 and 5) on two Apple IDs, two iPhones and one Watch:

1. Invite by a texted one-time link on a zone-wide share: taps to join, whether the participant ID survives, whether a used link works again.
2. A member reads and writes through the shared-database engine.
3. Offline on both phones: the same field; different fields; an edit against a deletion; a purchase against a quantity edit; the same record name created on both. Record what each side receives.
4. Propagation, 20 edits each way with both apps in the foreground, and fetch time on return to the foreground: phone to phone, and phone to Watch with the phone off.
5. Whether a member's Watch gets the Home with no action.
6. Leave and remove: what each side keeps.
7. Cold launch to rows with 500 items, Release build.

**CKSyncEngine is dropped for mirroring only if one of these happens:**

- a one-time link cannot be made for a zone-wide share, or a member cannot write;
- the same record name created on two phones does not end as one record;
- median foreground propagation is over 5 seconds, or a foreground fetch takes over 5 seconds;
- the Watch cannot fetch on activation without the phone;
- the probe's sync code passes 600 lines for these basics.

If results are ambiguous, stay with CKSyncEngine. Its reasons are documented, not measured: an immediate fetch, names that prevent duplicates, a rejected save delivered with the server's copy. Apple's mirroring sample is run only if a criterion fails.

**Also settled by the spike:** automatic invitation claim or "Which one are you?"; whether the Watch is promised to work away from the phone.

**Unknown until the spike:** whether a one-time link works on a zone-wide share (not documented), the engine's save policy, whether the participant ID survives acceptance, and Watch delivery.

**Not built to fit both.** The core package is plain values either way, and that is all the insurance. If the spike sends us to mirroring, the sync target and the local store are rewritten in week two, the container and the model stay, and a duplicate-merge function is added.

## 13. Milestones

| # | Outcome and cutover criterion | Size | Main risk |
| --- | --- | --- | --- |
| M0 | Spike report with the numbers above; decisions written in `decisions.md` | 3 issues, about 600 throwaway lines | One-time links on a zone-wide share |
| M1 | The new app on the user's phone with his imported list: catalog, add, filter, cart, checkout, undo. The three budgets are met on his phone and he does one real shop with it. | 12 issues, about 3,500 lines plus 1,500 of tests | The pinned add field; the export build |
| M2 | Both phones share a Home: named invite, members, leave, cart visibility, Already purchased, Restore. The two-phone checklist passes and both do one real trip. | 8 issues, about 1,500 lines | Conflicts differ from the spike |
| M3 | A trip done from the Watch with the phone left behind | 5 issues, about 1,000 lines | Watch fetch delay |
| M4 | Quick actions, Shortcuts actions, People management, Send diagnostics | 5 issues, about 600 lines | Low |
| M5 | Final export and import; both phones and Watches use only the new app for two weeks with no lost-data report; `restart` merged to `main`; old issues and workflows closed | 3 issues, about 200 lines | The household switching out of step |

The household switches at M5, because the user's bar was "iphone, watch, shortcuts". Until then the old app is the real list and the new one is refreshed by import. After the final import there is no way back that keeps later changes.

**Cut first if time runs short:** People management (keep the field), the Search catalog shortcut, automatic invitation claim.

Sizes are estimates.

## Appendix: fields

| Record | Fields |
| --- | --- |
| Home | name |
| Member | name (typed), participantID, userID |
| Store, Category, Person | name, order |
| Item | name, categoryRef, storeRefs, note, oneTime, listingID, quantity, listNote, personRef, purchasedAt, purchasedBy |
| CartEntry | itemRef, memberRef, listingID |

Per device, outside the zone: the undo list, the Restore notices, what is unsent and the engine state (all in the same file as the records), and the selected store. `onList`, `storeRule`, `joinedAt`, `addedAt` and `cartedAt`, which an earlier draft listed, are left out; [sync-schema.md](sync-schema.md) says why.

## Appendix: what was checked in Apple's documentation

- CKSyncEngine is available from iOS 17 and watchOS 10, and supports both the private and the shared database.
- On a rejected save the app handles the error itself; the error carries the client, server and ancestor records. Only the second uploader gets it.
- "If you have a pull-to-refresh UI, you can call fetchChanges."
- `oneTimeURL(for:)` is iOS 26 and watchOS 26 in Swift (iOS 18 in the Objective-C header). A pending one-time participant has empty name components. A one-time link lets its receiver "claim the associated participantID".
- A zone-wide share exists from iOS 15, with one share per zone and up to 100 participants.
- Pending changes added to the engine are deduplicated. An account change clears them, so the app keeps its own record of what is unsent.
- A participant who deletes the share is removed from it, and the share stays for the others.
- For a zone the user purged, Apple says the app "must delete any locally cached data and not resend it to iCloud". The app does not resend, and on the owner's device it keeps the list on the device; that departure is the orchestrator's instruction that the list must survive.
