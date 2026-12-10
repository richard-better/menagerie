```scores
subject: A
Typography: 8
Hierarchy: 7.5
Spacing and density: 7.5
Colour and contrast: 8
Iconography: 7.5
Consistency and polish: 8
Clarity: 7
case: Going up: 5
case: The switch: 8.5
```

```scores
subject: B
Typography: 8
Hierarchy: 8
Spacing and density: 8
Colour and contrast: 8
Iconography: 7
Consistency and polish: 7.5
Clarity: 8
case: Going up: 8.5
case: The switch: 5.5
```

```scores
subject: C
Typography: 8
Hierarchy: 7.5
Spacing and density: 8
Colour and contrast: 8
Iconography: 7.5
Consistency and polish: 7
Clarity: 6.5
case: Going up: 6
case: The switch: 6.5
```

```scores
subject: D
Typography: 7.5
Hierarchy: 8
Spacing and density: 7
Colour and contrast: 8
Iconography: 8
Consistency and polish: 7.5
Clarity: 8
case: Going up: 7.5
case: The switch: 8.5
```

```scores
subject: E
Typography: 8
Hierarchy: 8
Spacing and density: 8.5
Colour and contrast: 8
Iconography: 7
Consistency and polish: 8
Clarity: 6.5
case: Going up: 5
case: The switch: 5.5
```

I would ship D after fixing the breadcrumb crowding. It combines visible ancestry and direct parent/root navigation with a compact, visibly selected switch beside the map, matching the Mac context without forcing its desktop layout onto the phone. B is close because its complete breadcrumb is immediately understandable, but its view menu hides the alternative representation.

- MUST: Give the breadcrumb enough independent width to show the root and preserve complete endpoint names; put the compact switch on its own short map-header row if necessary, with deliberate overflow for longer paths. Where: D-treemap-light.png and D-rings-light.png, top of map card, clipped "studio" at the left edge. Why: The current root starts mid-word even on this ordinary path, weakening Typography, Clarity and Going up; a swipeable clipped path does not make the disk top visibly one tap away.
- SHOULD: Label the root destination as "Disk" or "studio Disk" rather than only "studio". Where: D-treemap-light.png and D-rings-light.png, first breadcrumb. Why: A machine name alone can suggest leaving the disk screen; the explicit destination improves Clarity and Going up without changing the navigation model.
- SHOULD: Keep the parent breadcrumb and current folder visually available when handling overflow, and use an explicit ancestor overflow affordance rather than silently cutting text. Where: D-treemap-light.png and D-rings-light.png, breadcrumb leading into Library / Caches. Why: The useful action is going up from Caches; maintaining these anchors strengthens Hierarchy and Going up. This is a requirement for the overflow treatment, not a claim about unseen long-path behavior.
- MUST: Expose both view choices and the active choice directly beside the map rather than behind the current-view icon menu. Where: B-treemap-light.png and B-rings-light.png, navigation bar grid/rings button beside Scan Again. Why: The icon depicts the active view but does not signal that it opens alternatives; a compact two-option control improves The switch and Clarity. Keep B's complete breadcrumb intact rather than reproducing D's crowding.
- SHOULD: Give the two compact view choices short visible names, such as Treemap and Rings, if a separate header row makes room; preserve a clear selected segment. Where: D-treemap-light.png and D-rings-light.png, map-header switch; also applicable to B's replacement switch. Why: A's words make the alternatives immediately legible, while D's grid and target-like rings symbols require interpretation; names improve Iconography and Clarity. Do not expand this into A's full-width row unless the text needs it.

A has the clearest named switch but hides ancestry behind a title chevron, so going to the top requires discovering the menu. C makes a one-level up action visible and reachable, but separates both navigation and representation controls from the map, and leaves higher ancestors behind a hold gesture. E is the most economical layout, but the unlabeled Back control and icon menu leave both ancestry and view alternatives implicit; the documented capture jump is not itself a defect. The floating toolbar overlap and shallow rings' reserved space were treated as known capture/product constraints, not scored as bugs. Only the supplied light screenshots were assessed; the Mac context was viewed for consistency and not scored.
