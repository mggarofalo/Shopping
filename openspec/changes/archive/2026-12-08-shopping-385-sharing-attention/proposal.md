## Why

Home details showed an orange `Sharing needs attention` whenever the Sharing status screen had any notice other than an invitation, including normal states: a home still loading, a cached account while offline, a read-only home, or a checkout waiting to upload (SHOPPING-385).

The user chose "Only real problems" (decisions, 2026-12-07): attention only when something failed or the user must act; Loading and changes waiting to upload show as quiet progress.

## What Changes

- Each sharing notice gets a severity: attention (something failed or the user must act), progress (work that finishes on its own) or information.
- Progress: `Loading home` and `Saved changes waiting`. Information: `iCloud unavailable` (cached account), `Read-only home` (only the owner can change it) and invitation notices (unchanged: they never flagged). Every other notice is attention.
- The Home details Sharing label reads `Sharing needs attention` only for an attention notice; with a progress notice it reads `iCloud activity`; otherwise as before.

Out of scope: notice wording and the Sharing status screen itself, which still lists every notice.

No Core Data model version, migration or CloudKit schema change. iPhone only; the Watch has its own sync status and is unchanged; Siri is unaffected.

## Capabilities

### Modified Capabilities

- `sharing-status`: the Home details label flags only attention notices and shows progress notices as activity.
