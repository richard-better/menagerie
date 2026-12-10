# Grok — round 1

```scores
subject: A
Typography: 7.5
Hierarchy: 7
Spacing and density: 6.5
Colour and contrast: 8
Iconography: 7.5
Consistency and polish: 7
Clarity: 8
case: Going up: 7.5
case: The switch: 6.5
```

```scores
subject: B
Typography: 7
Hierarchy: 7.5
Spacing and density: 7.5
Colour and contrast: 7
Iconography: 6.5
Consistency and polish: 7.5
Clarity: 7
case: Going up: 8.5
case: The switch: 5.5
```

```scores
subject: C
Typography: 7.5
Hierarchy: 6.5
Spacing and density: 6
Colour and contrast: 8
Iconography: 6
Consistency and polish: 5.5
Clarity: 5.5
case: Going up: 5
case: The switch: 6
```

```scores
subject: D
Typography: 7
Hierarchy: 8
Spacing and density: 8
Colour and contrast: 7
Iconography: 8
Consistency and polish: 8
Clarity: 7.5
case: Going up: 8.5
case: The switch: 8
```

```scores
subject: E
Typography: 8
Hierarchy: 7.5
Spacing and density: 8
Colour and contrast: 8
Iconography: 6.5
Consistency and polish: 7.5
Clarity: 6.5
case: Going up: 6.5
case: The switch: 5.5
```

Ship **D**. It is the only subject that answers both questions at once: every ancestor is on the map as a path, and the treemap/rings control is a compact two-state pair sitting on that same header, next to what it changes, matching the Mac. A is close because Treemap/Rings is unmistakable and the Caches title-menu is the native jump list, but the labeled strip steals a band of map. B has D’s path and the weaker toolbar-icon menu.

## D

- MUST: Restyle the current crumb so it is not a sage link. Ancestors can stay sage (they are jumps); **Caches** should be primary label colour, not accent. Where: `D-treemap-light.png` and `D-rings-light.png`, last segment of the map-header path. Why: Colour and contrast (accent only for actions), Clarity, Going up (you should see here vs above without guessing).
- SHOULD: Title the navigation bar with the current folder (**Caches**), not **Disk**. The map path already names the place; the chrome still reads as a feature name, so “where am I” takes two looks. Where: `D-treemap-light.png` and `D-rings-light.png`, center of the navigation bar. Why: Clarity, Hierarchy, specific labels.
- SHOULD: Inset the path so the first character clears the card radius, and collapse leading crumbs first if a longer path would collide with the view switch. Where: `D-treemap-light.png`, leading edge of the map-header path. Why: Typography, Spacing and density, Consistency and polish.

## A (close)

- MUST: Replace the labeled **Treemap | Rings** strip with the compact grid/rings pair, still on the map. The words are clear, but they cost a full control row and sit as a second header above the tiles — loudest on the rings shot, where that row tops a mostly empty card. Where: `A-treemap-light.png` and `A-rings-light.png`, top of the map card. Why: Spacing and density, Hierarchy, The switch (compact, part of the map).
- SHOULD: Keep the title chevron; it is the right iOS jump list. Do not add a breadcrumb on top of it. Where: `A-treemap-light.png`, **Caches** title. Why: Going up, Familiar before novel.

## B (close)

- MUST: Move the view switch out of the navigation bar and onto the map as D’s two-state pair. A lone grid or ring next to Scan Again does not sit by what it changes, does not show both options, and reads as a menu to discover. Where: `B-treemap-light.png` and `B-rings-light.png`, trailing navigation items. Why: The switch, Iconography, Hierarchy (a control sits next to what it changes).
- SHOULD: Same current-crumb treatment as D: **Caches** is not a link. Where: `B-treemap-light.png`, map-header path. Why: Colour and contrast, Clarity.
