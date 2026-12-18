# AGENTS.md

## Source of truth

Use [PLANE.md](PLANE.md) for issue tracking. New work belongs in Plane project `SHOPPING` (`b25c0cea-908f-4021-948f-434274ce2998`) in workspace `dev`; do not create new Linear issues. [LINEAR.md](LINEAR.md) preserves old links only.

Before implementation, read the full Plane issue, its dependencies, and its acceptance criteria. Work only an issue that is ready under the rules in `PLANE.md`, then update its state through Plane. Keep the issue identifier in the branch and commit provenance.

## Repository and branch workflow

- The repository root at `Source/Shopping` always remains checked out on `main`.
- All branch work uses a worktree under `.worktrees/` at the repository root. This includes milestone, epic, and issue branches.
- A simulator you create for your work (for example a private `Shopping-<issue>` device) is yours to remove: `xcrun simctl delete <udid>` when the work ends, and shut down any simulator you booted. Leave the Xcode-named devices, such as `iPhone 18 Pro`, in place: destinations name them, so erase one rather than delete it. Simulators grow with every boot, and on the Mac mini a daily job deletes agent-made simulators idle for 7 days.
- Create issue branches using an appropriate conventional prefix, such as `feat/`, `fix/`, `docs/`, or `chore/`, followed by `shopping-<number>-<short-description>`. Plane has no `gitBranchName` requirement.
- A milestone branch (`milestone/phase-N`) is the integration target for all work in that phase. An optional epic branch within a milestone is based on, and merges back into, that milestone branch; it does not independently target `main`.
- Squash-merge each completed issue into its milestone or epic worktree, using a Conventional Commit message that includes the Plane issue, then remove the issue worktree and branch when safe.
- At phase completion, open one PR from the milestone branch to `main`. The `Build & Test` and `Release SDK Build` checks must pass before merge. This single-contributor repository requires no GitHub approval; use independent agent review and resolve findings before opening the phase PR. Do not merge or force-push without the authorization required by the active workflow.

Example:

```text
main
  └── milestone/phase-1  (PR → main after review and CI)
        ├── chore/shopping-24-app-shell
        └── docs/shopping-28-plane-guidance
```

## OpenSpec

Specs live in `openspec/specs/<capability>/spec.md`; proposed changes in `openspec/changes/<change>/`. `openspec/config.yaml` holds the rules every change follows. The OpenSpec skills (`/openspec-propose`, `/openspec-apply-change`, `/openspec-archive-change`, …) are in `.claude/skills/` and `.agents/skills/`; the `openspec` CLI does the same from a shell.

- **Spec before code.** A `feat` or `fix` issue that changes behaviour starts with an OpenSpec change (proposal, delta specs, design if needed, tasks) committed on the issue branch before the implementation. Pure refactoring, docs, tooling, CI and dependency bumps don't need one.
- **Naming.** One change per issue, named after its issue branch without the type prefix (branch `feat/shopping-42-export-csv` gives change `shopping-42-export-csv`), so change and branch line up.
- **Validate.** `openspec validate <change> --strict` passes before the issue is squash-merged or a PR is opened. CI enforces `openspec validate --all --strict` with a pinned CLI version in the `Deterministic validation prerequisites` job of `swift-ci.yml`.
- **Archive on the branch.** When every task is done, run `openspec archive <change> -y` as the last commit on the issue branch, before the squash-merge into its milestone or epic branch, so code and specs land in one commit. Never archive in a separate branch after merge.

## Product constraints

The MVP has one shared household grocery-demand list, projected through store filters. It does not create per-store trip lists or use a Finish/Reopen workflow.

Personal carts belong to an authenticated shopper across that shopper’s devices. The authoritative cart, quantities and recovery remain in an unshared private graph; household cart presence is advisory and never authorizes cart mutation. Other shoppers may keep claims to an already purchased occurrence, with an Already purchased notice and explicit Remove or Buy anyway. Use ADR 0002 for causal checkout, replacement-occurrence and undo rules. Pre-activation local stores remain legacy data; never infer ownership from old cart flags, Person assignment or device identity.

