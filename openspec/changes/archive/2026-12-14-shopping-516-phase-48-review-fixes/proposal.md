## Why

The independent reviews of Phase 48 found two places where the app and its spec disagree in a way a user can notice:

- SHOPPING-428 lightened the dark Increase Contrast accent for contrast against the background, but the accent is also the fill behind white symbols in swipe actions and white text in prominent buttons. White on that fill fell from 2.4:1 to 1.6:1, so turning on Increase Contrast in dark mode made those controls harder to read.
- SHOPPING-417's "Command feedback beside the command" says named-invitation failures show in Home details' Invitations section. They never have: Home details places only their progress there, and their failures show on the invitation page or the name sheet that issued them.

## What Changes

- Add an accent fill colour for swipe actions and prominent buttons. It matches the accent except in dark appearance with Increase Contrast, where it is darker (sRGB 0.10, 0.45, 0.32) so white on it gains contrast instead of losing it.
- Narrow the home-membership requirement to what Home details does: named-invitation failures show on the invitation page or name sheet.

## Capabilities

### New Capabilities

### Modified Capabilities
- `app-shell`: an accent fill colour for white-on-accent controls.
- `home-membership`: named-invitation failures are not shown on Home details.

## Impact

`Shopping/Assets.xcassets/AccentFillColor.colorset`, the swipe-action tints in Groceries, Catalog and the Settings management screens, and every `.borderedProminent` button. No data or sync change.
