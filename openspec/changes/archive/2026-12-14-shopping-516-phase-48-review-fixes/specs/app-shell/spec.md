## ADDED Requirements

### Requirement: Accent fill colour
Swipe actions and prominent buttons that put white symbols or text on the accent SHALL fill with the accent fill colour. It SHALL match the accent colour except in dark appearance with Increase Contrast, where it SHALL be sRGB 0.10, 0.45, 0.32, so turning on Increase Contrast raises the contrast of white on the fill in both appearances.

#### Scenario: Dark Increase Contrast swipe action
- **WHEN** Increase Contrast is on in dark appearance and the user swipes a grocery row
- **THEN** the white `Add to cart` symbol has more contrast against its green fill than without Increase Contrast
