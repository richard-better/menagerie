# Grok — round 2

```scores
subject: A
Typography: 7.5
Hierarchy: 6.5
Spacing and density: 7
Colour and contrast: 8
Iconography: 7.5
Consistency and polish: 6.5
Clarity: 7
case: Going up: 6.5
case: The switch: 5.5
```

```scores
subject: B
Typography: 7
Hierarchy: 8
Spacing and density: 7.5
Colour and contrast: 7
Iconography: 8
Consistency and polish: 7.5
Clarity: 8
case: Going up: 8.5
case: The switch: 8
```

```scores
subject: C
Typography: 7.5
Hierarchy: 7
Spacing and density: 6.5
Colour and contrast: 8
Iconography: 7.5
Consistency and polish: 6.5
Clarity: 7.5
case: Going up: 7
case: The switch: 7.5
```

Ship **B**. The path sits on the map, every ancestor is named, and the grid/rings pair shares that same header — next to what it changes, matching the Mac. A groups path and switch well, but both live in a bottom bar that does not sit by the map. C already has the switch on the map; the path is still a second chrome at the foot of the screen, and the header row it would occupy is left empty.

## B

- MUST: Inset the path so **studio** is fully visible. The first letter is clipped by the card’s corner radius. Where: `B-treemap-light.png` and `B-rings-light.png`, leading edge of the map-header path. Why: Typography, Consistency and polish, Going up (the disk’s top is the one-tap way home).
- MUST: Restyle the current crumb so it is not a sage link. Ancestors can stay sage (they are jumps); **Caches** should be primary label colour. Where: `B-treemap-light.png` and `B-rings-light.png`, last segment of the map-header path. Why: Colour and contrast (accent only for actions), Clarity, Going up (here vs above).
- SHOULD: Fold middle crumbs (`…`) before the path collides with the view switch, keeping **studio** and the parent when there is room. The header already shows all five segments into the corner; A and C fold, B clips. Where: `B-treemap-light.png`, map-header path vs grid/rings pair. Why: Spacing and density, Typography, Going up.

## C (close)

- MUST: Put the path in the map-header row the switch already occupies. That strip is empty on the left while “where am I” floats over **Can go**. Where: `C-treemap-light.png`, top of the map card and the floating path over **Can go**; same on `C-rings-light.png`. Why: Hierarchy, Spacing and density, Going up, proximity (a control sits next to what it changes).

## A (close)

- MUST: Move the path and the view switch onto the map as one header row. The bottom capsule is compact and grouped, but it does not sit next to the map it names and switches, and the root is folded into **…** while the map has room. Where: `A-treemap-light.png` and `A-rings-light.png`, floating bar at the bottom. Why: The switch, Going up, Hierarchy.
