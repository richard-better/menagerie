```scores
subject: A
Typography: 8
Hierarchy: 7.5
Spacing and density: 8
Colour and contrast: 8
Iconography: 8
Consistency and polish: 7.5
Clarity: 7
case: Going up: 7
case: The switch: 6.5
```

```scores
subject: B
Typography: 7
Hierarchy: 8
Spacing and density: 7
Colour and contrast: 8
Iconography: 8
Consistency and polish: 6.5
Clarity: 7.5
case: Going up: 7
case: The switch: 8.5
```

```scores
subject: C
Typography: 8
Hierarchy: 8
Spacing and density: 7.5
Colour and contrast: 8
Iconography: 8
Consistency and polish: 8
Clarity: 8.5
case: Going up: 8.5
case: The switch: 8.5
```

I would ship C: its persistent path gives the disk root, immediate parent and current folder distinct, readable places, while its switch belongs visibly to the map. It avoids A's competition for bottom-toolbar width and B's clipped path, and retains the Mac context's useful placement of the switch beside the visualization. The floating toolbar over scrolling cards and the shallow rings' reserved space are accepted system/design behavior, not defects.

- SHOULD: Give the map's switch row a little less vertical padding, keeping comfortable control targets, so more of the visualization and the following card fit on screen. Where: C-treemap-light.png and C-rings-light.png, top of the visualization card. Why: improves Spacing and density; the otherwise empty row occupies a noticeable band solely for a compact switch.
- SHOULD: Make the collapsed-path button read more explicitly as folder navigation, for example with a small folder symbol alongside the ellipsis, while retaining the visible studio, Library and Caches labels. Where: C-treemap-light.png and C-rings-light.png, bottom path between studio and Library. Why: improves Clarity; the brief establishes that it opens ancestors, but the bare ellipsis alone can suggest miscellaneous actions to a new user.
- SHOULD: Strengthen the selected segment's outline or fill slightly without introducing another accent meaning. Where: C-treemap-light.png and C-rings-light.png, upper-right map switch. Why: improves Colour and contrast and Clarity; the white selected segment against the very pale card is readable but understated.

B is close because the path and switch share a clear map header, but its visible overflow needs fixing before shipping:

- MUST: Collapse intermediate ancestors into the existing ancestor-menu pattern before the path exceeds its allotted width; preserve the complete current folder, immediate parent and disk root when possible. Where: B-treemap-light.png and B-rings-light.png, left edge of the visualization header, where studio is visibly clipped. Why: improves Typography, Consistency and polish, and Going up; a partially cut root looks accidental and weakens a primary navigation destination.
- SHOULD: Keep the parent and root reachable when the map header scrolls out of view, using a persistent path treatment if this header scrolls with the card. Where: B-treemap-light.png and B-rings-light.png, visualization header. Why: improves Going up; the shots place all ancestor navigation inside the content card, whereas C visibly provides a separate persistent toolbar. This is a placement concern from the shots, not a claim about unshown scrolling behavior.

A is less close: its compact path is usable, but it sacrifices the visible root to accommodate a switch far from the map. Moving that switch into the map and giving the path the full bottom width produces C's stronger arrangement.
