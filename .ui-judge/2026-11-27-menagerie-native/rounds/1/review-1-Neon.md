# Design Review - Neon

```scores
subject: A
Typography: 8.5
Hierarchy: 8.5
Spacing and density: 8.5
Colour and contrast: 8.5
Iconography: 8
Consistency and polish: 8.5
Clarity: 9
case: Glance: 1
case: Control room: 1
```

```scores
subject: B
Typography: 8
Hierarchy: 8
Spacing and density: 7.5
Colour and contrast: 8
Iconography: 8
Consistency and polish: 8
Clarity: 8
case: Glance: 1
case: Control room: 1
```

```scores
subject: C
Typography: 7.5
Hierarchy: 7.5
Spacing and density: 7.5
Colour and contrast: 6.5
Iconography: 8
Consistency and polish: 7
Clarity: 8
case: Glance: 8.5
case: Control room: 8
```

## Fixes

- MUST: Fix selected sidebar row foreground contrast in light appearance so the device icon, machine name, and drift label (`↓1`) render in white (not black) on the blue selection fill. Where: `C-window-light.png`, left sidebar selected row (`richard-hp-server`). Why: Colour and contrast, Consistency and polish.
- MUST: Remove sage green from the `1 Hour | 24 Hours` segmented control and use a neutral raised/glass selection instead, reserving sage strictly for primary actions like `Sync`. Where: `C-window-dark.png`, `C-window-light.png`, `C-history-dark.png`, Load chart header right side. Why: Hierarchy, Colour and contrast.
- SHOULD: Show an active/selected state on the History toolbar button when the History panel is open so users can immediately see which toggle controls the right-hand inspector. Where: `C-history-dark.png`, top-right toolbar glass capsule (clock/history icon). Why: Consistency and polish, Clarity.
- SHOULD: Align the service health status (`• up · 13 ms`) in a consistent column or stack it cleanly under the service name instead of letting it float at variable horizontal offsets after each service name. Where: `C-window-dark.png`, `C-window-light.png`, `C-history-dark.png`, Services grid. Why: Spacing and density, Consistency and polish.
- SHOULD: Give the `Commit Changes...` button a secondary/neutral style when `Sync` is already the sage primary action on screen, so there is only one primary sage focal point per view. Where: `C-window-dark.png`, `C-window-light.png`, `C-history-dark.png`, bottom checkout banner right side. Why: Hierarchy, Colour and contrast.
- SHOULD: Match the popover Sync button corner radius (capsule pill) to the window's `Sync` button so the primary action has one consistent shape across both surfaces. Where: `C-popover-dark.png`, `richard-hp-server` row right side. Why: Consistency and polish.
- SHOULD: Give the top commit row's badges (`✓ main`, `☁ origin/main`) a more compact presentation or put badges on a secondary line when they squeeze the commit subject down to a few characters. Where: `C-history-dark.png`, right-hand History panel top two rows. Why: Typography, Spacing and density.
