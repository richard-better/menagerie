```scores
subject: A
Typography: 7.5
Hierarchy: 7.5
Spacing and density: 7.5
Colour and contrast: 7.5
Iconography: 7.5
Consistency and polish: 6
Clarity: 7
case: Going up: 6.5
case: The switch: 5.5
```

```scores
subject: B
Typography: 7.5
Hierarchy: 8.5
Spacing and density: 7.5
Colour and contrast: 8
Iconography: 8
Consistency and polish: 7
Clarity: 8.5
case: Going up: 8
case: The switch: 8.5
```

```scores
subject: C
Typography: 8
Hierarchy: 7.5
Spacing and density: 6.5
Colour and contrast: 8
Iconography: 8
Consistency and polish: 7.5
Clarity: 8
case: Going up: 8
case: The switch: 7
```

I would ship **Subject B**. Putting the breadcrumb path and the treemap/rings switch in a single header row inside the map card keeps both controls directly next to the map they affect, matches the Mac app's layout, and avoids bottom chrome altogether. Fixing the left-edge path overflow makes it the clearest and most cohesive option.

- MUST: Collapse middle path segments into a tappable `…` (keeping `studio` and the parent folder visible, as in C) or add a leading horizontal scroll fade so `studio` is never hard-clipped at the left edge. Where: `shots/B-treemap-light.png` and `shots/B-rings-light.png`, top-left of the map card header (`studio`). Why: Improves Consistency and polish, Typography, and Going up by preventing text clipping and keeping the root folder clearly readable and tappable.
- SHOULD: Increase the horizontal gap slightly between the bold current folder (`Caches`) and the segmented switch so the two controls feel distinctly separated when the path is long. Where: `shots/B-treemap-light.png` and `shots/B-rings-light.png`, top-right of the map card header between `Caches` and the view switch. Why: Improves Spacing and density and Clarity.
- SHOULD: In Subject C (if C is chosen instead for thumb-zone path navigation), move the view switch out of its own mostly-empty header row - either into the legend row below the treemap or overlaid cleanly in a corner - so it does not waste a full band of whitespace above the map. Where: `shots/C-treemap-light.png` and `shots/C-rings-light.png`, top header row of the map card. Why: Improves Spacing and density, Hierarchy, and The switch.
- SHOULD: In Subject A (if bottom-bar controls are revisited), fix the double-capsule border artifact around the right-hand segmented switch pill. Where: `shots/A-treemap-light.png` and `shots/A-rings-light.png`, bottom-right floating toolbar pill. Why: Improves Consistency and polish and The switch.
