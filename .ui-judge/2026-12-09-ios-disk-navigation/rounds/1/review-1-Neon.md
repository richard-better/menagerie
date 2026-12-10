# Design Review - Round 1 (Neon)

```scores
subject: A
Typography: 7.5
Hierarchy: 7.5
Spacing and density: 7
Colour and contrast: 7.5
Iconography: 7.5
Consistency and polish: 7.5
Clarity: 7.5
case: Going up: 6
case: The switch: 7.5
```

```scores
subject: B
Typography: 8
Hierarchy: 8
Spacing and density: 8
Colour and contrast: 8
Iconography: 6.5
Consistency and polish: 7.5
Clarity: 7.5
case: Going up: 8.5
case: The switch: 5.5
```

```scores
subject: C
Typography: 7.5
Hierarchy: 7
Spacing and density: 6.5
Colour and contrast: 7.5
Iconography: 7
Consistency and polish: 6.5
Clarity: 6.5
case: Going up: 5.5
case: The switch: 6
```

```scores
subject: D
Typography: 8
Hierarchy: 8.5
Spacing and density: 8
Colour and contrast: 8
Iconography: 8
Consistency and polish: 8
Clarity: 8.5
case: Going up: 8.5
case: The switch: 8.5
```

```scores
subject: E
Typography: 7.5
Hierarchy: 7.5
Spacing and density: 8
Colour and contrast: 7.5
Iconography: 6.5
Consistency and polish: 7
Clarity: 6.5
case: Going up: 5.5
case: The switch: 5.5
```

## Recommendation

Ship **Subject D**. It is the only design that makes every parent folder one tap away via a visible breadcrumb while keeping the treemap/rings switch one tap away right next to the map it controls, without costing extra vertical space. It also matches the Mac app's mental model (Disk title, breadcrumb and icon switch above the map) and keeps the navigation bar's Back button unambiguously for leaving the Disk screen.

## Fixes

### Subject D (Ship)

- MUST: Add a leading fade mask (or scroll-fade gradient) on the breadcrumb row when it overflows horizontally so ancestor names do not hard-clip mid-letter (the "s" in "studio" is cut off). Where: `D-treemap-light.png` and `D-rings-light.png`, map card top-left header. Why: Improves **Consistency and polish** and **Typography** by signaling scrollability cleanly instead of looking like a layout bug.
- SHOULD: Give the active segment in the `[grid | rings]` switch a subtle sage accent tint (matching the Mac switch and the app's accent colour) or slightly stronger active border/shadow so the selected state reads even faster at a glance. Where: `D-treemap-light.png` and `D-rings-light.png`, map card top-right header. Why: Improves **Colour and contrast** and **The switch**.
- SHOULD: Add a small horizontal gap or subtle divider between the scrolling breadcrumb track and the `[grid | rings]` pill so long folder names never crowd the switch. Where: `D-treemap-light.png` and `D-rings-light.png`, map card top header between "Caches" and the switch. Why: Improves **Spacing and density** and **Clarity**.

### Subject B (Runner-up)

- MUST: Replace the single-icon menu button in the navigation bar with a two-state segmented `[grid | rings]` switch placed on the map card (as in D), because a single icon next to Scan Again does not read as a mode switcher and requires two taps. Where: `B-treemap-light.png` and `B-rings-light.png`, top-right navigation bar capsule. Why: Improves **The switch**, **Iconography**, and **Clarity**.

### Subject A (Runner-up)

- MUST: Replace the title-bar chevron menu with a visible breadcrumb bar above the map (as in B and D) so the user can see their full path and jump to any parent folder in one tap instead of opening a menu. Where: `A-treemap-light.png` and `A-rings-light.png`, top navigation bar ("Caches v"). Why: Improves **Going up** and **Hierarchy**.
- SHOULD: Compact the full-width `Treemap | Rings` segmented control into a smaller icon toggle on the header row to reclaim vertical space for the map and cards below. Where: `A-treemap-light.png` and `A-rings-light.png`, map card top header. Why: Improves **Spacing and density** and **The switch**.
