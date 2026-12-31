# AGENTS.md

This branch (`restart`) is the rewrite of the Shopping app. `main` holds the old app until cutover. Nothing from the old app's process carries over unless it is written here.

## Where truth lives

- **What the product is and is not:** [docs/brief.md](docs/brief.md).
- **How it is built, the spike and the milestones:** [docs/design.md](docs/design.md).
- **What the user decided, in their words:** [docs/decisions.md](docs/decisions.md). Add a dated entry with the quote when the user decides something.
- **What the app must do:** `openspec/specs/<capability>/spec.md`. The specs are the rules; tests cite them.
- **What to work on:** Plane.

When two of these disagree, the user's quoted words win, then the specs, then the design.

## Plane

Project `SHOPPING` (`b25c0cea-908f-4021-948f-434274ce2998`) in workspace `dev`. One module per milestone.

- States: `Backlog`, `Todo` (ready), `In Progress`, `In Review` (PR open), `Done`, `Cancelled`.
- An issue is under 1,500 characters and has four parts: the outcome; a "User said" section that holds only quotes; three to six acceptance bullets; what is out of scope.
- Read the whole issue before starting. Keep its identifier in the branch name, the commits and the PR.

## Branches and worktrees

- The repository root stays checked out on `main`. All work happens in a worktree under `.worktrees/`.
- Issue branches are cut from `restart` and named `type/shopping-<n>-<short>` (`feat`, `fix`, `docs`, `refactor`, `test`, `chore`).
- Each issue squash-merges into `restart` by PR. There are no milestone or epic branches. `restart` merges to `main` once, at cutover.
- Do not merge or force-push without being asked.

## OpenSpec

- **Spec before code.** A change in behaviour starts with an OpenSpec change (proposal, delta specs, tasks; a design only if needed), committed on the issue branch before the implementation. Refactoring, docs, tooling and dependency bumps need none.
- **Naming.** One change per issue, named after the branch without its type prefix: `feat/shopping-560-add-field` gives `shopping-560-add-field`.
- **Validate.** `openspec validate <change> --strict` passes before the PR opens. CI runs `openspec validate --all --strict`.
- **Archive on the branch.** `openspec archive <change> -y` is the last commit on the issue branch, so code and specs land together.
- Specs describe what a person or a test can observe. Mechanism belongs in `docs/design.md`.

## Escalation rule

Before adding a persistent store or file, a log or journal, a persisted state machine, a record type, a package or dependency, a background job, or a CI job or script: stop. In the issue write the plain alternative, what each option loses in terms the user would notice, and the size of each. Ask and wait. Quote the reply. A "User said" section holds only quotes.

## Interaction rules

1. One user action causes at most one presentation. No chained sheets, no work in `onDismiss`.
2. Focus is set in the same tap. The add field is always in the view tree.
3. Views read a ready in-memory snapshot. No view fetches, and `body` does no work that grows with the catalog.
4. A write shows in the same frame. Known rows never sit behind a spinner or the network.
5. No delays, no deferred focus, no sequenced animations.

## Code conventions

- SwiftUI, Swift 6 language mode, iOS 26 and watchOS 26 minimum. The UI is main-actor; I/O stays out of views.
- 4-space indentation, `let` where possible, `guard` for early exits, Swift naming conventions.
- One primary type per file. Small, tightly coupled value types may share a file.
- Add `#Preview` blocks to SwiftUI views.
- Add focused tests for behaviour with persistence, undo, filtering or sharing consequences.
- Conventional Commits with the issue: `feat(list): pin the add field (SHOPPING-560)`.

## Build and test

- `swift test --package-path Packages/ShoppingKit` runs the package tests on this Mac in seconds. They need no simulator.
- `swift test --package-path Packages/ShoppingKit -c release -Xswiftc -enable-testing` prints the launch-read, write and keystroke times at 500 and 1,000 items (lines starting `MEASURE`).
- `openspec validate --all --strict`.
- Build the app for the simulator, Debug then Release. Release must build without fixtures:
  ```bash
  xcodebuild build -project Shopping.xcodeproj -scheme Shopping -configuration Debug -destination 'generic/platform=iOS Simulator' CODE_SIGNING_ALLOWED=NO
  xcodebuild build -project Shopping.xcodeproj -scheme Shopping -configuration Release -destination 'generic/platform=iOS Simulator' CODE_SIGNING_ALLOWED=NO
  ```
- Run the UI tests on a simulator of your own (create one, use its id, delete it afterwards):
  ```bash
  xcrun simctl create Shopping-<issue> "iPhone 18 Pro"
  xcodebuild test -project Shopping.xcodeproj -scheme Shopping -destination 'platform=iOS Simulator,id=<id>' CODE_SIGNING_ALLOWED=NO
  xcrun simctl delete <id>
  ```
  Add `-only-testing:UITests/<Class>` to run one class. `UITests/IPadTests` runs only on an iPad simulator (`xcrun simctl create Shopping-<issue>-ipad "iPad Air 11-inch (M4)"`) and is skipped on an iPhone, so CI skips it: run it by hand after a change to a bar, a sheet or a list's layout. The other classes find the tabs in a tab bar and are for an iPhone. `UITests/ResponsivenessTests` prints the launch, keyboard and add times it read from the app's signposts (lines starting `MEASURE`); they are a Debug build on a simulator under the test runner, not the phone's.
