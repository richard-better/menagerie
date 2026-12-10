# Review 1 - Opus

All three share the same map, cards and navigation bar, so most rows differ only slightly. The real differences are where the path and the switch sit, and how much of the path you can see.

- **A** puts both the path and the switch in a floating glass toolbar at the bottom. The map gets the most room, and the controls sit where a thumb reaches. But the path folds "studio" into "…", so the top of the disk takes two taps. The switch sits far from the map it changes, and the toolbar covers the card text under it.
- **B** puts the path and the switch in one header row inside the map card. Every level is one sage tap away, and the switch sits right on the map. It answers "where am I" at the top of the screen, where the eye starts. The flaw: the path is cut off at the left edge, so it reads ":tudio", with no fade or "…" to show there is more. That clipped "studio" is the top-of-disk link, so the clip matters.
- **C** splits them: the switch alone in the card header, and the path floating at the bottom ("studio › … › Library › Caches"). It keeps the top of the disk and puts the switch next to the map. But the header row is mostly empty, so it spends the same height as B for one control. The path is also far from the map it describes, and it floats over the card text.
- **Rings (all subjects):** the "^" under "Caches" in the ring's centre is a second way up, but it is small and unexplained. Next to a path that is fine. It is the only up control on the map itself.

```scores
subject: A
Typography: 7.5
Hierarchy: 7
Spacing and density: 7.5
Colour and contrast: 7.5
Iconography: 7
Consistency and polish: 6.5
Clarity: 6.5
case: Going up: 6.5
case: The switch: 6
```

```scores
subject: B
Typography: 7.5
Hierarchy: 8
Spacing and density: 7.5
Colour and contrast: 7.5
Iconography: 7.5
Consistency and polish: 7
Clarity: 8
case: Going up: 8
case: The switch: 8
```

```scores
subject: C
Typography: 7.5
Hierarchy: 7
Spacing and density: 6.5
Colour and contrast: 7.5
Iconography: 7.5
Consistency and polish: 6.5
Clarity: 7
case: Going up: 7.5
case: The switch: 7
```

## Fixes

Ship **B**. It is the only subject where both the path and the switch sit on the map they change. Every ancestor is one tap away, and "where am I" is answered at the top, where the eye starts. Its main flaw is the clipped left edge of the path, which is a polish fix, not a layout problem.

**B**

- MUST: Stop clipping the path's start. When it overflows, either fade the leading edge with a soft mask, or fold the middle folders into "…" and keep "studio" whole ("studio › … › Library › Caches"), as C does. Where: B-treemap-light and B-rings-light, top-left of the map card ("ːtudio"). Why: Consistency and polish, Clarity, Going up. The top of the disk is the link that must always read clearly.
- SHOULD: Keep the current folder ("Caches") and the switch fixed in place. When the path overflows, let only the ancestors scroll or fold, and pin the current folder's name beside the switch. Where: B shots, the header row of the map card. Why: Hierarchy, Going up. The current location never moves, and the switch never gets pushed.
- SHOULD: Give the "^" in the ring's centre an accessibility label ("Up to Library") and a slightly larger tap target, or drop it, since the path covers going up. Where: B-rings-light, the ring's centre under "Caches". Why: Clarity, Iconography. A lone chevron is a second, unexplained way to do the same thing.
- SHOULD: Tighten the rings card so the empty space above and below the ring is no taller than the treemap card's. That way switching views doesn't move the cards below. Where: B-rings-light, the map card between the header and its bottom edge. Why: Consistency and polish, Spacing and density.

**C (close second)**

- MUST: Move the path into the empty left side of the card's header row, beside the switch. That is B's layout, and it fills the row that now holds one control. Where: C-treemap-light and C-rings-light, the header row of the map card (empty left) and the floating path at the bottom. Why: Spacing and density, Clarity. The path then sits next to the map it changes, and nothing floats over the cards.
- SHOULD: If the path stays at the bottom, keep its folding ("studio › … › Library › Caches"). It is the right model, and B should copy it. Where: C shots, the bottom floating path. Why: Going up.

**A**

- SHOULD: Keep "studio" in the bottom path rather than folding it into "…". Where: A shots, the bottom toolbar, left end. Why: Going up. The top of the disk is then one tap, not two.
- SHOULD: Move the switch from the bottom toolbar onto the map card. Where: A shots, the bottom-right glass pair. Why: The switch, Clarity. A control sits next to what it changes.
