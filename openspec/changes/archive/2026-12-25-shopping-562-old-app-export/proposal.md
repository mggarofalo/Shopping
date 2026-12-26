## Why

The household is moving to a rewritten app that imports one JSON file (format `shopping-export-1`). This app has no way to write that file, so the stores, categories, people, catalog and current list cannot move (SHOPPING-562). The user said: "I care about what's on the list and in the cart."

## What Changes

- Settings gains one row, `Export for the new app`, in the active Home's section. It builds the file for the active Home off the main actor and presents the system share sheet with `Shopping export.json`. It reads; it changes nothing.
- The file holds the Home's stores (archived ones as ordinary stores), categories, people, every unarchived catalog item with its purchase rule, category and note, and the outstanding list (carted or not) as the grocery projection computes it, with each grocery's quantity, note, urgency and person.
- The file is always one the new app's import accepts: repeated names are numbered, blank names and unusable references are left out, and quantities stay within 1 to 99.

Out of scope: purchase history, past checkouts, cart contents and recently cleared groceries; importing; a version bump or TestFlight release; the new app.

## Capabilities

### New Capabilities
- `new-app-export`: writing the active Home's current state as a `shopping-export-1` file from Settings.

### Modified Capabilities

## Impact

New `Shopping/Models/NewAppExportFile.swift`, `Shopping/Persistence/NeedService+NewAppExport.swift`, `Shopping/Persistence/NewAppExportNames.swift` and `Shopping/Views/NewAppExportRow.swift`; one row in `Shopping/Views/SettingsView.swift`. No Core Data model version, migration or CloudKit schema change; older builds are unaffected because nothing is written to the stores. iPhone only; the Watch app and Siri actions are unaffected.
