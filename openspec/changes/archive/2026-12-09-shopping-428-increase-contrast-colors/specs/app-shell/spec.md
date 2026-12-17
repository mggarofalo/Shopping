## MODIFIED Requirements

### Requirement: Accent colour
The app SHALL tint the tabs and the screens shown before them with the grocery accent colour: sRGB 0.10, 0.32, 0.23 in light appearance and 0.35, 0.72, 0.55 in dark appearance. With Increase Contrast on, the accent SHALL be 0.05, 0.22, 0.15 in light and 0.55, 0.88, 0.70 in dark, and the secondary text and urgent colours SHALL also move further from the background.

#### Scenario: Dark appearance
- **WHEN** the app draws in dark appearance
- **THEN** tinted controls use the lighter green

#### Scenario: Increase Contrast
- **WHEN** Increase Contrast is on
- **THEN** the accent, secondary text and urgent colours each have more contrast against the background than without it