- Build the Watch app for the Watch simulator, Debug then Release, and run its UI tests on a Watch simulator of your own:
  ```bash
  xcodebuild build -project Shopping.xcodeproj -scheme Watch -configuration Debug -destination 'generic/platform=watchOS Simulator' CODE_SIGNING_ALLOWED=NO
  xcodebuild build -project Shopping.xcodeproj -scheme Watch -configuration Release -destination 'generic/platform=watchOS Simulator' CODE_SIGNING_ALLOWED=NO
  xcrun simctl create Shopping-<issue>-watch "Apple Watch Series 11 (46mm)"
  xcodebuild test -project Shopping.xcodeproj -scheme Watch -destination 'platform=watchOS Simulator,id=<id>' CODE_SIGNING_ALLOWED=NO
  ```
  The Watch app takes `-fixture` too (bundle ID `com.mggarofalo.milkandbananas.watchkitapp`); there `empty` is a Watch with no Home. A fixture launch of the Watch app has no iCloud at all. Any other launch looks for the Home in iCloud, which crashes a build made with `CODE_SIGNING_ALLOWED=NO`, because it has no iCloud entitlement: to run without a fixture, build without that setting and with `DEVELOPMENT_TEAM=649367BDD4`.
- Run the app on a fixture Home (Debug only): `xcrun simctl launch <id> com.mggarofalo.milkandbananas -fixture typical`. Fixtures are `small`, `typical`, `items-500`, `items-1000`, `empty` and `unreadable`. A fixture launch uses a stand-in for iCloud (`App/Sharing/FixtureCloud.swift`): add `-cloud offline` or `-cloud signedOut` to make it fail, `-cloud hasHome` for an iCloud account that already owns a Home, which the app then finds at launch, `-invitation https://www.icloud.com/share/x` to open an invitation at launch, `-search but` to open on the catalog search a `Search catalog` shortcut would, and `-quick-action add` (or `search`) to launch as from the app icon's quick action. A launch without a fixture looks for the Home in iCloud, so, like the Watch app's, it crashes in a build made with `CODE_SIGNING_ALLOWED=NO`: build without that setting and with `DEVELOPMENT_TEAM=649367BDD4`.
- CI (`.github/workflows/ci.yml`) runs all of the above on every PR.

## TestFlight

Builds go to TestFlight from this Mac, not from CI. The app record is "Milk & Bananas 2" (`com.mggarofalo.milkandbananas`); its `Internal` group gets every build.

```bash
scripts/archive.sh                                                   # signed Release .ipa with the Watch app inside, build number <yyyymmddhhmm> UTC
scripts/upload.sh build/testflight/<build>/export/MilkAndBananas.ipa
```

- `archive.sh` signs through `build-signing` (see that skill) with the App Store profiles in `~/.config/milkandbananas/` (`appstore.mobileprovision` for the app, `appstore-watch.mobileprovision` for the Watch app), and refuses to export an app with the wrong bundle ID, with fixtures in it, or without a Watch app of the same version and build. Run it in the background; it takes a few minutes.
- The builds are marked for internal TestFlight testing only. Bump `MARKETING_VERSION` in the project when the version changes; the build number needs no attention.
- Both profiles are tied to one Apple Distribution certificate. If that certificate is replaced, create a new `IOS_APP_STORE` profile for each bundle ID and save it at the same path.

## Project layout

- `Shopping.xcodeproj` has four targets and two schemes. Scheme `Shopping`: `MilkAndBananas` (the app for iPhone and iPad, folder `App/`) and `UITests` (folder `UITests/`). Scheme `Watch`: `MilkAndBananasWatch` (the Watch app, folder `Watch/`) and `WatchUITests` (folder `WatchUITests/`). All four folders are synchronized: a file added under them is in its target. Do not edit `project.pbxproj` to add a file.
- The Watch target also compiles five files of `App/`, listed in the project's `Shared with the Watch` group: `FixtureLaunch`, `Shared/PreviewHome`, `Shared/RefusalAlert`, `Shared/SaveErrorAlert` and `Cart/CartPreview`. Keep them free of iOS-only API. The Watch app is embedded in the iPhone app (`Embed Watch Content`), so every build of the `Shopping` scheme builds it too and `scripts/archive.sh` exports both in one `.ipa`.
- One folder per feature area: `App/Groceries`, `App/Catalog`, `App/Cart`, `App/Settings`. Work inside your area's folder. `App/Shortcuts` holds the two Shortcuts actions and their App Shortcuts provider; the quick actions are in `Config/App-Info.plist` and reach `App/Navigation.swift`, which tells the views where a way in leads, through the scene delegate. `App/Sharing` holds what ties the app to iCloud: the delegates, `Invitations`, `SharingFailure` and its alert, `refreshesHome()`, and `FixtureCloud`. `App/Shared` holds what more than one area uses: `ItemRow`, `AddField` (a field that adds on Return and keeps the keyboard), `refusalAlert(_:)`, `saveErrorAlert()` (a sheet's content calls `saveErrorAlertInSheet()`), `CategoryPicker` and `StoresMenu`, `NothingMatches`, `previewHome()`, and `readableColumn()` with `isWide`, which are all of the iPad's layout that is not the system's (design.md §9). Do not check the device; a narrow iPad window is an iPhone to the views.
- `Config/` holds each app's entitlements and `App-Info.plist` and `Watch-Info.plist`, which carry only the keys Xcode cannot generate. They sit outside `App/` so the synchronized folder does not copy them into the app.
- Fixtures exist only in Debug. Put any use of `ShoppingFixtures` inside `#if DEBUG`; previews call `.previewHome()` instead.