Catalog-to-store relationships are saved purchase constraints, not retailer inventory. No explicit store restriction means Any store. A store view first applies `Any store OR purchase rule includes the selected store`; text, category, urgency, and advanced store filters can only narrow that eligible set. Urgent never makes an ineligible item available at a store. Grocery List and In cart always group by category in Settings order. Rows show a trailing store summary (the item's store names, or `Any store`). In a selected-store view, a padlock symbol before it distinguishes `Only buy here` from `Can buy here`; those purchase rules are not grouping keys. Do not show the rule titles as row text or show `Needs store` on list rows. Archived restrictions and unresolved catalog identities must not silently become unrestricted.

Reusable catalog items retain their purchase rules when re-added. A normal flow maintains one active remembered need per catalog item. One-time needs have independent identities, stay available for sync and recovery, and never seed catalog suggestions or templates without explicit user action. Current-need urgency is `Normal` or `Urgent` and is never remembered on the catalog item.

Clear-carted behavior must be scoped, confirmed, and recoverable after relaunch. It must use the captured occurrences and revisions rather than rerunning a broad query, and must preserve catalog data and newer changes.

## Sharing architecture and validation

Use SwiftUI with Core Data and `NSPersistentCloudKitContainer` as the intended baseline for managed private/shared CloudKit sharing. Do not describe household sharing as implemented or proven until SHOPPING-30 demonstrates it on both iPhones. SwiftData private-device sync is not evidence of household sharing.

Apple Developer enrollment is complete. SHOPPING-10 (CloudKit configuration, signing and two-account setup) is complete; real sharing proof belongs to SHOPPING-30, and local architecture, models, UI and simulated two-replica tests never waited on it. The observed environment on December 8, 2026 is Xcode 27.2 (27B52) with an iOS 27.2 iPhone 18 Pro simulator; the app targets iOS 17. Destinations name the simulator rather than pinning a device ID, because IDs change when runtimes are replaced; substitute another available iPhone name if a later Xcode drops this one. Run fast local validation with `xcodebuild test -project Shopping.xcodeproj -scheme Shopping -testPlan ShoppingFast -destination 'platform=iOS Simulator,name=iPhone 18 Pro'`. Use `ShoppingCritical` for the tag-filtered Swift Testing smoke suite, `ShoppingAcceptance` for Fast plus six representative UI workflows, and `ShoppingFull` for exhaustive local UI coverage. Routine CI runs Fast and the acceptance UI selection separately from one build so Fast coverage remains independent. CI pins `macos-15`, `/Applications/Xcode_16.4.app`, and iOS 18.5 on an iPhone 16 Pro. The fast and full plans collect coverage; do not lower `.github/coverage-baseline.json` to make a change pass. See `docs/test-strategy.md` and `docs/continuous-integration.md` for ownership, fixtures, coverage, and triggers. Do not carry forward the old acquire-a-Mac or code-without-building assumptions. A simulator `xcodebuild test` run can take more than 10 minutes, especially when it waits behind another agent's run, so run it as a background command and wait for it to finish rather than giving a foreground command a timeout, which caps at 10 minutes and kills the run partway.

Before hosted experiments, follow the [staged validation receipt sequence](docs/continuous-integration.md#staged-validation-receipts-shopping-237): cheap contracts, exact-source local fixture/canary evidence, then normal manual CI. Full candidates additionally require a passing focused pinned canary on the same SHA; routine CI does not. Use the supported staged dispatch helper; local reports never authenticate hosted success. Before local `ShoppingFull`, validate affected UI boundaries, commit and push the candidate, and pass both jobs of manual Swift CI on that exact SHA. The local runner verifies this preflight before starting expensive validation. Before dispatching remote `ShoppingFull`, run `.github/scripts/run-local-shopping-full.sh`, push that exact unchanged commit, and run `.github/scripts/dispatch-remote-shopping-full.sh`. Never dispatch the remote full suite speculatively; it is an infrequent confirmation run expected to pass. The remote workflow must retain its exact-SHA local attestation preflight.

Repository testing guidance is available as the [shopping-testing skill](.agents/skills/shopping-testing/SKILL.md) for test implementation, failure diagnosis, and runtime work. When independent review is useful and delegation is authorized, the [shopping-test-reviewer agent](.codex/agents/shopping-test-reviewer.toml) checks test changes and timing evidence without running tests or changing external state.

Use the [shopping-release skill](.agents/skills/shopping-release/SKILL.md) when choosing a patch or minor version and preparing a TestFlight build.

For list rows, store/filter controls, and Select/Add interactions, follow the [shared UI reference](docs/ui-layout.md).

For any screen, Core Data, CloudKit, or Watch change, follow the [UI responsiveness contract](docs/ui-responsiveness.md). It defines the main-actor rules, measurable targets, and device trace procedure.

## Code conventions

- Use SwiftUI and the architecture selected by SHOPPING-27.
- Use 4-space indentation, `let` where possible, `guard` for early exits, and Swift naming conventions.
- Prefer one primary type per Swift file. Keep only small, tightly coupled value types together in a feature-model file; give services, parsers, and views their own files.
- Add focused tests for behavior with persistence, recovery, filtering, or sharing consequences.
- Add `#Preview` blocks to SwiftUI views.
- Use Conventional Commits: `feat`, `fix`, `docs`, `refactor`, `test`, or `chore`, with an optional scope.
