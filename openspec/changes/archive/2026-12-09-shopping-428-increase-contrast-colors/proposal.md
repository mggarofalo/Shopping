## Why

The accent colour had only light and dark variants, and the custom secondary and urgent grocery colours ignored contrast settings, so none of them changed with Increase Contrast (SHOPPING-428).

## What Changes

- The accent colour gains high-contrast variants: a darker green in light appearance and a lighter green in dark appearance.
- The secondary grey and the urgent orange move further from the background under Increase Contrast.
- Standard appearance is unchanged.

No Core Data model, migration or CloudKit schema change. Watch and Siri are unchanged.

## Capabilities

### Modified Capabilities

- `app-shell`: custom colours follow Increase Contrast.
